// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 2.1.48 (owner 02.12): promo codes that grant badges, and an admin-only record of where every grant came from.
//   POST /promo                 admins: {badges:[bid…], promoBadge:"promocoder"|"promocoder_secret"|null, uses:N (0 = no limit),
//                               until:epoch|null, note} → {code}
//   GET  /promo.json            admins: {code: {badges, promoBadge, uses, used, until, created, by, note, revoked, redeemers:[{uid,name,at,gave}]}}
//   POST /promo/<code>/revoke   admins: {takeBack:bool} → the code stops working; takeBack also removes what it granted
//   POST /promo/redeem          the mod: x-skytok-verify + {uid, code} → {ok, badges} (a fake code: {ok, fake})
//   2.1.59 (owner 04.12): a fake code, {fake: {kind: "screamer"} | {kind: "text", text ≤300, img?: https}} with no badges,
//   grants nothing; it counts as used and the mod shows the screamer / the text.
//                               401 need_verify · 404 not_found · 410 expired|revoked · 409 used_up|already · 429 slow_down
//   GET  /grantlog.json         admins: {uid: {bid: {src:"promo:<code>"|"bot:@admin"|"panel", at}}}
//   PUT  /grantlog/<uid>        admins: {bid, src} records a grant; {bid, src:null} forgets it
// badges.json keeps its format; a grant from a code is recorded as the owner's (grants[bid].by = _owner), the only
// granter the mod accepts. A badge the account already held is not counted as given by the code, so taking a code's
// rewards back never removes a badge someone had before.
import { verifiedRequest } from "./verify.js";

const ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";   // no 0/O, 1/I/L
const CODE_RE = /^[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}-[A-HJKMNP-Z2-9]{4}$/;
const BID_RE = /^[a-z0-9_-]{1,40}$/;
const FRAMES = ["catears", "catears2", "tilkayo", "lace"];   // the frames a code may give ("frame:<id>")
const PROMO_BADGES = ["promocoder", "promocoder_secret"];
// 2.1.61 (owner 05.12: «убери ошибку "слишком много попыток" при обычном вводе»): only WRONG codes count, 10 per 10 min
// per account; typing the right code again and again (a slow network, a double tap) is never refused.
const TRIES = 10, TRIES_WINDOW = 600;                 // wrong codes per uid
const MAX_CODES = 5000;
const BACKUPS = 20;

const JSONH = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", "access-control-allow-origin": "*" };
const json = (obj, status = 200) => new Response(JSON.stringify(obj), { status, headers: JSONH });
const now = () => Math.floor(Date.now() / 1000);

async function readDoc(env, key) {
  try { const d = JSON.parse((await env.BADGES.get(key)) || "{}"); return d && typeof d === "object" && !Array.isArray(d) ? d : {}; } catch { return {}; }
}
// badges.json is written the way PUT /badges.json writes it: the previous version goes to the backup ring.
async function writeBadges(env, doc) {
  const cur = (await env.BADGES.get("badges")) || "{}";
  const n = (Number(await env.BADGES.get("bak:next")) || 0) % BACKUPS;
  await env.BADGES.put("bak:" + n, cur);
  await env.BADGES.put("bak:next", String(n + 1));
  await env.BADGES.put("badges", JSON.stringify(doc));
}

export function normCode(raw) {
  const s = String(raw || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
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

async function create(request, env, owner = true) {
  let b;
  try { b = await request.json(); } catch { return json({ error: "bad json" }, 400); }
  if (!b || typeof b !== "object") return json({ error: "bad json" }, 400);
  const badges = Array.isArray(b.badges) ? [...new Set(b.badges.map(String))] : [];
  let fake = null;
  if (b.fake != null) {
    const f = b.fake;
    if (!f || typeof f !== "object" || !["screamer", "text"].includes(f.kind)) return json({ error: "bad fake" }, 400);
    if (badges.length || (b.promoBadge != null && b.promoBadge !== "")) return json({ error: "fake with badges" }, 400);
    fake = { kind: f.kind };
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
  if (badges.length > 20 || badges.some((x) => x.startsWith("frame:") ? !FRAMES.includes(x.slice(6)) : (!BID_RE.test(x) || x === "owner")))
    return json({ error: "bad badges" }, 400);
  // 2.1.61: a code that grants the beta (supporter / developer / beta) or the own gradient only from the owner's token.
  if (!owner && badges.some((x) => ["developer", "supporter", "beta", "nickgrad"].includes(x) || /^c\d+$/.test(x))) return json({ error: "owner_only" }, 403);
  if (promoBadge !== null && !PROMO_BADGES.includes(promoBadge)) return json({ error: "bad promoBadge" }, 400);
  if (!badges.length && !promoBadge && !fake) return json({ error: "no badges" }, 400);
  const uses = Number(b.uses ?? 1);
  if (!Number.isInteger(uses) || uses < 0 || uses > 1_000_000) return json({ error: "bad uses" }, 400);
  const until = b.until == null || b.until === "" ? null : Number(b.until);
  if (until !== null && (!Number.isInteger(until) || until <= now())) return json({ error: "bad until" }, 400);
  const promo = await readDoc(env, "promo");
  if (Object.keys(promo).length >= MAX_CODES) return json({ error: "too many codes" }, 507);
  const code = newCode(promo);
  promo[code] = { badges, promoBadge, uses, used: 0, until, created: now(), by: String(b.by || "").slice(0, 40),
    note: String(b.note || "").slice(0, 200), revoked: false, redeemers: [], ...(fake ? { fake } : {}) };
  await env.BADGES.put("promo", JSON.stringify(promo));
  return json({ code });
}

async function revoke(request, env, code) {
  let b;
  try { b = await request.json(); } catch { b = {}; }
  const promo = await readDoc(env, "promo");
  const p = promo[code];
  if (!p) return json({ error: "not_found" }, 404);
  p.revoked = true;
  p.revokedAt = now();
  let taken = 0;
  if (b && b.takeBack) {
    const doc = await readDoc(env, "badges");
    const log = await readDoc(env, "grantlog");
    const src = "promo:" + code;
    for (const r of p.redeemers || []) {
      const e = doc[r.uid];
      const mine = log[r.uid] || {};
      for (const bid of r.gave || []) {
        if (!mine[bid] || mine[bid].src !== src) continue;   // re-granted since by someone else: stays
        delete mine[bid];
        if (e && bid.startsWith("frame:") && Array.isArray(e.frames)) {   // 2.1.61: a frame the code gave
          e.frames = e.frames.filter((x) => x !== bid.slice(6));
          if (e.grants) delete e.grants[bid];
          taken++;
        } else if (e && Array.isArray(e.badges)) {
          e.badges = e.badges.filter((x) => x !== bid);
          if (e.grants) delete e.grants[bid];
          taken++;
        }
      }
      if (log[r.uid] && !Object.keys(log[r.uid]).length) delete log[r.uid];
    }
    p.takenBack = true;
    if (taken) await writeBadges(env, doc);
    await env.BADGES.put("grantlog", JSON.stringify(log));
  }
  await env.BADGES.put("promo", JSON.stringify(promo));
  return json({ ok: true, taken });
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
  if (slowDown(uid)) return json({ error: "slow_down" }, 429);
  const code = normCode(b.code);
  const promo = await readDoc(env, "promo");
  const p = CODE_RE.test(code) ? promo[code] : null;
  if (!p) { miss(uid); return json({ error: "not_found" }, 404); }
  if (p.revoked) return json({ error: "revoked" }, 410);
  if (p.until && now() > p.until) return json({ error: "expired" }, 410);
  if ((p.redeemers || []).some((r) => r.uid === uid)) return json({ error: "already" }, 409);
  if (p.uses > 0 && p.used >= p.uses) return json({ error: "used_up" }, 409);

  if (p.fake) {   // grants nothing, only counts
    const badgesDoc = await readDoc(env, "badges");
    const name = String(badgesDoc[uid]?.name || b.name || "").toLowerCase().replace(/[^a-z0-9._]/g, "").slice(0, 40);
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
  const want = [...p.badges, ...(p.promoBadge ? [p.promoBadge] : [])];
  const gave = [];
  const t = now();
  for (const bid of want) {
    if (bid.startsWith("frame:")) {   // 2.1.61: a frame goes to the entry's "frames"
      const fid = bid.slice(6);
      e.frames = Array.isArray(e.frames) ? e.frames : [];
      if (e.frames.includes(fid)) continue;
      e.frames.push(fid);
      e.grants[bid] = { by: owner, byName: ownerName, at: t };
      (log[uid] ||= {})[bid] = { src: "promo:" + code, at: t };
      gave.push(bid);
      continue;
    }
    if (e.badges.includes(bid)) continue;
    e.badges.push(bid);
    e.grants[bid] = { by: owner, byName: ownerName, at: t };
    (log[uid] ||= {})[bid] = { src: "promo:" + code, at: t };
    gave.push(bid);
  }
  doc[uid] = e;
  const name = String(e.name || b.name || "").toLowerCase().replace(/[^a-z0-9._]/g, "").slice(0, 40);
  p.used = (p.used || 0) + 1;
  (p.redeemers ||= []).push({ uid, name, at: t, gave });
  if (gave.length) {
    await writeBadges(env, doc);
    await env.BADGES.put("grantlog", JSON.stringify(log));
  }
  await env.BADGES.put("promo", JSON.stringify(promo));
  return json({ ok: true, badges: want });
}

async function grantlogPut(request, env, uid) {
  let b;
  try { b = await request.json(); } catch { return json({ error: "bad json" }, 400); }
  const bid = String(b?.bid || "");   // a badge id, or "frame:<id>" for a frame
  if (!BID_RE.test(bid.replace(/^frame:/, ""))) return json({ error: "bad bid" }, 400);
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
  /^\/promo\/[A-Za-z0-9-]{12,14}\/revoke$/.test(p) || /^\/grantlog\/\d{1,30}$/.test(p);

// serialized: the worker's write queue (badges.json, promo and grantlog change under one lock).
export async function handlePromo(request, env, p, isAdmin, serialized, ownerOK = () => true) {
  const m = request.method;
  const pi = p.match(PIMG_RE);
  if (pi && (m === "GET" || m === "HEAD")) return serveImg(env, pi[1], m === "HEAD");
  if (p === "/promo/redeem" && m === "POST") return serialized(() => redeem(request, env));
  if (!isAdmin(request)) return json({ error: "bad token" }, 401);
  if (p === "/promo" && m === "POST") return serialized(() => create(request, env, ownerOK(request)));
  if (p === "/promo/img" && m === "POST") return uploadImg(request, env);
  if (p === "/promo.json" && m === "GET") return new Response((await env.BADGES.get("promo")) || "{}", { headers: JSONH });
  if (p === "/grantlog.json" && m === "GET") return new Response((await env.BADGES.get("grantlog")) || "{}", { headers: JSONH });
  const rv = p.match(/^\/promo\/([A-Za-z0-9-]{12,14})\/revoke$/);
  if (rv && m === "POST") return serialized(() => revoke(request, env, normCode(rv[1])));
  const gl = p.match(/^\/grantlog\/(\d{1,30})$/);
  if (gl && m === "PUT") return serialized(() => grantlogPut(request, env, gl[1]));
  return new Response("method not allowed", { status: 405 });
}
