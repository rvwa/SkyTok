#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/Claudetok.ipa}"
T="$(mktemp -d)"
unzip -q "$IPA" 'Payload/*/Frameworks/SkyTok.dylib' -d "$T"
D="$(find "$T" -name SkyTok.dylib | head -1)"

echo "== dylib size & load =="
ls -la "$D" | awk '{print $5" bytes"}'

echo
echo "== Stage B symbols present =="
strings -n 5 "$D" | grep -E '^(CLDBurnInGuard|feature\.hideAds|feature\.oledShift|oled\.intensity|feature\.globalFont|font\.scalePct|font\.family|feature\.avatarShape|avatar\.shape|motionBlur\.intensity)$' | sort -u

echo
echo "== ad-hide hook target + method =="
strings -n 5 "$D" | grep -E 'AWEAwemeResponseModel|setAwemeList:|isAds' | sort -u

echo
echo "== global-font hook targets =="
strings -n 5 "$D" | grep -E 'systemFontOfSize:|boldSystemFontOfSize:' | sort -u

echo
echo "== avatar-shape hook targets =="
strings -n 5 "$D" | grep -E 'TTKAvatarAvatarView|TTKCommentAvatarView|AWEPlayInteractionUserAvatarView' | sort -u

echo
echo "== motion-blur hook target =="
strings -n 5 "$D" | grep -E 'setContentOffset:|gaussianBlur' | sort -u

rm -rf "$T"
