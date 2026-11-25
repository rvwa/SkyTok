#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Prints the @interface..@end block for each class name given.
# Usage: extract-class.sh ClassName [ClassName ...]
set -euo pipefail
H="${INDEX:-$HOME/work/index}/MusicallyCore.objc.h"
for name in "$@"; do
  echo "==================== $name ===================="
  awk -v c="$name" '
    $0 ~ "^@interface "c"[ :(]" {p=1}
    p{print}
    p && $0 ~ /^@end/ {p=0; exit}
  ' "$H"
  echo
done
