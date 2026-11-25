#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Verifies the auth-fix (keychain / app-group repair) made it into the IPA's dylib.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/Claudetok.ipa}"
T="$(mktemp -d)"
unzip -q "$IPA" 'Payload/*/Frameworks/SkyTok.dylib' -d "$T"
D="$(find "$T" -name SkyTok.dylib | head -1)"

echo "== dylib bytes =="
stat -c %s "$D"

echo
echo "== auth-fix markers (app-group fallback only) =="
strings -n 4 "$D" | grep -E '^(feature\.authFix|CLDGroupFallback)$' | sort -u
strings -n 4 "$D" | grep -E 'containerURLForSecurityApplicationGroupIdentifier:' | sort -u

echo
echo "== no inline C hook API (SecItem imports are expected for rebinding) =="
strings -n 4 "$D" > "$T/strings.txt"
if grep -Eq '^_?MSHookFunction$' "$T/strings.txt"; then
  echo "FAIL: inline C hook API referenced"
  exit 1
fi
for marker in 'bundle compatibility: installed=' 'CFBundleGetIdentifier' 'CFBundleGetInfoDictionary' 'CFBundleGetValueForInfoDictionaryKey'; do
  grep -F "$marker" "$T/strings.txt" >/dev/null || { echo "FAIL: missing $marker"; exit 1; }
done
echo "ok: Bundle ID compatibility present; no MSHookFunction import"
rm -rf "$T"
