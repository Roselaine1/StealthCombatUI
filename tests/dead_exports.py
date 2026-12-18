#!/usr/bin/env python3
"""List table fields (ns.X, Addon.X, M.X ...) that are defined in an addon but never read.

usage: deadexports.py <addon dir> [<extra dir with tests> ...]
Exits 1 if any are unused (a definition line marked "read by the game" is skipped: Blizzard's
own code reads it). A field counts as used if `.X`, `:X`, `"X"` or `'X'` appears anywhere other than its own
definition line(s). Fields used only by the extra dirs (tests) are listed separately.
"""
import os, re, sys, pathlib

DEF = re.compile(r'^\s*(?:function\s+([A-Za-z_][\w]*)[.:]([A-Za-z_]\w*)\s*\(|([A-Za-z_][\w]*)\.([A-Za-z_]\w*)\s*=[^=])')

def lua_files(d):
    return sorted(p for p in pathlib.Path(d).rglob('*.lua'))

def strip_comments(s):
    s = re.sub(r'--\[(=*)\[.*?\]\1\]', lambda m: '\n' * m.group(0).count('\n'), s, flags=re.S)
    return re.sub(r'--[^\n]*', '', s)

def main():
    addon, extra = sys.argv[1], sys.argv[2:]
    defs = {}  # name -> list of (file, line)
    texts = {}
    for p in lua_files(addon):
        raw = p.read_text(encoding='utf-8', errors='replace')
        if raw.count('\n') > 5000 and 'generated' in raw[:400].lower():
            texts[p] = ''
            continue
        texts[p] = strip_comments(raw)
        rawlines = raw.split('\n')
        for i, line in enumerate(texts[p].split('\n'), 1):
            m = DEF.match(line)
            if m and i <= len(rawlines) and 'read by the game' in rawlines[i - 1]:
                continue
            if m:
                tbl, name = (m.group(1), m.group(2)) if m.group(1) else (m.group(3), m.group(4))
                if tbl in ('self',) or name.isupper():
                    continue
                defs.setdefault(name, []).append((p, i, tbl))
    extra_txt = ''
    for d in extra:
        for p in lua_files(d):
            extra_txt += strip_comments(p.read_text(encoding='utf-8', errors='replace'))
    def uses(name, txt):
        return len(re.findall(r'[.:]' + name + r'\b|["\']' + name + r'["\']', txt))
    dead, testonly = [], []
    for name, where in sorted(defs.items()):
        n = sum(uses(name, t) for t in texts.values())
        n -= len(where)  # each definition contains one `.name`
        if n > 0:
            continue
        (testonly if uses(name, extra_txt) else dead).append((name, where))
    for title, rows in (('UNUSED', dead), ('TEST-ONLY', testonly)):
        print(f'== {title}: {len(rows)}')
        for name, where in rows:
            print(f'  {where[0][2]}.{name:28s} ' + ', '.join(f'{os.path.relpath(w[0], addon)}:{w[1]}' for w in where))
    return 1 if dead else 0

sys.exit(main())
