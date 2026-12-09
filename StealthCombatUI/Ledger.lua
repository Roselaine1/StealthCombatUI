-- StealthCombatUI — Shadow Ledger
-- Keeps count of what your pockets and locks are worth:
--   * Pick Pocket: coins and items taken, gold per hour while you're actively picking
--   * Lockboxes: coins and items from boxes you open (and locked chests you pick open)
-- Items are valued at the auction price from the built-in scanner (vendor price if the
-- item hasn't been seen at auction). Values are worked out when shown, so they follow
-- the market as prices change. Junkboxes taken from pockets aren't counted as pickpocket
-- items: their worth is counted when you open them, under Lockboxes.

local _, ns = ...
ns.Define("Ledger", function() -- runs only while this module is on (see Core.lua, MODULES)
local Print, Money = ns.Print, ns.Money

local PICK_POCKET, PICK_LOCK = 921, 1804
local PICK_WINDOW = 2       -- a loot window this soon after Pick Pocket is pocket loot
local LOCK_WINDOW = 60      -- a container opened this soon after Pick Lock counts as a lockbox
local IDLE_GAP = 300        -- more than 5 minutes between picks doesn't count as picking time

-- Lockboxes and junkboxes by item ID, plus names, so new Forever boxes are recognised too.
local LOCKBOX_IDS = {
    [4632] = true, [4633] = true, [4634] = true, [4636] = true, [4637] = true, [4638] = true,
    [5758] = true, [5759] = true, [5760] = true,
    [16882] = true, [16883] = true, [16884] = true, [16885] = true,
}
local LOCKBOX_NAMES = { "[Ll]ockbox", "[Jj]unkbox", "[Ss]trongbox" }

local function IsLockbox(itemID)
    if not itemID then return false end
    if LOCKBOX_IDS[itemID] then return true end
    local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(itemID)
    if type(name) ~= "string" then return false end
    for _, pattern in ipairs(LOCKBOX_NAMES) do
        if name:find(pattern) then return true end
    end
    return false
end
ns.IsLockbox = IsLockbox

local function SpellMatches(spellID, wanted)
    if spellID == wanted then return true end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    return name ~= nil and name == (C_Spell.GetSpellName(wanted))
end

-- === DATA =====================================================================

local function NewBucket(kind)
    if kind == "pick" then return { coins = 0, items = {}, picks = 0, loots = 0, activeTime = 0 } end
    return { coins = 0, items = {}, opened = 0 }
end

local session = { pick = NewBucket("pick"), box = NewBucket("box"), started = time() }
local lastPickAt, lastLockAt = -1000, -1000
local lastUsed = { at = -1000 }
local current -- the loot window being tracked: { kind, money, slots }
local boxesInBags = 0

local function Life() return ns.charDB.ledger end

-- coins + items worth; lockboxes inside are skipped (counted when opened)
local function Worth(bucket)
    local itemValue, boxes = 0, 0
    for itemID, qty in pairs(bucket.items) do
        if IsLockbox(itemID) then
            boxes = boxes + qty
        else
            itemValue = itemValue + qty * (ns.ItemValue and ns.ItemValue(itemID) or 0)
        end
    end
    return bucket.coins + itemValue, itemValue, boxes
end

local function AddItem(kind, itemID, qty)
    for _, bucket in ipairs({ session[kind], Life()[kind] }) do
        bucket.items[itemID] = (bucket.items[itemID] or 0) + qty
    end
end

local function AddCoins(kind, copper)
    session[kind].coins = session[kind].coins + copper
    Life()[kind].coins = Life()[kind].coins + copper
end

local function Bump(kind, field, amount)
    session[kind][field] = session[kind][field] + (amount or 1)
    Life()[kind][field] = (Life()[kind][field] or 0) + (amount or 1)
end

-- === WINDOW ===================================================================

local win, rows = nil, {}

local function Line(i, text)
    if not rows[i] then
        rows[i] = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        rows[i]:SetPoint("TOPLEFT", win, "TOPLEFT", 14, -34 - (i - 1) * 15)
        rows[i]:SetPoint("RIGHT", win, "RIGHT", -14, 0)
        rows[i]:SetJustifyH("LEFT")
    end
    rows[i]:SetText(text)
    rows[i]:Show()
end

local GOLD, GRAY, HEAD = "|cffffd27a", "|cff8c8c8c", "|cff66ccff"

local function PerHour(total, seconds)
    if seconds < 60 then return GRAY .. "picking time too short|r" end
    return Money(total / seconds * 3600) .. GRAY .. " /hr|r"
end

local function Refresh()
    if not (win and win:IsShown()) then return end
    local life = Life()
    local i = 0
    local function add(text) i = i + 1; Line(i, text) end

    local sTotal, _, sBoxes = Worth(session.pick)
    local lTotal, _, lBoxes = Worth(life.pick)
    add(GOLD .. "Pick Pocket|r")
    add("  This session  " .. Money(sTotal) .. GRAY .. "  ·  " .. session.pick.picks .. " picks|r")
    add("  Rate  " .. PerHour(sTotal, session.pick.activeTime))
    add("  All time  " .. Money(lTotal) .. GRAY .. "  ·  " .. life.pick.picks .. " picks|r")
    if life.pick.picks > 0 then
        add("  Per pick  " .. Money(lTotal / life.pick.picks) .. GRAY .. "  ·  junkboxes found: " .. lBoxes .. "|r")
    end
    if sBoxes > 0 then add(GRAY .. "  (" .. sBoxes .. " junkbox" .. (sBoxes > 1 and "es" or "") .. " this session, valued when opened)|r") end

    add(" ")
    local bTotal = Worth(session.box)
    local blTotal = Worth(life.box)
    add(GOLD .. "Lockboxes|r")
    add("  This session  " .. Money(bTotal) .. GRAY .. "  ·  " .. session.box.opened .. " opened|r")
    add("  All time  " .. Money(blTotal) .. GRAY .. "  ·  " .. life.box.opened .. " opened|r")
    if life.box.opened > 0 then
        local avg = blTotal / life.box.opened
        add("  Per box  " .. Money(avg))
        if boxesInBags > 0 then
            add("  In your bags  " .. boxesInBags .. GRAY .. "  ·  about " .. "|r" .. Money(avg * boxesInBags))
        end
    elseif boxesInBags > 0 then
        add("  In your bags  " .. boxesInBags)
    end

    add(" ")
    local status, priced = "Auction prices are off (modules window).", false
    if ns.AuctionStatus then status, priced = ns.AuctionStatus() end
    add(GRAY .. status .. "|r")
    if priced == 0 then add(GRAY .. "Until then, items count at vendor price.|r") end

    for j = i + 1, #rows do rows[j]:Hide() end
    win:SetHeight(46 + i * 15)
end
ns.OnPricesUpdated = Refresh

local function BuildWindow()
    win = CreateFrame("Frame", "SCUI_Ledger", UIParent, "BackdropTemplate")
    win:SetSize(290, 200)
    win:SetFrameStrata("MEDIUM")
    win:SetClampedToScreen(true)
    win:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    win:SetBackdropColor(0.03, 0.04, 0.07, 0.86)
    win:SetBackdropBorderColor(0.25, 0.45, 0.65, 0.9)
    local p = ns.charDB.ledgerPoint
    win:SetPoint(p[1], UIParent, p[1], p[2], p[3])

    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.charDB.ledgerPoint = { point, x, y }
    end)
    ns.Scalable(win, "ledger", function(point, x, y) ns.charDB.ledgerPoint = { point, x, y } end)

    local icon = win:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("TOPLEFT", 12, -10)
    icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_11")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    title:SetText(HEAD .. "Shadow Ledger|r")

    local close = CreateFrame("Button", nil, win, "UIPanelCloseButtonNoScripts")
    close:SetSize(20, 20)
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() ns.ToggleLedger(false) end)

    local reset = CreateFrame("Button", nil, win)
    reset:SetSize(80, 14)
    reset:SetPoint("RIGHT", close, "LEFT", -4, 0)
    local resetText = reset:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    resetText:SetAllPoints()
    resetText:SetJustifyH("RIGHT")
    resetText:SetText("new session")
    reset:SetScript("OnEnter", function() resetText:SetFontObject("GameFontHighlightSmall") end)
    reset:SetScript("OnLeave", function() resetText:SetFontObject("GameFontDisableSmall") end)
    reset:SetScript("OnClick", function() ns.ResetLedgerSession() end)

    local tick = 0
    win:SetScript("OnUpdate", function(_, elapsed)
        tick = tick + elapsed
        if tick > 2 then tick = 0; Refresh() end
    end)
    win:Hide() -- new frames start visible; the toggle decides
end

function ns.ToggleLedger(show)
    if not win then BuildWindow() end
    if show == nil then show = not win:IsShown() end
    win:SetShown(show)
    ns.charDB.ledgerShown = show
    Refresh()
end

function ns.ResetLedgerSession()
    session = { pick = NewBucket("pick"), box = NewBucket("box"), started = time() }
    lastPickAt = -1000
    Print("New ledger session started.")
    Refresh()
end

-- === TRACKING =================================================================

-- Remember which bag item you just used, to recognise a lockbox being opened.
local function NoteUse(bag, slot)
    local id = C_Container and C_Container.GetContainerItemID and C_Container.GetContainerItemID(bag, slot)
    lastUsed.id, lastUsed.at = id, GetTime()
end
if C_Container and C_Container.UseContainerItem then hooksecurefunc(C_Container, "UseContainerItem", NoteUse) end
-- The lockpick window opens boxes with a macro, which skips the hook above, so it tells us directly.
function ns.NoteContainerUse(itemID) lastUsed.id, lastUsed.at = itemID, GetTime() end
if UseContainerItem then hooksecurefunc("UseContainerItem", NoteUse) end

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" or ns.IsSecret(spellID) then return end
    local now = GetTime()
    if SpellMatches(spellID, PICK_POCKET) then
        if now - lastPickAt < IDLE_GAP then
            Bump("pick", "activeTime", now - lastPickAt)
        end
        lastPickAt = now
        Bump("pick", "picks")
        if ns.OnPickPocket then pcall(ns.OnPickPocket) end
        Refresh()
    elseif SpellMatches(spellID, PICK_LOCK) then
        lastLockAt = now
    end
end)

local function LootKind()
    local ok, guid = pcall(GetLootSourceInfo, 1)
    if not ok or not ns.Plain(guid) then guid = "" end
    local now = GetTime()
    local fromItem = guid:find("^Item%-") ~= nil
    if not fromItem and now - lastPickAt < PICK_WINDOW then return "pick" end
    if fromItem then
        local usedBox = now - lastUsed.at < 5 and IsLockbox(lastUsed.id)
        if usedBox or now - lastLockAt < LOCK_WINDOW then return "box" end
    elseif guid:find("^GameObject%-") and now - lastLockAt < 15 then
        return "box" -- a locked chest or footlocker you picked open
    end
end

ns.On("LOOT_OPENED", function()
    local kind = LootKind()
    if not kind then current = nil; ns.lootKind = nil return end
    current = { kind = kind, money = GetMoney(), slots = {} }
    ns.lootKind = (kind == "pick") and "Pickpocket" or "Lockbox"
    -- Artisan Ledger's Gold tab: this money is pickpocketing / a lockbox, not ordinary loot.
    local al = ns.ArtisanLedger and ns.ArtisanLedger()
    if al and al.SetMoneySource then al.SetMoneySource(kind == "pick" and "pickpocket" or "lockbox", 3) end
    for slot = 1, GetNumLootItems() do
        local link = GetLootSlotLink(slot)
        local itemID = ns.ItemIDFromLink(link)
        if itemID then
            local _, _, qty = GetLootSlotInfo(slot)
            current.slots[slot] = { id = itemID, qty = qty or 1 }
        end
    end
    if kind == "pick" then Bump("pick", "loots") else Bump("box", "opened") end
end)

ns.On("LOOT_SLOT_CLEARED", function(_, slot)
    local entry = current and current.slots[slot]
    if entry then
        AddItem(current.kind, entry.id, entry.qty)
        current.slots[slot] = nil
    end
end)

ns.On("LOOT_CLOSED", function()
    local done = current
    current = nil
    if not done then ns.lootKind = nil return end
    -- Coins can land a moment after the window closes; check shortly after.
    C_Timer.After(0.3, function()
        local gained = GetMoney() - done.money
        if gained > 0 then AddCoins(done.kind, gained) end
        if ns.OnLedgerLoot then pcall(ns.OnLedgerLoot, done.kind, gained) end -- (the narrator)
        for _, fn in ipairs(ns.lootListeners or {}) do pcall(fn, done.kind, gained) end -- (the BRD route)
        ns.lootKind = nil
        Refresh()
    end)
end)

-- Count unopened lockboxes in your bags, for the "in your bags" estimate.
ns.On("BAG_UPDATE_DELAYED", function()
    local n = 0
    if C_Container and C_Container.GetContainerNumSlots then
        for bag = 0, (NUM_BAG_SLOTS or 4) do
            for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
                local info = C_Container.GetContainerItemInfo(bag, slot)
                if info and IsLockbox(info.itemID) then n = n + (info.stackCount or 1) end
            end
        end
    end
    boxesInBags = n
    Refresh()
end)

ns.OnLoad(function(_, charDB)
    if charDB.ledgerShown then C_Timer.After(1, function() ns.ToggleLedger(true) end) end
end)

-- === COMMANDS =================================================================

ns.Command("ledger", function(rest)
    local sub = string.lower(rest or "")
    if sub == "reset" then
        ns.ResetLedgerSession()
    elseif sub == "reset all" then
        local l = ns.charDB.ledger
        l.pick, l.box = NewBucket("pick"), NewBucket("box")
        ns.ResetLedgerSession()
        Print("All-time ledger totals for this character cleared.")
    else
        ns.ToggleLedger()
    end
end, "Shadow Ledger: pickpocket & lockbox gold (reset, reset all)", 55)

-- Only rogues pick pockets and locks: other classes don't get the ledger's command.
ns.OnLoad(function() if not ns.IsClass("ROGUE") then ns.commands.ledger = nil end end)
end)
