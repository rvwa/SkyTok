// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// node --test peer-badges.test.mjs: the copy of the other mod's badge list, against a small source on this machine.
import test from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { createPeerBadges } from "./peer-badges.mjs";

const A = { id: "a", users: ["7300000000000000001", "42424242"], image: "a.png?v=1" };
const G = { id: "gift_7", users: ["42424242"], image: "g.png?v=2", colour: "FFFFFF" };
const GRAD = { 42424242: ["FF0000", "00FF00"] };
const MAIN = JSON.stringify({ badges: [A], gradients: GRAD, verdicts: { 1: {} }, now: 1 });
const GIFTS = JSON.stringify({ gifts: [G] });
const LIST = JSON.stringify({ badges: [A, G], gradients: GRAD });
const good = (q, r) => r.end(q.url === "/badges?gifts=0" ? MAIN : q.url === "/presents/worn" ? GIFTS : "404");

const listen = (fn) => new Promise((ok) => { const s = http.createServer(fn); s.listen(0, "127.0.0.1", () => ok({ s, url: `http://127.0.0.1:${s.address().port}` })); });
async function setup(t, answer, more = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "peer-"));
  const src = await listen((q, r) => answer(q, r));
  const make = () => createPeerBadges({ dir, url: src.url, log: () => {}, tries: 1, pause: 5, giftsAgain: 0, ...more });
  const peer = make();
  const out = await listen((q, r) => peer.handle(q, r));
  t.after(() => { for (const x of [src, out]) { x.s.closeAllConnections(); x.s.close(); } fs.rmSync(dir, { recursive: true, force: true }); });
  return { dir, peer, make, get: (headers = {}, method = "GET", query = "") => fetch(out.url + "/peer-badges.json" + query, { headers, method }) };
}

test("503 before the first copy, then both parts in one list, packed, with its sha-256 as the tag", async (t) => {
  const { peer, get } = await setup(t, (q, r) => { assert.equal(q.headers["accept-encoding"], "identity"); good(q, r); });
  assert.equal((await get()).status, 503);
  assert.equal(await peer.refresh(), "new");
  const r = await get({ "accept-encoding": "gzip" });
  assert.equal(r.status, 200);
  assert.equal(r.headers.get("content-encoding"), "gzip");
  assert.equal(r.headers.get("etag"), `"${crypto.createHash("sha256").update(LIST).digest("hex")}"`);
  assert.equal(await r.text(), LIST);
  const plain = await get({ "accept-encoding": "identity" });
  assert.equal(plain.headers.get("content-encoding"), null);
  assert.equal(await plain.text(), LIST);
  assert.equal(await (await get({}, "HEAD")).text(), "");
});

test("304 for a phone that has the list, also with the tag made weak on the way", async (t) => {
  const { peer, get } = await setup(t, good);
  await peer.refresh();
  const tag = (await get()).headers.get("etag");
  assert.equal((await get({ "if-none-match": tag })).status, 304);
  assert.equal((await get({ "if-none-match": "W/" + tag })).status, 304);
  assert.equal((await get({ "if-none-match": '"other"' })).status, 200);
});

test("a bad reading of either part never replaces the copy", async (t) => {
  let answer = good;
  const { peer, get, dir } = await setup(t, (q, r) => answer(q, r), { idleMs: 300 });
  assert.equal(await peer.refresh(), "new");
  const files = () => ["badges.txt", "gifts.txt"].map((n) => fs.readFileSync(path.join(dir, n), "utf8"));
  const before = files();
  const bad = {
    "broken off": (q, r) => { r.writeHead(200, { "content-length": "9999" }); r.write(MAIN.slice(0, 40)); setTimeout(() => r.destroy(), 20); },
    "half a JSON": (q, r) => r.end(MAIN.slice(0, 60)),
    "no entries": (q, r) => r.end('{"gradients":{}}'),
    "an empty list": (q, r) => r.end('{"badges":[],"gifts":[]}'),
    "an id past 2^53": (q, r) => r.end('{"badges":[{"id":"a","users":[7300000000000000001]}],"gifts":[{"id":"a","users":[7300000000000000001]}]}'),
    "an error": (q, r) => { r.writeHead(502); r.end("bad gateway"); },
    "a redirect": (q, r) => { r.writeHead(302, { location: "/other" }); r.end(); },
    "too slow": (q, r) => { r.write(MAIN.slice(0, 40)); },
    "too big": (q, r) => r.end('{"badges":["' + "a".repeat(4 * 1024 * 1024) + '"]}'),
  };
  for (const [name, fn] of Object.entries(bad)) {
    answer = fn;
    assert.equal(await peer.refresh(), "failed", name);
    assert.equal(await (await get()).text(), LIST, name);
    assert.deepEqual(files(), before, name);
  }
  assert.deepEqual(fs.readdirSync(dir).filter((n) => n.includes(".tmp-")), []);
});

test("one part broken: the other still gets in, and there is no first copy without both", async (t) => {
  let gifts = false, main = MAIN;
  const { peer, get } = await setup(t, (q, r) => (q.url === "/presents/worn" ? gifts ? r.end(GIFTS) : r.destroy() : r.end(main)));
  assert.equal(await peer.refresh(), "failed");
  assert.equal((await get()).status, 503);
  gifts = true;
  assert.equal(await peer.refresh(), "new");
  gifts = false; main = JSON.stringify({ badges: [{ ...A, users: ["55555"] }], gradients: {} });
  assert.equal(await peer.refresh(), "failed");
  assert.deepEqual(await (await get()).json(), { badges: [{ ...A, users: ["55555"] }, G], gradients: {} });
});

test("?some=1: the badges alone while the gifts were never whole, then the whole list; without it 503 as before", async (t) => {
  let gifts = false;
  const { peer, get } = await setup(t, (q, r) => (q.url === "/presents/worn" ? gifts ? r.end(GIFTS) : r.destroy() : r.end(MAIN)));
  assert.equal((await get({}, "GET", "?some=1")).status, 503);
  assert.equal(await peer.refresh(), "failed");
  assert.equal((await get()).status, 503);
  const r = await get({}, "GET", "?some=1");
  assert.equal(r.status, 200);
  assert.deepEqual(await r.json(), { badges: [A], gradients: GRAD, missing: ["gifts"] });
  assert.equal((await get({ "if-none-match": r.headers.get("etag") }, "GET", "?some=1")).status, 304);
  gifts = true;
  assert.equal(await peer.refresh(), "new");
  const whole = await get({ "if-none-match": r.headers.get("etag") }, "GET", "?some=1");
  assert.equal(whole.status, 200);
  assert.equal(await whole.text(), LIST);
});

test("gifts that failed are left alone for a while, the badges are not", async (t) => {
  const n = { badges: 0, gifts: 0 };
  const { peer } = await setup(t, (q, r) => { if (q.url === "/presents/worn") { n.gifts++; return void r.destroy(); } n.badges++; r.end(MAIN); }, { giftsAgain: 60_000 });
  assert.equal(await peer.refresh(), "failed");
  assert.equal(await peer.refresh(), "same");
  assert.deepEqual(n, { badges: 2, gifts: 1 });
});

test("the copy outlives a restart and unchanged parts are not read again", async (t) => {
  let full = 0;
  const { peer, make } = await setup(t, (q, r) => {
    const tag = q.url === "/presents/worn" ? '"g1"' : 'W/"b1"';
    if (q.headers["if-none-match"] === tag) { r.writeHead(304); return r.end(); }
    full++; r.writeHead(200, { etag: tag }); good(q, r);
  });
  assert.equal(await peer.refresh(), "new");
  const again = make();
  assert.equal(await again.refresh(), "same");
  assert.equal(full, 2);
  const res = { writeHead(s, h) { this.s = s; this.h = h; }, end(b) { this.b = b; } };
  await again.handle({ method: "GET", headers: {} }, res);
  assert.equal(res.s, 200);
  assert.equal(String(res.b), LIST);
});

test("two calls at once make one reading; without an address nothing is read", async (t) => {
  let n = 0;
  const { peer, dir } = await setup(t, (q, r) => { n++; setTimeout(() => good(q, r), 30); });
  assert.deepEqual(await Promise.all([peer.refresh(), peer.refresh()]), ["new", "new"]);
  assert.equal(n, 2);
  assert.equal(await createPeerBadges({ dir, url: "" }).refresh(), "off");
});

test("a silent or broken connection is dropped and tried again, within the number of tries", async (t) => {
  let n = 0;
  const { peer, get } = await setup(t, (q, r) => {
    if (q.url === "/presents/worn") return good(q, r);
    n++;
    if (n === 1) return void r.write(MAIN.slice(0, 40));                  // falls silent
    if (n === 2) { r.writeHead(200, { "content-length": "9999" }); r.write(MAIN.slice(0, 40)); return void setTimeout(() => r.destroy(), 10); }
    if (n === 3) { r.write(MAIN.slice(0, 40)); return void setTimeout(() => { r.write(MAIN.slice(40, 60)); setTimeout(() => r.end(MAIN.slice(60)), 60); }, 60); }   // slow, but not silent
    r.end("not reached");
  }, { tries: 3, idleMs: 100 });
  assert.equal(await peer.refresh(), "new");
  assert.equal(n, 3);
  assert.equal(await (await get()).text(), LIST);
});

test("start: a failed reading is tried again soon, a good one is followed by the long wait", async (t) => {
  let n = 0;
  const { peer } = await setup(t, (q, r) => { n++; if (n <= 4) { r.writeHead(502); r.end(); } else good(q, r); }, { again: 30, every: 60_000 });
  peer.start(0);
  await new Promise((r) => setTimeout(r, 400));
  assert.equal(n, 6);
});
