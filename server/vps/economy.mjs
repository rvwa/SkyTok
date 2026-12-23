// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Sky tokens, daily quests, badge exchange, gifts and the gift market (2.1.65, owner 06.12: «Скай-токены, квесты, обмен и
// подарки, как в Telegram»). Contract: notes api-contract-2026-12-06-gifts.md. Everything that changes a balance goes
// through one queue (q), so two requests never spend the same tokens; the badge exchange first takes the badge off in
// the badge server's own queue and only then credits here (the two queues never wait on each other).
// Store (accounts store): econ/u/<uid> {balance, history, gifts: [iid], quests}, econ/g/<iid> a gift, econ/catalog,
// econ/market {iid: {gift, price, seller, at}}; pictures gimg/<name>.png (served at /gimg/<name>.png by server.mjs).
import { serialized as badgesQueue } from "../badges-worker/worker.js";
import { writeBadges } from "../badges-worker/promo.js";
import { setWear } from "../badges-worker/worker.js";

// 2.1.68 (owner 07.12, night: «систему подарков, скайтокенов удали полностью»): switched off. Every economy path answers
// 410 {error:"removed"} (the admin ones too); the stored data stays as it is (backup /var/backups/econ-*.tgz).
export const ECONOMY_OFF = true;

let chain = Promise.resolve();
const q = (fn) => { const run = chain.then(fn, fn); chain = run.catch(() => {}); return run; };

const TAPS_PER_TOKEN = 10, TAPS_DAY = 250, TAPS_PER_SEC = 12, PINS_MAX = 9;   // 2.1.67 (owner 07.12)
const HISTORY = 200, SIGN_MAX = 120, MARKET_FEE = 0.10, TRANSFER_FEE = 25, SELL_BACK = 0.7, SELL_DAYS = 7;
const UID_RE = /^\d{1,30}$/, IID_RE = /^[0-9a-f]{16}$/, GID_RE = /^[a-z0-9_-]{1,32}$/, IMG_RE = /^[a-z0-9_-]{1,64}$/;

const QUESTS = [
  { id: "watch30", title: "Посмотри 30 видео", metric: "watch", goal: 30, reward: 20 },
  { id: "watch100", title: "Посмотри 100 видео", metric: "watch", goal: 100, reward: 40 },
  { id: "time20", title: "Смотри TikTok 20 минут", metric: "minutes", goal: 20, reward: 25 },
  { id: "like10", title: "Лайкни 10 видео", metric: "likes", goal: 10, reward: 15 },
  { id: "comments5", title: "Почитай комментарии под 5 видео", metric: "comments", goal: 5, reward: 10 },
];
const NOT_EXCHANGEABLE = new Set(["owner", "developer", "supporter", "frame:rays"]);
const DEFAULTS = {
  regular: {
    heart: { name: "Сердечко с бантиком", price: 50 }, cake: { name: "Торт на др", price: 200 },
    teddy: { name: "Плюшевый мишка", price: 50 }, ring: { name: "Свадебное кольцо", price: 500 },
  },
  exchange: {
    "badge:old": 150, "badge:bughunter": 120, "badge:tester": 200, "badge:manager": 150, "badge:helper": 150, "badge:idea": 120,
    "badge:media": 120, "badge:friend": 100, "badge:sweet": 100, "badge:zhyrny": 80, "badge:promocoder": 60,
    "badge:promocoder_secret": 250, "badge:artist": 150, "badge:dolbaeb": 40, "badge:burgerking": 80,
    "frame:catears": 300, "frame:tilkayo": 400, "frame:lace": 350, "badge:custom": 100,
  },
  bgs: [["Мята", "#8FD9B6", "#5FB99A", 14.6], ["Небо", "#9CC9FF", "#5E95E6", 13], ["Персик", "#FFC7A3", "#F29B6E", 12],
    ["Лаванда", "#CDB8FF", "#9C83F0", 11], ["Лимон", "#FFF0A0", "#F2CF4C", 9], ["Роза", "#FFB3C8", "#EE7A9C", 8],
    ["Изумруд", "#4CC98A", "#1E8E5A", 7], ["Сапфир", "#5B7CFA", "#2D46B8", 6], ["Коралл", "#FF8A7A", "#E0503F", 5],
    ["Аметист", "#B57BEE", "#7A3FC0", 4.5], ["Золото", "#FFD45C", "#C99A1E", 3.5], ["Закат", "#FF9A5C", "#B8429A", 2.5],
    ["Северное сияние", "#5CFFC8", "#3A5BD9", 1.8], ["Серебро", "#E3E7EE", "#9AA3B3", 1.2], ["Чёрный", "#3A3A3A", "#050505", 0.4]],
  patterns: [["Звёзды", "star.fill", 16.4], ["Сердечки", "heart.fill", 14], ["Точки", "circle.fill", 12], ["Ноты", "music.note", 10],
    ["Листья", "leaf.fill", 9], ["Снежинки", "snowflake", 8], ["Молнии", "bolt.fill", 7], ["Луны", "moon.fill", 6],
    ["Искры", "sparkle", 5], ["Короны", "crown.fill", 4], ["Цветы", "camera.macro", 3.5], ["Огоньки", "flame.fill", 2.5],
    ["Бриллианты", "suit.diamond.fill", 1.6], ["Облака", "cloud.fill", 1]],
};

const JSONH = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" };
const json = (o, s = 200) => new Response(JSON.stringify(o), { status: s, headers: JSONH });
const now = () => Date.now();
const mskDay = (t = now()) => new Date(t + 3 * 3600_000).toISOString().slice(0, 10);
const randHex = (n) => [...crypto.getRandomValues(new Uint8Array(n))].map((b) => b.toString(16).padStart(2, "0")).join("");
function rand01() { return crypto.getRandomValues(new Uint32Array(1))[0] / 2 ** 32; }
function roll(list, w) {
  const total = list.reduce((a, x) => a + Math.max(0, w(x)), 0);
  if (total <= 0) return list[0];
  let r = rand01() * total;
  for (const x of list) { r -= Math.max(0, w(x)); if (r < 0) return x; }
  return list[list.length - 1];
}
function cleanSign(s) {
  return String(s ?? "").normalize("NFC").replace(/https?:\/\/\S+|t\.me\/\S+|www\.\S+/gi, "")
    .replace(/[\p{Cc}\p{Cf}\p{Co}\p{Cn}]/gu, "").replace(/\s+/g, " ").trim().slice(0, SIGN_MAX);
}

async function get(env, key, fallback) { try { return (await env.ACCOUNTS.get(key, "json")) ?? fallback; } catch { return fallback; } }
const put = (env, key, v) => env.ACCOUNTS.put(key, JSON.stringify(v));

async function catalog(env) {
  const c = await get(env, "econ/catalog", {});
  return {
    regular: { ...DEFAULTS.regular, ...(c.regular || {}) },
    collectible: c.collectible || {},
    exchange: { ...DEFAULTS.exchange, ...(c.exchange || {}) },
    bgs: c.bgs || DEFAULTS.bgs, patterns: c.patterns || DEFAULTS.patterns,
    _raw: c,
  };
}
async function saveCatalog(env, cat) {
  const raw = cat._raw;
  raw.collectible = cat.collectible;
  await put(env, "econ/catalog", raw);
}
async function acct(env, uid) {
  const a = await get(env, `econ/u/${uid}`, {});
  a.balance = Number.isInteger(a.balance) ? a.balance : 0;
  a.history = Array.isArray(a.history) ? a.history : [];
  a.gifts = Array.isArray(a.gifts) ? a.gifts : [];
  return a;
}
function move(a, delta, reason, ref) {
  a.balance += delta;
  a.history.unshift({ at: now(), delta, reason, ...(ref ? { ref } : {}) });
  if (a.history.length > HISTORY) a.history.length = HISTORY;
}
const saveAcct = (env, uid, a) => put(env, `econ/u/${uid}`, a);

// For promo.js («tokens:<N>» reward) and the admin: delta may be negative; the balance never goes below zero.
export function credit(env, uid, delta, reason, ref) {
  return q(async () => {
    const a = await acct(env, uid);
    const d = delta < 0 ? -Math.min(a.balance, -delta) : delta;
    move(a, d, reason, ref);
    await saveAcct(env, uid, a);
    return { balance: a.balance, delta: d };
  });
}

async function nameOf(env, uid) {
  const u = await get(env, `users/${uid}`, null);
  if (u && u.handle) return u.handle;
  try { return (JSON.parse((await env.BADGES.get("badges")) || "{}")[uid] || {}).name || null; } catch { return null; }
}
const imgURL = (base, name) => (name ? `${base}/gimg/${name}.png` : null);

function giftView(base, cat, g, viewer) {
  const def = g.kind === "regular" ? cat.regular[g.gift] : cat.collectible[g.gift];
  const view = {
    iid: g.iid, gift: g.gift, kind: g.kind, name: def ? def.name : g.gift,
    // 2.1.67 (owner 07.12: «удали параметр модель»): an upgrade is a number, a backdrop and a pattern over the gift's own picture.
    // Old upgrades keep their model (the mod no longer reads it).
    img: g.upgraded?.model?.img || imgURL(base, def ? def.img || g.gift : g.gift),
    from: g.anon ? null : g.from ? { uid: g.from, name: g.fromName || null } : null,
    signature: g.signature || null, at: g.at,
    upgraded: g.upgraded ? { n: g.upgraded.n, bg: g.upgraded.bg, pattern: g.upgraded.pattern, ...(g.upgraded.model ? { model: g.upgraded.model } : {}) } : null,
    listed: g.listed || null,
  };
  if (viewer === g.owner) {
    if (g.kind === "regular") {
      const left = g.at + SELL_DAYS * 86400_000 - now();
      view.sell = left > 0 ? { price: Math.floor(g.paid * SELL_BACK), until: g.at + SELL_DAYS * 86400_000 } : null;
    } else if (!g.upgraded && def && def.upgrade && (def.upgrade.enabled || (def.upgrade.openAt && def.upgrade.openAt <= now()))) {
      view.upgrade = { price: def.upgrade.price || 0 };
    }
    if (g.anon && g.from) view.from = null;   // anonymous stays anonymous for the receiver too
  }
  return view;
}

export const isEconomyPath = (p) =>
  /^\/(tokens|quests|exchange|gifts)\/\d{1,30}\.json$/.test(p) || /^\/(quests\/\d{1,30}\/progress|exchange\/\d{1,30}|tokens\/\d{1,30}\/tap)$/.test(p) ||
  p === "/gifts.json" || p === "/gifts/send" || p === "/gifts/pin" || p === "/gifts/wear" || /^\/gifts\/[0-9a-f]{16}\/(sell|upgrade|list|unlist|transfer)$/.test(p) ||
  p === "/market.json" || /^\/market\/[0-9a-f]{16}\/buy$/.test(p) ||
  p === "/admin/gifts.json" || p === "/admin/gifts" || /^\/admin\/gifts\/[a-z0-9_-]{1,32}\/(model|img)$/.test(p) ||
  p === "/admin/tokens" || p === "/admin/exchange" || /^\/gimg\/[a-z0-9_-]{1,64}\.png$/.test(p);
// The answers that move tokens or tell a balance are signed by server.mjs (x-skytok-sig).
export const isSignedEconomy = (p) => isEconomyPath(p) && !p.startsWith("/gimg/") && !p.startsWith("/admin/");

// h: {modProof, ownerOK}
export async function handleEconomy(request, env, p, h) {
  const m = request.method;
  const url = new URL(request.url);
  const base = url.origin.replace(/^http:/, "https:");
  const body = async () => { try { const b = await request.json(); return b && typeof b === "object" ? b : {}; } catch { return {}; } };
  const proven = async (uid, b) => UID_RE.test(uid) && !!(await h.modProof(request, env, uid, b));

  // ---- public reads ----
  if (p === "/gifts.json" && m === "GET") {
    const cat = await catalog(env);
    return json({
      regular: Object.entries(cat.regular).filter(([, g]) => !g.hidden).map(([id, g]) => ({ id, name: g.name, price: g.price, img: imgURL(base, g.img || id) })),
      collectible: Object.entries(cat.collectible).filter(([, g]) => !g.hidden).map(([id, g]) => ({
        id, name: g.name, price: g.price, supply: g.supply, sold: g.sold || 0, soldOut: (g.sold || 0) >= g.supply,
        img: imgURL(base, g.img || id),
        models: (g.models || []).map((x) => ({ id: x.id, name: x.name, img: imgURL(base, x.img), chance: x.chance })),
        upgrade: g.upgrade ? { open: !!(g.upgrade.enabled || (g.upgrade.openAt && g.upgrade.openAt <= now())), price: g.upgrade.price || 0, openAt: g.upgrade.openAt || null } : null,
        upgraded: g.upgradedCount || 0 })),
      bgs: cat.bgs.map(([name, top, bottom, chance]) => ({ name, top, bottom, chance })),
      patterns: cat.patterns.map(([name, symbol, chance]) => ({ name, symbol, chance })),
      fees: { market: MARKET_FEE, transfer: TRANSFER_FEE, sellBack: SELL_BACK, sellDays: SELL_DAYS },
      token: imgURL(base, "token"),   // the Sky token coin
    });
  }
  const gl = p.match(/^\/gifts\/(\d{1,30})\.json$/);
  if (gl && m === "GET") {
    const uid = gl[1];
    const viewer = url.searchParams.get("me") === uid && await proven(uid, null) ? uid : null;
    const [cat, a] = await Promise.all([catalog(env), acct(env, uid)]);
    const list = [];
    for (const iid of a.gifts) { const g = await get(env, `econ/g/${iid}`, null); if (g && g.owner === uid) list.push(giftView(base, cat, g, viewer)); }
    // 2.1.67: pinned ones (POST /gifts/pin) first, in the order the owner pinned them
    const pinned = (a.pinned || []).filter((x) => list.some((g) => g.iid === x));
    list.sort((x, y) => (pinned.includes(x.iid) ? pinned.indexOf(x.iid) : PINS_MAX) - (pinned.includes(y.iid) ? pinned.indexOf(y.iid) : PINS_MAX));
    return new Response(JSON.stringify({ gifts: list, pinned }), { headers: { ...JSONH, "vary": "X-Skytok-Verify", "cache-control": url.searchParams.has("me") ? "private, no-store" : "public, max-age=15" } });
  }
  if (p === "/market.json" && m === "GET") {
    const cat = await catalog(env);
    const gift = url.searchParams.get("gift");
    const mk = await get(env, "econ/market", {});
    const out = [];
    for (const [iid, l] of Object.entries(mk)) {
      if (gift && l.gift !== gift) continue;
      const g = await get(env, `econ/g/${iid}`, null);
      if (g && g.listed) out.push({ ...giftView(base, cat, g, null), price: g.listed, seller: { uid: g.owner, name: await nameOf(env, g.owner) } });
    }
    out.sort((x, y) => x.price - y.price);
    return json({ items: out.slice(0, 300) });
  }

  // ---- own account (verification token) ----
  const tk = p.match(/^\/tokens\/(\d{1,30})\.json$/);
  if (tk && m === "GET") {
    if (!(await proven(tk[1], null))) return json({ error: "verify_required" }, 401);
    const a = await acct(env, tk[1]);
    return json({ balance: a.balance, history: a.history, taps: tapState(a) });
  }
  // 2.1.67 (owner 07.12): the tapper. 10 taps = 1 token, 250 taps a day (00:00 MSK); the mod sends a batch every 3–5 s and
  // anything above 12 taps a second since the last batch is cut off.
  const tp = p.match(/^\/tokens\/(\d{1,30})\/tap$/);
  if (tp) {
    if (m !== "POST") return json({ error: "method" }, 405);
    const uid = tp[1];
    const b = await body();
    if (!(await proven(uid, b))) return json({ error: "verify_required" }, 401);
    return q(async () => {
      const a = await acct(env, uid);
      const day = mskDay();
      if (!a.taps || a.taps.day !== day) a.taps = { day, n: 0, last: 0 };
      const t = a.taps;
      const dt = t.last ? Math.min(60, Math.max(0, (now() - t.last) / 1000)) : 10;
      const want = Number.isFinite(Number(b.taps)) && Number(b.taps) > 0 ? Math.floor(Number(b.taps)) : 0;
      const add = Math.min(want, Math.floor(dt * TAPS_PER_SEC), TAPS_DAY - t.n);
      if (add > 0) {
        const before = Math.floor(t.n / TAPS_PER_TOKEN);
        t.n += add;
        const got = Math.floor(t.n / TAPS_PER_TOKEN) - before;
        if (got > 0) {   // one history line per day for the tapper, not 25
          const h = a.history[0];
          if (h && h.reason === "tap" && mskDay(h.at) === day) { a.balance += got; h.delta += got; h.at = now(); }
          else move(a, got, "tap");
        }
      }
      t.last = now();
      await saveAcct(env, uid, a);
      return json({ balance: a.balance, ...tapState(a) });
    });
  }
  const qs = p.match(/^\/quests\/(\d{1,30})(\.json|\/progress)$/);
  if (qs) {
    const uid = qs[1];
    const b = qs[2] === "/progress" ? await body() : null;
    if (!(await proven(uid, b))) return json({ error: "verify_required" }, 401);
    if (qs[2] === ".json" && m !== "GET") return json({ error: "method" }, 405);
    if (qs[2] === "/progress" && m !== "POST") return json({ error: "method" }, 405);
    return q(async () => {
      const a = await acct(env, uid);
      const day = mskDay();
      if (!a.quests || a.quests.day !== day) a.quests = { day, watch: 0, seconds: 0, likes: 0, comments: 0, claimed: [], last: 0 };
      const st = a.quests;
      const awarded = [];
      if (b) {
        // reports come about once a minute; what could not have happened since the last one is cut off
        const dt = st.last ? Math.min(300, Math.max(0, (now() - st.last) / 1000)) : 120;
        const n = (v) => (Number.isFinite(Number(v)) && Number(v) > 0 ? Math.floor(Number(v)) : 0);
        st.watch += Math.min(n(b.watch), Math.floor(dt / 2));
        st.seconds += Math.min(n(b.seconds) || n(b.minutes) * 60, Math.floor(dt));
        st.likes += Math.min(n(b.likes), Math.floor(dt));
        st.comments += Math.min(n(b.comments), Math.floor(dt / 3));
        st.last = now();
        for (const qd of QUESTS) {
          if (st.claimed.includes(qd.id) || progressOf(st, qd) < qd.goal) continue;
          st.claimed.push(qd.id);
          move(a, qd.reward, "quest", qd.id);
          awarded.push(qd.id);
        }
        await saveAcct(env, uid, a);
      }
      return json({ day, balance: a.balance, awarded, quests: QUESTS.map((qd) => ({ id: qd.id, title: qd.title, goal: qd.goal,
        progress: Math.min(qd.goal, progressOf(st, qd)), reward: qd.reward, claimed: st.claimed.includes(qd.id) })) });
    });
  }

  // ---- badge / frame exchange ----
  const ex = p.match(/^\/exchange\/(\d{1,30})(\.json)?$/);
  if (ex) {
    const uid = ex[1];
    const b = ex[2] ? null : await body();
    if (!(await proven(uid, b))) return json({ error: "verify_required" }, 401);
    const cat = await catalog(env);
    const held = JSON.parse((await env.BADGES.get("badges")) || "{}")[uid] || {};
    const offer = exchangeable(held, cat);
    if (ex[2]) return m === "GET" ? json({ items: offer }) : json({ error: "method" }, 405);
    if (m !== "POST") return json({ error: "method" }, 405);
    const item = String(b.item || "");
    const o = offer.find((x) => x.item === item);
    if (!o) return json({ error: "not_exchangeable" }, 400);
    const taken = await badgesQueue(async () => {
      const doc = JSON.parse((await env.BADGES.get("badges")) || "{}");
      const e = doc[uid];
      if (!e) return false;
      const log = JSON.parse((await env.BADGES.get("grantlog")) || "{}");
      let ok = false;
      if (item.startsWith("frame:")) {
        const ids = item === "frame:catears" ? ["catears", "catears2"] : [item.slice(6)];
        if (Array.isArray(e.frames) && ids.some((x) => e.frames.includes(x))) {
          e.frames = e.frames.filter((x) => !ids.includes(x));
          for (const x of ids) { if (e.grants) delete e.grants["frame:" + x]; if (log[uid]) delete log[uid]["frame:" + x]; }
          ok = true;
        }
      } else {
        const bid = item.slice(6);
        if (Array.isArray(e.badges) && e.badges.includes(bid)) {
          e.badges = e.badges.filter((x) => x !== bid);
          if (e.grants) delete e.grants[bid];
          if (log[uid]) delete log[uid][bid];
          ok = true;
        }
      }
      if (!ok) return false;
      await writeBadges(env, doc);
      await env.BADGES.put("grantlog", JSON.stringify(log));
      // the frame worn and the badge order live in me.json; the mod drops what is no longer held
      return true;
    });
    if (!taken) return json({ error: "not_exchangeable" }, 409);
    const r = await credit(env, uid, o.price, "exchange", item);
    return json({ ok: true, item, price: o.price, balance: r.balance });
  }

  // ---- gifts ----
  // 2.1.67 (owner 07.12): up to 9 own gifts pinned first; one upgraded gift worn for everyone (me.json "wear").
  if ((p === "/gifts/pin" || p === "/gifts/wear") && m === "POST") {
    const b = await body();
    const uid = String(b.uid || "");
    if (!(await proven(uid, b))) return json({ error: "verify_required" }, 401);
    if (p === "/gifts/pin") {
      const iids = b.iids;
      if (!Array.isArray(iids) || iids.length > PINS_MAX || iids.some((x) => !IID_RE.test(String(x)))) return json({ error: "bad_request", max: PINS_MAX }, 400);
      return q(async () => {
        const a = await acct(env, uid);
        const pins = [...new Set(iids.map(String))];
        if (pins.some((x) => !a.gifts.includes(x))) return json({ error: "not_yours" }, 403);
        a.pinned = pins;
        await saveAcct(env, uid, a);
        return json({ ok: true, pinned: pins });
      });
    }
    if (b.iid === null || b.iid === "") { await setWear(env, uid, null); return json({ ok: true, wear: null }); }
    const iid = String(b.iid || "");
    if (!IID_RE.test(iid)) return json({ error: "bad_request" }, 400);
    return q(async () => {   // in the gifts queue, so a transfer cannot slip in between the check and the write
      const [cat, g] = await Promise.all([catalog(env), get(env, `econ/g/${iid}`, null)]);
      if (!g) return json({ error: "no_gift" }, 404);
      if (g.owner !== uid) return json({ error: "not_yours" }, 403);
      if (!g.upgraded) return json({ error: "not_upgraded" }, 409);
      const v = giftView(base, cat, g, null);
      const wear = { iid, gift: g.gift, name: v.name, img: v.img, n: g.upgraded.n, bg: g.upgraded.bg, pattern: g.upgraded.pattern };
      await setWear(env, uid, wear);
      return json({ ok: true, wear });
    });
  }
  if (p === "/gifts/send" && m === "POST") {
    const b = await body();
    const from = String(b.uid || ""), to = String(b.to || ""), gid = String(b.gift || "");
    if (!UID_RE.test(to) || !GID_RE.test(gid)) return json({ error: "bad_request" }, 400);
    if (!(await proven(from, b))) return json({ error: "verify_required" }, 401);
    const fromName = await nameOf(env, from);
    return q(async () => {
      const cat = await catalog(env);
      const reg = cat.regular[gid], col = cat.collectible[gid];
      const def = reg || col;
      if (!def || def.hidden) return json({ error: "no_gift" }, 404);
      if (col && (col.sold || 0) >= col.supply) return json({ error: "sold_out" }, 409);
      const a = await acct(env, from);
      if (a.balance < def.price) return json({ error: "no_tokens", balance: a.balance, price: def.price }, 402);
      const iid = randHex(8);
      const g = { iid, gift: gid, kind: reg ? "regular" : "collectible", owner: to, from, fromName, anon: !!b.anon,
        signature: cleanSign(b.signature) || null, at: now(), paid: def.price };
      if (col) { col.sold = (col.sold || 0) + 1; g.serial = col.sold; await saveCatalog(env, cat); }
      move(a, -def.price, "gift_send", iid);
      await put(env, `econ/g/${iid}`, g);
      if (to === from) { a.gifts.unshift(iid); await saveAcct(env, from, a); }
      else {
        await saveAcct(env, from, a);
        const r = await acct(env, to);
        r.gifts.unshift(iid);
        await saveAcct(env, to, r);
      }
      return json({ ok: true, iid, balance: a.balance, gift: giftView(base, cat, g, from) });
    });
  }
  const ga = p.match(/^\/gifts\/([0-9a-f]{16})\/(sell|upgrade|list|unlist|transfer)$/);
  const mb = p.match(/^\/market\/([0-9a-f]{16})\/buy$/);
  if ((ga || mb) && m === "POST") {
    const iid = (ga || mb)[1], action = ga ? ga[2] : "buy";
    const b = await body();
    const uid = String(b.uid || "");
    if (!(await proven(uid, b))) return json({ error: "verify_required" }, 401);
    const buyerName = action === "buy" || action === "transfer" ? await nameOf(env, uid) : null;
    return q(async () => {
      const cat = await catalog(env);
      const g = await get(env, `econ/g/${iid}`, null);
      if (!g) return json({ error: "no_gift" }, 404);
      const def = g.kind === "regular" ? cat.regular[g.gift] : cat.collectible[g.gift];
      const mk = await get(env, "econ/market", {});
      if (action === "buy") {
        if (!g.listed || !mk[iid]) return json({ error: "not_listed" }, 409);
        if (g.owner === uid) return json({ error: "own_gift" }, 409);
        const to = b.to ? String(b.to) : uid;
        if (!UID_RE.test(to)) return json({ error: "bad_request" }, 400);
        const price = g.listed;
        const buyer = await acct(env, uid);
        if (buyer.balance < price) return json({ error: "no_tokens", balance: buyer.balance, price }, 402);
        const sellerUid = g.owner;
        const seller = await acct(env, sellerUid);
        const fee = Math.floor(price * MARKET_FEE);
        move(buyer, -price, "market_buy", iid);
        move(seller, price - fee, "market_sell", iid);
        seller.gifts = seller.gifts.filter((x) => x !== iid);
        if (seller.pinned) seller.pinned = seller.pinned.filter((x) => x !== iid);
        await saveAcct(env, sellerUid, seller);
        await setWear(env, sellerUid, null, iid);
        delete mk[iid];
        await put(env, "econ/market", mk);
        g.listed = null;
        g.owner = to;
        g.at = now();
        if (to !== uid) { g.from = uid; g.fromName = buyerName; g.anon = !!b.anon; g.signature = cleanSign(b.signature) || null; }
        else { g.from = null; g.anon = false; g.signature = null; }
        await put(env, `econ/g/${iid}`, g);
        if (to === uid) { buyer.gifts.unshift(iid); await saveAcct(env, uid, buyer); }
        else { await saveAcct(env, uid, buyer); const r = await acct(env, to); r.gifts.unshift(iid); await saveAcct(env, to, r); }
        return json({ ok: true, price, fee, balance: buyer.balance, gift: giftView(base, cat, g, to === uid ? uid : null) });
      }
      if (g.owner !== uid) return json({ error: "not_yours" }, 403);
      const a = await acct(env, uid);
      if (action === "sell") {
        if (g.kind !== "regular") return json({ error: "not_regular" }, 409);
        if (now() - g.at > SELL_DAYS * 86400_000) return json({ error: "too_late" }, 409);
        const back = Math.floor(g.paid * SELL_BACK);
        move(a, back, "gift_sell", iid);
        a.gifts = a.gifts.filter((x) => x !== iid);
        if (a.pinned) a.pinned = a.pinned.filter((x) => x !== iid);
        await saveAcct(env, uid, a);
        await env.ACCOUNTS.delete(`econ/g/${iid}`);
        return json({ ok: true, got: back, balance: a.balance });
      }
      if (g.kind !== "collectible") return json({ error: "not_collectible" }, 409);
      if (action === "upgrade") {
        if (g.upgraded) return json({ error: "already" }, 409);
        const up = def && def.upgrade;
        if (!up || !(up.enabled || (up.openAt && up.openAt <= now()))) return json({ error: "upgrade_closed" }, 409);
        const price = up.price || 0;
        if (a.balance < price) return json({ error: "no_tokens", balance: a.balance, price }, 402);
        def.upgradedCount = (def.upgradedCount || 0) + 1;
        const bg = roll(cat.bgs, (x) => x[3]);
        const pat = roll(cat.patterns, (x) => x[2]);
        g.upgraded = { n: def.upgradedCount, at: now(),
          bg: { name: bg[0], top: bg[1], bottom: bg[2], chance: bg[3] }, pattern: { name: pat[0], symbol: pat[1], chance: pat[2] } };
        move(a, -price, "gift_upgrade", iid);
        await saveCatalog(env, cat);
        await put(env, `econ/g/${iid}`, g);
        await saveAcct(env, uid, a);
        // the full lists with chances: the mod spins through them like a slot machine before it stops on the result
        return json({ ok: true, balance: a.balance, gift: giftView(base, cat, g, uid), n: g.upgraded.n, bg: g.upgraded.bg, pattern: g.upgraded.pattern,
          bgs: cat.bgs.map(([name, top, bottom, chance]) => ({ name, top, bottom, chance })),
          patterns: cat.patterns.map(([name, symbol, chance]) => ({ name, symbol, chance })) });
      }
      if (!g.upgraded) return json({ error: "not_upgraded" }, 409);
      if (action === "list") {
        const price = Number(b.price);
        if (!Number.isInteger(price) || price < 1 || price > 10_000_000) return json({ error: "bad_price" }, 400);
        g.listed = price;
        mk[iid] = { gift: g.gift, price, seller: uid, at: now() };
        await put(env, "econ/market", mk);
        await put(env, `econ/g/${iid}`, g);
        return json({ ok: true, price, youGet: price - Math.floor(price * MARKET_FEE) });
      }
      if (action === "unlist") {
        g.listed = null;
        delete mk[iid];
        await put(env, "econ/market", mk);
        await put(env, `econ/g/${iid}`, g);
        return json({ ok: true });
      }
      // transfer
      const to = String(b.to || "");
      if (!UID_RE.test(to) || to === uid) return json({ error: "bad_request" }, 400);
      if (g.listed) return json({ error: "listed" }, 409);
      if (a.balance < TRANSFER_FEE) return json({ error: "no_tokens", balance: a.balance, price: TRANSFER_FEE }, 402);
      move(a, -TRANSFER_FEE, "gift_transfer", iid);
      a.gifts = a.gifts.filter((x) => x !== iid);
      if (a.pinned) a.pinned = a.pinned.filter((x) => x !== iid);
      await saveAcct(env, uid, a);
      await setWear(env, uid, null, iid);
      Object.assign(g, { owner: to, from: uid, fromName: buyerName, anon: !!b.anon, signature: cleanSign(b.signature) || null, at: now() });
      await put(env, `econ/g/${iid}`, g);
      const r = await acct(env, to);
      r.gifts.unshift(iid);
      await saveAcct(env, to, r);
      return json({ ok: true, fee: TRANSFER_FEE, balance: a.balance });
    });
  }

  // ---- admin (the owner's token) ----
  if (p.startsWith("/admin/")) {
    if (!h.ownerOK(request, env)) return json({ error: "bad token" }, 401);
    if (p === "/admin/gifts.json" && m === "GET") {
      const cat = await catalog(env);
      const mk = await get(env, "econ/market", {});
      return json({ regular: cat.regular, collectible: cat.collectible, exchange: cat.exchange, market: Object.keys(mk).length });
    }
    if (p === "/admin/gifts" && m === "POST") {
      const b = await body();
      const id = String(b.id || "").toLowerCase();
      if (!GID_RE.test(id)) return json({ error: "bad_id" }, 400);
      return q(async () => {
        const cat = await catalog(env);
        if (b.kind === "regular") {   // a regular gift: {kind:"regular", id, name?, price?, hidden?}
          const cur = cat._raw.regular?.[id] || DEFAULTS.regular[id] || {};
          const next = { ...cur, ...(b.name ? { name: String(b.name).slice(0, 40) } : {}), ...(b.price != null ? { price: Number(b.price) } : {}), ...("hidden" in b ? { hidden: !!b.hidden } : {}) };
          if (!next.name || !Number.isInteger(next.price) || next.price < 1) return json({ error: "bad_gift" }, 400);
          if (cat.collectible[id]) return json({ error: "id_taken" }, 409);
          (cat._raw.regular ||= {})[id] = next;
          await saveCatalog(env, cat);
          return json({ ok: true, gift: next });
        }
        if (cat.regular[id] && !cat.collectible[id]) return json({ error: "id_taken" }, 409);
        const cur = cat.collectible[id] || { sold: 0, upgradedCount: 0, models: [] };
        const next = { ...cur };
        if (b.name != null) next.name = String(b.name).slice(0, 40);
        if (b.price != null) next.price = Number(b.price);
        if (b.supply != null) next.supply = Number(b.supply);
        if ("hidden" in b) next.hidden = !!b.hidden;
        if (b.upgrade) {
          const u = b.upgrade;
          next.upgrade = { enabled: !!u.enabled, price: Number(u.price ?? next.upgrade?.price ?? 0),
            openAt: u.openAt ? Number(u.openAt) : null };
        }
        if (!next.name || !Number.isInteger(next.price) || next.price < 1 || !Number.isInteger(next.supply) || next.supply < (next.sold || 0) || next.supply > 10_000_000
            || (next.upgrade && (!Number.isInteger(next.upgrade.price) || next.upgrade.price < 0))) return json({ error: "bad_gift" }, 400);
        cat.collectible[id] = next;
        await saveCatalog(env, cat);
        return json({ ok: true, gift: next });
      });
    }
    const gm = p.match(/^\/admin\/gifts\/([a-z0-9_-]{1,32})\/(model|img)$/);
    if (gm && m === "POST") {
      const id = gm[1];
      const buf = Buffer.from(await request.arrayBuffer());
      if (buf.length > 1024 * 1024) return json({ error: "too_large" }, 413);
      if (!(buf.length > 8 && buf[0] === 0x89 && buf.toString("latin1", 1, 4) === "PNG")) return json({ error: "not_png" }, 400);
      const mid = (url.searchParams.get("mid") || "").toLowerCase();
      if (gm[2] === "model" && !GID_RE.test(mid)) return json({ error: "bad_mid" }, 400);
      const name = gm[2] === "model" ? `${id}-${mid}` : id;
      await env.ACCOUNTS.put(`gimg/${name}.png`, buf);
      return q(async () => {
        const cat = await catalog(env);
        if (gm[2] === "img") {
          if (cat.collectible[id]) cat.collectible[id].img = name;
          else { const cur = cat._raw.regular?.[id] || DEFAULTS.regular[id]; if (!cur) return json({ error: "no_gift" }, 404); (cat._raw.regular ||= {})[id] = { ...cur, img: name }; }
          await saveCatalog(env, cat);
          return json({ ok: true, img: imgURL(base, name) });
        }
        const g = cat.collectible[id];
        if (!g) return json({ error: "no_gift" }, 404);
        const chance = Number(url.searchParams.get("chance") ?? 1);
        if (!(chance > 0 && chance <= 100)) return json({ error: "bad_chance" }, 400);
        const model = { id: mid, name: String(url.searchParams.get("name") || mid).slice(0, 40), img: name, chance };
        g.models = [...(g.models || []).filter((x) => x.id !== mid), model];
        await saveCatalog(env, cat);
        return json({ ok: true, model: { ...model, img: imgURL(base, name) } });
      });
    }
    if (p === "/admin/tokens" && m === "POST") {
      const b = await body();
      const uid = String(b.uid || ""), delta = Number(b.delta);
      if (!UID_RE.test(uid) || !Number.isInteger(delta) || !delta || Math.abs(delta) > 10_000_000) return json({ error: "bad_request" }, 400);
      return json({ ok: true, ...(await credit(env, uid, delta, "admin", String(b.reason || "").slice(0, 60) || undefined)) });
    }
    if (p === "/admin/exchange" && m === "POST") {
      const b = await body();
      if (!b.prices || typeof b.prices !== "object") return json({ error: "bad_request" }, 400);
      return q(async () => {
        const cat = await catalog(env);
        const ex = { ...(cat._raw.exchange || {}) };
        for (const [k, v] of Object.entries(b.prices)) {
          if (!/^(badge|frame):[a-z0-9_-]{1,40}$/.test(k) || NOT_EXCHANGEABLE.has(k.replace(/^badge:/, ""))) return json({ error: "bad_item", item: k }, 400);
          if (v === null) ex[k] = 0;
          else if (Number.isInteger(v) && v >= 0 && v <= 1_000_000) ex[k] = v;
          else return json({ error: "bad_price", item: k }, 400);
        }
        cat._raw.exchange = ex;
        await put(env, "econ/catalog", cat._raw);
        return json({ ok: true, exchange: { ...DEFAULTS.exchange, ...ex } });
      });
    }
    return json({ error: "not_found" }, 404);
  }
  return json({ error: "not_found" }, 404);
}

function tapState(a) {
  const n = a.taps && a.taps.day === mskDay() ? a.taps.n : 0;
  return { today: n, limit: TAPS_DAY, toNext: n >= TAPS_DAY ? 0 : TAPS_PER_TOKEN - (n % TAPS_PER_TOKEN) };
}
function progressOf(st, qd) {
  return qd.metric === "minutes" ? Math.floor((st.seconds || 0) / 60) : st[qd.metric] || 0;
}
function exchangeable(held, cat) {
  const out = [];
  const price = (k) => cat.exchange[k];
  for (const bid of Array.isArray(held.badges) ? held.badges : []) {
    if (NOT_EXCHANGEABLE.has(bid)) continue;
    const k = /^c\d+$/.test(bid) ? "badge:custom" : "badge:" + bid;
    if (price(k) > 0) out.push({ item: "badge:" + bid, price: price(k) });
  }
  const frames = Array.isArray(held.frames) ? held.frames : [];
  const seen = new Set();
  for (const f of frames) {
    const id = f.startsWith("catears") ? "catears" : f;
    if (seen.has(id) || NOT_EXCHANGEABLE.has("frame:" + id)) continue;
    seen.add(id);
    if (price("frame:" + id) > 0) out.push({ item: "frame:" + id, price: price("frame:" + id) });
  }
  return out;
}
