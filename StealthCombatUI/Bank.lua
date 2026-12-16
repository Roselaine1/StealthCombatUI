-- StealthCombatUI — Bank
--   * At the bank it sorts itself like your bags (consumables, gear, other, space, quest, junk),
--     with a Sort button for later.
--   * "Bank locked gear" puts your locked gear (Wardrobe set pieces, shown with a lock) into the
--     bank in one click. It stays locked there, and comes back out the usual way.
--   * Whatever's in your bank is remembered each time you're at it, so the Bank button on your bags
--     shows it from anywhere: every stack, how many, a tooltip on each, a search, and when it was
--     last seen.

local _, ns = ...

-- The bank and its bags, whichever this client has: the bank itself, then its bags (older clients
-- number them after your own bags; newer ones name them in Enum.BagIndex). Only ones you have.
function ns.BankBags()
    local list, seen = {}, {}
    local function add(id)
        if type(id) == "number" and not seen[id] and (C_Container.GetContainerNumSlots(id) or 0) > 0 then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    local E = Enum and Enum.BagIndex or {}
    add(E.Bank or BANK_CONTAINER or -1)
    for k, v in pairs(E) do
        if type(k) == "string" and (k:match("^BankBag_%d+$") or k:match("^CharacterBankTab_%d+$")) then add(v) end
    end
    local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
    if not E.Bank then
        for id = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do add(id) end
    end
    table.sort(list)
    return list
end

ns.Define("Bank", function() -- runs only while this module is on (see Core.lua, MODULES)

local atBank = false

-- === REMEMBERING WHAT'S IN IT =================================================
local function Snapshot()
    if not atBank or not ns.charDB then return end
    local items, slots = {}, 0
    for _, bag in ipairs(ns.BankBags()) do
        local n = C_Container.GetContainerNumSlots(bag) or 0
        slots = slots + n
        for slot = 1, n do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local link = C_Container.GetContainerItemLink(bag, slot)
            if info and link then
                items[#items + 1] = { link = link, id = info.itemID, n = info.stackCount or 1,
                    icon = info.iconFileID, q = info.quality }
            end
        end
    end
    if slots == 0 then return end -- (the bank couldn't be read: keep what was remembered)
    ns.charDB.bank = { t = time(), items = items, slots = slots }
    if ns.RefreshBankView then ns.RefreshBankView() end
end
ns.SnapshotBank = Snapshot

-- === BANK LOCKED GEAR =========================================================
local queue, pending, mover = nil, {}, CreateFrame("Frame")
mover:Hide()

local function EmptyBankSlot()
    for _, bag in ipairs(ns.BankBags()) do
        local _, family = C_Container.GetContainerNumFreeSlots(bag)
        if (family or 0) == 0 then
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local key = bag .. ":" .. slot
                if not C_Container.GetContainerItemInfo(bag, slot) and not (pending[key] and GetTime() - pending[key] < 1.5) then
                    return bag, slot, key
                end
            end
        end
    end
end

local function LockedGearInBags()
    local list = {}
    if not ns.IsProtectedItem then return list end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local link = C_Container.GetContainerItemLink(bag, slot)
            if link and ns.IsProtectedItem(link, bag, slot) then list[#list + 1] = { bag = bag, slot = slot, link = link } end
        end
    end
    return list
end

local function StopMoving(message)
    queue = nil
    mover:Hide()
    if CursorHasItem and CursorHasItem() then ClearCursor() end
    if message then ns.Print(message) end
    C_Timer.After(0.5, Snapshot)
end

local wait = 0
mover:SetScript("OnUpdate", function(_, elapsed)
    wait = wait + elapsed
    if wait < 0.1 then return end
    wait = 0
    if not queue then return mover:Hide() end
    if not atBank or InCombatLockdown() then return StopMoving() end
    if CursorHasItem and CursorHasItem() then return end
    local item = queue.list[queue.i]
    if not item then
        return StopMoving(queue.done > 0 and ("Banked %d piece%s of locked gear."):format(queue.done, queue.done == 1 and "" or "s") or nil)
    end
    local info = C_Container.GetContainerItemInfo(item.bag, item.slot)
    if info and info.isLocked then return end -- (still moving)
    if C_Container.GetContainerItemLink(item.bag, item.slot) ~= item.link then queue.i = queue.i + 1 return end
    local bag, slot, key = EmptyBankSlot()
    if not bag then return StopMoving("The bank's full: some locked gear stayed in your bags.") end
    ClearCursor()
    C_Container.PickupContainerItem(item.bag, item.slot)
    C_Container.PickupContainerItem(bag, slot)
    if CursorHasItem and CursorHasItem() then ClearCursor() end
    pending[key] = GetTime()
    queue.i, queue.done = queue.i + 1, queue.done + 1
end)

function ns.BankLockedGear()
    if not atBank then ns.Print("Locked gear can only be banked at the bank.") return end
    if InCombatLockdown() then ns.Print("Not in combat.") return end
    local list = LockedGearInBags()
    if #list == 0 then ns.Print("No locked gear in your bags.") return end
    queue = { list = list, i = 1, done = 0 }
    mover:Show()
end

-- === BUTTONS AT THE BANK ======================================================
local function BankButton(name, text, onClick, tip)
    local b = _G[name] or CreateFrame("Button", name, UIParent, "UIPanelButtonTemplate")
    b:SetSize(130, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(text)
        GameTooltip:AddLine(tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function ShowBankButtons(show)
    local sort = BankButton("SCUI_BankSort", "Sort bank", function() if ns.SortBank then ns.SortBank(true) end end,
        "Puts the bank in the same order as your bags.")
    local dep = BankButton("SCUI_BankDeposit", "Bank locked gear", function() ns.BankLockedGear() end,
        "Moves your locked gear (Wardrobe set pieces) from your bags into the bank. It stays locked there.")
    local host = BankFrame
    if show and host then
        sort:ClearAllPoints()
        sort:SetPoint("BOTTOMLEFT", host, "TOPLEFT", 4, 2)
        dep:ClearAllPoints()
        dep:SetPoint("LEFT", sort, "RIGHT", 4, 0)
        sort:Show()
        dep:Show()
    else
        sort:Hide()
        dep:Hide()
    end
end

ns.On("BANKFRAME_OPENED", function()
    atBank = true
    ShowBankButtons(true)
    C_Timer.After(0.3, function()
        Snapshot()
        if ns.db.bank.autoSort and ns.SortBank then ns.SortBank(false) end
    end)
end)
ns.On("BANKFRAME_CLOSED", function()
    if atBank then Snapshot() end
    atBank = false
    ShowBankButtons(false)
    if queue then StopMoving() end
end)
for _, ev in ipairs({ "PLAYERBANKSLOTS_CHANGED", "BAG_UPDATE_DELAYED", "PLAYERBANKBAGSLOTS_CHANGED" }) do
    ns.On(ev, function() if atBank then C_Timer.After(0.2, Snapshot) end end)
end

-- === YOUR BANK, FROM ANYWHERE ==================================================
local COLS, SIZE, GAP = 14, 34, 4
local view

local function NameOf(it)
    local name = C_Item.GetItemInfo(it.id)
    return name or (it.link and it.link:match("%[(.-)%]")) or ""
end

local function Ago(t)
    local d = time() - t
    if d < 60 then return "just now" end
    if d < 3600 then return ("%d min ago"):format(math.floor(d / 60)) end
    if d < 86400 then return ("%d h ago"):format(math.floor(d / 3600)) end
    return ("%d days ago"):format(math.floor(d / 86400))
end

-- Same order as your bags: consumables, gear, other, then quest and junk; best first, by name.
local function Order(a, b)
    local function rank(it)
        local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(it.id)
        if classID == 12 then return 5, classID end
        if (it.q or 1) == 0 then return 6, classID or 99 end
        if classID == 0 then return 1, 0 end
        if classID == 2 or classID == 4 then return 2, classID end
        return 3, classID or 99
    end
    local ra, ca = rank(a)
    local rb, cb = rank(b)
    if ra ~= rb then return ra < rb end
    if ca ~= cb then return (ca or 99) < (cb or 99) end
    if (a.q or 1) ~= (b.q or 1) then return (a.q or 1) > (b.q or 1) end
    local na, nb = NameOf(a), NameOf(b)
    if na ~= nb then return na < nb end
    return a.n > b.n
end

local function ItemButton(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(SIZE, SIZE)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.rim = b:CreateTexture(nil, "OVERLAY")
    b.rim:SetPoint("TOPLEFT", -1, 1)
    b.rim:SetPoint("BOTTOMRIGHT", 1, -1)
    b.rim:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    b.rim:SetBlendMode("ADD")
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    b.lock = b:CreateTexture(nil, "OVERLAY")
    b.lock:SetSize(14, 14)
    b.lock:SetPoint("TOPLEFT", 1, -1)
    b.lock:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon")
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.link then GameTooltip:SetHyperlink(self.link) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- shift-click: link it in chat, like from your bags
    b:SetScript("OnClick", function(self)
        if self.link and IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then ChatEdit_InsertLink(self.link) end
    end)
    return b
end

local function Refresh()
    if not (view and view:IsShown()) then return end
    local snap = ns.charDB and ns.charDB.bank
    local items = {}
    local find = (view.search:GetText() or ""):lower()
    for _, it in ipairs(snap and snap.items or {}) do
        if find == "" or NameOf(it):lower():find(find, 1, true) then items[#items + 1] = it end
    end
    table.sort(items, Order)
    for i, it in ipairs(items) do
        local b = view.buttons[i] or ItemButton(view.grid)
        view.buttons[i] = b
        local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", view.grid, "TOPLEFT", col * (SIZE + GAP), -row * (SIZE + GAP))
        b.link = it.link
        b.icon:SetTexture(it.icon or (C_Item.GetItemIconByID and C_Item.GetItemIconByID(it.id)) or 134400)
        b.count:SetText(it.n > 1 and it.n or "")
        local r, g, bl = 1, 1, 1
        if it.q and it.q > 1 and C_Item.GetItemQualityColor then r, g, bl = C_Item.GetItemQualityColor(it.q) end
        b.rim:SetVertexColor(r or 1, g or 1, bl or 1)
        b.rim:SetShown(it.q ~= nil and it.q > 1)
        b.lock:SetShown(ns.IsProtectedItem and ns.IsProtectedItem(it.link) and true or false)
        b:Show()
    end
    for i = #items + 1, #view.buttons do view.buttons[i]:Hide() end
    local rows = math.max(1, math.ceil(#items / COLS))
    view.grid:SetSize(COLS * (SIZE + GAP) - GAP, rows * (SIZE + GAP) - GAP)
    view:SetHeight(rows * (SIZE + GAP) + 86)
    if snap then
        view.age:SetText(("%d items · %d of %d slots used · seen %s"):format(#snap.items, #snap.items, snap.slots or 0, Ago(snap.t)))
    else
        view.age:SetText("Visit your bank once and it'll show here.")
    end
end
ns.RefreshBankView = Refresh

local function BuildView()
    view = CreateFrame("Frame", "SCUI_BankView", UIParent, "BackdropTemplate")
    view:SetSize(COLS * (SIZE + GAP) + 24, 200)
    view:SetFrameStrata("HIGH")
    view:SetClampedToScreen(true)
    view:SetMovable(true)
    view:EnableMouse(true)
    view:RegisterForDrag("LeftButton")
    view:SetScript("OnDragStart", view.StartMoving)
    view:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.db.bank.point = { point, x, y }
    end)
    if view.SetBackdrop then
        view:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        view:SetBackdropColor(0.04, 0.05, 0.08, 0.95)
        view:SetBackdropBorderColor(0.62, 0.5, 0.26, 0.9)
    end
    local p = ns.db.bank.point
    if p then view:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else view:SetPoint("CENTER", UIParent, "CENTER", -260, 60) end
    if ns.Scalable then ns.Scalable(view, "bankview", function(point, x, y) ns.db.bank.point = { point, x, y } end) end
    view.title = view:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    view.title:SetPoint("TOPLEFT", 12, -10)
    view.title:SetText("Bank")
    view.age = view:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    view.age:SetPoint("TOPLEFT", view.title, "BOTTOMLEFT", 0, -4)
    view.age:SetTextColor(0.7, 0.72, 0.78)
    local close = CreateFrame("Button", nil, view, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    view.search = CreateFrame("EditBox", nil, view, "SearchBoxTemplate")
    view.search:SetSize(150, 20)
    view.search:SetPoint("TOPRIGHT", -34, -12)
    view.search:SetAutoFocus(false)
    view.search:HookScript("OnTextChanged", function() Refresh() end)
    view.grid = CreateFrame("Frame", nil, view)
    view.grid:SetPoint("TOPLEFT", 12, -56)
    view.buttons = {}
    view:SetScript("OnShow", Refresh)
    if UISpecialFrames then table.insert(UISpecialFrames, "SCUI_BankView") end -- Escape closes it
    view:Hide()
end

function ns.ToggleBankView()
    if not view then BuildView() end
    view:SetShown(not view:IsShown())
    Refresh()
end

-- The Bank button on your bags (the combined bag window, or your backpack)
local function PlaceOpenButton()
    local host = (ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() and ContainerFrameCombinedBags)
        or (ContainerFrame1 and ContainerFrame1:IsShown() and ContainerFrame1)
    local b = _G.SCUI_BankViewButton
    if not b then
        b = CreateFrame("Button", "SCUI_BankViewButton", UIParent, "UIPanelButtonTemplate")
        b:SetSize(64, 20)
        b:SetText("Bank")
        b:SetScript("OnClick", function() ns.ToggleBankView() end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Your bank")
            GameTooltip:AddLine("See what's in your bank from anywhere (as it was when you last visited).", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    if host then
        b:ClearAllPoints()
        b:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", -4, 2)
        b:SetFrameStrata(host:GetFrameStrata() or "MEDIUM")
        b:Show()
    else
        b:Hide()
    end
end

local hooked = {}
local function Hook()
    for _, f in ipairs({ ContainerFrameCombinedBags or false, ContainerFrame1 or false }) do
        if f and not hooked[f] then
            hooked[f] = true
            f:HookScript("OnShow", function() C_Timer.After(0, PlaceOpenButton) end)
            f:HookScript("OnHide", function() C_Timer.After(0, PlaceOpenButton) end)
        end
    end
end
ns.On("PLAYER_ENTERING_WORLD", Hook)
ns.OnLoad(Hook)

end)
