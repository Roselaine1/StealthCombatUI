-- StealthCombatUI — Class tools
-- The buttons on the class tools bar (see ClassKit.lua for how the bar works).
--
--   Mage      Conjure Water / Food until you have enough, a mana gem, deciphering
--             Forever's "Scroll: ..." items with Comprehend Scroll, your armor
--   Warlock   Healthstone and Soulstone when you have none, putting the Soulstone on your
--             target (or yourself), your last demon back, Demon Armor
--   Priest    Inner Fire, resurrecting dead group members
--   Paladin   your aura, resurrecting dead group members
--   Shaman    Lightning Shield, a weapon imbue, resurrecting dead group members
--   Hunter    calling / reviving / mending your pet, your aspect
--   Warrior   Battle Shout
--   Rogue     poisons on each weapon (lockpicking has its own window)
-- Buffing other people (Arcane Intellect, Fortitude, Mark of the Wild, blessings) is in Buffs.lua.
--
-- Spells are cast by name where the game picks the highest rank itself.

local _, ns = ...
ns.Define("ClassTools", function() -- runs only while this module is on (see Core.lua, MODULES)
local Kit = ns.Kit
local Register = Kit.Register

local function Classes(...)
    local t = {}
    for _, c in ipairs({ ... }) do t[c] = true end
    return t
end

-- A self-buff reminder: shows when none of `names` is on you (or it has under `early` seconds left).
-- choose() returns the spell name to cast, or nil if you don't know any.
local function SelfBuff(names, choose, early)
    if UnitIsDeadOrGhost("player") or IsMounted() then return nil end
    local aura = Kit.Aura("player", names)
    if aura and aura.left > (early or 120) then return nil end
    local spell = choose()
    if not spell then return nil end
    return { icon = Kit.SpellIcon(spell), macro = "/cast " .. spell, spell = spell,
        tip = { aura and (spell .. " is about to run out.") or ("You don't have " .. spell .. " on.") } }
end

-- The first spell you know from a list of { name, { rank IDs } } (best choice first).
local function FirstKnown(list)
    for _, e in ipairs(list) do
        for _, id in ipairs(e[2]) do
            if Kit.Known(id) then return e[1] end
        end
    end
end

local function KnowsAny(ids)
    for _, id in ipairs(ids) do if Kit.Known(id) then return true end end
    return false
end

-- Your remembered choice, if you still know it; else the first known from `list`.
local function Preferred(memoryKey, list)
    local want = Kit.Recall(memoryKey)
    if want then
        for _, e in ipairs(list) do
            if e[1] == want and KnowsAny(e[2]) then return want end
        end
    end
    return FirstKnown(list)
end

-- When you know more than one choice (armors, auras, demons, aspects, imbues), the button
-- opens a menu of them instead of casting straight away; your pick is remembered.
-- filter(entry) can leave some out (e.g. demons that need a soul shard when you have none).
local function WithChoices(job, memoryKey, list, filter)
    if not job then return nil end
    local current = job.spell or Preferred(memoryKey, list)
    local entries = {}
    for _, e in ipairs(list) do
        if KnowsAny(e[2]) and (not filter or filter(e)) then
            local name = e[1]
            local entry = { icon = Kit.SpellIcon(name), macro = "/cast " .. name, name = name, current = name == current,
                pick = function() Kit.Remember(memoryKey, name) end }
            if entry.current then table.insert(entries, 1, entry) else table.insert(entries, entry) end
        end
    end
    if #entries > 1 then
        job.menu, job.macro = entries, nil
    end
    return job
end

-- Remember what you cast yourself (armor, aura, demon, aspect, imbue), so the reminder uses it.
local MEMORY = {} -- [spell name] = memory key
local function Remembers(key, list) for _, e in ipairs(list) do MEMORY[e[1]] = key end end
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" or ns.IsSecret(spellID) then return end
    local name = Kit.SpellName(spellID)
    if name and MEMORY[name] then Kit.Remember(MEMORY[name], name) end
    Kit.Soon()
end)

-- === MAGE =====================================================================

local WATER = { 5504, 5505, 5506, 6127, 10138, 10139, 10140 }
local WATER_ITEMS = { 5350, 2288, 2136, 3772, 8077, 8078, 8079 }
local FOOD = { 587, 597, 990, 6129, 10144, 10145, 28612 }
local FOOD_ITEMS = { 5349, 1113, 1114, 1487, 8075, 8076, 22895 }
local GEM_SPELLS = { 759, 3552, 10053, 10054 }
local GEM_ITEMS = { 5514, 5513, 8007, 8008 }
local MAGE_ARMOR = {
    { "Ice Armor", { 7302, 7320, 10219, 10220 } },
    { "Frost Armor", { 168, 7300, 7301 } },
    { "Mage Armor", { 6117, 22782, 22783 } },
}
Remembers("armor", MAGE_ARMOR)

local function BestKnownIndex(ids)
    for i = #ids, 1, -1 do if Kit.Known(ids[i]) then return i end end
end

local function Conjure(spells, items, target, what)
    local i = BestKnownIndex(spells)
    if not i then return nil end
    local have = Kit.CountAll(items)
    if have >= target then return nil end
    local name = Kit.SpellName(spells[i]) or ("Conjure " .. what)
    return { icon = Kit.ItemIcon(items[i]) or Kit.SpellIcon(spells[i]), macro = "/cast " .. name, badge = have,
        tip = { ("You have %d %s; keeps conjuring up to %d."):format(have, what, target),
                "Change it in the Class tools bar settings (right-click the minimap button)." } }
end

Register({ key = "armor", name = "Mage armor", classes = Classes("MAGE"), order = 20,
    help = "your Ice / Frost / Mage Armor (the one you last cast)",
    check = function()
        return WithChoices(SelfBuff({ "Ice Armor", "Frost Armor", "Mage Armor" },
            function() return Preferred("armor", MAGE_ARMOR) end, 180), "armor", MAGE_ARMOR)
    end })

Register({ key = "water", name = "Conjure Water", classes = Classes("MAGE"), order = 30,
    check = function() return Conjure(WATER, WATER_ITEMS, ns.db.kit.waterTarget, "water") end })

Register({ key = "food", name = "Conjure Food", classes = Classes("MAGE"), order = 31,
    check = function() return Conjure(FOOD, FOOD_ITEMS, ns.db.kit.foodTarget, "food") end })

Register({ key = "gem", name = "Mana gem", classes = Classes("MAGE"), order = 32,
    check = function()
        local i = BestKnownIndex(GEM_SPELLS)
        if not i or Kit.Count(GEM_ITEMS[i]) > 0 then return nil end
        local name = Kit.SpellName(GEM_SPELLS[i])
        if not name then return nil end
        return { icon = Kit.ItemIcon(GEM_ITEMS[i]), macro = "/cast " .. name, tip = { "You have no mana gem." } }
    end })

-- Forever's mage scrolls: "Scroll: KWYJIBO" and friends. Comprehend Scroll, then the scroll.
local function FindScrolls()
    local first, count = nil, 0
    Kit.EachBagItem(function(bag, slot, info)
        local link = info.hyperlink
        if type(link) == "string" and not ns.IsSecret(link) and (link:find("%[Scroll: ") or link:find("%[Spell Notes: ")) then
            count = count + (info.stackCount or 1)
            first = first or { bag = bag, slot = slot, link = link, icon = info.iconFileID }
        end
    end)
    return first, count
end

Register({ key = "scroll", name = "Decipher scroll", classes = Classes("MAGE"), order = 40,
    help = "Comprehend Scroll on the untranslated scrolls in your bags",
    check = function()
        if not Kit.KnownName("Comprehend Scroll") then return nil end
        local scroll, count = FindScrolls()
        if not scroll then return nil end
        return { icon = scroll.icon or "Interface\\Icons\\INV_Scroll_03", badge = count > 1 and count or nil,
            macro = ("/cast Comprehend Scroll\n/use %d %d"):format(scroll.bag, scroll.slot),
            tip = { "Deciphers " .. scroll.link .. ".", "Stand still for the cast.",
                    count > 1 and (count .. " scrolls to read.") or nil } }
    end })

-- === WARLOCK ==================================================================

local SHARD = 6265
local HEALTHSTONE = { 6201, 6202, 5699, 11729, 11730 }
local HEALTHSTONE_ITEMS = { 5512, 19004, 19005, 5511, 19006, 19007, 5509, 19008, 19009, 5510, 19010, 19011, 9421, 19012, 19013 }
local SOULSTONE = { 693, 20752, 20755, 20756, 20757 }
local SOULSTONE_ITEMS = { 16896, 16895, 16893, 16892, 5232 } -- best first
local DEMON_ARMOR = {
    { "Demon Armor", { 706, 1086, 11733, 11734, 11735 } },
    { "Demon Skin", { 687, 696 } },
}
local DEMONS = {
    { "Summon Voidwalker", { 697 }, true }, { "Summon Felhunter", { 691 }, true },
    { "Summon Succubus", { 712 }, true }, { "Summon Imp", { 688 }, false },
}
Remembers("demon", DEMONS)

local function Shards() return Kit.Count(SHARD) end

-- The demon a click would bring: your choice, or the Imp when that needs a shard you don't have.
local function DemonToSummon()
    local want = Preferred("demon", DEMONS)
    if not want then return nil end
    -- Everything but the Imp costs a shard.
    for _, d in ipairs(DEMONS) do
        if d[1] == want and d[3] and Shards() == 0 then want = KnowsAny({ 688 }) and "Summon Imp" or nil end
    end
    return want
end

-- Macro conditions under which a pet button is needed in combat: no pet, or a dead one
-- (never while you're dead yourself).
local PET_GONE = { "[nopet]", "[@pet,dead]" }
local YOU_DEAD = { "[@player,dead]" }

Register({ key = "demonarmor", name = "Demon Armor", classes = Classes("WARLOCK"), order = 20,
    check = function()
        return SelfBuff({ "Demon Armor", "Demon Skin" }, function() return FirstKnown(DEMON_ARMOR) end, 180)
    end })

Register({ key = "demon", name = "Summon your demon", classes = Classes("WARLOCK"), order = 25,
    help = "brings back the demon you last summoned",
    check = function()
        if UnitExists("pet") and not UnitIsDead("pet") then return nil end
        if IsMounted() or UnitIsDeadOrGhost("player") then return nil end
        local want = DemonToSummon()
        if not want then return nil end
        local shards = Shards()
        return WithChoices({ icon = Kit.SpellIcon(want), macro = "/cast " .. want, spell = want,
            tip = { "No demon out." } }, "demon", DEMONS, function(d) return not d[3] or shards > 0 end)
    end,
    -- In a fight: armed with that demon, shown by the game if your demon dies or is gone.
    combat = function()
        local want = DemonToSummon()
        if not want then return nil end
        return { icon = Kit.SpellIcon(want), macro = "/cast " .. want, when = PET_GONE, unless = YOU_DEAD,
            tip = { "Your demon is gone.", "Click: " .. want } }
    end })

Register({ key = "healthstone", name = "Create Healthstone", classes = Classes("WARLOCK"), order = 30,
    check = function()
        local i = BestKnownIndex(HEALTHSTONE)
        local id = i and HEALTHSTONE[i]
        if not id or Kit.CountAll(HEALTHSTONE_ITEMS) > 0 or Shards() == 0 then return nil end
        local name = Kit.SpellName(id)
        if not name then return nil end
        return { icon = Kit.SpellIcon(id), macro = "/cast " .. name, badge = Shards(),
            tip = { "You have no healthstone.", Shards() .. " soul shards." } }
    end })

Register({ key = "soulstone", name = "Create Soulstone", classes = Classes("WARLOCK"), order = 31,
    check = function()
        local i = BestKnownIndex(SOULSTONE)
        if not i or Kit.CountAll(SOULSTONE_ITEMS) > 0 or Shards() == 0 then return nil end
        local name = Kit.SpellName(SOULSTONE[i])
        if not name then return nil end
        return { icon = Kit.SpellIcon(SOULSTONE[i]), macro = "/cast " .. name, badge = Shards(),
            tip = { "You have no soulstone.", Shards() .. " soul shards." } }
    end })

local function SoulstoneOut()
    for _, unit in ipairs(Kit.FriendlyUnits()) do
        local a = Kit.Aura(unit, { "Soulstone Resurrection" })
        if a and a.mine then return Kit.UnitName(unit) end
    end
end

local function ItemReady(id)
    local start, duration
    if C_Container and C_Container.GetItemCooldown then start, duration = C_Container.GetItemCooldown(id)
    elseif GetItemCooldown then start, duration = GetItemCooldown(id) end
    if ns.IsSecret(start) then return true end
    return not start or start == 0 or (duration or 0) <= 1.5
end

Register({ key = "usesoulstone", name = "Use Soulstone", classes = Classes("WARLOCK"), order = 32,
    help = "on your friendly target, or yourself",
    check = function()
        local item = Kit.FirstOwned(SOULSTONE_ITEMS)
        if not item or not ItemReady(item) or SoulstoneOut() then return nil end
        local onTarget = UnitExists("target") and UnitIsPlayer("target") and UnitCanAssist("player", "target")
            and not UnitIsDeadOrGhost("target")
        local who = onTarget and Kit.UnitName("target") or "you"
        return { icon = Kit.ItemIcon(item), macro = ("/use [@target,help,nodead][@player] item:%d"):format(item),
            tip = { "Soulstone on " .. who .. ".", "Target a healer first to put it on them." } }
    end })

-- === RESURRECTING (priest, paladin, shaman) ===================================

local RES = {
    PRIEST = { 2006, 2010, 10880, 10881, 20770 },
    PALADIN = { 7328, 10322, 10324, 20772, 20773 },
    SHAMAN = { 2008, 20609, 20610, 20776, 20777 },
}

Register({ key = "res", name = "Resurrect", classes = Classes("PRIEST", "PALADIN", "SHAMAN"), order = 60,
    help = "dead group members near you",
    check = function()
        local ranks = RES[ns.CLASS]
        local i = ranks and BestKnownIndex(ranks)
        if not i or UnitIsDeadOrGhost("player") then return nil end
        local spell = Kit.SpellName(ranks[i])
        if not spell then return nil end
        local first, dead = nil, 0
        for _, unit in ipairs(Kit.FriendlyUnits()) do
            if unit ~= "player" and UnitIsDead(unit) and not UnitIsGhost(unit) and UnitIsConnected(unit)
                and not (UnitHasIncomingResurrection and UnitHasIncomingResurrection(unit)) then
                dead = dead + 1
                if not first and Kit.InRange(ranks[i], unit) then first = unit end
            end
        end
        if not first then return nil end
        return { icon = Kit.SpellIcon(ranks[i]), macro = ("/cast [@%s] %s"):format(first, spell),
            badge = dead > 1 and dead or nil, tip = { spell .. " on " .. Kit.UnitName(first) .. "." } }
    end })

-- === PRIEST ===================================================================

Register({ key = "innerfire", name = "Inner Fire", classes = Classes("PRIEST"), order = 20,
    check = function()
        return SelfBuff({ "Inner Fire" }, function()
            return KnowsAny({ 588, 7128, 602, 1006, 10951, 10952 }) and "Inner Fire" or nil end, 120)
    end })

-- === PALADIN ==================================================================

local AURAS = {
    { "Devotion Aura", { 465, 10290, 643, 10291, 1032, 10292, 10293 } },
    { "Retribution Aura", { 7294, 10298, 10299, 10300, 10301 } },
    { "Concentration Aura", { 19746 } },
    { "Sanctity Aura", { 20218 } },
    { "Shadow Resistance Aura", { 19876, 19895, 19896 } },
    { "Frost Resistance Aura", { 19888, 19897, 19898 } },
    { "Fire Resistance Aura", { 19891, 19899, 19900 } },
}
Remembers("aura", AURAS)

Register({ key = "aura", name = "Paladin aura", classes = Classes("PALADIN"), order = 20,
    help = "the aura you last used",
    check = function()
        local names = {}
        for _, a in ipairs(AURAS) do table.insert(names, a[1]) end
        if UnitIsDeadOrGhost("player") then return nil end
        local on = Kit.Aura("player", names)
        if on and on.mine then return nil end
        local spell = Preferred("aura", AURAS)
        if not spell then return nil end
        return WithChoices({ icon = Kit.SpellIcon(spell), macro = "/cast " .. spell, spell = spell,
            tip = { "No aura on." } }, "aura", AURAS)
    end })

-- === SHAMAN ===================================================================

local IMBUES = {
    { "Windfury Weapon", { 8232, 8235, 10486, 16362 } },
    { "Flametongue Weapon", { 8024, 8027, 8030, 16339, 16341, 16342 } },
    { "Frostbrand Weapon", { 8033, 8038, 10456, 16355, 16356 } },
    { "Rockbiter Weapon", { 8017, 8018, 8019, 10399, 16314, 16315, 16316 } },
}
Remembers("imbue", IMBUES)

Register({ key = "shield", name = "Lightning Shield", classes = Classes("SHAMAN"), order = 20,
    check = function()
        return SelfBuff({ "Lightning Shield" }, function()
            return KnowsAny({ 324, 325, 905, 945, 8134, 10431, 10432 }) and "Lightning Shield" or nil end, 60)
    end })

local function IsWeapon(slot)
    local link = GetInventoryItemLink("player", slot)
    if not link then return false end
    local id = ns.ItemIDFromLink(link)
    if not (id and C_Item and C_Item.GetItemInfoInstant) then return false end
    local classID, subClassID = select(6, C_Item.GetItemInfoInstant(id))
    return classID == 2 and subClassID ~= 20, link -- 20 = fishing pole (the lure button handles those)
end

local function WeaponEnchants()
    if not GetWeaponEnchantInfo then return false, 0, false, 0 end
    local hasMain, mainMs, _, _, hasOff, offMs = GetWeaponEnchantInfo()
    -- hidden by the game: treat as "still on" (not yet known) rather than nag
    if ns.IsSecret(hasMain) or ns.IsSecret(mainMs) or ns.IsSecret(hasOff) or ns.IsSecret(offMs) then
        return true, math.huge, true, math.huge
    end
    return hasMain, (mainMs or 0) / 1000, hasOff, (offMs or 0) / 1000
end

Register({ key = "imbue", name = "Weapon imbue", classes = Classes("SHAMAN"), order = 21,
    help = "the imbue you last used",
    check = function()
        if UnitIsDeadOrGhost("player") or IsMounted() or not IsWeapon(16) then return nil end
        local hasMain, left = WeaponEnchants()
        if hasMain and left > 30 then return nil end
        local spell = Preferred("imbue", IMBUES)
        if not spell then return nil end
        return WithChoices({ icon = Kit.SpellIcon(spell), macro = "/cast " .. spell, spell = spell,
            tip = { hasMain and (spell .. " is about to run out.") or "Your weapon has no imbue." } }, "imbue", IMBUES)
    end })

-- === HUNTER ===================================================================

local ASPECTS = {
    { "Aspect of the Hawk", { 13165, 14318, 14319, 14320, 14321, 14322, 25296 } },
    { "Aspect of the Monkey", { 13163 } },
    { "Aspect of the Wild", { 20043, 20190 } },
    { "Aspect of the Pack", { 13159 } },
    { "Aspect of the Cheetah", { 5118 } },
    { "Aspect of the Beast", { 13161 } },
}
Remembers("aspect", ASPECTS)

Register({ key = "pet", name = "Your pet", classes = Classes("HUNTER"), order = 20,
    help = "call, revive or mend your pet",
    check = function()
        if UnitIsDeadOrGhost("player") or IsMounted() or not Kit.Known(883) then return nil end
        if not UnitExists("pet") or UnitIsDead("pet") then
            return { icon = Kit.SpellIcon(982) or Kit.SpellIcon(883),
                macro = "/cast [nopet] Call Pet\n/cast Revive Pet",
                tip = { "No pet out: calls it, or revives it if it's dead." } }
        end
        local hp, max = UnitHealth("pet"), UnitHealthMax("pet")
        if ns.IsSecret(hp) or ns.IsSecret(max) or not max or max == 0 then return nil end
        if hp / max < 0.6 and Kit.Known(136) then
            return { icon = Kit.SpellIcon(136), macro = "/cast Mend Pet",
                tip = { ("Your pet is at %d%% health."):format(math.floor(hp / max * 100)) } }
        end
    end,
    -- In a fight: shown by the game when your pet dies or is gone. A dead pet is revived; with
    -- no pet, Call Pet, and Revive Pet as a fallback (a dead pet that has left the world).
    combat = function()
        if not Kit.Known(883) then return nil end
        local revive = Kit.Known(982)
        return { icon = Kit.SpellIcon(revive and 982 or 883), when = PET_GONE, unless = YOU_DEAD,
            macro = revive and "/cast [@pet,dead] Revive Pet; [nopet] Call Pet\n/cast [nopet] Revive Pet" or "/cast [nopet] Call Pet",
            tip = { "Your pet is gone.", revive and "Click: revives it, or calls it." or "Click: calls it." } }
    end })

Register({ key = "aspect", name = "Aspect", classes = Classes("HUNTER"), order = 21,
    help = "the aspect you last used",
    check = function()
        local names = {}
        for _, a in ipairs(ASPECTS) do table.insert(names, a[1]) end
        return WithChoices(SelfBuff(names, function() return Preferred("aspect", ASPECTS) end, 0), "aspect", ASPECTS)
    end })

-- === WARRIOR ==================================================================

Register({ key = "shout", name = "Battle Shout", classes = Classes("WARRIOR"), order = 20,
    check = function()
        if not KnowsAny({ 6673, 5242, 6192, 11549, 11550, 11551, 25289 }) then return nil end
        local rage = UnitPower("player", 1)
        if ns.IsSecret(rage) or (rage or 0) < 10 then return nil end
        return SelfBuff({ "Battle Shout" }, function() return "Battle Shout" end, 15)
    end })

-- === ROGUE: POISONS ===========================================================

local POISONS = { -- best first
    instant = { 8928, 8927, 8926, 6950, 6949, 6947 },
    deadly = { 20844, 8985, 8984, 2893, 2892 },
    crippling = { 3776, 3775 },
    mind = { 9186, 6951, 5237 },
    wound = { 10922, 10921, 10920, 10918 },
}
local POISON_NAMES = { instant = "Instant", deadly = "Deadly", crippling = "Crippling", mind = "Mind-numbing", wound = "Wound" }

local KIND_ORDER = { "instant", "deadly", "wound", "crippling", "mind" }

-- The weapon's own picture is the button (hover it to see which weapon). One click puts your
-- chosen poison on it (or, if you haven't chosen or have none of it left, the first poison you
-- have). Shift-click opens the poisons in your bags to choose another; that choice is kept.
-- The poisons in your bags for this weapon (your choice first), and the one a click puts on.
local function PoisonChoices(slot, hand)
    local prefKey = slot == 16 and "poisonMH" or "poisonOH"
    local pref = ns.db.kit[prefKey]
    local entries = {}
    for _, kind in ipairs(KIND_ORDER) do
        local item = Kit.FirstOwned(POISONS[kind])
        if item then
            local entry = { icon = Kit.ItemIcon(item), name = Kit.ItemName(item), count = Kit.Count(item),
                macro = ("/use item:%d\n/use %d"):format(item, slot), current = kind == pref,
                pick = function() ns.db.kit[prefKey] = kind end,
                tip = { "Puts it on your " .. hand .. "." } }
            if entry.current then table.insert(entries, 1, entry) else table.insert(entries, entry) end
        end
    end
    if #entries == 0 then return nil end
    local chosen = entries[1].current and entries[1] or nil
    return entries, chosen or entries[1] -- (what one click puts on)
end

local function PoisonTool(slot, hand)
    return function()
        if UnitIsDeadOrGhost("player") or IsMounted() then return nil end
        local isWeapon, link = IsWeapon(slot)
        if not isWeapon then return nil end
        local hasMain, mainLeft, hasOff, offLeft = WeaponEnchants()
        local has, left = hasMain, mainLeft
        if slot == 17 then has, left = hasOff, offLeft end
        if has and left > 180 then return nil end
        local entries, quick = PoisonChoices(slot, hand)
        if not entries then return nil end
        return { icon = GetInventoryItemTexture("player", slot) or "Interface\\Icons\\INV_Sword_04",
            corner = quick.icon, menu = entries, macro = quick.macro, after = quick.pick,
            alert = not has and { 0.25, 1, 0.3 } or nil, -- no poison at all: a green glow you'll notice
            tip = { link, has and ("Poison running out: " .. math.floor(left / 60) .. " min left.") or "No poison on it.",
                    "|cff66ff66Click: put on " .. quick.name .. "|r",
                    "Shift-click: choose another poison" } }
    end
end

-- This weapon's enchant: has it one, seconds left; hidden = true when the game hides it.
local function EnchantOf(slot)
    local ok, hasMain, mainMs, _, _, hasOff, offMs = pcall(GetWeaponEnchantInfo)
    if not ok then return false, 0, true end
    local has, ms = hasMain, mainMs
    if slot == 17 then has, ms = hasOff, offMs end
    if ns.IsSecret(has) or ns.IsSecret(ms) then return nil, nil, true end
    return has, (type(ms) == "number" and ms or 0) / 1000, false
end

local POISON_ARM_UNDER = 10 * 60 -- a poison with this long left won't run out in a fight

-- In a fight: armed when you have a poison for the weapon and its poison is missing, has under
-- 10 minutes left, or is hidden by the game (no macro condition can tell a missing poison).
-- Dimmed while the weapon still has one and lit when it has none.
local function PoisonCombat(slot, hand)
    return function()
        if not IsWeapon(slot) then return nil end
        local has, left, hidden = EnchantOf(slot)
        if not hidden and has and left >= POISON_ARM_UNDER then return nil end
        local _, quick = PoisonChoices(slot, hand)
        if not quick then return nil end
        return { icon = GetInventoryItemTexture("player", slot) or "Interface\\Icons\\INV_Sword_04",
            corner = quick.icon, macro = quick.macro, after = quick.pick, when = { "[combat]" },
            tip = { "Click: put on " .. quick.name .. " (" .. hand .. ")" },
            shade = function() -- "on", "off", or nil when the game hides it
                local on, _, unknown = EnchantOf(slot)
                if unknown then return nil end
                return on and "on" or "off"
            end }
    end
end

Register({ key = "poisonmh", name = "Main-hand poison", classes = Classes("ROGUE"), order = 20,
    check = PoisonTool(16, "main hand"), combat = PoisonCombat(16, "main hand") })
Register({ key = "poisonoh", name = "Off-hand poison", classes = Classes("ROGUE"), order = 21,
    check = PoisonTool(17, "off hand"), combat = PoisonCombat(17, "off hand") })

-- === SETTINGS COMMANDS ========================================================

-- Still works as a shortcut; the menu on the weapon button does the same.
Kit.commands.poison = function(args)
    local hand, kind = args[2], args[3]
    if (hand ~= "mh" and hand ~= "oh") or not POISONS[kind or ""] then
        ns.Print(("Poisons: main hand %s, off hand %s. Usage: /stealthui kit poison mh||oh instant||deadly||crippling||mind||wound"):format(
            POISON_NAMES[ns.db.kit.poisonMH] or "?", POISON_NAMES[ns.db.kit.poisonOH] or "?"))
        return
    end
    ns.db.kit[hand == "mh" and "poisonMH" or "poisonOH"] = kind
    ns.Print(("%s hand: %s Poison."):format(hand == "mh" and "Main" or "Off", POISON_NAMES[kind]))
    Kit.Refresh()
end

local function Target(key, label)
    return function(args)
        local n = tonumber(args[2])
        if not n then ns.Print(("Conjures %s until you have %d. Usage: /stealthui kit %s <number>"):format(label, ns.db.kit[key], args[1])) return end
        ns.db.kit[key] = math.max(0, math.floor(n))
        ns.Print(("Conjures %s until you have %d."):format(label, ns.db.kit[key]))
        Kit.Refresh()
    end
end
Kit.commands.water = Target("waterTarget", "water")
Kit.commands.food = Target("foodTarget", "food")

ns.OnLoad(function()
    if ns.IsClass("MAGE") then
        table.insert(Kit.extraHelp, "  |cffffd100/stealthui kit water <n>|r / |cffffd100food <n>|r — how much to keep conjured")
    elseif ns.IsClass("ROGUE") then
        table.insert(Kit.extraHelp, "  |cffffd100/stealthui kit poison mh||oh <kind>|r — which poison goes on each weapon")
    end
end)
end)
