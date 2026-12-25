// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 2.1.48 (owner 02.12): promo codes that grant badges, and an admin-only record of where every grant came from.
//   POST /promo                 admins: {badges:[bid…], promoBadge:"promocoder"|"promocoder_secret"|null, uses:N (0 = no limit),
//                               until:epoch|null, note} → {code}
//   GET  /promo.json            admins: {code: {badges, promoBadge, uses, used, until, created, by, note, revoked, redeemers:[{uid,name,at,gave}]}}
//   POST /promo/<code>/revoke   admins: {takeBack:bool} → the code stops working; takeBack also removes what it granted
//   POST /promo/<code>/enable   admins: a code switched off works again (25.12, the mod's «Промокоды»: the switch on its card)
//   POST /promo/redeem          the mod: x-skytok-verify + {uid, code} → {ok, badges} (a fake code: {ok, fake})
//   2.1.59 (owner 04.12): a fake code, {fake: {kind: "screamer"} | {kind: "text", text ≤300, img?: https}} with no badges,
//   grants nothing; it counts as used and the mod shows the screamer / the text.
//                               401 need_verify · 404 not_found · 410 expired|revoked · 409 used_up|already · 429 slow_down
//   2.1.63 (owner 05.12): {count: 1–100} makes that many codes at once → {code, codes}; {notify: true} sends every
//   activation of the code to the owner at once (the bot); {plan: [{n, badges, promoBadge?}, …]} gives by turn: the first
//   n1 activations get the first step, the next n2 the second… (n 0 in the last step: every activation after that);
//   then "uses" is the sum. Redeem answers {ok, badges, step}. A second redeem of a code by the same account is no error
//   while what it gave is in place ({ok, again}); what it gave and has since gone missing comes back ({ok, restored}).
//   "frame:catears" gives both cat-ear frames (catears + catears2): one frame in two looks.
//   2.1.64 (owner 06.12): "cosmetic:<id>" gives a profile sticker (profile.mjs catalog) — only to an account that has
//   SkyStore (else 409 {error: "need_link"}, nothing counted). Redeem answers also carry items: [{id, kind:
//   "badge"|"frame"|"cosmetic"|"gradient", name, img?, new}] — everything the activation gives, with names, for the
//   mod's «ты получил» window. POST /promo/<code>/takeback {uid} (admins) takes back what that one activation gave.
//   GET  /grantlog.json         admins: {uid: {bid: {src:"promo:<code>"|"bot:@admin"|"panel", at}}}
//   PUT  /grantlog/<uid>        admins: {bid, src} records a grant; {bid, src:null} forgets it
// badges.json keeps its format; a grant from a code is recorded as the owner's (grants[bid].by = _owner), the only
// granter the mod accepts. A badge the account already held is not counted as given by the code, so taking a code's
// rewards back never removes a badge someone had before.
import { verifiedRequest } from "./verify.js";
import { credit, ECONOMY_OFF } from "../vps/economy.mjs";

const ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";   // no 0/O, 1/I/L
const CODE_RE = /^[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}$/;
const BID_RE = /^[a-z0-9_-]{1,40}$/;
const FRAMES = ["catears", "catears2", "tilkayo", "lace", "patpat"];
// 2.1.68 (owner 07.12: «шрифты ников за промо могут выдаваться»): "font:<id>" gives one nick font, "font:all" all of them;
// they go to the entry's "fonts" in badges.json (worker.js mayFont lets PUT /me take them without the supporter badge).
// 22.12 (owner: nick fonts as in the reference): +hand, Russian names; googlesans and sfexpanded stay for those who wear them
const FONT_IDS = ["googlesans", "lilita", "minecraft", "sfexpanded", "lobster", "mono", "poster", "russo", "hand"];
const FONT_NAMES = { googlesans: "Google Sans", lilita: "Лилита", minecraft: "Майнкрафт", sfexpanded: "SF Expanded",
  lobster: "Лобстер", mono: "Моно", poster: "Плакатный", russo: "Руссо", hand: "Рукописный" };
const fontsOf = (bid) => (bid === "font:all" ? FONT_IDS : [bid.slice(5)]);   // the frames a code may give ("frame:<id>")
// 2.1.63 (owner 05.12: «кошачьи уши одной рамкой, выдаётся сразу две вариации»)
const FRAME_SET = { catears: ["catears", "catears2"], catears2: ["catears", "catears2"] };
const PROMO_BADGES = ["promocoder", "promocoder_secret"];
// 20.12: SkyID «Значки и награды» (vps/skyid-collection.mjs) shows the same names
export { NAMES as BADGE_NAMES, FONT_NAMES, FRAME_SET };
const COS_RE = /^[a-z0-9_-]{1,32}$/;
// 2.1.64: names for the redeem window (the mod's catalog, src/Features/Badges/CLDRegistry.m)
const NAMES = { developer: "Developer", supporter: "Supporter", old: "Олд", bughunter: "Bug Hunter", manager: "Менеджер",
  helper: "Помощь в разработке", idea: "Фишка-дел", media: "Медийка", friend: "Друг", sweet: "Сладость",
  zhyrny: "Жырный СкайТокер", promocoder: "Промокодер", promocoder_secret: "Секретный промокодер", dolbaeb: "dolbaeb",
  artist: "Рисовальщик", burgerking: "Бургер Кинг", nickgrad: "Свой градиент ника", tester: "Тестер", skyid: "SkyID",
  "frame:catears": "Кошачьи ушки", "frame:catears2": "Кошачьи ушки (тёмные)", "frame:tilkayo": "Тилькайо-коната", "frame:lace": "Кружево", "frame:patpat": "Pat-Pat" };
async function cosCatalog(env) {
  try { return (env.ACCOUNTS && await env.ACCOUNTS.get("cosmetics/catalog", "json")) || {}; } catch { return {}; }
}
async function readInv(env, uid) {
  try { return (env.ACCOUNTS && await env.ACCOUNTS.get(`inv/${uid}`, "json")) || {}; } catch { return {}; }
}
async function hasAccount(env, uid) {
  try { return !!(env.ACCOUNTS && await env.ACCOUNTS.get(`users/${uid}`, "json")); } catch { return false; }
}
async function itemsOf(env, want, gave) {
  const cat = want.some((b) => b.startsWith("cosmetic:")) ? await cosCatalog(env) : {};
  return want.flatMap((bid) => {
    const fr = bid.startsWith("frame:") ? (FRAME_SET[bid.slice(6)] || [bid.slice(6)]).map((x) => "frame:" + x)
      : bid.startsWith("font:") ? fontsOf(bid).map((x) => "font:" + x) : [bid];
    return fr.map((id) => {
      const kind = id.startsWith("frame:") ? "frame" : id.startsWith("font:") ? "font" : id.startsWith("cosmetic:") ? "cosmetic" : id.startsWith("tokens:") ? "tokens"
        : id === "nickgrad" || /^c\d+$/.test(id) ? "gradient" : "badge";
      const c = kind === "cosmetic" ? cat[id.slice(9)] : null;
      return { id, kind, name: c ? c.name : kind === "font" ? `Шрифт ника ${FONT_NAMES[id.slice(5)] || id.slice(5)}` : kind === "tokens" ? `${id.slice(7)} Скай-токенов` : NAMES[id] || (kind === "gradient" ? "Свой значок" : id),
        ...(kind === "tokens" ? { amount: Number(id.slice(7)) } : {}), ...(c && c.img ? { img: c.img } : {}), new: kind === "tokens" || gave.includes(id) };
    });
  });
}
// 2.1.61 (owner 05.12: «убери ошибку "слишком много попыток" при обычном вводе»): only WRONG codes count, 10 per 10 min
// per account; typing the right code again and again (a slow network, a double tap) is never refused.
const TRIES = 20, TRIES_WINDOW = 600;                 // wrong codes per uid (2.1.63: 20, a typo is not a guess)
const AGAIN = 15 * 60;                                // s: a repeated redeem of the same code by the same account is a retry
const MAX_CODES = 5000;
const BACKUPS = 20;

const JSONH = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", "access-control-allow-origin": "*" };
const json = (obj, status = 200) => new Response(JSON.stringify(obj), { status, headers: JSONH });
const now = () => Math.floor(Date.now() / 1000);

async function readDoc(env, key) {
  try { const d = JSON.parse((await env.BADGES.get(key)) || "{}"); return d && typeof d === "object" && !Array.isArray(d) ? d : {}; } catch { return {}; }
}
// badges.json is written the way PUT /badges.json writes it: the previous version goes to the backup ring.
export async function writeBadges(env, doc) {
  const cur = (await env.BADGES.get("badges")) || "{}";
  const n = (Number(await env.BADGES.get("bak:next")) || 0) % BACKUPS;
  await env.BADGES.put("bak:" + n, cur);
  await env.BADGES.put("bak:next", String(n + 1));
  await env.BADGES.put("badges", JSON.stringify(doc));
}

// 2.1.63 (owner 05.12: «в вводе промо ошибка»): a code typed on a Russian keyboard has Cyrillic letters that look Latin;
// they become the Latin ones (before, they were dropped, the code came out short and counted as a wrong try).
const CYR = { "А": "A", "В": "B", "Е": "E", "К": "K", "М": "M", "Н": "H", "О": "O", "Р": "P", "С": "C", "Т": "T", "У": "Y", "Х": "X", "З": "3" };
export function normCode(raw) {
  const s = String(raw || "").toUpperCase().replace(/[АВЕКМНОРСТУХЗ]/g, (c) => CYR[c]).replace(/[^A-Z0-9]/g, "");
  return s.length === 12 ? `${s.slice(0, 4)}-${s.slice(4, 8)}-${s.slice(8)}` : "";
}
function newCode(taken) {
  for (;;) {
    const bytes = crypto.getRandomValues(new Uint8Array(12));
    const s = [...bytes].map((b) => ALPHABET[b % ALPHABET.length]).join("");
    const code = `${s.slice(0, 4)}-${s.slice(4, 8)}-${s.slice(8)}`;
    if (!taken[code]) return code;
  }
}

const privilegedReward = (x) => typeof x === "string" &&
  (["owner", "developer", "supporter", "beta", "nickgrad"].includes(x) || /^c\d+$/.test(x));

function privilegedPromo(p) {
  return [p.badges, ...(Array.isArray(p.plan) ? p.plan.map((step) => step?.badges) : []),
          ...(Array.isArray(p.redeemers) ? p.redeemers.map((r) => r?.gave) : [])]
    .some((items) => Array.isArray(items) && items.some(privilegedReward));
}

async function create(request, env, owner = false) {
  let b;
  try { b = await request.json(); } catch { return json({ error: "bad json" }, 400); }
  if (!b || typeof b !== "object") return json({ error: "bad json" }, 400);
  const badges = Array.isArray(b.badges) ? [...new Set(b.badges.map(String))] : [];
  let fake = null;
  if (b.fake != null) {
    const f = b.fake;
    if (!f || typeof f !== "object" || !["screamer", "text", "video"].includes(f.kind)) return json({ error: "bad fake" }, 400);
    if (badges.length || (b.promoBadge != null && b.promoBadge !== "")) return json({ error: "fake with badges" }, 400);
    fake = { kind: f.kind };
    // 2.1.63 (owner 05.12): a full-screen video with sound, an optional line of text under it
    if (f.kind === "video") {
      let u;
      try { u = new URL(String(f.video || "")); } catch { return json({ error: "bad fake video" }, 400); }
      if (u.protocol !== "https:" || u.username || u.password || u.href.length > 500) return json({ error: "bad fake video" }, 400);
      fake.video = u.href;
      const text = String(f.text || "").trim();
      if (text.length > 300 || /[\p{Cc}\p{Cf}]/u.test(text.replace(/\n/g, ""))) return json({ error: "bad fake text" }, 400);
      if (text) fake.text = text;
    }
    if (f.kind === "text") {
      const text = String(f.text || "").trim();
      if (!text || text.length > 300 || /[\p{Cc}\p{Cf}]/u.test(text.replace(/\n/g, ""))) return json({ error: "bad fake text" }, 400);
      fake.text = text;
      if (f.img != null && f.img !== "") {
        let u;
        try { u = new URL(String(f.img)); } catch { return json({ error: "bad fake img" }, 400); }
        if (u.protocol !== "https:" || u.username || u.password || u.href.length > 500) return json({ error: "bad fake img" }, 400);
        fake.img = u.href;
      }
    }
  }
  const promoBadge = b.promoBadge == null || b.promoBadge === "" ? null : String(b.promoBadge);
  // 2.1.61 (owner: «рамку «кружево» выдавать через админ-панель, бота, промокоды»): "frame:<id>" gives a frame
  const badList = (list) => list.length > 20 || list.some((x) => x.startsWith("frame:") ? !FRAMES.includes(x.slice(6))
    : x.startsWith("font:") ? !(x === "font:all" || FONT_IDS.includes(x.slice(5)))
    : x.startsWith("cosmetic:") ? !COS_RE.test(x.slice(9))
    : x.startsWith("tokens:") ? (ECONOMY_OFF || !/^tokens:[1-9]\d{0,5}$/.test(x))   // 2.1.65: Sky tokens, 1–999999
    : (!BID_RE.test(x) || x === "owner"));
  // 2.1.61: a code that grants the beta (supporter / developer / beta) or the own gradient only from the owner's token.
  const ownerOnly = (list) => list.some(privilegedReward);
  if (badList(badges)) return json({ error: "bad badges" }, 400);
  if (!owner && ownerOnly(badges)) return json({ error: "owner_only" }, 403);
  if (promoBadge !== null && !PROMO_BADGES.includes(promoBadge)) return json({ error: "bad promoBadge" }, 400);
  let plan = null;
  if (b.plan != null) {
    if (!Array.isArray(b.plan) || !b.plan.length || b.plan.length > 10 || fake) return json({ error: "bad plan" }, 400);
    plan = [];
    for (const [i, st] of b.plan.entries()) {
      const n = Number(st?.n);
      const list = Array.isArray(st?.badges) ? [...new Set(st.badges.map(String))] : [];
      const pb = st?.promoBadge == null || st.promoBadge === "" ? null : String(st.promoBadge);
      if (!Number.isInteger(n) || n < 0 || n > 1_000_000 || (n === 0 && i !== b.plan.length - 1)) return json({ error: "bad plan" }, 400);
      if (badList(list) || (pb !== null && !PROMO_BADGES.includes(pb)) || (!list.length && !pb)) return json({ error: "bad plan" }, 400);
      if (!owner && ownerOnly(list)) return json({ error: "owner_only" }, 403);
      plan.push({ n, badges: list, promoBadge: pb });
    }
  }
  if (!badges.length && !promoBadge && !fake && !plan) return json({ error: "no badges" }, 400);
  let uses = Number(b.uses ?? 1);
  if (plan) uses = plan.some((st) => st.n === 0) ? 0 : plan.reduce((a, st) => a + st.n, 0);
  if (!Number.isInteger(uses) || uses < 0 || uses > 1_000_000) return json({ error: "bad uses" }, 400);
  const count = Number(b.count ?? 1);
  if (!Number.isInteger(count) || count < 1 || count > 100) return json({ error: "bad count" }, 400);
  const until = b.until == null || b.until === "" ? null : Number(b.until);
  if (until !== null && (!Number.isInteger(until) || until <= now())) return json({ error: "bad until" }, 400);
  const promo = await readDoc(env, "promo");
  if (Object.keys(promo).length + count > MAX_CODES) return json({ error: "too many codes" }, 507);
  const codes = [];
  for (let i = 0; i < count; i++) {
    const code = newCode(promo);
    promo[code] = { badges, promoBadge, uses, used: 0, until, created: now(), by: String(b.by || "").slice(0, 40),
      note: String(b.note || "").slice(0, 200), revoked: false, redeemers: [], ...(fake ? { fake } : {}),
      ...(plan ? { plan } : {}), ...(b.notify ? { notify: true } : {}) };
    codes.push(code);
  }
  await env.BADGES.put("promo", JSON.stringify(promo));
  return json({ code: codes[0], codes });
}

async function revoke(request, env, code, owner) {
  let b;
  try { b = await request.json(); } catch { b = {}; }
  const promo = await readDoc(env, "promo");
  const p = promo[code];
  if (!p) return json({ error: "not_found" }, 404);
  if (!owner && privilegedPromo(p)) return json({ error: "owner_only" }, 403);
  p.revoked = true;
  p.revokedAt = now();
  let taken = 0;
  if (b && b.takeBack) {
    const doc = await readDoc(env, "badges");
    const log = await readDoc(env, "grantlog");
    for (const r of p.redeemers || []) taken += await takeBackOne(env, doc, log, code, r);
    p.takenBack = true;
    if (taken) await writeBadges(env, doc);
    await env.BADGES.put("grantlog", JSON.stringify(log));
  }
  await env.BADGES.put("promo", JSON.stringify(promo));
  return json({ ok: true, taken });
}

async function enable(env, code, owner) {
  const promo = await readDoc(env, "promo");
  const p = promo[code];
  if (!p) return json({ error: "not_found" }, 404);
  if (!owner && privilegedPromo(p)) return json({ error: "owner_only" }, 403);
  p.revoked = false;
  delete p.revokedAt;
  await env.BADGES.put("promo", JSON.stringify(promo));
  return json({ ok: true });
}

// What one activation gave, taken back (what was given again since by someone else stays).
async function takeBackOne(env, doc, log, code, r) {
  const src = "promo:" + code;
  const e = doc[r.uid];
  const mine = log[r.uid] || {};
  let taken = 0, inv = null;
  for (const bid of r.gave || []) {
    if (bid.startsWith("tokens:")) { if (!r.takenBack && !ECONOMY_OFF) { await credit(env, r.uid, -Number(bid.slice(7)), "promo_back", code); taken++; } continue; }
    if (!mine[bid] || mine[bid].src !== src) continue;
    delete mine[bid];
    if (bid.startsWith("cosmetic:")) {   // 2.1.64: the sticker leaves the inventory and the header
      inv ||= await readInv(env, r.uid);
      inv.items = (inv.items || []).filter((x) => x !== bid.slice(9));
      inv.layout = (inv.layout || []).filter((x) => x.id !== bid.slice(9));
      taken++;
    } else if (e && bid.startsWith("font:") && Array.isArray(e.fonts)) {   // 2.1.68: a nick font the code gave
      e.fonts = e.fonts.filter((x) => x !== bid.slice(5));
      if (e.grants) delete e.grants[bid];
      taken++;
    } else if (e && bid.startsWith("frame:") && Array.isArray(e.frames)) {   // 2.1.61: a frame the code gave
      e.frames = e.frames.filter((x) => x !== bid.slice(6));
      if (e.grants) delete e.grants[bid];
      if (e.fr && !e.frames.includes(e.fr) && e.fr !== "rays") delete e.fr;
      taken++;
    } else if (e && Array.isArray(e.badges)) {
      e.badges = e.badges.filter((x) => x !== bid);
      if (e.grants) delete e.grants[bid];
      taken++;
    }
  }
  if (inv) await env.ACCOUNTS.put(`inv/${r.uid}`, JSON.stringify(inv));
  if (log[r.uid] && !Object.keys(log[r.uid]).length) delete log[r.uid];
  r.takenBack = true;
  return taken;
}
// 2.1.64 (owner 06.12: «кнопка „отозвать награду“» on every activation): POST /promo/<code>/takeback {uid}
async function takeBack(request, env, code, owner) {
  let b;
  try { b = await request.json(); } catch { b = {}; }
  const uid = String(b?.uid || "");
  const promo = await readDoc(env, "promo");
  const p = promo[code];
  const r = p && (p.redeemers || []).find((x) => x.uid === uid);
  if (!r) return json({ error: "not_found" }, 404);
  if (!owner && privilegedPromo(p)) return json({ error: "owner_only" }, 403);
  if (r.takenBack) return json({ ok: true, taken: 0, already: true });
  const doc = await readDoc(env, "badges");
  const log = await readDoc(env, "grantlog");
  const taken = await takeBackOne(env, doc, log, code, r);
  if (taken) await writeBadges(env, doc);
  await env.BADGES.put("grantlog", JSON.stringify(log));
  await env.BADGES.put("promo", JSON.stringify(promo));
  return json({ ok: true, taken, gave: r.gave || [] });
}

const tries = new Map();   // uid -> [times of wrong codes]
function slowDown(uid) {
  const t = now();
  const list = (tries.get(uid) || []).filter((x) => t - x < TRIES_WINDOW);
  tries.set(uid, list);
  return list.length >= TRIES;
}
function miss(uid) {
  const t = now();
  tries.set(uid, [...(tries.get(uid) || []), t]);
  if (tries.size > 20000) for (const [k, v] of tries) if (!v.some((x) => t - x < TRIES_WINDOW)) tries.delete(k);
}

async function redeem(request, env) {
  let b;
  try { b = await request.json(); } catch { return json({ error: "bad json" }, 400); }
  const uid = String(b?.uid || "");
  if (!/^\d{1,30}$/.test(uid)) return json({ error: "bad uid" }, 400);
  if (!(await verifiedRequest(request, env, uid))) return json({ error: "need_verify" }, 401);
  const code = normCode(b.code);
  if (!CODE_RE.test(code)) return json({ error: "not_found", why: "format" }, 404);   // a mistyped shape is no guess
  if (slowDown(uid)) return json({ error: "slow_down" }, 429);
  const promo = await readDoc(env, "promo");
  const p = promo[code];
  if (!p) { miss(uid); return json({ error: "not_found" }, 404); }
  if (p.revoked) return json({ error: "revoked" }, 410);
  const prev = (p.redeemers || []).find((r) => r.uid === uid);
  if (prev) return again(env, code, p, prev, uid);
  if (p.until && now() > p.until) return json({ error: "expired" }, 410);
  if (p.uses > 0 && p.used >= p.uses) return json({ error: "used_up" }, 409);

  if (p.fake) {   // grants nothing, only counts
    const badgesDoc = await readDoc(env, "badges");
    const name = String(badgesDoc[uid]?.name || b.name || "").toLowerCase().replace(/[^\p{L}\p{N}._]/gu, "").slice(0, 40);
    p.used = (p.used || 0) + 1;
    (p.redeemers ||= []).push({ uid, name, at: now(), gave: [] });
    await env.BADGES.put("promo", JSON.stringify(promo));
    return json({ ok: true, fake: p.fake });
  }
  const doc = await readDoc(env, "badges");
  const log = await readDoc(env, "grantlog");
  const owner = String(doc._owner || "");
  const ownerName = (doc[owner] && doc[owner].name) || "nebeesny";
  const e = doc[uid] && typeof doc[uid] === "object" ? doc[uid] : {};
  e.badges = Array.isArray(e.badges) ? e.badges : [];
  e.grants = e.grants && typeof e.grants === "object" ? e.grants : {};
  const { want, step } = stepOf(p, p.used || 0);
  const cos = want.some((x) => x.startsWith("cosmetic:"));
  if (cos && !(await hasAccount(env, uid))) return json({ error: "need_link" }, 409);
  const inv = cos ? await readInv(env, uid) : null;
  const t = now();
  const gave = grant(e, log, uid, want, owner, ownerName, "promo:" + code, t, inv);
  if (inv && gave.some((x) => x.startsWith("cosmetic:"))) await env.ACCOUNTS.put(`inv/${uid}`, JSON.stringify(inv));
  // 2.1.65: Sky tokens (vps/economy.mjs); recorded in what this activation gave, so «Отозвать награду» takes them back
  for (const x of want) if (x.startsWith("tokens:") && !ECONOMY_OFF) { await credit(env, uid, Number(x.slice(7)), "promo", code); gave.push(x); }
  doc[uid] = e;
  const name = String(e.name || b.name || "").toLowerCase().replace(/[^\p{L}\p{N}._]/gu, "").slice(0, 40);
  p.used = (p.used || 0) + 1;
  (p.redeemers ||= []).push({ uid, name, at: t, gave, ...(p.plan ? { step } : {}) });
  if (gave.length) {
    await writeBadges(env, doc);
    await env.BADGES.put("grantlog", JSON.stringify(log));
  }
  await env.BADGES.put("promo", JSON.stringify(promo));
  return json({ ok: true, badges: want, items: await itemsOf(env, want, gave), ...(p.plan ? { step: step + 1 } : {}) });
}

// What the activation number i (0 = the first) of a code gives: its plan's step, or the code's own badges.
function stepOf(p, i) {
  if (!Array.isArray(p.plan) || !p.plan.length) return { want: [...p.badges, ...(p.promoBadge ? [p.promoBadge] : [])], step: 0 };
  let at = 0;
  for (const [k, st] of p.plan.entries()) {
    if (st.n === 0 || i < at + st.n || k === p.plan.length - 1) return { want: [...st.badges, ...(st.promoBadge ? [st.promoBadge] : [])], step: k };
    at += st.n;
  }
  return { want: [], step: 0 };
}

// Puts the wanted badges and frames on an entry; returns what was new (only that is recorded as the code's).
function grant(e, log, uid, want, owner, ownerName, src, t, inv) {
  const gave = [];
  for (const bid of want) {
    if (bid.startsWith("tokens:")) continue;   // credited by redeem (economy.mjs), not a badge
    if (bid.startsWith("cosmetic:")) {   // 2.1.64: a sticker goes to the account's inventory (accounts store)
      if (!inv) continue;
      inv.items = Array.isArray(inv.items) ? inv.items : [];
      if (inv.items.includes(bid.slice(9))) continue;
      inv.items.push(bid.slice(9));
      (log[uid] ||= {})[bid] = { src, at: t };
      gave.push(bid);
      continue;
    }
    if (bid.startsWith("font:")) {   // 2.1.68: nick fonts go to the entry's "fonts"
      e.fonts = Array.isArray(e.fonts) ? e.fonts : [];
      for (const fid of fontsOf(bid)) {
        if (e.fonts.includes(fid)) continue;
        e.fonts.push(fid);
        e.grants["font:" + fid] = { by: owner, byName: ownerName, at: t };
        (log[uid] ||= {})["font:" + fid] = { src, at: t };
        gave.push("font:" + fid);
      }
      continue;
    }
    if (bid.startsWith("frame:")) {   // 2.1.61: a frame goes to the entry's "frames"; 2.1.63: cat ears come as a pair
      e.frames = Array.isArray(e.frames) ? e.frames : [];
      for (const fid of FRAME_SET[bid.slice(6)] || [bid.slice(6)]) {
        if (e.frames.includes(fid)) continue;
        e.frames.push(fid);
        e.grants["frame:" + fid] = { by: owner, byName: ownerName, at: t };
        (log[uid] ||= {})["frame:" + fid] = { src, at: t };
        gave.push("frame:" + fid);
      }
      continue;
    }
    if (e.badges.includes(bid)) continue;
    e.badges.push(bid);
    e.grants[bid] = { by: owner, byName: ownerName, at: t };
    (log[uid] ||= {})[bid] = { src, at: t };
    gave.push(bid);
  }
  return gave;
}

// 2.1.63 (owner 05.12: «иногда пишет, что промо активирован уже, хотя это не так»): the same account redeems a code again.
// Within AGAIN it is the same tap retried (the first answer got lost): the same answer. Later, what the code gave and is
// gone while the record still says it came from this code (a whole-file write of badges.json from an older copy) comes
// back. Something taken away on purpose leaves the record (grantlog) and stays away.
async function again(env, code, p, prev, uid) {
  const st = prev.step != null && Array.isArray(p.plan) ? p.plan[prev.step] : null;
  const want = st ? [...st.badges, ...(st.promoBadge ? [st.promoBadge] : [])] : [...p.badges, ...(p.promoBadge ? [p.promoBadge] : [])];
  if (p.fake) return now() - prev.at < AGAIN ? json({ ok: true, fake: p.fake, again: true }) : json({ error: "already" }, 409);
  const doc = await readDoc(env, "badges");
  const log = await readDoc(env, "grantlog");
  const e = doc[uid] && typeof doc[uid] === "object" ? doc[uid] : {};
  const src = "promo:" + code;
  const inv = (prev.gave || []).some((x) => x.startsWith("cosmetic:")) ? await readInv(env, uid) : null;
  const lost = (prev.gave || []).filter((bid) => log[uid]?.[bid]?.src === src &&
    !(bid.startsWith("frame:") ? (e.frames || []).includes(bid.slice(6))
      : bid.startsWith("font:") ? (e.fonts || []).includes(bid.slice(5))
      : bid.startsWith("cosmetic:") ? (inv?.items || []).includes(bid.slice(9)) : (e.badges || []).includes(bid)));
  if (lost.length) {
    e.badges = Array.isArray(e.badges) ? e.badges : [];
    e.grants = e.grants && typeof e.grants === "object" ? e.grants : {};
    const owner = String(doc._owner || "");
    grant(e, log, uid, lost, owner, (doc[owner] && doc[owner].name) || "nebeesny", src, now(), inv);
    doc[uid] = e;
    await writeBadges(env, doc);
    await env.BADGES.put("grantlog", JSON.stringify(log));
    if (inv) await env.ACCOUNTS.put(`inv/${uid}`, JSON.stringify(inv));
    return json({ ok: true, badges: want, items: await itemsOf(env, want, lost), restored: lost });
  }
  if (now() - prev.at < AGAIN) return json({ ok: true, badges: want, items: await itemsOf(env, want, []), again: true });
  return json({ error: "already" }, 409);
}

async function grantlogPut(request, env, uid, owner) {
  let b;
  try { b = await request.json(); } catch { return json({ error: "bad json" }, 400); }
  const bid = String(b?.bid || "");   // a badge id, or "frame:<id>" for a frame
  if (!BID_RE.test(bid.replace(/^frame:/, ""))) return json({ error: "bad bid" }, 400);
  if (!owner && privilegedReward(bid)) return json({ error: "owner_only" }, 403);
  const log = await readDoc(env, "grantlog");
  if (b.src == null || b.src === "") {
    if (log[uid]) { delete log[uid][bid]; if (!Object.keys(log[uid]).length) delete log[uid]; }
  } else {
    const src = String(b.src);
    if (src.length > 60 || !/^(bot:@?[A-Za-z0-9_]{1,40}|panel|promo:[A-Z0-9-]{14})$/.test(src)) return json({ error: "bad src" }, 400);
    (log[uid] ||= {})[bid] = { src, at: now() };
  }
  await env.BADGES.put("grantlog", JSON.stringify(log));
  return json({ ok: true });
}

// 2.1.61: a picture for a fake code, from the admin's gallery. POST /promo/img (admins), body = the JPEG or PNG itself
// (≤ 2 MB) → {url: "https://skytok.site/pimg/<sha>.jpg"}; GET /pimg/<name> serves it (public, cached for good).
const PIMG_MAX = 2 * 1024 * 1024;
const PIMG_RE = /^\/pimg\/([0-9a-f]{24}\.(jpg|png))$/;
async function uploadImg(request, env) {
  const buf = new Uint8Array(await request.arrayBuffer());
  if (buf.length > PIMG_MAX) return json({ error: "too large" }, 413);
  const png = buf.length > 8 && buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4e && buf[3] === 0x47;
  const jpg = buf.length > 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff;
  if (!png && !jpg) return json({ error: "not an image" }, 400);
  const d = await crypto.subtle.digest("SHA-256", buf);
  const name = [...new Uint8Array(d)].slice(0, 12).map((b) => b.toString(16).padStart(2, "0")).join("") + (png ? ".png" : ".jpg");
  await env.BADGES.put("pimg:" + name, buf);
  const origin = new URL(request.url).origin.replace(/^http:/, "https:");
  return json({ url: `${origin}/pimg/${name}` });
}
async function serveImg(env, name, head) {
  const buf = await env.BADGES.get("pimg:" + name, "arrayBuffer");
  if (!buf) return new Response("not found", { status: 404 });
  return new Response(head ? null : buf, { headers: { "content-type": name.endsWith(".png") ? "image/png" : "image/jpeg",
    "cache-control": "public, max-age=31536000, immutable", "access-control-allow-origin": "*" } });
}

export const isPromoPath = (p) => PIMG_RE.test(p) || p === "/promo/img" ||
  p === "/promo" || p === "/promo.json" || p === "/promo/redeem" || p === "/grantlog.json" ||
  /^\/promo\/[A-Za-z0-9-]{12,14}\/(revoke|enable|takeback)$/.test(p) || /^\/grantlog\/\d{1,30}$/.test(p);

// serialized: the worker's write queue (badges.json, promo and grantlog change under one lock).
export async function handlePromo(request, env, p, isAdmin, serialized, ownerOK = () => false) {
  const m = request.method;
  const pi = p.match(PIMG_RE);
  if (pi && (m === "GET" || m === "HEAD")) return serveImg(env, pi[1], m === "HEAD");
  if (p === "/promo/redeem" && m === "POST") return serialized(() => redeem(request, env));
  if (!isAdmin(request)) return json({ error: "bad token" }, 401);
  if (p === "/promo" && m === "POST") return serialized(() => create(request, env, ownerOK(request)));
  if (p === "/promo/img" && m === "POST") return uploadImg(request, env);
  if (p === "/promo.json" && m === "GET") {
    const all = await readDoc(env, "promo");
    const visible = ownerOK(request) ? all : Object.fromEntries(Object.entries(all).filter(([, p]) => p && !privilegedPromo(p)));
    return json(visible);
  }
  if (p === "/grantlog.json" && m === "GET") {
    const all = await readDoc(env, "grantlog");
    const visible = ownerOK(request) ? all : Object.fromEntries(Object.entries(all).map(([uid, items]) =>
      [uid, Object.fromEntries(Object.entries(items || {}).filter(([badge]) => !privilegedReward(badge)))]));
    return json(visible);
  }
  const rv = p.match(/^\/promo\/([A-Za-z0-9-]{12,14})\/revoke$/);
  if (rv && m === "POST") return serialized(() => revoke(request, env, normCode(rv[1]), ownerOK(request)));
  const en = p.match(/^\/promo\/([A-Za-z0-9-]{12,14})\/enable$/);
  if (en && m === "POST") return serialized(() => enable(env, normCode(en[1]), ownerOK(request)));
  const tb = p.match(/^\/promo\/([A-Za-z0-9-]{12,14})\/takeback$/);
  if (tb && m === "POST") return serialized(() => takeBack(request, env, normCode(tb[1]), ownerOK(request)));
  const gl = p.match(/^\/grantlog\/(\d{1,30})$/);
  if (gl && m === "PUT") return serialized(() => grantlogPut(request, env, gl[1], ownerOK(request)));
  return new Response("method not allowed", { status: 405 });
}
