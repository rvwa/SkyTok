#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Static verification of the repacked Claudetok.ipa.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/Claudetok.ipa}"
T="$(mktemp -d)"
unzip -q "$IPA" -d "$T"
APP="$(find "$T/Payload" -maxdepth 1 -name '*.app' | head -1)"
echo "app bundle: $(basename "$APP")"
EXE="$(python3 -I -c 'import plistlib,sys;print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleExecutable"])' "$APP/Info.plist")"

echo
echo "== identity =="
python3 -I - "$APP/Info.plist" <<'PY'
import plistlib,sys
p=plistlib.load(open(sys.argv[1],'rb'))
for k in ("CFBundleIdentifier","CFBundleDisplayName","CFBundleName","MinimumOSVersion"):
    print(f"{k}: {p.get(k)}")
PY

echo
echo "== extensions removed? =="
[ -d "$APP/PlugIns" ] && echo "PlugIns STILL PRESENT: $(ls "$APP/PlugIns")" || echo "no PlugIns dir (OK)"

echo
echo "== injected tweak present? =="
find "$APP" -maxdepth 2 -name 'SkyTok.dylib' -printf '%P (%s bytes)\n'

echo
echo "== substrate shim bundled? =="
find "$APP/Frameworks" -maxdepth 1 -iname '*substrate*' -printf '%P\n'

echo
echo "== main binary loads the tweak? =="
ipsw macho info "$APP/$EXE" 2>/dev/null | grep -iE 'LC_LOAD(_WEAK)?_DYLIB.*(Claudetok|Substrate)' || echo "NOT FOUND in main binary"

echo
echo "== tweak's substrate dep rewired to @rpath? =="
ipsw macho info "$(find "$APP" -name 'SkyTok.dylib' | head -1)" 2>/dev/null | grep -iE 'substrate'

rm -rf "$T"
