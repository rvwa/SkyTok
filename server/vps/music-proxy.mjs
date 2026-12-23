// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Credential boundary for V.Music. Only trusted server code adds the provider key.
// Reuse the legacy bootstrap shape so installed SkyTok clients keep search and playback.
import { createHmac, randomBytes } from "node:crypto";

const MAX_JSON = 1024 * 1024;
const MAX_MANIFEST = 512 * 1024;
const MAX_MEDIA = 120 * 1024 * 1024;
const PLAY_TTL = 15 * 60_000;
const DEVICE = /^[A-Za-z0-9_-]{8,64}$/;
const TRACK = /^[A-Za-z0-9_-]{1,120}$/;
const MEDIA = /^\/vmusic\/media\/([a-f0-9]{32})$/;
const PUBLIC_KEY_MARKER = "server-proxy-v2";
const reply = (value, status = 200, extra = {}) => new Response(JSON.stringify(value), {
  status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store", ...extra },
});

async function boundedText(body, limit) {
  if (!body) return "";
  const chunks = [];
  let read = 0;
  for await (const chunk of body) {
    read += chunk.byteLength;
    if (read > limit) throw new Error("response too large");
    chunks.push(Buffer.from(chunk));
  }
  return Buffer.concat(chunks).toString("utf8");
}

function safeHTTPS(value, parent) {
  try {
    const url = new URL(value, parent);
    return url.protocol === "https:" && !url.username && !url.password ? url : null;
  } catch { return null; }
}

function gatedStream(body, limit) {
  if (!body) return null;
  const reader = body.getReader();
  let size = 0;
  return new ReadableStream({
    async pull(controller) {
      try {
        const { done, value } = await reader.read();
        if (done) { controller.close(); return; }
        size += value.byteLength;
        if (size > limit) { controller.error(new Error("response too large")); await reader.cancel(); return; }
        controller.enqueue(value);
      } catch (error) { controller.error(error); }
    },
    cancel: (reason) => reader.cancel(reason),
  });
}

export function createMusicProxy({ origin, config, send = fetch, now = Date.now }) {
  const handles = new Map();
  function ticket(source, device, playlist = false) {
    const time = now();
    while (handles.size >= 3000) handles.delete(handles.keys().next().value);
    const id = randomBytes(16).toString("hex");
    handles.set(id, { source, device, playlist, until: time + PLAY_TTL });
    return new URL("/vmusic/media/" + id, origin).href;
  }

  return async function proxy(request) {
    const url = new URL(request.url);
    const who = request.headers.get("x-skytok-device") || "";
    const settings = config();
    if (!settings) return reply({ error: "unavailable" }, 503);
    if (url.pathname === "/vmusic.json" && ["GET","HEAD"].includes(request.method)) {
      // Old clients expect a non-empty "key" to enable the catalogue. It is not a credential and is never trusted.
      return reply({ base: new URL("/vmusic", origin).href, key: PUBLIC_KEY_MARKER, v: 2 });
    }
    if (request.method !== "GET") return reply({ error: "method_not_allowed" }, 405);
    const upstream = safeHTTPS(settings.base);
    if (!upstream || typeof settings.key !== "string" || settings.key.length < 8) return reply({ error: "unavailable" }, 503);
    const hasKey = (text) => {
      let value = String(text || "");
      for (let i = 0; i < 3; i++) {
        if (value.includes(settings.key)) return true;
        try {
          const decoded = decodeURIComponent(value);
          if (decoded === value) return false;
          value = decoded;
        } catch { return false; }
      }
      return value.includes(settings.key);
    };
    const t = now();
    const media = url.pathname.match(MEDIA);
    const rec = media ? handles.get(media[1]) : null;
    // The existing HLS player does not send its device header for playlist segments. A short-lived
    // opaque handle is sufficient there; it cannot select a destination or extract the provider key.
    if (media && (!rec || rec.until <= t || (who && who !== rec.device))) return reply({ error: "not_found" }, 404);
    const device = rec?.device || who;
    if (!DEVICE.test(device)) return reply({ error: "bad_device" }, 400);
    if (handles.size > 400) for (const [k, h] of handles) if (h.until <= t) handles.delete(k);

    const upstreamURL = (child) => new URL(upstream.href.replace(/\/+$/, "") + child);
    let next;
    let mode;
    if (rec) {
      next = rec.source;
      mode = "media";
    } else if (url.pathname === "/vmusic/search" || url.pathname === "/vmusic/feed") {
      const search = url.pathname.endsWith("/search");
      const q = url.searchParams.get("q") || "";
      const kind = url.searchParams.get("kind") || "music";
      const lang = url.searchParams.get("lang") || "en";
      if ((search && (!q.trim() || q.length > 200 || !["music", "podcast"].includes(kind))) || !["ru", "en", "uk", "be"].includes(lang))
        return reply({ error: "bad_query" }, 400);
      next = upstreamURL(search ? "/search" : "/feed");
      next.searchParams.set("lang", lang);
      next.searchParams.set("limit", "40");
      if (search) { next.searchParams.set("q", q); next.searchParams.set("kind", kind); }
      mode = "list";
    } else if (url.pathname.startsWith("/vmusic/resolve/")) {
      const id = url.pathname.slice("/vmusic/resolve/".length);
      if (!TRACK.test(id)) return reply({ error: "bad_track" }, 400);
      next = upstreamURL("/resolve/" + id);
      next.searchParams.set("live", "0");
      mode = "resolve";
    } else {
      return reply({ error: "not_found" }, 404);
    }
    if (next.origin !== upstream.origin) return reply({ error: "not_found" }, 404);
    // Never use an inbound key or pass headers/cookies to the provider.
    const providerDevice = createHmac("sha256", settings.key).update("vmusic-device:" + device).digest("hex").slice(0, 32);
    const headers = { "x-skytok-key": settings.key, "x-skytok-device": providerDevice, "accept-encoding": "identity" };
    const range = request.headers.get("range");
    if (mode === "media" && range && /^bytes=(?:\d{1,15}-\d{0,15}|-\d{1,15})$/.test(range)) headers.range = range;
    try {
      const response = await send(next, { headers, redirect: "error", signal: AbortSignal.timeout(mode === "media" ? 140_000 : 25_000) });
      if (!response.ok) {
        void response.body?.cancel().catch(() => {});
        const wait = response.headers.get("retry-after") || "";
        return reply({ error: "provider_unavailable" }, [404, 429, 502, 503].includes(response.status) ? response.status : 502,
          /^\d{1,5}$/.test(wait) ? { "retry-after": wait } : {});
      }
      function clientURL(value, parent, playlist = false) {
        const candidate = safeHTTPS(value, parent);
        if (!candidate || hasKey(candidate.href)) return null;
        return candidate.origin === upstream.origin ? ticket(candidate, device, playlist) : candidate.href;
      }
      if (mode === "list") {
        const payload = JSON.parse(await boundedText(response.body, MAX_JSON));
        const items = (Array.isArray(payload?.items) ? payload.items : []).slice(0, 40).flatMap((track) => {
          if (!track || !TRACK.test(String(track.id || "")) || hasKey(track.id) || typeof track.title !== "string" || hasKey(track.title) || track.live) return [];
          const artist = typeof track.artist === "string" && !hasKey(track.artist) ? track.artist.slice(0, 500) : "";
          const image = typeof track.image === "string" ? safeHTTPS(track.image, next) : null;
          return [{ id: track.id, title: track.title.slice(0,500), artist,
            length: Number.isFinite(track.length) ? track.length : 0,
            image: image && image.origin !== upstream.origin && !hasKey(image.href) ? image.href : "" }];
        });
        return reply({ items });
      }
      if (mode === "resolve") {
        const payload = JSON.parse(await boundedText(response.body, MAX_JSON));
        const play = typeof payload?.url === "string" ? clientURL(payload.url, next, payload.hls === true) : null;
        return play ? reply({ url: play, hls: !!payload.hls }) : reply({ error: "provider_unavailable" }, 502);
      }
      const mime = (response.headers.get("content-type") || "").split(";")[0].toLowerCase();
      if (rec?.playlist || mime === "application/vnd.apple.mpegurl" || mime === "application/x-mpegurl" || next.pathname.endsWith(".m3u8")) {
        const playlist = await boundedText(response.body, MAX_MANIFEST);
        const lines = playlist.split(/\r?\n/);
        if (lines[0]?.trim() !== "#EXTM3U" || lines.length > 1100 || hasKey(playlist)) return reply({ error: "bad_playlist" }, 502);
        const map = (value) => {
          const dest = clientURL(value, next);
          if (!dest) throw new Error("bad playlist link");
          return dest;
        };
        return new Response(lines.map((line) => {
          const part = line.trim();
          return !part || part.startsWith("#")
            ? line.replace(/URI="([^"]+)"/g, (_, value) => 'URI="' + map(value) + '"')
            : map(part);
        }).join("\n"), { headers: { "content-type": "application/vnd.apple.mpegurl", "cache-control": "no-store" } });
      }
      const length = Number(response.headers.get("content-length"));
      const permittedMime = /^(audio\/[-+.a-z0-9]+|video\/[-+.a-z0-9]+|application\/octet-stream)$/.test(mime);
      if (!permittedMime || length > MAX_MEDIA) {
        void response.body?.cancel().catch(() => {});
        return reply({ error: "bad_media" }, 502);
      }
      const extra = { "content-type": mime, "cache-control": "no-store", "x-content-type-options": "nosniff" };
      const part = response.headers.get("content-range");
      if (part && /^bytes \d+-\d+\/(?:\d+|\*)$/.test(part)) extra["content-range"] = part;
      if (response.headers.get("accept-ranges") === "bytes") extra["accept-ranges"] = "bytes";
      return new Response(gatedStream(response.body, MAX_MEDIA), { status: response.status, headers: extra });
    } catch {
      return reply({ error: "provider_unavailable" }, 502);
    }
  };
}

