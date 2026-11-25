#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/Claudetok.ipa}"
T="$(mktemp -d)"
unzip -q "$IPA" -d "$T"
APP="$(find "$T/Payload" -maxdepth 1 -name '*.app' | head -1)"
EXE="$(python3 -I -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$APP/Info.plist")"

echo "== main stub ($EXE) LC_LOAD_DYLIB =="
ipsw macho info "$APP/$EXE" 2>/dev/null | grep -E 'LC_LOAD|LC_RPATH' || true

echo
echo "== grep Claudetok across main + MusicallyCore =="
for b in "$APP/$EXE" "$APP/Frameworks/MusicallyCore.framework/MusicallyCore"; do
  echo "-- $(basename "$b")"
  ipsw macho info "$b" 2>/dev/null | grep -i 'claudetok' || echo "   (no Claudetok ref)"
done

rm -rf "$T"
