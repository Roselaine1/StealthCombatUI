-- StealthCombatUI — Buff helper
-- One button on the class tools bar that buffs whoever is missing your buff: your target
-- (even a stranger), you, your party or raid. Each click buffs the next person.
--
-- It casts the highest rank the person can receive: the game only lets a rank land on
-- someone at most 10 levels below that rank's level, so a level 20 gets Arcane Intellect
-- rank 2 (level 14), not rank 5 (level 56). Someone with a lower rank than you could give
-- them gets upgraded; a buff running low gets refreshed. Group versions (Arcane Brilliance,
-- Prayer of Fortitude, Gift of the Wild, Greater Blessings) count as having it.
--
-- Mana-only buffs (Arcane Intellect, Divine Spirit, Blessing of Wisdom) skip warriors and rogues.
-- People flagged for PvP are skipped while you aren't, so buffing never flags you.

local _, ns = ...
ns.Define("Buffs", function() -- runs only while this module is on (see Core.lua, MODULES)
local Kit = ns.Kit

-- { name, covers = group versions, mana = only mana users, refresh = seconds left that
--   counts as running low, ranks = { { spellID, level } ... } lowest first }
local BUFFS = {
    MAGE = {
        { name = "Arcane Intellect", covers = { "Arcane Brilliance" }, mana = true, refresh = 300,
          ranks = { { 1459, 1 }, { 1460, 14 }, { 1461, 28 }, { 10156, 42 }, { 10157, 56 } } },
    },
    PRIEST = {
        { name = "Power Word: Fortitude", covers = { "Prayer of Fortitude" }, refresh = 300,
          ranks = { { 1243, 1 }, { 1244, 12 }, { 1245, 24 }, { 2791, 36 }, { 10937, 48 }, { 10938, 60 } } },
        { name = "Divine Spirit", covers = { "Prayer of Spirit" }, mana = true, refresh = 300,
          ranks = { { 14752, 30 }, { 14818, 40 }, { 14819, 50 }, { 27841, 60 } } },
        { name = "Shadow Protection", covers = { "Prayer of Shadow Protection" }, refresh = 120,
          ranks = { { 976, 30 }, { 10957, 42 }, { 10958, 56 } } },
    },
    DRUID = {
        { name = "Mark of the Wild", covers = { "Gift of the Wild" }, refresh = 300,
          ranks = { { 1126, 1 }, { 5232, 10 }, { 6756, 20 }, { 5234, 30 }, { 8907, 40 }, { 9884, 50 }, { 9885, 60 } } },
        { name = "Thorns", refresh = 60,
          ranks = { { 467, 6 }, { 782, 14 }, { 1075, 24 }, { 8914, 34 }, { 9756, 44 }, { 9910, 54 } } },
    },
    PALADIN = {
        { name = "Blessing of Kings", covers = { "Greater Blessing of Kings" }, refresh = 60, blessing = true,
          ranks = { { 20217, 20 } } },
        { name = "Blessing of Wisdom", covers = { "Greater Blessing of Wisdom" }, mana = true, refresh = 60,
          blessing = true, unlessKnown = 20217,
          ranks = { { 19742, 14 }, { 19850, 24 }, { 19852, 34 }, { 19853, 44 }, { 19854, 54 }, { 25290, 60 } } },
        { name = "Blessing of Might", covers = { "Greater Blessing of Might" }, noMana = true, refresh = 60,
          blessing = true, unlessKnown = 20217,
          ranks = { { 19740, 4 }, { 19834, 12 }, { 19835, 22 }, { 19836, 32 }, { 19837, 42 }, { 19838, 52 }, { 25291, 60 } } },
    },
}
ns.BUFF_LIST = BUFFS

-- Every blessing name, to see whether this paladin already blessed someone.
local ALL_BLESSINGS = {}
for _, b in ipairs(BUFFS.PALADIN) do
    table.insert(ALL_BLESSINGS, b.name)
    for _, c in ipairs(b.covers or {}) do table.insert(ALL_BLESSINGS, c) end
end
for _, extra in ipairs({ "Blessing of Salvation", "Blessing of Light", "Blessing of Sanctuary", "Greater Blessing of Salvation",
    "Greater Blessing of Light", "Greater Blessing of Sanctuary" }) do table.insert(ALL_BLESSINGS, extra) end

local function UsesMana(unit)
    local p = UnitPowerType(unit)
    if ns.IsSecret(p) then return true end
    if p == 0 then return true end
    -- A druid in bear or cat form still has mana underneath.
    local _, class = UnitClass(unit)
    return class == "DRUID"
end

local function Level(unit)
    local l = UnitLevel(unit)
    if ns.IsSecret(l) or not l or l <= 0 then return 60 end -- unknown (much higher than you): any rank
    return l
end

-- Should this unit be buffed by anyone at all?
local function Buffable(unit)
    if UnitIsDeadOrGhost(unit) or not UnitIsConnected(unit) then return false end
    if UnitIsCharmed and UnitIsCharmed(unit) then return false end
    if UnitIsPVP(unit) and not UnitIsPVP("player") then return false end
    if unit == "target" and not ns.db.buffs.strangers and not (UnitInParty("target") or UnitInRaid("target")) then
        return false
    end
    return true
end

-- What `buff` should go on `unit`, or nil if they're fine. Returns spellID, reason.
local function Needs(buff, unit)
    if buff.unlessKnown and Kit.Known(buff.unlessKnown) then return nil end
    if buff.mana and not UsesMana(unit) then return nil end
    if buff.noMana and UsesMana(unit) then return nil end
    local best, bestIndex = Kit.BestRank(buff.ranks, Level(unit))
    if not best then return nil end
    local names = { buff.name }
    for _, c in ipairs(buff.covers or {}) do table.insert(names, c) end
    local aura = Kit.Aura(unit, names)
    if not aura then return best, "missing" end
    if aura.left < buff.refresh then return best, "running low" end
    if aura.name == buff.name and aura.spellId then
        local have = Kit.RankIndex(buff.ranks, aura.spellId)
        if have and have < bestIndex then return best, "a lower rank" end
    end
    return nil
end

-- The next person to buff: { unit, spellID, buff, reason }, and how many still need one.
function ns.NextBuff()
    local list = BUFFS[ns.CLASS or ""]
    if not list or not ns.db.buffs.enabled then return nil, 0 end
    local first, waiting = nil, 0
    for _, unit in ipairs(Kit.FriendlyUnits()) do
        if Buffable(unit) then
            local blessedByMe = false
            if ns.IsClass("PALADIN") then
                local a = Kit.Aura(unit, ALL_BLESSINGS)
                blessedByMe = a and a.mine and a.left >= 60
            end
            for _, buff in ipairs(list) do
                if not ns.db.buffs.skip[buff.name] and not (buff.blessing and blessedByMe) then
                    local spell, reason = Needs(buff, unit)
                    if spell then
                        waiting = waiting + 1
                        if not first and Kit.InRange(spell, unit) then
                            first = { unit = unit, spell = spell, buff = buff, reason = reason }
                        end
                        if buff.blessing then break end -- one blessing per person
                    end
                end
            end
        end
    end
    return first, waiting
end

-- Your class's buffs (the settings window makes an on/off button for each).
function Kit.BuffList() return BUFFS[ns.CLASS or ""] or {} end

Kit.Register({ key = "buffs", name = "Buff helper", order = 10,
    classes = { MAGE = true, PRIEST = true, DRUID = true, PALADIN = true },
    help = "buffs whoever is missing yours, at the highest rank they can have",
    check = function()
        if UnitIsDeadOrGhost("player") or IsMounted() then return nil end
        local job, waiting = ns.NextBuff()
        if not job then return nil end
        local cast = Kit.CastText(job.spell) or job.buff.name
        local who = Kit.UnitName(job.unit)
        local level = Level(job.unit)
        local tip = { ("%s on %s%s — %s."):format(cast, who, job.unit == "player" and "" or (" (level " .. level .. ")"), job.reason) }
        if waiting > 1 then table.insert(tip, (waiting - 1) .. " more after this.") end
        return { icon = Kit.SpellIcon(job.spell), badge = waiting > 1 and waiting or nil,
            macro = ("/cast [@%s] %s"):format(job.unit, cast), tip = tip }
    end })

-- === COMMAND ==================================================================

ns.Command("buffs", function(rest)
    local arg = strtrim(rest or "")
    local lower = arg:lower()
    local db = ns.db.buffs
    local list = BUFFS[ns.CLASS or ""]
    if lower == "on" or lower == "off" then
        db.enabled = (lower == "on")
        ns.Print("Buff helper: " .. ns.OnOff(db.enabled) .. ".")
    elseif lower == "strangers" then
        db.strangers = not db.strangers
        ns.Print("Buff your target even when they're not in your group: " .. ns.OnOff(db.strangers) .. ".")
    elseif lower ~= "" and list then
        for _, b in ipairs(list) do
            if b.name:lower():find(lower, 1, true) then
                db.skip[b.name] = not db.skip[b.name]
                ns.Print(b.name .. ": " .. ns.OnOff(not db.skip[b.name]) .. ".")
                Kit.Refresh()
                return
            end
        end
        ns.Print("None of your buffs is called " .. arg .. ".")
    else
        if not list then ns.Print("Your class has no buffs for other people.") return end
        ns.Print("Buff helper: " .. ns.OnOff(db.enabled) .. ". Your buffs:")
        for _, b in ipairs(list) do print(("  %s %s"):format(ns.OnOff(not db.skip[b.name]), b.name)) end
        ns.Help("  |cffffd100/stealthui buffs <name>|r turns one on or off · |cffffd100buffs strangers|r (now "
            .. ns.OnOff(db.strangers) .. ") · |cffffd100buffs on||off|r")
    end
    Kit.Refresh()
end, "buff helper: which buffs it hands out", 8)

ns.OnLoad(function() if not BUFFS[ns.CLASS or ""] then ns.commands.buffs = nil end end)
end)
