// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Profile music and stickers (2.1.64, owner 06.12).
// Music: «полноценный плеер: название, аватарка, скорость, свой mp3 до 2 минут, все пользователи мода видят и могут
// послушать; полноценные плейлисты». Stickers: «косметика для профиля через промокоды, только если ТТ-аккаунт привязан
// к SkyStore; стикеры можно прилепить как угодно на шапку профиля».
// The calls that change something carry the account's verification token (x-skytok-verify); reading is public.
// Files go to the accounts store under mfiles/ (tracks, covers) and cimg/ (sticker pictures); server.mjs streams them
// with Range from /m/<name> and /cimg/<name>.
//
// Music
//   POST /music/<uid>/track     body = MP3 or M4A/AAC (≤ 15 MB) → {url, dur}; M4A and anything over 120 s become the
//                               first 120 s as MP3 128k (2.1.66). 400 bad_mp3 | bad_audio · 503 busy (try again)
//   POST /music/<uid>/cover     body = JPEG or PNG (≤ 1 MB) → {url}
//   PUT  /music/<uid>           {tracks: [{title, url, cover?, speed?} | {sc, title, cover?}]} (≤ 20, in play order) → {tracks}
//                               url / cover: files this account uploaded; speed 0.5–2 (1 by default); the order is the
//                               list's; a track left out is deleted (its file goes within the hour)
//   GET  /music/<uid>.json      {tracks: [{id, title, url, cover, speed, dur}], updated}   public, cached 30 s
// Stickers
//   GET  /cosmetics.json        [{id, name, img}]   the catalog
//   POST /cosmetics             a write token: {id, name} + then POST /cosmetics/<id>/img (PNG/JPEG ≤ 1 MB)
//   GET  /cosmetics/<uid>.json  {items: [ids the account has], layout: [{id, x, y, scale, rot}]}   public, cached 30 s
//   PUT  /cosmetics/<uid>/layout {layout: [{id, x, y, scale, rot}]} (≤ 20, only stickers it has; x, y 0–1 of the
//                               header, scale 0.2–4, rot −180…180) → {layout}
//   An account gets stickers from promo codes (promo.js, "cosmetic:<id>"), only if it has a SkyStore account.
//   Errors: 401 verify_required · 400 bad_* · 404 no_account · 413 too_large · 429 limit

import { spawn } from "node:child_process";
import fsp from "node:fs/promises";
import os from "node:os";
import path from "node:path";

const TRACK_MAX = 5 * 1024 * 1024, TRACK_SECONDS = 120, COVER_MAX = 1024 * 1024, TRACKS_MAX = 20;
// 2.1.66 (owner 06.12: «добавлять музыку прямо из видео в TikTok себе в плейлист»): a video's sound is M4A (AAC) and
// often longer than 2 minutes. M4A, and an MP3 longer than 120 s, go through ffmpeg: the first 120 s as MP3 128k.
const INPUT_MAX = 15 * 1024 * 1024;
let transcoding = 0;
async function toMp3(buf, format) {
  if (transcoding >= 2) return { error: "busy" };
  transcoding++;
  const dir = await fsp.mkdtemp(path.join(os.tmpdir(), "skytok-track-"));
  try {
    const inp = path.join(dir, "in"), out = path.join(dir, "out.mp3");
    await fsp.writeFile(inp, buf);
    const ok = await new Promise((resolve) => {
      // only the expected container, only a local file, audio only, at most 120 s, 40 s of work
      const p = spawn("ffmpeg", ["-hide_banner", "-loglevel", "error", "-nostdin", "-protocol_whitelist", "file",
        "-f", format, "-i", inp, "-map", "0:a:0", "-vn", "-sn", "-dn", "-t", String(TRACK_SECONDS),
        "-c:a", "libmp3lame", "-b:a", "128k", "-f", "mp3", "-y", out], { stdio: ["ignore", "ignore", "pipe"] });
      const timer = setTimeout(() => p.kill("SIGKILL"), 40_000);
      p.stderr.on("data", () => {});
      p.on("error", () => { clearTimeout(timer); resolve(false); });
      p.on("close", (code) => { clearTimeout(timer); resolve(code === 0); });
    });
    if (!ok) return { error: "bad_audio" };
    return { buf: await fsp.readFile(out) };
  } catch { return { error: "bad_audio" }; }
  finally { transcoding--; fsp.rm(dir, { recursive: true, force: true }).catch(() => {}); }
}
const UPLOADS_PER_DAY = 40, STICKERS_ON_HEADER = 20;
const NAME_RE = /^[0-9a-f]{24}\.(mp3|jpg|png)$/;
const CID_RE = /^[a-z0-9_-]{1,32}$/;

// ---- MP3 duration (MPEG audio frames; no external tools on the server) -------------------------------------------
const BR = {   // kbit/s by [version 1 | 2][layer index] — version 2 covers 2.5 too
  "1-3": [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320],
  "2-3": [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160],
};
const SR = { 3: [44100, 48000, 32000], 2: [22050, 24000, 16000], 0: [11025, 12000, 8000] };
export function mp3Duration(buf) {
  let i = 0;
  if (buf.length > 10 && buf.toString("latin1", 0, 3) === "ID3") {
    const size = ((buf[6] & 0x7f) << 21) | ((buf[7] & 0x7f) << 14) | ((buf[8] & 0x7f) << 7) | (buf[9] & 0x7f);
    i = 10 + size + ((buf[5] & 0x10) ? 10 : 0);
  }
  let end = buf.length;
  if (end - 128 > i && buf.toString("latin1", end - 128, end - 125) === "TAG") end -= 128;
  const start = i;
  let seconds = 0, frames = 0, frameBytes = 0;
  while (i + 4 <= end) {
    const b1 = buf[i + 1], b2 = buf[i + 2];
    const ver = (b1 >> 3) & 3, layer = (b1 >> 1) & 3, bri = b2 >> 4, sri = (b2 >> 2) & 3, pad = (b2 >> 1) & 1;
    if (buf[i] !== 0xff || (b1 & 0xe0) !== 0xe0 || ver === 1 || layer !== 1 || bri === 0 || bri === 15 || sri === 3) { i++; continue; }
    const br = BR[ver === 3 ? "1-3" : "2-3"][bri] * 1000, sr = SR[ver][sri];
    const len = Math.floor((ver === 3 ? 144 : 72) * br / sr) + pad;
    if (len < 24 || i + len > end + 1) break;
    seconds += (ver === 3 ? 1152 : 576) / sr;
    frames++;
    frameBytes += len;
    i += len;
  }
  // a real MP3 is frames from end to end; something else only happens to contain a few sync words
  if (frames < 10 || frameBytes < 0.9 * (end - start)) return null;
  return seconds;
}

const isJpeg = (b) => b.length > 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff;
const isPng = (b) => b.length > 8 && b[0] === 0x89 && b.toString("latin1", 1, 4) === "PNG";

export const isProfilePath = (p) =>
  /^\/music\/\d{1,30}(\.json|\/track|\/cover)?$/.test(p) || p === "/cosmetics.json" || p === "/cosmetics" ||
  /^\/cosmetics\/[a-z0-9_-]{1,32}\/img$/.test(p) || /^\/cosmetics\/\d{1,30}(\.json|\/layout)$/.test(p);

const uploads = new Map();   // uid|day -> count
function underLimit(uid) {
  const k = uid + "|" + new Date().toISOString().slice(0, 10);
  const n = (uploads.get(k) || 0) + 1;
  if (uploads.size > 20000) uploads.clear();
  uploads.set(k, n);
  return n <= UPLOADS_PER_DAY;
}

// h: {json, readDoc, serialized, modProof, tokenOK, getUser, sha256}
export async function handleProfile(request, env, p, h) {
  const m = request.method;
  const base = new URL(request.url).origin.replace(/^http:/, "https:");
  const cached = (obj) => new Response(JSON.stringify(obj), { headers: { "content-type": "application/json; charset=utf-8", "cache-control": "public, max-age=30" } });
  const fileName = async (buf, ext) => (await h.sha256hex(buf)).slice(0, 24) + "." + ext;

  // ---- music ----
  const mu = p.match(/^\/music\/(\d{1,30})(\.json|\/track|\/cover)?$/);
  if (mu) {
    const uid = mu[1], what = mu[2];
    if (what === ".json") {
      if (m !== "GET") return h.json({ error: "method" }, 405);
      const d = await h.readDoc(env, `music/${uid}`);
      return cached({ tracks: d.tracks || [], updated: d.updated || null });
    }
    if (!(await h.modProof(request, env, uid, null))) return h.json({ error: "verify_required" }, 401);
    if (!(await h.getUser(env, uid))) return h.json({ error: "no_account" }, 404);
    if (what === "/track" || what === "/cover") {
      if (m !== "POST") return h.json({ error: "method" }, 405);
      let buf = Buffer.from(await request.arrayBuffer());
      if (!underLimit(uid)) return h.json({ error: "limit" }, 429);
      let name, dur = null;
      if (what === "/track") {
        if (buf.length > INPUT_MAX) return h.json({ error: "too_large" }, 413);
        let mp3 = buf;
        dur = mp3Duration(buf);
        const m4a = dur === null && buf.length > 12 && buf.toString("latin1", 4, 8) === "ftyp";
        if (dur === null && !m4a) return h.json({ error: "bad_mp3" }, 400);
        if (m4a || dur > TRACK_SECONDS + 1 || buf.length > TRACK_MAX) {
          const r = await toMp3(buf, m4a ? "mov" : "mp3");
          if (r.error === "busy") return h.json({ error: "busy", wait: 5 }, 503);
          if (r.error) return h.json({ error: m4a ? "bad_audio" : "bad_mp3" }, 400);
          mp3 = r.buf;
          dur = mp3Duration(mp3);
          if (dur === null || mp3.length > TRACK_MAX) return h.json({ error: "bad_audio" }, 400);
        }
        buf = mp3;
        name = await fileName(buf, "mp3");
      } else {
        if (buf.length > COVER_MAX) return h.json({ error: "too_large" }, 413);
        if (!isJpeg(buf) && !isPng(buf)) return h.json({ error: "bad_image" }, 400);
        name = await fileName(buf, isPng(buf) ? "png" : "jpg");
      }
      await env.ACCOUNTS.put(`mfiles/${name}`, buf);
      await env.ACCOUNTS.put(`mup/${name}`, JSON.stringify({ uid, at: Date.now(), ...(dur !== null ? { dur: Math.round(dur * 10) / 10 } : {}) }));
      return h.json({ url: `${base}/m/${name}`, ...(dur !== null ? { dur: Math.round(dur * 10) / 10 } : {}) });
    }
    if (m !== "PUT") return h.json({ error: "method" }, 405);
    let b;
    try { b = await request.json(); } catch { return h.json({ error: "bad_json" }, 400); }
    if (!Array.isArray(b?.tracks) || b.tracks.length > TRACKS_MAX) return h.json({ error: "bad_tracks" }, 400);
    const own = async (url, kinds) => {
      const n = String(url || "").split("/m/")[1] || "";
      if (!NAME_RE.test(n) || !kinds.includes(n.split(".")[1])) return null;
      const rec = await env.ACCOUNTS.get(`mup/${n}`, "json").catch(() => null);
      return rec && rec.uid === uid ? { n, rec } : null;
    };
    const tracks = [];
    for (const t of b.tracks) {
      // 2.1.67 (mod 2.1.78): a SoundCloud link {sc:"<digits>", title, cover?}; the phone takes the sound from SoundCloud
      // itself, nothing is stored here. The cover may only be a SoundCloud CDN picture.
      if (t && t.sc != null) {
        const sc = String(t.sc);
        if (!/^\d{1,20}$/.test(sc)) return h.json({ error: "bad_sc" }, 400);
        const title = h.clean(t.title, 80);
        if (!title) return h.json({ error: "bad_title" }, 400);
        const cover = t.cover == null || t.cover === "" ? null : String(t.cover);
        if (cover && (cover.length > 300 || !/^https:\/\/[a-z0-9-]{1,30}\.sndcdn\.com\/[A-Za-z0-9._\-\/]{1,250}$/.test(cover))) return h.json({ error: "bad_cover" }, 400);
        tracks.push({ id: "sc" + sc, sc, title, cover });
        continue;
      }
      const tr = await own(t?.url, ["mp3"]);
      if (!tr) return h.json({ error: "bad_track" }, 400);
      const cv = t.cover ? await own(t.cover, ["jpg", "png"]) : null;
      if (t.cover && !cv) return h.json({ error: "bad_cover" }, 400);
      const title = h.clean(t.title, 80);
      if (!title) return h.json({ error: "bad_title" }, 400);
      const speed = t.speed == null ? 1 : Number(t.speed);
      if (!(speed >= 0.5 && speed <= 2)) return h.json({ error: "bad_speed" }, 400);
      tracks.push({ id: tr.n.slice(0, 12), title, url: `${base}/m/${tr.n}`, cover: cv ? `${base}/m/${cv.n}` : null,
                    speed: Math.round(speed * 100) / 100, dur: tr.rec.dur || null });
    }
    const doc = { tracks, updated: new Date().toISOString() };
    await env.ACCOUNTS.put(`music/${uid}`, JSON.stringify(doc));
    return h.json(doc);
  }

  // ---- stickers ----
  if (p === "/cosmetics.json" && m === "GET") return cached(Object.values(await h.readDoc(env, "cosmetics/catalog")));
  if (p === "/cosmetics" && m === "POST") {
    if (!h.tokenOK(request, env)) return h.json({ error: "bad token" }, 401);
    let b;
    try { b = await request.json(); } catch { return h.json({ error: "bad_json" }, 400); }
    const id = String(b?.id || "").toLowerCase();
    if (!CID_RE.test(id) || /^\d+$/.test(id)) return h.json({ error: "bad_id" }, 400);
    return h.serialized(async () => {
      const cat = await h.readDoc(env, "cosmetics/catalog");
      if (b.remove) delete cat[id];
      else cat[id] = { id, name: h.clean(b.name, 40) || id, img: cat[id]?.img || null };
      await env.ACCOUNTS.put("cosmetics/catalog", JSON.stringify(cat));
      return h.json({ ok: true, item: cat[id] || null });
    });
  }
  const ci = p.match(/^\/cosmetics\/([a-z0-9_-]{1,32})\/img$/);
  if (ci && !/^\d+$/.test(ci[1])) {
    if (m !== "POST") return h.json({ error: "method" }, 405);
    if (!h.tokenOK(request, env)) return h.json({ error: "bad token" }, 401);
    const buf = Buffer.from(await request.arrayBuffer());
    if (buf.length > COVER_MAX) return h.json({ error: "too_large" }, 413);
    if (!isJpeg(buf) && !isPng(buf)) return h.json({ error: "bad_image" }, 400);
    const name = await fileName(buf, isPng(buf) ? "png" : "jpg");
    await env.ACCOUNTS.put(`cimg/${name}`, buf);
    return h.serialized(async () => {
      const cat = await h.readDoc(env, "cosmetics/catalog");
      if (!cat[ci[1]]) return h.json({ error: "no_item" }, 404);
      cat[ci[1]].img = `${base}/cimg/${name}`;
      await env.ACCOUNTS.put("cosmetics/catalog", JSON.stringify(cat));
      return h.json({ ok: true, item: cat[ci[1]] });
    });
  }
  const cu = p.match(/^\/cosmetics\/(\d{1,30})(\.json|\/layout)$/);
  if (cu) {
    const uid = cu[1];
    if (cu[2] === ".json") {
      if (m !== "GET") return h.json({ error: "method" }, 405);
      const inv = await h.readDoc(env, `inv/${uid}`);
      return cached({ items: inv.items || [], layout: inv.layout || [] });
    }
    if (m !== "PUT") return h.json({ error: "method" }, 405);
    if (!(await h.modProof(request, env, uid, null))) return h.json({ error: "verify_required" }, 401);
    let b;
    try { b = await request.json(); } catch { return h.json({ error: "bad_json" }, 400); }
    if (!Array.isArray(b?.layout) || b.layout.length > STICKERS_ON_HEADER) return h.json({ error: "bad_layout" }, 400);
    return h.serialized(async () => {
      const inv = await h.readDoc(env, `inv/${uid}`);
      const have = new Set(inv.items || []);
      const num = (v, lo, hi) => { const n = Number(v); return Number.isFinite(n) && n >= lo && n <= hi ? Math.round(n * 1000) / 1000 : null; };
      const layout = [];
      for (const s of b.layout) {
        const it = { id: String(s?.id || ""), x: num(s?.x, 0, 1), y: num(s?.y, 0, 1), scale: num(s?.scale ?? 1, 0.2, 4), rot: num(s?.rot ?? 0, -180, 180) };
        if (!have.has(it.id) || Object.values(it).some((v) => v === null)) return h.json({ error: "bad_layout" }, 400);
        layout.push(it);
      }
      inv.layout = layout;
      await env.ACCOUNTS.put(`inv/${uid}`, JSON.stringify(inv));
      return h.json({ layout });
    });
  }
  return null;
}

// Files nobody's playlist names any more (deleted tracks, uploads never saved): gone after an hour.
export async function sweepMusic(env) {
  const used = new Set();
  for (const k of (await env.ACCOUNTS.list({ prefix: "music/" })).keys) {
    const d = await env.ACCOUNTS.get(k.name, "json").catch(() => null);
    for (const t of d?.tracks || []) for (const u of [t.url, t.cover]) if (u) used.add(String(u).split("/m/")[1]);
  }
  const now = Date.now();
  for (const k of (await env.ACCOUNTS.list({ prefix: "mup/" })).keys) {
    const n = k.name.slice(4);
    if (used.has(n)) continue;
    const rec = await env.ACCOUNTS.get(k.name, "json").catch(() => null);
    if (rec && now - (rec.at || 0) < 3600_000) continue;
    await env.ACCOUNTS.delete(`mfiles/${n}`).catch(() => {});
    await env.ACCOUNTS.delete(k.name).catch(() => {});
  }
}
