// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyID over HTTP (20.12): the site's API (/id/api/*, a cookie session), Google's redirects (/id/auth/google*), the mod
// (/skyid/mod/*, x-skytok-verify, contract api-contract-skyid.md), public cards (/skyid/public/<id>.json) and the bot
// (/skyid/bot/*, localhost + a write token). The core is skyid.mjs.
//
// The cookie is HttpOnly, Secure, SameSite=Lax; every request that changes something must also carry the header
// «x-skyid: 1», which a page on another site cannot add without asking (no CORS here), so a link or a form elsewhere
// cannot act for the signed-in person.

const COOKIE = "skyid";
const GBIND = "skyid_g";
const MAX_BODY = 16 * 1024;
const AVATAR_BODY = 4 * 1024 * 1024 + 1;

export const isSkyIDPath = (p) => p === "/id" || p.startsWith("/id/") || p.startsWith("/skyid/");

function cookies(req) {
  const out = {};
  for (const part of String(req.headers.cookie || "").split(";")) {
    const i = part.indexOf("=");
    if (i > 0) out[part.slice(0, i).trim()] = decodeURIComponent(part.slice(i + 1).trim());
  }
  return out;
}
const setCookie = (name, value, maxAge, p = "/") =>
  `${name}=${encodeURIComponent(value)}; Path=${p}; Max-Age=${maxAge}; HttpOnly; Secure; SameSite=Lax`;

async function readBody(req, max) {
  const chunks = [];
  let size = 0;
  for await (const c of req) { size += c.length; if (size > max) return null; chunks.push(c); }
  return Buffer.concat(chunks);
}
async function readJSON(req) {
  const b = await readBody(req, MAX_BODY);
  if (b === null) return { tooBig: true };
  try { return { json: b.length ? JSON.parse(b.toString("utf8")) : {} }; } catch { return { json: null }; }
}

/**
 * @param sky        createSkyID(...)
 * @param o.site     (name) → {buf, type} | null: the site's own files (id.html, id.css, id.js)
 * @param o.writeTokenOK (req) → bool
 * @param o.audit    ({ip, m, p, s, why}) → void
 */
export function createSkyIDRoutes(sky, { site, writeTokenOK, audit = () => {}, donate = null, collection = null, oauth = null, font = null }) {
  // «Мои донаты» (part 7): the SkyID's rights and its orders, with the recipients' @usernames
  async function donations(id) {
    const orders = donate ? await donate.ordersOf(id) : [];
    const names = {};
    for (const o of orders) if (!(o.sky in names)) names[o.sky] = (await sky.account(o.sky))?.username || null;
    return { sky_id: id, rights: await sky.rightsView(id), orders: orders.slice(0, 50).map((o) => donate.view(o, id, names)) };
  }
  return async function route(req, res, p, { ip, local }) {
    const send = (status, body, extra = {}) => {
      res.writeHead(status, { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", ...extra });
      res.end(req.method === "HEAD" ? undefined : JSON.stringify(body));
    };
    const redirect = (to, extra = {}) => { res.writeHead(302, { location: to, "cache-control": "no-store", ...extra }); res.end(); };
    const get = req.method === "GET" || req.method === "HEAD";
    const url = new URL(req.url, "http://x");
    const jar = cookies(req);
    const agent = String(req.headers["user-agent"] || "").slice(0, 120);

    // ---- the site's pages and files --------------------------------------------------------------------------------
    // 22.12: the privacy page, the public home page and the terms Google asks for (Google sign-in, brand verification)
    if (get && (p === "/id" || p === "/id/" || /^\/id\/link\/[a-z0-9]{16}$/.test(p) || p === "/id/authorize" || p === "/id/privacy" || p === "/id/about" || p === "/id/terms")) {
      const page = await site({ "/id/privacy": "privacy.html", "/id/about": "about.html", "/id/terms": "terms.html" }[p] || "id.html");
      if (!page) return send(404, { error: "not_found" });
      res.writeHead(200, { "content-type": "text/html; charset=utf-8", "cache-control": "no-store",
        "content-security-policy": "default-src 'none'; img-src 'self' https: data: blob:; font-src 'self'; style-src 'self'; script-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'self'; frame-ancestors 'none'",
        "referrer-policy": "no-referrer", "x-content-type-options": "nosniff" });
      return res.end(req.method === "HEAD" ? undefined : page.buf);
    }
    const file = /^\/id\/static\/(id\.(?:css|js)|sky\.svg|(?:nunito-(?:lat|cyr)|jakarta-lat)\.woff2|badge\/[a-z0-9_]{1,40}\.png|app\/(?:skystore|skytok|skyclient)\.png)$/.exec(p);
    if (get && file) {
      const f = await site(file[1]);
      if (!f) return send(404, { error: "not_found" });
      res.writeHead(200, { "content-type": f.type, "cache-control": f.type === "font/woff2" ? "public, max-age=2592000, immutable" : f.type === "image/png" ? "public, max-age=86400" : "public, max-age=300", "x-content-type-options": "nosniff" });
      return res.end(req.method === "HEAD" ? undefined : f.buf);
    }
    // nick fonts for the previews in «Значки и награды» (the same files the mod downloads)
    const ff = /^\/id\/static\/font\/([a-z0-9]{2,20})\.ttf$/.exec(p);
    if (get && ff && font) {
      const buf = await font(ff[1]);
      if (!buf) return send(404, { error: "not_found" });
      res.writeHead(200, { "content-type": "font/ttf", "cache-control": "public, max-age=2592000", "x-content-type-options": "nosniff" });
      return res.end(req.method === "HEAD" ? undefined : buf);
    }

    // ---- apps of developers: token, revocation, API (part 6, skyid-oauth.mjs). Called by the apps' servers and by
    // mobile apps, never with the site's cookie; any origin may call them.
    if (oauth && (p === "/skyid/oauth/token" || p === "/skyid/oauth/revoke" || p.startsWith("/skyid/api/v1/"))) {
      const cors = { "access-control-allow-origin": "*", "access-control-allow-headers": "authorization, content-type", "access-control-allow-methods": "GET, POST, OPTIONS", "access-control-max-age": "600" };
      if (req.method === "OPTIONS") { res.writeHead(204, cors); return res.end(); }
      let body = {};
      if (req.method === "POST") {
        const raw = await readBody(req, MAX_BODY);
        if (raw === null) return send(413, { error: "invalid_request", error_description: "body too large" }, cors);
        const text = raw.toString("utf8");
        if (String(req.headers["content-type"] || "").includes("application/json")) { try { body = JSON.parse(text || "{}") || {}; } catch { return send(400, { error: "invalid_request", error_description: "bad json" }, cors); } }
        else body = Object.fromEntries(new URLSearchParams(text));
      }
      const basic = /^Basic ([A-Za-z0-9+/=]{4,400})$/.exec(String(req.headers.authorization || ""))?.[1] || null;
      let r;
      if (p === "/skyid/oauth/token" && req.method === "POST") r = await oauth.token(body, basic);
      else if (p === "/skyid/oauth/revoke" && req.method === "POST") r = await oauth.revoke(body, basic);
      else if (p.startsWith("/skyid/api/v1/")) r = await oauth.apiCall(req.method === "HEAD" ? "GET" : req.method, p.slice("/skyid/api/v1".length), req.headers.authorization, body);
      else r = { status: 405, body: { error: "invalid_request" } };
      if (r.status >= 400) audit({ ip, m: req.method, p, s: r.status, why: "oauth " + (r.body?.error || "") });
      const extra = r.status === 401 && p.startsWith("/skyid/api/") ? { "www-authenticate": `Bearer error="${r.body.error}"` } : {};
      return send(r.status, r.body, { ...cors, ...extra });
    }
    const av = /^\/id\/avatar\/([^/]+)$/.exec(p);
    if (get && av) {
      const f = await sky.avatarFile(av[1]);
      if (!f) return send(404, { error: "not_found" });
      res.writeHead(200, { "content-type": f.type, "cache-control": "public, max-age=86400", "x-content-type-options": "nosniff",
        "content-security-policy": "default-src 'none'" });
      return res.end(req.method === "HEAD" ? undefined : f.buf);
    }

    // ---- public ---------------------------------------------------------------------------------------------------------
    const pub = /^\/skyid\/public\/(\d{6,12})\.json$/.exec(p);
    if (get && pub) {
      const a = await sky.account(pub[1]);
      if (!a) return send(404, { error: "not_found" });
      const card = await sky.publicOf(a);
      if (!card) return send(410, { error: "unavailable" });
      // 21.12 (owner, Saved 334038): who gets the donation — the TikToks of this SkyID (no uid, at most 4, https avatars);
      // an empty list means nothing is linked and the mod does not offer to pay. Here only, not in publicOf: apps with
      // the «profile» scope must not see the TikToks.
      const tiktok = (await sky.tiktoks(a.id)).slice(0, 4).map((t) => ({ handle: t.handle || null, nick: t.nick || null,
        avatar: typeof t.avatar === "string" && /^https:\/\/[^\s"<>]{1,500}$/.test(t.avatar) ? t.avatar : null }));
      return send(200, { ...card, tiktok }, { "access-control-allow-origin": "*" });
    }

    // ---- donations by SkyID (part 7) -------------------------------------------------------------------------------------
    if (get && p === "/skyid/donate/catalog.json") return send(200, donate ? donate.catalog() : { items: [], any_url: null, auto: false });
    const ds = /^\/skyid\/donate\/order\/(sd[0-9a-f]{20})$/.exec(p);
    if (get && ds) {
      if (!donate) return send(404, { error: "not_found" });
      const o = await donate.orderState(ds[1], {});
      if (o.status === 200) o.body.recipient.username = (await sky.account(o.body.recipient.sky_id))?.username || null;
      return send(o.status, o.body);
    }
    if (p === "/skyid/donate/order" && req.method === "POST") {
      if (!donate) { req.resume(); return send(404, { error: "not_found" }); }
      const { json, tooBig } = await readJSON(req);
      if (tooBig || !json || typeof json !== "object") return send(400, { error: "bad_body" });
      const to = String(json.recipient_sky_id ?? "").trim();
      if (!/^\d{6,12}$/.test(to)) return send(404, { error: "not_found" });
      const a = await sky.account(to);
      if (!a) return send(404, { error: "not_found" });
      const recipient = await sky.publicOf(a);
      if (!recipient) return send(410, { error: "unavailable" });
      // the payer, for the history only: the mod's verified UID, or the site's signed-in SkyID
      const payer = {};
      if (json.uid !== undefined && json.uid !== null && json.uid !== "") {
        const uid = String(json.uid);
        if (!/^\d{1,30}$/.test(uid)) return send(400, { error: "bad_uid" });
        if (!(await sky.modVerified(uid, req.headers["x-skytok-verify"]))) { audit({ ip, m: "POST", p, s: 401, why: "skyid verify" }); return send(401, { error: "bad_verify" }); }
        payer.uid = uid; payer.sky = (await sky.skyOfTikTok(uid)) || undefined;
      } else if (req.headers["x-skyid"] === "1") {
        const s = await sky.session(jar[COOKIE]);
        if (s) payer.sky = s.sky;
      }
      const r = await donate.skyOrder({ recipient, item: String(json.item || "supporter"), sumRub: json.sum_rub, payer });
      return send(r.status, r.body);
    }

    // ---- the bot: somebody pressed Start on sid_<code> ------------------------------------------------------------------
    const bt = /^\/skyid\/bot\/tg\/([a-z0-9]{16})$/.exec(p);
    if (bt && req.method === "POST") {
      if (!local || !writeTokenOK(req)) { req.resume(); return send(401, { error: "bad token" }); }
      const { json } = await readJSON(req);
      const r = await sky.tgConfirm(bt[1], json || {});
      return send(r.status, r.body);
    }

    // ---- the mod --------------------------------------------------------------------------------------------------------
    if (p.startsWith("/skyid/mod/") && req.method === "POST") {
      const { json, tooBig } = await readJSON(req);
      if (tooBig || !json || typeof json !== "object") return send(400, { error: "bad_body" });
      const uid = String(json.uid ?? "");
      if (!/^\d{1,30}$/.test(uid)) return send(400, { error: "bad_uid" });
      if (!(await sky.modVerified(uid, req.headers["x-skytok-verify"]))) { audit({ ip, m: "POST", p, s: 401, why: "skyid verify" }); return send(401, { error: "bad_verify" }); }
      if (p === "/skyid/mod/status") {
        const id = await sky.skyOfTikTok(uid);
        const a = id && await sky.account(id);
        // a migrated SkyID nobody can sign in to is offered to be linked again (the link moves it, skyid.mjs absorbInto)
        if (!a || a.status === "deleted" || await sky.unclaimed(id)) return send(200, { linked: false });
        const t = (await sky.tiktoks(id)).find((x) => x.uid === uid);
        if (t && !t.badged) await sky.modSeen(id, uid).catch((e) => console.error("skyid badge:", e.message));
        const card = (await sky.publicOf({ ...a, status: "active" }));
        return send(200, { linked: true, ...card, linked_at: t?.linked || null, status: a.status });
      }
      if (p === "/skyid/mod/link") {
        const r = await sky.linkRequest({ uid, handle: json.handle, nick: json.nick, avatar: json.avatar });
        return send(r.status, r.body);
      }
      const lr = /^\/skyid\/mod\/link\/([A-Za-z0-9_-]{10,40})$/.exec(p);
      if (lr) { const r = await sky.linkState(uid, lr[1]); return send(r.status, r.body); }
      if (p === "/skyid/mod/donations") {
        const id = await sky.skyOfTikTok(uid);
        if (!id) return send(404, { error: "not_linked" });
        return send(200, await donations(id));
      }
      if (p === "/skyid/mod/unlink") {
        if (json.confirm !== true) return send(400, { error: "confirm" });
        const id = await sky.skyOfTikTok(uid);
        if (!id) return send(404, { error: "not_linked" });
        const r = await sky.detachTikTok(id, uid, "mod");
        return send(r.status, r.body);
      }
      return send(404, { error: "not_found" });
    }

    // ---- Google ---------------------------------------------------------------------------------------------------------
    if (get && p === "/id/auth/google") {
      const purpose = url.searchParams.get("purpose") === "add" ? "add" : "login";
      let skyId = null;
      if (purpose === "add") {
        const s = await sky.session(jar[COOKIE]);
        if (!s) return redirect("/id/");
        skyId = s.sky;
      }
      const r = await sky.googleStart(purpose, skyId, url.searchParams.get("back"));
      if (r.status !== 302) return redirect("/id/?error=google_off");
      return redirect(r.redirect, { "set-cookie": setCookie(GBIND, r.bind, 600, "/id/auth/") });
    }
    if (get && p === "/id/auth/google/callback") {
      const r = await sky.googleCallback(url.searchParams, jar[GBIND], agent);
      const out = [setCookie(GBIND, "", 0, "/id/auth/")];
      if (r.token) out.push(setCookie(COOKIE, r.token, 60 * 86400));
      if (r.redirect) return redirect(r.redirect, { "set-cookie": out });
      audit({ ip, m: "GET", p, s: r.status, why: "google" });
      return redirect("/id/?error=" + encodeURIComponent(r.error || "google"), { "set-cookie": out });
    }

    // ---- the site's API -------------------------------------------------------------------------------------------------
    if (!p.startsWith("/id/api/")) return send(404, { error: "not_found" });
    const api = p.slice("/id/api".length);
    if (!get && req.headers["x-skyid"] !== "1") { req.resume(); return send(403, { error: "csrf" }); }

    // sign-in with Telegram (no session needed to start one for "login")
    if (api === "/login/telegram" && req.method === "POST") {
      const { json } = await readJSON(req);
      const purpose = json?.purpose === "add" ? "add" : "login";
      let skyId = null;
      if (purpose === "add") { const s = await sky.session(jar[COOKIE]); if (!s) return send(401, { error: "signin" }); skyId = s.sky; }
      return send(200, await sky.tgStart(purpose, skyId));
    }
    const tp = /^\/login\/telegram\/([A-Za-z0-9_-]{20,40})(\/cancel)?$/.exec(api);
    if (tp) {
      if (tp[2] && req.method === "POST") { const r = await sky.tgCancel(tp[1]); return send(r.status, r.body); }
      if (get) {
        const r = await sky.tgPoll(tp[1], agent);
        return send(r.status, r.body, r.token ? { "set-cookie": setCookie(COOKIE, r.token, 60 * 86400) } : {});
      }
    }
    if (get && api === "/providers") return send(200, { telegram: sky.providerReady("telegram"), google: sky.providerReady("google") });
    const un = /^\/username\/([^/]{1,40})$/.exec(api);
    if (get && un) {
      const { usernameProblem } = await import("./skyid.mjs");
      const s = await sky.session(jar[COOKIE]);
      const u = decodeURIComponent(un[1]).toLowerCase();
      const why = usernameProblem(u);
      return send(200, why ? { free: false, message: why } : { free: await sky.usernameFree(u, s?.sky), message: null });
    }

    // 22.12: the TikTok a link from the mod is for, shown on the sign-in page too (the code is 16 random characters;
    // only what the profile shows anyway: nick, @handle, avatar, state)
    const lkp = /^\/link\/([a-z0-9]{16})\/card$/.exec(api);
    if (get && lkp) {
      const v = await sky.linkView(lkp[1]);
      return v ? send(200, { nick: v.nick || "", handle: v.handle || "", avatar: v.avatar || null, state: v.state }) : send(404, { error: "not_found" });
    }
    const s = await sky.session(jar[COOKIE]);
    if (!s) { if (!get) req.resume(); return send(401, { error: "signin" }); }
    const a = await sky.account(s.sky);
    if (!a || a.status === "deleted") return send(401, { error: "signin" }, { "set-cookie": setCookie(COOKIE, "", 0) });

    if (get && api === "/me") return send(200, await sky.full(a, s));
    if (get && api === "/donations") return send(200, await donations(a.id));
    if (get && api === "/collection") {
      if (!collection) return send(404, { error: "not_found" });
      try { return send(200, await collection.view(a.id)); } catch (e) { console.error("skyid collection:", e.message); return send(500, { error: "collection", message: "Не получилось загрузить коллекцию." }); }
    }
    if (get && api === "/consents") return send(200, { apps: oauth ? await oauth.connected(a.id) : [] });
    const cs = /^\/consents\/(sky_[a-z0-9]{20})$/.exec(api);
    if (cs && req.method === "DELETE" && oauth) { const r = await oauth.withdraw(a.id, cs[1]); return send(r.status, r.body); }
    if (api === "/logout" && req.method === "POST") {
      await sky.closeSession(s.key);
      return send(200, { ok: true }, { "set-cookie": setCookie(COOKIE, "", 0) });
    }
    if (api === "/sessions/logout-all" && req.method === "POST") { await sky.closeSessions(s.sky, s.key); return send(200, { ok: true }); }
    const sd = /^\/sessions\/([A-Za-z0-9_-]{6,20})$/.exec(api);
    if (sd && req.method === "DELETE") {
      const one = (await sky.sessionsOf(s.sky)).find((x) => x.id === sd[1]);
      if (!one) return send(404, { error: "not_found" });
      await sky.closeSession(one.key);
      return send(200, { ok: true }, one.key === s.key ? { "set-cookie": setCookie(COOKIE, "", 0) } : {});
    }
    if (api === "/reactivate" && req.method === "POST") { const r = await sky.reactivate(s.sky); return send(r.status, r.body); }
    if (api === "/delete" && req.method === "POST") {
      const { json } = await readJSON(req);
      const r = await sky.deleteAccount(s, json?.username);
      return send(r.status, r.body, r.status === 200 ? { "set-cookie": setCookie(COOKIE, "", 0) } : {});
    }
    if (a.status !== "active") { if (!get) req.resume(); return send(403, { error: "deactivated", message: "Аккаунт отключён. Восстановите его, чтобы продолжить." }); }

    if ((api === "/setup" || api === "/profile") && req.method === "POST") {
      const { json, tooBig } = await readJSON(req);
      if (tooBig || !json) return send(400, { error: "bad_body" });
      const r = await sky.saveProfile(s.sky, json, { setup: api === "/setup" });
      return send(r.status, r.body);
    }
    if (api === "/avatar" && (req.method === "PUT" || req.method === "DELETE")) {
      const buf = req.method === "PUT" ? await readBody(req, AVATAR_BODY) : Buffer.alloc(0);
      if (buf === null) return send(413, { error: "too_big", message: "Картинка больше 4 МБ." });
      const r = await sky.setAvatar(s.sky, buf);
      return send(r.status, r.body);
    }
    const md = /^\/methods\/(telegram|google)$/.exec(api);
    if (md && req.method === "DELETE") { const r = await sky.removeMethod(s.sky, md[1]); return send(r.status, r.body); }
    if (api === "/deactivate" && req.method === "POST") { const r = await sky.deactivate(s.sky); return send(r.status, r.body); }
    const lk = /^\/link\/([a-z0-9]{16})$/.exec(api);
    if (lk && get) { const v = await sky.linkView(lk[1]); return v ? send(200, v) : send(404, { error: "not_found" }); }
    if (lk && req.method === "POST") { const r = await sky.linkConfirm(s.sky, lk[1]); return send(r.status, r.body); }
    // «Значки и награды»: the transfer between two TikToks of this SkyID (skyid-collection.mjs)
    if ((api === "/transfer/preview" || api === "/transfer") && req.method === "POST" && collection) {
      const { json, tooBig } = await readJSON(req);
      if (tooBig || !json || typeof json !== "object") return send(400, { error: "bad_body" });
      const r = api === "/transfer" ? await collection.transfer(a.id, json) : await collection.preview(a.id, json);
      if (api === "/transfer") audit({ ip, m: "POST", p, s: r.status, why: "skyid transfer" });
      return send(r.status, r.body);
    }
    // 21.12 (owner: «удали эту фигню с id разработчика»): «Разработчикам» is gone, people cannot make OAuth apps
    if (api.startsWith("/dev/apps")) return send(404, { error: "not_found" });
    // the consent screen (skyid-oauth.mjs) stays for Sky's own apps
    if (oauth && api === "/oauth/authorize") {
      if (get) { const r = await oauth.consentView(a.id, Object.fromEntries(url.searchParams)); return send(r.status, r.body); }
      if (req.method === "POST") {
        const { json, tooBig } = await readJSON(req);
        if (tooBig || !json || typeof json !== "object") return send(400, { error: "bad_body" });
        const r = await oauth.approve(a.id, json);
        return send(r.status, r.body);
      }
    }
    const tk = /^\/tiktok\/(\d{1,30})$/.exec(api);
    if (tk && req.method === "DELETE") { const r = await sky.detachTikTok(s.sky, tk[1], "site"); return send(r.status, r.body); }
    if (!get) req.resume();
    return send(404, { error: "not_found" });
  };
}
