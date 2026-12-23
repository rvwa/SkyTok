// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 21.12 (owner: «делай одобрение устройств админки через Telegram»): the mod's admin works from a phone the owner
// approved with a code sent to his Telegram, and the mod keeps no server token any more.
//
// A key pair is made on the phone (Secure Enclave, P-256) and never leaves it. The server sees the public half once
// (POST /mod/admin/device, with the account's verify token), a 6-digit code goes to the owner's Telegram, the mod sends
// it back in a signed request (POST /mod/admin/confirm). From then on every admin request carries a signature over the
// request itself, its time (±2 min) and a number used once; with it the server acts as the owner's write token.
// A stolen verify token does nothing without the phone; a copied request does nothing twice.
//
// Signed request headers: x-skytok-admin-device (the device id), x-skytok-admin-uid, x-skytok-verify (that uid's verify
// token), x-skytok-admin-at (unix seconds), x-skytok-admin-nonce (16–64 of [A-Za-z0-9_-]), x-skytok-admin-sig (base64
// ECDSA P-256 / SHA-256, DER or raw r||s) over
//   "skytok-admin\n<METHOD>\n<path?query>\n<uid>\n<at>\n<nonce>\n<sha256 hex of the body bytes>"
// File: <dir>/admin-devices.json {id: {uid, key, name, made, approved, code_sha, code_at, tries, last}}; codes only as SHA-256.

import fs from "node:fs";
import fsp from "node:fs/promises";
import path from "node:path";
import crypto from "node:crypto";

export const FRESH = 120;          // a signed request's age, either way, seconds
export const CODE_LIVES = 600;     // a code is good for 10 minutes
export const CODE_TRIES = 5;       // wrong codes before a new one has to be asked for
export const CODE_EVERY = 60;      // at most one code a minute
export const MAX_DEVICES = 10;
const NONCE_RE = /^[A-Za-z0-9_-]{16,64}$/;
const ID_RE = /^[0-9a-f]{24}$/;
const sha = (x) => crypto.createHash("sha256").update(x).digest("hex");

/** A P-256 public key from base64: raw uncompressed (65 bytes, 0x04…) or SPKI DER. → {key, raw} or null. */
export function readKey(b64) {
  if (typeof b64 !== "string" || b64.length > 400) return null;
  let buf;
  try { buf = Buffer.from(b64, "base64"); } catch { return null; }
  try {
    if (buf.length === 65 && buf[0] === 4) {
      const key = crypto.createPublicKey({ key: { kty: "EC", crv: "P-256", x: buf.subarray(1, 33).toString("base64url"), y: buf.subarray(33).toString("base64url") }, format: "jwk" });
      return { key, raw: buf };
    }
    const key = crypto.createPublicKey({ key: buf, format: "der", type: "spki" });
    if (key.asymmetricKeyType !== "ec" || key.asymmetricKeyDetails?.namedCurve !== "prime256v1") return null;
    const j = key.export({ format: "jwk" });
    return { key, raw: Buffer.concat([Buffer.from([4]), Buffer.from(j.x, "base64url"), Buffer.from(j.y, "base64url")]) };
  } catch { return null; }
}
export const deviceId = (raw) => sha(raw).slice(0, 24);

function verifySig(key, message, sigB64) {
  if (typeof sigB64 !== "string" || sigB64.length > 200) return false;
  let sig;
  try { sig = Buffer.from(sigB64, "base64"); } catch { return false; }
  try {
    if (sig.length === 64) return crypto.verify("sha256", message, { key, dsaEncoding: "ieee-p1363" }, sig);
    return crypto.verify("sha256", message, { key, dsaEncoding: "der" }, sig);
  } catch { return false; }
}

export function signedText({ method, url, uid, at, nonce, body }) {
  return `skytok-admin\n${method}\n${url}\n${uid}\n${at}\n${nonce}\n${sha(body || Buffer.alloc(0))}`;
}

/**
 * @param o.dir       where admin-devices.json lives
 * @param o.ownerUid  async () → the owner's TikTok uid (badges doc _owner)
 * @param o.verified  async (uid, token) → is that the account's verify token
 * @param o.tell      (key, text) → a message to the owner's Telegram (server events → the bot)
 */
export function createAdminDevices({ dir, ownerUid, verified, tell, now = () => Math.floor(Date.now() / 1000) }) {
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  const file = path.join(dir, "admin-devices.json");
  const started = now();
  const nonces = new Map();   // nonce -> expiry (s)
  let chain = Promise.resolve();
  const serial = (fn) => { const r = chain.then(fn, fn); chain = r.catch(() => {}); return r; };
  const load = async () => { try { return JSON.parse(await fsp.readFile(file, "utf8")) || {}; } catch { return {}; } };
  const save = async (all) => { const tmp = file + ".tmp"; await fsp.writeFile(tmp, JSON.stringify(all), { mode: 0o600 }); await fsp.rename(tmp, file); };
  const clean = (s, n) => String(s ?? "").replace(/[\u0000-\u001f<>&]/g, " ").replace(/\s+/g, " ").trim().slice(0, n);
  const isOwner = async (uid) => { const o = String((await ownerUid()) || ""); return !!o && o === String(uid); };

  /** POST /mod/admin/device {uid, key, name} + x-skytok-verify → {state: approved|code, device} */
  const register = (body, verifyToken) => serial(async () => {
    const uid = String(body?.uid ?? "");
    if (!/^\d{1,30}$/.test(uid) || !(await verified(uid, verifyToken))) return { status: 403, body: { error: "prove" } };
    if (!(await isOwner(uid))) return { status: 403, body: { error: "owner_only" } };
    const k = readKey(body?.key);
    if (!k) return { status: 400, body: { error: "key" } };
    const id = deviceId(k.raw), t = now();
    const name = clean(body?.name, 60) || "iPhone";
    const all = await load();
    const d = all[id];
    if (d && d.uid !== uid) return { status: 403, body: { error: "owner_only" } };
    if (d?.approved) return { status: 200, body: { state: "approved", device: id } };
    if (d && t - d.code_at < CODE_EVERY) return { status: 200, body: { state: "code", device: id, retry_in: CODE_EVERY - (t - d.code_at) } };
    if (!d && Object.keys(all).length >= MAX_DEVICES) return { status: 409, body: { error: "too_many" } };
    const code = String(crypto.randomInt(0, 1e6)).padStart(6, "0");
    all[id] = { uid, key: k.raw.toString("base64"), name, made: d?.made || t, approved: false, code_sha: sha(id + ":" + code), code_at: t, tries: 0, last: null };
    await save(all);
    tell(`admin-device:${id}:${t}`, `🔐 Админка SkyTok просит устройство «${name}» (${id.slice(0, 6)}).\nКод: ${code}\nДействует 10 минут. Если это не ты — никому его не показывай.`);
    return { status: 200, body: { state: "code", device: id } };
  });

  /** Checks a signed request. → {device, uid} or {error: {status, body}} */
  const check = (h, method, url, body) => serial(async () => {
    const id = String(h["x-skytok-admin-device"] || ""), uid = String(h["x-skytok-admin-uid"] || "");
    const at = Number(h["x-skytok-admin-at"]), nonce = String(h["x-skytok-admin-nonce"] || "");
    const no = (status, error) => ({ error: { status, body: { error } } });
    if (!ID_RE.test(id) || !/^\d{1,30}$/.test(uid)) return no(400, "signed");
    const all = await load();
    const d = all[id];
    if (!d || d.uid !== uid) return no(403, "device");
    const t = now();
    if (!Number.isInteger(at) || Math.abs(t - at) > FRESH || at < started - 1) return no(403, "late");
    if (!NONCE_RE.test(nonce)) return no(400, "nonce");
    const k = readKey(d.key);
    if (!k || !verifySig(k.key, Buffer.from(signedText({ method, url, uid, at, nonce, body }), "utf8"), h["x-skytok-admin-sig"])) return no(403, "signature");
    for (const [n, e] of nonces) if (e < t) nonces.delete(n);
    if (nonces.has(nonce)) return no(403, "again");
    nonces.set(nonce, at + FRESH + 1);
    if (!(await verified(uid, h["x-skytok-verify"]))) return no(403, "prove");
    if (!(await isOwner(uid))) return no(403, "owner_only");
    d.last = t;
    await save(all);
    return { device: id, uid, approved: !!d.approved, name: d.name };
  });

  /** POST /mod/admin/confirm {code}, signed */
  const confirm = (id, code) => serial(async () => {
    const all = await load();
    const d = all[id];
    if (!d) return { status: 403, body: { error: "device" } };
    if (d.approved) return { status: 200, body: { state: "approved" } };
    const t = now();
    if (!d.code_sha || t - d.code_at > CODE_LIVES || d.tries >= CODE_TRIES) return { status: 403, body: { error: "expired" } };
    const want = Buffer.from(d.code_sha), got = Buffer.from(sha(id + ":" + String(code ?? "").replace(/\s/g, "")));
    if (!crypto.timingSafeEqual(want, got)) { d.tries++; await save(all); return { status: 403, body: { error: "wrong", left: CODE_TRIES - d.tries } }; }
    Object.assign(d, { approved: true, code_sha: null, approved_at: t });
    await save(all);
    tell(`admin-device-ok:${id}`, `✅ Устройство админки «${d.name}» (${id.slice(0, 6)}) подтверждено.`);
    return { status: 200, body: { state: "approved" } };
  });

  async function list(thisId = null) {
    const all = await load();
    return Object.entries(all).sort((a, b) => a[1].made - b[1].made).map(([id, d]) => ({ id, name: d.name, approved: !!d.approved,
      made: d.made, last: d.last, ...(thisId ? { this: id === thisId } : {}) }));
  }
  const forget = (which, by) => serial(async () => {
    const all = await load();
    if (!all[which]) return { status: 404, body: { error: "not_found" } };
    const name = all[which].name;
    delete all[which];
    await save(all);
    tell(`admin-device-gone:${which}`, `🗑 Устройство админки «${name}» (${which.slice(0, 6)}) отключено${by ? " " + by : ""}.`);
    return { status: 200, body: { ok: true } };
  });

  return { register, check, confirm, list, forget };
}
