# Draws the spell-effect particle textures for StealthCombatUI (white shapes; the addon tints them).
import numpy as np, sys, os
from PIL import Image
out = sys.argv[1]
SS = 4  # supersampling

def grid(w, h):
    y, x = np.mgrid[0:h*SS, 0:w*SS].astype(np.float32)
    x = (x + 0.5) / (w*SS) * 2 - 1   # -1..1
    y = 1 - (y + 0.5) / (h*SS) * 2   # -1..1, up is +
    return x, y

def save(name, a, w, h, core=None):
    a = np.clip(a, 0, 1)
    a = a.reshape(h, SS, w, SS).mean(axis=(1, 3))
    rgb = np.ones((h, w, 3), np.float32)
    if core is not None:  # slightly warmer/whiter centre is not needed: keep white, tint in game
        pass
    img = np.dstack([rgb * 255, a * 255]).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(os.path.join(out, name + ".tga"), compression=None)

def sstep(e0, e1, v):
    t = np.clip((v - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t)

# soft glow
x, y = grid(128, 128); r = np.hypot(x, y)
save("glow", np.exp(-(r / 0.42) ** 2) * (1 - sstep(0.85, 1.0, r)), 128, 128)
# ring
save("ring", np.exp(-((r - 0.72) / 0.09) ** 2) * (1 - sstep(0.93, 1.0, r)), 128, 128)
# ember: bright core + halo
x, y = grid(32, 32); r = np.hypot(x, y)
save("ember", np.clip(np.exp(-(r / 0.22) ** 2) + 0.45 * np.exp(-(r / 0.6) ** 2), 0, 1) * (1 - sstep(0.9, 1, r)), 32, 32)
# flame: teardrop with a round base and a wavy pointed tip
x, y = grid(64, 64)
xs = x - 0.10 * np.sin((y + 1) * 3.2) * np.clip(y + 0.3, 0, None)
base = np.hypot(xs, y + 0.38) / 0.52
yy = np.clip((y + 0.38) / 1.33, 0, 1)          # 0 at base centre, 1 at tip
cone = np.abs(xs) / (0.52 * (1 - yy) ** 1.3 + 1e-3)
d = np.where(y > -0.38, np.minimum(base, cone), base)
shape = 1 - sstep(0.7, 1.0, d)
core = np.exp(-(np.hypot(xs, y + 0.3) / 0.35) ** 2)
save("flame", np.clip(shape * (0.5 + 0.6 * core), 0, 1), 64, 64)
# snowflake: 6 arms with side branches
x, y = grid(64, 64); r = np.hypot(x, y); th = np.arctan2(y, x)
a = np.zeros_like(r)
for k in range(6):
    ang = k * np.pi / 3
    ux, uy = np.cos(ang), np.sin(ang)
    along = x * ux + y * uy; across = -x * uy + y * ux
    arm = (along > 0) * (along < 0.9) * np.exp(-(across / 0.045) ** 2)
    a = np.maximum(a, arm * (1 - sstep(0.75, 0.92, along)))
    for d in (0.45, 0.65):  # branches
        for s in (1, -1):
            bang = ang + s * np.pi / 3.2
            bx, by = np.cos(ang) * d, np.sin(ang) * d
            vx, vy = np.cos(bang), np.sin(bang)
            al = (x - bx) * vx + (y - by) * vy; ac = -(x - bx) * vy + (y - by) * vx
            L = 0.28 if d < 0.5 else 0.18
            a = np.maximum(a, (al > 0) * (al < L) * np.exp(-(ac / 0.035) ** 2) * (1 - sstep(L * 0.7, L, al)))
a = np.maximum(a, np.exp(-(r / 0.12) ** 2))
save("snow", a, 64, 64)
# ice shard: long thin diamond, bright edges
x, y = grid(32, 64)
d = np.abs(x) / 0.55 + np.abs(y) / 0.95
shard = (1 - sstep(0.85, 1.0, d))
edge = np.exp(-((d - 0.85) / 0.12) ** 2)
save("shard", np.clip(shard * 0.45 + edge * 0.8, 0, 1) * (d < 1.05), 32, 64)
# spark: 4-point star
x, y = grid(64, 64); r = np.hypot(x, y)
star = np.exp(-(np.abs(x) / 0.05)) * np.exp(-(np.abs(y) / 0.55)) + np.exp(-(np.abs(y) / 0.05)) * np.exp(-(np.abs(x) / 0.55))
save("spark", np.clip(star + np.exp(-(r / 0.16) ** 2), 0, 1) * (1 - sstep(0.9, 1, r)), 64, 64)
# arcane rune circle: double ring + tick marks + inner hexagram
x, y = grid(128, 128); r = np.hypot(x, y); th = np.arctan2(y, x)
a = np.exp(-((r - 0.88) / 0.025) ** 2) + np.exp(-((r - 0.74) / 0.018) ** 2)
ticks = (np.cos(th * 24) > 0.86) * (r > 0.76) * (r < 0.86)
a += ticks * 0.9
for k in range(6):   # hexagram lines
    ang = k * np.pi / 3 + np.pi / 6
    ux, uy = np.cos(ang), np.sin(ang)
    dist = np.abs(x * ux + y * uy - 0.37)
    a += np.exp(-(dist / 0.018) ** 2) * (r < 0.74)
a += 0.6 * np.exp(-((r - 0.2) / 0.02) ** 2)
save("rune", np.clip(a, 0, 1), 128, 128)
# wisp: lumpy soft smoke puff
rng = np.random.default_rng(7)
x, y = grid(64, 64); a = np.zeros_like(x)
for _ in range(9):
    cx, cy, s = rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), rng.uniform(0.22, 0.4)
    a += 0.45 * np.exp(-(((x - cx) ** 2 + (y - cy) ** 2) / s ** 2))
r = np.hypot(x, y)
save("wisp", np.clip(a, 0, 1) * (1 - sstep(0.75, 1, r)), 64, 64)
# light ray: vertical beam, brightest at the bottom
x, y = grid(32, 128); yy = (y + 1) / 2
save("ray", np.exp(-(x / (0.55 * (1 - 0.5 * yy))) ** 2) * (1 - sstep(0.2, 1.0, yy)) * sstep(0.0, 0.08, yy), 32, 128)
# leaf: pointed oval with midrib
x, y = grid(64, 64)
xr, yr = (x + y) / np.sqrt(2), (y - x) / np.sqrt(2)     # diagonal leaf
w = 0.42 * np.clip(1 - (yr / 0.9) ** 2, 0, 1) ** 0.8
leaf = 1 - sstep(w * 0.8, w + 0.02, np.abs(xr))
rib = np.exp(-(xr / 0.03) ** 2) * (np.abs(yr) < 0.85)
save("leaf", np.clip(leaf * 0.75 - rib * 0.35 + 0.25 * leaf * (1 - np.abs(xr) / (w + 1e-3)), 0, 1) * (np.abs(yr) < 0.92), 64, 64)
# lightning bolt: jagged line with glow
x, y = grid(64, 128)
pts = [(0.05, 0.98), (-0.2, 0.55), (0.18, 0.35), (-0.15, -0.05), (0.2, -0.3), (-0.08, -0.65), (0.1, -0.98)]
a = np.zeros_like(x)
for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
    vx, vy = x1 - x0, y1 - y0; L2 = vx * vx + vy * vy
    t = np.clip(((x - x0) * vx + (y - y0) * vy) / L2, 0, 1)
    d = np.hypot(x - (x0 + t * vx), y - (y0 + t * vy))
    a = np.maximum(a, np.exp(-(d / 0.05) ** 2) + 0.35 * np.exp(-(d / 0.18) ** 2))
save("bolt", np.clip(a, 0, 1), 64, 128)
# slash: thin crescent streak
x, y = grid(128, 64); r = np.hypot(x * 1.0, y + 1.6)
band = np.exp(-((r - 1.85) / 0.13) ** 2)
taper = np.clip(1 - np.abs(x) ** 2, 0, 1)
save("slash", np.clip(band * taper * 1.2, 0, 1), 128, 64)
print("ok")
# frame: soft glow hugging a square action button, with a clear middle so the icon stays readable.
# The button's edge sits at 0.6 of the half-width (draw this at 1.65x the button size).
x, y = grid(128, 128)
half, rad = 0.6, 0.08
qx, qy = np.abs(x) - (half - rad), np.abs(y) - (half - rad)
d = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - rad
outside = np.exp(-(np.maximum(d, 0) / 0.16) ** 2) * (d >= 0)
rim = np.exp(-(d / 0.035) ** 2)
inner = 0.18 * np.exp(-(np.maximum(-d, 0) / 0.12) ** 2) * (d < 0)
r = np.maximum(np.abs(x), np.abs(y))
save("frame", np.clip(outside * 0.85 + rim * 0.9 + inner, 0, 1) * (1 - sstep(0.94, 1.0, r)), 128, 128)

# --- unit frame art (grey shading in the colour channels, so a tint keeps the bevel) ---
def save_rgba(name, rgb, a, w, h):
    a = np.clip(a, 0, 1).reshape(h, SS, w, SS).mean(axis=(1, 3))
    rgb = np.clip(rgb, 0, 1).reshape(h, SS, w, SS).mean(axis=(1, 3))
    img = np.dstack([rgb * 255, rgb * 255, rgb * 255, a * 255]).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(os.path.join(out, name + ".tga"), compression=None)

# portrait border: a bevelled square ring with a soft shadow falling inward
x, y = grid(128, 128)
edge = np.maximum(np.abs(x), np.abs(y))
ring = sstep(0.80, 0.83, edge) * (1 - sstep(0.97, 1.0, edge))
bevel = 0.75 + 0.25 * np.clip((y - x) * 0.7, -1, 1)          # lit from the top left
groove = 1 - 0.35 * np.exp(-((edge - 0.895) / 0.02) ** 2)      # a fine line along the middle
inner = np.exp(-((0.80 - edge).clip(0) / 0.06) ** 2) * (edge < 0.80) * 0.55
rgb = np.where(edge >= 0.80, bevel * groove, 0.0)
save_rgba("uf_border", rgb, np.maximum(ring, inner), 128, 128)

# level medallion: a round coin with a bright rim and a dark face
x, y = grid(64, 64); r = np.hypot(x, y)
coin = 1 - sstep(0.92, 1.0, r)
rim = sstep(0.70, 0.76, r)
light = 0.8 + 0.2 * np.clip((y - x) * 0.6, -1, 1)
rgb = np.where(r > 0.74, light, 0.13 + 0.05 * (1 - r))
save_rgba("uf_badge", rgb, coin, 64, 64)

# trim: a thin glowing line, fading at both ends
x, y = grid(128, 16)
line = np.exp(-(y / 0.18) ** 2) * (1 - sstep(0.75, 1.0, np.abs(x)))
save("uf_trim", line, 128, 16)

# gloss: soft shine across the top half of a bar
x, y = grid(16, 32)
save("uf_gloss", sstep(-0.1, 0.9, y) * 0.55, 16, 32)

# --- modern unit frame card ---
def rrect_sdf(x, y, hw, hh, r):
    qx, qy = np.abs(x) - (hw - r), np.abs(y) - (hh - r)
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r

# card: 300x84 rounded rectangle (drawn 512x144), lighter at the top
CWp, CHp = 512, 144
x, y = grid(CWp, CHp)
px, py = x * CWp / 2, y * CHp / 2                     # pixels from the centre
d = rrect_sdf(px, py, CWp / 2 - 2, CHp / 2 - 2, 26)
fill = 1 - sstep(-1.5, 1.5, d)
shade = 0.55 + 0.45 * (y + 1) / 2
save_rgba("uf_card", np.where(fill > 0, shade, 0), fill, CWp, CHp)
# card edge: a thin outline with a soft glow outside it
edge = np.exp(-(d / 2.2) ** 2) + 0.45 * np.exp(-(np.maximum(d, 0) / 9) ** 2) * (d > 0)
save("uf_card_edge", np.clip(edge, 0, 1), CWp, CHp)
# rounded corner filler: everything outside a rounded square (paint it the card colour)
x, y = grid(128, 128)
d = rrect_sdf(x * 64, y * 64, 64, 64, 14)
save("uf_corner", sstep(-1, 1, d), 128, 128)
# portrait rim: rounded-square outline
save("uf_rim", np.exp(-(rrect_sdf(x * 64, y * 64, 61, 61, 13) / 1.8) ** 2), 128, 128)
# level pill
x, y = grid(64, 32)
d = rrect_sdf(x * 32, y * 16, 31, 15, 15)
save_rgba("uf_pill", np.where(d < -2.5, 0.16, 0.9), 1 - sstep(-1, 1, d), 64, 32)
# sheen: a soft diagonal band of light
x, y = grid(128, 128)
save("uf_sheen", np.exp(-(((x - y) / np.sqrt(2)) / 0.18) ** 2) * (1 - sstep(0.7, 1.0, np.maximum(np.abs(x), np.abs(y)))), 128, 128)
# bar: smooth fill with a highlight along the top
x, y = grid(64, 16)
save_rgba("uf_bar", 0.72 + 0.28 * sstep(-0.2, 0.9, y) - 0.12 * sstep(-0.3, -1.0, y), np.ones_like(x), 64, 16)
print("unit frame textures ok")
# card glow: soft light outside the card's edge (canvas has room around the card)
GWp, GHp = 560, 192
x, y = grid(GWp, GHp)
d = rrect_sdf(x * GWp / 2, y * GHp / 2, CWp / 2 - 2, CHp / 2 - 2, 26)
save("uf_card_glow", np.exp(-(np.maximum(d, 0) / 9) ** 2) * (d > -3) * (1 - sstep(-3, 0, -d) * 0), GWp, GHp)
print("card glow ok")

# --- retail-style unit frame (5.5): round portrait in a metal ring, bars in a housing ---
# Ring art is 256x256; the ring's outer edge touches the texture edge (radius 1).
x, y = grid(256, 256); r = np.hypot(x, y) + 1e-6
ux, uy = x / r, y / r
t = np.clip((r - 0.90) / 0.10, -1, 1)                    # across the ring's tube, -1 inside .. 1 outside
nz = np.sqrt(np.clip(1 - t * t, 0, 1))
L = np.array([-0.45, 0.55, 0.70]); L = L / np.linalg.norm(L)
lit = (ux * t * L[0] + uy * t * L[1] + nz * L[2])
shade = 0.30 + 0.70 * np.clip(lit, 0, 1) ** 1.3
shade = shade * (1 - 0.45 * np.exp(-((r - 0.835) / 0.012) ** 2)) * (1 - 0.35 * np.exp(-((r - 0.975) / 0.01) ** 2))
spec = np.exp(-((ux * L[0] + uy * L[1] - 0.75) / 0.18) ** 2) * np.exp(-((t + 0.1) / 0.35) ** 2) * 0.35
ang = np.arctan2(y, x)
rivet = np.zeros_like(r)                                # four rivets on the diagonals
for a0 in (np.pi / 4, 3 * np.pi / 4, -np.pi / 4, -3 * np.pi / 4):
    d = np.hypot(x - 0.90 * np.cos(a0), y - 0.90 * np.sin(a0))
    rivet = np.maximum(rivet, (1 - sstep(0.035, 0.05, d)) * (0.75 + 0.5 * np.clip((y - 0.9 * np.sin(a0)) - (x - 0.9 * np.cos(a0)), -0.05, 0.05) / 0.05))
ring_a = sstep(0.795, 0.81, r) * (1 - sstep(0.985, 1.0, r))
inner_shadow = (r < 0.80) * np.exp(-((0.80 - r) / 0.05) ** 2) * 0.8
save_rgba("uf2_ring", np.where(r >= 0.80, np.clip(shade + spec, 0, 1) * (1 - rivet * 0.15) + rivet * 0.25, 0.0),
          np.maximum(ring_a, inner_shadow), 256, 256)
# glow band hugging the ring, inside and out (tinted, added)
# drawn at 1.3x the ring's size: the ring's outer edge is at r = 0.77 here
save("uf2_ringglow", np.exp(-((r - 0.79) / np.where(r > 0.79, 0.11, 0.06)) ** 2) * (1 - sstep(0.95, 1.0, r)), 256, 256)
# backdrop disc behind the 3D head (lighter towards the top)
save_rgba("uf2_disc", 0.45 + 0.55 * sstep(-0.9, 0.9, y) * (1 - 0.4 * r), 1 - sstep(0.80, 0.83, r), 256, 256)
# vignette over the head: hides the edges of the square 3D view and gives depth
save_rgba("uf2_vignette", np.zeros_like(r), sstep(0.48, 0.74, r) * (1 - sstep(0.84, 0.86, r)), 256, 256)
# a soft round shadow ring for stealth / combat states (inside the ring)
save("uf2_inner", np.exp(-((r - 0.70) / 0.12) ** 2) * (r < 0.84), 256, 256)

# bar housing: dark rounded panel with a thin bevelled metal edge (512x112 for 220x48)
HW, HH = 512, 112
x, y = grid(HW, HH)
px, py = x * HW / 2, y * HH / 2
d = rrect_sdf(px, py, HW / 2 - 3, HH / 2 - 3, 18)
fill = 1 - sstep(-1.2, 1.2, d)
edge_band = sstep(-7.5, -6.0, d)                         # outer 6px is the metal edge
bevel = 0.55 + 0.40 * np.clip(y * 1.4, -1, 1) * np.sign(-d - 3) * -1
metal = np.clip(0.62 + 0.30 * y - 0.25 * np.exp(-((d + 3.5) / 0.9) ** 2), 0, 1)
panel = 0.10 + 0.05 * sstep(-1, 1, y)
save_rgba("uf2_housing", np.where(edge_band > 0.5, metal, panel), fill * np.where(edge_band > 0.5, 1.0, 0.88), HW, HH)
# housing glow: light just outside the housing's edge (canvas has 24px of room on each side)
GW2, GH2 = HW + 48, HH + 48
x, y = grid(GW2, GH2)
d = rrect_sdf(x * GW2 / 2, y * GH2 / 2, HW / 2 - 3, HH / 2 - 3, 18)
save("uf2_housing_glow", np.exp(-(np.maximum(d, 0) / 9) ** 2) * sstep(-3, 0, d), GW2, GH2)

# combo point gems: a socket and a glowing gem
x, y = grid(32, 32); r = np.hypot(x, y)
sock = 1 - sstep(0.88, 1.0, r)
save_rgba("uf2_pip_bg", np.where(r > 0.72, 0.55 + 0.35 * np.clip(y, -1, 1), 0.06), sock, 32, 32)
save("uf2_pip", np.clip((1 - sstep(0.55, 0.72, r)) * (0.75 + 0.25 * sstep(-0.2, 0.6, y - x * 0.3)) + 0.35 * np.exp(-(r / 0.5) ** 2), 0, 1), 32, 32)

# elite wings: a dragon wing and crest behind the ring (ring centre at (64,128), radius 56)
from PIL import ImageDraw
from scipy import ndimage
WW = 256 * SS
m = Image.new("L", (WW, WW), 0)
dr = ImageDraw.Draw(m)
def P(px_, py_): return (px_ * SS, py_ * SS)
cx, cy = 64, 128
# wing membrane between three long fingers sweeping up and out to the right
fingers = [((96, 92), (196, 22)), ((112, 112), (236, 70)), ((116, 140), (226, 132))]
memb = [P(90, 84), P(196, 22), P(176, 62), P(236, 70), P(204, 102), P(226, 132), P(186, 140), P(196, 172), P(150, 160), P(110, 176)]
dr.polygon(memb, fill=255)
for (a, b) in fingers:
    dr.line([P(*a), P(*b)], fill=255, width=7 * SS)
# crest spikes over the top of the ring
dr.polygon([P(20, 92), P(28, 40), P(44, 76), P(60, 22), P(72, 70), P(96, 36), P(96, 84)], fill=255)
mask = np.asarray(m, np.float32) / 255.0
ring_hole = np.hypot(*(np.mgrid[0:WW, 0:WW][::-1] - np.array([cx * SS, cy * SS])[:, None, None])) < 54 * SS
mask = mask * (~ring_hole)
blur = ndimage.gaussian_filter(mask, 3 * SS)
emb = ndimage.shift(blur, (-2 * SS, -2 * SS), order=1) - ndimage.shift(blur, (2 * SS, 2 * SS), order=1)
dist_in = ndimage.distance_transform_edt(mask > 0.5) / SS
rib = np.zeros_like(mask)
yy_, xx_ = np.mgrid[0:WW, 0:WW] / SS
for (a, b) in fingers:                                  # bright ridges along the fingers
    ax, ay = a; bx, by = b
    vx, vy = bx - ax, by - ay; ln = np.hypot(vx, vy)
    tt = np.clip(((xx_ - ax) * vx + (yy_ - ay) * vy) / ln ** 2, 0, 1)
    dd = np.hypot(xx_ - (ax + tt * vx), yy_ - (ay + tt * vy))
    rib = np.maximum(rib, np.exp(-(dd / 2.2) ** 2))
shade = np.clip(0.42 + 1.6 * emb + 0.35 * rib + 0.15 * np.clip(dist_in / 6, 0, 1), 0.1, 1)
edge_dark = 1 - 0.5 * np.exp(-(dist_in / 1.2) ** 2)
rgb = (shade * edge_dark).reshape(256, SS, 256, SS).mean(axis=(1, 3))
a = mask.reshape(256, SS, 256, SS).mean(axis=(1, 3))
img = np.dstack([rgb * 255, rgb * 255, rgb * 255, a * 255]).astype(np.uint8)
Image.fromarray(img, "RGBA").save(os.path.join(out, "uf2_wings.tga"), compression=None)
print("retail unit frame textures ok")

# warlock sigil: a thorned ring with a band of runes and a three-horned seal in the middle
x, y = grid(256, 256); r = np.hypot(x, y); th = np.arctan2(y, x)
a = np.exp(-((r - 0.92) / 0.018) ** 2) + np.exp(-((r - 0.70) / 0.014) ** 2)
band = (r > 0.74) * (r < 0.88)
rng = np.random.RandomState(7)
runes = np.zeros_like(r)
for k in range(18):                                   # rune marks of mixed shapes around the band
    c = k / 18 * 2 * np.pi
    dth = np.angle(np.exp(1j * (th - c)))
    kind = k % 3
    if kind == 0: runes += np.exp(-(dth / 0.025) ** 2) * band
    elif kind == 1: runes += np.exp(-(dth / 0.06) ** 2) * np.exp(-((r - 0.81) / 0.02) ** 2)
    else: runes += np.exp(-((dth - 0.05 * (r - 0.81) / 0.07) / 0.022) ** 2) * band
thorns = np.zeros_like(r)
for k in range(12):                                   # thorns pointing inward from the inner ring
    c = k / 12 * 2 * np.pi + np.pi / 12
    dth = np.abs(np.angle(np.exp(1j * (th - c))))
    thorns += (dth < 0.10 * np.clip((r - 0.52) / 0.18, 0, 1)) * (r > 0.52) * (r < 0.70)
def curve_dist(pts):                                  # distance to a polyline
    d = np.full_like(r, 9.0)
    for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
        vx, vy = bx - ax, by - ay
        t = np.clip(((x - ax) * vx + (y - ay) * vy) / (vx * vx + vy * vy), 0, 1)
        d = np.minimum(d, np.hypot(x - (ax + t * vx), y - (ay + t * vy)))
    return d
seal = np.zeros_like(r)
# a demon's eye: almond outline with a slit pupil
ex = np.linspace(-0.34, 0.34, 40)
upper = [(v, 0.15 * (1 - (v / 0.34) ** 2)) for v in ex]
lower = [(v, -0.15 * (1 - (v / 0.34) ** 2)) for v in ex]
seal += np.exp(-(curve_dist(upper) / 0.016) ** 2) + np.exp(-(curve_dist(lower) / 0.016) ** 2)
seal += (np.abs(x) < 0.035 * (1 - (y / 0.13) ** 2).clip(0)) * (np.abs(y) < 0.13)
# two horns sweeping up and out from above the eye
for sgn in (-1, 1):
    tt = np.linspace(0, 1, 30)
    horn = [(sgn * (0.12 + 0.24 * np.sin(np.pi * t * 0.9) * (1 - 0.4 * t)), 0.17 + 0.36 * t) for t in tt]
    d = curve_dist(horn)
    seal += np.exp(-(d / 0.022) ** 2)
# a fang-like drip below
seal += np.exp(-(curve_dist([(-0.06, -0.20), (0, -0.40), (0.06, -0.20)]) / 0.016) ** 2)
save("sigil", np.clip(a + np.clip(runes, 0, 1) * 0.9 + thorns * 0.8 + np.clip(seal, 0, 1) * 0.85, 0, 1) * (1 - sstep(0.96, 1.0, r)), 256, 256)
print("sigil ok")

# stealth smoke ribbon: one long tapered stroke of smoke curving a third of the way round
# a circle (it turns in game), with fine streaks along it; and its thin bright edge
x, y = grid(256, 256); r = np.hypot(x, y); th = np.mod(np.arctan2(y, x), 2 * np.pi)
SPAN = np.radians(160)
k = np.clip(th / SPAN, 0, 1) * (th < SPAN)
taper = np.sin(k * np.pi) ** 1.1
rad = 0.86 - 0.05 * k
width = 0.015 + 0.13 * taper
across = (r - rad) / (width + 1e-4)
body = np.exp(-across ** 2) * taper * (th < SPAN)
streaks = 0.65 + 0.35 * np.sin(across * 5.0 + th * 3.0) * np.sin(th * 11.0 + across * 2.0)
save("uf2_ribbon", np.clip(body * streaks * 1.1, 0, 1) * (1 - sstep(0.97, 1.0, r)), 256, 256)
edge = np.exp(-((r - rad - width * 0.85) / 0.008) ** 2) * taper ** 1.5 * (th < SPAN)
save("uf2_ribbon_edge", np.clip(edge, 0, 1) * (1 - sstep(0.97, 1.0, r)), 256, 256)
print("ribbon ok")
