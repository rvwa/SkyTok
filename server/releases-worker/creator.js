// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 22.12 (owner, Saved 335698): «бета создателя». A new mod build goes first to the creator's beta, which only the owner
// sees (his approved device or token); the owner moves it into the testers' beta (supporters, developers) from SkyStore
// («В бету саппортов») or from the bot; the public channel stays as it was (promote from the testers' beta).
//   creator/releases.json   the creator's beta feed (same release objects as beta/releases.json)
// The files stay in beta/files/: a tester may download a file there only while the testers' feed points to it, so a
// creator build cannot be fetched by guessing its name. Plain functions over get/put, shared by beta.js and the bot.

export const CREATOR_FEED = "creator/releases.json";
export const BETA_FEED = "beta/releases.json";

const parse = (s) => { try { const v = JSON.parse(s || "[]"); return Array.isArray(v) ? v : []; } catch { return []; } };

/** The creator's releases, marked with channel "creator" (the owner's SkyStore shows them above the testers' beta). */
export async function creatorReleases(get) {
  return parse(await get(CREATOR_FEED)).map((r) => ({ ...r, channel: "creator" }));
}

/** The names of the files the testers' feed points to (beta/files/<name>). */
export function betaFileNames(feed) {
  const out = new Set();
  for (const r of feed) for (const a of r.assets || []) {
    const m = String(a.browser_download_url || "").match(/\/beta\/files\/([A-Za-z0-9._-]+)$/);
    if (m) out.add(m[1]);
  }
  return out;
}

/** Moves the creator's release `tag` to the top of the testers' beta. {status, body}. */
export async function toBeta(get, put, tag) {
  if (!/^v[0-9A-Za-z.-]{1,40}$/.test(String(tag || ""))) return { status: 400, body: { error: "bad_tag" } };
  const creator = parse(await get(CREATOR_FEED));
  const beta = parse(await get(BETA_FEED));
  const rel = creator.find((r) => r.tag_name === tag);
  if (!rel) return beta.some((r) => r.tag_name === tag) ? { status: 200, body: { ok: true, tag, already: true } } : { status: 404, body: { error: "not_found" } };
  const out = { ...rel };
  delete out.channel;
  out.moved_to_beta_at = new Date().toISOString().replace(/\.\d+Z$/, "Z");
  await put(BETA_FEED, JSON.stringify([out, ...beta.filter((r) => r.tag_name !== tag)], null, 1));
  await put(CREATOR_FEED, JSON.stringify(creator.filter((r) => r.tag_name !== tag), null, 1));
  return { status: 200, body: { ok: true, tag } };
}
