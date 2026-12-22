"""Draws the Nightfall pop-up's shadow mist for StealthCombatUI (Nightfall.lua), from scratch:

  Textures/nightfall_mist.tga  512x512  a flipbook of 16 frames (4x4 cells of 128x128): one soft
                                        puff of curling smoke, its wisps turning over and over.
                                        White, the density in alpha (the addon tints it: near-black
                                        violet blended, violet and fel green added). Seamless in
                                        time: frame 16 leads back into frame 1, so the addon can
                                        crossfade frames round and round without a step.

The smoke is domain-warped fractal noise (fbm warped by fbm), whose sample points travel round
circles as the frames go by: after one turn every point is back where it began, so it loops.
Each puff fades to nothing by 58% of the way from its cell's middle to its edge (and every cell
keeps a 2 px fully clear border). The addon turns a puff in texture space: it samples a square
turned round the cell's middle whose corners sit on the cell's edge, so it never reads outside
the cell, and that square's inner circle (71% of the way out) holds the whole puff. So no edge,
seam or piece of a neighbour can show however the addon scales, turns or overlaps them.

Run:  python3 tools/art/nightfall_art.py   (needs numpy and Pillow)
Then: python3 tools/art/preview_nightfall.py  to see it moving as the addon lays it out.
"""
import os
import numpy as np
from PIL import Image, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Textures")
CELL, GRID = 128, 4
FRAMES = GRID * GRID
SS = 2
LATTICE = 256
rng = np.random.default_rng(1794)
TABLES = [rng.random((LATTICE, LATTICE)).astype(np.float32) for _ in range(8)]


def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def vnoise(x, y, table):
    """Smooth value noise, 0..1, at any point (the lattice wraps far away)."""
    x0, y0 = np.floor(x), np.floor(y)
    tx, ty = x - x0, y - y0
    tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
    xi, yi = x0.astype(int) % LATTICE, y0.astype(int) % LATTICE
    xj, yj = (xi + 1) % LATTICE, (yi + 1) % LATTICE
    a = table[yi, xi] * (1 - tx) + table[yi, xj] * tx
    b = table[yj, xi] * (1 - tx) + table[yj, xj] * tx
    return a * (1 - ty) + b * ty


def fbm(x, y, seed, octaves=5):
    total, amp, norm = np.zeros_like(x), 1.0, 0.0
    for o in range(octaves):
        f = 2.0 ** o
        total += vnoise(x * f + 17.3 * o, y * f - 9.1 * o, TABLES[(seed + o) % len(TABLES)]) * amp
        norm += amp
        amp *= 0.5
    return total / norm


def frame(k):
    n = CELL * SS
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    x = (x + 0.5) / n * 2 - 1
    y = 1 - (y + 0.5) / n * 2
    th = 2 * np.pi * k / FRAMES
    # sample points travel round circles (one turn, and twice round for the finer warp): seamless
    px, py = x * 2.6, y * 2.6
    qx = fbm(px + 0.55 * np.cos(th), py + 0.55 * np.sin(th), 0)
    qy = fbm(px + 5.2 + 0.55 * np.cos(th + 2.1), py + 1.3 + 0.55 * np.sin(th + 2.1), 3)
    rx = fbm(px + 2.6 * qx + 1.7 + 0.3 * np.cos(2 * th), py + 2.6 * qy + 9.2 + 0.3 * np.sin(2 * th), 5)
    d = fbm(px + 3.2 * rx, py + 3.2 * rx * 0.8 - 0.6 * qy, 1)
    wisps = np.clip((d - 0.36) * 2.4, 0, 1) ** 1.25
    # a soft puff: dense in the middle, wisps reaching out, nothing near the edge
    r = np.hypot(x, y * 1.05)
    warp_r = r + (qx - 0.5) * 0.42 + (rx - 0.5) * 0.24
    mask = np.exp(-(warp_r / 0.29) ** 2) * (1 - sstep(0.40, 0.58, r))
    a = np.clip(wisps * mask * 1.5 + mask * 0.12, 0, 1)
    a = a.reshape(CELL, SS, CELL, SS).mean(axis=(1, 3))
    a = np.asarray(Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255
    a[:2, :] = a[-2:, :] = 0  # the 2 px clear border
    a[:, :2] = a[:, -2:] = 0
    return a


def main():
    atlas = np.zeros((CELL * GRID, CELL * GRID), np.float32)
    for k in range(FRAMES):
        cx, cy = k % GRID, k // GRID
        atlas[cy * CELL:(cy + 1) * CELL, cx * CELL:(cx + 1) * CELL] = frame(k)
    img = np.dstack([np.full(atlas.shape + (3,), 255, np.uint8), (np.clip(atlas, 0, 1) * 255).astype(np.uint8)])
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, "nightfall_mist.tga"), compression=None)
    print("nightfall_mist.tga written (%dx%d, %d frames)" % (CELL * GRID, CELL * GRID, FRAMES))


if __name__ == "__main__":
    main()
