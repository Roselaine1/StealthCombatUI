-- StealthCombatUI — Auction
-- A built-in auction house scanner. When you open the auction house it takes a snapshot
-- of every listing (the game allows one full snapshot per 15 minutes, account-wide), works
-- out the cheapest price per item, and keeps a week of daily prices. Everything else in
-- the addon asks ns.ItemValue(itemID) what something is worth.
--
-- WoW: Forever uses the modern auction house (C_AuctionHouse), like retail: there is one
-- market per faction and ruleset, so prices are kept per market.

local _, ns = ...
ns.Define("Auction", function() -- runs only while this module is on (see Core.lua, MODULES)
local Print, Money = ns.Print, ns.Money

local SCAN_COOLDOWN = 15 * 60  -- seconds between full scans (server rule)
local PER_FRAME = 2500         -- listings processed per frame, so the game doesn't freeze
local HISTORY_DAYS = 7         -- daily prices kept per item
local WAIT_LIMIT = 45          -- seconds to wait for the snapshot before giving up

local function Today() return math.floor(time() / 86400) end

-- Which market this character trades in.
local function MarketKey()
    local realm = GetRealmName and GetRealmName() or ""
    return realm .. "-" .. (UnitFactionGroup("player") or "Neutral")
end

local function MarketPrices()
    local all = ns.db.auction.prices
    local key = MarketKey()
    all[key] = all[key] or {}
    return all[key]
end

-- === PRICES ===================================================================

-- The typical price: the middle of the last week's daily lowest prices. One odd day
-- (someone listing a single cheap one, or a sold-out day) doesn't throw it off.
local function Median(hist)
    local list = {}
    for _, entry in ipairs(hist) do list[#list + 1] = entry[2] end
    table.sort(list)
    local n = #list
    if n == 0 then return nil end
    if n % 2 == 1 then return list[(n + 1) / 2] end
    return math.floor((list[n / 2] + list[n / 2 + 1]) / 2)
end

-- === ARTISAN LEDGER ===========================================================
-- When Artisan Ledger is installed it is the one auction scanner: the game allows a single full
-- scan per 15 minutes per account, so two addons scanning would fight over it. StealthCombatUI
-- then skips its own scan, Scan button and tooltip line, and asks Artisan Ledger for prices.
-- Without it, everything below works on its own as before.
local function AL()
    local api = ArtisanLedgerAPI
    if type(api) == "table" and (api.version or 0) >= 1 then return api end
end
ns.ArtisanLedger = AL

-- With Artisan Ledger doing the scanning, our own prices are never read or updated: drop the
-- copy left from before (a week of daily prices for every item: most of this addon's saved file).
ns.On("PLAYER_LOGIN", function()
    if AL() and ns.db and ns.db.auction and next(ns.db.auction.prices or {}) then
        ns.db.auction.prices = {}
    end
end)

-- Auction value of one item, plus how many days old the newest price is.
function ns.AuctionPrice(itemID)
    if not itemID then return nil end
    local al = AL()
    if al then
        local unit, _, seen = al.GetAuctionPrice(itemID)
        if unit and unit > 0 then return unit, seen and math.max(0, Today() - math.floor(seen / 86400)) or 0 end
        return nil
    end
    if not ns.db then return nil end
    local rec = MarketPrices()[itemID]
    if not rec or not rec.h then return nil end
    return Median(rec.h), Today() - (rec.d or Today()), rec.m
end

local function VendorPrice(itemID)
    if not (C_Item and C_Item.GetItemInfo) then return 0 end
    local sell = select(11, C_Item.GetItemInfo(itemID))
    return sell or 0
end

-- What one of this item is worth: the auction price if we've seen it, else the vendor price.
function ns.ItemValue(itemID)
    local al = AL()
    if al then
        -- Artisan Ledger's best way to cash it in: auction (after the cut), vendor or disenchant.
        local value, way = al.GetValue(itemID, 1)
        if value then return value, (way == "ah" and "auction") or (way == "de" and "disenchant") or "vendor" end
        return VendorPrice(itemID), "vendor"
    end
    local price = ns.AuctionPrice(itemID)
    if price and price > 0 then return price, "auction" end
    return VendorPrice(itemID), "vendor"
end

-- === SCANNING =================================================================

local scan = { state = "idle" } -- idle, waiting, reading
local worker = CreateFrame("Frame")
worker:Hide()

local function Finish(lowest, listings)
    local prices, today, items = MarketPrices(), Today(), 0
    for itemID, price in pairs(lowest) do
        local rec = prices[itemID] or { h = {} }
        rec.m, rec.d = price, today
        local last = rec.h[#rec.h]
        if last and last[1] == today then
            last[2] = price -- newest scan of the day wins
        else
            table.insert(rec.h, { today, price })
            while #rec.h > HISTORY_DAYS do table.remove(rec.h, 1) end
        end
        prices[itemID] = rec
        items = items + 1
    end
    ns.db.auction.lastComplete = time()
    if listings == 0 then
        Print("The auction house sent an empty snapshot, so no prices were saved. Try again in 15 minutes.")
    else
        Print(("Auction scan done: %d listings, %d items priced."):format(listings, items))
    end
    if ns.OnPricesUpdated then ns.OnPricesUpdated() end
end

local function Stop(reason)
    scan.state = "idle"
    worker:Hide()
    if reason then Print(reason) end
end

worker:SetScript("OnUpdate", function(_, elapsed)
    if scan.state == "waiting" then
        scan.waited = scan.waited + elapsed
        if scan.waited > WAIT_LIMIT then
            -- The game ignored the request, most likely because another auction addon (or an
            -- earlier scan) used the 15-minute allowance. We never got a scan, so don't hold
            -- our own lock: you can try again whenever you like.
            ns.db.auction.lastScan = scan.previousRequest or 0
            Stop("The auction house didn't answer the scan request (another auction addon may have used the "
                .. "15-minute full-scan allowance). No prices saved; try Scan the auction house now (Auction prices settings) later.")
        end
        return
    end
    if scan.state ~= "reading" then return end

    local info = C_AuctionHouse.GetReplicateItemInfo
    local last = math.min(scan.index + PER_FRAME, scan.total) - 1
    for i = scan.index, last do
        -- Returns: name, texture, count, quality, usable, level, levelType, minBid, minIncrement,
        -- buyoutPrice, bidAmount, highBidder, bidderFullName, owner, ownerFullName, saleStatus, itemID
        local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = info(i)
        if itemID and buyout and buyout > 0 and count and count > 0 then
            local unit = math.floor(buyout / count)
            local best = scan.lowest[itemID]
            if not best or unit < best then scan.lowest[itemID] = unit end
        end
    end
    scan.index = last + 1
    if scan.index >= scan.total then
        local lowest, total = scan.lowest, scan.total
        Stop()
        Finish(lowest, total)
    end
end)

local function StartScan(manual)
    if not (C_AuctionHouse and C_AuctionHouse.ReplicateItems) then
        Print("This client has no full auction scan.") return
    end
    if scan.state ~= "idle" then return end
    local wait = SCAN_COOLDOWN - (time() - (ns.db.auction.lastScan or 0))
    if wait > 0 then
        if manual then
            Print(("Next full scan possible in %d min (the game allows one every 15 minutes)."):format(math.ceil(wait / 60)))
            print("  " .. ns.AuctionStatus())
        end
        return
    end
    scan.previousRequest = ns.db.auction.lastScan
    ns.db.auction.lastScan = time()
    scan.state, scan.waited = "waiting", 0
    worker:Show()
    local ok = pcall(C_AuctionHouse.ReplicateItems)
    if not ok then Stop("The auction house refused the scan request.") return end
    Print("Scanning the auction house...")
end

-- The snapshot is ready. (This event also fires later as item details load; only the first counts.)
ns.On("REPLICATE_ITEM_LIST_UPDATE", function()
    if scan.state ~= "waiting" then return end
    scan.state, scan.index, scan.lowest = "reading", 0, {}
    scan.total = C_AuctionHouse.GetNumReplicateItems() or 0
end)

-- Blizzard's Sell tab can trip over its own errors when a full scan is using the auction
-- house's request allowance at the same moment (seen in Forever as Lua errors in
-- AuctionHouseSellFrame). So the automatic scan only runs while you're browsing, never while
-- a Sell tab is open, and waits for you to go back to browsing if needed.
local function Selling()
    local f = AuctionHouseFrame
    if not f then return false end
    for _, name in ipairs({ "ItemSellFrame", "CommoditiesSellFrame" }) do
        local frame = f[name]
        if type(frame) == "table" and frame.IsShown and frame:IsShown() then return true end
    end
    return false
end

local autoWatch
local function StopWatching() if autoWatch then autoWatch:Cancel(); autoWatch = nil end end

local function TryAutoScan()
    if AL() then StopWatching() return end -- Artisan Ledger scans
    if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then StopWatching() return end
    if scan.state ~= "idle" or SCAN_COOLDOWN - (time() - (ns.db.auction.lastScan or 0)) > 0 then
        StopWatching() return
    end
    if Selling() then return end -- try again in a moment, once you're back to browsing
    StopWatching()
    StartScan(false)
end

-- A Scan button on the auction house window, for scanning exactly when you choose.
local scanButton
local function AddScanButton()
    if scanButton or not AuctionHouseFrame or AL() then return end
    scanButton = CreateFrame("Button", "SCUI_AHScanButton", AuctionHouseFrame, "UIPanelButtonTemplate")
    scanButton:SetSize(110, 22)
    scanButton:SetPoint("TOPRIGHT", AuctionHouseFrame, "TOPRIGHT", -60, -1)
    scanButton:SetText("Scan prices")
    scanButton:SetScript("OnClick", function()
        if Selling() then Print("Switch to the Browse tab first (scanning while selling upsets Blizzard's Sell tab).") return end
        StartScan(true)
    end)
    scanButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("StealthCombatUI price scan", 0.4, 0.8, 1)
        GameTooltip:AddLine(ns.AuctionStatus(), 1, 1, 1, true)
        local wait = SCAN_COOLDOWN - (time() - (ns.db.auction.lastScan or 0))
        GameTooltip:AddLine(wait > 0 and ("Next full scan in " .. math.ceil(wait / 60) .. " min") or "A full scan is available now", 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    scanButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

ns.On("AUCTION_HOUSE_SHOW", function()
    pcall(AddScanButton)
    if not ns.db.auction.autoScan then return end
    StopWatching()
    C_Timer.After(1, TryAutoScan)
    autoWatch = C_Timer.NewTicker(2, TryAutoScan)
end)

ns.On("AUCTION_HOUSE_CLOSED", function()
    StopWatching()
    if scan.state == "waiting" then
        ns.db.auction.lastScan = scan.previousRequest or 0 -- nothing arrived: no allowance used as far as we know
        Stop("Auction scan cancelled: the auction house was closed before it answered.")
    elseif scan.state == "reading" then
        Stop("Auction scan stopped: the auction house was closed while reading. No prices saved; "
            .. "the game allows the next full scan 15 minutes after this one started.")
    end
end)

-- One line describing what prices we actually have, for the ledger and /stealthui ah.
function ns.AuctionStatus()
    local al = AL()
    if al then
        local last = al.LastFullScan() or 0
        if last == 0 then return "Prices from Artisan Ledger: no full scan yet", 0 end
        local mins = math.floor((time() - last) / 60)
        local age = mins < 60 and (mins .. " min ago") or (mins < 2880 and (math.floor(mins / 60) .. "h ago")
            or (math.floor(mins / 1440) .. " days ago"))
        return "Prices from Artisan Ledger (last full scan " .. age .. ")", 1
    end
    local n = 0
    for _ in pairs(MarketPrices()) do n = n + 1 end
    local done = ns.db.auction.lastComplete or 0
    if n == 0 or done == 0 then
        if scan.state ~= "idle" then return "Auction scan in progress...", 0 end
        return "No auction prices yet: open the auction house to scan", 0
    end
    local mins = math.floor((time() - done) / 60)
    local age = mins < 60 and (mins .. " min ago") or (mins < 2880 and (math.floor(mins / 60) .. "h ago")
        or (math.floor(mins / 1440) .. " days ago"))
    return ("Auction prices for %d items (scanned %s)"):format(n, age), n
end

-- === TOOLTIPS =================================================================

local function AddPriceLines(tooltip, itemID)
    if not (ns.db and ns.db.auction.tooltip and itemID) or ns.IsSecret(itemID) then return end
    if AL() then return end -- Artisan Ledger already shows its prices
    local price, age = ns.AuctionPrice(itemID)
    if not price then return end
    local when = age == 0 and "today" or (age == 1 and "1 day ago" or (age .. " days ago"))
    tooltip:AddDoubleLine("|cff66ccffAuction|r", Money(price) .. " |cff888888(" .. when .. ")|r", 1, 1, 1, 1, 1, 1)
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        pcall(AddPriceLines, tooltip, data and data.id)
    end)
end

-- === COMMANDS =================================================================

ns.Command("ah", function(rest)
    local sub = string.lower(rest or "")
    local a = ns.db.auction
    local al = AL()
    if al and (sub == "scan" or sub == "auto" or sub == "tooltip") then
        if sub == "scan" then
            local ok, why = al.CanFullScan()
            if ok then al.StartFullScan() else Print(why or "Artisan Ledger can't scan right now.") end
        else
            Print("Artisan Ledger handles auction prices now; change this in its options.")
        end
        return
    end
    if sub == "scan" then
        if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then Print("Open the auction house first.") return end
        if Selling() then Print("Switch to the Browse tab first (scanning while selling upsets Blizzard's Sell tab).") return end
        StartScan(true)
    elseif sub == "auto" then
        a.autoScan = not a.autoScan
        Print("Scan automatically when the auction house opens: " .. ns.OnOff(a.autoScan) .. ".")
    elseif sub == "tooltip" then
        a.tooltip = not a.tooltip
        Print("Auction prices in tooltips: " .. ns.OnOff(a.tooltip) .. ".")
    else
        Print(ns.AuctionStatus() .. " — market: " .. MarketKey() .. ".")
        local wait = SCAN_COOLDOWN - (time() - (a.lastScan or 0))
        if scan.state ~= "idle" then
            print("  A scan is running now.")
        elseif wait > 0 then
            print(("  Next full scan possible in %d min."):format(math.ceil(wait / 60)))
        else
            print("  A full scan is available now.")
        end
        ns.Help("  |cffffd100/stealthui ah scan|r — scan now (at the auction house)")
        ns.Help("  |cffffd100/stealthui ah auto|r — scan when the auction house opens: " .. ns.OnOff(a.autoScan))
        ns.Help("  |cffffd100/stealthui ah tooltip|r — prices in item tooltips: " .. ns.OnOff(a.tooltip))
    end
end, "Auction house prices (scan, auto, tooltip)", 60)
end)
