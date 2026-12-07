"""Turns Rose's own kill-cam pictures into the addon's textures (KillCam.lua, her look).

  python3 -I tools/art/own_assets.py VIEWER.png SLASH.png STAMP.png

  VIEWER: her 1940s film viewer, straight on, on flat chroma-key green with a green screen.
          The green is keyed out (background and glass), the green spill on the edges taken off.
  SLASH:  her red ink slash on plain white paper; the paper becomes see-through.
  STAMP:  her red CASE CLOSED stamp on plain white paper; same.

Writes into StealthCombatUI/Textures:
  killcam_viewer.tga  the viewer, its glass cut out (512 wide, on a 512 x 512 canvas)
  killcam_glass.tga   the glass's own shading: darker towards the curved edges, a soft glare
  killcam_slash_ink.tga (512 x 128) and killcam_stamp_ink.tga (512 x 256), each in its canvas's middle
and prints the numbers KillCam.lua's LOOKS.own needs (the viewer's size and where its screen is).

These are Rose's own, so they're kept out of the download (StealthCombatUI/.gitattributes); the
download uses the rendered look from render_assets.py instead.
"""
import os, sys
import numpy as np
from PIL import Image
from scipy import ndimage

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Textures")
VIEW_W = 512           # texture pixels across the viewer
UI_W = 200             # the viewer's width on screen, in UI units


def load(path):
    return np.asarray(Image.open(path).convert("RGB")).astype(np.float64) / 255.0


def crop_box(alpha, pad, level=0.02):
    ys, xs = np.nonzero(alpha > level)
    y0, y1 = max(0, ys.min() - pad), min(alpha.shape[0], ys.max() + 1 + pad)
    x0, x1 = max(0, xs.min() - pad), min(alpha.shape[1], xs.max() + 1 + pad)
    return y0, y1, x0, x1


def resize_rgba(col, alpha, w, h):
    """Resize with the colour premultiplied, so see-through edges don't bleed dark or green."""
    pre = np.dstack([col * alpha[..., None], alpha])
    chans = [Image.fromarray((pre[..., i] * 255).astype(np.float32), "F").resize((w, h), Image.LANCZOS)
             for i in range(4)]
    out = np.dstack([np.asarray(c) / 255 for c in chans])
    a = np.clip(out[..., 3], 0, 1)
    rgb = np.where(a[..., None] > 1e-4, out[..., :3] / np.maximum(a[..., None], 1e-4), 0)
    return np.clip(rgb, 0, 1), a


def save(col, alpha, name, canvas, centre=False):
    """Top-left on the canvas, or in its middle (so the whole texture can be shown and turned)."""
    h, w = alpha.shape
    c = np.zeros((canvas[1], canvas[0], 4))
    y, x = ((canvas[1] - h) // 2, (canvas[0] - w) // 2) if centre else (0, 0)
    c[y:y + h, x:x + w, :3] = col
    c[y:y + h, x:x + w, 3] = alpha
    Image.fromarray((np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".tga"))


def viewer(path):
    im = load(path)
    r, g, b = im[..., 0], im[..., 1], im[..., 2]
    green = g - np.maximum(r, b)
    alpha = np.clip(1 - (green - 0.06) / (0.22 - 0.06), 0, 1)
    # take the green spill off whatever stays: green no brighter than the brighter of red and blue
    g2 = np.minimum(g, np.maximum(r, b) + 0.01)
    col = np.dstack([r, g2, b])
    # only the viewer itself: anything else that isn't green (the image tool's little mark in a
    # corner) goes
    lab, n = ndimage.label(alpha > 0.5)
    biggest = np.argmax(np.bincount(lab.ravel())[1:]) + 1
    keep = ndimage.binary_dilation(ndimage.binary_fill_holes(lab == biggest), iterations=4)
    alpha = alpha * keep
    y0, y1, x0, x1 = crop_box(alpha, 4)
    col, alpha = col[y0:y1, x0:x1], alpha[y0:y1, x0:x1]
    h = int(round(VIEW_W * alpha.shape[0] / alpha.shape[1]))
    col, alpha = resize_rgba(col, alpha, VIEW_W, h)
    # the glass: the see-through part that doesn't reach the picture's edges
    clear = alpha < 0.5
    lab, n = ndimage.label(clear)
    edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
    sizes = [(np.sum(lab == k), k) for k in range(1, n + 1) if k not in edge]
    hole = lab == max(sizes)[1]
    ys, xs = np.nonzero(hole)
    save(col, alpha, "killcam_viewer", (512, 512))
    # the glass's shading, the size of the hole's box
    hy0, hy1, hx0, hx1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    inside = hole[hy0:hy1, hx0:hx1]
    grow = ndimage.binary_dilation(inside, iterations=3)      # tuck under the chrome ring
    d = ndimage.distance_transform_edt(grow)
    m = min(inside.shape)
    dark = (1 - np.clip(d / (0.22 * m), 0, 1)) ** 2 * 0.7    # the curved glass darkens at its edges
    yy, xx = np.mgrid[0:inside.shape[0], 0:inside.shape[1]]
    u = (xx / inside.shape[1] - 0.30) / 0.42
    v = (yy / inside.shape[0] - 0.24) / 0.26
    glare = np.exp(-(u * u + v * v) * 2.2) * 0.16               # a soft lamp glare, upper left
    a = np.clip(dark + glare, 0, 1) * grow
    # black where it darkens, white where it glares, blended smoothly between
    gl_col = (glare / np.maximum(dark + glare, 1e-6))[..., None] * np.ones(3)
    gw, gh = inside.shape[1], inside.shape[0]
    save(gl_col, a, "killcam_glass", (pow2(gw), pow2(gh)))
    scale = UI_W / VIEW_W
    print("viewer: %d x %d texels on 512 x 512 -> %.1f x %.1f UI" % (VIEW_W, h, UI_W, h * scale))
    print("  screen box (texels) x %d..%d, y %d..%d -> UI left %.1f top %.1f w %.1f h %.1f"
          % (hx0, hx1, hy0, hy1, hx0 * scale, hy0 * scale, gw * scale, gh * scale))
    print("  glass texture %d x %d on %d x %d" % (gw, gh, pow2(gw), pow2(gh)))
    return h


def pow2(n):
    p = 1
    while p < n:
        p *= 2
    return p


def ink(path, name, canvas):
    """Red ink on white paper -> the ink alone: how much darker than the paper a pixel is is its
    alpha, and its colour is what the ink must be to look like that over the paper."""
    im = load(path)
    lo = im.min(axis=2)
    # the paper's own brightness, from the bright pixels around (ink left out)
    paper = np.where(lo > 0.85, im.mean(axis=2), np.nan)
    big = ndimage.uniform_filter(np.nan_to_num(paper, nan=0.0), 61)
    cnt = ndimage.uniform_filter((~np.isnan(paper)).astype(float), 61)
    paper = np.clip(np.where(cnt > 0.01, big / np.maximum(cnt, 1e-6), 0.95), 0.8, 1.0)
    alpha = np.clip((paper - lo) / paper, 0, 1)
    alpha = np.clip((alpha - 0.04) / 0.96, 0, 1)                # the paper's grain: gone
    col = np.clip((im - paper[..., None] * (1 - alpha[..., None])) / np.maximum(alpha[..., None], 1e-3), 0, 1)
    # the box around the ink itself (the image tool's faint mark in a corner left outside it)
    y0, y1, x0, x1 = crop_box(alpha, 6, level=0.3)
    col, alpha = col[y0:y1, x0:x1], alpha[y0:y1, x0:x1]
    # as big as fits in the canvas, in its middle
    w = min(canvas[0], int(canvas[1] * alpha.shape[1] / alpha.shape[0]))
    h = int(round(w * alpha.shape[0] / alpha.shape[1]))
    col, alpha = resize_rgba(col, alpha, w, h)
    save(col, alpha, name, canvas, centre=True)
    print("%s: %d x %d texels in the middle of %d x %d" % (name, w, h, canvas[0], canvas[1]))


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    viewer(sys.argv[1])
    ink(sys.argv[2], "killcam_slash_ink", (512, 128))
    ink(sys.argv[3], "killcam_stamp_ink", (512, 256))
