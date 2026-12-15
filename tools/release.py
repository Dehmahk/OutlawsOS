#!/usr/bin/env python3
"""OutlawOS one-command release.

Usage:
  python release.py <addon folder> --version 1.53.36 --title "Short title" [options]

<addon folder> is the folder that holds OutlawOS.toc. Run it from a copy of the addon, or with --dry-run first.

What it does, in order:
  1. sets the version in the .toc, Data/Changelog.lua and the Config.lua fallback (release_check.py's job)
  2. turns the test switches off (TEST_BUILD and QUIET_CHECKIN = false) when you pass --ship
  3. writes this release's section at the top of CHANGELOG.md and the short in-game notes (1500 characters at most)
     from the git commit messages since the last release commit, or from a file you give with --notes
  4. runs every check in release_check.py; stops here if anything fails
  5. builds OutlawOS-<version>.zip in --out
  6. with --repo <clone>: copies the addon into the clone, commits it as Dehmahk and tags v<version>.
     Pushing is separate: add --push, which is a plain push (never forced).

Options:
  --version X.Y.Z     the new version (required)
  --title TEXT        the heading after the version in CHANGELOG.md (required)
  --notes FILE        use these lines instead of the git log. One bullet per line; a leading "- " is optional
  --repo DIR          the git clone of the GitHub repository (its addon folder is DIR/OutlawOS)
  --out DIR           where the zip goes (default: ./release-out)
  --ship              also set TEST_BUILD and QUIET_CHECKIN to false
  --push              push the commit and tag to origin (needs --repo)
  --dry-run           work on a temporary copy, print what would change, change nothing real

A commit whose subject starts with a version number ("1.53.35: ...") marks the last release; the next release's
notes are every commit after it. Merge commits and "README" commits are left out.
"""
import os, re, shutil, subprocess, sys, tempfile, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import release_check as rc  # noqa: E402

AUTHOR = ("Dehmahk", "275178337+Dehmahk@users.noreply.github.com")
NOTES_MAX = 1500
RELEASE_SUBJECT = re.compile(r"^\d+\.\d+\.\d+\b")
SKIP_SUBJECT = re.compile(r"(?i)^(merge |readme\b|revert \"?merge)")


def git(repo, *args, check=True):
    env = dict(os.environ, GIT_AUTHOR_NAME=AUTHOR[0], GIT_AUTHOR_EMAIL=AUTHOR[1],
               GIT_COMMITTER_NAME=AUTHOR[0], GIT_COMMITTER_EMAIL=AUTHOR[1])
    r = subprocess.run(["git", "-C", repo] + list(args), capture_output=True, text=True, env=env)
    if check and r.returncode:
        raise SystemExit("git %s failed: %s" % (" ".join(args), r.stderr.strip()))
    return r.stdout


def commits_since_release(repo):
    """[(subject, [body lines])] newest first, back to (not including) the last release commit."""
    raw = git(repo, "log", "--format=%x1e%s%x1f%b").split("\x1e")
    out = []
    for chunk in raw:
        if not chunk.strip():
            continue
        subject, _, body = chunk.partition("\x1f")
        subject = subject.strip()
        if RELEASE_SUBJECT.match(subject):
            break
        if SKIP_SUBJECT.match(subject):
            continue
        lines = [l.strip() for l in body.splitlines() if l.strip() and not l.lower().startswith("co-authored")]
        out.append((subject, lines))
    return out


def bullets_from_commits(commits):
    out = []
    for subject, lines in commits:
        out.append("- " + subject.rstrip("."))
        for l in lines:
            out.append("  - " + l.lstrip("-* ").rstrip())
    return out


def bullets_from_file(path):
    out = []
    for l in rc.read(path).splitlines():
        l = l.rstrip()
        if l.strip():
            out.append(l if l.lstrip().startswith("-") else "- " + l.strip())
    return out


def short_notes(bullets):
    """The in-game notes: top-level bullets only, whole bullets, 1500 characters at most."""
    tops = [b for b in bullets if not b.startswith("  ")]
    keep, size = [], 0
    tail = "- Full list: CHANGELOG.md on GitHub"
    for b in tops:
        if size + len(b) + 1 + len(tail) + 1 > NOTES_MAX:
            keep.append(tail)
            break
        keep.append(b)
        size += len(b) + 1
    return "\n".join(keep)


def write_changelog(root, v, title, bullets):
    p = os.path.join(root, "CHANGELOG.md")
    old = rc.read(p) if os.path.exists(p) else ""
    old = re.sub(r"(?m)^## %s\b.*?(?=^## |\Z)" % re.escape(v), "", old, flags=re.S)  # re-running replaces
    section = "## %s — %s\n\n%s\n\n" % (v, title, "\n".join(bullets))
    rc.write(p, section + old.lstrip("\n"))


def write_ingame_notes(root, v, text):
    p = os.path.join(root, "Data", "Changelog.lua")
    s = rc.read(p)
    if "]]" in text:
        text = text.replace("]]", "] ]")
    s, n = re.subn(r"(text\s*=\s*)\[\[.*?\]\]", lambda m: m.group(1) + "[[" + text + "]]", s, count=1, flags=re.S)
    if n != 1:
        raise SystemExit("could not find text = [[...]] in Data/Changelog.lua")
    rc.write(p, s)


def ship_switches(root):
    p = os.path.join(root, "Core", "Config.lua")
    s = rc.read(p)
    for flag in ("TEST_BUILD", "QUIET_CHECKIN"):
        s = re.sub(r"(GuildOS\.%s\s*=\s*)\w+" % flag, r"\1false", s)
    rc.write(p, s)


def build_zip(root, v, out):
    os.makedirs(out, exist_ok=True)
    zp = os.path.join(out, "OutlawOS-%s.zip" % v)
    with zipfile.ZipFile(zp, "w", zipfile.ZIP_DEFLATED) as z:
        for d, _, fs in os.walk(root):
            for f in sorted(fs):
                p = os.path.join(d, f)
                z.write(p, os.path.join("OutlawOS", os.path.relpath(p, root)))
    with zipfile.ZipFile(zp) as z:
        if z.testzip() is not None:
            raise SystemExit("zip failed its own test")
    return zp


def opt(a, name, default=None):
    return a[a.index(name) + 1] if name in a else default


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help"):
        print(__doc__)
        return 0
    src = os.path.abspath(a[0])
    if not os.path.exists(os.path.join(src, "OutlawOS.toc")):
        raise SystemExit("no OutlawOS.toc in " + src)
    v, title = opt(a, "--version"), opt(a, "--title")
    if not v or not rc.VER.match(v):
        raise SystemExit("--version X.Y.Z is required")
    if not title:
        raise SystemExit('--title "..." is required')
    repo = opt(a, "--repo")
    dry = "--dry-run" in a
    if repo:
        repo = os.path.abspath(repo)
        git(repo, "fetch", "-q", "origin")
        if git(repo, "rev-list", "HEAD..origin/main", "--count").strip() != "0":
            raise SystemExit("the clone is behind origin/main: pull first, so nobody's work is overwritten")
    root = src
    tmp = None
    if dry:
        tmp = tempfile.mkdtemp(prefix="outlawos-dry-")
        root = os.path.join(tmp, "OutlawOS")
        shutil.copytree(src, root)
        print("dry run: working on a temporary copy, nothing real changes")

    try:
        rc.set_version(root, v)
        if "--ship" in a:
            ship_switches(root)
            print("test switches off (TEST_BUILD, QUIET_CHECKIN)")
        if opt(a, "--notes"):
            bullets = bullets_from_file(opt(a, "--notes"))
        elif repo:
            bullets = bullets_from_commits(commits_since_release(repo))
        else:
            raise SystemExit("give --notes FILE or --repo DIR so there is something to write")
        if not bullets:
            raise SystemExit("no changes found since the last release commit: nothing to write")
        write_changelog(root, v, title, bullets)
        notes = short_notes(bullets)
        write_ingame_notes(root, v, notes)
        print("\nCHANGELOG.md section:\n" + "\n".join(bullets))
        print("\nin-game notes (%d characters):\n%s\n" % (len(notes), notes))

        fails, oknotes, _ = rc.check(root)
        for n in oknotes:
            print("ok  ", n)
        for f in fails:
            print("FAIL", f)
        if fails:
            print("\n%d problem(s): not releasable. Nothing was zipped, committed or pushed." % len(fails))
            return 1
        print("\nAll checks passed for %s." % v)

        out = os.path.abspath(opt(a, "--out", "release-out"))
        if dry:
            print("dry run: would build %s and stop." % os.path.join(out, "OutlawOS-%s.zip" % v))
            return 0
        print("built", build_zip(root, v, out))

        if repo:
            dest = os.path.join(repo, "OutlawOS")
            shutil.rmtree(dest, ignore_errors=True)
            shutil.copytree(root, dest)
            git(repo, "add", "-A")
            body = "\n".join(l.lstrip("- ") for l in notes.splitlines() if not l.startswith("- Full list"))
            git(repo, "commit", "-q", "-m", "%s: %s\n\n%s" % (v, title, body))
            git(repo, "tag", "v" + v)
            print("committed and tagged v%s as %s" % (v, AUTHOR[0]))
            if "--push" in a:
                git(repo, "push", "origin", "main")
                git(repo, "push", "origin", "v" + v)
                print("pushed")
            else:
                print("not pushed: run the same command with --push, or push yourself")
        return 0
    finally:
        if tmp:
            shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
