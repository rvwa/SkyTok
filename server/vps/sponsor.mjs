// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Sponsor parts of videos: the part where a video's author reads somebody's advert. 22.12 (owner, Saved 335709: «удали
// наш и перенеси эталонный целиком»): the rules of the reference, kept on our accounts store.
// - only a verified account (x-skytok-verify) may send a mark, and only the owner's marks are taken: anyone else gets
//   403 owner_only (the mod shows no «Отметить рекламу» to others);
// - the owner's mark is taken at once, and the owner's «not an advert» (wrong) takes a part away at once;
// - the crowd rule stays in settle() as in the reference (QUORUM accounts from QUORUM networks about the same stretch, a
//   part shorter than half the video, QUORUM «not an advert» or the owner keep it out); it only works on marks that were
//   kept before 22.12 or if the owner-only rule is lifted;
// - a mark may carry the sound's prints of the part (≤ 12000 int32, worked out by the mod from the audio). A part that is
//   taken keeps them: these adverts are mostly one recording put into many videos, and a phone that knows the prints
//   recognises it in a video nobody marked. GET /sb/prints hands out the prints of taken parts, newest first.
// Store (accounts store): sb/v/<aid> {reports:[{uid,start,stop,length,wrong,at,net?,print?}], segments:[{id,start,stop,by,at,print?}]},
// sb/u/<uid> [mark times, ms], sb/next the last segment id, sb/pi [{id,length,at}] the index of taken parts with prints
// (at in seconds), sb/p/<id> the prints of one part.
//   GET  /sb?ids=a,b,c            → {segments: {aid: [[startMs, stopMs, id], …]}}   (≤ 100 ids)
//   GET  /sb/prints?since=<until> → {prints: [{id, length, hashes: […]}], until}     (≤ 500, newer than since)
//   POST /sb/report {uid, aid, start, stop, length, wrong?, print?}  (verified, body ≤ 196608 B) → {taken, segments}

const QUORUM = 3, NEAR_MS = 2500, LONGEST = 0.5, SHORTEST_MS = 1000, LONGEST_VIDEO_MS = 3 * 3600 * 1000;
const PER_HOUR = 40, MOST_IDS = 100, MOST_REPORTS = 500, MOST_PRINTS = 12000, BODY_MAX = 196608;
const PRINTS_LISTED = 500, PRINTS_KEPT = 20000;

let chain = Promise.resolve();
const q = (fn) => { const run = chain.then(fn, fn); chain = run.catch(() => {}); return run; };
const aidOK = (aid) => typeof aid === "string" && /^\d{5,24}$/.test(aid);
const near = (a, b) => Math.abs(a[0] - b[0]) <= NEAR_MS && Math.abs(a[1] - b[1]) <= NEAR_MS;
const median = (xs) => { const s = [...xs].sort((a, b) => a - b); const m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
// how many different people: different accounts and, among them, different networks (an old mark without one counts as its own)
const people = (rs) => Math.min(new Set(rs.map((x) => x.uid)).size, new Set(rs.map((x) => x.net || "u:" + x.uid)).size);
const shown = (v) => (v.segments || []).slice().sort((a, b) => a.start - b.start).map((s) => [s.start, s.stop, s.id]);
const INT32 = (h) => Number.isInteger(h) && h >= -2147483648 && h <= 2147483647;
/** The prints a mark brought, or null: a list of 1…12000 int32. */
export const printOf = (x) => (Array.isArray(x) && x.length > 0 && x.length <= MOST_PRINTS && x.every(INT32) ? x : null);

async function getJSON(env, key, fallback) { try { return (await env.ACCOUNTS.get(key, "json")) ?? fallback; } catch { return fallback; } }
const putJSON = (env, key, v) => env.ACCOUNTS.put(key, JSON.stringify(v));

async function nextId(env) {
  const n = (Number(await env.ACCOUNTS.get("sb/next")) || 0) + 1;
  await env.ACCOUNTS.put("sb/next", String(n));
  return n;
}

// The index of the parts with prints follows the video's segments: a part that goes takes its prints with it.
async function syncPrints(env, before, after) {
  const was = new Map((before || []).filter((s) => s.print).map((s) => [s.id, s]));
  const now = new Map((after || []).filter((s) => s.print).map((s) => [s.id, s]));
  const gone = [...was.keys()].filter((id) => !now.has(id));
  const added = [...now.values()].filter((s) => !was.has(s.id));
  if (!gone.length && !added.length) return;
  let idx = (await getJSON(env, "sb/pi", [])).filter((x) => !gone.includes(x.id));
  for (const id of gone) { try { await env.ACCOUNTS.delete(`sb/p/${id}`); } catch {} }
  for (const s of added) {
    await putJSON(env, `sb/p/${s.id}`, s.print);
    idx.push({ id: s.id, length: s.stop - s.start, at: Math.floor(s.at / 1000) });
  }
  if (idx.length > PRINTS_KEPT) {
    idx.sort((a, b) => a.at - b.at);
    for (const x of idx.splice(0, idx.length - PRINTS_KEPT)) { try { await env.ACCOUNTS.delete(`sb/p/${x.id}`); } catch {} }
  }
  await putJSON(env, "sb/pi", idx);
  printsCache.clear();
}

// The parts the marks on a video agree on, taken again from all its marks.
async function settle(env, v, privileged) {
  const marks = v.reports.filter((r) => !r.wrong && r.stop - r.start < LONGEST * r.length);
  const wrongs = v.reports.filter((r) => r.wrong);
  const groups = [];
  for (const r of marks) {
    const g = groups.find((gr) => near([r.start, r.stop], [median(gr.map((x) => x.start)), median(gr.map((x) => x.stop))]));
    if (g) g.push(r); else groups.push([r]);
  }
  const keep = (v.segments || []).filter((s) => s.by !== "crowd");
  for (const g of groups) {
    if (people(g) < QUORUM) continue;
    const start = Math.round(median(g.map((x) => x.start))), stop = Math.round(median(g.map((x) => x.stop)));
    const no = wrongs.filter((w) => near([w.start, w.stop], [start, stop]));
    if (people(no) >= QUORUM || no.some((w) => privileged(w.uid))) continue;
    const old = (v.segments || []).find((s) => s.by === "crowd" && s.start === start && s.stop === stop);
    const print = (old && old.print) || (g.find((x) => x.print) || {}).print;
    keep.push({ id: old ? old.id : await nextId(env), start, stop, by: "crowd", at: old ? old.at : Date.now(), ...(print ? { print } : {}) });
  }
  v.segments = keep;
}

// GET /sb/prints answers from memory for a minute per «since», as the reference does
const printsCache = new Map();
async function printsSince(env, since) {
  const hit = printsCache.get(since);
  if (hit && Date.now() - hit.t < 60_000) return hit.body;
  const idx = (await getJSON(env, "sb/pi", [])).filter((x) => x.at > since).sort((a, b) => b.at - a.at).slice(0, PRINTS_LISTED);
  const prints = [];
  let until = since;
  for (const x of idx) {
    const hashes = await getJSON(env, `sb/p/${x.id}`, null);
    if (!printOf(hashes)) continue;
    prints.push({ id: x.id, length: x.length, hashes });
    until = Math.max(until, x.at);
  }
  const body = JSON.stringify({ prints, until });
  if (printsCache.size > 64) printsCache.clear();
  printsCache.set(since, { t: Date.now(), body });
  return body;
}

export const isSponsorPath = (p) => p === "/sb" || p === "/sb/report" || p === "/sb/prints";

// h: {modProof(request, env, uid, body), json, isOwner(uid), net}
export async function handleSponsor(request, env, p, h) {
  const m = request.method;
  if (p === "/sb" && m === "GET") {
    const ids = String(new URL(request.url).searchParams.get("ids") || "").split(",").filter(aidOK).slice(0, MOST_IDS);
    const out = {};
    for (const aid of ids) {
      const v = await getJSON(env, `sb/v/${aid}`, null);
      if (v && v.segments && v.segments.length) out[aid] = shown(v);
    }
    return new Response(JSON.stringify({ segments: out }), { headers: { "content-type": "application/json; charset=utf-8", "cache-control": "public, max-age=30" } });
  }
  if (p === "/sb/prints" && m === "GET") {
    const since = Math.max(0, Math.trunc(Number(new URL(request.url).searchParams.get("since"))) || 0);
    return new Response(await printsSince(env, since), { headers: { "content-type": "application/json; charset=utf-8", "cache-control": "public, max-age=60" } });
  }
  if (p !== "/sb/report") return h.json({ error: "not_found" }, 404);
  if (m !== "POST") return h.json({ error: "method" }, 405);
  const text = await request.text();
  if (text.length > BODY_MAX) return h.json({ error: "too_large" }, 413);
  let b;
  try { b = JSON.parse(text); } catch { return h.json({ error: "bad_json" }, 400); }
  if (!b || typeof b !== "object" || Array.isArray(b)) return h.json({ error: "bad_json" }, 400);
  const uid = String(b.uid || "");
  if (!/^\d{1,30}$/.test(uid) || !(await h.modProof(request, env, uid, b))) return h.json({ error: "verify_required" }, 401);
  const boss = await h.isOwner(uid);
  if (!boss) return h.json({ error: "owner_only" }, 403);
  const aid = String(b.aid ?? "");
  if (!aidOK(aid)) return h.json({ error: "bad_aid" }, 400);
  const start = Math.trunc(Number(b.start)), stop = Math.trunc(Number(b.stop)), length = Math.trunc(Number(b.length));
  if (![start, stop, length].every(Number.isFinite) || !(0 <= start && start < stop && stop <= length + 500 && length > 0 && length <= LONGEST_VIDEO_MS)
      || stop - start < SHORTEST_MS) return h.json({ error: "bad_part" }, 400);
  const wrong = !!b.wrong;
  const print = printOf(b.print);
  return q(async () => {
    const now = Date.now();
    const times = (await getJSON(env, `sb/u/${uid}`, [])).filter((t) => now - t < 3600_000);
    if (times.length >= PER_HOUR) return h.json({ error: "too_many" }, 429);
    times.push(now);
    await putJSON(env, `sb/u/${uid}`, times);
    const v = await getJSON(env, `sb/v/${aid}`, { reports: [], segments: [] });
    const before = (v.segments || []).slice();
    v.reports = (v.reports || []).filter((r) => !(r.uid === uid && near([r.start, r.stop], [start, stop])));   // a new mark replaces the old one
    v.reports.push({ uid, start, stop, length, wrong, at: now, ...(h.net ? { net: h.net } : {}), ...(print ? { print } : {}) });
    if (v.reports.length > MOST_REPORTS) v.reports.splice(0, v.reports.length - MOST_REPORTS);
    let taken = false;
    if (boss) {
      v.segments = (v.segments || []).filter((s) => !(near([s.start, s.stop], [start, stop]) || (s.start < stop && start < s.stop)));
      if (!wrong) { v.segments.push({ id: await nextId(env), start, stop, by: "owner", at: now, ...(print ? { print } : {}) }); taken = true; }
    } else {
      await settle(env, v, () => false);
      taken = !wrong && v.segments.some((s) => near([s.start, s.stop], [start, stop]));
    }
    await putJSON(env, `sb/v/${aid}`, v);
    await syncPrints(env, before, v.segments);
    return h.json({ segments: shown(v), taken });
  });
}
