# Builds StealthCombatUI/MobIntelData.lua: for every NPC you can fight (hostile to at least one
# faction), what the quest database knows about it: level range, rank, title, home zone and how
# many spawn points it has there, which quests need it killed, which quest items it drops (and
# for which quests), and drops that start a quest. Used by the intel call (Intel.lua).
#
# Source: QuestieDB (https://github.com/Questie/QuestieDB), Forever data, which was built from
# Questie (https://github.com/Questie/Questie). Used under the GPLv3 terms their licence offers;
# StealthCombatUI is GPLv3 for that reason. Their licence notes that not every historic contributor
# has agreed to the GPL; see their LICENSE.md.
#
# Usage: python3 tools/questdata/make_mob_intel.py <path to QuestieDB> <path to Questie>
import sys, re, os
from lupa import LuaRuntime

qdb, questie = sys.argv[1], sys.argv[2]
out = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "MobIntelData.lua")
lua = LuaRuntime(unpack_returned_tuples=True)

def load(path, field):
    text = open(path, encoding="utf-8").read()
    m = re.search(r"QuestieDB\." + field + r" = \[\[(.*)\]\]", text, re.S)
    return lua.execute(m.group(1))

quests = load(os.path.join(qdb, "data/Forever/foreverQuestDB.lua"), "questData")
npcs = load(os.path.join(qdb, "data/Forever/foreverNpcDB.lua"), "npcData")
items = load(os.path.join(qdb, "data/Forever/foreverItemDB.lua"), "itemData")
zones = {int(k): v for k, v in re.findall(r'\[(\d+)\]\s*=\s*"([^"]+)"',
         open(os.path.join(questie, "Localization/lookups/lookupZones.lua"), encoding="utf-8").read())}

ALLIANCE, HORDE = 77, 178          # the classic race masks (QuestieDB's conversion keeps these bits)
def faction(mask):
    if not mask: return "B"
    a, h = mask & ALLIANCE, mask & HORDE
    return "A" if a and not h else "H" if h and not a else "B"

def seq(t):
    return [t[k] for k in sorted(t.keys())] if t else []

def fightable(n):
    # friendlyToFaction: "A", "H", "AH", or nil (hostile to both)
    return (n[13] or "") != "AH"

# --- quests that involve each NPC --------------------------------------------------------------
kills, drops, starts = {}, {}, {}      # npc -> set(qid); npc -> {item: set(qid)}; npc -> set(item)
used_quests = set()
for qid in quests.keys():
    q = quests[qid]
    if not q or not q[1]: continue
    obj = q[10]
    if obj:
        for entry in seq(obj[1]):                       # creatures to kill
            if entry and entry[1]:
                kills.setdefault(entry[1], set()).add(qid); used_quests.add(qid)
        for entry in seq(obj[5]):                       # kill credit: any of several creatures
            if entry and entry[1]:
                for npc_id in seq(entry[1]):
                    kills.setdefault(npc_id, set()).add(qid); used_quests.add(qid)
        for entry in seq(obj[3]):                       # items to collect
            if entry and entry[1]:
                item = items[entry[1]]
                if item:
                    for npc_id in seq(item[2]):
                        drops.setdefault(npc_id, {}).setdefault(entry[1], set()).add(qid); used_quests.add(qid)
# Items that drop from a crowd of mobs (cloth, gems, potions, herbs) tell you nothing about one mob,
# even when some quest asks for them: only items that drop from fewer than 40 mobs are kept.
COMMON = 40
for npc_id in list(drops.keys()):
    for it in list(drops[npc_id].keys()):
        item = items[it]
        if item and len(seq(item[2])) >= COMMON: del drops[npc_id][it]
    if not drops[npc_id]: del drops[npc_id]
for item_id in items.keys():                            # drops that start a quest
    it = items[item_id]
    if it and it[5] and len(seq(it[2])) < COMMON:
        for npc_id in seq(it[2]):
            starts.setdefault(npc_id, set()).add(item_id)
        used_quests.add(it[5])

used_quests = set()                                     # only quests something below still points to
for qs in kills.values(): used_quests.update(qs)
for d in drops.values():
    for qs in d.values(): used_quests.update(qs)
for its in starts.values():
    for it in its: used_quests.add(items[it][5])

# --- one compact entry per fightable NPC ---------------------------------------------------------
def s(v): return '"' + str(v).replace("\\", "\\\\").replace('"', '\\"') + '"'
mob_lines, used_zones, used_items = [], set(), set()
for npc_id in sorted(npcs.keys()):
    n = npcs[npc_id]
    if not n or not n[1] or not fightable(n): continue
    name = n[1]
    if name.startswith("[") or "(Only GM" in name or "Trigger" in name: continue
    lo, hi, rank = n[4] or 0, n[5] or 0, n[6] or 0
    spawns = n[7]
    zone, count = n[9] or 0, 0
    if spawns:
        best = max(spawns.keys(), key=lambda z: len(spawns[z]) if spawns[z] else 0)
        zone, count = best, len(spawns[best]) if spawns[best] else 0
    k = sorted(kills.get(npc_id, ()))
    d = drops.get(npc_id, {})
    st = sorted(starts.get(npc_id, ()))
    if not (k or d or st or rank or count): continue    # nothing to tell
    if zone in zones: used_zones.add(zone)
    used_items.update(d.keys()); used_items.update(st)
    fields = [str(lo), str(hi), str(rank), str(zone if zone in zones else 0), str(count),
              s(n[14]) if n[14] else "nil",
              "{%s}" % ",".join(map(str, k)) if k else "nil",
              "{%s}" % ",".join("{%d,{%s}}" % (it, ",".join(map(str, sorted(qs)))) for it, qs in sorted(d.items())) if d else "nil",
              "{%s}" % ",".join(map(str, st)) if st else "nil"]
    while fields and fields[-1] == "nil": fields.pop()
    mob_lines.append("[%d]={%s}," % (npc_id, ",".join(fields)))

lines = ["-- StealthCombatUI — mob intel data (generated by tools/questdata/make_mob_intel.py; don't edit)",
         "-- [npcID] = { minLevel, maxLevel, rank, zone, spawn points there, title, {quests to kill it},",
         "--             {{quest item it drops, {quests}}}, {items it drops that start a quest} }",
         "-- rank: 0 normal, 1 elite, 2 rare elite, 3 boss, 4 rare.",
         "-- Source: QuestieDB (github.com/Questie/QuestieDB), built from Questie (github.com/Questie/Questie),",
         "-- used under the GPLv3 terms their licence offers. See LICENSE and Sounds/CREDITS.txt.",
         "local _, ns = ...",
         "ns.MOB_INTEL = {"] + mob_lines + ["}", "ns.MOB_ZONES = {"]
lines += ["[%d]=%s," % (z, s(zones[z])) for z in sorted(used_zones)] + ["}", "-- [questID] = { title, level, faction (A/H/B) }", "ns.MOB_QUESTS = {"]
for qid in sorted(used_quests):
    q = quests[qid]
    if q and q[1]: lines.append("[%d]={%s,%d,%s}," % (qid, s(q[1]), q[5] or 0, s(faction(q[6]))))
lines += ["}", "-- [itemID] = { name, quest it starts (if any) }", "ns.MOB_ITEMS = {"]
for item_id in sorted(used_items):
    it = items[item_id]
    if it and it[1]: lines.append("[%d]={%s%s}," % (item_id, s(it[1]), (",%d" % it[5]) if it[5] else ""))
lines.append("}")
open(out, "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
print("%d mobs, %d zones, %d quests, %d items, %d bytes" % (len(mob_lines), len(used_zones), len(used_quests), len(used_items), os.path.getsize(out)))
