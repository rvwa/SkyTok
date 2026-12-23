#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
"""SkyStore app delta (1.4.0): the files that changed inside an app between two IPAs.

    python3 -I make-delta.py <old.ipa> <new.ipa> <out.delta.zip> <from_build> <to_build>

The zip holds
  delta.json  {"format": 1, "app": "<Name>.app", "from_build", "to_build",
               "files": {path: sha256} for EVERY file of the new app, "modes": {path: 493} for executables,
               "dirs": [every folder of the new app, so empty ones come back too]}
  patch/<path>.zst  a changed file as `zstd --patch-from=<old file>` (big binaries: ~10% of the file), stored;
  payload/<path>    a new file, or a changed one whose patch would not be smaller, deflated.
SkyStore rebuilds the app from its kept copy plus the payload and checks every file against "files"; on any mismatch it
takes the full IPA. Prints the delta's size and the share of the full IPA. Exit 2 = no delta possible (different app,
symlinks): publish the full IPA only."""
import hashlib
import json
import math
import os
import stat
import subprocess
import sys
import tempfile
import zipfile


def app_files(ipa):
    z = zipfile.ZipFile(ipa)
    apps = {n.split("/")[1] for n in z.namelist() if n.startswith("Payload/") and n.split("/")[1].endswith(".app")}
    if len(apps) != 1:
        raise SystemExit(f"{ipa}: expected one Payload/*.app, found {sorted(apps)}")
    app = apps.pop()
    root = f"Payload/{app}/"
    entries = [item for item in z.infolist() if item.filename.startswith(root) and not item.is_dir()]
    if sum(item.file_size for item in entries) > 192 * (1 << 20) or any(item.file_size > 96 * (1 << 20) for item in entries):
        raise SystemExit("app too large for a delta; use the full IPA")
    files = {}
    for info in entries:
        rel = info.filename[len(root):]
        if "\\" in rel or any(part in {"", ".", ".."} for part in rel.split("/")) or rel in files:
            raise SystemExit("invalid archive member")
        mode = (info.external_attr >> 16) & 0xFFFF
        if stat.S_ISLNK(mode):
            print(f"symlink in the app ({rel}): no delta", file=sys.stderr)
            sys.exit(2)
        data = z.read(info)
        files[rel] = (hashlib.sha256(data).hexdigest(), mode & 0o777, data)
    dirs = sorted({i.filename[len(root):].rstrip("/") for i in z.infolist() if i.filename.startswith(root) and i.is_dir()}
                  | {os.path.dirname(r) for r in files if os.path.dirname(r)})
    return app, files, [d for d in dirs if d]


def zstd_patch(old, new):
    """zstd --patch-from bytes, or None when zstd is missing or fails."""
    with tempfile.TemporaryDirectory() as t:
        o, n, p = (os.path.join(t, x) for x in ("old", "new", "p.zst"))
        open(o, "wb").write(old)
        open(n, "wb").write(new)
        wlog = min(31, max(27, math.ceil(math.log2(max(len(old), len(new), 2))) + 1))
        try:
            r = subprocess.run(["zstd", "-q", "-10", f"--long={wlog}", f"--patch-from={o}", n, "-o", p, "-f"],
                               capture_output=True, timeout=20)
        except subprocess.TimeoutExpired:
            return None
        return open(p, "rb").read() if r.returncode == 0 and os.path.exists(p) else None


def main():
    if len(sys.argv) != 6:
        raise SystemExit(__doc__)
    import shutil
    if not shutil.which("zstd"):
        print("zstd is not installed: no delta", file=sys.stderr)
        sys.exit(2)
    old, new, out, from_build, to_build = sys.argv[1:6]
    old_app, old_files, _ = app_files(old)
    new_app, new_files, new_dirs = app_files(new)
    if old_app != new_app:
        print(f"app renamed ({old_app} -> {new_app}): no delta", file=sys.stderr)
        sys.exit(2)
    manifest = {"format": 1, "app": new_app, "from_build": int(from_build), "to_build": int(to_build),
                "files": {}, "modes": {}, "dirs": new_dirs}
    changed = patched = 0
    tmp = out + ".part"   # a half-written delta never stays under the real name
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_STORED) as z:
        for rel in sorted(new_files):
            sha, mode, data = new_files[rel]
            manifest["files"][rel] = sha
            if mode & 0o111:
                manifest["modes"][rel] = 0o755
            if rel not in old_files or old_files[rel][0] != sha:
                changed += 1
                patch = zstd_patch(old_files[rel][2], data) if rel in old_files and len(data) > 65536 else None
                if patch is not None and len(patch) < len(data) // 3:
                    z.writestr(zipfile.ZipInfo("patch/" + rel + ".zst", date_time=(2026, 1, 1, 0, 0, 0)), patch)
                    patched += 1
                    continue
                zi = zipfile.ZipInfo("payload/" + rel, date_time=(2026, 1, 1, 0, 0, 0))
                zi.external_attr = ((0o100755 if mode & 0o111 else 0o100644) << 16)
                zi.compress_type = zipfile.ZIP_DEFLATED   # the app's own files: deflate them, the archive stays one zip
                z.writestr(zi, data)
        z.writestr(zipfile.ZipInfo("delta.json", date_time=(2026, 1, 1, 0, 0, 0)), json.dumps(manifest, indent=0))
    os.replace(tmp, out)
    full = os.path.getsize(new)
    size = os.path.getsize(out)
    removed = len(set(old_files) - set(new_files))
    print(f"delta {from_build}->{to_build}: {changed} changed/new ({patched} as zstd patches), {removed} removed, {size} bytes "
          f"({size * 100 // max(full, 1)}% of the full IPA)")


if __name__ == "__main__":
    main()
