// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 23.12: a ready copy of another mod's public badge list. The list is 975 KB, its server knows no ranges, and most
// connections to it fall silent after 16–130 KB, from any network, until they are closed two minutes later; now and then
// one goes through in seconds. So most phones never saw the end. This machine reads the list in the two parts that server
// has, each with its own ETag, drops a connection that was silent for 10 seconds and opens another (16 a round at most),
// keeps the last whole reading of each part on the disk, and asks for changes every 10 minutes.
//
//   GET /peer-badges.json → {"badges": [the badges, then the worn gifts], "gradients": {uid: ["RRGGBB", …]}}, the shape
//   the mod reads; gzip when asked for; ETag "<sha-256 of the unpacked list>", 304 for a phone that has it already;
//   503 until both parts were read once (the mod then asks the list's own server).
//   GET /peer-badges.json?some=1 → the same, and while the gifts were never read whole: the badges alone with
//   "missing": ["gifts"] (the mod keeps the gifts it has). The gifts are 764 KB and are cut far more often than the
//   200 KB of badges, so after a failed round they are left alone for half an hour.
//
// The address comes from PEER_BADGES_URL (systemd/peer-badges.conf); without it nothing is read. A reading that breaks
// off, is not JSON, has no entries or is over 4 MB (the mod's own limit) never replaces what is kept.
import crypto from "node:crypto";
import fs from "node:fs";
import fsp from "node:fs/promises";
import path from "node:path";
import { promisify } from "node:util";
import zlib from "node:zlib";

const gzip = promisify(zlib.gzip);
const MAX = 4 * 1024 * 1024;
const PARTS = { badges: ["/badges?gifts=0", "badges"], gifts: ["/presents/worn", "gifts"] };

// Account ids stay strings: a number past 2^53 was already changed by JSON.parse and would name somebody else.
function entries(list) {
  if (!Array.isArray(list) || !list.length) throw new Error("no entries");
  return list.map((b) => {
    if (typeof b?.id !== "string" || !Array.isArray(b.users)) throw new Error("bad entry");
    return { ...b, users: b.users.map((u) => {
      if (typeof u === "string") return u;
      if (Number.isSafeInteger(u)) return String(u);
      throw new Error("bad account id");
    }) };
  });
}

export function createPeerBadges({ dir, url, maxMs = 5 * 60 * 1000, idleMs = 10 * 1000, tries = 16, pause = 3000,
  every = 10 * 60 * 1000, again = 2 * 60 * 1000, giftsAgain = 30 * 60 * 1000, log = console.error }) {
  fs.mkdirSync(dir, { recursive: true, mode: 0o755 });
  const kept = {};       // part → { tag: the source's ETag, list, gradients }
  let copy = null;       // both parts: { raw, packed, etag }
  let some = null;       // the badges alone, only while there is no `copy`
  let giftsAt = 0;       // the gifts are not asked for before this time
  let running = null;

  const parse = (part, tag, text) => {
    const j = JSON.parse(text);
    return { tag, list: entries(j?.[PARTS[part][1]]), gradients: j.gradients && typeof j.gradients === "object" ? j.gradients : {} };
  };
  async function pack(old, list) {
    const raw = Buffer.from(JSON.stringify(list));
    if (raw.length > MAX) throw new Error("list over " + MAX);
    const etag = `"${crypto.createHash("sha256").update(raw).digest("hex")}"`;
    return old?.etag === etag ? old : { raw, packed: await gzip(raw, { level: 9 }), etag };
  }
  async function compose() {
    if (!kept.badges) return;
    const { list, gradients } = kept.badges;
    if (kept.gifts) { copy = await pack(copy, { badges: [...list, ...kept.gifts.list], gradients }); some = null; }
    else some = await pack(some, { badges: list, gradients, missing: ["gifts"] });
  }
  // The source's tag is the first line of the file, so a tag never stands beside another reading's data.
  const file = (part) => path.join(dir, part + ".txt");
  async function save(part, tag, text) {
    const tmp = `${file(part)}.tmp-${crypto.randomUUID()}`;
    try { await fsp.writeFile(tmp, tag + "\n" + text, { mode: 0o644, flag: "wx" }); await fsp.rename(tmp, file(part)); }
    finally { await fsp.rm(tmp, { force: true }); }
  }
  const ready = (async () => {
    for (const part of Object.keys(PARTS)) {
      try {
        const s = await fsp.readFile(file(part), "utf8"), n = s.indexOf("\n");
        kept[part] = parse(part, s.slice(0, n), s.slice(n + 1));
      } catch (e) { if (e.code !== "ENOENT") log(`peer badges: stored ${part}:`, e.message); }
    }
    await compose().catch((e) => log("peer badges:", e.message));
  })();

  // An answer that came whole and is wrong (status, contents) is not worth another try at once: `final`.
  const wrong = (message) => Object.assign(new Error(message), { final: true });
  async function once(part, tag) {
    const quiet = new AbortController();
    let timer;
    const heard = () => { clearTimeout(timer); timer = setTimeout(() => quiet.abort(new Error("silent")), idleMs); };
    heard();
    try {
      // identity: packed on the way, the bytes are held back until a whole block is full
      const headers = { "accept-encoding": "identity", ...(tag ? { "if-none-match": tag } : {}) };
      const r = await fetch(url + PARTS[part][0], { headers, redirect: "manual", signal: AbortSignal.any([quiet.signal, AbortSignal.timeout(maxMs)]) });
      if (r.status !== 200) { await r.body?.cancel(); if (r.status === 304 && tag) return null; throw wrong("status " + r.status); }
      const chunks = [];
      let size = 0;
      for await (const c of r.body) {
        heard();
        size += c.length;
        if (size > MAX) throw wrong("over " + MAX);
        chunks.push(c);
      }
      return { text: Buffer.concat(chunks).toString("utf8"), tag: (r.headers.get("etag") || "").replace(/[\r\n]/g, "") };
    } finally { clearTimeout(timer); }
  }
  async function read(part) {
    const t0 = Date.now();
    let a, n = 1;
    for (;; n++) {
      try { a = await once(part, kept[part]?.tag); break; }
      catch (e) { if (e.final || n >= tries) throw new Error(`${e.message} (try ${n})`, { cause: e.cause }); }
      await new Promise((r) => setTimeout(r, pause));
    }
    if (!a) return;
    const got = parse(part, a.tag, a.text);
    await save(part, a.tag, a.text);
    kept[part] = got;
    log(`peer badges: ${part}: ${got.list.length} entries, ${a.text.length} characters, try ${n}, ${Math.round((Date.now() - t0) / 1000)} s`);
  }

  // One reading at a time; the answer is "new", "same", "failed" (a part was not read; the other may be new) or "off".
  const refresh = () => {
    if (!url) return Promise.resolve("off");
    running ||= (async () => {
      await ready;
      let failed = false;
      const was = copy || some;
      for (const part of Object.keys(PARTS)) {
        if (part === "gifts" && Date.now() < giftsAt) continue;
        try { await read(part); }
        catch (e) {
          if (part === "gifts") giftsAt = Date.now() + giftsAgain;
          failed = true;
          log(`peer badges: ${part}:`, e.message, e.cause?.code || "");
        }
        if (part === "badges") await compose().catch((e) => log("peer badges:", e.message));   // not after minutes of gifts
      }
      await compose().catch((e) => { failed = true; log("peer badges:", e.message); });
      return failed ? "failed" : (copy || some) !== was ? "new" : "same";
    })().finally(() => { running = null; });
    return running;
  };

  return {
    ready,
    refresh,
    // Reads for as long as the process lives; the next reading is counted from the end of the last one.
    start(first = 5000) {
      if (!url) return;
      const next = (ms) => setTimeout(async () => next(await refresh() === "failed" ? again : every), ms).unref();
      next(first);
    },
    async handle(req, res) {
      await ready;
      const base = { "content-type": "application/json; charset=utf-8", "access-control-allow-origin": "*", vary: "accept-encoding" };
      const give = copy || (new URL(req.url || "/", "http://x").searchParams.get("some") === "1" ? some : null);
      if (!give) { res.writeHead(503, { ...base, "cache-control": "no-store" }); return void res.end(req.method === "HEAD" ? undefined : '{"error":"not_ready"}'); }
      const head = { ...base, "cache-control": "public, max-age=60", etag: give.etag };
      // Cloudflare turns the tag of a repacked answer into a weak one
      const has = String(req.headers["if-none-match"] || "").split(",").some((t) => t.trim().replace(/^W\//, "") === give.etag);
      if (has) { res.writeHead(304, head); return void res.end(); }
      const packed = /\bgzip\b/.test(String(req.headers["accept-encoding"] || ""));
      const body = packed ? give.packed : give.raw;
      res.writeHead(200, { ...head, ...(packed ? { "content-encoding": "gzip" } : {}), "content-length": String(body.length) });
      res.end(req.method === "HEAD" ? undefined : body);
    },
  };
}
