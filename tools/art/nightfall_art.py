"""Draws the Nightfall pop-up's textures for StealthCombatUI (Nightfall.lua), from scratch:

  Textures/nightfall_flare.tga  128x256  the left flare: a crescent of violet shadowflame bowing
                                         away from your character, tongues licking up, a hot
                                         core, fel-green fire along its inner edge and three
                                         small sigils burning in it (drawn ADD; the right flare
                                         is its mirror)
  Textures/nightfall_smoke.tga  128x256  dark violet smoke curling up behind the flare (BLEND)
  Textures/nightfall_ring.tga   512x128  a sigil ring on the ground, seen at a slant (ADD)
  Textures/nightfall_wisp.tga    64x64   a small white wisp of flame (ADD; tinted in game)

Run:  python3 tools/art/nightfall_art.py   (needs numpy and Pillow)
Then: python3 tools/art/preview_nightfall.py  to see it as the addon lays it out.
Every texture fades to nothing at its edges, with a 2 px fully clear border.
"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Textures")
SS = 2
rng = np.random.default_rng(1794)


def grid(w, h):
    v, u = np.mgrid[0:h * SS, 0:w * SS].astype(np.float32)
    return (u + 0.5) / (w * SS), 1 - (v + 0.5) / (h * SS)  # u: 0 left..1 right, v: 0 bottom..1 top


def down(a, w, h):
    return a.reshape(h, SS, w, SS, *a.shape[2:]).mean(axis=(1, 3))


def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def noise(u, v, fu, fv, octaves=4, seed=0):
    """Smooth value noise (0..1), fractal, sampled at u*fu, v*fv."""
    r = np.random.default_rng(seed)
    total, amp, norm = np.zeros_like(u), 1.0, 0.0
    for o in range(octaves):
        n = 64
        lat = r.random((n + 1, n + 1)).astype(np.float32)
        x, y = (u * fu * 2 ** o) % n, (v * fv * 2 ** o) % n
        x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
        tx, ty = x - x0, y - y0
        tx, ty = tx * tx * (3 - 2 * tx), ty * ty * (3 - 2 * ty)
        a = lat[y0, x0] * (1 - tx) + lat[y0, x0 + 1] * tx
        b = lat[y0 + 1, x0] * (1 - tx) + lat[y0 + 1, x0 + 1] * tx
        total += (a * (1 - ty) + b * ty) * amp
        norm += amp
        amp *= 0.5
    return total / norm


def edge_fade(w, h, border=2):
    """1 inside, easing to 0 toward every edge, and a border of fully clear pixels (no hard edges,
    no bleeding when the game filters the texture)."""
    x = np.minimum(np.arange(w), np.arange(w)[::-1]).astype(np.float32)
    y = np.minimum(np.arange(h), np.arange(h)[::-1]).astype(np.float32)
    fx = sstep(border, border + max(4, w * 0.10), x)
    fy = sstep(border, border + max(4, h * 0.08), y)
    return fy[:, None] * fx[None, :]


def save_light(name, light, w, h):
    """Light for ADD blending: colour normalised, strength in alpha."""
    light = down(light, w, h)
    a = np.clip(light.max(axis=2), 0, 1) * edge_fade(w, h)
    rgb = np.where(a[..., None] > 1e-4, light / np.maximum(light.max(axis=2, keepdims=True), 1e-4), 0)
    img = np.dstack([np.clip(rgb, 0, 1) * 255, a * 255]).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, name + ".tga"), compression=None)


def save_rgba(name, rgb, a, w, h):
    rgb, a = down(rgb, w, h), down(a, w, h) * edge_fade(w, h)
    img = np.dstack([np.clip(rgb, 0, 1) * 255, np.clip(a, 0, 1) * 255]).astype(np.uint8)
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, name + ".tga"), compression=None)


VIOLET = np.array([0.56, 0.20, 1.00], np.float32)
HOT = np.array([1.00, 0.80, 1.00], np.float32)
FEL = np.array([0.42, 1.00, 0.22], np.float32)


def arc(v):
    """The flare's centre line (u) and half-width at height v: bows left, ends lean in."""
    bow = np.sin(np.clip(v, 0, 1) * np.pi)
    return 0.70 - 0.38 * bow ** 0.9, 0.035 + 0.165 * bow ** 0.7


def flare():
    W, H = 128, 256
    u, v = grid(W, H)
    # the fire wavers: the line pushed sideways by noise that changes up the flare
    wob = (noise(u, v, 2.0, 5.0, 3, seed=3) - 0.5) * 0.10
    c, hw = arc(v)
    du = (u - c + wob) / hw   # 0 on the line, -1 outer edge (left), +1 inner edge
    body = np.exp(-du ** 2 * 1.4)
    # flame tongues: vertical streaks, stronger toward the outer side, licking up past the edge
    # (streaks lean outward as they rise, like flames leaning off the arc)
    streak = noise(u + (v - 0.5) * 0.22, v, 13.0, 1.6, 4, seed=5)
    ridge = 1 - np.abs(streak * 2 - 1)
    lick = np.exp(-np.clip(-du - 0.5, 0, None) * 0.9) * (du < 0.6)
    tongues = sstep(0.50, 0.92, ridge) * lick * sstep(-3.6, -0.3, du)
    embers = sstep(0.86, 0.97, noise(u, v, 40.0, 40.0, 2, seed=8)) * sstep(-3.0, -1.0, du) * (du < -0.8)
    intensity = body * (0.50 + 0.65 * ridge) + 0.75 * tongues * (1 - body) + 0.6 * embers
    ends = sstep(0.0, 0.16, v) * (1 - sstep(0.80, 1.0, v))
    intensity *= ends
    core = np.exp(-(du / 0.42) ** 2) * sstep(0.12, 0.45, v) * (1 - sstep(0.75, 0.95, v)) * (0.6 + 0.4 * ridge)
    # fel fire along the inner edge (facing your character), flickering in clumps
    felN = noise(u, v, 6.0, 9.0, 3, seed=9)
    fel = np.exp(-((du - 0.85) / 0.30) ** 2) * sstep(0.45, 0.75, felN) * ends
    # three small sigils burning in the flare: a ring with a cross through it
    sig = np.zeros_like(u)
    for sv in (0.30, 0.52, 0.72):
        cu, _ = arc(np.float32(sv))
        x, y = (u - cu) * 256, (v - sv) * 512  # (measured as if 256x512, so it scales with the texture)
        r = np.hypot(x, y)
        ring = np.exp(-((r - 9) / 1.2) ** 2)
        tri = np.zeros_like(r)  # a downward triangle inside the ring
        for k in range(3):
            a = np.pi / 2 + k * 2 * np.pi / 3
            nx, ny = np.cos(a), np.sin(a)
            dist = x * nx + y * ny
            tri = np.maximum(tri, np.exp(-((dist + 3.6) / 1.0) ** 2))
        tri *= (r < 8.2)
        sig = np.maximum(sig, np.maximum(ring, tri) * 0.6)
    light = (VIOLET[None, None] * intensity[..., None] * 0.95
             + HOT[None, None] * (core ** 1.5)[..., None] * 0.85
             + FEL[None, None] * fel[..., None] * 0.9
             + (FEL * 0.6 + HOT * 0.5)[None, None] * sig[..., None])
    save_light("nightfall_flare", light, W, H)


def smoke():
    W, H = 128, 256
    u, v = grid(W, H)
    c, hw = arc(v)
    curl = (noise(u, v, 3.0, 2.5, 4, seed=21) - 0.5) * 0.30
    du = (u - c - 0.06 + curl) / (hw + 0.10)
    puff = noise(u + v * 0.3, v, 5.0, 3.5, 5, seed=23)
    a = np.exp(-du ** 2 * 0.7) * sstep(0.30, 0.75, puff) * 0.95
    a *= sstep(0.0, 0.25, v) * (1 - sstep(0.70, 1.0, v))
    a += np.exp(-du ** 2 * 0.5) * 0.18 * sstep(0.05, 0.4, v) * (1 - sstep(0.6, 0.95, v))
    rgb = np.ones_like(u)[..., None] * np.array([0.13, 0.03, 0.20], np.float32) + \
        (puff[..., None] - 0.5) * np.array([0.10, 0.02, 0.14], np.float32)
    save_rgba("nightfall_smoke", rgb, np.clip(a, 0, 0.9), W, H)


def ring():
    W, H = 512, 128
    u, v = grid(W, H)
    x, y = (u - 0.5) * 2, (v - 0.5) * 2         # ellipse fills the texture
    r = np.hypot(x, y)
    th = np.arctan2(y, x)
    front = 0.55 + 0.45 * np.clip(-np.sin(th), 0, 1)  # the near side (bottom) brighter
    outer = np.exp(-((r - 0.90) / 0.025) ** 2)
    inner = np.exp(-((r - 0.74) / 0.018) ** 2) * 0.8
    glow = np.exp(-((r - 0.82) / 0.12) ** 2) * 0.25
    ticks = np.zeros_like(r)
    for k in range(18):  # rune strokes between the rings, alternating long and short
        a = k * 2 * np.pi / 18
        d = np.abs(np.angle(np.exp(1j * (th - a))))
        L = 0.06 if k % 2 else 0.11
        ticks = np.maximum(ticks, np.exp(-(d / 0.018) ** 2) * (np.abs(r - 0.82) < L))
    sigs = np.zeros_like(r)
    for k in range(6):  # small diamonds riding the outer ring
        a = k * 2 * np.pi / 6 + 0.26
        px, py = 0.90 * np.cos(a), 0.90 * np.sin(a)
        sigs = np.maximum(sigs, np.clip(1 - (np.abs(x - px) * 14 + np.abs(y - py) * 3.5), 0, 1))
    light = (VIOLET[None, None] * ((outer + inner + glow) * front)[..., None]
             + FEL[None, None] * (ticks * front * 0.8)[..., None]
             + HOT[None, None] * (sigs * front)[..., None])
    light *= (1 - sstep(0.97, 1.0, r))[..., None]
    save_light("nightfall_ring", light, W, H)


def wisp():
    W = H = 64
    u, v = grid(W, H)
    x, y = (u - 0.5) * 2, (v - 0.5) * 2
    xs = x - 0.12 * np.sin((y + 1) * 3.0) * np.clip(y + 0.3, 0, None)
    base = np.hypot(xs, y + 0.35) / 0.42
    yy = np.clip((y + 0.35) / 1.25, 0, 1)
    cone = np.abs(xs) / (0.42 * (1 - yy) ** 1.4 + 1e-3)
    d = np.where(y > -0.35, np.minimum(base, cone), base)
    a = (1 - sstep(0.5, 1.0, d)) * (0.55 + 0.45 * np.exp(-(np.hypot(xs, y + 0.25) / 0.3) ** 2))
    light = np.ones((*a.shape, 3), np.float32) * a[..., None]
    save_light("nightfall_wisp", light, W, H)


if __name__ == "__main__":
    flare(); smoke(); ring(); wisp()
    print("nightfall textures written to", os.path.normpath(OUT))
