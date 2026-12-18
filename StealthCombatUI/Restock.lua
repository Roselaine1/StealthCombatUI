-- StealthCombatUI — Restock
-- A list, per character, of anything you want to keep in your bags and how many:
-- reagents, poisons, potions, food, ammo, crafting materials.
--
--   * At a vendor that sells it, the missing amount is bought for you when the vendor opens.
--   * Anything vendors don't sell goes on Artisan Ledger's shopping list (as "StealthCombatUI
--     restock"), so its auction house shopper buys it on your next visit. Without Artisan Ledger
--     those are just shown as missing.
--
--   * Things you make yourself (rogue poisons and powders): if a vendor doesn't sell it, the
--     materials for the missing amount are bought instead, counting what's already in your bags.
--     "Keep 20 Instant Poison VI" with 4 in your bags buys what 16 crafts take. The recipes are
--     read from your Poisons window, so open it once. You still make them yourself (Forever
--     doesn't let addons craft); you're told how many.
--
-- Open the list: the Restock button on your bags or on a vendor's window. Add an item by dropping
-- it on the list, Shift-clicking it while the list is open, or with the suggestions for your class.
-- Change how many with - and + (5 at a time; Shift: 1), the mouse wheel over an item (1 at a
-- time), or by typing it. A long list scrolls with the mouse wheel.

local _, ns = ...
ns.Define("Restock", function() -- runs only while this module is on (see Core.lua, MODULES)

local SOURCE = "StealthCombatUI restock"
local MAX_ROWS = 14
local offset = 0 -- how far the list is scrolled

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

-- === RECIPES (what you make yourself) =========================================
-- Read from your Poisons window when it's open. Only that profession: Artisan Ledger looks
-- after the others (and leaves poisons alone).

local function Recipes() return ns.charDB.poisonRecipes end
local function Recipe(itemID) return Recipes()[itemID] end
ns.RestockRecipe = Recipe

local function IsPoisonsOpen()
    local T = C_TradeSkillUI
    if T and T.GetBaseProfessionInfo then
        local ok, info = pcall(T.GetBaseProfessionInfo)
        if ok and type(info) == "table" then
            if info.professionID == 40 then return true end
            local name = info.professionName
            if type(name) == "string" and not ns.IsSecret(name) and name:lower():find("poison") then return true end
        end
    end
    if GetTradeSkillLine then
        local name = GetTradeSkillLine()
        if type(name) == "string" and not ns.IsSecret(name) and name:lower():find("poison") then return true end
    end
    return false
end

local function LearnRecipes()
    if not (ns.charDB and IsPoisonsOpen()) then return end
    local T, learned = C_TradeSkillUI, 0
    if T and T.GetAllRecipeIDs and T.GetRecipeSchematic then
        local ok, ids = pcall(T.GetAllRecipeIDs)
        for _, recipeID in ipairs(ok and ids or {}) do
            local ok2, sch = pcall(T.GetRecipeSchematic, recipeID, false)
            if ok2 and type(sch) == "table" and sch.outputItemID then
                local r = {}
                for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
                    local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
                    local isBasic = (basic and slot.reagentType == basic) or (basic == nil) or slot.required
                    if isBasic and slot.reagents and slot.reagents[1] and slot.reagents[1].itemID then
                        table.insert(r, { slot.reagents[1].itemID, slot.quantityRequired or 1 })
                    end
                end
                if #r > 0 then
                    Recipes()[sch.outputItemID] = { made = math.max(1, sch.quantityMin or 1), r = r }
                    learned = learned + 1
                end
            end
        end
    elseif GetNumTradeSkills and GetTradeSkillItemLink then -- the older profession window
        for i = 1, GetNumTradeSkills() or 0 do
            local _, kind = GetTradeSkillInfo(i)
            local id = kind ~= "header" and ns.ItemIDFromLink(GetTradeSkillItemLink(i) or "")
            if id then
                local r = {}
                for j = 1, GetTradeSkillNumReagents(i) or 0 do
                    local _, _, count = GetTradeSkillReagentInfo(i, j)
                    local rid = ns.ItemIDFromLink(GetTradeSkillReagentItemLink(i, j) or "")
                    if rid and count then table.insert(r, { rid, count }) end
                end
                if #r > 0 then
                    Recipes()[id] = { made = math.max(1, (GetTradeSkillNumMade and GetTradeSkillNumMade(i)) or 1), r = r }
                    learned = learned + 1
                end
            end
        end
    end
    return learned
end

local learnPending = false
local function SoonLearn()
    if learnPending then return end
    learnPending = true
    C_Timer.After(0.5, function() learnPending = false; LearnRecipes() end)
end
for _, ev in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED" }) do
    ns.On(ev, SoonLearn)
end

-- What the list means at this vendor: { [itemID] = how many to have }, plus what to make.
-- Something you make (a recipe is known) and this vendor doesn't sell turns into its materials.
local function Wants(sold)
    local wants, make = {}, {}
    for itemID, keep in pairs(List()) do
        local rec = Recipe(itemID)
        local missing = keep - Have(itemID)
        if rec and not (sold and sold[itemID]) then
            if missing > 0 then
                local crafts = math.ceil(missing / rec.made)
                table.insert(make, { id = itemID, crafts = crafts, count = crafts * rec.made })
                for _, part in ipairs(rec.r) do
                    wants[part[1]] = (wants[part[1]] or List()[part[1]] or 0) + crafts * part[2]
                end
            end
        else
            wants[itemID] = math.max(wants[itemID] or 0, keep)
        end
    end
    return wants, make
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
        -- things you make yourself are left out: their materials come from poison vendors
        if not SoldByVendors(itemID) and not Recipe(itemID) then al.SetShoppingItem(SOURCE, itemID, want) end
    end
end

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
    local wants, make = Wants(sold)
    for itemID, want in pairs(wants) do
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
    if #make > 0 and not quiet then
        local list = {}
        for _, m in ipairs(make) do table.insert(list, ("%dx %s"):format(m.count, Name(m.id))) end
        ns.Print("To make in your Poisons window: " .. table.concat(list, ", ") .. ".")
    end
    SyncShopping() -- what this vendor sells now counts as a vendor item
end

ns.On("MERCHANT_SHOW", function() C_Timer.After(0.3, function() Restock(false) end) end)
ns.On("MERCHANT_CLOSED", function() wipe(queue) end)
ns.On("PLAYER_LOGIN", function() C_Timer.After(5, SyncShopping) end)
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(5, SyncShopping) end)

-- === THE LIST WINDOW ==========================================================

local win
local Refresh

-- Changed the list with a vendor open: top up straight away, once the clicking stops (a second
-- after the change) and anything still being bought has landed (it waits for the queue).
local topUpPending = false
local function TopUpSoon()
    if topUpPending or not (MerchantFrame and MerchantFrame:IsShown()) then return end
    topUpPending = true
    C_Timer.After(1, function()
        topUpPending = false
        if #queue > 0 then return TopUpSoon() end
        if MerchantFrame and MerchantFrame:IsShown() then Restock(false) end
    end)
end

local function Add(itemID, qty)
    if not itemID then return end
    List()[itemID] = math.max(1, math.floor(qty or List()[itemID] or 20))
    SyncShopping()
    Refresh()
    TopUpSoon()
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
    r:SetSize(330, 24)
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
    -- - and +: 5 fewer or more (Shift: 1); the mouse wheel over the item: 1
    local function Step(n)
        if not r.itemID then return end
        Add(r.itemID, math.max(1, (List()[r.itemID] or 0) + n))
    end
    local function StepButton(label, dir)
        local b = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        b:SetSize(20, 18)
        b:SetText(label)
        b:SetScript("OnClick", function() Step(dir * ((IsShiftKeyDown and IsShiftKeyDown()) and 1 or 5)) end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(dir > 0 and "Keep 5 more" or "Keep 5 fewer")
            GameTooltip:AddLine("Shift-click: 1. Or roll the mouse wheel over the item.", 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return b
    end
    r.minus = StepButton("-", -1)
    r.minus:SetPoint("LEFT", r.have, "RIGHT", 8, 0)
    r.box = CreateFrame("EditBox", nil, r, "InputBoxTemplate")
    r.box:SetSize(36, 18)
    r.box:SetPoint("LEFT", r.minus, "RIGHT", 6, 0)
    r.box:SetAutoFocus(false)
    r.box:SetNumeric(true)
    r.box:SetScript("OnEnterPressed", function(self)
        local n = tonumber(self:GetText())
        if n and n > 0 then Add(r.itemID, n) else Remove(r.itemID) end
        self:ClearFocus()
    end)
    r.box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); Refresh() end)
    r.plus = StepButton("+", 1)
    r.plus:SetPoint("LEFT", r.box, "RIGHT", 2, 0)
    r.remove = CreateFrame("Button", nil, r, "UIPanelCloseButton")
    r.remove:SetSize(22, 22)
    r.remove:SetPoint("LEFT", r.plus, "RIGHT", 2, 0)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", function(_, delta) Step(delta > 0 and 1 or -1) end)
    r.remove:SetScript("OnClick", function() Remove(r.itemID) end)
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:AddLine(" ")
        local rec = Recipe(self.itemID)
        if rec then
            local parts = {}
            for _, part in ipairs(rec.r) do table.insert(parts, ("%dx %s"):format(part[2], Name(part[1]))) end
            GameTooltip:AddLine(("You make it: %s%s."):format(table.concat(parts, ", "),
                rec.made > 1 and (" (makes " .. rec.made .. ")") or ""), 0.6, 0.8, 1, true)
            GameTooltip:AddLine("At a vendor, the materials for the missing amount are bought for you.", 0.6, 0.8, 1, true)
        else
            GameTooltip:AddLine(SoldByVendors(self.itemID) and "Bought at vendors that sell it."
                or "Vendors you've visited don't sell it: it goes on Artisan Ledger's shopping list.", 0.6, 0.8, 1, true)
            if ns.CLASS == "ROGUE" then
                GameTooltip:AddLine("If you make it yourself, open your Poisons window once so its materials can be bought.", 0.6, 0.6, 0.6, true)
            end
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    win.rows[i] = r
    return r
end

local function Build()
    win = CreateFrame("Frame", "SCUI_Restock", UIParent, "BackdropTemplate")
    win:SetSize(360, 120)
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
    -- a long list scrolls
    win:EnableMouseWheel(true)
    win:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 3
        Refresh()
    end)
    win.more = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")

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
    offset = math.max(0, math.min(offset, #ids - MAX_ROWS))
    local n = math.min(#ids - offset, MAX_ROWS)
    for i = 1, MAX_ROWS do
        local id = ids[i + offset]
        if id and i <= n then
            local r = Row(i)
            r.itemID = id
            r.icon:SetTexture(Icon(id))
            r.name:SetText(Name(id) .. (Recipe(id) and " |cff88ccff(make)|r" or ""))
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
    if #ids > MAX_ROWS then
        win.more:ClearAllPoints()
        win.more:SetPoint("TOPLEFT", win, "TOPLEFT", 14, y + 4)
        win.more:SetText(("Items %d-%d of %d: roll the mouse wheel for the rest"):format(offset + 1, offset + n, #ids))
        win.more:Show()
        y = y - 16
    else
        win.more:Hide()
    end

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
    if win:IsShown() then win:Hide() else offset = 0; win:Show(); Refresh() end
end
function ns.RefreshRestock() if not win then Build() end if not win:IsShown() then win:Show() end Refresh() end

-- === GETTING TO IT ============================================================
-- A Restock button on your bags (anywhere) and on a vendor's window (where it buys).
local function OpenButton(name, tip)
    local b = _G[name]
    if b then return b end
    b = CreateFrame("Button", name, UIParent, "UIPanelButtonTemplate")
    b:SetSize(72, 20)
    b:SetText("Restock")
    b:SetScript("OnClick", function() ns.ToggleRestock() end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Restock")
        GameTooltip:AddLine(tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Hide()
    return b
end

local function PlaceBagButton()
    local host = (ContainerFrameCombinedBags and ContainerFrameCombinedBags:IsShown() and ContainerFrameCombinedBags)
        or (ContainerFrame1 and ContainerFrame1:IsShown() and ContainerFrame1)
    local b = OpenButton("SCUI_RestockBagButton", "What to keep in your bags, and how many. Vendors top it up when you open them.")
    if host then
        b:ClearAllPoints()
        -- left of the Bank button when the Bank module's on (it sits at the right, 64 wide)
        b:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", ns.ToggleBankView and -72 or -4, 2)
        b:SetFrameStrata(host:GetFrameStrata() or "MEDIUM")
        b:Show()
    else
        b:Hide()
    end
end

local hookedBags = {}
local function HookBags()
    for _, fr in ipairs({ ContainerFrameCombinedBags or false, ContainerFrame1 or false }) do
        if fr and not hookedBags[fr] then
            hookedBags[fr] = true
            fr:HookScript("OnShow", function() C_Timer.After(0, PlaceBagButton) end)
            fr:HookScript("OnHide", function() C_Timer.After(0, PlaceBagButton) end)
        end
    end
end
ns.On("PLAYER_ENTERING_WORLD", HookBags)
ns.OnLoad(HookBags)

ns.On("MERCHANT_SHOW", function()
    local b = OpenButton("SCUI_RestockVendorButton", "What to keep in your bags, and how many. This vendor tops it up from what it sells.")
    if MerchantFrame then
        b:ClearAllPoints()
        b:SetPoint("BOTTOMRIGHT", MerchantFrame, "TOPRIGHT", -4, 2)
        b:SetFrameStrata(MerchantFrame:GetFrameStrata() or "MEDIUM")
        b:Show()
    end
end)
ns.On("MERCHANT_CLOSED", function()
    local b = _G.SCUI_RestockVendorButton
    if b then b:Hide() end
end)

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
