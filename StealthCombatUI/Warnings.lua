-- StealthCombatUI — Warnings
-- Two quiet heads-ups (a pop-up, once) before they cost you a farming run:
--   * your gear's durability drops below 25% (and again below 10%)
--   * your bags are nearly full (2 free slots or fewer), and again when they're full
-- Each warns once and resets after you repair / make room. Change them in settings.

local _, ns = ...
ns.Define("Warnings", function() -- runs only while this module is on (see Core.lua, MODULES)

-- === DURABILITY ===============================================================

local warnedAt -- the lowest threshold already warned about

local function LowestDurability()
    local lowest, which
    for slot = 1, 18 do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and max > 0 and not ns.IsSecret(cur) then
            local pct = cur / max * 100
            if not lowest or pct < lowest then lowest, which = pct, slot end
        end
    end
    return lowest, which
end

local function CheckDurability()
    local w = ns.db and ns.db.warnings
    if not (w and w.durability) then return end
    local pct = LowestDurability()
    if not pct then return end
    if pct >= 50 then warnedAt = nil return end -- repaired
    local level = (pct < 10 and 10) or (pct < w.durabilityAt and w.durabilityAt) or nil
    if level and (not warnedAt or level < warnedAt) then
        warnedAt = level
        local text = pct < 1 and "Something you're wearing is broken: repair it."
            or ("Your gear is down to %d%% durability: repair soon."):format(math.floor(pct))
        ns.Toast("|cffff8040" .. text .. "|r", "Interface\\Icons\\Trade_BlackSmithing")
    end
end
ns.On("UPDATE_INVENTORY_DURABILITY", CheckDurability)
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(5, CheckDurability) end)

-- === BAG SPACE ================================================================

local bagsWarned -- "low" or "full"

local function FreeSlots()
    local free = 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local n, family = C_Container.GetContainerNumFreeSlots(bag)
        if n and (family == 0 or family == nil) then free = free + n end -- normal bags only
    end
    return free
end

local function CheckBags()
    local w = ns.db and ns.db.warnings
    if not (w and w.bags) then return end
    local free = FreeSlots()
    if free > w.bagsAt + 2 then bagsWarned = nil return end -- made room
    if free == 0 and bagsWarned ~= "full" then
        bagsWarned = "full"
        ns.Toast("|cffff8040Your bags are full.|r", "Interface\\Icons\\INV_Misc_Bag_08")
    elseif free > 0 and free <= w.bagsAt and not bagsWarned then
        bagsWarned = "low"
        ns.Toast(("|cffffd27aBags almost full: %d free slot%s.|r"):format(free, free == 1 and "" or "s"), "Interface\\Icons\\INV_Misc_Bag_08")
    end
end
ns.On("BAG_UPDATE_DELAYED", CheckBags)

ns.WarningsCheck = function() CheckDurability(); CheckBags() end
end)
