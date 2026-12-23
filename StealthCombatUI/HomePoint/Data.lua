-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- Spellbook, bags, and the macro book each character carries.
local _, ns = ...

local BANK = Enum.SpellBookSpellBank.Player
local SPELL = Enum.SpellBookItemType.Spell
ns.spells = {}

function ns.ReadSpells()
    local list, byName = {}, {}
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
        if info and not info.shouldHide and not info.offSpecID then
            for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local s = C_SpellBook.GetSpellBookItemInfo(slot, BANK)
                if s and s.itemType == SPELL and not s.isPassive and s.name and s.name ~= "" then
                    local e = byName[s.name]
                    if not e then
                        e = { name = s.name, line = info.name }
                        byName[s.name] = e
                        list[#list + 1] = e
                    end
                    e.id, e.icon = s.spellID or s.actionID, s.iconID   -- later entries are higher ranks
                    local magic = false
                    local ok, costs = pcall(C_Spell.GetSpellPowerCost, e.id)
                    for _, c in ipairs(ok and costs or {}) do
                        if c.type == Enum.PowerType.Mana then magic = true end
                    end
                    e.magic = magic
                    local ok2, help = pcall(C_Spell.IsSpellHelpful, e.id)
                    e.help = ok2 and help and true or false
                end
            end
        end
    end
    ns.spells, ns.spellByName = list, byName
    return list
end

function ns.ReadBags()
    local list, seen = {}, {}
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local it = C_Container.GetContainerItemInfo(bag, slot)
            if it and it.itemID then
                local e = seen[it.itemID]
                if e then
                    e.count = e.count + it.stackCount
                else
                    e = { id = it.itemID, name = C_Item.GetItemNameByID(it.itemID) or it.itemName or "?",
                        icon = it.iconFileID, count = it.stackCount, bag = bag, slot = slot, quality = it.quality }
                    e.use = C_Item.GetItemSpell(it.itemID) ~= nil
                    e.wear = C_Item.IsEquippableItem(it.itemID)
                    seen[it.itemID] = e
                    list[#list + 1] = e
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.use ~= b.use then return a.use end
        return a.name < b.name
    end)
    ns.bags = list
    return list
end

-- Starter palettes. Each list is tried in order and anything the character hasn't learned is skipped.
-- "@" after a name means "ask who it's for". Sets 2+ load by themselves with the matching stealth/stance/form.
local START = {
    ROGUE = {
        { L = { "Gouge", "Kidney Shot", "Blind", "Evasion", "Sprint", "Feint", "Vanish", "Distract", "First Aid", "Stealth" },
          R = { "Mutilate", "Eviscerate", "Slice and Dice", "Rupture", "Expose Armor", "Cold Blood", "Throw", "Backstab", "Sinister Strike", "Kick" } },
        { L = { "Sap", "Distract", "Pick Pocket", "Sprint", "Vanish", "Disarm Trap", "Pick Lock", "Evasion", "Blind", "Stealth" },
          R = { "Ambush", "Cheap Shot", "Garrote", "Sap", "Pick Pocket", "Backstab", "Mutilate", "Premeditation", "Throw", "Kick" } },
    },
    WARLOCK = {
        { L = { "Fear", "Death Coil", "Drain Life", "Health Funnel", "Life Tap", "Howl of Terror", "Banish", "Drain Soul", "Demon Armor", "Ritual of Summoning" },
          R = { "Shadow Bolt", "Corruption", "Immolate", "Curse of Agony", "Siphon Life", "Searing Pain", "Shadowburn", "Conflagrate", "Rain of Fire", "Shoot" } },
    },
    MAGE = {
        { L = { "Frost Nova", "Blink", "Polymorph", "Ice Block", "Ice Barrier", "Mana Shield", "Evocation", "Remove Lesser Curse@", "Arcane Intellect@", "Frost Armor" },
          R = { "Frostbolt", "Fireball", "Fire Blast", "Cone of Cold", "Scorch", "Pyroblast", "Arcane Explosion", "Arcane Missiles", "Blizzard", "Shoot" } },
    },
    PRIEST = {
        { L = { "Flash Heal@", "Greater Heal@", "Renew@", "Power Word: Shield@", "Heal@", "Lesser Heal@", "Dispel Magic@", "Prayer of Healing", "Power Word: Fortitude@", "Resurrection" },
          R = { "Smite", "Shadow Word: Pain", "Mind Blast", "Mind Flay", "Holy Fire", "Vampiric Embrace", "Psychic Scream", "Fade", "Inner Fire", "Shoot" } },
    },
    PALADIN = {
        { L = { "Flash of Light@", "Holy Light@", "Cleanse@", "Lay on Hands@", "Blessing of Protection@", "Holy Shock@", "Divine Shield", "Blessing of Might@", "Blessing of Wisdom@", "Redemption" },
          R = { "Judgement", "Seal of Righteousness", "Seal of Command", "Consecration", "Hammer of Wrath", "Exorcism", "Holy Wrath", "Seal of the Crusader", "Divine Protection", "Hammer of Justice" } },
    },
    SHAMAN = {
        { L = { "Lesser Healing Wave@", "Healing Wave@", "Chain Heal@", "Cure Poison@", "Healing Stream Totem", "Mana Spring Totem", "Tremor Totem", "Grounding Totem", "Ghost Wolf", "Ancestral Spirit" },
          R = { "Lightning Bolt", "Stormstrike", "Flame Shock", "Frost Shock", "Chain Lightning", "Searing Totem", "Strength of Earth Totem", "Windfury Totem", "Lightning Shield", "Earth Shock" } },
    },
    HUNTER = {
        { L = { "Feign Death", "Disengage", "Freezing Trap", "Concussive Shot", "Wing Clip", "Mend Pet", "Scatter Shot", "Aspect of the Cheetah", "Aspect of the Hawk", "Call Pet" },
          R = { "Auto Shot", "Aimed Shot", "Multi-Shot", "Arcane Shot", "Serpent Sting", "Hunter's Mark", "Rapid Fire", "Raptor Strike", "Mongoose Bite", "Volley" } },
    },
    WARRIOR = {
        { L = { "Hamstring", "Thunder Clap", "Demoralizing Shout", "Battle Shout", "Retaliation", "Bloodrage", "Intimidating Shout", "Berserker Rage", "Defensive Stance", "Berserker Stance" },
          R = { "Mortal Strike", "Bloodthirst", "Overpower", "Execute", "Heroic Strike", "Rend", "Cleave", "Sweeping Strikes", "Sunder Armor", "Charge" } },
        { L = { "Shield Wall", "Last Stand", "Demoralizing Shout", "Battle Shout", "Disarm", "Bloodrage", "Challenging Shout", "Intimidating Shout", "Battle Stance", "Berserker Stance" },
          R = { "Shield Slam", "Revenge", "Sunder Armor", "Shield Block", "Heroic Strike", "Rend", "Cleave", "Mocking Blow", "Taunt", "Shield Bash" } },
        { L = { "Hamstring", "Recklessness", "Demoralizing Shout", "Battle Shout", "Death Wish", "Bloodrage", "Intimidating Shout", "Berserker Rage", "Battle Stance", "Defensive Stance" },
          R = { "Bloodthirst", "Mortal Strike", "Whirlwind", "Execute", "Heroic Strike", "Slam", "Cleave", "Sunder Armor", "Intercept", "Pummel" } },
    },
    DRUID = {
        { L = { "Rejuvenation@", "Regrowth@", "Healing Touch@", "Remove Curse@", "Abolish Poison@", "Innervate@", "Tranquility", "Mark of the Wild@", "Barkskin", "Rebirth" },
          R = { "Wrath", "Moonfire", "Starfire", "Insect Swarm", "Faerie Fire", "Entangling Roots", "Hurricane", "Thorns@", "Bear Form", "Cat Form" } },
        bear = { L = { "Frenzied Regeneration", "Enrage", "Challenging Roar", "Demoralizing Roar", "Barkskin", "Feral Charge" },
          R = { "Maul", "Swipe", "Demoralizing Roar", "Growl", "Bash", "Faerie Fire (Feral)" } },
        cat = { L = { "Dash", "Prowl", "Cower", "Track Humanoids", "Tiger's Fury", "Barkskin" },
          R = { "Shred", "Rip", "Rake", "Claw", "Ferocious Bite", "Ravage", "Pounce", "Tiger's Fury", "Faerie Fire (Feral)", "Prowl" } },
    },
}
local PANIC = {   -- R1
    ROGUE = { "Kick" }, WARRIOR = { "Pummel", "Shield Bash" }, MAGE = { "Counterspell" }, SHAMAN = { "Earth Shock" },
    PRIEST = { "Power Word: Shield" }, PALADIN = { "Hammer of Justice" }, WARLOCK = { "Fear" }, HUNTER = { "Feign Death" },
    DRUID = { "Barkskin", "Bash" },
}

function ns.Short(name)
    name = name:gsub("^Curse of ", ""):gsub("^Seal of ", ""):gsub("^Blessing of ", ""):gsub("^Power Word: ", ""):gsub("^Shadow Word: ", "SW ")
    name = name:gsub("^the ", ""):gsub(" Totem$", "")
    if #name > 10 then name = name:gsub(" of ", " "):gsub(" and ", "+"):gsub("(%a)[%a']* (%a+)$", "%1.%2") end
    return name:sub(1, 10)
end
function ns.SpellSlot(name, target)
    local e = ns.spellByName[name]
    if not e then return end
    return { name = ns.Short(name), k = "spell", v = name, icon = e.icon, t = target }
end

local function deal(names)
    local row, at = {}, 0
    for _, n in ipairs(names) do
        local clean = n:gsub("@$", "")
        local slot = ns.SpellSlot(clean, n:sub(-1) == "@" and "st" or nil)
        if slot then at = at + 1 row[at] = slot end
    end
    return row
end

function ns.Starter()
    ns.ReadSpells()
    local _, class = UnitClass("player")
    local plan, sets = START[class] or {}, {}
    for i = 1, ns.SETS do
        local s = plan[i] or {}
        sets[i] = { L = deal(s.L or {}), R = deal(s.R or {}) }
    end
    for i, form in ipairs({ "bear", "cat" }) do
        if plan[form] then sets[i + 1] = { L = deal(plan[form].L), R = deal(plan[form].R) } end
    end
    local panic
    for _, n in ipairs(PANIC[class] or {}) do panic = panic or ns.SpellSlot(n) end
    local r = sets[1].R             -- before Mutilate, a rogue opens with Sinister Strike, not a finisher
    if class == "ROGUE" and not ns.spellByName["Mutilate"] then
        for i, s in ipairs(r) do if s.v == "Sinister Strike" then table.insert(r, 1, table.remove(r, i)) break end end
    end
    -- Until the emergency spell is learned, R1 starts attacking
    return { sets = sets, panic = panic or { name = "Attack", k = "macro", v = "/startattack", auto = true } }
end

function ns.Book()
    local c = ns.char
    if c.book then return c.book end
    local fresh = ns.Starter()
    if #ns.spells > 0 then c.book = fresh end      -- an empty spellbook just hasn't loaded yet
    return fresh
end
-- A spell learned later goes into the first empty slot of set 1. Slots you've filled never move.
function ns.Learn()
    local c = ns.char
    if not c.book or #ns.ReadSpells() == 0 then return end
    local first = not c.known
    c.known = c.known or {}
    local used, plan, got = {}, nil, {}
    for _, set in ipairs(c.book.sets) do
        for _, side in ipairs({ "L", "R" }) do for i = 1, ns.SLOTS do local s = set[side][i] if s then used[s.v or ""] = true end end end
    end
    for _, e in ipairs(ns.spells) do
        if not c.known[e.name] then
            c.known[e.name] = true
            if not first and not used[e.name] then
                plan = plan or ns.Starter()
                local where, target = "R", nil
                for _, side in ipairs({ "L", "R" }) do
                    for _, s in pairs(plan.sets[1][side]) do if s.v == e.name then where, target = side, s.t end end
                end
                for _, side in ipairs({ where, where == "R" and "L" or "R" }) do
                    local row, at = c.book.sets[1][side], nil
                    for i = ns.SLOTS, 1, -1 do if not row[i] then at = i end end
                    if at then
                        row[at] = ns.SpellSlot(e.name, target)
                        got[#got + 1] = e.name .. " is now on " .. side .. "2, slot " .. at .. "."
                        break
                    end
                end
            end
        end
    end
    local p = c.book.panic
    if p and p.auto then c.book.panic = (plan or ns.Starter()).panic end
    if #got > 0 or p and p.auto then ns.PushBook() end
    for i = 1, math.min(3, #got) do ns.Say(got[i]) end
end
function ns.Slot(side, set, i) return ns.Book().sets[set][side][i] end

local function put(p, s)
    local h = ns.header
    h:SetAttribute(p .. ":k", s and s.k or nil)
    h:SetAttribute(p .. ":v", s and s.v or nil)
    h:SetAttribute(p .. ":t", s and s.t or nil)
end
ns.Put = put

function ns.PushBook()
    ns.Safe("book", function()
        local book = ns.Book()
        for set = 1, ns.SETS do
            for _, side in ipairs({ "L", "R" }) do
                for i = 1, ns.SLOTS do put("s:" .. side .. ":" .. set .. ":" .. i, book.sets[set][side][i]) end
            end
        end
        put("e", book.panic)
    end)
end

-- Which stealth / stance / form loads which set.
function ns.PushForms()
    ns.Safe("forms", function()
        local h, _, class = ns.header, UnitClass("player")
        UnregisterStateDriver(h, "form")
        for _, k in ipairs({ "a", "b", "c" }) do h:SetAttribute("auto-" .. k, nil) end
        local cond
        if ns.db.autoset then
            if class == "ROGUE" then
                cond = "[stealth] a; n"
                h:SetAttribute("auto-a", 2)
            elseif class == "WARRIOR" then
                cond = "[stance:2] a; [stance:3] b; n"
                h:SetAttribute("auto-a", 2)
                h:SetAttribute("auto-b", 3)
            elseif class == "DRUID" then
                local bits = {}
                for i = 1, GetNumShapeshiftForms() do
                    local _, _, _, id = GetShapeshiftFormInfo(i)
                    local name = id and C_Spell.GetSpellName(id) or ""
                    if name:find("Bear") then bits[#bits + 1] = "[form:" .. i .. "] a" h:SetAttribute("auto-a", 2)
                    elseif name:find("Cat") then bits[#bits + 1] = "[form:" .. i .. "] b" h:SetAttribute("auto-b", 3) end
                end
                bits[#bits + 1] = "n"
                cond = table.concat(bits, "; ")
            end
        end
        RegisterStateDriver(h, "form", cond or "n")
    end)
end
end)
