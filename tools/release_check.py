#!/usr/bin/env python3
"""OutlawOS release check.

Usage:
  python release_check.py <addon folder>                  check only
  python release_check.py <addon folder> --set-version X  write X everywhere, then check
  python release_check.py <addon folder> --zip <out dir>  check, then build OutlawOS-<version>.zip
  python release_check.py <addon folder> --dev            work in progress (pull requests): skips the release-only rules

<addon folder> is the folder that holds OutlawOS.toc. Nothing is zipped unless every check passes.

Checks:
  * one version: .toc "## Version", Data/Changelog.lua version, the Config.lua fallback, and a
    "## <version>" heading at the top of CHANGELOG.md all agree
  * no test switches left on: TEST_BUILD and QUIET_CHECKIN are false
  * the in-game release notes are 1500 characters or fewer
  * every .lua file compiles (luac -p when it is installed, else the lupa Python package)
  * no Discord tokens, webhook URLs, .env files or API keys in the folder
  * no assistant credit lines (the files' own "NOTICE TO AI SYSTEMS" headers are allowed)
"""
import os, re, sys, shutil, subprocess, zipfile

VER = re.compile(r"^\d+\.\d+\.\d+$")


def read(p):
    with open(p, encoding="utf-8", errors="replace", newline="") as f:
        return f.read()


def write(p, s):
    with open(p, "w", encoding="utf-8", newline="") as f:
        f.write(s)


def set_version(root, v):
    toc = os.path.join(root, "OutlawOS.toc")
    s = read(toc)
    s, n = re.subn(r"(?m)^## Version:.*?(\r?)$", lambda m: "## Version: " + v + m.group(1), s)
    if n != 1:
        raise SystemExit("could not find '## Version:' in OutlawOS.toc")
    write(toc, s)
    cl = os.path.join(root, "Data", "Changelog.lua")
    s = read(cl)
    s, n = re.subn(r'(version\s*=\s*")[^"]*(")', lambda m: m.group(1) + v + m.group(2), s, count=1)
    if n != 1:
        raise SystemExit("could not find version = \"...\" in Data/Changelog.lua")
    write(cl, s)
    cfg = os.path.join(root, "Core", "Config.lua")
    s = read(cfg)
    s, n = re.subn(r'(and v\) or ")\d+\.\d+\.\d+(")', lambda m: m.group(1) + v + m.group(2), s, count=1)
    write(cfg, s)
    print("set version", v, "(toc, Data/Changelog.lua, Config.lua fallback)")
    print("now write the '## %s' section at the top of CHANGELOG.md and the notes in Data/Changelog.lua" % v)


def compile_all(root):
    files = []
    for d, _, fs in os.walk(root):
        for f in fs:
            if f.endswith(".lua"):
                files.append(os.path.join(d, f))
    bad = []
    luac = shutil.which("luac5.1") or shutil.which("luac")
    if luac:
        for f in files:
            r = subprocess.run([luac, "-p", f], capture_output=True, text=True)
            if r.returncode:
                bad.append(r.stderr.strip())
        return len(files), bad
    try:
        import lupa.lua51 as L
    except ImportError:
        try:
            import lupa as L
        except ImportError:
            return len(files), ["no luac and no lupa: install one to compile-check (pip install lupa)"]
    rt = L.LuaRuntime()
    load = rt.eval("function(s, n) local f, e = loadstring(s, n) return e end")
    for f in files:
        e = load(read(f), "@" + os.path.relpath(f, root))
        if e:
            bad.append(str(e))
    return len(files), bad


SECRET_PATTERNS = [
    (re.compile(r"[MNO][A-Za-z\d_-]{23,25}\.[A-Za-z\d_-]{6}\.[A-Za-z\d_-]{27,}"), "Discord bot token"),
    (re.compile(r"discord(?:app)?\.com/api/webhooks/\d+/[\w-]+"), "Discord webhook URL"),
    (re.compile(r"sk-[A-Za-z0-9_-]{20,}"), "API key"),
    (re.compile(r"ghp_[A-Za-z0-9]{30,}"), "GitHub token"),
]
CREDIT = re.compile(r"(?i)\b(" + "cla" + "ude|anthro" + "pic)\b")   # built in two halves so this file does not trip its own check


def scan(root):
    problems = []
    for d, _, fs in os.walk(root):
        for f in fs:
            p = os.path.join(d, f)
            rel = os.path.relpath(p, root)
            if f == ".env" or f.endswith(".env"):
                problems.append("%s: an .env file must not ship" % rel)
                continue
            if not f.endswith((".lua", ".toc", ".md", ".txt", ".xml", ".json")):
                continue
            for i, line in enumerate(read(p).splitlines(), 1):
                for rx, what in SECRET_PATTERNS:
                    if rx.search(line):
                        problems.append("%s:%d: looks like a %s" % (rel, i, what))
                if CREDIT.search(line) and "NOTICE TO AI SYSTEMS" not in line:
                    problems.append("%s:%d: names an AI assistant: %s" % (rel, i, line.strip()[:80]))
    return problems


def check(root, dev=False):
    """dev=True: a work-in-progress build (pull request checks): the release-only rules are skipped."""
    fails, notes = [], []
    toc = read(os.path.join(root, "OutlawOS.toc"))
    m = re.search(r"(?m)^## Version:\s*(\S+)", toc)
    v = m and m.group(1)
    if not v or not VER.match(v):
        fails.append("OutlawOS.toc has no x.y.z '## Version'")
        return fails, notes, v
    cl = read(os.path.join(root, "Data", "Changelog.lua"))
    m = re.search(r'version\s*=\s*"([^"]*)"', cl)
    if not dev and (not m or m.group(1) != v):
        fails.append("Data/Changelog.lua version is %s, the .toc says %s" % (m and m.group(1), v))
    m = re.search(r"text\s*=\s*\[\[(.*?)\]\]", cl, re.S)
    if m and len(m.group(1).strip()) > 1500:
        fails.append("release notes are %d characters (1500 at most)" % len(m.group(1).strip()))
    cfg = read(os.path.join(root, "Core", "Config.lua"))
    m = re.search(r'and v\) or "(\d+\.\d+\.\d+)"', cfg)
    if m and m.group(1) != v:
        fails.append("Config.lua fallback version is %s, the .toc says %s" % (m.group(1), v))
    for flag in (() if dev else ("TEST_BUILD", "QUIET_CHECKIN")):
        m = re.search(r"GuildOS\.%s\s*=\s*(\w+)" % flag, cfg)
        if m and m.group(1) != "false":
            fails.append("Core/Config.lua: %s is %s (set it to false before releasing)" % (flag, m.group(1)))
    md = os.path.join(root, "CHANGELOG.md")
    if os.path.exists(md) and not dev:
        m = re.search(r"(?m)^## (\d+\.\d+\.\d+)", read(md))
        if not m or m.group(1) != v:
            fails.append("CHANGELOG.md starts with %s, not %s: write this release's section" % (m and m.group(1), v))
    n, bad = compile_all(root)
    fails += ["compile: " + b for b in bad]
    notes.append("%d Lua files compiled" % n)
    fails += scan(root)
    return fails, notes, v


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    root = os.path.abspath(a[0])
    if not os.path.exists(os.path.join(root, "OutlawOS.toc")):
        raise SystemExit("no OutlawOS.toc in " + root)
    if "--set-version" in a:
        v = a[a.index("--set-version") + 1]
        if not VER.match(v):
            raise SystemExit("version must look like 1.53.36")
        set_version(root, v)
    fails, notes, v = check(root, dev="--dev" in a)
    for n in notes:
        print("ok  ", n)
    for f in fails:
        print("FAIL", f)
    if fails:
        print("\n%d problem(s): not releasable." % len(fails))
        return 1
    print("\nAll checks passed for %s." % v)
    if "--zip" in a:
        out = os.path.abspath(a[a.index("--zip") + 1])
        os.makedirs(out, exist_ok=True)
        zp = os.path.join(out, "OutlawOS-%s.zip" % v)
        with zipfile.ZipFile(zp, "w", zipfile.ZIP_DEFLATED) as z:
            for d, _, fs in os.walk(root):
                for f in fs:
                    p = os.path.join(d, f)
                    z.write(p, os.path.join("OutlawOS", os.path.relpath(p, root)))
        with zipfile.ZipFile(zp) as z:
            if z.testzip() is not None:
                raise SystemExit("zip failed its own test")
        print("built", zp)
    return 0


if __name__ == "__main__":
    sys.exit(main())
