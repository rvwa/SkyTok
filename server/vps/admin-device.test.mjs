// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import crypto from "node:crypto";
import { createAdminDevices, signedText, readKey, deviceId, FRESH, CODE_TRIES } from "./admin-device.mjs";

function phone() {
  const { privateKey, publicKey } = crypto.generateKeyPairSync("ec", { namedCurve: "P-256" });
  const j = publicKey.export({ format: "jwk" });
  const raw = Buffer.concat([Buffer.from([4]), Buffer.from(j.x, "base64url"), Buffer.from(j.y, "base64url")]);
  return { privateKey, raw, b64: raw.toString("base64"), id: deviceId(raw) };
}
function setup() {
  let t = 1_800_000_000;
  const told = [];
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "admindev-"));
  const d = createAdminDevices({ dir, ownerUid: async () => "42", verified: async (uid, tok) => tok === "v" + uid,
    tell: (key, text) => told.push(text), now: () => t });
  const sign = (ph, { method = "POST", url = "/promo", uid = "42", at = t, nonce = crypto.randomBytes(12).toString("base64url"), body = Buffer.from("{}"), der = true } = {}) => {
    const sig = crypto.sign("sha256", Buffer.from(signedText({ method, url, uid, at, nonce, body })), { key: ph.privateKey, dsaEncoding: der ? "der" : "ieee-p1363" });
    return { "x-skytok-admin-device": ph.id, "x-skytok-admin-uid": uid, "x-skytok-verify": "v" + uid, "x-skytok-admin-at": String(at),
      "x-skytok-admin-nonce": nonce, "x-skytok-admin-sig": sig.toString("base64") };
  };
  const codeFrom = () => /Код: (\d{6})/.exec(told.at(-1))[1];
  return { d, sign, told, codeFrom, tick: (s) => { t += s; }, now: () => t };
}

test("keys: raw and SPKI give the same device", () => {
  const ph = phone();
  const spki = crypto.createPublicKey({ key: { kty: "EC", crv: "P-256", x: ph.raw.subarray(1, 33).toString("base64url"), y: ph.raw.subarray(33).toString("base64url") }, format: "jwk" })
    .export({ format: "der", type: "spki" }).toString("base64");
  assert.equal(deviceId(readKey(spki).raw), ph.id);
  assert.equal(readKey("AAAA"), null);
});

test("only the owner, with his verify token, asks; the code goes to Telegram once a minute", async () => {
  const { d, told } = setup();
  const ph = phone();
  assert.equal((await d.register({ uid: "42", key: ph.b64 }, "bad")).body.error, "prove");
  assert.equal((await d.register({ uid: "7", key: ph.b64 }, "v7")).body.error, "owner_only");
  assert.equal((await d.register({ uid: "42", key: "nope" }, "v42")).body.error, "key");
  const r = await d.register({ uid: "42", key: ph.b64, name: "iPhone <b>15</b>" }, "v42");
  assert.deepEqual([r.body.state, r.body.device], ["code", ph.id]);
  assert.equal(told.length, 1);
  assert.ok(!told[0].includes("<b>"));
  await d.register({ uid: "42", key: ph.b64 }, "v42");
  assert.equal(told.length, 1, "no second code within a minute");
});

test("confirm with the code, then signed requests act; replay, late, wrong key and forget are refused", async () => {
  const { d, sign, codeFrom, tick, now } = setup();
  const ph = phone(), other = phone();
  await d.register({ uid: "42", key: ph.b64 }, "v42");
  // before approval: signed works only for confirm
  const pre = await d.check(sign(ph, { url: "/mod/admin/confirm" }), "POST", "/mod/admin/confirm", Buffer.from("{}"));
  assert.equal(pre.approved, false);
  assert.equal((await d.confirm(ph.id, "000000" === codeFrom() ? "111111" : "000000")).body.error, "wrong");
  assert.equal((await d.confirm(ph.id, codeFrom())).body.state, "approved");
  // a signed request
  const body = Buffer.from('{"code":"X"}');
  const h = sign(ph, { body, der: false });
  const ok = await d.check(h, "POST", "/promo", body);
  assert.equal(ok.approved, true);
  assert.equal((await d.check(h, "POST", "/promo", body)).error.body.error, "again", "the same nonce twice");
  assert.equal((await d.check(sign(ph), "POST", "/promo", Buffer.from('{"code":"Y"}'))).error.body.error, "signature", "another body");
  assert.equal((await d.check(sign(ph, { url: "/promo" }), "POST", "/promo?x=1", Buffer.from("{}"))).error.body.error, "signature", "another url");
  assert.equal((await d.check(sign(ph, { at: now() - FRESH - 5 }), "POST", "/promo", Buffer.from("{}"))).error.body.error, "late");
  const fake = sign(other); fake["x-skytok-admin-device"] = ph.id;
  assert.equal((await d.check(fake, "POST", "/promo", Buffer.from("{}"))).error.body.error, "signature", "a key that is not the device's");
  const noVerify = sign(ph); noVerify["x-skytok-verify"] = "x";
  assert.equal((await d.check(noVerify, "POST", "/promo", Buffer.from("{}"))).error.body.error, "prove");
  tick(10);
  assert.equal((await d.list(ph.id))[0].this, true);
  await d.forget(ph.id, "test");
  assert.equal((await d.check(sign(ph), "POST", "/promo", Buffer.from("{}"))).error.body.error, "device");
});

test("a code expires and runs out of tries", async () => {
  const { d, codeFrom, tick } = setup();
  const ph = phone();
  await d.register({ uid: "42", key: ph.b64 }, "v42");
  const code = codeFrom();
  for (let i = 0; i < CODE_TRIES; i++) await d.confirm(ph.id, code === "123456" ? "654321" : "123456");
  assert.equal((await d.confirm(ph.id, code)).body.error, "expired", "tries used up");
  tick(61);
  await d.register({ uid: "42", key: ph.b64 }, "v42");
  tick(601);
  assert.equal((await d.confirm(ph.id, codeFrom())).body.error, "expired", "too late");
});
