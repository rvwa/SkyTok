#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Builds the Skytok mod package (what Skytok Patcher downloads) from the desktop build output.
# It contains only the mod — never TikTok's own binary or assets:
#   mod.json                      {"version", "tiktok", "dylib"}
#   SkyTok.dylib               the tweak (CydiaSubstrate load path already @rpath, as cyan wrote it)
#   Frameworks/CydiaSubstrate.framework   ElleKit 1.1.3 shim bundled by cyan (BSD-style, LICENSE inside)
#   Bundle/                       files added to the .app root; subfolders = replacements only
#   Info-additions.plist          keys merged into the app's Info.plist
#   icon.png                      default Skytok icon (1024², used if the user keeps "Skytok icon")
# Usage: bash release/make-mod-package.sh [path/to/Claudetok.ipa] [outdir]
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
IPA="${1:-$ROOT/build/out/Claudetok.ipa}"
OUTDIR="${2:-$HERE/out}"
[ -f "$IPA" ] || { echo "no IPA: $IPA"; exit 1; }

VERSION="$(grep -i '^Version:' "$ROOT/src/control" | awk '{print $2}')"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
unzip -q "$IPA" 'Payload/*.app/Info.plist' 'Payload/*.app/Frameworks/SkyTok.dylib' \
  'Payload/*.app/Frameworks/CydiaSubstrate.framework/*' 'Payload/*.app/cld_*' \
  'Payload/*.app/Launch Screen I18N.storyboardc/*' -d "$T/ipa" || { echo "unzip failed"; exit 1; }
APP="$(ls -d "$T"/ipa/Payload/*.app | head -1)"
TIKTOK="$(python3 -c 'import plistlib,sys; print(plistlib.load(open(sys.argv[1],"rb")).get("CFBundleShortVersionString",""))' "$APP/Info.plist")"

P="$T/pkg"; mkdir -p "$P/Frameworks" "$P/Bundle"
cp "$APP/Frameworks/SkyTok.dylib" "$P/" || exit 1
cp -R "$APP/Frameworks/CydiaSubstrate.framework" "$P/Frameworks/" || exit 1
cp "$APP"/cld_*.png "$P/Bundle/" || exit 1
cp "$APP"/cld_*.ttf "$APP"/cld_*-OFL.txt "$P/Bundle/" 2>/dev/null || true   # 2.1.16: the bundled Nunito and its licence
cp "$APP"/cld_*.jpg "$P/Bundle/" 2>/dev/null || true   # 2.1.20: the «Аварийка» pictures
cp "$ROOT/build/info-additions.plist" "$P/Info-additions.plist"
# Alternate app icons (menu → «Иконка приложения»): merged one level deep into TikTok's
# CFBundleIcons by the patcher (1.0.1+), which keeps the primary icon. A separate file, so an
# older patcher (top-level replace) never sees it and cannot wipe CFBundleIcons.
python3 - "$APP/Info.plist" "$P/Info-merge.plist" <<'PY'
import plistlib, sys
d = plistlib.load(open(sys.argv[1], 'rb'))
out = {}
for key in ('CFBundleIcons', 'CFBundleIcons~ipad'):
    alt = d.get(key, {}).get('CFBundleAlternateIcons')
    if alt: out[key] = {'CFBundleAlternateIcons': alt}
plistlib.dump(out, open(sys.argv[2], 'wb'))
print('alternate icons for the patcher:', ', '.join(out.get('CFBundleIcons', {}).get('CFBundleAlternateIcons', {})))
PY
cp "$ROOT/build/appicon.png" "$P/icon.png"
# 2.1.8: «SkyTok для Safari» — PlugIns/SkyTokSafari.appex (placeholder id com.zhiliaoapp.musically.skytoksafari: the
# patcher sets <app id>.skytoksafari and signs it) and the «skytok» URL scheme it needs (mod.json "urlSchemes", appended
# to TikTok's CFBundleURLTypes). An older patcher ignores both.
# 2.1.21: «skytok» is also Sky Patcher's way into the mod (skytok://patcher-login), so it goes in always.
EXTJSON='  "urlSchemes": ["skytok"],'
if [ -d "$ROOT/build/out/SkyTokSafari.appex" ]; then
  mkdir -p "$P/PlugIns" && cp -R "$ROOT/build/out/SkyTokSafari.appex" "$P/PlugIns/" || exit 1
  # 2.1.11: the extension takes TikTok's version (the app it goes into), as iOS / Safari expect.
  python3 - "$APP/Info.plist" "$P/PlugIns/SkyTokSafari.appex/Info.plist" <<'PY' || exit 1
import plistlib, sys
d = plistlib.load(open(sys.argv[1], 'rb'))
e = plistlib.load(open(sys.argv[2], 'rb'))
for k in ('CFBundleShortVersionString', 'CFBundleVersion'):
    if d.get(k): e[k] = d[k]
plistlib.dump(e, open(sys.argv[2], 'wb'))
print('safari extension version:', e.get('CFBundleShortVersionString'), e.get('CFBundleVersion'))
PY
  EXTJSON='  "plugins": ["PlugIns/SkyTokSafari.appex"],
  "urlSchemes": ["skytok"],'
fi
# The launch-screen logo is a same-length name swap inside TikTok's own nib, applied by the patcher on
# the device (same 21 bytes repack.sh changes) — so no TikTok file is ever published.
cat > "$P/mod.json" <<EOF
{
  "name": "Skytok",
  "version": "$VERSION",
  "tiktok": "$TIKTOK",
  "dylib": "SkyTok.dylib",
$EXTJSON
  "patches": [
    {"dir": "Launch Screen I18N.storyboardc", "find": "icon_splash_logo_i18n", "replace": "cld_splash_logo_cloud"}
  ]
}
EOF

mkdir -p "$OUTDIR"
OUT="$OUTDIR/skytok-mod-$VERSION.zip"
rm -f "$OUT"
(cd "$P" && zip -qry "$OUT" .) || exit 1
echo "package: $OUT"
echo "version: $VERSION  tiktok: $TIKTOK"
sha256sum "$OUT" | awk '{print "sha256: " $1}'
(cd "$P" && find . -type f | sort | sed 's/^/  /')
