#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Static checks of the built Patcher IPA (nothing here runs it): layout, arch, linked code, resources.
set -u
HERE="$(cd "$(dirname "$0")/.." && pwd)"
BIN="$HOME/patcher-deps/swift-tc/linux/iphone/bin"
IPA="$(ls -t "$HERE"/packages/*.ipa | head -1)"
T="$(mktemp -d)"
unzip -q "$IPA" -d "$T"
APP="$T/Payload/SkytokPatcher.app"
fail=0
check() { if eval "$2"; then echo "ok:   $1"; else echo "FAIL: $1"; fail=1; fi; }

echo "IPA: $IPA ($(du -h "$IPA" | cut -f1))"
check "app bundle"            '[ -f "$APP/SkytokPatcher" ] && [ -f "$APP/Info.plist" ]'
check "arm64 Mach-O"          '"$BIN/lipo" -info "$APP/SkytokPatcher" | grep -q arm64'
check "bundle id"             'grep -aq "com.skytok.patcher" "$APP/Info.plist"'
check "icons"                 '[ -f "$APP/AppIcon60x60@2x.png" ] && [ -f "$APP/AppIcon60x60@3x.png" ]'
check "logo"                  '[ -f "$APP/Logo@2x.png" ] && [ -f "$APP/Logo@3x.png" ]'
check "opens .ipa/.p12/.mobileprovision" 'grep -aq com.rsa.pkcs-12 "$APP/Info.plist" && grep -aq com.skytok.patcher.mobileprovision "$APP/Info.plist" && grep -aq com.apple.itunes.ipa "$APP/Info.plist"'
SYMS="$("$BIN/nm" -m "$APP/SkytokPatcher" 2>/dev/null)"
check "zsign bridge linked"   'grep -q "_ct_patch_ipa" <<<"$SYMS"'
check "zsign bundle signer"   'grep -q "ZBundle10SignFolder" <<<"$SYMS"'
check "OpenSSL CMS/PKCS12"    'grep -q "_PKCS12_parse" <<<"$SYMS" && grep -q "_CMS_sign" <<<"$SYMS"'
check "minizip"               'grep -q "_zipOpen64" <<<"$SYMS" && grep -q "_unzOpen64" <<<"$SYMS"'
check "Swift app code"        'grep -aq "itms-services" "$APP/SkytokPatcher" && grep -aq "skytok.site" "$APP/SkytokPatcher"'
check "IPA version reader"    'grep -q "_ct_ipa_info" <<<"$SYMS"'
check "translations en/be/uk" 'grep -aq "Build and install" "$APP/SkytokPatcher" && grep -aq "Зібрати і встановити" "$APP/SkytokPatcher" && grep -aq "Сабраць і ўсталяваць" "$APP/SkytokPatcher"'
check "version = control"     'python3 -I -c "import plistlib,sys; sys.exit(plistlib.load(open(sys.argv[1],\"rb\"))[\"CFBundleShortVersionString\"] != sys.argv[2])" "$APP/Info.plist" "$(grep -i "^Version:" "$HERE/control" | cut -d" " -f2 | tr -d "\r")"'
check "localizations listed"  'grep -aq CFBundleLocalizations "$APP/Info.plist"'
MSYS_NO_PATHCONV=1 python3 -I "$HERE/scripts/check-l10n.py" | sed 's/^/      /'; [ "${PIPESTATUS[0]}" = 0 ] || { echo "FAIL: translations incomplete"; fail=1; }
DYLIBS="$("$BIN/otool" -L "$APP/SkytokPatcher")"
check "links SwiftUI"         'grep -q SwiftUI.framework <<<"$DYLIBS"'
check "links Network"         'grep -q Network.framework <<<"$DYLIBS"'
check "no libcrypto dylib"    '! grep -q libcrypto <<<"$DYLIBS"'
echo "$DYLIBS" | sed 1d | awk '{print "      " $1}'
rm -rf "$T"
exit $fail
