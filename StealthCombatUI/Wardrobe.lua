-- StealthCombatUI — Wardrobe
-- Automatic gear swapping, like FFXI's GearSwap: each situation has a set, and the
-- Wardrobe puts the set on when the situation starts and your own gear back when it ends.
--
--   Skinning    pointing at a skinnable corpse, or skinning       (highest priority)
--   Herbalism   pointing at a herb, or gathering one
--   Mining      pointing at an ore vein, or mining
--   Fishing     while you fish
--   Swimming    while you swim
--   Pickpocket  stealthed and out of combat
--   Stealth     stealthed (Stealth or Prowl)
--   Travel      mounted
--   Argent Dawn in the Plaguelands and the Scourge's instances
--   Assassination / Combat   your talents are that tree (rogues)
--   Equipped    always: your battle gear, wherever no set above needs the slot (lowest priority)
--
-- The Equipped set checks itself: any slot that isn't wearing its piece (and isn't needed by
-- another set) gets it put back, so your gear comes back even if something interrupted a swap.
-- It follows you: whatever you put on yourself becomes its piece for that slot, and a piece you
-- take off yourself leaves it.
--
-- Rogues also get an Assassination and a Combat set, checked against your talents (the tree with
-- the most points in the talents you're using): switch talents and that set goes on.
--
-- A set only needs the pieces that change (say, gloves and a trinket); every other slot is
-- left alone. Higher sets win a slot when two situations happen at once.
--
-- Armor can't be changed in combat (a game rule), and swaps wait while you cast, loot, or
-- hold something on the cursor. Anything that couldn't happen yet is done the moment it can.
--
-- Set pieces, and your own gear while a set has replaced it, are protected from being sold
-- (see "SELL PROTECTION" at the bottom).

local _, ns = ...
ns.Define("Wardrobe", function() -- runs only while this module is on (see Core.lua, MODULES)
local Print = ns.Print

-- === SETS =====================================================================

local SETS = {
    { key = "skinning",   name = "Skinning",   icon = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
      hint = "Hovering or skinning a corpse" },
    { key = "herbalism",  name = "Herbalism",  icon = "Interface\\Icons\\INV_Misc_Flower_02",
      hint = "Hovering or picking a herb" },
    { key = "mining",     name = "Mining",     icon = "Interface\\Icons\\Trade_Mining",
      hint = "Hovering or mining a vein" },
    { key = "fishing",    name = "Fishing",    icon = "Interface\\Icons\\Trade_Fishing",
      hint = "While fishing · drop a lure to prefer it" },
    { key = "swimming",   name = "Swimming",   icon = "Interface\\Icons\\Spell_Shadow_DemonBreath",
      hint = "While swimming" },
    { key = "pickpocket", name = "Pickpocket", icon = "Interface\\Icons\\INV_Misc_Bag_11", class = "ROGUE",
      hint = "Stealthed, out of combat",
      tip = "If you open on a mob from stealth you'll fight in this set: armor can't change in combat." },
    { key = "stealth",    name = "Stealth",    icon = "Interface\\Icons\\Ability_Stealth", classes = { ROGUE = true, DRUID = true },
      hint = "While stealthed (Stealth or Prowl)",
      tip = "Put your stealth gear here. When Pickpocket lists the same slot, Pickpocket wins. If you open on a mob from stealth you'll fight in this set: armor can't change in combat, but weapons can, so yours go straight back." },
    { key = "running",    name = "Running",    icon = "Interface\\Icons\\Ability_Rogue_Sprint",
      hint = "On foot and moving, no enemies around",
      tip = "Stays off while hostile enemies are on screen (with enemy nameplates on) and for 10 seconds after a fight, and comes off when you stop or target an enemy, so you fight in your own gear. Armor can't change mid-fight; weapons can, so yours go straight back." },
    { key = "travel",     name = "Travel",     icon = "Interface\\Icons\\Ability_Mount_RidingHorse",
      hint = "While mounted" },
    { key = "argent",     name = "Argent Dawn", icon = "Interface\\Icons\\INV_Jewelry_Talisman_07",
      hint = "Plaguelands, Scholomance, Stratholme, Naxxramas",
      tip = "Scourgestones only drop while you wear the Argent Dawn Commission. Your Argent Dawn Commission is added here by itself when it's in your bags. While you ride, your Travel set still comes first." },
    { key = "assassination", name = "Assassination", icon = "Interface\\Icons\\Ability_Rogue_Eviscerate", class = "ROGUE", tree = 1,
      hint = "Your talents are Assassination",
      tip = "Checked against your talents: on while the talents you're using have the most points in Assassination. Fill it with \"Use what I'm wearing\" while you wear your Assassination gear. While it's on, anything you put on yourself becomes part of it." },
    { key = "combat",     name = "Combat",     icon = "Interface\\Icons\\Ability_DualWield", class = "ROGUE", tree = 2,
      hint = "Your talents are Combat",
      tip = "Checked against your talents: on while the talents you're using have the most points in Combat. Fill it with \"Use what I'm wearing\" while you wear your Combat gear. While it's on, anything you put on yourself becomes part of it." },
    { key = "equipped",   name = "Equipped",   icon = "Interface\\Icons\\INV_Sword_04",
      hint = "Always: your battle gear",
      tip = "Your own gear. Wherever no other set needs a slot, this is what's worn, and the Wardrobe keeps checking: if a piece isn't on, it goes back on. Fill it with \"Use what I'm wearing\". Anything you put on yourself becomes part of it; a piece you take off yourself leaves it." },
}
local SET_BY_KEY = {}
for i, s in ipairs(SETS) do s.priority = i; SET_BY_KEY[s.key] = s end
-- Is this set name one of the talent sets (Assassination, Combat)?
local function FromTree(name)
    for _, s in ipairs(SETS) do if s.tree and s.name == name then return true end end
    return false
end

-- Sets that belong to some classes (Pickpocket, Stealth) only exist for those classes.
local function DropOtherClassSets()
    for i = #SETS, 1, -1 do
        local s = SETS[i]
        local only = s.classes or (s.class and { [s.class] = true })
        if only and ns.CLASS and not only[ns.CLASS] then
            SET_BY_KEY[s.key] = nil
            table.remove(SETS, i)
        end
    end
end
DropOtherClassSets()
ns.OnLoad(DropOtherClassSets)

-- Skinning, Herbalism and Mining are on only while your mouse is on something you can gather
-- or you're gathering it; your own gear goes back the moment you finish (or, if loot opens,
-- the moment the loot window closes: gear can't change while looting).
local HOVER_HOLD = 0.35     -- covers the gap between the 0.25s hover checks
local gathering = nil       -- which gathering set's spell you're casting right now
local FISHING_LINGER = 45
local mainTree = nil        -- your talents' main tree (see YOUR TALENTS), for the Assassination / Combat sets
local talentsReadAt = 0
local CheckTalents          -- (YOUR TALENTS)

-- Spell names that keep a gathering set on while you use them.
local GATHER_SPELLS = { Skinning = "skinning", ["Herb Gathering"] = "herbalism", Mining = "mining", Fishing = "fishing" }

-- Equipment slots each kind of item can go in (first free slot in the set is used).
local SLOTS_FOR = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONOFFHAND = { 17 },
    INVTYPE_SHIELD = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 }, INVTYPE_RANGEDRIGHT = { 18 },
    INVTYPE_THROWN = { 18 }, INVTYPE_TABARD = { 19 },
}

local function Data() return ns.charDB.wardrobe end

local SLOT_NAME = { [11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1", [14] = "Trinket 2",
    [16] = "Main hand", [17] = "Off hand" }
local SLOT_FULL_NAME = { [1] = "Head", [2] = "Neck", [3] = "Shoulders", [4] = "Shirt", [5] = "Chest",
    [6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrists", [10] = "Hands", [11] = "Ring 1", [12] = "Ring 2",
    [13] = "Trinket 1", [14] = "Trinket 2", [15] = "Back", [16] = "Main hand", [17] = "Off hand",
    [18] = "Ranged", [19] = "Tabard" }
local SLOT_TAG = { [11] = "R1", [12] = "R2", [13] = "T1", [14] = "T2", [16] = "MH", [17] = "OH" }

-- Two copies of the same gloves with different enchants are different set pieces, so items
-- are matched by item ID + enchant.
local function ItemKey(link)
    if type(link) ~= "string" then return nil end
    local id, enchant = link:match("item:(%d+):?(%d*)")
    if not id then return nil end
    return id .. ":" .. ((enchant and enchant ~= "") and enchant or "0")
end
ns.WardrobeItemKey = ItemKey

-- === WHERE THINGS ARE =========================================================

local function EquippedLink(slot) return GetInventoryItemLink("player", slot) end
local function EquippedKey(slot) return ItemKey(EquippedLink(slot)) end

local function FindInBags(key)
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if ItemKey(C_Container.GetContainerItemLink(bag, slot)) == key then return bag, slot end
        end
    end
end

local function FreeBagSlot()
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if not C_Container.GetContainerItemLink(bag, slot) then return bag, slot end
        end
    end
end

-- === WHICH SETS ARE ON RIGHT NOW ==============================================

local activeUntil = {} -- [set key] = GetTime() until which a gathering set stays on

local function Stealthed()
    local ok, v = pcall(IsStealthed)
    return ok and not ns.IsSecret(v) and v and true or false
end

-- Steadied states: the game flips "swimming" every time you bob out of the water at the
-- surface, and "moving" every time you stop for a moment. A state only counts as changed
-- once it has held for a while, so the gear doesn't flap back and forth.
local steady = {}
local function Steady(name, raw, onAfter, offAfter)
    local s = steady[name]
    if not s then s = { raw = raw, since = GetTime(), on = raw }; steady[name] = s end
    local now = GetTime()
    if raw ~= s.raw then s.raw, s.since = raw, now end
    if raw and not s.on and now - s.since >= onAfter then s.on = true end
    if not raw and s.on and now - s.since >= offAfter then s.on = false end
    return s.on
end

local function Swimming()
    local raw = IsSwimming and IsSwimming() and true or false
    return Steady("swim", raw, 1.0, 4.0) -- in the water for 1s; out of it for 4s
end

local function Moving()
    local ok, speed = pcall(GetUnitSpeed, "player")
    local raw = ok and not ns.IsSecret(speed) and (speed or 0) > 0 or false
    return Steady("move", raw, 0.5, 2.0) -- moving for half a second; stopped for 2s
end

local function EnemyTargeted()
    return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target") or false
end

-- Hostile enemies on screen: any living, red (hostile) unit with a nameplate. A mob can pull
-- you into combat before you target it, and armor can't change in combat, so the Running set
-- stays off while enemies are around. Needs enemy nameplates on (V); checked twice a second.
local enemiesCheckedAt, enemiesNear = 0, false
local function Plain(v) if ns.IsSecret(v) then return nil end return v end
local function EnemiesNear()
    local now = GetTime()
    if now - enemiesCheckedAt < 0.5 then return enemiesNear end
    enemiesCheckedAt = now
    enemiesNear = false
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return false end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return false end
    for _, plate in ipairs(plates) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit and Plain(UnitCanAttack("player", unit)) and not Plain(UnitIsDead(unit)) then
            local reaction = Plain(UnitReaction(unit, "player"))
            if (reaction and reaction <= 3) or Plain(UnitIsPlayer(unit)) then enemiesNear = true break end
        end
    end
    return enemiesNear
end

-- Where Scourgestones drop: the Plaguelands and the Scourge's dungeons and raid. Checked by
-- map and instance number, with the zone's name as a fallback.
local SCOURGE_MAPS = { [1422] = true, [1423] = true }              -- Western, Eastern Plaguelands
local SCOURGE_INSTANCES = { [289] = true, [329] = true, [533] = true } -- Scholomance, Stratholme, Naxxramas
local SCOURGE_NAMES = { ["western plaguelands"] = true, ["eastern plaguelands"] = true,
    ["scholomance"] = true, ["stratholme"] = true, ["naxxramas"] = true }
local inScourgeLands = false
local function CheckZone()
    local hit = false
    if GetInstanceInfo then
        local instanceID = select(8, GetInstanceInfo())
        if SCOURGE_INSTANCES[instanceID or 0] then hit = true end
    end
    if not hit and C_Map and C_Map.GetBestMapForUnit then
        local ok, map = pcall(C_Map.GetBestMapForUnit, "player")
        if ok and SCOURGE_MAPS[map or 0] then hit = true end
    end
    if not hit then
        local zone = (GetRealZoneText and GetRealZoneText()) or ""
        if SCOURGE_NAMES[zone:lower()] then hit = true end
    end
    inScourgeLands = hit
end
ns.WardrobeInScourgeLands = function() CheckZone(); return inScourgeLands end

local lastFightEnded = -100
local AFTER_FIGHT = 10 -- seconds the Running set waits after a fight (more mobs are often near)

local function IsActive(set)
    local def = Data().sets[set.key]
    if not def or not def.enabled or not next(def.items) then return false end
    if set.key == "travel" then return IsMounted() and true or false end
    if set.key == "swimming" then return Swimming() end
    if set.key == "running" then
        local clear = Steady("clear", not EnemiesNear(), 2.0, 0) -- enemies gone for 2s before it goes on
        return not IsMounted() and not Swimming() and not UnitAffectingCombat("player")
            and GetTime() - lastFightEnded > AFTER_FIGHT and clear and not EnemyTargeted() and Moving()
    end
    if set.key == "pickpocket" then return Stealthed() and not UnitAffectingCombat("player") end
    if set.key == "stealth" then return Stealthed() end
    if set.key == "argent" then return inScourgeLands end
    if set.key == "equipped" then return true end -- always: wherever no set above needs the slot
    if set.tree then
        -- read your talents again now and then: not every client sends the events for a switch
        if GetTime() >= (talentsReadAt or 0) then talentsReadAt = GetTime() + 1; pcall(CheckTalents) end
        return mainTree == set.tree
    end
    -- gathering and fishing sets come off in a fight (a pole or a skinning knife isn't for
    -- fighting; weapons can change mid-fight, so your own go straight back on)
    if UnitAffectingCombat("player") then return false end
    return gathering == set.key or (activeUntil[set.key] or 0) > GetTime()
end

-- Paired slots: rings, trinkets, and one-hand weapons can go in either of two slots.
local PAIR = { [11] = 12, [12] = 11, [13] = 14, [14] = 13, [16] = 17, [17] = 16 }
-- For rings and trinkets it doesn't matter which of the two it's in: worn is worn.
-- (Weapons do matter: a main-hand dagger belongs in the main hand.)
local EITHER_SIDE = { [11] = true, [12] = true, [13] = true, [14] = true }

-- What each slot should hold now: a set piece, or nil (= your own gear).
-- One item is never wanted in two slots: if two active sets both list the same trinket,
-- the higher set's slot gets it and the lower set's entry for it is skipped.
local function Wanted()
    local want, from, claimed = {}, {}, {}
    for _, set in ipairs(SETS) do -- highest priority first
        if IsActive(set) then
            for slot, link in pairs(Data().sets[set.key].items) do
                local key = ItemKey(link)
                if not want[slot] and not (claimed[key] and claimed[key] ~= set.key) then
                    want[slot], from[slot] = link, set.name
                    claimed[key] = set.key
                end
            end
        end
    end
    return want, from
end

-- === SWAPPING =================================================================

local waitUntil = 0       -- give the server a moment after each swap before checking again
local failures = {}       -- [slot] = { key, count }: stop retrying an item that won't go on
local lastAnnounced = ""

local function Busy()
    if InCombatLockdown() or UnitAffectingCombat("player") then return "combat" end
    if UnitIsDeadOrGhost("player") then return "dead" end
    if CursorHasItem and CursorHasItem() then return "cursor" end
    if SpellIsTargeting and SpellIsTargeting() then return "targeting" end
    for _, info in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
        local spell = info and info("player")
        if ns.IsSecret(spell) or spell ~= nil then return "casting" end
    end
    if LootFrame and LootFrame:IsShown() then return "looting" end
    if ns.IsSortingBags and ns.IsSortingBags() then return "sorting bags" end
    return nil
end

local settleUntil = 0 -- just after mounting, dismounting or stealthing, failed swaps don't count

local function GaveUp(slot, key)
    local f = failures[slot]
    if f and f.count >= 3 and GetTime() - (f.at or 0) > 60 then failures[slot] = nil return false end -- try again later
    return f and f.key == key and f.count >= 3
end

-- Count attempts that didn't work. An attempt is "pending" until the next check: if the
-- item is in the slot by then it worked and the count is cleared; if not, it counts as a
-- failure. After 3 failures in a row the item is skipped (until you change the set).
local pending = {} -- [slot] = { key, link } of the last attempt
local function Tried(slot, key, link)
    pending[slot] = { key = key, link = link }
end
local function CheckAttempts()
    for slot, attempt in pairs(pending) do
        if EquippedKey and EquippedKey(slot) == attempt.key then
            failures[slot] = nil
        elseif GetTime() < settleUntil then
            -- the swap was tried mid-transition (dismount, stealth): just try again, no strike
        else
            local f = failures[slot]
            if not f or f.key ~= attempt.key then f = { key = attempt.key, count = 0 }; failures[slot] = f end
            f.count = f.count + 1
            f.at = GetTime()
            if f.count == 3 then
                Print(("Wardrobe couldn't put on %s (%s). It may be too high level for you, or unique and "
                    .. "already equipped. Skipping it for a minute."):format(
                    attempt.link or "an item", SLOT_FULL_NAME[slot] or ("slot " .. slot)))
            end
        end
        pending[slot] = nil
    end
end

-- Equipment changes the Wardrobe makes itself (so they aren't taken for yours).
local ourSwap = {} -- [slot] = time until which a change in that slot is the Wardrobe's own
local function Ours(...) for i = 1, select("#", ...) do ourSwap[(select(i, ...))] = GetTime() + 3 end end

-- Move a bag item into an equipment slot; whatever was there lands where the item was.
local function EquipFromBag(bag, bagSlot, invSlot)
    Ours(invSlot)
    ClearCursor()
    C_Container.PickupContainerItem(bag, bagSlot)
    PickupInventoryItem(invSlot)
    if CursorHasItem and CursorHasItem() then ClearCursor() end
end

-- Take an item off into a free bag slot (for slots that were empty before a set filled them).
local function Unequip(invSlot)
    local bag, slot = FreeBagSlot()
    if not bag then return false end
    Ours(invSlot)
    ClearCursor()
    PickupInventoryItem(invSlot)
    C_Container.PickupContainerItem(bag, slot)
    return true
end

-- Swap the items in two equipment slots (main hand <-> off hand, say).
local function SwapEquipped(a, b)
    Ours(a, b)
    ClearCursor()
    PickupInventoryItem(a)
    PickupInventoryItem(b)
    if CursorHasItem and CursorHasItem() then PickupInventoryItem(a) end
end

local function Remember(data, slot)
    if data.originals[slot] == nil then data.originals[slot] = EquippedLink(slot) or false end
end

-- In combat only weapons can change (armor can't): then only weapon slots are handled.
local WEAPON_SLOT = { [16] = true, [17] = true, [18] = true }
local function Reconcile()
    if not (ns.db and ns.db.wardrobe.enabled and ns.charDB) then return end
    if GetTime() < waitUntil then return end
    local busy = Busy()
    if busy and busy ~= "combat" then return end
    local weaponsOnly = busy == "combat"
    CheckAttempts()
    local data = Data()
    local want, from = Wanted()
    local changed = {}

    -- 1) Put on set pieces that should be on.
    for slot, link in pairs(want) do
        if weaponsOnly and not WEAPON_SLOT[slot] then link = nil end
        local key, pair = link and ItemKey(link), PAIR[slot]
        if not link then
            -- armor in combat: leave it for after the fight
        else
        local wornInPair = pair and EquippedKey(pair) == key
        local base = from[slot] == "Equipped" -- your own battle gear: nothing to give back later
        if EquippedKey(slot) == key then
            failures[slot] = nil -- it's on: any earlier trouble is over
            if base then data.originals[slot] = nil end
        elseif wornInPair and EITHER_SIDE[slot] and want[pair] ~= key then
            -- a ring/trinket worn in its other slot counts: no shuffling, no unique-item errors
        elseif not GaveUp(slot, key) then
            if wornInPair and not EITHER_SIDE[slot] then
                -- a weapon in the wrong hand: switch hands
                if want[pair] == nil or EquippedKey(slot) == ItemKey(want[pair]) then
                    if not base then Remember(data, slot); Remember(data, pair) end
                    SwapEquipped(pair, slot)
                    Tried(slot, key, link)
                    changed[from[slot]] = true
                end
            else
                local bag, bagSlot = FindInBags(key)
                if bag then
                    if not base then Remember(data, slot) end
                    EquipFromBag(bag, bagSlot, slot)
                    Tried(slot, key, link)
                    changed[from[slot]] = true
                end
            end
        end
        end
    end

    -- 2) Give back your own gear in slots no set wants any more.
    for slot, original in pairs(data.originals) do
        if not want[slot] and not (weaponsOnly and not WEAPON_SLOT[slot]) then
            local pair = PAIR[slot]
            if original == false then
                if not EquippedLink(slot) or Unequip(slot) then data.originals[slot] = nil end
            else
                local key = ItemKey(original)
                if EquippedKey(slot) == key then
                    data.originals[slot] = nil
                elseif pair and EquippedKey(pair) == key then
                    if EITHER_SIDE[slot] then
                        data.originals[slot] = nil -- worn in its other slot: fine as it is
                    elseif not want[pair] then
                        SwapEquipped(pair, slot)
                        changed["your gear"] = true
                    end
                else
                    local bag, bagSlot = FindInBags(key)
                    if bag then
                        EquipFromBag(bag, bagSlot, slot)
                        changed["your gear"] = true
                    else
                        data.originals[slot] = nil -- not in your bags (banked, sold, mailed)
                    end
                end
            end
        end
    end

    if next(changed) then
        waitUntil = GetTime() + 0.6
        local names = {}
        for name in pairs(changed) do table.insert(names, name) end
        table.sort(names)
        local text = table.concat(names, " + ")
        if text ~= lastAnnounced and ns.Toast then
            ns.Toast("|cff66ccffWardrobe|r → " .. text, "Interface\\Icons\\INV_Chest_Cloth_17")
        end
        lastAnnounced = text
    end
end
ns.WardrobeReconcile = Reconcile

-- === YOUR TALENTS =============================================================
-- The Assassination and Combat sets are checked against your talents: the tree with the most
-- points in the talents you're using now (dual talents: whichever set of them is active).

local function TalentGroup()
    local get = GetActiveTalentGroup or (C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup)
    if not get then return nil end
    local ok, g = pcall(get)
    if ok and type(g) == "number" and not ns.IsSecret(g) then return g end
end

-- Your main tree now: its number (1 Assassination, 2 Combat, 3 Subtlety for rogues), its name,
-- and how it was read. Clients differ, so it tries, in turn: the points per tree, the points
-- talent by talent, the trees' own talented spells, and the game's specialization.
local TREE_NAMES = { ROGUE = { "Assassination", "Combat", "Subtlety" } }
-- Each tree's own talented spells, by name (any rank) and ID. Only ones a talent build of another
-- tree can't also have: Cold Blood isn't here, a Combat build can take it.
local TREE_SPELLS = { ROGUE = {
    { names = { "Mutilate" }, ids = { 1329, 34411, 34412, 34413, 48663, 48666 } },
    { names = { "Adrenaline Rush", "Blade Flurry", "Killing Spree" }, ids = { 13750, 13877, 51690 } },
    { names = { "Preparation", "Premeditation", "Hemorrhage", "Shadowstep" }, ids = { 14185, 14183, 16511, 36554 } },
} }
-- The names of everything in your spellbook.
local function SpellbookNames()
    local names = {}
    local count = 0
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
        local okN, lines = pcall(C_SpellBook.GetNumSpellBookSkillLines)
        for l = 1, (okN and lines or 0) do
            local ok, info = pcall(C_SpellBook.GetSpellBookSkillLineInfo, l)
            if ok and info then count = math.max(count, (info.itemIndexOffset or 0) + (info.numSpellBookItems or 0)) end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo then
        for t = 1, GetNumSpellTabs() do
            local _, _, offset, n = GetSpellTabInfo(t)
            count = math.max(count, (offset or 0) + (n or 0))
        end
    end
    for i = 1, count do
        local name
        if C_SpellBook and C_SpellBook.GetSpellBookItemName then
            local ok, n = pcall(C_SpellBook.GetSpellBookItemName, i, (Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player) or 0)
            if ok then name = n end
        end
        if not name and GetSpellBookItemName then
            local ok, n = pcall(GetSpellBookItemName, i, BOOKTYPE_SPELL or "spell")
            if ok then name = n end
        end
        if type(name) == "string" then names[name] = true end
    end
    return names
end
local lastTalentRead = "nothing read yet"
local function Call(f, ...) if not f then return false end return pcall(f, ...) end
local function MainTree()
    local group = TalentGroup()
    local names = TREE_NAMES[ns.CLASS or ""] or {}
    local okN, tabs = Call(GetNumTalentTabs)
    tabs = okN and tonumber(tabs) or #names
    local points = {}
    -- 1) points per tree
    for tab = 1, tabs do
        for _, args in ipairs({ { tab, false, false, group }, { tab } }) do
            local r = { Call(GetTalentTabInfo, unpack(args)) }
            if r[1] then
                local name, p
                if type(r[2]) == "number" then name, p = r[3], r[6] else name, p = r[2], r[4] end
                if type(name) == "string" then names[tab] = names[tab] or name end
                if type(p) == "number" and p > 0 then points[tab] = p break end
            end
        end
    end
    local how = "points per tree"
    -- 2) talent by talent
    if not next(points) and GetNumTalents and GetTalentInfo then
        how = "talent by talent"
        for tab = 1, tabs do
            local okT, n = Call(GetNumTalents, tab, false, false, group)
            local sum = 0
            for t = 1, (okT and tonumber(n) or 0) do
                local r = { Call(GetTalentInfo, tab, t, false, false, group) }
                if r[1] and type(r[6]) == "number" then sum = sum + r[6] end
            end
            if sum > 0 then points[tab] = sum end
        end
    end
    local best, bestPoints = nil, 0
    for tab, p in pairs(points) do if p > bestPoints then best, bestPoints = tab, p end end
    -- 3) the trees' own talented spells: the tree with the most of them known
    if not best then
        local known = IsPlayerSpell or IsSpellKnown
        local book = SpellbookNames()
        local most = 0
        for tab, t in ipairs(TREE_SPELLS[ns.CLASS or ""] or {}) do
            local n = 0
            for _, name in ipairs(t.names) do if book[name] then n = n + 1 end end
            for _, id in ipairs(t.ids) do
                local ok, yes = Call(known, id)
                if ok and yes == true then n = n + 1 end
            end
            if n > most then best, most, how = tab, n, "its talented spells" end
        end
    end
    -- 4) the game's specialization
    if not best and GetSpecialization then
        local ok, spec = Call(GetSpecialization)
        if ok and type(spec) == "number" and spec > 0 then best, how = spec, "specialization" end
    end
    if best then
        lastTalentRead = ("%s, from %s"):format(names[best] or ("tree " .. best), how)
    else
        local r = { Call(GetTalentTabInfo, 1) }
        local raw = {}
        for k = 2, math.min(#r, 9) do raw[#raw + 1] = tostring(r[k]) end
        lastTalentRead = ("can't read them (tabs: %s; tree 1 says: %s)"):format(tostring(okN and tabs or "?"),
            #raw > 0 and table.concat(raw, ", ") or (r[1] == false and tostring(r[2]) or "nothing"))
    end
    return best, best and names[best]
end
function ns.WardrobeSpecName() return select(2, MainTree()) end
function CheckTalents()
    local was = mainTree
    mainTree = MainTree()
    return mainTree ~= was
end

-- === NOTICING SITUATIONS ======================================================

-- The game's own tooltip words for gatherable things (English fallbacks).
local function TooltipSays(lines)
    local text = table.concat(lines, "\n"):lower()
    local skin = (UNIT_SKINNABLE_LEATHER or "Skinnable"):lower()
    if text:find(skin, 1, true) or text:find("skinning", 1, true) then return "skinning" end
    if text:find("herbalism", 1, true) then return "herbalism" end
    if text:find("mining", 1, true) then return "mining" end
end

local function LinesOf(data)
    local lines = {}
    for _, line in ipairs(data and data.lines or {}) do
        if ns.Plain(line.leftText) then table.insert(lines, line.leftText) end
    end
    return lines
end

-- The lines of the tooltip you can actually see. The game adds some lines (like "Skinnable")
-- straight onto the visible tooltip, so they aren't in the stored tooltip data.
local function VisibleTooltipLines()
    local lines = {}
    if not (GameTooltip:IsShown() and GameTooltip.NumLines) then return lines end
    for i = 1, GameTooltip:NumLines() or 0 do
        local fs = _G["GameTooltipTextLeft" .. i]
        local text = fs and fs.GetText and fs:GetText()
        if ns.Plain(text) then lines[#lines + 1] = text end
    end
    return lines
end

local function Merge(a, b)
    for _, line in ipairs(b) do a[#a + 1] = line end
    return a
end

local function CheckHover()
    local lines = {}
    if UnitExists("mouseover") then
        if not UnitIsDead("mouseover") then return end
        -- the visible tooltip, if it's showing this corpse...
        local _, unit = GameTooltip:GetUnit()
        if unit and UnitIsUnit(unit, "mouseover") then Merge(lines, VisibleTooltipLines()) end
        -- ...plus the stored tooltip data, for clients that put the line there
        if C_TooltipInfo and C_TooltipInfo.GetUnit then Merge(lines, LinesOf(C_TooltipInfo.GetUnit("mouseover"))) end
    elseif GameTooltip:IsShown() and GameTooltip:GetOwner() == UIParent then
        -- a herb, an ore vein or another object in the world
        Merge(lines, VisibleTooltipLines())
        if GameTooltip.GetTooltipData then Merge(lines, LinesOf(GameTooltip:GetTooltipData())) end
    end
    local kind = TooltipSays(lines)
    if kind then activeUntil[kind] = GetTime() + HOVER_HOLD end
end

-- A dead mob only becomes skinnable once it's been looted, and the tooltip updates then;
-- check again right away instead of waiting for the next heartbeat.
ns.On("UPDATE_MOUSEOVER_UNIT", function()
    if UnitAffectingCombat("player") then return end
    pcall(CheckHover)
    pcall(Reconcile) -- start the swap now, not on the next heartbeat
end)
ns.On("LOOT_CLOSED", function() C_Timer.After(0.1, function() pcall(CheckHover) end) end)

local function OnGatherSpell(event, unit, _, spellID)
    if unit ~= "player" or ns.IsSecret(spellID) then return end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    local kind = name and GATHER_SPELLS[name]
    if not kind then return end
    if kind == "fishing" then
        activeUntil.fishing = GetTime() + FISHING_LINGER
    elseif event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        gathering = kind
    else
        gathering = nil       -- finished, failed or interrupted: the set can come off now
        waitUntil = 0
    end
end
for _, ev in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
    ns.On(ev, OnGatherSpell)
end
-- Pressing Fishing without a pole only gives an error ("Requires Fishing Pole"); treat that
-- as starting to fish, so a pole in your Fishing set goes on and the next press casts.
ns.On("UI_ERROR_MESSAGE", function(_, _, msg)
    if ns.Plain(msg) and msg:lower():find("fishing pole", 1, true) then
        activeUntil.fishing = GetTime() + FISHING_LINGER
        waitUntil = 0
    end
end)

-- A light heartbeat: notice what you're pointing at and keep gear in step.
local beat = CreateFrame("Frame")
local timer = 0
beat:SetScript("OnUpdate", function(_, elapsed)
    timer = timer + elapsed
    if timer < 0.25 then return end
    timer = 0
    if not (ns.db and ns.db.wardrobe.enabled) then return end
    if not UnitAffectingCombat("player") then pcall(CheckHover) end
    local ok, err = pcall(Reconcile)
    if not ok then geterrorhandler()(err) end
end)
for _, ev in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_MOUNT_DISPLAY_CHANGED", "UPDATE_STEALTH", "LOOT_CLOSED" }) do
    ns.On(ev, function() waitUntil = 0 end)
end
-- The Argent Dawn set: know where you are, and put the Argent Dawn Commission in the set by
-- itself the first time it's found (in your bags or worn).
local ARGENT_COMMISSION = 12846
for _, ev in ipairs({ "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "PLAYER_ENTERING_WORLD" }) do
    ns.On(ev, function() CheckZone(); waitUntil = 0 end)
end
local function FindCommission()
    for _, slot in ipairs({ 13, 14 }) do
        local link = EquippedLink(slot)
        if link and ns.ItemIDFromLink(link) == ARGENT_COMMISSION then return link end
    end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local link = C_Container.GetContainerItemLink(bag, slot)
            if link and ns.ItemIDFromLink(link) == ARGENT_COMMISSION then return link end
        end
    end
end
local function AutoAddCommission()
    if not ns.charDB then return end
    local data = Data()
    if data.argentAdded then return end
    local def = data.sets.argent
    if not def or next(def.items) then data.argentAdded = true return end -- you've set it up yourself
    local link = FindCommission()
    if link and ns.WardrobeAdd("argent", link) then
        data.argentAdded = true
        Print("Added your Argent Dawn Commission to the Argent Dawn set: it goes on by itself in the Plaguelands, Scholomance, Stratholme and Naxxramas.")
    end
end
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(2, AutoAddCommission) end)
ns.On("BAG_UPDATE_DELAYED", function() C_Timer.After(0.5, AutoAddCommission) end)

-- A fight ended: your own gear comes back now (even if you're running), and the Running set
-- waits a while before it can go on again.
ns.On("PLAYER_REGEN_ENABLED", function() lastFightEnded = GetTime() end)
-- A fight started: weapons can still change, so put your own back on straight away.
ns.On("PLAYER_REGEN_DISABLED", function()
    waitUntil = 0
    C_Timer.After(0.1, function() pcall(Reconcile) end)
end)
-- Mounting, dismounting and stealthing: the situation changed, so check right away, keep
-- re-checking for a couple of seconds (the game can refuse a swap mid-transition), and
-- forget earlier failed attempts.
for _, ev in ipairs({ "PLAYER_MOUNT_DISPLAY_CHANGED", "UPDATE_STEALTH", "UPDATE_SHAPESHIFT_FORM", "PLAYER_REGEN_ENABLED" }) do
    ns.On(ev, function()
        settleUntil = GetTime() + 2
        wipe(failures)
        waitUntil = 0
        for _, delay in ipairs({ 0, 0.3, 0.8, 1.5, 2.5 }) do
            C_Timer.After(delay, function() pcall(Reconcile) end)
        end
    end)
end
ns.On("PLAYER_EQUIPMENT_CHANGED", function() waitUntil = 0 end)
-- Switching talents (or spending points): the Assassination / Combat set that fits goes on.
for _, ev in ipairs({ "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED",
        "PLAYER_SPECIALIZATION_CHANGED", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD" }) do
    ns.On(ev, function()
        local ok, changed = pcall(CheckTalents)
        if ok and changed then
            settleUntil = GetTime() + 2
            wipe(failures)
            waitUntil = 0
            for _, delay in ipairs({ 0, 0.3, 0.8, 1.5, 2.5 }) do
                C_Timer.After(delay, function() pcall(Reconcile) end)
            end
            if ns.RefreshWardrobe then ns.RefreshWardrobe() end
        end
    end)
end
ns.OnLoad(function() pcall(CheckTalents) end)

-- === THE EQUIPPED SET =========================================================

-- Fill a set (Equipped, Assassination, Combat) with what you wear now (for a slot another set
-- has taken, the gear it replaced).
function ns.WardrobeSaveWorn(key)
    local data = Data()
    local set = SET_BY_KEY[key]
    if not set then return 0 end
    local want, from = Wanted()
    local items, n = {}, 0
    for slot = 1, 19 do
        local link
        if want[slot] and from[slot] ~= set.name and from[slot] ~= "Equipped" and not (SET_BY_KEY[key].tree and FromTree(from[slot])) then
            link = data.originals[slot] or nil -- false: the slot was empty
        else
            link = EquippedLink(slot)
        end
        if link then items[slot] = link; n = n + 1 end
    end
    local def = data.sets[key]
    def.items, def.enabled = items, true
    waitUntil = 0
    if set.tree then
        Print(("%s set saved: %d pieces. They go on whenever your talents are %s."):format(set.name, n, set.name))
    else
        Print(("Equipped set saved: %d pieces. Wherever no other set needs a slot, these go back on by themselves."):format(n))
    end
    if ns.RefreshWardrobe then ns.RefreshWardrobe() end
    if ns.UpdateBagMarks then ns.UpdateBagMarks() end
    return n
end

function ns.WardrobeSaveEquipped() return ns.WardrobeSaveWorn("equipped") end

-- It follows you: a piece you put on yourself becomes its piece for that slot; a piece you
-- take off yourself leaves it. Changes the Wardrobe makes, and slots another set is using
-- right now, don't count.
local function Learn(slot)
    if type(slot) ~= "number" or not ns.charDB then return end
    if (ourSwap[slot] or 0) > GetTime() then return end
    local want, from = Wanted()
    -- the talent set that's on (Assassination, Combat) learns its slots; Equipped the rest
    local key = "equipped"
    for _, s in ipairs(SETS) do
        if s.tree and want[slot] and from[slot] == s.name then key = s.key end
    end
    local def = Data().sets[key]
    if not (def and def.enabled and next(def.items)) then return end
    if want[slot] and from[slot] ~= SET_BY_KEY[key].name then return end
    local link = EquippedLink(slot)
    local name = SLOT_FULL_NAME[slot] or ("slot " .. slot)
    if not link then
        if def.items[slot] then
            def.items[slot] = nil
            Print(("%s set: nothing in %s now (you took it off)."):format(SET_BY_KEY[key].name, name))
        end
    elseif not (def.items[slot] and ItemKey(def.items[slot]) == ItemKey(link)) then
        def.items[slot] = link
        Print(("%s set: %s is now your %s."):format(SET_BY_KEY[key].name, link, name))
    else
        return
    end
    if ns.RefreshWardrobe then ns.RefreshWardrobe() end
end
ns.WardrobeLearn = Learn
ns.On("PLAYER_EQUIPMENT_CHANGED", function(_, slot)
    -- a moment later: a ring or trinket shuffle changes two slots, one after the other
    C_Timer.After(0.2, function() pcall(Learn, slot) end)
end)

-- === ADDING ITEMS TO SETS =====================================================

-- Put an item (from the cursor or a link) into a set, in the right slot.
-- onto: the slot it was dropped on (the window's paper doll), used when the item fits there.
function ns.WardrobeAdd(setKey, link, onto)
    local def = Data().sets[setKey]
    local id = ns.ItemIDFromLink(link)
    if not (def and id and SET_BY_KEY[setKey]) then return false end
    -- A lure isn't worn, but it's a fishing modifier: on the Fishing row it becomes the lure
    -- the one-click lure button uses first.
    if ns.IsLure and ns.IsLure(id) then
        if setKey ~= "fishing" then Print("Lures go on the Fishing row.") return false end
        Data().fishingLure = id
        Print(("%s is now your preferred lure. The lure button uses it first."):format(link))
        if ns.LureUpdate then ns.LureUpdate() end
        if ns.RefreshWardrobe then ns.RefreshWardrobe() end
    if ns.UpdateBagMarks then ns.UpdateBagMarks() end
        return true
    end
    local equipLoc = select(4, C_Item.GetItemInfoInstant(id))
    local slots = SLOTS_FOR[equipLoc or ""]
    if not slots then Print("That item can't be worn, so it can't go in a set.") return false end
    local key, chosen = ItemKey(link), nil
    for _, s in ipairs(slots) do
        if def.items[s] and ItemKey(def.items[s]) == key then Print("It's already in that set.") return false end
        if s == onto then chosen = s end
    end
    -- A piece keeps the same slot in every set: if it's already in another set, use that slot.
    if #slots > 1 and not chosen then
        for _, other in ipairs(SETS) do
            for s, l in pairs(Data().sets[other.key].items) do
                if ItemKey(l) == key and not chosen then chosen = s end
            end
        end
        if chosen and def.items[chosen] then
            -- That slot is taken in this set by another piece; use the other slot if it's free.
            local pair = PAIR[chosen]
            if pair and not def.items[pair] then
                Print(("Note: in your other sets this piece uses %s, but %s set already has something there, so it goes in %s here."):format(
                    SLOT_NAME[chosen], SET_BY_KEY[setKey].name, SLOT_NAME[pair]))
                chosen = pair
            end
        end
    end
    if not chosen then
        for _, s in ipairs(slots) do if not def.items[s] then chosen = s break end end
    end
    chosen = chosen or slots[#slots] -- both ring/trinket slots used: replace the second
    def.items[chosen] = link
    failures[chosen] = nil
    Print(("%s added to your %s set."):format(link, SET_BY_KEY[setKey].name))
    if ns.RefreshWardrobe then ns.RefreshWardrobe() end
    if ns.UpdateBagMarks then ns.UpdateBagMarks() end
    return true
end

-- Move a ring, trinket or one-hand weapon to its other slot, in every set that has it, so
-- the piece keeps one slot everywhere. Whatever was in the other slot trades places.
function ns.WardrobeFlip(setKey, slot)
    local pair = PAIR[slot]
    local link = Data().sets[setKey].items[slot]
    if not (pair and link) then return end
    local id = ns.ItemIDFromLink(link)
    local equipLoc = select(4, C_Item.GetItemInfoInstant(id))
    local allowed = SLOTS_FOR[equipLoc or ""] or {}
    local fits = false
    for _, s in ipairs(allowed) do if s == pair then fits = true end end
    if not fits then Print("That piece can only go in " .. (SLOT_NAME[slot] or "its slot") .. ".") return end
    local key = ItemKey(link)
    for _, set in ipairs(SETS) do
        local items = Data().sets[set.key].items
        for s, l in pairs(items) do
            if ItemKey(l) == key and PAIR[s] then
                items[s], items[PAIR[s]] = items[PAIR[s]], l
                break
            end
        end
    end
    failures[slot], failures[pair] = nil, nil
    waitUntil = 0
    Print(("%s now uses %s in all your sets."):format(link, SLOT_NAME[pair]))
    if ns.RefreshWardrobe then ns.RefreshWardrobe() end
    if ns.UpdateBagMarks then ns.UpdateBagMarks() end
end

function ns.WardrobeRemove(setKey, slot)
    if slot == "lure" then
        Data().fishingLure = nil
        if ns.LureUpdate then ns.LureUpdate() end
        if ns.RefreshWardrobe then ns.RefreshWardrobe() end
    if ns.UpdateBagMarks then ns.UpdateBagMarks() end
        return
    end
    local def = Data().sets[setKey]
    if def and def.items[slot] then
        def.items[slot] = nil
        waitUntil = 0
        if ns.RefreshWardrobe then ns.RefreshWardrobe() end
    if ns.UpdateBagMarks then ns.UpdateBagMarks() end
    end
end

-- === SELL PROTECTION ==========================================================
-- Protected: every set piece, plus your own gear while a set has taken its place. Only as many
-- copies as are needed: the most any one set uses (two of the same dagger, say), plus your own
-- stored while a set is on. Copies you're wearing count first, then your bags in order; any copy
-- beyond that is a spare and can be sold.

-- How many copies of an item your sets need kept, and why.
local function Needed(key)
    local data, most, why = Data(), 0, nil
    for _, set in ipairs(SETS) do
        local def, n = data.sets[set.key], 0
        for _, l in pairs(def and def.items or {}) do
            if ItemKey(l) == key then n = n + 1 end
        end
        if n > most then most, why = n, set.name end
    end
    local stored = 0
    for _, l in pairs(data.originals) do
        if l and ItemKey(l) == key then stored = stored + 1 end
    end
    if stored > 0 and not why then why = "your gear (worn while a set is on)" end
    return most + stored, why
end
ns.WardrobeNeeded = function(link) local key = ItemKey(link) return key and Needed(key) or 0 end

local function EquippedCopies(key)
    local n = 0
    for slot = 1, 19 do
        if ItemKey(EquippedLink(slot)) == key then n = n + 1 end
    end
    return n
end

-- Copies of an item you have, worn and in your bags; with bag and slot, also which copy that one is.
local function Copies(key, bag, slot)
    local n, rank = EquippedCopies(key), nil
    for b = 0, (NUM_BAG_SLOTS or 4) do
        for sl = 1, (C_Container.GetContainerNumSlots(b) or 0) do
            if ItemKey(C_Container.GetContainerItemLink(b, sl)) == key then
                n = n + 1
                if b == bag and sl == slot then rank = n end
            end
        end
    end
    return n, rank
end

-- Whether an item is protected. With its bag and slot, whether that copy is (a spare isn't).
function ns.IsProtectedItem(link, bag, slot)
    local key = ItemKey(link)
    if not (key and ns.charDB) then return false end
    local need, why = Needed(key)
    if need == 0 then return false end
    if bag and slot then
        local _, rank = Copies(key, bag, slot)
        if rank and rank > need then return false, nil, true end -- a spare
    end
    return true, why
end
ns.WardrobeCopies = function(link) local key = ItemKey(link) return key and Copies(key) or 0 end

local function SetsContaining(key)
    local names = {}
    for _, set in ipairs(SETS) do
        for _, l in pairs(Data().sets[set.key].items) do
            if ItemKey(l) == key then table.insert(names, set.name) break end
        end
    end
    return names
end

-- === UNLOCKING A PIECE =========================================================
-- Got an upgrade? Click the locked item at a vendor (or hold Alt and click it anywhere) and say
-- yes: it comes out of every set it's in, and out of the gear kept for when a set comes off, so
-- it's yours to sell.
function ns.WardrobeUnlock(link)
    local key = ItemKey(link)
    if not key then return 0 end
    local data, n = Data(), 0
    for _, set in ipairs(SETS) do
        local def = data.sets[set.key]
        for slot, l in pairs(def and def.items or {}) do
            if ItemKey(l) == key then def.items[slot] = nil n = n + 1 end
        end
    end
    for slot, l in pairs(data.originals) do
        if l and ItemKey(l) == key then data.originals[slot] = nil end
    end
    waitUntil = 0
    Print(("Unlocked %s: it's out of your sets, so you can sell it."):format(link))
    if ns.RefreshWardrobe then ns.RefreshWardrobe() end
    if ns.UpdateBagMarks then ns.UpdateBagMarks() end
    return n
end

local function RegisterUnlockPopup()
    if not StaticPopupDialogs or StaticPopupDialogs.SCUI_WARDROBE_UNLOCK then return end
    StaticPopupDialogs.SCUI_WARDROBE_UNLOCK = {
        text = "Unlock %s?\n\nIt comes out of: %s.\nThen you can sell it.",
        button1 = "Unlock",
        button2 = "Cancel",
        OnAccept = function(_, data) if data and data.link then ns.WardrobeUnlock(data.link) end end,
        timeout = 0,
        whileDead = true,
        hideOnEscape = true,
        preferredIndex = 3,
    }
end

local function AskUnlock(link)
    if not link then return end
    local names = {}
    local key = ItemKey(link)
    for _, set in ipairs(SETS) do
        for _, l in pairs(Data().sets[set.key].items) do
            if ItemKey(l) == key then table.insert(names, set.name) break end
        end
    end
    if #names == 0 then names[1] = "your gear kept for when a set comes off" end
    RegisterUnlockPopup()
    if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs.SCUI_WARDROBE_UNLOCK then
        StaticPopup_Show("SCUI_WARDROBE_UNLOCK", link, table.concat(names, ", "), { link = link })
    else
        ns.WardrobeUnlock(link)
    end
end
ns.WardrobeAskUnlock = AskUnlock

-- 1) In Blizzard's bags, protected items are greyed out with a small lock, all the time.
--    At a vendor the same cover also catches clicks, so the item can't be sold by accident.
--    (The cover sits on top of Blizzard's button; Blizzard's own button is never changed
--    apart from greying its icon.)
local covers = {}
local greyed = {} -- Blizzard's buttons we greyed (kept here, never written onto their buttons)
local function Cover(button)
    local c = covers[button]
    if not c then
        c = CreateFrame("Button", nil, button)
        c:SetAllPoints(button)
        c:SetFrameLevel(button:GetFrameLevel() + 5)
        c:RegisterForClicks("AnyUp")
        c.lock = c:CreateTexture(nil, "OVERLAY")
        c.lock:SetSize(14, 14)
        c.lock:SetPoint("TOPLEFT", 1, -1)
        c.lock:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon")
        c.tint = c:CreateTexture(nil, "ARTWORK")
        c.tint:SetAllPoints()
        c.tint:SetColorTexture(0.05, 0.05, 0.08, 0.45)
        -- clicking a locked item (at a vendor, or with Alt held) asks whether to unlock it
        c:SetScript("OnClick", function(self) AskUnlock(self.link) end)
        c:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetBagItem(self.bag, self.slot)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
        covers[button] = c
    end
    return c
end

local function BagButtons()
    local list = {}
    local function add(frame)
        if frame and frame:IsShown() and frame.EnumerateValidItems then
            local iter, state, start = frame:EnumerateValidItems()
            if type(iter) == "function" then
                for _, b in iter, state, start do table.insert(list, b) end
            end
        end
    end
    add(ContainerFrameCombinedBags)
    -- the bank's own window too, so locked gear shows its lock in the bank
    add(_G.BankPanel)
    add(_G.BankFrame)
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do add(_G["ContainerFrame" .. i]) end
    return list
end

local merchantOpen = false
local function ButtonIcon(b)
    for _, key in ipairs({ "icon", "Icon" }) do
        local t = rawget(b, key) or b[key]
        if type(t) == "table" and t.SetDesaturated then return t end
    end
end

local function UpdateCovers()
    if not ns.db then return end
    local showAlways = ns.db.wardrobe.greyOut
    local marked = {}
    if showAlways or merchantOpen then
        for _, b in ipairs(BagButtons()) do
            local bag = b.GetBagID and b:GetBagID()
            local slot = b.GetID and b:GetID()
            local link = bag and slot and C_Container.GetContainerItemLink(bag, slot)
            if link and ns.IsProtectedItem(link, bag, slot) then
                local c = Cover(b)
                c.bag, c.slot, c.link = bag, slot, link
                -- away from vendors, clicks go straight to your bag (unless Alt is held: then a click unlocks)
                c:EnableMouse(merchantOpen or (IsAltKeyDown and IsAltKeyDown()) or false)
                c:Show()
                local icon = ButtonIcon(b)
                if icon and icon.SetDesaturated then icon:SetDesaturated(true); greyed[b] = true end
                marked[b] = true
            end
        end
    end
    -- Clear marks from slots that no longer hold a protected item.
    for b, c in pairs(covers) do
        if not marked[b] then
            c:Hide()
            if greyed[b] then
                local icon = ButtonIcon(b)
                if icon and icon.SetDesaturated then icon:SetDesaturated(false) end
                greyed[b] = nil
            end
        end
    end
end
ns.UpdateBagMarks = UpdateCovers

-- Re-mark whenever Blizzard redraws a bag (opening it, sorting, items moving).
local hookedBags = {}
local function HookBagFrames()
    local frames = { ContainerFrameCombinedBags }
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do frames[#frames + 1] = _G["ContainerFrame" .. i] end
    for _, f in ipairs(frames) do
        if f and not hookedBags[f] then
            hookedBags[f] = true
            f:HookScript("OnShow", function() C_Timer.After(0, UpdateCovers) end)
            if f.UpdateItems then hooksecurefunc(f, "UpdateItems", function() C_Timer.After(0, UpdateCovers) end) end
        end
    end
end

-- 2) Anything that still gets sold (another bag addon, dragging onto the vendor) is bought back.
local boughtBack = {}
local function RescueSold()
    if not (GetNumBuybackItems and GetBuybackItemLink and BuybackItem) then return end
    for i = GetNumBuybackItems(), 1, -1 do
        local link = GetBuybackItemLink(i)
        local protected, why = ns.IsProtectedItem(link)
        -- bought back only if you're now short of what your sets need (a sold spare stays sold)
        if protected and ns.WardrobeCopies(link) < ns.WardrobeNeeded(link) and not boughtBack[i .. link] then
            boughtBack[i .. link] = true
            local ok = pcall(BuybackItem, i)
            if ok then
                Print(("Bought back %s — it's protected (%s). Remove it from the set if you really want to sell it."):format(link, why))
            else
                Print(("%s was sold but is protected (%s). Buy it back from the vendor's Buyback tab."):format(link, why))
            end
        end
    end
end

ns.On("MERCHANT_SHOW", function()
    merchantOpen, boughtBack = true, {}
    C_Timer.After(0.1, UpdateCovers)
end)
ns.On("MERCHANT_CLOSED", function() merchantOpen = false; UpdateCovers() end)
ns.On("MODIFIER_STATE_CHANGED", function() UpdateCovers() end)
ns.On("MERCHANT_UPDATE", function() if merchantOpen then RescueSold() end end)
ns.On("BAG_UPDATE_DELAYED", function() UpdateCovers() end)
ns.On("PLAYER_EQUIPMENT_CHANGED", function() C_Timer.After(0.2, UpdateCovers) end)
ns.On("PLAYER_ENTERING_WORLD", function() HookBagFrames(); C_Timer.After(1, UpdateCovers) end)

-- 3) Tooltips say which sets an item belongs to.
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        pcall(function()
            if not (ns.charDB and data and data.id) or ns.IsSecret(data.id) then return end
            local _, link = tooltip:GetItem()
            if not ns.Plain(link) then return end
            local names = SetsContaining(ItemKey(link))
            if #names > 0 then
                -- hovering a bag slot: a spare copy (more than your sets use) says it can be sold
                local owner = tooltip.GetOwner and tooltip:GetOwner()
                local bag = owner and owner.GetBagID and owner:GetBagID()
                local slot = owner and owner.GetID and owner:GetID()
                local _, _, spare = ns.IsProtectedItem(link, bag, slot)
                if spare then
                    tooltip:AddLine("|cff66ccffWardrobe:|r " .. table.concat(names, ", ") .. " |cff8c8c8c(a spare: your sets need "
                        .. ns.WardrobeNeeded(link) .. ", so this one can be sold)|r")
                else
                    tooltip:AddLine("|cff66ccffWardrobe:|r " .. table.concat(names, ", ") .. " |cff8c8c8c(won't be sold)|r")
                    tooltip:AddLine("|cff8c8c8cAlt-click (or click at a vendor) to unlock it|r")
                end
            end
        end)
    end)
end

-- === WINDOW ===================================================================
-- In the style of Final Fantasy XI's equipment menu (art rendered by tools/art/ffxi_wardrobe.py,
-- all original): blue windows with silver rims. On the left, every set, with a pointing hand on
-- the one you've chosen. In the middle, your character wearing the chosen set, its gear slots
-- around it like a paper doll: drop an item from your bags or character sheet on a slot to put it
-- in the set, right-click a piece to take it out, Shift-click a ring, trinket or one-hand weapon
-- to move it to its other slot. Below, a help line, and the chosen set's buttons.

local win
local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local W, H = 700, 520
local LIST_W, GAP, TITLE_H, HELP_H = 190, 6, 30, 44
local SLOT, SLOT_GAP = 38, 6
local LINE_H = 22
local ACCENT = { 0.55, 0.78, 1.00 }
local CORNER = 12 -- the rim's corners on screen (16 texels of the 64 x 64 rim)

-- Where the paper doll's slots go: down the left, down the right, and the weapons along the bottom.
local LEFT_SLOTS = { 1, 2, 3, 15, 5, 4, 19, 9 }
local RIGHT_SLOTS = { 10, 6, 7, 8, 11, 12, 13, 14 }
local BOTTOM_SLOTS = { 16, 17, 18 }
local SLOT_KEYS = { [1] = "HeadSlot", [2] = "NeckSlot", [3] = "ShoulderSlot", [4] = "ShirtSlot", [5] = "ChestSlot",
    [6] = "WaistSlot", [7] = "LegsSlot", [8] = "FeetSlot", [9] = "WristSlot", [10] = "HandsSlot", [11] = "Finger0Slot",
    [12] = "Finger1Slot", [13] = "Trinket0Slot", [14] = "Trinket1Slot", [15] = "BackSlot", [16] = "MainHandSlot",
    [17] = "SecondaryHandSlot", [18] = "RangedSlot", [19] = "TabardSlot" }

local function Solid(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a)
    return t
end

-- A 1px border around a frame, drawn with four thin textures (crisp at any UI scale).
local function Border(frame, r, g, b, a)
    local edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = Solid(frame, "OVERLAY", r, g, b, a)
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(1)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(1)
        end
        edges[#edges + 1] = t
    end
    function frame:SetBorderColor(r2, g2, b2, a2)
        for _, t in ipairs(edges) do t:SetColorTexture(r2, g2, b2, a2) end
    end
    function frame:ShowBorder(on) for _, t in ipairs(edges) do t:SetShown(on) end end
end

local function QualityColor(link)
    local id = ns.ItemIDFromLink(link)
    local q = id and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 0.55, 0.55, 0.55
end

-- White text with a dark shadow, the way the game's menus write.
local function Text(parent, template, size)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    if size then fs:SetFont("Fonts\\FRIZQT__.TTF", size, "") end
    fs:SetShadowColor(0, 0, 0.1, 1)
    fs:SetShadowOffset(1, -1)
    return fs
end

-- A blue window: the fill, and the silver rim 9-sliced from its 64 x 64 texture.
local function Panel(parent, w, h)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(w, h)
    local fill = p:CreateTexture(nil, "BACKGROUND")
    fill:SetTexture(TEX .. "ffxi_fill")
    fill:SetPoint("TOPLEFT", 3, -3); fill:SetPoint("BOTTOMRIGHT", -3, 3)
    local c, t = CORNER, 16 / 64
    local parts = {
        { "TOPLEFT", 0, 0, c, c, 0, t, 0, t }, { "TOPRIGHT", 0, 0, c, c, 1 - t, 1, 0, t },
        { "BOTTOMLEFT", 0, 0, c, c, 0, t, 1 - t, 1 }, { "BOTTOMRIGHT", 0, 0, c, c, 1 - t, 1, 1 - t, 1 },
    }
    for _, q in ipairs(parts) do
        local tex = p:CreateTexture(nil, "BORDER")
        tex:SetTexture(TEX .. "ffxi_frame")
        tex:SetTexCoord(q[6], q[7], q[8], q[9])
        tex:SetSize(q[4], q[5])
        tex:SetPoint(q[1])
    end
    local function Edge(a1, a2, l, r, top, b, horizontal)
        local tex = p:CreateTexture(nil, "BORDER")
        tex:SetTexture(TEX .. "ffxi_frame")
        tex:SetTexCoord(l, r, top, b)
        if horizontal then
            tex:SetPoint(a1, c, 0); tex:SetPoint(a2, -c, 0); tex:SetHeight(c)
        else
            tex:SetPoint(a1, 0, -c); tex:SetPoint(a2, 0, c); tex:SetWidth(c)
        end
    end
    Edge("TOPLEFT", "TOPRIGHT", t, 1 - t, 0, t, true)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", t, 1 - t, 1 - t, 1, true)
    Edge("TOPLEFT", "BOTTOMLEFT", 0, t, t, 1 - t, false)
    Edge("TOPRIGHT", "BOTTOMRIGHT", 1 - t, 1, t, 1 - t, false)
    return p
end

-- A small window used as a button: its text lights up under the mouse.
local function PanelButton(parent, w, h, label, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    local p = Panel(b, w, h)
    p:SetAllPoints()
    p:EnableMouse(false)
    b.text = Text(b)
    b.text:SetPoint("CENTER", 0, 0)
    b.text:SetText(label)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self) self.text:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3]) end)
    b:SetScript("OnLeave", function(self) self.text:SetTextColor(1, 1, 1) end)
    return b
end

-- The chosen set (the one the hand points at).
local function Chosen() return win and SET_BY_KEY[win.selected] end

local function DropOnto(slot)
    local kind, _, link = GetCursorInfo()
    local set = Chosen()
    if kind == "item" and link and set then
        ClearCursor()
        ns.WardrobeAdd(set.key, link, type(slot) == "number" and slot or nil)
    end
end

-- === PICKING A PIECE FOR A SLOT ===============================================
-- The arrow beside each slot opens a list of everything you have that fits it: what you're
-- wearing, what's in your bags, and what's in your bank (as it was at your last visit). Click one
-- and it goes in the chosen set, in that slot. "Empty this slot" takes the set's piece out.

-- What you have that fits a slot: { link, where = "worn" | "bags" | "bank" }, best first.
local function Candidates(slot)
    local list, seen = {}, {}
    local function consider(link, where)
        local id = link and ns.ItemIDFromLink(link)
        if not id then return end
        local equipLoc = select(4, C_Item.GetItemInfoInstant(id))
        local fits = false
        for _, s in ipairs(SLOTS_FOR[equipLoc or ""] or {}) do if s == slot then fits = true end end
        local key = ItemKey(link)
        if not fits or seen[key] then return end
        seen[key] = true
        local name, _, quality = C_Item.GetItemInfo(link)
        list[#list + 1] = { link = link, where = where, name = name or link:match("%[(.-)%]") or "", q = quality or 1 }
    end
    for s = 1, 19 do consider(EquippedLink(s), "worn") end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for bs = 1, C_Container.GetContainerNumSlots(bag) or 0 do consider(C_Container.GetContainerItemLink(bag, bs), "bags") end
    end
    local bank = ns.charDB and ns.charDB.bank
    for _, it in ipairs(bank and bank.items or {}) do consider(it.link, "bank") end
    table.sort(list, function(a, b)
        if a.q ~= b.q then return a.q > b.q end
        return a.name < b.name
    end)
    return list
end
ns.WardrobeCandidates = Candidates

local MAX_ROWS, ROW_H = 14, 24
local WHERE = { worn = "|cff88ff88worn|r", bags = "|cffccccccbags|r", bank = "|cff99aaffbank|r" }

local function ClosePicker()
    if win and win.picker then win.picker:Hide() win.picker.slot = nil end
end

local function PickerRow(parent, i)
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(250, ROW_H)
    r:SetPoint("TOPLEFT", 8, -8 - (i - 1) * ROW_H)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ROW_H - 4, ROW_H - 4)
    r.icon:SetPoint("LEFT", 0, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = Text(r, "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", -44, 0)
    r.name:SetJustifyH("LEFT")
    r.where = Text(r, "GameFontHighlightSmall")
    r.where:SetPoint("RIGHT", -2, 0)
    r.hover = Solid(r, "HIGHLIGHT", 0.6, 0.75, 1, 0.18)
    r.hover:SetAllPoints()
    r:SetScript("OnClick", function(self)
        local set, slot = Chosen(), win.picker.slot
        if set and slot and self.link then ns.WardrobeAdd(set.key, self.link, slot) end
        ClosePicker()
    end)
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.link then GameTooltip:SetHyperlink(self.link) end
        if self.inBank then GameTooltip:AddLine("In your bank: the set wears it once it's back in your bags.", 0.6, 0.7, 1, true) end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function OpenPicker(slotButton)
    local set = Chosen()
    if not set then return end
    local P = win.picker
    if P and P:IsShown() and P.slot == slotButton.slot then ClosePicker() return end
    if not P then
        P = CreateFrame("Frame", nil, win)
        P:SetFrameStrata("DIALOG")
        P:EnableMouse(true)
        local bg = Solid(P, "BACKGROUND", 0.05, 0.08, 0.2, 0.97)
        bg:SetAllPoints()
        Border(P, 0.75, 0.78, 0.85, 1)
        P.rows = {}
        P.title = Text(P, "GameFontNormalSmall")
        P.empty = CreateFrame("Button", nil, P)
        P.empty:SetSize(250, ROW_H)
        P.empty.text = Text(P.empty, "GameFontHighlightSmall")
        P.empty.text:SetPoint("LEFT", 2, 0)
        P.empty.text:SetText("|cffff8080Empty this slot|r")
        local eh = Solid(P.empty, "HIGHLIGHT", 1, 0.5, 0.5, 0.15)
        eh:SetAllPoints()
        P.empty:SetScript("OnClick", function()
            local s2 = Chosen()
            if s2 and P.slot then ns.WardrobeRemove(s2.key, P.slot) end
            ClosePicker()
        end)
        P.more = Text(P, "GameFontDisableSmall")
        win.picker = P
        win:HookScript("OnHide", ClosePicker)
    end
    P.slot = slotButton.slot
    local list = Candidates(slotButton.slot)
    local n = math.min(#list, MAX_ROWS)
    for i = 1, n do
        local it = list[i]
        local r = P.rows[i] or PickerRow(P, i)
        P.rows[i] = r
        r.link, r.inBank = it.link, it.where == "bank"
        local id = ns.ItemIDFromLink(it.link)
        r.icon:SetTexture((C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or select(5, C_Item.GetItemInfoInstant(id)) or 134400)
        local cr, cg, cb = QualityColor(it.link)
        r.name:SetText(it.name)
        r.name:SetTextColor(cr or 1, cg or 1, cb or 1)
        r.where:SetText(WHERE[it.where] or "")
        local inSet = Data().sets[set.key].items[slotButton.slot]
        r.icon:SetAlpha(1)
        if inSet and ItemKey(inSet) == ItemKey(it.link) then r.where:SetText("|cffffd100in set|r") end
        r:Show()
    end
    for i = n + 1, #P.rows do P.rows[i]:Hide() P.rows[i].link = nil end
    local y = -8 - n * ROW_H
    if n == 0 then
        P.more:ClearAllPoints()
        P.more:SetPoint("TOPLEFT", 10, -10)
        P.more:SetText("Nothing you have fits here.")
        P.more:Show()
        y = y - 20
    elseif #list > MAX_ROWS then
        P.more:ClearAllPoints()
        P.more:SetPoint("TOPLEFT", 10, y - 2)
        P.more:SetText(("%d more: drag them from your bags"):format(#list - MAX_ROWS))
        P.more:Show()
        y = y - 18
    else
        P.more:Hide()
    end
    local has = Data().sets[set.key].items[slotButton.slot] ~= nil
    P.empty:ClearAllPoints()
    P.empty:SetPoint("TOPLEFT", 8, y - 2)
    P.empty:SetShown(has)
    if has then y = y - ROW_H - 2 end
    P:SetSize(266, -y + 8)
    P:ClearAllPoints()
    local side = slotButton.side
    if side == "LEFT" then P:SetPoint("TOPRIGHT", slotButton.pick, "TOPLEFT", -2, 0)
    elseif side == "TOP" then P:SetPoint("BOTTOM", slotButton, "TOP", 0, 18)
    else P:SetPoint("TOPLEFT", slotButton.pick, "TOPRIGHT", 2, 0) end
    P:Show()
end

-- The arrow beside a slot, pointing out from the doll.
local function PickArrow(b, side)
    local a = CreateFrame("Button", nil, b:GetParent())
    a:SetSize(12, 20)
    a.tex = a:CreateTexture(nil, "ARTWORK")
    a.tex:SetAllPoints()
    a.tex:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    a:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    if side == "LEFT" then -- right-hand column: arrow on its right, pointing right
        a:SetPoint("LEFT", b, "RIGHT", 0, 0)
    elseif side == "TOP" then -- weapons row: arrow under it, pointing down
        a:SetSize(20, 12)
        a:SetPoint("TOP", b, "BOTTOM", 0, 0)
        a.tex:SetRotation(-math.pi / 2)
    else -- left-hand column: arrow on its left, pointing left
        a:SetPoint("RIGHT", b, "LEFT", 0, 0)
        a.tex:SetRotation(math.pi)
    end
    a:SetScript("OnClick", function() OpenPicker(b) end)
    a:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Choose what goes here")
        GameTooltip:AddLine("Everything you have that fits " .. (SLOT_FULL_NAME[b.slot] or "this slot") .. ": worn, in your bags, or in your bank.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    a:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return a
end

-- One of the paper doll's slots.
local SLOT_LABEL = { [3] = "Shoulder", [9] = "Wrist", [15] = "Back" }
-- side: where its name goes ("RIGHT" of it, "LEFT" of it, or "TOP": above it)
local function MakeDollSlot(parent, slot, side)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SLOT, SLOT)
    b.slot = slot
    b.label = Text(parent, "GameFontHighlightSmall")
    b.label:SetText(slot == "lure" and "Lure" or SLOT_LABEL[slot] or SLOT_FULL_NAME[slot] or "")
    b.label:SetTextColor(0.78, 0.84, 1)
    if side == "LEFT" then b.label:SetPoint("RIGHT", b, "LEFT", -5, 0)
    elseif side == "TOP" then b.label:SetPoint("BOTTOM", b, "TOP", 0, 3)
    else b.label:SetPoint("LEFT", b, "RIGHT", 5, 0) end
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetTexture(TEX .. "ffxi_slot")
    b.bg:SetAllPoints()
    b.empty = b:CreateTexture(nil, "BORDER")
    b.empty:SetPoint("TOPLEFT", 4, -4); b.empty:SetPoint("BOTTOMRIGHT", -4, 4)
    if slot ~= "lure" and GetInventorySlotInfo and SLOT_KEYS[slot] then
        local ok, _, texture = pcall(GetInventorySlotInfo, SLOT_KEYS[slot])
        if ok and texture then b.empty:SetTexture(texture) end
    end
    b.empty:SetDesaturated(true)
    b.empty:SetAlpha(0.3)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 4, -4); b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local ring = CreateFrame("Frame", nil, b)
    ring:SetPoint("TOPLEFT", 3, -3); ring:SetPoint("BOTTOMRIGHT", -3, 3)
    Border(ring, 0.5, 0.5, 0.5, 1)
    b.ring = ring
    b.hover = Solid(b, "HIGHLIGHT", 0.6, 0.75, 1, 0.18)
    b.hover:SetPoint("TOPLEFT", 3, -3); b.hover:SetPoint("BOTTOMRIGHT", -3, 3)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnReceiveDrag", function(self) DropOnto(self.slot) end)
    b:SetScript("OnClick", function(self, button)
        local set = Chosen()
        if not set then return end
        if GetCursorInfo() then DropOnto(self.slot) return end
        if not self.link and self.slot ~= "lure" then return end
        if button == "RightButton" then
            ns.WardrobeRemove(set.key, self.slot)
        elseif IsShiftKeyDown() and PAIR[self.slot] then
            ns.WardrobeFlip(set.key, self.slot)
        end
    end)
    b:SetScript("OnEnter", function(self)
        local set = Chosen()
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.slot == "lure" then
            if Data().fishingLure then
                GameTooltip:SetItemByID(Data().fishingLure)
                GameTooltip:AddLine("Preferred lure: the lure button uses it first", ACCENT[1], ACCENT[2], ACCENT[3])
                GameTooltip:AddLine("Right-click to clear", 0.6, 0.6, 0.6)
            else
                GameTooltip:AddLine("Lure")
                GameTooltip:AddLine("Drop a lure here: the lure button uses it first.", 0.8, 0.8, 0.8, true)
            end
        elseif self.link then
            GameTooltip:SetHyperlink(self.link)
            if SLOT_NAME[self.slot] and PAIR[self.slot] then
                GameTooltip:AddLine("Shift-click: move to " .. SLOT_NAME[PAIR[self.slot]], ACCENT[1], ACCENT[2], ACCENT[3])
            end
            GameTooltip:AddLine("Right-click to take it out of " .. (set and set.name or "the set"), 0.6, 0.6, 0.6)
        else
            GameTooltip:AddLine(SLOT_FULL_NAME[self.slot] or "Slot")
            GameTooltip:AddLine("Drop an item here to put it in " .. (set and set.name or "the set") .. ".", 0.8, 0.8, 0.8, true)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.side = side
    if slot ~= "lure" then b.pick = PickArrow(b, side) end
    return b
end

-- One line of the list: a set's name, and ON NOW while it's on.
local function MakeLine(parent, set, index)
    local line = CreateFrame("Button", nil, parent)
    line.set = set
    line:SetSize(LIST_W - 20, LINE_H)
    line:SetPoint("TOPLEFT", 10, -12 - (index - 1) * LINE_H)
    line.bar = line:CreateTexture(nil, "BACKGROUND", nil, 1)
    line.bar:SetTexture(TEX .. "ffxi_select")
    line.bar:SetAllPoints()
    line.bar:Hide()
    line.name = Text(line)
    line.name:SetPoint("LEFT", 24, 0)
    line.name:SetText(set.name)
    line.status = Text(line, "GameFontNormalSmall")
    line.status:SetPoint("RIGHT", -2, 0)
    line:SetScript("OnClick", function(self)
        if GetCursorInfo() then win.selected = self.set.key; DropOnto(nil) end
        win.selected = self.set.key
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
        ns.RefreshWardrobe()
    end)
    line:SetScript("OnReceiveDrag", function(self) win.selected = self.set.key; DropOnto(nil) end)
    line:SetScript("OnEnter", function(self)
        self.name:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(self.set.name .. " set")
        GameTooltip:AddLine("Comes on: " .. self.set.hint:lower(), 0.85, 0.85, 0.85, true)
        if self.set.tip then GameTooltip:AddLine(self.set.tip, 1, 0.82, 0.35, true) end
        GameTooltip:Show()
    end)
    line:SetScript("OnLeave", function() GameTooltip:Hide(); ns.RefreshWardrobe() end)
    return line
end

local function BuildWindow()
    win = CreateFrame("Frame", "SCUI_Wardrobe", UIParent)
    win:SetSize(W, H)
    win:SetFrameStrata("HIGH")
    win:SetClampedToScreen(true)
    local p = ns.charDB.wardrobePoint
    win:SetPoint(p and p[1] or "CENTER", UIParent, p and p[1] or "CENTER", p and p[2] or 0, p and p[3] or 0)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.charDB.wardrobePoint = { point, x, y }
    end)
    ns.Scalable(win, "wardrobe", function(point, x, y) ns.charDB.wardrobePoint = { point, x, y } end)
    table.insert(UISpecialFrames, "SCUI_Wardrobe") -- Esc closes it

    -- the title, in its own small window, and what you're wearing now
    local title = Panel(win, 150, TITLE_H)
    title:SetPoint("TOPLEFT")
    local t = Text(title)
    t:SetPoint("CENTER")
    t:SetText("Wardrobe")
    win.wearing = Text(win, "GameFontHighlightSmall")
    win.wearing:SetPoint("LEFT", title, "RIGHT", 12, 0)
    local close = PanelButton(win, 30, TITLE_H, "x", function() win:Hide() end)
    close:SetPoint("TOPRIGHT")

    local top = -(TITLE_H + GAP)
    local bodyH = H - TITLE_H - HELP_H - GAP * 2

    -- the list of sets, with the hand
    local list = Panel(win, LIST_W, bodyH)
    list:SetPoint("TOPLEFT", 0, top)
    win.lines = {}
    for i, set in ipairs(SETS) do win.lines[i] = MakeLine(list, set, i) end
    win.hand = list:CreateTexture(nil, "OVERLAY")
    win.hand:SetTexture(TEX .. "ffxi_hand")
    win.hand:SetSize(24, 24)

    -- your character, its slots around it
    local doll = Panel(win, W - LIST_W - GAP, bodyH)
    doll:SetPoint("TOPLEFT", LIST_W + GAP, top)
    win.doll = doll
    local okM, model = pcall(CreateFrame, "DressUpModel", nil, doll)
    if not okM or not model then model = CreateFrame("PlayerModel", nil, doll) end
    model:SetPoint("TOPLEFT", SLOT + 30, -16)
    model:SetPoint("BOTTOMRIGHT", -(SLOT + 30), SLOT + 26)
    win.model = model
    win.setName = Text(doll, nil, 15)
    win.setName:SetPoint("TOP", 0, -12)
    win.slots = {}
    for i, slot in ipairs(LEFT_SLOTS) do
        local b = MakeDollSlot(doll, slot)
        b:SetPoint("TOPLEFT", 14, -14 - (i - 1) * (SLOT + SLOT_GAP))
        win.slots[slot] = b
    end
    for i, slot in ipairs(RIGHT_SLOTS) do
        local b = MakeDollSlot(doll, slot, "LEFT")
        b:SetPoint("TOPRIGHT", -14, -14 - (i - 1) * (SLOT + SLOT_GAP))
        win.slots[slot] = b
    end
    local BOTTOM_GAP = 34 -- room for their names above them
    local rowW = #BOTTOM_SLOTS * SLOT + (#BOTTOM_SLOTS - 1) * BOTTOM_GAP
    for i, slot in ipairs(BOTTOM_SLOTS) do
        local b = MakeDollSlot(doll, slot, "TOP")
        b:SetPoint("BOTTOMLEFT", doll, "BOTTOM", -rowW / 2 + (i - 1) * (SLOT + BOTTOM_GAP), 14)
        win.slots[slot] = b
    end
    win.lure = MakeDollSlot(doll, "lure", "TOP")
    win.lure:SetPoint("LEFT", win.slots[18], "RIGHT", SLOT_GAP * 3, 0)

    -- the help line, and the chosen set's buttons
    local help = Panel(win, W, HELP_H)
    help:SetPoint("BOTTOMLEFT")
    win.help = Text(help, "GameFontHighlightSmall")
    win.help:SetPoint("LEFT", 14, 0)
    win.help:SetPoint("RIGHT", -330, 0)
    win.help:SetJustifyH("LEFT")
    win.help:SetWordWrap(true)
    win.toggle = PanelButton(help, 110, 28, "Turn off", function()
        local set = Chosen()
        if not set then return end
        local def = Data().sets[set.key]
        def.enabled = not def.enabled
        waitUntil = 0
        ns.RefreshWardrobe()
    end)
    win.toggle:SetPoint("RIGHT", -10, 0)
    win.save = PanelButton(help, 190, 28, "Use what I'm wearing", function()
        local set = Chosen()
        if set then ns.WardrobeSaveWorn(set.key) end
    end)
    win.save:SetPoint("RIGHT", win.toggle, "LEFT", -6, 0)

    -- keep the ON NOW marks, the hand and the doll live while it's open
    local since = 0
    win:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= 0.25 then since = 0; ns.RefreshWardrobe() end
    end)
    win:SetScript("OnShow", function()
        if not win.selected then
            for _, set in ipairs(SETS) do
                if not win.selected and set.key ~= "equipped" and Data().sets[set.key].enabled and IsActive(set) then win.selected = set.key end
            end
            win.selected = win.selected or "equipped"
        end
        win.dressed = nil
    end)
    win:Hide()
end

-- Dress the model in the chosen set: you as you are, with the set's pieces tried on.
local function Dress(set, def)
    local sig = set.key
    for slot = 1, 19 do sig = sig .. ":" .. tostring(def.items[slot] and ItemKey(def.items[slot])) end
    if win.dressed == sig then return end
    win.dressed = sig
    local m = win.model
    pcall(m.SetUnit, m, "player")
    if m.TryOn then
        for slot = 1, 19 do
            if def.items[slot] then pcall(m.TryOn, m, def.items[slot]) end
        end
    end
end

function ns.RefreshWardrobe()
    if not (win and win:IsShown()) then
        UpdateCovers()
        return
    end
    local wearing = {}
    if not SET_BY_KEY[win.selected or ""] then win.selected = "equipped" end
    for _, line in ipairs(win.lines) do
        local set, def = line.set, Data().sets[line.set.key]
        local active = def.enabled and IsActive(set)
        if active then table.insert(wearing, set.name) end
        local chosen = win.selected == set.key
        line.bar:SetShown(chosen)
        if chosen then
            win.hand:ClearAllPoints()
            win.hand:SetPoint("LEFT", line, "LEFT", -2, 0)
        end
        if not line:IsMouseOver() then
            if def.enabled then line.name:SetTextColor(1, 1, 1) else line.name:SetTextColor(0.5, 0.52, 0.6) end
        end
        if set.key == "equipped" then
            line.status:SetText(active and "|cff8cc8ffALWAYS|r" or (def.enabled and "" or "|cff7a7f99off|r"))
        else
            line.status:SetText(active and "|cff8cc8ffON NOW|r" or (def.enabled and "" or "|cff7a7f99off|r"))
        end
    end

    local set = Chosen()
    local def = Data().sets[set.key]
    win.setName:SetText(set.name)
    for slot, b in pairs(win.slots) do
        local link = def.items[slot]
        b.link = link
        if link then
            b.icon:SetTexture(C_Item.GetItemIconByID(ns.ItemIDFromLink(link)) or 134400)
            b.icon:SetDesaturated(not def.enabled)
            b.icon:Show()
            b.empty:Hide()
            b.ring:SetBorderColor(QualityColor(link))
            b.ring:ShowBorder(true)
        else
            b.icon:Hide()
            b.empty:Show()
            b.ring:ShowBorder(false)
        end
    end
    local fishing = set.key == "fishing"
    win.lure:SetShown(fishing)
    win.lure.label:SetShown(fishing)
    if fishing then
        local lure = Data().fishingLure
        win.lure.icon:SetShown(lure ~= nil)
        if lure then win.lure.icon:SetTexture(C_Item.GetItemIconByID(lure) or 134400) end
    end
    Dress(set, def)

    win.help:SetText("Comes on: " .. set.hint:lower() .. ".   |cff8cc8ffSet pieces and the gear they replace can't be sold.|r")
    win.toggle.text:SetText(def.enabled and "Turn off" or "Turn on")
    win.save:SetShown(set.key == "equipped" or set.tree ~= nil)
    win.wearing:SetText(#wearing > 0 and ("Wearing: |cff66ccff" .. table.concat(wearing, " + ") .. "|r")
        or "|cff9aa3c0Wearing your own gear|r")
end

function ns.ToggleWardrobe()
    if not win then BuildWindow() end
    win:SetShown(not win:IsShown())
    ns.RefreshWardrobe()
end

-- === SETUP & COMMANDS =========================================================

ns.OnLoad(function(_, charDB)
    charDB.wardrobe = charDB.wardrobe or {}
    local w = charDB.wardrobe
    w.sets = w.sets or {}
    w.originals = w.originals or {}
    for _, set in ipairs(SETS) do
        w.sets[set.key] = w.sets[set.key] or { enabled = true, items = {} }
        w.equippedBySpec, w.equippedSpec = nil, nil -- (an earlier version kept Equipped per talents)
        w.sets[set.key].items = w.sets[set.key].items or {}
    end
end)

ns.Command("wardrobe", function(rest)
    local sub = string.lower(rest or "")
    if sub == "check" then
        -- What the Wardrobe sees under your mouse right now (point at a corpse, herb or ore and type this).
        local lines = {}
        if UnitExists("mouseover") then
            local _, unit = GameTooltip:GetUnit()
            if unit and UnitIsUnit(unit, "mouseover") then Merge(lines, VisibleTooltipLines()) end
            if C_TooltipInfo and C_TooltipInfo.GetUnit then Merge(lines, LinesOf(C_TooltipInfo.GetUnit("mouseover"))) end
        elseif GameTooltip:IsShown() then
            Merge(lines, VisibleTooltipLines())
        end
        local kind = TooltipSays(lines)
        Print(("Under the mouse: %s. Tooltip lines: %s. Detected: %s."):format(
            UnitExists("mouseover") and ((UnitIsDead("mouseover") and "a dead unit") or "a living unit") or "an object or nothing",
            #lines > 0 and table.concat(lines, " | ") or "(none)", kind or "nothing gatherable"))
        return
    elseif sub == "status" then
        local want, from = Wanted()
        local on = {}
        for _, set in ipairs(SETS) do if IsActive(set) then table.insert(on, set.name) end end
        Print("Wardrobe: " .. ns.OnOff(ns.db.wardrobe.enabled) .. ". Active now: "
            .. (#on > 0 and table.concat(on, ", ") or "none (your own gear)") .. ".")
        print(("  Mounted: %s. Moving: %s. Stealthed: %s. In combat: %s."):format(
            IsMounted() and "yes" or "no", Moving() and "yes" or "no", Stealthed() and "yes" or "no",
            UnitAffectingCombat("player") and "yes" or "no"))
        local tab = MainTree()
        local g = TalentGroup()
        print(("  Talents: %s (talent set %s). Its set: %s."):format(lastTalentRead, g and tostring(g) or "?",
            (tab == 1 and "Assassination") or (tab == 2 and "Combat") or "none"))
        local waiting = Busy()
        local n = 0
        for _ in pairs(Data().originals) do n = n + 1 end
        if waiting and (next(want) or n > 0) then print("  Waiting to swap: " .. waiting .. ".") end
        if GetTime() < waitUntil then print("  Pausing a moment after the last swap.") end
        -- every slot that isn't back to your own gear yet, and why
        for slot, original in pairs(Data().originals) do
            local name = SLOT_FULL_NAME[slot] or ("slot " .. slot)
            local yours = original == false and "(empty)" or original
            local why
            if want[slot] then
                why = "kept on: your " .. from[slot] .. " set wants this slot now"
            elseif original == false then
                why = "should come off (the slot was empty before)" .. (FreeBagSlot() and "" or ", but your bags are full")
            elseif FindInBags(ItemKey(original)) then
                why = "should go back on: it's in your bags"
            else
                why = "can't go back: it isn't in your bags"
            end
            print(("  %s: your %s — %s."):format(name, yours, why))
        end
        for slot, f in pairs(failures) do
            if f.count >= 3 then print(("  %s: gave up after 3 tries (tries again within a minute)."):format(SLOT_FULL_NAME[slot] or slot)) end
        end
    elseif sub == "save" then
        ns.WardrobeSaveEquipped()
    elseif sub == "on" or sub == "off" then
        ns.db.wardrobe.enabled = (sub == "on")
        waitUntil = 0
        Print("Automatic gear swapping: " .. ns.OnOff(ns.db.wardrobe.enabled) .. ".")
    else
        ns.ToggleWardrobe()
    end
end, "Gear sets that swap automatically (status, check, save, on, off)", 57)
end)
