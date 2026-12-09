# Puts Atlas's map of Blackrock Depths under the BRD route: StealthCombatUI/Textures/brd_atlas.tga and
# StealthCombatUI/BRDAtlasData.lua (where a world spot lands on the picture).
#
# The map is Atlas's classic one (CL_BlackrockDepths: "Map: wowguru.com, Addon: Dan Gilbert"), from the
# Atlas Classic WoW module by Dan Gilbert, Lothaer, Arith Hsu and the Atlas Team, released under the GNU
# GPL, version 2 or (at your option) any later version, so it can ship in this GPLv3 addon with credit
# (see CREDITS.md). Atlas asks to be told when its graphics are used: see CREDITS.md.
#
# Atlas pictures aren't to the game's coordinates, so the picture is fitted to the world: the numbers
# on it mark bosses (Atlas's own legend for this map, in its Core/Data-Classic.lua), and the cMaNGOS
# classic-db has where each boss stands. A least-squares fit (rotation, scale, mirror, shift) of those
# pairs places the picture; it comes out about 20 px (of 512) off at the numbers, which is about how
# far Atlas sets a number from its boss.
#
# Usage: python3 tools/questdata/make_brd_atlas.py <Atlas_ClassicWoW folder> <ClassicDB_*.sql.gz>
import gzip, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
from sqlrows import load

atlas, dbfile = sys.argv[1], sys.argv[2]
ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI")

# Atlas's numbers on CL_BlackrockDepths (pixel spots on the 512 px picture) and who they are.
LEGEND = {  # number: (px, py, NPC ID or a world spot)
    "A":  (125, 418, (458.3, 26.5)),   # Entrance (the instance's way in)
    "1":  (248, 366, 9025),            # Lord Roccor
    "2":  (267, 413, 9021),            # Kharan Mighthammer
    "3":  (268, 447, 9020),            # Commander Gor'shak
    "4":  (273, 476, 9023),            # Marshal Windsor
    "5":  (197, 487, 9018),            # High Interrogator Gerstahn
    "6":  (211, 365, (594.0, -188.0)), # Ring of Law (the arena's middle)
    "7":  (240, 390, 9024),            # Monument of Franclorn Forgewright: Pyromancer Loregrain
    "9":  (288, 222, 9056),            # Fineous Darkvire
    "10": (245, 245, 9017),            # The Black Anvil: Lord Incendius
    "11": (48, 318, 9016),             # Bael'Gar
    "13": (126, 332, 9033),            # General Angerforge
    "14": (118, 257, 8983),            # Golem Lord Argelmach
    "16": (232, 200, 9156),            # Ambassador Flamelash
    "20": (385, 52, 9938),             # Magmus
    "21": (452, 52, 9019),             # Emperor Dagran Thaurissan
}

sql = gzip.open(dbfile, "rt", encoding="utf-8", errors="replace").read()
data, cols = load(sql, ["creature"])
ix = {c: i for i, c in enumerate(cols["creature"])}
where = {}
for r in data["creature"]:
    if r[ix["map"]] == 230:
        where.setdefault(r[ix["id"]], (r[ix["position_x"]], r[ix["position_y"]]))

W, P = [], []
for k, (px, py, who) in LEGEND.items():
    w = who if isinstance(who, tuple) else where.get(who)
    if w:
        W.append(w)
        P.append((px, py))
W, P = np.array(W, float), np.array(P, float)

# fit p = s * (x - i y) + t (the world's y runs west, the picture's x runs east: a mirror)
w = W[:, 0] - 1j * W[:, 1]
p = P[:, 0] + 1j * P[:, 1]
A = np.vstack([w, np.ones_like(w)]).T
(s, t), *_ = np.linalg.lstsq(A, p, rcond=None)
err = np.abs(A @ np.array([s, t]) - p)
print("fit: %d points, median %.1f px, worst %.1f px" % (len(p), np.median(err), err.max()))
M = (s.real, s.imag, t.real, s.imag, -s.real, t.imag)  # px = m1 x + m2 y + m3, py = m4 x + m5 y + m6

src = os.path.join(atlas, "Images", "CL_BlackrockDepths.blp")
img = Image.open(src).convert("RGBA")
img.save(os.path.join(ROOT, "Textures", "brd_atlas.tga"))
with open(os.path.join(ROOT, "BRDAtlasData.lua"), "w", encoding="utf-8") as f:
    f.write("-- Made by tools/questdata/make_brd_atlas.py. Don't edit by hand.\n")
    f.write("-- Atlas's map of Blackrock Depths (map: wowguru.com; Atlas by Dan Gilbert and the Atlas Team; GPL v2\n")
    f.write("-- or later, see CREDITS.md) and where a world spot lands on it, in its pixels:\n")
    f.write("-- px = m1*x + m2*y + m3, py = m4*x + m5*y + m6 (fitted to where its numbered bosses stand).\nlocal _, ns = ...\n")
    f.write("ns.BRD_IMAGE_MAPS = ns.BRD_IMAGE_MAPS or {}\n")
    f.write("ns.BRD_IMAGE_MAPS.atlas = { file = \"Interface\\\\AddOns\\\\StealthCombatUI\\\\Textures\\\\brd_atlas\", w = %d, h = %d,\n" % img.size)
    f.write("    m = { %.6f, %.6f, %.3f, %.6f, %.6f, %.3f } }\n" % M)
print("wrote brd_atlas.tga", img.size)
