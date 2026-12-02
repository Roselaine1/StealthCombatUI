-- StealthCombatUI — Lure button
-- One click puts your best lure on your fishing pole. The button appears while a fishing
-- pole is equipped (main hand, or the profession fishing slot) and you have a lure in your
-- bags. It shows how long the current lure has left and lights up when it runs out.
--
-- Using an item on your pole is a protected action, so this is a secure "macro" button the
-- game runs on your click: "/use <lure>" then "/use <pole slot>". In combat it does nothing.
-- Move it like the HUD: hold your peek key (Alt) and drag.

local _, ns = ...
ns.Define("Lure", function() -- runs only while this module is on (see Core.lua, MODULES)

-- Lures, best first: { item ID, fishing bonus }.
local LURES = {
    { 6533, 100 }, -- Aquadynamic Fish Attractor
    { 7307, 75 },  -- Flesh Eating Worm
    { 6532, 75 },  -- Bright Baubles
    { 6811, 50 },  -- Aquadynamic Fish Lens
    { 6530, 50 },  -- Nightcrawlers
    { 6529, 25 },  -- Shiny Bauble
}
local FISHING_POLE_CLASS, FISHING_POLE_SUBCLASS = 2, 20 -- Weapon > Fishing Poles
local PROFESSION_FISHING_SLOT = 28

local holder, button, timerText, glow
local state = { slot = nil, lure = nil, count = 0, expires = nil }
local hadLure = false

-- === WHAT'S EQUIPPED, WHAT'S IN THE BAGS ======================================

local function IsPole(link)
    local id = ns.ItemIDFromLink(link)
    if not id then return false end
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
    return classID == FISHING_POLE_CLASS and subclassID == FISHING_POLE_SUBCLASS
end

-- Which equipment slot holds the pole (16 = main hand, 28 = profession slot), or nil.
local function PoleSlot()
    if IsPole(GetInventoryItemLink("player", 16)) then return 16 end
    if IsPole(GetInventoryItemLink("player", PROFESSION_FISHING_SLOT)) then return PROFESSION_FISHING_SLOT end
end

function ns.IsLure(itemID)
    for _, lure in ipairs(LURES) do if lure[1] == itemID then return true end end
    return false
end

-- Your preferred lure (dropped on the Wardrobe's Fishing row) if you have it, else the best one.
local function BestLure()
    local preferred = ns.charDB and ns.charDB.wardrobe and ns.charDB.wardrobe.fishingLure
    if preferred then
        for _, lure in ipairs(LURES) do
            if lure[1] == preferred and (C_Item.GetItemCount(preferred) or 0) > 0 then
                return lure, C_Item.GetItemCount(preferred)
            end
        end
    end
    for _, lure in ipairs(LURES) do
        local count = C_Item.GetItemCount and C_Item.GetItemCount(lure[1]) or 0
        if count > 0 then return lure, count end
    end
end

-- Seconds left on the pole's lure (main-hand weapon enchant), or nil for none.
local function LureTimeLeft(slot)
    if slot ~= 16 or not GetWeaponEnchantInfo then return nil end
    local has, expiresMs = GetWeaponEnchantInfo()
    if has and expiresMs and not ns.IsSecret(expiresMs) then return expiresMs / 1000 end
end

-- === THE BUTTON ===============================================================

local function Build()
    holder = CreateFrame("Frame", "SCUI_LureHolder", UIParent)
    holder:SetSize(40, 40)
    local p = ns.charDB.lurePoint
    holder:SetPoint(p[1], UIParent, p[1], p[2], p[3])
    holder:SetClampedToScreen(true)
    holder:SetMovable(true)
    holder:RegisterForDrag("LeftButton")
    holder:SetScript("OnDragStart", holder.StartMoving)
    holder:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.charDB.lurePoint = { point, x, y }
    end)
    ns.Scalable(holder, "lure", function(point, x, y) ns.charDB.lurePoint = { point, x, y } end)

    button = CreateFrame("Button", "SCUI_LureButton", holder, "SecureActionButtonTemplate")
    button:SetAllPoints()
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("type", "macro")
    if RegisterAttributeDriver then RegisterAttributeDriver(button, "type", "[combat] none; macro") end

    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetAllPoints()
    button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")

    -- Gold border that pulses when there's no lure on the pole.
    glow = button:CreateTexture(nil, "OVERLAY")
    glow:SetPoint("TOPLEFT", -8, 8)
    glow:SetPoint("BOTTOMRIGHT", 8, -8)
    glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(1, 0.82, 0.35)
    local pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local a = pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(0.35); a:SetToAlpha(1); a:SetDuration(0.7)
    pulse:Play()

    button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    button.count:SetPoint("BOTTOMRIGHT", -2, 2)
    timerText = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    timerText:SetPoint("TOP", holder, "BOTTOM", 0, -2)

    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if state.lure then GameTooltip:SetItemByID(state.lure[1]) end
        GameTooltip:AddLine("Click: put this lure on your pole (+" .. (state.lure and state.lure[2] or 0) .. " Fishing)", 0.4, 0.8, 1)
        GameTooltip:AddLine("Hold " .. (ns.db.peekKey or "ALT") .. " and drag to move", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Timer text and the "ran out" glow update every half second.
    local since = 0
    holder:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < 0.5 then return end
        since = 0
        local left = state.slot and LureTimeLeft(state.slot)
        if left and left > 0 then
            timerText:SetText(("%d:%02d"):format(math.floor(left / 60), math.floor(left % 60)))
            glow:Hide()
            hadLure = true
        else
            timerText:SetText(state.slot == 16 and "|cffffd27ano lure|r" or "")
            glow:SetShown(state.slot == 16)
            if hadLure then
                hadLure = false
                if ns.Toast then ns.Toast("Your lure ran out", C_Item.GetItemIconByID(state.lure and state.lure[1] or 6529)) end
            end
        end
        -- Alt-drag, like the HUD.
        local drag = ns.fadeContext and ns.fadeContext.peek and not InCombatLockdown()
        if drag ~= holder.dragging then
            holder.dragging = drag
            holder:EnableMouse(drag and true or false)
            button:EnableMouse(not drag)
        end
    end)
    holder:Hide()
end

local function Update()
    if InCombatLockdown() or not ns.db then return end
    if not ns.db.lure.enabled then
        if holder then holder:Hide() end
        return
    end
    local slot = PoleSlot()
    local lure, count = BestLure()
    if not (slot and lure) then
        state.slot, state.lure = nil, nil
        if holder then holder:Hide() end
        return
    end
    if not holder then Build() end
    state.slot, state.lure, state.count = slot, lure, count
    button.icon:SetTexture(C_Item.GetItemIconByID(lure[1]) or 134400)
    button.count:SetText(count > 1 and count or "")
    button:SetAttribute("macrotext", ("/use item:%d\n/use %d"):format(lure[1], slot))
    holder:Show()
end
ns.LureUpdate = Update

local pending = false
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(0.3, function() pending = false; Update() end)
end

ns.On("PLAYER_EQUIPMENT_CHANGED", Soon)
ns.On("BAG_UPDATE_DELAYED", Soon)
ns.On("PLAYER_ENTERING_WORLD", Soon)
ns.On("PLAYER_REGEN_ENABLED", function() if holder then holder:SetAlpha(1) end Soon() end)
ns.On("PLAYER_REGEN_DISABLED", function() if holder then holder:SetAlpha(0.35) end end)
ns.On("UNIT_INVENTORY_CHANGED", function(_, unit) if unit == "player" then Soon() end end)

ns.Command("lure", function()
    ns.db.lure.enabled = not ns.db.lure.enabled
    Update()
    ns.Print("One-click lure button: " .. ns.OnOff(ns.db.lure.enabled) .. ".")
end, "One-click lure button while a fishing pole is equipped", 58)
end)
