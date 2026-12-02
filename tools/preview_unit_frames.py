# Draws each class theme of the unit frame, using the addon's real effect code for the particles.
import sys, os, math
import numpy as np
from lupa import LuaRuntime
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__))
addon = os.path.join(HERE, "..", "StealthCombatUI")
toc = open(os.path.join(addon, "StealthCombatUI_Forever.toc"), encoding="utf-8").read()
files = [l.strip() for l in toc.splitlines() if l.strip().endswith(".lua")]
lua = LuaRuntime(unpack_returned_tuples=True)
mocks = open(os.path.join(HERE, "..", "tests", "mocks.lua")).read()
loader = lua.eval('''function(mocks, names, srcs)
  assert(load(mocks, "mocks"))()
  local oldFrame = Frame
  Frame = function(kind)
    local f = oldFrame(kind)
    f.SetTexture = function(self, t) self.tex = t end
    f.SetVertexColor = function(self, r, g, b) self.col = { r, g, b } end
    f.SetRotation = function(self, r) self.rot = r end
    f.SetBlendMode = function(self, m) self.blend = m end
    f.SetPoint = function(self, p, rel, rp, x, y) self.pt = { p, rel, rp, x or 0, y or 0 } end
    return f
  end
  local ns = {}
  for i = 1, #names do assert(load(srcs[names[i]], names[i]))("StealthCombatUI", ns) end
  fire("ADDON_LOADED", "StealthCombatUI")
  return ns
end''')
srcs = {f: open(os.path.join(addon, f), encoding="utf-8").read() for f in files}
ns = loader(mocks, lua.table(*files), lua.table_from(srcs))
run = lua.eval('''function(ns, effect, glow, seconds, extra)
  math.randomseed(#effect * 13)
  local fx = Frame("Frame")
  fx.live, fx.pool, fx.W, fx.acc = {}, {}, 64, 0
  fx.style = { color = glow }
  fx.max = 120
  local e = ns.UF_EFFECTS[effect]
  local t, acc2 = 0, 0
  while t < seconds do
    fx.acc = fx.acc + (1/60) * e.rate * (extra == "stealth" and 0.3 or 1)
    while fx.acc >= 1 do e.emit(fx); fx.acc = fx.acc - 1 end
    ns.FX.Step(fx, 1/60); t = t + 1/60
  end
  local out = {}
  for _, p in ipairs(fx.live) do
    local o = p.tex_obj
    table.insert(out, { tex = o.tex, x = o.pt[4], y = o.pt[5], w = o.w or 1, h = o.h or 1, rot = o.rot or 0,
      a = o.alpha or 1, r = o.col[1], g = o.col[2], b = o.col[3], blend = o.blend or "ADD" })
  end
  return out
end''')
THEMES = {  # mirrors UnitFrames.lua
    "ROGUE": ("blade", (0.42, 0.38, 0.50), (0.55, 0.30, 0.90), (1, 0.96, 0.41), "Rose"),
    "MAGE": ("arcane", (0.45, 0.60, 0.95), (0.80, 0.45, 1.00), (0.25, 0.78, 0.92), "Mage"),
    "WARLOCK": ("demonic", (0.48, 0.30, 0.58), (0.45, 1.00, 0.25), (0.53, 0.53, 0.93), "Warlock"),
    "PRIEST": ("holy", (0.85, 0.85, 0.80), (1.00, 0.92, 0.60), (1, 1, 1), "Priest"),
    "PALADIN": ("radiance", (0.95, 0.75, 0.35), (1.00, 0.85, 0.40), (0.96, 0.55, 0.73), "Paladin"),
    "DRUID": ("leaves", (0.55, 0.42, 0.22), (0.45, 0.95, 0.35), (1, 0.49, 0.04), "Druid"),
    "SHAMAN": ("storm", (0.25, 0.45, 0.80), (0.55, 0.75, 1.00), (0, 0.44, 0.87), "Shaman"),
    "HUNTER": ("wilds", (0.50, 0.62, 0.35), (0.95, 0.75, 0.35), (0.67, 0.83, 0.45), "Hunter"),
    "WARRIOR": ("embers", (0.60, 0.45, 0.32), (1.00, 0.45, 0.15), (0.78, 0.61, 0.43), "Warrior"),
}
S = 2  # draw at 2x
TEXD = os.path.join(addon, "Textures")
cache = {}
def tex(name):
    name = name.split("\\")[-1]
    if name not in cache: cache[name] = Image.open(os.path.join(TEXD, name + ".tga")).convert("RGBA")
    return cache[name]

def blit(base, name, cx, cy, w, h, col=(1, 1, 1), a=1.0, rot=0.0, blend="ADD", flip=False, img=None):
    w, h = max(1, int(w * S)), max(1, int(h * S))
    im = (img or tex(name)).resize((w, h), Image.BILINEAR)
    if flip: im = im.transpose(Image.FLIP_LEFT_RIGHT)
    if abs(rot) > 1e-3: im = im.rotate(math.degrees(rot), resample=Image.BILINEAR, expand=True)
    arr = np.asarray(im).astype(np.float32) / 255
    src = arr[..., :3] * np.array(col); al = arr[..., 3:4] * a
    x0, y0 = int(cx * S - im.width / 2), int(cy * S - im.height / 2)
    H, W = base.shape[:2]
    xa, ya, xb, yb = max(x0, 0), max(y0, 0), min(x0 + im.width, W), min(y0 + im.height, H)
    if xa >= xb or ya >= yb: return
    s = src[ya - y0:yb - y0, xa - x0:xb - x0]; al = al[ya - y0:yb - y0, xa - x0:xb - x0]
    reg = base[ya:yb, xa:xb]
    if blend == "ADD": reg += s * al
    else: reg[:] = reg * (1 - al) + s * al
    np.clip(reg, 0, 1, out=reg)

def rect(base, x, y, w, h, col, a=1.0):
    reg = base[int(y * S):int((y + h) * S), int(x * S):int((x + w) * S)]
    reg[:] = reg * (1 - a) + np.array(col) * a

# mirrors UnitFrames.lua's layout
D, FW, FH, HT, HH = 84, 300, 88, 22, 46
MODEL = round(D * 0.68)
PW, PH = 400, 150          # each preview tile
portrait_file = os.environ.get("PORTRAIT")  # optional: a square picture to stand in for the 3D head

def head_image():
    if portrait_file and os.path.exists(portrait_file):
        return Image.open(portrait_file).convert("RGBA")
    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    d.ellipse([18, 10, 46, 42], fill=(150, 125, 110, 255)); d.ellipse([8, 40, 56, 80], fill=(90, 80, 75, 255))
    return im

def frame(cls, state="calm", mirrored=False, elite=False, label=None, name=None, ncol=None, theme=None):
    effect, border, glow, ccol, cname = theme or THEMES[cls]
    base = np.zeros((PH * S, PW * S, 3), np.float32)
    base[:] = np.array([0.11, 0.10, 0.09])
    ox, oy = (PW - FW) / 2, 34                      # frame top-left
    sx = -1 if mirrored else 1
    rcx = ox + (FW - D / 2 if mirrored else D / 2); rcy = oy + FH / 2
    st = 1.0 if state == "stealth" else 0.0
    cb = 1.0 if state == "combat" else 0.0
    heat = (1.0 if cb else 0.5)
    lerp = lambda a, b, k: tuple(a[i] + (b[i] - a[i]) * k for i in range(3))
    g = lerp(lerp(glow, (1, 0.25, 0.15), cb * 0.35), (0.45, 0.20, 0.85), st * 0.8)
    if elite:
        WS = D * 256 / 112 * 0.78
        blit(base, "uf2_wings", rcx - sx * WS * 64 / 256, rcy, WS, WS, (1.0, 0.8, 0.38), 1.0, 0, "BLEND", flip=not mirrored)
    blit(base, "glow", rcx, rcy, D * 1.9, D * 1.9, g, min(0.7, 0.06 + 0.22 * heat + 0.15 * st))
    if effect == "demonic":
        blit(base, "sigil", rcx, rcy, D * 1.6, D * 1.6, g, min(1, 0.25 + 0.45 * heat), 0.4)
    # housing
    hx0 = ox + (0 if mirrored else D - 16); hw = FW - (D - 16)
    hcx, hcy = hx0 + hw / 2, oy + HT + HH / 2
    blit(base, "uf2_housing_glow", hcx, hcy, hw + 20, HH + 20, g, min(0.8, 0.12 + 0.25 * heat) * (1 - 0.6 * st))
    blit(base, "uf2_housing", hcx, hcy, hw, HH, (0.85, 0.82, 0.78), 1.0, 0, "BLEND", flip=mirrored)
    cx0 = ox + (10 if mirrored else D + 4); cw = FW - (D + 4) - 10
    rect(base, cx0, oy + HT + 5, cw, 18, (0, 0, 0), 0.55)
    blit(base, "uf_bar", cx0 + cw / 2, oy + HT + 14, cw, 18, (0.18, 0.78, 0.30), 1.0, 0, "BLEND")
    pc = (1, 0.85, 0.2) if cls in ("ROGUE",) else ((0.8, 0.15, 0.1) if cls in ("WARRIOR", "MOB") else (0.0, 0.55, 1.0))
    if cls == "MOB": pc = (0.8, 0.15, 0.1)
    rect(base, cx0, oy + HT + 27, cw, 10, (0, 0, 0), 0.55)
    blit(base, "uf_bar", cx0 + cw / 2, oy + HT + 32, cw, 10, pc, 1.0, 0, "BLEND")
    # ring: disc, head, vignette, inner light, ring glow, metal
    blit(base, "uf2_disc", rcx, rcy, D, D, tuple(c * (0.35 - 0.2 * st) for c in g), 1.0, 0, "BLEND")
    if effect == "arcane":
        blit(base, "rune", rcx, rcy, D * 0.95, D * 0.95, g, min(1, 0.25 + 0.45 * heat), 0.5)
    hi = head_image()
    sub = np.zeros((MODEL * S, MODEL * S, 3), np.float32)
    hb = base[int((rcy - MODEL / 2) * S):int((rcy - MODEL / 2) * S) + MODEL * S, int((rcx - MODEL / 2) * S):int((rcx - MODEL / 2) * S) + MODEL * S]
    blit(base, None, rcx, rcy, MODEL, MODEL, (1, 1, 1), 1 - 0.45 * st, 0, "BLEND", img=hi)
    blit(base, "uf2_vignette", rcx, rcy, D, D, (1, 1, 1), 1.0, 0, "BLEND")
    blit(base, "uf2_inner", rcx, rcy, D, D, (0, 0, 0), st * 0.85, 0, "BLEND")
    blit(base, "uf2_inner", rcx, rcy, D, D, (1, 0.2, 0.1), cb * 0.35)
    blit(base, "uf2_ringglow", rcx, rcy, D * 1.3, D * 1.3, g, min(1, 0.22 + 0.4 * heat + 0.25 * st))
    metal = tuple(0.70 + 0.30 * b for b in border)
    blit(base, "uf2_ring", rcx, rcy, D, D, metal, 1.0, 0, "BLEND")
    a = 0.7 + len(cls) * 0.4
    spx, spy = rcx + math.cos(a) * D * 0.45, rcy - math.sin(a) * D * 0.45
    blit(base, "glow", spx, spy, 26, 26, g, min(1, 0.45 + 0.55 * heat)); blit(base, "glow", spx, spy, 10, 10, (1, 1, 1), 0.8)
    bx, by = rcx + sx * 22, rcy + D / 2 - 8
    blit(base, "uf_badge", bx, by, 26, 26, metal, 1.0, 0, "BLEND")
    if cls == "ROGUE" and not mirrored:   # combo point gems
        for i in range(5):
            px_ = ox + D + 8 + 7 + i * 16; py_ = oy + HT + HH + 4 + 7
            blit(base, "uf2_pip_bg", px_, py_, 14, 14, (1, 1, 1), 1.0, 0, "BLEND")
            if i < (3 if state != "calm" else 0): blit(base, "uf2_pip", px_, py_, 10, 10, (1, 0.42, 0.22), 1.0, 0, "BLEND")
    if effect:
        parts = run(ns, effect, lua.table(*g), 6.0 if effect == "blade" else 2.2, "stealth" if st else None)
        for p in parts.values():
            blit(base, p["tex"], rcx + p["x"] * D / 70, rcy - p["y"] * D / 70, p["w"] * D / 70, p["h"] * D / 70,
                 (p["r"], p["g"], p["b"]), p["a"] * (heat if not st else 1), p["rot"], p["blend"])
    if st:   # fade into the shadows: cold grey and half see-through, with a shimmer
        bgc = np.array([0.11, 0.10, 0.09])
        gray = base.mean(axis=2, keepdims=True)
        base = base * 0.35 + gray * np.array([0.85, 0.86, 1.0]) * 0.65
        base = base * 0.55 + bgc * 0.45
        yy, xx = np.mgrid[0:PH * S, 0:PW * S].astype(np.float32)
        band = np.exp(-(((xx - yy * 0.6) - 170 * S) / (16 * S)) ** 2)[..., None]
        mask = ((np.abs(base - bgc).sum(axis=2) > 0.03))[..., None]
        base = np.clip(base + np.array([0.6, 0.58, 0.9]) * band * mask * 0.3, 0, 1)
        for size, ang in ((1.36, 0.4), (1.50, 3.6)):   # the ribbons stay clear of the fade
            blit(base, "uf2_ribbon", rcx, rcy, D * size, D * size, (0.09, 0.06, 0.15), 0.8, ang, "BLEND")
            blit(base, "uf2_ribbon_edge", rcx, rcy, D * size, D * size, (0.70, 0.52, 1), 0.9, ang)
    img = Image.fromarray((base * 255).astype("uint8"))
    d = ImageDraw.Draw(img)
    fb = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
    f1, f2, f3 = ImageFont.truetype(fb, 13 * S), ImageFont.truetype(fb, 10 * S), ImageFont.truetype(fb, 11 * S)
    c255 = tuple(int(c * 255) for c in (ncol or ccol))
    if st: c255 = tuple(int((0.3 * c + 0.7 * g2) * 255) for c, g2 in zip(ncol or ccol, (0.7, 0.7, 0.78)))
    tw = (150, 150, 158) if st else (255, 255, 255)
    nx = (ox + FW - D - 8) if mirrored else (ox + D + 8)
    d.text((nx * S, (oy + 11) * S), name or cname, fill=c255, anchor="rm" if mirrored else "lm", font=f1, stroke_width=S, stroke_fill=(0, 0, 0))
    if elite:
        d.text(((ox + 14) * S, (oy + 11) * S), "Elite", fill=(255, 205, 77), anchor="lm", font=f2, stroke_width=S, stroke_fill=(0, 0, 0))
    d.text((bx * S, by * S), "60", fill=(255, 210, 0), anchor="mm", font=f2)
    d.text(((cx0 + cw / 2) * S, (oy + HT + 14) * S), "4,423 / 4,423", fill=tw, anchor="mm", font=f2, stroke_width=1, stroke_fill=(0, 0, 0))
    d.text(((cx0 + cw / 2) * S, (oy + HT + 32) * S), "110 / 110", fill=tw, anchor="mm", font=f2, stroke_width=1, stroke_fill=(0, 0, 0))
    if label:
        d.text((12 * S, 8 * S), label, fill=(210, 210, 220), anchor="lt", font=f3)
    return img

if __name__ == "__main__":
    mode = sys.argv[2] if len(sys.argv) > 2 else "classes"
    if mode == "states":
        tiles = [frame("ROGUE", "calm", label="Out of combat", name="Rose"),
                 frame("ROGUE", "stealth", label="In stealth", name="Rose"),
                 frame("ROGUE", "combat", label="In combat (3 combo points)", name="Rose"),
                 frame("MOB", None, mirrored=True, elite=True, label="Elite target", name="Blackrock Warlord", ncol=(1, 0.3, 0.25),
                       theme=("gold", (1.0, 0.8, 0.3), (1.0, 0.25, 0.2), (1, 0.3, 0.25), "Blackrock Warlord"))]
        cols = 2
    else:
        order = ["ROGUE", "MAGE", "WARLOCK", "PRIEST", "PALADIN", "DRUID", "SHAMAN", "HUNTER", "WARRIOR"]
        tiles = [frame(c, "calm", label=c.title()) for c in order]
        cols = 3
    sheet = Image.new("RGB", (cols * PW * S, math.ceil(len(tiles) / cols) * PH * S), (12, 12, 16))
    for i, t in enumerate(tiles):
        sheet.paste(t, ((i % cols) * PW * S, (i // cols) * PH * S))
    sheet.save(sys.argv[1])
    print("saved")
