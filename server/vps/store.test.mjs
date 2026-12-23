// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// node --test store.test.mjs — SkyStore apps, releases, moderation, Sky and the check mark, product media (store.mjs) on an in-memory store.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { createStore, picture, slug, modRole, iconOK, bannerOK, localized } from "./store.mjs";

const OWNER = "100", DEV = "200", USER = "300", OTHER = "400";
const BADGES = { _owner: OWNER, [DEV]: { badges: ["developer"], grants: { developer: { by: OWNER } } },
  [OTHER]: { badges: ["developer"], grants: { developer: { by: "999" } } } };
const BASE = [{ id: "skytok", name: "SkyTok", kind: "skytok", icon: "/site/logo.png", author: { name: "nebeesny", uid: OWNER } }];

function png(w, h) {
  const b = Buffer.alloc(64);
  Buffer.from([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]).copy(b, 0);
  b.writeUInt32BE(13, 8); b.write("IHDR", 12, "latin1"); b.writeUInt32BE(w, 16); b.writeUInt32BE(h, 20);
  return b.toString("base64");
}
function jpeg(w, h) {
  const b = Buffer.from([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x00, 0x00, 0xFF, 0xC0, 0x00, 0x11, 0x08, h >> 8, h & 255, w >> 8, w & 255, 3,
    ...Array(40).fill(0)]);
  return b.toString("base64");
}
function kv() {
  const m = new Map();
  return {
    m,
    async get(k, type) { const v = m.get(k); if (v === undefined) return null; return type === "json" ? JSON.parse(v) : v; },
    async put(k, v) { m.set(k, v); },
    async delete(k) { m.delete(k); },
  };
}
let chain = Promise.resolve();
const serialized = (fn) => { const run = chain.then(fn, fn); chain = run.catch(() => {}); return run; };
const json = (o, status = 200) => new Response(JSON.stringify(o), { status, headers: { "content-type": "application/json" } });

function setup() {
  const events = [], published = [];
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "store-test-"));
  const db = kv();
  const store = createStore({ kv: db, serialized, json, event: (k, key, text) => events.push(text), uploads: dir,
    inspect: async (f) => JSON.parse(fs.readFileSync(f, "utf8")),
    publish: async (app, channel, file, notes) => { published.push({ app, channel, notes, data: fs.readFileSync(file, "utf8") }); return { build: 7 }; } });
  const call = async (uid, m, p, body, url) => {
    const r = await store.handle({ p, m, url: url && new URL("http://x" + url), body: async () => body || {},
      session: async () => uid ? { user: { uid, handle: "u" + uid, nick: "N" + uid } } : null, badges: async () => BADGES, base: async () => BASE });
    return { status: r.status, j: await r.json().catch(() => null) };
  };
  /// an IPA upload as server.mjs does it: canUpload, the file in tmp, uploaded()
  const upload = async (uid, rid, meta) => {
    const ok = await store.canUpload(uid, rid);
    if (!ok.ok) return { status: ok.status, j: ok };
    const tmp = path.join(dir, "up.tmp");
    fs.writeFileSync(tmp, JSON.stringify(meta));
    const r = await store.uploaded(uid, rid, tmp, 1234, "ab".repeat(32), modRole(uid, BADGES));
    return { status: r.status, j: await r.json() };
  };
  return { store, call, events, published, upload, dir, db };
}
const good = (over = {}) => ({ name: "Моя Прога", bundle: "com.example.proga", source: "https://github.com/a/b", license: "GPL-3.0",
  summary: { main: "Коротко" }, description: { main: "Описание приложения." }, ...over });

test("pictures, sizes, slugs, roles, texts", () => {
  assert.deepEqual([picture(png(512, 500), 1e6).w, picture(png(512, 500), 1e6).h], [512, 500]);
  const j = picture(jpeg(1200, 400), 1e6);
  assert.deepEqual([j.ext, j.w, j.h], ["jpg", 1200, 400]);
  assert.equal(picture(Buffer.from("<svg></svg>xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx").toString("base64"), 1e6).error, "bad_image");
  assert.equal(picture(png(10, 10), 20).error, "image_too_large");
  assert.ok(iconOK({ w: 512, h: 512 }) && !iconOK({ w: 512, h: 300 }) && !iconOK({ w: 32, h: 32 }));
  assert.ok(bannerOK({ w: 1200, h: 500 }) && !bannerOK({ w: 500, h: 500 }));
  assert.equal(slug("Моя Прога", new Set()), "moya-proga");
  assert.match(slug("SkyTok", new Set(["skytok"])), /^app-[0-9a-f]{6}$/);
  assert.match(slug("Foo", new Set(["foo"])), /^foo-[0-9a-f]{6}$/);
  assert.equal(modRole(OWNER, BADGES), "owner");
  assert.equal(modRole(DEV, BADGES), "developer");
  assert.equal(modRole(OTHER, BADGES), null);
  assert.deepEqual(localized({ main: "a", en: "b" }), { ru: "a", en: "b", uk: "a", be: "a" });
});

test("a request: checks, limits, the owner hears of it", async () => {
  const { call, events } = setup();
  assert.equal((await call(null, "POST", "/store/apps", good())).status, 401);
  assert.equal((await call(USER, "POST", "/store/apps", good({ bundle: "nodot" }))).j.error, "bad_bundle");
  assert.equal((await call(USER, "POST", "/store/apps", good({ source: "http://x.y" }))).j.error, "bad_link");
  const r = await call(USER, "POST", "/store/apps", good());
  assert.equal(r.j.id, "moya-proga");
  assert.match(events[0], /Моя Прога.*com\.example\.proga/);
  assert.equal((await call(OTHER, "POST", "/store/apps", good({ name: "Другое" }))).j.error, "bundle_taken");
  await call(USER, "POST", "/store/apps", good({ name: "Bb", bundle: "a.b" }));
  await call(USER, "POST", "/store/apps", good({ name: "Cc", bundle: "a.c" }));
  assert.equal((await call(USER, "POST", "/store/apps", good({ name: "Dd", bundle: "a.d" }))).j.error, "too_many_pending");
  const mine = await call(USER, "GET", "/store/apps/mine.json");
  assert.equal(mine.j.apps.length, 3);
  assert.equal(mine.j.moderator, null);
  assert.equal((await call(OTHER, "GET", "/store/apps/moya-proga.json")).status, 404);   // not theirs, not a moderator
  assert.equal((await call(DEV, "GET", "/store/apps/moya-proga.json")).j.app.name, "Моя Прога");
});

test("release: draft, upload, the moderator downloads, then approves into the feed", async () => {
  const { store, call, upload, published, events } = setup();
  await call(USER, "POST", "/store/apps", good());
  const rel = await call(USER, "POST", "/store/apps/moya-proga/releases", { version: "1.0", notes: { main: "Первый" }, beta: false });
  const rid = rel.j.id;
  assert.equal((await call(OTHER, "POST", "/store/apps/moya-proga/releases", { version: "1" })).status, 403);
  assert.equal((await upload(OTHER, rid, {})).status, 403);
  assert.equal((await upload(USER, rid, { bundle_id: "com.other", version: "1.0", build: 1 })).j.error, "bundle_mismatch");
  const up = await upload(USER, rid, { bundle_id: "com.example.proga", version: "1.0", build: 1 });
  assert.equal(up.j.status, "pending");
  assert.ok(events.some((e) => /выпуск на проверке/.test(e)));
  // the author, moderators and, while the app itself waits for review, anyone get the file
  assert.ok((await store.downloadable(OTHER, rid, BADGES)).ok);   // the app waits for review: its waiting release is open to all
  const d = await store.downloadable(DEV, rid, BADGES);
  assert.ok(d.ok && fs.existsSync(d.path) && d.name === "moya-proga-1.0.ipa");
  const q = await call(DEV, "GET", "/store/queue.json");
  assert.equal(q.j.apps.length, 1);
  assert.equal(q.j.releases.length, 1);
  assert.equal((await call(USER, "GET", "/store/queue.json")).status, 403);
  // the app is approved; the release goes to the feed and its upload is removed
  assert.equal((await call(DEV, "POST", "/store/admin/apps/moya-proga", { action: "approve" })).j.app.status, "approved");
  const ok = await call(DEV, "POST", `/store/admin/releases/${rid}`, { action: "approve" });
  assert.equal(ok.j.release.status, "approved");
  assert.deepEqual(published[0].notes, { ru: "Первый", en: "Первый", uk: "Первый", be: "Первый" });
  assert.equal(published[0].channel, "public");
  assert.ok(!fs.existsSync(d.path));
  const list = await store.products(BASE);
  const p = list.find((x) => x.id === "moya-proga");
  assert.ok(p.community && !p.verified && !p.official && p.bundle === "com.example.proga");
  assert.equal(list.find((x) => x.id === "skytok").official, true);
});

test("the owner's own release goes out at once; a rejected one is gone", async () => {
  const { call, upload, published, store } = setup();
  await call(OWNER, "POST", "/store/apps", good({ name: "Своё", bundle: "o.w" }));
  const r1 = (await call(OWNER, "POST", "/store/apps/svoe/releases", { version: "2" })).j.id;
  assert.equal((await upload(OWNER, r1, { bundle_id: "o.w", version: "2", build: 2 })).j.status, "approved");
  assert.equal(published.length, 1);
  await call(USER, "POST", "/store/apps", good());
  const r2 = (await call(USER, "POST", "/store/apps/moya-proga/releases", { version: "1", beta: true })).j.id;
  await upload(USER, r2, { bundle_id: "com.example.proga", version: "1", build: 1 });
  assert.equal((await call(DEV, "POST", `/store/admin/releases/${r2}`, { action: "reject", note: "вирус" })).j.release.note, "вирус");
  assert.equal((await store.downloadable(DEV, r2, BADGES)).status, 410);
});

test("Sky and the check mark are the owner's; a developer does not judge their own", async () => {
  const { call, store } = setup();
  await call(USER, "POST", "/store/apps", good());
  assert.equal((await call(DEV, "POST", "/store/admin/apps/moya-proga", { action: "verify" })).j.error, "owner_only");
  assert.equal((await call(USER, "POST", "/store/admin/apps/moya-proga", { action: "approve" })).status, 403);
  await call(OWNER, "POST", "/store/admin/apps/moya-proga", { action: "approve" });
  await call(OWNER, "POST", "/store/admin/apps/moya-proga", { action: "verify" });
  await call(OWNER, "POST", "/store/admin/apps/moya-proga", { action: "official" });
  const p = (await store.products(BASE)).find((x) => x.id === "moya-proga");
  assert.ok(p.verified && p.official);
  await call(DEV, "POST", "/store/apps", good({ name: "Dev App", bundle: "d.v" }));
  assert.equal((await call(DEV, "POST", "/store/admin/apps/dev-app", { action: "approve" })).j.error, "own_submission");
  assert.equal((await call(OWNER, "POST", "/store/admin/apps/dev-app", { action: "hide" })).j.app.status, "hidden");
  const all = await call(OWNER, "GET", "/store/admin/apps.json", null, "/store/admin/apps.json?status=hidden");
  assert.deepEqual(all.j.apps.map((a) => a.id), ["dev-app"]);
});

test("edit the page; test requests never reach the catalog", async () => {
  const { call, store } = setup();
  await call(USER, "POST", "/store/apps", good());
  const e = await call(USER, "POST", "/store/apps/moya-proga", { name: "Новое", buttons: [{ title: "Telegram", url: "https://t.me/x" }, { title: "FAQ", text: "Ответы" }] });
  assert.equal(e.j.app.name, "Новое");
  assert.equal((await call(OTHER, "POST", "/store/apps/moya-proga", { name: "X1" })).status, 403);
  assert.equal((await call(USER, "POST", "/store/apps/moya-proga", { buttons: [{ title: "x", url: "javascript:1" }] })).j.error, "bad_link");
  await call(DEV, "POST", "/store/apps", good({ name: "Тест", bundle: "t.t", test: true }));
  await call(OWNER, "POST", "/store/admin/apps/test", { action: "approve" }).catch(() => {});
  const apps = (await call(OWNER, "GET", "/store/admin/apps.json", null, "/store/admin/apps.json")).j.apps;
  const t = apps.find((a) => a.name === "Тест");
  assert.ok(t.test);
  await call(OWNER, "POST", `/store/admin/apps/${t.id}`, { action: "approve" });
  assert.ok(!(await store.products(BASE)).some((x) => x.id === t.id));
});

test("media: icons for an app's author, banners for built-in products by their author or the owner", async () => {
  const { call } = setup();
  await call(USER, "POST", "/store/apps", good());
  const r = await call(USER, "POST", "/store/products/moya-proga/media", { icon: png(512, 512), banner: jpeg(1200, 480) });
  assert.match(r.j.icon, /^\/store\/media\/amoya-proga-\d{13}\.png$/);
  assert.equal((await call(USER, "POST", "/store/products/skytok/media", { icon: png(512, 512) })).status, 403);
  assert.equal((await call(OWNER, "POST", "/store/products/skytok/media", { banner: png(512, 512) })).j.error, "bad_banner_size");
  assert.equal((await call(OWNER, "POST", "/store/products/skytok/media", { banner: null })).j.banner, null);
  const img = await call(null, "GET", r.j.icon);
  assert.equal(img.status, 200);
});

test("old submissions become apps", async () => {
  const k = kv();
  k.m.set("store/subs", JSON.stringify({ a1: { id: "a1", uid: USER, status: "pending", name: "SkyGram", description: "x", created: "2026-12-19T00:00:00Z", updated: "2026-12-19T00:00:00Z" } }));
  const store = createStore({ kv: k, serialized, json });
  const r = await store.handle({ p: "/store/apps/mine.json", m: "GET", session: async () => ({ user: { uid: USER } }), badges: async () => BADGES, base: async () => BASE });
  const j = await r.json();
  assert.equal(j.apps[0].name, "SkyGram");
  assert.equal(j.apps[0].status, "pending");
});

test("unreviewed: everyone sees waiting apps page by page, installs their waiting release; the owner deletes", async () => {
  const { store, call, upload, dir, db } = setup();
  for (let i = 0; i < 3; i++) await call(String(500 + i), "POST", "/store/apps", good({ name: `App ${i}`, bundle: `u.a${i}`, icon: png(512, 512) }));
  const p1 = await call(null, "GET", "/store/unreviewed.json", null, "/store/unreviewed.json?limit=2");
  assert.equal(p1.j.apps.length, 2);
  assert.equal(p1.j.next, 2);
  assert.ok(p1.j.apps[0].unreviewed && p1.j.apps[0].icon.startsWith("/store/media/"));
  const p2 = await call(null, "GET", "/store/unreviewed.json", null, "/store/unreviewed.json?offset=2&limit=2");
  assert.equal(p2.j.apps.length, 1);
  assert.equal(p2.j.next, null);
  assert.equal(await store.unreviewedFeed("app-0"), null);   // no release yet
  const rid = (await call("500", "POST", "/store/apps/app-0/releases", { version: "1.0" })).j.id;
  await upload("500", rid, { bundle_id: "u.a0", version: "1.0", build: 3 });
  const feed = await store.unreviewedFeed("app-0");
  assert.equal(feed[0].build, 3);
  assert.equal(feed[0].ipa.url, `/store/releases/${rid}/file`);
  assert.ok((await store.downloadable(null, rid, BADGES)).ok);   // anyone, no session
  // approved: it leaves «Непроверенные», the waiting release is no longer open to all
  await call(OWNER, "POST", "/store/admin/apps/app-0", { action: "approve" });
  assert.equal((await store.downloadable(null, rid, BADGES)).status, 401);
  assert.equal(await store.unreviewedFeed("app-0"), null);
  // delete: the app, its releases, files and reviews are gone
  await db.put("reviews/app-0", JSON.stringify({ "500": { stars: 5 } }));
  assert.equal((await call(OWNER, "POST", "/store/admin/apps/app-0", { action: "delete" })).j.deleted, "app-0");
  assert.equal(fs.readdirSync(dir).filter((f) => f.startsWith(rid)).length, 0);
  assert.equal((await call(OWNER, "GET", "/store/apps/app-0.json")).status, 404);
  assert.equal(await db.get("reviews/app-0"), null);
});
