#!/usr/bin/env python3
"""A painting for an AFK scene (AFKNoir.lua, AFKFrontier.lua) as the game texture, and its spots measured.

The paintings are 1376x768 (Veo fills its 16:9 frame from that shape). The game wants power-of-two
textures, so each is stretched to 2048x1024 and saved as a TGA (or, with --blp, as a DXT1 BLP of a
sixth the size, made the way noir_motion.py makes its backdrops; name it with its .blp in the scene
table then); the addon draws it back at the painting's own shape (the scene's `aspect`), so nothing
looks stretched in the game.

A 16:9 painting (e.g. 2688x1512, what Gemini makes) is first fitted to the 1376x768 shape the way
Veo's video of it is: scaled to 768 tall and 5 pixels copied out at each side, so the painting, its
video and every spot measured on either line up.

  python3 -I tools/scene_still.py frontier_cabin.png --name frontier_cabin --blp

Measuring: every spot in a scene table is a share of the painting, from its top-left (0, 0) to its
bottom-right (1, 1). Read the pixel in any image editor (on the 1376x768 painting) and let this turn
it into the numbers:

  python3 -I tools/scene_still.py frontier_cabin.png --at 618,630 --at 1130,505

Usage needs Python 3 with Pillow.
"""
import argparse
import os
import sys

import numpy as np
from PIL import Image

TEX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "StealthCombatUI", "Textures")


def fit_16_9(img):
    """A 16:9 painting on the 1376x768 shape: 768 tall, 1366 wide, 5 columns copied out each side."""
    small = np.asarray(img.resize((1366, 768), Image.LANCZOS))
    return Image.fromarray(np.pad(small, ((0, 0), (5, 5), (0, 0)), mode="edge"))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("painting")
    ap.add_argument("--name", help="texture name, e.g. frontier_cabin (writes Textures/<name>.tga)")
    ap.add_argument("--at", action="append", default=[], help="x,y in the painting's pixels: printed as 0..1")
    ap.add_argument("--out", default=TEX)
    ap.add_argument("--blp", action="store_true", help="write a DXT1 BLP instead of a TGA")
    ap.add_argument("--fitted", help="also save the painting fitted to 1376x768 here (to measure on)")
    a = ap.parse_args()
    img = Image.open(a.painting).convert("RGB")
    if abs(img.size[0] / img.size[1] - 16 / 9) < 0.01:
        img = fit_16_9(img)
    w, h = img.size
    if abs(w / h - 1376 / 768) > 0.01:
        print("note: %dx%d isn't the 1376x768 shape; set the scene's aspect = %d / %d" % (w, h, w, h))
    if a.fitted:
        img.save(a.fitted)
    for spot in a.at:
        x, y = (float(n) for n in spot.split(","))
        print("%s -> { %.4f, %.4f }" % (spot, x / w, y / h))
    if a.name:
        big = img.resize((2048, 1024), Image.LANCZOS)
        if a.blp:
            sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
            import noir_motion
            path = os.path.join(a.out, a.name + ".blp")
            noir_motion.write_blp(big, path)
        else:
            path = os.path.join(a.out, a.name + ".tga")
            big.convert("RGBA").save(path)
        print("wrote", os.path.normpath(path))


if __name__ == "__main__":
    main()
