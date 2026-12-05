#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
"""SkyStore app channels on the server (2.1.61, owner 05.12: «нет возможности выставлять беты SkyClient и прочее —
публиковать, продвигать, снимать версии клиента, как у SkyTok»). Run by beta.js for the owner's buttons in SkyStore and
usable by hand; data in /var/lib/skytok/releases/apps/<id>/[beta/]{releases.json,files/}.

  app-release.py publish <id> <beta|public> <file.ipa> [notes.json]   a new build (delta from the channel's previous one)
  app-release.py promote <id> <build> [notes.json]                    the beta build goes to the public channel too
  app-release.py remove  <id> <beta|public> <build>                   the build leaves the channel (its files go)

Prints the resulting feed entry (or {"removed": build}) as JSON; exit 1 with {"error": …} on stderr.
Beta keeps the newest build only (owner: «должна быть доступна только одна версия беты»), public the last 5."""
import datetime
import hashlib
import json
import os
import plistlib
import shutil
import subprocess
import sys
import zipfile

ROOT = os.environ.get("SKYTOK_RELEASES", "/var/lib/skytok/releases")
HERE = os.path.dirname(os.path.abspath(__file__))
KEEP = {"beta": 1, "public": 5}


def die(msg):
    print(json.dumps({"error": msg}), file=sys.stderr)
    sys.exit(1)


def chan_dir(app, channel):
    return os.path.join(ROOT, "apps", app, "beta") if channel == "beta" else os.path.join(ROOT, "apps", app)


def url_base(app, channel):
    return f"{'/beta' if channel == 'beta' else ''}/apps/{app}/files"


def read_feed(d):
    try:
        return json.load(open(os.path.join(d, "releases.json")))
    except (OSError, ValueError):
        return []


def write_feed(d, feed):
    tmp = os.path.join(d, "releases.json.up")
    json.dump(feed, open(tmp, "w"), ensure_ascii=False, indent=1)
    os.replace(tmp, os.path.join(d, "releases.json"))


def info(ipa):
    try:
        z = zipfile.ZipFile(ipa)
        p = next(n for n in z.namelist() if n.count("/") == 2 and n.startswith("Payload/") and n.endswith(".app/Info.plist"))
        i = plistlib.loads(z.read(p))
        return i["CFBundleShortVersionString"], int(str(i["CFBundleVersion"]).split(".")[0]), i["CFBundleIdentifier"], p.split("/")[1][:-4]
    except (zipfile.BadZipFile, StopIteration, KeyError, ValueError):
        die("not an app IPA")


def fileinfo(d, name, base):
    p = os.path.join(d, "files", name)
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return {"name": name, "size": os.path.getsize(p), "sha256": h.hexdigest(), "url": f"{base}/{name}"}


def prune(d, feed):
    keep = {r["ipa"]["name"] for r in feed} | {r["delta"]["name"] for r in feed if r.get("delta")}
    for n in os.listdir(os.path.join(d, "files")):
        if n not in keep:
            os.remove(os.path.join(d, "files", n))


def publish(app, channel, ipa, notes):
    version, build, bundle, name = info(ipa)
    d = chan_dir(app, channel)
    os.makedirs(os.path.join(d, "files"), exist_ok=True)
    feed = read_feed(d)
    prev = feed[0] if feed else None
    if prev and prev["build"] >= build:
        die(f"build {build} is not newer than {prev['build']} in {channel}")
    fname = f"{name}-{version}-{build}.ipa"
    shutil.copyfile(ipa, os.path.join(d, "files", fname))
    delta = None
    if prev and os.path.exists(os.path.join(d, "files", prev["ipa"]["name"])):
        dname = f"{name}-{prev['build']}-to-{build}.delta.zip"
        r = subprocess.run([sys.executable, "-I", os.path.join(HERE, "make-delta.py"), os.path.join(d, "files", prev["ipa"]["name"]),
                            ipa, os.path.join(d, "files", dname), str(prev["build"]), str(build)], capture_output=True, text=True)
        if r.returncode == 0 and os.path.exists(os.path.join(d, "files", dname)):
            delta = dict(fileinfo(d, dname, url_base(app, channel)), from_build=prev["build"])
    entry = {"version": version, "build": build, "bundle_id": bundle,
             "published_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
             "notes": notes, "ipa": fileinfo(d, fname, url_base(app, channel)), "delta": delta}
    feed = ([entry] + feed)[:KEEP[channel]]
    write_feed(d, feed)
    prune(d, feed)
    return entry


def main():
    a = sys.argv[1:]
    if len(a) >= 4 and a[0] == "publish" and a[2] in KEEP:
        notes = json.load(open(a[4])) if len(a) > 4 else None
        print(json.dumps(publish(a[1], a[2], a[3], notes), ensure_ascii=False))
    elif len(a) >= 3 and a[0] == "promote":
        beta = chan_dir(a[1], "beta")
        r = next((x for x in read_feed(beta) if str(x["build"]) == a[2]), None)
        if not r:
            die("no such beta build")
        notes = json.load(open(a[3])) if len(a) > 3 else r.get("notes")
        print(json.dumps(publish(a[1], "public", os.path.join(beta, "files", r["ipa"]["name"]), notes), ensure_ascii=False))
    elif len(a) == 4 and a[0] == "remove" and a[2] in KEEP:
        d = chan_dir(a[1], a[2])
        feed = read_feed(d)
        left = [x for x in feed if str(x["build"]) != a[3]]
        if len(left) == len(feed):
            die("no such build")
        write_feed(d, left)
        prune(d, left)
        print(json.dumps({"removed": int(a[3])}))
    else:
        die(__doc__)


if __name__ == "__main__":
    main()
