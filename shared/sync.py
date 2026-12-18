#!/usr/bin/env python3
"""Copy the shared files into each addon repo listed below.

usage: python3 shared/sync.py <folder that holds the repo clones> [RepoName ...]

StealthCombatUI/shared is the one place these files are edited. Each repo gets:
  * checks/lua51_check.py and checks/dead_exports.py (in its own dev or tests folder)
  * .github/workflows/checks.yml, which runs them and luacheck on every push
  * .luacheckrc, made from the settings below
  * the Lua kit (shared/kit/*.lua), for repos that list it, into the addon folder, where the
    addon's .toc loads it; a copy, so every addon still installs on its own
Repo folders are found by name, case ignored (e.g. ~/code/tidesaloft for TidesAloft).
"""
import os, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))

# addon: the folder the game loads; tests: test folders (their uses count, nothing in them is
# checked); checks: where the check scripts go; skip: more folders to leave out; exclude: luacheck
# globs for generated files; kit: where the Lua kit goes (None = not used)
REPOS = {
    "StealthCombatUI": dict(addon="StealthCombatUI", kit="StealthCombatUI",  tests=["tests"], checks="shared/checks", exclude=["StealthCombatUI/*Data.lua"]),
    "ArtisanLedger": dict(addon=".", kit=".",  tests=["dev"], checks="dev/checks",
                          run=["for h in harness harness2 harness3; do lua5.1 dev/$h.lua; done"],
                          exclude=["ForeverDBData.lua", "SourceData.lua", "RepData.lua", "WebData.lua"]),
    "StarsAloft": dict(addon=".", tests=["tests"], checks="tests/checks", exclude=["Data/**", "tools/**"],
                       setup=["pip install -q lupa"], run=["cd tests && python3 fixture_test.py"]),
    "TidesAloft": dict(addon=".", tests=["tests"], checks="tests/checks",
                       setup=["pip install -q lupa"], run=["python3 tests/run.py"],
                       exclude=["Data/**", "Campaigns.lua", "AIScripts.lua", "CustomCampaigns.lua", "tools/**"]),
    "HallOfLegends": dict(addon=".", kit=".",  tests=["tests"], checks="tests/checks", exclude=["tools/**"]),
    "RosiesLevelingJourney": dict(addon=".", kit=".",  tests=["tests"], checks="tests/checks", skip=["build", "vendor"],
                                  run=["lua5.1 tests/run.lua"],
                                  exclude=["build/**", "vendor/**", "tools/**", "Data/**", "*Data.lua"]),
    "ForeverArcade": dict(addon=".", tests=["tests", "snestools", "tools"], checks="tests/checks",
                          setup=["pip install -q lupa cynes numpy pillow",
                                 "git clone -q --depth 1 https://github.com/christopherpow/nes-test-roms ../nes-test-roms",
                                 "git clone -q --depth 1 https://github.com/PeterLemon/SNES ../snes-tests"],
                          run=["python3 tests/test_nestest.py", "python3 tests/test_packs_wow.py", "python3 tests/test_shelf.py",
                               "python3 tests/test_mock_layout.py", "python3 tests/test_art.py",
                               "sh tests/make_wow_pack.sh && python3 tests/test_wow.py /tmp/fa_addons"],
                          exclude=["Core/CPU.lua", "Snes/SPC700.lua", "spike/**", "snestools/**", "tools/**"]),
    "ZoneTitleBanner": dict(addon=".", tests=["dev"], checks="dev/checks", exclude=["dev/**", "Data_Lore.lua", "Data_Looks.lua"],
                            setup=["pip install -q lupa"], run=["python3 dev/tests/run.py"]),
    "GuildLingo": dict(addon="addon/GuildLingo", kit="addon/GuildLingo",  tests=["addon/tests"], checks="addon/tests/checks", exclude=[],
                       setup=["sudo apt-get install -y -q luajit >/dev/null", "pip install -q numpy mss pytest pillow"],
                       run=["luajit addon/tests/test_bridge.lua", "luajit addon/tests/test_core.lua",
                            "cd app && python3 -m pytest -q"]),
}

WORKFLOW = """# Made by StealthCombatUI/shared/sync.py: edit it there, not here.
name: Code checks
on: [push, pull_request]
jobs:
  checks:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - name: Install Lua 5.1 and luacheck
        run: |
          sudo apt-get update -q >/dev/null
          sudo apt-get install -y -q lua5.1 luarocks >/dev/null
          sudo luarocks install luacheck >/dev/null
      - name: Only Lua 5.1 (the game's Lua), nothing newer
        run: python3 {checks}/lua51_check.py {addon}{skips}
      - name: No unused variables or functions
        run: luacheck {addon} -q
      - name: No shared functions that nothing calls
        run: python3 {checks}/dead_exports.py {addon} {tests}
{runs}"""

LUACHECKRC = """-- Made by StealthCombatUI/shared/sync.py: edit it there, not here.
-- luacheck finds unused variables and functions, unreachable code and the like.
-- WoW's API is all globals, so globals aren't checked.
std = "lua51"
allow_defined = true
global = false
unused_args = false
max_line_length = false
ignore = {{ "42", "43", "213", "542", "611", "612", "613", "614" }} -- shadowing, unused loop vars, empty ifs, whitespace
exclude_files = {{ {excludes} }}
"""


def find(root, name):
    for d in os.listdir(root):
        p = os.path.join(root, d)
        if d.lower() == name.lower() and os.path.isdir(os.path.join(p, ".git")):
            return p
        if os.path.isdir(os.path.join(p, name)) and os.path.isdir(os.path.join(p, name, ".git")):
            return os.path.join(p, name)
    return None


def sync(root, name, cfg):
    repo = find(root, name)
    if not repo:
        print(f"{name}: not found under {root}, skipped")
        return
    changed = []

    def write(rel, text):
        path = os.path.join(repo, rel)
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        old = open(path, encoding="utf-8", newline="").read() if os.path.exists(path) else None
        if old != text:
            open(path, "w", encoding="utf-8", newline="").write(text)
            changed.append(rel)

    if cfg["checks"] != "shared/checks":
        for f in ("lua51_check.py", "dead_exports.py"):
            write(os.path.join(cfg["checks"], f), open(os.path.join(HERE, "checks", f), encoding="utf-8").read())
    skips = "".join(" " + s for s in cfg.get("skip", []))
    runs = ""
    if cfg.get("setup"):
        runs += "      - name: Set up the tests\n        run: |\n" + "".join(f"          {c}\n" for c in cfg["setup"])
    for c in cfg.get("run", []):
        runs += f"      - name: Test ({c})\n        run: {c}\n"
    write(".github/workflows/checks.yml", WORKFLOW.format(checks=cfg["checks"], addon=cfg["addon"], skips=skips,
                                                           tests=" ".join(cfg["tests"]), runs=runs))
    excludes = ", ".join(f'"{e}"' for e in cfg["exclude"] + [t + "/**" for t in cfg["tests"]])
    write(".luacheckrc", LUACHECKRC.format(excludes=excludes))
    # keep the dev files out of the release zip players download
    ga = os.path.join(repo, ".gitattributes")
    if os.path.exists(ga):
        text = open(ga, encoding="utf-8").read()
        if "export-ignore" in text:
            add = [line for line in ("/.luacheckrc export-ignore", "/.deadexports-allow export-ignore")
                   if line.split()[0] not in text]
            if add:
                write(".gitattributes", text.rstrip("\n") + "\n" + "\n".join(add) + "\n")
    kit = os.path.join(HERE, "kit")
    if cfg.get("kit") and os.path.isdir(kit):
        names = sorted(f for f in os.listdir(kit) if f.endswith(".lua"))
        for f in names:
            write(os.path.join(cfg["kit"], f), open(os.path.join(kit, f), encoding="utf-8").read())
        # the kit loads before everything else: listed first in each .toc
        folder = os.path.join(repo, cfg["kit"])
        for toc in sorted(t for t in os.listdir(folder) if t.endswith(".toc")):
            path = os.path.join(folder, toc)
            raw = open(path, encoding="utf-8", newline="").read()
            nl = "\r\n" if "\r\n" in raw else "\n"
            lines = raw.split(nl)
            have = {l.strip() for l in lines}
            missing = [f for f in names if f not in have]
            if missing:
                first = next(i for i, l in enumerate(lines) if l.strip() and not l.startswith("#"))
                lines[first:first] = missing
                write(os.path.relpath(path, repo), nl.join(lines))
    print(f"{name}: " + (", ".join(changed) if changed else "up to date"))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    only = set(sys.argv[2:])
    for name, cfg in REPOS.items():
        if not only or name in only:
            sync(sys.argv[1], name, cfg)
