#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Unpacks an IPA into an isolated analysis directory inside WSL.
# Static only: nothing from the IPA is ever executed.
# Usage: unpack-ipa.sh <path/to/app.ipa> [out_dir]
set -euo pipefail

IPA="$1"
OUT="${2:-$HOME/work/ipa}"

rm -rf "$OUT"
mkdir -p "$OUT"
unzip -q "$IPA" -d "$OUT/extracted"

APP="$(find "$OUT/extracted/Payload" -maxdepth 1 -name '*.app' -type d | head -1)"
echo "APP=$APP"
du -sh "$APP"
ls "$OUT/extracted"
