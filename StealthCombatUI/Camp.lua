-- StealthCombatUI — Camp button
-- WoW: Forever's Camping: each player can put one camp item (Camp Tent, Camp Chair, First Aid
-- Kit...) at a campfire, once an hour. This button appears when that's worth doing: you're at a
-- fire, out of combat, carrying a camp item whose hour is up, and the game hasn't told you this
-- fire is full. Click it and a ring of your camp items opens around it; click one to put it down.
--
-- There's no camping API. The game says you're at a fire with the "Campfire Nearby" aura, and
-- says a camp is full only as an error when you try to put something down.
-- Shift-drag moves the button; Ctrl-scroll sizes it.

local _, ns = ...
ns.Define("Camp", function() -- runs only while this module is on (see Core.lua, MODULES)

local CAMPFIRE_NEARBY = 1283391
local MIN_ITEM_ID = 200000 -- Forever's own items; older items can share these plain names

-- Every camp item, by profession, highest tier first. The ring shows them in this order.
local CAMP_ITEMS = {
    "Alchemy Laboratory", "Fermenter", "Mana Well",
    "Master Forge", "Anvil", "Sharpening Wheel",
    "Iron Oven", "Cookie's Feast",
    "Arcane Forge", "Arcane Salvager", "Enchanted Lute",
    "Anarchist's Workbench", "Repair Bot", "Reagent Bot",
    "Plague Doctor's Laboratory", "Toxin Study", "First Aid Kit",
    "Fishing Hut", "Fishing Rack", "Fish Bowl",
    "Seed Hybridizer", "Greenhouse", "Incense Candle",
    "Sewing Machine", "Tanning Rack", "Camp Tent",
    "Molten Foundry", "Rock Garden", "Lodestone",
    "Trapper's Workbench", "Field Guide", "Camp Chair",
    "Loom", "Spinning Wheel", "Faction Banner",
    "Cozy Sleeping Bag",
}
local ORDER = {}
for i, name in ipairs(CAMP_ITEMS) do ORDER[name] = i end

local function DB() return ns.db.camp end
local function Plain(v) if ns.IsSecret(v) then return nil end return v end
local function InFight() return InCombatLockdown() or Plain(UnitAffectingCombat("player")) and true or false end

-- === WHERE YOU ARE, WHAT YOU CARRY ============================================

function ns.CampNear()
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, CAMPFIRE_NEARBY)
        if ok and aura then return true end
        if ok then return false end
    end
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not a then break end
            if Plain(a.spellId) == CAMPFIRE_NEARBY then return true end
        end
    end
    return false
end

local function Ready(itemID)
    if not (C_Container and C_Container.GetItemCooldown) then return true end
    local ok, start, duration = pcall(C_Container.GetItemCooldown, itemID)
    start, duration = ok and Plain(start), ok and Plain(duration)
    if not start or not duration or duration == 0 then return true end
    return start + duration - GetTime() <= 1.5
end

-- The camp items in your bags, one per kind, in CAMP_ITEMS order:
-- { name, itemID, count, icon, ready }.
function ns.CampItems()
    local found = {}
    for bag = 0, 5 do
        local slots = C_Container.GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local id = C_Container.GetContainerItemID(bag, slot)
            local link = id and id >= MIN_ITEM_ID and C_Container.GetContainerItemLink(bag, slot)
            local name = link and link:match("%[(.-)%]")
            if name and ORDER[name] then
                local info = C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
                local e = found[name]
                if not e then
                    e = { name = name, itemID = id, count = 0, icon = info and info.iconFileID }
                    found[name] = e
                end
                e.count = e.count + (info and info.stackCount or 1)
            end
        end
    end
    local list = {}
    for _, e in pairs(found) do
        e.ready = Ready(e.itemID)
        list[#list + 1] = e
    end
    table.sort(list, function(a, b) return ORDER[a.name] < ORDER[b.name] end)
    return list
end

-- === THE BUTTON ===============================================================

local button

local function Build()
    button = CreateFrame("Button", "SCUI_CampButton", UIParent)
    button:SetSize(44, 44)
    button:SetFrameStrata("MEDIUM")
    button:SetClampedToScreen(true)
    button:SetMovable(true)
    local p = DB().point
    if p then button:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else button:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190) end
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 4, -4); icon:SetPoint("BOTTOMRIGHT", -4, 4)
    icon:SetTexture("Interface\\Icons\\Spell_Fire_Fire")
    if icon.SetMask then icon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    local rim = button:CreateTexture(nil, "OVERLAY")
    rim:SetSize(74, 74); rim:SetPoint("TOPLEFT", -1, 1)
    rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
    button:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        DB().point = { point, x, y }
    end)
    button:Hide()
    ns.Scalable(button, "camp", function(point, x, y) DB().point = { point, x, y } end)
end

local function Wanted()
    if not DB().enabled or InFight() or not ns.CampNear() then return false end
    for _, e in ipairs(ns.CampItems()) do
        if e.ready then return true end
    end
    return false
end

function ns.CampUpdate()
    if InCombatLockdown() then return end
    local want = Wanted()
    if want and not button then Build() end
    if button then button:SetShown(want) end
end

local function Soon() C_Timer.After(0.2, ns.CampUpdate) end
ns.On("PLAYER_ENTERING_WORLD", ns.CampUpdate)
ns.On("UNIT_AURA", function(_, unit) if unit == "player" then ns.CampUpdate() end end)
ns.On("BAG_UPDATE_DELAYED", ns.CampUpdate)
ns.On("BAG_UPDATE_COOLDOWN", ns.CampUpdate)
ns.On("PLAYER_REGEN_ENABLED", Soon)
ns.On("PLAYER_REGEN_DISABLED", function() if button then button:Hide() end end)

end)
