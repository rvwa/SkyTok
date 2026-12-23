// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import test from "node:test";
import assert from "node:assert/strict";
import { handleSponsor, printOf } from "./sponsor.mjs";

const kv = () => {
  const m = new Map();
  return { m, ACCOUNTS: {
    get: async (k, t) => (m.has(k) ? (t === "json" ? JSON.parse(m.get(k)) : m.get(k)) : null),
    put: async (k, v) => { m.set(k, String(v)); },
    delete: async (k) => { m.delete(k); },
  } };
};
const h = { modProof: async () => true, json: (o, s = 200) => new Response(JSON.stringify(o), { status: s }), isOwner: async (u) => u === "1", net: "n" };
const post = (env, body) => handleSponsor(new Request("https://x/sb/report", { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body) }), env, "/sb/report", h);
const get = (env, url) => handleSponsor(new Request("https://x" + url), env, url.split("?")[0], h).then((r) => r.json());

test("sponsor (22.12): only the owner marks; prints are kept with a taken part and listed since a moment", async () => {
  const env = kv();
  const hashes = Array.from({ length: 50 }, (_, i) => (i * 2654435761) | 0);
  assert.equal((await post(env, { uid: "2", aid: "7000000001", start: 1000, stop: 9000, length: 60000 })).status, 403, "not the owner");
  const r = await post(env, { uid: "1", aid: "7000000001", start: 1000, stop: 9000, length: 60000, print: hashes });
  assert.equal(r.status, 200);
  const b = await r.json();
  assert.equal(b.taken, true);
  assert.deepEqual(b.segments.map((s) => s.slice(0, 2)), [[1000, 9000]]);
  assert.deepEqual(Object.keys(b), ["segments", "taken"]);
  const all = await get(env, "/sb/prints?since=0");
  assert.equal(all.prints.length, 1);
  assert.deepEqual(all.prints[0].hashes, hashes);
  assert.equal(all.prints[0].length, 8000);
  assert.ok(all.until > 0);
  assert.equal((await get(env, `/sb/prints?since=${all.until}`)).prints.length, 0, "nothing newer");
  assert.deepEqual((await get(env, "/sb?ids=7000000001")).segments["7000000001"].map((s) => s.slice(0, 2)), [[1000, 9000]]);
  // «not an advert» from the owner takes the part and its prints away
  const w = await (await post(env, { uid: "1", aid: "7000000001", start: 1200, stop: 8800, length: 60000, wrong: true })).json();
  assert.deepEqual(w, { segments: [], taken: false });
  assert.equal(env.m.has("sb/p/1"), false);
});

test("sponsor: bad prints are dropped, a body over 196608 bytes is refused, prints are int32", async () => {
  const env = kv();
  assert.equal(printOf([1, 2, 3]).length, 3);
  assert.equal(printOf([1.5]), null);
  assert.equal(printOf([2 ** 31]), null);
  assert.equal(printOf(new Array(12001).fill(1)), null);
  assert.equal(printOf([]), null);
  const r = await (await post(env, { uid: "1", aid: "7000000002", start: 0, stop: 5000, length: 30000, print: ["x"] })).json();
  assert.equal(r.taken, true);
  assert.equal((await get(env, "/sb/prints?since=0")).prints.length, 0, "a part without prints is not listed");
  assert.equal((await post(env, "x".repeat(196609))).status, 413);
});
