// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import { verifiedHash } from "../badges-worker/verify.js";
// Sky Patcher accounts, product catalog and reviews (2.1.21, owner 24.11: «войти в свой тик ток аккаунт через скайток …
// там твой ник, аватарка, и значки/градиенты ника … отзывы продуктам … один аккаунт — один отзыв»; «привязка телеграма …
// я могу в бота ввести юзернейм телеграм и выдать бета-тест»).
//
// Login (the account is the TikTok account the SkyTok mod is logged in with; the mod says who it is, the same trust as
// me.json of the badge server, where the owner chose «если ты на аккаунте в TikTok, ты с ним что угодно делать можешь»):
//   1. patcher  POST /account/login/start   {h: sha256hex(secret)}          → {code}
//   2. patcher opens skytok://patcher-login?code=<code>; the mod asks «Войти в Sky Patcher как @handle?»
//   3. mod      POST /account/login/confirm {code, uid, handle, nick, avatar} → {ok}; then opens skytokpatcher://login?code=
//   4. patcher  POST /account/login/claim   {code, secret}                  → {session, user} (202 {pending} until 3)
//   The secret never leaves the patcher, so whoever sees the code in a URL cannot take the session.
// Session: Authorization: Bearer <session> (only sha256 stored).
//   GET  /account/me                    {user, owner, beta: "admin"|"tester"|null, verified}
//   POST /account/settings              {hideTg}
//   POST /account/logout
//   POST /account/tg/start              → {url} https://t.me/<bot>?start=link_<code>
//   DELETE /account/tg                  unlink Telegram
// Mod (no session, like me.json):
//   POST /account/refresh               {uid, handle, nick, avatar?}  updates an existing account's profile
//   POST /account/tg/visibility         {uid, hidden}                 «скрыть кнопку Telegram» from the mod's settings
//   POST /account/beta-check            {uid} + x-skytok-verify       a beta build asks whether its account has the beta
// Beta (2.1.43): login/confirm also takes "verify" (the mod's verification token); the session keeps its hash. The beta
// channel (/beta/*) takes the session in X-Skytok-Session: server.mjs asks betaIdentity() and passes the role on.
// Public:
//   GET  /products.json                 catalog with ratings
//   GET  /reviews/<product>.json        {summary:{avg,count,dist}, items:[…]}
//   POST /reviews/<product>             session: {stars 1–5, text} one per account (a second post edits it)
//   DELETE /reviews/<product>[?uid=]    session: own review; the owner may remove anyone's
//   POST /reviews/<product>/react       session: {uid, vote: "like"|"dislike"|null} (2.1.61) one vote per account and review
//                                       → {likes, dislikes, mine, liked}; 20.12: the owner's (author's) like sets «liked»
//   POST /reviews/<product>/owner       the owner: {uid, pin?: bool, reply?: text|null, liked?: bool} (2.1.61)
//                                       19.12: also the product's author (pin / reply / liked on their own product)
// SkyStore catalog (19.12): /store/* — submissions, moderation, product media, the store's config (store.mjs)
//   GET /reviews/<product>.json items also carry {likes, dislikes, mine (with a session), pinned, reply{text,at}, liked}
//   GET  /u/<uid>.json                  public profile {uid, handle, nick, avatar, style, tg}
//   GET  /tg.json                       {uid: tg username} of accounts that show their Telegram (the mod's profile button)
//   GET  /account/avatar/<file>
// Telegram bot (localhost + a badge server WRITE_TOKEN):
//   GET  /account/bot/tglink/<code>     {uid, handle, nick}
//   POST /account/bot/tglink/<code>     {tg_id, tg_username, tg_name}     links (one Telegram ↔ one account)
//   POST /account/bot/unlink            {tg_username | tg_id}
import fsp from "node:fs/promises";
import { isProfilePath, handleProfile, sweepMusic } from "./profile.mjs";
import { isEconomyPath, handleEconomy, ECONOMY_OFF } from "./economy.mjs";
import { isSponsorPath, handleSponsor } from "./sponsor.mjs";
import { createStore, isStorePath, modRole } from "./store.mjs";

const JSON_HEADERS = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" };
const json = (obj, status = 200) => new Response(JSON.stringify(obj), { status, headers: JSON_HEADERS });

const LOGIN_TTL = 10 * 60 * 1000;
const SESSION_TTL = 45 * 24 * 60 * 60 * 1000;
function sessionFresh(rec) {
  const t = typeof rec?.at === "string" ? Date.parse(rec.at) : NaN;
  const now = Date.now();
  return Number.isFinite(t) && t <= now + 60_000 && now - t <= SESSION_TTL;
}
const TGLINK_TTL = 15 * 60 * 1000;
const AVATAR_MAX = 120 * 1024;
const REVIEW_MAX = 1000;
const BOT_USERNAME = process.env.TELEGRAM_BOT_USERNAME || "SkyTok_Robot";

async function sha256(text) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
function code(n = 16) {
  const abc = "abcdefghijkmnpqrstuvwxyz23456789";
  return [...crypto.getRandomValues(new Uint8Array(n))].map((b) => abc[b % abc.length]).join("");
}
const CODE_RE = /^[a-z0-9]{16}$/;
// 2.1.63 (audit BUG #3, deep-link CSRF): the network a sign-in was started from — IPv4 /24, IPv6 /64, hashed. The phone
// that confirms it is the same phone (SkyStore opened the link a second ago), so it comes from the same network; a link
// someone else started and sent comes from another one, and then the code SkyStore shows («pin») must be typed in.
async function netOf(ip) {
  let a = String(ip || "").trim().toLowerCase().replace(/^::ffff:(?=\d+\.)/, "");
  let net;
  if (/^\d{1,3}(\.\d{1,3}){3}$/.test(a)) net = a.split(".").slice(0, 3).join(".");
  else if (a.includes(":")) {
    const [l, r = ""] = a.split("::");
    const L = l ? l.split(":") : [], R = a.includes("::") && r ? r.split(":") : [];
    const full = a.includes("::") ? [...L, ...Array(Math.max(0, 8 - L.length - R.length)).fill("0"), ...R] : L;
    net = full.slice(0, 4).map((x) => x.replace(/^0+(?=.)/, "")).join(":");
  } else net = a;
  return net ? (await sha256("net:" + net)).slice(0, 24) : "";
}
function pin6() { return String(crypto.getRandomValues(new Uint32Array(1))[0] % 1_000_000).padStart(6, "0"); }
const PIN_TRIES = 5;
// 2.1.63: the mod's calls without a session (refresh, tg/visibility, status) carry the account's verification token
// (x-skytok-verify, or "verify" in the body); before, a uid alone let anyone change any account's profile.
async function modProof(request, env, uid, b) {
  return verifyHash(env, uid, request.headers.get("x-skytok-verify") || (b && b.verify));
}
const UID_RE = /^\d{1,30}$/;
const HANDLE_RE = /^[\p{L}\p{N}._]{1,40}$/u;   // 2.1.67 (owner 07.12): handles in Cyrillic too
const PRODUCT_RE = /^[a-z0-9-]{1,32}$/;
const INVISIBLE = /[\p{Cc}\p{Co}\p{Cn}ᅟᅠㅤﾠ⠀​-‏‪-‮⁠-⁤﻿]/gu;
const clean = (s, max) => String(s ?? "").normalize("NFC").replace(INVISIBLE, "").trim().slice(0, max);
const cleanText = (s, max) => String(s ?? "").normalize("NFC").replace(/\r\n?/g, "\n")
  .replace(/[\p{Co}\p{Cn}ᅟᅠㅤﾠ⠀​-‏‪-‮⁠-⁤﻿]/gu, "")
  .replace(/[\u0000-\u0009\u000B-\u001F\u007F]/g, "").replace(/\n{3,}/g, "\n\n").trim().slice(0, max);

function tokenOK(request, env) {
  const given = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!given) return false;
  return String(env.WRITE_TOKENS || "").split(",").map((t) => t.trim()).filter(Boolean)
    .some((t) => t.length === given.length && [...t].reduce((a, c, i) => a | (c.charCodeAt(0) ^ given.charCodeAt(i)), 0) === 0);
}

// Every write goes through one queue (reviews and the tg index are single documents).
let chain = Promise.resolve();
const serialized = (fn) => { const run = chain.then(fn, fn); chain = run.catch(() => {}); return run; };

// ---- badges → the patcher's look of a nickname (the mod's rules, src/Features/Badges/CLDRegistry.m styleForUID) -------
// 2.1.67 (owner 07.12: «в SkyStore не обновляются значки и там старый значок багхантера»): the same catalog as the mod
// (CLDRegistry buildCatalog). "cld:*" are the mod's drawn glyphs; SkyStore 1.4.9 draws them too, older ones show a seal.
const CATALOG = {
  owner: ["Owner", "crown.fill", 0xFFD65A, 0xF0932B],
  developer: ["Developer", "chevron.left.forwardslash.chevron.right", 0x34D399, 0x0EA5E9],
  supporter: ["Supporter", "heart.fill", 0xFF7EB3, 0xC084FC],
  old: ["Олд", "hourglass", 0x60A5FA, 0x6366F1],
  bughunter: ["Bug Hunter", "cld:net", 0x6EE7B7, 0x059669],
  manager: ["Менеджер", "checkmark.shield.fill", 0x5EEAD4, 0x3B82F6],
  helper: ["Помощь в разработке", "cld:helper", 0xD6DEFF, 0x7C83E8],
  idea: ["Фишка-дел", "lightbulb.fill", 0xFDE68A, 0xF59E0B],
  media: ["Медийка", "megaphone.fill", 0xFF6A88, 0xFFB45E],
  friend: ["Друг", "person.2.fill", 0x86EFAC, 0x22C55E],
  sweet: ["Сладость", "birthday.cake.fill", 0xFBCFE8, 0xF472B6],
  zhyrny: ["Жырный СкайТокер", "fork.knife.circle.fill", 0xFFD166, 0xF97316],
  promocoder: ["Промокодер", "ticket.fill", 0x93C5FD, 0x6366F1],
  promocoder_secret: ["Секретный промокодер", "key.fill", 0xC4B5FD, 0x7C3AED],
  artist: ["Рисовальщик", "paintbrush.pointed.fill", 0xF9A8D4, 0xA855F7],
  dolbaeb: ["dolbaeb", "cld:poop", 0xC2895B, 0x7C4A21],
  burgerking: ["Бургер Кинг", "takeoutbag.and.cup.and.straw.fill", 0xFBBF24, 0xDC2626],
};
const ORDER = ["owner", "developer", "supporter", "old", "bughunter", "manager", "helper", "idea", "media", "friend", "sweet", "zhyrny",
  "promocoder", "promocoder_secret", "artist", "dolbaeb", "burgerking"];
const PRIVILEGED = new Set(["owner", "developer", "friend", "sweet", "zhyrny", "dolbaeb", "burgerking", "artist", "promocoder", "promocoder_secret"]);   // as the mod (isPrivileged)
const hex = (n) => "#" + n.toString(16).toUpperCase().padStart(6, "0");
const parseHex = (s) => (/^#[0-9A-Fa-f]{6}$/.test(String(s || "")) ? parseInt(String(s).slice(1), 16) : null);

let badgeCache = { at: 0, badges: {}, me: {} };
async function badgeDocs(env) {
  if (badgeCache.source === env.BADGES && Date.now() - badgeCache.at < 20 * 1000) return badgeCache;
  const read = async (k) => { try { return JSON.parse((await env.BADGES.get(k)) || "{}"); } catch { return {}; } };
  badgeCache = { at: Date.now(), source: env.BADGES, badges: await read("badges"), me: await read("me") };
  return badgeCache;
}

function styleFor(uid, docs) {
  const owner = String(docs.badges._owner || "");
  const e = docs.badges[uid];
  const me = docs.me[uid] || {};
  const list = [];
  if (e && Array.isArray(e.badges)) {
    const grants = e.grants || {};
    for (const raw of e.badges) {
      const bid = raw === "beta" ? "developer" : raw === "early" ? "old" : String(raw);
      if (bid === "tester") continue;
      const custom = bid.startsWith("c") && !CATALOG[bid];
      // A privileged grant counts only from the owner uid of the file, as in the mod.
      if ((PRIVILEGED.has(bid) || custom) && bid !== "owner" && String(grants[bid]?.by || "") !== owner) continue;
      if (bid === "owner" && uid !== owner) continue;
      const at = Number(grants[bid]?.at) || 0;
      if (custom) {
        const c = { ...((e.custom || {})[bid] || {}), ...((me.custom || {})[bid] || {}) };
        const g = Array.isArray(c.grad) && c.grad.length === 2 ? c.grad.map(parseHex) : null;
        const c1 = g && g[0] !== null ? g[0] : 0xB6E4FC, c2 = g && g[1] !== null ? g[1] : 0x6F9FF4;
        list.push({ id: bid, title: clean(c.title, 32) || "SkyTok", symbol: "seal.fill", c: [hex(c1), hex(c2)],
                    img: typeof c.img === "string" && c.img.startsWith("/img/") ? c.img : undefined, at });
      } else if (CATALOG[bid]) {
        let [title, symbol, c1, c2] = CATALOG[bid];
        if (bid === "bughunter" && Number(grants[bid]?.lvl) >= 2) [title, symbol, c1, c2] = ["Bug Hunter II", "cld:net2", 0xFDE68A, 0xF59E0B];
        // 2.1.29: the creator picks the colours of his own badge (me.json "ownerGrad").
        const og = bid === "owner" && Array.isArray(me.ownerGrad) && me.ownerGrad.length === 2 ? me.ownerGrad.map(parseHex) : null;
        const c = og && og[0] !== null && og[1] !== null ? [hex(og[0]), hex(og[1])] : [hex(c1), hex(c2)];
        list.push({ id: bid, title, symbol, c, at });
      }
    }
  }
  const seen = new Set();
  let badges = list.filter((b) => (seen.has(b.id) ? false : seen.add(b.id)));
  badges.sort((a, b) => {
    const ia = ORDER.indexOf(a.id), ib = ORDER.indexOf(b.id);
    return (ia < 0 ? 99 : ia) - (ib < 0 ? 99 : ib);
  });
  const order = Array.isArray(me.order) ? me.order.map(String) : null;
  if (order && order.length) {
    badges.sort((a, b) => {
      const ia = order.indexOf(a.id), ib = order.indexOf(b.id);
      return (ia < 0 ? 999 : ia) - (ib < 0 ? 999 : ib);
    });
    if (order.includes("_v")) badges = badges.filter((b) => order.includes(b.id));
  }
  // Nick, as the mod shows it to its owner (CLDRegistry styleForUID, «mine»): the gradient of the badge they picked in
  // the mod (me.json "gp", 2.1.30), else of the badge granted last; gradient off ("grad": false) = no gradient, then
  // their own plain colour if they set one.
  let nick = null;
  const gradOff = me.grad === false;
  if (!gradOff) {
    const picked = typeof me.gp === "string" && me.gp ? list.find((b) => b.id === me.gp) : null;
    const newest = list.reduce((n, b) => (!n || b.at >= n.at ? b : n), null);
    const g = picked || newest;
    if (g) nick = g.c;
  }
  const color = parseHex(me.color);
  if (color !== null && !nick) nick = [hex(color), hex(color)];
  return { nick, badges: badges.map(({ at, ...b }) => b) };
}

// ---- beta access (2.1.43, owner 27.11: «бета автоматически выдаётся всем, у кого есть саппорт … также у бейджей
// разработчик/овнер … каждый заход проверяет»). The badges come from badges.json (only admins with a write token change
// it); a developer badge counts only as the owner's grant, like in the mod; the owner is the file's "_owner" uid.
function roleFor(uid, docs) {
  const owner = String(docs.badges._owner || "");
  if (!UID_RE.test(uid) || !UID_RE.test(owner)) return null;
  if (uid === owner) return "admin";
  const e = docs.badges[uid];
  const list = e && Array.isArray(e.badges) ? e.badges.filter((b) => typeof b === "string") : [];
  const grants = (e && e.grants) || {};
  if (["developer", "beta"].some((badge) => list.includes(badge) && String(grants[badge]?.by || "") === owner))
    return "tester";
  if (list.includes("supporter")) return "tester";
  return null;
}

// sha256 of the account's verification token when the badge server knows it (vt:<uid>), else null.
async function verifyHash(env, uid, token) {
  const t = typeof token === "string" ? token.trim() : "";   // 18.12: an object here (crafted body) threw → 500
  if (!/^[0-9a-f]{64}$/.test(t) || typeof uid !== "string" || !UID_RE.test(uid)) return null;
  const h = await sha256(t);
  return (await verifyKnown(env, uid, h)) ? h : null;
}
const verifyKnown = verifiedHash;
// 20.12 SkyID: the mod proves its TikTok UID the same way (skyid-http.mjs, /skyid/mod/*)
export async function modVerified(env, uid, token) { return !!(await verifyHash(env, String(uid ?? ""), token)); }

// Who may use the beta channel with this session: {role, uid, name} or {error}. server.mjs asks this for /beta/*.
export async function betaIdentity(sessionToken, env) {
  const t = String(sessionToken || "").trim();
  if (!/^[A-Za-z0-9_-]{32,80}$/.test(t)) return { error: "login_required" };
  const rec = await env.ACCOUNTS.get(`sessions/${await sha256(t)}`, "json");
  const u = sessionFresh(rec) ? await getUser(env, rec.uid) : null;
  if (!u) return { error: "login_required" };
  if (!(await verifyKnown(env, u.uid, rec.vh))) return { error: "verify_required" };
  badgeCache.at = 0;   // the badge list as it is now: a badge taken away closes the beta at once
  const role = roleFor(u.uid, await badgeDocs(env));
  if (!role) return { error: "no_support" };
  return { role, uid: u.uid, name: "@" + u.handle };
}

// ---- storage helpers -----------------------------------------------------------------------------------------------
const userKey = (uid) => `users/${uid}`;
async function getUser(env, uid) { return UID_RE.test(uid) ? env.ACCOUNTS.get(userKey(uid), "json") : null; }
async function putUser(env, u) { u.updated = new Date().toISOString(); await env.ACCOUNTS.put(userKey(u.uid), JSON.stringify(u)); }
async function readDoc(env, key) { try { return (await env.ACCOUNTS.get(key, "json")) || {}; } catch { return {}; } }

async function session(request, env) {
  const t = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "").trim();
  if (!/^[A-Za-z0-9_-]{32,80}$/.test(t)) return null;
  const key = `sessions/${await sha256(t)}`;
  const s = await env.ACCOUNTS.get(key, "json");
  if (!sessionFresh(s)) return null;
  // 2.1.63 (audit BUG #1): a session made before sign-in needed proof (or whose token was since replaced) counts as none.
  if (!(await verifyKnown(env, s.uid, s.vh))) return null;
  const user = await getUser(env, s.uid);
  return user ? { user, rec: s, key } : null;
}

function publicUser(u, docs) {
  if (!u) return null;
  return {
    uid: u.uid, handle: u.handle, nick: u.nick || u.handle, avatar: u.avatar || null,
    style: styleFor(u.uid, docs),
    tg: u.tg && !u.hideTg ? u.tg.username || null : null,
    bio: u.bio || null,   // 1.4.2 (owner: «кастомить профиль в патчере, добавлять описания»)
  };
}
function privateUser(u, docs) {
  return { ...publicUser(u, docs), tg: u.tg ? { username: u.tg.username || null, name: u.tg.name || null } : null, hideTg: !!u.hideTg };
}

async function saveAvatar(env, uid, b64, old) {
  if (typeof b64 !== "string" || !b64) return old || null;
  let buf;
  try { buf = Buffer.from(b64, "base64"); } catch { return old || null; }
  if (!buf.length || buf.length > AVATAR_MAX) return old || null;
  const jpeg = buf[0] === 0xFF && buf[1] === 0xD8 && buf[2] === 0xFF;
  const png = buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]));
  if (!jpeg && !png) return old || null;
  const name = `${uid}-${Date.now()}.${jpeg ? "jpg" : "png"}`;
  await env.ACCOUNTS.put(`avatars/${name}`, buf);
  const m = typeof old === "string" && old.match(/^\/account\/avatar\/(\d{1,30}-\d{1,16}\.(jpg|png))$/);
  if (m && m[1].startsWith(uid + "-")) await env.ACCOUNTS.delete(`avatars/${m[1]}`).catch(() => {});
  return `/account/avatar/${name}`;
}

// Audit 07.12 (handles in Cyrillic): a handle is taken as the mod sends it, so one that only looks like another account's
// («nebеesny» with a Cyrillic «е») must not pass. A handle mixing Latin and Cyrillic letters is refused, and its
// «skeleton» (NFKC, lower case, look-alike Cyrillic/Greek letters as Latin) may belong to one account only (hidx/<hash>).
const CONFUSABLE = { "а": "a", "в": "b", "е": "e", "ё": "e", "к": "k", "м": "m", "н": "h", "о": "o", "р": "p", "с": "c", "т": "t",
  "у": "y", "х": "x", "і": "i", "ї": "i", "ј": "j", "ѕ": "s", "ԁ": "d", "ӏ": "l", "ɡ": "g", "ο": "o", "α": "a", "ν": "v", "ρ": "p",
  "τ": "t", "υ": "u", "χ": "x", "κ": "k", "ι": "i", "з": "3", "ч": "4", "б": "6" };
const handleSkeleton = (h) => [...h.normalize("NFKC").toLowerCase().replace(/\p{M}/gu, "")].map((c) => CONFUSABLE[c] || c).join("");
async function handleFree(env, uid, handle) {
  if (/\p{Script=Latin}/u.test(handle) && /\p{Script=Cyrillic}/u.test(handle)) return false;
  const key = `hidx/${(await sha256("h:" + handleSkeleton(handle))).slice(0, 32)}`;
  const holder = await env.ACCOUNTS.get(key);
  if (holder && holder !== uid) {
    const other = await getUser(env, holder);
    if (other && other.handle && handleSkeleton(other.handle) === handleSkeleton(handle)) return false;
  }
  if (holder !== uid) await env.ACCOUNTS.put(key, uid);
  return true;
}

async function profileFrom(body, env, existing) {
  const uid = String(body.uid || "").replace(/\D/g, "");
  if (!UID_RE.test(uid)) return null;
  // 18.12 (owner 16.12, «Избранное» 327287: no trouble signing in for Russian / empty / odd TikTok usernames): the account
  // is the uid. A handle that is empty, odd, or looks like another account's is not shown as @handle: «id<uid>» instead,
  // and the sign-in still goes through.
  let handle = String(body.handle || "").replace(/^@+/, "").normalize("NFC").toLowerCase().replace(/[\u200b-\u200f\u2060\ufeff]/g, "").trim();
  if (!HANDLE_RE.test(handle) || !(await handleFree(env, uid, handle))) handle = "id" + uid;
  const u = existing || { uid, created: new Date().toISOString(), tg: null, hideTg: false };
  u.handle = handle;
  const nick = clean(body.nick, 60);
  if (nick) u.nick = nick;
  u.avatar = await saveAvatar(env, uid, body.avatar, u.avatar);
  return u;
}

// ---- tg index: one Telegram ↔ one account ----------------------------------------------------------------------------
async function unlinkTg(env, u) {
  if (!u.tg) return;
  const idx = await readDoc(env, "tgindex");
  for (const [k, v] of Object.entries(idx)) if (v === u.uid) delete idx[k];
  await env.ACCOUNTS.put("tgindex", JSON.stringify(idx));
  u.tg = null;
}
async function uidByTg(env, { tg_id, tg_username }) {
  const idx = await readDoc(env, "tgindex");
  if (tg_id && /^\d{1,20}$/.test(String(tg_id))) { const v = idx[`id:${tg_id}`]; if (v) return v; }
  const name = String(tg_username || "").replace(/^@+/, "").toLowerCase();
  if (name && /^[a-z0-9_]{3,40}$/.test(name)) return idx[`u:${name}`] || null;
  return null;
}

// ---- catalog and reviews -------------------------------------------------------------------------------------------
const PRODUCTS_FILE = new URL("./products.json", import.meta.url);
async function baseProducts() {
  try { return JSON.parse(await fsp.readFile(PRODUCTS_FILE, "utf8")); } catch { return []; }
}
// 19.12: the catalog also has the apps approved from SkyStore and the authors' icons and banners (store.mjs).
const stores = new WeakMap();
function storeOf(env) {
  let st = stores.get(env);
  if (!st) {
    st = createStore({ kv: env.ACCOUNTS, serialized, json, event: env.event, uploads: env.STORE_UPLOADS,
      publish: env.storePublish, inspect: env.storeInspect, purge: env.storePurge });
    stores.set(env, st);
  }
  return st;
}
async function products(env) { return storeOf(env).products(await baseProducts()); }

/// 19.12: a release's IPA goes through server.mjs (it is too large for a Request here). Who asks, and may they?
/// write: upload (the app's author); read: download before publishing (the author or a moderator).
export async function storeReleaseFile(request, env, rid, write) {
  const s = await session(request, env).catch(() => null);
  if (!s && write) return { status: 401, error: "login_required" };
  const uid = s?.user.uid || null;
  const badges = (await badgeDocs(env)).badges;
  const st = storeOf(env);
  // reading needs no session for a release of an app waiting for review (anyone may install it from «Непроверенные»)
  const r = write ? await st.canUpload(uid, rid) : await st.downloadable(uid, rid, badges);
  return { ...r, uid, role: uid ? modRole(uid, badges) : null, store: st };
}
export async function storeUnreviewedFeed(env, app) { return storeOf(env).unreviewedFeed(app); }
function summary(doc) {
  const dist = [0, 0, 0, 0, 0];
  let sum = 0, count = 0;
  for (const r of Object.values(doc)) { const s = Number(r.stars); if (s >= 1 && s <= 5) { dist[s - 1]++; sum += s; count++; } }
  return { avg: count ? Math.round((sum / count) * 10) / 10 : 0, count, dist };
}

async function reviewsList(env, pid, viewer) {
  const doc = await readDoc(env, `reviews/${pid}`);
  const docs = await badgeDocs(env);
  const items = [];
  for (const [uid, r] of Object.entries(doc)) {
    const u = await getUser(env, uid);
    if (!u) continue;
    const likes = Array.isArray(r.likes) ? r.likes : [], dislikes = Array.isArray(r.dislikes) ? r.dislikes : [];
    items.push({ uid, stars: r.stars, text: r.text, at: r.at, edited: r.edited || null, user: publicUser(u, docs),
                 likes: likes.length, dislikes: dislikes.length,
                 mine: viewer ? (likes.includes(viewer) ? "like" : dislikes.includes(viewer) ? "dislike" : null) : null,
                 pinned: !!r.pinned, reply: r.reply || null, liked: !!r.liked });
  }
  // 2.1.61: pinned first, then the newest
  items.sort((a, b) => (b.pinned - a.pinned) || String(b.edited || b.at).localeCompare(String(a.edited || a.at)));
  return { summary: summary(doc), items: items.slice(0, 300) };
}

// ---- sweep: expired login / link codes -----------------------------------------------------------------------------
export async function sweep(env) {
  const now = Date.now();
  await sweepMusic(env).catch((e) => console.error("music sweep:", e.message));
  for (const prefix of ["login/", "loginpin/", "tglink/", "sc/"]) {
    const ttl = prefix.startsWith("login") ? LOGIN_TTL : TGLINK_TTL;
    const page = await env.ACCOUNTS.list({ prefix });
    for (const k of page.keys) {
      const rec = await env.ACCOUNTS.get(k.name, "json").catch(() => null);
      if (!rec || now - (rec.at || 0) > ttl) await env.ACCOUNTS.delete(k.name).catch(() => {});
    }
  }
}

// ---- router --------------------------------------------------------------------------------------------------------
export const isAccountsPath = (p) =>
  p === "/products.json" || p === "/tg.json" || p.startsWith("/account/") || p.startsWith("/reviews/") || /^\/u\/\d{1,30}\.json$/.test(p) ||
  p === "/plike.json" || /^\/plike\/\d{1,30}(\.json)?$/.test(p) || isStorePath(p) || isProfilePath(p) || isEconomyPath(p) || isSponsorPath(p);

export async function handle(request, env, { local, ip }) {
  const url = new URL(request.url);
  const p = url.pathname;
  const m = request.method;
  const body = async () => {
    if (m === "GET" || m === "HEAD") return {};
    const t = await request.text();
    if (t.length > (p.startsWith("/store/") ? 1700 * 1024 : 400 * 1024)) throw Object.assign(new Error("too large"), { status: 413 });
    try { const j = JSON.parse(t || "{}"); return j && typeof j === "object" && !Array.isArray(j) ? j : {}; } catch { return {}; }
  };

  if (isStorePath(p)) {
    return storeOf(env).handle({ p, m, url, body, session: () => session(request, env).catch(() => null),
      badges: async () => (await badgeDocs(env)).badges, base: baseProducts });
  }
  if (p === "/products.json" && m === "GET") {
    const list = await products(env);
    const out = [];
    for (const prod of list) out.push({ ...prod, rating: summary(await readDoc(env, `reviews/${prod.id}`)) });
    return json(out);
  }
  if (p === "/tg.json" && m === "GET") {
    const idx = await readDoc(env, "tgindex");
    const out = {};
    for (const [k, uid] of Object.entries(idx)) {
      if (!k.startsWith("id:")) continue;
      const u = await getUser(env, uid);
      if (u && u.tg && u.tg.username && !u.hideTg) out[uid] = u.tg.username;
    }
    return new Response(JSON.stringify(out), { headers: { ...JSON_HEADERS, "cache-control": "private, no-store" } });
  }
  const um = p.match(/^\/u\/(\d{1,30})\.json$/);
  if (um && m === "GET") {
    const u = await getUser(env, um[1]);
    if (!u) return json({ error: "not_found" }, 404);
    // 1.4.2 (owner: «все отзывы твои написанные там отображаются»): the person's reviews, newest first
    const reviews = [];
    for (const prod of await products(env)) {
      const r = (await readDoc(env, `reviews/${prod.id}`))[u.uid];
      if (r) reviews.push({ product: prod.id, name: prod.name, stars: r.stars, text: r.text, at: r.edited || r.at });
    }
    reviews.sort((a, b) => String(b.at).localeCompare(String(a.at)));
    return json({ ...publicUser(u, await badgeDocs(env)), reviews });
  }
  const av = p.match(/^\/account\/avatar\/(\d{1,30}-\d{1,16}\.(jpg|png))$/);
  if (av && m === "GET") {
    const buf = await env.ACCOUNTS.get(`avatars/${av[1]}`, "arrayBuffer");
    if (!buf) return new Response("not found", { status: 404 });
    return new Response(buf, { headers: { "content-type": av[2] === "jpg" ? "image/jpeg" : "image/png", "cache-control": "public, max-age=31536000, immutable" } });
  }

  // 2.1.65: Sky tokens, quests, exchange, gifts, market (economy.mjs)
  // 2.1.70: sponsor parts of videos (sponsor.mjs). 22.12 (owner: as in the reference): only the owner's marks are taken
  // — the uid in badges.json _owner or a holder of the owner badge (the developer badge no longer counts)
  if (isSponsorPath(p)) {
    const isOwner = async (u) => {
      const d = (await badgeDocs(env)).badges, owner = String(d._owner || "");
      return (UID_RE.test(owner) && u === owner) || (Array.isArray(d[u]?.badges) && d[u].badges.includes("owner") && String(d[u].grants?.owner?.by || owner) === owner);
    };
    return handleSponsor(request, env, p, { modProof, json, net: await netOf(ip), isOwner });
  }
  if (isEconomyPath(p) && !p.startsWith("/gimg/") && ECONOMY_OFF) return json({ error: "removed" }, 410);
  if (isEconomyPath(p) && !p.startsWith("/gimg/")) {
    const ownerOK = (req, e) => {
      const given = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
      const t = String(e.OWNER_WRITE_TOKEN || "");
      return !!t && t.length === given.length && [...t].reduce((a, c, i) => a | (c.charCodeAt(0) ^ given.charCodeAt(i)), 0) === 0;
    };
    return handleEconomy(request, env, p, { modProof, ownerOK });
  }
  // 2.1.64: profile music and stickers (profile.mjs)
  if (isProfilePath(p)) {
    const sha256hex = async (buf) => [...new Uint8Array(await crypto.subtle.digest("SHA-256", buf))].map((x) => x.toString(16).padStart(2, "0")).join("");
    const r = await handleProfile(request, env, p, { json, readDoc, serialized, modProof, tokenOK, getUser, clean, sha256hex });
    if (r) return r;
    return json({ error: "not_found" }, 404);
  }
  // ---- 2.1.63 (owner 05.12: «в профилях в ТТ лайки/дизлайки: все пользователи мода ставят и видят количество») ----
  // One vote per verified TikTok account (x-skytok-verify of the voter) on any other account's profile.
  //   GET  /plike/<uid>.json             {likes, dislikes, mine}   mine only with ?me=<voter uid> + x-skytok-verify
  //   GET  /plike.json?uids=a,b,…  (≤ 50) {<uid>: {likes, dislikes}}   for a list of profiles at once
  //   POST /plike/<uid>                  {uid: <voter>, vote: "like"|"dislike"|null} + x-skytok-verify → {likes, dislikes, mine}
  //                                      401 verify_required · 400 bad_request (also a vote on oneself)
  // Stored as plikes/<uid> {up: [uids], down: [uids]}; counts are cached 15 s by Cloudflare/the app.
  if (p === "/plike.json" && m === "GET") {
    const uids = [...new Set(String(url.searchParams.get("uids") || "").split(",").filter((x) => UID_RE.test(x)))].slice(0, 50);
    const out = {};
    for (const id of uids) { const d = await readDoc(env, `plikes/${id}`); out[id] = { likes: (d.up || []).length, dislikes: (d.down || []).length }; }
    return new Response(JSON.stringify(out), { headers: { ...JSON_HEADERS, "cache-control": "public, max-age=15" } });
  }
  const pl = p.match(/^\/plike\/(\d{1,30})(\.json)?$/);
  if (pl) {
    const target = pl[1];
    const tally = (d, me) => ({ likes: (d.up || []).length, dislikes: (d.down || []).length,
      mine: me ? ((d.up || []).includes(me) ? "like" : (d.down || []).includes(me) ? "dislike" : null) : null });
    if (pl[2] && m === "GET") {
      const me = url.searchParams.get("me") || "";
      const proven = UID_RE.test(me) && await verifyHash(env, me, request.headers.get("x-skytok-verify"));
      return new Response(JSON.stringify(tally(await readDoc(env, `plikes/${target}`), proven ? me : null)),
        { headers: { ...JSON_HEADERS, "vary": "X-Skytok-Verify", "cache-control": url.searchParams.has("me") ? "private, no-store" : "public, max-age=15" } });
    }
    if (pl[2] || m !== "POST") return json({ error: "method" }, 405);
    const b = await body();
    const me = String(b.uid || "").replace(/\D/g, "");
    if (!UID_RE.test(me) || me === target || ![null, "like", "dislike"].includes(b.vote ?? null)) return json({ error: "bad_request" }, 400);
    if (!(await modProof(request, env, me, b))) return json({ error: "verify_required" }, 401);
    return serialized(async () => {
      const d = await readDoc(env, `plikes/${target}`);
      d.up = (d.up || []).filter((x) => x !== me);
      d.down = (d.down || []).filter((x) => x !== me);
      if (b.vote === "like") d.up.push(me);
      if (b.vote === "dislike") d.down.push(me);
      await env.ACCOUNTS.put(`plikes/${target}`, JSON.stringify(d));
      return json(tally(d, me));
    });
  }

  // reviews
  const rv = p.match(/^\/reviews\/([a-z0-9-]{1,32})(\.json|\/react|\/owner)?$/);
  if (rv) {
    const pid = rv[1];
    const product = (await products(env)).find((x) => x.id === pid);
    if (!product) return json({ error: "no_product" }, 404);
    if (m === "GET" && rv[2] === ".json") {
      const viewer = await session(request, env).catch(() => null);
      return json(await reviewsList(env, pid, viewer ? viewer.user.uid : null));
    }
    if (rv[2] === ".json") return json({ error: "not_found" }, 404);
    const s = await session(request, env);
    if (!s) return json({ error: "login_required" }, 401);
    if (rv[2] === "/react" && m === "POST") {
      const b = await body();
      const target = String(b.uid || "");
      if (!UID_RE.test(target) || ![null, "like", "dislike"].includes(b.vote ?? null)) return json({ error: "bad_request" }, 400);
      // 20.12 (owner, Saved 332425: «пометка „небесному понравилась“ должна появляться, когда я лайк ставлю»): the like of
      // the one whose mark it is — the owner on Sky products, the author on an app from requests — sets the mark; taking
      // the like back (or a dislike) takes it away. The server decides who that is, never the client.
      const docs = await badgeDocs(env);
      const marker = product.community ? String(product.author?.uid || "") : String(docs.badges._owner || "");
      const marks = !!marker && marker === s.user.uid;
      return serialized(async () => {
        const doc = await readDoc(env, `reviews/${pid}`);
        const r = doc[target];
        if (!r) return json({ error: "not_found" }, 404);
        const me = s.user.uid;
        r.likes = (Array.isArray(r.likes) ? r.likes : []).filter((x) => x !== me);
        r.dislikes = (Array.isArray(r.dislikes) ? r.dislikes : []).filter((x) => x !== me);
        if (b.vote === "like") r.likes.push(me);
        if (b.vote === "dislike") r.dislikes.push(me);
        if (marks) r.liked = b.vote === "like";
        await env.ACCOUNTS.put(`reviews/${pid}`, JSON.stringify(doc));
        return json({ ok: true, likes: r.likes.length, dislikes: r.dislikes.length, mine: b.vote ?? null, liked: !!r.liked });
      });
    }
    if (rv[2] === "/owner" && m === "POST") {
      // 19.12 (owner: the author pins comments on their product's page): the owner, or the product's author (the server's
      // catalog says who that is, never the client)
      const docs = await badgeDocs(env);
      if (String(docs.badges._owner || "") !== s.user.uid && String(product.author?.uid || "") !== s.user.uid)
        return json({ error: "forbidden" }, 403);
      const b = await body();
      const target = String(b.uid || "");
      if (!UID_RE.test(target)) return json({ error: "bad_request" }, 400);
      return serialized(async () => {
        const doc = await readDoc(env, `reviews/${pid}`);
        const r = doc[target];
        if (!r) return json({ error: "not_found" }, 404);
        if ("pin" in b) {
          if (b.pin) for (const x of Object.values(doc)) x.pinned = false;   // one pinned review per product
          r.pinned = !!b.pin;
        }
        if ("liked" in b) r.liked = !!b.liked;
        if ("reply" in b) {
          const text = b.reply === null ? "" : cleanText(b.reply, REVIEW_MAX);
          if (text) r.reply = { text, at: new Date().toISOString() }; else delete r.reply;
        }
        await env.ACCOUNTS.put(`reviews/${pid}`, JSON.stringify(doc));
        return json({ ok: true });
      });
    }
    if (rv[2]) return json({ error: "method" }, 405);
    if (m === "POST") {
      const b = await body();
      const stars = Number(b.stars);
      if (!Number.isInteger(stars) || stars < 1 || stars > 5) return json({ error: "bad_stars" }, 400);
      const text = cleanText(b.text, REVIEW_MAX);
      return serialized(async () => {
        const doc = await readDoc(env, `reviews/${pid}`);
        const now = new Date().toISOString();
        const prev = doc[s.user.uid];
        doc[s.user.uid] = prev ? { ...prev, stars, text, edited: now } : { stars, text, at: now };
        await env.ACCOUNTS.put(`reviews/${pid}`, JSON.stringify(doc));
        return json({ ok: true, summary: summary(doc) });
      });
    }
    if (m === "DELETE") {
      const docs = await badgeDocs(env);
      const isOwner = String(docs.badges._owner || "") === s.user.uid;
      const target = url.searchParams.get("uid") || s.user.uid;
      if (target !== s.user.uid && !isOwner) return json({ error: "forbidden" }, 403);
      return serialized(async () => {
        const doc = await readDoc(env, `reviews/${pid}`);
        delete doc[target];
        await env.ACCOUNTS.put(`reviews/${pid}`, JSON.stringify(doc));
        return json({ ok: true, summary: summary(doc) });
      });
    }
    return json({ error: "method" }, 405);
  }

  if (!p.startsWith("/account/")) return json({ error: "not_found" }, 404);
  const sub = p.slice("/account/".length);

  // ---- login ----
  if (sub === "login/start" && m === "POST") {
    const b = await body();
    if (!/^[0-9a-f]{64}$/.test(String(b.h || ""))) return json({ error: "bad_request" }, 400);
    const c = code();
    // 2.1.65: the pin is also the code for a sign-in by hand (login/manual), so it is unique among live sign-ins
    let pin = pin6();
    for (let i = 0; i < 5 && await env.ACCOUNTS.get(`loginpin/${pin}`, "json"); i++) pin = pin6();
    await env.ACCOUNTS.put(`login/${c}`, JSON.stringify({ h: b.h, at: Date.now(), net: await netOf(ip), pin }));
    await env.ACCOUNTS.put(`loginpin/${pin}`, JSON.stringify({ code: c, at: Date.now() }));
    return json({ code: c, expires: LOGIN_TTL / 1000, pin });
  }
  if (sub === "login/confirm" && m === "POST") {
    const b = await body();
    const c = String(b.code || "");
    if (!CODE_RE.test(c)) return json({ error: "bad_code" }, 400);
    return serialized(async () => {
      const rec = await env.ACCOUNTS.get(`login/${c}`, "json");
      if (!rec || Date.now() - rec.at > LOGIN_TTL) return json({ error: "expired" }, 410);
      if (rec.uid) return json({ error: "used" }, 409);
      if (rec.cancel) return json({ error: "cancelled" }, 410);
      const uid = String(b.uid || "").replace(/\D/g, "");
      // 2.1.63 (audit BUG #1: any uid was taken, so 3 requests gave a session of anyone): the account must be proven —
      // the mod shows its verification token (verify.js: a code the account itself left as a comment). No token, no
      // sign-in: the mod asks to verify the account first.
      const vh = await verifyHash(env, uid, b.verify);
      if (!vh) return json({ error: "verify_required" }, 403);
      // 2.1.63 (audit BUG #3): a sign-in started on another network needs SkyStore's pin, typed in the mod.
      if (rec.pin && rec.net && rec.net !== await netOf(ip)) {
        const given = String(b.pin ?? "").replace(/\D/g, "");
        if (given !== rec.pin) {
          rec.pinTries = (rec.pinTries || 0) + (given ? 1 : 0);
          if (rec.pinTries >= PIN_TRIES) { await env.ACCOUNTS.delete(`login/${c}`); return json({ error: "expired" }, 410); }
          await env.ACCOUNTS.put(`login/${c}`, JSON.stringify(rec));
          return json({ error: given ? "bad_pin" : "pin_required", left: PIN_TRIES - rec.pinTries }, 428);
        }
      }
      const u = await profileFrom(b, env, await getUser(env, uid));
      if (!u) return json({ error: "bad_profile" }, 400);
      await putUser(env, u);
      rec.uid = u.uid;
      rec.vh = vh;
      await env.ACCOUNTS.put(`login/${c}`, JSON.stringify(rec));
      return json({ ok: true });
    });
  }
  // 2.1.65 (owner 06.12: «иногда в патчере не привязывается TikTok: патчер даёт код, ты вводишь его в моде» — for when
  // SkyStore cannot open SkyTok, e.g. in LiveContainer): the mod sends the 6-digit code SkyStore shows, with the profile
  // and the verification token. Typing the code is the proof that it is the same person, so no network check.
  //   POST /account/login/manual {pin, uid, handle, nick, avatar?, verify} → {ok}
  //   401 verify_required · 403 bad_pin (counted against the address, server.mjs) · 410 expired · 409 used · 400 bad_profile
  if (sub === "login/manual" && m === "POST") {
    const b = await body();
    const pin = String(b.pin ?? "").replace(/\D/g, "");
    if (pin.length !== 6) return json({ error: "bad_pin" }, 403);
    return serialized(async () => {
      const idx = await env.ACCOUNTS.get(`loginpin/${pin}`, "json");
      const rec = idx ? await env.ACCOUNTS.get(`login/${idx.code}`, "json") : null;
      if (!rec || rec.pin !== pin) return json({ error: "bad_pin" }, 403);
      if (Date.now() - rec.at > LOGIN_TTL) return json({ error: "expired" }, 410);
      if (rec.uid) return json({ error: "used" }, 409);
      if (rec.cancel) return json({ error: "cancelled" }, 410);
      const uid = String(b.uid || "").replace(/\D/g, "");
      const vh = await verifyHash(env, uid, b.verify);
      if (!vh) return json({ error: "verify_required" }, 401);
      const u = await profileFrom(b, env, await getUser(env, uid));
      if (!u) return json({ error: "bad_profile" }, 400);
      await putUser(env, u);
      rec.uid = u.uid;
      rec.vh = vh;
      await env.ACCOUNTS.put(`login/${idx.code}`, JSON.stringify(rec));
      await env.ACCOUNTS.delete(`loginpin/${pin}`);
      return json({ ok: true });
    });
  }
  if (sub === "login/claim" && m === "POST") {
    const b = await body();
    const c = String(b.code || "");
    if (!CODE_RE.test(c) || typeof b.secret !== "string" || b.secret.length < 32 || b.secret.length > 200) return json({ error: "bad_request" }, 400);
    return serialized(async () => {
      const rec = await env.ACCOUNTS.get(`login/${c}`, "json");
      if (!rec || Date.now() - rec.at > LOGIN_TTL) return json({ error: "expired" }, 410);
      if (rec.h !== await sha256(b.secret)) return json({ error: "forbidden" }, 403);
      if (rec.cancel) { await env.ACCOUNTS.delete(`login/${c}`); return json({ error: "cancelled" }, 410); }
      if (!rec.uid) return json({ pending: true, pin: rec.pin || null }, 202);
      await env.ACCOUNTS.delete(`login/${c}`);
      if (rec.pin) await env.ACCOUNTS.delete(`loginpin/${rec.pin}`);
      const u = await getUser(env, rec.uid);
      if (!u || !(await verifyKnown(env, u.uid, rec.vh))) return json({ error: "expired" }, 410);
      const t = code(40).replace(/[^a-z0-9]/g, "");
      await env.ACCOUNTS.put(`sessions/${await sha256(t)}`, JSON.stringify({ uid: u.uid, at: new Date().toISOString(), vh: rec.vh || null }));
      const docs = await badgeDocs(env);
      return json({ session: t, user: privateUser(u, docs), owner: String(docs.badges._owner || "") === u.uid,
                    beta: rec.vh ? roleFor(u.uid, docs) : null, verified: !!rec.vh });
    });
  }
  if (sub === "login/cancel" && m === "POST") {
    const b = await body();
    const c = String(b.code || "");
    if (!CODE_RE.test(c)) return json({ error: "bad_code" }, 400);
    return serialized(async () => {
      const rec = await env.ACCOUNTS.get(`login/${c}`, "json");
      if (rec && !rec.uid && Date.now() - rec.at <= LOGIN_TTL &&
          typeof b.secret === "string" && b.secret.length >= 32 && b.secret.length <= 200 &&
          rec.h === await sha256(b.secret)) {
        rec.cancel = true;
        await env.ACCOUNTS.put(`login/${c}`, JSON.stringify(rec));
        if (rec.pin) await env.ACCOUNTS.delete(`loginpin/${rec.pin}`);
      }
      // Older clients cancel locally by code; do not let an unproven request cancel the stored flow.
      return json({ ok: true });
    });
  }

  // ---- the mod's check in a beta build (2.1.43, owner: «если просто ипа кинут тому, у кого нету саппорта, ничего не
  // заработает»): the account logged in on that phone, proved by its verification token, must have the beta now.
  if (sub === "beta-check" && m === "POST") {
    const b = await body();
    const uid = String(b.uid || "").replace(/\D/g, "");
    const h = await verifyHash(env, uid, request.headers.get("x-skytok-verify"));
    if (!h) return json({ error: "verify_required", reason: "verify_required" }, 401);
    badgeCache.at = 0;
    const role = roleFor(uid, await badgeDocs(env));
    return role ? json({ ok: true, role }) : json({ error: "no_support", reason: "no_support" }, 403);
  }

  // ---- from the mod, no session ----
  if (sub === "refresh" && m === "POST") {
    const b = await body();
    const uid = String(b.uid || "").replace(/\D/g, "");
    if (!(await modProof(request, env, uid, b))) return json({ error: "verify_required" }, 401);
    return serialized(async () => {
      const existing = await getUser(env, uid);
      if (!existing) return json({ error: "no_account" }, 404);
      const u = await profileFrom(b, env, existing);
      if (!u) return json({ error: "bad_profile" }, 400);
      await putUser(env, u);
      return json({ ok: true });
    });
  }
  // 2.1.63 (owner 05.12: «привязываю телеграм через SkyStore, а SkyTok не видит»): the account's own state for the mod —
  // whether it has a SkyStore account, its Telegram (also a hidden one) and whether that Telegram can verify it.
  //   POST /account/status {uid} + x-skytok-verify → {account, tg: {linked, username, hidden, proof} | null}
  if (sub === "status" && m === "POST") {
    const b = await body();
    const uid = String(b.uid || "").replace(/\D/g, "");
    if (!(await modProof(request, env, uid, b))) return json({ error: "verify_required" }, 401);
    const cur = await getUser(env, uid);
    return json({ account: !!cur, tg: cur && cur.tg ? { linked: true, username: cur.tg.username || null, hidden: !!cur.hideTg, proof: !!cur.tg.proof } : null });
  }
  if (sub === "tg/visibility" && m === "POST") {
    const b = await body();
    const uid = String(b.uid || "").replace(/\D/g, "");
    if (!(await modProof(request, env, uid, b))) return json({ error: "verify_required" }, 401);
    return serialized(async () => {
      const u = await getUser(env, uid);
      if (!u) return json({ error: "no_account" }, 404);
      u.hideTg = !!b.hidden;
      await putUser(env, u);
      return json({ ok: true, hidden: u.hideTg });
    });
  }

  // ---- the Telegram bot ----
  if (sub.startsWith("bot/")) {
    if (!local || !tokenOK(request, env)) return json({ error: "forbidden" }, 403);
    // 2.1.61: the bot spends a supporters' chat pass (once): {tg_id} → {uid, handle}; the account must still have the beta.
    const sc = sub.match(/^bot\/sc\/([a-z0-9]{16})$/);
    if (sc && m === "POST") {
      const b = await body();
      return serialized(async () => {
        const rec = await env.ACCOUNTS.get(`sc/${sc[1]}`, "json");
        if (!rec || Date.now() - rec.at > TGLINK_TTL) return json({ error: "expired" }, 410);
        if (rec.tg && rec.tg !== String(b.tg_id || "")) return json({ error: "used" }, 409);
        if (!roleFor(rec.uid, await badgeDocs(env))) return json({ error: "no_beta" }, 403);
        rec.tg = String(b.tg_id || "");
        await env.ACCOUNTS.put(`sc/${sc[1]}`, JSON.stringify(rec));
        return json({ ok: true, uid: rec.uid, handle: rec.handle });
      });
    }
    const lk = sub.match(/^bot\/tglink\/([a-z0-9]{16})$/);
    if (lk) {
      const rec = await env.ACCOUNTS.get(`tglink/${lk[1]}`, "json");
      if (!rec || Date.now() - rec.at > TGLINK_TTL) return json({ error: "expired" }, 410);
      const u = await getUser(env, rec.uid);
      if (!u) return json({ error: "expired" }, 410);
      if (m === "GET") return json({ uid: u.uid, handle: u.handle, nick: u.nick || u.handle });
      if (m !== "POST") return json({ error: "method" }, 405);
      const b = await body();
      const id = String(b.tg_id || "");
      if (!/^\d{1,20}$/.test(id)) return json({ error: "bad_tg" }, 400);
      const uname = String(b.tg_username || "").replace(/^@+/, "").toLowerCase();
      return serialized(async () => {
        const idx = await readDoc(env, "tgindex");
        // The Telegram was linked to another account: it moves here.
        const was = idx[`id:${id}`];
        if (was && was !== u.uid) { const o = await getUser(env, was); if (o) { o.tg = null; await putUser(env, o); } }
        for (const [k, v] of Object.entries(idx)) if (v === u.uid || (was && v === was)) delete idx[k];
        idx[`id:${id}`] = u.uid;
        if (/^[a-z0-9_]{3,40}$/.test(uname)) idx[`u:${uname}`] = u.uid;
        await env.ACCOUNTS.put("tgindex", JSON.stringify(idx));
        u.tg = { id, username: /^[a-z0-9_]{3,40}$/.test(uname) ? String(b.tg_username).replace(/^@+/, "") : null,
                 name: clean(b.tg_name, 64) || null, at: new Date().toISOString(), proof: !!rec.proof };
        await putUser(env, u);
        await env.ACCOUNTS.delete(`tglink/${lk[1]}`);
        return json({ ok: true, uid: u.uid, handle: u.handle });
      });
    }
    if (sub === "bot/unlink" && m === "POST") {
      const b = await body();
      return serialized(async () => {
        const uid = await uidByTg(env, b);
        const u = uid ? await getUser(env, uid) : null;
        if (!u) return json({ error: "not_linked" }, 404);
        await unlinkTg(env, u);
        await putUser(env, u);
        return json({ ok: true, uid: u.uid, handle: u.handle });
      });
    }
    return json({ error: "not_found" }, 404);
  }

  // ---- with a session ----
  const s = await session(request, env);
  if (!s) return json({ error: "login_required" }, 401);
  const u = s.user;
  if (sub === "me" && m === "GET") {
    const docs = await badgeDocs(env);
    const verified = await verifyKnown(env, u.uid, s.rec.vh);
    return json({ user: privateUser(u, docs), owner: String(docs.badges._owner || "") === u.uid,
                  beta: verified ? roleFor(u.uid, docs) : null, verified });
  }
  if (sub === "logout" && m === "POST") { await env.ACCOUNTS.delete(s.key); return json({ ok: true }); }
  if (sub === "settings" && m === "POST") {
    const b = await body();
    return serialized(async () => {
      const cur = await getUser(env, u.uid);
      if ("hideTg" in b) cur.hideTg = !!b.hideTg;
      if ("bio" in b) { const t = cleanText(b.bio, 160); if (t) cur.bio = t; else delete cur.bio; }
      await putUser(env, cur);
      return json({ ok: true, user: privateUser(cur, await badgeDocs(env)) });
    });
  }
  // 2.1.61 (owner 05.12: «чат поддержавших»): a one-time pass for the supporters' Telegram chat, only for an account that
  // has the beta right now (verified, supporter / developer / owner). The bot takes it once, binds it to the Telegram user
  // who sent it and gives that user a join-request link; it approves only that user's request (telegram-bot).
  //   POST /account/support-chat → {url}   403 {error: "no_beta"}
  if (sub === "support-chat" && m === "POST") {
    const docs = await badgeDocs(env);
    const verified = await verifyKnown(env, u.uid, s.rec.vh);
    if (!verified || !roleFor(u.uid, docs)) return json({ error: "no_beta" }, 403);
    const c = code();
    await env.ACCOUNTS.put(`sc/${c}`, JSON.stringify({ uid: u.uid, handle: u.handle, at: Date.now() }));
    return json({ url: `https://t.me/${BOT_USERNAME}?start=sc_${c}`, expires: TGLINK_TTL / 1000 });
  }
  if (sub === "tg/start" && m === "POST") {
    const c = code();
    // 2.1.61: a Telegram linked from a session that proved the TikTok account (verification token) can later verify that
    // account again through the bot (verify.js «tg» way); one linked from an unproven session cannot.
    const proof = await verifyKnown(env, u.uid, s.rec.vh);
    await env.ACCOUNTS.put(`tglink/${c}`, JSON.stringify({ uid: u.uid, at: Date.now(), proof }));
    return json({ url: `https://t.me/${BOT_USERNAME}?start=link_${c}`, expires: TGLINK_TTL / 1000 });
  }
  if (sub === "tg" && m === "DELETE") {
    return serialized(async () => {
      const cur = await getUser(env, u.uid);
      await unlinkTg(env, cur);
      await putUser(env, cur);
      return json({ ok: true });
    });
  }
  return json({ error: "not_found" }, 404);
}
