// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyID for developers (20.12, part 6): apps people make, the consent screen (id.skytok.site/authorize), OAuth 2.0
// authorization code with PKCE, tokens, a small API and revocation. No coins: the owner removed them from SkyTok.
//
// Files under <dir>: apps/<client_id>.json, owners/<sky>.json (that SkyID's client_ids), consents/<sky>.json
// ({client_id: {scopes, at, gen}}), codes/<sha>.json, tokens/<sha>.json. Secrets, codes and tokens are kept only as
// SHA-256. A token works while its consent (same gen), its app and its SkyID are there and active: withdrawing the
// consent, deleting the app or the account ends every token at once.

import fs from "node:fs";
import fsp from "node:fs/promises";
import path from "node:path";
import crypto from "node:crypto";

export const SCOPES = {
  profile: { title: "Профиль", desc: "Имя, @username, номер SkyID и фото", sensitive: false },
  "profile.write": { title: "Изменение профиля", desc: "Менять имя и описание профиля", sensitive: true },
  tiktok: { title: "Аккаунты TikTok", desc: "Какие TikTok привязаны: ник, @handle и UID", sensitive: false },
  awards: { title: "Значки и награды", desc: "Значки, рамки и шрифты ника на ваших TikTok", sensitive: false },
};
export const APP_LIMIT = 10;
const CODE_TTL = 10 * 60 * 1000;
const ACCESS_TTL = 60 * 60 * 1000;
const REFRESH_TTL = 60 * 86400 * 1000;
const CID_RE = /^sky_[a-z0-9]{20}$/;
const sha = (s) => crypto.createHash("sha256").update(String(s)).digest("hex");
const rnd = (n) => crypto.randomBytes(n).toString("base64url");
const B32 = "abcdefghijklmnopqrstuvwxyz234567";
const newClientId = () => "sky_" + Array.from(crypto.randomBytes(20), (b) => B32[b & 31]).join("");
const eq = (a, b) => { const x = Buffer.from(String(a)), y = Buffer.from(String(b)); return x.length === y.length && crypto.timingSafeEqual(x, y); };

/** A redirect address a developer may register. Web apps: https (http only for this computer); mobile: also own scheme. */
export function redirectProblem(u, type) {
  const s = String(u || "").trim();
  if (!s || s.length > 300) return "Адрес возврата — до 300 символов.";
  let url;
  try { url = new URL(s); } catch { return `«${s.slice(0, 60)}» — не адрес.`; }
  if (url.hash) return "В адресе возврата не должно быть #.";
  if (url.username || url.password) return "В адресе возврата не должно быть логина и пароля.";
  const local = ["localhost", "127.0.0.1", "[::1]"].includes(url.hostname);
  if (url.protocol === "https:") return null;
  if (url.protocol === "http:") return local ? null : "Нужен https (http — только для localhost).";
  if (type === "mobile" && /^[a-z][a-z0-9+.-]{2,40}:$/.test(url.protocol) && !["javascript:", "data:", "file:", "blob:", "vbscript:", "about:", "ftp:", "ws:", "wss:"].includes(url.protocol)) return null;
  return type === "mobile" ? "Нужен https или своя схема приложения (myapp://…)." : "Нужен https.";
}

/**
 * @param o.dir   where the files live
 * @param o.sky   createSkyID(...): account, publicOf, tiktoks, saveProfile
 * @param o.awards (sky) → collection view (skyid-collection.mjs)
 * @param o.site  the SkyID site's origin (https://id.skytok.site)
 */
export function createOAuth({ dir, sky, awards = null, site = "https://skytok.site", now = () => Date.now() }) {
  const f = (...p) => path.join(dir, ...p);
  fs.mkdirSync(dir, { recursive: true, mode: 0o700 });
  let chain = Promise.resolve();
  const serial = (fn) => { const r = chain.then(fn, fn); chain = r.catch(() => {}); return r; };
  const iso = () => new Date(now()).toISOString();
  async function read(rel, fallback = null) { try { return JSON.parse(await fsp.readFile(f(rel), "utf8")); } catch { return fallback; } }
  async function write(rel, value) {
    await fsp.mkdir(path.dirname(f(rel)), { recursive: true, mode: 0o700 });
    const tmp = f(rel) + ".tmp-" + rnd(6);
    await fsp.writeFile(tmp, JSON.stringify(value), { mode: 0o600 });
    await fsp.rename(tmp, f(rel));
  }
  const remove = (rel) => fsp.rm(f(rel), { force: true });
  const app = async (cid) => (CID_RE.test(String(cid)) ? read(`apps/${cid}.json`) : null);
  const live = (a) => !!a && a.status === "active";
  const appsOf = async (owner) => (await read(`owners/${owner}.json`, [])) || [];
  const consentsOf = async (s) => (await read(`consents/${s}.json`, {})) || {};

  // ---- the developer's apps ----------------------------------------------------------------------------------------------
  function clean(b, type) {
    const name = String(b?.name ?? "").replace(/\s+/g, " ").trim();
    if (!name || name.length > 40) return { error: { field: "name", message: "Название — от 1 до 40 символов." } };
    const description = String(b?.description ?? "").replace(/\r/g, "").trim();
    if (description.length > 200) return { error: { field: "description", message: "Описание — до 200 символов." } };
    const uris = [...new Set((Array.isArray(b?.redirect_uris) ? b.redirect_uris : String(b?.redirect_uris ?? "").split(/\s+/))
      .map((x) => String(x).trim()).filter(Boolean))];
    if (!uris.length) return { error: { field: "redirect_uris", message: "Нужен хотя бы один адрес возврата." } };
    if (uris.length > 5) return { error: { field: "redirect_uris", message: "Адресов возврата — не больше пяти." } };
    for (const u of uris) { const why = redirectProblem(u, type); if (why) return { error: { field: "redirect_uris", message: why } }; }
    const scopes = [...new Set(["profile", ...(Array.isArray(b?.scopes) ? b.scopes.map(String) : [])])];
    if (scopes.some((x) => !SCOPES[x])) return { error: { field: "scopes", message: "Неизвестное разрешение." } };
    return { name, description, redirect_uris: uris, scopes };
  }
  const devView = (a) => ({ client_id: a.client_id, name: a.name, description: a.description, type: a.type, redirect_uris: a.redirect_uris,
    scopes: a.scopes, users: a.users || 0, official: !!a.official, created: a.created, updated: a.updated, secret_set: a.secret_set || null });

  async function listApps(owner) {
    const out = [];
    for (const cid of await appsOf(owner)) { const a = await app(cid); if (live(a)) out.push(devView(a)); }
    return { apps: out, limit: APP_LIMIT, scopes: SCOPES };
  }
  const createApp = (owner, b) => serial(async () => {
    const type = b?.type === "mobile" ? "mobile" : "web";
    const c = clean(b, type);
    if (c.error) return { status: 400, body: { error: "bad_app", ...c.error } };
    const mine = [];
    for (const cid of await appsOf(owner)) if (live(await app(cid))) mine.push(cid);
    if (mine.length >= APP_LIMIT) return { status: 409, body: { error: "limit", message: `Можно сделать до ${APP_LIMIT} приложений.` } };
    const cid = newClientId();
    const secret = type === "web" ? "skys_" + rnd(32) : null;
    const a = { client_id: cid, owner, type, ...c, users: 0, official: false, status: "active", created: iso(), updated: iso(),
      secret_hash: secret ? sha(secret) : null, secret_set: secret ? iso() : null };
    await write(`apps/${cid}.json`, a);
    await write(`owners/${owner}.json`, [...mine, cid]);
    return { status: 200, body: { app: devView(a), client_secret: secret } };
  });
  const mineOrNot = async (owner, cid) => { const a = await app(cid); return live(a) && a.owner === owner ? a : null; };
  const updateApp = (owner, cid, b) => serial(async () => {
    const a = await mineOrNot(owner, cid);
    if (!a) return { status: 404, body: { error: "not_found" } };
    const c = clean(b, a.type);
    if (c.error) return { status: 400, body: { error: "bad_app", ...c.error } };
    Object.assign(a, c, { updated: iso() });
    await write(`apps/${cid}.json`, a);
    return { status: 200, body: { app: devView(a) } };
  });
  const rotateSecret = (owner, cid) => serial(async () => {
    const a = await mineOrNot(owner, cid);
    if (!a) return { status: 404, body: { error: "not_found" } };
    if (a.type !== "web") return { status: 400, body: { error: "public_client", message: "У мобильного приложения нет секрета: оно входит через PKCE." } };
    const secret = "skys_" + rnd(32);
    Object.assign(a, { secret_hash: sha(secret), secret_set: iso(), updated: iso() });
    await write(`apps/${cid}.json`, a);
    return { status: 200, body: { client_secret: secret, app: devView(a) } };
  });
  const deleteApp = (owner, cid) => serial(async () => {
    const a = await mineOrNot(owner, cid);
    if (!a) return { status: 404, body: { error: "not_found" } };
    await write(`apps/${cid}.json`, { client_id: cid, owner, status: "deleted", deleted: iso(), name: a.name });
    await write(`owners/${owner}.json`, (await appsOf(owner)).filter((x) => x !== cid));
    return { status: 200, body: { ok: true } };
  });

  // ---- the consent screen ------------------------------------------------------------------------------------------------
  // Checks the request the app sent the person with. Until client_id and redirect_uri are known good, the error is shown
  // on SkyID's page and nobody is sent anywhere.
  async function check(q) {
    const a = await app(q.client_id);
    if (!live(a)) return { fatal: "Приложение не найдено или удалено." };
    let redirect = String(q.redirect_uri || "");
    if (!redirect && a.redirect_uris.length === 1) redirect = a.redirect_uris[0];
    if (!a.redirect_uris.includes(redirect)) return { fatal: "Адрес возврата не совпадает с указанным в настройках приложения." };
    const back = (error, desc) => { const u = new URL(redirect); u.searchParams.set("error", error); if (desc) u.searchParams.set("error_description", desc); if (q.state) u.searchParams.set("state", String(q.state).slice(0, 500)); return { error, redirect: u.toString() }; };
    if (q.response_type !== "code") return back("unsupported_response_type", "only code");
    const scopes = [...new Set(["profile", ...String(q.scope || "profile").split(/[\s+]+/).filter(Boolean)])];
    if (scopes.some((x) => !SCOPES[x] || !a.scopes.includes(x))) return back("invalid_scope", "scope not allowed for this app");
    const challenge = q.code_challenge ? String(q.code_challenge) : null;
    if (challenge && (q.code_challenge_method || "S256") !== "S256") return back("invalid_request", "code_challenge_method must be S256");
    if (challenge && !/^[A-Za-z0-9_-]{43,128}$/.test(challenge)) return back("invalid_request", "bad code_challenge");
    if (a.type === "mobile" && !challenge) return back("invalid_request", "PKCE (code_challenge, S256) is required for mobile apps");
    if (String(q.state || "").length > 500) return back("invalid_request", "state too long");
    return { app: a, redirect, scopes, challenge, state: q.state ? String(q.state) : null };
  }
  async function consentView(s, q) {
    const c = await check(q);
    if (c.fatal) return { status: 400, body: { error: "bad_request", message: c.fatal } };
    if (c.error) return { status: 200, body: { redirect: c.redirect } };
    const author = c.app.official ? null : await sky.account(c.app.owner);
    const had = (await consentsOf(s))[c.app.client_id];
    return { status: 200, body: {
      app: { client_id: c.app.client_id, name: c.app.name, description: c.app.description, official: !!c.app.official,
        author: author && author.status === "active" ? { username: author.username, sky_id: author.id } : null, users: c.app.users || 0 },
      scopes: c.scopes.map((id) => ({ id, ...SCOPES[id] })), redirect_uri: c.redirect,
      already: !!had && c.scopes.every((x) => had.scopes.includes(x)) } };
  }
  const approve = (s, q) => serial(async () => {
    const c = await check(q);
    if (c.fatal) return { status: 400, body: { error: "bad_request", message: c.fatal } };
    if (c.error) return { status: 200, body: { redirect: c.redirect } };
    const acc = await sky.account(s);
    if (!acc || acc.status !== "active") return { status: 403, body: { error: "inactive", message: "Аккаунт отключён." } };
    const all = await consentsOf(s);
    const had = all[c.app.client_id];
    all[c.app.client_id] = { scopes: [...new Set([...(had?.scopes || []), ...c.scopes])], at: iso(), gen: had?.gen || rnd(9) };
    await write(`consents/${s}.json`, all);
    if (!had) { const a = await app(c.app.client_id); a.users = (a.users || 0) + 1; await write(`apps/${a.client_id}.json`, a); }
    const code = rnd(32);
    await write(`codes/${sha(code)}.json`, { client_id: c.app.client_id, sky: s, scopes: c.scopes, redirect_uri: c.redirect,
      challenge: c.challenge, gen: all[c.app.client_id].gen, exp: now() + CODE_TTL });
    const u = new URL(c.redirect);
    u.searchParams.set("code", code);
    if (c.state) u.searchParams.set("state", c.state);
    return { status: 200, body: { redirect: u.toString() } };
  });

  // ---- connected apps in the cabinet -------------------------------------------------------------------------------------
  async function connected(s) {
    const out = [];
    for (const [cid, c] of Object.entries(await consentsOf(s))) {
      const a = await app(cid);
      if (!live(a)) continue;
      out.push({ client_id: cid, name: a.name, official: !!a.official, scopes: c.scopes.filter((x) => a.scopes.includes(x)).map((x) => SCOPES[x].title), at: c.at });
    }
    return out;
  }
  const withdraw = (s, cid) => serial(async () => {
    const all = await consentsOf(s);
    if (!all[cid]) return { status: 404, body: { error: "not_found" } };
    delete all[cid];
    await write(`consents/${s}.json`, all);
    const a = await app(cid);
    if (live(a)) { a.users = Math.max(0, (a.users || 0) - 1); await write(`apps/${cid}.json`, a); }
    return { status: 200, body: { ok: true } };
  });

  // ---- tokens ----------------------------------------------------------------------------------------------------------
  const oerr = (status, error, desc) => ({ status, body: { error, error_description: desc } });
  async function clientOf(b, basic) {
    let id = b.client_id, secret = b.client_secret;
    if (basic) { const [u, p] = Buffer.from(basic, "base64").toString("utf8").split(":"); id = decodeURIComponent(u || ""); secret = decodeURIComponent(p || ""); }
    const a = await app(id);
    if (!live(a)) return { error: oerr(401, "invalid_client", "unknown client") };
    if (a.type === "web" && !(secret && a.secret_hash && eq(sha(secret), a.secret_hash))) return { error: oerr(401, "invalid_client", "bad client_secret") };
    return { app: a };
  }
  async function issue(a, rec) {
    const access = "skya_" + rnd(32), refresh = "skyr_" + rnd(32);
    const base = { client_id: a.client_id, sky: rec.sky, scopes: rec.scopes, gen: rec.gen };
    await write(`tokens/${sha(access)}.json`, { ...base, type: "access", exp: now() + ACCESS_TTL });
    await write(`tokens/${sha(refresh)}.json`, { ...base, type: "refresh", exp: now() + REFRESH_TTL });
    return { status: 200, body: { access_token: access, token_type: "Bearer", expires_in: ACCESS_TTL / 1000, refresh_token: refresh,
      scope: rec.scopes.join(" "), sky_id: rec.sky } };
  }
  async function consentOK(rec) {
    const c = (await consentsOf(rec.sky))[rec.client_id];
    const acc = await sky.account(rec.sky);
    return !!c && c.gen === rec.gen && !!acc && acc.status === "active";
  }
  const token = (b, basic) => serial(async () => {
    const cl = await clientOf(b, basic);
    if (cl.error) return cl.error;
    const a = cl.app;
    if (b.grant_type === "authorization_code") {
      const k = `codes/${sha(b.code || "")}.json`;
      const rec = await read(k);
      if (!rec) return oerr(400, "invalid_grant", "unknown or used code");
      await remove(k);   // one use, even when the rest fails
      if (rec.exp < now() || rec.client_id !== a.client_id) return oerr(400, "invalid_grant", "expired code or another client");
      if (String(b.redirect_uri || rec.redirect_uri) !== rec.redirect_uri) return oerr(400, "invalid_grant", "redirect_uri does not match");
      if (rec.challenge) {
        const v = String(b.code_verifier || "");
        if (!/^[A-Za-z0-9._~-]{43,128}$/.test(v) || crypto.createHash("sha256").update(v).digest("base64url") !== rec.challenge)
          return oerr(400, "invalid_grant", "code_verifier does not match");
      }
      if (!(await consentOK(rec))) return oerr(400, "invalid_grant", "consent withdrawn");
      return issue(a, rec);
    }
    if (b.grant_type === "refresh_token") {
      const k = `tokens/${sha(b.refresh_token || "")}.json`;
      const rec = await read(k);
      if (!rec || rec.type !== "refresh" || rec.client_id !== a.client_id) return oerr(400, "invalid_grant", "unknown refresh_token");
      await remove(k);   // refresh tokens turn over
      if (rec.exp < now() || !(await consentOK(rec))) return oerr(400, "invalid_grant", "expired or consent withdrawn");
      return issue(a, rec);
    }
    return oerr(400, "unsupported_grant_type", "authorization_code or refresh_token");
  });
  async function revoke(b, basic) {
    const cl = await clientOf(b, basic);
    if (cl.error) return cl.error;
    const k = `tokens/${sha(b.token || "")}.json`;
    const rec = await read(k);
    if (rec && rec.client_id === cl.app.client_id) await remove(k);
    return { status: 200, body: {} };
  }

  // ---- the API ------------------------------------------------------------------------------------------------------------
  async function bearer(auth, need) {
    const m = /^Bearer ([A-Za-z0-9_-]{20,80})$/.exec(String(auth || ""));
    const rec = m && await read(`tokens/${sha(m[1])}.json`);
    if (!rec || rec.type !== "access" || rec.exp < now()) return { error: { status: 401, body: { error: "invalid_token", error_description: "missing, unknown or expired token" } } };
    const a = await app(rec.client_id);
    if (!live(a) || !(await consentOK(rec))) return { error: { status: 401, body: { error: "invalid_token", error_description: "app deleted or consent withdrawn" } } };
    const scopes = rec.scopes.filter((x) => a.scopes.includes(x));
    if (need && !scopes.includes(need)) return { error: { status: 403, body: { error: "insufficient_scope", scope: need } } };
    return { sky: rec.sky, scopes };
  }
  async function apiCall(method, p, auth, body) {
    const need = { "GET /me": "profile", "POST /me": "profile.write", "GET /tiktok": "tiktok", "GET /awards": "awards" }[`${method} ${p}`];
    if (!need) return { status: 404, body: { error: "not_found" } };
    const t = await bearer(auth, need);
    if (t.error) return t.error;
    const acc = await sky.account(t.sky);
    if (p === "/me" && method === "GET") return { status: 200, body: await sky.publicOf(acc) };
    if (p === "/me") {
      const r = await sky.saveProfile(t.sky, { name: body?.name ?? acc.name, username: acc.username, bio: body?.bio ?? acc.bio ?? "" });
      return r.status === 200 ? { status: 200, body: await sky.publicOf(await sky.account(t.sky)) } : r;
    }
    if (p === "/tiktok") return { status: 200, body: { tiktok: (await sky.tiktoks(t.sky)).map((x) => ({ uid: x.uid, handle: x.handle || null, nick: x.nick || null, avatar: x.avatar || null, linked: x.linked })) } };
    const v = awards ? await awards(t.sky) : { tiktoks: [] };
    return { status: 200, body: { tiktok: v.tiktoks.map((x) => ({ uid: x.uid, handle: x.handle, items: x.items.map(({ kind, id, title, worn, source }) => ({ kind, id, title, worn, source: source.label })) })) } };
  }

  async function sweep() {
    for (const d of ["codes", "tokens"]) {
      let names = [];
      try { names = await fsp.readdir(f(d)); } catch { continue; }
      for (const n of names) { const r = await read(`${d}/${n}`); if (!r || r.exp < now()) await remove(`${d}/${n}`); }
    }
  }

  return { listApps, createApp, updateApp, rotateSecret, deleteApp, consentView, approve, connected, withdraw, token, revoke, apiCall, sweep, site };
}
