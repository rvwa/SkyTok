// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// skytok badges backend: JSON documents in Workers KV.
//   GET  /badges.json   public, the list every skytok install downloads at launch
//   PUT  /badges.json   replaces it; needs "Authorization: Bearer <token>", token ∈ secret WRITE_TOKENS
//   GET  /me.json       public: what each user set for themselves (0.45, owner's list 0.42)
//                       {uid: {color:"#RRGGBB"|null, grad:bool, order:[bid…], custom:{cid:{title,desc,img}}}}
//   PUT  /me/<uid>      the user's own entry. 2.1.8 bound it to the first device's secret; 2.1.19 (owner) takes it
//                       from any device again, with the write limits of the VPS front and a short history per entry
//                       (mehist:<uid>, the last 5 versions) for an admin to undo vandalism. Plain colours for everyone;
//                       gradients stay with badges. A custom badge can be edited only by its holder and never named
//                       like a catalog badge (also not with look-alike letters or invisible characters).
//   DELETE /sec/<uid>   admins only: drops the uid's device binding (the next write binds again)
//   /rebind/…           2.1.9: a new device asks for the binding, an admin moves it (see rebind())
//   me.json also carries "frame" (the avatar frame a user wears for everyone) and "name" (handle), (2.1.29)
//   "ownerGrad": the creator badge's own two colours, set only by its holder, and (2.1.42) "gp": the badge whose gradient
//   the nick shows; (2.1.54) "ng": own nick gradient {c, s}; (2.1.49) "fr": the frame worn ("catears", "catears2", "tilkayo" from badges.json "frames", "rays" from supporter).
//   GET  /rec.json      public: recommended accounts {uid: {by, byName, reason, at}}
//   PUT  /rec/<uid>     admins only (WRITE_TOKENS): {byName, reason}; DELETE removes it
//   /config.json        2.1.49: light remote config for the mod (GET public, PUT admins)
//   /promo…, /grantlog… 2.1.48: promo codes and where each grant came from (promo.js)
//   /verify…            2.1.40: account verification by a comment (verify.js); with it turned on, PUT /me needs its token
// The mod validates privileged grants itself (only `_owner` may grant owner/developer/custom), so this
// server only decides who may write at all. Give a token to the owner and to each developer.
import { handleVerify, verifiedRequest } from "./verify.js";
import { isPromoPath, handlePromo } from "./promo.js";
const KEY = "badges";
const MAX_BYTES = 512 * 1024;
const ME_BODY_MAX = 400 * 1024;        // one PUT /me (a base64 PNG of ≤128 KB fits)
const ME_DOC_MAX = 8 * 1024 * 1024;    // me.json as a whole: past this, new entries are refused (the disk stays safe)
const CONFIG_MAX = 64 * 1024;          // /config.json
const BACKUPS = 20;                    // previous badges.json versions kept (bak:<n>)

// 2.1.8: every write goes through one queue, so two writers never read the same document and lose each other's change.
let writeChain = Promise.resolve();
// 2.1.65: also used by vps/economy.mjs (badge exchange takes a badge off in this same queue)
export function serialized(fn) {
  const run = writeChain.then(fn, fn);
  writeChain = run.catch(() => {});
  return run;
}
const JSON_HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
  "access-control-allow-origin": "*",
};
const RESERVED = ["owner", "developer", "создатель", "разработчик", "supporter", "old", "олд", "bughunter", "skytok", "admin", "админ", "verified", "рекомендуемый", "manager", "менеджер", "фишка-дел", "помощь в разработке", "helper", "тестер", "tester", "друг", "friend", "сладость", "sweet",
  "promocoder", "promocoder_secret", "промокодер", "dolbaeb", "artist", "рисовальщик", "burgerking", "бургер кинг", "nickgrad", "skyid", "sky id", "скайайди"];

// 2.1.8: names compared by their «skeleton»: compatibility form, no invisible / formatting characters, lower case,
// Cyrillic and Greek look-alikes as their Latin twins, only letters and digits.
const HOMO = { "а": "a", "в": "b", "е": "e", "ё": "e", "к": "k", "м": "m", "н": "h", "о": "o", "р": "p", "с": "c", "т": "t", "у": "y", "х": "x",
  "і": "i", "ї": "i", "ј": "j", "ѕ": "s", "ԁ": "d", "ɡ": "g", "ɩ": "i", "α": "a", "ο": "o", "ρ": "p", "ε": "e", "κ": "k", "ν": "v", "τ": "t", "υ": "u", "χ": "x",
  "0": "o", "1": "l", "3": "e", "4": "a", "5": "s", "@": "a", "$": "s" };
const INVISIBLE = /[\p{Cf}\p{Cc}\p{Co}\p{Cn}\u115F\u1160\u3164\uFFA0\u2800]/u;
function skeleton(text) {
  const t = String(text).normalize("NFKC").toLowerCase().replace(/[\p{Cf}\p{Mn}\p{Me}]/gu, "");
  return [...t].map((ch) => HOMO[ch] || ch).join("").replace(/[^\p{L}\p{N}]/gu, "");
}
const RESERVED_SK = RESERVED.map(skeleton);
function reservedName(title) {
  const sk = skeleton(title);
  if (!sk) return true;
  return RESERVED_SK.some((r) => sk === r || (r.length >= 5 && sk.includes(r)));
}

function tokenOK(request, env) {
  const given = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!given) return false;
  if (ownerTokenOK(request, env)) return true;
  return String(env.WRITE_TOKENS || "")
    .split(",").map((t) => t.trim()).filter(Boolean)
    .some((t) => t.length === given.length && [...t].reduce((a, c, i) => a | (c.charCodeAt(0) ^ given.charCodeAt(i)), 0) === 0);
}

const json = (obj, status = 200) => new Response(JSON.stringify(obj), { status, headers: JSON_HEADERS });

// 2.1.61 (security audit 05.12: «чтобы никто не мог получить бету бесплатно»): any WRITE_TOKENS holder could PUT a
// supporter badge (= the beta) for anyone, and 4 supporters had been given by an admin, not the owner. The badges that
// open the beta or the own gradient now change only with the owner's own token (OWNER_WRITE_TOKEN); other tokens keep
// every other badge.
const PRIVILEGED = new Set(["owner", "developer", "supporter", "beta", "nickgrad"]);
const isPrivileged = (bid) => typeof bid === "string" && (PRIVILEGED.has(bid) || /^c\d+$/.test(bid));
const isRecord = (value) => !!value && typeof value === "object" && !Array.isArray(value);
function boundedDoc(value) {
  const stack = [[value,0]];
  let seen = 0;
  while (stack.length) {
    const [item,depth] = stack.pop();
    if (++seen > 40000 || depth > 12) return false;
    if (item && typeof item === "object") {
      for (const [k,v] of Object.entries(item)) {
        if (["__proto__", "constructor", "prototype"].includes(k)) return false;
        stack.push([v,depth+1]);
      }
    }
  }
  return true;
}
const normalized = (value) => Array.isArray(value) ? value.map(normalized) : isRecord(value)
  ? Object.fromEntries(Object.keys(value).sort().map((key) => [key, normalized(value[key])])) : value;
export function ownerTokenOK(request, env) {
  const given = (request.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  const t = String(env.OWNER_WRITE_TOKEN || "");
  return !!t && t.length === given.length && [...t].reduce((a, c, i) => a | (c.charCodeAt(0) ^ given.charCodeAt(i)), 0) === 0;
}
function privilegedChange(before, after) {
  if (String(before._owner || "") !== String(after._owner || "")) return "_owner";
  const pick = (e) => {
    const badges = [...new Set((Array.isArray(e?.badges) ? e.badges : []).filter(isPrivileged))].sort();
    const grants = Object.entries(isRecord(e?.grants) ? e.grants : {}).filter(([key]) => isPrivileged(key));
    const custom = Object.entries(isRecord(e?.custom) ? e.custom : {}).filter(([key]) => isPrivileged(key));
    const perms = [...new Set(Array.isArray(e?.perms) ? e.perms.filter((p) => typeof p === "string") : [])].sort();
    return JSON.stringify(normalized({ badges, grants: Object.fromEntries(grants), custom: Object.fromEntries(custom), perms }));
  };
  for (const uid of new Set([...Object.keys(before), ...Object.keys(after)])) {
    if (uid.startsWith("_")) continue;
    if (pick(before[uid]) !== pick(after[uid])) return uid;
  }
  return null;
}

// Custom badge pictures: /img/<cid>-<version>.png, PNG only, ≤ 128 KB. Names are versioned
// by the mod, so a stored picture never changes and can be cached for good.
const IMG_RE = /^\/img\/([A-Za-z0-9_-]{1,64}\.png)$/;
const IMG_MAX = 128 * 1024;
const PNG_SIG = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
const isPNG = (buf) => { const h = new Uint8Array(buf.slice(0, 8)); return h.length === 8 && PNG_SIG.every((b, i) => h[i] === b); };

async function image(request, env, name) {
  if (request.method === "GET") {
    const buf = await env.BADGES.get("img:" + name, "arrayBuffer");
    if (!buf) return new Response("not found", { status: 404 });
    return new Response(buf, { headers: { "content-type": "image/png", "cache-control": "public, max-age=31536000, immutable", "access-control-allow-origin": "*" } });
  }
  if (request.method === "PUT") {
    if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
    const buf = await request.arrayBuffer();
    if (buf.byteLength > IMG_MAX) return json({ error: "too large" }, 413);
    if (!isPNG(buf)) return json({ error: "not a png" }, 400);
    await env.BADGES.put("img:" + name, buf);
    return json({ ok: true });
  }
  return new Response("method not allowed", { status: 405 });
}

async function sha256(text) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function readDoc(env, key) {
  try { return JSON.parse((await env.BADGES.get(key)) || "{}"); } catch { return {}; }
}

function b64ToBuf(s) {
  const bin = atob(s);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out.buffer;
}

const REBIND_MAX = 300;   // pending requests kept; the oldest go first
async function rebind(request, env, uid, approve) {
  const all = await readDoc(env, "rebind");
  if (request.method === "POST" && !approve) {
    const text = await request.text();
    if (text.length > 2000) return json({ error: "too large" }, 413);
    let body;
    try { body = JSON.parse(text); } catch { return json({ error: "bad json" }, 400); }
    const secret = typeof body?.secret === "string" ? body.secret : "";
    if (secret.length < 16 || secret.length > 200) return json({ error: "no secret" }, 401);
    // 2.1.63 (audit 05.12, NEW-6): a request for someone else's uid replaced the real one; now only the account itself
    // (its verification token) may ask, once verification is on
    if (!(await verifiedRequest(request, env, uid))) return json({ error: "verify" }, 428);
    const h = await sha256(secret);
    const bound = ((await env.BADGES.get("sec:" + uid)) || "").trim();
    if (!bound || bound === h) return json({ ok: true, bound: true });   // nothing to move
    const name = String(body.name || "").replace(/[^\p{L}\p{N}._ -]/gu, "").slice(0, 40);
    all[uid] = { h, name, at: Math.floor(Date.now() / 1000) };
    const keys = Object.keys(all).sort((a, b) => all[a].at - all[b].at);
    while (keys.length > REBIND_MAX) delete all[keys.shift()];
    await env.BADGES.put("rebind", JSON.stringify(all));
    return json({ ok: true, pending: true });
  }
  if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
  const req = all[uid];
  if (!req) return json({ error: "no request" }, 404);
  if (approve && request.method === "POST") await env.BADGES.put("sec:" + uid, req.h);
  else if (request.method !== "DELETE") return new Response("method not allowed", { status: 405 });
  delete all[uid];
  await env.BADGES.put("rebind", JSON.stringify(all));
  return json({ ok: true });
}

async function putMe(request, env, uid) {
  // 2.1.40: once the owner turns verification on (PUT /verify.json), only a phone that proved the account (verify.js)
  // or an admin writes its entry. 428, not 403: the front counts 401/403 as a failed sign-in.
  if (!tokenOK(request, env) && !(await verifiedRequest(request, env, uid)))
    return json({ error: "verify" }, 428);
  const text = await request.text();
  if (text.length > ME_BODY_MAX) return json({ error: "too large" }, 413);
  let body;
  try { body = JSON.parse(text); } catch { return json({ error: "bad json" }, 400); }
  if (!body || typeof body !== "object" || Array.isArray(body)) return json({ error: "bad json" }, 400);
  // 2.1.19 (owner: «убери задумку, что на каждом устройстве свой код для значков и т. д., сделай просто: если ты на
  // аккаунте в TikTok, ты с ним что угодно делать можешь»): no device binding any more, the account's entry is taken from
  // any device (the mod writes only the uid it is logged in with). What is left against vandalism: the VPS front limits
  // writes per address and logs each one (server/vps/server.mjs), and the last versions of every entry are kept
  // (mehist:<uid>), so an admin can put a spoiled one back. Granting badges stays with the admin tokens only.
  const me = await readDoc(env, "me");
  if (!me[uid] && text.length + JSON.stringify(me).length > ME_DOC_MAX) return json({ error: "storage full" }, 507);
  const entry = { ...(me[uid] || {}) };
  if ("color" in body) {
    if (body.color === null || body.color === "") delete entry.color;
    else if (/^#[0-9A-Fa-f]{6}$/.test(String(body.color))) entry.color = String(body.color).toUpperCase();
    else return json({ error: "bad color" }, 400);
  }
  if ("grad" in body) entry.grad = !!body.grad;
  // 2.1.4: the joke «country» the user posts from (a fixed set of keys), null = none.
  if ("jc" in body) {
    const JC = ["antarctica", "atlantis", "moon", "mars", "eldorado", "shambhala", "cloudland"];
    if (body.jc === null || body.jc === "") delete entry.jc;
    else if (JC.includes(String(body.jc))) entry.jc = String(body.jc);
    else return json({ error: "bad jc" }, 400);
  }
  // 0.84: the avatar frame this user wears for everyone (0 = none), and their current @handle.
  if ("frame" in body) {
    const f = Number(body.frame);
    if (!Number.isInteger(f) || f < 0 || f > 999) return json({ error: "bad frame" }, 400);
    if (f === 0) delete entry.frame; else entry.frame = f;
  }
  if ("name" in body) {
    const n = String(body.name || "").toLowerCase();
    if (!/^[\p{L}\p{N}._]{1,40}$/u.test(n)) return json({ error: "bad name" }, 400);   // 2.1.67: Cyrillic handles too
    entry.name = n;
  }
  // 2.1.42 (owner 27.11, through the patcher): which of the user's badges colours the nick (the mod's «badges.gradPick»), so
  // the patcher shows the gradient picked in the mod; null / "" clears it. Which badges a user holds is the mod's and the
  // patcher's business (the creator's own badge is not listed per uid), so it is taken as it comes.
  if ("gp" in body) {
    if (body.gp === null || body.gp === "") delete entry.gp;
    else if (typeof body.gp === "string" && body.gp.length <= 40 && !INVISIBLE.test(body.gp) && body.gp.trim() === body.gp) entry.gp = body.gp;
    else return json({ error: "bad gp" }, 400);
  }
  // 2.1.49 (owner 02.12, photos 13/14): the frame the user wears. "catears"/"catears2"/"tilkayo" (2.1.52) only when badges.json lists it in
  // the uid's "frames" (granted by the owner); "rays" comes with the supporter badge; "none" / null takes it off.
  if ("fr" in body) {
    const fr = body.fr;
    if (fr === null || fr === "" || fr === "none") delete entry.fr;
    else if (fr === "catears" || fr === "catears2" || fr === "tilkayo" || fr === "lace" || fr === "patpat" || fr === "rays") {   // 2.1.61: «кружево»
      const held = (await readDoc(env, KEY))[uid] || {};
      const ok = fr === "rays" ? Array.isArray(held.badges) && held.badges.includes("supporter")
        // 2.1.63 (owner 05.12: «кошачьи уши одной рамкой»): either cat-ear frame held lets the user wear both looks
        : Array.isArray(held.frames) && (held.frames.includes(fr) || (fr.startsWith("catears") && held.frames.some((x) => x.startsWith("catears"))));
      if (!ok) return json({ error: "not your frame" }, 403);
      entry.fr = fr;
    } else return json({ error: "bad fr" }, 400);
  }
  // 2.1.54 (owner 03.12): own nick gradient {"c": 2–3 × "#RRGGBB", "s": 0…20 s per cycle (0 = still)}; null / "" clears it.
  // Only for the owner, a custom badge from the owner, or the right "nickgrad" (mayNickGrad).
  if ("ng" in body) {
    if (body.ng === null || body.ng === "") delete entry.ng;
    else {
      const g = body.ng;
      const c = g && Array.isArray(g.c) ? g.c : null;
      const sp = Number(g?.s ?? 0);
      // 15.12 (owner: «как в эталоне»): two to five colours (it was three), and a new gradient once a minute — everyone
      // sees it, so it does not need changing by the second; checked here, where an edited mod cannot skip it
      if (!c || c.length < 2 || c.length > 5 || !c.every((x) => /^#[0-9A-Fa-f]{6}$/.test(String(x))) || !Number.isFinite(sp) || sp < 0 || sp > 20)
        return json({ error: "bad ng" }, 400);
      if (!mayNickGrad(await readDoc(env, KEY), uid)) return json({ error: "no right" }, 403);
      const next = { c: c.map((x) => String(x).toUpperCase()), s: Math.round(sp * 10) / 10 };
      const same = !!entry.ng && Array.isArray(entry.ng.c) && entry.ng.c.join() === next.c.join();
      if (!same) {
        const wait = 60 - Math.floor((Date.now() - (Number(entry.ngAt) || 0)) / 1000);
        if (wait > 0 && !tokenOK(request, env)) return json({ error: "too_often", wait }, 429);
        entry.ngAt = Date.now();
      }
      entry.ng = next;
    }
  }
  // 2.1.65 (owner 06.12: «менять порядок капсул в профиле по зажатию, изменённый порядок видят все»): the profile's
  // capsules in the order the user put them, e.g. ["rec","frame","tg","music","since","stickers"]; null takes it off.
  if ("caps" in body) {
    if (body.caps === null) delete entry.caps;
    else if (!Array.isArray(body.caps) || body.caps.length > 10 || body.caps.some((c) => typeof c !== "string" || !/^[a-z0-9_-]{1,16}$/.test(c)))
      return json({ error: "bad caps" }, 400);
    else entry.caps = [...new Set(body.caps)];
  }
  // 2.1.67 (owner 07.12: «шрифт ника… только для саппортов, свой шрифт из файла нельзя»): one of the fonts at /fonts/<id>.ttf.
  if ("font" in body) {
    if (body.font === null || body.font === "") delete entry.font;
    else if (!FONTS.includes(String(body.font))) return json({ error: "bad font" }, 400);
    else if (!mayFont(await readDoc(env, KEY), uid, String(body.font))) return json({ error: "font_supporters_only" }, 403);
    else entry.font = String(body.font);
  }
  if ("order" in body) {
    if (!Array.isArray(body.order) || body.order.length > 30 || body.order.some((b) => typeof b !== "string" || b.length > 40))
      return json({ error: "bad order" }, 400);
    entry.order = body.order;
  }
  // 2.1.29 (owner: «свой выбираемый градиент для бейджа создателя»): the holder of the creator badge picks its two colours
  // (["#RRGGBB", "#RRGGBB"]; null puts the catalog's back). Nobody else can colour it.
  if ("ownerGrad" in body) {
    if (body.ownerGrad === null) delete entry.ownerGrad;
    else {
      const held = await readDoc(env, KEY);
      const has = held[uid] && Array.isArray(held[uid].badges) && held[uid].badges.includes("owner");
      if (!has) return json({ error: "not your badge" }, 403);
      const g = body.ownerGrad;
      if (!Array.isArray(g) || g.length !== 2 || !g.every((x) => /^#[0-9A-Fa-f]{6}$/.test(String(x)))) return json({ error: "bad gradient" }, 400);
      entry.ownerGrad = g.map((x) => String(x).toUpperCase());
    }
  }
  if (body.custom && typeof body.custom === "object") {
    const badges = await readDoc(env, KEY);
    const held = (badges[uid] && badges[uid].custom) || {};
    const custom = { ...(entry.custom || {}) };
    for (const [cid, c] of Object.entries(body.custom)) {
      if (!held[cid]) return json({ error: "not your custom badge" }, 403);
      const title = String((c && c.title) || "").trim().slice(0, 32);
      const desc = String((c && c.desc) || "").trim().slice(0, 120);
      if (!title || INVISIBLE.test(title) || reservedName(title)) return json({ error: "reserved name" }, 400);
      if (INVISIBLE.test(desc)) return json({ error: "bad description" }, 400);
      const out = { title, desc };
      // 2.1.4 (owner: «кастом бейджу можно сделать кастом градиент из двух цветов»): grad = ["#RRGGBB", "#RRGGBB"].
      if (Array.isArray(c.grad)) {
        if (c.grad.length !== 2 || !c.grad.every((x) => /^#[0-9A-Fa-f]{6}$/.test(String(x)))) return json({ error: "bad gradient" }, 400);
        out.grad = c.grad.map((x) => String(x).toUpperCase());
      } else if (c.grad === undefined && custom[cid] && custom[cid].grad) out.grad = custom[cid].grad;
      if (c.png) {
        const buf = b64ToBuf(String(c.png));
        if (buf.byteLength > IMG_MAX || !isPNG(buf)) return json({ error: "bad picture" }, 400);
        const name = `me-${uid}-${Date.now()}.png`;
        await env.BADGES.put("img:" + name, buf);
        out.img = "/img/" + name;
        // The picture it replaces is gone with it (each write used to leave its old file on the disk).
        const old = custom[cid] && custom[cid].img;
        const oldName = typeof old === "string" && old.startsWith(`/img/me-${uid}-`) ? old.slice(5) : null;
        if (oldName && /^[A-Za-z0-9_-]{1,64}\.png$/.test(oldName)) await env.BADGES.delete("img:" + oldName).catch(() => {});
      } else if (custom[cid] && custom[cid].img) out.img = custom[cid].img;
      custom[cid] = out;
    }
    entry.custom = custom;
  }
  if (me[uid] && JSON.stringify(me[uid]) !== JSON.stringify(entry)) {
    let hist = [];
    try { hist = JSON.parse((await env.BADGES.get("mehist:" + uid)) || "[]"); } catch { hist = []; }
    if (!Array.isArray(hist)) hist = [];
    hist.unshift({ at: Date.now(), entry: me[uid] });
    await env.BADGES.put("mehist:" + uid, JSON.stringify(hist.slice(0, 5)));
  }
  me[uid] = entry;
  await env.BADGES.put("me", JSON.stringify(me));
  meOut.at = 0;
  return json({ ok: true, entry });
}

// Who may wear an own nick gradient ("ng"), owner 04.12 («у каждого бейджа снова свой градиент; свой градиент ника — только
// у владельца и у владельцев кастомного значка, плюс отдельная выдача nickgrad»): the owner, a custom badge the owner gave,
// or the right "nickgrad" (a badge or perms). Supporter / developer no longer give it.
function mayNickGrad(doc, uid) {
  const held = doc[uid] || {};
  const badges = Array.isArray(held.badges) ? held.badges : [];
  const owner = String(doc._owner || "");
  // 15.12 (owner: «саппорты тоже могут ставить кастомный градиент»): the supporter badge gives the right too
  return badges.some((b) => b === "owner" || b === "nickgrad" || b === "supporter") ||
    (Array.isArray(held.perms) && held.perms.includes("nickgrad")) ||
    badges.some((b) => /^c\d+$/.test(b) && held.grants?.[b]?.by === owner) || (!!owner && uid === owner);
}
const FONTS = ["googlesans", "lilita", "minecraft", "sfexpanded", "lobster", "mono", "poster", "russo", "hand"];   // 2.1.72: +4; 22.12: +hand (Caveat)
// 2.1.68: or the font given by a promo code (badges.json entry "fonts", promo.js "font:<id>" / "font:all")
function mayFont(doc, uid, font) {
  const b = Array.isArray(doc[uid]?.badges) ? doc[uid].badges : [];
  return b.some((x) => x === "supporter" || x === "developer" || x === "owner") || (!!doc._owner && uid === String(doc._owner)) ||
    (Array.isArray(doc[uid]?.fonts) && doc[uid].fonts.includes(font));
}
// 2.1.67: the upgraded gift a user wears for everyone (economy.mjs POST /gifts/wear); null takes it off. Written by the
// server only (PUT /me never touches "wear"), in this queue, so it never races a PUT /me.
export function setWear(env, uid, wear, onlyIid) {
  return serialized(async () => {
    const me = await readDoc(env, "me");
    const e = me[uid];
    if (onlyIid && (!e || !e.wear || e.wear.iid !== onlyIid)) return false;
    if (!wear && (!e || !e.wear)) return false;
    me[uid] = { ...(e || {}) };
    if (wear) me[uid].wear = wear; else delete me[uid].wear;
    await env.BADGES.put("me", JSON.stringify(me));
    meOut.at = 0;
    return true;
  });
}
// 2.1.55 (owner 03.12: «градиент проверялся на достоверность»): me.json goes out without the "ng" of anyone who lost the
// right since (a badge taken away), so it stops showing at once, not only at their next write. Rebuilt at most every 10 s.
let meOut = { at: 0, text: "" };
async function meForReaders(env) {
  if (meOut.source === env.BADGES && Date.now() - meOut.at < 10_000) return meOut.text;
  const raw = (await env.BADGES.get("me")) || "{}";
  let text = raw;
  if (raw.includes('"ng"') || raw.includes('"font"')) {
    try {
      const me = JSON.parse(raw);
      const doc = await readDoc(env, KEY);
      let cut = false;
      for (const [uid, e] of Object.entries(me)) {
        if (e && e.ng && !mayNickGrad(doc, uid)) { me[uid] = { ...e }; delete me[uid].ng; cut = true; }
        if (e && e.font && !mayFont(doc, uid, e.font)) { me[uid] = { ...me[uid] }; delete me[uid].font; cut = true; }
      }
      if (cut) text = JSON.stringify(me);
    } catch { text = raw; }
  }
  meOut = { at: Date.now(), source: env.BADGES, text };
  return text;
}

async function rec(request, env, uid) {
  if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
  const doc = await readDoc(env, "rec");
  if (request.method === "DELETE") {
    delete doc[uid];
  } else {
    let body;
    try { body = await request.json(); } catch { return json({ error: "bad json" }, 400); }
    doc[uid] = {
      byName: String(body.byName || "").slice(0, 40),
      by: String(body.by || "").replace(/\D/g, "").slice(0, 30),
      reason: String(body.reason || "").slice(0, 140),
      // 2.1.17 (owner: «помимо «рекомендовано» добавь «не рекомендовано», противоположность»): the record's kind
      kind: body.kind === "bad" ? "bad" : "good",
      at: Math.floor(Date.now() / 1000),
    };
  }
  await env.BADGES.put("rec", JSON.stringify(doc));
  return json({ ok: true });
}

export default {
  async fetch(request, env, ctx) {
    const { pathname } = new URL(request.url);
    if (request.method === "OPTIONS") {
      return new Response(null, { headers: { ...JSON_HEADERS, "access-control-allow-methods": "GET, PUT, POST, DELETE", "access-control-allow-headers": "authorization, content-type, x-skytok-verify" } });
    }
    const img = pathname.match(IMG_RE);
    if (img) return request.method === "GET" ? image(request, env, img[1]) : serialized(() => image(request, env, img[1]));

    if (pathname === "/verify.json" || pathname.startsWith("/verify/")) {
      const r = await handleVerify(request, env, pathname, {
        isOwner: (req) => ownerTokenOK(req, env),
        isLocalBot: (req) => ctx?.trustedLocalBot === true && tokenOK(req, env),
      });
      if (r) return r;
    }
    // 2.1.49 (owner 03.12: «мелкие обновления приходят без обновления приложения»): a light config the mod reads at
    // launch (strings, switches, numbers; never code). GET public, cached 5 min; PUT admins only.
    //   {"v": N, "flags": {name: bool|number|string}, "strings": {key: string | {ru, en, uk, be, kk}}}
    if (pathname === "/config.json") {
      if (request.method === "GET")
        return new Response((await env.BADGES.get("config")) || '{"v":0,"flags":{},"strings":{}}', { headers: { ...JSON_HEADERS, "cache-control": "public, max-age=300" } });
      if (request.method !== "PUT") return new Response("method not allowed", { status: 405 });
      if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
      if (!ownerTokenOK(request, env)) return json({ error: "owner_only" }, 403);
      const text = await request.text();
      if (text.length > CONFIG_MAX) return json({ error: "too large" }, 413);
      let c;
      try { c = JSON.parse(text); } catch { return json({ error: "bad json" }, 400); }
      const obj = (x) => x && typeof x === "object" && !Array.isArray(x);
      if (!obj(c) || !Number.isSafeInteger(c.v) || c.v < 0 || !obj(c.flags ?? {}) || !obj(c.strings ?? {})) return json({ error: "bad config" }, 400);
      const flagOK = (x) => typeof x === "boolean" || (typeof x === "number" && Number.isFinite(x)) || (typeof x === "string" && x.length <= 500);
      const strOK = (x) => typeof x === "string" ? x.length <= 2000 : obj(x) && Object.values(x).every((t) => typeof t === "string" && t.length <= 2000);
      if (!Object.values(c.flags ?? {}).every(flagOK) || !Object.values(c.strings ?? {}).every(strOK)) return json({ error: "bad config" }, 400);
      const out = JSON.stringify({ v: c.v, flags: c.flags ?? {}, strings: c.strings ?? {} });
      return serialized(async () => {
        const raw = await env.BADGES.get("config");
        if (raw !== null && raw !== undefined) {
          let cur;
          try { cur = JSON.parse(raw); } catch { return json({ error: "unavailable" }, 503); }
          if (!Number.isSafeInteger(cur?.v)) return json({ error: "unavailable" }, 503);
          if (c.v <= cur.v) {
            if (c.v === cur.v && JSON.stringify(normalized(c.flags ?? {})) === JSON.stringify(normalized(cur.flags ?? {})) &&
                JSON.stringify(normalized(c.strings ?? {})) === JSON.stringify(normalized(cur.strings ?? {})))
              return json({ ok: true, v: cur.v });
            return json({ error: "version_not_newer", v: cur.v }, 409);
          }
        }
        await env.BADGES.put("config", out);
        return json({ ok: true, v: c.v });
      });
    }
    if (isPromoPath(pathname)) return handlePromo(request, env, pathname, (req) => tokenOK(req, env), serialized, (req) => ownerTokenOK(req, env));
    if (pathname === "/me.json" && request.method === "GET")
      return new Response(await meForReaders(env), { headers: JSON_HEADERS });
    if (pathname === "/rec.json" && request.method === "GET")
      return new Response((await env.BADGES.get("rec")) || "{}", { headers: JSON_HEADERS });
    const meM = pathname.match(/^\/me\/(\d{1,30})$/);
    if (meM) {
      if (request.method === "PUT") return serialized(() => putMe(request, env, meM[1]));
      if (request.method === "DELETE") {
        if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
        return serialized(async () => {
          const me = await readDoc(env, "me");
          delete me[meM[1]];
          await env.BADGES.put("me", JSON.stringify(me));
          await env.BADGES.delete("sec:" + meM[1]);
          return json({ ok: true });
        });
      }
      return new Response("method not allowed", { status: 405 });
    }
    // 2.1.9 (owner: «цвета ников не дает менять: other device»): a device that is not the bound one asks for the
    // binding; the Telegram bot shows the request to the owner and the admins, one of them moves it (or refuses).
    //   POST   /rebind/<uid>      {secret, name}  anyone (rate-limited by the server); one pending request per uid
    //   GET    /rebind.json                       admins: the pending requests {uid: {h, name, at}}
    //   POST   /rebind/<uid>/ok                   admins: the uid is bound to the requesting device
    //   DELETE /rebind/<uid>                      admins: the request is dropped
    if (pathname === "/rebind.json" && request.method === "GET") {
      if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
      return new Response((await env.BADGES.get("rebind")) || "{}", { headers: JSON_HEADERS });
    }
    const rbM = pathname.match(/^\/rebind\/(\d{1,30})(\/ok)?$/);
    if (rbM) return serialized(() => rebind(request, env, rbM[1], !!rbM[2]));
    // 0.84: an admin forgets which device owns a uid (the next write binds the device it comes from).
    const secM = pathname.match(/^\/sec\/(\d{1,30})$/);
    if (secM && request.method === "DELETE") {
      if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
      await env.BADGES.delete("sec:" + secM[1]);
      return json({ ok: true });
    }
    const recM = pathname.match(/^\/rec\/(\d{1,30})$/);
    if (recM && (request.method === "PUT" || request.method === "DELETE")) return serialized(() => rec(request, env, recM[1]));

    if (pathname !== "/badges.json") return new Response("not found", { status: 404 });

    if (request.method === "GET") {
      const cur = (await env.BADGES.get(KEY)) || "{}";
      return new Response(cur, { headers: { ...JSON_HEADERS, etag: `"${await sha256(cur)}"` } });
    }
    if (request.method === "PUT") {
      if (!tokenOK(request, env)) return json({ error: "bad token" }, 401);
      const text = await request.text();
      if (text.length > MAX_BYTES) return json({ error: "too large" }, 413);
      let doc;
      try { doc = JSON.parse(text); } catch { doc = null; }
      if (!isRecord(doc) || !boundedDoc(doc)) return json({ error: "bad_document" }, 400);
      for (const [uid, entry] of Object.entries(doc)) {
        if (uid === "_owner") {
          if (!/^\d{1,30}$/.test(String(entry ?? ""))) return json({ error: "bad_owner" }, 400);
          continue;
        }
        if (!/^\d{1,30}$/.test(uid) || !isRecord(entry) ||
            (entry.badges !== undefined && (!Array.isArray(entry.badges) || entry.badges.some((b) => typeof b !== "string"))) ||
            (entry.grants !== undefined && !isRecord(entry.grants)) ||
            (entry.custom !== undefined && !isRecord(entry.custom)) ||
            (entry.perms !== undefined && (!Array.isArray(entry.perms) || entry.perms.some((p) => typeof p !== "string"))))
          return json({ error: "bad_entry" }, 400);
      }
      // 2.1.8: a writer that read the document first sends its hash (If-Match); if someone wrote in between, it gets
      // 412 and reads again instead of overwriting that change. The previous version is kept as a backup.
      return serialized(async () => {
        const cur = (await env.BADGES.get(KEY)) || "{}";
        const want = (request.headers.get("if-match") || "").replace(/"/g, "").trim();
        if (want && want !== await sha256(cur)) return json({ error: "changed", etag: await sha256(cur) }, 412);
        if (!ownerTokenOK(request, env)) {
          let before;
          try { before = JSON.parse(cur); } catch { return json({ error: "unavailable" }, 503); }
          if (!isRecord(before) || !boundedDoc(before)) return json({ error: "unavailable" }, 503);
          const who = privilegedChange(before, doc);
          if (who) return json({ error: "owner_only", uid: who }, 403);
        }
        const n = (Number(await env.BADGES.get("bak:next")) || 0) % BACKUPS;
        await env.BADGES.put("bak:" + n, cur);
        await env.BADGES.put("bak:next", String(n + 1));
        const next = JSON.stringify(doc);
        await env.BADGES.put(KEY, next);
        meOut.at = 0;   // a badge taken away hides its gradient at once
        return json({ ok: true, etag: await sha256(next) });
      });
    }
    return new Response("method not allowed", { status: 405 });
  },
};
