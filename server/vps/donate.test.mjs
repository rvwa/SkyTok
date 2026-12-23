// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// node --test donate.test.mjs — YooMoney donations (donate.mjs) on a temporary folder.
import test from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { createDonate, notificationValid, kopecks, ANON } from "./donate.mjs";

const SECRET = "test-secret-123";
const enc = (v) => encodeURIComponent(v).replace(/[!'()*]/g, (c) => "%" + c.charCodeAt(0).toString(16).toUpperCase());
function signed(fields, secret = SECRET) {
  const line = Object.keys(fields).sort().map((k) => `${k}=${enc(fields[k])}`).join("&");
  return new URLSearchParams({ ...fields, sign: crypto.createHmac("sha256", secret).update(line).digest("hex") });
}
const note = (label, over = {}) => ({
  notification_type: "card-incoming", operation_id: "op" + crypto.randomBytes(4).toString("hex"), amount: "194.00",
  withdraw_amount: "200.00", currency: "643", datetime: "2026-12-18T10:00:00Z", sender: "", codepro: "false",
  label, test_notification: "false", unaccepted: "false", lastname: "", firstname: "", email: "", ...over,
});
function kv() {
  const m = new Map();
  return { m, get: async (k) => m.get(k) ?? null, put: async (k, v) => { m.set(k, v); } };
}
function setup(envOver = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "donate-"));
  const BADGES = kv();
  BADGES.m.set("badges", JSON.stringify({ _owner: "1", 1: { name: "owner", badges: [] } }));
  const events = [];
  const env = { YOOMONEY_WALLET: "4100110000000000", YOOMONEY_SECRET: SECRET, DONATE_AUTO: "1", DONATE_MIN_RUB: "50", DONATE_SUPPORT_RUB: "200", ...envOver };
  const d = createDonate({ dir, env, BADGES, event: (...a) => events.push(a) });
  return { d, BADGES, events, dir };
}
const badgesOf = (BADGES, uid) => JSON.parse(BADGES.m.get("badges"))[uid]?.badges || [];

test("kopecks", () => {
  assert.equal(kopecks("200"), 20000);
  assert.equal(kopecks("194.5"), 19450);
  assert.equal(kopecks("0.99"), 99);
  for (const bad of ["", "1e3", "-5", "1.234", "abc", "1,5"]) assert.equal(kopecks(bad), null);
});

test("signature: sign HMAC-SHA256, wrong secret or changed field fails, legacy sha1_hash", () => {
  const p = signed(note("sdabc", { datetime: "2026-12-18T10:00:00Z", firstname: "Иван (тест)" }));
  assert.equal(notificationValid(p, SECRET), true);
  assert.equal(notificationValid(p, "other-secret"), false);
  const q = new URLSearchParams(p); q.set("withdraw_amount", "2000.00");
  assert.equal(notificationValid(q, SECRET), false);
  const r = new URLSearchParams(p); r.delete("sign");
  assert.equal(notificationValid(r, SECRET), false);
  const f = note("sdabc");
  const line = [f.notification_type, f.operation_id, f.amount, f.currency, f.datetime, f.sender, f.codepro, SECRET, f.label].join("&");
  const legacy = new URLSearchParams({ ...f, sha1_hash: crypto.createHash("sha1").update(line).digest("hex") });
  assert.equal(notificationValid(legacy, SECRET), true);
});

test("config: auto only with wallet, secret and DONATE_AUTO=1", () => {
  assert.equal(setup().d.publicConfig().auto, true);
  assert.equal(setup({ DONATE_AUTO: "" }).d.publicConfig().auto, false);
  assert.equal(setup({ YOOMONEY_SECRET: "" }).d.publicConfig().auto, false);
  assert.equal(setup({ YOOMONEY_WALLET: "" }).d.publicConfig().auto, false);
  const c = setup({ DONATE_AUTO: "" }).d.publicConfig();
  assert.deepEqual(Object.keys(c).sort(), ["auto", "donate_min_rub", "fundraise", "min_rub", "stars", "support_rub"]);
  assert.equal(c.min_rub, 200);   // mod 2.1.156 shows min_rub as the Supporter sum
  assert.equal(c.support_rub, 200);
  assert.equal(c.donate_min_rub, 50);
});

test("order → paid notification → Supporter once; duplicate op ignored", async () => {
  const { d, BADGES } = setup();
  assert.equal((await d.order(7555802330240336918)).status, 400);   // a number, not a string
  const o = await d.order("7555802330240336918");
  assert.equal(o.status, 200);
  assert.match(o.body.label, /^sd[0-9a-f]{20}$/);
  const pay = new URL(o.body.pay_url);
  assert.equal(pay.origin + pay.pathname, "https://yoomoney.ru/quickpay/confirm");
  assert.equal(pay.searchParams.get("label"), o.body.label);
  assert.equal(pay.searchParams.get("receiver"), "4100110000000000");
  assert.equal(pay.searchParams.get("sum"), "200");
  assert.equal(o.body.pay_page, `https://skytok.site/donate/pay/${o.body.label}`);
  assert.equal((await d.order("7555802330240336918")).body.label, o.body.label);   // the pending order again
  assert.equal((await d.status("7555802330240336918")).body.status, "pending");
  const page = await d.payPage(o.body.label);
  assert.match(page, /name="label" value="sd[0-9a-f]{20}"/);
  assert.match(page, /action="https:\/\/yoomoney.ru\/quickpay\/confirm"/);
  const n = note(o.body.label);
  assert.equal(await d.notify(signed(n)), 200);
  assert.equal((await d.status("7555802330240336918")).body.status, "granted");
  assert.deepEqual(badgesOf(BADGES, "7555802330240336918"), ["supporter"]);
  assert.equal(JSON.parse(BADGES.m.get("grantlog"))["7555802330240336918"].supporter.src, "donate:" + o.body.label);
  assert.equal(await d.notify(signed(n)), 200);   // same operation_id again
  const s = await d.stats();
  assert.equal(s.all.payments, 1);
  assert.equal(s.all.paid_k, 20000);
  assert.equal(s.all.credited_k, 19400);
  assert.equal(s.all.supporters, 1);
  assert.equal(s.to_withdraw_k, 19400);
});

test("below 200 → underpaid (no badge), topped up to 200 → granted", async () => {
  const { d, BADGES } = setup();
  const o = (await d.order("42")).body;
  assert.equal(o.min_rub, 200);
  assert.equal(o.donate_min_rub, 50);
  assert.match(await d.payPage(o.label), /min="50"[^>]*value="200"/);
  await d.notify(signed(note(o.label, { withdraw_amount: "30.00", amount: "29.10" })));
  assert.equal((await d.status("42")).body.status, "underpaid");
  await d.notify(signed(note(o.label, { withdraw_amount: "120.00", amount: "116.40" })));
  assert.equal((await d.status("42")).body.status, "underpaid");
  assert.equal((await d.status("42")).body.paid_rub, 150);
  assert.deepEqual(badgesOf(BADGES, "42"), []);
  await d.sweep();
  assert.deepEqual(badgesOf(BADGES, "42"), []);
  await d.notify(signed(note(o.label, { withdraw_amount: "50.00", amount: "48.50" })));
  assert.equal((await d.status("42")).body.status, "granted");
  assert.deepEqual(badgesOf(BADGES, "42"), ["supporter"]);
});

test("bad signature, test, held, foreign, unknown label give nothing", async () => {
  const { d, BADGES, events } = setup();
  const o = (await d.order("43")).body;
  assert.equal(await d.notify(signed(note(o.label), "wrong-secret")), 403);
  assert.equal(await d.notify(signed(note(o.label, { test_notification: "true" }))), 200);
  assert.equal(await d.notify(signed(note(o.label, { unaccepted: "true" }))), 200);
  assert.equal(await d.notify(signed(note(o.label, { currency: "840" }))), 200);
  assert.equal(await d.notify(signed(note("sd" + "1".repeat(20)))), 200);
  assert.equal(await d.notify(signed(note(""))), 200);
  assert.equal((await d.status("43")).body.status, "pending");
  assert.deepEqual(badgesOf(BADGES, "43"), []);
  assert.ok(events.some((e) => /тестовое/.test(e[2])));
  const s = await d.stats();
  assert.equal(s.all.supporters, 0);
  assert.equal(s.all.review, 4);   // held, foreign, two unmatched
});

test("orders and notifications are refused while auto is off; manual marks", async () => {
  const { d } = setup({ DONATE_AUTO: "0" });
  assert.equal((await d.order("44")).body.error, "auto_off");
  assert.equal(await d.payPage("sd" + "1".repeat(20)), null);
  assert.equal((await d.manual({ kind: "stars", amount: 50 })).status, 200);
  assert.equal((await d.manual({ kind: "withdraw", amount: "100.50" })).status, 200);
  assert.equal((await d.manual({ kind: "grant", uid: "44" })).status, 200);
  assert.equal((await d.manual({ kind: "nope" })).status, 400);
  const s = await d.stats();
  assert.equal(s.all.stars, 50);
  assert.equal(s.withdrawn_k, 10050);
  assert.equal(s.all.supporters, 1);
  const noSecret = setup({ YOOMONEY_SECRET: "" }).d;
  assert.equal(await noSecret.notify(signed(note("x"))), 503);
});

test("/donate page: Supporter by SkyTok ID (from 200) + any sum to the wallet; ANON still counted", async () => {
  const { d, BADGES, events } = setup();
  assert.equal(d.publicConfig().any, "https://skytok.site/donate");
  const page = d.anyPage({ uid: "123456" });
  assert.match(page, /value="123456"/);
  assert.match(page, /href="https:\/\/yoomoney.ru\/to\/4100110000000000"/);
  const go = (o) => d.go(new URLSearchParams(o));
  assert.equal((await go({ uid: "12ab", sum: "300" })).status, 400);
  assert.equal((await go({ uid: "", sum: "300" })).status, 400);
  assert.equal((await go({ uid: "777888", sum: "150" })).status, 400);
  assert.equal(new URL((await go({ uid: "777888", sum: "200", other: "750" })).redirect).searchParams.get("sum"), "750");   // «другая сумма» wins
  assert.match(d.anyPage({ uid: "1", sum: "500" }), /value="500" checked/);
  const u = new URL((await go({ uid: "777 888", sum: "250", type: "PC" })).redirect);
  const label = u.searchParams.get("label");
  assert.match(label, /^sd[0-9a-f]{20}$/);
  assert.equal(u.searchParams.get("sum"), "250");
  assert.equal(u.searchParams.get("paymentType"), "PC");
  assert.equal(new URL((await go({ uid: "777888", sum: "300" })).redirect).searchParams.get("label"), label);   // same open order
  assert.equal(await d.notify(signed(note(ANON, { withdraw_amount: "300.00", amount: "291.00" }))), 200);
  assert.equal(await d.notify(signed(note(label))), 200);
  assert.deepEqual(badgesOf(BADGES, "777888"), ["supporter"]);
  assert.ok(events.some((e) => /без SkyTok ID/.test(e[2])));
  const st = await d.stats();
  assert.equal(st.all.payments, 2);
  assert.equal(st.all.credited_k, 29100 + 19400);
  assert.equal(st.all.supporters, 1);
  assert.equal(setup({ DONATE_AUTO: "0" }).d.publicConfig().any, undefined);
});
