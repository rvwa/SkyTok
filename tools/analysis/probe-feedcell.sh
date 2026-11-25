#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
set -euo pipefail
H="$HOME/work/index/MusicallyCore.objc.h"
for cls in AWEFeedViewCell AWEAwemeDetailTableViewCell; do
  echo "== $cls : aweme/model members =="
  awk -v c="$cls" '$0 ~ "^@interface "c"[ :(]"{p=1} p{print} p&&/^@end/{exit}' "$H" \
    | grep -iE '@"AWEAwemeModel"|aweme|@property.*model' | head -20 || true
  echo
done
echo "== AWEAwemeModel awemeID member =="
awk '/^@interface AWEAwemeModel[ :(]/{p=1} p{print} p&&/^@end/{exit}' "$H" | grep -iE 'awemeID' | head -5 || true
