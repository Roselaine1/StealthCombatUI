# Builds StealthCombatUI/MobStatsData.lua: for every mob you can fight, what the cMaNGOS Classic
# world database knows about it: how hard and how fast it hits, its armor, the coin it drops, what
# it's immune to (stuns, Sap, bleeds, interrupts, schools of magic...), the spells it casts, and its
# loot, pickpocket loot and skinning loot with drop chances. Used by the intel call (Intel.lua).
#
# Source: cMaNGOS classic-db (https://github.com/cmangos/classic-db), GPLv3 -- the same licence as
# StealthCombatUI. Their COPYRIGHT.md: World of Warcraft content is Blizzard's; it's used here for a
# free, non-commercial addon. Which mobs to include comes from QuestieDB (fightable NPCs).
#
# Usage: python3 tools/questdata/make_mob_stats.py <ClassicDB_*.sql.gz> <path to QuestieDB>
import sys, os, re, gzip
from collections import defaultdict
sys.path.insert(0, os.path.dirname(__file__))
from sqlrows import load as load_tables
from lupa import LuaRuntime

sql_path, qdb = sys.argv[1], sys.argv[2]
out = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "MobStatsData.lua")

# --- which NPCs: the ones QuestieDB says you can fight (hostile to at least one faction) -------------
lua = LuaRuntime(unpack_returned_tuples=True)
text = open(os.path.join(qdb, "data/Forever/foreverNpcDB.lua"), encoding="utf-8").read()
npcs = lua.execute(re.search(r"QuestieDB\.npcData = \[\[(.*)\]\]", text, re.S).group(1))
fightable = {int(k) for k in npcs.keys() if npcs[k] and (npcs[k][13] or "") != "AH"}

# --- the world database ------------------------------------------------------------------------
sql = gzip.open(sql_path, "rt", encoding="utf-8", errors="replace").read()
TABLES = ["creature_template", "creature_loot_template", "pickpocketing_loot_template", "skinning_loot_template",
          "reference_loot_template", "item_template", "creature_spell_list", "creature_ai_scripts"]
data, cols = load_tables(sql, TABLES)
def rows(t):
    ix = {c: i for i, c in enumerate(cols[t])}
    for r in data[t]:
        yield {c: r[i] for c, i in ix.items()}

items = {r["entry"]: (r["name"], r["Quality"]) for r in rows("item_template")}
loot = {t: defaultdict(list) for t in ("creature_loot_template", "pickpocketing_loot_template", "skinning_loot_template", "reference_loot_template")}
for t in loot:
    for r in rows(t): loot[t][r["entry"]].append(r)

def chances(table, entry, scale=1.0, depth=0):
    """Each item's chance (%) to drop from one loot roll of this entry, like the server rolls it:
    plain items roll on their own; a group gives exactly one of its items (those with chance 0 share
    what the others leave); a reference rolls another loot table. Quest-only drops are left out."""
    out = defaultdict(float)
    groups = defaultdict(list)
    for r in loot[table].get(entry, []):
        ch, ref = r["ChanceOrQuestChance"] or 0, r["mincountOrRef"] or 0
        if ch < 0: continue                                     # quest drops: the quest data covers them
        if ref < 0:                                             # a reference to another table
            if depth < 3:
                times = max(1, r["maxcount"] or 1)
                for it, c in chances("reference_loot_template", -ref, 1.0, depth + 1).items():
                    p = (ch if ch > 0 else 100) / 100 * c / 100
                    out[it] += 100 * (1 - (1 - p) ** times) * scale
            continue
        if r["groupid"]:
            groups[r["groupid"]].append(r)
        else:
            out[r["item"]] += ch * scale
    for g in groups.values():
        explicit = sum(max(0, r["ChanceOrQuestChance"] or 0) for r in g)
        equal = [r for r in g if not r["ChanceOrQuestChance"]]
        share = max(0.0, 100 - explicit) / len(equal) if equal else 0
        for r in g:
            out[r["item"]] += (r["ChanceOrQuestChance"] or share) * scale
    return out

# spells: the mob's spell list, and the spells its scripted AI casts
spell_lists = defaultdict(list)
for r in rows("creature_spell_list"):
    if r["SpellId"]: spell_lists[r["Id"]].append(r["SpellId"])
ai_spells = defaultdict(list)
spell_names = {}            # from the scripts' comments ("Defias Pillager - Cast Frost Armor on Missing Buff")
CAST = 11
for r in rows("creature_ai_scripts"):
    for a in (1, 2, 3):
        if r["action%d_type" % a] == CAST and r["action%d_param1" % a]:
            sid = r["action%d_param1" % a]
            ai_spells[r["creature_id"]].append(sid)
            m = re.search(r" - Cast ([A-Z][^,;()]*?)(?: on | at | when | if |$)", r["comment"] or "")
            if m and sid not in spell_names: spell_names[sid] = m.group(1).strip()
for r in rows("creature_spell_list"):
    m = re.search(r"^([A-Z][^,;()-]*?)(?: - | on | at |$)", r["Comments"] or "")
    if r["SpellId"] and m and r["SpellId"] not in spell_names: spell_names[r["SpellId"]] = m.group(1).strip()

def top(ch, n, min_chance, keep=None):
    picked = [(it, c) for it, c in ch.items() if c >= min_chance and it in items and (keep is None or keep(it))]
    picked.sort(key=lambda e: -e[1])
    return picked[:n]

used_items = set()
def fmt_items(lst):
    used_items.update(it for it, _ in lst)
    return "{%s}" % ",".join("%d,%d" % (it, max(1, round(c * 10))) for it, c in lst)   # chance in tenths of a percent

lines, count, used_spells = [], 0, set()
for r in rows("creature_template"):
    e = r["Entry"]
    if e not in fightable: continue
    mult = r["DamageMultiplier"] or 1
    dmin, dmax = round((r["MinMeleeDmg"] or 0) * mult), round((r["MaxMeleeDmg"] or 0) * mult)
    speed = round((r["MeleeBaseAttackTime"] or 2000) / 100)                     # tenths of a second
    spells = []
    for sid in spell_lists.get(r["SpellList"] or 0, []) + ai_spells.get(e, []):
        if sid not in spells: spells.append(sid)
    spells = spells[:8]
    used_spells.update(spells)
    pick = top(chances("pickpocketing_loot_template", r["PickpocketLootId"]), 5, 1.0) if r["PickpocketLootId"] else []
    drops = []
    if r["LootId"]:
        ch = chances("creature_loot_template", r["LootId"])
        good = top(ch, 4, 0.3, lambda it: items[it][1] >= 2)                     # green or better
        common = top(ch, 3, 8.0, lambda it: items[it][1] <= 1)                    # what usually drops
        drops = good + common
    skin = top(chances("skinning_loot_template", r["SkinningLootId"]), 3, 2.0) if r["SkinningLootId"] else []
    f = [str(dmin), str(dmax), str(speed), str(r["Armor"] or 0), str(r["MinLootGold"] or 0), str(r["MaxLootGold"] or 0),
         str(r["UnitClass"] or 0), str(r["MechanicImmuneMask"] or 0), str(r["SchoolImmuneMask"] or 0),
         "{%s}" % ",".join(map(str, spells)) if spells else "nil",
         fmt_items(pick) if pick else "nil", fmt_items(drops) if drops else "nil", fmt_items(skin) if skin else "nil"]
    while f[-1] == "nil": f.pop()
    lines.append("[%d]={%s}," % (e, ",".join(f)))
    count += 1

def s(v): return '"' + str(v).replace("\\", "\\\\").replace('"', '\\"') + '"'
head = ["-- StealthCombatUI — mob stats and loot (generated by tools/questdata/make_mob_stats.py; don't edit)",
        "-- [npcID] = { minHit, maxHit, attack speed (tenths of a second), armor, min coin, max coin (copper),",
        "--             unit class, mechanic immunity mask, school immunity mask, {spell IDs it casts},",
        "--             {pickpocket: itemID, chance in tenths of a %, ...}, {loot: ...}, {skinning: ...} }",
        "-- Source: cMaNGOS classic-db (github.com/cmangos/classic-db), GPLv3. World of Warcraft content is",
        "-- Blizzard's; used here in a free, non-commercial addon. See Sounds/CREDITS.txt.",
        "local _, ns = ...",
        "ns.MOB_STATS = {"]
tail = ["}", "-- [itemID] = { name, quality }", "ns.MOB_STAT_ITEMS = {"]
tail += ["[%d]={%s,%d}," % (it, s(items[it][0]), items[it][1]) for it in sorted(used_items)]
tail += ["}", "-- [spellID] = name, from the database's notes (the game's own name is used when it knows the spell)", "ns.MOB_SPELL_NAMES = {"]
tail += ["[%d]=%s," % (sid, s(spell_names[sid])) for sid in sorted(used_spells) if sid in spell_names]
tail.append("}")
open(out, "w", encoding="utf-8", newline="\n").write("\n".join(head + lines + tail) + "\n")
print("%d mobs, %d items, %d bytes" % (count, len(used_items), os.path.getsize(out)))
