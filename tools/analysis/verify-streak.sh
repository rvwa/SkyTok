#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Verifies the "Огонёк" slice-1 symbols (detection + consent/journal, dry-run send)
# are in the IPA's injected dylib.
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
IPA="${1:-$HOME/Claudetok/build/out/Claudetok.ipa}"
T="$(mktemp -d)"
unzip -q "$IPA" 'Payload/*/Frameworks/SkyTok.dylib' -d "$T"
D="$(find "$T" -name SkyTok.dylib | head -1)"

echo "== dylib bytes =="
stat -c %s "$D"

echo
echo "== streak keys / class =="
strings -n 4 "$D" | grep -E '^(CLDStreak|feature\.streak|streak\.(liveSend|consent|contacts|lastSent|journal))$' | sort -u

echo
echo "== detection hook targets =="
strings -n 4 "$D" | grep -E 'AWEIMStreaksNoticeView|initWithCurrentUser:peerUser:streakViewInfo:|AWEIMInAppPushStreakRemindObserver|inAppPushViewWillShow:view:' | sort -u

echo
echo "== send path (Streak 2, 0.90): message controller + text message =="
strings -n 4 "$D" | grep -E '^(AWEIMSendMessageController|sendMessage:conversation:|AWEIMTextMessage|AWEIMTextMessageContent|AWEIMInboxDataManager)$' | sort -u
ALL="$(strings -n 4 "$D")"   # once: `grep -q` on a live pipe trips pipefail (SIGPIPE)
for need in AWEIMSendMessageController sendMessage:conversation: AWEIMTextMessageContent; do
  grep -qx -- "$need" <<<"$ALL" || { echo "FAIL: $need missing"; exit 1; }
done
echo "ok: Streak 2 send path present"

rm -rf "$T"
