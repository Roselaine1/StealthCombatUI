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
local LEFT_AFTER = 10     -- seconds out of range before it counts as leaving the fire (the aura can blip)
local CLICK_WINDOW = 3    -- an error this soon after picking from the ring is about that item
local CAST_WINDOW = 10    -- a cast of yours this soon after picking from the ring is putting it down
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

-- === THE RING =================================================================
-- Secure macro buttons ("/use <name>"; Forever won't take item:<id> here) on a circle around
-- the button. Secure buttons can only be changed out of combat, so the ring is filled when it
-- opens and does nothing in a fight.

local MAX_RING = 12
local button, ring
local lastClickAt = -100

-- What happened at the fire you're at. Forgotten once you've been away from fires a while.
local here = { full = false, placed = false, dismissed = false }
local wasNear, lostAt = false, nil
local function TrackFire(near)
    if near and not wasNear and lostAt and GetTime() - lostAt >= LEFT_AFTER then
        here.full, here.placed, here.dismissed = false, false, false
    end
    if wasNear and not near then lostAt = GetTime() end
    wasNear = near
end

local function RingTip(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if GameTooltip.SetItemByID then GameTooltip:SetItemByID(e.itemID) else GameTooltip:SetText(e.name) end
    if not e.ready then GameTooltip:AddLine("Not ready yet: camp items share an hour's wait.", 1, 0.4, 0.4, true) end
    GameTooltip:Show()
end

function ns.CampCloseRing()
    if ring and ring:IsShown() and not InCombatLockdown() then ring:Hide() end
end

local function BuildRing()
    ring = CreateFrame("Frame", "SCUI_CampRing", UIParent)
    ring:SetFrameStrata("DIALOG")
    ring:SetSize(200, 200)
    ring.buttons = {}
    for i = 1, MAX_RING do
        local b = CreateFrame("Button", "SCUI_CampRingButton" .. i, ring, "SecureActionButtonTemplate")
        b:SetSize(36, 36)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", "macro")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -1, 1)
        b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        b.cooldown:SetAllPoints()
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnEnter", RingTip)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:HookScript("PostClick", function(_, _, down)
            if down then return end
            lastClickAt = GetTime()
            ns.CampCloseRing()
        end)
        if RegisterAttributeDriver then RegisterAttributeDriver(b, "type", "[combat] none; macro") end
        b:Hide()
        ring.buttons[i] = b
    end
    ring:Hide()
end

function ns.CampOpenRing()
    if InCombatLockdown() or not button then return end
    if not ring then BuildRing() end
    local items = ns.CampItems()
    local n = math.min(#items, MAX_RING)
    if n == 0 then return end
    -- far enough out to clear the button, and wider as it fills so 36 px buttons never touch
    local radius = math.max(62, n * (36 + 6) / (2 * math.pi))
    for i, b in ipairs(ring.buttons) do
        local e = i <= n and items[i] or nil
        b.entry = e
        if e then
            b:SetAttribute("macrotext", "/use " .. e.name)
            b.icon:SetTexture(e.icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.itemID)) or "Interface\\Icons\\INV_Misc_QuestionMark")
            b.icon:SetDesaturated(not e.ready)
            b.count:SetText(e.count > 1 and tostring(e.count) or "")
            local ok, start, duration = pcall(C_Container.GetItemCooldown, e.itemID)
            if ok and Plain(start) and Plain(duration) and duration > 0 then b.cooldown:SetCooldown(start, duration) else b.cooldown:Clear() end
            local angle = math.pi / 2 - (i - 1) * 2 * math.pi / n -- from the top, clockwise
            b:ClearAllPoints()
            b:SetPoint("CENTER", ring, "CENTER", radius * math.cos(angle), radius * math.sin(angle))
            b:Show()
        else
            b:Hide()
        end
    end
    ring:SetScale(button:GetScale() or 1)
    ring:ClearAllPoints()
    ring:SetPoint("CENTER", button, "CENTER", 0, 0)
    ring:Show()
end

-- === THE BUTTON ===============================================================

local function Build()
    button = CreateFrame("Button", "SCUI_CampButton", UIParent)
    button:SetSize(44, 44)
    button:SetFrameStrata("MEDIUM")
    button:SetClampedToScreen(true)
    button:SetMovable(true)
    local p = DB().point
    if p then button:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else button:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190) end
    -- the minimap button's look (Options.lua), at 44/31 of its size
    local k = 44 / 31
    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20 * k, 20 * k)
    icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\Spell_Fire_Fire")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local rim = button:CreateTexture(nil, "OVERLAY")
    rim:SetSize(53 * k, 53 * k)
    rim:SetPoint("TOPLEFT")
    rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            here.dismissed = true
            ns.CampUpdate()
        elseif ring and ring:IsShown() then ns.CampCloseRing() else ns.CampOpenRing() end
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Camp", 1, 0.82, 0)
        GameTooltip:AddLine("Click: your camp items. Pick one to put it down.", 0.9, 0.9, 0.9, true)
        GameTooltip:AddLine("Right-click: not at this fire.", 0.5, 0.5, 0.5)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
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

local function Wanted(near)
    if not DB().enabled or InFight() or not near then return false end
    if here.full or here.placed or here.dismissed then return false end
    for _, e in ipairs(ns.CampItems()) do
        if e.ready then return true end
    end
    return false
end

function ns.CampUpdate()
    if InCombatLockdown() then return end
    local near = ns.CampNear()
    TrackFire(near)
    local want = Wanted(near)
    if want and not button then Build() end
    if button then button:SetShown(want) end
    if not want then ns.CampCloseRing() end
end

local function Soon() C_Timer.After(0.2, ns.CampUpdate) end
ns.On("PLAYER_ENTERING_WORLD", ns.CampUpdate)
ns.On("UNIT_AURA", function(_, unit) if unit == "player" then ns.CampUpdate() end end)
ns.On("BAG_UPDATE_DELAYED", ns.CampUpdate)
ns.On("BAG_UPDATE_COOLDOWN", ns.CampUpdate)
ns.On("PLAYER_REGEN_ENABLED", Soon)
ns.On("PLAYER_REGEN_DISABLED", function() -- before the lockdown starts: the last moment to hide them
    if ring then ring:Hide() end
    if button then button:Hide() end
end)
-- Click anywhere else: the ring closes.
ns.On("GLOBAL_MOUSE_DOWN", function()
    if not (ring and ring:IsShown()) then return end
    if ring:IsMouseOver() or (button and button:IsMouseOver()) then return end
    ns.CampCloseRing()
end)

-- The game's own "camp is full" error: about this fire if it names the camp, or if it came
-- right after you picked something from the ring.
ns.On("UI_ERROR_MESSAGE", function(_, _, message)
    local m = Plain(message)
    if type(m) ~= "string" then return end
    m = m:lower()
    if not m:find("full", 1, true) then return end
    if not (m:find("camp", 1, true) or GetTime() - lastClickAt <= CLICK_WINDOW) then return end
    here.full = true
    ns.CampUpdate()
end)
-- A cast of yours finishing just after you picked from the ring: you put it down.
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit)
    if unit ~= "player" or GetTime() - lastClickAt > CAST_WINDOW then return end
    lastClickAt = -100
    here.placed = true
    ns.CampUpdate()
end)

ns.Command("camp", function(rest)
    local db = DB()
    local cmd = (rest or ""):lower():match("^(%S*)")
    if cmd == "reset" then
        db.point = nil
        if button then button:ClearAllPoints(); button:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 190) end
        ns.Print("Camp button back in its place.")
        return
    end
    ns.Print("Camp button: " .. ns.OnOff(db.enabled) .. ".")
    print("  At a campfire: " .. (ns.CampNear() and "yes" or "no"))
    local items = {}
    for _, e in ipairs(ns.CampItems()) do
        items[#items + 1] = e.name .. (e.count > 1 and (" x" .. e.count) or "") .. (e.ready and "" or " (not ready)")
    end
    print("  Camp items: " .. (#items > 0 and table.concat(items, ", ") or "none in your bags"))
    local state = here.full and "the game said it's full" or here.placed and "you put one down"
        or here.dismissed and "you closed it (right-click)" or nil
    if state then print("  This fire: " .. state .. ". The button comes back at the next fire.") end
    ns.Help("  |cffffd100/stealthui camp reset|r — put the button back in its place")
end, "the camp button at campfires", 6)

end)
