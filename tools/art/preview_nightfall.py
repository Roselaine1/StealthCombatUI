"""Runs the real Nightfall pop-up code (Nightfall.lua) offline and draws what it shows, so the
mist's look and motion can be judged without the game:

  docs/nightfall-preview.png  8 moments (billowing in, swirling, dispersing) over a dark and a
                              bright background (hard edges and seams show first on bright)
  docs/nightfall-preview.gif  the same, moving: it billows in, swirls, then disperses

A stand-in figure marks where your character stands.
Run:  python3 tools/art/preview_nightfall.py   (needs lupa, numpy, scipy and Pillow)
"""
import os
import numpy as np
from lupa import LuaRuntime
from PIL import Image, ImageDraw
from scipy.ndimage import map_coordinates

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
ADDON = os.path.join(ROOT, "StealthCombatUI")
SW, SH = 480, 270  # one panel, a 16:9 screen
DARK, BRIGHT = (0.10, 0.11, 0.13), (0.78, 0.80, 0.82)

toc = open(os.path.join(ADDON, "StealthCombatUI_Forever.toc"), encoding="utf-8").read()
files = [l.strip() for l in toc.splitlines() if l.strip().endswith(".lua")]
srcs = {f: open(os.path.join(ADDON, f), encoding="utf-8").read() for f in files}
mocks = 'MOCK_CLASS = "WARLOCK"\n' + open(os.path.join(ROOT, "tests", "mocks.lua")).read()

lua = LuaRuntime(unpack_returned_tuples=True)
ns = lua.eval('''function(mocks, names, srcs)
  assert(load(mocks, "mocks"))()
  local ns = {}
  for i = 1, #names do assert(load(srcs[names[i]], names[i]))("StealthCombatUI", ns) end
  fire("ADDON_LOADED", "StealthCombatUI")
  math.randomseed(17)
  return ns
end''')(mocks, lua.table(*files), lua.table_from(srcs))
start = lua.eval('function(ns) ns.Nightfall.Test() end')
advance = lua.eval('''function(ns, s)
  local N = ns.Nightfall
  for _ = 1, math.floor(s * 60 + 0.5) do
    clock = clock + 1/60
    local u = N.frame:GetScript("OnUpdate"); if u then u(N.frame, 1/60) end
  end
end''')
consume = lua.eval('function(ns) local N = ns.Nightfall; N.testUntil = clock; N.Check(true) end')
collect = lua.eval('''function(ns)
  local N = ns.Nightfall
  local out = {}
  if not N.frame:IsShown() then return out, 0, "hidden" end
  for _, w in ipairs(N.wisps) do
    for _, pair in ipairs(w) do
      for j = 1, 2 do
        local t = pair[j]
        local a = t.anchors[#t.anchors]
        local c = t.texCoord -- left, right, top, bottom
        out[#out + 1] = { tex = "wisps", w = t.w, h = t.h, x = a[4], y = a[5], alpha = t.alpha,
          ulx = c[1], uly = c[3], llx = c[1], lly = c[4], urx = c[2], ury = c[3],
          add = pair.look[2] == "ADD", r = t.col[1], g = t.col[2], b = t.col[3] }
      end
    end
  end
  for _, p in ipairs(N.puffs) do
    for _, t in ipairs({ p.a, p.b }) do
      local a = t.anchors[#t.anchors]
      local c = t.texCoord -- the four corners, as the game gets them: UL, LL, UR, LR
      out[#out + 1] = { tex = "mist", w = t.w, h = t.w, x = a[4], y = a[5], alpha = t.alpha,
        ulx = c[1], uly = c[2], llx = c[3], lly = c[4], urx = c[5], ury = c[6],
        add = p.kind[3] == "ADD", r = t.col[1], g = t.col[2], b = t.col[3] }
    end
  end
  return out, N.frame:GetAlpha(), N.state
end''')

ATLAS = {name: np.asarray(Image.open(os.path.join(ADDON, "Textures", "nightfall_%s.tga" % name)).convert("RGBA"), np.float32) / 255
         for name in ("mist", "wisps")}


def sample(atlas, L, sw, sh):
    """The quad's pixels, read from the atlas through its texture coordinates exactly as given
    to the game (corners UL, LL, UR; the fourth follows): turned, mirrored or plain alike."""
    s = (np.arange(sw) + 0.5)[None, :] / sw
    t = (np.arange(sh) + 0.5)[:, None] / sh
    u = L["ulx"] + s * (L["urx"] - L["ulx"]) + t * (L["llx"] - L["ulx"])
    v = L["uly"] + s * (L["ury"] - L["uly"]) + t * (L["lly"] - L["uly"])
    H, W = atlas.shape[:2]
    coords = [v * H - 0.5, u * W - 0.5]
    return np.dstack([map_coordinates(atlas[..., ch], coords, order=1, mode="nearest") for ch in range(4)])
WISPS = os.environ.get("NO_WISPS") is None  # NO_WISPS=1: the procedural mist alone, to compare

def background(base):
    img = np.ones((SH, SW, 3), np.float32) * np.array(base, np.float32)
    img *= (0.85 + 0.25 * (1 - np.linspace(0, 1, SH)))[:, None, None]
    pil = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    d = ImageDraw.Draw(pil)
    cx, cy = SW // 2, SH // 2
    fig = (70, 64, 60) if base == DARK else (40, 36, 34)
    d.ellipse([cx - 9, cy - 56, cx + 9, cy - 36], fill=fig)
    d.polygon([(cx - 17, cy - 35), (cx + 17, cy - 35), (cx + 23, cy + 31), (cx - 23, cy + 31)], fill=fig)
    return np.asarray(pil, np.float32) / 255

def render(base, label):
    layers, falpha, state = collect(ns)
    img = background(base)
    k = SH / 100.0  # the mock UIParent is 100 units tall
    for i in range(1, len(layers) + 1):
        L = layers[i]
        a = L["alpha"] * falpha
        if a < 0.004:
            continue
        if L["tex"] == "wisps" and not WISPS:
            continue
        sw, sh = max(2, int(L["w"] * k)), max(2, int(L["h"] * k))
        t = sample(ATLAS[L["tex"]], L, sw, sh)
        rgb = t[..., :3] * np.array([L["r"], L["g"], L["b"]], np.float32)
        al = t[..., 3:] * a
        x0, y0 = int(SW / 2 + L["x"] * k - sw / 2), int(SH / 2 - L["y"] * k - sh / 2)
        xa, ya, xb, yb = max(0, x0), max(0, y0), min(SW, x0 + sw), min(SH, y0 + sh)
        if xa >= xb or ya >= yb:
            continue
        rgb, al = rgb[ya - y0:yb - y0, xa - x0:xb - x0], al[ya - y0:yb - y0, xa - x0:xb - x0]
        dst = img[ya:yb, xa:xb]
        img[ya:yb, xa:xb] = np.clip(dst + rgb * al, 0, 1) if L["add"] else dst * (1 - al) + rgb * al
    pil = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    if label:
        ImageDraw.Draw(pil).text((6, 4), "%s %s" % (label, state), fill=(220, 220, 220) if base == DARK else (30, 30, 30))
    return pil

# the still sheet: 8 moments over ~2 s (billow in, swirl, disperse), dark row and bright row
moments = [(0.10, None), (0.25, None), (0.45, None), (0.90, None), (1.40, None), (1.90, None), (0.15, "out"), (0.35, "out")]
sheet = Image.new("RGB", (SW * 8 + 14, SH * 2 + 2), (0, 0, 0))
for row, base in enumerate([DARK, BRIGHT]):
    lua.execute("math.randomseed(17)")
    start(ns)
    now, consumed = 0.0, False
    for i, (when, kind) in enumerate(moments):
        if kind == "out" and not consumed:
            consume(ns); consumed, now = True, 0.0
        advance(ns, when - now); now = when
        sheet.paste(render(base, "%.2fs" % when), (i * (SW + 2), row * (SH + 2)))
SUFFIX = "" if WISPS else "-nowisps"
out = os.path.join(ROOT, "docs", "nightfall-preview%s.png" % SUFFIX)
sheet.save(out)

# the animation: 15 frames a second, dark and bright side by side
frames = []
lua.execute("math.randomseed(17)")
start(ns)
for i in range(60):
    if i == 45:
        consume(ns)
    advance(ns, 1 / 15)
    pair = Image.new("RGB", (SW * 2 + 2, SH), (0, 0, 0))
    pair.paste(render(DARK, None), (0, 0))
    pair.paste(render(BRIGHT, None), (SW + 2, 0))
    pair = pair.resize((pair.width * 3 // 4, pair.height * 3 // 4), Image.LANCZOS)
    frames.append(pair.quantize(colors=160, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.FLOYDSTEINBERG))
gif = os.path.join(ROOT, "docs", "nightfall-preview%s.gif" % SUFFIX)
frames[0].save(gif, save_all=True, append_images=frames[1:], duration=67, loop=0, optimize=True)
print("wrote", os.path.normpath(out), "and", os.path.normpath(gif))
