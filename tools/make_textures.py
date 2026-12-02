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

# --- portrait effects and the Slice and Dice tracker ---
def rrect_sdf(x, y, hw, hh, r):
    qx, qy = np.abs(x) - (hw - r), np.abs(y) - (hh - r)
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r

x, y = grid(256, 256); r = np.hypot(x, y) + 1e-6
# a glow band round a portrait (drawn at 1.3x its size: the ring's outer edge is at r = 0.77)
save("uf2_ringglow", np.exp(-((r - 0.79) / np.where(r > 0.79, 0.11, 0.06)) ** 2) * (1 - sstep(0.95, 1.0, r)), 256, 256)
# a soft round shadow / light just inside a portrait's edge (stealth, combat, heartbeat)
save("uf2_inner", np.exp(-((r - 0.70) / 0.12) ** 2) * (r < 0.84), 256, 256)
# glow just inside / outside a rounded panel's edge (the Slice and Dice tracker's warnings)
HW, HH = 512, 112
GW2, GH2 = HW + 48, HH + 48
x, y = grid(GW2, GH2)
d = rrect_sdf(x * GW2 / 2, y * GH2 / 2, HW / 2 - 3, HH / 2 - 3, 18)
save("uf2_housing_glow", np.exp(-(np.maximum(d, 0) / 9) ** 2) * sstep(-3, 0, d), GW2, GH2)
print("portrait textures ok")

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
