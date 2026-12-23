// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import test from "node:test";
import badges from "../badges-worker/worker.js";
import { refreshAuthorVideos } from "../badges-worker/verify.js";

const AUTHOR = "7555802330240336918", FRESH = "7799000000000000001", HIDDEN = "7799000000000000002", ALIEN = "7799000000000000003";
class KV {
  constructor() { this.data = new Map(); }
  async put(k, v) { this.data.set(k, v); }
  async delete(k) { this.data.delete(k); }
  async get(k, t) { const v = this.data.get(k); return v === undefined ? null : t === "json" ? JSON.parse(v) : v; }
  async list() { return { keys: [], list_complete: true }; }
}
const post = (path, body) => new Request("https://skytok.site" + path, { method: "POST", body: JSON.stringify(body), headers: { "content-type": "application/json" } });
const video = (id, more = {}) => ({ id, author: { id: AUTHOR }, createTime: 1797000000, itemCommentStatus: 0, ...more });

test("a code is taken under any public video of the author, and under nobody else's", async () => {
  const env = { BADGES: new KV(), ACCOUNTS: new KV(), WRITE_TOKENS: "w", OWNER_WRITE_TOKEN: "o" };
  let lists = 0;
  const comments = new Map();
  const real = globalThis.fetch;
  globalThis.fetch = async (url) => {
    const u = new URL(url);
    if (u.pathname.includes("item_list")) {
      lists++;
      return new Response(JSON.stringify({ statusCode: 0, hasMorePrevious: false,
        itemList: [video(FRESH), video(HIDDEN, { itemCommentStatus: 1 }), video(ALIEN, { author: { id: "1" } })] }));
    }
    return new Response(JSON.stringify({ status_code: 0, has_more: 0, comments: comments.get(u.searchParams.get("aweme_id")) || [] }));
  };
  try {
    const before = await (await badges.fetch(new Request("https://skytok.site/verify.json"), env)).json();
    assert.equal(before.videos.length, 11);
    assert.equal(lists, 0, "a request for the setup never reads TikTok");

    const asked = await (await badges.fetch(post("/verify/555", {}), env)).json();
    const written = (aweme) => comments.set(aweme, [{ cid: "7799111111111111111", aweme_id: aweme, text: "привет " + asked.code, user: { uid: "555", unique_id: "someone" } }]);
    written(ALIEN);
    const no = await badges.fetch(post("/verify/555/check", { holder: asked.holder, aweme: ALIEN, cid: "7799111111111111111" }), env);
    assert.equal(no.status, 404);
    assert.equal(lists, 1);

    const after = await (await badges.fetch(new Request("https://skytok.site/verify.json"), env)).json();
    assert.deepEqual(after.videos, [FRESH]);
    assert.equal(after.aweme, FRESH);
    assert.ok(after.link.endsWith(FRESH));

    written(FRESH);
    await new Promise((r) => setTimeout(r, 2100));
    const yes = await badges.fetch(post("/verify/555/check", { holder: asked.holder, aweme: FRESH, cid: "7799111111111111111" }), env);
    assert.equal(yes.status, 200);
    assert.equal((await yes.json()).aweme, FRESH);

    await refreshAuthorVideos(env);
    assert.equal(lists, 1, "at most one read a minute");
    assert.deepEqual(JSON.parse(env.BADGES.data.get("vvids")).ids, [FRESH]);
  } finally { globalThis.fetch = real; }
});
