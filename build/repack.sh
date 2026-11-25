#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Injects the compiled Claudetok tweak into the TikTok IPA and rebundles it.
# Keeps the original bundle id com.zhiliaoapp.musically so TikTok's keychain
# access group suffix still matches after re-signing and the session persists
# (login/feed/profile work). Consequence: it REPLACES the stock TikTok — two
# apps cannot share one bundle id. Display name/icon stay "Claudetok" (cosmetic,
# like another mod's own name over the same id).
#
# Run (Linux / distrobox skytok):  bash $HOME/Claudetok/build/repack.sh "$HOME/work/TikTok_v47.9.0.ipa"
#
# cyan bundles an ElleKit/CydiaSubstrate shim so the tweak's hooks work on a
# non-jailbroken (sideloaded) install, and rewrites the CydiaSubstrate load path.
#   -b  new bundle id   -n new name   -e strip all extensions (free-cert friendly)
#   -q  thin to arm64   -c 9 strongest compression (the IPA is ~99% TikTok's own binary)
# Add -s only for the TrollStore/AppSync path (SideStore/AltStore re-sign themselves).
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"

IPA="${1:?usage: repack.sh <input.ipa> [--trollstore]}"
TROLL="${2:-}"
HERE="$(cd "$(dirname "$0")" && pwd)"
DYLIB="$HERE/../src/.theos/obj/arm64/SkyTok.dylib"
OUT="$HERE/out"; mkdir -p "$OUT"

[ -f "$DYLIB" ] || { echo "build the tweak first: bash build/build.sh"; exit 1; }

ARGS=( -i "$IPA" -o "$OUT/Claudetok.ipa" -f "$DYLIB"
       -b com.zhiliaoapp.musically -n skytok -m 15.0 -e -q -c 9
       -l "$HERE/info-additions.plist" --overwrite )
[ -f "$HERE/appicon.png" ] && ARGS+=( -k "$HERE/appicon.png" )   # custom Claudetok icon
[ "$TROLL" = "--trollstore" ] && ARGS+=( -s )

echo "cyan ${ARGS[*]}"
cyan "${ARGS[@]}"

# Brand assets: loose logo PNGs + launch nib patched to name cld_splash_logo_cloud,
# alternate icons.
# Added after cyan; ESign/SideStore re-sign the whole bundle anyway.
if [ -d "$HERE/launch" ]; then
  APPDIR=$(unzip -Z1 "$OUT/Claudetok.ipa" | awk -F/ '$2 ~ /\.app$/ && !d {d=$1"/"$2} END{print d}')
  STAGE=$(mktemp -d)
  mkdir -p "$STAGE/$APPDIR/Launch Screen I18N.storyboardc"
  cp "$HERE/launch/"*.png "$STAGE/$APPDIR/"
  cp "$HERE/launch/"cld_*.ttf "$HERE/launch/"cld_*-OFL.txt "$STAGE/$APPDIR/" 2>/dev/null || true   # 2.1.16: Nunito (SIL OFL 1.1), the default font
  cp "$HERE/launch/"cld_*.jpg "$STAGE/$APPDIR/" 2>/dev/null || true   # 2.1.20: the owner's «Аварийка» pictures
  cp "$HERE/launch/"*.nib "$STAGE/$APPDIR/Launch Screen I18N.storyboardc/"
  # Alternate app icons (menu → «Иконка приложения»): loose PNGs + CFBundleAlternateIcons,
  # merged into the existing CFBundleIcons so the primary icon stays as cyan set it.
  if [ -d "$HERE/icons" ]; then
    cp "$HERE/icons/"*.png "$STAGE/$APPDIR/"
    unzip -p "$OUT/Claudetok.ipa" "$APPDIR/Info.plist" > "$STAGE/Info.orig.plist"
    python3 - "$STAGE/Info.orig.plist" "$STAGE/$APPDIR/Info.plist" "$HERE/icons" <<'EOF'
import plistlib, sys, os, re
src, dst, icons = sys.argv[1:4]
d = plistlib.load(open(src, 'rb'))
names = sorted({re.sub(r'@[23]x\.png$', '', f) for f in os.listdir(icons) if f.endswith('.png')})
alt = {n.replace('cld_icon_', ''): {'CFBundleIconFiles': [n], 'UIPrerenderedIcon': False} for n in names}
for key in ('CFBundleIcons', 'CFBundleIcons~ipad'):
    d.setdefault(key, {})['CFBundleAlternateIcons'] = alt
plistlib.dump(d, open(dst, 'wb'), fmt=plistlib.FMT_BINARY)
print('alternate icons:', ', '.join(alt))
EOF
    rm -f "$STAGE/Info.orig.plist"
  fi
  (cd "$STAGE" && zip -q -r "$OUT/Claudetok.ipa" Payload)
  rm -rf "$STAGE"
  echo "brand assets -> $APPDIR"
fi
# 2.1.8: «SkyTok для Safari» (build/build-safari-ext.sh → build/out/SkyTokSafari.appex) goes into PlugIns with the id
# <app id>.skytoksafari, and the app gets the «skytok» URL scheme the extension opens (appended to TikTok's own
# CFBundleURLTypes, which stay as they are).
EXT="$OUT/SkyTokSafari.appex"
if [ -d "$EXT" ]; then
  APPDIR=$(unzip -Z1 "$OUT/Claudetok.ipa" | awk -F/ '$2 ~ /\.app$/ && !d {d=$1"/"$2} END{print d}')
  STAGE=$(mktemp -d)
  mkdir -p "$STAGE/$APPDIR/PlugIns"
  cp -R "$EXT" "$STAGE/$APPDIR/PlugIns/"
  unzip -p "$OUT/Claudetok.ipa" "$APPDIR/Info.plist" > "$STAGE/Info.orig.plist"
  python3 - "$STAGE/Info.orig.plist" "$STAGE/$APPDIR/Info.plist" "$STAGE/$APPDIR/PlugIns/SkyTokSafari.appex/Info.plist" <<'PY'
import plistlib, sys
src, dst, ext = sys.argv[1:4]
d = plistlib.load(open(src, 'rb'))
types = d.setdefault('CFBundleURLTypes', [])
if not any('skytok' in (t.get('CFBundleURLSchemes') or []) for t in types):
    types.append({'CFBundleURLName': 'skytok', 'CFBundleURLSchemes': ['skytok']})
plistlib.dump(d, open(dst, 'wb'), fmt=plistlib.FMT_BINARY)
e = plistlib.load(open(ext, 'rb'))
e['CFBundleIdentifier'] = d['CFBundleIdentifier'] + '.skytoksafari'
# 2.1.11: an extension carries its app's version (iOS / Safari expect the two to match).
for k in ('CFBundleShortVersionString', 'CFBundleVersion'):
    if d.get(k): e[k] = d[k]
plistlib.dump(e, open(ext, 'wb'))
print('safari extension:', e['CFBundleIdentifier'], '| skytok:// scheme added')
PY
  rm -f "$STAGE/Info.orig.plist"
  (cd "$STAGE" && zip -q -r "$OUT/Claudetok.ipa" Payload)
  rm -rf "$STAGE"
fi
# TikTok ships 62 language packs (Languages/*.zip); only English (the base, en.awelocdata)
# and the ones in KEEP_LANGS are kept. Override: KEEP_LANGS="ru-RU uk-UA" bash repack.sh …
KEEP_LANGS="${KEEP_LANGS:-ru-RU}"
APPDIR=$(unzip -Z1 "$OUT/Claudetok.ipa" | awk -F/ '$2 ~ /\.app$/ && !d {d=$1"/"$2} END{print d}')
DROP=$(unzip -Z1 "$OUT/Claudetok.ipa" | grep "^$APPDIR/Languages/[^/]*\.zip$" \
       | grep -v -E "/Languages/($(echo "$KEEP_LANGS en" | tr ' ' '|'))(\.zip|-)" || true)
if [ -n "$DROP" ]; then
  echo "$DROP" | xargs zip -q -d "$OUT/Claudetok.ipa"   # one rewrite of the archive, not 60 (names have no spaces)
  echo "language packs dropped: $(echo "$DROP" | wc -l) (kept: en $KEEP_LANGS)"
fi
# The file to hand out. Sideload: SkyTok_<version>.ipa (a hard link to Claudetok.ipa, the name
# the verify/release scripts use). TrollStore: SkyTok-TrollStore_<version>.ipa — fakesigned, so
# TrollStore keeps TikTok's ORIGINAL entitlements (associated-domains → tiktok.com links open in
# SkyTok, aps-environment → push, original keychain groups → native login) which a re-sign strips.
VER=$(grep -i '^Version:' "$HERE/../src/control" | awk '{print $2}')
# TrollStore 2.0.9 workaround for BOTH builds (owner 0.91: the regular IPA goes into TrollStore too):
# TrollStore 2.0.9 regression (owner: «ошибка 175, раньше норм, недавно, связано с entitlements»):
# its installer aborts the whole app if ANY Mach-O has NO entitlements blob (fixed in 2.0.10). The
# injected tweak and the CydiaSubstrate shim ship without entitlements, so the install fails with 175.
# Give every entitlement-less Mach-O a minimal (get-task-allow) blob so none is empty; binaries that
# already carry entitlements (the TikTok app binary, its frameworks) are left untouched. Updating
# TrollStore to ≥2.0.10 is the real cure; this makes the build install on 2.0.9 too.
echo "trollstore: giving entitlement-less binaries a minimal blob (TrollStore 2.0.9 workaround)"
ES=$(mktemp -d); MINENT="$ES/min.plist"
cat > "$MINENT" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>get-task-allow</key><true/></dict></plist>
PL
( cd "$ES" && unzip -q "$OUT/Claudetok.ipa" )
APP2="$(find "$ES/Payload" -maxdepth 1 -name '*.app' | head -1)"
CHANGED=0
while IFS= read -r b; do
  magic="$(od -An -tx1 -N4 "$b" 2>/dev/null | tr -d ' \n')"
  [ "$magic" = "cffaedfe" ] || continue                          # Mach-O 64-bit little-endian (arm64) only
  ldid -e "$b" 2>/dev/null | grep -q '<key>' && continue         # already has entitlements
  ldid -S"$MINENT" "$b" 2>/dev/null && CHANGED=$((CHANGED+1))
done < <(find "$APP2" -type f)
echo "trollstore: signed $CHANGED entitlement-less binaries"
( cd "$ES" && rm -f "$OUT/Claudetok.ipa" && zip -q -r -X -9 "$OUT/Claudetok.ipa" Payload )
rm -rf "$ES"
if [ "$TROLL" = "--trollstore" ]; then
  rm -f "$OUT"/SkyTok-TrollStore_*.ipa
  mv "$OUT/Claudetok.ipa" "$OUT/SkyTok-TrollStore_$VER.ipa"
  echo "--- result (TrollStore) ---"
  ls -la "$OUT/SkyTok-TrollStore_$VER.ipa"
else
  rm -f "$OUT"/SkyTok_*.ipa
  ln -f "$OUT/Claudetok.ipa" "$OUT/SkyTok_$VER.ipa" 2>/dev/null || cp "$OUT/Claudetok.ipa" "$OUT/SkyTok_$VER.ipa"
  echo "--- result ---"
  ls -la "$OUT/SkyTok_$VER.ipa"
fi
