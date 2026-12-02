-- StealthCombatUI — Restock
-- A list, per character, of anything you want to keep in your bags and how many:
-- reagents, poisons, potions, food, ammo, crafting materials.
--
--   * At a vendor that sells it, the missing amount is bought for you when the vendor opens.
--   * Anything vendors don't sell goes on Artisan Ledger's shopping list (as "StealthCombatUI
--     restock"), so its auction house shopper buys it on your next visit. Without Artisan Ledger
--     those are just shown as missing.
--
-- Open the list: /stealthui restock. Add an item by dropping it on the list, Shift-clicking it
-- while the list is open, or with the suggestions for your class.

local _, ns = ...
ns.Define("Restock", function() -- runs only while this module is on (see Core.lua, MODULES)

local SOURCE = "StealthCombatUI restock"
local MAX_ROWS = 14

-- Suggested for each class: { itemID, how many }
local SUGGEST = {
    ROGUE = { { 5140, 20 }, { 5530, 10 }, { 8928, 20 }, { 20844, 20 }, { 3776, 10 } }, -- Flash/Blinding Powder, poisons
    MAGE = { { 17020, 20 }, { 17031, 10 }, { 17032, 5 }, { 17056, 10 } },             -- Arcane Powder, runes, Light Feather
    WARLOCK = { { 5565, 5 }, { 16583, 3 } },                                          -- Infernal Stone, Demonic Figurine
    PRIEST = { { 17029, 20 }, { 17028, 10 }, { 17056, 10 } },                         -- Sacred / Holy Candle, Light Feather
    PALADIN = { { 17033, 10 }, { 21177, 40 } },                                       -- Symbol of Divinity, Symbol of Kings
    SHAMAN = { { 17030, 5 } },                                                        -- Ankh
    DRUID = { { 17038, 3 }, { 17026, 20 }, { 17021, 20 } },                           -- Ironwood Seed, Wild Thornroot, Wild Berries
    HUNTER = {}, WARRIOR = {},
}

local function List() return ns.charDB.restock end
local function Have(itemID)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(itemID) or 0 end
    return GetItemCount and GetItemCount(itemID) or 0
end
local function Name(itemID)
    local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(itemID)
    return type(name) == "string" and name or ("item " .. itemID)
end
local function Icon(itemID)
    return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- === ARTISAN LEDGER'S SHOPPING LIST ===========================================

local function SoldByVendors(itemID)
    if ns.db.restockSeen[itemID] then return true end
    local al = ns.ArtisanLedger and ns.ArtisanLedger()
    return al and al.IsVendorItem(itemID) or false
end

local function SyncShopping()
    local al = ns.ArtisanLedger and ns.ArtisanLedger()
    if not (al and al.SetShoppingItem and ns.charDB) then return end
    al.ClearShopping(SOURCE)
    for itemID, want in pairs(List()) do
        if not SoldByVendors(itemID) then al.SetShoppingItem(SOURCE, itemID, want) end
    end
end
ns.SyncRestockShopping = SyncShopping

-- === BUYING AT VENDORS ========================================================

local function MerchantItems()
    local items = {}
    local n = GetMerchantNumItems and GetMerchantNumItems() or 0
    for i = 1, n do
        local id = GetMerchantItemID and GetMerchantItemID(i)
        if id and not ns.IsSecret(id) then
            local price, batch, available, extended
            if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
                local info = C_MerchantFrame.GetItemInfo(i)
                if info then price, batch, available, extended = info.price, info.stackCount, info.numAvailable, info.hasExtendedCost end
            elseif GetMerchantItemInfo then
                local _, _, p, q, a, _, _, ext = GetMerchantItemInfo(i)
                price, batch, available, extended = p, q, a, ext
            end
            if price and not extended then
                items[id] = { index = i, price = price, batch = math.max(batch or 1, 1), available = available or -1,
                    maxStack = GetMerchantItemMaxStack and GetMerchantItemMaxStack(i) or 20 }
                ns.db.restockSeen[id] = true
            end
        end
    end
    return items
end

local queue = {}
local function BuyNext()
    if not (MerchantFrame and MerchantFrame:IsShown()) then wipe(queue) return end
    local job = table.remove(queue, 1)
    if not job then return end
    BuyMerchantItem(job.index, job.qty)
    C_Timer.After(0.25, BuyNext)
end

local function Restock(quiet)
    if not (ns.db and ns.db.restock.enabled) then return end
    local sold = MerchantItems()
    local bought, cost = {}, 0
    local money = GetMoney()
    for itemID, want in pairs(List()) do
        local s = sold[itemID]
        local missing = want - Have(itemID)
        if s and missing > 0 then
            -- Some things come in bundles (5 per purchase); the game counts purchases, not items.
            local purchases = math.ceil(missing / s.batch)
            if s.available >= 0 then purchases = math.min(purchases, s.available) end
            if s.price > 0 then purchases = math.min(purchases, math.floor((money - cost) / s.price)) end
            if purchases > 0 then
                if s.batch > 1 then
                    for _ = 1, purchases do table.insert(queue, { index = s.index }) end
                else
                    local left = purchases
                    while left > 0 do
                        local n = math.min(left, s.maxStack)
                        table.insert(queue, { index = s.index, qty = n })
                        left = left - n
                    end
                end
                cost = cost + purchases * s.price
                table.insert(bought, ("%dx %s"):format(purchases * s.batch, Name(itemID)))
            end
        end
    end
    if #bought > 0 then
        BuyNext()
        if not quiet then ns.Print("Restocking: " .. table.concat(bought, ", ") .. " (" .. ns.Money(cost) .. ").") end
    end
    SyncShopping() -- what this vendor sells now counts as a vendor item
end
ns.RestockNow = Restock

ns.On("MERCHANT_SHOW", function() C_Timer.After(0.3, function() Restock(false) end) end)
ns.On("MERCHANT_CLOSED", function() wipe(queue) end)
ns.On("PLAYER_LOGIN", function() C_Timer.After(5, SyncShopping) end)
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(5, SyncShopping) end)

-- === THE LIST WINDOW ==========================================================

local win
local Refresh

local function Add(itemID, qty)
    if not itemID then return end
    List()[itemID] = math.max(1, math.floor(qty or List()[itemID] or 20))
    SyncShopping()
    Refresh()
end

local function Remove(itemID)
    List()[itemID] = nil
    SyncShopping()
    Refresh()
end

local function FromCursor()
    local kind, itemID = GetCursorInfo()
    if kind == "item" and itemID then
        ClearCursor()
        Add(itemID, List()[itemID] or 20)
        return true
    end
end

local function Row(i)
    local r = win.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, win)
    r:SetSize(290, 24)
    r:SetPoint("TOPLEFT", win, "TOPLEFT", 12, -34 - (i - 1) * 26)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT")
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetWidth(120)
    r.name:SetJustifyH("LEFT")
    r.have = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.have:SetPoint("LEFT", r.name, "RIGHT", 4, 0)
    r.have:SetWidth(46)
    r.have:SetJustifyH("RIGHT")
    r.box = CreateFrame("EditBox", nil, r, "InputBoxTemplate")
    r.box:SetSize(40, 18)
    r.box:SetPoint("LEFT", r.have, "RIGHT", 12, 0)
    r.box:SetAutoFocus(false)
    r.box:SetNumeric(true)
    r.box:SetScript("OnEnterPressed", function(self)
        local n = tonumber(self:GetText())
        if n and n > 0 then Add(r.itemID, n) else Remove(r.itemID) end
        self:ClearFocus()
    end)
    r.box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); Refresh() end)
    r.remove = CreateFrame("Button", nil, r, "UIPanelCloseButton")
    r.remove:SetSize(22, 22)
    r.remove:SetPoint("LEFT", r.box, "RIGHT", 4, 0)
    r.remove:SetScript("OnClick", function() Remove(r.itemID) end)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(SoldByVendors(self.itemID) and "Bought at vendors that sell it."
            or "Vendors you've visited don't sell it: it goes on Artisan Ledger's shopping list.", 0.6, 0.8, 1, true)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.rows[i] = r
    return r
end

local function Build()
    win = CreateFrame("Frame", "SCUI_Restock", UIParent, "BackdropTemplate")
    win:SetSize(320, 120)
    win:SetFrameStrata("DIALOG")
    win:SetClampedToScreen(true)
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    if win.SetBackdrop then
        win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        win:SetBackdropColor(0.04, 0.05, 0.08, 0.94)
        win:SetBackdropBorderColor(0.3, 0.55, 0.8, 0.9)
    end
    local p = ns.charDB.restockPoint
    win:SetPoint(p[1], UIParent, p[1], p[2], p[3])
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.charDB.restockPoint = { point, x, y }
    end)
    ns.Scalable(win, "restock", function(point, x, y) ns.charDB.restockPoint = { point, x, y } end)
    -- Drop an item anywhere on the window to add it.
    win:SetScript("OnReceiveDrag", FromCursor)
    win:SetScript("OnMouseUp", FromCursor)

    win.title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    win.title:SetPoint("TOPLEFT", 14, -12)
    win.title:SetText("Restock")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() win:Hide() end)
    win.rows = {}

    win.empty = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.empty:SetPoint("TOPLEFT", 14, -36)
    win.empty:SetWidth(290)
    win.empty:SetJustifyH("LEFT")
    win.empty:SetText("Nothing on the list yet. Drop an item here, Shift-click one in your bags, or pick a suggestion below.")

    win.suggestLabel = win:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    win.suggestLabel:SetText("Suggested for you:")
    win.suggest = {}
    for i = 1, 6 do
        local b = CreateFrame("Button", nil, win)
        b:SetSize(24, 24)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnClick", function(self) Add(self.itemID, self.qty) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.itemID)
            GameTooltip:AddLine("Click: keep " .. self.qty, 0.4, 1, 0.4)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        win.suggest[i] = b
    end

    win.auto = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
    win.auto:SetSize(22, 22)
    win.auto:SetScript("OnClick", function(self) ns.db.restock.enabled = self:GetChecked() and true or false end)
    win.autoText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.autoText:SetPoint("LEFT", win.auto, "RIGHT", 2, 0)
    win.autoText:SetText("Buy at vendors when I open them")
    win.footer = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    win.footer:SetWidth(290)
    win.footer:SetJustifyH("LEFT")
    table.insert(UISpecialFrames, "SCUI_Restock")
    win:Hide()
end

Refresh = function()
    if not (win and win:IsShown()) then return end
    local ids = {}
    for id in pairs(List()) do table.insert(ids, id) end
    table.sort(ids, function(a, b) return Name(a) < Name(b) end)
    local n = math.min(#ids, MAX_ROWS)
    for i = 1, MAX_ROWS do
        local id = ids[i]
        if id and i <= n then
            local r = Row(i)
            r.itemID = id
            r.icon:SetTexture(Icon(id))
            r.name:SetText(Name(id))
            local have, want = Have(id), List()[id]
            r.have:SetText((have >= want and "|cff66ff66" or "|cffff6666") .. have .. "|r")
            if not r.box:HasFocus() then r.box:SetText(tostring(want)) end
            r:Show()
        elseif win.rows[i] then
            win.rows[i]:Hide()
            win.rows[i].itemID = nil
        end
    end
    win.empty:SetShown(n == 0)
    local y = -34 - math.max(n, n == 0 and 2 or 0) * 26 - 8

    -- suggestions you don't have on the list yet
    local shown = 0
    for _, s in ipairs(SUGGEST[ns.CLASS or ""] or {}) do
        if not List()[s[1]] and shown < #win.suggest then
            shown = shown + 1
            local b = win.suggest[shown]
            b.itemID, b.qty = s[1], s[2]
            b.icon:SetTexture(Icon(s[1]))
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", win, "TOPLEFT", 130 + (shown - 1) * 28, y + 4)
            b:Show()
        end
    end
    for i = shown + 1, #win.suggest do win.suggest[i]:Hide() end
    win.suggestLabel:ClearAllPoints()
    win.suggestLabel:SetPoint("TOPLEFT", win, "TOPLEFT", 14, y - 2)
    win.suggestLabel:SetShown(shown > 0)
    if shown > 0 then y = y - 30 end

    win.auto:ClearAllPoints()
    win.auto:SetPoint("TOPLEFT", win, "TOPLEFT", 10, y)
    win.auto:SetChecked(ns.db.restock.enabled)
    local al = ns.ArtisanLedger and ns.ArtisanLedger()
    win.footer:ClearAllPoints()
    win.footer:SetPoint("TOPLEFT", win, "TOPLEFT", 14, y - 24)
    win.footer:SetText(al and "Anything vendors don't sell goes on Artisan Ledger's shopping list."
        or "Install Artisan Ledger to have the rest bought at the auction house.")
    win:SetHeight(-y + 50)
end

function ns.ToggleRestock()
    if not win then Build() end
    if win:IsShown() then win:Hide() else win:Show(); Refresh() end
end

ns.On("BAG_UPDATE_DELAYED", function() if win and win:IsShown() then Refresh() end end)

-- Shift-click an item (bags, links) while the list is open to add it.
if HandleModifiedItemClick then
    hooksecurefunc("HandleModifiedItemClick", function(link)
        if win and win:IsShown() and IsShiftKeyDown() and not (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()) then
            Add(ns.ItemIDFromLink(link), nil)
        end
    end)
end

-- === COMMAND ==================================================================

ns.Command("restock", function(rest)
    local args = rest or ""
    local cmd = (args:match("^(%S+)") or ""):lower()
    if cmd == "auto" then
        ns.db.restock.enabled = not ns.db.restock.enabled
        ns.Print("Restock at vendors: " .. ns.OnOff(ns.db.restock.enabled) .. ".")
    elseif cmd == "add" or cmd == "remove" then
        local id = ns.ItemIDFromLink(args) or tonumber(args:match("%s(%d+)"))
        local qty = tonumber(args:match("%]|h|r%s*(%d+)") or args:match("%s%d+%s+(%d+)%s*$"))
        if not id then ns.Print("Usage: /stealthui restock add [item] 20  (Shift-click the item into chat)") return end
        if cmd == "add" then Add(id, qty or 20) else Remove(id) end
        ns.Print((cmd == "add" and "Keeping %d %s." or "Removed %s."):format(cmd == "add" and List()[id] or Name(id), Name(id)))
    elseif cmd == "list" then
        ns.Print("Restock list:")
        for id, want in pairs(List()) do print(("  %s: %d / %d"):format(Name(id), Have(id), want)) end
    else
        ns.ToggleRestock()
    end
end, "keep items in stock: opens the list (add, remove, auto)", 9)
end)
