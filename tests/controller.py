# The Controller module: off by default; on, it steps StealthCombatUI back while the pad is in use
# and brings it all back for the keyboard. Usage: python3 tests/controller.py StealthCombatUI
# (HomePoint itself is stood in for here: it has its own tests in its own project.)
import sys, os
from lupa import LuaRuntime
HERE = os.path.dirname(os.path.abspath(__file__))
addon = sys.argv[1]
toc = open(os.path.join(addon, "StealthCombatUI_Forever.toc"), encoding="utf-8").read()
files = [l.strip() for l in toc.splitlines() if l.strip().endswith(".lua")]
srcs = {f: open(os.path.join(addon, f), encoding="utf-8").read() for f in files}
SCRIPT = r'''
local names, srcs, on = ...
local out = {}
local function ok(c, what) assert(c, "FAILED: " .. what) table.insert(out, "ok  " .. what) end
local swap, calls = nil, {}
if on then
  HomePointDB, HomePointCharDB = { volume = 2 }, { look = { on = true } }
  HomePoint = { db = { on = true, auto = true }, OnSwap = function(fn) swap = fn end, SetAuto = function() end,
    ShowConfig = function() table.insert(calls, "config") end, Wake = function() table.insert(calls, "wake") HomePoint.asleep = nil end,
    Welcome = function() table.insert(calls, "welcome") end }
end
StealthCombatUIDB = { controller = { enabled = on } }
local ns = {}
for i = 1, #names do assert(load(srcs[names[i]], names[i]))("StealthCombatUI", ns) end
fire("ADDON_LOADED", "StealthCombatUI")
fire("PLAYER_LOGIN"); fire("PLAYER_ENTERING_WORLD", true, false)
if not on then
  ok(not ns.moduleLoaded.Controller and HomePoint == nil, "off by default, and nothing of HomePoint runs")
  ok(#ns.homePointFiles > 10, "but its files are there")
  return table.concat(out, "\n")
end
ok(ns.moduleLoaded.Controller and swap, "on: listens for the swap")
combat = true
for _ = 1, 20 do tick(.1) end
ok(SCUI_HUD:GetAlpha() > .9, "keyboard: the HUD shows in a fight")
combat = false
swap(true)
local shows = 0
local was = PlayerFrame.Show
PlayerFrame:Hide()
PlayerFrame.Show = function(...) shows = shows + 1 return was(...) end
for _ = 1, 60 do tick(.1) end
fire("PLAYER_ENTERING_WORLD", false, false)
ok(ns.padUp and SCUI_HUD:GetAlpha() < .01, "pad: the HUD steps back")
ok(shows == 0, "pad: Blizzard's player frame is left hidden")
ok(ChatFrame1:GetAlpha() > .99, "pad: chat doesn't fade")
ok(not SCUI_Cooldowns:IsShown(), "pad: no cooldown strip under your character")
swap(false)
for _ = 1, 20 do tick(.1) end
ok(shows > 0 or PlayerFrame:IsShown(), "keyboard: the player frame is back")
combat = true
for _ = 1, 20 do tick(.1) end
ok(SCUI_HUD:GetAlpha() > .9, "keyboard: and the HUD")
combat = false
HomePoint.asleep = true
SlashCmdList.STEALTHUI("controller")
ok(calls[1] == "wake" and calls[2] == "config", "the settings button opens HomePoint's settings")
SlashCmdList.STEALTHUI("controller swap")
ok(HomePoint.db.auto == false, "swapping by itself can be switched off")
fire("PLAYER_LOGOUT")
ok(StealthCombatUIDB.homePoint.volume == 2 and StealthCombatUICharDB.homePoint.look.on, "the separate addon's settings are kept for the built-in one")
ok(#errors == 0, "no errors " .. table.concat(errors, " | "))
return table.concat(out, "\n")
'''
for on in (False, True):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute('MOCK_CLASS = "ROGUE"\n' + open(os.path.join(HERE, "mocks.lua")).read())
    print(lua.eval("function(s, ...) return assert(load(s, 'controller'))(...) end")(SCRIPT, lua.table(*files), lua.table_from(srcs), on))
