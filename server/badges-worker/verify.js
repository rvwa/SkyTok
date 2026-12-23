// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Account verification by a comment (2.1.40, owner: «верификация аккаунта: сервер генерирует случайный код, ты вставляешь
// его в публичное место, где сервер может его прочитать; сделай, что код приходит комментарием под видео автора; после
// успешной верификации комментарий сам удаляется»).
//
// Why: an account id is public (every profile a phone loads carries it), so «I am <id>, let me change its badges» proves
// nothing. The server hands out a code nobody else has; the account writes it in a comment under one of the author's
// videos; the server reads that video's public comments and sees the code there, written by that very account. Only the
// account itself can comment as itself, so whoever got the code for it owns it.
//
// A code alone sits where anybody can read it, so it comes with a secret («holder») that never goes in a comment: only
// the phone that asked for the code can spend it. The server answers a spent code with a token (kept on the phone, sent
// with every change as x-skytok-verify); the comment can then go (the mod deletes it, the server returns its id).
//
//   GET    /verify.json                 public: {enforce, aweme, link, author} — the video to comment under
//   PUT    /verify.json                 owner only: acknowledges mandatory verification (cannot disable it)
//   POST   /verify/<uid>                {holder?, fresh?} → {code, holder, until, aweme, link, author}
//   POST   /verify/<uid>/check          {holder, aweme?, cid?} → {token, cid, aweme} once the comment is there (cid: read at once, 2.1.69)
//   GET    /verify/<uid>                x-skytok-verify: token → {verified}
//   DELETE /verify/<uid>                admins: the account's tokens and codes go
//
// TikTok is read the way any visitor reads it (its public comment list and video page), from this server, at most
// READS_PER_MIN times a minute for everyone together.

// 18.12 (owner 16.12, «Избранное» 326628: «одно видео удалил, верификация должна проходить через другие»): 7712247526111317270
// was deleted (0 comments left), so the main video is now the newest live one of the list.
const AWEME = "7711112281345543446";            // the author's video the code goes under
// 2.1.45 (owner 27.11): the code may go under any of these videos of his (the mod posts it under one of them at random).
// 22.12: only the start of the list; the live one is read from TikTok (authorVideos)
const VIDEOS = ["7711112281345543446", "7710678832746974486", "7709641738192751894",
  "7708852990991453462", "7708323326476782870", "7707294608442526998", "7706118036377341206",
  "7704749705783168278", "7704718717166325014", "7704361408892472598", "7703566683591462166"];
const AUTHOR_ID = "7555802330240336918";        // @nebeesny: any of this account's videos will do
const AUTHOR_NAME = "nebeesny";
const AUTHOR_SEC = "MS4wLjABAAAAd45u0ydBClMw8FnJbag6RXmolsayzqFy0VGxXa6kUpdwdXWfZ9l3dU-CxzOK6zew";   // the same account, as TikTok's list asks for it
const UA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1";

const VERIFY_TTL = 120 * 24 * 60 * 60;  // seconds; TTL applies to the issuance timestamp already stored on each token
const CODE_LIVES = 3 * 60;         // s: a code is good this long (the one before it as long again after a fresh one); owner 02.12: 3 minutes
const ASKERS = 5;                  // codes out per account at once, one per asking phone
const TOKENS = 5;                  // phones (or reinstalls) verified per account at once
// 2.1.61 (owner 05.12: «авто вериф не работает»; the log of 04.12: 4338 «busy» 503 and 936 «too many» 429 against 128
// verified): every check used to read up to 8 comment pages for itself under one budget of 30 pages a minute for all.
// Now one scan of a video serves every check waiting on it (commentsOf), checks are cheap and may come often, and a code
// found a little after it ran out still counts (the comment was written while it lived).
const TRIES = 400;                 // checks per code (each only looks at the shared scan)
const SPACING = 2;                 // s between two checks of one code
const GRACE = 120;                 // s a code is still accepted after CODE_LIVES (TikTok shows a new comment with a delay)
const READS_PER_MIN = 40;          // TikTok pages read per minute, all accounts together
const PAGES = 12;                  // comment pages (50 each) one scan reads
const SCAN_EVERY = 12;             // s: a video's comments are read again at most this often

const JSONH = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", "access-control-allow-origin": "*" };
const json = (obj, status = 200) => new Response(JSON.stringify(obj), { status, headers: JSONH });
const now = () => Math.floor(Date.now() / 1000);
const isHolder = (h) => typeof h === "string" && /^[0-9a-f]{32}$/.test(h);
const isAweme = (a) => typeof a === "string" && /^\d{8,25}$/.test(a);

function hex(bytes) { return [...bytes].map((b) => b.toString(16).padStart(2, "0")).join(""); }
function random(n) { const b = new Uint8Array(n); crypto.getRandomValues(b); return b; }
async function sha256(text) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return hex(new Uint8Array(d));
}
// short, easy to read and to type: no 0/o, 1/l/i
const ALPHA = "abcdefghjkmnpqrstuvwxyz23456789";
function newCode() {
  const b = random(7);
  return "skytok-" + [...b].map((x) => ALPHA[x % ALPHA.length]).join("");
}

async function readJSON(env, key, fallback) {
  try { const t = await env.BADGES.get(key); return t ? JSON.parse(t) : fallback; } catch { return fallback; }
}

// ---- reading TikTok ------------------------------------------------------------------------------------------------
const reads = [];
function aReadToSpare() {
  const t = Date.now();
  while (reads.length && t - reads[0] > 60000) reads.shift();
  if (reads.length >= READS_PER_MIN) return false;
  reads.push(t);
  return true;
}
// 20.12 (owner's photo 332288: «TikTok не ответил серверу»): TikTok at times answers 200 with an empty body or a non-zero
// status_code (it throttles servers), and r.json() threw on that without a word in the journal. Such an answer, a 5xx or a
// timeout is tried once more after a short pause; every failure is logged with the status, size and time only (never a
// uid, a comment or the video).
const pause = (ms) => new Promise((r) => setTimeout(r, ms));
async function tiktokOnce(url, kind) {
  const t0 = Date.now();
  const what = url.includes("/api/comment/list/") ? "comments" : "videos";
  let status = 0, size = 0;
  try {
    const r = await fetch(url, {
      headers: { "user-agent": UA, "referer": "https://www.tiktok.com/", "accept-language": "en" },
      redirect: "follow",
      signal: AbortSignal.timeout(15000),
    });
    status = r.status;
    const text = await r.text();
    size = text.length;
    if (!r.ok) throw Object.assign(new Error(`http ${status}`), { again: status >= 500 || status === 429 });
    if (kind !== "json") return text;
    if (!text.trim()) throw Object.assign(new Error("empty body"), { again: true });
    let j;
    try { j = JSON.parse(text); } catch { throw Object.assign(new Error("not json"), { again: true }); }
    const bad = j && (j.status_code || j.statusCode);
    if (bad) throw Object.assign(new Error(`status_code ${bad}`), { again: true });
    return j;
  } catch (e) {
    const again = e.again ?? (e.name === "TimeoutError" || e.name === "AbortError" || !status);
    console.error(`verify tiktok ${what}: ${e.name === "TimeoutError" ? "timeout" : e.message} (http ${status || "-"}, ${size} B, ${Date.now() - t0} ms)`);
    throw Object.assign(e, { again });
  }
}
async function tiktok(url, kind) {
  try { return await tiktokOnce(url, kind); }
  catch (e) {
    if (!e.again) throw e;
    await pause(700);
    return tiktokOnce(url, kind);
  }
}

// 22.12 (owner, Saved 336009: «для верификации подходит любое моё видео»): the server took a code only under the eleven
// videos written above, so a code under a newer one was never found. The author's public list is now read every half an
// hour: new videos join by themselves, deleted ones and those with comments off leave. A video the list does not know yet
// (uploaded minutes ago) asks for one more read, at most once a minute for everyone, so checks with made-up videos cannot
// eat the shared budget (audit DoS 3).
const LIST_EVERY = 30 * 60;        // s
const LIST_AGAIN = 60;             // s between two reads, whoever asks
const LIST_PAGES = 6, LIST_MAX = 60;
let videos = null;                 // {at, ids}, newest first; kept in BADGES as «vvids»
let listReading = null, listTried = 0;

async function readAuthorVideos() {
  const ids = [];
  let cursor = Date.now(), whole = false;
  for (let page = 0; page < LIST_PAGES && ids.length < LIST_MAX; page++) {
    if (!aReadToSpare()) break;
    const q = new URLSearchParams({ aid: "1988", app_name: "tiktok_web", device_platform: "web_pc", channel: "tiktok_web",
      device_id: "73" + String(Math.floor(Math.random() * 1e15)).padStart(15, "0") + "00", from_page: "user", type: "1", count: "15",
      language: "en", app_language: "en", region: "US", secUid: AUTHOR_SEC, cursor: String(cursor) });
    let j;
    try { j = await tiktok(`https://www.tiktok.com/api/creator/item_list/?${q}`, "json"); }
    catch (e) { if (!page) throw e; break; }
    const items = Array.isArray(j.itemList) ? j.itemList : [];
    let oldest = cursor;
    for (const v of items) {
      if (!v || !isAweme(String(v.id || "")) || String(v.author?.id || "") !== AUTHOR_ID) continue;
      const made = Number(v.createTime) * 1000;
      if (made > 0 && made < oldest) oldest = made;
      if (v.privateItem || v.secret || v.forFriend || Number(v.itemCommentStatus)) continue;   // nobody else could comment there
      if (!ids.includes(String(v.id))) ids.push(String(v.id));
    }
    if (!j.hasMorePrevious) { whole = true; break; }
    if (!items.length || oldest >= cursor) break;
    cursor = oldest;
  }
  return { ids, whole };
}

export function refreshAuthorVideos(env) {
  if (listReading) return listReading;
  if (now() - listTried < LIST_AGAIN) return Promise.resolve();
  listTried = now();
  listReading = (async () => {
    try {
      const had = await authorVideos(env);
      const { ids, whole } = await readAuthorVideos();
      if (!ids.length) return;   // an empty answer is TikTok holding back, not an empty profile
      const next = whole ? ids : [...ids, ...had.filter((v) => !ids.includes(v))];
      videos = { at: now(), ids: next.slice(0, LIST_MAX) };
      await env.BADGES.put("vvids", JSON.stringify(videos));
    } catch (e) { console.error(`verify videos: ${e.message}`); }
    finally { listReading = null; }
  })();
  return listReading;
}
// Started by the server (server.mjs), so a request never waits for the list.
export function watchAuthorVideos(env) {
  const look = () => refreshAuthorVideos(env);
  setTimeout(look, 5000).unref();
  setInterval(look, LIST_EVERY * 1000).unref();
}
async function authorVideos(env) {
  if (!videos) {
    const kept = await readJSON(env, "vvids", null);
    const ids = Array.isArray(kept?.ids) ? kept.ids.filter(isAweme) : [];
    videos = ids.length ? { at: Number(kept.at) || 0, ids } : { at: 0, ids: [...VIDEOS] };
  }
  return videos.ids;
}
async function isAuthorsVideo(env, aweme) {
  if ((await authorVideos(env)).includes(aweme)) return true;
  await refreshAuthorVideos(env);
  return (await authorVideos(env)).includes(aweme);
}
// What the phones are told: the videos to pick from, and the one to open by hand.
async function whereToComment(env) {
  const ids = await authorVideos(env);
  const main = ids.includes(AWEME) ? AWEME : ids[0];
  return { aweme: main, link: `https://www.tiktok.com/@${AUTHOR_NAME}/video/${main}`, author: AUTHOR_NAME, videos: ids };
}

// One shared scan per video: {at, list: [{uid, text, cid, name}]}; checks waiting on it share the one in flight.
const scans = new Map();
async function commentsOf(aweme) {
  const s = scans.get(aweme);
  if (s && s.list && Date.now() / 1000 - s.at < SCAN_EVERY) return s.list;
  if (s && s.pending) return s.pending;
  const pending = (async () => {
    const list = [];
    let cursor = 0, read = 0;
    for (let page = 0; page < PAGES; page++) {
      if (!aReadToSpare()) break;
      let j;
      try {
        j = await tiktok(`https://www.tiktok.com/api/comment/list/?aid=1988&aweme_id=${aweme}&count=50&cursor=${cursor}`, "json");
      } catch (e) { if (!read) throw e; break; }
      read++;
      for (const c of j.comments || []) {
        for (const x of [c, ...(c.reply_comment || [])]) {
          const who = x.user || {};
          list.push({ uid: String(who.uid || ""), text: String(x.text || "").toLowerCase(), cid: String(x.cid || ""), name: String(who.unique_id || "") });
        }
      }
      if (!j.has_more) break;
      cursor = Number(j.cursor) || cursor + 50;
    }
    if (!read) {
      // Nothing could be read now: an older scan still answers; with none, the check is asked to come back.
      if (s && s.list) return s.list;
      throw Object.assign(new Error("busy"), { busy: true });
    }
    return list;
  })();
  scans.set(aweme, { ...(s || {}), pending });
  try {
    const list = await pending;
    scans.set(aweme, { at: Date.now() / 1000, list });
    if (scans.size > 50) scans.delete(scans.keys().next().value);
    return list;
  } catch (e) {
    scans.set(aweme, { ...(s || {}), pending: null });
    throw e;
  }
}

// The account's comment with one of the codes under the video: {cid, name} or null.
async function findComment(aweme, uid, codes) {
  const c = (await commentsOf(aweme)).find((x) => x.uid === uid && codes.some((code) => x.text.includes(code)));
  return c ? { cid: c.cid, name: c.name } : null;
}

// 2.1.69 (owner 07.12: «если всё написалось, всё мгновенно верифицируется»): the mod sends the id TikTok gave its comment;
// the comment list with insert_ids=<cid> puts that one first, so one small read finds it without waiting for a scan.
const cidSeen = new Map();   // cid -> {at, c|null}: a retried check within 2 s reads nothing again
async function commentById(aweme, cid) {
  const key = aweme + ":" + cid;   // audit 07.12: per video, so a check naming another video cannot spoil the answer
  const hit = cidSeen.get(key);
  if (hit && Date.now() - hit.at < 2000) return hit.c;
  if (!aReadToSpare()) return null;
  const j = await tiktok(`https://www.tiktok.com/api/comment/list/?aid=1988&aweme_id=${aweme}&count=3&cursor=0&insert_ids=${cid}`, "json");
  const x = (j.comments || []).find((y) => String(y.cid || "") === cid && (!y.aweme_id || String(y.aweme_id) === aweme)) || null;
  const c = x ? { uid: String(x.user?.uid || ""), text: String(x.text || "").toLowerCase(), cid, name: String(x.user?.unique_id || "") } : null;
  cidSeen.set(key, { at: Date.now(), c });
  if (cidSeen.size > 500) cidSeen.delete(cidSeen.keys().next().value);
  return c;
}

// ---- the endpoints -------------------------------------------------------------------------------------------------
const validTokenAge = (rec, t) =>
  Number.isSafeInteger(rec?.at) && rec.at <= t + 60 && t - rec.at <= VERIFY_TTL;

// Shared by the mod-facing worker and the SkyStore session verifier.
export async function verifiedHash(env, uid, hash) {
  if (!/^\d{1,30}$/.test(String(uid || "")) || !/^[0-9a-f]{64}$/.test(String(hash || ""))) return false;
  const vt = await readJSON(env, "vt:" + uid, null);
  const t = now();
  return Array.isArray(vt?.tokens) && vt.tokens.some((rec) => validTokenAge(rec, t) && rec.h === hash);
}

export async function verifiedRequest(request, env, uid) {
  const token = (request.headers.get("x-skytok-verify") || "").trim();
  return /^[0-9a-f]{64}$/.test(token) && await verifiedHash(env, uid, await sha256(token));
}

async function ask(request, env, uid) {
  let body;
  try { body = await request.json(); } catch { body = {}; }
  body = body && typeof body === "object" ? body : {};
  const t = now();
  const doc = await readJSON(env, "vf:" + uid, { asks: [] });
  const asks = Array.isArray(doc.asks) ? doc.asks : [];
  let mine = isHolder(body.holder) ? asks.find((a) => a.holder === body.holder) : null;
  if (mine && !body.fresh && t - mine.made <= CODE_LIVES) {
    mine.tried = 0;   // the same phone gets its code back, as long as it lives (it may be in a comment already)
  } else if (mine) {
    mine.was = mine.code; mine.wasMade = mine.made;
    mine.code = newCode(); mine.made = t; mine.tried = 0; mine.last = 0;
  } else {
    // 2.1.63 (own audit): a new phone used to push the oldest out, so 5 asks from anyone threw out the owner's own code in
    // the middle of verifying. Only codes that can no longer be used make room now; with none, the new phone waits.
    const live = asks.filter((a) => t - a.made <= CODE_LIVES + GRACE || (a.tg && t - a.tg.made <= TG_LIVES));
    if (live.length >= ASKERS) return json({ error: "too many phones", wait: Math.max(5, CODE_LIVES + GRACE - (t - Math.min(...live.map((a) => a.made)))) }, 429);
    asks.length = 0;
    asks.push(...live);
    mine = { holder: hex(random(16)), code: newCode(), made: t, tried: 0, last: 0 };
    asks.unshift(mine);
  }
  await env.BADGES.put("vf:" + uid, JSON.stringify({ asks }));
  return json({ code: mine.code, holder: mine.holder, until: mine.made + CODE_LIVES, ...(await whereToComment(env)) });
}

async function check(request, env, uid) {
  let body;
  try { body = await request.json(); } catch { body = {}; }
  body = body && typeof body === "object" ? body : {};
  if (!isHolder(body.holder)) return json({ error: "holder" }, 400);
  const t = now();
  const doc = await readJSON(env, "vf:" + uid, { asks: [] });
  const asks = Array.isArray(doc.asks) ? doc.asks : [];
  const mine = asks.find((a) => a.holder === body.holder);
  if (!mine) return json({ error: "ask first" }, 410);
  // 2.1.61: confirmed in Telegram by the account's own linked Telegram (askTg / approveTg): no comment needed.
  if (mine.tg?.ok && t - mine.tg.made <= TG_LIVES) {
    const link = await linkedTg(env, uid);
    if (link?.id && link.id === mine.tg.approvedID)
      return issue(env, uid, t, { cid: "", name: mine.tg.name || "", aweme: "" });
  }
  const codes = [];
  if (t - mine.made <= CODE_LIVES + GRACE) codes.push(mine.code);
  if (mine.was && t - mine.wasMade <= CODE_LIVES + GRACE) codes.push(mine.was);
  if (!codes.length) return json({ error: "expired" }, 410);
  if (mine.tried >= TRIES) return json({ error: "too many tries" }, 429);
  if (t - (mine.last || 0) < SPACING) return json({ error: "too often", wait: SPACING - (t - (mine.last || 0)) }, 429);
  mine.tried++; mine.last = t;
  await env.BADGES.put("vf:" + uid, JSON.stringify({ asks }));

  const main = (await whereToComment(env)).aweme;
  let aweme = main, found = null;
  try {
    // the video the mod saw the comment go under, when it is the author's; else the owner's link
    if (isAweme(body.aweme) && await isAuthorsVideo(env, body.aweme)) aweme = body.aweme;
    const cid = String(body.cid || "");
    if (/^\d{5,25}$/.test(cid)) {
      const c = await commentById(aweme, cid).catch(() => null);
      if (c && c.uid === uid && codes.some((code) => c.text.includes(code))) found = { cid: c.cid, name: c.name };
    }
    if (!found) found = await findComment(aweme, uid, codes);
    // a comment left under another of the author's videos while the mod sent the owner's one (or the other way round)
    if (!found && aweme !== main) found = await findComment(main, uid, codes).then((f) => f && { ...f, aweme: main });
  } catch (e) {
    if (e.busy) return json({ error: "busy", wait: 20 }, 503);
    console.error(`verify check: tiktok did not answer (${e.message})`);
    return json({ error: "tiktok did not answer" }, 502);
  }
  if (!found) return json({ error: "not found" }, 404);
  return issue(env, uid, t, { ...found, aweme: found.aweme || aweme });
}

async function issue(env, uid, t, found) {
  const token = hex(random(32));
  const vt = await readJSON(env, "vt:" + uid, { tokens: [] });
  const tokens = Array.isArray(vt.tokens) ? vt.tokens.filter((rec) => validTokenAge(rec, t)) : [];
  tokens.unshift({ h: await sha256(token), at: t });
  tokens.splice(TOKENS);
  await env.BADGES.put("vt:" + uid, JSON.stringify({ tokens, name: found.name, at: t }));
  await env.BADGES.delete("vf:" + uid);   // every outstanding code for this account goes: it is verified now
  return json({ verified: true, token, cid: found.cid, aweme: found.aweme, name: found.name });
}

// ---- 2.1.61 (owner 05.12): the second way, through the bot -----------------------------------------------------------
// Proof of owning the TikTok account: its SkyStore account has a Telegram linked from a session that was already
// verified (accounts.mjs: users/<uid>.tg.proof). The phone asks for a one-time code, opens the bot with it, and the bot
// confirms only if the Telegram user who opened it is that very linked Telegram. The next /check then gets the token.
//   POST /verify/<uid>/tg           {holder} → {link, until}   409 {error: "no_tg"} when no proven Telegram is linked
//   POST /verify/tg/<code>/ok       admins (the bot): {tg_id} → {ok, uid, handle}   403 {error: "other_tg"} · 410 expired
const TG_LIVES = 10 * 60;
async function linkedTg(env, uid) {
  if (!env.ACCOUNTS) return null;
  try {
    const u = await env.ACCOUNTS.get(`users/${uid}`, "json");
    if (!u || !u.tg) return null;
    return u.tg.proof ? { id: String(u.tg.id), handle: u.handle || "" } : { unproven: true };
  } catch { return null; }
}
async function askTg(request, env, uid) {
  let body;
  try { body = await request.json(); } catch { body = {}; }
  if (!isHolder(body && body.holder)) return json({ error: "holder" }, 400);
  const doc = await readJSON(env, "vf:" + uid, { asks: [] });
  const mine = (doc.asks || []).find((a) => a.holder === body.holder);
  if (!mine) return json({ error: "ask first" }, 410);
  const tg = await linkedTg(env, uid);
  // 2.1.63 (owner 05.12: «пишет „войдите в аккаунт через SkyStore“, хотя я вошёл»): two cases now. no_tg: no Telegram on the
  // account. tg_unproven: one is linked, but from a sign-in that had not proven the TikTok account (before 2.1.63 any
  // sign-in), so it cannot vouch for it: verify by the comment once, then link the Telegram again in SkyStore.
  if (!tg) return json({ error: "no_tg" }, 409);
  if (tg.unproven) return json({ error: "tg_unproven" }, 409);
  const t = now();
  const code = hex(random(10));
  mine.tg = { code, made: t, ok: false };
  await env.BADGES.put("vf:" + uid, JSON.stringify(doc));
  await env.BADGES.put("vtg:" + code, JSON.stringify({ uid, holder: body.holder, made: t }));
  return json({ link: `https://t.me/SkyTok_Robot?start=vf_${code}`, until: t + TG_LIVES });
}
async function approveTg(request, env, code) {
  let body;
  try { body = await request.json(); } catch { body = {}; }
  const rec = await readJSON(env, "vtg:" + code, null);
  if (!rec || now() - rec.made > TG_LIVES) return json({ error: "expired" }, 410);
  const tg = await linkedTg(env, rec.uid);
  if (!tg || tg.unproven || tg.id !== String(body && body.tg_id || "")) return json({ error: "other_tg" }, 403);
  const doc = await readJSON(env, "vf:" + rec.uid, { asks: [] });
  const mine = (doc.asks || []).find((a) => a.holder === rec.holder);
  if (!mine || !mine.tg || mine.tg.code !== code) return json({ error: "expired" }, 410);
  mine.tg.ok = true;
  mine.tg.approvedID = tg.id;
  mine.tg.name = tg.handle;
  await env.BADGES.put("vf:" + rec.uid, JSON.stringify(doc));
  await env.BADGES.delete("vtg:" + code);
  return json({ ok: true, uid: rec.uid, handle: tg.handle });
}

export async function handleVerify(request, env, path, { isOwner, isLocalBot }) {
  if (path === "/verify.json") {
    if (request.method === "GET") {
      return json({ enforce: true, ...(await whereToComment(env)) });
    }
    if (request.method === "PUT") {
      if (!isOwner(request)) return json({ error: "owner_only" }, 403);
      const body = await request.json().catch(() => null);
      if (body?.enforce !== true) return json({ error: "verification_required" }, 400);
      return json({ ok: true, enforce: true });
    }
    return new Response("method not allowed", { status: 405 });
  }
  const ok = path.match(/^\/verify\/tg\/([0-9a-f]{20})\/ok$/);
  if (ok) {
    if (request.method !== "POST") return new Response("method not allowed", { status: 405 });
    if (!isLocalBot(request)) return json({ error: "bot_only" }, 403);
    return approveTg(request, env, ok[1]);
  }
  const tgm = path.match(/^\/verify\/(\d{1,30})\/tg$/);
  if (tgm) return request.method === "POST" ? askTg(request, env, tgm[1]) : new Response("method not allowed", { status: 405 });
  const m = path.match(/^\/verify\/(\d{1,30})(\/check)?$/);
  if (!m) return null;
  const uid = m[1];
  if (m[2]) return request.method === "POST" ? check(request, env, uid) : new Response("method not allowed", { status: 405 });
  if (request.method === "POST") return ask(request, env, uid);
  if (request.method === "GET") return json({ verified: await verifiedRequest(request, env, uid) });
  if (request.method === "DELETE") {
    if (!isOwner(request)) return json({ error: "owner_only" }, 403);
    await env.BADGES.delete("vt:" + uid);
    await env.BADGES.delete("vf:" + uid);
    return json({ ok: true });
  }
  return new Response("method not allowed", { status: 405 });
}
