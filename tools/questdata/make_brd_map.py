# Draws StealthCombatUI/Textures/brd_map.tga, a top-down map of the part of Blackrock Depths the
# pickpocket route covers, and StealthCombatUI/BRDMapData.lua with where its corners are in the world.
# Forever's client has no map of BRD, so this one is drawn from the cMaNGOS classic-db (GPLv3, like
# this addon): every creature and object spawn in BRD and every patrol path, painted as floor (higher
# floors lighter, drawn over lower ones), smoothed, with an outline. Nothing of Blizzard's is used.
#
# Usage: python3 tools/questdata/make_brd_map.py <ClassicDB_*.sql.gz>
import gzip, os, re, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops
sys.path.insert(0, os.path.dirname(__file__))
from sqlrows import load
ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI")
sql = gzip.open(sys.argv[1], "rt", encoding="utf-8", errors="replace").read()
data, cols = load(sql, ["creature", "gameobject", "creature_movement", "creature_movement_template"])
def rows(t):
    ix={c:i for i,c in enumerate(cols[t])}
    for r in data[t]: yield {c:r[i] for c,i in ix.items()}
cre=[r for r in rows('creature') if r['map']==230]
go=[r for r in rows('gameobject') if r['map']==230]
guids={r['guid']:r for r in cre}; ids={r['id'] for r in cre}
paths={}
for r in rows('creature_movement'):
    if r['Id'] in guids: paths.setdefault(('g',r['Id']),[]).append((r['Point'],r['PositionX'],r['PositionY'],r['PositionZ']))
for r in rows('creature_movement_template'):
    if r['Entry'] in ids: paths.setdefault(('t',r['Entry'],r['PathId']),[]).append((r['Point'],r['PositionX'],r['PositionY'],r['PositionZ']))
# area: the route's stops, with a margin, square
s=open(os.path.join(ROOT, 'BRDRouteData.lua')).read()
stops=[(float(a),float(b)) for a,b in re.findall(r'^        \{ ([-\d.]+), ([-\d.]+),', s, re.M)]
cx=(min(p[0] for p in stops)+max(p[0] for p in stops))/2; cy=(min(p[1] for p in stops)+max(p[1] for p in stops))/2
half=max(max(p[0] for p in stops)-min(p[0] for p in stops), max(p[1] for p in stops)-min(p[1] for p in stops))/2+45
N=512
X0,X1,Y0,Y1=cx+half,cx-half,cy+half,cy-half   # top = north (x high), left = west (y high)
def P(x,y): return ((Y0-y)/(Y0-Y1)*N, (X0-x)/(X0-X1)*N)
yd=N/(2*half)
ZLO,ZHI=-80,-20
def shade(z): t=max(0,min(1,(z-ZLO)/(ZHI-ZLO))); return int(70+150*t)
items=[]
for r in cre: items.append(('d',r['position_z'],r['position_x'],r['position_y'],9))
for r in go: items.append(('d',r['position_z'],r['position_x'],r['position_y'],6))
for k,pts in paths.items():
    pts.sort()
    for a,b in zip(pts,pts[1:]):
        if ((a[1]-b[1])**2+(a[2]-b[2])**2)**.5<60: items.append(('l',(a[3]+b[3])/2,a[1],a[2],b[1],b[2]))
    for p in pts: items.append(('d',p[3],p[1],p[2],7))
items.sort(key=lambda t:t[1])
floor=Image.new('L',(N,N),0); d=ImageDraw.Draw(floor)
for it in items:
    c=shade(it[1])
    if it[0]=='d':
        (u,v)=P(it[2],it[3]); r=it[4]*yd
        d.ellipse([u-r,v-r,u+r,v+r],fill=c)
    else:
        a=P(it[2],it[3]); b=P(it[4],it[5]); d.line([a,b],fill=c,width=max(2,int(9*yd)))
floor=floor.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(3))
mask=floor.point(lambda v:255 if v>40 else 0)
edge=ImageChops.subtract(mask.filter(ImageFilter.MaxFilter(3)),mask.filter(ImageFilter.MinFilter(3)))
tone=floor.point(lambda v:v)
img=Image.new('RGBA',(N,N),(0,0,0,0))
base=Image.merge('RGBA',[tone.point(lambda v:int(v*0.55)),tone.point(lambda v:int(v*0.58)),tone.point(lambda v:int(v*0.68)),mask.point(lambda v:int(v*0.95))])
img=Image.alpha_composite(img,base)
outline=Image.merge('RGBA',[edge.point(lambda v:170),edge.point(lambda v:150),edge.point(lambda v:110),edge])
img=Image.alpha_composite(img,outline)
img.save(os.path.join(ROOT, "Textures", "brd_map.tga"))
with open(os.path.join(ROOT, "BRDMapData.lua"), "w", encoding="utf-8") as f:
    f.write("-- Made by tools/questdata/make_brd_map.py (from the cMaNGOS classic-db, GPLv3). Don't edit by hand.\n")
    f.write("-- Our own drawn map of the route's part of Blackrock Depths: its texture and where its corners\n")
    f.write("-- are in the world (tl: top-left, north-west; br: bottom-right, south-east).\nlocal _, ns = ...\n")
    f.write("ns.BRD_DRAWN_MAP = { file = \"Interface\\\\AddOns\\\\StealthCombatUI\\\\Textures\\\\brd_map\", tl = { x = %.1f, y = %.1f }, br = { x = %.1f, y = %.1f } }\n" % (X0, Y0, X1, Y1))
if len(sys.argv) > 2:
    # preview with the loop route over it
    pv=Image.new('RGBA',(N,N),(10,13,22,255)); pv=Image.alpha_composite(pv,img); dd=ImageDraw.Draw(pv)
    a=s.index('  loop = {'); b=s.index('  full = {')
    loop=[(float(x),float(y)) for x,y in re.findall(r'^        \{ ([-\d.]+), ([-\d.]+),', s[a:b], re.M)]
    prev=None
    for x,y in loop:
        p=P(x,y)
        if prev: dd.line([prev,p],fill=(120,140,220,255),width=1)
        dd.ellipse([p[0]-3,p[1]-3,p[0]+3,p[1]+3],fill=(255,200,80,255)); prev=p
    pv.resize((N*2,N*2)).save(sys.argv[2])
    