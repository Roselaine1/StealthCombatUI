#!/usr/bin/env python3
"""Renders the lockpicking tumblers' and the kill-cam's art for StealthCombatUI, in code.

Metal is shaded like a small 3D render: each part is a height map (bevels, cylinders, holes),
lit by one key light from the upper left with a soft fill, with specular highlights and
brushed grain. Everything is drawn at 4x and scaled down for smooth edges, at twice its size
on screen so it stays sharp on a 4K screen.

  Textures/lock_plate.tga     the lock's dark backing plate
  Textures/lock_housing.tga   the steel housing, with its five pin chambers
  Textures/lock_plug.tga      the brass plug, with its keyway and the chambers' lower ends
  Textures/lock_keypin.tga    a brass key pin (pointed tip at the bottom)
  Textures/lock_driver.tga    a steel driver pin
  Textures/lock_spring.tga    a coil spring
  Textures/killcam_frame.tga  the kill-cam window's gunmetal bezel (clear in the middle)
  Textures/killcam_slash.tga  a red brush-stroke slash
  Textures/killcam_stamp.tga  a red CASE CLOSED rubber stamp

Run:  python3 tools/art/render_assets.py   (needs numpy, scipy and Pillow)
The sizes and positions here match Tumblers.lua and KillCam.lua.
"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy import ndimage

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Textures")
ANTON = "/usr/share/fonts/truetype/google-fonts/ofl/anton/Anton-Regular.ttf"
SS = 4          # supersampling
UI2PX = 2       # texture pixels per screen unit
rng = np.random.default_rng(1804)

LIGHT = np.array([-0.45, 0.55, 0.70]); LIGHT /= np.linalg.norm(LIGHT)
HALF = LIGHT + np.array([0, 0, 1.0]); HALF /= np.linalg.norm(HALF)


# === SHADING ===================================================================

def normals(h, strength):
    gy, gx = np.gradient(h * strength)
    n = np.dstack([-gx, gy, np.ones_like(h)])  # image y runs down: flip it so +y is up
    return n / np.linalg.norm(n, axis=2, keepdims=True)


def shade(h, albedo, strength=6.0, spec=0.55, shine=48, ambient=0.32, ao=None):
    n = normals(h, strength)
    diff = np.clip(n @ LIGHT, 0, 1)
    fill = np.clip(n @ np.array([0.5, -0.3, 0.8]) / 1.0, 0, 1) * 0.18
    sp = np.clip(n @ HALF, 0, 1) ** shine * spec
    col = albedo * (ambient + 0.78 * diff[..., None] + fill[..., None]) + sp[..., None]
    if ao is not None:
        col *= ao[..., None]
    return np.clip(col, 0, 1)


def brushed(shape, along="x", amount=0.06):
    noise = rng.standard_normal(shape)
    sig = (0.6, 40) if along == "x" else (40, 0.6)
    n = ndimage.gaussian_filter(noise, sig)
    n /= np.abs(n).max() + 1e-9
    return 1 + n * amount


def bevel(mask, width):
    d = ndimage.distance_transform_edt(mask)
    t = np.clip(d / width, 0, 1)
    return t * t * (3 - 2 * t)


def occlusion(mask, radius):
    """Soft darkening near the edges of what's open (holes, slots)."""
    return 1 - 0.55 * ndimage.gaussian_filter((~mask).astype(float), radius) * mask


def save(rgba, name, size=None, canvas=None):
    """rgba: float HxWx4 at SS x final; scaled down, placed top-left on a canvas if given."""
    img = Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    w, h = img.size
    img = img.resize((w // SS, h // SS), Image.LANCZOS)
    if canvas:
        c = Image.new("RGBA", canvas, (0, 0, 0, 0))
        c.paste(img, (0, 0))
        img = c
    img.save(os.path.join(OUT, name + ".tga"))
    return img.size if not canvas else (w // SS, h // SS)


def rounded(xx, yy, w, h, r):
    """A w x h rectangle with corners rounded to radius r (each corner measured from its own centre)."""
    dx = np.maximum(np.maximum(r - xx, xx - (w - 1 - r)), 0)
    dy = np.maximum(np.maximum(r - yy, yy - (h - 1 - r)), 0)
    return dx * dx + dy * dy <= r * r


def rgba(col, alpha):
    return np.dstack([col, alpha])


# === THE LOCK =================================================================
# Screen layout (Tumblers.lua): the lock is 230 x 92; housing x 10..220, y 40..84 from the
# bottom; plug x 10..220, y 10..40; keyway y 16..22, x 20..210; pin chambers 18 wide centred
# at x 55, 85, 115, 145, 175, from y 22 up to 4 under the housing's top.

LW, LH = 230, 92
K = UI2PX * SS                      # supersampled pixels per screen unit
CHAMBERS = [55, 85, 115, 145, 175]
CH_W = 18


def plate():
    w, h = LW * K, LH * K
    yy, xx = np.mgrid[0:h, 0:w]
    m = rounded(xx, yy, w, h, 6 * K)  # rounded corners
    height = bevel(m, 3 * K) * 0.6 + ndimage.gaussian_filter(rng.standard_normal((h, w)), 2) * 0.004
    # four rivets
    for cx, cy in ((7, 7), (LW - 7, 7), (7, LH - 7), (LW - 7, LH - 7)):
        d = np.sqrt((xx - cx * K) ** 2 + (yy - cy * K) ** 2) / (2.4 * K)
        height += np.where(d < 1, np.sqrt(np.clip(1 - d * d, 0, 1)) * 0.5, 0)
    alb = np.dstack([np.full((h, w), 0.075), np.full((h, w), 0.078), np.full((h, w), 0.088)]) * brushed((h, w))[..., None]
    col = shade(height, alb, strength=5, spec=0.25, shine=30, ambient=0.6)
    return save(rgba(col, m * 0.93), "lock_plate", canvas=(512, 256))


def housing():
    w, h = 210 * K, 44 * K
    yy, xx = np.mgrid[0:h, 0:w]
    body = np.ones((h, w), bool)
    holes = np.zeros((h, w), bool)
    for cx in CHAMBERS:
        x0, x1 = (cx - 10 - CH_W / 2) * K, (cx - 10 + CH_W / 2) * K
        holes |= (xx >= x0) & (xx < x1) & (yy >= 4 * K)
    solid = body & ~holes
    height = bevel(solid, 2.2 * K) * 0.8 + bevel(body, 3 * K) * 0.2
    alb = np.dstack([np.full((h, w), 0.56), np.full((h, w), 0.58), np.full((h, w), 0.62)]) * brushed((h, w))[..., None]
    col = shade(height, alb, strength=7, spec=0.7, shine=60, ao=occlusion(solid, 2.5 * K))
    # inside the chambers: dark, lit a little on the far wall
    inside = np.dstack([np.full((h, w), 0.05), np.full((h, w), 0.05), np.full((h, w), 0.06)])
    for cx in CHAMBERS:
        x0 = (cx - 10 - CH_W / 2) * K
        t = np.clip((xx - x0) / (CH_W * K), 0, 1)
        inside += (holes & (t > 0.55))[..., None] * (0.05 * (t - 0.55))[..., None]
    col = np.where(holes[..., None], inside, col)
    return save(rgba(col, np.ones((h, w))), "lock_housing", canvas=(512, 128))


def plug():
    w, h = 210 * K, 30 * K
    yy, xx = np.mgrid[0:h, 0:w]
    v = (yy + 0.5) / h * 2 - 1                    # -1 top .. 1 bottom: a cylinder seen side-on
    height = np.sqrt(np.clip(1 - v * v, 0, 1)) * 1.0
    keyway = (xx >= 10 * K) & (xx < 200 * K) & (yy >= (30 - 12) * K) & (yy < (30 - 6) * K)
    holes = np.zeros((h, w), bool)
    for cx in CHAMBERS:
        x0, x1 = (cx - 10 - CH_W / 2) * K, (cx - 10 + CH_W / 2) * K
        holes |= (xx >= x0) & (xx < x1) & (yy < (40 - 22) * K)
    solid = ~(keyway | holes)
    height = height * (0.6 + 0.4 * bevel(solid, 1.5 * K))
    alb = np.dstack([np.full((h, w), 0.80), np.full((h, w), 0.62), np.full((h, w), 0.30)]) * brushed((h, w))[..., None]
    col = shade(height, alb, strength=9, spec=0.85, shine=70, ambient=0.28, ao=occlusion(solid, 2 * K))
    dark = np.dstack([np.full((h, w), 0.045), np.full((h, w), 0.04), np.full((h, w), 0.035)])
    col = np.where((keyway | holes)[..., None], dark, col)
    return save(rgba(col, np.ones((h, w))), "lock_plug", canvas=(512, 64))


def pin(name, length, albedo, tip):
    """A pin standing up: a cylinder across its width, rounded ends; tip: a point at the bottom."""
    w, h = 14 * K, length * K
    yy, xx = np.mgrid[0:h, 0:w]
    u = (xx + 0.5) / w * 2 - 1
    height = np.sqrt(np.clip(1 - u * u, 0, 1))
    m = np.ones((h, w), bool)
    if tip:  # a chamfered point at the bottom, where the key pushes it: full width above, narrow below
        tipLen = 5 * K
        frac = np.clip((h - yy) / tipLen, 0, 1)          # 0 at the very bottom, 1 where the taper starts
        m &= ~((yy > h - tipLen) & (np.abs(u) > 0.18 + 0.82 * frac))
    # rounded shoulders at the top
    edge = bevel(m, 1.2 * K)
    height = height * (0.5 + 0.5 * edge)
    alb = np.dstack([np.full((h, w), albedo[0]), np.full((h, w), albedo[1]), np.full((h, w), albedo[2])]) * brushed((h, w), "y", 0.04)[..., None]
    col = shade(height, alb, strength=10, spec=0.9, shine=80, ambient=0.3)
    return save(rgba(col, m.astype(float)), name, canvas=(32, 64))


def spring():
    w, h = 10 * K, 64 * K
    yy, xx = np.mgrid[0:h, 0:w]
    coils = 9
    u = (xx + 0.5) / w * 2 - 1
    phase = (yy / h * coils) % 1
    # a helix seen side-on: the wire swings across and back once per coil, round in section
    across = np.sin(phase * np.pi * 2) * 0.62
    off = (u - across) / 0.36
    wire = np.abs(off) < 1
    height = np.where(wire, np.sqrt(np.clip(1 - off * off, 0, 1)), 0)
    alb = np.dstack([np.full((h, w), 0.70), np.full((h, w), 0.71), np.full((h, w), 0.74)])
    col = shade(height, alb, strength=8, spec=0.8, shine=50, ambient=0.35)
    alpha = ndimage.gaussian_filter(wire.astype(float), 0.8)
    return save(rgba(col, alpha), "lock_spring", canvas=(32, 128))


# === THE KILL-CAM ==============================================================
# KillCam.lua: the window is 256 x 168 on screen, the bezel 10 thick.

KW, KH, BEZ = 256, 168, 10


def frame():
    w, h = KW * K, KH * K
    yy, xx = np.mgrid[0:h, 0:w]
    outer = rounded(xx, yy, w, h, 8 * K)
    b = BEZ * K
    inner = (xx >= b) & (xx < w - b) & (yy >= b) & (yy < h - b)
    ring = outer & ~inner
    height = bevel(ring, 4 * K) * 0.9
    # a raised inner lip
    lip = ring & ~((xx >= b - 2 * K) & (xx < w - b + 2 * K) & (yy >= b - 2 * K) & (yy < h - b + 2 * K))
    height = height + (ring & ~lip) * -0.25
    # four slotted screws
    for cx, cy in ((5, 5), (KW - 5, 5), (5, KH - 5), (KW - 5, KH - 5)):
        d = np.sqrt((xx - cx * K) ** 2 + (yy - cy * K) ** 2) / (3.2 * K)
        dome = np.where(d < 1, np.sqrt(np.clip(1 - d * d, 0, 1)) * 0.7, 0)
        slot = (np.abs((xx - cx * K) - (yy - cy * K)) < 0.5 * K) & (d < 0.8)
        height = height + dome - slot * 0.5
    alb = np.dstack([np.full((h, w), 0.20), np.full((h, w), 0.205), np.full((h, w), 0.22)]) * brushed((h, w), "x", 0.08)[..., None]
    col = shade(height, alb, strength=6, spec=0.6, shine=40, ambient=0.45)
    # a thin dark shadow cast onto the picture by the bezel, inside the opening
    d_in = ndimage.distance_transform_edt(inner)
    shadow = np.clip(1 - d_in / (5 * K), 0, 1) ** 2 * inner * 0.75
    alpha = np.where(ring, 1.0, shadow)
    col = np.where(ring[..., None], col, 0)
    return save(rgba(col, alpha), "killcam_frame", canvas=(512, 512))


def slash():
    """A blade's slash: a crescent, razor-thin at both ends, its leading edge hot and bright,
    deep red behind it, with fine motion streaks along it and a few drops flung off the end."""
    w, h = 512 * SS, 128 * SS
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    x = xx / w
    arc = np.sin(np.pi * np.clip((x - 0.03) / 0.94, 0, 1))
    top = h * (0.70 - 0.42 * arc)                          # the leading (outer) edge
    thick = h * 0.20 * arc ** 1.25 + 1e-3
    v = (yy - top) / thick                                 # 0 at the leading edge .. 1 at the back
    inside = np.clip(np.minimum(v * thick / (0.8 * SS), (1 - v) * thick / (0.8 * SS)), 0, 1)
    streaks = ndimage.gaussian_filter(rng.standard_normal((h, w)), (0.5 * SS, 40 * SS))
    streaks = (streaks - streaks.mean()) / (streaks.std() + 1e-9)
    alpha = inside * np.clip(0.92 + 0.08 * streaks - np.clip(v - 0.75, 0, 1) * 1.2 * (streaks < 0), 0, 1)
    hot = np.clip(1 - v / 0.30, 0, 1) ** 1.1               # the bright leading edge
    col = np.dstack([0.50 + 0.25 * (1 - v), 0.03 + 0.02 * (1 - v), 0.03 + 0.02 * (1 - v)])
    col = col * (1 - hot[..., None]) + np.array([1.0, 0.78, 0.70]) * hot[..., None]
    for _ in range(9):                                     # drops flung off the end
        fx = rng.uniform(0.80, 0.99) * w
        fa = np.sin(np.pi * np.clip((fx / w - 0.03) / 0.94, 0, 1))
        fy = h * (0.70 - 0.42 * fa) + rng.uniform(0.0, 0.25) * h
        fr = rng.uniform(0.8, 2.6) * SS
        drop = np.clip((1 - np.sqrt((xx - fx) ** 2 + (yy - fy) ** 2) / fr) * 3, 0, 1)
        alpha = np.maximum(alpha, drop * 0.95)
        col = np.where((drop > 0)[..., None] & (inside[..., None] == 0), np.array([0.55, 0.03, 0.03]), col)
    return save(rgba(col, alpha), "killcam_slash")


def stamp():
    w, h = 512 * SS, 256 * SS
    img = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(img)
    m = 18 * SS
    d.rounded_rectangle([m, m, w - m, h - m], radius=14 * SS, outline=255, width=11 * SS)
    d.rounded_rectangle([m + 20 * SS, m + 20 * SS, w - m - 20 * SS, h - m - 20 * SS], radius=8 * SS, outline=255, width=4 * SS)
    font = ImageFont.truetype(ANTON, 78 * SS)
    text = "CASE CLOSED"
    box = d.textbbox((0, 0), text, font=font)
    tw, th = box[2] - box[0], box[3] - box[1]
    d.text(((w - tw) / 2 - box[0], (h - th) / 2 - box[1]), text, fill=255, font=font)
    ink = np.asarray(img).astype(float) / 255
    # rubber-stamp wear: uneven ink, gaps where the stamp didn't touch, speckle
    grain = ndimage.gaussian_filter(rng.standard_normal((h, w)), 3 * SS)
    grain = (grain - grain.min()) / (np.ptp(grain) + 1e-9)
    speck = rng.random((h, w)) < 0.02
    worn = np.clip(ink * (0.55 + 0.6 * grain) - speck * 0.8, 0, 1)
    worn = np.where(grain < 0.18, worn * 0.25, worn)
    alpha = np.clip(worn * 1.25, 0, 1)
    col = np.dstack([np.full((h, w), 0.70), np.full((h, w), 0.08), np.full((h, w), 0.07)]) * (0.85 + 0.15 * grain)[..., None]
    return save(rgba(col, alpha), "killcam_stamp")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    print("plate", plate())
    print("housing", housing())
    print("plug", plug())
    print("key pin", pin("lock_keypin", 24, (0.84, 0.66, 0.32), tip=True))
    print("driver pin", pin("lock_driver", 18, (0.74, 0.76, 0.80), tip=False))
    print("spring", spring())
    print("frame", frame())
    print("slash", slash())
    print("stamp", stamp())
