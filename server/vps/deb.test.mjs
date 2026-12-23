// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 23.12: the mod's .deb in the release feeds: who may download it, promote, and pruning.
import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { spawn, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import { beta } from "../releases-worker/beta.js";

const DEB = "skytok-mod-2.1.183.deb", ZIP = "skytok-mod-2.1.183.zip";
const rel = () => ({ tag_name: "v2.1.183", name: "SkyTok 2.1.183", body: "- x\n\ntiktok: 48.2.0\npatcher: 1.4.29", assets: [ZIP, DEB].map((name) =>
  ({ name, size: 3, digest: "sha256:00", browser_download_url: `https://skytok.site/beta/files/${name}` })) });

function env() {
  const m = new Map([["beta/files/" + ZIP, "zip"], ["beta/files/" + DEB, "deb"], ["creator/releases.json", JSON.stringify([rel()])],
    ["beta/releases.json", "[]"], ["releases.json", "[]"]]);
  return { m, ACCOUNT_ROLES: "1", RELEASES: {
    get: async (k, t) => !m.has(k) ? null : t === "json" ? JSON.parse(m.get(k)) : t === "arrayBuffer" ? new TextEncoder().encode(m.get(k)).buffer : m.get(k),
    put: async (k, v) => { m.set(k, typeof v === "string" ? v : new TextDecoder().decode(v)); } } };
}
const call = (e, sub, role, body) => {
  const u = "https://skytok.site/beta/" + sub;
  return beta(new Request(u, body ? { method: "POST", body: JSON.stringify(body) } : {}), e, new URL(u), sub, { role, name: "x" });
};

test("beta: the .deb follows the release's access and goes public with it", async () => {
  const e = env();
  assert.equal((await call(e, "files/" + DEB, "tester")).status, 404, "still in the creator's beta");
  assert.equal((await call(e, "files/" + DEB, "admin")).status, 200);
  assert.equal((await call(e, "admin/to-beta", "admin", { tag: "v2.1.183" })).status, 200);
  const r = await call(e, "files/" + DEB, "tester");
  assert.equal(r.status, 200);
  assert.equal(await r.text(), "deb");
  assert.equal((await call(e, "admin/promote", "admin", { tag: "v2.1.183" })).status, 200);
  assert.equal(e.m.get("files/" + DEB), "deb");
  const a = JSON.parse(e.m.get("releases.json"))[0].assets.find((x) => x.name === DEB);
  assert.equal(a.browser_download_url, "https://skytok.site/files/" + DEB);
});

test("server: a public .deb goes to SkyStore only", async () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "deb-"));
  fs.mkdirSync(path.join(tmp, "releases/files"), { recursive: true });
  fs.writeFileSync(path.join(tmp, "releases/files", DEB), "deb");
  const key = path.join(tmp, "key.pem");
  fs.writeFileSync(key, crypto.generateKeyPairSync("ec", { namedCurve: "P-256" }).privateKey.export({ type: "pkcs8", format: "pem" }));
  const child = spawn(process.execPath, [new URL("./server.mjs", import.meta.url).pathname],
    { env: { PATH: process.env.PATH, PORT: "18993", SKYTOK_DATA: tmp, RESPONSE_SIGN_KEY: key }, stdio: "ignore" });
  try {
    const get = (ua) => fetch(`http://127.0.0.1:18993/files/${DEB}`, { headers: { "user-agent": ua, "cf-connecting-ip": "203.0.113.5" } });
    let ok;
    for (let i = 0; i < 50 && !ok; i++) ok = await get("SkytokPatcher/57 CFNetwork/1498.700.2 Darwin/23.6.0").catch(() => new Promise((r) => setTimeout(r, 100)));
    assert.equal(ok.status, 200);
    assert.equal(ok.headers.get("content-type"), "application/vnd.debian.binary-package");
    assert.equal(await ok.text(), "deb");
    assert.equal((await get("Mozilla/5.0")).status, 403);
  } finally { child.kill(); fs.rmSync(tmp, { recursive: true, force: true }); }
});

test("prune: a .deb nothing points to goes, one in a feed stays", () => {
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "deb-prune-"));
  const b = path.join(tmp, "releases/beta");
  fs.mkdirSync(path.join(b, "files"), { recursive: true });
  for (const n of [DEB, "skytok-mod-2.1.1.deb"]) fs.writeFileSync(path.join(b, "files", n), "x");
  fs.writeFileSync(path.join(b, "releases.json"), JSON.stringify([rel()]));
  const src = fs.readFileSync(new URL("./prune.py", import.meta.url), "utf8").replace('D = "/var/lib/skytok"', `D = ${JSON.stringify(tmp)}`);
  const r = spawnSync("python3", ["-I", "-c", src, "--apply", "10"], { encoding: "utf8" });
  assert.equal(r.status, 0, r.stderr);
  assert.deepEqual(fs.readdirSync(path.join(b, "files")), [DEB]);
  fs.rmSync(tmp, { recursive: true, force: true });
});
