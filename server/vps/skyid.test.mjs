// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// node --test skyid.test.mjs — SkyID core (skyid.mjs) on a temporary folder: sign-in, methods, TikTok links, migration.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { createSkyID, usernameProblem, imageType, FIRST_ID } from "./skyid.mjs";

function setup(over = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), "skyid-"));
  const badges = [];
  const google = { sub: "g-1", email: "user@example.com", nonce: null };
  const fetch = async (url, init) => {
    assert.equal(url, "https://oauth2.googleapis.com/token");
    const b = new URLSearchParams(init.body);
    assert.ok(b.get("code_verifier"), "PKCE verifier sent");
    return { ok: true, json: async () => ({ id_token: "fake" }) };
  };
  const s = createSkyID({ dir, env: { GOOGLE_CLIENT_ID: "cid", GOOGLE_CLIENT_SECRET: "secret" }, fetch,
    jwtVerify: async () => ({ sub: google.sub, email: google.email, email_verified: true, name: "G User", nonce: google.nonce }),
    badge: { give: async (uid, id) => badges.push(["give", uid, id]), take: async (uid, id) => badges.push(["take", uid, id]) }, ...over });
  return { s, dir, badges, google };
}
// a Telegram sign-in from start to session
async function tgLogin(s, tgId, purpose = "login", sky) {
  const st = await s.tgStart(purpose, sky);
  const code = new URL(st.url).searchParams.get("start").slice(4);
  assert.equal((await s.tgPoll(st.attempt)).body.state, "pending");
  assert.equal((await s.tgConfirm(code, { tg_id: tgId, tg_username: "user" + tgId, tg_name: "User " + tgId })).status, 200);
  return s.tgPoll(st.attempt, "test");
}
// a Google sign-in through start and callback (the state comes back in the redirect)
async function googleLogin(t, purpose, sky) {
  const st = await t.s.googleStart(purpose, sky);
  const u = new URL(st.redirect);
  assert.equal(u.searchParams.get("code_challenge_method"), "S256");
  t.google.nonce = u.searchParams.get("nonce");
  return t.s.googleCallback(new URLSearchParams({ state: u.searchParams.get("state"), code: "c" }), st.bind, "test");
}

test("rules: usernames, image types", () => {
  assert.equal(usernameProblem("ab"), "От 3 до 20 символов.");
  assert.ok(usernameProblem("Abc"));
  assert.ok(usernameProblem("a..b"));
  assert.ok(usernameProblem("skyid"));
  assert.equal(usernameProblem("sky.user_1"), null);
  assert.equal(imageType(Buffer.from("89504e470d0a1a0a00", "hex")), "png");
  assert.equal(imageType(Buffer.from("ffd8ffe000", "hex")), "jpg");
  assert.equal(imageType(Buffer.from("RIFF0000WEBPVP8 ")), "webp");
  assert.equal(imageType(Buffer.from("GIF89a000000")), null);
});

test("Telegram sign-in: a new SkyID, the same one next time; the code alone gives no session; cancel and expiry", async () => {
  const { s } = setup();
  const first = await tgLogin(s, "111");
  assert.equal(first.body.state, "done");
  assert.equal(first.body.created, true);
  const sess = await s.session(first.token);
  assert.equal(sess.sky, String(FIRST_ID));
  const again = await tgLogin(s, "111");
  assert.equal(again.body.created, false);
  assert.equal((await s.session(again.token)).sky, String(FIRST_ID));
  // the attempt is used once
  const st = await s.tgStart("login");
  const code = new URL(st.url).searchParams.get("start").slice(4);
  await s.tgConfirm(code, { tg_id: "222" });
  assert.equal((await s.tgPoll(st.attempt)).body.state, "done");
  assert.equal((await s.tgPoll(st.attempt)).body.state, "expired");
  // cancelled before the bot: the bot's confirm is refused
  const c = await s.tgStart("login");
  await s.tgCancel(c.attempt);
  assert.equal((await s.tgConfirm(new URL(c.url).searchParams.get("start").slice(4), { tg_id: "333" })).status, 410);
  assert.equal((await s.tgPoll(c.attempt)).body.state, "cancelled");
});

test("numbers are never given out again, even after deletion", async () => {
  const { s } = setup();
  const a = await tgLogin(s, "1");
  const sa = await s.session(a.token);
  await s.saveProfile(sa.sky, { name: "A", username: "aaa" }, { setup: true });
  assert.equal((await s.deleteAccount(sa, "wrong")).status, 400);
  assert.equal((await s.deleteAccount(sa, "@aaa")).status, 200);
  assert.equal(await s.session(a.token), null);
  const b = await tgLogin(s, "1");   // the same Telegram again: a new account with a new number
  assert.equal((await s.session(b.token)).sky, String(FIRST_ID + 1));
  assert.equal((await s.account(String(FIRST_ID))).status, "deleted");
  assert.equal(await s.publicOf(await s.account(String(FIRST_ID))), null);
});

test("profile: setup, unique @username (case-insensitive), bio 300, avatar types and size", async () => {
  const { s } = setup();
  const a = await s.session((await tgLogin(s, "1")).token);
  const b = await s.session((await tgLogin(s, "2")).token);
  assert.equal((await s.saveProfile(a.sky, { name: "Небесный", username: "Nebeesny" }, { setup: true })).status, 200);
  assert.equal((await s.account(a.sky)).username, "nebeesny");
  assert.equal((await s.account(a.sky)).setup, false);
  assert.equal((await s.saveProfile(b.sky, { name: "B", username: "nebeesny" })).status, 409);
  assert.equal((await s.saveProfile(b.sky, { name: "x".repeat(41), username: "bbb" })).status, 400);
  assert.equal((await s.saveProfile(b.sky, { name: "B", username: "bbb", bio: "y".repeat(301) })).status, 400);
  assert.equal((await s.saveProfile(a.sky, { name: "Небесный", username: "sky_neb" })).status, 200);
  assert.ok(await s.usernameFree("nebeesny"), "the old name is free again");
  assert.equal((await s.setAvatar(a.sky, Buffer.from("GIF89a"))).status, 400);
  assert.equal((await s.setAvatar(a.sky, Buffer.alloc(4 * 1024 * 1024 + 1, 0xff))).status, 413);
  const ok = await s.setAvatar(a.sky, Buffer.from("89504e470d0a1a0a0000", "hex"));
  assert.equal(ok.status, 200);
  assert.match(ok.body.avatar, /\/id\/avatar\/\d+-\d{13}\.png$/);
  assert.ok(await s.avatarFile(ok.body.avatar.split("/").pop()));
});

test("second method (Google), its owner elsewhere refused, the last one never removed — two requests at once", async () => {
  const t = setup();
  const { s } = t;
  const a = await s.session((await tgLogin(s, "1")).token);
  const added = await googleLogin(t, "add", a.sky);
  assert.equal(added.redirect, "/id/?added=google");
  assert.deepEqual((await s.methods(a.sky)).map((m) => m.provider).sort(), ["google", "telegram"]);
  // signing in with Google now opens the same SkyID
  const g = await googleLogin(t, "login");
  assert.equal((await s.session(g.token)).sky, a.sky);
  // another account cannot take this Google
  const b = await s.session((await tgLogin(s, "2")).token);
  assert.equal((await googleLogin(t, "add", b.sky)).status, 409);
  // two removals at once: one wins, the other sees the last method
  const [r1, r2] = await Promise.all([s.removeMethod(a.sky, "telegram"), s.removeMethod(a.sky, "google")]);
  assert.deepEqual([r1.status, r2.status].sort(), [200, 409]);
  assert.equal((await s.methods(a.sky)).length, 1);
  // a wrong bind cookie or a replayed state gives nothing
  const st = await s.googleStart("login");
  const st2 = new URL(st.redirect).searchParams.get("state");
  assert.equal((await s.googleCallback(new URLSearchParams({ state: st2, code: "c" }), "other", "x")).status, 400);
  assert.equal((await s.googleCallback(new URLSearchParams({ state: st2, code: "c" }), st.bind, "x")).status, 400);
});

test("restore access through Google after Telegram was removed", async () => {
  const t = setup();
  const a = await t.s.session((await tgLogin(t.s, "1")).token);
  await googleLogin(t, "add", a.sky);
  assert.equal((await t.s.removeMethod(a.sky, "telegram")).status, 200);
  const g = await googleLogin(t, "login");
  assert.equal((await t.s.session(g.token)).sky, a.sky);
});

test("link from the mod: one request per UID, confirm once (badge once), taken UID stops, unlink takes the badge", async () => {
  const { s, badges } = setup();
  const a = await s.session((await tgLogin(s, "1")).token);
  const b = await s.session((await tgLogin(s, "2")).token);
  const r1 = await s.linkRequest({ uid: "7001", handle: "neb", nick: "Neb" });
  const r2 = await s.linkRequest({ uid: "7001", handle: "neb", nick: "Neb" });   // replaces the first
  assert.equal((await s.linkState("7001", r1.body.request)).body.state, "cancelled");
  const code = r2.body.url.split("/").pop();
  assert.equal((await s.linkView(code)).handle, "neb");
  assert.equal((await s.linkConfirm(a.sky, code)).status, 200);
  assert.equal((await s.linkConfirm(a.sky, code)).status, 410, "used once");
  assert.deepEqual(badges, [["give", "7001", "skyid"]]);
  assert.deepEqual(await s.linkState("7001", r2.body.request), { status: 200, body: { state: "done", sky_id: a.sky, username: null } });
  assert.equal(await s.skyOfTikTok("7001"), a.sky);
  assert.equal((await s.linkRequest({ uid: "7001" })).status, 409);
  // two profiles on one SkyID
  const r3 = await s.linkRequest({ uid: "7002", handle: "neb2" });
  await s.linkConfirm(a.sky, r3.body.url.split("/").pop());
  assert.equal((await s.tiktoks(a.sky)).length, 2);
  // unlink, then the UID can go to another owner
  assert.equal((await s.detachTikTok(a.sky, "7001", "site")).status, 200);
  assert.deepEqual(badges.at(-1), ["take", "7001", "skyid"]);
  const r4 = await s.linkRequest({ uid: "7001", handle: "neb" });
  assert.equal((await s.linkConfirm(b.sky, r4.body.url.split("/").pop())).status, 200);
  assert.equal(await s.skyOfTikTok("7001"), b.sky);
});

test("link conflict: the UID got linked elsewhere between the request and the confirm", async () => {
  const { s } = setup();
  const a = await s.session((await tgLogin(s, "1")).token);
  const b = await s.session((await tgLogin(s, "2")).token);
  const r1 = await s.linkRequest({ uid: "9" });
  const code1 = r1.body.url.split("/").pop();
  // a migration-style link lands first, to a SkyID somebody can sign in to (one with no way in would be taken over)
  await s.migrate([{ uid: "9", handle: "x", tg: { id: "3", username: "x" } }], { dryRun: false });
  assert.equal((await s.linkConfirm(a.sky, code1)).status, 409);
  assert.equal((await s.linkState("9", r1.body.request)).body.state, "conflict");
  assert.notEqual(await s.skyOfTikTok("9"), a.sky);
  assert.notEqual(await s.skyOfTikTok("9"), b.sky);
});

test("migration: dry run changes nothing, real run is repeatable, Telegram conflicts reported, rollback", async () => {
  const { s } = setup();
  const taken = await s.session((await tgLogin(s, "500")).token);   // a SkyID that already has Telegram 500
  const users = [
    { uid: "1001", handle: "Alice.Tok", nick: "Alice", tg: { id: "400", username: "alice" } },
    { uid: "1002", handle: "bob", nick: "Bob", tg: { id: "500", username: "bob" } },     // Telegram already in a SkyID
    { uid: "1003", handle: "alice.tok", nick: "Alice 2" },                             // same name → no username
    { uid: "1004", handle: "", nick: "" },
  ];
  const dry = await s.migrate(users);
  assert.equal(dry.dry_run, true);
  assert.equal(dry.created, 4);
  assert.equal(dry.conflicts.length, 1);
  assert.equal(await s.skyOfTikTok("1001"), null, "dry run wrote nothing");
  const real = await s.migrate(users, { dryRun: false, run: "r1" });
  assert.equal(real.created, 4);
  const alice = await s.account(await s.skyOfTikTok("1001"));
  assert.equal(alice.username, "alice.tok");
  assert.equal(alice.legacy_uid, "1001");
  assert.deepEqual((await s.methods(alice.id)).map((m) => m.provider), ["telegram"]);
  assert.equal((await s.account(await s.skyOfTikTok("1003"))).username, null);
  assert.equal((await s.account(await s.skyOfTikTok("1002"))).id !== taken.sky, true, "not merged");
  // signing in with the migrated Telegram opens the migrated SkyID
  const t = await tgLogin(s, "400");
  assert.equal((await s.session(t.token)).sky, alice.id);
  const again = await s.migrate(users, { dryRun: false, run: "r2" });
  assert.equal(again.created, 0);
  assert.equal(again.skipped, 4);
  const undo = await s.rollback("r1");
  assert.equal(undo.undone, 4);
  assert.equal(await s.skyOfTikTok("1001"), null);
  const next = await s.session((await tgLogin(s, "999")).token);
  assert.ok(Number(next.sky) > Number(alice.id), "numbers are not reused after a rollback");
});

test("deactivate keeps the profile and closes it to services; reactivate", async () => {
  const { s } = setup();
  const a = await s.session((await tgLogin(s, "1")).token);
  await s.saveProfile(a.sky, { name: "A", username: "aaa" });
  assert.equal((await s.deactivate(a.sky)).status, 200);
  assert.equal(await s.publicOf(await s.account(a.sky)), null);
  assert.equal((await s.saveProfile(a.sky, { name: "A", username: "aaa" })).status, 403);
  assert.equal((await s.reactivate(a.sky)).status, 200);
  assert.equal((await s.publicOf(await s.account(a.sky))).username, "aaa");
});

test("a migrated SkyID with no way in is taken over by a link from the mod; the owner's own merge", async () => {
  const t = setup();
  const { s } = t;
  const r = await s.migrate([{ uid: "900", handle: "lost", nick: "Lost", avatar: "/account/avatar/900-1.jpg" },
    { uid: "901", handle: "tgok", nick: "TG", tg: { id: "55", username: "tgok" } }], { dryRun: false, run: "m1" });
  const lost = r.map["900"], withTg = r.map["901"];
  assert.equal(await s.unclaimed(lost), true);
  assert.equal(await s.unclaimed(withTg), false, "a migrated SkyID with Telegram is someone's");
  assert.equal((await s.tiktoks(lost))[0].avatar, "https://skytok.site/account/avatar/900-1.jpg");
  const me = (await s.session((await tgLogin(s, "77")).token)).sky;
  const req = await s.linkRequest({ uid: "900", handle: "lost", nick: "Lost" });
  assert.equal(req.status, 200, "an unclaimed holder does not block the request");
  const r901 = await s.linkRequest({ uid: "901", handle: "tgok" });
  assert.equal(r901.status, 409, JSON.stringify([r901, await s.skyOfTikTok("901"), withTg, r]));
  assert.equal((await s.linkConfirm(me, req.body.url.split("/").pop())).status, 200);
  assert.equal(await s.skyOfTikTok("900"), me);
  assert.equal((await s.account(lost)).status, "deleted");
  assert.equal((await s.account(lost)).merged_into, me);
  assert.equal((await s.account(me)).avatar, "/account/avatar/900-1.jpg", "an empty avatar is filled");
  // the owner's case: a SkyID made by Telegram before the migration takes its TikTok over directly
  const r2 = await s.migrate([{ uid: "902", handle: "own", nick: "Own" }], { dryRun: false, run: "m2" });
  const other = (await s.session((await tgLogin(s, "78")).token)).sky;
  assert.deepEqual((await s.absorb(r2.map["902"], other)).uids, ["902"]);
  assert.equal(await s.skyOfTikTok("902"), other);
  assert.ok(t.badges.some(([op, uid, id]) => op === "give" && uid === "902" && id === "skyid"));
});

test("admin lookup (22.12): by SkyID number, TikTok UID or @handle; linking calls the hook with the new UID", async () => {
  const seen = [];
  const { s } = setup({ linked: async (sky, uid) => seen.push([sky, uid]) });
  const a = await s.session((await tgLogin(s, "1")).token);
  const r = await s.linkRequest({ uid: "6900000000000000001", handle: "Neb.Sky", nick: "Neb" });
  await s.linkConfirm(a.sky, r.body.url.split("/").pop());
  assert.deepEqual(seen, [[a.sky, "6900000000000000001"]]);
  const byId = await s.adminLookup(a.sky);
  assert.equal(byId.sky_id, a.sky);
  assert.equal(byId.status, "active");
  assert.deepEqual(byId.tiktoks.map((t) => [t.uid, t.handle]), [["6900000000000000001", "Neb.Sky"]]);
  assert.ok(byId.tiktoks[0].linked_at && byId.created_at);
  assert.equal((await s.adminLookup("6900000000000000001")).sky_id, a.sky);
  assert.equal((await s.adminLookup("@neb.sky")).sky_id, a.sky);
  assert.equal(await s.adminLookup("@nobody"), null);
  assert.equal(await s.adminLookup("999999"), null);
  assert.equal(await s.adminLookup("100000"), null, "below the first SkyID, not a known UID");
  assert.equal(await s.adminLookup(""), null);
});

test("24.12: a migrated TikTok gets the badge at the sign-in or when the mod asks, once; a SkyID nobody can enter gives none", async () => {
  const t = setup();
  const { s, badges } = t;
  const r = await s.migrate([{ uid: "801", handle: "with_tg", nick: "A", tg: { id: "555", username: "a" } },
    { uid: "802", handle: "no_way_in", nick: "B" }, { uid: "803", handle: "by_mod", nick: "C", tg: { id: "556", username: "c" } }], { dryRun: false });
  assert.deepEqual(badges, [], "the migration itself gives nothing");
  await tgLogin(s, "555");
  assert.deepEqual(badges, [["give", "801", "skyid"]]);
  await tgLogin(s, "555");
  await s.modSeen(r.map["801"], "801");
  assert.equal(badges.length, 1, "once");
  await s.modSeen(r.map["802"], "802");
  assert.equal(badges.length, 1, "unclaimed: linked from the mod, not here");
  await s.modSeen(r.map["803"], "803");
  assert.deepEqual(badges.at(-1), ["give", "803", "skyid"]);
  assert.equal(await s.badgeRegistered(), 0);
  assert.equal(badges.length, 2);
});

test("24.12: those who signed in before the rule get the badge at the server's start; a failed write is tried again", async () => {
  let fail = true;
  const got = [];
  const t = setup({ badge: { give: async (uid) => { if (fail) throw new Error("disk"); got.push(uid); return true; }, take: async () => {} } });
  await t.s.migrate([{ uid: "811", handle: "early", nick: "E", tg: { id: "557", username: "e" } }], { dryRun: false });
  await tgLogin(t.s, "557");
  assert.deepEqual(got, []);
  fail = false;
  assert.equal(await t.s.badgeRegistered(), 1);
  assert.equal(await t.s.badgeRegistered(), 0);
  assert.deepEqual(got, ["811"]);
});

test("24.12: every registered SkyID has the badge after the server's start, in one write; nobody's SkyID and a badge taken away stay as they are", async () => {
  const writes = [];
  const t = setup({ badge: { give: async () => true, take: async () => {}, giveAll: async (uids, id) => { writes.push([[...uids].sort(), id]); return uids.length; } } });
  const r = await t.s.migrate([{ uid: "821", handle: "never_in", nick: "N", tg: { id: "561", username: "n" } }, { uid: "822", handle: "nobody", nick: "B" },
    { uid: "823", handle: "too", nick: "T", tg: { id: "562", username: "t" } }, { uid: "824", handle: "had_it", nick: "H", tg: { id: "563", username: "h" } }], { dryRun: false });
  await t.s.modSeen(r.map["824"], "824");
  assert.equal(await t.s.badgeRegistered(), 2);
  assert.deepEqual(writes, [[["821", "823"], "skyid"]]);
  assert.equal(await t.s.badgeRegistered(), 0);
  assert.equal(writes.length, 1);
});
