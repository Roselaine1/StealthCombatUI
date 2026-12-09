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
N=1024
X0,X1,Y0,Y1=cx+half,cx-half,cy+half,cy-half   # top = north (x high), left = west (y high)
def P(x,y): return ((Y0-y)/(Y0-Y1)*N, (X0-x)/(X0-X1)*N)
yd=N/(2*half)                                  # pixels per yard
# floors in height bands: a level reads as one tone, and where levels meet there's an edge
BANDS=[(-200,-60,0),(-60,-45,1),(-45,-30,2),(-30,99,3)]
def band(z):
    for lo,hi,b in BANDS:
        if lo<=z<hi: return b
    return 3
items=[]
for r in cre: items.append(('d',r['position_z'],r['position_x'],r['position_y'],7))
for r in go: items.append(('d',r['position_z'],r['position_x'],r['position_y'],5))
for k,pts in paths.items():
    pts.sort()
    for a,b in zip(pts,pts[1:]):
        if ((a[1]-b[1])**2+(a[2]-b[2])**2)**.5<60: items.append(('l',(a[3]+b[3])/2,a[1],a[2],b[1],b[2]))
    for p in pts: items.append(('d',p[3],p[1],p[2],6))
items.sort(key=lambda t:t[1])
def paint(img, it, fill, grow=0):
    d=ImageDraw.Draw(img)
    if it[0]=='d':
        (u,v)=P(it[2],it[3]); r=(it[4]+grow)*yd
        d.ellipse([u-r,v-r,u+r,v+r],fill=fill)
    else:
        a=P(it[2],it[3]); b=P(it[4],it[5]); w=int((8+2*grow)*yd)
        d.line([a,b],fill=fill,width=max(2,w))
        for q in (a,b): d.ellipse([q[0]-w/2,q[1]-w/2,q[0]+w/2,q[1]+w/2],fill=fill)
# which band covers each pixel (higher drawn last, so it wins where floors overlap)
level=Image.new('L',(N,N),0)
for it in items: paint(level,it,40+50*band(it[1]))
def close(im, k): # fill small gaps and holes, then trim back
    return im.filter(ImageFilter.MaxFilter(k)).filter(ImageFilter.MinFilter(k))
level=close(level,15)
mask=level.point(lambda v:255 if v>0 else 0)
mask=close(mask,21)
# drop specks: anything smaller than a small room
import collections
px=mask.load(); seen=set()
for y0 in range(N):
    for x0 in range(N):
        if px[x0,y0] and (x0,y0) not in seen:
            comp=[]; q=collections.deque([(x0,y0)]); seen.add((x0,y0))
            while q:
                x,y=q.popleft(); comp.append((x,y))
                for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
                    n=(x+dx,y+dy)
                    if 0<=n[0]<N and 0<=n[1]<N and px[n] and n not in seen: seen.add(n); q.append(n)
            if len(comp) < (18*yd)**2:
                for c in comp: px[c]=0
mask=mask.filter(ImageFilter.GaussianBlur(1.2)).point(lambda v:255 if v>127 else 0)
lv=level.filter(ImageFilter.MedianFilter(5)).load(); mk=mask.load()
# tones: dark slate floors, lighter as they rise; brass outline; a fainter line where levels meet
TONE={0:(38,44,60),1:(52,60,80),2:(70,80,104),3:(92,104,132)}
img=Image.new('RGBA',(N,N),(0,0,0,0)); ip=img.load()
for y in range(N):
    for x in range(N):
        if mk[x,y]:
            b=max(0,min(3,round((lv[x,y]-40)/50))) if lv[x,y] else 0
            r,g,bb=TONE[b]; ip[x,y]=(r,g,bb,240)
inner=mask.filter(ImageFilter.MinFilter(5))
edge=ImageChops.subtract(mask,inner)
lvl=Image.new('L',(N,N),0); lp=lvl.load()
for y in range(N):
    for x in range(N):
        if mk[x,y]: lp[x,y]=TONE[max(0,min(3,round((lv[x,y]-40)/50))) if lv[x,y] else 0][0]
steps=ImageChops.subtract(lvl.filter(ImageFilter.MaxFilter(3)),lvl.filter(ImageFilter.MinFilter(3))).point(lambda v:150 if v>8 else 0)
steps=ImageChops.multiply(steps,inner)
img=Image.alpha_composite(img,Image.merge('RGBA',[steps.point(lambda v:140),steps.point(lambda v:150),steps.point(lambda v:180),steps]))
img=Image.alpha_composite(img,Image.merge('RGBA',[edge.point(lambda v:196),edge.point(lambda v:164),edge.point(lambda v:98),edge]))
img.save(os.path.join(ROOT, "Textures", "brd_map.tga"))
# where a world spot lands on the picture, in its pixels: px = m1*x + m2*y + m3, py = m4*x + m5*y + m6
sy, sx = N / (Y0 - Y1), N / (X0 - X1)
M = (0.0, -sy, sy * Y0, -sx, 0.0, sx * X0)
with open(os.path.join(ROOT, "BRDMapData.lua"), "w", encoding="utf-8") as f:
    f.write("-- Made by tools/questdata/make_brd_map.py (from the cMaNGOS classic-db, GPLv3). Don't edit by hand.\n")
    f.write("-- Our own drawn map of the route's part of Blackrock Depths, and where a world spot lands on it\n")
    f.write("-- (in its pixels: px = m1*x + m2*y + m3, py = m4*x + m5*y + m6). The fallback under the route.\nlocal _, ns = ...\n")
    f.write("ns.BRD_IMAGE_MAPS = ns.BRD_IMAGE_MAPS or {}\n")
    f.write("ns.BRD_IMAGE_MAPS.drawn = { file = \"Interface\\\\AddOns\\\\StealthCombatUI\\\\Textures\\\\brd_map\", w = %d, h = %d,\n" % (N, N))
    f.write("    m = { %.6f, %.6f, %.3f, %.6f, %.6f, %.3f } }\n" % M)
if len(sys.argv) > 2:
    # preview with the loop route over it
    pv=Image.new('RGBA',(N,N),(10,13,22,255)); pv=Image.alpha_composite(pv,img); dd=ImageDraw.Draw(pv)
    a=s.index('  loop = {'); b=s.index('  full = {')
    loop=[(float(x),float(y)) for x,y in re.findall(r'^        \{ ([-\d.]+), ([-\d.]+),', s[a:b], re.M)]
    prev=None
    for x,y in loop:
        p=P(x,y)
        if prev: dd.line([prev,p],fill=(120,140,220,255),width=1)
        dd.ellipse([p[0]-5,p[1]-5,p[0]+5,p[1]+5],fill=(255,200,80,255)); prev=p
    E=P(458.3,26.5); dd.line([E,P(*loop[0])],fill=(110,230,130,255),width=3)
    dd.line([P(*loop[-1]),E],fill=(230,110,110,140),width=2)
    dd.ellipse([E[0]-9,E[1]-9,E[0]+9,E[1]+9],outline=(110,230,130,255),width=3); dd.text((E[0]+12,E[1]-8),"START",fill=(110,230,130,255))
    L=P(*loop[-1]); dd.ellipse([L[0]-9,L[1]-9,L[0]+9,L[1]+9],outline=(240,100,100,255),width=3); dd.text((L[0]+12,L[1]-8),"END",fill=(240,100,100,255))
    pv.save(sys.argv[2])
    