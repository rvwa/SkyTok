#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
set -euo pipefail
H="$HOME/work/index/MusicallyCore.objc.h"
C="$HOME/work/index/objc-classes.txt"

echo "== classes with an awemes/items array setter =="
grep -nE '^-\[[A-Za-z0-9_]+ (setAwemes:|insertAwemes:|setItems:|appendAwemes:|setAwemeList:)' "$H" | head -25 || true

echo
echo "== list/response model class names =="
grep -iE 'AwemeList|FeedList|ListResponse|FeedResponse|AwemeViewModel$' "$C" | head -25 || true

echo
echo "== AWEAwemeModel: awemeType getter + nearby ad ivar =="
awk '/^@interface AWEAwemeModel[ :(]/{p=1} p{print} p&&/^@end/{exit}' "$H" \
  | grep -iE '_isAds|_awemeType|_adType|isAds\]|awemeType\]|adType\]' | head -10 || true
