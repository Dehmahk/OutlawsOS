#!/usr/bin/env python3
"""OutlawOS dead-code scan (report only; it never edits a file).

Usage: python dead_code.py <addon folder> [--out report.txt]

Lists functions whose name appears exactly once in the whole addon (the line that defines them), settings keys that are
read or written in only one place, and the biggest files. A name inside a string counts as a use, so a handler named in
a table or looked up by name is not listed. Treat the list as places to look, not as a delete list: a function only a
slash command, a saved-data migration or a future festival reaches is still live.
"""
import os, re, sys, collections

root = os.path.abspath(sys.argv[1])
files = []
for d, _, fs in os.walk(root):
    for f in fs:
        if f.endswith(".lua"):
            files.append(os.path.join(d, f))
src = {}
for p in files:
    with open(p, encoding="utf-8", errors="replace") as fh:
        src[os.path.relpath(p, root)] = fh.read()

# strip comments so a name in a comment is not a use (keep strings: a name in a string is a use)
def strip_comments(s):
    s = re.sub(r"--\[(=*)\[.*?\]\1\]", "", s, flags=re.S)
    return re.sub(r"--[^\n]*", "", s)

clean = {k: strip_comments(v) for k, v in src.items()}
ident = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
count = collections.Counter()
for s in clean.values():
    count.update(ident.findall(s))

defs = []
rx = re.compile(r"^\s*(?:local\s+)?function\s+([A-Za-z_][\w]*(?:[.:][A-Za-z_]\w*)*)\s*\(", re.M)
for rel, s in clean.items():
    for m in rx.finditer(s):
        full = m.group(1)
        name = re.split(r"[.:]", full)[-1]
        line = s.count("\n", 0, m.start()) + 1
        defs.append((rel, line, full, name))

# lifecycle names the game or the addon's loader calls by string
LIVE = {"Initialize", "OnEvent", "OnUpdate", "OnShow", "OnHide", "OnClick", "OnEnter", "OnLeave"}
dead = [(rel, line, full) for rel, line, full, name in defs if count[name] == 1 and name not in LIVE]

# settings keys: db.settings.<key> / GetSetting("key") seen once
keys = collections.Counter()
for s in clean.values():
    for m in re.finditer(r"settings\.([A-Za-z_]\w*)", s):
        keys[m.group(1)] += 1
    for m in re.finditer(r'(?:GetSetting|SetSetting)\(\s*"([^"]+)"', s):
        keys[m.group(1)] += 1
once = sorted(k for k, n in keys.items() if n == 1)

out = []
out.append("OutlawOS dead-code scan: %d Lua files, %d functions defined" % (len(files), len(defs)))
out.append("")
out.append("Functions named only where they are defined: %d" % len(dead))
by = collections.defaultdict(list)
for rel, line, full in dead:
    by[rel].append((line, full))
for rel in sorted(by, key=lambda r: -len(by[r])):
    out.append("  %s (%d)" % (rel, len(by[rel])))
    for line, full in sorted(by[rel]):
        out.append("      line %d  %s" % (line, full))
out.append("")
out.append("Settings keys that appear in one place only: %d" % len(once))
out.append("  " + ", ".join(once) if once else "  none")
out.append("")
out.append("Largest files (KB):")
for rel, s in sorted(src.items(), key=lambda kv: -len(kv[1]))[:12]:
    out.append("  %7.0f  %s" % (len(s) / 1024, rel))
text = "\n".join(out)
if "--out" in sys.argv:
    with open(sys.argv[sys.argv.index("--out") + 1], "w", encoding="utf-8") as fh:
        fh.write(text + "\n")
print(text if len(text) < 6000 else "\n".join(out[:3]) + "\n... (see the report file)")
