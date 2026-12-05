-- StealthCombatUI — Rare alerts
-- When a rare or rare elite shows up, you hear it and see it: a pop-up with its name and level,
-- a chat line, and a sound. Each rare alerts once (again only after 10 minutes).
-- It watches enemy nameplates (turn them on: V), your target and mouseover, and the rare
-- markers on the minimap where the game shows them.

local _, ns = ...
ns.Define("RareAlert", function() -- runs only while this module is on (see Core.lua, MODULES)

local AGAIN_AFTER = 600   -- seconds before the same rare alerts again
local seen = {}           -- [guid or name] = time it was announced
local RARE = { rare = true, rareelite = true }

local function Plain(v) if ns.IsSecret(v) then return nil end return v end

local function Announce(key, name, level, elite)
    local db = ns.db.rareAlert
    if not db.enabled or not name then return end
    local now = GetTime()
    if seen[key] and now - seen[key] < AGAIN_AFTER then return end
    seen[key] = now
    if name ~= key then seen[name] = now end -- the same rare seen by name and by marker counts once
    local what = elite and "Rare elite" or "Rare"
    local lvl = level and level > 0 and (" (%d)"):format(level) or ""
    if ns.Toast then ns.Toast(("|cffc0d8ff%s:|r %s%s"):format(what, name, lvl), "Interface\\Icons\\Ability_Hunter_SniperShot") end
    ns.Print(("|cffc0d8ff%s spotted:|r %s%s. /tar %s"):format(what, name, lvl, name))
    if db.sound then PlaySound((SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "Master") end
    if db.flash and FlashClientIcon then FlashClientIcon() end
end
ns.AnnounceRare = Announce

local function CheckUnit(unit)
    if not UnitExists(unit) then return end
    local class = Plain(UnitClassification(unit))
    if not (class and RARE[class]) then return end
    if Plain(UnitIsDead(unit)) then return end
    if Plain(UnitIsFriend("player", unit)) then return end
    local name = Plain(UnitName(unit))
    if not name then return end
    local guid = Plain(UnitGUID(unit)) or name
    if seen[name] and GetTime() - seen[name] < AGAIN_AFTER then return end
    Announce(guid, name, Plain(UnitLevel(unit)), class == "rareelite")
end
ns.CheckRareUnit = CheckUnit

ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) CheckUnit(unit) end)
ns.On("PLAYER_TARGET_CHANGED", function() CheckUnit("target") end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() CheckUnit("mouseover") end)

-- Minimap markers (where the game has them): skull markers are rares.
ns.On("VIGNETTE_MINIMAP_UPDATED", function(_, id, onMinimap)
    if not (onMinimap and C_VignetteInfo and C_VignetteInfo.GetVignetteInfo) then return end
    local info = C_VignetteInfo.GetVignetteInfo(id)
    if not (info and info.name) then return end
    local atlas = (info.atlasName or ""):lower()
    if not atlas:find("kill") then return end -- treasures and events have other markers
    Announce(info.objectGUID or info.name, info.name, nil, atlas:find("elite") ~= nil)
end)

ns.Command("rare", function(rest)
    local db = ns.db.rareAlert
    local arg = (rest or ""):lower()
    if arg == "sound" then db.sound = not db.sound; ns.Print("Rare alert sound: " .. ns.OnOff(db.sound) .. ".")
    elseif arg == "test" then seen["Test Rare"] = nil; Announce("Test Rare", "Old Murk-Eye", 32, true)
    elseif arg == "reset" then wipe(seen); ns.Print("Rare alerts reset: every rare alerts again.")
    else
        ns.Print(("Rare alerts: %s, sound %s."):format(ns.OnOff(db.enabled), ns.OnOff(db.sound)))
        print("  |cffffd100/stealthui rare test|r — see and hear one now")
        print("  |cffffd100/stealthui rare sound|r — sound on or off")
        print("  |cffffd100/stealthui rare reset|r — forget which rares you've seen")
        print("  Turn on enemy nameplates (V) so rares are seen as soon as they're on screen.")
    end
end, "an alert when a rare or rare elite shows up", 6)

end)
