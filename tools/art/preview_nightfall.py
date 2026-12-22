"""Runs the real Nightfall pop-up code (Nightfall.lua) offline and draws what it shows, at three
moments (bursting in, looping, fading out), over a neutral background and a bright one (snow,
daylight: hard texture edges show there first), with a stand-in figure where your character
stands. Writes docs/nightfall-preview.png.

Run:  python3 tools/art/preview_nightfall.py   (needs lupa, numpy and Pillow)
"""
import os
import numpy as np
from lupa import LuaRuntime
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
ADDON = os.path.join(ROOT, "StealthCombatUI")
SW, SH = 960, 540  # one panel, a 16:9 screen

toc = open(os.path.join(ADDON, "StealthCombatUI_Forever.toc"), encoding="utf-8").read()
files = [l.strip() for l in toc.splitlines() if l.strip().endswith(".lua")]
srcs = {f: open(os.path.join(ADDON, f), encoding="utf-8").read() for f in files}
mocks = 'MOCK_CLASS = "WARLOCK"\n' + open(os.path.join(ROOT, "tests", "mocks.lua")).read()

lua = LuaRuntime(unpack_returned_tuples=True)
load = lua.eval('''function(mocks, names, srcs)
  assert(load(mocks, "mocks"))()
  local ns = {}
  for i = 1, #names do assert(load(srcs[names[i]], names[i]))("StealthCombatUI", ns) end
  fire("ADDON_LOADED", "StealthCombatUI")
  math.randomseed(17)
  return ns
end''')
ns = load(mocks, lua.table(*files), lua.table_from(srcs))
snap = lua.eval('''function(ns, seconds, fadeAfter)
  local N = ns.Nightfall
  N.Test()
  local function run(s) for _ = 1, math.floor(s * 60 + 0.5) do clock = clock + 1/60; local u = N.frame:GetScript("OnUpdate"); if u then u(N.frame, 1/60) end end end
  run(seconds)
  if fadeAfter then clock = N.testUntil + 0.01; run(fadeAfter) end
  local out = {}
  local function add(t)
    if t.shown == false or not t.texture or not t.w then return end
    local a = t.anchors and t.anchors[#t.anchors]
    out[#out + 1] = { tex = t.texture, w = t.w, h = t.h, x = a and a[4] or 0, y = a and a[5] or 0, alpha = t.alpha or 1,
      mirror = t.texCoord and t.texCoord[1] == 1, col = t.col }
  end
  for _, s in ipairs({ N.left, N.right }) do add(s.smoke) end
  add(N.ring)
  for _, s in ipairs({ N.left, N.right }) do add(s.flare) end
  for _, w in ipairs(N.wisps) do add(w) end
  add(N.flash)
  return out, N.frame:GetAlpha(), N.state
end''')

cache = {}
def texture(path):
    name = path.split("\\")[-1]
    if name not in cache:
        cache[name] = np.asarray(Image.open(os.path.join(ADDON, "Textures", name + ".tga")).convert("RGBA"), np.float32) / 255
    return cache[name], name

def background(base):
    img = np.ones((SH, SW, 3), np.float32) * np.array(base, np.float32)
    yy = np.linspace(0, 1, SH)[:, None, None]
    img *= 0.85 + 0.25 * (1 - yy)                       # a little lighter up top
    pil = Image.fromarray((img * 255).astype(np.uint8))
    d = ImageDraw.Draw(pil)                             # a stand-in figure where your character stands
    cx, cy = SW // 2, SH // 2
    d.ellipse([cx - 18, cy - 112, cx + 18, cy - 72], fill=(28, 26, 32))
    d.polygon([(cx - 34, cy - 70), (cx + 34, cy - 70), (cx + 46, cy + 62), (cx - 46, cy + 62)], fill=(28, 26, 32))
    d.ellipse([cx - 70, cy + 52, cx + 70, cy + 74], fill=(40, 40, 44))
    return np.asarray(pil, np.float32) / 255

def render(seconds, fadeAfter=None, base=(0.33, 0.34, 0.36)):
    layers, falpha, state = snap(ns, seconds, fadeAfter)
    img = background(base)
    k = SH / 100.0  # the mock UIParent is 100 units tall
    for i in range(1, len(layers) + 1):
        L = layers[i]
        tex, name = texture(L["tex"])
        w, h = max(1, int(L["w"] * k)), max(1, int(L["h"] * k))
        im = Image.fromarray((tex * 255).astype(np.uint8), "RGBA").resize((w, h), Image.BICUBIC)
        if L["mirror"]:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        t = np.asarray(im, np.float32) / 255
        col = np.array([L["col"][1], L["col"][2], L["col"][3]], np.float32) if L["col"] else np.ones(3, np.float32)
        rgb, a = t[..., :3] * col, t[..., 3] * L["alpha"] * falpha
        cx, cy = SW / 2 + L["x"] * k, SH / 2 - L["y"] * k
        x0, y0 = int(cx - w / 2), int(cy - h / 2)
        xa, ya, xb, yb = max(0, x0), max(0, y0), min(SW, x0 + w), min(SH, y0 + h)
        if xa >= xb or ya >= yb:
            continue
        rgb, a = rgb[ya - y0:yb - y0, xa - x0:xb - x0], a[ya - y0:yb - y0, xa - x0:xb - x0, None]
        dst = img[ya:yb, xa:xb]
        if name == "nightfall_smoke":
            img[ya:yb, xa:xb] = dst * (1 - a) + rgb * a
        else:
            img[ya:yb, xa:xb] = np.clip(dst + rgb * a, 0, 1)
    pil = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    ImageDraw.Draw(pil).text((12, 10), "%s (%.2f s)" % (state, seconds if fadeAfter is None else fadeAfter), fill=(230, 230, 230))
    return pil

sheet = Image.new("RGB", (SW * 3 + 8, SH * 2 + 4), (10, 10, 10))
for row, base in enumerate([(0.33, 0.34, 0.36), (0.80, 0.82, 0.84)]):
    for i, p in enumerate([render(0.10, None, base), render(1.6, None, base), render(1.6, 0.12, base)]):
        sheet.paste(p, (i * (SW + 4), row * (SH + 4)))
out = os.path.join(ROOT, "docs", "nightfall-preview.png")
sheet.save(out)
print("wrote", os.path.normpath(out))
