#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
set -euo pipefail
H="$HOME/work/index/MusicallyCore.objc.h"
C="$HOME/work/index/objc-classes.txt"

echo "== AWEAwemeModel ad-related members =="
awk '/^@interface AWEAwemeModel[ :(]/{p=1} p{print} p&&/^@end/{exit}' "$H" \
  | grep -iE '@property.*(isAd|isAds|adType|awemeType|isPromote|commerce|forceAd|isLiveAd|rawAdData|adId|aweType)' | head -30 || true

echo
echo "== aweType / isAd methods on AWEAwemeModel =="
awk '/^@interface AWEAwemeModel[ :(]/{p=1} p{print} p&&/^@end/{exit}' "$H" \
  | grep -iE '^-\[AWEAwemeModel .*(isAd|isAds|aweType|adType|promot|commerce)' | head -20 || true

echo
echo "== feed list / response models (filter point) =="
grep -iE '^AWE(Aweme)?(Feed|List)Response(Model)?$|^AWEFeedListModel$|^AWEAwemeListModel$' "$C" | head -10 || true
