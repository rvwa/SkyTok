// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyTok server on our own VPS (0.91, owner 2026-11-15: Cloudflare KV hit its daily read limit, the feed and
// the badges went down). The two Cloudflare Workers run here UNCHANGED (../releases-worker, ../badges-worker):
// this file gives them what the Workers runtime gave — a KV namespace (here: files on disk, atomic writes),
// secrets (environment), ctx.waitUntil, FixedLengthStream — and routes requests between them by path
// (their paths do not overlap). Big files (files/*, tiktok/*) are streamed straight from disk with Range support.
// Behind Caddy (TLS) and Cloudflare (proxy). Data: $SKYTOK_DATA/{releases,badges}/<kv key>.
import http from "node:http";
import fs from "node:fs";
import fsp from "node:fs/promises";
import path from "node:path";
import { Readable } from "node:stream";
import zlib from "node:zlib";
import crypto from "node:crypto";

const DATA = process.env.SKYTOK_DATA || "/var/lib/skytok";
const PORT = Number(process.env.PORT || 8787);

// FixedLengthStream (Workers): an identity stream that knows its length; the length becomes Content-Length.
globalThis.FixedLengthStream = class FixedLengthStream extends TransformStream {
  constructor(length) { super(); this.expectedLength = length; }
};

// ---- KV namespace on disk -------------------------------------------------------------------------------
function safeKey(key) {
  const k = String(key);
  if (!k || k.includes("\0") || k.split("/").some((p) => p === ".." || p === "." || p === "")) throw new Error("bad key");
  return k;
}
class DiskKV {
  constructor(dir) { this.dir = dir; fs.mkdirSync(dir, { recursive: true }); }
  file(key) { return path.join(this.dir, safeKey(key)); }
  async get(key, type) {
    const f = this.file(key);
    try {
      if (type === "stream") { await fsp.access(f); return Readable.toWeb(fs.createReadStream(f)); }
      const buf = await fsp.readFile(f);
      if (type === "arrayBuffer") return buf.buffer.slice(buf.byteOffset, buf.byteOffset + buf.byteLength);
      if (type === "json") return JSON.parse(buf.toString("utf8"));
      return buf.toString("utf8");
    } catch (e) {
      if (e.code === "ENOENT" || e.code === "EISDIR") return null;
      throw e;
    }
  }
  async put(key, value) {
    const f = this.file(key);
    await fsp.mkdir(path.dirname(f), { recursive: true });
    const tmp = `${f}.tmp-${process.pid}-${Date.now()}`;
    const data = typeof value === "string" ? value
      : value instanceof ArrayBuffer ? Buffer.from(value)
      : ArrayBuffer.isView(value) ? Buffer.from(value.buffer, value.byteOffset, value.byteLength)
      : Buffer.from(await new Response(value).arrayBuffer());
    await fsp.writeFile(tmp, data);
    await fsp.rename(tmp, f);
  }
  async delete(key) { await fsp.rm(this.file(key), { force: true }); }
  async list({ prefix = "" } = {}) {
    const keys = [];
    const walk = async (rel) => {
      let ents;
      try { ents = await fsp.readdir(path.join(this.dir, rel), { withFileTypes: true }); } catch { return; }
      for (const e of ents) {
        const k = rel ? `${rel}/${e.name}` : e.name;
        if (e.name.includes(".tmp-")) continue;
        if (e.isDirectory()) await walk(k);
        else if (k.startsWith(prefix)) keys.push({ name: k });
      }
    };
    await walk("");
    keys.sort((a, b) => a.name.localeCompare(b.name));
    return { keys, list_complete: true, cursor: undefined };
  }
}

const RELEASES = new DiskKV(path.join(DATA, "releases"));
const BADGES = new DiskKV(path.join(DATA, "badges"));
const releasesEnv = { RELEASES, ADMIN_TOKEN_SHA256: process.env.ADMIN_TOKEN_SHA256 || "" };
// 2.1.61: OWNER_WRITE_TOKEN (the owner's own, /etc/skytok/env) is also a write token everywhere, and the only one that may
// change the badges that open the beta (badges-worker/worker.js).
const ALL_WRITE_TOKENS = [process.env.WRITE_TOKENS || "", process.env.OWNER_WRITE_TOKEN || ""].filter(Boolean).join(",");
const badgesEnv = { BADGES, WRITE_TOKENS: ALL_WRITE_TOKENS, OWNER_WRITE_TOKEN: process.env.OWNER_WRITE_TOKEN || "" };

const releasesWorker = (await import(process.env.RELEASES_WORKER || "../releases-worker/worker.js")).default;
// 1.2.5: scheduled promotes (beta → public at a date the owner picked in the patcher).
const { runSchedule } = await import(process.env.RELEASES_BETA || "../releases-worker/beta.js");
setInterval(() => runSchedule(releasesEnv, process.env.PUBLIC_BASE || "https://skytok.site"), 30 * 1000).unref();
const badgesWorker = (await import(process.env.BADGES_WORKER || "../badges-worker/worker.js")).default;
// 2.1.21: Sky Patcher accounts (login through the SkyTok mod), the product catalog, reviews, Telegram linking.
const ACCOUNTS = new DiskKV(path.join(DATA, "accounts"));
badgesEnv.ACCOUNTS = ACCOUNTS;   // 2.1.61: verify.js reads whether an account's Telegram was linked from a verified session
const accountsEnv = { ACCOUNTS, BADGES, WRITE_TOKENS: ALL_WRITE_TOKENS };
const accounts = await import(process.env.ACCOUNTS_MODULE || "./accounts.mjs");
const accountsHooks = {};
// 2.1.43: the beta channel goes by the account (supporter / developer / owner, verified), not by tester tokens.
releasesEnv.ACCOUNT_ROLES = true;
setInterval(() => accounts.sweep(accountsEnv).catch((e) => console.error("accounts sweep:", e)), 5 * 60 * 1000).unref();

const isBadgesPath = (p) =>
  p === "/badges.json" || p === "/me.json" || p === "/rec.json" || p === "/rebind.json" || p === "/verify.json" ||
  /^\/verify\/\d{1,30}(\/check|\/tg)?$/.test(p) || /^\/verify\/tg\/[0-9a-f]{20}\/ok$/.test(p) ||
  /^\/(me|sec|rec)\/\d{1,30}$/.test(p) || /^\/rebind\/\d{1,30}(\/ok)?$/.test(p) || /^\/img\/[A-Za-z0-9_-]{1,64}\.png$/.test(p) ||
  /^\/pimg\/[0-9a-f]{24}\.(jpg|png)$/.test(p) || p === "/promo/img" ||
  p === "/config.json" || p === "/promo" || p === "/promo.json" || p === "/promo/redeem" || p === "/grantlog.json" ||
  /^\/promo\/[A-Za-z0-9-]{12,14}\/revoke$/.test(p) || /^\/grantlog\/\d{1,30}$/.test(p);

// ---- static big files straight from disk ----------------------------------------------------------------
const TYPES = { zip: "application/zip", ipa: "application/octet-stream", ttf: "font/ttf", otf: "font/otf" };
function staticFile(p) {
  let m = p.match(/^\/files\/([A-Za-z0-9._-]+\.(zip|ipa|ttf|otf))$/);
  if (m) return { file: RELEASES.file(`files/${m[1]}`), name: m[1], type: TYPES[m[2]] };
  // 1.4.0: apps SkyStore hands out (SkyClient): public feed and files (beta ones go through /beta/apps/…, beta.js).
  m = p.match(/^\/apps\/([a-z0-9-]{1,32})\/files\/([A-Za-z0-9._-]+\.(zip|ipa))$/);
  if (m) return { file: RELEASES.file(`apps/${m[1]}/files/${m[2]}`), name: m[2], type: TYPES[m[3]] };
  m = p.match(/^\/apps\/([a-z0-9-]{1,32})\/releases\.json$/);
  if (m) return { file: RELEASES.file(`apps/${m[1]}/releases.json`), name: "releases.json", type: "application/json; charset=utf-8", json: true };
  m = p.match(/^\/tiktok\/(TikTok-[A-Za-z0-9._-]+\.ipa)$/);
  if (m) return { file: path.join(DATA, "tiktok", m[1]), name: m[1], type: TYPES.ipa };
  return null;
}
async function sendStatic(req, res, s) {
  let st;
  try { st = await fsp.stat(s.file); } catch { return false; }
  if (!st.isFile()) return false;
  const headers = s.json
    ? { "content-type": s.type, "cache-control": "no-store", "access-control-allow-origin": "*" }
    : {
      "content-type": s.type, "accept-ranges": "bytes",
      "cache-control": s.noCache ? "no-store" : "public, max-age=86400",
      "content-disposition": `attachment; filename="${s.name}"`,
      "last-modified": st.mtime.toUTCString(),
    };
  let start = 0, end = st.size - 1, status = 200;
  const r = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range || "");
  if (r && (r[1] || r[2])) {
    if (r[1]) { start = Number(r[1]); if (r[2]) end = Math.min(Number(r[2]), end); }
    else { start = Math.max(0, st.size - Number(r[2])); }
    if (start > end || start >= st.size) {
      res.writeHead(416, { "content-range": `bytes */${st.size}` }); res.end(); return true;
    }
    status = 206; headers["content-range"] = `bytes ${start}-${end}/${st.size}`;
  }
  headers["content-length"] = String(end - start + 1);
  res.writeHead(status, headers);
  if (req.method === "HEAD") { res.end(); return true; }
  // 2.1.62: every IPA download goes to the audit log with whether it reached its end (a broken import is then traceable).
  if (s.name.endsWith(".ipa") || s.name.endsWith(".zip")) {
    const t0 = Date.now();
    res.on("close", () => audit({ ip: String(req.headers["cf-connecting-ip"] || ""), m: req.method, p: new URL(req.url, "http://x").pathname,
      s: status, file: s.name, range: req.headers.range || undefined, bytes: end - start + 1, done: res.writableFinished,
      ms: Date.now() - t0, ua: String(req.headers["user-agent"] || "").slice(0, 80) }));
  }
  fs.createReadStream(s.file, { start, end }).pipe(res);
  return true;
}

// ---- one stable link to the newest Sky Patcher (owner 2026-11-22: «единая ссылка, всегда новая версия») -------
// GET /patcher, /patcher.ipa, /patcher/latest → 302 to /files/SkytokPatcher-<newest>.ipa (never cached, so the
// link always lands on the newest public build; the versioned file itself stays cacheable). /patcher.json → info.
// 1.4.0 (owner 04.12: Sky Patcher → SkyStore): /skystore… too; SkyStore-<v>.ipa wins over SkytokPatcher-<v>.ipa of the
// same version (both are published, the old name for the banner of older builds).
const PATCHER_LINKS = new Set(["/patcher", "/patcher/", "/patcher.ipa", "/patcher/latest", "/patcher/latest.ipa",
  "/skystore", "/skystore/", "/skystore.ipa", "/skystore/latest", "/skystore/latest.ipa"]);
function semverKey(v) { return v.split(".").map((x) => Number(x) || 0); }
function cmpVer(a, b) {
  const x = semverKey(a), y = semverKey(b);
  for (let i = 0; i < Math.max(x.length, y.length); i++) { const d = (x[i] || 0) - (y[i] || 0); if (d) return d; }
  return 0;
}
async function newestPatcher() {
  let names = [];
  try { names = await fsp.readdir(RELEASES.file("files")); } catch { return null; }
  let best = null;
  for (const n of names) {
    const m = /^(SkyStore|SkytokPatcher)-(\d+(?:\.\d+){1,3})\.ipa$/.exec(n);
    if (!m) continue;
    const d = best ? cmpVer(m[2], best.version) : 1;
    if (d > 0 || (d === 0 && m[1] === "SkyStore")) best = { name: n, version: m[2] };
  }
  if (!best) return null;
  const st = await fsp.stat(RELEASES.file(`files/${best.name}`)).catch(() => null);
  return st && st.isFile() ? { ...best, size: st.size } : null;
}
async function sendPatcherLink(req, res, p) {
  const best = await newestPatcher();
  if (!best) { res.writeHead(404, { "content-type": "text/plain", "cache-control": "no-store" }); res.end("no patcher"); return; }
  if (p === "/patcher.json" || p === "/skystore.json") {
    const body = JSON.stringify({ version: best.version, name: best.name, size: best.size, url: `/files/${best.name}` });
    res.writeHead(200, { "content-type": "application/json", "cache-control": "no-store" });
    res.end(req.method === "HEAD" ? undefined : body);
    return;
  }
  // 2.1.62 (owner 05.12, Feather: «Zip error: invalid Zip archive: Could not find EOCD»): the short links answered a
  // 302 with an empty body, and a downloader that does not follow it saves that empty body as the IPA. They now send the
  // file itself (200, the versioned name in Content-Disposition); not cached, so they always give the newest build.
  await sendStatic(req, res, { file: RELEASES.file(`files/${best.name}`), name: best.name, type: TYPES.ipa, noCache: true });
}

// ---- 2.1.8: abuse limits and an audit log (security report: «практически нет защиты от спама запросами и нормального
// логирования действий API») ---------------------------------------------------------------------------------
// The origin only takes Cloudflare's addresses (Caddy), so CF-Connecting-IP is the real client.
function clientIP(req) {
  const cf = req.headers["cf-connecting-ip"];
  if (cf) return String(cf).trim();
  const xf = req.headers["x-forwarded-for"];
  return xf ? String(xf).split(",")[0].trim() : (req.socket.remoteAddress || "?");
}
// Token buckets per address and kind: [capacity, refill per second].
const LIMITS = { write: [20, 20 / 60], api: [240, 4], authfail: [10, 10 / 600] };
const buckets = new Map();   // `${kind}|${ip}` -> {tokens, at}
function take(kind, ip, n = 1) {
  const [cap, rate] = LIMITS[kind];
  const k = kind + "|" + ip, now = Date.now() / 1000;
  const b = buckets.get(k) || { tokens: cap, at: now };
  b.tokens = Math.min(cap, b.tokens + (now - b.at) * rate);
  b.at = now;
  const ok = b.tokens >= n;
  if (ok) b.tokens -= n;
  buckets.set(k, b);
  return ok;
}
function peek(kind, ip) {
  const [cap, rate] = LIMITS[kind];
  const b = buckets.get(kind + "|" + ip);
  if (!b) return cap;
  return Math.min(cap, b.tokens + (Date.now() / 1000 - b.at) * rate);
}
setInterval(() => {   // forget idle addresses
  const now = Date.now() / 1000;
  for (const [k, b] of buckets) if (now - b.at > 3600) buckets.delete(k);
}, 600_000).unref();
const LOG_DIR = path.join(DATA, "logs");
fs.mkdirSync(LOG_DIR, { recursive: true });
const LOG = path.join(LOG_DIR, "api.log");
function audit(entry) {
  try {
    const st = fs.statSync(LOG, { throwIfNoEntry: false });
    if (st && st.size > 20 * 1024 * 1024) fs.renameSync(LOG, LOG + ".1");
    fs.appendFileSync(LOG, JSON.stringify({ t: new Date().toISOString(), ...entry }) + "\n", { mode: 0o600 });
  } catch (e) { console.error("audit:", e.message); }
}
function tooMany(res, seconds, ip) {
  if (ip) noteRefused(ip);
  res.writeHead(429, { "content-type": "application/json", "retry-after": String(seconds), "cache-control": "no-store" });
  res.end(JSON.stringify({ error: "too_many_requests" }));
}

// ---- Node <-> Fetch API ----------------------------------------------------------------------------------
async function toRequest(req, maxBody = 8 * 1024 * 1024) {
  const proto = (req.headers["x-forwarded-proto"] || "https").split(",")[0].trim();
  const host = req.headers["x-forwarded-host"] || req.headers.host || "localhost";
  const url = `${proto}://${host}${req.url}`;
  const headers = new Headers();
  for (const [k, v] of Object.entries(req.headers)) if (v !== undefined) headers.set(k, Array.isArray(v) ? v.join(", ") : v);
  const init = { method: req.method, headers };
  if (req.method !== "GET" && req.method !== "HEAD") {
    const chunks = [];
    let size = 0;
    for await (const c of req) { size += c.length; if (size > maxBody) throw Object.assign(new Error("too large"), { status: 413 }); chunks.push(c); }
    init.body = Buffer.concat(chunks);
  }
  return new Request(url, init);
}
async function sendResponse(res, response, method) {
  const headers = {};
  response.headers.forEach((v, k) => { headers[k] = v; });
  const body = response.body;
  if (body && body.expectedLength !== undefined) headers["content-length"] = String(body.expectedLength);
  res.writeHead(response.status, headers);
  if (!body || method === "HEAD") { res.end(); return; }
  Readable.fromWeb(body).pipe(res);
}

const SITE_DIR = path.join(path.dirname(new URL(import.meta.url).pathname), "site");
const SITE_FILES = new Map([
  ["/site/index.html", "text/html; charset=utf-8"],
  ["/site/style.css", "text/css; charset=utf-8"],
  ["/site/app.js", "text/javascript; charset=utf-8"],
  ["/site/logo.png", "image/png"],
  ["/site/skyclient.png", "image/png"],   // 1.4.0: SkyClient's icon in the SkyStore catalog
]);
const SITE_HEADERS = {
  "content-security-policy": "default-src 'none'; img-src 'self'; style-src 'self'; script-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
  "x-content-type-options": "nosniff",
  "referrer-policy": "no-referrer",
  "cache-control": "public, max-age=300",
};
async function sendSite(req, res, p) {
  const type = SITE_FILES.get(p);
  let body;
  try { body = await fsp.readFile(path.join(SITE_DIR, path.basename(p))); } catch { body = null; }
  if (!type || !body) { res.writeHead(404, { "content-type": "text/plain" }); res.end("not found"); return; }
  res.writeHead(200, { ...SITE_HEADERS, "content-type": type, "content-length": String(body.length) });
  res.end(req.method === "HEAD" ? undefined : body);
}

// ---- 2.1.48 (owner 02.12): crash / hang / lag / memory reports from the mod, sent quietly in the background ------------
// POST /logs, gzip JSON ≤ 64 KB → /var/lib/skytok/logs-in/<YYYY-MM-DD>/<install>-<at>.json.gz, kept 14 days, read over SSH
// only (no public read). ≤ 20 a day per install, ≤ 2000 a day in all. 204 taken · 400 bad · 413 too large · 429 limit.
// Goes away with the mod's switch once the crashes are fixed (owner).
const LOGS_IN = path.join(DATA, "logs-in");
const LOGS_MAX = 64 * 1024, LOGS_PER_INSTALL = 20, LOGS_PER_DAY = 2000, LOGS_KEEP_DAYS = 14;
const LOG_KINDS = new Set(["crash", "hang", "lag", "memory", "feature"]);   // feature (03.12): a feature did not work
let logsPruned = "";
async function takeLog(req, res) {
  const reply = (status, obj) => { res.writeHead(status, { "content-type": "application/json", "cache-control": "no-store" }); res.end(obj ? JSON.stringify(obj) : undefined); };
  const chunks = [];
  let size = 0;
  for await (const c of req) { size += c.length; if (size > LOGS_MAX) return reply(413, { error: "too_large" }); chunks.push(c); }
  const raw = Buffer.concat(chunks);
  let body;
  try {
    const text = String(req.headers["content-encoding"] || "").includes("gzip")
      ? zlib.gunzipSync(raw, { maxOutputLength: 1024 * 1024 }).toString("utf8") : raw.toString("utf8");
    body = JSON.parse(text);
  } catch { return reply(400, { error: "bad_body" }); }
  if (!body || typeof body !== "object" || !/^[A-Za-z0-9-]{8,64}$/.test(String(body.install || "")) || !LOG_KINDS.has(body.kind))
    return reply(400, { error: "bad_body" });
  const day = new Date().toISOString().slice(0, 10);
  const dir = path.join(LOGS_IN, day);
  await fsp.mkdir(dir, { recursive: true, mode: 0o700 });
  const names = await fsp.readdir(dir);
  if (names.length >= LOGS_PER_DAY || names.filter((n) => n.startsWith(body.install + "-")).length >= LOGS_PER_INSTALL)
    return reply(429, { error: "limit" });
  const gz = String(req.headers["content-encoding"] || "").includes("gzip") ? raw : zlib.gzipSync(raw);
  await fsp.writeFile(path.join(dir, `${body.install}-${Date.now()}.json.gz`), gz, { mode: 0o600 });
  // 2.1.62 (owner 05.12): no message per report any more; the bot sends one digest a day from logs-in.
  if (logsPruned !== day) {   // once a day: days older than LOGS_KEEP_DAYS go
    logsPruned = day;
    const cut = new Date(Date.now() - LOGS_KEEP_DAYS * 86400_000).toISOString().slice(0, 10);
    for (const d of await fsp.readdir(LOGS_IN)) if (/^\d{4}-\d{2}-\d{2}$/.test(d) && d < cut) await fsp.rm(path.join(LOGS_IN, d), { recursive: true, force: true });
  }
  return reply(204);
}

// ---- 2.1.60 (owner 04.12: «бот должен присылать новости обо всём важном и реально защищаться») ---------------------
// Events for the owner go to logs/events.jsonl ({t, kind, key, text}); the Telegram bot reads the file and sends them,
// merging the same key over 10 minutes. Here: guessing of tokens (with a lockout of unknown devices while it lasts),
// bursts of «too many requests», crash/hang reports, SkyStore sign-ins and new accounts, disk space, the start itself.
const EVENTS = path.join(LOG_DIR, "events.jsonl");
function event(kind, key, text, photo) {
  try {
    const st = fs.statSync(EVENTS, { throwIfNoEntry: false });
    if (st && st.size > 5 * 1024 * 1024) fs.renameSync(EVENTS, EVENTS + ".1");
    fs.appendFileSync(EVENTS, JSON.stringify({ t: Date.now(), kind, key, text, ...(photo ? { photo } : {}) }) + "\n", { mode: 0o600 });
  } catch (e) { console.error("event:", e.message); }
}
const plural = (n, one, few, many) => {
  const a = n % 10, b = n % 100;
  return `${n} ${a === 1 && b !== 11 ? one : a >= 2 && a <= 4 && (b < 12 || b > 14) ? few : many}`;
};

// Devices that have opened a token or a session before: during an attack only they get through. A device is its signing
// key, its SkyStore session or its address (the mod's admin panel sends only a token, so the address is what is known).
const KNOWN_FILE = path.join(LOG_DIR, "known-devices.json");
let known = {};
try { known = JSON.parse(fs.readFileSync(KNOWN_FILE, "utf8")) || {}; } catch { known = {}; }
let knownDirty = false;
const sha = (x) => crypto.createHash("sha256").update(String(x)).digest("hex").slice(0, 32);
function deviceMarks(req, ip) {
  const m = ["ip:" + sha(ip)];
  if (req.headers["x-skytok-key"]) m.push("key:" + sha(req.headers["x-skytok-key"]));
  if (req.headers["x-skytok-session"]) m.push("ses:" + sha(req.headers["x-skytok-session"]));
  return m;
}
function rememberDevice(req, ip) {
  const now = Date.now();
  for (const k of deviceMarks(req, ip)) { if (!known[k] || now - known[k] > 3600_000) { known[k] = now; knownDirty = true; } }
}
const isKnown = (req, ip) => deviceMarks(req, ip).some((k) => known[k]);
setInterval(() => {
  if (!knownDirty) return;
  const cut = Date.now() - 60 * 86400_000;
  for (const [k, t] of Object.entries(known)) if (t < cut) delete known[k];
  try { fs.writeFileSync(KNOWN_FILE, JSON.stringify(known), { mode: 0o600 }); knownDirty = false; } catch (e) { console.error("known:", e.message); }
}, 60_000).unref();

// Guessing: refused tokens in the last 15 minutes, from all addresses together.
const ATTACK_FAILS = 25, ATTACK_WINDOW = 15 * 60_000;
let fails = [];          // [{t, ipHash, area}]
let attack = null;       // {since, blocked}
const areaOf = (p) => p.startsWith("/beta/") ? "бета" : p.startsWith("/account/") ? "аккаунты" : "значки и промокоды";
function noteAuthFail(ip, p) {
  const now = Date.now();
  fails.push({ t: now, ip: sha(ip), area: areaOf(p) });
  fails = fails.filter((f) => now - f.t < ATTACK_WINDOW);
  if (!attack && fails.length >= ATTACK_FAILS) {
    attack = { since: now, blocked: 0 };
    const ips = new Set(fails.map((f) => f.ip)).size;
    const areas = [...new Set(fails.map((f) => f.area))].join(", ");
    event("attack", "attack", `Подбор токенов (${areas}): ${plural(fails.length, "неверная попытка", "неверные попытки", "неверных попыток")} за четверть часа ` +
      `${ips > 1 ? `с ${plural(ips, "адреса", "адресов", "адресов")}` : "с одного адреса"}. Незнакомым устройствам вход закрыт, пока это не прекратится; ваши устройства войдут как обычно.`);
  }
}
setInterval(() => {
  if (!attack) return;
  const now = Date.now();
  if (fails.length && now - fails[fails.length - 1].t < ATTACK_WINDOW) return;
  const mins = Math.round((now - attack.since) / 60_000);
  event("attack", "attack-end", `Подбор прекратился (длился ${plural(mins, "минуту", "минуты", "минут")}${attack.blocked ? `, отбито ${plural(attack.blocked, "запрос", "запроса", "запросов")}` : ""}). Вход снова открыт для всех.`);
  attack = null;
  fails = [];
}, 60_000).unref();

// Bursts of 429.
let refused = [];
let burstUntil = 0;
function noteRefused(ip) {
  const now = Date.now();
  refused.push({ t: now, ip: sha(ip) });
  refused = refused.filter((r) => now - r.t < 5 * 60_000);
  if (refused.length >= 200 && now > burstUntil) {
    burstUntil = now + 30 * 60_000;
    event("burst", "burst", `Всплеск запросов: ${plural(refused.length, "отказ", "отказа", "отказов")} «слишком часто» за 5 минут ` +
      `с ${plural(new Set(refused.map((r) => r.ip)).size, "адреса", "адресов", "адресов")}. Лимиты держат, сервер работает.`);
  }
}

// Disk space, every 10 minutes.
setInterval(async () => {
  try {
    const s = await fsp.statfs(DATA);
    const free = s.bavail * s.bsize, total = s.blocks * s.bsize;
    if (free < 3e9 || free / total < 0.1) {
      event("disk", "disk", `Мало места на сервере: свободно ${(free / 1e9).toFixed(1)} ГБ из ${(total / 1e9).toFixed(0)} ГБ.`);
    }
  } catch (e) { console.error("statfs:", e.message); }
}, 10 * 60_000).unref();
event("start", "start", "Сервер SkyTok запущен.");

// ---- 2.1.61 (owner 05.12): bug reports from the mod, with a screenshot --------------------------------------------------
// POST /bug  application/json {install, uid?, ver, build?, text ≤ 2000, photo?: base64 JPEG ≤ 1.5 MB}
//   → 204 · 400 bad_body · 413 too_large · 429 limit (5 a day per install, 300 a day in all)
// Kept in /var/lib/skytok/bugs/<date>/<install>-<ms>.json (+ .jpg); the bot sends the owner the text and the photo.
const BUGS = path.join(DATA, "bugs");
const BUG_MAX = 2200 * 1024, BUG_PER_INSTALL = 5, BUG_PER_DAY = 300;
async function takeBug(req, res) {
  const reply = (status, obj) => { res.writeHead(status, { "content-type": "application/json", "cache-control": "no-store" }); res.end(obj ? JSON.stringify(obj) : undefined); };
  const chunks = [];
  let size = 0;
  for await (const c of req) { size += c.length; if (size > BUG_MAX) return reply(413, { error: "too_large" }); chunks.push(c); }
  let b;
  try { b = JSON.parse(Buffer.concat(chunks).toString("utf8")); } catch { return reply(400, { error: "bad_body" }); }
  const install = String(b?.install || "");
  const text = String(b?.text || "").replace(/[\u0000-\u0008\u000b-\u001f]/g, "").trim().slice(0, 2000);
  if (!/^[A-Za-z0-9-]{8,64}$/.test(install) || !text) return reply(400, { error: "bad_body" });
  let photo = null;
  if (b.photo) {
    try { photo = Buffer.from(String(b.photo), "base64"); } catch { photo = null; }
    if (!photo || photo.length > 1536 * 1024 || photo[0] !== 0xff || photo[1] !== 0xd8) return reply(400, { error: "bad_photo" });
  }
  const day = new Date().toISOString().slice(0, 10);
  const dir = path.join(BUGS, day);
  await fsp.mkdir(dir, { recursive: true, mode: 0o700 });
  const names = (await fsp.readdir(dir)).filter((n) => n.endsWith(".json"));
  if (names.length >= BUG_PER_DAY || names.filter((n) => n.startsWith(install + "-")).length >= BUG_PER_INSTALL) return reply(429, { error: "limit" });
  const base = path.join(dir, `${install}-${Date.now()}`);
  const clean = (x, n) => String(x ?? "").replace(/[\u0000-\u001f<>]/g, "").slice(0, n);
  const rec = { install, uid: clean(b.uid, 30), ver: clean(b.ver, 16), build: clean(b.build, 8), text, at: new Date().toISOString(), photo: !!photo };
  await fsp.writeFile(base + ".json", JSON.stringify(rec), { mode: 0o600 });
  if (photo) await fsp.writeFile(base + ".jpg", photo, { mode: 0o600 });
  event("bug", `bug:${path.basename(base)}`, `Баг-репорт${rec.ver ? ` (SkyTok ${rec.ver}${rec.build ? ` (${rec.build})` : ""})` : ""}${rec.uid ? `, uid ${rec.uid}` : ""}:\n${text}`,
        photo ? base + ".jpg" : undefined);
  return reply(204);
}

const server = http.createServer(async (req, res) => {
  const ip = clientIP(req);
  const write = req.method !== "GET" && req.method !== "HEAD" && req.method !== "OPTIONS";
  let local = false;
  let p = "/";
  try {
    p = new URL(req.url, "http://x").pathname;
    // 2.1.19 (owner: «сделай сайт инфо на skytok.site: кнопка скачать новейший патчер, тгк, гит»): the domain root is a
    // small static page (server/vps/site). Only these four files are served from there; every API path stays as it was.
    if ((req.method === "GET" || req.method === "HEAD") && (p === "/" || SITE_FILES.has(p))) {
      await sendSite(req, res, p === "/" ? "/site/index.html" : p);
      return;
    }
    const big = (req.method === "GET" || req.method === "HEAD") && (p.startsWith("/files/") || p.startsWith("/tiktok/"));
    // The Telegram bot and other services on this machine come from localhost: no limits for them.
    local = !req.headers["cf-connecting-ip"] && /^(127\.|::1$|::ffff:127\.)/.test(req.socket.remoteAddress || "");
    if (!local) {
      if (!big && !take("api", ip)) { audit({ ip, m: req.method, p, s: 429 }); return tooMany(res, 30, ip); }
      if (write && !take("write", ip)) { audit({ ip, m: req.method, p, s: 429 }); return tooMany(res, 60, ip); }
      // A run of refused tokens / devices from one address (guessing a beta or admin token) is cut off for a while —
      // only for requests that carry a token or a device id, so others behind the same address keep reading.
      const authed = !!(req.headers.authorization || req.headers["x-skytok-device"]);
      if (authed && peek("authfail", ip) < 1) { audit({ ip, m: req.method, p, s: 429, why: "authfail" }); return tooMany(res, 600, ip); }
      // 2.1.60: while someone is guessing, a token or a session from a device never seen before is not even tried.
      const credentialed = authed || !!req.headers["x-skytok-session"] || !!req.headers["x-skytok-key"];
      if (attack && credentialed && !isKnown(req, ip)) {
        attack.blocked++;
        audit({ ip, m: req.method, p, s: 429, why: "attack" });
        return tooMany(res, 900);
      }
    }
    if (p === "/bug" && req.method === "POST") {
      await takeBug(req, res);
      audit({ ip, m: "POST", p, s: res.statusCode, ua: String(req.headers["user-agent"] || "").slice(0, 80) });
      return;
    }
    if (p === "/logs" && req.method === "POST") {   // 2.1.54: each report in the audit log too (does it arrive?)
      await takeLog(req, res);
      audit({ ip, m: "POST", p, s: res.statusCode, ua: String(req.headers["user-agent"] || "").slice(0, 80) });
      return;
    }
    if ((req.method === "GET" || req.method === "HEAD") && (PATCHER_LINKS.has(p) || p === "/patcher.json" || p === "/skystore.json")) {
      await sendPatcherLink(req, res, p);
      return;
    }
    if (req.method === "GET" || req.method === "HEAD") {
      const s = staticFile(p);
      if (s && await sendStatic(req, res, s)) return;
    }
    // 2.1.21: the way back from Telegram (the bot's «Вернуться в Sky Patcher» button: Telegram buttons take only https).
    if ((req.method === "GET" || req.method === "HEAD") && p === "/open/patcher") {
      const to = /^[a-z-]{1,20}$/.test(new URL(req.url, "http://x").searchParams.get("to") || "") ? new URL(req.url, "http://x").searchParams.get("to") : "account";
      const target = `skytokpatcher://${to}`;
      const html = `<!doctype html><html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta http-equiv="refresh" content="0;url=${target}"><title>SkyStore</title><link rel="stylesheet" href="/site/style.css"></head><body><main><section class="hero"><img class="logo" src="/site/logo.png" width="96" height="96" alt=""><h1>SkyStore</h1><a class="primary" href="${target}">Открыть SkyStore</a></section></main></body></html>`;
      res.writeHead(200, { ...SITE_HEADERS, "cache-control": "no-store", "content-type": "text/html; charset=utf-8" });
      res.end(req.method === "HEAD" ? undefined : html);
      return;
    }
    if (accounts.isAccountsPath(p)) {
      const request = await toRequest(req, 512 * 1024);
      // 2.1.60: a confirmed SkyStore sign-in (the mod sends the profile): news for the owner, a new account said so.
      let login = null;
      if (p === "/account/login/confirm" && req.method === "POST") {
        try {
          const b = await request.clone().json();
          const uid = String(b.uid || "").replace(/\D/g, "");
          const handle = String(b.handle || b.uniqueId || "").replace(/[^A-Za-z0-9._]/g, "").slice(0, 40);
          if (uid) login = { uid, handle: handle || uid, isNew: !fs.existsSync(ACCOUNTS.file(`users/${uid}`)) };
        } catch { login = null; }
      }
      const response = await accounts.handle(request, accountsEnv, { local, ...accountsHooks });
      if (!local && (response.status === 401 || response.status === 403) && p.startsWith("/account/bot/")) { take("authfail", ip); noteAuthFail(ip, p); }
      if (!local && response.status === 200 && (req.headers.authorization || req.headers["x-skytok-session"])) rememberDevice(req, ip);
      // 2.1.61 (owner 05.12: «убери уведомления о новых аккаунтах»): only a sign-in to an account that already existed.
      if (login && response.status === 200 && !login.isNew) {
        event("login", `login:${login.uid}`, `Вход в SkyStore: @${login.handle} (новое устройство).`);
      }
      if (write || response.status >= 500) audit({ ip, m: req.method, p: p.replace(/[a-z0-9]{16}$/, "…"), s: response.status, ua: String(req.headers["user-agent"] || "").slice(0, 80) });
      await sendResponse(res, response, req.method);
      return;
    }
    // 2.1.43: /beta/* with a Sky Patcher session — the role comes from accounts.mjs (badges + verification), never from
    // the client: any x-skytok-account-* header it sent is dropped first.
    if (p.startsWith("/beta/")) {
      for (const h of Object.keys(req.headers)) if (h.startsWith("x-skytok-account-")) delete req.headers[h];
      const sess = req.headers["x-skytok-session"];
      if (sess) {
        const who = await accounts.betaIdentity(String(sess), accountsEnv);
        if (who.error) req.headers["x-skytok-account-error"] = who.error;
        else { req.headers["x-skytok-account-role"] = who.role; req.headers["x-skytok-account-name"] = who.name; req.headers["x-skytok-account-uid"] = who.uid; }
      }
    }
    const request = await toRequest(req, p === "/promo/img" ? 2.2 * 1024 * 1024 : /^\/beta\/admin\/apps\/[a-z0-9-]+\/upload$/.test(p)
      ? 400 * 1024 * 1024 : isBadgesPath(p) ? 1024 * 1024 : 8 * 1024 * 1024);
    const waits = [];
    const ctx = { waitUntil: (pr) => waits.push(Promise.resolve(pr).catch((e) => console.error("waitUntil:", e))) };
    const response = isBadgesPath(p)
      ? await badgesWorker.fetch(request, badgesEnv, ctx)
      : await releasesWorker.fetch(request, releasesEnv, ctx);
    // A signed-in SkyStore user without the beta (no badge, not verified) or a promo code without verification is not
    // guessing anything: those refusals do not count towards an attack.
    const benign = p === "/promo/redeem" || !!req.headers["x-skytok-account-error"];
    if (!local && (response.status === 401 || response.status === 403)) { take("authfail", ip); if (!benign) noteAuthFail(ip, p); }
    if (!local && response.status === 200 && (req.headers.authorization || req.headers["x-skytok-session"] || req.headers["x-skytok-key"])) rememberDevice(req, ip);
    if (write || response.status === 401 || response.status === 403 || response.status === 412 || response.status >= 500)
      audit({ ip, m: req.method, p, s: response.status, ua: String(req.headers["user-agent"] || "").slice(0, 80) });
    await sendResponse(res, response, req.method);
  } catch (e) {
    audit({ ip, m: req.method, p, s: e.status || 500, err: String(e.message || e).slice(0, 120) });
    console.error(req.method, req.url, e);
    if (!res.headersSent) res.writeHead(e.status || 500, { "content-type": "text/plain" });
    res.end(e.status === 413 ? "too large" : "server error");
  }
});
server.requestTimeout = 0;   // big downloads
server.listen(PORT, "127.0.0.1", () => console.log(`skytok server on 127.0.0.1:${PORT}, data ${DATA}`));
