"""Writes StealthCombatUI/BRDRoomData.lua: the rooms of Blackrock Depths, by the names the game shows.

Where it comes from: WoW: Forever's own game data (product "wowf"), read through wago.tools.
BRD is one building model (WMO). Each of its pieces ("groups") has a box it fits in, and the game's
WMOAreaTable gives each piece the room name the game shows above the minimap (GetSubZoneText /
GetMinimapZoneText) while you stand in it. This writes every named piece's box in world yards.

usage: python3 tools/questdata/make_brd_rooms.py [build]
"""
import csv, io, os, struct, sys, time, urllib.request

BUILD = sys.argv[1] if len(sys.argv) > 1 else "1.60.1.71427"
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


wdt_id = next(int(r["WdtFileDataID"]) for r in table("Map") if int(r["ID"]) == BRD)
modf = chunks(casc(wdt_id))["MODF"]
wmo_id, _, px, py, pz, rx, ry, rz = struct.unpack_from("<II3f3f", modf, 0)
if (px, py, pz, rx, ry, rz) != (0, 0, 0, 0, 0, 0):
    raise SystemExit("BRD's model has moved or turned: the placement below needs working out again")
root = chunks(casc(wmo_id))
model_id = struct.unpack_from("<7I I I", root["MOHD"], 0)[8]
gfid = root["GFID"]
group_files = struct.unpack_from("<%dI" % (len(gfid) // 4), gfid, 0)

names = {}
for r in table("WMOAreaTable"):
    if int(r["WMOID"]) == model_id and int(r["WMOGroupID"]) >= 0:
        names[int(r["WMOGroupID"])] = r["AreaName_lang"].strip()

rooms = []
for i, fid in enumerate(group_files):
    b = casc(fid)
    at = b.find(b"PGOM")
    if at < 0:
        raise SystemExit("group file %d has no MOGP" % fid)
    mogp = b[at + 8:]
    x0, y0, z0, x1, y1, z1 = struct.unpack_from("<6f", mogp, 12)
    uid = struct.unpack_from("<I", mogp, 56)[0]
    name = names.get(uid, "")
    if not name:
        continue
    # model coordinates: world x = -x, world y = -y
    rooms.append((name, -x1, -x0, -y1, -y0, z0, z1, i))

out = os.path.join(ROOT, "BRDRoomData.lua")
with open(out, "w", encoding="utf-8", newline="\n") as f:
    f.write("-- Made by tools/questdata/make_brd_rooms.py from WoW: Forever's own game data (build %s, via\n" % BUILD)
    f.write("-- wago.tools: BRD's model and WMOAreaTable). Don't edit by hand. Each line is one piece of BRD and\n")
    f.write("-- the room name the game shows above the minimap while you're in it:\n")
    f.write("-- { name, south x, north x, east y, west y, low z, high z, piece number }\n")
    f.write("local _, ns = ...\n")
    f.write("ns.BRD_ROOMS = {\n  build = '%s',\n  rooms = {\n" % BUILD)
    for r in rooms:
        f.write('    { "%s", %.1f, %.1f, %.1f, %.1f, %.1f, %.1f, %d },\n' % r)
    f.write("  },\n}\n")
print("wrote %d rooms (%d names) to %s" % (len(rooms), len(set(r[0] for r in rooms)), out))
