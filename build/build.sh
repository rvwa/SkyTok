#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Compiles the Claudetok tweak to an arm64 dylib (+ .deb) with Theos.
# Run (Linux / distrobox skytok): bash $HOME/SkyTok/build/build.sh
set -euo pipefail
export THEOS="$HOME/theos"
SRC="$(cd "$(dirname "$0")/../src" && pwd)"
cd "$SRC"

make clean >/dev/null 2>&1 || true
bash "$SRC/../build/build-skyglass.sh"   # 22.12: SwiftUI glass + its hash header, before the mod compiles
make FINALPACKAGE=1 "$@" 2>&1 | tail -25

echo "--- artifacts ---"
find "$SRC/.theos/obj" -name '*.dylib' -exec sh -c 'echo "$1"; file "$1"' _ {} \;
find "$SRC/packages" -name '*.deb' 2>/dev/null -exec ls -la {} \; || true
