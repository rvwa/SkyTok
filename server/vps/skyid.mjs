// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyID (20.12, owner: «Прочитай в Избранном все 7 частей SkyID · Claude и приступай к реализации»): one account for the
// mod, the site (skytok.site/id) and SkyStore. Spec: notes/2026-12-20-skyid-prompt.md; the mod's side:
// side-session-notes/…/api-contract-skyid.md.
//
// An account is a number from 100001 that never changes and is never given out again. Sign-in is Telegram (through our
// bot) or Google (OIDC, code + PKCE + state + nonce, the id_token checked with jose). Knowing the number gives nothing.
// Everything that writes goes through one queue (`serial`), and every uniqueness rule is an index file checked and written
// inside it: provider + subject, an active TikTok UID, the @username (case-insensitive).
//
// Files (dir = DATA/skyid, 0700):
//   meta.json                      {next}
//   ids/<id>.json                  {id, name, username, bio, avatar, created, updated, status, setup, legacy_uid?, run?}
//   auth/<id>.json                 [{provider, subject, label, added}]                  ≤ 2 (telegram, google)
//   tiktok/<id>.json               [{uid, handle, nick, avatar, linked}]
//   idx/user/<username>            <id>      idx/auth/<provider>/<subject>  <id>      idx/tiktok/<uid>  <id>
//   sess/<sha256>.json             {id, sky, created, seen, auth_at, kind, agent}
//   log/<id>.jsonl                 the account's operations
//   tg/<code>.json                 a Telegram sign-in attempt; att/<sha256(attempt)> → code
//   g/<sha256(state)>.json         a Google sign-in attempt
//   link/<code>.json               a link request from the mod; lreq/<request> → code
//   legacy.json                    {uid: id} — the SkyStore accounts the migration turned into SkyIDs
import crypto from "node:crypto";
import fs from "node:fs";
import fsp from "node:fs/promises";
import path from "node:path";

// 20.12: what a donation can give a SkyID (part 7); the badge is the one drawn on every linked TikTok. No coins.
export const RIGHTS = { supporter: { title: "Supporter", badge: "supporter" } };
export const FIRST_ID = 100001;
export const PROVIDERS = {
  telegram: { title: "Telegram" },
  google: { title: "Google" },
};
const ID_RE = /^\d{6,12}$/;
const UID_RE = /^\d{1,30}$/;
const USER_RE = /^[a-z0-9._]{3,20}$/;
const RESERVED = new Set(["admin", "administrator", "root", "support", "help", "sky", "skyid", "skytok", "skystore", "skyclient",
  "skygram", "system", "moderator", "official", "null", "undefined", "api", "id", "bot"]);
const SESSION_TTL = 60 * 86400_000;
const ATTEMPT_TTL = 10 * 60_000;
const LINK_TTL = 15 * 60_000;
const REAUTH = 10 * 60_000;
const AVATAR_MAX = 4 * 1024 * 1024;

const sha = (s) => crypto.createHash("sha256").update(String(s)).digest("hex");
const rand = (n = 24) => crypto.randomBytes(n).toString("base64url");
const code16 = () => { const abc = "abcdefghijkmnpqrstuvwxyz23456789"; return [...crypto.randomBytes(16)].map((b) => abc[b % abc.length]).join(""); };
const CODE_RE = /^[a-z0-9]{16}$/;

export function cleanName(s) { return String(s ?? "").replace(/[\u0000-\u001f\u007f​-‏‪-‮⁦-⁩]/g, "").replace(/\s+/g, " ").trim(); }
export function usernameProblem(u) {
  const v = String(u ?? "");
  if (v.length < 3 || v.length > 20) return "От 3 до 20 символов.";
  if (!USER_RE.test(v)) return "Только латиница в нижнем регистре, цифры, точка и подчёркивание.";
  if (/^[._]|[._]$/.test(v) || /[._]{2}/.test(v)) return "Точка и подчёркивание — не в начале, не в конце и не подряд.";
  if (RESERVED.has(v)) return "Это имя занято.";
  return null;
}
// what an avatar file is, by its first bytes (the type the browser claims is not trusted)
export function imageType(buf) {
  if (buf.length > 8 && buf[0] === 0x89 && buf[1] === 0x50 && buf[2] === 0x4e && buf[3] === 0x47) return "png";
  if (buf.length > 3 && buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return "jpg";
  if (buf.length > 12 && buf.toString("ascii", 0, 4) === "RIFF" && buf.toString("ascii", 8, 12) === "WEBP") return "webp";
  return null;
}

/**
 * @param {object} o
 * @param {string} o.dir                     DATA/skyid
 * @param {string} [o.origin]                https://skytok.site — the API and the link URL the mod opens
 * @param {string} [o.site]                  where the site lives (https://id.skytok.site), for Google's redirect
 * @param {string} [o.bot]                   the Telegram bot's username
 * @param {object} [o.env]                   GOOGLE_CLIENT_ID, GOOGLE_CLIENT_SECRET
 * @param {Function} [o.fetch]               for Google (tests pass their own)
 * @param {Function} [o.jwtVerify]           (idToken, {issuer, audience}) → payload; default: jose + Google's JWKS
 * @param {Function} [o.modVerified]         (uid, token) → bool — the mod's x-skytok-verify
 * @param {object}   [o.badge]               {give(uid, id), take(uid, id), giveAll(uids, id)?} — the «SkyID» badge on a TikTok profile
 * @param {Function} [o.event]               news for the owner's bot
 * @param {Function} [o.now]
 */
export function createSkyID({ dir, origin = "https://skytok.site", site = origin, bot = "SkyTok_Robot", env = process.env, fetch: fetchImpl = globalThis.fetch,
  jwtVerify, modVerified = async () => false, badge = { give: async () => {}, take: async () => {} }, event = () => {}, now = () => Date.now(),
  linked = async () => {} }) {
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  const f = (...p) => path.join(dir, ...p);
  const iso = () => new Date(now()).toISOString();

  let chain = Promise.resolve();
  const serial = (fn) => { const r = chain.then(fn, fn); chain = r.catch(() => {}); return r; };

  async function read(rel, fallback = null) { try { return JSON.parse(await fsp.readFile(f(rel), "utf8")); } catch { return fallback; } }
  async function readText(rel) { try { return (await fsp.readFile(f(rel), "utf8")).trim(); } catch { return null; } }
  async function write(rel, value) {
    const file = f(rel);
    await fsp.mkdir(path.dirname(file), { recursive: true, mode: 0o700 });
    const tmp = `${file}.tmp-${crypto.randomUUID()}`;
    await fsp.writeFile(tmp, typeof value === "string" ? value : JSON.stringify(value), { mode: 0o600, flag: "wx" });
    await fsp.rename(tmp, file);
  }
  const remove = (rel) => fsp.rm(f(rel), { force: true });
  const journal = (id, rec) => fsp.mkdir(f("log"), { recursive: true, mode: 0o700 })
    .then(() => fsp.appendFile(f("log", `${id}.jsonl`), JSON.stringify({ at: iso(), ...rec }) + "\n", { mode: 0o600 }));

  // ---- accounts ------------------------------------------------------------------------------------------------------
  const account = (id) => (ID_RE.test(String(id)) ? read(`ids/${id}.json`) : Promise.resolve(null));
  const methods = async (id) => (await read(`auth/${id}.json`, [])) || [];
  const tiktoks = async (id) => (await read(`tiktok/${id}.json`, [])) || [];
  const userIndex = (u) => `idx/user/${u}`;
  const authIndex = (p, s) => `idx/auth/${p}/${sha(s)}`;   // hashed: a Google sub or Telegram id is not a path
  const tiktokIndex = (uid) => `idx/tiktok/${uid}`;
  const owned = async (rel) => { const v = await readText(rel); return v && ID_RE.test(v) ? v : null; };

  // inside serial(): a new number, never one handed out before (meta.next only grows)
  async function newAccount(fields) {
    const meta = await read("meta.json", { next: FIRST_ID });
    let id = Math.max(FIRST_ID, Number(meta.next) || FIRST_ID);
    while (await account(String(id))) id++;
    await write("meta.json", { next: id + 1 });
    const t = iso();
    const a = { id: String(id), name: "", username: null, bio: "", avatar: null, created: t, updated: t, status: "active", setup: true, ...fields };
    await write(`ids/${a.id}.json`, a);
    await write(`auth/${a.id}.json`, []);
    await write(`tiktok/${a.id}.json`, []);
    await journal(a.id, { op: "created", by: fields.run ? "migration" : "sign-in" });
    return a;
  }

  async function publicOf(a) {
    if (!a || a.status !== "active") return null;
    return { sky_id: a.id, username: a.username, name: a.name || a.username || "", avatar: avatarURL(a) };
  }
  const avatarURL = (a) => (a.avatar ? (a.avatar.startsWith("/") ? origin + a.avatar : `${origin}/id/avatar/${a.avatar}`) : null);

  async function full(a, sess) {
    const ms = await methods(a.id);
    const tt = await tiktoks(a.id);
    const sessions = await sessionsOf(a.id);
    return {
      account: { sky_id: a.id, name: a.name, username: a.username, bio: a.bio || "", avatar: avatarURL(a), status: a.status,
        created: a.created, setup: !!a.setup },
      methods: ms.map((m) => ({ provider: m.provider, title: PROVIDERS[m.provider]?.title || m.provider, label: m.label || "", added: m.added })),
      providers: Object.entries(PROVIDERS).map(([k, v]) => ({ id: k, title: v.title, available: providerReady(k) })),
      tiktok: tt.map((t) => ({ uid: t.uid, handle: t.handle || "", nick: t.nick || "", avatar: t.avatar || null, linked: t.linked })),
      sessions: { count: sessions.length, current: sess?.id || null, list: sessions.map((s) => ({ id: s.id, kind: s.kind, agent: s.agent || "",
        created: s.created, seen: s.seen, current: s.id === sess?.id })) },
      recent_auth: !!(sess && now() - Date.parse(sess.auth_at) < REAUTH),
    };
  }
  const providerReady = (p) => p === "telegram" ? !!bot : p === "google" ? !!(env.GOOGLE_CLIENT_ID && env.GOOGLE_CLIENT_SECRET) : false;

  // ---- sessions ------------------------------------------------------------------------------------------------------
  async function openSession(sky, kind, agent) {
    const token = rand(32);
    const t = iso();
    const s = { id: rand(9), sky, created: t, seen: t, auth_at: t, kind, agent: String(agent || "").slice(0, 120) };
    await write(`sess/${sha(token)}.json`, s);
    await journal(sky, { op: "session", kind });
    await giveBadge(sky);
    return token;
  }
  async function session(token) {
    if (typeof token !== "string" || token.length < 30 || token.length > 80) return null;
    const s = await read(`sess/${sha(token)}.json`);
    if (!s || now() - Date.parse(s.seen) > SESSION_TTL) return null;
    if (now() - Date.parse(s.seen) > 3600_000) { s.seen = iso(); await write(`sess/${sha(token)}.json`, s).catch(() => {}); }
    return { ...s, key: sha(token) };
  }
  async function sessionsOf(sky) {
    let names = [];
    try { names = (await fsp.readdir(f("sess"))).filter((n) => n.endsWith(".json")); } catch {}
    const out = [];
    for (const n of names) {
      const s = await read(`sess/${n}`);
      if (s && s.sky === sky && now() - Date.parse(s.seen) <= SESSION_TTL) out.push({ ...s, key: n.slice(0, -5) });
    }
    return out.sort((a, b) => b.seen.localeCompare(a.seen));
  }
  const closeSession = (key) => (/^[0-9a-f]{64}$/.test(String(key)) ? remove(`sess/${key}.json`) : Promise.resolve());
  async function closeSessions(sky, keep) {
    for (const s of await sessionsOf(sky)) if (s.key !== keep) await remove(`sess/${s.key}.json`);
  }

  // ---- sign-in: who is this provider identity ------------------------------------------------------------------------
  // purpose "login": the account of this identity, or a new one. purpose "add": attach it to `sky` (the signed-in account).
  async function resolveIdentity({ provider, subject, label, name, purpose, sky }) {
    const holder = await owned(authIndex(provider, subject));
    if (purpose === "add") {
      const a = await account(sky);
      if (!a || a.status === "deleted") return { error: "no_account" };
      if (holder && holder !== sky) return { error: "method_taken", message: `Этот ${PROVIDERS[provider].title} уже входит в другой SkyID. Сначала отвяжите его там.` };
      const ms = await methods(sky);
      if (holder === sky || ms.some((m) => m.provider === provider)) return { error: "method_exists", message: `${PROVIDERS[provider].title} уже подключён.` };
      if (ms.length >= 2) return { error: "methods_full" };
      ms.push({ provider, subject, label: String(label || "").slice(0, 80), added: iso() });
      await write(`auth/${sky}.json`, ms);
      await write(authIndex(provider, subject), sky);
      await journal(sky, { op: "method_added", provider });
      return { sky, added: true };
    }
    if (holder) {
      const a = await account(holder);
      if (!a || a.status === "deleted") return { error: "no_account" };
      // the label (a @username, an e-mail) may have changed at the provider
      const ms = await methods(holder);
      const m = ms.find((x) => x.provider === provider);
      if (m && label && m.label !== label) { m.label = String(label).slice(0, 80); await write(`auth/${holder}.json`, ms); }
      return { sky: holder };
    }
    const a = await newAccount({ name: cleanName(name).slice(0, 40) });
    await write(`auth/${a.id}.json`, [{ provider, subject, label: String(label || "").slice(0, 80), added: iso() }]);
    await write(authIndex(provider, subject), a.id);
    // 20.12 (owner, Saved 332789: «убери уведомления мне о новом айди»): no message to the owner for a new SkyID
    return { sky: a.id, created: true };
  }

  // Telegram: the browser gets an attempt (secret), the bot link carries another code. The bot reports who pressed
  // Start; only the browser that holds the attempt gets the session. One attempt, one purpose, ten minutes.
  const tgStart = (purpose, sky) => serial(async () => {
    const attempt = rand(24), code = code16();
    const rec = { code, att: sha(attempt), purpose, sky: purpose === "add" ? sky : null, created: now(), expires: now() + ATTEMPT_TTL, state: "pending" };
    await write(`tg/${code}.json`, rec);
    await write(`att/${sha(attempt)}`, code);
    return { attempt, url: `https://t.me/${bot}?start=sid_${code}`, expires_at: new Date(rec.expires).toISOString() };
  });
  // the bot (localhost + write token): somebody pressed Start on sid_<code>
  const tgConfirm = (code, tg) => serial(async () => {
    if (!CODE_RE.test(String(code))) return { status: 400, body: { error: "bad_code" } };
    const rec = await read(`tg/${code}.json`);
    if (!rec || rec.state !== "pending" || now() > rec.expires) return { status: 410, body: { error: "expired" } };
    if (!/^\d{1,20}$/.test(String(tg?.tg_id || ""))) return { status: 400, body: { error: "bad_tg" } };
    rec.state = "confirmed";
    rec.tg = { id: String(tg.tg_id), username: String(tg.tg_username || "").replace(/^@/, "").slice(0, 40), name: cleanName(tg.tg_name).slice(0, 60) };
    await write(`tg/${code}.json`, rec);
    return { status: 200, body: { ok: true, purpose: rec.purpose } };
  });
  const tgPoll = (attempt, agent) => serial(async () => {
    if (typeof attempt !== "string" || attempt.length < 20) return { status: 400, body: { error: "bad_attempt" } };
    const code = await readText(`att/${sha(attempt)}`);
    const rec = code && await read(`tg/${code}.json`);
    if (!rec) return { status: 404, body: { state: "expired" } };
    if (rec.state === "cancelled") return { status: 200, body: { state: "cancelled" } };
    if (rec.state === "pending") return { status: 200, body: { state: now() > rec.expires ? "expired" : "pending" } };
    if (rec.state === "used") return { status: 200, body: { state: "expired" } };
    rec.state = "used";
    await write(`tg/${code}.json`, rec);
    await remove(`att/${sha(attempt)}`);
    const label = rec.tg.username ? "@" + rec.tg.username : rec.tg.name;
    const r = await resolveIdentity({ provider: "telegram", subject: rec.tg.id, label, name: rec.tg.name, purpose: rec.purpose, sky: rec.sky });
    if (r.error) return { status: 409, body: { state: "error", error: r.error, message: r.message } };
    if (rec.purpose === "add") return { status: 200, body: { state: "done", added: "telegram" } };
    const token = await openSession(r.sky, "web", agent);
    return { status: 200, body: { state: "done", created: !!r.created }, token };
  });
  const tgCancel = (attempt) => serial(async () => {
    const code = typeof attempt === "string" && await readText(`att/${sha(attempt)}`);
    const rec = code && await read(`tg/${code}.json`);
    if (rec && rec.state === "pending") { rec.state = "cancelled"; await write(`tg/${code}.json`, rec); }
    return { status: 200, body: { state: "cancelled" } };
  });

  // Google: OIDC authorization code + PKCE; state and nonce kept here, the browser bound by a cookie.
  const GOOGLE_AUTH = "https://accounts.google.com/o/oauth2/v2/auth";
  const GOOGLE_TOKEN = "https://oauth2.googleapis.com/token";
  // the site's own address (id.skytok.site when SKYID_HOST is set): Google comes back where its bind cookie was set
  const googleRedirect = () => `${site}/id/auth/google/callback`;
  const googleStart = (purpose, sky, back) => serial(async () => {
    if (!providerReady("google")) return { status: 404, body: { error: "provider_off" } };
    const state = rand(24), nonce = rand(24), verifier = rand(48), bind = rand(24);
    // an unfinished link or an app's sign-in (the consent screen, skyid-oauth.mjs) waits
    const ret = typeof back === "string" && (/^\/id\/link\/[a-z0-9]{16}$/.test(back) || /^\/id\/authorize\?[^#\s]{1,1500}$/.test(back)) ? back : null;
    await write(`g/${sha(state)}.json`, { nonce, verifier, bind: sha(bind), purpose, sky: purpose === "add" ? sky : null, back: ret, expires: now() + ATTEMPT_TTL });
    const challenge = crypto.createHash("sha256").update(verifier).digest("base64url");
    const url = GOOGLE_AUTH + "?" + new URLSearchParams({ client_id: env.GOOGLE_CLIENT_ID, redirect_uri: googleRedirect(), response_type: "code",
      scope: "openid email profile", state, nonce, code_challenge: challenge, code_challenge_method: "S256", prompt: "select_account" });
    return { status: 302, redirect: url, bind };
  });
  async function verifyGoogle(idToken) {
    if (jwtVerify) return jwtVerify(idToken, { issuer: ["https://accounts.google.com", "accounts.google.com"], audience: env.GOOGLE_CLIENT_ID });
    const jose = await import("jose");
    googleJWKS ||= jose.createRemoteJWKSet(new URL("https://www.googleapis.com/oauth2/v3/certs"));
    const { payload } = await jose.jwtVerify(idToken, googleJWKS, { issuer: ["https://accounts.google.com", "accounts.google.com"], audience: env.GOOGLE_CLIENT_ID });
    return payload;
  }
  let googleJWKS = null;
  const googleCallback = (q, bindCookie, agent) => serial(async () => {
    const state = String(q.get("state") || "");
    const rec = state && await read(`g/${sha(state)}.json`);
    if (rec) await remove(`g/${sha(state)}.json`);
    if (!rec || now() > rec.expires || !bindCookie || sha(bindCookie) !== rec.bind) return { status: 400, error: "Попытка входа устарела или открыта в другом браузере. Начните заново." };
    if (q.get("error")) return { status: 400, error: "Вход через Google отменён." };
    const codeParam = String(q.get("code") || "");
    if (!codeParam) return { status: 400, error: "Google не вернул код входа." };
    let payload;
    try {
      const r = await fetchImpl(GOOGLE_TOKEN, { method: "POST", headers: { "content-type": "application/x-www-form-urlencoded" },
        body: new URLSearchParams({ code: codeParam, client_id: env.GOOGLE_CLIENT_ID, client_secret: env.GOOGLE_CLIENT_SECRET,
          redirect_uri: googleRedirect(), grant_type: "authorization_code", code_verifier: rec.verifier }).toString() });
      const j = await r.json();
      if (!r.ok || !j.id_token) return { status: 502, error: "Google не подтвердил вход. Попробуйте ещё раз." };
      payload = await verifyGoogle(j.id_token);
    } catch { return { status: 502, error: "Google не подтвердил вход. Попробуйте ещё раз." }; }
    if (!payload?.sub || payload.nonce !== rec.nonce) return { status: 400, error: "Ответ Google не прошёл проверку." };
    const label = payload.email && payload.email_verified !== false ? String(payload.email) : "";
    const r = await resolveIdentity({ provider: "google", subject: String(payload.sub), label, name: payload.name || "", purpose: rec.purpose, sky: rec.sky });
    if (r.error) return { status: 409, error: r.message || "Не получилось подключить Google." };
    if (rec.purpose === "add") return { status: 302, redirect: "/id/?added=google" };
    const token = await openSession(r.sky, "web", agent);
    const back = rec.back ? (r.created ? `/id/?setup=1&back=${encodeURIComponent(rec.back)}` : rec.back) : (r.created ? "/id/?setup=1" : "/id/");
    return { status: 302, redirect: back, token };
  });

  // ---- profile -------------------------------------------------------------------------------------------------------
  const usernameFree = async (u, self) => { const h = await owned(userIndex(u)); return !h || h === self; };
  const saveProfile = (sky, b, { setup = false } = {}) => serial(async () => {
    const a = await account(sky);
    if (!a || a.status !== "active") return { status: 403, body: { error: "inactive" } };
    const name = cleanName(b?.name);
    const username = String(b?.username ?? "").trim().toLowerCase().replace(/^@/, "");
    const bio = String(b?.bio ?? a.bio ?? "").replace(/\r/g, "").trim();
    if (!name || name.length > 40) return { status: 400, body: { error: "bad_name", field: "name", message: "Имя — от 1 до 40 символов." } };
    const why = usernameProblem(username);
    if (why) return { status: 400, body: { error: "bad_username", field: "username", message: why } };
    if (bio.length > 300) return { status: 400, body: { error: "bad_bio", field: "bio", message: "Описание — до 300 символов." } };
    if (!(await usernameFree(username, sky))) return { status: 409, body: { error: "username_taken", field: "username", message: "Это имя уже занято." } };
    if (a.username && a.username !== username) await remove(userIndex(a.username));
    await write(userIndex(username), sky);
    const changed = a.username !== username;
    Object.assign(a, { name, username, bio, updated: iso() });
    if (setup) a.setup = false;
    await write(`ids/${sky}.json`, a);
    await journal(sky, { op: setup ? "setup" : "profile", username_changed: changed });
    return { status: 200, body: { ok: true } };
  });
  const setAvatar = (sky, buf) => serial(async () => {
    const a = await account(sky);
    if (!a || a.status !== "active") return { status: 403, body: { error: "inactive" } };
    if (!buf || !buf.length) {   // empty: back to the initials
      if (a.avatar && !a.avatar.startsWith("/")) await remove(`avatars/${a.avatar}`);
      a.avatar = null; a.updated = iso();
      await write(`ids/${sky}.json`, a);
      return { status: 200, body: { ok: true, avatar: null } };
    }
    if (buf.length > AVATAR_MAX) return { status: 413, body: { error: "too_big", message: "Картинка больше 4 МБ." } };
    const type = imageType(buf);
    if (!type) return { status: 400, body: { error: "bad_image", message: "Нужна картинка PNG, JPG или WebP." } };
    const name = `${sky}-${now()}.${type}`;
    await fsp.mkdir(f("avatars"), { recursive: true, mode: 0o700 });
    await fsp.writeFile(f("avatars", name), buf, { mode: 0o600 });
    if (a.avatar && !a.avatar.startsWith("/")) await remove(`avatars/${a.avatar}`);
    a.avatar = name; a.updated = iso();
    await write(`ids/${sky}.json`, a);
    return { status: 200, body: { ok: true, avatar: avatarURL(a) } };
  });
  async function avatarFile(name) {
    if (!/^\d{6,12}-\d{13}\.(png|jpg|webp)$/.test(String(name))) return null;
    try { return { buf: await fsp.readFile(f("avatars", name)), type: { png: "image/png", jpg: "image/jpeg", webp: "image/webp" }[name.split(".").pop()] }; }
    catch { return null; }
  }

  // ---- sign-in methods -----------------------------------------------------------------------------------------------
  // The last method never goes, even with two requests at once: both run in the queue, the second sees one left.
  const removeMethod = (sky, provider) => serial(async () => {
    const ms = await methods(sky);
    const m = ms.find((x) => x.provider === provider);
    if (!m) return { status: 404, body: { error: "not_found" } };
    if (ms.length <= 1) return { status: 409, body: { error: "last_method", message: "Это единственный способ входа. Сначала подключите второй." } };
    await write(`auth/${sky}.json`, ms.filter((x) => x !== m));
    await remove(authIndex(m.provider, m.subject));
    await journal(sky, { op: "method_removed", provider });
    return { status: 200, body: { ok: true, left: ms.filter((x) => x !== m).map((x) => x.provider) } };
  });

  // ---- TikTok ----------------------------------------------------------------------------------------------------------
  async function attachTikTok(sky, t, why) {   // inside serial()
    const holder = await owned(tiktokIndex(t.uid));
    if (holder && holder !== sky) return { error: "uid_taken" };
    const list = await tiktoks(sky);
    if (!list.some((x) => x.uid === t.uid)) {
      list.push({ uid: t.uid, handle: String(t.handle || "").slice(0, 40), nick: cleanName(t.nick).slice(0, 60), avatar: t.avatar || null, linked: iso() });
      await write(`tiktok/${sky}.json`, list);
    }
    await write(tiktokIndex(t.uid), sky);
    await journal(sky, { op: "tiktok_linked", uid: t.uid, why });
    for (const [id, r] of Object.entries(await rightsOf(sky))) if (RIGHTS[id] && rightActive(r)) await showRight(sky, id, true);
    return { ok: true };
  }

  // ---- migrated SkyIDs nobody can sign in to (20.12, owner: «аккаунты качественно перенеси») -------------------------
  // The migration made a SkyID for every SkyStore account; one without Telegram has no way in. Its TikTok is not locked
  // by it: a link from the mod (which proves the TikTok) moves it, with the donations, into the SkyID that confirms.
  async function unclaimed(id) {
    const a = await account(id);
    return !!a && a.status === "active" && !!a.run && !!a.legacy_uid && (await methods(id)).length === 0;
  }
  // 24.12 (owner, Saved 337664: «некоторым людям бейджик скай айди не выдался и не выдается»): only a link confirmed on the
  // site gave the «SkyID» badge. The TikToks the migration had linked by itself never got it, and could not: the mod shows
  // them as linked and has nothing to confirm. The badge is due once the SkyID is somebody's: at a sign-in, and when the
  // mod asks about its own TikTok. `badged` on the TikTok says it was given: one the owner took away does not come back.
  async function giveBadge(sky, only = null) {   // inside serial()
    const a = await account(sky);
    if (!a || a.status !== "active" || await unclaimed(sky)) return 0;
    const list = await tiktoks(sky);
    let given = 0, marked = false;
    for (const t of list) {
      if (t.badged || (only && t.uid !== only)) continue;
      const did = await badge.give(t.uid, "skyid").catch((e) => { console.error("skyid badge give:", e.message); return null; });
      if (did === null) continue;   // tried again next time
      t.badged = iso(); marked = true;
      if (did !== false) given++;
    }
    if (marked) await write(`tiktok/${sky}.json`, list);
    return given;
  }
  const modSeen = (sky, uid) => serial(() => giveBadge(sky, uid));
  // Once at the server's start. 24.12 (owner, Saved 337795: «у всех людей, зарегистрированных в скай айди, должен появиться бейдж,
  // кто зареган, но бейджа нету, выдай»): every SkyID somebody can enter, signed in since or not. All of them in one write.
  const badgeRegistered = () => serial(async () => {
    let names = [];
    try { names = (await fsp.readdir(f("ids"))).filter((n) => n.endsWith(".json")); } catch {}
    const due = [];
    for (const n of names) {
      const sky = n.slice(0, -5), a = await account(sky);
      if (!a || a.status !== "active" || (await methods(sky)).length === 0) continue;
      const uids = (await tiktoks(sky)).filter((t) => !t.badged).map((t) => t.uid);
      if (uids.length) due.push([sky, new Set(uids)]);
    }
    if (!due.length) return 0;
    const all = due.flatMap(([, uids]) => [...uids]);
    let given = 0;
    if (badge.giveAll) given = await badge.giveAll(all, "skyid");   // throws: nothing is marked, tried again at the next start
    else for (const uid of all) if (await badge.give(uid, "skyid") !== false) given++;
    for (const [sky, uids] of due) {
      const list = await tiktoks(sky);
      for (const t of list) if (uids.has(t.uid)) t.badged = iso();
      await write(`tiktok/${sky}.json`, list);
    }
    return given;
  });
  async function absorbInto(from, into, why) {   // inside serial()
    const src = await account(from), dst = await account(into);
    if (!src || !dst || from === into) return { error: "not_found" };
    const moved = await tiktoks(from);
    await write(`tiktok/${from}.json`, []);
    const list = await tiktoks(into);
    for (const t of moved) {
      if (!list.some((x) => x.uid === t.uid)) list.push({ ...t, gave: [] });
      await write(tiktokIndex(t.uid), into);
    }
    await write(`tiktok/${into}.json`, list);
    // rights: the keys (orders, grants) go with the TikTok's owner
    const rs = await rightsOf(from), mine = await rightsOf(into);
    for (const [id, r] of Object.entries(rs)) {
      const m = mine[id] || { keys: [], until: null };
      if (!rightActive(m) && rightActive(r)) m.since = r.since || iso();
      m.keys = [...new Set([...(m.keys || []), ...(r.keys || [])])];
      mine[id] = m;
    }
    if (Object.keys(rs).length) { await write(`rights/${into}.json`, mine); await write(`rights/${from}.json`, {}); }
    // what the new owner has not filled in yet
    let changed = false;
    if (!dst.avatar && src.avatar) { dst.avatar = src.avatar; changed = true; }
    if (!dst.bio && src.bio) { dst.bio = src.bio; changed = true; }
    if (changed) { dst.updated = iso(); await write(`ids/${into}.json`, dst); }
    if (src.username && (await owned(userIndex(src.username))) === from) await remove(userIndex(src.username));
    await write(`ids/${from}.json`, { id: from, status: "deleted", deleted: iso(), created: src.created, merged_into: into, run: src.run });
    const legacy = await read("legacy.json", {});
    for (const t of moved) if (legacy[t.uid] === from) legacy[t.uid] = into;
    await write("legacy.json", legacy);
    await journal(from, { op: "merged_into", into, why });
    await journal(into, { op: "absorbed", from, uids: moved.map((t) => t.uid), why });
    for (const [id, r] of Object.entries(await rightsOf(into))) if (RIGHTS[id] && rightActive(r)) await showRight(into, id, true);
    if (why !== "link") for (const t of moved) await badge.give(t.uid, "skyid").catch((e) => console.error("skyid badge give:", e.message));
    return { ok: true, uids: moved.map((t) => t.uid) };
  }
  const absorb = (from, into, why = "owner") => serial(() => absorbInto(from, into, why));

  // ---- rights (part 7): what donations gave a SkyID. They belong to the number and are shown on every TikTok linked
  // to it; `gave` on a TikTok says which badges SkyID put there, so unlinking takes only those (a badge the TikTok had
  // by itself stays). One right is held by keys — the orders and manual grants behind it; a refund takes its key away.
  const rightsOf = async (sky) => (await read(`rights/${sky}.json`, {})) || {};
  const rightActive = (r) => !!r && Array.isArray(r.keys) && r.keys.length > 0 && (!r.until || Date.parse(r.until) > now());
  async function showRight(sky, id, on) {   // inside serial()
    const list = await tiktoks(sky);
    let changed = false;
    for (const t of list) {
      const gave = Array.isArray(t.gave) ? t.gave : [];
      if (on && !gave.includes(id)) {
        const did = await badge.give(t.uid, RIGHTS[id].badge).catch((e) => { console.error("skyid right give:", e.message); return null; });
        if (did === null) continue;
        if (did !== false) { t.gave = [...gave, id]; changed = true; }
      } else if (!on && gave.includes(id)) {
        await badge.take(t.uid, RIGHTS[id].badge).catch((e) => console.error("skyid right take:", e.message));
        t.gave = gave.filter((x) => x !== id); changed = true;
      }
    }
    if (changed) await write(`tiktok/${sky}.json`, list);
  }
  async function rightsView(sky) {
    return Object.entries(await rightsOf(sky)).filter(([id]) => RIGHTS[id])
      .map(([id, r]) => ({ id, title: RIGHTS[id].title, active: rightActive(r), until: r.until || null, since: r.since || null }));
  }
  // key: "order:<label>" or "manual:<op>"; the same key twice changes nothing (a repeated notification, a retried grant)
  const grantRight = (sky, id, key, rec = {}) => serial(async () => {
    if (!RIGHTS[id]) return { status: 400, body: { error: "bad_item" } };
    const a = await account(sky);
    if (!a || a.status === "deleted") return { status: 404, body: { error: "not_found" } };
    const rs = await rightsOf(sky);
    const r = rs[id] || { keys: [], until: null };
    if (r.keys.includes(key)) { await showRight(sky, id, rightActive(r)); return { status: 200, body: { ok: true, already: true } }; }
    if (!rightActive(r)) r.since = iso();
    r.keys = [...r.keys, key];
    rs[id] = r;
    await write(`rights/${sky}.json`, rs);
    await journal(sky, { op: "right_granted", right: id, key, ...rec });
    await showRight(sky, id, true);
    return { status: 200, body: { ok: true } };
  });
  const revokeRight = (sky, id, key, rec = {}) => serial(async () => {
    const rs = await rightsOf(sky);
    const r = rs[id];
    if (!r || !r.keys.includes(key)) return { status: 404, body: { error: "not_found" } };
    r.keys = r.keys.filter((k) => k !== key);
    await write(`rights/${sky}.json`, rs);
    await journal(sky, { op: "right_revoked", right: id, key, ...rec });
    if (!rightActive(r)) await showRight(sky, id, false);
    return { status: 200, body: { ok: true, active: rightActive(r) } };
  });
  const detachTikTok = (sky, uid, by) => serial(async () => {
    const list = await tiktoks(sky);
    if (!list.some((x) => x.uid === uid)) return { status: 404, body: { error: "not_linked" } };
    await write(`tiktok/${sky}.json`, list.filter((x) => x.uid !== uid));
    if ((await owned(tiktokIndex(uid))) === sky) await remove(tiktokIndex(uid));
    await badge.take(uid, "skyid").catch((e) => console.error("skyid badge take:", e.message));
    for (const id of list.find((x) => x.uid === uid).gave || []) if (RIGHTS[id]) await badge.take(uid, RIGHTS[id].badge).catch(() => {});
    await journal(sky, { op: "tiktok_unlinked", uid, by });
    return { status: 200, body: { ok: true } };
  });

  // The mod asks for a link: the server knows the UID is this phone's (x-skytok-verify); the site shows it to the
  // signed-in owner, who confirms. One open request per UID, fifteen minutes.
  const linkRequest = (t) => serial(async () => {
    const holder = await owned(tiktokIndex(t.uid));
    if (holder && !(await unclaimed(holder))) return { status: 409, body: { error: "already_linked", sky_id: holder } };
    const prev = await readText(`lreq-uid/${t.uid}`);
    if (prev) { const p = await read(`link/${prev}.json`); if (p && p.state === "pending") { p.state = "cancelled"; await write(`link/${prev}.json`, p); } }
    const code = code16(), request = rand(18);
    const rec = { code, request, uid: t.uid, handle: String(t.handle || "").slice(0, 40), nick: cleanName(t.nick).slice(0, 60),
      avatar: typeof t.avatar === "string" && /^https:\/\//.test(t.avatar) ? t.avatar.slice(0, 500) : null,
      created: now(), expires: now() + LINK_TTL, state: "pending" };
    await write(`link/${code}.json`, rec);
    await write(`lreq/${sha(request)}`, code);
    await write(`lreq-uid/${t.uid}`, code);
    return { status: 200, body: { request, url: `${origin}/id/link/${code}`, expires_at: new Date(rec.expires).toISOString() } };
  });
  async function linkState(uid, request) {
    const code = typeof request === "string" && await readText(`lreq/${sha(request)}`);
    const rec = code && await read(`link/${code}.json`);
    if (!rec || rec.uid !== uid) return { status: 404, body: { error: "not_found" } };
    const state = rec.state === "pending" && now() > rec.expires ? "expired" : rec.state;
    const body = { state };
    if (state === "done") { const a = await account(rec.sky); body.sky_id = rec.sky; body.username = a?.username || null; }
    return { status: 200, body };
  }
  async function linkView(code) {
    const rec = CODE_RE.test(String(code)) && await read(`link/${code}.json`);
    if (!rec) return null;
    return { state: rec.state === "pending" && now() > rec.expires ? "expired" : rec.state, uid: rec.uid, handle: rec.handle, nick: rec.nick,
      avatar: rec.avatar, expires_at: new Date(rec.expires).toISOString(), sky_id: rec.sky || null };
  }
  const linkConfirm = (sky, code) => serial(async () => {
    const rec = CODE_RE.test(String(code)) && await read(`link/${code}.json`);
    if (!rec) return { status: 404, body: { error: "not_found" } };
    if (rec.state !== "pending" || now() > rec.expires) return { status: 410, body: { error: "expired", message: "Заявка устарела. Откройте её из SkyTok ещё раз." } };
    const a = await account(sky);
    if (!a || a.status !== "active") return { status: 403, body: { error: "inactive" } };
    // 20.12: the SkyID the migration made for this TikTok had no way in; the mod proved the TikTok is the requester's,
    // so the one who confirms takes that SkyID's TikTok and donations, and its number is closed
    const holder = await owned(tiktokIndex(rec.uid));
    if (holder && holder !== sky && await unclaimed(holder)) await absorbInto(holder, sky, "link");
    const r = await attachTikTok(sky, rec, "mod");
    if (r.error) {
      rec.state = "conflict"; await write(`link/${code}.json`, rec);
      return { status: 409, body: { error: "uid_taken", message: "Этот TikTok уже привязан к другому SkyID. Сначала отвяжите его там." } };
    }
    rec.state = "done"; rec.sky = sky; rec.done = now();
    await write(`link/${code}.json`, rec);
    await badge.give(rec.uid, "skyid").catch((e) => console.error("skyid badge give:", e.message));
    // 22.12 (owner: «как в маргите все системы айди»): what the owner gave this SkyID's other TikToks comes here too
    await linked(sky, rec.uid).catch((e) => console.error("skyid linked:", e.message));
    event("skyid", `skyid:link:${sky}`, `🔗 SkyID ${sky} (@${a.username || "—"}) ↔ TikTok @${rec.handle || rec.uid}`);
    return { status: 200, body: { ok: true, handle: rec.handle, nick: rec.nick, sky_id: sky, username: a.username } };
  });

  // ---- account management --------------------------------------------------------------------------------------------
  const deactivate = (sky) => serial(async () => {
    const a = await account(sky);
    if (!a || a.status !== "active") return { status: 409, body: { error: "not_active" } };
    a.status = "deactivated"; a.deactivated = iso(); a.updated = iso();
    await write(`ids/${sky}.json`, a);
    await journal(sky, { op: "deactivated" });
    return { status: 200, body: { ok: true } };
  });
  const reactivate = (sky) => serial(async () => {
    const a = await account(sky);
    if (!a || a.status !== "deactivated") return { status: 409, body: { error: "not_deactivated" } };
    a.status = "active"; delete a.deactivated; a.updated = iso();
    await write(`ids/${sky}.json`, a);
    await journal(sky, { op: "reactivated" });
    return { status: 200, body: { ok: true } };
  });
  // Deleting: a recent sign-in and the @username typed. The number stays taken forever (ids/<id>.json is kept as a
  // tombstone); purchases and donations stay with this number and are never moved to another one.
  const deleteAccount = (sess, typed) => serial(async () => {
    const a = await account(sess.sky);
    if (!a || a.status === "deleted") return { status: 404, body: { error: "not_found" } };
    if (now() - Date.parse(sess.auth_at) > REAUTH) return { status: 403, body: { error: "reauth", message: "Войдите ещё раз, чтобы удалить аккаунт." } };
    if (String(typed || "").trim().toLowerCase().replace(/^@/, "") !== (a.username || "")) return { status: 400, body: { error: "confirm", message: "Введите свой @username, чтобы подтвердить." } };
    for (const m of await methods(a.id)) await remove(authIndex(m.provider, m.subject));
    for (const t of await tiktoks(a.id)) {
      if ((await owned(tiktokIndex(t.uid))) === a.id) await remove(tiktokIndex(t.uid));
      await badge.take(t.uid, "skyid").catch(() => {});
      for (const id of t.gave || []) if (RIGHTS[id]) await badge.take(t.uid, RIGHTS[id].badge).catch(() => {});
    }
    if (a.username) await remove(userIndex(a.username));
    if (a.avatar && !a.avatar.startsWith("/")) await remove(`avatars/${a.avatar}`);
    await write(`auth/${a.id}.json`, []);
    await write(`tiktok/${a.id}.json`, []);
    await write(`ids/${a.id}.json`, { id: a.id, status: "deleted", deleted: iso(), created: a.created });
    await closeSessions(a.id, null);
    await journal(a.id, { op: "deleted" });
    return { status: 200, body: { ok: true } };
  });

  // ---- migration (SkyStore accounts → SkyID) -------------------------------------------------------------------------
  // users: [{uid, handle, nick, avatar, bio, tg: {id, username, name}}]. Repeatable: an account whose TikTok UID is already
  // linked is skipped. Nothing is merged by a name, an avatar or an e-mail. A Telegram that is already somebody else's is a
  // conflict: the account is made without it and the report lists it for the owner (both sides must prove ownership).
  const migrate = (users, { dryRun = true, run = `m${now()}` } = {}) => serial(async () => {
    const report = { run, dry_run: dryRun, total: users.length, created: 0, skipped: 0, telegram: 0, usernames: 0, conflicts: [], map: {} };
    const plannedUsers = new Set(), plannedTg = new Map();
    for (const u of users) {
      if (!UID_RE.test(String(u.uid))) { report.conflicts.push({ uid: u.uid, why: "bad_uid" }); continue; }
      const linked = await owned(tiktokIndex(u.uid));
      if (linked) { report.skipped++; report.map[u.uid] = linked; continue; }
      let username = String(u.handle || "").toLowerCase().replace(/[^a-z0-9._]/g, "").replace(/^[._]+|[._]+$/g, "").replace(/[._]{2,}/g, "_").slice(0, 20);
      if (usernameProblem(username) || !(await usernameFree(username)) || plannedUsers.has(username)) username = null;
      if (username) plannedUsers.add(username);
      let tg = u.tg && /^\d{1,20}$/.test(String(u.tg.id)) ? u.tg : null;
      if (tg) {
        const holder = (await owned(authIndex("telegram", String(tg.id)))) || plannedTg.get(String(tg.id));
        if (holder) { report.conflicts.push({ uid: u.uid, why: "telegram_taken", holder }); tg = null; }
        else plannedTg.set(String(tg.id), `uid:${u.uid}`);
      }
      report.created++; if (tg) report.telegram++; if (username) report.usernames++;
      if (dryRun) continue;
      const a = await newAccount({ name: cleanName(u.nick || u.handle || "").slice(0, 40), username, bio: String(u.bio || "").slice(0, 300),
        avatar: u.avatar && /^\/account\/avatar\/[A-Za-z0-9._-]+$/.test(u.avatar) ? u.avatar : null, setup: !username, legacy_uid: String(u.uid), run });
      if (username) await write(userIndex(username), a.id);
      if (tg) {
        await write(`auth/${a.id}.json`, [{ provider: "telegram", subject: String(tg.id), label: tg.username ? "@" + tg.username : cleanName(tg.name), added: iso(), from: "skystore" }]);
        await write(authIndex("telegram", String(tg.id)), a.id);
      }
      await attachTikTok(a.id, { uid: String(u.uid), handle: u.handle, nick: u.nick, avatar: a.avatar ? origin + a.avatar : null }, "migration");
      report.map[u.uid] = a.id;
    }
    if (!dryRun) {
      const legacy = await read("legacy.json", {});
      Object.assign(legacy, report.map);
      await write("legacy.json", legacy);
      await write(`runs/${run}.json`, { run, at: iso(), created: Object.entries(report.map).filter(([uid]) => true).length, report });
    }
    return report;
  });
  // Undo one run: its accounts and their index entries go; the numbers stay used (meta.next is not lowered).
  const rollback = (run) => serial(async () => {
    let names = [];
    try { names = (await fsp.readdir(f("ids"))).filter((n) => n.endsWith(".json")); } catch {}
    const legacy = await read("legacy.json", {});
    let undone = 0;
    for (const n of names) {
      const a = await read(`ids/${n}`);
      if (!a || a.run !== run) continue;
      for (const m of await methods(a.id)) if ((await owned(authIndex(m.provider, m.subject))) === a.id) await remove(authIndex(m.provider, m.subject));
      for (const t of await tiktoks(a.id)) if ((await owned(tiktokIndex(t.uid))) === a.id) { await remove(tiktokIndex(t.uid)); delete legacy[t.uid]; }
      if (a.username && (await owned(userIndex(a.username))) === a.id) await remove(userIndex(a.username));
      await closeSessions(a.id, null);
      await write(`ids/${a.id}.json`, { id: a.id, status: "deleted", deleted: iso(), rolled_back: run });
      await write(`auth/${a.id}.json`, []);
      await write(`tiktok/${a.id}.json`, []);
      undone++;
    }
    await write("legacy.json", legacy);
    return { run, undone };
  });

  // ---- lookups for other modules --------------------------------------------------------------------------------------
  const skyOfTikTok = (uid) => (UID_RE.test(String(uid)) ? owned(tiktokIndex(uid)) : Promise.resolve(null));

  // 22.12 (owner, Saved 335645: «бейджи я могу выдавать по айди… сделай как в маргите все системы айди»): the owner's
  // admin finds a person by SkyID number, TikTok @handle or TikTok UID and gets the SkyID with all its TikToks
  async function adminCard(id) {
    const a = ID_RE.test(String(id)) && await account(String(id));
    if (!a || a.status === "deleted") return null;
    return { sky_id: a.id, username: a.username || null, name: a.name || "", avatar: avatarURL(a),
      status: a.status, created_at: a.created,
      tiktoks: (await tiktoks(a.id)).map((t) => ({ uid: t.uid, handle: t.handle || null, nick: t.nick || null, avatar: /^https:\/\//.test(t.avatar || "") ? t.avatar : null, linked_at: t.linked || null })) };
  }
  async function skyOfHandle(handle) {
    const want = String(handle || "").trim().replace(/^@/, "").toLowerCase();
    if (!/^[a-z0-9._]{1,40}$/.test(want)) return null;
    let names = [];
    try { names = (await fsp.readdir(f("tiktok"))).filter((n) => n.endsWith(".json")); } catch {}
    for (const n of names) {
      const list = (await read(`tiktok/${n}`, [])) || [];
      if (list.some((t) => String(t.handle || "").toLowerCase() === want)) {
        const id = n.slice(0, -5);
        const a = await account(id);
        if (a && a.status !== "deleted") return id;
      }
    }
    return null;
  }
  async function adminLookup(q) {
    const raw = String(q ?? "").trim();
    if (!raw || raw.length > 60) return null;
    if (/^\d+$/.test(raw)) {
      if (raw.length <= 9 && Number(raw) >= FIRST_ID) { const c = await adminCard(raw); if (c) return c; }
      const sky = await skyOfTikTok(raw);
      return sky ? adminCard(sky) : null;
    }
    const sky = await skyOfHandle(raw);
    return sky ? adminCard(sky) : null;
  }

  return {
    account, methods, tiktoks, publicOf, full, session, openSession, sessionsOf, closeSession, closeSessions, providerReady,
    tgStart, tgConfirm, tgPoll, tgCancel, googleStart, googleCallback,
    saveProfile, setAvatar, avatarFile, usernameFree, removeMethod,
    linkRequest, linkState, linkView, linkConfirm, detachTikTok, skyOfTikTok, adminLookup, rightsView, grantRight, revokeRight, unclaimed, absorb, modSeen, badgeRegistered,
    deactivate, reactivate, deleteAccount, migrate, rollback, serial, journal,
    modVerified,
  };
}
