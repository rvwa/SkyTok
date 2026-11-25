#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Verifies the Stage C (badges / coloured nicks / owner) symbols are in the IPA's dylib.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/Claudetok.ipa}"
T="$(mktemp -d)"
unzip -q "$IPA" 'Payload/*/Frameworks/SkyTok.dylib' -d "$T"
D="$(find "$T" -name SkyTok.dylib | head -1)"

echo "== dylib bytes =="
stat -c %s "$D"

echo
echo "== Stage C symbols =="
strings -n 4 "$D" | grep -E '^(CLDRegistry|CLDBadgeView|feature\.badges|owner\.uid|badges\.localMap)$' | sort -u

echo
echo "== badge hook targets =="
strings -n 4 "$D" | grep -E 'AWECommentPanelCell|configWithComment:|layoutNameLabel|commentModel|currentUser' | sort -u

rm -rf "$T"
