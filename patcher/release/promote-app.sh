#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# The beta build of a SkyStore app goes to the open channel (only on the owner's word).
#   bash patcher/release/promote-app.sh skyclient 16
# The same as the owner's «В открытый канал» button in SkyStore (beta.js → app-release.py promote); a second run for
# the build already on top does nothing. Prints the open feed after it.
set -euo pipefail
APP="${1:?usage: promote-app.sh <app id> <build>}"; BUILD="${2:?usage: promote-app.sh <app id> <build>}"
[[ "$APP" =~ ^[a-z0-9-]{1,32}$ && "$BUILD" =~ ^[0-9]{1,6}$ ]] || { echo "bad app id or build" >&2; exit 2; }
ssh -i "$HOME/.ssh/skytok_server" -o BatchMode=yes root@YOUR_SERVER_IP \
  "TS=\$(date +%Y%m%d-%H%M%S); tar czf /var/backups/skytok-$APP-promote-\$TS.tgz -C /var/lib/skytok/releases/apps $APP && chmod 600 /var/backups/skytok-$APP-promote-\$TS.tgz && cd /tmp && sudo -u skytok python3 -I /opt/skytok/server/vps/app-release.py promote $APP $BUILD >/dev/null"
curl -fsS "https://skytok.site/apps/$APP/releases.json" | python3 -c "import sys,json;print('open:', [(r['version'], r['build']) for r in json.load(sys.stdin)])"
