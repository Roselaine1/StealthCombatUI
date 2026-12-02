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
run = lua.eval('''function(ns, effect, glow, seconds)
  math.randomseed(#effect * 13)
  local fx = Frame("Frame")
  fx.live, fx.pool, fx.W, fx.acc = {}, {}, 64, 0
  fx.style = { color = glow }
  local e = ns.UF_EFFECTS[effect]
  local t = 0
  while t < seconds do
    fx.acc = fx.acc + (1/60) * e.rate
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
    "ROGUE": ("smoke", (0.42, 0.38, 0.50), (0.55, 0.30, 0.90), (1, 0.96, 0.41), "Rose"),
    "MAGE": ("arcane", (0.45, 0.60, 0.95), (0.80, 0.45, 1.00), (0.25, 0.78, 0.92), "Mage"),
    "WARLOCK": ("fel", (0.40, 0.55, 0.30), (0.40, 1.00, 0.30), (0.53, 0.53, 0.93), "Warlock"),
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

def blit(base, name, cx, cy, w, h, col=(1, 1, 1), a=1.0, rot=0.0, blend="ADD"):
    w, h = max(1, int(w * S)), max(1, int(h * S))
    im = tex(name).resize((w, h), Image.BILINEAR)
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

FW, FH = 330, 112
CW, CH, P, PAD = 300, 84, 70, 7
def frame(cls):
    effect, border, glow, ccol, name = THEMES[cls]
    base = np.zeros((FH * S, FW * S, 3), np.float32)
    base[:] = np.array([0.10, 0.11, 0.09])  # world behind
    cx0, cy0 = 15, 14                       # card top-left
    ccx, ccy = cx0 + CW / 2, cy0 + CH / 2
    blit(base, "uf_card_glow", ccx, ccy, CW + 28, CH + 28, glow, 0.5)
    blit(base, "uf_card", ccx, ccy, CW, CH, (0.07, 0.07, 0.09), 0.93, 0, "BLEND")
    blit(base, "uf_card", ccx, ccy, CW, CH, glow, 0.10)
    blit(base, "uf_card_edge", ccx, ccy, CW, CH, border, 0.8)
    # portrait
    px, py = cx0 + PAD, cy0 + (CH - P) / 2
    pcx, pcy = px + P / 2, py + P / 2
    blit(base, "glow", pcx, pcy, P * 1.9, P * 1.9, glow, 0.45)
    for i in range(int(P)):
        k = i / P
        rect(base, px, py + i, P, 1, tuple(g * (0.3 - 0.22 * k) for g in glow))
    if effect == "arcane":
        blit(base, "rune", pcx, pcy, P * 1.5, P * 1.5, glow, 0.6, 0.4)
    if effect == "holy":
        for i in range(6):
            ang = 0.3 + i / 6 * 2 * math.pi; ln = P * 0.95
            blit(base, "ray", pcx + math.cos(ang) * ln / 2, pcy - math.sin(ang) * ln / 2, P * 0.3, ln, glow, 0.45, ang - math.pi / 2)
    blit(base, "glow", pcx, pcy + 8, 50, 54, (0.55, 0.5, 0.45), 0.9, 0, "BLEND")
    blit(base, "glow", pcx, pcy - 6, 34, 34, (0.75, 0.65, 0.6), 1.0, 0, "BLEND")
    blit(base, "uf_corner", pcx, pcy, P, P, (0.07, 0.07, 0.09), 1.0, 0, "BLEND")
    blit(base, "uf_rim", pcx, pcy, P, P, border, 1.0)
    # content
    qx = px + P + 10; qw = CW - (PAD + P + 10) - (PAD + 4)
    rect(base, qx, cy0 + 30, qw, 20, (0.0, 0.0, 0.0), 0.55)
    blit(base, "uf_bar", qx + qw / 2, cy0 + 40, qw, 20, (0.18, 0.78, 0.30), 1.0, 0, "BLEND")
    pc = (1, 0.85, 0.2) if cls == "ROGUE" else ((0.8, 0.15, 0.1) if cls == "WARRIOR" else (0.0, 0.55, 1.0))
    blit(base, "uf_bar", qx + qw / 2, cy0 + 59.5, qw, 11, pc, 1.0, 0, "BLEND")
    blit(base, "uf_pill", qx + qw - 17, cy0 + 16.5, 34, 17, border, 1.0, 0, "BLEND")
    # the travelling edge light and a sheen
    t = 0.18 + 0.1 * len(cls) % 1
    import random
    ex, ey = cx0 + CW * 0.62, cy0 + 3
    blit(base, "glow", ex, ey, 34, 34, glow, 1.0)
    blit(base, "glow", ex, ey, 14, 14, (1, 1, 1), 0.8)
    for p in run(ns, effect, lua.table(*glow), 2.0).values():
        blit(base, p["tex"], pcx + p["x"], pcy - p["y"], p["w"], p["h"], (p["r"], p["g"], p["b"]), p["a"], p["rot"], p["blend"])
    img = Image.fromarray((base * 255).astype("uint8"))
    d = ImageDraw.Draw(img)
    try:
        f1 = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 13 * S)
        f2 = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 10 * S)
    except Exception:
        f1 = f2 = None
    c255 = tuple(int(c * 255) for c in ccol)
    d.text((qx * S, (cy0 + 16) * S), name, fill=c255, anchor="lm", font=f1)
    d.text(((qx + qw - 17) * S, (cy0 + 16.5) * S), "60", fill=(255, 210, 0), anchor="mm", font=f2)
    d.text(((qx + qw / 2) * S, (cy0 + 40) * S), "4,708 / 4,708", fill=(255, 255, 255), anchor="mm", font=f2)
    d.text(((qx + qw / 2) * S, (cy0 + 59.5) * S), "110 / 110" if cls in ("ROGUE", "WARRIOR") else "3,240 / 3,240", fill=(255, 255, 255), anchor="mm", font=f2)
    return img

order = ["ROGUE", "MAGE", "WARLOCK", "PRIEST", "PALADIN", "DRUID", "SHAMAN", "HUNTER", "WARRIOR"]
cols = 3
sheet = Image.new("RGB", (cols * FW * S, math.ceil(len(order) / cols) * FH * S), (12, 12, 16))
for i, c in enumerate(order):
    sheet.paste(frame(c), ((i % cols) * FW * S, (i // cols) * FH * S))
sheet.save(sys.argv[1])
print("saved")
