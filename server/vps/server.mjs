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
import { isIP } from "node:net";
import { createMusicProxy } from "./music-proxy.mjs";
import { responseSigner } from "./response-signing.mjs";
import { sanitizeDiagnostic, safeDiagnosticText, reportRoom } from "./diagnostics.mjs";
import { createDonate } from "./donate.mjs";
import { createSkyID } from "./skyid.mjs";
import { createSkyIDRoutes, isSkyIDPath } from "./skyid-http.mjs";
import { createCollection, ownerGiven } from "./skyid-collection.mjs";
import { createOAuth } from "./skyid-oauth.mjs";
import { createAdminDevices } from "./admin-device.mjs";
import { writeBadges as writeBadgesDoc } from "../badges-worker/promo.js";
import { createPeerBadges } from "./peer-badges.mjs";
import { createVstats } from "./vstats.mjs";
import crypto from "node:crypto";
import { execFile as execFileCb } from "node:child_process";
import { RELEASE_FILE, IPA_MAX } from "./store.mjs";

const DATA = process.env.SKYTOK_DATA || "/var/lib/skytok";
const PORT = Number(process.env.PORT || 8787);
const PUBLIC_ORIGIN = new URL(process.env.PUBLIC_BASE || "https://skytok.site");
if (PUBLIC_ORIGIN.protocol !== "https:" || PUBLIC_ORIGIN.username || PUBLIC_ORIGIN.password ||
    PUBLIC_ORIGIN.pathname !== "/" || PUBLIC_ORIGIN.search || PUBLIC_ORIGIN.hash)
  throw new Error("PUBLIC_BASE must be an HTTPS origin");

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
  constructor(dir, privateData = false) {
    this.dir = dir;
    this.privateData = privateData;
    fs.mkdirSync(dir, { recursive: true, mode: privateData ? 0o700 : 0o755 });
  }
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
    const privateFile = this.privateData || /^(beta|tokens|admin)\//.test(key);
    await fsp.mkdir(path.dirname(f), { recursive: true, mode: privateFile ? 0o700 : 0o755 });
    const tmp = `${f}.tmp-${crypto.randomUUID()}`;
    const data = typeof value === "string" ? value
      : value instanceof ArrayBuffer ? Buffer.from(value)
      : ArrayBuffer.isView(value) ? Buffer.from(value.buffer, value.byteOffset, value.byteLength)
      : Buffer.from(await new Response(value).arrayBuffer());
    try {
      await fsp.writeFile(tmp, data, { mode: privateFile ? 0o600 : 0o644, flag: "wx" });
      await fsp.rename(tmp, f);
    } finally {
      await fsp.unlink(tmp).catch(() => {});
    }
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
const BADGES = new DiskKV(path.join(DATA, "badges"), true);
const releasesEnv = {
  RELEASES, ADMIN_TOKEN_SHA256: process.env.ADMIN_TOKEN_SHA256 || "",
  BETA_NONCE_KEY: process.env.BETA_NONCE_KEY || "", BETA_ADMIN_DEVICE_KEYS: process.env.BETA_ADMIN_DEVICE_KEYS || "",
};
// 2.1.61: OWNER_WRITE_TOKEN (the owner's own, /etc/skytok/env) is also a write token everywhere, and the only one that may
// change the badges that open the beta (badges-worker/worker.js).
const ALL_WRITE_TOKENS = [process.env.WRITE_TOKENS || "", process.env.OWNER_WRITE_TOKEN || ""].filter(Boolean).join(",");
const badgesEnv = { BADGES, WRITE_TOKENS: ALL_WRITE_TOKENS, OWNER_WRITE_TOKEN: process.env.OWNER_WRITE_TOKEN || "" };

const releasesWorker = (await import(process.env.RELEASES_WORKER || "../releases-worker/worker.js")).default;
// 1.2.5: scheduled promotes (beta → public at a date the owner picked in the patcher).
const { runSchedule } = await import(process.env.RELEASES_BETA || "../releases-worker/beta.js");
setInterval(() => runSchedule(releasesEnv, PUBLIC_ORIGIN.origin), 30 * 1000).unref();
const badgesWorker = (await import(process.env.BADGES_WORKER || "../badges-worker/worker.js")).default;
if (!process.env.SKYTOK_NO_TIKTOK) (await import("../badges-worker/verify.js")).watchAuthorVideos(badgesEnv);
// 2.1.21: Sky Patcher accounts (login through the SkyTok mod), the product catalog, reviews, Telegram linking.
const ACCOUNTS = new DiskKV(path.join(DATA, "accounts"), true);
badgesEnv.ACCOUNTS = ACCOUNTS;   // 2.1.61: verify.js reads whether an account's Telegram was linked from a verified session
const accountsEnv = { ACCOUNTS, BADGES, WRITE_TOKENS: ALL_WRITE_TOKENS, OWNER_WRITE_TOKEN: process.env.OWNER_WRITE_TOKEN || "" };
const accounts = await import(process.env.ACCOUNTS_MODULE || "./accounts.mjs");
const accountsHooks = {};
accountsEnv.event = (kind, key, text) => event(kind, key, text);   // 19.12: SkyStore submissions → the owner's bot
// 19.12: releases of apps submitted from SkyStore: uploads wait here for a moderator, app-release.py publishes them
accountsEnv.STORE_UPLOADS = path.join(DATA, "store-uploads");
fs.mkdirSync(accountsEnv.STORE_UPLOADS, { recursive: true, mode: 0o700 });
const appRelease = (args, timeout) => new Promise((resolve) => execFileCb("python3",
  ["-I", new URL("./app-release.py", import.meta.url).pathname, ...args],
  { timeout, maxBuffer: 1 << 20, env: { ...process.env, SKYTOK_RELEASES: path.join(DATA, "releases") } },
  (e, out, errOut) => {
    try { resolve(JSON.parse(String(e ? errOut : out).trim().split("\n").pop())); }
    catch { resolve({ error: String(errOut || e?.message || "failed").slice(0, 200) }); }
  }));
accountsEnv.storeInspect = (file) => appRelease(["inspect", file], 60_000);
// an app deleted from SkyStore: its published channels go too (never the built-in ones)
accountsEnv.storePurge = async (app) => {
  if (!/^[a-z0-9-]{1,32}$/.test(app) || ["skytok", "skyclient", "skystore"].includes(app)) return;
  await fsp.rm(path.join(DATA, "releases", "apps", app), { recursive: true, force: true });
};
accountsEnv.storePublish = async (app, channel, file, notes) => {
  let notesFile = null;
  if (notes) { notesFile = path.join(accountsEnv.STORE_UPLOADS, `notes-${crypto.randomBytes(6).toString("hex")}.json`); fs.writeFileSync(notesFile, JSON.stringify(notes), { mode: 0o600 }); }
  try { return await appRelease(["publish", app, channel, file, ...(notesFile ? [notesFile] : [])], 180_000); }
  finally { if (notesFile) fs.rmSync(notesFile, { force: true }); }
};
// 2.1.43: the beta channel goes by the account (supporter / developer / owner, verified), not by tester tokens.
releasesEnv.ACCOUNT_ROLES = true;
setInterval(() => accounts.sweep(accountsEnv).catch((e) => console.error("accounts sweep:", e)), 5 * 60 * 1000).unref();

const isBadgesPath = (p) =>
  p === "/badges.json" || p === "/me.json" || p === "/rec.json" || p === "/rebind.json" || p === "/verify.json" ||
  /^\/verify\/\d{1,30}(\/check|\/tg)?$/.test(p) || /^\/verify\/tg\/[0-9a-f]{20}\/ok$/.test(p) ||
  /^\/(me|sec|rec)\/\d{1,30}$/.test(p) || /^\/rebind\/\d{1,30}(\/ok)?$/.test(p) || /^\/img\/[A-Za-z0-9_-]{1,64}\.png$/.test(p) ||
  /^\/pimg\/[0-9a-f]{24}\.(jpg|png)$/.test(p) || p === "/promo/img" ||
  p === "/config.json" || p === "/promo" || p === "/promo.json" || p === "/promo/redeem" || p === "/grantlog.json" ||
  /^\/promo\/[A-Za-z0-9-]{12,14}\/(revoke|enable|takeback)$/.test(p) || /^\/grantlog\/\d{1,30}$/.test(p);

// ---- static big files straight from disk ----------------------------------------------------------------
const TYPES = { zip: "application/zip", ipa: "application/octet-stream", deb: "application/vnd.debian.binary-package", ttf: "font/ttf", otf: "font/otf" };
function staticFile(p) {
  let m = p.match(/^\/files\/([A-Za-z0-9._-]+\.(zip|ipa|deb|ttf|otf))$/);
  if (m) return { file: RELEASES.file(`files/${m[1]}`), name: m[1], type: TYPES[m[2]] };
  // 1.4.0: apps SkyStore hands out (SkyClient): public feed and files (beta ones go through /beta/apps/…, beta.js).
  m = p.match(/^\/apps\/([a-z0-9-]{1,32})\/files\/([A-Za-z0-9._-]+\.(zip|ipa))$/);
  if (m) return { file: RELEASES.file(`apps/${m[1]}/files/${m[2]}`), name: m[2], type: TYPES[m[3]] };
  m = p.match(/^\/apps\/([a-z0-9-]{1,32})\/releases\.json$/);
  if (m) return { file: RELEASES.file(`apps/${m[1]}/releases.json`), name: "releases.json", type: "application/json; charset=utf-8", json: true, signPath: p };
  // 2.1.64: profile music (tracks, covers) and sticker pictures, from the accounts store (profile.mjs)
  m = p.match(/^\/gimg\/([a-z0-9_-]{1,64})\.png$/);   // 2.1.65: gift pictures (economy.mjs)
  if (m) return { file: ACCOUNTS.file(`gimg/${m[1]}.png`), name: `${m[1]}.png`, type: "image/png", inline: true };
  m = p.match(/^\/(m|cimg)\/([0-9a-f]{24})\.(mp3|jpg|png)$/);
  if (m) return { file: ACCOUNTS.file(`${m[1] === "m" ? "mfiles" : "cimg"}/${m[2]}.${m[3]}`), name: `${m[2]}.${m[3]}`,
    type: { mp3: "audio/mpeg", jpg: "image/jpeg", png: "image/png" }[m[3]], inline: true };
  m = p.match(/^\/pvid\/([0-9a-f]{24}\.mp4)$/);   // 2.1.63: a fake promo code's video
  if (m) return { file: path.join(DATA, "promo-video", m[1]), name: m[1], type: "video/mp4" };
  // 2.1.67 (owner 07.12): nick fonts for supporters; the mod checks each file's SHA-256, so they are never rebuilt
  // 2.1.72 (09.12): lobster, mono, poster, russo (+ nunito, a UI font of the mod), each with its OFL licence beside it
  // 22.12: hand (Caveat); lilita1 (Lilita One) and monocraft are the new files of the mod 2.1.176, the old lilita and
  // minecraft stay byte for byte for the mods that check their hashes
  m = p.match(/^\/fonts\/(googlesans|lilita|lilita1|brawl|minecraft|monocraft|lobster|mono|poster|russo|nunito|hand)\.ttf$/);
  if (m) return { file: path.join(DATA, "fonts", `${m[1]}.ttf`), name: `${m[1]}.ttf`, type: TYPES.ttf, inline: true, long: true };
  m = p.match(/^\/fonts\/(lilita|lilita1|monocraft|lobster|mono|poster|russo|nunito|hand)-OFL\.txt$/);
  if (m) return { file: path.join(DATA, "fonts", `${m[1]}-OFL.txt`), name: `${m[1]}-OFL.txt`, type: "text/plain; charset=utf-8", inline: true };
  m = p.match(/^\/tiktok\/(TikTok-[A-Za-z0-9._-]+\.ipa)$/);
  if (m) return { file: path.join(DATA, "tiktok", m[1]), name: m[1], type: TYPES.ipa };
  return null;
}
async function sendStatic(req, res, s) {
  let st;
  try { st = await fsp.stat(s.file); } catch { return false; }
  if (!st.isFile()) return false;
  // 18.12 (audit P1, SkyStore): an app's public feed is signed like /releases.json (see SIGNED_FEED)
  if (s.signPath && req.method === "GET" && signResponse && st.size <= 4 * 1024 * 1024) {
    const buf = await fsp.readFile(s.file);
    res.writeHead(200, { "content-type": s.type, "cache-control": "no-store", "access-control-allow-origin": "*",
      "content-length": String(buf.length), ...signResponse({ method: "GET", path: s.signPath, status: 200, body: buf }) });
    res.end(buf);
    return true;
  }
  const headers = s.json
    ? { "content-type": s.type, "cache-control": "no-store", "access-control-allow-origin": "*" }
    : {
      "content-type": s.type, "accept-ranges": "bytes",
      "cache-control": s.noCache ? "no-store" : s.long ? "public, max-age=31536000, immutable" : "public, max-age=86400",
      ...(s.inline ? {} : { "content-disposition": `attachment; filename="${s.name}"` }),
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
  if (/\.(ipa|zip|deb)$/.test(s.name)) {
    const t0 = Date.now();
    res.on("close", () => audit({ ip: String(req.headers["cf-connecting-ip"] || ""), m: req.method, p: new URL(req.url, "http://x").pathname,
      s: status, file: s.name, range: req.headers.range || undefined, bytes: end - start + 1, done: res.writableFinished,
      ms: Date.now() - t0, ua: String(req.headers["user-agent"] || "").slice(0, 80) }));
  }
  if (st.size === 0) { res.end(); return true; }
  fs.createReadStream(s.file, { start, end }).on("error", () => res.destroy()).pipe(res);
  return true;
}

// ---- one stable link to the newest Sky Patcher (owner 2026-11-22: «единая ссылка, всегда новая версия») -------
// GET /patcher, /patcher.ipa, /patcher/latest → 302 to /files/SkytokPatcher-<newest>.ipa (never cached, so the
// link always lands on the newest public build; the versioned file itself stays cacheable). /patcher.json → info.
// 1.4.0 (owner 04.12: Sky Patcher → SkyStore): /skystore… too; SkyStore-<v>.ipa wins over SkytokPatcher-<v>.ipa of the
// same version (both are published, the old name for the banner of older builds).
const PATCHER_LINKS = new Set(["/patcher", "/patcher/", "/patcher.ipa", "/patcher/latest", "/patcher/latest.ipa",
  "/skystore", "/skystore/", "/skystore.ipa", "/skystore/latest", "/skystore/latest.ipa"]);
// The agent iOS gives an app's downloads (URLSession): «SkyStore/54 CFNetwork/… Darwin/…» («Skytok%20Patcher/…» before
// 1.4, «SkyStore2/…» when a user renamed the copy they signed). A browser, curl or a download manager has another one.
const APP_AGENT = /^[^\s/]{1,60}\/[0-9.]+ CFNetwork\/[0-9.]+ Darwin\/[0-9.]+$/;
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
  const cf = String(req.headers["cf-connecting-ip"] || "").trim();
  if (isIP(cf)) return cf;
  // 2.1.63 (audit 05.12): X-Forwarded-For is the client's own word; without Cloudflare's header the socket decides.
  return req.socket.remoteAddress || "?";
}
// Token buckets per address and kind: [capacity, refill per second].
// 2.1.99 (owner 09.12: «исправь ошибки „слишком много попыток“», the chat: «пишет слишком много попыток, хотя впн разные
// врубал»): the mod's verification (/verify/<uid>, /check, /tg) and its profile writes (/me/<uid>) took from the address's
// 20 writes a minute, together with the log uploads (/logs). Behind one VPN exit or one mobile network hundreds of
// SkyTok users share the address, so the first comment check already got 429 → «слишком много попыток». Verification
// keeps its own per-account limits (verify.js: tries, spacing, five phones); here it and the profile get a bucket of their
// own, and the logs another, so none of them starves the rest.
const LIMITS = { donate: [120, 2], vstats: [120, 2], write: [20, 20 / 60], api: [240, 4], authfail: [10, 10 / 600], login: [120, 2], tick: [60, 1], mod: [240, 4], logs: [60, 1], music: [140, 3] };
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
    const safePath = String(entry.p || "").split("?")[0].replace(/\/(?=[A-Za-z0-9_-]*[A-Za-z_-])[A-Za-z0-9_-]{16,}(?=\/|$)/g, "/[redacted]");   // 18.12: numeric uids stay readable
    fs.appendFileSync(LOG, JSON.stringify({ t: new Date().toISOString(), ...entry, p: safePath }) + "\n", { mode: 0o600 });
  } catch (e) { console.error("audit:", e.message); }
}
function tooMany(res, seconds, ip) {
  if (ip) noteRefused(ip);
  res.writeHead(429, { "content-type": "application/json", "retry-after": String(seconds), "cache-control": "no-store" });
  res.end(JSON.stringify({ error: "too_many_requests" }));
}

// ---- Node <-> Fetch API ----------------------------------------------------------------------------------
async function toRequest(req, maxBody = 8 * 1024 * 1024, streamBody = false) {
  // The target was validated by the HTTP router. Proxy headers do not define its authority.
  const url = PUBLIC_ORIGIN.origin + req.url;
  const headers = new Headers();
  for (const [k, v] of Object.entries(req.headers)) if (v !== undefined) headers.set(k, Array.isArray(v) ? v.join(", ") : v);
  const init = { method: req.method, headers };
  if (req.method !== "GET" && req.method !== "HEAD") {
    if (streamBody) {
      init.duplex = "half";
      init.body = Readable.toWeb(req, { strategy: { highWaterMark: 64 * 1024, size: (chunk) => chunk.byteLength } });
      return new Request(url, init);
    }
    const chunks = [];
    let size = 0;
    for await (const c of req) { size += c.length; if (size > maxBody) throw Object.assign(new Error("too large"), { status: 413 }); chunks.push(c); }
    init.body = Buffer.concat(chunks);
  }
  return new Request(url, init);
}
// 2.1.63 (audit 05.12, NEW-4; the mod's request): the answers that steer the mod's interface — /config.json (texts, flags),
// /verify.json (the video and the code the mod comments with) and /promo/redeem (a fake code's full-screen text,
// picture, video) — carry x-skytok-sig: base64 DER ECDSA-P256/SHA-256 over the body bytes, made with a key only this
// server has (/etc/skytok/response-sign.pem). The mod takes them only with a good signature (public key in its code).
let signResponse = null;
try { signResponse = responseSigner(fs.readFileSync(process.env.RESPONSE_SIGN_KEY || "/etc/skytok/response-sign.pem")); }
catch { console.error("response signing unavailable"); }
const SIGNED = new Set(["/config.json", "/verify.json", "/promo/redeem", "/store/config.json"]);
const { isSignedEconomy } = await import("./economy.mjs");   // 2.1.65: balances, quests, gifts, market
// 18.12 (audit P1, SkyStore): release feeds are signed too, so SkyStore takes a mod package's SHA-256 only from a feed the
// server signed. Not fail-closed like SIGNED: without the key the feeds go unsigned (SkyStore then says so) instead of 503.
const SIGNED_FEED = /^\/(?:beta\/)?(?:releases\.json|apps\/[a-z0-9-]{1,32}\/releases\.json)$/;
async function sendResponse(res, response, method, p) {
  const feed = p && signResponse && response.ok && method === "GET" && SIGNED_FEED.test(p);
  if (p && (feed || SIGNED.has(p) || isSignedEconomy(p)) && response.body && (signResponse || response.ok)) {
    if (!signResponse) {
      void response.body.cancel().catch(() => {});
      res.writeHead(503, { "content-type": "application/json; charset=utf-8", "cache-control": "private, no-store" });
      res.end(method === "HEAD" ? undefined : JSON.stringify({ error: "signing_unavailable" }));
      return;
    }
    const buf = Buffer.from(await response.arrayBuffer());
    const headers = {};
    response.headers.forEach((v, k) => { headers[k] = v; });
    Object.assign(headers, signResponse({method,path:p,status:response.status,body:buf}));
    headers["content-length"] = String(buf.length);
    delete headers["content-encoding"];
    res.writeHead(response.status, headers);
    res.end(method === "HEAD" ? undefined : buf);
    return;
  }
  const headers = {};
  response.headers.forEach((v, k) => { headers[k] = v; });
  const body = response.body;
  if (body && body.expectedLength !== undefined) headers["content-length"] = String(body.expectedLength);
  res.writeHead(response.status, headers);
  if (!body || method === "HEAD") { res.end(); return; }
  Readable.fromWeb(body).on("error", () => res.destroy()).pipe(res);
}

const SITE_DIR = path.join(path.dirname(new URL(import.meta.url).pathname), "site");
const SITE_FILES = new Map([
  ["/site/index.html", "text/html; charset=utf-8"],
  ["/site/style.css", "text/css; charset=utf-8"],
  ["/site/donate.css", "text/css; charset=utf-8"],   // 19.12: the /donate page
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
// only (no public read). ≤ 20 a day per install, ≤ 2000 a day in all; crashes apart: …-crash.json.gz, ≤ 10 and ≤ 500. 204 taken · 400 bad · 413 too large · 429 limit.
// Goes away with the mod's switch once the crashes are fixed (owner).
const LOGS_IN = path.join(DATA, "logs-in");
// 2.1.63 (own audit): the install id is the client's own word, so one address could fill the whole day's allowance of
// reports with made-up ids and nothing real got in. Each address also has a day's cap.
const perDay = new Map();   // `${kind}|${ip}|${day}` -> count
const tiktokStreams = new Map();   // address → TikTok IPA downloads running now
function dailyCap(kind, ip, max) {
  const day = new Date().toISOString().slice(0, 10);
  const k = `${kind}|${ip}|${day}`;
  const n = (perDay.get(k) || 0) + 1;
  if (perDay.size > 50000) for (const key of perDay.keys()) if (!key.endsWith(day)) perDay.delete(key);
  perDay.set(k, n);
  return n <= max;
}
const LOGS_MAX = 64 * 1024, LOGS_PER_INSTALL = 20, LOGS_PER_DAY = 2000, LOGS_KEEP_DAYS = 14;
let logsPruned = "";
async function takeLog(req, res, ip, local) {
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
  body = sanitizeDiagnostic(body);
  if (!body) return reply(400, { error: "bad_body" });
  // 2.1.66 (owner 06.12: «посмотри все логи, почисти не нужные»): mods before 2.1.77 send ~3000 a day of two harmless
  // UI notes that used up the day's 2000; they are answered as taken and not kept (2.1.77 no longer sends them).
  const note = String(body.text || "");
  if (!body.app && /^\d+(\.\d+){1,3}$/.test(String(body.ver || "")) && cmpVer(String(body.ver), "2.1.77") < 0 &&
      (note.startsWith("ui overlap") || (note.startsWith("touches not handled") && note.includes(" in AWEMask")))) return reply(204);
  const crash = body.kind === "crash";   // crashes: a cap and a reserve of their own
  if (!local && !dailyCap(crash ? "crashes" : "logs", ip, crash ? 40 : 60)) return reply(429, { error: "limit" });   // after the filter: junk does not count
  const day = new Date().toISOString().slice(0, 10);
  const dir = path.join(LOGS_IN, day);
  await fsp.mkdir(dir, { recursive: true, mode: 0o700 });
  const names = await fsp.readdir(dir);
  if (!reportRoom(names, body.install, body.kind, { perInstall: LOGS_PER_INSTALL, perDay: LOGS_PER_DAY })) return reply(429, { error: "limit" });
  const gz = zlib.gzipSync(JSON.stringify(body));
  await fsp.writeFile(path.join(dir, `${body.install}-${Date.now()}${crash ? "-crash" : ""}.json.gz`), gz, { mode: 0o600 });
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
// merging the same key over 10 minutes. Here: guessing of tokens (news only since 2.1.63),
// bursts of «too many requests», crash/hang reports, SkyStore sign-ins and new accounts, disk space, the start itself.
const EVENTS = path.join(LOG_DIR, "events.jsonl");
function event(kind, key, text, photo, log) {
  try {
    const st = fs.statSync(EVENTS, { throwIfNoEntry: false });
    if (st && st.size > 5 * 1024 * 1024) fs.renameSync(EVENTS, EVENTS + ".1");
    fs.appendFileSync(EVENTS, JSON.stringify({ t: Date.now(), kind, key, text, ...(photo ? { photo } : {}), ...(log ? { log } : {}) }) + "\n", { mode: 0o600 });
  } catch (e) { console.error("event:", e.message); }
}
const plural = (n, one, few, many) => {
  const a = n % 10, b = n % 100;
  return `${n} ${a === 1 && b !== 11 ? one : a >= 2 && a <= 4 && (b < 12 || b > 14) ? few : many}`;
};

// 2.1.63 (audit 04.12, DoS 2): the list of «known devices» is gone. Any answer with a random x-skytok-key used to add an
// entry for 60 days (memory and disk without a bound), and it only served the lockout below, which is gone too.
try { fs.rmSync(path.join(LOG_DIR, "known-devices.json"), { force: true }); } catch {}
const sha = (x) => crypto.createHash("sha256").update(String(x)).digest("hex").slice(0, 32);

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
    // 2.1.63 (audit DoS 1; owner 05.12: «часто пишет „слишком много попыток“»): news only. It used to close sign-in for
    // every new device, so 25 refusals from anyone (a stale token is enough) locked everybody out. The per-address
    // authfail bucket still stops one address that guesses.
    event("attack", "attack", `Подбор токенов (${areas}): ${plural(fails.length, "неверная попытка", "неверные попытки", "неверных попыток")} за четверть часа ` +
      `${ips > 1 ? `с ${plural(ips, "адреса", "адресов", "адресов")}` : "с одного адреса"}.`);
  }
}
setInterval(() => {
  if (!attack) return;
  const now = Date.now();
  if (fails.length && now - fails[fails.length - 1].t < ATTACK_WINDOW) return;
  const mins = Math.round((now - attack.since) / 60_000);
  event("attack", "attack-end", `Подбор прекратился (длился ${plural(mins, "минуту", "минуты", "минут")}).`);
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
// 2.1.68 (owner 07.12: «после баг репорта вместе с ним уходят автоматически на сервер все логи»): "log" = the mod's whole
// journal, gzip, base64, ≤ 2 MB packed; kept next to the report as <name>.log.gz and handed to the owner by the bot.
const BUG_LOG_MAX = 2 * 1024 * 1024, BUG_LOG_UNPACKED = 32 * 1024 * 1024;
const BUG_MAX = 5800 * 1024, BUG_PER_INSTALL = 5, BUG_PER_DAY = 300;
// 2.1.63 (audit 05.12, NEW-2): at most 150 MB of reports a day, and days older than 45 go.
const BUG_BYTES_PER_DAY = 150 * 1024 * 1024, BUG_KEEP_DAYS = 45;
let bugsPruned = "";
async function takeBug(req, res) {
  const reply = (status, obj) => { res.writeHead(status, { "content-type": "application/json", "cache-control": "no-store" }); res.end(obj ? JSON.stringify(obj) : undefined); };
  const chunks = [];
  let size = 0;
  for await (const c of req) { size += c.length; if (size > BUG_MAX) return reply(413, { error: "too_large" }); chunks.push(c); }
  let b;
  try { b = JSON.parse(Buffer.concat(chunks).toString("utf8")); } catch { return reply(400, { error: "bad_body" }); }
  const install = String(b?.install || "");
  const text = safeDiagnosticText(b?.text, 2000).trim();
  if (!/^[A-Za-z0-9-]{8,64}$/.test(install) || !text) return reply(400, { error: "bad_body" });
  let photo = null;
  if (b.photo) {
    try { photo = Buffer.from(String(b.photo), "base64"); } catch { photo = null; }
    if (!photo || photo.length > 1536 * 1024 || photo[0] !== 0xff || photo[1] !== 0xd8) return reply(400, { error: "bad_photo" });
  }
  let log = null;
  if (b.log) {
    try { log = Buffer.from(String(b.log), "base64"); } catch { log = null; }
    if (!log || log.length > BUG_LOG_MAX || log[0] !== 0x1f || log[1] !== 0x8b) return reply(400, { error: "bad_log" });
    // audit 07.12: a small gzip can unpack into gigabytes; it must unpack, and into no more than BUG_LOG_UNPACKED
    try {
      const plain = zlib.gunzipSync(log, { maxOutputLength: BUG_LOG_UNPACKED }).toString("utf8");
      log = zlib.gzipSync(safeDiagnosticText(plain));
    } catch { return reply(400, { error: "bad_log" }); }
  }
  const day = new Date().toISOString().slice(0, 10);
  const dir = path.join(BUGS, day);
  await fsp.mkdir(dir, { recursive: true, mode: 0o700 });
  const names = (await fsp.readdir(dir)).filter((n) => n.endsWith(".json"));
  if (names.length >= BUG_PER_DAY || names.filter((n) => n.startsWith(install + "-")).length >= BUG_PER_INSTALL) return reply(429, { error: "limit" });
  let used = 0;
  for (const n of await fsp.readdir(dir)) used += (await fsp.stat(path.join(dir, n)).catch(() => ({ size: 0 }))).size;
  if (used + Buffer.byteLength(text) + (photo ? photo.length : 0) + (log ? log.length : 0) > BUG_BYTES_PER_DAY) return reply(429, { error: "limit" });
  if (bugsPruned !== day) {
    bugsPruned = day;
    const cut = new Date(Date.now() - BUG_KEEP_DAYS * 86400_000).toISOString().slice(0, 10);
    for (const d of await fsp.readdir(BUGS)) if (/^\d{4}-\d{2}-\d{2}$/.test(d) && d < cut) await fsp.rm(path.join(BUGS, d), { recursive: true, force: true });
  }
  const base = path.join(dir, `${install}-${Date.now()}`);
  const clean = (x, n) => String(x ?? "").replace(/[\u0000-\u001f<>]/g, "").slice(0, n);
  const rec = { install, uid: clean(b.uid, 30), ver: clean(b.ver, 16), build: clean(b.build, 8), text, at: new Date().toISOString(), photo: !!photo, log: !!log };
  await fsp.writeFile(base + ".json", JSON.stringify(rec), { mode: 0o600 });
  if (photo) await fsp.writeFile(base + ".jpg", photo, { mode: 0o600 });
  if (log) await fsp.writeFile(base + ".log.gz", log, { mode: 0o600 });
  event("bug", `bug:${path.basename(base)}`, `Баг-репорт${rec.ver ? ` (SkyTok ${rec.ver}${rec.build ? ` (${rec.build})` : ""})` : ""}${rec.uid ? `, uid ${rec.uid}` : ""}:\n${text}`,
        photo ? base + ".jpg" : undefined, log ? base + ".log.gz" : undefined);
  return reply(204);
}

// ---- 2.1.63 (owner 05.12: «на фейк-промо видео со звуком ставить»): POST /promo/video, admins (a badge server write
// token), body = the MP4 itself (≤ 30 MB) → {url: "https://skytok.site/pvid/<sha>.mp4"}; GET /pvid/<name> streams it
// with Range (the player needs it). promo.js takes {fake: {kind: "video", video: <url>, text?}}.
const PVID = path.join(DATA, "promo-video");
const VIDEO_MAX = 30 * 1024 * 1024;
function writeTokenOK(req) {
  const given = Buffer.from(String(req.headers.authorization || "").replace(/^Bearer\s+/i, "").trim());
  if (!given.length) return false;
  return ALL_WRITE_TOKENS.split(",").map((t) => Buffer.from(t.trim())).some((t) => t.length === given.length && crypto.timingSafeEqual(t, given));
}
async function takeVideo(req, res) {
  const reply = (status, obj) => { res.writeHead(status, { "content-type": "application/json", "cache-control": "no-store" }); res.end(JSON.stringify(obj)); };
  if (!writeTokenOK(req)) { req.resume(); return reply(401, { error: "bad token" }); }
  const chunks = [];
  let size = 0;
  for await (const c of req) { size += c.length; if (size > VIDEO_MAX) return reply(413, { error: "too large" }); chunks.push(c); }
  const buf = Buffer.concat(chunks);
  if (buf.length < 16 || buf.toString("latin1", 4, 8) !== "ftyp") return reply(400, { error: "not an mp4" });
  const name = crypto.createHash("sha256").update(buf).digest("hex").slice(0, 24) + ".mp4";
  await fsp.mkdir(PVID, { recursive: true });
  await fsp.writeFile(path.join(PVID, name), buf);
  return reply(200, { url: `https://skytok.site/pvid/${name}` });
}

// /vmusic.json: read from /etc/skytok/vmusic.env at most once a minute
let vmusicCache = null, vmusicAt = 0;
function vmusicConfig() {
  if (Date.now() - vmusicAt < 60000) return vmusicCache;
  vmusicAt = Date.now();
  try {
    const env = {};
    for (const line of fs.readFileSync("/etc/skytok/vmusic.env", "utf8").split("\n")) {
      const m = /^([A-Z_]+)=(.*)$/.exec(line.trim());
      if (m) env[m[1]] = m[2].trim();
    }
    vmusicCache = /^https:\/\/[a-z0-9.-]+(\/[A-Za-z0-9._\/-]*)?$/.test(env.VMUSIC_BASE || "") && /^[A-Za-z0-9_-]{8,128}$/.test(env.VMUSIC_KEY || "")
      ? { base: env.VMUSIC_BASE.replace(/\/+$/, ""), key: env.VMUSIC_KEY, v: 1 } : null;
  } catch { vmusicCache = null; }
  return vmusicCache;
}

const musicProxy = createMusicProxy({ origin: PUBLIC_ORIGIN.origin, config: vmusicConfig });

// 18.12 (owner, Saved 331124): YooMoney donations → Supporter by themselves (donate.mjs). Off until the owner puts
// YOOMONEY_WALLET, YOOMONEY_SECRET and DONATE_AUTO=1 into /etc/skytok/env; /donate.json then says auto: true.
// 20.12 SkyID part 7: rights go to recipient_sky_id (skyid is made below; these run only on requests)
const donate = createDonate({ dir: path.join(DATA, "donate"), origin: PUBLIC_ORIGIN.origin, BADGES, event,
  sky: { skyOf: (uid) => skyid.skyOfTikTok(uid), grant: (...a) => skyid.grantRight(...a), revoke: (...a) => skyid.revokeRight(...a) } });
setInterval(() => donate.sweep().catch((e) => console.error("donate sweep:", e.message)), 5 * 60 * 1000).unref();

// 20.12 SkyID: one account for the mod, the site (/id) and SkyStore (skyid.mjs, skyid-http.mjs). The «SkyID» badge on a
// linked TikTok is written like any granted badge, in the badge server's queue.
const { serialized: badgesQueue } = await import(process.env.BADGES_WORKER || "../badges-worker/worker.js");
const skyidBadge = (give) => async (uid, id) => badgesQueue(async () => {
  const doc = JSON.parse((await BADGES.get("badges")) || "{}");
  const e = doc[uid] && typeof doc[uid] === "object" ? doc[uid] : {};
  e.badges = Array.isArray(e.badges) ? e.badges : [];
  const has = e.badges.includes(id);
  if (give === has) return false;   // SkyID then does not count the badge as its own (skyid.mjs showRight)
  e.badges = give ? [...e.badges, id] : e.badges.filter((b) => b !== id);
  if (give) { e.grants = e.grants && typeof e.grants === "object" ? e.grants : {}; e.grants[id] = { by: "skyid", byName: "SkyID", at: Math.floor(Date.now() / 1000) }; }
  doc[uid] = e;
  await writeBadgesDoc({ BADGES }, doc);
  return true;
});
// many TikToks at once (skyid.mjs badgeRegistered): one write, one backup
const skyidBadgeAll = (uids, id) => badgesQueue(async () => {
  const doc = JSON.parse((await BADGES.get("badges")) || "{}"), at = Math.floor(Date.now() / 1000);
  let given = 0;
  for (const uid of uids) {
    const e = doc[uid] && typeof doc[uid] === "object" ? doc[uid] : {};
    e.badges = Array.isArray(e.badges) ? e.badges : [];
    if (e.badges.includes(id)) continue;
    e.badges.push(id);
    e.grants = e.grants && typeof e.grants === "object" ? e.grants : {};
    e.grants[id] = { by: "skyid", byName: "SkyID", at };
    doc[uid] = e;
    given++;
  }
  if (given) await writeBadgesDoc({ BADGES }, doc);
  return given;
});
// 22.12 (owner: «сделай как в маргите все системы айди»): a badge the owner gave a SkyID is on all its TikToks, and a
// TikTok linked later gets it too (the grant record is copied, so it still reads «Выдал @…»)
async function skyidLinked(sky, uid) {
  const uids = (await skyid.tiktoks(sky)).map((t) => t.uid);
  return badgesQueue(async () => {
    let log = {};
    try { log = JSON.parse((await BADGES.get("grantlog")) || "{}"); } catch {}
    const doc = JSON.parse((await BADGES.get("badges")) || "{}");
    const give = ownerGiven({ badges: doc, log }, uids, uid);
    if (!give.size) return 0;
    const e = doc[uid] && typeof doc[uid] === "object" ? doc[uid] : {};
    e.badges = Array.isArray(e.badges) ? e.badges : [];
    e.grants = e.grants && typeof e.grants === "object" ? e.grants : {};
    for (const [b, g] of give) { e.badges.push(b); e.grants[b] = { ...g, at: g.at || Math.floor(Date.now() / 1000), via: "skyid" }; }
    doc[uid] = e;
    await writeBadgesDoc({ BADGES }, doc);
    return give.size;
  });
}
// 20.12 (owner: «под адресом id.skytok.site»): SKYID_HOST in /etc/skytok/env moves the site there; skytok.site/id pages
// redirect to it with the path and query. The API (/skyid/*) and the link URL the mod opens stay on skytok.site.
const SKYID_HOST = /^[a-z0-9.-]{3,100}$/.test(process.env.SKYID_HOST || "") ? process.env.SKYID_HOST : "";
const skyid = createSkyID({ dir: path.join(DATA, "skyid"), origin: PUBLIC_ORIGIN.origin, site: SKYID_HOST ? `https://${SKYID_HOST}` : PUBLIC_ORIGIN.origin, bot: process.env.TELEGRAM_BOT_USERNAME || "SkyTok_Robot",
  modVerified: (uid, token) => accounts.modVerified(accountsEnv, uid, token), badge: { give: skyidBadge(true), take: skyidBadge(false), giveAll: skyidBadgeAll }, event,
  linked: (sky, uid) => skyidLinked(sky, uid) });
skyid.badgeRegistered().then((n) => { if (n) console.log(`skyid: the badge given to ${n} TikToks of registered SkyIDs`); }, (e) => console.error("skyid badges:", e.message));
const SKYID_SITE = { "id.html": "text/html; charset=utf-8", "privacy.html": "text/html; charset=utf-8", "about.html": "text/html; charset=utf-8", "terms.html": "text/html; charset=utf-8", "id.css": "text/css; charset=utf-8", "id.js": "text/javascript; charset=utf-8", "sky.svg": "image/svg+xml",
  "nunito-lat.woff2": "font/woff2", "nunito-cyr.woff2": "font/woff2", "jakarta-lat.woff2": "font/woff2" };
// 20.12 (owner: «перенос значков на другой аккаунт… и разработчикам»): «Значки и награды» with the transfer, and apps
// of developers (OAuth). Badge pictures for the site: site/id/badge/<id>.png (the mod's art, docs/badges/art).
const SKYID_ART = new Set((() => { try { return fs.readdirSync(path.join(SITE_DIR, "id", "badge")); } catch { return []; } })()
  .filter((n) => /^[a-z0-9_]{1,40}\.png$/.test(n)).map((n) => n.slice(0, -4)));
const skyidCollection = createCollection({ queue: badgesQueue, kv: BADGES, writeBadges: writeBadgesDoc, art: SKYID_ART,
  tiktoks: (sky) => skyid.tiktoks(sky) });
const skyidOAuth = createOAuth({ dir: path.join(DATA, "skyid", "oauth"), sky: skyid, awards: (sky) => skyidCollection.view(sky),
  site: SKYID_HOST ? `https://${SKYID_HOST}` : PUBLIC_ORIGIN.origin });
setInterval(() => skyidOAuth.sweep().catch((e) => console.error("skyid oauth sweep:", e.message)), 3600 * 1000).unref();
const skyidRoute = createSkyIDRoutes(skyid, {
  site: async (name) => {
    const type = SKYID_SITE[name] || (/^(?:badge\/[a-z0-9_]{1,40}|app\/(?:skystore|skytok|skyclient))\.png$/.test(name) ? "image/png" : null);
    if (!type) return null;
    try { return { buf: await fsp.readFile(path.join(SITE_DIR, "id", name)), type }; } catch { return null; }
  },
  // the site previews the fonts as the mod 2.1.176 draws them (its own files of lilita and minecraft are new)
  font: async (id) => { try { return await fsp.readFile(path.join(DATA, "fonts", `${{ lilita: "lilita1", minecraft: "monocraft" }[id] || id}.ttf`)); } catch { return null; } },
  writeTokenOK, audit: (r) => audit(r), donate, collection: skyidCollection, oauth: skyidOAuth });
// 18.12 (owner, Saved 330792): the shared history of a post's public counters (vstats.mjs).
const vstats = createVstats({ dir: path.join(DATA, "vstats") });
setInterval(() => vstats.prune().catch((e) => console.error("vstats prune:", e.message)), 24 * 3600 * 1000).unref();
// 23.12: a ready copy of the other mod's badge list (peer-badges.mjs); the address is in the service's own settings
const peerBadges = createPeerBadges({ dir: path.join(DATA, "peer"), url: process.env.PEER_BADGES_URL || "" });
peerBadges.start();
async function vstatsRoute(req, res, p, ip) {
  const reply = (status, obj) => {
    res.writeHead(status, { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", "access-control-allow-origin": "*" });
    res.end(req.method === "HEAD" ? undefined : JSON.stringify(obj));
  };
  if (p === "/vstats" && req.method === "POST") {
    const raw = await readSmall(req, 16384);
    if (raw === null) return reply(413, { ok: false, error: "too_large" });
    let b = null;
    try { b = JSON.parse(raw); } catch {}
    const r = await vstats.take(b, ip);
    return reply(r.status, r.body);
  }
  const m = /^\/vstats\/([^/]{1,40})$/.exec(p);
  if (m && (req.method === "GET" || req.method === "HEAD")) { const r = await vstats.get(m[1]); return reply(r.status, r.body); }
  return reply(404, { error: "not_found" });
}
async function readSmall(req, max) {
  const chunks = [];
  let size = 0;
  for await (const c of req) { size += c.length; if (size > max) return null; chunks.push(c); }
  return Buffer.concat(chunks).toString("utf8");
}
async function donateRoute(req, res, p, ip, local) {
  const reply = (status, obj, type = "application/json; charset=utf-8") => {
    const site = { ...SITE_HEADERS, "content-security-policy": SITE_HEADERS["content-security-policy"].replace("form-action 'none'", "form-action 'self' https://yoomoney.ru https://*.yoomoney.ru") };
    res.writeHead(status, { ...(type.startsWith("application/json") ? { "access-control-allow-origin": "*" } : site), "content-type": type, "cache-control": "no-store" });
    res.end(req.method === "HEAD" ? undefined : typeof obj === "string" ? obj : JSON.stringify(obj));
  };
  const get = req.method === "GET" || req.method === "HEAD";
  if (p === "/donate.json" && get) return reply(200, donate.publicConfig());
  if (p === "/donate/status" && get) {
    const r = await donate.status(new URL(req.url, "http://x").searchParams.get("uid") || "");
    return reply(r.status, r.body);
  }
  // 22.12: the donation pages in ru/uk/be/en, as the site (?lang= or Accept-Language)
  const dlang = () => donate.langOf(new URL(req.url, "http://x").searchParams.get("lang"), req.headers["accept-language"]);
  if (p === "/donate/done" && get) return reply(200, donate.donePage(dlang()), "text/html; charset=utf-8");
  // 19.12: «пожертвовать любую сумму» with a SkyTok ID (the channel's and the mod's link)
  if ((p === "/donate" || p === "/donate/") && get)
    return reply(200, donate.anyPage({ uid: new URL(req.url, "http://x").searchParams.get("uid") || "", fromLink: true, lang: dlang() }), "text/html; charset=utf-8");
  if (p === "/donate/go" && req.method === "POST") {
    const raw = await readSmall(req, 4096);
    const form = new URLSearchParams(raw ?? "");
    const r = await donate.go(form, donate.langOf(form.get("lang"), req.headers["accept-language"]));
    audit({ ip, m: "POST", p, s: r.redirect ? 303 : r.status });
    if (r.redirect) { res.writeHead(303, { location: r.redirect, "cache-control": "no-store" }); return res.end(); }
    return reply(r.status, r.page, "text/html; charset=utf-8");
  }
  const pay = /^\/donate\/pay\/(sd[0-9a-f]{20})$/.exec(p);
  if (pay && get) {
    const html = await donate.payPage(pay[1], dlang());
    return html ? reply(200, html, "text/html; charset=utf-8") : reply(404, "not found", "text/plain; charset=utf-8");
  }
  if (p === "/donate/order" && req.method === "POST") {
    const raw = await readSmall(req, 4096);
    let b = null;
    try { b = JSON.parse(raw ?? ""); } catch {}
    if (!b || typeof b !== "object") return reply(400, { ok: false, error: "bad_body" });
    const r = await donate.order(b.uid);
    audit({ ip, m: "POST", p, s: r.status, why: r.body.error });
    return reply(r.status, r.body);
  }
  if (p === "/donate/yoomoney" && req.method === "POST") {
    const raw = await readSmall(req, 16384);
    const code = raw === null ? 413 : await donate.notify(new URLSearchParams(raw));
    audit({ ip, m: "POST", p, s: code });
    if (code === 403) event("donate", "donate:badsig", "⚠️ ЮMoney: уведомление с неверной подписью отклонено (проверь секрет в /etc/skytok/env)");
    return reply(code, code === 200 ? { ok: true } : { ok: false });
  }
  if (p === "/donate/admin/stats" && get) {
    if (!local || !writeTokenOK(req)) return reply(401, { error: "bad token" });
    return reply(200, await donate.stats());
  }
  if (p === "/donate/admin/manual" && req.method === "POST") {
    if (!local || !writeTokenOK(req)) { req.resume(); return reply(401, { error: "bad token" }); }
    let b = null;
    try { b = JSON.parse((await readSmall(req, 4096)) ?? ""); } catch {}
    const r = await donate.manual(b);
    return reply(r.status, r.body);
  }
  return reply(404, { error: "not_found" });
}

// ---- 21.12 admin devices (admin-device.mjs) -------------------------------------------------------------------------
const OWNER_WRITE = process.env.OWNER_WRITE_TOKEN || "";
const ADMIN_DEVICE_ONLY = process.env.ADMIN_DEVICE_ONLY === "1";
const adminDevices = createAdminDevices({ dir: path.join(DATA, "admin"),
  ownerUid: async () => { try { return String(JSON.parse((await BADGES.get("badges")) || "{}")._owner || ""); } catch { return ""; } },
  verified: (uid, token) => accounts.modVerified(accountsEnv, uid, token),
  tell: (key, text) => event("admin", key, text) });
// → null when answered here, or the request to go on with (its body put back; signed and approved: the owner's token)
async function adminGate(req, res, p, ip, local) {
  const reply = (status, obj) => { res.writeHead(status, { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" }); res.end(JSON.stringify(obj)); return null; };
  const max = p === "/promo/video" ? VIDEO_MAX + 1024 : 8 * 1024 * 1024;
  const chunks = [];
  let size = 0;
  for await (const c of req) { size += c.length; if (size > max) return reply(413, { error: "too large" }); chunks.push(c); }
  const body = Buffer.concat(chunks);
  const json = () => { try { return JSON.parse(body.toString("utf8") || "{}") || {}; } catch { return {}; } };
  const refused = (r) => { if (!local) { take("authfail", ip); noteAuthFail(ip, p); } audit({ ip, m: req.method, p, s: r.status, why: "admin " + r.body.error }); return reply(r.status, r.body); };
  // the bot (this machine, write token): the list and striking one off
  if (local && writeTokenOK(req) && !req.headers["x-skytok-admin-device"]) {
    if (p === "/mod/admin/devices.json" && req.method === "GET") return reply(200, { devices: await adminDevices.list() });
    const fm = /^\/mod\/admin\/devices\/([0-9a-f]{24})$/.exec(p);
    if (fm && req.method === "DELETE") { const r = await adminDevices.forget(fm[1], "из бота"); return reply(r.status, r.body); }
  }
  if (p === "/mod/admin/device" && req.method === "POST") {
    const r = await adminDevices.register(json(), req.headers["x-skytok-verify"]);
    audit({ ip, m: "POST", p, s: r.status, why: "admin device " + (r.body.state || r.body.error) });
    return r.status === 403 ? refused(r) : reply(r.status, r.body);
  }
  if (!req.headers["x-skytok-admin-device"]) return reply(p.startsWith("/mod/admin/") ? 404 : 400, { error: "not_found" });
  const c = await adminDevices.check(req.headers, req.method, req.url, body);
  if (c.error) return refused(c.error);
  if (p === "/mod/admin/confirm" && req.method === "POST") {
    const r = await adminDevices.confirm(c.device, json().code);
    audit({ ip, m: "POST", p, s: r.status, why: "admin confirm " + (r.body.state || r.body.error) });
    return r.status === 403 ? refused(r) : reply(r.status, r.body);
  }
  if (!c.approved) return refused({ status: 403, body: { error: "device" } });
  if (p === "/mod/admin/devices" && req.method === "GET") return reply(200, { devices: await adminDevices.list(c.device) });
  if (p === "/mod/admin/forget" && req.method === "POST") { const r = await adminDevices.forget(String(json().which || ""), `с «${c.name}»`); return reply(r.status, r.body); }
  // 22.12 (owner, Saved 335645): the admin finds a person by SkyID, TikTok @handle or UID to give badges by SkyID
  if (p === "/mod/admin/skyid/lookup" && req.method === "POST") {
    const card = await skyid.adminLookup(json().q);
    audit({ ip, m: "POST", p, s: card ? 200 : 404, why: "admin lookup " + c.device.slice(0, 6) });
    return card ? reply(200, card) : reply(404, { error: "not_found" });
  }
  if (p.startsWith("/mod/admin/")) return reply(404, { error: "not_found" });
  if (!OWNER_WRITE) return reply(503, { error: "no_owner_token" });
  // the request goes on as the owner's: his token put in, the device headers taken out, the body given back
  const next = Readable.from(body.length ? [body] : []);
  const headers = { ...req.headers, authorization: "Bearer " + OWNER_WRITE };
  for (const h of Object.keys(headers)) if (h.startsWith("x-skytok-admin-")) delete headers[h];
  Object.assign(next, { headers, method: req.method, url: req.url, socket: req.socket, httpVersion: req.httpVersion, rawHeaders: [] });
  audit({ ip, m: req.method, p, s: 0, why: "admin device " + c.device.slice(0, 6) });
  return next;
}

const server = http.createServer(async (req, res) => {
  const ip = clientIP(req);
  const write = req.method !== "GET" && req.method !== "HEAD" && req.method !== "OPTIONS";
  let local = false;
  let p = "/";
  try {
    p = new URL(req.url, "http://x").pathname;
    // 2.1.63 (audit BUG #2): «//beta/admin/…» parsed with «beta» as the host, so p skipped the /beta/ branch and its
    // header cleanup while the workers got the raw target. Only a plain origin-form target is taken: it must start with
    // one «/» and be exactly the path the router sees (no «//», «\\», dot segments or anything a parser could rewrite).
    const raw = String(req.url || "").split("?")[0];
    if (!raw.startsWith("/") || raw.startsWith("//") || raw.includes("\\") || raw !== p) {
      audit({ ip, m: req.method, p: raw.slice(0, 120), s: 400, why: "target" });
      res.writeHead(400, { "content-type": "text/plain", "cache-control": "no-store" });
      res.end("bad request");
      return;
    }
    if (SKYID_HOST) {
      const host = String(req.headers.host || "").toLowerCase().replace(/:\d+$/, "");
      const page = /^\/(?:|authorize|about|terms|privacy|link\/[a-z0-9]{16})$/;
      // 22.12: Search Console ownership of the SkyID site (Google brand verification of the sign-in); keep the file
      if (host === SKYID_HOST && (req.method === "GET" || req.method === "HEAD") && /^\/google[0-9a-f]{16}\.html$/.test(p)) {
        let body = null;
        try { body = fs.readFileSync(path.join(SITE_DIR, "id", p.slice(1))); } catch {}
        res.writeHead(body ? 200 : 404, { "content-type": "text/html; charset=utf-8", "cache-control": "no-store" });
        res.end(req.method === "HEAD" ? undefined : body || "not found"); return;
      }
      if (host === SKYID_HOST && page.test(p)) p = "/id" + p;
      else if (host !== SKYID_HOST && (req.method === "GET" || req.method === "HEAD") && (p === "/id" || page.test(p.slice(3)) && p.startsWith("/id/"))) {
        const rest = p === "/id" ? "/" : p.slice(3);
        res.writeHead(302, { location: `https://${SKYID_HOST}${rest}${new URL(req.url, "http://x").search}`, "cache-control": "no-store" });
        res.end(); return;
      }
    }
    // The account role headers are set by this server only (the /beta/ branch below), never taken from a client.
    for (const h of Object.keys(req.headers)) if (h.startsWith("x-skytok-account-")) delete req.headers[h];
    // 2.1.19 (owner: «сделай сайт инфо на skytok.site: кнопка скачать новейший патчер, тгк, гит»): the domain root is a
    // small static page (server/vps/site). Only these four files are served from there; every API path stays as it was.
    if ((req.method === "GET" || req.method === "HEAD") && (p === "/" || SITE_FILES.has(p))) {
      await sendSite(req, res, p === "/" ? "/site/index.html" : p);
      return;
    }
    // Signed mutations must never perform side effects if their successful response cannot be signed.
    if (!signResponse && (SIGNED.has(p) || isSignedEconomy(p))) {
      res.writeHead(503, { "content-type": "application/json; charset=utf-8", "cache-control": "private, no-store" });
      res.end(req.method === "HEAD" ? undefined : JSON.stringify({ error: "signing_unavailable" }));
      return;
    }
    const big = (req.method === "GET" || req.method === "HEAD") && (p.startsWith("/files/") || p.startsWith("/tiktok/") || p.startsWith("/pvid/"));
    // The Telegram bot and other services on this machine come from localhost: no limits for them.
    // (2.1.63: a request Caddy proxied carries X-Forwarded-For; only a direct call on this machine is local)
    const proxied = ["cf-connecting-ip", "cf-ray", "x-forwarded-for", "x-forwarded-host", "x-forwarded-proto", "x-real-ip", "forwarded", "via"].some((h) => h in req.headers);
    local = !proxied && /^(127\.|::1$|::ffff:127\.)/.test(req.socket.remoteAddress || "");
    if (!local) {
      if (!big && !take("api", ip)) { audit({ ip, m: req.method, p, s: 429 }); return tooMany(res, 30, ip); }
      // 2.1.63 (owner 05.12: «вход часто пишет „слишком много попыток“»): SkyStore's sign-in polls /account/login/claim
      // every second and used up the 20 writes a minute of the address (a whole mobile network shares one). The sign-in
      // has its own, larger bucket.
      const loginFlow = p.startsWith("/account/login/");
      // 2.1.67: the tapper sends a batch every 3–5 s and quests report once a minute: their own bucket, not the 20 writes
      const tick = /^\/(tokens\/\d{1,30}\/tap|quests\/\d{1,30}\/progress)$/.test(p);
      // 20.12: SkyID's mod calls too — the link request is polled every 2.5 s, past the 20 writes a minute
      const modCall = /^\/verify\/\d{1,30}(\/check|\/tg)?$/.test(p) || /^\/me\/\d{1,30}$/.test(p) || p.startsWith("/skyid/mod/");
      const kind = loginFlow ? "login" : tick ? "tick" : modCall ? "mod" : p === "/logs" ? "logs" : p === "/donate/yoomoney" ? "donate" : p === "/vstats" ? "vstats" : "write";
      if (write && !take(kind, ip)) { audit({ ip, m: req.method, p, s: 429, why: kind }); return tooMany(res, kind === "login" || kind === "mod" ? 15 : 60, ip); }
      // A run of refused tokens / devices from one address (guessing a beta or admin token) is cut off for a while —
      // only for requests that carry a token or a device id, so others behind the same address keep reading.
      const authed = !!(req.headers.authorization || req.headers["x-skytok-device"] || req.headers["x-skytok-admin-device"]);
      if (authed && peek("authfail", ip) < 1) { audit({ ip, m: req.method, p, s: 429, why: "authfail" }); return tooMany(res, 600, ip); }
    }
    // 21.12 (owner: «одобрение устройств админки через Telegram»): /mod/admin/*, and any request signed by an approved
    // admin phone acts with the owner's write token (admin-device.mjs). The body is read here once, for the signature.
    if (p.startsWith("/mod/admin/") || req.headers["x-skytok-admin-device"]) {
      const r = await adminGate(req, res, p, ip, local);
      if (r === null) return;
      req = r;
    } else if (ADMIN_DEVICE_ONLY && !local && writeTokenOK(req)) {
      // once the owner switches it on: no write token alone, from outside, is enough — his or anyone's
      // (21.12 owner: «убери доступ разработчику»): only his approved phone writes
      req.resume(); take("authfail", ip); noteAuthFail(ip, p);
      audit({ ip, m: req.method, p, s: 403, why: "admin device required" });
      res.writeHead(403, { "content-type": "application/json", "cache-control": "no-store" });
      res.end(JSON.stringify({ error: "device_required" }));
      return;
    }
    // 15.12 (owner: «поищи дыры в безопасности везде»): TikTok's IPA (570 MB) is too big for Cloudflare's cache, so every
    // download comes from this machine, and nothing limited them — a loop of downloads from one address could use up the
    // server's traffic. Per address: 4 downloads at once, 40 started from the first byte a day (a resume does not count).
    if (!local && req.method === "GET" && p.startsWith("/tiktok/")) {
      const range = String(req.headers.range || "");
      if ((!range || /^bytes=0-/.test(range)) && !dailyCap("tiktok", ip, 40)) { audit({ ip, m: req.method, p, s: 429, why: "tiktok day" }); return tooMany(res, 3600, ip); }
      const now = tiktokStreams.get(ip) || 0;
      if (now >= 4) { audit({ ip, m: req.method, p, s: 429, why: "tiktok streams" }); return tooMany(res, 60, ip); }
      tiktokStreams.set(ip, now + 1);
      res.once("close", () => { const n = (tiktokStreams.get(ip) || 1) - 1; if (n > 0) tiktokStreams.set(ip, n); else tiktokStreams.delete(ip); });
    }
    if (p === "/promo/video" && req.method === "POST") {
      await takeVideo(req, res);
      audit({ ip, m: "POST", p, s: res.statusCode });
      return;
    }
    if (p === "/bug" && req.method === "POST") {
      if (!local && !dailyCap("bug", ip, 15)) { audit({ ip, m: "POST", p, s: 429, why: "day" }); return tooMany(res, 3600); }
      await takeBug(req, res);
      audit({ ip, m: "POST", p, s: res.statusCode, ua: String(req.headers["user-agent"] || "").slice(0, 80) });
      return;
    }
    if (p === "/logs" && req.method === "POST") {   // 2.1.54: each report in the audit log too (does it arrive?)
      await takeLog(req, res, ip, local);
      audit({ ip, m: "POST", p, s: res.statusCode, ua: String(req.headers["user-agent"] || "").slice(0, 80) });
      return;
    }
    if (p === "/donate.json" || p === "/donate" || p.startsWith("/donate/")) { await donateRoute(req, res, p, ip, local); return; }
    if (isSkyIDPath(p)) { await skyidRoute(req, res, p, { ip, local }); return; }
    if (p === "/vstats" || p.startsWith("/vstats/")) { await vstatsRoute(req, res, p, ip); return; }
    if (p === "/peer-badges.json" && (req.method === "GET" || req.method === "HEAD")) { await peerBadges.handle(req, res); return; }
    if (p === "/vmusic.json" || p.startsWith("/vmusic/")) {
      // Only our server makes upstream requests. The client never receives the provider credential.
      if (!local && !take("music", ip)) return tooMany(res, 30, ip);
      if (req.method !== "GET" && req.method !== "HEAD") {
        req.resume();
        res.writeHead(405, { "content-type": "application/json", "cache-control": "no-store" });
        res.end('{"error":"method_not_allowed"}');
        return;
      }
      await sendResponse(res, await musicProxy(await toRequest(req)), req.method, p);
      return;
    }
    if ((req.method === "GET" || req.method === "HEAD") && (PATCHER_LINKS.has(p) || p === "/patcher.json" || p === "/skystore.json")) {
      await sendPatcherLink(req, res, p);
      return;
    }
    if (req.method === "GET" || req.method === "HEAD") {
      // 20.12 (owner, Saved 332930: «нельзя просто взять и скачать файлы важные, закрой все дыры»): TikTok's IPA, the mod's
      // package and the apps SkyStore installs go only to SkyStore (and Sky Patcher before it) — the downloads in the
      // journal come with its CFNetwork agent; a browser or a shared link gets a page saying where to get them.
      // SkyStore itself stays public (the site's and the channel's install link), but only its newest build: an old or
      // gone version (a feed an older SkyStore kept, Saved 332917) leads to the newest one instead of «not found».
      const appOnly = /^\/tiktok\//.test(p) || /^\/files\/[A-Za-z0-9._-]+\.(zip|deb)$/.test(p) || /^\/apps\/[a-z0-9-]{1,32}\/files\//.test(p);
      if (appOnly && !local && !APP_AGENT.test(String(req.headers["user-agent"] || ""))) {
        audit({ ip, m: req.method, p, s: 403, why: "app only", ua: String(req.headers["user-agent"] || "").slice(0, 80) });
        res.writeHead(403, { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" });
        return res.end(req.method === "HEAD" ? undefined : "Этот файл скачивается только из SkyStore: https://skytok.site\n");
      }
      const sv = /^\/files\/(?:SkyStore|SkytokPatcher)-(\d+(?:\.\d+){1,3})\.ipa$/.exec(p);
      if (sv) {
        const best = await newestPatcher();
        if (best && sv[1] !== best.version) {
          res.writeHead(302, { location: `/files/${best.name}`, "cache-control": "no-store" });
          return res.end();
        }
      }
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
    // 19.12: a SkyStore release's IPA: uploaded by the app's author (streamed to disk), downloaded by a moderator before
    // it is approved. Both need the account session; accounts.mjs/store.mjs decide who may.
    const rf = p.match(RELEASE_FILE);
    if (rf && (req.method === "GET" || req.method === "PUT")) {
      const write = req.method === "PUT";
      if (write && !local && !take("write", ip)) return tooMany(res, 60, ip);
      const access = await accounts.storeReleaseFile(new Request("http://local" + p, { headers: { authorization: String(req.headers.authorization || "") } }),
        accountsEnv, rf[1], write);
      if (!access.ok) {
        audit({ ip, m: req.method, p, s: access.status });
        if (write) req.resume();
        else if (access.status === 401 || access.status === 403) { take("authfail", ip); }
        res.writeHead(access.status, { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" });
        res.end(JSON.stringify({ error: access.error }));
        return;
      }
      if (!write) {
        const st = fs.statSync(access.path);
        res.writeHead(200, { "content-type": "application/octet-stream", "content-length": st.size, "cache-control": "no-store",
          "content-disposition": `attachment; filename="${access.name}"`, "x-content-type-options": "nosniff" });
        fs.createReadStream(access.path).pipe(res);
        audit({ ip, m: "GET", p, s: 200 });
        return;
      }
      // In parts (Cloudflare takes at most 100 MB a request): x-part i of x-parts n, in order; the last one checks the whole.
      const part = Number(req.headers["x-part"] ?? 0), parts = Number(req.headers["x-parts"] ?? 1);
      const stated = Number(req.headers["content-length"]);
      const tmp = path.join(accountsEnv.STORE_UPLOADS, `up-${rf[1]}.part`);
      const had = part > 0 && fs.existsSync(tmp) ? fs.statSync(tmp).size : 0;
      const bad = (error) => {
        req.resume();
        if (error !== "bad_part") fs.rmSync(tmp, { force: true });
        res.writeHead(400, { "content-type": "application/json; charset=utf-8" });
        res.end(JSON.stringify({ error }));
      };
      if (!Number.isSafeInteger(part) || !Number.isSafeInteger(parts) || parts < 1 || parts > 8 || part < 0 || part >= parts ||
          (part > 0 && !had)) return bad("bad_part");
      if (!Number.isSafeInteger(stated) || stated < 1 || stated > 96 * 1024 * 1024 || had + stated > IPA_MAX) return bad("bad_size");
      let size = 0, failed = null;
      try {
        const out = fs.createWriteStream(tmp, { flags: part === 0 ? "w" : "a", mode: 0o600 });
        for await (const chunk of req) {
          size += chunk.length;
          if (size > stated) { failed = "bad_size"; break; }
          if (!out.write(chunk)) await new Promise((r) => out.once("drain", r));
        }
        await new Promise((r, j) => out.end((e) => (e ? j(e) : r())));
      } catch { failed = failed || "upload_failed"; }
      if (failed || size !== stated) return bad(failed || "bad_size");
      if (part < parts - 1) {
        res.writeHead(200, { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" });
        res.end(JSON.stringify({ ok: true, part, received: had + size }));
        return;
      }
      const hash = crypto.createHash("sha256");
      for await (const chunk of fs.createReadStream(tmp)) hash.update(chunk);
      const whole = path.join(accountsEnv.STORE_UPLOADS, `up-${rf[1]}-${crypto.randomBytes(4).toString("hex")}.tmp`);
      fs.renameSync(tmp, whole);
      size = had + size;
      const response = await access.store.uploaded(access.uid, rf[1], whole, size, hash.digest("hex"), access.role);
      audit({ ip, m: "PUT", p, s: response.status });
      await sendResponse(res, response, req.method, p);
      return;
    }
    if (accounts.isAccountsPath(p)) {
      const request = await toRequest(req, /^\/music\/\d+\/track$/.test(p) ? 16 * 1024 * 1024 : /^\/store\/(apps|products\/[a-z0-9-]{1,32}\/media)$/.test(p) ? 1700 * 1024 : /^\/(music\/\d+\/cover|cosmetics\/[a-z0-9_-]+\/img|admin\/gifts\/[a-z0-9_-]+\/(model|img))$/.test(p) ? 1200 * 1024 : 512 * 1024);
      // 2.1.63: the address goes in for the sign-in check (accounts.mjs: same network as the phone that started it).
      // 2.1.65: the sign-in by hand takes a 6-digit code: wrong ones count against the address (10, then 1 a minute)
      if (p === "/account/login/manual" && !local && peek("authfail", ip) < 1) { audit({ ip, m: req.method, p, s: 429, why: "authfail" }); return tooMany(res, 600, ip); }
      const response = await accounts.handle(request, accountsEnv, { local, ip, ...accountsHooks });
      if (p === "/account/login/manual" && !local && response.status === 403) take("authfail", ip);
      if (!local && (response.status === 401 || response.status === 403) && p.startsWith("/account/bot/")) { take("authfail", ip); noteAuthFail(ip, p); }
      // 2.1.63 (owner 05.12: «убери уведомления „Вход в SkyStore: @x (новое устройство)“»): no sign-in news at all.
      if (write || response.status >= 500) audit({ ip, m: req.method, p: p.replace(/[a-z0-9]{16}$/, "…"), s: response.status, ua: String(req.headers["user-agent"] || "").slice(0, 80) });
      await sendResponse(res, response, req.method, p);
      return;
    }
    // 2.1.43: /beta/* with a Sky Patcher session — the role comes from accounts.mjs (badges + verification), never from
    // the client: any x-skytok-account-* header it sent is dropped first.
    // Pass verified identity as in-process state, never as HTTP headers.
    let trustedAccount = null;
    if (p.startsWith("/beta/") && req.headers["x-skytok-session"]) {
      trustedAccount = await accounts.betaIdentity(String(req.headers["x-skytok-session"]), accountsEnv);
    }
    const appUpload = req.method === "POST" && /^\/beta\/admin\/apps\/[a-z0-9-]{1,32}\/upload$/.test(p);
    const request = await toRequest(req, p === "/promo/img" ? 2.2 * 1024 * 1024 : isBadgesPath(p) ? 1024 * 1024 : 8 * 1024 * 1024, appUpload);
    const waits = [];
    const ctx = { trustedLocalBot: local, trustedAccount, waitUntil: (pr) => waits.push(Promise.resolve(pr).catch(() => console.error("waitUntil failed"))) };
    const response = isBadgesPath(p)
      ? await badgesWorker.fetch(request, badgesEnv, ctx)
      : await releasesWorker.fetch(request, releasesEnv, ctx);
    // A signed-in SkyStore user without the beta (no badge, not verified) or a promo code without verification is not
    // guessing anything: those refusals do not count towards an attack.
    const benign = p === "/promo/redeem" || !!trustedAccount?.error;
    if (!local && !benign && (response.status === 401 || response.status === 403)) { take("authfail", ip); noteAuthFail(ip, p); }
    if (write || response.status === 401 || response.status === 403 || response.status === 412 || response.status >= 500)
      audit({ ip, m: req.method, p, s: response.status, ua: String(req.headers["user-agent"] || "").slice(0, 80) });
    if (appUpload && !req.complete) res.setHeader("Connection", "close");
    await sendResponse(res, response, req.method, p);
  } catch (e) {
    // 2.1.66: the client went away in the middle of sending (a phone lost its network): not a server error
    if (e && (e.message === "aborted" || e.code === "ECONNRESET")) { audit({ ip, m: req.method, p, s: 499, why: "client gone" }); res.destroy(); return; }
    audit({ ip, m: req.method, p, s: e.status || 500, why: "request_error" });
    if (!e.status) console.error("request failed", req.method, e.constructor?.name || "Error");
    if (!res.headersSent) res.writeHead(e.status || 500, { "content-type": "text/plain" });
    res.end(e.status === 413 ? "too large" : "server error");
  }
});
server.requestTimeout = 300_000;   // limits request uploads, not response downloads
server.listen(PORT, "127.0.0.1", () => console.log(`skytok server on 127.0.0.1:${server.address().port}, data ${DATA}`));
