// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import test from "node:test";
import assert from "node:assert/strict";
import { collect, plan, apply, createCollection } from "./skyid-collection.mjs";

const docs = () => ({
  badges: { _owner: "1",
    "10": { badges: ["supporter", "skyid", "promocoder", "c1794315731595", "owner"], frames: ["catears", "catears2", "lace"], fonts: ["russo"],
      grants: { supporter: { by: "1", byName: "nebeesny", at: 1796000000 }, promocoder: { by: "1", at: 1 }, c1794315731595: { by: "1" }, "frame:lace": { by: "1" } } },
    "11": { badges: ["skyid", "promocoder"], frames: ["lace"] },
    "12": { badges: ["supporter"] } },
  me: { "10": { order: ["supporter", "c1794315731595", "_v"], fr: "catears", font: "russo", gp: "c1794315731595",
    custom: { c1794315731595: { title: "Мой", desc: "d", img: "/img/me-10-1.png" } } }, "11": { order: ["promocoder", "_v"] } },
  log: { "10": { promocoder: { src: "promo:AAAA-BBBB-CCCC", at: 5 }, "frame:lace": { src: "bot:@x", at: 6 } }, "12": { supporter: { src: "donate:L1" } } },
});

test("collection: titles, worn, sources, locks", () => {
  const d = docs();
  const it = Object.fromEntries(collect(d, "10", { gave: [], art: new Set(["supporter"]) }).map((x) => [x.key, x]));
  assert.equal(it["badge:skyid"].lock, "Остаётся на обоих аккаунтах");
  assert.ok(it["badge:owner"].lock);
  assert.equal(it["badge:promocoder"].worn, false, "not in the strict order");
  assert.equal(it["badge:supporter"].img, "/id/static/badge/supporter.png");
  assert.equal(it["badge:c1794315731595"].img, "https://skytok.site/img/me-10-1.png");
  assert.equal(it["badge:promocoder"].source.type, "promo");
  assert.deepEqual(it["frame:catears"].ids, ["catears", "catears2"]);
  assert.equal(it["frame:catears"].worn, true);
  assert.ok(it["frame:rays"].lock && it["font:*"].lock, "dependent items follow Supporter");
  assert.equal(collect(d, "12", {}).find((x) => x.id === "supporter").lock, "Донатное право не переносится");
  assert.ok(collect(d, "10", { gave: ["supporter"] }).find((x) => x.id === "supporter").lock);
});

test("plan refuses locked, duplicates and missing; apply moves grants, looks and log", () => {
  const d = docs();
  const pl = plan(d, "10", "11", ["badge:supporter", "badge:c1794315731595", "frame:catears", "font:russo", "badge:skyid", "frame:lace", "badge:nope"]);
  assert.deepEqual(pl.items.map((x) => x.key), ["badge:supporter", "badge:c1794315731595", "frame:catears", "font:russo"]);
  assert.deepEqual(pl.problems.map((x) => x.key), ["badge:skyid", "frame:lace", "badge:nope"]);
  const counts = apply(d, "10", "11", pl.items);
  assert.deepEqual(counts, { badge: 2, frame: 1, font: 1 });
  assert.deepEqual(d.badges["10"].badges, ["skyid", "promocoder", "owner"]);
  assert.ok(d.badges["11"].badges.includes("supporter") && d.badges["11"].badges.includes("skyid"));
  assert.equal(d.badges["11"].grants.supporter.byName, "nebeesny");
  assert.equal(d.badges["10"].grants.supporter, undefined);
  assert.deepEqual(d.badges["11"].frames.sort(), ["catears", "catears2", "lace"]);
  assert.deepEqual(d.badges["11"].fonts, ["russo"]);
  assert.equal(d.me["11"].custom.c1794315731595.title, "Мой");
  assert.equal(d.me["10"].custom.c1794315731595, undefined);
  assert.deepEqual(d.me["11"].order, ["promocoder", "supporter", "c1794315731595", "_v"], "shown on the receiver");
  assert.equal(d.me["10"].fr, undefined, "the frame came off the source");
  assert.equal(d.me["10"].font, "russo", "the owner badge keeps every font");
  assert.equal(d.me["10"].gp, undefined);
  assert.equal(d.log["11"].promocoder, undefined);
  assert.equal(d.log["10"].promocoder.src, "promo:AAAA-BBBB-CCCC");
});

test("transfer: ownership, confirm by @handle, conflict without partial writes", async () => {
  const store = new Map(Object.entries(docs()).map(([k, v]) => [k === "log" ? "grantlog" : k, JSON.stringify(v)]));
  const kv = { get: async (k) => store.get(k) ?? null, put: async (k, v) => { store.set(k, v); } };
  let q = Promise.resolve();
  const queue = (fn) => (q = q.then(fn, fn));
  const c = createCollection({ queue, kv, writeBadges: async (env, doc) => env.BADGES.put("badges", JSON.stringify(doc)),
    tiktoks: async (sky) => (sky === "100001" ? [{ uid: "10", handle: "a" }, { uid: "11", handle: "b" }] : [{ uid: "12" }]) });
  assert.equal((await c.preview("100002", { from: "10", to: "11", items: [] })).status, 404);
  const pv = (await c.preview("100001", { from: "10", to: "11", items: ["badge:supporter"] })).body;
  assert.equal(pv.items.length, 1);
  assert.equal((await c.transfer("100001", { from: "10", to: "11", items: ["badge:supporter"], rev: pv.rev, confirm: "@a" })).status, 400);
  // somebody changes the source meanwhile
  const b = JSON.parse(store.get("badges")); b["10"].badges.push("old"); store.set("badges", JSON.stringify(b));
  const before = store.get("badges");
  const r1 = await c.transfer("100001", { from: "10", to: "11", items: ["badge:supporter"], rev: pv.rev, confirm: "@B" });
  assert.equal(r1.status, 409);
  assert.equal(store.get("badges"), before, "nothing written");
  const r2 = await c.transfer("100001", { from: "10", to: "11", items: ["badge:supporter"], rev: r1.body.preview.rev, confirm: "@B" });
  assert.equal(r2.status, 200);
  assert.deepEqual(r2.body.counts, { badge: 1, frame: 0, font: 0 });
  assert.ok(JSON.parse(store.get("badges"))["11"].badges.includes("supporter"));
});

test("ownerGiven (22.12): only badges the owner gave by hand go to a newly linked TikTok", async () => {
  const { ownerGiven } = await import("./skyid-collection.mjs");
  const d = docs();
  d.badges["10"].badges.push("bughunter");
  d.log["10"].bughunter = { src: "panel", at: 7 };
  const g = ownerGiven(d, ["10", "11", "13"], "13");
  assert.deepEqual([...g.keys()].sort(), ["bughunter", "supporter"], "not promo, SkyID, Owner or one's own");
  assert.equal(g.get("supporter").byName, "nebeesny");
  assert.deepEqual([...ownerGiven(d, ["12", "13"], "13").keys()], [], "a donation stays where it was paid");
  assert.deepEqual([...ownerGiven(d, ["10", "11"], "11").keys()].sort(), ["bughunter", "supporter"]);
});
