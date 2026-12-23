// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// node --test skyid-donate.test.mjs — donations by SkyID (part 7): donate.mjs + skyid.mjs on a temporary folder.
import test from "node:test";
import assert from "node:assert/strict";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { createDonate } from "./donate.mjs";
import { createSkyID } from "./skyid.mjs";

const SECRET = "test-secret-123";
const enc = (v) => encodeURIComponent(v).replace(/[!'()*]/g, (c) => "%" + c.charCodeAt(0).toString(16).toUpperCase());
function signed(fields) {
  const line = Object.keys(fields).sort().map((k) => `${k}=${enc(fields[k])}`).join("&");
  return new URLSearchParams({ ...fields, sign: crypto.createHmac("sha256", SECRET).update(line).digest("hex") });
}
const note = (label, over = {}) => signed({ notification_type: "card-incoming", operation_id: "op" + crypto.randomBytes(4).toString("hex"),
  amount: "194.00", withdraw_amount: "200.00", currency: "643", datetime: "2026-12-20T10:00:00Z", sender: "", codepro: "false",
  label, test_notification: "false", unaccepted: "false", lastname: "", firstname: "", email: "", ...over });

function setup() {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "skyid-donate-"));
  const shown = new Map();   // uid -> Set of badges, the way server.mjs skyidBadge keeps them (false = no change)
  const has = (uid) => shown.get(uid) || shown.set(uid, new Set()).get(uid);
  const badge = { give: async (uid, id) => (has(uid).has(id) ? false : (has(uid).add(id), true)),
    take: async (uid, id) => (has(uid).delete(id) ? true : false) };
  const s = createSkyID({ dir: path.join(tmp, "skyid"), badge });
  const BADGES = { m: new Map([["badges", JSON.stringify({ _owner: "1" })]]) };
  BADGES.get = async (k) => BADGES.m.get(k) ?? null; BADGES.put = async (k, v) => { BADGES.m.set(k, v); };
  const env = { YOOMONEY_WALLET: "4100110000000000", YOOMONEY_SECRET: SECRET, DONATE_AUTO: "1", DONATE_MIN_RUB: "50", DONATE_SUPPORT_RUB: "200" };
  const d = createDonate({ dir: path.join(tmp, "donate"), env, BADGES,
    sky: { skyOf: (u) => s.skyOfTikTok(u), grant: (...a) => s.grantRight(...a), revoke: (...a) => s.revokeRight(...a) } });
  return { s, d, has, BADGES };
}
async function account(s, tg) {
  const st = await s.tgStart("login");
  await s.tgConfirm(new URL(st.url).searchParams.get("start").slice(4), { tg_id: tg, tg_username: "u" + tg, tg_name: "U " + tg });
  const sess = await s.session((await s.tgPoll(st.attempt, "t")).token);
  return sess.sky;
}
async function link(s, sky, uid) {
  const r = await s.linkRequest({ uid, handle: "h" + uid, nick: "N" });
  const code = r.body.url.split("/").pop();
  assert.equal((await s.linkConfirm(sky, code)).status, 200);
}
const card = async (s, id) => s.publicOf(await s.account(id));

test("SkyID donation: order to recipient_sky_id, paid → right on every linked TikTok, idempotent, history for both", async () => {
  const { s, d, has } = setup();
  const A = await account(s, "10"), B = await account(s, "20");
  await link(s, A, "111");
  assert.deepEqual(d.catalog().items.map((i) => [i.id, i.price_rub, i.term_days]), [["supporter", 200, null]]);
  assert.equal((await d.skyOrder({ recipient: await card(s, A), item: "supporter", sumRub: "100" })).body.error, "bad_sum");
  assert.equal((await d.skyOrder({ recipient: await card(s, A), item: "coins" })).body.error, "bad_item");
  const o = await d.skyOrder({ recipient: await card(s, A), item: "supporter", payer: { uid: "333", sky: B } });
  assert.equal(o.status, 200);
  assert.match(o.body.pay_url, /^https:\/\/yoomoney\.ru\/quickpay\/confirm\?/);
  assert.equal(o.body.amount_rub, 200);
  assert.equal((await d.skyOrder({ recipient: await card(s, A), item: "supporter", payer: { uid: "333", sky: B } })).body.order, o.body.order, "the same open order again");
  assert.equal((await d.orderState(o.body.order)).body.status, "awaiting_payment");

  const n = note(o.body.order);
  assert.equal(await d.notify(n), 200);
  assert.equal(await d.notify(n), 200);   // YooMoney retries: nothing twice
  assert.equal((await d.orderState(o.body.order)).body.status, "granted");
  assert.ok(has("111").has("supporter"));
  assert.deepEqual((await s.rightsView(A)).map((r) => [r.id, r.active, r.until]), [["supporter", true, null]]);
  assert.deepEqual(await s.rightsView(B), [], "the payer gets nothing");
  const mineA = (await d.ordersOf(A)).map((x) => d.view(x, A)), mineB = (await d.ordersOf(B)).map((x) => d.view(x, B));
  assert.equal(mineA.length, 1); assert.equal(mineA[0].mine, false); assert.equal(mineA[0].recipient.sky_id, A);
  assert.equal(mineB.length, 1); assert.equal(mineB[0].mine, true, "B paid for A");

  // a second linked TikTok shows the right too; one that had Supporter by itself keeps it after unlinking
  await link(s, A, "112");
  assert.ok(has("112").has("supporter"));
  has("222").add("supporter");
  await link(s, A, "222");
  await s.detachTikTok(A, "222", "site");
  assert.ok(has("222").has("supporter"), "its own badge stays");
  await s.detachTikTok(A, "112", "site");
  assert.ok(!has("112").has("supporter"), "the right stays with the SkyID, not the unlinked TikTok");
});

test("refunds take the right away only when nothing else holds it; manual grants need op, reason and operator", async () => {
  const { s, d, has } = setup();
  const A = await account(s, "30");
  await link(s, A, "511");
  const o1 = await d.skyOrder({ recipient: await card(s, A), item: "supporter" });
  await d.notify(note(o1.body.order));
  const o2 = await d.skyOrder({ recipient: await card(s, A), item: "supporter", sumRub: "300" });
  assert.notEqual(o2.body.order, o1.body.order);
  await d.notify(note(o2.body.order, { withdraw_amount: "300.00", amount: "291.00" }));
  assert.equal((await d.manual({ kind: "refund", label: o1.body.order })).body.error, "need_reason_operator");
  assert.equal((await d.manual({ kind: "refund", label: o1.body.order, reason: "chargeback", operator: "nebeesny" })).status, 200);
  assert.equal((await d.orderState(o1.body.order)).body.status, "refunded");
  assert.ok(has("511").has("supporter"), "the second order still holds it");
  await d.notify(note(o1.body.order));   // a later payment on a refunded order gives nothing
  assert.equal((await d.orderState(o1.body.order)).body.status, "refunded");
  await d.manual({ kind: "refund", label: o2.body.order, reason: "chargeback", operator: "nebeesny" });
  assert.ok(!has("511").has("supporter"));
  assert.equal((await s.rightsView(A))[0].active, false);

  assert.equal((await d.manual({ kind: "grant", sky_id: A })).body.error, "need_op_reason_operator");
  const g = { kind: "grant", sky_id: A, op: "receipt-77", reason: "чек в ЛС", operator: "nebeesny", role: "owner" };
  assert.equal((await d.manual(g)).status, 200);
  assert.equal((await d.manual(g)).body.already, true);
  assert.ok(has("511").has("supporter"));
  assert.equal((await d.manual({ ...g, kind: "revoke" })).status, 200);
  assert.ok(!has("511").has("supporter"));
});

test("old orders by UID: a linked UID pays for its SkyID, an unlinked one the old way", async () => {
  const { s, d, has, BADGES } = setup();
  const A = await account(s, "40");
  await link(s, A, "611");
  const o = await d.order("611");
  assert.equal(o.status, 200);
  await d.notify(note(o.body.label));
  assert.deepEqual((await s.rightsView(A)).map((r) => r.active), [true]);
  assert.ok(has("611").has("supporter"));
  const old = await d.order("622");
  await d.notify(note(old.body.label));
  assert.ok(JSON.parse(BADGES.m.get("badges"))["622"].badges.includes("supporter"), "unlinked: on the UID as before");
});
