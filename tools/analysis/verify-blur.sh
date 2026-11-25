#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Confirms the shipped dylib contains the Liquid Blur components and still loads.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/Claudetok.ipa}"
bash $HOME/Claudetok/tools/analysis/verify-download.sh "$IPA"
T="$(mktemp -d)"
unzip -q "$IPA" 'Payload/*/Frameworks/SkyTok.dylib' -d "$T"
D="$(find "$T" -name SkyTok.dylib | head -1)"
echo
echo "== component classes in shipped dylib =="
strings -n 6 "$D" | grep -E '^(CLDSurfaceView|CLDSparkChip|CLDRowView|CLDSettingsViewController|CLDDownloadHUD)$' | sort -u
echo
echo "== blur API referenced =="
strings -n 6 "$D" | grep -oE 'UIVisualEffectView|UIBlurEffect|effectWithStyle:' | sort -u
rm -rf "$T"
