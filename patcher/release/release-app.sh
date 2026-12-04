#!/usr/bin/env bash
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# SkyStore 1.4.0: put an app build (SkyClient…) into its SkyStore channel, with a delta from the previous build there.
#
#   bash patcher/release/release-app.sh <app-id> <file.ipa> --beta|--public [--notes notes.json] [--publish]
#
# notes.json: {"ru": "- …", "en": "- …", "uk": "- …", "be": "- …"} (the store shows the user's language).
# Without --publish only stages into patcher/release/out/apps/<id>/ and prints what would go out.
# With --publish: uploads the IPA, the delta and the channel feed to the server
#   (/var/lib/skytok/releases/apps/<id>/[beta/]{releases.json,files/}). Beta keeps the newest build only (owner: «должна
#   быть доступна только одна версия беты»); public keeps the last 5. Every published IPA is also kept locally in
#   patcher/release/apps/<id>/, which is where the next delta's «old» side comes from.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SRV="${SKYTOK_SERVER:-root@YOUR_SERVER_IP}"
SSHK=(-i "$HOME/.ssh/skytok_server" -o BatchMode=yes -o ConnectTimeout=20)

ID="${1:-}"; IPA="${2:-}"; shift 2 || true
CHANNEL=""; NOTES=""; PUBLISH=0
while [ $# -gt 0 ]; do
  case "$1" in
    --beta) CHANNEL=beta ;;
    --public) CHANNEL=public ;;
    --notes) NOTES="$2"; shift ;;
    --publish) PUBLISH=1 ;;
    *) echo "unknown option $1"; exit 1 ;;
  esac
  shift
done
[[ "$ID" =~ ^[a-z0-9-]{1,32}$ ]] && [ -f "$IPA" ] && [ -n "$CHANNEL" ] || { sed -n 2,12p "$0"; exit 1; }

KEEP="$ROOT/patcher/release/apps/$ID"; OUT="$ROOT/patcher/release/out/apps/$ID/$CHANNEL"
mkdir -p "$KEEP" "$OUT"
SUB="apps/$ID$([ "$CHANNEL" = beta ] && echo /beta)"
URLBASE="$([ "$CHANNEL" = beta ] && echo /beta)/apps/$ID/files"

read -r VERSION BUILD BUNDLE APPNAME < <(python3 -I - "$IPA" <<'PY'
import plistlib, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
p = next(n for n in z.namelist() if n.count("/") == 2 and n.startswith("Payload/") and n.endswith(".app/Info.plist"))
i = plistlib.loads(z.read(p))
print(i["CFBundleShortVersionString"], int(str(i["CFBundleVersion"]).split(".")[0]), i["CFBundleIdentifier"], p.split("/")[1][:-4])
PY
)
NAME="$APPNAME-$VERSION-$BUILD.ipa"
echo "$ID $VERSION ($BUILD) $BUNDLE -> $CHANNEL as $NAME"

# The channel's current feed (from the server; empty when there is none yet).
FEED="$OUT/releases.json"
ssh "${SSHK[@]}" "$SRV" "cat /var/lib/skytok/releases/$SUB/releases.json 2>/dev/null || echo '[]'" > "$FEED"
PREV="$(python3 -I -c 'import json,sys; f=json.load(open(sys.argv[1])); print(max([r["build"] for r in f] or [0]))' "$FEED")"
[ "$PREV" -lt "$BUILD" ] || { echo "build $BUILD is not newer than $PREV in $CHANNEL"; exit 1; }

cp "$IPA" "$OUT/$NAME"
DELTA=""
OLD="$(ls "$KEEP"/*-"$PREV".ipa 2>/dev/null | head -1 || true)"
if [ "$PREV" -gt 0 ] && [ -n "$OLD" ]; then
  DELTA="$APPNAME-$PREV-to-$BUILD.delta.zip"
  if ! python3 -I "$ROOT/patcher/release/make-delta.py" "$OLD" "$IPA" "$OUT/$DELTA" "$PREV" "$BUILD"; then
    echo "no delta: SkyStore will take the full IPA"; rm -f "$OUT/$DELTA"; DELTA=""
  fi
elif [ "$PREV" -gt 0 ]; then
  echo "no local copy of build $PREV in $KEEP: no delta this time"
fi

python3 -I - "$FEED" "$OUT" "$NAME" "$DELTA" "$PREV" "$VERSION" "$BUILD" "$BUNDLE" "$URLBASE" "$CHANNEL" "${NOTES:-}" <<'PY'
import datetime, hashlib, json, os, sys
feed, out, name, delta, prev, version, build, bundle, urlbase, channel, notes = sys.argv[1:12]
def fileinfo(n):
    p = os.path.join(out, n)
    return {"name": n, "size": os.path.getsize(p), "sha256": hashlib.sha256(open(p, "rb").read()).hexdigest(), "url": f"{urlbase}/{n}"}
entry = {"version": version, "build": int(build), "bundle_id": bundle,
         "published_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
         "notes": json.load(open(notes)) if notes else None, "ipa": fileinfo(name),
         "delta": dict(fileinfo(delta), from_build=int(prev)) if delta else None}
f = [entry] + json.load(open(feed))
f = f[:1 if channel == "beta" else 5]
json.dump(f, open(feed, "w"), ensure_ascii=False, indent=1)
print(json.dumps(entry, ensure_ascii=False, indent=1))
print("feed keeps:", [r["version"] + f" ({r['build']})" for r in f])
PY

if [ "$PUBLISH" != 1 ]; then echo "staged in $OUT (not published; add --publish)"; exit 0; fi

put() {   # put <path under releases/> <local file>
  ssh "${SSHK[@]}" "$SRV" "set -e; f='/var/lib/skytok/releases/$1'; mkdir -p \"\$(dirname \"\$f\")\"; cat > \"\$f.up\"; mv \"\$f.up\" \"\$f\"" < "$2"
}
put "$SUB/files/$NAME" "$OUT/$NAME"
[ -n "$DELTA" ] && put "$SUB/files/$DELTA" "$OUT/$DELTA"
put "$SUB/releases.json" "$FEED"
# Files no build in the feed points to any more go (beta: the old build at once).
ssh "${SSHK[@]}" "$SRV" "python3 -I - /var/lib/skytok/releases/$SUB" <<'PY'
import json, os, sys
d = sys.argv[1]; feed = json.load(open(os.path.join(d, "releases.json")))
keep = {r["ipa"]["name"] for r in feed} | {r["delta"]["name"] for r in feed if r.get("delta")}
for n in os.listdir(os.path.join(d, "files")):
    if n not in keep: os.remove(os.path.join(d, "files", n)); print("removed", n)
PY
ssh "${SSHK[@]}" "$SRV" "chown -R skytok:skytok /var/lib/skytok/releases/apps"
cp "$IPA" "$KEEP/$NAME"
for u in "$URLBASE/$NAME"; do echo "published: https://skytok.site$u"; done
