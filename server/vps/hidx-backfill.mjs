// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// One-off (audit 07.12): fill hidx/<hash> (accounts.mjs handleFree) from the accounts that exist, so their handles are
// protected from look-alikes at once. The first account found for a skeleton keeps it; clashes are only printed.
// Run on the server as the skytok user: node vps/hidx-backfill.mjs /var/lib/skytok/accounts
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";

const dir = process.argv[2];
const CONFUSABLE = { "а": "a", "в": "b", "е": "e", "ё": "e", "к": "k", "м": "m", "н": "h", "о": "o", "р": "p", "с": "c", "т": "t",
  "у": "y", "х": "x", "і": "i", "ї": "i", "ј": "j", "ѕ": "s", "ԁ": "d", "ӏ": "l", "ɡ": "g", "ο": "o", "α": "a", "ν": "v", "ρ": "p",
  "τ": "t", "υ": "u", "χ": "x", "κ": "k", "ι": "i", "з": "3", "ч": "4", "б": "6" };
const skel = (h) => [...h.normalize("NFKC").toLowerCase().replace(/\p{M}/gu, "")].map((c) => CONFUSABLE[c] || c).join("");
const sha = (t) => crypto.createHash("sha256").update(t).digest("hex");

fs.mkdirSync(path.join(dir, "hidx"), { recursive: true });
let put = 0, clash = 0;
for (const f of fs.readdirSync(path.join(dir, "users"))) {
  let u;
  try { u = JSON.parse(fs.readFileSync(path.join(dir, "users", f), "utf8")); } catch { continue; }
  if (!u || !u.uid || !u.handle) continue;
  const file = path.join(dir, "hidx", sha("h:" + skel(String(u.handle))).slice(0, 32));
  const holder = fs.existsSync(file) ? fs.readFileSync(file, "utf8") : null;
  if (holder && holder !== String(u.uid)) { clash++; console.log("clash:", u.uid, "vs", holder); continue; }
  if (!holder) { fs.writeFileSync(file, String(u.uid)); put++; }
}
console.log(`hidx: ${put} added, ${clash} clashes`);
