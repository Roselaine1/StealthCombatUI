"""Renders the Wardrobe's window art, in the spirit of Final Fantasy XI's menus (original art, made
here in code; nothing taken from the game):

  ffxi_frame.tga   a window's rim: rounded corners, a thin silver bevel (lit from the top left)
                   with a dark line outside it. 9-sliced by the addon: 16 px corners.
  ffxi_fill.tga    a window's inside: deep blue, lighter at the top, a faint fine grain;
                   see-through a little, like the game's menus. Stretched by the addon.
  ffxi_slot.tga    a gear slot: a dark recessed square with a soft bevel and a thin light rim.
  ffxi_hand.tga    the menu cursor: a white glove pointing right, shaded, outlined.
  ffxi_select.tga  the bar behind the line the cursor is on: a soft blue highlight, fading out.

Run:  python3 -I tools/art/ffxi_wardrobe.py
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Textures")
SS = 4
rng = np.random.default_rng(11)


def save(rgba, name):
    a = np.clip(rgba, 0, 1)
    Image.fromarray((a * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".tga"))
    print(name, a.shape[1], "x", a.shape[0])


def down(img):
    """Supersampled float RGBA (premultiplied) -> final size, un-premultiplied."""
    h, w = img.shape[0] // SS, img.shape[1] // SS
    pre = img.reshape(h, SS, w, SS, 4).mean(axis=(1, 3))
    a = pre[..., 3:4]
    rgb = np.where(a > 1e-4, pre[..., :3] / np.maximum(a, 1e-4), 0)
    return np.concatenate([rgb, a], axis=2)


def rounded(w, h, r, inset=0.0):
    yy, xx = np.mgrid[0:h, 0:w] + 0.5
    x0, y0, x1, y1 = inset, inset, w - inset, h - inset
    dx = np.maximum(np.maximum(x0 + r - xx, xx - (x1 - r)), 0)
    dy = np.maximum(np.maximum(y0 + r - yy, yy - (y1 - r)), 0)
    return (dx * dx + dy * dy <= r * r) & (xx >= x0) & (xx <= x1) & (yy >= y0) & (yy <= y1)


# --- the window's rim (64 x 64; corners 16) ------------------------------------
def frame():
    S = 64 * SS
    outer = rounded(S, S, 9 * SS)
    mid = rounded(S, S, 8 * SS, inset=1 * SS)
    inner = rounded(S, S, 6 * SS, inset=4 * SS)
    yy, xx = np.mgrid[0:S, 0:S] / S
    img = np.zeros((S, S, 4))
    # dark line outside
    ring_dark = outer & ~mid
    img[ring_dark] = [0.02, 0.03, 0.08, 0.9]
    # silver bevel: lit from the top left, darker to the bottom right
    bevel = mid & ~inner
    light = np.clip(1.15 - (xx + yy) * 0.55, 0.45, 1.0)
    silver = np.stack([0.78 * light, 0.80 * light, 0.86 * light], axis=-1)
    # a bright crest down the middle of the bevel
    d = ndimage.distance_transform_edt(bevel) / SS
    crest = np.exp(-((d - 1.4) ** 2) / 0.5)
    silver = np.clip(silver + crest[..., None] * 0.22, 0, 1)
    img[bevel, :3] = silver[bevel]
    img[bevel, 3] = 1.0
    # a thin dark line just inside, where the blue starts
    inner2 = rounded(S, S, 5 * SS, inset=5 * SS)
    line = inner & ~inner2
    img[line] = [0.03, 0.05, 0.16, 0.85]
    pre = img.copy()
    pre[..., :3] *= pre[..., 3:4]
    save(down(pre), "ffxi_frame")


# --- the inside: deep blue, lighter at the top ----------------------------------
def fill():
    w, h = 64, 256
    t = np.linspace(0, 1, h)[:, None] * np.ones((1, w))
    top, bottom = np.array([0.16, 0.24, 0.55]), np.array([0.03, 0.07, 0.24])
    rgb = top * (1 - t[..., None]) ** 1.2 + bottom * (1 - (1 - t[..., None]) ** 1.2)
    grain = ndimage.gaussian_filter(rng.standard_normal((h, w)), 0.6) * 0.012
    rgb = np.clip(rgb + grain[..., None], 0, 1)
    a = np.full((h, w, 1), 0.90)
    save(np.concatenate([rgb, a], axis=2), "ffxi_fill")


# --- a gear slot (64 x 64) --------------------------------------------------------
def slot():
    S = 64 * SS
    yy, xx = np.mgrid[0:S, 0:S] / S
    outer = rounded(S, S, 5 * SS, inset=1 * SS)
    rim = outer & ~rounded(S, S, 4 * SS, inset=3 * SS)
    well = rounded(S, S, 4 * SS, inset=3 * SS)
    img = np.zeros((S, S, 4))
    img[rim] = [0.62, 0.66, 0.78, 1.0]
    # the well: dark navy, a shadow along the top and left (sunken), lighter toward the bottom right
    d = ndimage.distance_transform_edt(well) / SS
    shade = np.clip(0.55 + (xx + yy) * 0.35, 0, 1)
    edge = np.exp(-d / 3.0)
    base = np.array([0.02, 0.04, 0.12])
    col = base[None, None, :] * shade[..., None] + np.array([0.06, 0.09, 0.22]) * (1 - edge[..., None]) * 0.6
    topleft = (xx + yy < 1.0)
    col = np.where((edge[..., None] > 0.35) & topleft[..., None], col * 0.45, col)
    img[well, :3] = col[well]
    img[well, 3] = 0.95
    pre = img.copy()
    pre[..., :3] *= pre[..., 3:4]
    save(down(pre), "ffxi_slot")


# --- the cursor: a white glove pointing right (64 x 64) --------------------------
def hand():
    S = 64 * SS
    m = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(m)
    s = SS
    # cuff (left), palm, the pointing finger, the thumb on top, curled fingers below
    d.rounded_rectangle([4 * s, 22 * s, 16 * s, 46 * s], radius=3 * s, fill=255)          # cuff
    d.rounded_rectangle([14 * s, 22 * s, 36 * s, 46 * s], radius=8 * s, fill=255)         # palm
    d.rounded_rectangle([28 * s, 23 * s, 60 * s, 31 * s], radius=4 * s, fill=255)         # index finger
    d.ellipse([18 * s, 14 * s, 34 * s, 28 * s], fill=255)                                  # thumb
    for i, y in enumerate((30, 36, 42)):                                                    # curled fingers
        d.rounded_rectangle([26 * s, (y - 1) * s, (40 - i * 2) * s, (y + 6) * s], radius=3 * s, fill=255)
    mask = np.asarray(m, np.float64) / 255
    body = mask > 0.5
    outline = ndimage.binary_dilation(body, iterations=int(2.2 * s)) & ~body
    # the lines between fingers and the cuff seam
    seams = np.zeros_like(body)
    for y in (30, 36, 42):
        seams[(y - 1) * s:(y - 1) * s + s, 26 * s:38 * s] = True
    seams[22 * s:46 * s, 15 * s:16 * s] = True
    seams[31 * s:32 * s, 30 * s:58 * s] = True
    yy, xx = np.mgrid[0:S, 0:S] / S
    shade = np.clip(1.05 - yy * 0.35 - xx * 0.08, 0.7, 1.0)
    dist = ndimage.distance_transform_edt(body) / s
    rim = np.clip(dist / 3.0, 0, 1)
    light = shade * (0.82 + 0.18 * rim)
    img = np.zeros((S, S, 4))
    img[body, :3] = np.stack([light, light, light * 1.02], axis=-1)[body]
    img[body, 3] = 1
    img[seams & body, :3] = [0.35, 0.38, 0.48]
    img[outline] = [0.05, 0.05, 0.10, 1]
    pre = img.copy()
    pre[..., :3] *= pre[..., 3:4]
    save(down(pre), "ffxi_hand")


# --- the selected line's highlight (256 x 32) -------------------------------------
def select():
    w, h = 256, 32
    x = np.linspace(0, 1, w)[None, :]
    y = np.linspace(-1, 1, h)[:, None]
    a = (1 - x) ** 1.4 * np.exp(-(y ** 2) * 2.5) * 0.55
    rgb = np.ones((h, w, 3)) * np.array([0.45, 0.62, 1.0])
    save(np.concatenate([rgb, a[..., None]], axis=2), "ffxi_select")


if __name__ == "__main__":
    frame(); fill(); slot(); hand(); select()
