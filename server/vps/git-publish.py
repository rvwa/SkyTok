#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
#
# 2.1.12 (owner: «сделай, что если я бету в открытый выкладываю, то она выкладывается и на гит»).
# Runs on the server (skytok-gitpublish.path: whenever the public feed changes; skytok-gitpublish.timer: every 15 min
# as a fallback). For every release in the public feed whose sources were put here at beta time
# (/var/lib/skytok/git-pending/<mod version>.tar.gz, by tools/git-sync.sh --stash) and that is not on the git yet,
# the export is committed to the server's own Forgejo (skytok/SkyTok) under the public release's tag and pushed.
# Only what is public goes out: a beta stays a file in a root-only folder until the owner promotes it.
import base64, fcntl, json, os, re, shutil, subprocess, sys, tarfile, tempfile, time

FEED = "/var/lib/skytok/releases/releases.json"
# 2.1.62 (owner 05.12: «на гите почисти всё, что связано с бетой, там они не должны быть»): only PUBLIC releases go to the
# git (the 2.1.19 rule that sent betas too is gone); the history was rewritten to the public releases only.
PENDING = "/var/lib/skytok/git-pending"
DONE = os.path.join(PENDING, "done")
WORK = "/var/lib/skytok/git-work"
ENVF = "/etc/skytok/forgejo-admin.env"
REPO = "127.0.0.1:3000/skytok/SkyTok.git"
REPO_URL = f"http://{REPO}"
TAG_RE = re.compile(r"v[0-9]{1,8}(?:\.[0-9]{1,8}){1,3}(?:-[A-Za-z0-9][A-Za-z0-9.-]{0,40})?")
VERSION_RE = re.compile(r"[0-9]{1,8}(?:\.[0-9]{1,8}){1,3}")
PRIVATE_NAMES = {".env", ".dev.vars", ".wrangler", ".netrc", "id_ed25519", "id_rsa", "id_ecdsa", "wrangler-account.json"}
PRIVATE_SUFFIXES = {".pem", ".key", ".p12", ".pfx", ".mobileprovision"}
TEXT_SUFFIXES = {".cfg", ".conf", ".ini", ".js", ".json", ".mjs", ".m", ".x", ".swift", ".plist", ".md", ".py", ".sh", ".toml", ".ts", ".txt", ".yaml", ".yml"}
CREDENTIAL = re.compile(rb"-----BEGIN (?:OPENSSH |RSA |EC |ENCRYPTED )?PRIVATE KEY-----|"
                        rb"(?<![A-Za-z0-9])(?:gh[pousr]_[A-Za-z0-9]{28,}|github_pat_[A-Za-z0-9_]{35,}|sk_live_[A-Za-z0-9]{20,}|AKIA[A-Z0-9]{16})(?![A-Za-z0-9])|"
                        rb"(?<![0-9])[0-9]{7,15}:[A-Za-z0-9_-]{33,45}(?![A-Za-z0-9_-])")
KEEP = {".git", "PRIVACY.md", ".gitignore"}
AUTHOR = ["-c", "user.name=nebeesny (небесный)", "-c", "user.email=noreply@skytok.site"]


def log(msg):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), msg, flush=True)


# The work tree belongs to the service user while this runs as root: without safe.directory git refused every run
# («detected dubious ownership»), so nothing reached git.skytok.site after 2.0.
def git(*args, cwd=None, check=True, auth=None):
    # No credential in argv or persistent config. Disable tracing, hooks, remote redirects and unrelated protocols.
    env = {k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
    env.update(GIT_TERMINAL_PROMPT="0", GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_SYSTEM=os.devnull)
    safe = ["-c", f"safe.directory={WORK}", "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false",
            "-c", "protocol.allow=never", "-c", "protocol.http.allow=always", "-c", "http.followRedirects=false"]
    if auth is not None:
        payload = base64.b64encode(("skytok:" + auth).encode()).decode("ascii")
        env.update(GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0=f"http.{REPO_URL}.extraHeader",
                   GIT_CONFIG_VALUE_0="Authorization: Basic " + payload)
    try:
        r = subprocess.run(["git", *safe, *args], cwd=cwd or WORK, env=env, capture_output=True, text=True, timeout=120)
    except (OSError, subprocess.SubprocessError):
        raise RuntimeError(f"git {args[0]} did not complete") from None
    if check and r.returncode != 0:
        raise RuntimeError(f"git {args[0]} failed (exit {r.returncode})")
    return r.stdout.strip()


def token():
    for line in open(ENVF, encoding="utf-8"):
        if line.startswith("FORGEJO_TOKEN="):
            value = line.split("=", 1)[1].strip()
            if value and len(value) <= 512:
                return value
    raise RuntimeError("no usable Forgejo credential")


def ensure_work(auth):
    if not os.path.isdir(os.path.join(WORK, ".git")):
        shutil.rmtree(WORK, ignore_errors=True)
        git("clone", "-q", REPO_URL, WORK, cwd=os.path.dirname(WORK), auth=auth)
    # Clean up a credential-bearing origin left by an interrupted legacy run.
    git("remote", "set-url", "origin", REPO_URL)
    git("fetch", "-q", REPO_URL, "main", auth=auth)
    git("reset", "-q", "--hard", "FETCH_HEAD")
    git("clean", "-qfdx")


def scrub(root):
    """2.1.19 (owner: «в гите поменяй @nebeesny на @nebeesny»): exports stashed before that rule still carry the old
    nickname in a few places; nothing with it is committed."""
    import re
    cp = os.path.join(root, "COPYRIGHT")
    if os.path.exists(cp):
        s = open(cp, encoding="utf-8").read()
        s = re.sub(r"Авторство и доп\. условия: ранее проект вёлся под юзернеймом @nebeesny;.*?переданы @nebeesny\.",
                   "Автор и владелец проекта: @nebeesny («небесный»).", s, flags=re.S)
        open(cp, "w", encoding="utf-8").write(s)
    # Compiled Python caches carry the builder's home path: never in the git.
    for d, ds, fs in os.walk(root):
        if os.sep + ".git" in d:
            continue
        for x in [x for x in ds if x == "__pycache__"]:
            shutil.rmtree(os.path.join(d, x), ignore_errors=True)
        for f in fs:
            if f.endswith(".pyc"):
                os.remove(os.path.join(d, f))
    old = os.path.join(root, "patcher", "release", "setup-repos.sh")
    if os.path.exists(old):
        os.remove(old)
    for d, _, fs in os.walk(root):
        if os.sep + ".git" in d:
            continue
        for f in fs:
            p = os.path.join(d, f)
            try:
                s = open(p, encoding="utf-8").read()
            except (UnicodeDecodeError, OSError):
                continue
            if "nebeesny" not in s:
                continue
            s = re.sub(r";?\s*", "", s)
            for a, b in (("@nebeesny", "@nebeesny"), ("@nebeesny", "@nebeesny"), ("nebeesny", "nebeesny"), ("nebeesny", "nebeesny")):
                s = s.replace(a, b)
            open(p, "w", encoding="utf-8").write(s)


def export_members(t):
    members = []
    total = 0
    paths = set()
    for m in t:
        parts = [part for part in m.name.split("/") if part not in {"", "."}]
        if not parts and m.isdir() and not m.name.startswith("/"):
            continue
        key = "/".join(parts)
        lower = [part.casefold() for part in parts]
        if (not parts or m.name.startswith("/") or "\\" in m.name or ".." in parts or
                ".git" in lower or any(value in PRIVATE_NAMES or value.startswith(".env.") for value in lower) or
                os.path.splitext(lower[-1])[1] in PRIVATE_SUFFIXES or
                not (m.isfile() or m.isdir()) or key in paths):
            raise RuntimeError("unsafe publish archive")
        total += m.size
        if len(members) >= 16000 or total > 512 * (1 << 20):
            raise RuntimeError("publish archive exceeds its limits")
        paths.add(key)
        members.append(m)
    for member in members:
        if not member.isfile() or os.path.splitext(member.name.casefold())[1] not in TEXT_SUFFIXES:
            continue
        with t.extractfile(member) as f:
            tail = b""
            while chunk := f.read(65536):
                chunk = tail + chunk
                if CREDENTIAL.search(chunk):
                    raise RuntimeError("credential-like content in publish archive")
                tail = chunk[-1024:]
    return members


def publish(rel, pack, auth):
    tag = rel["tag_name"]
    name = rel.get("name") or f"SkyTok {tag.lstrip('v')}"
    with tarfile.open(pack) as t:
        members = export_members(t)
        ensure_work(auth)
        for entry in os.listdir(WORK):
            if entry in KEEP:
                continue
            p = os.path.join(WORK, entry)
            shutil.rmtree(p) if os.path.isdir(p) and not os.path.islink(p) else os.remove(p)
        t.extractall(WORK, members=members, filter="data")
    scrub(WORK)
    git("add", "-A")
    if git("status", "--porcelain"):
        git(*AUTHOR, "commit", "-q", "-m", f"{name}\n\nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>")
    git("tag", "-f", tag)
    git("push", "-q", REPO_URL, "HEAD:main", auth=auth)
    git("push", "-q", "-f", REPO_URL, tag, auth=auth)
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
    if not isinstance(feed, list):
        log("invalid public feed")
        return 1
    auth = token()
    rc = 0
    for rel in reversed(feed):   # oldest first, so the git history follows the releases
        if not isinstance(rel, dict):   # a public entry is public, whatever flag it was copied with
            continue
        rel["prerelease"] = False
        tag = rel.get("tag_name")
        if not isinstance(tag, str) or not TAG_RE.fullmatch(tag):
            continue
        ver = str(rel.get("mod_version") or tag.removeprefix("v").split("-")[0])
        if not VERSION_RE.fullmatch(ver):
            continue
        pack = os.path.join(PENDING, f"{ver}.tar.gz")
        if os.path.exists(os.path.join(DONE, tag)):
            continue
        if not os.path.exists(pack):
            continue
        try:
            publish(rel, pack, auth)
            open(os.path.join(DONE, tag), "w").write(time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()) + "\n")
        except Exception as e:
            log(f"{tag}: not published: {e}")
            rc = 1
    return rc


if __name__ == "__main__":
    sys.exit(main())
