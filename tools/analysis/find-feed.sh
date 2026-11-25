#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
set -euo pipefail
C="$HOME/work/index/objc-classes.txt"
H="$HOME/work/index/MusicallyCore.objc.h"
sec(){ echo; echo "== $1 =="; shift; grep -iE "$1" "$C" | head -"${2:-20}" || true; }

sec "side action bar stack"        '^AWEElementStackView$|^AWEPlayInteraction.*(StackView|ElementView)$|StackView$' 15
sec "play interaction controllers" '^AWE(Play|Feed)Interaction[A-Za-z]*(ViewController|Controller)$|^AWEAwemePlayInteractionViewController$'
sec "feed cells"                   '^AWE(Feed|Aweme)[A-Za-z]*(TableViewCell|Cell)$' 20
sec "share action model/cell"      '^AWE[A-Za-z]*Share[A-Za-z]*(Action|Item|Cell)[A-Za-z]*$' 15

echo; echo "== how feed interaction holds the aweme (model/aweme props) =="
awk '/^@interface AWEAwemePlayInteractionViewController[ :(]/{p=1} p{print} p&&/^@end/{exit}' "$H" \
  | grep -iE '@property.*(AWEAwemeModel|aweme|model)' | head -20 || true
