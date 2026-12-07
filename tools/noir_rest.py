"""Makes a noir scene's resting still: her, at rest, laid over her own video so she only smokes now
and then instead of every loop (AFKNoir.lua, a motion's `rest`).

  python3 -I tools/noir_rest.py --name noir_street_motion --frames 168 --rest 5 --region 0.0039,0,0.9961,1

It reads the scene's own video frames (Textures/<name>_<n>.blp, one frame each, cell 3641 x 2048),
finds everything that moves when she draws on the cigarette and breathes the smoke out (her head,
arm, dress and the smoke, compared with resting frame --rest; the rain is too fine to count, and
the ground's splashes are left out), and cuts that area out of the resting frame with soft edges:

  Textures/<name>_rest.tga   the still, top left on its canvas, its alpha the soft-edged area

and prints the Lua for the motion's `rest`. The frames are Rose's own, so the still is too (kept
out of the download by the same Textures/noir_*_motion_* rule).
"""
import argparse, os
import numpy as np
from PIL import Image
from scipy import ndimage

TEX = os.path.join(os.path.dirname(__file__), "..", "StealthCombatUI", "Textures")
CELL_W, CELL_H = 3641, 2048
SMALL_W, SMALL_H = 455, 256


def frame(name, i):
    return Image.open(os.path.join(TEX, "%s_%d.blp" % (name, i + 1))).convert("RGB").crop((0, 0, CELL_W, CELL_H))


def pow2(n):
    p = 1
    while p < n:
        p *= 2
    return p


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--name", required=True)
    ap.add_argument("--frames", type=int, required=True)
    ap.add_argument("--rest", type=int, required=True, help="the resting frame (from 0)")
    ap.add_argument("--region", required=True, help="the motion part's region in the painting: l,t,r,b")
    ap.add_argument("--ground", type=float, default=0.86, help="below this (a fraction of the height) is ground")
    a = ap.parse_args()
    region = [float(v) for v in a.region.split(",")]

    small = np.array([np.asarray(frame(a.name, i).convert("L").resize((SMALL_W, SMALL_H), Image.BOX), np.float32)
                      for i in range(a.frames)])
    lp = np.array([ndimage.gaussian_filter(f, 2.5) for f in small])            # the rain blurs away
    moves = np.percentile(np.abs(lp - lp[a.rest]), 90, axis=0) > 4
    yy, xx = np.mgrid[0:SMALL_H, 0:SMALL_W]
    moves &= yy < a.ground * SMALL_H
    moves = ndimage.binary_closing(moves, iterations=6)
    lab, n = ndimage.label(moves)
    sizes = ndimage.sum(moves, lab, range(1, n + 1))
    area = lab == (np.argmax(sizes) + 1)        # her and her smoke: the biggest thing that moves
    area = ndimage.binary_fill_holes(area)
    # whole rows of her: nothing of her left moving in a gap between two still parts
    for y in range(SMALL_H):
        xs = np.nonzero(area[y])[0]
        if len(xs):
            area[y, xs.min():xs.max() + 1] = True
    area = ndimage.binary_dilation(area, iterations=5)
    soft = np.clip(ndimage.gaussian_filter(area.astype(np.float32), 3.0) * 1.6 - 0.3, 0, 1)

    ys, xs = np.nonzero(soft > 0.002)
    sx = CELL_W / SMALL_W
    sy = CELL_H / SMALL_H
    x0, x1 = int(xs.min() * sx), min(CELL_W, int((xs.max() + 1) * sx))
    y0, y1 = int(ys.min() * sy), min(CELL_H, int((ys.max() + 1) * sy))
    alpha = Image.fromarray((soft * 255).astype(np.uint8)).resize((CELL_W, CELL_H), Image.BICUBIC).crop((x0, y0, x1, y1))
    still = frame(a.name, a.rest).crop((x0, y0, x1, y1))
    w, h = still.size
    cw, ch = pow2(w), pow2(h)
    canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    canvas.paste(Image.merge("RGBA", (*still.split(), alpha)), (0, 0))
    canvas.save(os.path.join(TEX, a.name + "_rest.tga"))

    l, t, r, b = region
    u0, u1 = l + (r - l) * x0 / CELL_W, l + (r - l) * x1 / CELL_W
    v0, v1 = t + (b - t) * y0 / CELL_H, t + (b - t) * y1 / CELL_H
    print("%s_rest.tga: %d x %d on %d x %d" % (a.name, w, h, cw, ch))
    print('rest = { file = "%s_rest", frame = %d, region = { %.4f, %.4f, %.4f, %.4f }, coords = { 0, %.5f, 0, %.5f } },'
          % (a.name, a.rest, u0, v0, u1, v1, w / cw, h / ch))


if __name__ == "__main__":
    main()
