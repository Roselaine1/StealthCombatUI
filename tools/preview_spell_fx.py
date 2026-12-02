# Runs the real SpellFX code offline and draws what its textures would show.
import sys, os, math
from lupa import LuaRuntime
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
addon = os.path.join(HERE, "..", "StealthCombatUI")
toc = open(os.path.join(addon, "StealthCombatUI_Forever.toc"), encoding="utf-8").read()
files = [l.strip() for l in toc.splitlines() if l.strip().endswith(".lua")]
lua = LuaRuntime(unpack_returned_tuples=True)
mocks = 'MOCK_CLASS = "MAGE"\n' + open(os.path.join(HERE, "..", "tests", "mocks.lua")).read()
lua.execute(mocks.replace("return true", "", 1) if False else "")
env_loader = lua.eval('''function(mocks, names, srcs)
  assert(load(mocks, "mocks"))()
  -- record texture state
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
ns = env_loader(mocks, lua.table(*files), lua.table_from(srcs))
schools = ["fire", "frost", "arcane", "shadow", "holy", "nature", "lightning", "physical"]
run = lua.eval('''function(ns, school, holdTime, burstAfter)
  math.randomseed(#school * 7)
  local b = Frame("Button"); b.preview = true
  b.GetWidth = function() return 64 end
  ns.PlaySpellFX(b, school, "press"); ns.PlaySpellFX(b, school, "hold")
  local fx
  for _, f in ipairs(allFrames) do if f.button == b then fx = f end end
  local t = 0
  while t < holdTime do fx:GetScript("OnUpdate")(fx, 1/60); t = t + 1/60 end
  if burstAfter then
    ns.PlaySpellFX(b, school, "burst")
    local u = 0
    while u < burstAfter do local s = fx:GetScript("OnUpdate"); if s then s(fx, 1/60) end; u = u + 1/60 end
  end
  -- collect drawable textures: layers + particles
  local out = {}
  local function add(t)
    if t.shown ~= false and (t.alpha or 1) > 0.003 and t.tex then
      local x, y = 0, 0
      if t.pt then x, y = t.pt[4] or 0, t.pt[5] or 0 end
      table.insert(out, { tex = t.tex, x = x, y = y, w = t.w or 0, h = t.h or 0, rot = t.rot or 0,
        a = t.alpha or 1, r = t.col and t.col[1] or 1, g = t.col and t.col[2] or 1, bb = t.col and t.col[3] or 1,
        blend = t.blend or "ADD" })
    end
  end
  add(fx.back); add(fx.aura); for _, r in ipairs(fx.rays) do add(r) end; add(fx.edge); add(fx.inner)
  for _, p in ipairs(fx.live) do add(p.tex_obj) end
  return out
end''')
texcache = {}
def tex(path):
    name = path.split("\\")[-1]
    if name not in texcache:
        texcache[name] = Image.open(os.path.join(addon, "Textures", name + ".tga")).convert("RGBA")
    return texcache[name]
icons = None
CELL = 220
def draw(canvas, ox, oy, items, label):
    import numpy as np
    base = np.asarray(canvas).astype(np.float32) / 255
    # button: dark square with a lighter frame
    bx0, by0 = ox + CELL // 2 - 32, oy + CELL // 2 - 32
    base[by0:by0+64, bx0:bx0+64] = np.array([0.16, 0.13, 0.11])
    base[by0+3:by0+61, bx0+3:bx0+61] = np.array([0.28, 0.22, 0.17])
    for it in items:
        w, h = max(1, int(round(it["w"]))), max(1, int(round(it["h"])))
        im = tex(it["tex"]).resize((w, h), Image.BILINEAR)
        if abs(it["rot"]) > 1e-3:
            im = im.rotate(math.degrees(it["rot"]), resample=Image.BILINEAR, expand=True)
        arr = np.asarray(im).astype(np.float32) / 255
        col = np.array([it["r"], it["g"], it["bb"]])
        alpha = arr[..., 3:4] * it["a"]
        src = arr[..., :3] * col
        cx, cy = ox + CELL / 2 + it["x"], oy + CELL / 2 - it["y"]
        x0, y0 = int(round(cx - im.width / 2)), int(round(cy - im.height / 2))
        xa, ya, xb, yb = max(x0, ox), max(y0, oy), min(x0 + im.width, ox + CELL), min(y0 + im.height, oy + CELL)
        if xa >= xb or ya >= yb: continue
        s = src[ya-y0:yb-y0, xa-x0:xb-x0]; a = alpha[ya-y0:yb-y0, xa-x0:xb-x0]
        region = base[ya:yb, xa:xb]
        if it["blend"] == "ADD":
            region += s * a
        else:
            region[:] = region * (1 - a) + s * a
        np.clip(region, 0, 1, out=region)
    out = Image.fromarray((base * 255).astype("uint8"))
    canvas.paste(out)
from PIL import ImageDraw, ImageFont
W = CELL * len(schools)
img = Image.new("RGB", (W, CELL * 2 + 60), (14, 14, 22))
for i, s in enumerate(schools):
    draw(img, i * CELL, 30, list(run(ns, s, 0.8, None).values()), s)
    draw(img, i * CELL, 30 + CELL, list(run(ns, s, 0.5, 0.12).values()), s)
d = ImageDraw.Draw(img)
try: font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 18)
except Exception: font = None
for i, s in enumerate(schools):
    d.text((i * CELL + CELL / 2, 14), s.capitalize(), fill=(235, 225, 200), anchor="mm", font=font)
d.text((8, 30 + CELL - 22), "while casting", fill=(150, 150, 170), font=font)
d.text((8, 30 + 2 * CELL - 22), "as it goes off", fill=(150, 150, 170), font=font)
img.save(sys.argv[1])
print("saved")
