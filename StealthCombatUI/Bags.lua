-- StealthCombatUI — Bags
-- Keeps your bags in a fixed order, top to bottom:
--
--   Consumables   potions, food, bandages, poisons, scrolls
--   Gear          weapons and armor (your Wardrobe pieces live here)
--   Everything else: trade goods, reagents, recipes, keys, lockboxes...
--   (empty space)
--   Quest items
--   Gray items you can sell
--
-- It really moves the items, so Blizzard's own bag window shows that order. The order comes
-- from where each slot actually sits on screen, so it keeps working when you get bigger bags.
-- It sorts when you open your bags (out of combat, and not while you're dead), and again after you use the broom
-- button, so Blizzard's own cleanup can't scramble your layout.
--
-- Pressing B also opens your reagent bag (and any other bag the combined window leaves out),
-- and closes it again with the rest.

local _, ns = ...
ns.Define("Bags", function() -- runs only while this module is on (see Core.lua, MODULES)

local ORDER = { consumable = 1, gear = 2, other = 3, empty = 4, quest = 5, junk = 6 }
local CLASS_CONSUMABLE, CLASS_WEAPON, CLASS_ARMOR, CLASS_QUEST = 0, 2, 4, 12

local function ItemKey(link)
    if type(link) ~= "string" then return nil end
    local id, enchant = link:match("item:(%d+):?(%d*)")
    return id and (id .. ":" .. ((enchant and enchant ~= "") and enchant or "0")) or nil
end

-- === WHAT KIND OF ITEM IS IT? =================================================

local function IsQuestItem(bag, slot, classID)
    if classID == CLASS_QUEST then return true end
    local q = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
    return type(q) == "table" and (q.isQuestItem or q.questID ~= nil) or false
end

local function Describe(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    local link = C_Container.GetContainerItemLink(bag, slot)
    if not (info and link) then return nil end
    local _, _, _, equipLoc, _, classID, subclassID = C_Item.GetItemInfoInstant(info.itemID)
    local category
    if IsQuestItem(bag, slot, classID) then category = "quest"
    elseif info.quality == 0 and not info.hasNoValue then category = "junk"
    elseif classID == CLASS_CONSUMABLE then category = "consumable"
    elseif classID == CLASS_WEAPON or classID == CLASS_ARMOR then category = "gear"
    else category = "other" end
    local name = C_Item.GetItemInfo(info.itemID) or ""
    return {
        key = ItemKey(link), category = category, classID = classID or 99, subclassID = subclassID or 99,
        equipLoc = equipLoc or "", quality = info.quality or 1, name = name, itemID = info.itemID,
        count = info.stackCount or 1, locked = info.isLocked,
    }
end

-- Within a section: by kind, then gear by slot, then best quality, then name.
local function Before(a, b)
    if ORDER[a.category] ~= ORDER[b.category] then return ORDER[a.category] < ORDER[b.category] end
    if a.classID ~= b.classID then return a.classID < b.classID end
    if a.subclassID ~= b.subclassID then return a.subclassID < b.subclassID end
    if a.equipLoc ~= b.equipLoc then return a.equipLoc < b.equipLoc end
    if a.quality ~= b.quality then return a.quality > b.quality end
    if a.name ~= b.name then return a.name < b.name end
    if a.itemID ~= b.itemID then return a.itemID < b.itemID end
    return a.count > b.count
end

-- === WHICH SLOTS, IN WHAT ORDER ON SCREEN =====================================

local function IsNormalBag(bag)
    if (C_Container.GetContainerNumSlots(bag) or 0) == 0 then return false end
    local _, family = C_Container.GetContainerNumFreeSlots(bag)
    return (family or 0) == 0 -- skip herb, enchanting, ammo, soul and reagent bags
end

local function CombinedButtons()
    local f = ContainerFrameCombinedBags
    if not (f and f:IsShown() and f.EnumerateValidItems) then return nil end
    local list = {}
    local iter, state, start = f:EnumerateValidItems()
    if type(iter) ~= "function" then return nil end
    for _, b in iter, state, start do list[#list + 1] = b end
    return #list > 0 and list or nil
end

-- Every sortable slot, in reading order: top row first, left to right.
local function SlotsInScreenOrder()
    local slots = {}
    local buttons = CombinedButtons()
    if buttons then
        for _, b in ipairs(buttons) do
            local bag, slot = b:GetBagID(), b:GetID()
            local top, left = b:GetTop(), b:GetLeft()
            if bag and slot and top and left and IsNormalBag(bag) then
                slots[#slots + 1] = { bag = bag, slot = slot, top = math.floor(top + 0.5), left = left }
            end
        end
        table.sort(slots, function(a, b)
            if a.top ~= b.top then return a.top > b.top end
            return a.left < b.left
        end)
    else
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            if IsNormalBag(bag) then
                for slot = 1, C_Container.GetContainerNumSlots(bag) do
                    slots[#slots + 1] = { bag = bag, slot = slot }
                end
            end
        end
    end
    return slots
end

-- === SORTING ==================================================================
-- Work out where every item should go, then swap items into place a few at a time,
-- waiting for the server to confirm each move.

local job
local worker = CreateFrame("Frame")
worker:Hide()

-- The bank's slots in order: as they sit on screen when the game's bank window lists them, else
-- the bank, then each bank bag, slot by slot.
local function BankSlotsInOrder()
    local slots = {}
    local isBank = {}
    for _, bag in ipairs(ns.BankBags and ns.BankBags() or {}) do isBank[bag] = true end
    for _, name in ipairs({ "BankPanel", "BankFrame" }) do
        local f = _G[name]
        local iter, state, start
        if #slots == 0 and type(f) == "table" and f.EnumerateValidItems and f.IsShown and f:IsShown() then
            iter, state, start = f:EnumerateValidItems()
        end
        if type(iter) == "function" then
            for _, b in iter, state, start do
                local bag, slot = b.GetBagID and b:GetBagID(), b.GetID and b:GetID()
                local top, left = b:GetTop(), b:GetLeft()
                if bag and slot and top and left and isBank[bag] and IsNormalBag(bag) then
                    slots[#slots + 1] = { bag = bag, slot = slot, top = math.floor(top + 0.5), left = left }
                end
            end
            table.sort(slots, function(a, b)
                if a.top ~= b.top then return a.top > b.top end
                return a.left < b.left
            end)
        end
    end
    if #slots == 0 then
        for _, bag in ipairs(ns.BankBags and ns.BankBags() or {}) do
            if IsNormalBag(bag) then
                for slot = 1, C_Container.GetContainerNumSlots(bag) do slots[#slots + 1] = { bag = bag, slot = slot } end
            end
        end
    end
    return slots
end

local function Plan(slots)
    slots = slots or SlotsInScreenOrder()
    local items, empties = {}, 0
    for _, s in ipairs(slots) do
        local d = Describe(s.bag, s.slot)
        if d then items[#items + 1] = d else empties = empties + 1 end
    end
    table.sort(items, Before)
    -- Lay out: everything up to "other", then the empty space, then quest and junk.
    local target, i = {}, 0
    for _, d in ipairs(items) do
        if ORDER[d.category] < ORDER.empty then i = i + 1; target[i] = d.key end
    end
    for _ = 1, empties do i = i + 1; target[i] = false end
    for _, d in ipairs(items) do
        if ORDER[d.category] > ORDER.empty then i = i + 1; target[i] = d.key end
    end
    return slots, target
end

local function KeyAt(s)
    return ItemKey(C_Container.GetContainerItemLink(s.bag, s.slot)) or false
end
local function LockedAt(s)
    local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
    return info and info.isLocked
end

local function Move(from, to)
    ClearCursor()
    C_Container.PickupContainerItem(from.bag, from.slot)
    C_Container.PickupContainerItem(to.bag, to.slot)
    if CursorHasItem and CursorHasItem() then ClearCursor() end
end

-- Never move items while the auction house, a vendor, the bank, mail or a trade is open:
-- those windows remember which bag slot an item is in, and moving it underneath them breaks
-- them (the auction house's Post button errors, for example).
local INTERACTION_FRAMES = { "AuctionHouseFrame", "MerchantFrame", "BankFrame", "MailFrame",
    "TradeFrame", "GuildBankFrame", "AccountBankPanel", "ItemUpgradeFrame" }
local function InteractionOpen(butBank)
    for _, name in ipairs(INTERACTION_FRAMES) do
        local f = _G[name]
        if not (butBank and name == "BankFrame") and type(f) == "table" and f.IsShown and f:IsShown() then return true end
    end
    return false
end
local function BankOpen()
    return type(BankFrame) == "table" and BankFrame.IsShown and BankFrame:IsShown() and true or false
end

-- Dead or a ghost, the game refuses to move items: each move would bounce back onto the cursor.
local function Dead() return UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") and true or false end

local function Finish(message)
    job = nil
    worker:Hide()
    if message then ns.Print(message) end
    if ns.UpdateBagMarks then C_Timer.After(0.2, ns.UpdateBagMarks) end
end

local function Step()
    if not job then return end
    -- (sorting the bank: only while it's open, and nothing else is)
    local blocked = job.bank and (InteractionOpen(true) or not BankOpen()) or (not job.bank and InteractionOpen())
    if InCombatLockdown() or UnitAffectingCombat("player") or blocked or Dead() then Finish() return end
    if CursorHasItem and CursorHasItem() then return end -- you're holding something: wait
    job.rounds = job.rounds + 1
    if job.rounds > 400 then Finish() return end

    local slots, target = job.slots, job.target
    local keys, busy, misplaced, moved = {}, {}, 0, 0
    for i, s in ipairs(slots) do
        keys[i] = KeyAt(s)
        if LockedAt(s) then busy[i] = true end
    end
    for i = 1, #slots do
        if keys[i] ~= target[i] then
            misplaced = misplaced + 1
            if not busy[i] and moved < 6 then
                local j, fromHere
                if target[i] then
                    -- bring the wanted item here from a slot where it doesn't belong
                    for k = 1, #slots do
                        if k ~= i and not busy[k] and keys[k] == target[i] and target[k] ~= keys[k] then j = k break end
                    end
                else
                    -- this spot should be empty: send its item to a slot that wants it
                    for k = 1, #slots do
                        if k ~= i and not busy[k] and target[k] == keys[i] and keys[k] ~= keys[i] then j = k break end
                    end
                    fromHere = true -- the item moves out of this slot, not into it
                end
                if j then
                    if fromHere then Move(slots[i], slots[j]) else Move(slots[j], slots[i]) end
                    busy[i], busy[j] = true, true
                    keys[i], keys[j] = keys[j], keys[i]
                    moved = moved + 1
                end
            end
        end
    end
    if misplaced == 0 then Finish() return end
    -- Getting anywhere? If the misplaced count hasn't gone down in about 3 seconds, the game isn't
    -- taking the moves (they bounce back onto the cursor): stop rather than keep trying.
    if misplaced < job.best then job.best, job.flat = misplaced, 0
    else
        job.flat = job.flat + 1
        if job.flat > 30 then Finish() return end
    end
    if moved == 0 then
        job.stuck = job.stuck + 1
        if job.stuck > 30 then Finish() end -- nothing movable for a while: leave it
    else
        job.stuck = 0
    end
end

local since = 0
worker:SetScript("OnUpdate", function(_, elapsed)
    since = since + elapsed
    if since < 0.1 then return end
    since = 0
    local ok, err = pcall(Step)
    if not ok then Finish(); geterrorhandler()(err) end
end)

function ns.IsSortingBags() return job ~= nil and not job.bank end
function ns.IsSortingBank() return job ~= nil and job.bank == true end

-- The bank, in the same order as your bags. Only at the bank (the game only lets you move bank
-- items while it's open).
function ns.SortBank(manual)
    if InCombatLockdown() or UnitAffectingCombat("player") then
        if manual then ns.Print("The bank can't be sorted in combat.") end
        return
    end
    if not BankOpen() or InteractionOpen(true) then
        if manual then ns.Print("The bank can only be sorted at the bank.") end
        return
    end
    if Dead() or job then return end
    local slots, target = Plan(BankSlotsInOrder())
    if #slots == 0 then return end
    job = { slots = slots, target = target, rounds = 0, stuck = 0, best = math.huge, flat = 0, bank = true }
    worker:Show()
end

function ns.SortBags(manual)
    if InCombatLockdown() or UnitAffectingCombat("player") then
        if manual then ns.Print("Bags can't be sorted in combat.") end
        return
    end
    if InteractionOpen() then
        if manual then ns.Print("Close the auction house, vendor, bank, mail or trade window first, then sort.") end
        return
    end
    if Dead() then
        if manual then ns.Print("Bags can't be sorted while you're dead: the game won't move items. They'll sort when you next open them alive.") end
        return
    end
    if job then return end
    local slots, target = Plan()
    job = { slots = slots, target = target, rounds = 0, stuck = 0, best = math.huge, flat = 0 }
    worker:Show()
end

-- === WHEN TO SORT, AND THE REAGENT BAG ========================================

local lastAutoSort = 0

-- THE REAGENT BAG ON B, WITHOUT TAINT.
-- Opening a bag from addon code (OpenBag) "taints" that bag window: everything Blizzard sets
-- up in it counts as addon-made, so later right-clicking an item in it (opening a box) or the
-- mailbox's Open All gets blocked with "disable addon or ignore". So the addon never opens
-- bags itself. Instead, the key you use for "Open All Bags" is pointed at a secure button that
-- clicks Blizzard's own bag buttons, exactly as if you had clicked them: the backpack, then the
-- slot of each bag the combined window doesn't show (your reagent bag).
local SLOT_BUTTON = { [1] = "CharacterBag0Slot", [2] = "CharacterBag1Slot", [3] = "CharacterBag2Slot",
    [4] = "CharacterBag3Slot", [5] = "CharacterReagentBag0Slot" }
local bagKey = CreateFrame("Button", "SCUI_BagKey", UIParent, "SecureActionButtonTemplate")
bagKey:SetAttribute("type", "macro")
bagKey:RegisterForClicks("AnyUp", "AnyDown")
local bindingSet = false

local function UsingCombinedBags()
    if not ContainerFrameCombinedBags then return false end
    if ContainerFrameSettingsManager and ContainerFrameSettingsManager.IsUsingCombinedBags then
        local ok, v = pcall(ContainerFrameSettingsManager.IsUsingCombinedBags, ContainerFrameSettingsManager)
        if ok then return v and true or false end
    end
    return ns.GetSetting("combinedBags") ~= "0"
end

-- Which clicks pressing the key should make right now.
local function BagKeyMacro()
    local lines = { "/click MainMenuBarBackpackButton" }
    -- Holding an item? Clicking a bag slot would try to put it there: just the backpack then.
    if CursorHasItem and CursorHasItem() then return lines[1] end
    local combined = ContainerFrameCombinedBags
    local willOpen = not (combined and combined:IsShown())
    local inCombined = {}
    for _, b in ipairs(CombinedButtons() or {}) do inCombined[b:GetBagID()] = true end
    for bag = 1, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5) do
        local button = SLOT_BUTTON[bag] and _G[SLOT_BUTTON[bag]]
        if button and not inCombined[bag] and (C_Container.GetContainerNumSlots(bag) or 0) > 0
            and (IsBagOpen(bag) and true or false) ~= willOpen then
            table.insert(lines, "/click " .. SLOT_BUTTON[bag])
        end
    end
    return table.concat(lines, "\n")
end

local function UpdateBagKey()
    if InCombatLockdown() or not ns.db then return end
    local want = ns.db.bags.openReagentBag and UsingCombinedBags() and _G.MainMenuBarBackpackButton ~= nil
    if want then
        bagKey:SetAttribute("macrotext", BagKeyMacro())
        if not bindingSet then
            for _, key in ipairs({ GetBindingKey("OPENALLBAGS") }) do
                SetOverrideBindingClick(bagKey, false, key, "SCUI_BagKey", "LeftButton")
            end
            bindingSet = table.concat({ GetBindingKey("OPENALLBAGS") }, ",")
        end
    elseif bindingSet then
        ClearOverrideBindings(bagKey)
        bindingSet = false
    end
end
ns.UpdateBagKey = UpdateBagKey
local function SoonBagKey() C_Timer.After(0, UpdateBagKey) end
-- You changed your key for Open All Bags: move ours to the new key. (Setting our own override
-- also announces UPDATE_BINDINGS, so only act when the key really changed.)
ns.On("UPDATE_BINDINGS", function()
    if InCombatLockdown() or not bindingSet then return end
    if table.concat({ GetBindingKey("OPENALLBAGS") }, ",") ~= bindingSet then
        ClearOverrideBindings(bagKey)
        bindingSet = false
        SoonBagKey()
    end
end)
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "BAG_UPDATE_DELAYED", "CURSOR_CHANGED", "PLAYER_REGEN_ENABLED" }) do
    ns.On(ev, SoonBagKey)
end
local function SyncExtraBags() SoonBagKey() end

local function OnBagsShown()
    SyncExtraBags()
    if ns.db.bags.autoSort and GetTime() - lastAutoSort > 3 then
        lastAutoSort = GetTime()
        C_Timer.After(0.1, function() ns.SortBags(false) end) -- let Blizzard lay the window out first
    end
end

local hooked = false
local function Hook()
    if hooked or not ContainerFrameCombinedBags then return end
    hooked = true
    ContainerFrameCombinedBags:HookScript("OnShow", function() C_Timer.After(0, OnBagsShown) end)
    ContainerFrameCombinedBags:HookScript("OnHide", function() C_Timer.After(0, SyncExtraBags) end)
    for i = 1, (NUM_CONTAINER_FRAMES or 13) do
        local f = _G["ContainerFrame" .. i]
        if f then
            f:HookScript("OnShow", SoonBagKey)
            f:HookScript("OnHide", SoonBagKey)
        end
    end
    -- After Blizzard's broom (cleanup) finishes, put things back in your order.
    if BagItemAutoSortButton then
        BagItemAutoSortButton:HookScript("OnClick", function()
            if ns.db.bags.autoSort then C_Timer.After(1.5, function() ns.SortBags(false) end) end
        end)
    end
end

ns.On("PLAYER_ENTERING_WORLD", Hook)
-- Dying stops a sort too (the game won't move items while you're dead).
ns.On("PLAYER_DEAD", function() if job then Finish() end end)
-- Stop any sort the moment one of those windows opens.
for _, ev in ipairs({ "AUCTION_HOUSE_SHOW", "MERCHANT_SHOW", "BANKFRAME_OPENED", "MAIL_SHOW", "TRADE_SHOW",
    "GUILDBANKFRAME_OPENED" }) do
    ns.On(ev, function() if job and not job.bank then Finish() end end)
end
ns.On("BANKFRAME_CLOSED", function() if job and job.bank then Finish() end end)
ns.OnLoad(function() Hook() end)

ns.Command("sort", function(rest)
    local sub = string.lower(rest or "")
    if sub == "auto" then
        ns.db.bags.autoSort = not ns.db.bags.autoSort
        ns.Print("Sort bags when you open them: " .. ns.OnOff(ns.db.bags.autoSort) .. ".")
    elseif sub == "reagent" then
        ns.db.bags.openReagentBag = not ns.db.bags.openReagentBag
        UpdateBagKey()
        ns.Print("B also opens your reagent bag: " .. ns.OnOff(ns.db.bags.openReagentBag) .. ".")
    else
        ns.SortBags(true)
    end
end, "Sort bags now (auto, reagent)", 59)
end)
