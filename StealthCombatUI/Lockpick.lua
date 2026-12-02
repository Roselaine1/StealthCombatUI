-- StealthCombatUI — Lockpick
-- One-click lockpicking. When a lockbox is in your bags (and you're out of combat) a small
-- window appears with one button: it picks the lock, then the same button opens the box,
-- then it moves on to the next one. Close it and it stays away until a new box arrives.
--
-- Casting Pick Lock on a bag item is a protected action, so the button is a secure
-- "macro" button the game itself runs on your click: "/cast Pick Lock" + "/use <bag> <slot>".
-- Secure buttons can't be changed during combat, so the window only updates out of combat;
-- in combat it dims and the button does nothing.

local _, ns = ...
ns.Define("Lockpick", function() -- runs only while this module is on (see Core.lua, MODULES)

local PICK_LOCK = 1804

local win, button, icon, nameText, countText, hint
local target -- { bag, slot, itemID, locked }
local dismissedCount = 0

-- === WHICH BOX, AND IS IT LOCKED? =============================================

local function IsLockedInBag(bag, slot)
    if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return true end
    local data = C_TooltipInfo.GetBagItem(bag, slot)
    for _, line in ipairs(data and data.lines or {}) do
        if line.leftText == (LOCKED or "Locked") then return true end
    end
    return false
end

local function KnowsPickLock()
    if IsPlayerSpell then return IsPlayerSpell(PICK_LOCK) end
    return select(2, UnitClass("player")) == "ROGUE"
end

-- Unlocked boxes first (one click to open), then locked ones (if you can pick them).
local function FindBoxes()
    local unlocked, locked, total = nil, nil, 0
    if not (C_Container and C_Container.GetContainerNumSlots) then return nil, 0 end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and ns.IsLockbox(info.itemID) then
                local isLocked = IsLockedInBag(bag, slot)
                if isLocked and not KnowsPickLock() then
                    -- can't pick it: not offered
                else
                    total = total + (info.stackCount or 1)
                    local entry = { bag = bag, slot = slot, itemID = info.itemID, locked = isLocked, icon = info.iconFileID }
                    if not isLocked then unlocked = unlocked or entry else locked = locked or entry end
                end
            end
        end
    end
    return unlocked or locked, total
end

-- === WINDOW ===================================================================

local function Build()
    win = CreateFrame("Frame", "SCUI_Lockpick", UIParent, "BackdropTemplate")
    win:SetSize(214, 64)
    win:SetFrameStrata("MEDIUM")
    win:SetClampedToScreen(true)
    win:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    win:SetBackdropColor(0.03, 0.04, 0.07, 0.86)
    win:SetBackdropBorderColor(0.25, 0.45, 0.65, 0.9)
    local p = ns.charDB.lockpickPoint
    win:SetPoint(p[1], UIParent, p[1], p[2], p[3])
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) if not InCombatLockdown() then self:StartMoving() end end)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.charDB.lockpickPoint = { point, x, y }
    end)
    ns.Scalable(win, "lockpick", function(point, x, y) ns.charDB.lockpickPoint = { point, x, y } end)

    -- The one button: a secure macro button, so the game performs the cast on your click.
    button = CreateFrame("Button", "SCUI_LockpickButton", win, "SecureActionButtonTemplate")
    button:SetSize(40, 40)
    button:SetPoint("LEFT", 12, 0)
    button:RegisterForClicks("AnyUp", "AnyDown")
    button:SetAttribute("type", "macro")
    icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    button:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    -- Tell the ledger which box is being opened (macro /use doesn't go through the bag hook).
    button:HookScript("PreClick", function()
        if target and not target.locked and ns.NoteContainerUse then ns.NoteContainerUse(target.itemID) end
    end)
    button:SetScript("OnEnter", function(self)
        if not target then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetBagItem(target.bag, target.slot)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    nameText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    nameText:SetPoint("TOPLEFT", button, "TOPRIGHT", 10, -2)
    nameText:SetPoint("RIGHT", win, "RIGHT", -24, 0)
    nameText:SetJustifyH("LEFT")
    nameText:SetWordWrap(false)

    hint = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hint:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -4)

    countText = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    countText:SetPoint("BOTTOMRIGHT", -10, 8)

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButtonNoScripts")
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -3, -3)
    close:SetScript("OnClick", function()
        if InCombatLockdown() then return end
        dismissedCount = select(2, FindBoxes())
        win:Hide()
    end)

    -- In combat the button simply does nothing (the game switches its action off), and the
    -- window dims. (Letting the game control the window's visibility kept it on screen after
    -- the boxes were gone, so visibility stays with the addon.)
    if RegisterAttributeDriver then
        RegisterAttributeDriver(button, "type", "[combat] none; macro")
    end
    -- While it's up, look again every second, so it never misses a box being used up
    -- (some bag changes don't announce themselves in a way it was listening for).
    local since = 0
    win:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= 1 then since = 0; if ns.LockpickUpdate then ns.LockpickUpdate() end end
    end)
    win:Hide()
end

local function Update()
    if InCombatLockdown() or not ns.db then return end
    if not ns.db.lockpick.enabled then
        if win then win:Hide() end
        return
    end
    local box, total = FindBoxes()
    if total < dismissedCount then dismissedCount = total end -- boxes were used up
    if not box or total <= dismissedCount then
        target = nil
        if win then win:Hide() end
        return
    end
    if not win then Build() end
    target = box
    dismissedCount = 0

    local name = C_Item.GetItemInfo(box.itemID) or "Lockbox"
    icon:SetTexture(box.icon or "Interface\\Icons\\INV_Misc_Bag_11")
    nameText:SetText(name)
    countText:SetText(total > 1 and (total .. " boxes") or "")
    if box.locked then
        local spell = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(PICK_LOCK) or "Pick Lock"
        button:SetAttribute("macrotext", ("/cast %s\n/use %d %d"):format(spell, box.bag, box.slot))
        hint:SetText("|cff66ccffClick to pick the lock|r")
        icon:SetDesaturated(true)
    else
        button:SetAttribute("macrotext", ("/use %d %d"):format(box.bag, box.slot))
        hint:SetText("|cffffd27aClick to open|r")
        icon:SetDesaturated(false)
    end
    win:Show()
end

ns.LockpickUpdate = Update

-- Bag changes come in bursts: update once, a moment later.
local pending = false
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(0.3, function() pending = false; Update() end)
end

ns.On("BAG_UPDATE_DELAYED", Soon)
ns.On("PLAYER_REGEN_ENABLED", function()
    if win then win:SetAlpha(1) end
    Soon()
end)
ns.On("PLAYER_REGEN_DISABLED", function() if win then win:SetAlpha(0.35) end end)
ns.On("LOOT_CLOSED", function()
    Soon()
    C_Timer.After(1.5, Update) -- the box disappears a moment after the loot window closes
end)
ns.On("PLAYER_ENTERING_WORLD", Soon)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit == "player" and not ns.IsSecret(spellID) and spellID == PICK_LOCK then Soon() end
end)
-- The "Locked" line disappears a moment after the cast; check again then.
ns.On("ITEM_LOCK_CHANGED", Soon)

ns.Command("lockpick", function(rest)
    if string.lower(rest or "") == "status" then
        local box, total = FindBoxes()
        ns.Print(("Lockpick window: %s, %s. Boxes it can see: %d%s."):format(
            ns.OnOff(ns.db.lockpick.enabled), (win and win:IsShown()) and "showing" or "hidden", total,
            box and (" (first: bag %d slot %d, %s)"):format(box.bag, box.slot, box.locked and "locked" or "unlocked") or ""))
        return
    end
    local l = ns.db.lockpick
    l.enabled = not l.enabled
    dismissedCount = 0
    Update()
    ns.Print("One-click lockpicking window: " .. ns.OnOff(l.enabled) .. ".")
end, "One-click lockpicking window for lockboxes", 56)

ns.OnLoad(function() if not ns.IsClass("ROGUE") then ns.commands.lockpick = nil end end)
end)
