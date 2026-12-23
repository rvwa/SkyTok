// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyTok Telegram bot (@SkyTok_Robot) — admin panel for the mod's badges, on the VPS next to server.mjs.
//
// Who is an admin
//   • The owner (OWNER_ID, pinned by Telegram user id — a username can change hands) always is.
//   • Anyone else becomes one only with the owner's yes: sending "<badge server token> @own_username" in a private
//     chat with the bot does NOT make an admin — the bot asks the owner (buttons «Выдать» / «Отказать»). The message
//     with the token is deleted at once; failed tries are limited per person and in total.
//   • The owner, in a private chat: «выдать админку @tg_username» (the person must have written to the bot once),
//     «админы» — the list with a «Отозвать» button per admin.
// Cards
//   • Inline mode, anywhere (groups, private chats with anyone): type «@SkyTok_Robot <TikTok id or @username>» and
//     pick the result — the message goes out «via @SkyTok_Robot»: nickname, @username · id, followers · likes ·
//     videos, bio, badges, and one button «⚙️ Значки». Inline mode must be on in @BotFather (/setinline).
//   • «/card <id or @username>» in a chat the bot is in; in the bot's private chat just the id / @username.
//   • Telegram shows a message's buttons to everyone — so the public card carries only «⚙️ Значки», which works
//     for the person who called the card and nobody else; it sends that person the full badge panel in their private
//     chat with the bot (the only place the grant buttons are shown). A grant / removal is announced in the chat of
//     the card for everyone: «@user получил значок саппортера SkyTok от небесного 💖».
// Badges are written to badges.json through the badge server on 127.0.0.1 (WRITE_TOKENS). Privileged grants
// (developer, friend, sweet, custom) are recorded as given by the file's "_owner" uid, the only granter the mod accepts for them.
// TikTok data: the public profile page (tiktok.com/@user, its embedded JSON); a numeric id through
// tiktok.com/share/user/<id>.
//
// Env: TELEGRAM_TOKEN, OWNER_ID (/etc/skytok/telegram-bot.env), WRITE_TOKENS (/etc/skytok/env),
//      BADGES_BASE (default http://127.0.0.1:8787), BADGES_PUBLIC (https://skytok.site), SKYTOK_DATA (/var/lib/skytok).
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { spawn } from "node:child_process";
import dns from "node:dns";
import zlib from "node:zlib";
import { toBeta, CREATOR_FEED } from "../releases-worker/creator.js";

// The VPS's IPv6 route to api.telegram.org / tiktok.com drops now and then («fetch failed» in the log): IPv4 first.
dns.setDefaultResultOrder("ipv4first");

const TOKEN = process.env.TELEGRAM_TOKEN || "";
if (!TOKEN) { console.error("TELEGRAM_TOKEN is not set"); process.exit(1); }
const API = `https://api.telegram.org/bot${TOKEN}`;
const WRITE_TOKENS = String(process.env.WRITE_TOKENS || "").split(",").map((t) => t.trim()).filter(Boolean);
if (!WRITE_TOKENS.length) { console.error("WRITE_TOKENS is not set"); process.exit(1); }
// 2.1.61: the owner's own write token when the server has one (only it may grant the badges that open the beta).
const WT = String(process.env.OWNER_WRITE_TOKEN || "").trim() || WRITE_TOKENS[0];
const OWNER_ID = String(process.env.OWNER_ID || "").trim();
if (!/^\d{5,15}$/.test(OWNER_ID)) { console.error("OWNER_ID is not set"); process.exit(1); }
const BADGES_BASE = process.env.BADGES_BASE || "http://127.0.0.1:8787";
const PUBLIC_BASE = process.env.BADGES_PUBLIC || "https://skytok.site";
const DATA = path.join(process.env.SKYTOK_DATA || "/var/lib/skytok", "telegram-bot");
const UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36";

// Catalog badges in the mod's display order (src/Features/Badges/CLDRegistry.m). "owner" is not offered: there is
// one owner, giving it to another account would only make that account look like the owner.
// 2.1.4 (owner): «Тестер» removed; «Жырный СкайТокер» — a joke badge the owner gives by hand.
const CATALOG = [
  ["developer", "Developer"], ["supporter", "Supporter"], ["old", "Олд"], ["bughunter", "Bug Hunter"],
  ["manager", "Менеджер"], ["helper", "Помощь в разработке"], ["idea", "Фишка-дел"], ["media", "Медийка"],
  ["friend", "Друг"], ["sweet", "Сладость"], ["zhyrny", "Жырный СкайТокер"],
  // 2.1.48 (owner 02.12): промокодеры (also given by a promo code), joke and thanks badges
  ["promocoder", "Промокодер"], ["promocoder_secret", "Секретный промокодер"], ["dolbaeb", "dolbaeb"],
  ["artist", "Рисовальщик"], ["burgerking", "Бургер Кинг"],
  // 2.1.54 (owner 03.12): not a badge, a right: own nick gradient without a badge (the mod never shows it as a badge)
  ["nickgrad", "Свой градиент ника"],
];
// 2.1.7 (owner): «Медийка» — for people who make adverts and videos about SkyTok; any admin gives it.
// Only the owner gives these (the mod accepts them only as the owner's grants); an admin with a token gives the rest.
const OWNER_ONLY = new Set(["developer", "friend", "sweet", "zhyrny"]);
// 20.12: «SkyID» is given by linking a TikTok to SkyID (skyid.mjs), never by hand, so it is named here, not offered
const TITLES = Object.fromEntries([["owner", "Owner"], ["skyid", "SkyID"], ...CATALOG]);
// For the announcement: «получил значок <genitive>».
const GENITIVE = {
  developer: "разработчика", supporter: "саппортера", old: "олда", bughunter: "баг-хантера", tester: "тестера",
  manager: "менеджера", helper: "«Помощь в разработке»", idea: "«Фишка-дел»",
  friend: "«Друг»", sweet: "«Сладость»", zhyrny: "«Жырный СкайТокер»", media: "«Медийка»",
  promocoder: "промокодера", promocoder_secret: "секретного промокодера", dolbaeb: "«dolbaeb»", artist: "«Рисовальщик»",
  burgerking: "«Бургер Кинг»", nickgrad: "права на свой градиент ника",
};
const EMOJI = { skyid: "🆔", developer: "💻", supporter: "💖", old: "⏳", bughunter: "🐞", tester: "🧪", manager: "🛡", helper: "⚙️", idea: "💡", friend: "🤝", sweet: "🍬", zhyrny: "🍔", media: "🎬", promocoder: "🎟", promocoder_secret: "🗝", dolbaeb: "💩", artist: "🎨", burgerking: "🍔" };
const OWNER_LABEL = "небесного";   // «… от небесного» — the owner; other admins set theirs with «подпись …»
const isCustom = (bid) => /^c\d+$/.test(bid);
// 2.1.71 (owner 07.12: «обе вариации ушей — 1 кнопка»): the panel shows one cat-ears button that gives / takes both
// looks (catears + catears2); FRAMES still names each frame for the messages.
const FRAME_SET = { catears: ["catears", "catears2"], catears2: ["catears", "catears2"] };
const FRAME_BUTTONS = [["catears", "Кошачьи ушки (2 вида)"], ["tilkayo", "Тилькайо-коната"], ["lace", "Кружево"], ["patpat", "Pat-Pat"]];
const FRAMES = [["catears", "Кошачьи ушки"], ["catears2", "Ушки · тёмные"], ["tilkayo", "Тилькайо-коната"], ["lace", "Кружево"], ["patpat", "Pat-Pat"]];   // 2.1.61: «кружево»

fs.mkdirSync(DATA, { recursive: true, mode: 0o700 });

// ---------- small helpers ----------
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const esc = (s) => String(s ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const num = (n) => Number(n || 0).toLocaleString("ru-RU").replace(/ | /g, " ");
function plural(n, one, few, many) {
  const a = Math.abs(n) % 100, b = a % 10;
  if (a > 10 && a < 20) return many;
  if (b > 1 && b < 5) return few;
  if (b === 1) return one;
  return many;
}
function sameToken(a, b) {
  const x = Buffer.from(String(a)), y = Buffer.from(String(b));
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}
const tokenOK = (w) => WRITE_TOKENS.some((t) => sameToken(t, w));
const isOwner = (u) => !!u && String(u.id) === OWNER_ID;

// ---------- small JSON stores (atomic writes, owner-only files) ----------
function load(name, fallback) {
  try { return JSON.parse(fs.readFileSync(path.join(DATA, name), "utf8")); } catch { return fallback; }
}
function save(name, obj) {
  const f = path.join(DATA, name), tmp = f + ".tmp";
  fs.writeFileSync(tmp, JSON.stringify(obj, null, 1), { mode: 0o600 });
  fs.renameSync(tmp, f);
}
let admins = load("admins.json", {});        // tg id -> {username, at, by: "owner"|"token"|"approved", label?}
let users = load("users.json", {});          // tg id -> {username, name, at} — whoever wrote to the bot (for «выдать админку @…»)
let requests = load("requests.json", {});    // tg id -> {username, name, at} — waiting for the owner
let sessions = load("sessions.json", {});    // token -> {uid, summoner, pub: null|{inline}|{chat, msg}, news: [], at}

// 2.1.48 (owner 02.12: «бот в тг ни кому не отвечает, кроме @nebeesny»): only the owner is an admin now. admins.json stays
// on disk untouched; everyone else gets silence, except the Sky Patcher Telegram link (/start link_…), which is theirs.
const isAdmin = (u) => isOwner(u);
function rememberUser(u) {
  if (!u || u.is_bot) return;
  const id = String(u.id), name = [u.first_name, u.last_name].filter(Boolean).join(" ");
  const was = users[id], uname = String(u.username || "").toLowerCase();
  if (was && was.username === uname && was.name === name) return;
  users[id] = { username: uname, name, at: Math.floor(Date.now() / 1000) };
  save("users.json", users);
}
function labelOf(id) {
  id = String(id);
  if (admins[id]?.label) return admins[id].label;
  if (id === OWNER_ID) return OWNER_LABEL;
  const un = admins[id]?.username || users[id]?.username;
  return un ? "@" + un : "админа";
}
function newSession(s) {
  const t = crypto.randomBytes(6).toString("base64url");
  sessions[t] = { ...s, news: [], at: Date.now() };
  // keep the store small: a week, at most 800
  const keys = Object.keys(sessions).filter((k) => Date.now() - sessions[k].at < 7 * 864e5);
  sessions = Object.fromEntries(keys.slice(-800).map((k) => [k, sessions[k]]));
  save("sessions.json", sessions);
  return t;
}

// Failed logins: 5 per person per hour, 20 in total per hour (then everyone waits and the owner is told once).
const failed = new Map();
let failedAll = [], ownerWarned = 0;
function loginBlocked(id) {
  const now = Date.now();
  failedAll = failedAll.filter((t) => now - t < 3600e3);
  const mine = (failed.get(id) || []).filter((t) => now - t < 3600e3);
  failed.set(id, mine);
  return mine.length >= 5 || failedAll.length >= 20;
}
function noteFailure(id) {
  const now = Date.now();
  failed.set(id, [...(failed.get(id) || []), now]);
  failedAll.push(now);
  if (failedAll.length >= 20 && now - ownerWarned > 3600e3) {
    ownerWarned = now;
    send(OWNER_ID, "⚠️ За час 20 неудачных попыток войти в админку бота — вход закрыт на час.").catch(() => {});
  }
}

// ---------- Telegram ----------
// A network hiccup («fetch failed») is tried again (3 times, 0.6 / 1.8 s apart); an answer from Telegram is final.
async function retrying(fn, tries = 3) {
  for (let i = 0; ; i++) {
    try { return await fn(); } catch (err) {
      const net = err?.name === "TypeError" || /fetch failed|ECONN|ETIMEDOUT|EAI_AGAIN|socket|terminated/i.test(String(err?.message) + String(err?.cause?.code || ""));
      if (!net || i >= tries - 1) throw err;
      await sleep(600 * (i * 2 + 1));
    }
  }
}
async function tg(method, params = {}) {
  const r = await retrying(() => fetch(`${API}/${method}`, {
    method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(params),
    signal: AbortSignal.timeout(method === "getUpdates" ? 65000 : 20000),
  }), method === "getUpdates" ? 1 : 3);
  const j = await r.json().catch(() => ({}));
  if (!j.ok) throw new Error(`${method}: ${j.description || r.status}`);
  return j.result;
}
const NO_PREVIEW = { link_preview_options: { is_disabled: true } };
const send = (chat_id, text, extra = {}) => tg("sendMessage", { chat_id, text, parse_mode: "HTML", ...NO_PREVIEW, ...extra });
const answer = (cb, text, alert = false) => tg("answerCallbackQuery", { callback_query_id: cb.id, ...(text ? { text, show_alert: alert } : {}) }).catch(() => {});

// ---------- badge server ----------
async function getDoc(name) {
  const r = await retrying(() => fetch(`${BADGES_BASE}/${name}.json`, { headers: { "cache-control": "no-store" } }));
  if (!r.ok) throw new Error(`${name}.json: ${r.status}`);
  return r.json();
}
// 2.1.8: badges.json is written only over the version that was read (If-Match = its hash, from the server's ETag): if
// someone wrote in between, the server answers 412 and the edit is made again on the fresh document.
async function getBadgesTagged() {
  const r = await retrying(() => fetch(`${BADGES_BASE}/badges.json`, { headers: { "cache-control": "no-store" } }));
  if (!r.ok) throw new Error(`badges.json: ${r.status}`);
  return { doc: await r.json(), etag: r.headers.get("etag") || "" };
}
async function putBadges(doc, etag) {
  const r = await retrying(() => fetch(`${BADGES_BASE}/badges.json`, {
    method: "PUT", headers: { "content-type": "application/json", authorization: `Bearer ${WT}`, ...(etag ? { "if-match": etag } : {}) },
    body: JSON.stringify(doc),
  }));
  if (r.status === 412) return false;
  if (!r.ok) throw new Error(`PUT badges.json: ${r.status} ${await r.text().catch(() => "")}`);
  return true;
}
function entryOf(doc, uid) {
  const e = doc[uid] && typeof doc[uid] === "object" ? doc[uid] : {};
  return { ...e, badges: Array.isArray(e.badges) ? [...e.badges] : [], grants: { ...(e.grants || {}) }, custom: { ...(e.custom || {}) },
    frames: Array.isArray(e.frames) ? [...e.frames] : [] };
}
function grantRecord(doc) {
  const owner = String(doc._owner || "");
  const ownerName = (doc[owner] && doc[owner].name) || "nebeesny";
  return { by: owner, byName: ownerName, at: Math.floor(Date.now() / 1000) };
}
async function editEntry(uid, profile, fn) {
  for (let attempt = 0; attempt < 5; attempt++) {
    const { doc, etag } = await getBadgesTagged();
    const e = entryOf(doc, uid);
    if (profile?.uniqueId) e.name = profile.uniqueId.toLowerCase();
    if (profile?.nickname) e.nick = profile.nickname;
    fn(e, doc);
    if (!e.frames?.length) delete e.frames;   // entryOf adds an empty list; badges.json keeps none
    doc[uid] = e;
    if (await putBadges(doc, etag)) return e;
  }
  throw new Error("badges.json keeps changing, try again");
}

// 2.1.7 (owner: «возможность через бота в тг выдавать «рекомендовано»»): the same record the mod's admin panel writes —
// rec.json through the badge server (PUT / DELETE /rec/<uid>, admins' token), shown in the profile as «✅ Рекомендовано».
async function recOf(uid) {
  try { const doc = await getDoc("rec"); return doc && typeof doc[uid] === "object" ? doc[uid] : null; } catch { return null; }
}
async function withRec(e, uid) { e._rec = await recOf(uid); return e; }
async function setRec(uid, on, body) {
  const r = await retrying(() => fetch(`${BADGES_BASE}/rec/${uid}`, {
    method: on ? "PUT" : "DELETE",
    headers: { "content-type": "application/json", authorization: `Bearer ${WT}` },
    ...(on ? { body: JSON.stringify(body) } : {}),
  }));
  if (!r.ok) throw new Error(`${on ? "PUT" : "DELETE"} rec: ${r.status} ${await r.text().catch(() => "")}`);
}

// 2.1.48: where a grant came from, for the admin only (grantlog.json on the badge server; badges.json never shows it).
async function noteGrant(uid, bid, from) {
  const src = from ? `bot:${String(from.username || "owner").replace(/[^A-Za-z0-9_]/g, "").slice(0, 40) || "owner"}` : null;
  await fetch(`${BADGES_BASE}/grantlog/${uid}`, {
    method: "PUT", headers: { "content-type": "application/json", authorization: `Bearer ${WT}` },
    body: JSON.stringify({ bid, src }),
  }).catch((err) => console.error("grantlog:", err.message));
}
// Give Bug Hunter at a level, or raise 1 → 2. Returns {e, changed, lvl}.
async function giveBugHunter(uid, lvl, profile) {
  let changed = false;
  const e = await editEntry(uid, profile, (en, doc) => {
    if (!en.badges.includes("bughunter")) {
      en.badges.push("bughunter");
      en.grants.bughunter = { ...grantRecord(doc), lvl };
      changed = true;
    } else if (lvl === 2 && en.grants.bughunter?.lvl !== 2) {
      en.grants.bughunter = { ...(en.grants.bughunter || grantRecord(doc)), lvl: 2, at: Math.floor(Date.now() / 1000) };
      changed = true;
    }
  });
  return { e, changed, lvl: bhLevel(e) };
}

// ---------- custom badge pictures (as the mod: centre square, 96×96 PNG, Pillow via stdin/stdout) ----------
const PNG_SCRIPT = `
import sys, io
from PIL import Image, ImageOps
Image.MAX_IMAGE_PIXELS = 40_000_000
im = Image.open(io.BytesIO(sys.stdin.buffer.read()))
im = ImageOps.exif_transpose(im).convert("RGBA")
w, h = im.size; s = min(w, h); x, y = (w - s) // 2, (h - s) // 2
im = im.crop((x, y, x + s, y + s)).resize((96, 96), Image.LANCZOS)
o = io.BytesIO(); im.save(o, "PNG", optimize=True); sys.stdout.buffer.write(o.getvalue())
`;
function toBadgePNG(input) {
  return new Promise((resolve, reject) => {
    const p = spawn("python3", ["-I", "-c", PNG_SCRIPT], { stdio: ["pipe", "pipe", "pipe"] });
    const out = [], err = [];
    const timer = setTimeout(() => { p.kill("SIGKILL"); reject(new Error("конвертация картинки зависла")); }, 20000);
    p.stdout.on("data", (d) => out.push(d));
    p.stderr.on("data", (d) => err.push(d));
    p.on("error", (e) => { clearTimeout(timer); reject(e); });
    p.on("close", (code) => {
      clearTimeout(timer);
      const png = Buffer.concat(out);
      if (code === 0 && png.length > 8) resolve(png);
      else reject(new Error("не удалось прочитать картинку" + (err.length ? ": " + Buffer.concat(err).toString().trim().split("\n").pop() : "")));
    });
    p.stdin.end(input);
  });
}
function imageFileOf(msg) {
  if (msg.photo?.length) return msg.photo[msg.photo.length - 1];
  if (msg.document && /^image\//.test(msg.document.mime_type || "")) return msg.document;
  return null;
}
async function setBadgeImage(uid, cid, file) {
  const f = await tg("getFile", { file_id: file.file_id });
  if ((f.file_size || 0) > 10 * 1024 * 1024) throw new Error("картинка больше 10 МБ");
  const r = await fetch(`https://api.telegram.org/file/bot${TOKEN}/${f.file_path}`);
  if (!r.ok) throw new Error(`Telegram не отдал файл (${r.status})`);
  const png = await toBadgePNG(Buffer.from(await r.arrayBuffer()));
  if (png.length > 128 * 1024) throw new Error("картинка после сжатия больше 128 КБ");
  const name = `${cid}-${Math.floor(Date.now() / 1000)}.png`;
  const up = await fetch(`${BADGES_BASE}/img/${name}`, {
    method: "PUT", headers: { "content-type": "image/png", authorization: `Bearer ${WT}` }, body: png,
  });
  if (!up.ok) throw new Error(`сервер не принял картинку (${up.status})`);
  return editEntry(uid, cache.get(uid)?.profile, (en) => {
    if (!en.custom[cid]) throw new Error("этого кастомного значка уже нет");
    en.custom[cid] = { ...en.custom[cid], img: `${PUBLIC_BASE}/img/${name}` };
  });
}

// ---------- TikTok ----------
const cache = new Map();   // uid -> {profile, at}
async function fetchProfile(username) {
  const r = await retrying(() => fetch(`https://www.tiktok.com/@${encodeURIComponent(username)}`, {
    headers: { "user-agent": UA, "accept-language": "ru,en;q=0.8" }, redirect: "follow", signal: AbortSignal.timeout(9000),
  }), 2);
  if (!r.ok) return null;
  const html = await r.text();
  const m = html.match(/<script id="__UNIVERSAL_DATA_FOR_REHYDRATION__"[^>]*>([\s\S]*?)<\/script>/);
  if (!m) return null;
  let d;
  try { d = JSON.parse(m[1]).__DEFAULT_SCOPE__["webapp.user-detail"]; } catch { return null; }
  const u = d?.userInfo?.user, s1 = d?.userInfo?.stats || {}, s2 = d?.userInfo?.statsV2 || {};
  // statsV2 has the exact numbers (strings); stats is rounded («35800» for 35 755 likes).
  const stat = (...keys) => { for (const o of [s2, s1]) for (const k of keys) if (o[k] != null && o[k] !== "") return Number(o[k]) || 0; return 0; };
  if (!u?.id) return null;
  return {
    id: String(u.id), uniqueId: u.uniqueId || username, nickname: u.nickname || u.uniqueId || username,
    signature: /^no bio yet\.?$/i.test(String(u.signature || "").trim()) ? "" : (u.signature || ""),
    avatar: u.avatarThumb || u.avatarMedium || "",
    followers: stat("followerCount"), likes: stat("heartCount", "heart"), videos: stat("videoCount"), stats: true,
  };
}
async function usernameForId(id) {
  try {
    const r = await fetch(`https://www.tiktok.com/share/user/${id}`, { headers: { "user-agent": UA }, redirect: "manual", signal: AbortSignal.timeout(8000) });
    const m = (r.headers.get("location") || "").match(/tiktok\.com\/@([A-Za-z0-9._]+)/);
    if (m) return m[1];
  } catch {}
  for (const name of ["badges", "me"]) {
    try { const d = await getDoc(name); if (d[id]?.name) return d[id].name; } catch {}
  }
  return null;
}
async function resolve(query) {
  const q = String(query || "").trim().replace(/^@/, "");
  if (/^\d{5,25}$/.test(q)) {
    const hit = cache.get(q);
    if (hit && Date.now() - hit.at < 600e3) return { uid: q, profile: hit.profile };
    const name = await usernameForId(q);
    const p = name ? await fetchProfile(name).catch(() => null) : null;
    const profile = p && p.id === q ? p : (name ? { id: q, uniqueId: name, nickname: name, signature: "", stats: false } : null);
    cache.set(q, { profile, at: Date.now() });
    return { uid: q, profile };
  }
  if (/^[A-Za-z0-9._]{2,40}$/.test(q)) {
    for (const [uid, v] of cache) if (Date.now() - v.at < 600e3 && v.profile?.uniqueId?.toLowerCase() === q.toLowerCase()) return { uid, profile: v.profile };
    const p = await fetchProfile(q).catch(() => null);
    if (!p) return { uid: null, profile: null, notFound: q };
    cache.set(p.id, { profile: p, at: Date.now() });
    return { uid: p.id, profile: p };
  }
  return { uid: null, profile: null, bad: true };
}

// ---------- cards ----------
const bhLevel = (e) => (e.grants?.bughunter?.lvl === 2 ? 2 : 1);
function badgeName(bid, e) {
  if (bid === "bughunter") return `Bug Hunter ${bhLevel(e)}`;
  return isCustom(bid) ? `«${e.custom[bid]?.title || bid}»` : (TITLES[bid] || bid);
}
function cardText(uid, p, e) {
  const lines = [`<b>${esc(p?.nickname || e.nick || e.name || "Аккаунт TikTok")}</b>`];
  const handle = p?.uniqueId || e.name;
  lines.push(`${handle ? `@${esc(handle)} · ` : ""}<code>${esc(uid)}</code>`);
  if (p?.stats) {
    lines.push(`${num(p.followers)} ${plural(p.followers, "подписчик", "подписчика", "подписчиков")} · ` +
      `${num(p.likes)} ${plural(p.likes, "лайк", "лайка", "лайков")} · ${num(p.videos)} видео`);
  } else lines.push("<i>Статистика недоступна</i>");
  if (p?.signature) lines.push("", esc(p.signature));
  const names = e.badges.map((b) => esc(badgeName(b, e)));
  lines.push("", names.length ? `Значки: ${names.join(", ")}` : "Значков нет.");
  if (e._rec) lines.push(`${e._rec.kind === "bad" ? "⛔ Не рекомендовано" : "✅ Рекомендовано"}${e._rec.reason ? `: «${esc(e._rec.reason)}»` : ""}`);
  return lines.join("\n");
}
async function profileFor(uid) { return cache.get(uid)?.profile ?? (await resolve(uid)).profile; }
const publicKeyboard = (summoner, uid) => ({ inline_keyboard: [[{ text: "⚙️ Значки", callback_data: `m:${summoner}:${uid}` }]] });

// ---------- the badge panel, in the chat of the card ----------
// Telegram has no «only you see this» messages for bots: the panel is an ordinary message in the same chat, marked
// for its owner; its buttons work only for the person who called the card (everyone else gets «не для тебя»), and
// «✅ Готово» deletes it. Where the bot cannot post (an inline card in a chat the bot is not in), the card itself turns
// into the panel until «Готово». Grants are announced as separate messages wherever the bot can post.
//
// session token -> {uid, summoner, chat|null, panel: msg id|null, card: {chat,msg}|{inline}|null, inlinePanel: bool, news:[], at}
function who(id) {
  const un = users[String(id)]?.username || admins[String(id)]?.username;
  return un ? "@" + esc(un) : "вызвавшего";
}
function panelText(s, p, e, token) {
  const st = token && pendingFor(token);
  return `🔒 <b>Панель значков</b> · кнопки работают только у ${who(s.summoner)}\n\n` + cardText(s.uid, p, e) +
    (st?.inPanel ? "\n\n" + stepText(st) : "");
}
function panelKeyboard(token, e) {
  const st = pendingFor(token);
  if (st?.choose) return { inline_keyboard: [
    [{ text: "📦 Пустой — настроит сам(а)", callback_data: `ce:${token}` }],
    [{ text: "✏️ Настроить сейчас", callback_data: `cn:${token}` }],
    [{ text: "↩️ Назад", callback_data: `q:${token}` }],
  ] };
  if (st?.inPanel) return { inline_keyboard: [
    ...(st.step === "title" ? [] : [[{ text: st.step === "desc" ? "⏭ Без описания" : "⏭ Без картинки", callback_data: `x:${token}` }]]),
    [{ text: "✖️ Отмена", callback_data: `q:${token}` }],
  ] };
  const rows = [], have = new Set(e.badges);
  const btns = CATALOG.filter(([bid]) => bid !== "bughunter")
    .map(([bid, title]) => ({ text: `${have.has(bid) ? "✅" : "▫️"} ${title}`, callback_data: `g:${token}:${bid}` }));
  for (let i = 0; i < btns.length; i += 2) rows.push(btns.slice(i, i + 2));
  // 2.1.48 (owner 02.12): Bug Hunter has two levels; a first level can only be raised, never lowered (tap ✅ takes it off).
  if (!have.has("bughunter")) rows.push([{ text: "▫️ Bug Hunter 1", callback_data: `bh:${token}:1` }, { text: "▫️ Bug Hunter 2", callback_data: `bh:${token}:2` }]);
  else if (bhLevel(e) === 1) rows.push([{ text: "✅ Bug Hunter 1", callback_data: `g:${token}:bughunter` }, { text: "⬆️ До 2 уровня", callback_data: `bh:${token}:2` }]);
  else rows.push([{ text: "✅ Bug Hunter 2", callback_data: `g:${token}:bughunter` }]);
  for (const bid of e.badges.filter(isCustom)) {
    const t = String(e.custom[bid]?.title || bid).slice(0, 22);
    rows.push([{ text: `✅ «${t}»`, callback_data: `g:${token}:${bid}` },
      { text: e.custom[bid]?.img ? "🖼 Сменить картинку" : "🖼 Картинка", callback_data: `p:${token}:${bid}` }]);
  }
  // 2.1.17 (owner: «убери возможность отдельно выдавать рамку «Ангельское свечение», она идёт в комплект бейджу
  // Саппортера»; «добавь «не рекомендовано»»): no frame button any more; recommended / not recommended side by side.
  // 2.1.49 (owner 02.12, photos 13/14): frames the owner gives, kept in badges.json "frames" (the mod reads them there).
  const fr = new Set(e.frames);
  const frameButtons = FRAME_BUTTONS.map(([id, title]) => ({ text: `${(FRAME_SET[id] || [id]).some((x) => fr.has(x)) ? "✅" : "▫️"} 🖼 ${title}`, callback_data: `fm:${token}:${id}` }));
  for (let i = 0; i < frameButtons.length; i += 2) rows.push(frameButtons.slice(i, i + 2));
  const bad = e._rec && e._rec.kind === "bad";
  rows.push([{ text: `${e._rec && !bad ? "✅" : "▫️"} 👍 Рекомендовано`, callback_data: `rc:${token}` },
    { text: `${bad ? "✅" : "▫️"} ⛔ Не рекомендовано`, callback_data: `nr:${token}` }]);
  rows.push([{ text: "➕ Кастомный значок", callback_data: `c:${token}` }, { text: "🔄 Обновить", callback_data: `r:${token}` }]);
  rows.push([{ text: "✅ Готово", callback_data: `d:${token}` }]);
  return { inline_keyboard: rows };
}
const cardTarget = (c) => c?.inline ? { inline_message_id: c.inline } : c ? { chat_id: c.chat, message_id: c.msg } : null;
const newsText = (s) => (s.inlinePanel && s.news?.length ? "\n\n" + s.news.join("\n") : "");

async function drawPanel(s, token, e) {
  const p = await profileFor(s.uid);
  if (!e) e = entryOf(await getDoc("badges"), s.uid);
  if (!("_rec" in e)) await withRec(e, s.uid);
  const target = s.inlinePanel ? cardTarget(s.card) : { chat_id: s.chat, message_id: s.panel };
  if (!target) return;
  await tg("editMessageText", { ...target, text: panelText(s, p, e, token), parse_mode: "HTML", ...NO_PREVIEW, reply_markup: panelKeyboard(token, e) })
    .catch((err) => { if (!/not modified/.test(err.message)) throw err; });
}
// The public card shows the badges as they are now (and, only where the bot cannot post, the latest grants).
async function drawCard(s, e) {
  const t = cardTarget(s.card);
  if (!t) return;
  const p = await profileFor(s.uid);
  if (!e) e = entryOf(await getDoc("badges"), s.uid);
  if (!("_rec" in e)) await withRec(e, s.uid);
  await tg("editMessageText", { ...t, text: cardText(s.uid, p, e) + newsText(s), parse_mode: "HTML", ...NO_PREVIEW,
    reply_markup: publicKeyboard(s.summoner, s.uid) }).catch((err) => { if (!/not modified/.test(err.message)) console.error("card:", err.message); });
}
async function openPanel(chat, replyTo, s) {
  const token = newSession(s);
  const sess = sessions[token];
  if (sess.inlinePanel) { await drawPanel(sess, token); return token; }
  const p = await profileFor(sess.uid);
  const e = await withRec(entryOf(await getDoc("badges"), sess.uid), sess.uid);
  const m = await send(chat, panelText(sess, p, e), { reply_markup: panelKeyboard(token, e),
    ...(replyTo ? { reply_parameters: { message_id: replyTo, allow_sending_without_reply: true } } : {}) });
  sess.panel = m.message_id;
  save("sessions.json", sessions);
  return token;
}
async function closePanel(token) {
  const s = sessions[token];
  if (!s) return;
  if (s.inlinePanel) await drawCard(s);                                           // the card comes back
  else if (s.chat && s.panel) await tg("deleteMessage", { chat_id: s.chat, message_id: s.panel }).catch(() => {});
  dropPending(token);
  delete sessions[token];
  save("sessions.json", sessions);
}

// «@user получил значок саппортера SkyTok от небесного 💖» — its own message in the chat; where the bot cannot post,
// the line goes into the (inline) card.
async function announce(s, line) {
  if (s.chat) { await send(s.chat, line).catch((err) => console.error("announce:", err.message)); return; }
  s.news = [...(s.news || []), line].slice(-3);
  save("sessions.json", sessions);
}
function grantLine(s, uid, e, bid, added, profile) {
  const name = profile?.uniqueId || e.name;
  const whoTT = name ? `@${esc(name)}` : `<code>${esc(uid)}</code>`;
  const what = isCustom(bid) ? `«${esc(e.custom[bid]?.title || "кастомный")}»` : esc(GENITIVE[bid] || TITLES[bid] || bid);
  const emoji = isCustom(bid) ? "✨" : (EMOJI[bid] || "🎉");
  return added ? `${whoTT} получил значок ${what} SkyTok от ${esc(labelOf(s.summoner))} ${emoji}`
               : `${whoTT} больше не носит значок ${what} SkyTok`;
}

// Cards sent «via @SkyTok_Robot» into chats the bot is in arrive here as ordinary messages: remember their chat, so
// the panel and the announcements of that card can go into the same chat.
const viaCards = new Map();   // `${summoner}:${uid}` -> {chat, msg, at}
function noteViaCard(msg) {
  for (const row of msg.reply_markup?.inline_keyboard || [])
    for (const btn of row) {
      const m = String(btn.callback_data || "").match(/^m:(\d+):(\d+)$/);
      if (m) viaCards.set(`${m[1]}:${m[2]}`, { chat: msg.chat.id, msg: msg.message_id, at: Date.now() });
    }
  for (const [k, v] of viaCards) if (Date.now() - v.at > 6 * 3600e3) viaCards.delete(k);
}

// ---------- custom badge dialog ----------
// «➕ Кастомный значок» turns the panel into a choice: an EMPTY custom badge (the person names it and picks the picture
// in SkyTok themselves — the mod lets the wearer edit it later), or «настроить сейчас». Set up now, the panel itself
// shows each step (name → description → picture); the admin just sends it into the chat and the bot deletes that
// message the moment it arrives, so nothing of it stays in the chat (Telegram cannot hide a message from the other
// members — deleting it at once is the closest; in a group the bot needs the «delete messages» right for this).
// Where the panel is the inline card (the bot is not in that chat), the questions go to the private chat with the bot.
const pending = new Map();   // `${chat}:${user}` -> {token, chat, user, step: title|desc|img, choose?, inPanel, title?, desc?, at, cleanup:[msg ids]}
function pendingFor(token) { for (const v of pending.values()) if (v.token === token) return v; return null; }
function stepText(st) {
  const done = [st.title && `название «${esc(st.title)}»`, st.desc && `описание «${esc(st.desc.slice(0, 60))}»`].filter(Boolean).join(", ");
  const head = `✏️ <b>Новый кастомный значок</b>${done ? ` — ${done}` : ""}\n`;
  if (st.step === "title") return head + "Шаг 1/3: отправь в этот чат <b>название</b> (до 32 символов). Сообщение бот сразу удалит.";
  if (st.step === "desc") return head + "Шаг 2/3: отправь <b>описание</b> (до 200 символов) — или «⏭ Без описания».";
  return head + "Шаг 3/3: отправь <b>фото</b> (обрежу по центру до квадрата) — или «⏭ Без картинки».";
}
function deletePrompt(st) {
  for (const id of st.cleanup || []) tg("deleteMessage", { chat_id: st.chat, message_id: id }).catch(() => {});
  st.cleanup = [];
}
async function ask(st, userId, text) {
  const body = st.chat < 0 ? `${who(userId)}, ${text}` : text.charAt(0).toUpperCase() + text.slice(1);
  const m = await send(st.chat, body, { reply_markup: { force_reply: true, selective: true } });
  st.promptId = m.message_id;
  st.cleanup = [...(st.cleanup || []), m.message_id];
  st.at = Date.now();
  pending.set(`${st.chat}:${userId}`, st);
}
function dropPending(token) { for (const [k, v] of pending) if (v.token === token) { pending.delete(k); deletePrompt(v); } }
// The «➕» button: the choice, shown in the panel.
async function startCustom(token, userId) {
  const s = sessions[token];
  dropPending(token);
  const chat = s.chat && !s.inlinePanel ? s.chat : userId;
  pending.set(`${chat}:${userId}`, { token, chat, user: userId, step: "title", choose: true, inPanel: chat === s.chat, at: Date.now(), cleanup: [] });
  await drawPanel(s, token);
}
// «📦 Пустой»: created at once with a placeholder name; the wearer sets it up in SkyTok.
async function createCustom(s, token, { title, desc }) {
  const cid = `c${Date.now()}`;
  const profile = cache.get(s.uid)?.profile;
  const e = await editEntry(s.uid, profile, (en, doc) => {
    en.custom[cid] = { title, desc };
    if (!en.badges.includes(cid)) en.badges.push(cid);
    en.grants[cid] = grantRecord(doc);
  });
  console.log(`custom ${cid} -> ${s.uid} by tg ${s.summoner}`);
  await announce(s, grantLine(s, s.uid, e, cid, true, profile));
  return { cid, e };
}
// «✏️ Настроить сейчас»: the steps, in the panel (or in private when the panel is an inline card).
async function beginSetup(token, userId) {
  const s = sessions[token], st = pendingFor(token);
  if (!st) return;
  st.choose = false; st.at = Date.now();
  if (st.inPanel) return drawPanel(s, token);
  const p = cache.get(s.uid)?.profile;
  await ask(st, userId, `название кастомного значка для ${p?.uniqueId ? "@" + esc(p.uniqueId) : "<code>" + s.uid + "</code>"} (до 32 символов).`);
}
// The last step done (or skipped): the badge is created with everything at once.
async function finishSetup(st, file) {
  const s = sessions[st.token];
  pending.delete(`${st.chat}:${st.user}`);
  deletePrompt(st);
  let { cid, e } = await createCustom(s, st.token, { title: st.title, desc: st.desc || "" });
  if (file) {
    tg("sendChatAction", { chat_id: st.chat, action: "upload_photo" }).catch(() => {});
    e = await setBadgeImage(s.uid, cid, file).catch((err) => { console.error("custom img:", err.message); return e; });
  }
  await drawPanel(s, st.token, e).catch(() => {});
  if (!s.inlinePanel) await drawCard(s, e);
  if (!st.inPanel) send(st.chat, `Готово: значок «${esc(st.title)}» выдан.`).catch(() => {});
}
async function nextStep(st, msg) {
  if (st.step === "desc") {
    st.step = "img"; st.at = Date.now();
    if (st.inPanel) return drawPanel(sessions[st.token], st.token);
    return ask(st, msg?.from?.id ?? st.user, `фото для значка «${esc(st.title)}» (обрежу по центру до квадрата). «-» — без картинки.`);
  }
  if (st.step === "img") return finishSetup(st, null);
}
// Picture of an EXISTING custom badge («🖼 Картинка» in the panel): the old reply-to-question way.
async function askImage(token, userId, cid, title, chat) {
  await ask({ token, chat, user: userId, step: "img", cid, title, existing: true }, userId,
    `пришли фото для значка «${esc(title)}» ответом на это сообщение (обрежу по центру до квадрата). «-» — без картинки.`);
}
async function continueCustom(msg) {
  const key = `${msg.chat.id}:${msg.from.id}`, st = pending.get(key);
  if (!st || st.choose) return false;
  const s = sessions[st.token];
  if (!s || Date.now() - st.at > 600e3) { pending.delete(key); return false; }
  const priv = msg.chat.type === "private";
  // In a group: the panel steps take any message of the admin; the old questions only replies to them.
  if (!priv && !st.inPanel && msg.reply_to_message?.message_id !== st.promptId) return false;
  const text = String(msg.text || msg.caption || "").trim();
  const file = imageFileOf(msg);
  if (text.startsWith("/")) return false;
  // Gone from the chat at once (needs the delete right in a group; in private the bot may always delete).
  tg("deleteMessage", { chat_id: msg.chat.id, message_id: msg.message_id }).catch(() => { st.cleanup.push(msg.message_id); });
  if (st.step === "rec" || st.step === "notrec") {   // 2.1.7: the reason of a recommendation («-» — without one); 2.1.17: or of «не рекомендовано»
    if (!text) return true;
    pending.delete(key);
    deletePrompt(st);
    const bad = st.step === "notrec";
    const reason = text === "-" ? "" : text.slice(0, 140);
    const doc = await getDoc("badges");
    const owner = isOwner(msg.from);
    await setRec(s.uid, true, { reason, kind: bad ? "bad" : "good", byName: owner ? grantRecord(doc).byName : labelOf(msg.from.id), by: owner ? grantRecord(doc).by : "" });
    console.log(`+${bad ? "notrec" : "rec"} -> ${s.uid} by tg ${msg.from.id}`);
    const profile = cache.get(s.uid)?.profile;
    const e = await withRec(entryOf(doc, s.uid), s.uid);
    const name = profile?.uniqueId || e.name;
    await announce(s, bad ? `${name ? `@${esc(name)}` : `<code>${esc(s.uid)}</code>`} отмечен в SkyTok как не рекомендуемый ⛔`
                          : `${name ? `@${esc(name)}` : `<code>${esc(s.uid)}</code>`} теперь рекомендован в SkyTok от ${esc(labelOf(s.summoner))} ✅`);
    await drawPanel(s, st.token, e).catch(() => {});
    if (!s.inlinePanel) await drawCard(s, e);
    return true;
  }
  if (st.existing) {   // a picture for a badge that already exists
    if (!file && text !== "-") return true;
    pending.delete(key);
    if (file) {
      tg("sendChatAction", { chat_id: msg.chat.id, action: "upload_photo" }).catch(() => {});
      const e = await setBadgeImage(s.uid, st.cid, file);
      await drawPanel(s, st.token, e).catch(() => {});
      if (!s.inlinePanel) await drawCard(s, e);
    }
    deletePrompt(st);
    return true;
  }
  if (st.step === "img") {
    if (file) return finishSetup(st, file).then(() => true);
    if (text === "-") return finishSetup(st, null).then(() => true);
    return true;   // waiting for a photo
  }
  if (!text) return true;
  if (st.step === "title") {
    st.title = text.slice(0, 32);
    st.step = "desc"; st.at = Date.now();
    if (st.inPanel) await drawPanel(s, st.token);
    else await ask(st, msg.from.id, `описание значка «${esc(st.title)}» (или «-», чтобы без описания).`);
    return true;
  }
  st.desc = text === "-" ? "" : text.slice(0, 200);
  await nextStep(st, msg);
  return true;
}

// ---------- admins: login with the owner's approval, owner commands ----------
async function handleLogin(msg, text) {
  const words = text.split(/\s+/).filter(Boolean);
  const userWord = words.find((w) => w.startsWith("@"));
  const tokenWords = words.filter((w) => !w.startsWith("@"));
  if (!userWord || !tokenWords.length) return send(msg.chat.id, "Чтобы попросить доступ к админке, пришли одним сообщением: <code>токен @свой_юзернейм</code>.");
  const id = String(msg.from.id);
  if (loginBlocked(id)) return send(msg.chat.id, "Слишком много попыток. Попробуй через час.");
  tg("deleteMessage", { chat_id: msg.chat.id, message_id: msg.message_id }).catch(() => {});   // the token must not stay in the chat
  const real = String(msg.from.username || "").toLowerCase();
  if (!real) return send(msg.chat.id, "Нужен юзернейм в Telegram — задай его в настройках и попробуй снова.");
  if (!tokenWords.some(tokenOK) || userWord.slice(1).toLowerCase() !== real) {
    noteFailure(id);
    console.log(`login refused for tg ${id} (@${real})`);
    return send(msg.chat.id, "Не подошло: неверный токен или юзернейм.");
  }
  if (isAdmin(msg.from)) return send(msg.chat.id, "Ты уже админ.");
  if (requests[id]) return send(msg.chat.id, "Запрос уже у владельца — дождись ответа.");
  requests[id] = { username: real, name: users[id]?.name || "", at: Math.floor(Date.now() / 1000) };
  save("requests.json", requests);
  console.log(`admin request: tg ${id} (@${real})`);
  await send(OWNER_ID, `🔐 @${esc(real)} (${esc(requests[id].name || "без имени")}, id <code>${id}</code>) ввёл верный токен сервера значков. Выдать ему админку бота?`,
    { reply_markup: { inline_keyboard: [[{ text: "✅ Выдать", callback_data: `ap:${id}` }, { text: "❌ Отказать", callback_data: `dn:${id}` }]] } });
  return send(msg.chat.id, "Токен верный. Запрос отправлен владельцу — когда он ответит, бот напишет.");
}
// 21.12 (owner: «одобрение устройств админки через Telegram»): the phones allowed into the mod's admin (server
// admin-device.mjs). The code for a new one comes as server news; here they are listed and a lost one is struck off.
async function adminDevicesView() {
  let list = [];
  try {
    const r = await fetch(`${BADGES_BASE}/mod/admin/devices.json`, { headers: { authorization: `Bearer ${WT}` } });
    if (!r.ok) throw new Error(String(r.status));
    list = (await r.json()).devices || [];
  } catch (err) { return { text: `Не получилось загрузить устройства: ${esc(err.message)}.` }; }
  const when = (t) => (t ? new Date(t * 1000 + 3 * 3600_000).toISOString().slice(0, 16).replace("T", " ") : "—");
  if (!list.length) return { text: "🔐 Устройств админки нет. Новое просит код при первом входе в админку мода." };
  const lines = ["🔐 <b>Устройства админки</b>", ""];
  for (const d of list) lines.push(`${d.approved ? "✅" : "⏳"} ${esc(d.name)} <code>${d.id.slice(0, 6)}</code> · последний раз ${when(d.last)} (МСК)`);
  return { text: lines.join("\n"), markup: { inline_keyboard: list.map((d) => [{ text: `Отключить «${d.name}»`.slice(0, 60), callback_data: `ad:${d.id}` }]) } };
}
function adminsListMarkup() {
  const rows = [];
  for (const [id, a] of Object.entries(admins)) {
    if (id === OWNER_ID) continue;
    rows.push([{ text: `Отозвать @${a.username || id}`, callback_data: `rv:${id}` }]);
  }
  return { inline_keyboard: rows };
}
function adminsListText() {
  const how = { owner: "выдал владелец", approved: "по токену, одобрил владелец", token: "по токену" };
  const lines = [`👑 Владелец: ${esc(users[OWNER_ID]?.username ? "@" + users[OWNER_ID].username : OWNER_ID)}`];
  const rest = Object.entries(admins).filter(([id]) => id !== OWNER_ID);
  if (!rest.length) lines.push("", "Других админов нет.");
  for (const [id, a] of rest) {
    const at = a.at ? new Date(a.at * 1000).toLocaleDateString("ru-RU") : "?";
    lines.push(`• @${esc(a.username || "?")} — id <code>${id}</code>, с ${at}, ${how[a.by] || a.by || "?"}`);
  }
  return lines.join("\n");
}
async function grantAdminByUsername(msg, uname) {
  uname = uname.replace(/^@/, "").toLowerCase();
  if (!/^[a-z0-9_]{4,32}$/.test(uname)) return send(msg.chat.id, "Напиши так: <code>выдать админку @юзернейм</code>");
  const id = Object.keys(users).find((k) => users[k].username === uname);
  if (!id) return send(msg.chat.id, `Не знаю @${esc(uname)}: пусть сначала напишет боту /start (Telegram не даёт боту найти человека по юзернейму).`);
  if (isAdmin({ id })) return send(msg.chat.id, `@${esc(uname)} уже админ.`);
  admins[id] = { username: uname, at: Math.floor(Date.now() / 1000), by: "owner" };
  delete requests[id];
  save("admins.json", admins); save("requests.json", requests);
  console.log(`admin granted by owner: tg ${id} (@${uname})`);
  send(id, "Владелец выдал тебе админку SkyTok-бота. /start — как пользоваться.").catch(() => {});
  return send(msg.chat.id, `Готово: @${esc(uname)} теперь админ.`);
}

// ---------- updates ----------
let botName = "", botId = 0;
const HELP_ADMIN = () => "Админ-панель открыта.\n" +
  `• В любом чате, даже в личке с кем-то: напиши <code>@${esc(botName)} ID или @юзернейм</code> и выбери карточку — она уйдёт «с помощью @${esc(botName)}». ` +
  "Под ней «⚙️ Значки»: работает только у тебя и открывает панель прямо в этом чате (кнопки — только твои), «✅ Готово» её убирает. " +
  "Выдача и снятие значка объявляются в чате отдельным сообщением. Если бота нет в том чате, панелью на время становится сама карточка.\n" +
  "• Здесь можно просто прислать ID или @юзернейм TikTok.\n" +
  "• <code>подпись текст</code> — как тебя назвать в объявлениях («… от небесного»).\n" +
  "/logout — выйти.";
const HELP_OWNER = () => HELP_ADMIN() + "\n\nВладельцу:" +
  "\n• <code>донаты</code>: сводка донатов ЮMoney (сегодня, 7 и 30 дней, всё время) и сумма к выводу; <code>выведено 1500</code> отметить вывод, <code>звёзды 100 [@ник]</code> отметить донат звёздами" +
  "\n• <code>/unlink @юзернейм</code>: отвязать его Telegram от аккаунта SkyStore" +
  "\n• <code>шрифт @ник lilita</code> (через запятую или «все»): шрифт ника без значка саппорта; <code>шрифт @ник -</code> снять" +
  "\n• <code>баг-хантер 1 @ник</code> или <code>баг-хантер 2 @ник</code>: выдать Bug Hunter (1 → 2 только повышает)" +
  "\n• <code>промокод</code> без слов: форма кнопками (награды, активации, срок, шаблоны)." +
  "\n• <code>промокод значки [кол-во|∞] [7д|12ч] [обычный|секретный|без] [заметка]</code>: новый код XXXX-XXXX-XXXX. " +
  "Значки через запятую (<code>supporter,nickgrad</code>, шрифты: <code>font:all</code> или <code>font:lilita</code>, «-»: без значков, тогда укажи «обычный» или «секретный»). По умолчанию: 1 активация, без срока, без значка промокодера." +
  "\n  Пример: <code>промокод supporter 10 7д секретный розыгрыш в тгк</code>" +
  "\n• <code>фейк скример [кол-во] [7д]</code> или <code>фейк текст …</code> (можно фото с этой подписью) или видео с подписью <code>фейк видео [кол-во] [7д] [текст]</code>: код, который ничего не выдаёт. Видео ещё кнопкой «🎬 Фейк-видео» в форме «промокод»" + ECON_HELP +
  "\n• <code>промокоды</code>: список; <code>промокод XXXX-XXXX-XXXX</code>: статистика, кто активировал, отзыв." +
  "\nБот отвечает только владельцу.";

// ---------- 2.1.48 (owner 02.12): Bug Hunter by text, promo codes ----------
async function bugHunterByText(msg, lvl, query) {
  const { uid, profile, notFound, bad } = await resolve(query);
  if (bad) return send(msg.chat.id, "Пришли ID аккаунта TikTok или @юзернейм.");
  if (!uid) return send(msg.chat.id, `Не нашёл @${esc(notFound)} в TikTok.`);
  const { e, changed, lvl: now } = await giveBugHunter(uid, lvl, profile);
  const name = profile?.uniqueId || e.name;
  if (!changed) return send(msg.chat.id, `У @${esc(name || uid)} уже Bug Hunter ${now}. Понизить нельзя: сними значок в панели и выдай заново.`);
  await noteGrant(uid, "bughunter", msg.from);
  console.log(`bughunter ${now} -> ${uid} by tg ${msg.from.id} (text)`);
  return send(msg.chat.id, `🐞 @${esc(name || uid)}: Bug Hunter ${now}.`);
}
// 2.1.71 (owner 07.12: «выдавать шрифт ботом»): «шрифт @ник lilita» (or several ids with commas, «все»), «шрифт @ник -»
// takes them all. Fonts go to the entry's "fonts" in badges.json, the same list promo codes fill (worker.js mayFont).
const FONT_IDS = ["googlesans", "lilita", "minecraft", "sfexpanded", "lobster", "mono", "poster", "russo"];
async function fontByText(msg, query, what) {
  const { uid, profile, notFound, bad } = await resolve(query);
  if (bad) return send(msg.chat.id, "Пришли ID аккаунта TikTok или @юзернейм.");
  if (!uid) return send(msg.chat.id, `Не нашёл @${esc(notFound)} в TikTok.`);
  const w = what.toLowerCase();
  const take = w === "-" || w === "снять";
  const ids = /^(все|all)$/.test(w) ? FONT_IDS : w.split(",").map((x) => x.trim()).filter(Boolean);
  if (!take && (!ids.length || ids.some((x) => !FONT_IDS.includes(x))))
    return send(msg.chat.id, `Шрифты: <code>${FONT_IDS.join(", ")}</code> или «все». Снять все: <code>шрифт @ник -</code>.`);
  const e = await editEntry(uid, profile, (en) => {
    en.fonts = take ? [] : [...new Set([...(Array.isArray(en.fonts) ? en.fonts : []), ...ids])];
    if (!en.fonts.length) delete en.fonts;
  });
  const name = profile?.uniqueId || e.name;
  console.log(`fonts ${take ? "-" : ids.join(",")} -> ${uid} by tg ${msg.from.id}`);
  return send(msg.chat.id, take ? `🔤 @${esc(name || uid)}: шрифты ника сняты.` : `🔤 @${esc(name || uid)}: шрифты ника ${esc((e.fonts || []).join(", "))}.`);
}
async function badgesApi(method, pathname, body) {
  const r = await fetch(`${BADGES_BASE}${pathname}`, {
    method, headers: { "content-type": "application/json", authorization: `Bearer ${WT}`, "cache-control": "no-store" },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  const data = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(data.error || `HTTP ${r.status}`);
  return data;
}
const PROMO_KIND = { "обычный": "promocoder", "секретный": "promocoder_secret", "без": null };
const dateRu = (t) => new Date(t * 1000).toLocaleString("ru-RU", { timeZone: "Europe/Moscow", day: "2-digit", month: "2-digit", hour: "2-digit", minute: "2-digit" });
function promoBadgesText(p) {
  if (p.fake) return p.fake.kind === "screamer" ? "фейк: скример"
    : p.fake.kind === "video" ? `фейк: видео${p.fake.text ? ` «${String(p.fake.text).slice(0, 60)}»` : ""}`
    : `фейк: текст «${String(p.fake.text || "").slice(0, 60)}»`;
  const t = (b) => b.startsWith("frame:") ? "рамка " + b.slice(6) : TITLES[b] || b;
  if (Array.isArray(p.plan) && p.plan.length)   // 2.1.63: by steps
    return p.plan.map((st, i) => `${i + 1}) ${st.n || "∞"}× ${[...st.badges, ...(st.promoBadge ? [st.promoBadge] : [])].map(t).join(", ")}`).join("; ");
  const list = [...p.badges, ...(p.promoBadge ? [p.promoBadge] : [])].map(t);
  return list.join(", ") || "нет";
}
// 2.1.61 (owner 05.12): fake codes from the bot. «фейк скример [кол-во|∞] [7д|12ч] [заметка]»,
// «фейк текст <текст до 300 символов>», or a photo with that caption (the picture goes with the text).
// 2.1.63 (owner 05.12: «на фейк-промо видео со звуком ставить»): a video the owner sent → the server's /promo/video.
// The Bot API hands a bot files up to 20 MB.
function videoFileOf(msg) {
  if (msg.video) return msg.video;
  if (msg.document && /^video\/(mp4|quicktime)$/.test(msg.document.mime_type || "")) return msg.document;
  return null;
}
async function uploadPromoVideo(file) {
  if (file.file_size && file.file_size > 20 * 1024 * 1024) throw new Error("видео больше 20 МБ: Telegram не отдаёт боту такие файлы, сожми его");
  const f = await tg("getFile", { file_id: file.file_id });
  const buf = Buffer.from(await (await fetch(`https://api.telegram.org/file/bot${TOKEN}/${f.file_path}`)).arrayBuffer());
  const up = await fetch(`${BADGES_BASE}/promo/video`, { method: "POST", headers: { authorization: `Bearer ${WT}`, "content-type": "video/mp4" }, body: buf });
  const j = await up.json().catch(() => ({}));
  if (!up.ok) throw new Error(j.error === "not an mp4" ? "это не MP4/MOV" : j.error || `HTTP ${up.status}`);
  return j.url;
}
async function fakeVideo(chat, from, file, text, { uses = 1, until = null, count = 1, notify = false, note = "" } = {}) {
  let url;
  try { url = await uploadPromoVideo(file); } catch (err) { return send(chat, `Видео не загрузилось: ${esc(err.message)}.`); }
  const fake = { kind: "video", video: url, ...(text ? { text: text.slice(0, 300) } : {}) };
  const r = await badgesApi("POST", "/promo", { badges: [], promoBadge: null, uses, until, count, notify, note, fake, by: from.username || "owner" });
  console.log(`fake video promo ${r.codes.join(",")} created by tg ${from.id}`);
  const head = r.codes.length > 1 ? `🎬 Коды (${r.codes.length}):\n` + r.codes.map((c) => `<code>${c}</code>`).join("\n") : `🎬 <code>${r.code}</code>`;
  return send(chat, `${head}\nФейк: видео со звуком${text ? ` и текст «${esc(text.slice(0, 60))}»` : ""}\n` +
    `Активаций: ${uses || "без лимита"} · срок: ${until ? "до " + dateRu(until) + " МСК" : "без срока"}${notify ? " · активации в ЛС" : ""}`);
}

async function fakePromo(msg, args, photo) {
  const m = args.match(/^(скример|текст|видео)\s*([\s\S]*)$/i);
  if (!m) return send(msg.chat.id, "Напиши: <code>фейк скример [кол-во|∞] [7д]</code>, <code>фейк текст …</code> (можно фото с такой подписью) или пришли видео с подписью <code>фейк видео [кол-во|∞] [7д] [текст]</code>.");
  const kind = { "скример": "screamer", "текст": "text", "видео": "video" }[m[1].toLowerCase()];
  let rest = m[2].trim(), uses = 1, until = null;
  if (kind === "screamer" || kind === "video") {
    const words = rest.split(/\s+/).filter(Boolean);
    let i = 0;
    for (; i < words.length; i++) {
      const w = words[i];
      if (/^\d+$/.test(w)) uses = Number(w);
      else if (w === "∞" || w === "безлимит") uses = 0;
      else if (/^\d+[дч]$/.test(w)) until = Math.floor(Date.now() / 1000) + Number(w.slice(0, -1)) * (w.endsWith("д") ? 86400 : 3600);
      else break;
    }
    rest = kind === "video" ? words.slice(i).join(" ") : "";
  }
  if (kind === "video") {
    const file = videoFileOf(msg);
    if (!file) return send(msg.chat.id, "Пришли само видео с подписью <code>фейк видео [кол-во|∞] [7д] [текст]</code> или нажми «🎬 Фейк-видео» в форме «промокод».");
    return fakeVideo(msg.chat.id, msg.from, file, rest, { uses, until });
  }
  if (kind === "text" && !rest) return send(msg.chat.id, "Нужен текст после «фейк текст».");
  const fake = { kind, ...(kind === "text" ? { text: rest.slice(0, 300) } : {}) };
  if (photo && kind === "text") {
    const f = await tg("getFile", { file_id: photo.file_id });
    const img = Buffer.from(await (await fetch(`https://api.telegram.org/file/bot${TOKEN}/${f.file_path}`)).arrayBuffer());
    const up = await fetch(`${BADGES_BASE}/promo/img`, { method: "POST", headers: { authorization: `Bearer ${WT}` }, body: img });
    const j = await up.json().catch(() => ({}));
    if (!up.ok) return send(msg.chat.id, `Картинка не загрузилась: ${esc(j.error || up.status)}.`);
    fake.img = j.url;
  }
  const { code } = await badgesApi("POST", "/promo", { badges: [], promoBadge: null, uses, until, fake, by: msg.from.username || "owner" });
  console.log(`fake promo ${code} created by tg ${msg.from.id}`);
  return send(msg.chat.id, `🎭 <code>${code}</code>\nФейк: ${kind === "screamer" ? "скример" : "текст" + (fake.img ? " с картинкой" : "")}\n` +
    `Активаций: ${uses || "без лимита"} · срок: ${until ? "до " + dateRu(until) + " МСК" : "без срока"}`);
}

async function promoCommand(msg, args) {
  const words = args.split(/\s+/).filter(Boolean);
  const asCode = words.length === 1 && /^[A-Za-z0-9]{4}-?[A-Za-z0-9]{4}-?[A-Za-z0-9]{4}$/.test(words[0]);
  if (asCode) return promoInfo(msg.chat.id, words[0].toUpperCase().replace(/[^A-Z0-9]/g, "").replace(/^(.{4})(.{4})(.{4})$/, "$1-$2-$3"));
  if (!words.length) return send(msg.chat.id, "Напиши: <code>промокод значки [кол-во|∞] [7д|12ч] [обычный|секретный|без] [заметка]</code>");
  const badges = words[0] === "-" ? [] : words[0].split(",").map((x) => x.trim().toLowerCase()).filter(Boolean);
  const unknown = badges.filter((b) => (!TITLES[b] && !(b.startsWith("font:") && PW_FONTS.some(([f]) => "font:" + f === b))) || b === "owner");
  if (unknown.length) return send(msg.chat.id, `Нет таких значков: ${esc(unknown.join(", "))}.\nЕсть: <code>${CATALOG.map(([b]) => b).join(", ")}</code>`);
  let uses = 1, until = null, kind = "без", i = 1;   // 2.1.54 (owner 03.12): no промокодер badge unless asked
  for (; i < words.length; i++) {
    const w = words[i].toLowerCase();
    if (/^\d+$/.test(w)) uses = Number(w);
    else if (w === "∞" || w === "безлимит") uses = 0;
    else if (/^\d+[дч]$/.test(w)) until = Math.floor(Date.now() / 1000) + Number(w.slice(0, -1)) * (w.endsWith("д") ? 86400 : 3600);
    else if (w in PROMO_KIND) kind = w;
    else break;
  }
  const note = words.slice(i).join(" ").slice(0, 200);
  if (!badges.length && !PROMO_KIND[kind]) return send(msg.chat.id, "Код без значков: укажи значки или тип «обычный»/«секретный».");
  const { code } = await badgesApi("POST", "/promo", { badges, promoBadge: PROMO_KIND[kind], uses, until, note, by: msg.from.username || "owner" });
  console.log(`promo ${code} created by tg ${msg.from.id}`);
  return send(msg.chat.id, `🎟 <code>${code}</code>\nЗначки: ${esc(promoBadgesText({ badges, promoBadge: PROMO_KIND[kind] }))}\n` +
    `Активаций: ${uses || "без лимита"} · срок: ${until ? "до " + dateRu(until) + " МСК" : "без срока"}${note ? `\nЗаметка: ${esc(note)}` : ""}`);
}
async function promoListText() {
  const all = await badgesApi("GET", "/promo.json");
  const codes = Object.entries(all).sort((x, y) => y[1].created - x[1].created).slice(0, 25);
  if (!codes.length) return "Промокодов пока нет. Создать: <code>промокод …</code>";
  const t = Math.floor(Date.now() / 1000);
  return "🎟 <b>Промокоды</b> (последние 25)\n\n" + codes.map(([code, p]) => {
    const state = p.revoked ? "отозван" : p.until && t > p.until ? "истёк" : p.uses && p.used >= p.uses ? "закончился" : "работает";
    return `<code>${code}</code> · ${p.used}/${p.uses || "∞"} · ${state}\n  ${esc(promoBadgesText(p))}${p.note ? ` · ${esc(p.note)}` : ""}`;
  }).join("\n");
}
async function promoInfo(chat, code, editOf) {
  const all = await badgesApi("GET", "/promo.json");
  const p = all[code];
  if (!p) return send(chat, `Кода <code>${esc(code)}</code> нет.`);
  const t = Math.floor(Date.now() / 1000);
  const lines = [`🎟 <code>${code}</code>${p.revoked ? " · <b>отозван</b>" + (p.takenBack ? ", награды забраны" : "") : ""}`,
    `Значки: ${esc(promoBadgesText(p))}`,
    `Активировано: ${p.used} из ${p.uses || "∞"} · срок: ${p.until ? (t > p.until ? "истёк " : "до ") + dateRu(p.until) + " МСК" : "без срока"}`,
    `Создан ${dateRu(p.created)} МСК${p.note ? ` · ${esc(p.note)}` : ""}`];
  const rs = p.redeemers || [];
  if (rs.length) {
    lines.push("", "Активировали:");
    for (const r of rs.slice(-30)) lines.push(`• ${r.name ? "@" + esc(r.name) : `<code>${r.uid}</code>`} · ${dateRu(r.at)}${r.gave?.length ? "" : " · значки уже были"}`);
    if (rs.length > 30) lines.push(`…и ещё ${rs.length - 30} раньше`);
  }
  const markup = p.revoked ? undefined : { inline_keyboard: [[{ text: "Отозвать", callback_data: `pr:${code}` }, { text: "Отозвать и забрать значки", callback_data: `pt:${code}` }]] };
  const text = lines.join("\n").slice(0, 4000);
  if (editOf) return tg("editMessageText", { ...editOf, text, parse_mode: "HTML", ...NO_PREVIEW, ...(markup ? { reply_markup: markup } : {}) }).catch(() => {});
  return send(chat, text, markup ? { reply_markup: markup } : {});
}

// ---------- 2.1.63 (owner 05.12: «создание промокодов в боте сделай кнопками»; «первая активация — саппорт, вторая уже
// другой бейдж»; «каждая активация кода — мне в ЛС, если при создании я поставлю такой переключатель») ----------
// «промокод» with nothing after it opens the form below; the text form «промокод значки …» still works.
// A draft lives in memory per chat: the badges and frames picked, activations, codes, term, the промокодер badge, the
// switch for messages on every activation, a note, and the steps already added (plan, promo.js).
const PW_FRAMES = [["catears", "Кошачьи ушки (2 вида)"], ["tilkayo", "Тилькайо-коната"], ["lace", "Кружево"], ["patpat", "Pat-Pat"]];
const PW_KIND = [[null, "без"], ["promocoder", "обычный"], ["promocoder_secret", "секретный"]];
const pwDrafts = new Map();   // chat id -> draft
// 2.1.64: stickers for profiles (server profile.mjs) — in the form too, as «cosmetic:<id>»
let cosmeticsCache = { at: 0, list: [] };
async function cosmeticsList() {
  if (Date.now() - cosmeticsCache.at < 60_000) return cosmeticsCache.list;
  const r = await fetch(`${BADGES_BASE}/cosmetics.json`);
  const list = r.ok ? await r.json() : [];
  cosmeticsCache = { at: Date.now(), list: Array.isArray(list) ? list : [] };
  return cosmeticsCache.list;
}
// 2.1.67 (owner 07.12: «сделай более удобное создание промокодов»): one tab of rewards at a time instead of every button at
// once, Sky tokens in the form, ready-made presets, «как прошлый» (the last form created, kept on disk) and the number of
// activations typed in as a message.
const pwNew = () => ({ pick: [], tokens: 0, tab: "b", screen: "main", more: false, uses: 1, count: 1, days: 0, kind: 0, notify: false, note: "", steps: [],
  awaitNote: false, awaitVideo: false, awaitUses: false, msg: 0 });
let pwLast = load("promo-last.json", null);
// 2.1.68 (owner 07.12, night: «более удобное универсальное создание промокодов»): one main screen (what it gives, activations,
// term, codes, create) and the rewards picked on a second screen by kind; fonts are a reward too; tokens are gone.
// 22.12: the seven fonts of the mod 2.1.176 in its order; googlesans and sfexpanded are no longer offered by the mod
const PW_FONTS = [["all", "Все шрифты"], ["mono", "Моно"], ["poster", "Плакатный"], ["lilita", "Лилита"], ["minecraft", "Майнкрафт"],
  ["lobster", "Лобстер"], ["russo", "Руссо"], ["hand", "Рукописный"]];
const PW_PRESETS = [["sup", "⭐ Supporter", { pick: ["supporter"] }], ["fonts", "🔤 Все шрифты", { pick: ["font:all"] }]];
const pwTitle = (b) => b.startsWith("tokens:") ? `${b.slice(7)} токенов` : b === "font:all" ? "все шрифты ника" : b.startsWith("font:") ? "шрифт ника " + ((PW_FONTS.find(([id]) => id === b.slice(5)) || [0, b.slice(5)])[1]) : b.startsWith("frame:") ? ((PW_FRAMES.find(([id]) => id === b.slice(6)) || [0, b.slice(6)])[1])
  : b.startsWith("cosmetic:") ? "стикер " + ((cosmeticsCache.list.find((c) => c.id === b.slice(9)) || {}).name || b.slice(9)) : (TITLES[b] || b);
function pwText(d) {
  const cur = [...d.pick, ...(d.tokens ? [`tokens:${d.tokens}`] : []), ...(PW_KIND[d.kind][0] ? [PW_KIND[d.kind][0]] : [])].map(pwTitle).join(", ") || "ничего";
  const lines = ["🎟 <b>Новый промокод</b>", ""];
  d.steps.forEach((st, i) => lines.push(`Ступень ${i + 1}: ${st.n ? `${st.n} актив.` : "все дальше"} → ${esc([...st.badges, ...(st.promoBadge ? [st.promoBadge] : [])].map(pwTitle).join(", "))}`));
  lines.push(`${d.steps.length ? `Ступень ${d.steps.length + 1}: ` : "Выдаёт: "}${esc(cur)}`,
    `Активаций${d.steps.length ? " на ступени" : " у кода"}: ${d.uses || "без лимита"}`,
    `Кодов: ${d.count} · срок: ${d.days ? d.days + " дн." : "без срока"}`,
    `Каждая активация мне в ЛС: ${d.notify ? "да" : "нет"}`);
  if (d.note) lines.push(`Заметка: ${esc(d.note)}`);
  if (d.awaitNote) lines.push("", "Пришли текст заметки следующим сообщением.");
  if (d.awaitUses) lines.push("", "Пришли число активаций следующим сообщением (0 — без лимита).");
  if (d.awaitVideo) lines.push("", "🎬 Пришли видео со звуком (MP4 или MOV, до 20 МБ). Подпись к нему станет текстом под видео. Код ничего не выдаёт: число активаций, кодов, срок и «активации в ЛС» берутся из этой формы.");
  return lines.join("\n");
}
function pwKeyboard(d) {
  const rows = [];
  const mark = (on, t) => (on ? "✅ " : "") + t;
  if (d.screen === "pick") {
    const tabs = [["b", "Значки"], ["f", "Рамки"], ["t", "Шрифты"], ["s", "Стикеры"]];
    const kindOf = (x) => (x.startsWith("frame:") ? "f" : x.startsWith("font:") ? "t" : x.startsWith("cosmetic:") ? "s" : "b");
    rows.push(tabs.map(([t, name]) => {
      const n = d.pick.filter((x) => kindOf(x) === t).length;
      return { text: `${d.tab === t ? "▸ " : ""}${name}${n ? ` (${n})` : ""}`, callback_data: `pw:tab:${t}` };
    }));
    const items = d.tab === "f" ? PW_FRAMES.map(([f, t]) => ["frame:" + f, t])
      : d.tab === "t" ? PW_FONTS.map(([f, t]) => ["font:" + f, t])
      : d.tab === "s" ? cosmeticsCache.list.map((c) => ["cosmetic:" + c.id, c.name]) : CATALOG.map(([b, t]) => [b, t]);
    for (let i = 0; i < items.length; i += 3) rows.push(items.slice(i, i + 3).map(([b, t]) => ({ text: mark(d.pick.includes(b), t), callback_data: `pw:t:${b}` })));
    if (!items.length) rows.push([{ text: "Стикеров пока нет", callback_data: "pw:tab:s" }]);
    rows.push([{ text: "✅ Готово", callback_data: "pw:scr:main" }]);
    return { inline_keyboard: rows };
  }
  rows.push([...PW_PRESETS.map(([id, t]) => ({ text: t, callback_data: `pw:p:${id}` })), ...(pwLast ? [{ text: "↩ Как прошлый", callback_data: "pw:p:last" }] : [])]);
  rows.push([{ text: `🎁 Выбрать награды${d.pick.length ? ` (${d.pick.length})` : ""}`, callback_data: "pw:scr:pick" }]);
  rows.push([...[1, 10, 100].map((n) => ({ text: mark(d.uses === n, `${n}`), callback_data: `pw:u:${n}` })),
    { text: mark(d.uses === 0, "∞"), callback_data: "pw:u:inf" }, { text: `✏️ ${[0, 1, 10, 100].includes(d.uses) ? "своё" : d.uses}`, callback_data: "pw:u:0" }]);
  rows.push([0, 1, 7, 30].map((n) => ({ text: mark(d.days === n, n ? `${n} дн.` : "без срока"), callback_data: `pw:d:${n}` })));
  rows.push([1, 5, 10, 25].map((n) => ({ text: mark(d.count === n, `${n} код${n === 1 ? "" : n < 5 ? "а" : "ов"}`), callback_data: `pw:c:${n}` })));
  rows.push([{ text: d.more ? "▴ Меньше настроек" : "⚙️ Ещё настройки", callback_data: "pw:more" }]);
  if (d.more) {
    rows.push([{ text: `Промокодер: ${PW_KIND[d.kind][1]}`, callback_data: "pw:k" }, { text: `${d.notify ? "🔔" : "🔕"} Активации в ЛС`, callback_data: "pw:n" }]);
    rows.push([{ text: "📝 Заметка", callback_data: "pw:note" }, { text: "➕ Ступень", callback_data: "pw:s" }]);
    rows.push([{ text: d.awaitVideo ? "🎬 Жду видео (нажми, чтобы отменить)" : "🎬 Фейк-видео", callback_data: "pw:v" }]);
  }
  rows.push([{ text: "✅ Создать", callback_data: "pw:ok" }, { text: "Отмена", callback_data: "pw:x" }]);
  return { inline_keyboard: rows };
}
async function pwShow(chat, d) {
  const body = { text: pwText(d), parse_mode: "HTML", ...NO_PREVIEW, reply_markup: pwKeyboard(d) };
  if (d.msg) { await tg("editMessageText", { chat_id: chat, message_id: d.msg, ...body }).catch(() => {}); return; }
  const m = await tg("sendMessage", { chat_id: chat, ...body });
  d.msg = m.message_id;
}
async function promoWizard(msg) {
  await cosmeticsList().catch(() => []);
  const d = pwNew();
  pwDrafts.set(String(msg.chat.id), d);
  return pwShow(msg.chat.id, d);
}
// 2.1.64: «стикер <id> <название>» on a PNG/JPEG (as a file keeps the transparency) adds or replaces a sticker;
// «стикер <id> удалить» removes it from the catalog (those who have it keep it in their inventory).
async function addSticker(msg, id, name) {
  if (!id || /^\d+$/.test(id)) return send(msg.chat.id, "Пришли картинку (лучше PNG файлом, с прозрачностью) с подписью <code>стикер id Название</code>, id — латиница и цифры.");
  id = id.toLowerCase();
  const api = async (path, body, raw) => {
    const r = await fetch(`${BADGES_BASE}${path}`, { method: "POST", headers: { authorization: `Bearer ${WT}`, ...(raw ? {} : { "content-type": "application/json" }) }, body: raw || JSON.stringify(body) });
    const j = await r.json().catch(() => ({}));
    if (!r.ok) throw new Error(j.error || `HTTP ${r.status}`);
    return j;
  };
  try {
    if (/^удалить$/i.test(String(name || "").trim())) {
      await api("/cosmetics", { id, remove: true });
      cosmeticsCache.at = 0;
      return send(msg.chat.id, `Стикер <code>${esc(id)}</code> убран из каталога.`);
    }
    const file = imageFileOf(msg);
    if (!file) return send(msg.chat.id, "Нужна сама картинка с этой подписью (PNG файлом сохранит прозрачность).");
    await api("/cosmetics", { id, name: (name || id).trim() });
    const f = await tg("getFile", { file_id: file.file_id });
    const buf = Buffer.from(await (await fetch(`https://api.telegram.org/file/bot${TOKEN}/${f.file_path}`)).arrayBuffer());
    const r = await api(`/cosmetics/${id}/img`, null, buf);
    cosmeticsCache.at = 0;
    console.log(`sticker ${id} set by tg ${msg.from.id}`);
    return send(msg.chat.id, `✨ Стикер <code>${esc(id)}</code> «${esc(r.item.name)}» в каталоге. Выдать: форма «промокод», кнопка «✨ ${esc(r.item.name)}».`);
  } catch (err) { return send(msg.chat.id, `Стикер не добавился: ${esc(err.message)}.`); }
}

// The video sent after «🎬 Фейк-видео»: a fake code with the form's activations, codes, term, switch and note.
async function pwVideo(msg) {
  const d = pwDrafts.get(String(msg.chat.id));
  if (!d || !d.awaitVideo) return false;
  const file = videoFileOf(msg);
  if (!file) return false;
  pwDrafts.delete(String(msg.chat.id));
  tg("editMessageText", { chat_id: msg.chat.id, message_id: d.msg, text: "Создаю фейк-видео…" }).catch(() => {});
  await fakeVideo(msg.chat.id, msg.from, file, String(msg.caption || "").trim(), {
    uses: d.uses, count: d.count, notify: d.notify, note: d.note,
    until: d.days ? Math.floor(Date.now() / 1000) + d.days * 86400 : null });
  return true;
}
// The note typed after «Заметка», or the number of activations after a tap on «Активаций».
async function pwNote(msg) {
  const d = pwDrafts.get(String(msg.chat.id));
  if (!d) return false;
  if (d.awaitUses) {
    const n = String(msg.text || "").trim().match(/^(\d{1,6}|∞)$/);
    if (!n) return false;
    d.awaitUses = false;
    d.uses = n[1] === "∞" ? 0 : Number(n[1]);
    tg("deleteMessage", { chat_id: msg.chat.id, message_id: msg.message_id }).catch(() => {});
    await pwShow(msg.chat.id, d);
    return true;
  }
  if (!d.awaitNote) return false;
  d.awaitNote = false;
  d.note = String(msg.text || "").trim().slice(0, 200);
  tg("deleteMessage", { chat_id: msg.chat.id, message_id: msg.message_id }).catch(() => {});
  await pwShow(msg.chat.id, d);
  return true;
}
async function pwCallback(cb, a, b) {
  const chat = String(cb.message.chat.id);
  let d = pwDrafts.get(chat);
  if (!d || d.msg !== cb.message.message_id) return answer(cb, "Эта форма устарела. Напиши «промокод» ещё раз.", true);
  const stepNow = () => ({ n: d.uses, badges: [...d.pick, ...(d.tokens ? [`tokens:${d.tokens}`] : [])], promoBadge: PW_KIND[d.kind][0] });
  if (a === "t") {
    const known = CATALOG.some(([x]) => x === b) || PW_FRAMES.some(([f]) => "frame:" + f === b) || PW_FONTS.some(([f]) => "font:" + f === b) || cosmeticsCache.list.some((c) => "cosmetic:" + c.id === b);
    if (!known) return answer(cb);
    d.pick = d.pick.includes(b) ? d.pick.filter((x) => x !== b) : [...d.pick, b];
    if (b === "font:all" && d.pick.includes(b)) d.pick = d.pick.filter((x) => !x.startsWith("font:") || x === b);   // «все» covers the rest
    else if (b.startsWith("font:") && d.pick.includes(b)) d.pick = d.pick.filter((x) => x !== "font:all");
  } else if (a === "tab") d.tab = ["b", "f", "t", "s"].includes(b) ? b : "b";
  else if (a === "scr") d.screen = b === "pick" ? "pick" : "main";
  else if (a === "more") d.more = !d.more;
  else if (a === "tk") d.tokens = b === "clr" ? 0 : b === "0" ? d.tokens : Math.min(999999, (d.tokens || 0) + Number(b));
  else if (a === "p") {
    const pre = b === "last" ? pwLast : (PW_PRESETS.find(([id]) => id === b) || [])[2];
    if (!pre) return answer(cb);
    Object.assign(d, pwNew(), b === "last" ? pre : { ...pre, pick: [...(pre.pick || [])] }, { msg: d.msg, steps: b === "last" ? [...(pre.steps || [])] : [], tokens: 0 });
  } else if (a === "u") {
    if (b === "0") { d.awaitUses = !d.awaitUses; d.awaitNote = false; d.awaitVideo = false; }
    else d.uses = b === "+" ? d.uses + 1 : b === "-" ? Math.max(0, d.uses - 1) : b === "inf" ? 0 : Number(b);
  } else if (a === "c") d.count = [1, 5, 10, 25].includes(Number(b)) ? Number(b) : 1;
  else if (a === "d") d.days = [0, 1, 7, 30].includes(Number(b)) ? Number(b) : 0;
  else if (a === "k") d.kind = (d.kind + 1) % PW_KIND.length;
  else if (a === "n") d.notify = !d.notify;
  else if (a === "note") { d.awaitNote = true; d.awaitVideo = false; d.awaitUses = false; }
  else if (a === "v") { d.awaitVideo = !d.awaitVideo; d.awaitNote = false; }
  else if (a === "s") {
    const st = stepNow();
    if (!st.badges.length && !st.promoBadge) return answer(cb, "Сначала выбери, что даёт эта ступень.", true);
    if (!st.n) return answer(cb, "У ступени перед следующей нужно число активаций, не ∞.", true);
    d.steps.push(st);
    d.pick = []; d.tokens = 0; d.kind = 0; d.uses = 1;
  } else if (a === "x") {
    pwDrafts.delete(chat);
    await tg("editMessageText", { chat_id: chat, message_id: d.msg, text: "Создание промокода отменено." }).catch(() => {});
    return answer(cb);
  } else if (a === "ok") {
    const st = stepNow();
    const hasCur = st.badges.length || st.promoBadge;
    if (!hasCur && !d.steps.length) return answer(cb, "Сначала «🎁 Выбрать награды»: значок, рамку, шрифт или стикер.", true);
    const plan = d.steps.length ? [...d.steps, ...(hasCur ? [st] : [])] : null;
    const body = { by: cb.from.username || "owner", note: d.note, count: d.count, notify: d.notify,
      until: d.days ? Math.floor(Date.now() / 1000) + d.days * 86400 : null,
      ...(plan ? { plan, badges: [], promoBadge: null } : { badges: st.badges, promoBadge: st.promoBadge, uses: d.uses }) };
    let r;
    try { r = await badgesApi("POST", "/promo", body); } catch (err) { return answer(cb, "Не создался: " + err.message.slice(0, 150), true); }
    pwDrafts.delete(chat);
    pwLast = { pick: d.pick, tokens: d.tokens, uses: d.uses, count: d.count, days: d.days, kind: d.kind, notify: d.notify, note: d.note, steps: d.steps };
    save("promo-last.json", pwLast);
    console.log(`promo ${r.codes.join(",")} created by tg ${cb.from.id} (form)`);
    const head = r.codes.length > 1 ? `🎟 Коды (${r.codes.length}):\n` + r.codes.map((c) => `<code>${c}</code>`).join("\n") : `🎟 <code>${r.code}</code>`;
    await tg("editMessageText", { chat_id: chat, message_id: d.msg, parse_mode: "HTML", ...NO_PREVIEW,
      text: `${head}\n\n${pwText({ ...d, awaitNote: false, awaitUses: false }).split("\n").slice(2).join("\n")}` }).catch(() => {});
    return answer(cb, "Создано");
  }
  await pwShow(chat, d);
  return answer(cb);
}


// ---------- Sky Patcher accounts (2.1.21, owner 24.11: «привязать телеграм: тебя перекинет в бота, он предложит
// «привязать аккаунт?» … я могу в бота ввести юзернейм телеграм и выдать бета-тест, только если привязан тг»). The account
// server is server/vps/accounts.mjs on this machine; the bot calls it with a badge server token from localhost.
const BACK_TO_PATCHER = { inline_keyboard: [[{ text: "Вернуться в SkyStore", url: `${PUBLIC_BASE}/open/patcher?to=account` }]] };
async function accounts(method, pathname, body) {
  const r = await retrying(() => fetch(`${BADGES_BASE}/account/${pathname}`, {
    method, headers: { authorization: `Bearer ${WT}`, "content-type": "application/json" },
    body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(15000),
  }));
  return { status: r.status, json: await r.json().catch(() => ({})) };
}

// ---------- 2.1.61 (owner 05.12): the supporters' chat ----------
// The owner sends /supportchat in the group once (the bot must be its admin with «invite users»). SkyStore gives a person
// with the beta a one-time pass (accounts.mjs support-chat); they send it here (/start sc_…), the bot spends it for their
// Telegram id and answers with a join-request link. A join request from that id is approved; anyone else's is declined.
let supportChat = load("support-chat.json", { id: null });
let scWaiting = load("sc-waiting.json", {});   // tg id -> {uid, handle, until}
const SC_TTL = 60 * 60_000;
async function startSupportChat(msg, code) {
  if (!supportChat.id) return send(msg.chat.id, "Чат ещё не подключён к боту. Напиши владельцу.");
  const { status, json } = await accounts("POST", `bot/sc/${code}`, { tg_id: String(msg.from.id) });
  if (status === 403) return send(msg.chat.id, "У этого аккаунта сейчас нет доступа к бете, поэтому и к чату поддержавших.");
  if (status === 409) return send(msg.chat.id, "Этот пропуск уже взял другой Telegram. Возьми новый в SkyStore.");
  if (status !== 200) return send(msg.chat.id, "Пропуск устарел. Нажми «Чат поддержавших» в SkyStore ещё раз.");
  const link = await tg("createChatInviteLink", { chat_id: supportChat.id, creates_join_request: true,
    name: `@${String(json.handle || json.uid).slice(0, 28)}`, expire_date: Math.floor((Date.now() + SC_TTL) / 1000) });
  scWaiting[String(msg.from.id)] = { uid: json.uid, handle: json.handle || "", until: Date.now() + SC_TTL };
  save("sc-waiting.json", scWaiting);
  return send(msg.chat.id, "Пропуск принят. Отправь заявку по ссылке, бот одобрит её сам:",
    { reply_markup: { inline_keyboard: [[{ text: "Вступить в чат поддержавших", url: link.invite_link }]] } });
}
async function onJoinRequest(r) {
  if (!supportChat.id || String(r.chat.id) !== String(supportChat.id)) return;
  const id = String(r.from.id);
  const w = scWaiting[id];
  if (w && Date.now() < w.until) {
    await tg("approveChatJoinRequest", { chat_id: r.chat.id, user_id: r.from.id });
    delete scWaiting[id];
    save("sc-waiting.json", scWaiting);
    news("support-chat", `В чат поддержавших вошёл ${r.from.username ? "@" + r.from.username : r.from.first_name || id} (SkyStore @${w.handle || w.uid}).`);
    if (r.invite_link?.invite_link) tg("revokeChatInviteLink", { chat_id: r.chat.id, invite_link: r.invite_link.invite_link }).catch(() => {});
  } else {
    await tg("declineChatJoinRequest", { chat_id: r.chat.id, user_id: r.from.id });
    news("support-chat-no", `Заявка в чат поддержавших отклонена: ${r.from.username ? "@" + r.from.username : r.from.first_name || id} без пропуска из SkyStore.`);
  }
}

async function startLink(msg, code) {
  const { status, json } = await accounts("GET", `bot/tglink/${code}`);
  if (status !== 200) return send(msg.chat.id, "Ссылка устарела. Нажми «Привязать Telegram» в SkyStore ещё раз.");
  return send(msg.chat.id, `Привязать этот Telegram к аккаунту SkyStore <b>@${esc(json.handle)}</b>?\n\nЕго увидят в твоём профиле в SkyStore и в SkyTok. Скрыть можно в настройках.`,
    { reply_markup: { inline_keyboard: [[{ text: "✅ Привязать", callback_data: `tl:${code}` }, { text: "Отмена", callback_data: "tx" }]] } });
}

async function confirmLink(cb, code) {
  const { status, json } = await accounts("POST", `bot/tglink/${code}`,
    { tg_id: String(cb.from.id), tg_username: cb.from.username || "", tg_name: [cb.from.first_name, cb.from.last_name].filter(Boolean).join(" ") });
  const ok = status === 200;
  console.log(`tg link ${cb.from.id} → ${ok ? json.uid : status}`);
  await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id,
    text: ok ? `Готово: Telegram привязан к <b>@${esc(json.handle)}</b>.` : "Ссылка устарела. Нажми «Привязать Telegram» в SkyStore ещё раз.",
    parse_mode: "HTML", ...(ok ? { reply_markup: BACK_TO_PATCHER } : {}) }).catch(() => {});
  return answer(cb, ok ? "Привязано" : "Устарело");
}

function tgTarget(raw) {
  const v = String(raw || "").trim().replace(/^@+/, "");
  if (/^\d{3,20}$/.test(v)) return { tg_id: v };
  if (/^[A-Za-z0-9_]{3,40}$/.test(v)) return { tg_username: v };
  return null;
}

// 2.1.46 (owner via Sky Patcher, 27.11): the beta goes by the supporter badge and a verified account now; /beta is gone
// (the account server has no bot/beta any more).

async function unlinkTg(msg, raw) {
  const target = tgTarget(raw);
  if (!target) return send(msg.chat.id, "Напиши: <code>/unlink @юзернейм</code>");
  const { status, json } = await accounts("POST", "bot/unlink", target);
  const name = target.tg_username ? "@" + target.tg_username : target.tg_id;
  if (status === 404) return send(msg.chat.id, `${esc(name)} не привязан к SkyStore.`);
  if (status !== 200) return send(msg.chat.id, `Ошибка сервера: ${status}`);
  return send(msg.chat.id, `Telegram ${esc(name)} отвязан от @${esc(json.handle)}.`);
}

// 2.1.63 (owner 05.12: «я бота в skytok дискус пригласил, пусть он там, если баги видит, пересылает на сервер»): in any
// group the bot is in (not the supporters' chat), a message that speaks of a bug — or answers one — is kept in
// /var/lib/skytok/bugs-chat/<YYYY-MM-DD>.jsonl, a photo next to it (<date>/<chat>-<msg>.jpg). The bot needs to see group
// messages: admin in the group, or privacy mode off in @BotFather.
const BUG_WORDS = /баг|ошибк|вылет|краш|краш|падает|не работа|не грузит|не загруж|не открыва|не показыва|не видно|завис|лаг|глюч|слома|пропал|не могу|не получается|не приход|bug|crash|error|broken|freez/i;
const BUGS_CHAT = path.join(process.env.SKYTOK_DATA || "/var/lib/skytok", "bugs-chat");
async function groupBug(msg) {
  if (supportChat && String(msg.chat.id) === supportChat.id) return;
  const text = String(msg.text || msg.caption || "").trim();
  const reply = msg.reply_to_message ? String(msg.reply_to_message.text || msg.reply_to_message.caption || "") : "";
  if (!text && !msg.photo) return;
  if (!BUG_WORDS.test(text) && !(reply && BUG_WORDS.test(reply))) return;
  const day = new Date().toISOString().slice(0, 10);
  fs.mkdirSync(path.join(BUGS_CHAT, day), { recursive: true, mode: 0o700 });
  let photo = null;
  if (msg.photo?.length) {
    try {
      const f = await tg("getFile", { file_id: msg.photo[msg.photo.length - 1].file_id });
      const buf = Buffer.from(await (await fetch(`https://api.telegram.org/file/bot${TOKEN}/${f.file_path}`)).arrayBuffer());
      if (buf.length < 8 * 1024 * 1024) { photo = path.join(BUGS_CHAT, day, `${String(msg.chat.id).replace("-", "")}-${msg.message_id}.jpg`); fs.writeFileSync(photo, buf, { mode: 0o600 }); }
    } catch (err) { console.error("group bug photo:", err.message); }
  }
  const rec = { at: new Date(msg.date * 1000).toISOString(), chat: msg.chat.title || String(msg.chat.id), chat_id: msg.chat.id, msg: msg.message_id,
    from: msg.from.username ? "@" + msg.from.username : [msg.from.first_name, msg.from.last_name].filter(Boolean).join(" "), from_id: msg.from.id,
    text: text.slice(0, 4000), ...(reply ? { reply_to: reply.slice(0, 500) } : {}), ...(photo ? { photo } : {}) };
  fs.appendFileSync(path.join(BUGS_CHAT, day + ".jsonl"), JSON.stringify(rec) + "\n", { mode: 0o600 });
}

// ---------- 2.1.65 (owner 06.12): Sky tokens and gifts for the owner (server vps/economy.mjs, owner token) ----------
async function econApi(method, pathname, body, raw) {
  const r = await fetch(`${BADGES_BASE}${pathname}`, {
    method, headers: { authorization: `Bearer ${WT}`, ...(raw ? {} : { "content-type": "application/json" }) },
    ...(raw ? { body: raw } : body ? { body: JSON.stringify(body) } : {}),
  });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(j.error || `HTTP ${r.status}`);
  return j;
}
// 2.1.68 (owner 07.12, night: «систему подарков, скайтокенов удали полностью»): the commands are off, the help says nothing.
const ECON_OFF = true;
const ECON_HELP_FULL = "\n\nСкай-токены и подарки:" +
  "\n• <code>токены @ник +100 [причина]</code> / <code>-50</code>: начислить или снять" +
  "\n• <code>подарки</code>: обычные и коллекционные, проданные, рынок" +
  "\n• <code>коллекционный id цена тираж цена_улучшения Название</code>: создать или поменять" +
  "\n• PNG файлом с подписью <code>модель id_подарка id_модели шанс Название</code>: модель коллекционного" +
  "\n• PNG файлом с подписью <code>картинка подарка id</code>: картинка обычного или коллекционного" +
  "\n• <code>улучшение id вкл</code> / <code>выкл</code> / <code>25.12 18:00</code> (МСК): открыть улучшение" +
  "\n• <code>обмен badge:old 150</code> / <code>frame:lace 350</code>: цена обмена (0 — нельзя)";
const ECON_HELP = ECON_OFF ? "" : ECON_HELP_FULL;
async function econCommand(msg, text) {
  const chat = msg.chat.id;
  try {
    let m = text.match(/^токены\s+(@?\S+)\s+([+-]?\d{1,7})(?:\s+([\s\S]{1,60}))?$/i);
    if (m) {
      const { uid, profile, notFound, bad } = await resolve(m[1]);
      if (bad || !uid) return send(chat, notFound ? `Не нашёл @${esc(notFound)} в TikTok.` : "Пришли @юзернейм или ID.");
      const r = await econApi("POST", "/admin/tokens", { uid, delta: Number(m[2]), reason: m[3] || "владелец" });
      return send(chat, `🪙 @${esc(profile?.uniqueId || uid)}: ${r.delta > 0 ? "+" : ""}${r.delta}, баланс ${r.balance}.`);
    }
    if (/^подарки$/i.test(text)) {
      const d = await econApi("GET", "/admin/gifts.json");
      const reg = Object.entries(d.regular).map(([id, g]) => `<code>${id}</code> ${esc(g.name)} · ${g.price}${g.hidden ? " (скрыт)" : ""}`);
      const col = Object.entries(d.collectible).map(([id, g]) => `<code>${id}</code> ${esc(g.name)} · ${g.price} · продано ${g.sold || 0}/${g.supply} · улучшено ${g.upgradedCount || 0}` +
        ` · модели ${(g.models || []).length} · улучшение ${g.upgrade ? (g.upgrade.enabled ? "открыто" : g.upgrade.openAt ? "с " + dateRu(Math.floor(g.upgrade.openAt / 1000)) : "закрыто") + ` за ${g.upgrade.price}` : "нет"}`);
      return send(chat, `🎁 <b>Обычные</b>\n${reg.join("\n")}\n\n✨ <b>Коллекционные</b>\n${col.join("\n") || "пока нет"}\n\nНа рынке: ${d.market}` + ECON_HELP);
    }
    m = text.match(/^коллекционный\s+([a-z0-9_-]{1,32})\s+(\d{1,7})\s+(\d{1,7})\s+(\d{1,7})\s+([\s\S]{1,40})$/i);
    if (m) {
      const r = await econApi("POST", "/admin/gifts", { id: m[1].toLowerCase(), price: Number(m[2]), supply: Number(m[3]), name: m[5].trim(),
        upgrade: { enabled: false, price: Number(m[4]) } });
      return send(chat, `✨ <code>${esc(m[1].toLowerCase())}</code> «${esc(r.gift.name)}»: цена ${r.gift.price}, тираж ${r.gift.supply}, улучшение ${r.gift.upgrade.price} (закрыто).\n` +
        `Дальше модели: PNG файлом с подписью <code>модель ${esc(m[1].toLowerCase())} id шанс Название</code>, потом <code>улучшение ${esc(m[1].toLowerCase())} вкл</code>.`);
    }
    m = text.match(/^улучшение\s+([a-z0-9_-]{1,32})\s+(вкл|выкл|(\d{1,2})\.(\d{1,2})(?:\.(\d{4}))?(?:\s+(\d{1,2}):(\d{2}))?)$/i);
    if (m) {
      let up;
      if (/^вкл$/i.test(m[2])) up = { enabled: true };
      else if (/^выкл$/i.test(m[2])) up = { enabled: false };
      else {
        const y = Number(m[5] || new Date().getFullYear());
        const at = Date.UTC(y, Number(m[4]) - 1, Number(m[3]), Number(m[6] || 0) - 3, Number(m[7] || 0));   // МСК = UTC+3
        if (!(at > Date.now())) return send(chat, "Дата должна быть в будущем.");
        up = { enabled: false, openAt: at };
      }
      const r = await econApi("POST", "/admin/gifts", { id: m[1].toLowerCase(), upgrade: up });
      const u = r.gift.upgrade;
      return send(chat, `✨ <code>${esc(m[1].toLowerCase())}</code>: улучшение ${u.enabled ? "открыто" : u.openAt ? "откроется " + dateRu(Math.floor(u.openAt / 1000)) + " МСК" : "закрыто"} (цена ${u.price}).`);
    }
    m = text.match(/^обмен\s+((?:badge|frame):[a-z0-9_-]{1,40})\s+(\d{1,7})$/i);
    if (m) {
      await econApi("POST", "/admin/exchange", { prices: { [m[1].toLowerCase()]: Number(m[2]) } });
      return send(chat, `🔁 ${esc(m[1].toLowerCase())}: ${Number(m[2]) ? Number(m[2]) + " токенов" : "обмен закрыт"}.`);
    }
  } catch (err) { return send(chat, `Не получилось: ${esc(err.message)}.`); }
  return null;
}
// PNG with a caption: a collectible's model or a gift's picture.
async function econPicture(msg, caption) {
  let m = caption.match(/^модель\s+([a-z0-9_-]{1,32})\s+([a-z0-9_-]{1,32})\s+(\d{1,3}(?:[.,]\d{1,2})?)\s+([\s\S]{1,40})$/i);
  const pic = caption.match(/^картинка\s+подарка\s+([a-z0-9_-]{1,32})$/i);
  if (!m && !pic) return null;
  const file = msg.document && /png$/i.test(msg.document.mime_type || msg.document.file_name || "") ? msg.document : null;
  if (!file) return send(msg.chat.id, "Нужен PNG файлом (как документ), чтобы сохранилась прозрачность.");
  try {
    const f = await tg("getFile", { file_id: file.file_id });
    const buf = Buffer.from(await (await fetch(`https://api.telegram.org/file/bot${TOKEN}/${f.file_path}`)).arrayBuffer());
    if (m) {
      const q = new URLSearchParams({ mid: m[2].toLowerCase(), chance: m[3].replace(",", "."), name: m[4].trim() });
      const r = await econApi("POST", `/admin/gifts/${m[1].toLowerCase()}/model?${q}`, null, buf);
      return send(msg.chat.id, `✨ Модель <code>${esc(r.model.id)}</code> «${esc(r.model.name)}» (шанс ${r.model.chance}) у <code>${esc(m[1].toLowerCase())}</code>.`);
    }
    await econApi("POST", `/admin/gifts/${pic[1].toLowerCase()}/img`, null, buf);
    return send(msg.chat.id, `🖼 Картинка подарка <code>${esc(pic[1].toLowerCase())}</code> сохранена.`);
  } catch (err) { return send(msg.chat.id, `Не получилось: ${esc(err.message)}.`); }
}

// ---------- 2.1.65 (owner 06.12: «при донате на CloudTips люди получают номер заказа и чек; при отправке чека, номера
// заказа и юзернейма бот сам выдаёт саппорта, 1 заказ = 1 саппорт») ----------
// Anyone writes the bot (or opens t.me/SkyTok_Robot?start=support) a message:
//   Заказ: <номер заказа CloudTips>
//   TikTok: @username
// with the receipt as a photo / file in the same message, or a link to the receipt. The bot checks the format, that the
// order was not used and the TikTok account, then the owner confirms with one button (a screenshot proves nothing by
// itself: amount ≥ 200 ₽ and the recipient are for the owner to see). One order gives Supporter once.
let supportOrders = load("support-orders.json", {});   // order -> {uid, handle, tg, at, state: "pending"|"done"|"no"}
// 18.12 (owner, Saved 331124): donations moved from CloudTips to YooMoney. In SkyTok the badge comes by itself once the
// owner turns on YooMoney's notifications (server/vps/donate.mjs); this receipt form stays as the manual way.
const DONATE_URL = "https://yoomoney.ru/fundraise/1M8EDRAE15I.261218";
const SUPPORT_HELP = `Значок Supporter даётся за донат от 200 ₽ через ЮMoney: ${DONATE_URL}\n\n` +
  "Если значок не пришёл сам, пришли одним сообщением:\n\n" +
  "<code>Номер операции: номер из чека ЮMoney\nTikTok: @твой_юзернейм</code>\n\n" +
  "и приложи чек: скриншот или файл к этому же сообщению, либо ссылку на чек. Одна операция — один значок. " +
  "Владелец проверит чек, значок придёт сам, бот напишет.";
// 2.1.67 (owner 07.12: «пишут в директ канала… Номер заказа: / Юзернейм:»): the same form is taken in the channel's direct
// messages (the bot is a channel admin with the right to manage them); the answers go back into that person's topic there.
// A receipt is welcome but not required: the owner checks the order number in the CloudTips cabinet before the button.
const SUPPORT_DIRECT_HELP = `Значок Supporter даётся за донат от 200 ₽ через ЮMoney: ${DONATE_URL}\n\nЕсли значок не пришёл сам, напиши сюда одним сообщением:\n\n` +
  "<code>Номер операции: номер из чека ЮMoney\nЮзернейм: @твой_юзернейм_в_TikTok</code>\n\nЧек можно приложить к этому же сообщению. Одна операция — один значок.";
function replyTo(msg) {
  const topic = msg.direct_messages_topic?.topic_id;
  return topic ? { chat: msg.chat.id, topic } : { chat: msg.chat.id };
}
const sendBack = (r, text, extra = {}) => send(r.chat, text, { ...(r.topic ? { direct_messages_topic_id: r.topic } : {}), ...extra });
async function supportRequest(msg) {
  const text = String(msg.text || msg.caption || "");
  // 18.12: the mod (2.1.156, «Значок за поддержку» → «Пришли чек и ID») copies «SkyTok ID: <uid>\nTikTok: @<ник>\nЧек: …»;
  // the uid is taken as written (a string, never a Number), «Чек:» may be empty when the receipt is a photo.
  const sid = (text.match(/sky\s*tok\s*id[^\S\n]*[:#№]?[^\S\n]*(\d{1,30})(?!\d)/i) || [])[1];
  const checkLine = ((text.match(/(?:^|\n)[^\S\n]*чек[^\S\n]*:[^\S\n]*([^\n]*)/i) || [])[1] || "").trim();
  let order = (text.match(/(?:заказа?|операци[ия])[^\S\n]*[:#№]?[^\S\n]*([A-Za-z0-9-]{4,40})/i) || [])[1];
  if (!order && sid) order = (checkLine.match(/^([A-Za-z0-9-]{4,40})(?:\s|$)/) || [])[1];
  const handle = (text.match(/(?:tik\s*tok|юзернейм|username|ник)[^\S\n]*[:]?[^\S\n]*@?([A-Za-z0-9._]{2,24})/i) || [])[1];
  if (sid) return supportById(msg, sid, handle, order, checkLine), true;
  if (!order && !handle) return false;
  const back = replyTo(msg), direct = !!back.topic;
  const say = (t) => sendBack(back, t);
  const chat = msg.chat.id;
  const link = (text.match(/https?:\/\/\S+/) || [])[0];
  const receipt = msg.photo?.length || msg.document || link;
  if (!order || !handle || (!receipt && !direct)) return say("Не хватает " + [!order && "номера операции", !handle && "юзернейма TikTok", !receipt && !direct && "чека (скриншот, файл или ссылка)"].filter(Boolean).join(", ") + ".\n\n" + (direct ? SUPPORT_DIRECT_HELP : SUPPORT_HELP)), true;
  const key = order.toUpperCase();
  const prev = supportOrders[key];
  if (prev && prev.state !== "no") return say(prev.state === "done" ? "Эта операция уже использована." : "Эта операция уже на проверке."), true;
  const mine = Object.values(supportOrders).filter((o) => o.tg === String(msg.from.id) && Date.now() - o.at < 86400_000).length;
  if (mine >= 5) return say("Слишком много заявок за сутки. Попробуй завтра."), true;
  const { uid, profile, notFound } = await resolve(handle);
  if (!uid) return say(`Не нашёл @${esc(notFound || handle)} в TikTok. Пришли точный юзернейм, как в профиле TikTok после @, вместе с номером операции ещё раз.`), true;
  supportOrders[key] = { uid, handle: profile?.uniqueId || handle, tg: String(msg.from.id), tgName: msg.from.username || msg.from.first_name || "", at: Date.now(), state: "pending",
    ...(direct ? { back } : {}) };
  save("support-orders.json", supportOrders);
  await tg("copyMessage", { chat_id: OWNER_ID, from_chat_id: chat, message_id: msg.message_id }).catch(() => {});
  await send(OWNER_ID, `💖 Заявка на Supporter\nОперация: <code>${esc(key)}</code>\nTikTok: @${esc(supportOrders[key].handle)} (<code>${uid}</code>)\n` +
    `От: ${msg.from.username ? "@" + esc(msg.from.username) : esc(msg.from.first_name || "")} (<code>${msg.from.id}</code>)${direct ? ", директ канала" : ""}\n` +
    `Найди эту операцию в истории ЮMoney и проверь сумму от 200 ₽.${receipt ? "" : " Чека нет."}`,
    { reply_markup: { inline_keyboard: [[{ text: "✅ Выдать Supporter", callback_data: `sp:${key}` }, { text: "✖ Отклонить", callback_data: `sx:${key}` }]] } });
  return say(`Заявка принята: операция <code>${esc(key)}</code>, @${esc(supportOrders[key].handle)}. Как владелец проверит оплату, значок придёт сам.`), true;
}
// 18.12: the owner's donations summary (GET /donate/admin/stats on this machine, the owner's token).
async function donateView() {
  const s = await econApi("GET", "/donate/admin/stats");
  const r = (k) => (k / 100).toLocaleString("ru-RU", { maximumFractionDigits: 2 });
  const row = (name, x) => `<b>${name}</b>: ${x.payments} платеж(ей), ${r(x.paid_k)} ₽ от людей, зачислено ${r(x.credited_k)} ₽; ` +
    `Supporter выдано ${x.supporters}; ждут сверки ${x.review}`;
  // 19.12: YooMoney has no automatic withdrawal and no API for wallet → card (help pages 536232, 536332, 19.12): the
  // owner withdraws by hand in the app («Переводы» → «На банковскую карту»), 3 % + 45 ₽, 100 ₽ … 75 000 ₽ a transfer.
  const left = s.to_withdraw_k / 100;
  const onCard = left >= 100 ? Math.floor((left - 45) / 1.03) : 0;
  const text = "💖 <b>Донаты ЮMoney</b>\n\n" + [["Сегодня (МСК)", s.today], ["7 дней", s.week], ["30 дней", s.month], ["Всё время", s.all]]
    .map(([n, x]) => row(n, x)).join("\n") +
    `\n\n⭐ <b>Звёзды</b> (ручные отметки): сегодня ${s.today.stars}, 30 дней ${s.month.stars}, всё время ${s.all.stars}. ` +
    "Отметить: <code>звёзды 100 @ник</code>." +
    `\n\n<b>К выводу: ${r(s.to_withdraw_k)} ₽</b> (зачислено ${r(s.credited_k)} ₽, отмечено выведенным ${r(s.withdrawn_k)} ₽).` +
    (onCard ? ` На карту придёт около ${onCard.toLocaleString("ru-RU")} ₽.` : "") +
    "\nВывод только вручную: ЮMoney → «Переводы» → «На банковскую карту». Комиссия 3 % + 45 ₽, от 100 до 75 000 ₽ за перевод, " +
    "100 000 ₽ в день. Автовывода и API вывода на карту у ЮMoney нет. После вывода отметь: <code>выведено 1500</code>." +
    `\nАвтовыдача значка: ${s.config?.auto ? "включена" : "выключена (нужны кошелёк, секрет уведомлений и DONATE_AUTO=1 в /etc/skytok/env)"}.`;
  return { text, markup: { inline_keyboard: [[{ text: "🔄 Обновить", callback_data: "dn" }, { text: "Кабинет ЮMoney", url: "https://yoomoney.ru/transfer" }]] } };
}
// A request by SkyTok ID (the mod's form): no TikTok lookup, the uid is the one the mod showed. Without an operation number
// the key is the uid and the time; one open request per uid.
async function supportById(msg, uid, handle, order, checkLine) {
  const back = replyTo(msg), direct = !!back.topic;
  const say = (t) => sendBack(back, t);
  const link = (String(msg.text || msg.caption || "").match(/https?:\/\/\S+/) || [])[0];
  const receipt = msg.photo?.length || msg.document || link || (checkLine && checkLine.length >= 4);
  if (!receipt && !direct) return say("Не хватает чека: приложи скриншот или файл к этому же сообщению либо ссылку на чек.\n\n" + SUPPORT_HELP);
  const open = Object.entries(supportOrders).find(([, o]) => o.uid === uid && o.state === "pending");
  if (open) return say(`Заявка для SkyTok ID <code>${esc(uid)}</code> уже на проверке.`);
  const key = order ? order.toUpperCase() : `ID${uid}-${Date.now().toString(36).toUpperCase()}`;
  const prev = supportOrders[key];
  if (prev && prev.state !== "no") return say(prev.state === "done" ? "Эта операция уже использована." : "Эта операция уже на проверке.");
  const mine = Object.values(supportOrders).filter((o) => o.tg === String(msg.from.id) && Date.now() - o.at < 86400_000).length;
  if (mine >= 5) return say("Слишком много заявок за сутки. Попробуй завтра.");
  supportOrders[key] = { uid, handle: handle || uid, tg: String(msg.from.id), tgName: msg.from.username || msg.from.first_name || "", at: Date.now(), state: "pending",
    byId: true, ...(direct ? { back } : {}) };
  save("support-orders.json", supportOrders);
  await tg("copyMessage", { chat_id: OWNER_ID, from_chat_id: msg.chat.id, message_id: msg.message_id }).catch(() => {});
  await send(OWNER_ID, `💖 Заявка на Supporter (из SkyTok)\nSkyTok ID: <code>${esc(uid)}</code>${handle ? `, TikTok @${esc(handle)}` : ""}\n` +
    `${order ? `Операция: <code>${esc(order)}</code>\n` : ""}От: ${msg.from.username ? "@" + esc(msg.from.username) : esc(msg.from.first_name || "")} (<code>${msg.from.id}</code>)${direct ? ", директ канала" : ""}\n` +
    `Проверь перевод от 200 ₽ в истории ЮMoney.${checkLine ? `\nЧек: ${esc(checkLine.slice(0, 200))}` : ""}`,
    { reply_markup: { inline_keyboard: [[{ text: "✅ Выдать Supporter", callback_data: `sp:${key}` }, { text: "✖ Отклонить", callback_data: `sx:${key}` }]] } });
  return say(`Заявка принята: SkyTok ID <code>${esc(uid)}</code>. Как владелец проверит оплату, значок придёт сам.`);
}
async function supportDecision(cb, kind, key) {
  const o = supportOrders[key];
  if (!o) return answer(cb, "Заявки нет.");
  if (o.state !== "pending") return answer(cb, o.state === "done" ? "Уже выдано." : "Уже отклонено.");
  if (kind === "sp") {
    await editEntry(o.uid, null, (en, doc) => {
      if (!en.badges.includes("supporter")) { en.badges.push("supporter"); en.grants.supporter = grantRecord(doc); }
    });
    await noteGrant(o.uid, "supporter", cb.from);
    econApi("POST", "/donate/admin/manual", { kind: "grant", uid: o.uid, note: key }).catch((err) => console.error("donate mark:", err.message));
    o.state = "done";
    sendBack(o.back || { chat: o.tg }, `Готово: ${o.byId && o.handle === o.uid ? `SkyTok ID <code>${esc(o.uid)}</code>` : "@" + esc(o.handle)} получил значок Supporter. Спасибо за поддержку! Значок появится в SkyTok в течение минуты.`).catch(() => {});
  } else {
    o.state = "no";
    sendBack(o.back || { chat: o.tg }, `Заявку по операции <code>${esc(key)}</code> не подтвердили. Если это ошибка, пришли чек ещё раз или напиши владельцу.`).catch(() => {});
  }
  o.decided = Date.now();
  save("support-orders.json", supportOrders);
  await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id, parse_mode: "HTML", ...NO_PREVIEW,
    text: `${esc(cb.message.text || "")}\n\n${kind === "sp" ? "✅ Выдано" : "✖ Отклонено"}` }).catch(() => {});
  return answer(cb, kind === "sp" ? "Supporter выдан" : "Отклонено");
}

async function onMessage(msg) {
  if (msg?.via_bot?.id === botId) { noteViaCard(msg); return; }   // a card sent «via @SkyTok_Robot» into a chat the bot is in
  if (!msg?.from || msg.from.is_bot) return;
  const priv = msg.chat.type === "private";
  if (priv) rememberUser(msg.from);
  const text = String(msg.text || "").trim();
  if (isAdmin(msg.from) && await continueCustom(msg)) return;   // answers to the custom badge questions (any chat)

  // «/card <query>» (or /card@bot) in a chat the bot is in. Everything else in groups is ignored.
  const cmd = text.match(/^\/card(?:@(\w+))?(?:\s+(\S+))?/i);
  if (cmd && (!cmd[1] || cmd[1].toLowerCase() === botName.toLowerCase())) {
    if (!isAdmin(msg.from)) return;
    if (!cmd[2]) return send(msg.chat.id, "Напиши: <code>/card ID или @юзернейм</code>", { reply_to_message_id: msg.message_id });
    return postCard(msg, cmd[2]);
  }
  // 2.1.61: the owner names the supporters' chat by sending /supportchat in it.
  if (/^\/supportchat(@\w+)?$/i.test(text) && isOwner(msg.from) && msg.chat.type !== "private") {
    supportChat = { id: String(msg.chat.id), title: msg.chat.title || "" };
    save("support-chat.json", supportChat);
    return send(msg.chat.id, "Это чат поддержавших: бот будет принимать сюда людей с пропуском из SkyStore. Дай боту право приглашать участников.");
  }
  if (msg.chat.is_direct_messages) { if (!msg.sender_chat && !isAdmin(msg.from)) await supportRequest(msg); return; }   // the channel's direct messages: only the form
  if (!priv) { await groupBug(msg).catch((err) => console.error("group bug:", err.message)); return; }

  const low = text.toLowerCase();
  const link = text.match(/^\/start\s+link_([a-z0-9]{16})$/);
  if (link) return startLink(msg, link[1]);
  // 20.12 SkyID: sign-in or adding Telegram on skytok.site/id — the person who pressed Start is the Telegram identity;
  // the browser that started the attempt gets the session (skyid.mjs tgConfirm / tgPoll).
  const sid = text.match(/^\/start\s+sid_([a-z0-9]{16})$/);
  if (sid) {
    try {
      const r = await fetch(`${BADGES_BASE}/skyid/bot/tg/${sid[1]}`, {
        method: "POST", headers: { "content-type": "application/json", authorization: `Bearer ${WT}` },
        body: JSON.stringify({ tg_id: String(msg.from.id), tg_username: msg.from.username || "",
          tg_name: [msg.from.first_name, msg.from.last_name].filter(Boolean).join(" ") }),
      });
      const j = await r.json().catch(() => ({}));
      if (r.ok) return send(msg.chat.id, j.purpose === "add" ? "Telegram подключён к SkyID. Вернитесь в браузер." : "Вход в SkyID подтверждён. Вернитесь в браузер.");
      return send(msg.chat.id, r.status === 410 ? "Эта попытка входа устарела. Начните вход на сайте заново." : "Не получилось подтвердить вход. Попробуйте ещё раз.");
    } catch (err) {
      console.error("skyid tg:", err.message);
      return send(msg.chat.id, "Сервер не ответил. Попробуйте ещё раз через минуту.");
    }
  }
  // 2.1.61 (owner 05.12): account verification through the bot — only the Telegram already linked to that TikTok account
  // (from a verified SkyStore session) can confirm it (verify.js approveTg).
  const scm = text.match(/^\/start\s+sc_([a-z0-9]{16})$/);
  if (scm) return startSupportChat(msg, scm[1]);
  const vf = text.match(/^\/start\s+vf_([0-9a-f]{20})$/);
  if (vf) {
    const r = await fetch(`${BADGES_BASE}/verify/tg/${vf[1]}/ok`, {
      method: "POST", headers: { "content-type": "application/json", authorization: `Bearer ${WT}` },
      body: JSON.stringify({ tg_id: String(msg.from.id) }),
    }).catch(() => null);
    const j = r ? await r.json().catch(() => ({})) : {};
    if (r && r.ok) return send(msg.chat.id, `Готово: аккаунт <b>@${esc(j.handle || "")}</b> подтверждён. Вернись в SkyTok, он закончит сам.`);
    if (j.error === "other_tg") return send(msg.chat.id, "Этот Telegram не привязан к тому аккаунту TikTok. Подтверди через Telegram, который ты привязал в SkyStore, или через комментарий.");
    return send(msg.chat.id, "Ссылка устарела. Начни подтверждение в SkyTok ещё раз.");
  }
  if (/^\/start\s+support$/i.test(text) || /^\/support$/i.test(text)) return send(msg.chat.id, SUPPORT_HELP);
  if (!isOwner(msg.from) && await supportRequest(msg)) return;
  // 2.1.71 (07.12, «как рамку получить, SkyTok Robot не работает»): a plain /start got no answer at all, which looked
  // like a dead bot. It gets one short answer; anything else from others stays unanswered as before (2.1.48).
  if (!isOwner(msg.from) && /^\/start$/i.test(text)) return send(msg.chat.id,
    "Это бот SkyTok. Значки и рамки выдаёт владелец, ещё их дают промокоды: введи код в настройках SkyTok. " +
    "Промокоды публикуются в канале @SkyTok_Mod. Значок Supporter за донат: /support");
  if (!isOwner(msg.from)) return;   // 2.1.48: silence for everyone but the owner (the link above stays open)
  if (low === "/start" || low.startsWith("/start ") || low === "/help") return send(msg.chat.id, HELP_OWNER());
  if (low === "/logout") {
    if (isOwner(msg.from)) return send(msg.chat.id, "Владелец остаётся админом всегда.");
    delete admins[String(msg.from.id)]; save("admins.json", admins);
    return send(msg.chat.id, "Вышел из админ-панели.");
  }
  if (isOwner(msg.from)) {
    // 2.1.61: the owner's admin token for the mod's admin panel (the only one that grants supporter / developer now).
    // Sent in this private chat only and deleted after 2 minutes. (Audit 16.12 proposed removing it; kept: the owner uses it.)
    if (/^(токен админки|\/admintoken)$/i.test(text)) {
      if (!process.env.OWNER_WRITE_TOKEN) return send(msg.chat.id, "Токен владельца на сервере не задан.");
      const m = await send(msg.chat.id, `Токен для админки мода (вставь в «Токен сервера»), сообщение удалится через 2 минуты:\n<tg-spoiler><code>${esc(process.env.OWNER_WRITE_TOKEN)}</code></tg-spoiler>`);
      tg("deleteMessage", { chat_id: msg.chat.id, message_id: msg.message_id }).catch(() => {});
      setTimeout(() => tg("deleteMessage", { chat_id: msg.chat.id, message_id: m.message_id }).catch(() => {}), 120_000);
      return;
    }
    // 18.12 (owner, Saved 331124): «Донаты» — only the owner (isOwner = OWNER_ID) and (19.12) only in the private chat:
    // in a group the commands are ignored, so the sums are never shown to other members.
    const dmChat = msg.chat.type === "private";
    if (dmChat && /^(донаты|\/donate|\/donations)$/i.test(text)) {
      const v = await donateView().catch((err) => ({ text: `Не получилось: ${esc(err.message)}.` }));
      return send(msg.chat.id, v.text, v.markup ? { reply_markup: v.markup } : {});
    }
    const wd = dmChat && text.match(/^выведено\s+(\d{1,9}(?:[.,]\d{1,2})?)(?:\s+([\s\S]{1,200}))?$/i);
    if (wd) {
      try { await econApi("POST", "/donate/admin/manual", { kind: "withdraw", amount: wd[1].replace(",", "."), note: wd[2] || "" }); }
      catch (err) { return send(msg.chat.id, `Не получилось: ${esc(err.message)}.`); }
      return send(msg.chat.id, `Отмечен вывод ${esc(wd[1])} ₽. Сводка: <code>донаты</code>`);
    }
    const stx = dmChat && text.match(/^звёзд[ыа]?\s+(\d{1,7})(?:\s+@?([A-Za-z0-9._]{2,24}))?$/i);
    if (stx) {
      let uid = "";
      if (stx[2]) { const r = await resolve(stx[2]); uid = r.uid || ""; if (!uid) return send(msg.chat.id, `Не нашёл @${esc(stx[2])} в TikTok.`); }
      try { await econApi("POST", "/donate/admin/manual", { kind: "stars", amount: Number(stx[1]), ...(uid ? { uid } : {}), note: stx[2] ? "@" + stx[2] : "" }); }
      catch (err) { return send(msg.chat.id, `Не получилось: ${esc(err.message)}.`); }
      return send(msg.chat.id, `Отмечено ⭐ ${esc(stx[1])}${stx[2] ? ` от @${esc(stx[2])}` : ""}. Значок, если нужен, выдай как обычно.`);
    }
    const fnt = text.match(/^(?:шрифт|font)\s+(\S+)\s+(\S+)$/i);
    if (fnt) return fontByText(msg, fnt[1], fnt[2]);
    const bh = text.match(/^(?:баг-?хантер|bughunter|bug\s+hunter)\s+([12])\s+(\S+)$/i);
    if (bh) return bugHunterByText(msg, Number(bh[1]), bh[2]);
    if (/^(промокоды|\/promos)$/i.test(text)) return send(msg.chat.id, await promoListText());
    if (await pwVideo(msg)) return;
    if (await pwNote(msg)) return;
    const pc = text.match(/^(?:промокод|\/promo)(?:\s+([\s\S]+))?$/i);
    if (pc && !(pc[1] || "").trim()) return promoWizard(msg);
    if (pc) return promoCommand(msg, (pc[1] || "").trim());
    if (!ECON_OFF && msg.document && msg.caption && await econPicture(msg, String(msg.caption).trim())) return;
    if (!ECON_OFF && /^(токены|подарки|коллекционный|улучшение|обмен)(\s|$)/i.test(text) && await econCommand(msg, text)) return;
    const st = String(msg.caption || text || "").trim().match(/^стикер(?:\s+([a-z0-9_-]{1,32}))?(?:\s+([\s\S]{1,40}))?$/i);
    if (st) return addSticker(msg, st[1], st[2]);
    if (/^(стикеры|\/stickers)$/i.test(text)) {
      cosmeticsCache.at = 0;
      const list = await cosmeticsList();
      return send(msg.chat.id, list.length ? "✨ <b>Стикеры</b>\n" + list.map((c) => `<code>${esc(c.id)}</code> · ${esc(c.name)}${c.img ? "" : " (без картинки)"}`).join("\n") +
        "\n\nВыдаются промокодом (форма «промокод»). Убрать: <code>стикер id удалить</code>." : "Стикеров пока нет. Пришли PNG с подписью <code>стикер id Название</code>.");
    }
    const fk = (text || String(msg.caption || "").trim()).match(/^фейк(?:\s+([\s\S]+))?$/i);
    if (fk) return fakePromo(msg, (fk[1] || "").trim(), imageFileOf(msg));
    const g = text.match(/^(?:выдать\s+админку|\/grant)\s+(@?\S+)/i);
    if (g) return grantAdminByUsername(msg, g[1]);
    if (/^(админы|\/admins)$/i.test(text)) return send(msg.chat.id, adminsListText(), { reply_markup: adminsListMarkup() });
    if (/^(устройства|\/devices)$/i.test(text)) { const v = await adminDevicesView(); return send(msg.chat.id, v.text, { reply_markup: v.markup }); }
    const ul = text.match(/^(?:\/unlink|отвязать)(?:@\w+)?(?:\s+(\S+))?$/i);
    if (ul) return unlinkTg(msg, ul[1]);
  }
  if (isAdmin(msg.from)) {
    const sig = text.match(/^подпись\s+(.{1,40})$/i);
    if (sig) {
      const id = String(msg.from.id);
      admins[id] = { ...(admins[id] || { username: String(msg.from.username || "").toLowerCase(), at: Math.floor(Date.now() / 1000), by: "owner" }), label: sig[1].trim() };
      save("admins.json", admins);
      return send(msg.chat.id, `В объявлениях: «… от ${esc(sig[1].trim())}».`);
    }
    const q = text.split(/\s+/)[0];
    if (!q) return;
    // A card right here: the panel itself (this chat is private — only the admin sees it).
    const { uid, profile, notFound, bad } = await resolve(q);
    if (bad) return send(msg.chat.id, "Пришли ID аккаунта TikTok или @юзернейм.");
    if (!uid) return send(msg.chat.id, `Не нашёл @${esc(notFound)} в TikTok.`);
    cache.set(uid, { profile, at: Date.now() });
    return openPanel(msg.chat.id, null, { uid, summoner: String(msg.from.id), chat: msg.chat.id, panel: null, card: null, inlinePanel: false });
  }
  // 2.1.48: no admin requests any more (handleLogin is kept for the day the owner opens the bot to admins again).
}

// A public card in a chat the bot is in (/card): «⚙️ Значки» opens the panel in private.
async function postCard(msg, query) {
  const { uid, profile, notFound, bad } = await resolve(query);
  if (bad) return send(msg.chat.id, "Пришли ID аккаунта TikTok или @юзернейм.", { reply_to_message_id: msg.message_id });
  if (!uid) return send(msg.chat.id, `Не нашёл @${esc(notFound)} в TikTok.`, { reply_to_message_id: msg.message_id });
  const e = await withRec(entryOf(await getDoc("badges"), uid), uid);
  return send(msg.chat.id, cardText(uid, profile, e), { reply_markup: publicKeyboard(String(msg.from.id), uid) });
}

// Inline mode: «@SkyTok_Robot <query>» anywhere → a card sent «via @SkyTok_Robot».
const latestInline = new Map();   // tg id -> latest inline query id (older answers are dropped)
async function onInline(q) {
  rememberUser(q.from);
  latestInline.set(String(q.from.id), q.id);
  const reply = (results, extra = {}) => tg("answerInlineQuery", { inline_query_id: q.id, results, cache_time: 0, is_personal: true, ...extra }).catch(() => {});
  if (!isAdmin(q.from)) return;
  const query = String(q.query || "").trim().split(/\s+/)[0] || "";
  const ready = /^@?[A-Za-z0-9._]{2,40}$/.test(query) && !(/^\d+$/.test(query) && query.length < 6);
  if (!ready) return reply([], { button: { text: "Напиши ID или @юзернейм TikTok", start_parameter: "help" } });
  const { uid, profile } = await resolve(query);
  if (latestInline.get(String(q.from.id)) !== q.id) return;   // the person kept typing
  if (!uid) return reply([], { button: { text: `Не нашёл ${query} в TikTok`, start_parameter: "help" } });
  const e = entryOf(await getDoc("badges"), uid);
  const handle = profile?.uniqueId || e.name;
  const desc = [handle ? "@" + handle : uid, profile?.stats ? `${num(profile.followers)} подписчиков` : null,
    e.badges.length ? `значки: ${e.badges.map((b) => badgeName(b, e)).join(", ")}` : "значков нет"].filter(Boolean).join(" · ");
  reply([{
    type: "article", id: `u${uid}`.slice(0, 64), title: profile?.nickname || handle || uid, description: desc.slice(0, 200),
    ...(profile?.avatar ? { thumbnail_url: profile.avatar } : {}),
    input_message_content: { message_text: cardText(uid, profile, e), parse_mode: "HTML", ...NO_PREVIEW },
    reply_markup: publicKeyboard(String(q.from.id), uid),
  }]);
}

async function onCallback(cb) {
  rememberUser(cb.from);
  const [kind, a, b] = String(cb.data || "").split(":");
  const me = String(cb.from.id);

  // 2.1.21: linking a Telegram to a Sky Patcher account — the person who pressed is the Telegram that gets linked.
  if (kind === "tl" && /^[a-z0-9]{16}$/.test(a || "")) return confirmLink(cb, a);
  if (kind === "tx") {
    await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id, text: "Отменено." }).catch(() => {});
    return answer(cb);
  }

  // 2.1.9: a device asks for an account's badge binding (POST /rebind/<uid> from the mod); any admin decides.
  if (kind === "dn") {   // 18.12: the owner's donations summary, «Обновить» (19.12: private chat only)
    if (!isOwner(cb.from) || cb.message?.chat?.type !== "private") return answer(cb);
    const v = await donateView().catch((err) => ({ text: `Не получилось: ${esc(err.message)}.` }));
    await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id, parse_mode: "HTML", ...NO_PREVIEW,
      text: v.text, ...(v.markup ? { reply_markup: v.markup } : {}) }).catch(() => {});
    return answer(cb, "Обновлено");
  }
  if (kind === "sp" || kind === "sx") {   // 2.1.65: a Supporter request from a receipt (CloudTips, since 18.12 YooMoney)
    if (!isOwner(cb.from)) return answer(cb);
    return supportDecision(cb, kind, String(cb.data).split(":").slice(1).join(":"));
  }
  if (kind === "rr") {   // 2.1.64: «Отозвать награду» under an activation
    if (!isOwner(cb.from)) return answer(cb);
    if (!/^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(a || "") || !/^\d{1,30}$/.test(b || "")) return answer(cb);
    try {
      const r = await badgesApi("POST", `/promo/${a}/takeback`, { uid: b });
      console.log(`promo ${a} take back from ${b} by tg ${cb.from.id}: ${r.taken}`);
      const note = r.already ? "Уже было отозвано." : r.taken ? `Отозвано: ${r.taken}.` : "Нечего отзывать: выданное уже снято или выдано заново кем-то ещё.";
      await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id, parse_mode: "HTML", ...NO_PREVIEW,
        text: `${cb.message.text ? esc(cb.message.text) : ""}\n\n↩️ ${note}` }).catch(() => {});
      return answer(cb, note);
    } catch (err) { return answer(cb, "Ошибка: " + err.message.slice(0, 150), true); }
  }
  if (kind === "tb") {   // 22.12: the creator's beta → the testers' beta
    if (!isOwner(cb.from)) return answer(cb);
    const dir = path.join(process.env.SKYTOK_DATA || "/var/lib/skytok", "releases");
    const get = async (k) => { try { return fs.readFileSync(path.join(dir, k), "utf8"); } catch { return null; } };
    const put = async (k, v) => { const f = path.join(dir, k); fs.mkdirSync(path.dirname(f), { recursive: true }); fs.writeFileSync(f + ".up", v); fs.renameSync(f + ".up", f); };
    const r = await toBeta(get, put, String(cb.data).slice(3)).catch((err) => ({ status: 500, body: { error: err.message } }));
    const note = r.status === 200 ? (r.body.already ? "Уже в бете саппортов." : "Перенесено в бету саппортов.") : r.status === 404 ? "Этой сборки нет в бете создателя." : `Не получилось: ${r.body.error}`;
    await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id, parse_mode: "HTML", ...NO_PREVIEW,
      text: `${cb.message.text ? esc(cb.message.text) : ""}\n\n${r.status === 200 ? "✅" : "⚠️"} ${esc(note)}` }).catch(() => {});
    return answer(cb, note);
  }
  if (kind === "pw") {
    if (!isOwner(cb.from)) return answer(cb);
    const rest = String(cb.data).split(":");
    return pwCallback(cb, rest[1], rest.slice(2).join(":"));
  }
  if (kind === "pr" || kind === "pt") {
    if (!isOwner(cb.from)) return answer(cb);
    if (!/^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$/.test(a || "")) return answer(cb);
    try {
      const r = await badgesApi("POST", `/promo/${a}/revoke`, { takeBack: kind === "pt" });
      console.log(`promo ${a} revoked${kind === "pt" ? " + take back" : ""} by tg ${cb.from.id}`);
      await promoInfo(cb.message.chat.id, a, { chat_id: cb.message.chat.id, message_id: cb.message.message_id });
      return answer(cb, kind === "pt" ? `Отозван, забрано значков: ${r.taken}` : "Отозван");
    } catch (err) { return answer(cb, "Ошибка: " + err.message.slice(0, 150), true); }
  }

  if (kind === "rb" || kind === "rx") {
    if (!isAdmin(cb.from)) return answer(cb, "Только для админов.", true);
    if (!/^\d{5,30}$/.test(a || "")) return answer(cb);
    const ok = kind === "rb";
    const r = await fetch(`${BADGES_BASE}/rebind/${a}${ok ? "/ok" : ""}`, {
      method: ok ? "POST" : "DELETE", headers: { authorization: `Bearer ${WT}` },
    });
    const done = r.status === 200, gone = r.status === 404;
    const who = cb.from.username ? "@" + cb.from.username : String(cb.from.id);
    const line = done ? (ok ? `✅ Привязано к новому устройству (${esc(who)})` : `❌ Отказано (${esc(who)})`)
      : gone ? "Запрос уже обработан." : `Ошибка сервера: ${r.status}`;
    console.log(`rebind ${a}: ${ok ? "approve" : "refuse"} by tg ${cb.from.id} → ${r.status}`);
    await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id,
      text: `${cb.message.text || ""}\n\n${line}`.slice(0, 4000), parse_mode: "HTML" }).catch(() => {});
    return answer(cb, done ? (ok ? "Привязано" : "Отказано") : gone ? "Уже обработано" : "Ошибка");
  }

  if (kind === "ad") {
    if (!isOwner(cb.from)) return answer(cb, "Только для владельца.", true);
    if (!/^[0-9a-f]{24}$/.test(a || "")) return answer(cb);
    const r = await fetch(`${BADGES_BASE}/mod/admin/devices/${a}`, { method: "DELETE", headers: { authorization: `Bearer ${WT}` } }).catch(() => null);
    console.log(`admin device ${a} forgotten by tg ${cb.from.id} → ${r?.status}`);
    const v = await adminDevicesView();
    await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id, text: v.text, parse_mode: "HTML",
      ...(v.markup ? { reply_markup: v.markup } : {}) }).catch(() => {});
    return answer(cb, r?.status === 200 ? "Отключено" : r?.status === 404 ? "Уже отключено" : "Ошибка");
  }
  // Owner-only: admin requests and the admins list.
  if (kind === "ap" || kind === "dn" || kind === "rv") {
    if (!isOwner(cb.from)) return answer(cb, "Только для владельца.", true);
    if (!/^\d{3,15}$/.test(a || "")) return answer(cb);
    if (kind === "rv") {
      if (a === OWNER_ID) return answer(cb, "Владельца не отозвать.", true);
      const was = admins[a]; delete admins[a]; save("admins.json", admins);
      if (was) send(a, "Владелец отозвал твою админку SkyTok-бота.").catch(() => {});
      console.log(`admin revoked: tg ${a}`);
      await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id, text: adminsListText(),
        parse_mode: "HTML", reply_markup: adminsListMarkup() }).catch(() => {});
      return answer(cb, was ? `Отозвано: @${was.username || a}` : "Уже не админ");
    }
    const req = requests[a];
    delete requests[a]; save("requests.json", requests);
    if (kind === "ap") {
      admins[a] = { username: req?.username || users[a]?.username || "", at: Math.floor(Date.now() / 1000), by: "approved" };
      save("admins.json", admins);
      send(a, "Владелец одобрил: админ-панель открыта. /start — как пользоваться.").catch(() => {});
      console.log(`admin approved: tg ${a}`);
    } else {
      send(a, "Владелец отказал в доступе к админке.").catch(() => {});
      console.log(`admin denied: tg ${a}`);
    }
    await tg("editMessageText", { chat_id: cb.message.chat.id, message_id: cb.message.message_id,
      text: `${kind === "ap" ? "✅ Выдано" : "❌ Отказано"}: @${esc(req?.username || a)} (id <code>${a}</code>)`, parse_mode: "HTML" }).catch(() => {});
    return answer(cb, kind === "ap" ? "Админка выдана" : "Отказано");
  }

  // The public card's «⚙️ Значки»: only the person who called the card, and only while they are an admin.
  if (kind === "m") {
    if (me !== a) return answer(cb, "Эта кнопка только у того, кто вызвал карточку.", true);
    if (!isAdmin(cb.from)) return answer(cb, "Нет доступа к админке SkyTok.", true);
    if (!/^\d{5,25}$/.test(b || "")) return answer(cb);
    const card = cb.inline_message_id ? { inline: cb.inline_message_id } : cb.message ? { chat: cb.message.chat.id, msg: cb.message.message_id } : null;
    // The chat of the card: a chat message's own, or the chat a «via» card was seen in (the bot is a member there).
    const seen = cb.inline_message_id ? viaCards.get(`${me}:${b}`) : null;
    const chat = cb.message?.chat?.id ?? seen?.chat ?? null;
    const replyTo = cb.message?.message_id ?? seen?.msg ?? null;
    // Only one open panel per card.
    const open = Object.entries(sessions).find(([, x]) => x.uid === b && x.summoner === me && JSON.stringify(x.card) === JSON.stringify(card));
    if (open) { await closePanel(open[0]); }
    await openPanel(chat, replyTo, { uid: b, summoner: me, chat, panel: null, card, inlinePanel: !chat });
    return answer(cb, chat ? "Панель — сообщением ниже" : "Карточка стала панелью — «Готово» вернёт её");
  }

  // Panel buttons: the session's summoner only.
  const s = sessions[a];
  if (!s) return answer(cb, "Панель устарела — нажми «⚙️ Значки» ещё раз.", true);
  if (s.summoner !== me || !isAdmin(cb.from)) return answer(cb, "Эта панель не твоя.", true);
  const uid = s.uid;
  try {
    if (kind === "d") { await closePanel(a); return answer(cb, "Готово"); }
    if (kind === "r") {
      cache.delete(uid);
      const e = entryOf(await getDoc("badges"), uid);
      await drawPanel(s, a, e);
      if (!s.inlinePanel) await drawCard(s, e);
      return answer(cb, "Обновлено");
    }
    if (kind === "c") { await startCustom(a, cb.from.id); return answer(cb, "Пустой или настроить сейчас?"); }
    if (kind === "q") {   // back / cancel
      dropPending(a);
      await drawPanel(s, a);
      return answer(cb, "Отменено");
    }
    if (kind === "ce") {
      const st = pendingFor(a);
      dropPending(a);
      if (!st) return answer(cb);
      const { e } = await createCustom(s, a, { title: "Свой значок", desc: "Настрой его в SkyTok: название, описание и картинку." });
      await drawPanel(s, a, e);
      if (!s.inlinePanel) await drawCard(s, e);
      return answer(cb, "Выдан пустой значок — настроит в SkyTok");
    }
    if (kind === "cn") {
      const st = pendingFor(a);
      if (!st) return answer(cb);
      await beginSetup(a, cb.from.id);
      return st.inPanel ? answer(cb, "Отправляй в чат — сообщения сразу удаляются")
                        : tg("answerCallbackQuery", { callback_query_id: cb.id, url: `https://t.me/${botName}` }).catch(() => answer(cb, "Вопросы — в личке с ботом"));
    }
    if (kind === "x") {   // skip the description / the picture
      const st = pendingFor(a);
      if (!st || st.choose || !st.title) return answer(cb);
      if (st.step === "desc") st.desc = "";
      await nextStep(st, null);
      return answer(cb, "Пропущено");
    }
    if (kind === "p" && isCustom(b || "")) {
      const e = entryOf(await getDoc("badges"), uid);
      if (!e.custom[b]) return answer(cb, "Этого значка уже нет.", true);
      await askImage(a, cb.from.id, b, e.custom[b].title || b, s.chat || cb.from.id);
      return s.chat ? answer(cb, "Пришли фото ответом на вопрос бота")
                    : tg("answerCallbackQuery", { callback_query_id: cb.id, url: `https://t.me/${botName}` }).catch(() => answer(cb, "Пришли фото в личку боту"));
    }
    if (kind === "f") {   // 2.1.4: give / take the frame «Лучи» (the owner only)
      if (!isOwner(cb.from)) return answer(cb, "Рамки выдаёт только владелец.", true);
      let on = false;
      const profile = cache.get(uid)?.profile;
      const e = await editEntry(uid, profile, (en) => {
        if (en.frame === "rays") { delete en.frame; delete en.frameAt; delete en.frameBy; }
        else { en.frame = "rays"; en.frameAt = Math.floor(Date.now() / 1000); en.frameBy = "nebeesny"; on = true; }
      });
      console.log(`${on ? "+" : "-"}frame rays -> ${uid} by tg ${me}`);
      await drawPanel(s, a, e);
      if (!s.inlinePanel) await drawCard(s, e);
      return answer(cb, on ? "Рамка «Лучи» выдана" : "Рамка снята");
    }
    if (kind === "rc" || kind === "nr") {   // 2.1.7: recommend (asks the reason) / take it back; 2.1.17: «nr» — not recommended
      const cur = await recOf(uid);
      const wantBad = kind === "nr";
      if (cur && (cur.kind === "bad") === wantBad) {
        await setRec(uid, false);
        console.log(`-rec -> ${uid} by tg ${me}`);
        const e = await withRec(entryOf(await getDoc("badges"), uid), uid);
        const name = cache.get(uid)?.profile?.uniqueId || e.name;
        await announce(s, wantBad ? `${name ? `@${esc(name)}` : `<code>${esc(uid)}</code>`} больше не отмечен как не рекомендуемый`
                                  : `${name ? `@${esc(name)}` : `<code>${esc(uid)}</code>`} больше не рекомендован в SkyTok`);
        await drawPanel(s, a, e);
        if (!s.inlinePanel) await drawCard(s, e);
        return answer(cb, wantBad ? "Отметка снята" : "Рекомендация снята");
      }
      dropPending(a);
      const chat = s.chat || cb.from.id;
      await ask({ token: a, chat, user: cb.from.id, step: wantBad ? "notrec" : "rec" }, cb.from.id,
        wantBad ? "напиши, почему аккаунт не рекомендуется, ответом на это сообщение (до 140 символов). «-» — без причины."
                : "напиши причину рекомендации ответом на это сообщение (до 140 символов). «-» — без причины.");
      return s.chat ? answer(cb, "Напиши причину ответом на вопрос бота")
                    : tg("answerCallbackQuery", { callback_query_id: cb.id, url: `https://t.me/${botName}` }).catch(() => answer(cb, "Причину — в личку боту"));
    }
    if (kind === "fm" && FRAMES.some(([id]) => id === b)) {
      let on = false;
      const ids = FRAME_SET[b] || [b];   // cat ears: both looks at once
      const profile = cache.get(uid)?.profile;
      const e = await editEntry(uid, profile, (en) => {
        if (ids.some((x) => en.frames.includes(x))) en.frames = en.frames.filter((x) => !ids.includes(x));
        else { en.frames.push(...ids); on = true; }
      });
      e.frames = e.frames || [];
      for (const x of ids) await noteGrant(uid, "frame:" + x, on ? cb.from : null);
      console.log(`${on ? "+" : "-"}frame ${ids.join("+")} -> ${uid} by tg ${me}`);
      const title = (FRAME_BUTTONS.find(([id]) => id === ids[0]) || FRAMES.find(([id]) => id === b))[1];
      const name = profile?.uniqueId || e.name;
      const whoTT = name ? `@${esc(name)}` : `<code>${esc(uid)}</code>`;
      await announce(s, on ? `${whoTT} получил рамку «${title}» SkyTok от ${esc(labelOf(s.summoner))} 🐱` : `${whoTT} больше не носит рамку «${title}»`);
      await drawPanel(s, a, e);
      if (!s.inlinePanel) await drawCard(s, e);
      return answer(cb, on ? `Рамка «${title}» выдана` : "Рамка снята");
    }
    if (kind === "bh" && (b === "1" || b === "2")) {
      const profile = cache.get(uid)?.profile;
      const { e, changed, lvl } = await giveBugHunter(uid, Number(b), profile);
      if (!changed) return answer(cb, "Уровень не меняется: понизить нельзя.");
      await noteGrant(uid, "bughunter", cb.from);
      console.log(`bughunter ${lvl} -> ${uid} by tg ${me}`);
      const name = profile?.uniqueId || e.name;
      await announce(s, `${name ? `@${esc(name)}` : `<code>${esc(uid)}</code>`} получил значок баг-хантера ${lvl} уровня SkyTok от ${esc(labelOf(s.summoner))} 🐞`);
      await drawPanel(s, a, e);
      if (!s.inlinePanel) await drawCard(s, e);
      return answer(cb, `Bug Hunter ${lvl}`);
    }
    if (kind === "g" && b && (OWNER_ONLY.has(b) || isCustom(b)) && !isOwner(cb.from))
      return answer(cb, "Этот значок выдаёт только владелец.", true);
    if (kind === "g" && b && ((TITLES[b] && b !== "owner") || isCustom(b))) {
      let added = false, before = null;
      const profile = cache.get(uid)?.profile;
      const e = await editEntry(uid, profile, (en, doc) => {
        before = { custom: { ...en.custom } };
        if (en.badges.includes(b)) {
          en.badges = en.badges.filter((x) => x !== b);
          delete en.grants[b];
          if (isCustom(b)) delete en.custom[b];
        } else {
          en.badges.push(b);
          en.grants[b] = grantRecord(doc);
          added = true;
        }
      });
      console.log(`${added ? "+" : "-"}${b} -> ${uid} by tg ${me}`);
      await noteGrant(uid, b, added ? cb.from : null);
      const named = added ? e : { ...e, custom: before.custom };   // a removed custom badge is named from before
      await announce(s, grantLine(s, uid, named, b, added, profile));
      await drawPanel(s, a, e);
      if (!s.inlinePanel) await drawCard(s, e);
      return answer(cb, `${added ? "Выдан" : "Снят"}: ${badgeName(b, named)}`);
    }
    return answer(cb);
  } catch (err) {
    console.error("callback:", err.message);
    return answer(cb, "Ошибка: " + err.message.slice(0, 150), true);
  }
}

// 2.1.9: rebind requests from the mod («Попросить перепривязку»), shown once to the owner and every admin.
// 2.1.49 (owner 03.12: «все активации промокодов скидываются мне через бота: промокод и юзернейм»): every new
// redemption in promo.json goes to the owner once (seen counts per code survive a restart).
let promoSeen = load("promo-seen.json", null);   // code -> redeemers already announced; null = first run, nothing old is sent
async function pollPromo() {
  const all = await badgesApi("GET", "/promo.json");
  const first = promoSeen === null;
  if (first) promoSeen = {};
  let changed = first;
  for (const [code, p] of Object.entries(all)) {
    const rs = Array.isArray(p.redeemers) ? p.redeemers : [];
    const seen = promoSeen[code] || 0;
    if (rs.length === seen) continue;
    promoSeen[code] = rs.length; changed = true;
    if (first) continue;
    // 2.1.64 (owner 06.12: «мне должно приходить каждое уведомление об активации промокода, награде, и кнопка
    // „отозвать награду“»): every activation on its own, with what it gave and a button that takes that back.
    const cat = await cosmeticsList().catch(() => []);
    for (const r of rs.slice(seen)) {
      const title = (b) => b.startsWith("frame:") ? "рамка «" + ((FRAMES.find(([id]) => id === b.slice(6)) || [0, b.slice(6)])[1]) + "»"
        : b.startsWith("cosmetic:") ? "стикер «" + ((cat.find((c) => c.id === b.slice(9)) || {}).name || b.slice(9)) + "»" : (TITLES[b] || b);
      const gave = p.fake ? ({ screamer: "фейк-скример", text: "фейк-текст", video: "фейк-видео" }[p.fake.kind] || "фейк")
        : r.gave?.length ? r.gave.map(title).join(", ") : "ничего нового (всё уже было)";
      const who = r.name ? "@" + esc(r.name) : `<code>${r.uid}</code>`;
      const markup = !p.fake && r.gave?.length ? { inline_keyboard: [[{ text: "Отозвать награду", callback_data: `rr:${code}:${r.uid}` }]] } : undefined;
      send(OWNER_ID, `🎟 ${who} активировал <code>${code}</code>${r.step != null ? ` (ступень ${r.step + 1})` : ""}\n` +
        `Получил: ${esc(gave)}\nАктиваций: ${p.used}/${p.uses || "∞"}${p.note ? ` · ${esc(p.note)}` : ""}`,
        markup ? { reply_markup: markup } : {}).catch((err) => console.error("promo notify:", err.message));
    }
  }
  if (changed) save("promo-seen.json", promoSeen);
}

// ---------- 2.1.60 (owner 04.12): news for the owner about everything that matters ----------
// The server writes events to logs/events.jsonl (guessing, bursts, crash reports, sign-ins, disk, its own start); the bot
// also watches by itself: the server answering, new releases (SkyTok public/beta, SkyStore, apps), badges and frames
// given or taken outside the bot. The same kind of news within 10 minutes becomes one message.
const NEWS_WINDOW = 10 * 60_000;
const newsWindows = new Map();   // key -> {until, count, last, lines}
// 2.1.63 (owner 05.12: «иногда в бота не приходит уведомление об активации промо»): the merged message used to carry only
// the last item and a count, so the ones in between were lost; it now lists every one (the newest 40).
function news(key, text, photo) {
  const w = newsWindows.get(key);
  if (w && Date.now() < w.until) { w.count++; w.last = text; (w.lines ||= []).push(text); return; }
  newsWindows.set(key, { until: Date.now() + NEWS_WINDOW, count: 0, last: text, lines: [] });
  if (photo) { sendPhotoFile(OWNER_ID, photo, text).catch((err) => { console.error("news photo:", err.message); send(OWNER_ID, esc(text)).catch(() => {}); }); return; }
  send(OWNER_ID, esc(text)).catch((err) => console.error("news:", err.message));
}
async function sendDocFile(chat, file, caption) {
  const form = new FormData();
  form.append("chat_id", String(chat));
  form.append("caption", String(caption).slice(0, 1000));
  form.append("document", new Blob([fs.readFileSync(file)], { type: "application/gzip" }), path.basename(file));
  const r = await fetch(`${API}/sendDocument`, { method: "POST", body: form });
  const j = await r.json().catch(() => ({}));
  if (!j.ok) throw new Error(j.description || `sendDocument ${r.status}`);
}
// 2.1.61: a bug report's screenshot (a file the server wrote), with the report as its caption.
async function sendPhotoFile(chat, file, caption) {
  const form = new FormData();
  form.append("chat_id", String(chat));
  form.append("caption", String(caption).slice(0, 1000));
  form.append("photo", new Blob([fs.readFileSync(file)], { type: "image/jpeg" }), "bug.jpg");
  const r = await fetch(`${API}/sendPhoto`, { method: "POST", body: form });
  const j = await r.json().catch(() => ({}));
  if (!j.ok) throw new Error(j.description || `sendPhoto ${r.status}`);
  if (String(caption).length > 1000) await send(chat, esc(String(caption).slice(1000)));
}
setInterval(() => {
  const now = Date.now();
  for (const [k, w] of newsWindows) {
    if (now < w.until) continue;
    newsWindows.delete(k);
    if (w.count > 0) {
      const ls = w.lines || [w.last];
      news(k, (ls.length > 40 ? `…и ещё ${ls.length - 40} раньше\n` : "") + ls.slice(-40).join("\n"));   // opens the next window, so a long run keeps merging
    }
  }
}, 30_000).unref();

const EVENTS_FILE = path.join(process.env.SKYTOK_DATA || "/var/lib/skytok", "logs", "events.jsonl");
let eventsAt = load("events-offset.json", null);   // {size} read so far; null = start from the end (no old news)
function pollEvents() {
  let st;
  try { st = fs.statSync(EVENTS_FILE); } catch { return; }
  if (!eventsAt) { eventsAt = { size: st.size }; save("events-offset.json", eventsAt); return; }   // first run: no old news
  if (st.size < eventsAt.size) eventsAt.size = 0;   // the server started a new file
  if (st.size === eventsAt.size) return;
  const fd = fs.openSync(EVENTS_FILE, "r");
  const buf = Buffer.alloc(Math.min(st.size - eventsAt.size, 1 << 20));
  fs.readSync(fd, buf, 0, buf.length, eventsAt.size);
  fs.closeSync(fd);
  const text = buf.toString("utf8");
  const end = text.lastIndexOf("\n");
  if (end < 0) return;
  eventsAt.size += Buffer.byteLength(text.slice(0, end + 1));
  save("events-offset.json", eventsAt);
  for (const line of text.slice(0, end).split("\n")) {
    try {
      const e = JSON.parse(line);
      const photo = e && typeof e.photo === "string" && e.photo.startsWith(path.join(process.env.SKYTOK_DATA || "/var/lib/skytok", "bugs") + "/") ? e.photo : undefined;
      // 24.12 (owner, Saved 337122: «убери уведомления мне о каждом новом скай айди и значке скай айди»)
      if (e && e.kind === "skyid") continue;
      if (e && e.key && e.text) news(e.key, e.text, photo);
      // 2.1.68: the mod's journal sent with a bug report, as a file right after it
      const bugs = path.join(process.env.SKYTOK_DATA || "/var/lib/skytok", "bugs") + "/";
      if (e && typeof e.log === "string" && e.log.startsWith(bugs) && e.log.endsWith(".log.gz") && !e.log.includes(".."))
        sendDocFile(OWNER_ID, e.log, "Журнал к баг-репорту").catch((err) => console.error("bug log:", err.message));
    } catch {}
  }
}

// 2.1.62 (owner 05.12: «убери сообщение на каждый отчёт, максимум сводка раз в сутки»): one message a day (after 09:00
// Moscow) about yesterday's reports in logs-in: how many of each kind, the top three screens and versions.
let reportsDay = load("reports-day.json", { done: "" });
function pollReportsDigest() {
  const now = new Date(Date.now() + 3 * 3600_000);   // Moscow time
  if (now.getUTCHours() < 9) return;
  const yesterday = new Date(now.getTime() - 86400_000).toISOString().slice(0, 10);
  if (reportsDay.done === yesterday) return;
  reportsDay = { done: yesterday };
  save("reports-day.json", reportsDay);
  const dir = path.join(process.env.SKYTOK_DATA || "/var/lib/skytok", "logs-in", yesterday);
  let names = [];
  try { names = fs.readdirSync(dir).filter((n) => n.endsWith(".json.gz")); } catch { return; }
  if (!names.length) return;
  const kinds = {}, screens = {}, vers = {};
  const KIND = { crash: "вылетов", hang: "зависаний", lag: "подтормаживаний", memory: "нехваток памяти", feature: "сбоев функций", ui: "сбоев интерфейса" };
  for (const n of names) {
    try {
      const j = JSON.parse(zlib.gunzipSync(fs.readFileSync(path.join(dir, n)), { maxOutputLength: 1 << 20 }).toString("utf8"));
      kinds[j.kind] = (kinds[j.kind] || 0) + 1;
      if (j.screen) screens[j.screen] = (screens[j.screen] || 0) + 1;
      if (j.ver) vers[j.ver] = (vers[j.ver] || 0) + 1;
    } catch {}
  }
  const top = (o) => Object.entries(o).sort((a, b) => b[1] - a[1]).slice(0, 3).map(([k, v]) => `${k} (${v})`).join(", ");
  const lines = [`Отчёты за ${yesterday.split("-").reverse().join(".")}: ${names.length}.`,
    Object.entries(kinds).map(([k, v]) => `${KIND[k] || k}: ${v}`).join(", ")];
  if (Object.keys(screens).length) lines.push(`Экраны: ${top(screens)}.`);
  if (Object.keys(vers).length) lines.push(`Версии: ${top(vers)}.`);
  news(`reports:${yesterday}`, lines.join("\n"));
}

let downSince = 0, downTold = false;
async function pollHealth() {
  let ok = false;
  try { ok = (await fetch(`${BADGES_BASE}/releases.json`, { signal: AbortSignal.timeout(15_000) })).ok; } catch { ok = false; }
  if (ok) {
    if (downTold) news("health", `Сервер снова отвечает (не отвечал ${Math.max(1, Math.round((Date.now() - downSince) / 60_000))} мин).`);
    downSince = 0; downTold = false;
    return;
  }
  if (!downSince) downSince = Date.now();
  if (!downTold && Date.now() - downSince >= 110_000) { downTold = true; news("health", "Сервер не отвечает уже 2 минуты. systemd перезапускает его сам; если не поднимется, нужен вход на сервер."); }
}

let seenReleases = load("news-releases.json", null);
async function pollReleases() {
  const read = async (pth) => { try { return JSON.parse(fs.readFileSync(path.join(process.env.SKYTOK_DATA || "/var/lib/skytok", "releases", pth), "utf8")); } catch { return null; } };
  const now = {};
  const pub = await read("releases.json"), beta = await read("beta/releases.json");
  if (Array.isArray(pub) && pub[0]) {
    now.public = pub[0].tag_name + "|" + (pub[0].name || "");
    const pv = String(pub[0].body || "").match(/^patcher:\s*(\S+)/m);
    if (pv) now.store = pv[1];
  }
  if (Array.isArray(beta) && beta[0]) now.beta = beta[0].tag_name;
  const creator = await read(CREATOR_FEED);
  if (Array.isArray(creator) && creator[0]) now.creator = creator[0].tag_name;
  const appsDir = path.join(process.env.SKYTOK_DATA || "/var/lib/skytok", "releases", "apps");
  for (const id of (() => { try { return fs.readdirSync(appsDir); } catch { return []; } })()) {
    for (const ch of ["", "beta/"]) {
      const f = await read(`apps/${id}/${ch}releases.json`);
      if (Array.isArray(f) && f[0]) now[`app:${id}:${ch || "public"}`] = `${f[0].version} (${f[0].build})`;
    }
  }
  if (!seenReleases) { seenReleases = now; save("news-releases.json", now); return; }
  if (now.public && now.public !== seenReleases.public) news("rel:public", `Открытый релиз: ${pub[0].name || pub[0].tag_name}.`);
  if (now.beta && now.beta !== seenReleases.beta) news("rel:beta", `Новая бета SkyTok: ${beta[0].name || beta[0].tag_name}.`);
  // 22.12 (owner, Saved 335698): a build in the creator's beta (only the owner sees it) — a button moves it to the testers
  if (now.creator && now.creator !== seenReleases.creator)
    send(OWNER_ID, `Новая сборка в бете создателя: <b>${esc(creator[0].name || creator[0].tag_name)}</b>. Видишь только ты. В бету саппортов — кнопкой.`,
      { reply_markup: { inline_keyboard: [[{ text: "В бету саппортов", callback_data: `tb:${creator[0].tag_name}` }]] } }).catch((err) => console.error("creator news:", err.message));
  if (now.store && now.store !== seenReleases.store) news("rel:store", `SkyStore ${now.store} вышел для всех.`);
  for (const [k, v] of Object.entries(now)) {
    if (!k.startsWith("app:") || seenReleases[k] === v) continue;
    const [, id, ch] = k.split(":");
    news(`rel:${k}`, `${id === "skyclient" ? "SkyClient" : id} ${v}: ${ch === "public" ? "в открытом канале" : "в бете"} SkyStore.`);
  }
  seenReleases = now;
  save("news-releases.json", now);
}

// Badges and frames given or taken outside this bot (the mod's admin panel): the bot's own and promo codes' grants are
// already known to the owner, so grantlog sources "bot:" and "promo:" are left out.
let seenBadges = load("news-badges.json", null);   // uid -> [items]
async function pollBadges() {
  const doc = await getDoc("badges");
  let log = {};
  try {
    const r = await fetch(`${BADGES_BASE}/grantlog.json`, { headers: { authorization: `Bearer ${WT}`, "cache-control": "no-store" } });
    if (r.ok) log = await r.json();
  } catch {}
  const now = {};
  for (const [uid, e] of Object.entries(doc)) {
    if (!/^\d+$/.test(uid) || !e || typeof e !== "object") continue;
    const items = [...(Array.isArray(e.badges) ? e.badges : []), ...(Array.isArray(e.frames) ? e.frames.map((f) => "frame:" + f) : [])];
    if (e.grants?.bughunter?.lvl === 2) items.push("bughunter:2");
    if (items.length) now[uid] = items;
  }
  if (!seenBadges) { seenBadges = now; save("news-badges.json", now); return; }
  const nameOf = (uid) => doc[uid]?.name ? "@" + doc[uid].name : uid;
  const titleOf = (it, e) => it.startsWith("frame:") ? `рамку «${(FRAMES.find(([id]) => id === it.slice(6)) || [0, it.slice(6)])[1]}»`
    : it === "bughunter:2" ? "Bug Hunter 2" : `значок ${isCustom(it) ? `«${e?.custom?.[it]?.title || it}»` : (TITLES[it] || it)}`;
  for (const uid of new Set([...Object.keys(now), ...Object.keys(seenBadges)])) {
    const was = new Set(seenBadges[uid] || []), is = new Set(now[uid] || []);
    for (const it of is) {
      if (was.has(it) || it === "skyid") continue;   // given by linking a TikTok, not by a person
      const src = log[uid]?.[it.replace(/:2$/, "")]?.src || "";
      if (src.startsWith("bot:") || src.startsWith("promo:")) continue;
      news(`badge:${uid}`, `${nameOf(uid)} получил ${titleOf(it, doc[uid])}${src === "panel" ? " (админка мода)" : ""}.`);
    }
    for (const it of was) if (!is.has(it) && it !== "skyid") news(`badge:${uid}:-`, `У ${nameOf(uid)} забрали ${titleOf(it, doc[uid])}.`);
  }
  seenBadges = now;
  save("news-badges.json", now);
}

let rebindSeen = load("rebind-seen.json", {});   // uid -> request time already announced
async function pollRebind() {
  const r = await fetch(`${BADGES_BASE}/rebind.json`, { headers: { authorization: `Bearer ${WT}`, "cache-control": "no-store" } });
  if (r.status !== 200) return;
  const all = await r.json().catch(() => ({}));
  let changed = false;
  for (const uid of Object.keys(rebindSeen)) if (!all[uid]) { delete rebindSeen[uid]; changed = true; }
  for (const [uid, q] of Object.entries(all)) {
    if (!/^\d{5,30}$/.test(uid) || rebindSeen[uid] === q.at) continue;
    rebindSeen[uid] = q.at; changed = true;
    const { profile } = await resolve(uid).catch(() => ({}));
    const handle = profile?.uniqueId ? `@${esc(profile.uniqueId)}` : "аккаунт не найден в TikTok";
    const text = `🔁 <b>Перепривязка бейджей</b>\nTikTok: ${handle} (uid <code>${uid}</code>)\n` +
      (q.name ? `Назвался: ${esc(q.name)}\n` : "") +
      "Другое устройство просит право менять цвет ника, рамку и кастом-бейдж этого аккаунта. Старое устройство это право потеряет.\n" +
      "Привязывай, только если уверен, что это сам владелец аккаунта (например, он написал тебе).";
    const markup = { inline_keyboard: [[{ text: "✅ Привязать", callback_data: `rb:${uid}` }, { text: "❌ Отказать", callback_data: `rx:${uid}` }]] };
    for (const id of new Set([OWNER_ID, ...Object.keys(admins)])) await send(id, text, { reply_markup: markup }).catch(() => {});
    console.log(`rebind request ${uid} announced`);
  }
  if (changed) save("rebind-seen.json", rebindSeen);
}

async function main() {
  const me = await tg("getMe");
  botName = me.username;
  botId = me.id;
  await tg("deleteWebhook").catch(() => {});
  // The owner is an admin by id; make sure the list knows them.
  if (!admins[OWNER_ID]) { admins[OWNER_ID] = { username: users[OWNER_ID]?.username || "nebeesny", at: Math.floor(Date.now() / 1000), by: "owner" }; save("admins.json", admins); }
  console.log(`@${botName} up; inline ${me.supports_inline_queries ? "on" : "OFF (enable in @BotFather: /setinline)"}; admins ${Object.keys(admins).length}`);
  setInterval(() => pollRebind().catch((err) => console.error("rebind:", err.message)), 60e3);
  pollRebind().catch((err) => console.error("rebind:", err.message));
  setInterval(() => pollPromo().catch((err) => console.error("promo poll:", err.message)), 10e3);
  setInterval(() => { try { pollEvents(); } catch (err) { console.error("events:", err.message); } }, 15e3);
  setInterval(() => pollHealth().catch((err) => console.error("health:", err.message)), 60e3);
  setInterval(() => { try { pollReportsDigest(); } catch (err) { console.error("reports digest:", err.message); } }, 10 * 60e3);
  setInterval(() => pollReleases().catch((err) => console.error("news releases:", err.message)), 60e3);
  setInterval(() => pollBadges().catch((err) => console.error("news badges:", err.message)), 60e3);
  pollEvents();
  pollReleases().catch(() => {});
  pollBadges().catch(() => {});
  pollPromo().catch((err) => console.error("promo poll:", err.message));
  let offset = 0;
  for (;;) {
    let updates = [];
    try {
      updates = await tg("getUpdates", { offset, timeout: 50, allowed_updates: ["message", "callback_query", "inline_query", "chat_join_request"] });
    } catch (err) {
      console.error("getUpdates:", err.message);
      await sleep(5000);
      continue;
    }
    for (const u of updates) {
      offset = u.update_id + 1;
      if (u.inline_query) { onInline(u.inline_query).catch((err) => console.error("inline:", err.message)); continue; }
      if (u.chat_join_request) { onJoinRequest(u.chat_join_request).catch((err) => console.error("join request:", err.message)); continue; }   // never blocks the rest
      try {
        if (u.message) await onMessage(u.message);
        else if (u.callback_query) await onCallback(u.callback_query);
      } catch (err) {
        console.error("update:", err.message);
        const chatId = u.message?.chat?.id;
        if (chatId && u.message.chat.type === "private" && isAdmin(u.message.from)) send(chatId, "Ошибка: " + esc(err.message.slice(0, 200))).catch(() => {});
      }
    }
    for (const [k, v] of pending) if (Date.now() - v.at > 600e3) pending.delete(k);
  }
}

// BOT_SELFTEST_IMG=<image file>: convert it the way a badge picture is converted, print the result, exit (no upload).
if (process.env.BOT_SELFTEST_IMG) {
  const png = await toBadgePNG(fs.readFileSync(process.env.BOT_SELFTEST_IMG));
  console.log(`png ${png.length} bytes, ${png.readUInt32BE(16)}x${png.readUInt32BE(20)}, signature ${png.subarray(1, 4).toString()}`);
  process.exit(0);
}
// BOT_SELFTEST="<id or @username>": print the card, an announcement and the panel buttons for that query (no Telegram, no writes).
if (process.env.BOT_SELFTEST) {
  const { uid, profile, notFound } = await resolve(process.env.BOT_SELFTEST);
  if (!uid) { console.log("not found:", notFound || process.env.BOT_SELFTEST); process.exit(0); }
  const e = entryOf(await getDoc("badges"), uid);
  const s = { uid, summoner: OWNER_ID };
  console.log(cardText(uid, profile, e).replace(/<[^>]+>/g, ""));
  console.log("announcement:", grantLine(s, uid, e, "supporter", true, profile).replace(/<[^>]+>/g, ""));
  console.log("panel head:", panelText(s, profile, e).split("\n")[0].replace(/<[^>]+>/g, ""));
  console.log("panel buttons:", panelKeyboard("TOKEN", e).inline_keyboard.flat().map((x) => x.text).join(" | "));
  process.exit(0);
}
main().catch((err) => { console.error(err); process.exit(1); });
