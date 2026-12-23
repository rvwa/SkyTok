// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs"; import os from "node:os"; import path from "node:path"; import crypto from "node:crypto";
import { createOAuth, redirectProblem } from "./skyid-oauth.mjs";

function setup() {
  const accs = { "100001": { id: "100001", status: "active", name: "Dev", username: "dev" }, "100002": { id: "100002", status: "active", name: "U", username: "u", bio: "" } };
  const sky = {
    account: async (id) => accs[id] || null,
    publicOf: async (a) => ({ sky_id: a.id, name: a.name, username: a.username }),
    tiktoks: async () => [{ uid: "9", handle: "h", linked: "x" }],
    saveProfile: async (id, b) => { accs[id].name = b.name; accs[id].bio = b.bio; return { status: 200, body: {} }; },
  };
  const o = createOAuth({ dir: fs.mkdtempSync(path.join(os.tmpdir(), "oauth-")), sky });
  return { o, accs };
}
const q = (u) => Object.fromEntries(new URL(u).searchParams);

test("redirect addresses", () => {
  assert.equal(redirectProblem("https://a.b/cb", "web"), null);
  assert.equal(redirectProblem("http://localhost:3000/cb", "web"), null);
  assert.ok(redirectProblem("http://a.b/cb", "web"));
  assert.ok(redirectProblem("myapp://cb", "web"));
  assert.equal(redirectProblem("myapp://cb", "mobile"), null);
  assert.ok(redirectProblem("javascript://x", "mobile"));
  assert.ok(redirectProblem("https://a.b/cb#x", "web"));
});

test("web app: limit, consent, code once, token, API scopes, withdraw ends tokens, secret rotation", async () => {
  const { o, accs } = setup();
  const r = await o.createApp("100001", { name: "Бот", description: "d", redirect_uris: ["https://a.b/cb"], scopes: ["tiktok"] });
  assert.equal(r.status, 200);
  const { client_id } = r.body.app, secret = r.body.client_secret;
  assert.match(secret, /^skys_/);
  const req = { client_id, redirect_uri: "https://a.b/cb", response_type: "code", scope: "profile tiktok", state: "s1" };
  const v = await o.consentView("100002", req);
  assert.equal(v.body.app.author.username, "dev");
  assert.equal(v.body.scopes.length, 2);
  assert.match((await o.consentView("100002", { ...req, scope: "awards" })).body.redirect, /error=invalid_scope/);
  assert.equal((await o.consentView("100002", { ...req, redirect_uri: "https://evil/cb" })).status, 400);
  const code = q((await o.approve("100002", req)).body.redirect).code;
  assert.equal((await o.token({ grant_type: "authorization_code", code, client_id, client_secret: "skys_bad" })).status, 401);
  const t = await o.token({ grant_type: "authorization_code", code, client_id, client_secret: secret, redirect_uri: "https://a.b/cb" });
  assert.equal(t.status, 200, "a bad secret is refused before the code is spent");
  assert.equal((await o.token({ grant_type: "authorization_code", code, client_id, client_secret: secret })).body.error, "invalid_grant", "one use");
  const auth = "Bearer " + t.body.access_token;
  assert.equal((await o.apiCall("GET", "/me", auth)).body.username, "u");
  assert.equal((await o.apiCall("GET", "/tiktok", auth)).body.tiktok[0].handle, "h");
  assert.equal((await o.apiCall("POST", "/me", auth, { name: "X" })).status, 403, "no profile.write");
  assert.equal((await o.apiCall("GET", "/me", "Bearer skya_nope_nope_nope_nope_nope")).status, 401);
  assert.equal((await o.listApps("100001")).apps[0].users, 1);
  assert.equal((await o.connected("100002"))[0].name, "Бот");
  // refresh turns over
  const r2 = await o.token({ grant_type: "refresh_token", refresh_token: t.body.refresh_token, client_id, client_secret: secret });
  assert.equal(r2.status, 200);
  assert.equal((await o.token({ grant_type: "refresh_token", refresh_token: t.body.refresh_token, client_id, client_secret: secret })).status, 400);
  // the person withdraws the consent: every token stops
  await o.withdraw("100002", client_id);
  assert.equal((await o.apiCall("GET", "/me", "Bearer " + r2.body.access_token)).status, 401);
  assert.equal((await o.token({ grant_type: "refresh_token", refresh_token: r2.body.refresh_token, client_id, client_secret: secret })).status, 400);
  assert.equal((await o.listApps("100001")).apps[0].users, 0);
  // rotation: the old secret stops working
  const rot = await o.rotateSecret("100001", client_id);
  assert.notEqual(rot.body.client_secret, secret);
  const c2 = q((await o.approve("100002", req)).body.redirect).code;
  assert.equal((await o.token({ grant_type: "authorization_code", code: c2, client_id, client_secret: secret })).status, 401);
  assert.equal((await o.token({ grant_type: "authorization_code", code: c2, client_id, client_secret: rot.body.client_secret })).status, 200);
  // deactivated account, deleted app
  accs["100002"].status = "deactivated";
  const c3t = await o.token({ grant_type: "authorization_code", code: "x", client_id, client_secret: rot.body.client_secret });
  assert.equal(c3t.status, 400);
  accs["100002"].status = "active";
  assert.equal((await o.rotateSecret("100002", client_id)).status, 404, "only the author");
  await o.deleteApp("100001", client_id);
  assert.equal((await o.consentView("100002", req)).status, 400);
  for (let i = 0; i < 10; i++) assert.equal((await o.createApp("100001", { name: "A" + i, redirect_uris: "https://a.b/cb" })).status, 200);
  assert.equal((await o.createApp("100001", { name: "B", redirect_uris: "https://a.b/cb" })).status, 409);
});

test("mobile app: no secret, PKCE required and checked", async () => {
  const { o } = setup();
  const r = await o.createApp("100001", { name: "Mob", redirect_uris: ["myapp://cb"], type: "mobile", scopes: ["awards"] });
  assert.equal(r.body.client_secret, null);
  const client_id = r.body.app.client_id;
  const req = { client_id, redirect_uri: "myapp://cb", response_type: "code", scope: "profile" };
  assert.match((await o.consentView("100002", req)).body.redirect, /error=invalid_request/);
  const verifier = crypto.randomBytes(40).toString("base64url");
  const challenge = crypto.createHash("sha256").update(verifier).digest("base64url");
  const code = q((await o.approve("100002", { ...req, code_challenge: challenge, code_challenge_method: "S256" })).body.redirect).code;
  assert.equal((await o.token({ grant_type: "authorization_code", code, client_id, code_verifier: "x".repeat(43) })).status, 400);
  const code2 = q((await o.approve("100002", { ...req, code_challenge: challenge })).body.redirect).code;
  const t = await o.token({ grant_type: "authorization_code", code: code2, client_id, code_verifier: verifier });
  assert.equal(t.status, 200);
  assert.equal(t.body.sky_id, "100002");
});
