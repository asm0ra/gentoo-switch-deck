#!/usr/bin/env python3
# localconfig.vdf: for application APP, Steam Input off (apps/<id>/UseSteamControllerConfig=0)
# and launch options (Software/Valve/Steam/apps/<id>/LaunchOptions). Steam must be closed.
import glob, os, sys
APP = sys.argv[1]
OPTS = sys.argv[2]
p = glob.glob(os.path.expanduser("~/.local/share/Steam/userdata/*/config/localconfig.vdf"))[0]
L = open(p).read().split("\n")
open(p + ".bak-steaminput", "w").write("\n".join(L))

def block_range(lines, start):          # start = index of the line with the block name; returns (i_open, i_close)
    i = start + 1
    assert lines[i].strip() == "{", lines[i]
    depth = 0
    for j in range(i, len(lines)):
        if lines[j].strip() == "{": depth += 1
        elif lines[j].strip() == "}":
            depth -= 1
            if depth == 0: return i, j
    raise SystemExit("unclosed block")

def set_key(lines, i_open, i_close, key, val, tabs):
    for j in range(i_open + 1, i_close):
        if lines[j].strip().startswith('"%s"' % key) and lines[j].startswith("\t" * tabs + '"'):
            lines[j] = "\t" * tabs + '"%s"\t\t"%s"' % (key, val); return
    lines.insert(i_open + 1, "\t" * tabs + '"%s"\t\t"%s"' % (key, val))

# 1) Software/Valve/Steam/apps/<APP> - 5 tabs
idx = [i for i, l in enumerate(L) if l == "\t" * 5 + '"%s"' % APP]
if not idx: raise SystemExit("no application block at 5 tabs")
o, c = block_range(L, idx[0])
set_key(L, o, c, "LaunchOptions", OPTS.replace('"', '\\"'), 6)

# 2) top-level apps (1 tab) → <APP> { UseSteamControllerConfig 0 }
top = [i for i, l in enumerate(L) if l == '\t"apps"']
if not top: raise SystemExit("no top-level apps")
o, c = block_range(L, top[0])
app2 = [i for i in range(o, c) if L[i] == "\t\t" + '"%s"' % APP]
if app2:
    o2, c2 = block_range(L, app2[0])
    set_key(L, o2, c2, "UseSteamControllerConfig", "0", 3)
else:
    L[o + 1:o + 1] = ["\t\t" + '"%s"' % APP, "\t\t{", "\t\t\t" + '"UseSteamControllerConfig"\t\t"0"', "\t\t}"]
open(p, "w").write("\n".join(L))
print("ok", p)
