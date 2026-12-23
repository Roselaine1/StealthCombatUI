-- StealthCombatUI — Controller
-- Play with a gamepad: HomePoint, a Final Fantasy XI-style controller interface, comes up when
-- you touch the pad and steps aside for StealthCombatUI when you use the keyboard or mouse.
--
-- HomePoint is an addon of its own. A copy of it rides along in the HomePoint folder here
-- (tools/carry_homepoint.py) and none of it runs unless this module is on. If the separate
-- HomePoint addon is installed too, that one is used, so there are never two.

local _, ns = ...
ns.homePointFiles = {} -- filled by HomePoint/*.lua

ns.Define("Controller", function()
local hp = _G.HomePoint
local separate = hp ~= nil
if hp and not hp.OnSwap then
    ns.Print("The separate HomePoint addon is an older version that can't swap by itself. Update it, or remove it to use the one built in here.")
    return
end
if not hp then
    hp = { PATH = "Interface\\AddOns\\StealthCombatUI\\HomePoint\\", carried = true }
    for _, file in ipairs(ns.homePointFiles) do file("StealthCombatUI", hp) end
    ns.db.homePoint = ns.db.homePoint or {}
    ns.charDB.homePoint = ns.charDB.homePoint or {}
    hp.Load(ns.db.homePoint, ns.charDB.homePoint)
end

-- While the pad is in use ns.padUp is true: the Fader stops hiding things (HomePoint decides
-- what's on screen), and the parts that sit under your character stay away.
hp.OnSwap(function(up)
    ns.padUp = up and true or false
    if ns.UpdateCooldownStrip then ns.UpdateCooldownStrip() end
    if ns.KitRefresh then ns.KitRefresh() end
end)

-- With the separate addon: keep a copy of its settings, so removing it loses nothing.
local function Copy(t)
    if type(t) ~= "table" then return t end
    local new = {}
    for k, v in pairs(t) do new[k] = Copy(v) end
    return new
end
if separate then
    ns.On("PLAYER_LOGOUT", function()
        ns.db.homePoint, ns.charDB.homePoint = Copy(_G.HomePointDB), Copy(_G.HomePointCharDB)
    end)
end

ns.Command("controller", function(rest)
    if rest == "swap" then
        if not hp.db.on then return hp.Welcome() end
        hp.db.auto = not hp.db.auto
        hp.SetAuto()
        ns.Print("Swap between controller and keyboard by itself: " .. ns.OnOff(hp.db.auto) .. ".")
    elseif InCombatLockdown() then
        ns.Print("That has to wait until the fight is over.")
    elseif not hp.db.on then
        hp.Welcome()
    else
        if hp.asleep then hp.Wake() end
        hp.ShowConfig()
    end
end, "the controller interface's settings (swap)", 60)
end)
