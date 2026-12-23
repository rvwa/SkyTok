// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyID «Значки и награды» and the transfer between two TikToks of one SkyID (20.12, owner: «перенос значков на
// другой аккаунт»). The collection lives in the badge server's documents (badges-worker): "badges" (what each TikTok
// holds and who gave it), "me" (what it wears, its own badges' looks), "grantlog" (where each grant came from).
// A transfer moves cosmetics only: the SkyID badge stays on both, the owner's badge and donation rights never move.
// It runs in the badge server's write queue, checks everything again there and writes all or nothing.

import crypto from "node:crypto";
import { BADGE_NAMES, FONT_NAMES, FRAME_SET } from "../badges-worker/promo.js";

const OWNER_ONLY = new Set(["owner"]);
const TITLES = { ...BADGE_NAMES, owner: "Owner", skyid: "SkyID" };
const CUSTOM = /^c\d{6,20}$/;
const KIND = ["badge", "frame", "font"];
const arr = (x) => (Array.isArray(x) ? x : []);
const obj = (x) => (x && typeof x === "object" && !Array.isArray(x) ? x : {});

function sourceOf(e, log, key) {
  const l = obj(log)[key];
  const g = obj(obj(e).grants)[key];
  const src = String(l?.src || "");
  const at = Number(l?.at || g?.at) || null;
  const atIso = at ? new Date(at < 1e12 ? at * 1000 : at).toISOString() : null;
  if (src.startsWith("promo:")) return { type: "promo", label: "Промокод", at: atIso };
  if (src.startsWith("donate:")) return { type: "donate", label: "Донат", at: atIso };
  if (src.startsWith("bot:")) return { type: "admin", label: `Выдал ${src.slice(4)}`, at: atIso };
  if (src === "panel") return { type: "admin", label: "Админ-панель", at: atIso };
  if (g?.by === "skyid") return { type: "skyid", label: "SkyID", at: atIso };
  if (g?.byName) return { type: "admin", label: `Выдал @${String(g.byName).replace(/^@/, "")}`, at: atIso };
  return { type: "unknown", label: "Выдан раньше", at: atIso };
}

const may = {
  supporterLike: (e) => arr(e.badges).some((b) => b === "supporter" || b === "developer" || b === "owner"),
};

/** What one TikTok holds. gave: the badges SkyID rights put on it (they are on every linked TikTok). */
export function collect(docs, uid, { gave = [], art = new Set() } = {}) {
  const e = obj(docs.badges[uid]), me = obj(docs.me[uid]), log = obj(docs.log[uid]);
  const order = arr(me.order);
  const strict = order.includes("_v");
  const items = [];
  for (const bid of [...new Set(arr(e.badges))].filter((b) => typeof b === "string")) {
    const custom = CUSTOM.test(bid);
    const def = custom ? { ...obj(obj(e.custom)[bid]), ...obj(obj(me.custom)[bid]) } : {};
    const source = sourceOf(e, log, bid);
    let lock = null;
    if (bid === "skyid") lock = "Остаётся на обоих аккаунтах";
    else if (OWNER_ONLY.has(bid)) lock = "Значок создателя закреплён за этим аккаунтом";
    else if (gave.includes(bid)) lock = "Право SkyID: уже есть на всех привязанных TikTok";
    else if (source.type === "donate") lock = "Донатное право не переносится";
    items.push({
      key: "badge:" + bid, kind: "badge", id: bid, custom,
      title: custom ? String(def.title || "Свой значок").slice(0, 60) : TITLES[bid] || bid,
      desc: custom && def.desc ? String(def.desc).slice(0, 200) : null,
      img: custom ? (typeof def.img === "string" && /^\/img\/[A-Za-z0-9._-]+$/.test(def.img) ? "https://skytok.site" + def.img : null)
        : art.has(bid) ? `/id/static/badge/${bid}.png` : null,
      grad: custom && Array.isArray(def.grad) ? def.grad.filter((c) => /^#[0-9A-Fa-f]{6}$/.test(String(c))).slice(0, 3) : null,
      worn: !strict || order.includes(bid), source, lock,
    });
  }
  // frames: the two cat-ear looks are one frame
  const frames = arr(e.frames).filter((f) => typeof f === "string");
  const seen = new Set();
  for (const f of frames) {
    const ids = (FRAME_SET[f] || [f]).filter((x) => frames.includes(x));
    const id = ids[0];
    if (seen.has(id)) continue;
    seen.add(id);
    items.push({ key: "frame:" + id, kind: "frame", id, ids, title: TITLES["frame:" + id] || id, worn: ids.includes(me.fr),
      source: sourceOf(e, log, "frame:" + id), lock: null });
  }
  if (arr(e.badges).includes("supporter"))
    items.push({ key: "frame:rays", kind: "frame", id: "rays", ids: [], title: "Ангельское свечение", worn: me.fr === "rays",
      source: { type: "with", label: "Вместе с Supporter", at: null }, lock: "Идёт вместе со значком Supporter", follows: "badge:supporter" });
  for (const f of [...new Set(arr(e.fonts))].filter((x) => FONT_NAMES[x]))
    items.push({ key: "font:" + f, kind: "font", id: f, title: FONT_NAMES[f], worn: me.font === f,
      source: sourceOf(e, log, "font:" + f), lock: null });
  if (may.supporterLike(e))
    items.push({ key: "font:*", kind: "font", id: "*", title: "Все шрифты ника", worn: !!me.font && !arr(e.fonts).includes(me.font),
      source: { type: "with", label: "Вместе с Supporter", at: null }, lock: "Идут вместе со значком Supporter", follows: "badge:supporter" });
  return items;
}

const has = (docs, uid, it) => {
  const e = obj(docs.badges[uid]);
  if (it.kind === "badge") return arr(e.badges).includes(it.id);
  if (it.kind === "frame") return arr(e.frames).some((f) => it.ids.includes(f));
  return arr(e.fonts).includes(it.id);
};

export function revOf(docs, from, to) {
  const part = (u) => [docs.badges[u] || null, docs.me[u] || null, docs.log[u] || null];
  return crypto.createHash("sha256").update(JSON.stringify([from, to, ...part(from), ...part(to)])).digest("hex").slice(0, 20);
}

/** The exact list a transfer would move, and why some keys cannot go. */
export function plan(docs, from, to, keys, opts = {}) {
  const items = collect(docs, from, { ...opts, gave: opts.gaveFrom || [] });
  const byKey = new Map(items.map((x) => [x.key, x]));
  const out = [], problems = [];
  for (const k of [...new Set(arr(keys).map(String))]) {
    const it = byKey.get(k);
    if (!it) { problems.push({ key: k, why: "Этого уже нет на аккаунте-источнике" }); continue; }
    if (it.lock) { problems.push({ key: k, why: it.lock }); continue; }
    if (has(docs, to, it)) { problems.push({ key: k, why: "У получателя это уже есть" }); continue; }
    out.push(it);
  }
  const counts = Object.fromEntries(KIND.map((k) => [k, out.filter((x) => x.kind === k).length]));
  return { items: out, counts, problems, rev: revOf(docs, from, to) };
}

/** Moves the planned items from → to inside docs (badges, me, log), then fixes what the source can no longer wear. */
export function apply(docs, from, to, items) {
  const src = (docs.badges[from] = obj(docs.badges[from]));
  const dst = (docs.badges[to] = obj(docs.badges[to]));
  const sme = (docs.me[from] = obj(docs.me[from]));
  const dme = (docs.me[to] = obj(docs.me[to]));
  const slog = obj(docs.log[from]), dlog = obj(docs.log[to]);
  const moveKey = (k) => {
    if (src.grants && k in src.grants) { dst.grants = obj(dst.grants); dst.grants[k] = src.grants[k]; delete src.grants[k]; }
    if (k in slog) { dlog[k] = slog[k]; delete slog[k]; }
  };
  for (const it of items) {
    if (it.kind === "badge") {
      src.badges = arr(src.badges).filter((b) => b !== it.id);
      dst.badges = [...arr(dst.badges).filter((b) => b !== it.id), it.id];
      moveKey(it.id);
      if (src.custom && it.id in src.custom) { dst.custom = obj(dst.custom); dst.custom[it.id] = src.custom[it.id]; delete src.custom[it.id]; }
      if (sme.custom && it.id in sme.custom) { dme.custom = obj(dme.custom); dme.custom[it.id] = sme.custom[it.id]; delete sme.custom[it.id]; }
      if (Array.isArray(sme.order)) sme.order = sme.order.filter((b) => b !== it.id);
      if (sme.gp === it.id) delete sme.gp;
      // the receiver shows only the badges it picked: the new one joins them
      if (Array.isArray(dme.order) && dme.order.includes("_v") && !dme.order.includes(it.id)) dme.order.splice(dme.order.indexOf("_v"), 0, it.id);
    } else if (it.kind === "frame") {
      src.frames = arr(src.frames).filter((f) => !it.ids.includes(f));
      dst.frames = [...new Set([...arr(dst.frames), ...it.ids])];
      for (const f of it.ids) moveKey("frame:" + f);
    } else {
      src.fonts = arr(src.fonts).filter((f) => f !== it.id);
      dst.fonts = [...new Set([...arr(dst.fonts), it.id])];
      moveKey("font:" + it.id);
    }
  }
  // what the source wore and no longer holds comes off (the badge server would refuse it on the next write anyway)
  if (sme.fr === "rays" ? !arr(src.badges).includes("supporter") : sme.fr && !arr(src.frames).some((f) => f === sme.fr || (FRAME_SET[f] || []).includes(sme.fr))) delete sme.fr;
  if (sme.font && !may.supporterLike(src) && !arr(src.fonts).includes(sme.font) && String(docs.badges._owner || "") !== from) delete sme.font;
  if (Object.keys(slog).length) docs.log[from] = slog; else delete docs.log[from];
  docs.log[to] = dlog;
  return Object.fromEntries(KIND.map((k) => [k, items.filter((x) => x.kind === k).length]));
}

const norm = (s) => String(s ?? "").trim().replace(/^@/, "").toLowerCase();

/**
 * @param o.queue    the badge server's write queue (worker.js serialized)
 * @param o.kv       its store (get/put by key)
 * @param o.writeBadges (env, doc) → writes "badges" with a backup (promo.js writeBadges)
 * @param o.tiktoks  (sky) → [{uid, handle, nick, avatar, gave}]
 * @param o.art      ids that have a picture at /id/static/badge/<id>.png
 */
/** 22.12: the badges the owner gave by hand (admin panel, bot) on the other TikToks of a SkyID that a newly linked
 * TikTok lacks, with their grant records. Not codes or donations (they belong to the TikTok that used them), not the
 * SkyID badge (given on link), not Owner, not one's own drawn badges. */
export function ownerGiven(docs, uids, to) {
  const have = new Set(arr(obj(obj(docs.badges)[to]).badges));
  const out = new Map();
  for (const uid of uids) {
    if (uid === to) continue;
    const e = obj(obj(docs.badges)[uid]);
    for (const b of arr(e.badges)) {
      if (have.has(b) || out.has(b) || b === "skyid" || OWNER_ONLY.has(b) || CUSTOM.test(b)) continue;
      if (sourceOf(e, obj(docs.log)[uid], b).type === "admin") out.set(b, obj(obj(e.grants)[b]));
    }
  }
  return out;
}

export function createCollection({ queue, kv, writeBadges, tiktoks, art = new Set() }) {
  const readJSON = async (k) => { try { return JSON.parse((await kv.get(k)) || "{}"); } catch { return {}; } };
  const docsNow = async () => ({ badges: await readJSON("badges"), me: await readJSON("me"), log: await readJSON("grantlog") });
  const pub = (t) => ({ uid: t.uid, handle: t.handle || null, nick: t.nick || null, avatar: t.avatar || null });

  async function view(sky) {
    const list = await tiktoks(sky);
    const docs = await docsNow();
    return { tiktoks: list.map((t) => ({ ...pub(t), items: collect(docs, t.uid, { gave: arr(t.gave), art }) })) };
  }

  async function pair(sky, body) {
    const list = await tiktoks(sky);
    const from = list.find((t) => t.uid === String(body?.from ?? ""));
    const to = list.find((t) => t.uid === String(body?.to ?? ""));
    if (!from || !to) return { error: { status: 404, body: { error: "not_yours", message: "Оба TikTok должны быть привязаны к этому SkyID." } } };
    if (from.uid === to.uid) return { error: { status: 400, body: { error: "same", message: "Выберите два разных TikTok." } } };
    return { from, to };
  }
  const shape = (pl, from, to) => ({ from: pub(from), to: pub(to), items: pl.items.map(({ key, kind, title, img, grad }) => ({ key, kind, title, img, grad })),
    counts: pl.counts, problems: pl.problems, rev: pl.rev });

  async function preview(sky, body) {
    const p = await pair(sky, body);
    if (p.error) return p.error;
    const pl = plan(await docsNow(), p.from.uid, p.to.uid, body.items, { gaveFrom: arr(p.from.gave), art });
    return { status: 200, body: shape(pl, p.from, p.to) };
  }

  const transfer = (sky, body) => queue(async () => {
    const p = await pair(sky, body);
    if (p.error) return p.error;
    const want = norm(body.confirm);
    if (!want || (want !== norm(p.to.handle) && want !== p.to.uid))
      return { status: 400, body: { error: "confirm", message: p.to.handle ? `Введите @${p.to.handle}, чтобы подтвердить.` : `Введите UID ${p.to.uid}, чтобы подтвердить.` } };
    const docs = await docsNow();
    const pl = plan(docs, p.from.uid, p.to.uid, body.items, { gaveFrom: arr(p.from.gave), art });
    if (!pl.items.length || pl.problems.length || String(body.rev || "") !== pl.rev)
      return { status: 409, body: { error: "changed", message: "Пока вы выбирали, на аккаунтах что-то изменилось. Проверьте список ещё раз.", preview: shape(pl, p.from, p.to) } };
    const counts = apply(docs, p.from.uid, p.to.uid, pl.items);
    await writeBadges({ BADGES: kv }, docs.badges);
    await kv.put("grantlog", JSON.stringify(docs.log));
    await kv.put("me", JSON.stringify(docs.me));
    return { status: 200, body: { ok: true, counts, from: pub(p.from), to: pub(p.to) } };
  });

  return { view, preview, transfer };
}
