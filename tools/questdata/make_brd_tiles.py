# Writes StealthCombatUI/BRDTileData.lua: where each of the game's own Blackrock Depths minimap
# pictures goes, so the BRD route window can show the whole dungeon floor by floor, drawn by the game
# from its own files. Only numbers go in the addon: each picture's file number and where it lies.
#
# Where it comes from: WoW: Forever's own game data (product "wowf"), read through wago.tools:
#   Map.db2                -> BRD's layout file (WDT)
#   the WDT                -> BRD's building model (WMO) and where it sits (at the origin, unturned)
#   the WMO root           -> each room's ("group's") bounds, and the model's ID
#   WMOMinimapTexture.db2  -> the pictures of each room: room, block x, block y, file number
#   each picture's size    -> how much ground it covers
# How a picture lies, worked out and checked against BRD's spawn points (cMaNGOS):
#   * a room's pictures start at its minimum corner, 128 yards a block, 2 pixels a yard
#     (smaller rooms get one picture, its size the next power of two up);
#   * across a picture, columns run along the model's x and rows run against its y;
#   * the model's x and y are the world's, turned half round: world x = -x, world y = -y.
#
# Each room's floor height (for the stacked 2.5D view, the same for all its pictures so the room stays
# one sheet) is where BRD's mobs and objects stand in it (median height of the cMaNGOS spawns inside
# its bounds); a room with none gets its lowest point.
#
# Usage: python3 tools/questdata/make_brd_tiles.py <ClassicDB_*.sql.gz> [build]   (default: the build below)
import csv, gzip, io, os, struct, sys, time, urllib.request
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sqlrows import load

if len(sys.argv) < 2:
    raise SystemExit(__doc__ or "usage: make_brd_tiles.py <ClassicDB_*.sql.gz> [build]")
SQL = sys.argv[1]
BUILD = sys.argv[2] if len(sys.argv) > 2 else "1.60.1.71427"
BRD = 230
CACHE = os.path.join(os.environ.get("TMPDIR", "/tmp"), "brd_tiles_cache")
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "StealthCombatUI")
os.makedirs(CACHE, exist_ok=True)
# If wago.tools ever refuses this, respect it: download the files by hand into CACHE (named as
# fetch() names them) and run again; the script only reads the cache then.
UA = "brd-data-tool/1.0 (addon dev script)"


def fetch(url, name):
    path = os.path.join(CACHE, name)
    if not os.path.exists(path) or os.path.getsize(path) == 0:
        for attempt in range(4):
            try:
                # an honest name for this script (wago.tools turns away Python's default one)
                req = urllib.request.Request(url, headers={"User-Agent": UA})
                with urllib.request.urlopen(req, timeout=60) as r:
                    data = r.read()
                open(path, "wb").write(data)
                break
            except Exception as e:
                if getattr(e, "code", None) in (401, 403, 429):
                    raise SystemExit("wago.tools refused %s (%s). Not retrying: put the file in %s by hand." % (url, e, CACHE))
                if attempt == 3:
                    raise SystemExit("couldn't fetch %s: %s" % (url, e))
                time.sleep(2)
        time.sleep(0.1)
    return open(path, "rb").read()


def table(name):
    data = fetch("https://wago.tools/db2/%s/csv?build=%s" % (name, BUILD), "%s_%s.csv" % (name, BUILD))
    return list(csv.DictReader(io.StringIO(data.decode("utf-8"))))


def casc(fdid):
    return fetch("https://wago.tools/api/casc/%d?version=%s" % (fdid, BUILD), "%d_%s.bin" % (fdid, BUILD))


def chunks(b):
    i, out = 0, {}
    while i + 8 <= len(b):
        tag = b[i:i + 4][::-1].decode("latin1")
        n = struct.unpack_from("<I", b, i + 4)[0]
        out.setdefault(tag, b[i + 8:i + 8 + n])
        i += 8 + n
    return out


def blp_size(b):
    # BLP2: magic, type, compression/alpha bytes (4), then width and height
    if b[:4] != b"BLP2":
        raise SystemExit("not a BLP2 picture")
    return struct.unpack_from("<II", b, 12)


# BRD's layout file, then its model and where it sits
wdt_id = next(int(r["WdtFileDataID"]) for r in table("Map") if int(r["ID"]) == BRD)
modf = chunks(casc(wdt_id))["MODF"]
wmo_id, _, px, py, pz, rx, ry, rz = struct.unpack_from("<II3f3f", modf, 0)
if (px, py, pz, rx, ry, rz) != (0, 0, 0, 0, 0, 0):
    raise SystemExit("BRD's model has moved or turned: the placement below needs working out again")
root = chunks(casc(wmo_id))
model_id = struct.unpack_from("<7I I I", root["MOHD"], 0)[8]
groups = [struct.unpack_from("<I6f", root["MOGI"], i * 32)[1:7] for i in range(len(root["MOGI"]) // 32)]

rows = [r for r in table("WMOMinimapTexture") if int(r["WMOID"]) == model_id]
if not rows:
    raise SystemExit("no minimap pictures for BRD's model %d" % model_id)

# where things stand in BRD (mobs and objects)
_data, _cols = load(gzip.open(SQL, "rt", encoding="utf-8", errors="replace").read(), ["creature", "gameobject"])
spawns = []
for t in ("creature", "gameobject"):
    c = _cols[t]
    for r in _data[t]:
        r = dict(zip(c, r))
        if int(r["map"]) == BRD:
            spawns.append((float(r["position_x"]), float(r["position_y"]), float(r["position_z"])))


def room_floor(g):
    x0, y0, z0, x1, y1, z1 = groups[g]  # (model coordinates: world x = -x, world y = -y)
    zs = sorted(z for x, y, z in spawns if x0 <= -x <= x1 and y0 <= -y <= y1 and z0 - 2 <= z <= z1 + 2)
    return zs[len(zs) // 2] if zs else z0


# drawn biggest rooms first (the caverns), so the rooms in them sit on top
area = {g: (x1 - x0) * (y1 - y0) for g, (x0, y0, z0, x1, y1, z1) in enumerate(groups)}
tiles = []
for r in rows:
    g, bx, by, fid = int(r["GroupNum"]), int(r["BlockX"]), int(r["BlockY"]), int(r["FileDataID"])
    x0, y0, z0, x1, y1, z1 = groups[g]
    w, h = blp_size(casc(fid))
    lx, ly = x0 + bx * 128, y0 + by * 128
    layer = 1 if area[g] > 60000 else 2 if area[g] > 15000 else 3
    # world: north edge x, west edge y, yards south, yards east, floor z low and high, layer
    tiles.append((layer, -area[g], g, bx, by, fid, -lx, -ly, w / 2, h / 2, z0, z1, room_floor(g)))
tiles.sort()

north = max(t[6] for t in tiles)
south = min(t[6] - t[8] for t in tiles)
west = max(t[7] for t in tiles)
east = min(t[7] - t[9] for t in tiles)

out = os.path.join(ROOT, "BRDTileData.lua")
with open(out, "w", encoding="utf-8", newline="\n") as f:
    f.write("-- Made by tools/questdata/make_brd_tiles.py from WoW: Forever's own game data (build %s, via\n" % BUILD)
    f.write("-- wago.tools). Don't edit by hand. Each tile is one of the game's own BRD minimap pictures, drawn\n")
    f.write("-- from your client by its file number; nothing of the pictures is in this addon.\n")
    f.write("-- { file, north edge x, west edge y, yards north to south, yards west to east, room z low, z high, layer,\n")
    f.write("--   floor height (where things stand on it) }\n")
    f.write("local _, ns = ...\n")
    f.write("ns.BRD_TILES = {\n")
    f.write("  build = %r,\n" % BUILD)
    f.write("  north = %.1f, south = %.1f, west = %.1f, east = %.1f,\n" % (north, south, west, east))
    f.write("  tiles = {\n")
    for t in tiles:
        layer, _, g, bx, by, fid, n, wv, xs, ys, z0, z1, fz = t
        f.write("    { %d, %.2f, %.2f, %g, %g, %.1f, %.1f, %d, %.1f },\n" % (fid, n, wv, xs, ys, z0, z1, layer, fz))
    f.write("  },\n}\n")
print("wrote %s: %d pictures from %d rooms (model %d)" % (out, len(tiles), len({t[2] for t in tiles}), model_id))
