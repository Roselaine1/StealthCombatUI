# Loads the addon once with each module switched off (and once with all of them off), runs
# login, a spread of game events, a few seconds of frame updates, every slash command and the
# minimap button, and fails on any Lua error. Usage: python3 tests/modules_smoke.py StealthCombatUI
import sys, os
from lupa import LuaRuntime

HERE = os.path.dirname(os.path.abspath(__file__))
addon = sys.argv[1]
toc = open(os.path.join(addon, "StealthCombatUI_Forever.toc"), encoding="utf-8").read()
files = [l.strip() for l in toc.splitlines() if l.strip().endswith(".lua")]
srcs = {f: open(os.path.join(addon, f), encoding="utf-8").read() for f in files}
mocks_src = open(os.path.join(HERE, "mocks.lua")).read()

SCRIPT = r'''
local names, srcs, off, allOff = ...
StealthCombatUIDB = { modules = {} }
local ns = {}
for i = 1, #names do assert(load(srcs[names[i]], names[i]))("StealthCombatUI", ns) end
-- switch modules off before the saved settings are read, as a reload would
local keys = {}
for _, m in ipairs(ns.MODULE_INFO) do table.insert(keys, m.key) end
for _, k in ipairs(keys) do
  if allOff or k == off then
    StealthCombatUIDB.modules[k] = false
  end
end
fire("ADDON_LOADED", "StealthCombatUI")
fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD", true, false)
for _, ev in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_AURA", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_DISABLED",
    "PLAYER_REGEN_ENABLED", "UPDATE_STEALTH", "UNIT_POWER_FREQUENT", "UNIT_HEALTH", "MERCHANT_SHOW", "MERCHANT_CLOSED",
    "LOOT_OPENED", "LOOT_CLOSED", "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "UPDATE_INVENTORY_DURABILITY", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_MOUNT_DISPLAY_CHANGED", "UNIT_INVENTORY_CHANGED", "ACTIONBAR_SLOT_CHANGED", "MODIFIER_STATE_CHANGED" }) do
  fire(ev, "player")
end
for _ = 1, 30 do tick(0.1) end
runTimers()
local cmds = {}
for name in pairs(ns.commands) do table.insert(cmds, name) end
table.sort(cmds)
for _, name in ipairs(cmds) do
  if name ~= "frames" or true then pcall(function() end) end
  SlashCmdList.STEALTHUI(name)
end
SlashCmdList.STEALTHUI("")
local mm = StealthCombatUI_MinimapBtn
local click = mm and mm:GetScript("OnClick")
if click then
  click(mm, "LeftButton"); click(mm, "RightButton"); click(mm, "MiddleButton")
end
for _ = 1, 10 do tick(0.1) end
runTimers()
local loaded = 0
for _ in pairs(ns.moduleLoaded) do loaded = loaded + 1 end
-- a module that's off leaves nothing behind: no frame, no table, no events of its own
local left = ""
if off == "Nightfall" and (ns.Nightfall or _G.SCUI_Nightfall) then left = "LEFT FRAMES" end
for _, f in ipairs(allFrames) do
  for ev in pairs(f.events or {}) do if off == "Nightfall" and ev:find("^SPELL_ACTIVATION_OVERLAY") then left = "LEFT EVENTS" end end
end
return table.concat(errors, " | "), loaded, ((off and ns.moduleLoaded[off]) and "STILL LOADED" or "") .. left
'''

def run(off, all_off=False, klass="ROGUE"):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute('MOCK_CLASS = "%s"' % klass)
    lua.execute(mocks_src)
    fn = lua.eval("function(code, ...) return assert(load(code, 'smoke'))(...) end")
    return fn(SCRIPT, lua.table(*files), lua.table_from(srcs), off, all_off)

keys = ["UIScale", "Fader", "HUD", "PortraitFX", "Cursor", "Toasts", "Warnings", "SpellFX", "Cooldowns", "Interrupt", "Finisher", "PvPSounds",
        "ClassKit", "ClassTools", "Buffs", "Ledger", "Lockpick", "Wardrobe", "Bags", "Merchant", "Lure", "Auction",
        "Restock", "FarmTracker", "Wisp", "Language"]
bad = 0
for k in [None] + keys + ["ALL"]:
    errs, loaded, still = run(None if k in (None, "ALL") else k, k == "ALL")
    label = "all on" if k is None else ("all off" if k == "ALL" else k + " off")
    status = "ok " if not errs and not still else "BAD"
    if status == "BAD": bad += 1
    print(f"{status} {label:18s} {loaded:2d} modules running  {still} {errs[:300]}")
# class-only modules of other classes: on, and off
for klass, k in [("WARLOCK", None), ("WARLOCK", "Nightfall")]:
    errs, loaded, still = run(k, False, klass)
    label = klass.lower() + (": all on" if k is None else ": " + k + " off")
    status = "ok " if not errs and not still else "BAD"
    if status == "BAD": bad += 1
    print(f"{status} {label:18s} {loaded:2d} modules running  {still} {errs[:300]}")
print("FAILED" if bad else "all module combinations load cleanly")
sys.exit(1 if bad else 0)
