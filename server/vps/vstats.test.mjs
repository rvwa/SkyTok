// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// node --test vstats.test.mjs — shared post counters (vstats.mjs) on a temporary folder.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { createVstats } from "./vstats.mjs";

const T0 = 1797600600;   // a slot boundary (÷ 1800)
function setup() {
  let t = T0;
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "vstats-"));
  const v = createVstats({ dir, now: () => t });
  return { v, dir, at: (x) => { t = x; } };
}
const pt = (aid, t, play, more = {}) => ({ aid, t, play, digg: 10, comment: 1, share: 2, collect: 3, ...more });

test("keeps one point per 30-minute slot, oldest first, skips stored and older slots", async () => {
  const { v, at } = setup();
  assert.deepEqual(await v.take({ points: [pt("7300000000000000001", T0 + 10, 1000)] }, "a"), { status: 200, body: { ok: true, kept: 1 } });
  assert.equal((await v.take({ points: [pt("7300000000000000001", T0 + 900, 1100)] }, "a")).body.kept, 0);   // same slot
  at(T0 + 1900);
  assert.equal((await v.take({ points: [pt("7300000000000000001", T0 + 1850, 1200), pt("7300000000000000001", T0 + 5, 1300)] }, "a")).body.kept, 1);
  const g = await v.get("7300000000000000001");
  assert.deepEqual(g.body.points, [[T0, 1000, 10, 1, 2, 3], [T0 + 1800, 1200, 10, 1, 2, 3]]);
});

test("time outside [now-3600, now+300] becomes now; bad points are skipped", async () => {
  const { v } = setup();
  const r = await v.take({ points: [
    pt("111111", T0 - 99999, 50), pt("222222", T0 + 5000, 60),
    pt("12345", T0, 1), pt("333333", T0, -1), pt("444444", T0, 1.5), pt("555555", T0, 1e13), { aid: 666666, t: T0, play: 1 },
    pt("777777", T0, 5, { comment: "3" }), pt("888888", T0, 7, { uid: "999", device: "x" }),
  ] }, "a");
  assert.equal(r.body.kept, 3);
  assert.deepEqual((await v.get("111111")).body.points[0], [T0, 50, 10, 1, 2, 3]);
  assert.deepEqual((await v.get("222222")).body.points[0][0], T0);
});

test("a drop below 95 % or a 100× jump over 1000 is not kept", async () => {
  const { v, at } = setup();
  const aid = "7300000000000000002";
  await v.take({ points: [pt(aid, T0, 2000)] }, "a");
  at(T0 + 1800); assert.equal((await v.take({ points: [pt(aid, T0 + 1800, 1800)] }, "a")).body.kept, 0);
  at(T0 + 3600); assert.equal((await v.take({ points: [pt(aid, T0 + 3600, 300000)] }, "a")).body.kept, 0);
  at(T0 + 5400); assert.equal((await v.take({ points: [pt(aid, T0 + 5400, 1950)] }, "a")).body.kept, 1);   // ≥ 95 %
  const small = "7300000000000000003";
  at(T0);
  await v.take({ points: [pt(small, T0, 10)] }, "a");
  at(T0 + 1800); assert.equal((await v.take({ points: [pt(small, T0 + 1800, 5000)] }, "a")).body.kept, 1);   // last ≤ 1000: any jump
});

test("limits: 50 points a request, 1500 an hour per address; bad aid → 400; nothing → []", async () => {
  const { v, at } = setup();
  const many = (n, base) => Array.from({ length: n }, (_, i) => pt(String(base + i), T0, 1));
  assert.equal((await v.take({ points: many(51, 100000) }, "x")).status, 400);
  assert.equal((await v.take({}, "x")).status, 400);
  assert.deepEqual((await v.take({ points: [] }, "x")).body, { ok: true, kept: 0 });
  for (let i = 0; i < 30; i++) assert.equal((await v.take({ points: many(50, 200000 + i * 50) }, "x")).status, 200);
  assert.equal((await v.take({ points: many(1, 900000) }, "x")).status, 429);
  assert.equal((await v.take({ points: many(1, 900001) }, "y")).status, 200);   // another address
  at(T0 + 3600);
  assert.equal((await v.take({ points: many(1, 900002) }, "x")).status, 200);   // next hour
  assert.equal((await v.get("abc")).status, 400);
  assert.equal((await v.get("12345")).status, 400);
  assert.deepEqual((await v.get("999999999")).body, { points: [] });
});

test("only the newest 600 points are shown; nothing about the sender is stored", async () => {
  const { v, at, dir } = setup();
  const aid = "7300000000000000004";
  for (let i = 0; i < 620; i++) { at(T0 + i * 1800); await v.take({ points: [pt(aid, T0 + i * 1800, 1000 + i)] }, "a"); }
  const pts = (await v.get(aid)).body.points;
  assert.equal(pts.length, 600);
  assert.equal(pts[0][1], 1020);
  assert.equal(pts[599][1], 1619);
  const stored = fs.readFileSync(path.join(dir, aid.slice(-3), aid + ".json"), "utf8");
  assert.ok(!/uid|device|"a"/.test(stored));
});
