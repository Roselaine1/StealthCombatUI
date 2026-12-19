#!/usr/bin/env python3
"""Draws the shadow footprint for StealthCombatUI's Footprints module, in code.

  Textures/footprint.tga       a left boot print, toe up, white with soft edges (tinted in game)
  Textures/footprint_glow.tga  the same print blurred wide, drawn additively for the glow

The right foot is the same texture mirrored. Drawn at 4x and scaled down for smooth edges.
Run:  python3 tools/art/footprint.py   (needs numpy and Pillow)
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Textures")
W, H, SS = 128, 256, 4


def width(y):
    """The sole's width at height y (texture pixels, toe at the top), and its centre line."""
    if y < 14 or y > 158:
        return 0, 0
    if y < 74:   # toe round to the ball of the foot, widest at 74
        w = 66 * np.sqrt(max(0.0, 1 - ((y - 74) / 60) ** 2))
    else:        # ball down to the narrow waist at the instep
        t = (y - 74) / 84
        w = 66 - 30 * (3 * t * t - 2 * t * t * t)
    centre = 62 - 0.06 * (y - 90)   # a left foot leans a little, its big toe on the inside (right)
    return w, centre


def boot_print():
    img = Image.new("L", (W * SS, H * SS), 0)
    d = ImageDraw.Draw(img)
    s = SS
    ys = np.linspace(14, 158, 200)
    left, right = [], []
    for y in ys:
        w, c = width(y)
        left.append(((c - w / 2) * s, y * s))
        right.append(((c + w / 2) * s, y * s))
    d.polygon(left + right[::-1], fill=255)
    d.ellipse([36 * s, 172 * s, 88 * s, 240 * s], fill=255)        # the heel
    a = np.asarray(img, dtype=np.float32) / 255.0
    # tread: rows of lugs, faintly darker grooves between, so it reads as a boot, not a blob
    yy = np.arange(H * SS)[:, None] / SS
    xx = np.arange(W * SS)[None, :] / SS
    groove = (np.abs(((yy + 3 * np.sin(xx * 0.2)) % 13) - 6.5) < 1.3)
    a = a * np.where(groove, 0.72, 1.0)
    img = Image.fromarray((a * 255).astype(np.uint8)).resize((W, H), Image.LANCZOS)
    return img.filter(ImageFilter.GaussianBlur(1.0))


def save(alpha, name):
    rgba = Image.merge("RGBA", [Image.new("L", alpha.size, 255)] * 3 + [alpha])
    rgba.save(os.path.join(OUT, name))


if __name__ == "__main__":
    a = boot_print()
    save(a, "footprint.tga")
    glow = a.filter(ImageFilter.GaussianBlur(10))
    g = np.asarray(glow, dtype=np.float32)
    g = np.clip(g / max(1.0, g.max()) * 255 * 0.9, 0, 255).astype(np.uint8)
    save(Image.fromarray(g), "footprint_glow.tga")
    print("wrote footprint.tga and footprint_glow.tga")
