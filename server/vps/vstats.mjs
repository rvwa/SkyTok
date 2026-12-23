// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 18.12 (owner, Saved 330792, parts 8–9/9): a shared history of a TikTok post's public counters. SkyTok clients send the
// totals they see; the history is per post id (aid), in 30-minute slots. Contract: side-session-notes/…/2026-12-18-vstats-contract.md.
//
//   POST /vstats      {"points":[{aid, t, play, digg, comment, share, collect}]}  → {"ok":true,"kept":N}
//   GET  /vstats/<aid>                                                           → {"points":[[t,play,digg,comment,share,collect],…]}
//
// Nothing about who sent a point is taken or kept (no viewer uid, device, token, author); the per-address limit lives in
// memory only. Files: <dir>/<aid[-3:]>/<aid>.json, a list of [slot, play, digg, comment, share, collect], oldest first.
import crypto from "node:crypto";
import fs from "node:fs";
import fsp from "node:fs/promises";
import path from "node:path";

const SLOT = 1800;
const KEEP_DAYS = 90;
const SHOW = 600;
const MAX_POINTS = 50;
const PER_HOUR = 1500;
const AID = /^\d{6,25}$/;
const FIELDS = ["play", "digg", "comment", "share", "collect"];

export function createVstats({ dir, now = () => Math.floor(Date.now() / 1000) }) {
  fs.mkdirSync(dir, { recursive: true, mode: 0o755 });
  const fileOf = (aid) => path.join(dir, aid.slice(-3), aid + ".json");
  const read = async (aid) => {
    try { const v = JSON.parse(await fsp.readFile(fileOf(aid), "utf8")); return Array.isArray(v) ? v : []; } catch { return []; }
  };
  async function write(aid, rows) {
    const f = fileOf(aid);
    await fsp.mkdir(path.dirname(f), { recursive: true, mode: 0o755 });
    const tmp = `${f}.tmp-${crypto.randomUUID()}`;
    await fsp.writeFile(tmp, JSON.stringify(rows), { mode: 0o644, flag: "wx" });
    await fsp.rename(tmp, f);
  }
  // One write at a time (two batches for the same post must not lose each other's slot).
  let chain = Promise.resolve();
  const serial = (fn) => { const r = chain.then(fn, fn); chain = r.catch(() => {}); return r; };

  // Points from one address in the current hour (memory only).
  const hourly = new Map();
  function allowance(ip, n) {
    const h = Math.floor(now() / 3600);
    let e = hourly.get(ip);
    if (!e || e.h !== h) { e = { h, n: 0 }; hourly.set(ip, e); }
    if (hourly.size > 50000) for (const [k, v] of hourly) if (v.h !== h) hourly.delete(k);
    const ok = Math.max(0, Math.min(n, PER_HOUR - e.n));
    e.n += ok;
    return ok;
  }

  const int = (v) => (Number.isSafeInteger(v) && v >= 0 && v < 1e13 ? v : null);
  function clean(p, t0) {
    if (!p || typeof p !== "object" || typeof p.aid !== "string" || !AID.test(p.aid)) return null;
    const vals = FIELDS.map((k) => int(p[k]));
    if (vals.some((v) => v === null)) return null;
    let t = int(p.t);
    if (t === null || t < t0 - 3600 || t > t0 + 300) t = t0;
    return { aid: p.aid, slot: t - (t % SLOT), vals };
  }

  // body: the parsed JSON; ip: for the hourly limit only. Returns {status, body}.
  const take = (body, ip) => serial(async () => {
    const list = body && Array.isArray(body.points) ? body.points : null;
    if (!list || list.length > MAX_POINTS) return { status: 400, body: { ok: false, error: "bad_points" } };
    if (!list.length) return { status: 200, body: { ok: true, kept: 0 } };
    const allowed = allowance(ip || "?", list.length);
    if (!allowed) return { status: 429, body: { ok: false, error: "too_many_points" } };
    const t0 = now();
    const byAid = new Map();
    for (const p of list.slice(0, allowed)) {
      const c = clean(p, t0);
      if (c) (byAid.get(c.aid) || byAid.set(c.aid, []).get(c.aid)).push(c);
    }
    let kept = 0;
    const cutoff = t0 - KEEP_DAYS * 86400;
    for (const [aid, pts] of byAid) {
      let rows = await read(aid);
      let changed = false;
      for (const { slot, vals } of pts.sort((a, b) => a.slot - b.slot)) {
        const last = rows[rows.length - 1];
        if (last && slot <= last[0]) continue;                                    // that slot or an older one is stored
        if (last && vals[0] < last[1] * 0.95) continue;                           // play fell: a wrong or other post
        if (last && last[1] > 1000 && vals[0] > last[1] * 100) continue;          // a jump no real post makes
        rows.push([slot, ...vals]);
        kept++; changed = true;
      }
      if (!changed) continue;
      if (rows.length && rows[0][0] < cutoff) rows = rows.filter((r) => r[0] >= cutoff);
      await write(aid, rows);
    }
    return { status: 200, body: { ok: true, kept } };
  });

  async function get(aid) {
    if (!AID.test(aid)) return { status: 400, body: { error: "bad_aid" } };
    const rows = await read(aid);
    return { status: 200, body: { points: rows.slice(-SHOW) } };
  }

  // Posts nobody has sent for KEEP_DAYS go away (once a day).
  async function prune() {
    const cutoff = now() - KEEP_DAYS * 86400;
    let removed = 0;
    for (const sub of await fsp.readdir(dir).catch(() => [])) {
      const d = path.join(dir, sub);
      for (const name of await fsp.readdir(d).catch(() => [])) {
        const f = path.join(d, name);
        if (name.includes(".tmp-")) { const st = await fsp.stat(f).catch(() => null); if (st && Date.now() - st.mtimeMs > 3600e3) await fsp.rm(f, { force: true }); continue; }
        const st = await fsp.stat(f).catch(() => null);
        if (st && st.mtimeMs / 1000 < cutoff) { await fsp.rm(f, { force: true }); removed++; }
      }
    }
    return removed;
  }

  return { take, get, prune };
}
