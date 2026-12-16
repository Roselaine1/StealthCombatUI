# Builds StealthCombatUI/BRDRouteData.lua: a pickpocket route through Blackrock Depths, for the
# route guide (BRDRoute.lua). The order is the well-known pickpocket-only route for Forever
# (conquestcapped.com's WoW Forever pickpocket farming guide): the Dark Iron Highway, the Ring of
# Law's middle floor, Pyromancer Loregrain's room, the upper path past the Bar and down to the lower
# path, the Manufactory, Plugger Spazzring in the Grim Guzzler, then out through the window and the
# Highway and the Ring again (their pockets have refilled). Where the mobs stand comes from the
# cMaNGOS classic-db (GPLv3, like this addon): every pickpocketable humanoid spawn in BRD.
#
# Each step's mobs are grouped into stops (those standing together) and ordered by walking from the
# end of the step before: nearest first. The map in the guide draws the stops and the path.
#
# Usage: python3 tools/questdata/make_brd_route.py <ClassicDB_*.sql.gz>
import sys, os, gzip, math
from collections import Counter
sys.path.insert(0, os.path.dirname(__file__))
from sqlrows import load

sql = gzip.open(sys.argv[1], "rt", encoding="utf-8", errors="replace").read()
data, cols = load(sql, ["creature", "creature_template"])
def rows(t):
    ix = {c: i for i, c in enumerate(cols[t])}
    for r in data[t]:
        yield {c: r[i] for c, i in ix.items()}

tmpl = {r["Entry"]: r for r in rows("creature_template")}
BOSSES = {9024, 9499, 9041, 9042}   # Loregrain, Plugger, Warder Stilgiss, Verek
boss_spawns = {}
spawns = []
for r in rows("creature"):
    if r["map"] == 230 and r["id"] in BOSSES:
        t = tmpl.get(r["id"])
        boss_spawns[r["id"]] = {"id": r["id"], "name": t["Name"], "x": r["position_x"], "y": r["position_y"], "z": r["position_z"]}
    if r["map"] != 230:
        continue
    t = tmpl.get(r["id"])
    if not t or t["CreatureType"] != 7 or not t["PickpocketLootId"]:
        continue
    spawns.append({"id": r["id"], "name": t["Name"], "x": r["position_x"], "y": r["position_y"], "z": r["position_z"]})

ENTRANCE = (458.3, 26.5)
HIGHWAY = {8892, 8893, 8894, 8895}          # Anvilrage Footman, Soldier, Medic, Officer
SKIP = {9024, 9019, 9018, 9033, 9041, 9056, 8983}  # bosses: left alone

def d2(a, b): return math.hypot(a[0] - b[0], a[1] - b[1])

def pick(test):
    return [s for s in spawns if s["id"] not in SKIP and test(s)]

STEPS = [
    ("Dark Iron Highway", "Loop the road and pick every dwarf on it.",
     pick(lambda s: s["id"] in HIGHWAY and -77 <= s["z"] <= -70 and 595 <= s["x"] <= 750 and -140 <= s["y"] <= 210)),
    ("Ring of Law, middle floor", "Stay on the middle floor and go all the way round. Don't touch the arena gate. Hug the wall past the Blazing Fireguards.",
     pick(lambda s: -38 <= s["z"] <= -33 and d2((s["x"], s["y"]), (595, -190)) < 80)),
    ("Loregrain's room", "Drop down and pick the group here. Leave Pyromancer Loregrain alone.",
     pick(lambda s: -45 <= s["z"] <= -41 and d2((s["x"], s["y"]), (535, -250)) < 32)),
    ("Past the Bar", "Pick everything on the way. Skip packs beside the Blazing Fireguards unless Vanish is ready.",
     pick(lambda s: -45 <= s["z"] <= -41 and 560 <= s["x"] <= 820 and -320 <= s["y"] <= -210)),
    ("Lower path", "Jump down to the lower path and pick along it.",
     pick(lambda s: -52 <= s["z"] <= -48 and 820 <= s["x"] <= 940 and -340 <= s["y"] <= -220 and s["id"] not in (9545, 9547, 9554))),
    ("Manufactory", "Pick the Weapon Technicians and Doomforge Craftsmen; skip the ones in the corners.",
     pick(lambda s: s["id"] in (8920, 8897) and -56 <= s["z"] <= -48 and 740 <= s["x"] <= 940 and -260 <= s["y"] <= 70)),
    ("Grim Guzzler", "Walk through the neutral patrons. Sell your food and grays to Plugger Spazzring, then pick him for the Grim Guzzler Key. Leave through the window (it fits you) to the Highway.",
     [s for s in spawns if s["id"] == 9499]),
]
# then the Highway and the Ring again: their pockets have refilled
STEPS.append(("Dark Iron Highway, again", "Back on the Highway: pick it again on your way round.", STEPS[0][2]))
STEPS.append(("Ring of Law, again", "One more circle of the middle floor, then leave and reset the instance.", STEPS[1][2]))

def clusters(mobs, radius=12):
    """Mobs standing together: one stop."""
    left, out = list(mobs), []
    while left:
        seed = left.pop(0)
        group = [seed]
        grew = True
        while grew:
            grew = False
            for s in left[:]:
                if any(d2((s["x"], s["y"]), (g["x"], g["y"])) < radius and abs(s["z"] - g["z"]) < 6 for g in group):
                    group.append(s); left.remove(s); grew = True
        out.append(group)
    return out

def build(steps):
  route = []
  here = ENTRANCE
  for n, step in enumerate(steps, 1):
    title, tip, mobs = step[0], step[1], step[2]
    bosses = step[3] if len(step) > 3 else []
    stops = clusters(mobs)
    note = {}
    for b in bosses:   # a boss is a stop of its own (where it stands, or where it shows up)
        ids, say = b[0], b[1]
        if len(b) > 2:
            x, y, z = b[2]
            g = [{"id": i, "name": "", "x": x, "y": y, "z": z} for i in ids]
        else:
            g = [dict(boss_spawns[i]) for i in ids]
        g[0]["boss"] = say
        stops.append(g)
    centre = lambda g: (sum(s["x"] for s in g) / len(g), sum(s["y"] for s in g) / len(g), sum(s["z"] for s in g) / len(g))
    ordered = []
    start = here
    while stops:
        g = min(stops, key=lambda g: d2(centre(g)[:2], here))
        stops.remove(g)
        ordered.append(g)
        here = centre(g)[:2]
    # then shorten it (2-opt): the walk from where you came in, through every stop, to where the
    # next step begins, so a step doesn't wander off and come back across itself
    def where(b):
        if len(b) > 2: return {"x": b[2][0], "y": b[2][1]}
        return boss_spawns[b[0][0]]
    nxt = (steps[n][2] or [where(b) for b in steps[n][3]]) if n < len(steps) else None
    end = (sum(s["x"] for s in nxt) / len(nxt), sum(s["y"] for s in nxt) / len(nxt)) if nxt else None
    pts = [centre(g)[:2] for g in ordered]
    def cost(order):
        path = [start] + [pts[i] for i in order] + ([end] if end else [])
        return sum(d2(path[i], path[i + 1]) for i in range(len(path) - 1))
    order = list(range(len(pts)))
    better = True
    while better:
        better = False
        for i in range(len(order) - 1):
            for j in range(i + 1, len(order)):
                cand = order[:i] + order[i:j + 1][::-1] + order[j + 1:]
                if cost(cand) < cost(order) - 0.01:
                    order, better = cand, True
    ordered = [ordered[i] for i in order]
    if ordered: here = centre(ordered[-1])[:2]
    route.append((title, tip, [(centre(g), g) for g in ordered]))
  return route

# The 12-minute loop for repeat runs (5 entries an hour fit exactly): the full lap's Highway,
# Ring, Loregrain, then the hallway skip straight to the Manufactory and the Bar, Plugger, the
# window, the Highway and the Ring again. It leaves out the upper path past the Bar and the lower path.
H, RING, LORE, BAR, LOWER, MANU, GUZ, H2, RING2 = STEPS
LOOP = [
    H, RING,
    ("Loregrain's room", "Kill Pyromancer Loregrain if you can (Sap both Emissaries, Garrote, Kick every cast, click his totem; Vanish to the side after). Not geared for him? Pick the group and leave him.", LORE[2]),
    ("Manufactory", "Take the hallway skip to the golem rooms: pick the Weapon Technicians and Doomforge Craftsmen on the way to the Bar.", MANU[2]),
    GUZ,
    ("Dark Iron Highway, again", "Pick the Highway again on your way round.", H[2]),
    ("Ring of Law, again", "One more circle of the middle floor, then leave at about 12 minutes and reset. Leaving earlier wastes one of your 5 entries an hour.", RING[2]),
]
# The boss run, after the narration of a 4-kill BRD rogue video for Forever ("110G Per Hour As A
# Rogue", youtube.com/watch?v=wn2usNPtYTQ): Loregrain first, the Ring, the window jump, the weapon
# technicians, the Grim Guzzler (Hurley Blackbreath from its barrels, then Plugger's key), the Black
# Vault (Verek, then Warder Stilgiss), the Dark Keeper and the coffers, and out. Each boss also says how
# it went against Rose's gear check (December 2026).
DARK_KEEPERS = sorted(e for e, t in tmpl.items() if t["Name"].startswith("Dark Keeper "))
PATRONS = (9545, 9547, 9554)
KEGS = (915.7, -149.3, -49.8)       # the three Thunderbrew Lager Kegs: Hurley comes when they're broken
PORTRAIT = (831.5, -339.6, -46.8)   # the Dark Keeper Portrait
# The Ring of Law split around Loregrain, as in the video: in from the entrance, pick the stands up to
# the side nearest his shrine, kill him, then finish the loop.
def ring_split():
    groups = clusters(RING[2])
    centre = lambda g: (sum(s["x"] for s in g) / len(g), sum(s["y"] for s in g) / len(g))
    here, ordered = ENTRANCE, []
    while groups:
        g = min(groups, key=lambda g: d2(centre(g), here))
        groups.remove(g); ordered.append(g); here = centre(g)
    shrine = (boss_spawns[9024]["x"], boss_spawns[9024]["y"])
    cut = min(range(len(ordered)), key=lambda i: d2(centre(ordered[i]), shrine))
    return [s for g in ordered[:cut + 1] for s in g], [s for g in ordered[cut + 1:] for s in g]
RING_IN, RING_OUT = ring_split()

BOSS = [
    ("Ring of Law, on the way in", "From the entrance into the Ring of Law's middle floor: pick the stands, sprinting through the mobs, up to the side nearest Loregrain's shrine. Don't touch the arena gate.", RING_IN),
    ("Loregrain's room", "Into the Shrine of Thaurissan for Pyromancer Loregrain, the first of the bosses. Sap both Twilight Emissaries, Garrote him, build to a 4-point Rupture, Deathmark. No Vanish ready? Kill the Emissaries too and bandage after.",
     LORE[2], [([9024], "Pyromancer Loregrain: Sap both Emissaries, Garrote, 4-point Rupture, Deathmark. Your gear: go for it.")]),
    ("Ring of Law, the rest", "Back out of the shrine and finish the loop of the Ring.", RING_OUT),
    ("Weapon technicians", "On to the window jump: don't jump at the first spot, hold W, then jump at the second. Then pick everybody in the weapon technicians' room.", MANU[2]),
    ("Grim Guzzler patrons", "Pick the patrons while Vanish comes back. Don't pick Plugger Spazzring yet.",
     pick(lambda s: s["id"] in PATRONS)),
    ("Hurley Blackbreath", "Destroy the three barrels to bring Hurley. When he comes, Vanish (he resets), wait by the patrons for him to come back, then fight.", [],
     [([9537], "Hurley Blackbreath: Evasion on him; his Drunken Rage is very powerful. Your gear: risky, so follow the plan.", KEGS)]),
    ("Plugger's key", "Sprint and Preparation, then pick Plugger Spazzring for the Grim Guzzler Key.",
     [s for s in spawns if s["id"] == 9499]),
    ("Verek", "Into the Black Vault. Sap Warder Stilgiss first.", [],
     [([9042], "Verek: Garrote, straight into Evasion, 5-point Rupture, Deathmark. Kidney Shot him at about 20% health: his enrage is very dangerous. Your gear: risky, so follow the plan.")]),
    ("Warder Stilgiss", "Vanish, then open on Warder Stilgiss.", [],
     [([9041], "Warder Stilgiss: stand so that if he runs to the wall you can still hit him. His sword vendors for about 3g. Your gear: should be fine.")]),
    ("Dark Keeper", "Open the Dark Keeper Portrait.", [],
     [(DARK_KEEPERS, "Dark Keeper, if one spawns (if not, press Skip): open a coffer and pull him into it away from his guards, pick him, Kick his fireballs (his curse doubles your damage taken), Kidney Shot.", PORTRAIT)]),
    ("Coffers and out", "Open the Relic Coffers with your keys (from the Dark Keeper or Hurley) and the Dark Coffer, then pickpocket on your way out and reset.", RING[2]),
]
ROUTES = [("loop", "12-minute loop", LOOP), ("boss", "Boss run", BOSS), ("full", "Full lap", STEPS)]

# Doors on the way (cMaNGOS classic-db gameobjects; what opens them: warcraft.wiki.gg's Lockpicking table
# and Warcraft Tavern's BRD guide). The two Shadowforge Gates between the entrance and the Highway take
# Pick Lock at 250 or the Shadowforge Key. The Shadowforge Lock (the wheel in the East Garrison) shuts
# the Giant Doors between the Highway and Shadowforge City when it's used: the route goes through them.
GATE = "Shadowforge Gate: Pick Lock it (250 lockpicking) or use the Shadowforge Key."
DOORS = [
    (496.4, 16.0, -70.3, "Pick Lock", GATE, "open", ("loop", "boss", "full")),
    (569.6, -9.4, -70.3, "Pick Lock", GATE, "open", ("loop", "boss", "full")),
    (615.6, -49.8, -60.1, "Don't touch", "The Shadowforge Lock: leave the wheel alone. Using it shuts the Giant Doors your route goes through.", "avoid", ("loop", "boss", "full")),
    (813.5, -347.4, -49.3, "Coffers", "Relic Coffers: each opens with a Relic Coffer Key.", "optional", ("boss",)),
]
FIRST = "On the way in, Pick Lock the two Shadowforge Gates (250 lockpicking, or the Shadowforge Key). "

def lua_str(v): return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
def plural(name, n):
    if n == 1: return name
    if name.endswith("man"): return name[:-3] + "men"
    return name + "s"

out = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "BRDRouteData.lua")
NAMES = {}
with open(out, "w", encoding="utf-8") as f:
    f.write("-- Made by tools/questdata/make_brd_route.py from the cMaNGOS classic-db (GPLv3). Don't edit by hand.\n")
    f.write("-- The Blackrock Depths pickpocket routes: steps, and each stop's x, y, z (world), the mobs' NPC IDs\n")
    f.write("-- (one per mob), what to say, whether it's a boss, and each mob's own x, y, z (same order as the IDs).\nlocal _, ns = ...\n")
    f.write("ns.BRD_ROUTES = { map = 230, entrance = { %.1f, %.1f }, order = { %s },\n" % (ENTRANCE + (", ".join(lua_str(k) for k, _, _ in ROUTES),)))
    for key, name, steps in ROUTES:
        route = build(steps)
        route[0] = (route[0][0], FIRST + route[0][1], route[0][2])
        f.write("  %s = { name = %s, steps = {\n" % (key, lua_str(name)))
        total = 0
        for title, tip, stops in route:
            f.write("    { title = %s, tip = %s, stops = {\n" % (lua_str(title), lua_str(tip)))
            for (x, y, z), g in stops:
                names = Counter(s["name"] for s in g)
                say = ", ".join(("%d %s" % (c, plural(nm, c))) if c > 1 else nm for nm, c in names.most_common())
                boss = next((s["boss"] for s in g if s.get("boss")), None)
                # each mob's own spot, in the same order as its NPC ID
                spots = ", ".join("{ %.1f, %.1f, %.1f }" % (s["x"], s["y"], s["z"]) for s in g)
                for s in g:
                    if s.get("name"): NAMES[s["id"]] = s["name"]
                if boss:
                    f.write("        { %.1f, %.1f, %.1f, { %s }, %s, true, { %s } },\n" % (x, y, z, ", ".join(str(s["id"]) for s in g), lua_str(boss), spots))
                else:
                    f.write("        { %.1f, %.1f, %.1f, { %s }, %s, false, { %s } },\n" % (x, y, z, ", ".join(str(s["id"]) for s in g), lua_str(say), spots))
                total += len(g)
            f.write("    } },\n")
        f.write("  } },\n")
        print("%-16s %d steps, %d stops, %d picks" % (name, len(route), sum(len(st) for _, _, st in route), total))
    f.write("  names = {\n")
    for i in sorted(NAMES):
        f.write("    [%d] = %s,\n" % (i, lua_str(NAMES[i])))
    f.write("  },\n")
    f.write("  doors = {\n")
    for x, y, z, label, tip, kind, keys in DOORS:
        f.write("    { %.1f, %.1f, %.1f, %s, %s, %s, { %s } },\n" % (x, y, z, lua_str(label), lua_str(tip), lua_str(kind), ", ".join("%s = true" % k for k in keys)))
    f.write("  },\n")
    f.write("}\n")
