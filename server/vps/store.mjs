// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyStore catalog on the server (19.12, owner: «заявки должны работать с таким же интерфейсом и функциями, как в эталонном
// сторе … вкладки Sky и Другие приложения … галочка … перед подтверждением заявки я могу скачать приложение»).
//
// An app is proposed (a request), then its author fills in the page and uploads releases (IPA). A moderator looks at
// requests and releases in two queues: an app enters the catalog when its request is approved, a release reaches the
// app's feed (/apps/<id>/releases.json, app-release.py) when the release is approved. Before deciding, a moderator
// downloads the uploaded IPA. The owner's own releases go out at once. Only the owner puts an app into «Sky» (the first
// tab, our own) and gives it the check mark everyone sees. A test request goes through the same steps and never enters
// the catalog.
//
//   GET  /store/config.json                 the store's data (store-config.json beside this file), signed
//   GET  /store/media/<file>                icons and banners
//   GET  /store/unreviewed.json?offset=&limit=  everyone: apps nobody has reviewed yet (the third tab), page by page
//   GET  /store/apps/mine.json              session: my apps (any status) with their releases
//   POST /store/apps                        session: a request {name, bundle, source, license, summary, description, icon, banner?, test?}
//   GET  /store/apps/<id>.json              session: one app for its author or a moderator (all releases)
//   POST /store/apps/<id>                   the author or a moderator: {name, summary{}, description{}, source, license, buttons[]}
//   POST /store/apps/<id>/releases          the author: {version, notes{}, beta} → {id} (a draft until its file comes)
//   PUT  /store/releases/<rid>/file         the IPA (server.mjs streams it here, see upload())
//   GET  /store/releases/<rid>/file         the author or a moderator downloads an IPA that is not published yet
//   GET  /store/queue.json                  moderators: {apps: requests waiting, releases: releases waiting}
//   GET  /store/admin/apps.json?status=&q=  moderators: every app
//   POST /store/admin/apps/<id>             {action: approve | reject | hide | delete | official | unofficial | verify | unverify, note?}
//   POST /store/admin/releases/<rid>        {action: approve | reject, note?}
//   POST /store/products/<id>/media         the author or the owner: {icon?: base64, banner?: base64 | null}
// Texts in several languages are {main, ru, uk, en, be}: "main" as written, the rest translations.
// An app waiting for review is shown to everyone in «Непроверенные» with its waiting releases: their feed is
// /apps/<id>/releases.json made here (unreviewedFeed) and signed like the others, the IPA comes from /store/releases/<rid>/file.

import fs from "node:fs";
import fsp from "node:fs/promises";
import path from "node:path";
import crypto from "node:crypto";

const UID_RE = /^\d{1,30}$/;
const APP_RE = /^[a-z0-9-]{1,32}$/;
const REL_RE = /^[0-9a-f]{12}$/;
const BUNDLE_RE = /^[A-Za-z0-9][A-Za-z0-9.-]{1,154}$/;
const ICON_MAX = 256 * 1024, BANNER_MAX = 600 * 1024;
export const IPA_MAX = 400 * 1024 * 1024;
const LANG_KEYS = ["main", "ru", "uk", "en", "be"];
const PENDING_PER_USER = 3, APPS_PER_USER = 20, PER_DAY = 6, APPS_MAX = 2000, RELEASES_PER_APP = 30;
const RESERVED = new Set(["skytok", "skyclient", "skystore", "store", "apps", "admin", "beta", "test", "new", "mine", "queue"]);
const CONFIG_FILE = new URL("./store-config.json", import.meta.url);

export const isStorePath = (p) =>
  p === "/store/config.json" || p === "/store/apps" || p === "/store/apps/mine.json" || p === "/store/queue.json" ||
  p === "/store/admin/apps.json" || p === "/store/unreviewed.json" ||
  /^\/store\/apps\/[a-z0-9-]{1,32}(\.json|\/releases)?$/.test(p) || /^\/store\/admin\/(apps\/[a-z0-9-]{1,32}|releases\/[0-9a-f]{12})$/.test(p) ||
  /^\/store\/products\/[a-z0-9-]{1,32}\/media$/.test(p) || /^\/store\/media\/[a-z0-9-]{1,40}-\d{13}\.(png|jpg)$/.test(p);
/// Served by server.mjs itself (the body is a large file): upload and download of a release's IPA.
export const RELEASE_FILE = /^\/store\/releases\/([0-9a-f]{12})\/file$/;

const clean = (s, max) => String(s ?? "").normalize("NFC").replace(/\r\n?/g, "\n")
  .replace(/[\u0000-\u0008\u000B-\u001F\u007F​-‏‪-‮⁦-⁩]/g, "").trim().slice(0, max);
const oneLine = (s, max) => clean(s, max).replace(/\s+/g, " ");
const err = (status, error) => Object.assign(new Error(error), { status, error });

/// https links only; Telegram only on t.me. null = none, throws on a bad one.
function link(v, { telegram = false, need = false } = {}) {
  if (v === null || v === undefined || String(v).trim() === "") { if (need) throw err(400, "bad_link"); return null; }
  let u;
  try { u = new URL(String(v).trim()); } catch { throw err(400, "bad_link"); }
  if (u.protocol !== "https:" || u.username || u.password || String(v).length > 300) throw err(400, "bad_link");
  if (telegram && !["t.me", "telegram.me"].includes(u.hostname.toLowerCase())) throw err(400, "bad_link");
  return u.toString();
}

/// {main, ru, …} from a client's object (or a plain string = main).
function texts(v, max) {
  const out = {};
  if (typeof v === "string") v = { main: v };
  if (!v || typeof v !== "object" || Array.isArray(v)) return out;
  for (const k of LANG_KEYS) { const t = clean(v[k], max + 1); if (t) { if (t.length > max) throw err(400, "too_long"); out[k] = t; } }
  return out;
}
/// For the catalog: one text per language, the main one where there is no translation.
export function localized(t) {
  const main = t?.main || t?.ru || t?.en || "";
  if (!main) return {};
  return { ru: t.ru || main, en: t.en || main, uk: t.uk || t.ru || main, be: t.be || t.ru || main };
}

function buttons(list) {
  if (list === undefined) return undefined;
  if (!Array.isArray(list) || list.length > 8) throw err(400, "bad_buttons");
  return list.map((b) => {
    const title = oneLine(b?.title, 31);
    if (!title || title.length > 30) throw err(400, "bad_buttons");
    const url = b?.url ? link(b.url) : null;
    const text = url ? "" : clean(b?.text, 4001);
    if (!url && (!text || text.length > 4000)) throw err(400, "bad_buttons");
    return url ? { title, url } : { title, text };
  });
}

/// A picture from base64: PNG or JPEG, its size read from the header. {buf, ext, w, h} or {error}.
export function picture(b64, max) {
  if (typeof b64 !== "string" || !b64) return { error: "no_image" };
  if (b64.length > Math.ceil(max / 3) * 4 + 8) return { error: "image_too_large" };
  const buf = Buffer.from(b64, "base64");
  if (buf.length < 32) return { error: "bad_image" };
  if (buf.length > max) return { error: "image_too_large" };
  if (buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) && buf.toString("latin1", 12, 16) === "IHDR")
    return { buf, ext: "png", w: buf.readUInt32BE(16), h: buf.readUInt32BE(20) };
  if (buf[0] === 0xFF && buf[1] === 0xD8) {
    let i = 2;
    while (i + 9 < buf.length) {
      if (buf[i] !== 0xFF) { i++; continue; }
      const mk = buf[i + 1];
      if (mk === 0xD8 || mk === 0x01 || (mk >= 0xD0 && mk <= 0xD7)) { i += 2; continue; }
      const len = buf.readUInt16BE(i + 2);
      if (mk >= 0xC0 && mk <= 0xCF && ![0xC4, 0xC8, 0xCC].includes(mk))
        return { buf, ext: "jpg", w: buf.readUInt16BE(i + 7), h: buf.readUInt16BE(i + 5) };
      if (len < 2) break;
      i += 2 + len;
    }
  }
  return { error: "bad_image" };
}
export function iconOK(p) { return p.w >= 64 && p.w <= 2048 && p.h >= 64 && p.h <= 2048 && Math.abs(p.w / p.h - 1) <= 0.1; }
export function bannerOK(p) { return p.w >= 480 && p.w <= 3000 && p.h >= 160 && p.w / p.h >= 1.5 && p.w / p.h <= 3.5; }

/// App id from a name: latin letters, digits and dashes; a free one.
export function slug(name, taken) {
  const tr = { а: "a", б: "b", в: "v", г: "g", д: "d", е: "e", ё: "e", ж: "zh", з: "z", и: "i", й: "y", к: "k", л: "l", м: "m",
    н: "n", о: "o", п: "p", р: "r", с: "s", т: "t", у: "u", ф: "f", х: "h", ц: "c", ч: "ch", ш: "sh", щ: "sch", ы: "y", э: "e",
    ю: "yu", я: "ya", і: "i", ї: "yi", є: "ye", ў: "u", ґ: "g" };
  let base = String(name).toLowerCase().split("").map((c) => tr[c] ?? c).join("")
    .normalize("NFKD").replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").slice(0, 24).replace(/-+$/, "");
  if (base.length < 2 || RESERVED.has(base)) base = "app";
  if (!taken.has(base) && base !== "app") return base;
  for (;;) {
    const id = `${base}-${crypto.randomBytes(3).toString("hex")}`;
    if (!taken.has(id)) return id;
  }
}

/// Moderators: the owner and the developers the owner gave the badge to (the same rule as the beta).
export function modRole(uid, badges) {
  const owner = String(badges?._owner || "");
  if (!UID_RE.test(String(uid)) || !UID_RE.test(owner)) return null;
  if (uid === owner) return "owner";
  const e = badges[uid];
  const list = e && Array.isArray(e.badges) ? e.badges : [];
  if (list.includes("developer") && String(e.grants?.developer?.by || "") === owner) return "developer";
  return null;
}

/// Old submissions (store/subs, 19.12 morning) as apps of the new kind; run once when store/apps does not exist yet.
function migrate(subs) {
  const apps = {};
  for (const s of Object.values(subs || {})) {
    const id = s.product || slug(s.name, new Set(Object.keys(apps)));
    apps[id] = {
      id, uid: s.uid, author_name: s.author_name || "", status: s.status === "withdrawn" || s.status === "removed" ? "hidden" : s.status,
      official: false, verified: false, test: !!s.test, name: s.name, bundle: "", source: s.source || null, license: "",
      summary: {}, description: { main: s.description }, buttons: s.telegram ? [{ title: "Telegram", url: s.telegram }] : [],
      icon: s.icon || null, banner: s.banner || null, note: s.reason || "", created: s.created, updated: s.updated,
    };
  }
  return apps;
}

export function createStore({ kv, serialized, json, event = () => {}, now = () => Date.now(), uploads, publish, inspect, purge }) {
  let cache = { at: 0, list: null };
  const invalidate = () => { cache = { at: 0, list: null }; };
  const readDoc = async (key) => { try { return (await kv.get(key, "json")) || {}; } catch { return {}; } };
  const iso = () => new Date(now()).toISOString();

  async function appsDoc() {
    const raw = await kv.get("store/apps", "json").catch(() => null);
    if (raw) return raw;
    return migrate(await readDoc("store/subs"));
  }
  const saveApps = (apps) => kv.put("store/apps", JSON.stringify(apps));
  const relsDoc = () => readDoc("store/releases");
  const saveRels = (r) => kv.put("store/releases", JSON.stringify(r));
  const fileOf = (rid) => path.join(uploads || "/nonexistent", `${rid}.ipa`);

  async function saveMedia(prefix, p, old) {
    const name = `${prefix.slice(0, 40)}-${now()}.${p.ext}`;
    await kv.put(`pmedia/${name}`, p.buf);
    await dropMedia(old);
    return `/store/media/${name}`;
  }
  async function dropMedia(p) {
    const m = typeof p === "string" && p.match(/^\/store\/media\/([a-z0-9-]{1,40}-\d{13}\.(png|jpg))$/);
    if (m) await kv.delete(`pmedia/${m[1]}`).catch(() => {});
  }

  /// What an app looks like to its author and moderators (and in the queue).
  function full(a, rels, all) {
    const list = Object.values(rels).filter((r) => r.app === a.id && (all || r.status === "approved"))
      .sort((x, y) => String(y.created).localeCompare(String(x.created)))
      .map(({ by, ...r }) => r);
    return { ...a, releases: list };
  }

  /// An app as the catalog shows it (the approved ones in /products.json, the waiting ones in /store/unreviewed.json).
  const entry = (a) => ({
    id: a.id, name: a.name, kind: "app", icon: a.icon || null, banner: a.banner || null,
    author: { name: a.author_name || "", uid: a.uid }, telegram: null, source: a.source || null, site: null,
    license: a.license || null, bundle: a.bundle || null, summary: localized(a.summary), description: localized(a.description),
    buttons: a.buttons || [], verified: !!a.verified, official: !!a.official, community: true,
    ...(a.status === "pending" ? { unreviewed: true } : {}),
  });
  /// Waiting releases of a waiting app that may be installed by anyone (newest first).
  const unchecked = (a, rels) => a.status === "pending" && !a.test
    ? Object.values(rels).filter((r) => r.app === a.id && r.status === "pending" && r.sha256 && fs.existsSync(fileOf(r.id)))
      .sort((x, y) => String(y.uploaded || "").localeCompare(String(x.uploaded || "")))
    : [];

  /// The feed of a waiting app, in app-release.py's format; null when it has no such release.
  async function unreviewedFeed(id) {
    const a = (await appsDoc())[id];
    if (!a) return null;
    const list = unchecked(a, await relsDoc()).slice(0, 5);
    if (!list.length) return null;
    return list.map((r) => ({
      version: r.ipa_version || r.version, build: r.ipa_build || 0, bundle_id: a.bundle, published_at: r.uploaded || r.created,
      notes: localized(r.notes), unreviewed: true,
      ipa: { name: `${a.id}-${r.ipa_version || r.version}.ipa`, size: r.size, sha256: r.sha256, url: `/store/releases/${r.id}/file` }, delta: null,
    }));
  }

  /// The catalog: the built-in products, the approved apps, the authors' icons and banners on top.
  async function products(base) {
    if (cache.list && now() - cache.at < 15_000) return cache.list;
    const apps = await appsDoc();
    const media = await readDoc("store/media");
    const out = base.map((p) => ({ ...p, official: true }));
    for (const a of Object.values(apps)) {
      if (a.status !== "approved" || a.test || out.some((p) => p.id === a.id)) continue;
      out.push(entry(a));
    }
    for (const p of out) {
      const m = media[p.id];
      if (m && typeof m.icon === "string") p.icon = m.icon;
      if (m && "banner" in m) p.banner = m.banner;
    }
    cache = { at: now(), list: out };
    return out;
  }

  async function config() {
    try {
      const c = JSON.parse(await fsp.readFile(CONFIG_FILE, "utf8"));
      return c && typeof c === "object" && !Array.isArray(c) ? c : { v: 0 };
    } catch { return { v: 0 }; }
  }

  /// The release's notes for app-release.py: ru/en/uk/be with the main text where there is no translation.
  const feedNotes = (n) => { const l = localized(n); return Object.keys(l).length ? l : null; };

  /// Approve: the IPA goes to the app's feed (public, or beta for a beta release) and its upload is removed.
  async function release(r, a) {
    if (!publish) throw err(503, "publish_unavailable");
    const entry = await publish(a.id, r.beta ? "beta" : "public", fileOf(r.id), feedNotes(r.notes));
    if (entry.error) throw err(400, "publish_failed:" + String(entry.error).slice(0, 80));
    r.status = "approved";
    r.build = entry.build;
    r.published = iso();
    await fsp.rm(fileOf(r.id), { force: true });
  }

  // ---- the IPA of a release (server.mjs passes the stream and the signed-in uid) ------------------------------------
  /// May this person upload the file of release rid? → {ok} or an error status.
  async function canUpload(uid, rid) {
    const rels = await relsDoc();
    const r = rels[rid];
    if (!r) return { status: 404, error: "not_found" };
    const a = (await appsDoc())[r.app];
    if (!a || a.uid !== uid) return { status: 403, error: "forbidden" };
    if (r.status === "approved") return { status: 409, error: "already_published" };
    if (a.status === "rejected" || a.status === "hidden") return { status: 409, error: "app_closed" };
    return { ok: true, path: fileOf(rid) };
  }

  /// The file is on disk (tmp): check it is an IPA of this app, keep it, queue the release (the owner's goes out).
  async function uploaded(uid, rid, tmp, size, sha, role) {
    const meta = inspect ? await inspect(tmp) : null;
    if (!meta || meta.error) { await fsp.rm(tmp, { force: true }); return json({ error: "bad_ipa" }, 400); }
    return serialized(async () => {
      const rels = await relsDoc();
      const apps = await appsDoc();
      const r = rels[rid], a = r && apps[r.app];
      if (!r || !a || a.uid !== uid || r.status === "approved") { await fsp.rm(tmp, { force: true }); return json({ error: "forbidden" }, 403); }
      if (a.bundle && meta.bundle_id !== a.bundle) { await fsp.rm(tmp, { force: true }); return json({ error: "bundle_mismatch", bundle: meta.bundle_id }, 400); }
      if (!a.bundle) a.bundle = meta.bundle_id;
      await fsp.rename(tmp, fileOf(rid));
      Object.assign(r, { status: "pending", size, sha256: sha, ipa_version: meta.version, ipa_build: meta.build, note: "", uploaded: iso() });
      if (role === "owner") {
        try { await release(r, a); } catch (e) { r.status = "pending"; r.note = e.error || e.message; }
      }
      a.updated = iso();
      await saveRels(rels);
      await saveApps(apps);
      invalidate();
      if (r.status === "pending") event("store", `store:rel:${rid}`, `🧩 Новый выпуск на проверке: «${a.name}» ${r.version} (${(size / 1048576).toFixed(1)} МБ). SkyStore → Настройки → Модерация.`);
      return json({ ok: true, status: r.status, sha256: sha, size, version: meta.version, build: meta.build });
    });
  }

  /// A not yet published IPA for its author or a moderator, or for anyone when the app itself waits for review
  /// («Непроверенные») → path, or an error.
  async function downloadable(uid, rid, badges) {
    const rels = await relsDoc();
    const r = rels[rid];
    if (!r || !r.sha256) return { status: 404, error: "not_found" };
    const a = (await appsDoc())[r.app];
    const open = a && unchecked(a, rels).some((x) => x.id === rid);
    if (!a || (!open && (!uid || (a.uid !== uid && !modRole(uid, badges))))) return { status: uid ? 403 : 401, error: uid ? "forbidden" : "login_required" };
    if (!fs.existsSync(fileOf(rid))) return { status: 410, error: "gone" };
    return { ok: true, path: fileOf(rid), name: `${a.id}-${r.version}.ipa`.replace(/[^A-Za-z0-9._-]/g, "_") };
  }

  /// ctx: {p, m, url, body(), session() → {user} | null, badges() → badges.json, base() → products.json}
  async function handle(ctx) {
    try { return await route(ctx); } catch (e) {
      if (e.status) return json({ error: e.error || e.message }, e.status);
      throw e;
    }
  }

  async function route(ctx) {
    const { p, m } = ctx;
    if (p === "/store/config.json") {
      if (m !== "GET" && m !== "HEAD") return json({ error: "method" }, 405);
      const r = json(await config());
      r.headers.set("cache-control", "public, max-age=300");
      return r;
    }
    const md = p.match(/^\/store\/media\/([a-z0-9-]{1,40}-\d{13}\.(png|jpg))$/);
    if (md) {
      if (m !== "GET" && m !== "HEAD") return json({ error: "method" }, 405);
      const buf = await kv.get(`pmedia/${md[1]}`, "arrayBuffer");
      if (!buf) return new Response("not found", { status: 404 });
      return new Response(buf, { headers: { "content-type": md[2] === "jpg" ? "image/jpeg" : "image/png",
        "cache-control": "public, max-age=31536000, immutable", "x-content-type-options": "nosniff" } });
    }

    if (p === "/store/unreviewed.json") {
      if (m !== "GET" && m !== "HEAD") return json({ error: "method" }, 405);
      const offset = Math.max(0, Math.min(10000, parseInt(ctx.url?.searchParams.get("offset") || "0", 10) || 0));
      const limit = Math.max(1, Math.min(50, parseInt(ctx.url?.searchParams.get("limit") || "20", 10) || 20));
      const media = await readDoc("store/media");
      const all = Object.values(await appsDoc()).filter((a) => a.status === "pending" && !a.test)
        .sort((a, b) => String(b.updated).localeCompare(String(a.updated)));
      const page = all.slice(offset, offset + limit).map((a) => {
        const e = entry(a);
        if (media[a.id]?.icon) e.icon = media[a.id].icon;
        return e;
      });
      const r = json({ apps: page, next: offset + limit < all.length ? offset + limit : null });
      r.headers.set("cache-control", "no-store");
      return r;
    }

    const s = await ctx.session();
    if (!s) return json({ error: "login_required" }, 401);
    const me = s.user.uid;
    const badges = await ctx.badges();
    const role = modRole(me, badges);
    const at = iso();

    if (p === "/store/apps/mine.json" && m === "GET") {
      const apps = await appsDoc(), rels = await relsDoc();
      const mine = Object.values(apps).filter((a) => a.uid === me).sort((a, b) => String(b.updated).localeCompare(String(a.updated)));
      return json({ apps: mine.map((a) => full(a, rels, true)), moderator: role, waiting: role ? await waiting(apps, rels) : 0 });
    }

    if (p === "/store/apps" && m === "POST") {
      const b = await ctx.body();
      const name = oneLine(b.name, 41);
      if (name.length < 2 || name.length > 40) throw err(400, "bad_name");
      const bundle = String(b.bundle || "").trim();
      if (!BUNDLE_RE.test(bundle) || !bundle.includes(".")) throw err(400, "bad_bundle");
      const source = link(b.source, { need: true });
      const license = oneLine(b.license, 61);
      if (license.length > 60) throw err(400, "too_long");
      const summary = texts(b.summary, 140), description = texts(b.description, 6000);
      // 1.4.23 (owner: «иконка с баннером ставится при выкладывании приложения»)
      let icon = null, banner = null;
      if (b.icon !== undefined && b.icon !== null) {
        icon = picture(b.icon, ICON_MAX);
        if (icon.error) throw err(400, "bad_icon");
        if (!iconOK(icon)) throw err(400, "bad_icon_size");
      }
      if (b.banner !== undefined && b.banner !== null) {
        banner = picture(b.banner, BANNER_MAX);
        if (banner.error) throw err(400, "bad_banner");
        if (!bannerOK(banner)) throw err(400, "bad_banner_size");
      }
      return serialized(async () => {
        const apps = await appsDoc();
        const mine = Object.values(apps).filter((a) => a.uid === me);
        if (mine.filter((a) => a.status === "pending").length >= PENDING_PER_USER) throw err(429, "too_many_pending");
        if (mine.filter((a) => now() - Date.parse(a.created) < 86400_000).length >= PER_DAY) throw err(429, "too_many_today");
        if (mine.length >= APPS_PER_USER || Object.keys(apps).length >= APPS_MAX) throw err(429, "too_many");
        if (Object.values(apps).some((a) => a.bundle === bundle && a.status !== "rejected" && a.status !== "hidden"))
          throw err(409, "bundle_taken");
        const id = slug(name, new Set([...(await ctx.base()).map((x) => x.id), ...Object.keys(apps)]));
        apps[id] = { id, uid: me, author_name: s.user.nick || s.user.handle || "", status: "pending", official: false, verified: false,
          test: b.test === true && !!role, name, bundle, source, license, summary, description, buttons: [], icon: null, banner: null,
          note: "", created: at, updated: at };
        if (icon) apps[id].icon = await saveMedia(`a${id}`, icon, null);
        if (banner) apps[id].banner = await saveMedia(`a${id}b`, banner, null);
        await saveApps(apps);
        event("store", `store:${id}`, `🧩 Заявка в SkyStore${apps[id].test ? " (тестовая)" : ""}: «${name}» (${bundle}) от @${s.user.handle}. ` +
          "SkyStore → Настройки → Модерация.");
        return json({ ok: true, id });
      });
    }

    const am = p.match(/^\/store\/apps\/([a-z0-9-]{1,32})(\.json|\/releases)?$/);
    if (am) {
      const id = am[1];
      if (m === "GET" && am[2] === ".json") {
        const apps = await appsDoc(), a = apps[id];
        if (!a || (a.uid !== me && !role)) throw err(404, "not_found");
        return json({ app: full(a, await relsDoc(), true), mine: a.uid === me, moderator: role });
      }
      if (m === "POST" && !am[2]) {
        const b = await ctx.body();
        const patch = {};
        if (b.name !== undefined) { patch.name = oneLine(b.name, 41); if (patch.name.length < 2 || patch.name.length > 40) throw err(400, "bad_name"); }
        if (b.summary !== undefined) patch.summary = texts(b.summary, 140);
        if (b.description !== undefined) patch.description = texts(b.description, 6000);
        if (b.source !== undefined) patch.source = link(b.source, { need: true });
        if (b.license !== undefined) { patch.license = oneLine(b.license, 61); if (patch.license.length > 60) throw err(400, "too_long"); }
        if (b.buttons !== undefined) patch.buttons = buttons(b.buttons);
        return serialized(async () => {
          const apps = await appsDoc(), a = apps[id];
          if (!a) throw err(404, "not_found");
          if (a.uid !== me && !role) throw err(403, "forbidden");
          Object.assign(a, patch, { updated: at });
          await saveApps(apps);
          invalidate();
          return json({ ok: true, app: full(a, await relsDoc(), true) });
        });
      }
      if (m === "POST" && am[2] === "/releases") {
        const b = await ctx.body();
        const version = oneLine(b.version, 41);
        if (!version || version.length > 40) throw err(400, "bad_version");
        const notes = texts(b.notes, 3000);
        return serialized(async () => {
          const apps = await appsDoc(), a = apps[id];
          if (!a) throw err(404, "not_found");
          if (a.uid !== me) throw err(403, "forbidden");
          if (a.status === "rejected" || a.status === "hidden") throw err(409, "app_closed");
          const rels = await relsDoc();
          const own = Object.values(rels).filter((r) => r.app === id).sort((x, y) => String(x.created).localeCompare(String(y.created)));
          // drafts without a file and old finished ones make room; a waiting or published one stays
          while (own.length >= RELEASES_PER_APP) {
            const old = own.find((r) => r.status !== "pending");
            if (!old) throw err(429, "too_many");
            await fsp.rm(fileOf(old.id), { force: true });
            delete rels[old.id];
            own.splice(own.indexOf(old), 1);
          }
          let rid;
          do rid = crypto.randomBytes(6).toString("hex"); while (rels[rid]);
          rels[rid] = { id: rid, app: id, version, notes, beta: b.beta === true, status: "draft", note: "", created: at, by: me };
          await saveRels(rels);
          return json({ ok: true, id: rid });
        });
      }
      return json({ error: "method" }, 405);
    }

    if (p === "/store/queue.json" && m === "GET") {
      if (!role) throw err(403, "forbidden");
      const apps = await appsDoc(), rels = await relsDoc();
      const reqs = Object.values(apps).filter((a) => a.status === "pending").sort((a, b) => String(a.created).localeCompare(String(b.created)));
      const waitingRels = Object.values(rels).filter((r) => r.status === "pending" && apps[r.app])
        .sort((a, b) => String(a.uploaded || a.created).localeCompare(String(b.uploaded || b.created)));
      return json({
        apps: reqs.map((a) => full(a, rels, true)),
        releases: waitingRels.map(({ by, ...r }) => ({ ...r, app: { id: apps[r.app].id, name: apps[r.app].name, icon: apps[r.app].icon,
          status: apps[r.app].status, author_name: apps[r.app].author_name } })),
      });
    }

    if (p === "/store/admin/apps.json" && m === "GET") {
      if (!role) throw err(403, "forbidden");
      const status = ctx.url?.searchParams.get("status") || "all";
      const q = String(ctx.url?.searchParams.get("q") || "").trim().toLowerCase().slice(0, 60);
      const apps = Object.values(await appsDoc())
        .filter((a) => status === "all" || a.status === status)
        .filter((a) => !q || a.name.toLowerCase().includes(q) || String(a.bundle).toLowerCase().includes(q) || a.id.includes(q))
        .sort((a, b) => String(b.updated).localeCompare(String(a.updated))).slice(0, 200);
      return json({ apps });
    }

    const aa = p.match(/^\/store\/admin\/apps\/([a-z0-9-]{1,32})$/);
    if (aa && m === "POST") {
      if (!role) throw err(403, "forbidden");
      const b = await ctx.body();
      const action = String(b.action || ""), note = oneLine(b.note, 500);
      const states = { approve: "approved", reject: "rejected", hide: "hidden" };
      if (action === "delete") {
        return serialized(async () => {
          const apps = await appsDoc(), a = apps[aa[1]];
          if (!a) throw err(404, "not_found");
          if (a.uid === me && role !== "owner") throw err(403, "own_submission");
          const rels = await relsDoc();
          for (const r of Object.values(rels)) if (r.app === a.id) { await fsp.rm(fileOf(r.id), { force: true }); delete rels[r.id]; }
          await dropMedia(a.icon);
          await dropMedia(a.banner);
          // 21.12 (owner, Saved 333584: «полностью удалятся»): its reviews go too (never the built-in products')
          if (!["skytok", "skyclient", "skystore"].includes(a.id)) await kv.delete(`reviews/${a.id}`).catch(() => {});
          delete apps[a.id];
          await saveRels(rels);
          await saveApps(apps);
          if (purge) await purge(a.id);
          invalidate();
          event("store", `store:${a.id}:delete`, `🧩 «${a.name}» удалено из SkyStore.`);
          return json({ ok: true, deleted: a.id });
        });
      }
      const flags = { official: ["official", true], unofficial: ["official", false], verify: ["verified", true], unverify: ["verified", false] };
      if (!states[action] && !flags[action]) throw err(400, "bad_action");
      // «Sky» and the check mark are the owner's; a developer does not approve their own app
      if (flags[action] && role !== "owner") throw err(403, "owner_only");
      return serialized(async () => {
        const apps = await appsDoc(), a = apps[aa[1]];
        if (!a) throw err(404, "not_found");
        if (states[action]) {
          if (a.uid === me && role !== "owner") throw err(403, "own_submission");
          a.status = states[action];
          a.note = action === "approve" ? "" : note;
          a.reviewed_by = me;
        } else {
          a[flags[action][0]] = flags[action][1];
        }
        a.updated = at;
        await saveApps(apps);
        invalidate();
        if (states[action]) event("store", `store:${a.id}:${action}`, `🧩 «${a.name}»: ${{ approve: a.test ? "тестовая заявка одобрена (в каталог не идёт)" : "одобрено, в каталоге",
          reject: "отклонено", hide: "скрыто" }[action]}.`);
        return json({ ok: true, app: full(a, await relsDoc(), true) });
      });
    }

    const ar = p.match(/^\/store\/admin\/releases\/([0-9a-f]{12})$/);
    if (ar && m === "POST") {
      if (!role) throw err(403, "forbidden");
      const b = await ctx.body();
      const action = String(b.action || ""), note = oneLine(b.note, 500);
      if (action !== "approve" && action !== "reject") throw err(400, "bad_action");
      return serialized(async () => {
        const rels = await relsDoc(), apps = await appsDoc();
        const r = rels[ar[1]], a = r && apps[r.app];
        if (!r || !a) throw err(404, "not_found");
        if (r.status !== "pending") throw err(409, "not_pending");
        if (a.uid === me && role !== "owner") throw err(403, "own_submission");
        if (action === "reject") {
          r.status = "rejected";
          r.note = note;
          await fsp.rm(fileOf(r.id), { force: true });
        } else {
          await release(r, a);
        }
        r.reviewed_by = me;
        await saveRels(rels);
        invalidate();
        return json({ ok: true, release: r });
      });
    }

    const pm = p.match(/^\/store\/products\/([a-z0-9-]{1,32})\/media$/);
    if (pm && m === "POST") {
      const pid = pm[1];
      const b = await ctx.body();
      let icon = null, banner = null;
      if (b.icon !== undefined) {
        icon = picture(b.icon, ICON_MAX);
        if (icon.error) throw err(400, "bad_icon");
        if (!iconOK(icon)) throw err(400, "bad_icon_size");
      }
      if (b.banner !== undefined && b.banner !== null) {
        banner = picture(b.banner, BANNER_MAX);
        if (banner.error) throw err(400, "bad_banner");
        if (!bannerOK(banner)) throw err(400, "bad_banner_size");
      }
      if (!icon && b.banner === undefined) throw err(400, "nothing");
      return serialized(async () => {
        const apps = await appsDoc();
        const a = apps[pid];
        if (a) {
          // an app from a request: its author (any status) or a moderator
          if (a.uid !== me && !role) throw err(403, "forbidden");
          if (icon) a.icon = await saveMedia(`a${pid}`, icon, a.icon);
          if (banner) a.banner = await saveMedia(`a${pid}b`, banner, a.banner);
          else if (b.banner === null) { await dropMedia(a.banner); a.banner = null; }
          a.updated = at;
          await saveApps(apps);
          invalidate();
          return json({ ok: true, icon: a.icon, banner: a.banner });
        }
        const prod = (await ctx.base()).find((x) => x.id === pid);
        if (!prod) throw err(404, "no_product");
        if (String(prod.author?.uid || "") !== me && role !== "owner") throw err(403, "forbidden");
        const media = await readDoc("store/media");
        const cur = media[pid] || {};
        if (icon) cur.icon = await saveMedia(`p${pid}`, icon, cur.icon);
        if (banner) cur.banner = await saveMedia(`p${pid}b`, banner, cur.banner);
        else if (b.banner === null) { await dropMedia(cur.banner); cur.banner = null; }
        cur.by = me;
        cur.updated = at;
        media[pid] = cur;
        await kv.put("store/media", JSON.stringify(media));
        invalidate();
        return json({ ok: true, icon: cur.icon ?? prod.icon ?? null, banner: cur.banner ?? null });
      });
    }
    return json({ error: "method" }, 405);
  }

  async function waiting(apps, rels) {
    return Object.values(apps).filter((a) => a.status === "pending").length + Object.values(rels).filter((r) => r.status === "pending").length;
  }

  return { handle, products, invalidate, canUpload, uploaded, downloadable, unreviewedFeed };
}
