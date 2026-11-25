#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#
# 2.1.12 (owner: «сделай, что если я бету в открытый выкладываю, то она выкладывается и на гит»).
# Runs on the server (skytok-gitpublish.path: whenever the public feed changes; skytok-gitpublish.timer: every 15 min
# as a fallback). For every release in the public feed whose sources were put here at beta time
# (/var/lib/skytok/git-pending/<mod version>.tar.gz, by tools/git-sync.sh --stash) and that is not on the git yet,
# the export is committed to the server's own Forgejo (skytok/SkyTok) under the public release's tag and pushed.
# Only what is public goes out: a beta stays a file in a root-only folder until the owner promotes it.
import fcntl, json, os, shutil, subprocess, sys, tarfile, tempfile, time

FEED = "/var/lib/skytok/releases/releases.json"
PENDING = "/var/lib/skytok/git-pending"
DONE = os.path.join(PENDING, "done")
WORK = "/var/lib/skytok/git-work"
ENVF = "/etc/skytok/forgejo-admin.env"
REPO = "127.0.0.1:3000/skytok/SkyTok.git"
KEEP = {".git", "PRIVACY.md", ".gitignore"}
AUTHOR = ["-c", "user.name=nebeesny (небесный)", "-c", "user.email=noreply@skytok.site"]


def log(msg):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), msg, flush=True)


def git(*args, cwd=None, check=True):
    r = subprocess.run(["git", *args], cwd=cwd or WORK, capture_output=True, text=True)
    if check and r.returncode != 0:
        raise RuntimeError(f"git {' '.join(a if 'skytok:' not in a else '<url>' for a in args)}: {r.stderr.strip()[:300]}")
    return r.stdout.strip()


def token():
    for line in open(ENVF, encoding="utf-8"):
        if line.startswith("FORGEJO_TOKEN="):
            return line.split("=", 1)[1].strip()
    raise RuntimeError("no FORGEJO_TOKEN")


def ensure_work(url):
    if not os.path.isdir(os.path.join(WORK, ".git")):
        shutil.rmtree(WORK, ignore_errors=True)
        subprocess.run(["git", "clone", "-q", url, WORK], check=True, capture_output=True)
        git("remote", "set-url", "origin", f"http://{REPO}")   # the token is never stored in the clone
    git("fetch", "-q", url, "main")
    git("reset", "-q", "--hard", "FETCH_HEAD")
    git("clean", "-qfdx")


def publish(rel, pack, url):
    tag = rel["tag_name"]
    name = rel.get("name") or f"SkyTok {tag.lstrip('v')}"
    ensure_work(url)
    for entry in os.listdir(WORK):
        if entry in KEEP:
            continue
        p = os.path.join(WORK, entry)
        shutil.rmtree(p) if os.path.isdir(p) and not os.path.islink(p) else os.remove(p)
    with tarfile.open(pack) as t:
        for m in t.getmembers():   # nothing outside the work tree, no links out of it
            if m.name.startswith("/") or ".." in m.name.split("/") or m.issym() or m.islnk():
                raise RuntimeError(f"unsafe entry in {pack}: {m.name}")
        t.extractall(WORK)
    git("add", "-A")
    if git("status", "--porcelain"):
        git(*AUTHOR, "commit", "-q", "-m", f"{name}\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>")
    git("tag", "-f", tag)
    git("push", "-q", url, "HEAD:main")
    git("push", "-q", "-f", url, tag)
    log(f"published {tag} ({name}) to git.skytok.site")


def main():
    os.makedirs(DONE, exist_ok=True)
    lock = open(os.path.join(PENDING, ".lock"), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return 0   # another run is at it
    try:
        feed = json.load(open(FEED, encoding="utf-8"))
    except Exception as e:
        log(f"cannot read the public feed: {e}")
        return 1
    url = f"http://skytok:{token()}@{REPO}"
    rc = 0
    for rel in reversed(feed):   # oldest first, so the git history follows the releases
        tag = rel.get("tag_name") or ""
        ver = str(rel.get("mod_version") or tag.lstrip("v").split("-")[0])
        pack = os.path.join(PENDING, f"{ver}.tar.gz")
        if not tag or os.path.exists(os.path.join(DONE, tag)) or not os.path.exists(pack):
            continue
        try:
            publish(rel, pack, url)
            open(os.path.join(DONE, tag), "w").write(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()) + "\n")
        except Exception as e:
            log(f"{tag}: not published: {e}")
            rc = 1
    return rc


if __name__ == "__main__":
    sys.exit(main())
