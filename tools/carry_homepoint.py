#!/usr/bin/env python3
"""Copies the HomePoint addon (Rose's controller interface) into StealthCombatUI/HomePoint, for the Controller module.

usage: python3 tools/carry_homepoint.py <HomePoint addon folder>
Each of its files is wrapped in a function, so nothing in it runs unless the Controller module is on.
Change HomePoint in its own folder and run this again; never edit the copies.
"""
import pathlib, re, shutil, sys

src = pathlib.Path(sys.argv[1])
addon = pathlib.Path(__file__).resolve().parent.parent / "StealthCombatUI"
out = addon / "HomePoint"
toc = (src / "HomePoint.toc").read_text(encoding="utf-8")
files = [l.strip() for l in toc.splitlines() if l.strip().endswith(".lua")]
version = re.search(r"## Version:\s*(\S+)", toc).group(1)

shutil.rmtree(out, ignore_errors=True)
out.mkdir()
for d in ("Art", "Sounds", "Fonts"):
    shutil.copytree(src / d, out / d)
for f in files:
    body = (src / f).read_text(encoding="utf-8").rstrip("\n")
    (out / f).write_text(
        f"-- Generated from HomePoint {version} by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.\n"
        "-- luacheck: ignore\n"
        "local _, StealthUI = ...\n"
        "table.insert(StealthUI.homePointFiles, function(...)\n"
        f"{body}\nend)\n", encoding="utf-8")

lines = "Controller.lua\r\n" + "".join(f"HomePoint/{f}\r\n" for f in files)
for t in addon.glob("*.toc"):
    s = t.read_bytes().decode("utf-8").replace("\r\n", "\n").replace("\n", "\r\n")
    s = re.sub(r"(Controller\.lua\r\n)?(HomePoint/\w+\.lua\r\n)+", "", s)
    s = s.replace("Wisp.lua\r\n", "Wisp.lua\r\n" + lines, 1)
    if "OptionalDeps: HomePoint" not in s:      # the separate addon, if it's installed, loads first and is used instead
        s = s.replace("## X-Optional: ForeverDB\r\n", "## OptionalDeps: HomePoint\r\n## X-Optional: ForeverDB\r\n", 1)
    t.write_bytes(s.encode("utf-8"))
print(f"HomePoint {version}: {len(files)} files carried")
