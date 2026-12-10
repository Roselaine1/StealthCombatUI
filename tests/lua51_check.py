# WoW runs Lua 5.1; the test harness runs a newer Lua, so code that only newer Lua understands passes
# the tests and then fails in the game. This catches the usual ones in the addon's own files, and the
# game-client APIs Forever's client blocks addons from.
# Usage: python3 tests/lua51_check.py StealthCombatUI
import re, sys, glob, os
root = sys.argv[1] if len(sys.argv) > 1 else "StealthCombatUI"
CHECKS = [
    (re.compile(r"\bgoto\s+\w+"), "goto (Lua 5.2+)"),
    (re.compile(r"::\w+::"), "a ::label:: (Lua 5.2+)"),
    (re.compile(r"[^/\-]//[^/]"), "// integer division (Lua 5.3+)"),
    (re.compile(r"math\.atan\([^()]*,"), "math.atan with two arguments (use math.atan2 in Lua 5.1)"),
    (re.compile(r"\butf8\."), "the utf8 library (Lua 5.3+)"),
    (re.compile(r"\btable\.unpack\b"), "table.unpack (Lua 5.2+; use unpack)"),
    (re.compile(r"[^=~<>]\s(&|\||~|<<|>>)\s[^=]"), "a bitwise operator (Lua 5.3+; use bit.band etc.)"),
    # not Lua but the game client: Forever's client blocks addons from the combat log, and blames the
    # addon ("blocked from an action only available to the Blizzard UI") just for registering it
    (re.compile(r"COMBAT_LOG_EVENT|CombatLogGetCurrentEventInfo"), "the combat log (this client blocks addons from it)"),
]
bad = 0
for path in sorted(glob.glob(os.path.join(root, "*.lua"))):
    for n, line in enumerate(open(path, encoding="utf-8", errors="replace"), 1):
        code = re.sub(r'"(\\.|[^"\\])*"|\'(\\.|[^\'\\])*\'', '""', line.split("--", 1)[0])
        for rx, what in CHECKS:
            if rx.search(code):
                print("%s:%d: %s: %s" % (path, n, what, line.strip()[:100]))
                bad += 1
print("lua 5.1 check:", "ok" if not bad else "%d problem(s)" % bad)
sys.exit(1 if bad else 0)
