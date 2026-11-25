#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
set -euo pipefail
H="$HOME/work/index/MusicallyCore.objc.h"
echo "== subclasses of AWESettingBaseViewController =="
grep -oE '^@interface [A-Za-z0-9_]+ : AWESettingBaseViewController' "$H" | awk '{print $2}' | sort -u
echo
echo "== VC names containing Setting (likely main) =="
grep -oE '^@interface [A-Za-z0-9_]*[Ss]etting[A-Za-z0-9_]*ViewController' "$H" | awk '{print $2}' | sort -u | grep -iE 'main|modern|mine|me|account|new|home|root|base' || true
echo
echo "== itemModelWithType: signature owners (helpers) =="
grep -rnE '\+?\[AWESettingItem(Model|Factory) ' "$H" | head -8 || true
