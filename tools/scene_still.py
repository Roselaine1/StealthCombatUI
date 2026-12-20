#!/usr/bin/env python3
"""A painting for an AFK scene (AFKNoir.lua, AFKFrontier.lua) as the game texture, and its spots measured.

The paintings are 1376x768 (Veo fills its 16:9 frame from that shape). The game wants power-of-two
textures, so each is stretched to 2048x1024 and saved as a TGA; the addon draws it back at the
painting's own shape (the scene's `aspect`), so nothing looks stretched in the game.

  python3 -I tools/scene_still.py frontier_cabin.png --name frontier_cabin

Measuring: every spot in a scene table is a share of the painting, from its top-left (0, 0) to its
bottom-right (1, 1). Read the pixel in any image editor (on the 1376x768 painting) and let this turn
it into the numbers:

  python3 -I tools/scene_still.py frontier_cabin.png --at 618,630 --at 1130,505

Usage needs Python 3 with Pillow.
"""
import argparse
import os

from PIL import Image

TEX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "StealthCombatUI", "Textures")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("painting")
    ap.add_argument("--name", help="texture name, e.g. frontier_cabin (writes Textures/<name>.tga)")
    ap.add_argument("--at", action="append", default=[], help="x,y in the painting's pixels: printed as 0..1")
    ap.add_argument("--out", default=TEX)
    a = ap.parse_args()
    img = Image.open(a.painting)
    w, h = img.size
    if abs(w / h - 1376 / 768) > 0.01:
        print("note: %dx%d isn't the 1376x768 shape; set the scene's aspect = %d / %d" % (w, h, w, h))
    for spot in a.at:
        x, y = (float(n) for n in spot.split(","))
        print("%s -> { %.4f, %.4f }" % (spot, x / w, y / h))
    if a.name:
        path = os.path.join(a.out, a.name + ".tga")
        img.convert("RGBA").resize((2048, 1024), Image.LANCZOS).save(path)
        print("wrote", os.path.normpath(path))


if __name__ == "__main__":
    main()
