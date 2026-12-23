#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Вход через Google в SkyID: кладёт GOOGLE_CLIENT_ID / GOOGLE_CLIENT_SECRET в /etc/skytok/env на сервере
# (с бэкапом), перезапускает skytok и проверяет, что кнопка Google включилась. Ключи вводятся здесь и нигде не печатаются.
set -euo pipefail
KEY="$HOME/.ssh/skytok_server"; HOST=root@YOUR_SERVER_IP
read -r -p "Client ID (…apps.googleusercontent.com): " CID
read -r -s -p "Client secret (не отображается): " SEC; echo
[[ "$CID" == *.apps.googleusercontent.com ]] || { echo "Это не похоже на Client ID Google"; exit 1; }
[[ ${#SEC} -ge 20 ]] || { echo "Секрет слишком короткий"; exit 1; }
printf 'GOOGLE_CLIENT_ID=%s\nGOOGLE_CLIENT_SECRET=%s\n' "$CID" "$SEC" | ssh -i "$KEY" -o BatchMode=yes "$HOST" '
  set -e; f=/etc/skytok/env; ts=$(date +%Y%m%d-%H%M%S); cp -a "$f" "/var/backups/skytok-env-$ts.bak"
  grep -vE "^GOOGLE_CLIENT_(ID|SECRET)=" "$f" > "$f.new" || true; cat >> "$f.new"; chmod --reference="$f" "$f.new"; mv "$f.new" "$f"
  systemctl restart skytok; sleep 3; systemctl is-active skytok; echo "бэкап: /var/backups/skytok-env-$ts.bak"'
curl -s -H "x-skyid: 1" https://id.skytok.site/id/api/providers | grep -q '"google":true' && echo "Готово: вход через Google включён" || echo "Google не включился — напиши в сессию"
