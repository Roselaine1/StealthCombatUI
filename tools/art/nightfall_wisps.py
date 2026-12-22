"""Turns Rose's smoke clip into the Nightfall pop-up's curling wisps (Nightfall.lua):

  Textures/nightfall_wisps.tga  1024x1024  32 frames (8x4 cells of 128x256) of one column of
                                           smoke rising and curling, a seamless loop at 12 fps.
                                           White, the smoke's brightness in alpha, so the addon
                                           can draw it dark (blended: shadow) and faintly
                                           violet (added: so it shows at night). The right
                                           side is the same column mirrored, a little out of step.

The clip (smoke on pure black, two columns rising from the bottom) isn't in the repo: give its
path. Only its left column is used, from its steady part (after the smoke has formed). The loop
is cut where its end best matches its start, and its last 8 frames are blended into the frames
just before its start, so it plays round without a jump (the same idea as tools/noir_motion.py).
The bottom (where the clip's smoke comes up as a solid stem) and every edge fade to nothing,
with a 2 px fully clear border per cell.

Run:  python3 tools/art/nightfall_wisps.py smoke.mp4   (needs numpy, Pillow and ffmpeg)
"""
import os, subprocess, sys
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Textures")
CW, CH, COLS, ROWS = 128, 256, 8, 4
N = COLS * ROWS           # frames in the loop
STEP = 2                  # 24 fps clip -> 12 fps loop
FADE = 8                  # frames blended across the seam
REGION = (80, 0, 480, 720)  # the left column, in 1280x720 pixels
STEADY = 3.5              # seconds: the smoke has formed by then


def frames(video):
    """The clip's frames, grey, at 1280x720."""
    cmd = ["ffmpeg", "-v", "error", "-i", video, "-vf", "scale=1280:720,format=gray", "-f", "rawvideo", "-"]
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.uint8).reshape(-1, 720, 1280)


def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    clip = frames(sys.argv[1])
    x0, y0, x1, y1 = REGION
    cells = [np.asarray(Image.fromarray(f[y0:y1, x0:x1]).resize((CW, CH), Image.LANCZOS), np.float32) for f in clip]
    first = int(STEADY * 24) + STEP * FADE
    last = len(cells) - 1 - STEP * N
    if last < first:
        sys.exit("the clip is too short for a %d-frame loop after %.1f s" % (N, STEADY))
    # the start whose loop end flows best back into it
    seam = {s: np.abs(cells[s + STEP * N] - cells[s]).mean() for s in range(first, last + 1)}
    s = min(seam, key=seam.get)
    loop = [cells[s + STEP * i].copy() for i in range(N)]
    for i in range(N - FADE, N):  # the end blended into what comes just before the start
        w = (i - (N - FADE) + 1) / (FADE + 1)
        loop[i] = loop[i] * (1 - w) + cells[s + STEP * (i - N)] * w
    # brightness -> alpha: black is clear; the solid stem at the bottom and every edge fade away
    v = (np.arange(CH) + 0.5) / CH          # 0 top .. 1 bottom
    u = (np.arange(CW) + 0.5) / CW
    fade = (sstep(0.0, 0.45, v) ** 1.5 * (1 - sstep(0.52, 0.80, v)))[:, None] * \
        (sstep(0.0, 0.30, u) * (1 - sstep(0.70, 1.0, u)))[None, :]   # (thinning out well before the top)
    atlas = np.zeros((CH * ROWS, CW * COLS), np.float32)
    for i, f in enumerate(loop):
        a = np.clip((f - 6) / 100.0, 0, 1) ** 0.9 * fade
        a[:2, :] = a[-2:, :] = 0
        a[:, :2] = a[:, -2:] = 0
        cx, cy = i % COLS, i // COLS
        atlas[cy * CH:(cy + 1) * CH, cx * CW:(cx + 1) * CW] = a
    img = np.dstack([np.full(atlas.shape + (3,), 255, np.uint8), (atlas * 255 + 0.5).astype(np.uint8)])
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, "nightfall_wisps.tga"), compression=None)
    print("nightfall_wisps.tga: %d frames from %.2f s (seam difference %.2f)" % (N, s / 24, seam[s]))


if __name__ == "__main__":
    main()
