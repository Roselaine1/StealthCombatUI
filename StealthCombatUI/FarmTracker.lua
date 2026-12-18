-- StealthCombatUI — Farming tracker
-- A small panel for any grind: it times your session and shows, per hour,
--   * the gold you looted plus what your loot is worth (Artisan Ledger's best price when it's
--     installed: auction after the cut, vendor or disenchant)
--   * each item you track: how many you looted, per hour, and time left to a goal
--   * each reputation you track: rep per hour and time to the next standing or Exalted; with a
--     cloth turn-in (e.g. 20 Runecloth = 50 Stormwind rep) it also works out how many turn-ins
--     and items that is, minus what you already have
--   * XP per hour and time to your next level
--
-- Add things: drop an item on the panel (or Shift-click one while it's open), "+ Rep" adds the
-- reputation you're watching, "+ XP" adds experience. Right-click a line to remove it.
-- Ctrl-click an item line to start Artisan Ledger's farm route for it.
-- /stealthui farm opens it; /stealthui farm turnin [item] 20 50 sets a turn-in.

local _, ns = ...
ns.Define("FarmTracker", function() -- runs only while this module is on (see Core.lua, MODULES)

local EXALTED = 42000 -- reputation totals run from -42000 (Hated) to 42999 (Exalted)
local STANDINGS = { { -42000, "Hated" }, { -6000, "Hostile" }, { -3000, "Unfriendly" }, { 0, "Neutral" },
    { 3000, "Friendly" }, { 9000, "Honored" }, { 21000, "Revered" }, { 42000, "Exalted" } }
local CAPITALS = { [72] = true, [47] = true, [69] = true, [54] = true, [76] = true, [81] = true, [68] = true, [530] = true }
local RUNECLOTH = 14047
local GRAY, GOLD, GREEN = "|cff8c8c8c", "|cffffd27a", "|cff66ff66"

local function M(copper) return ns.Money(math.floor((copper or 0) + 0.5)) end
local function F() return ns.charDB.farm end
local function S() return F().session end

local function Name(itemID)
    local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(itemID)
    return type(name) == "string" and name or ("item " .. itemID)
end
local function Icon(itemID)
    return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID) or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function HaveAll(itemID) -- bags and bank
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(itemID, true) or 0 end
    return GetItemCount and GetItemCount(itemID, true) or 0
end
local function Comma(n)
    local s = tostring(math.floor(n + 0.5))
    while true do
        local k
        s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end
local function Duration(secs)
    if not secs or secs ~= secs or secs == math.huge then return "—" end
    secs = math.max(0, math.floor(secs))
    local h, m = math.floor(secs / 3600), math.floor(secs % 3600 / 60)
    if h >= 48 then return ("%dd %dh"):format(math.floor(h / 24), h % 24) end
    if h > 0 then return ("%dh %02dm"):format(h, m) end
    return ("%dm"):format(m)
end

-- === SESSION ==================================================================

local function Elapsed()
    local s = S()
    if not s.start then return 0 end
    local t = s.banked or 0
    if not s.paused then t = t + (time() - s.start) end
    return math.max(t, 1)
end
local function PerHour(n) return n * 3600 / Elapsed() end

local function Reset()
    local f = F()
    f.session = { start = time(), banked = 0, items = {}, money = 0, xp = 0, rep = {} }
end

local function Running() local s = S() return s.start and not s.paused end

-- === REPUTATION ===============================================================

local function Faction(id)
    if C_Reputation and C_Reputation.GetFactionDataByID then
        local d = C_Reputation.GetFactionDataByID(id)
        if d and d.name then
            -- currentStanding is the total (e.g. 21520 = 520 into Revered) on this client
            return d.name, d.currentStanding
        end
    end
    if GetFactionInfoByID then
        local name, _, _, _, _, value = GetFactionInfoByID(id)
        if name then return name, value end
    end
end

local function WatchedFaction()
    if C_Reputation and C_Reputation.GetWatchedFactionData then
        local d = C_Reputation.GetWatchedFactionData()
        if d and d.factionID and d.factionID > 0 then return d.factionID end
    end
    if GetWatchedFactionInfo then
        local _, _, _, _, _, id = GetWatchedFactionInfo()
        if id and id > 0 then return id end
    end
end

local function Standing(value)
    for i = #STANDINGS, 1, -1 do
        if value >= STANDINGS[i][1] then
            local nextAt = STANDINGS[i + 1] and STANDINGS[i + 1][1]
            return STANDINGS[i][2], value - STANDINGS[i][1], nextAt and (nextAt - STANDINGS[i][1]), nextAt, STANDINGS[i + 1] and STANDINGS[i + 1][2]
        end
    end
end

local lastRep = {}
local function ReadReps()
    for _, t in ipairs(F().targets) do
        if t.type == "rep" then
            local _, value = Faction(t.id)
            if type(value) == "number" and not ns.IsSecret(value) then
                local before = lastRep[t.id]
                if before and value > before and Running() then
                    S().rep[t.id] = (S().rep[t.id] or 0) + (value - before)
                end
                lastRep[t.id] = value
            end
        end
    end
end

-- === COUNTING =================================================================

local function ToPattern(fmt)
    if type(fmt) ~= "string" then return nil end
    fmt = fmt:gsub("%%%d%$", "%%"):gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    return "^" .. fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "$"
end
-- Only real loot (corpses, gathering, chests); not purchases, mail or trades.
local PATTERNS = {}
for _, key in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF" }) do
    local p = ToPattern(_G[key])
    if p then table.insert(PATTERNS, p) end
end

ns.On("CHAT_MSG_LOOT", function(_, msg)
    if not (ns.charDB and Running()) or not ns.Plain(msg) then return end
    for _, p in ipairs(PATTERNS) do
        local link, qty = msg:match(p)
        if link then
            local id = ns.ItemIDFromLink(link)
            if id then S().items[id] = (S().items[id] or 0) + (tonumber(qty) or 1) end
            break
        end
    end
    ns.RefreshFarm()
end)

-- Money looted: what the purse gained while a loot window was open.
local looting, purse = false, nil
ns.On("LOOT_OPENED", function() looting = true; purse = GetMoney() end)
ns.On("LOOT_CLOSED", function() C_Timer.After(0.5, function() looting = false end) end)
ns.On("PLAYER_MONEY", function()
    local now = GetMoney()
    if looting and purse and now > purse and ns.charDB and Running() then
        S().money = S().money + (now - purse)
        ns.RefreshFarm()
    end
    purse = now
end)

local lastXP, lastMax
ns.On("PLAYER_XP_UPDATE", function()
    local xp, max = UnitXP("player"), UnitXPMax("player")
    if ns.IsSecret(xp) or ns.IsSecret(max) then return end
    if lastXP and ns.charDB and Running() then
        local gained = xp - lastXP
        if gained < 0 and lastMax then gained = (lastMax - lastXP) + xp end -- levelled up
        if gained > 0 then S().xp = S().xp + gained end
    end
    lastXP, lastMax = xp, max
    ns.RefreshFarm()
end)

ns.On("UPDATE_FACTION", function() if ns.charDB then ReadReps(); ns.RefreshFarm() end end)
ns.On("PLAYER_ENTERING_WORLD", function()
    lastXP, lastMax = UnitXP("player"), UnitXPMax("player")
    purse = GetMoney()
    if ns.charDB then ReadReps() end
end)

-- What the session's loot is worth.
local function LootValue()
    local total = 0
    for id, n in pairs(S().items) do total = total + n * (ns.ItemValue and ns.ItemValue(id) or 0) end
    return total
end

-- === LINES ====================================================================

-- Each line: { text, icon, target index (for right-click), tip = {...}, itemID }
local function Lines()
    local s, out = S(), {}
    local items = LootValue()
    table.insert(out, { icon = "Interface\\Icons\\INV_Misc_Coin_02",
        text = ("%s%s|r looted %s· %s/h|r"):format(GOLD, M(s.money + items), GRAY, M(PerHour(s.money + items))),
        tip = { "Gold looted: " .. M(s.money), "Items looted, valued: " .. M(items),
            ns.ArtisanLedger and ns.ArtisanLedger() and "Items are valued at Artisan Ledger's best price." or "Items are valued at auction (or vendor) price." } })

    for i, t in ipairs(F().targets) do
        if t.type == "item" then
            local got = s.items[t.id] or 0
            local rate = PerHour(got)
            local text = ("%s  +%s %s(%s/h)|r"):format(Name(t.id), Comma(got), GRAY, Comma(rate))
            local tip = { "Looted this session: " .. Comma(got), "Worth about " .. M(got * (ns.ItemValue and ns.ItemValue(t.id) or 0)) }
            if t.goal then
                local have = HaveAll(t.id)
                local left = math.max(0, t.goal - have)
                text = text .. (left == 0 and (GREEN .. "  done|r") or ("  %s%s/%s · %s|r"):format(GRAY, Comma(have), Comma(t.goal),
                    Duration(rate > 0 and left / rate * 3600 or math.huge)))
                table.insert(tip, ("Goal: %s (you have %s in bags and bank)"):format(Comma(t.goal), Comma(have)))
            end
            local al = ns.ArtisanLedger and ns.ArtisanLedger()
            if al and al.KnowsSpots and al.KnowsSpots(t.id) then table.insert(tip, "Ctrl-click: Artisan Ledger farm route") end
            table.insert(tip, "Click: set a goal")
            table.insert(out, { icon = Icon(t.id), text = text, tip = tip, target = i, itemID = t.id, kind = "item" })
        elseif t.type == "rep" then
            local name, value = Faction(t.id)
            if name and type(value) == "number" then
                local standing, into, size, nextAt, nextName = Standing(value)
                local goal = t.goal or EXALTED
                local gained = s.rep[t.id] or 0
                local rate = PerHour(gained)
                local left = math.max(0, goal - value)
                local text = ("%s  %s %s/%s %s(%s/h)|r"):format(name, standing, Comma(into), size and Comma(size) or "—", GRAY, Comma(rate))
                local sub -- turn-in maths on a second line
                local tip = { ("%s: %s, %s into it."):format(name, standing, Comma(into)),
                    ("Gained this session: %s (%s/h)"):format(Comma(gained), Comma(rate)) }
                if left == 0 then
                    text = text .. GREEN .. "  done|r"
                else
                    local goalName = (goal == EXALTED) and "Exalted" or (nextAt == goal and nextName) or Comma(goal)
                    table.insert(tip, ("%s rep to %s"):format(Comma(left), goalName))
                    local ti = t.turnin
                    if ti then
                        -- Turn-ins: how many, how many items, minus what you have, at your loot rate.
                        local turnins = math.ceil(left / ti.rep)
                        local need = turnins * ti.per
                        local have = HaveAll(ti.item)
                        local farm = math.max(0, need - have)
                        local itemRate = PerHour(s.items[ti.item] or 0)
                        sub = ("%s turn-ins · farm %s %s · %s"):format(Comma(turnins), Comma(farm), Name(ti.item),
                            farm == 0 and (GREEN .. "you have enough|r") or Duration(itemRate > 0 and farm / itemRate * 3600 or math.huge))
                        table.insert(tip, ("%s turn-ins of %d %s (%d rep each) = %s %s"):format(Comma(turnins), ti.per, Name(ti.item),
                            ti.rep, Comma(need), Name(ti.item)))
                        table.insert(tip, ("You have %s; %s left to farm (%s/h this session)"):format(Comma(have), Comma(farm), Comma(itemRate)))
                    else
                        text = text .. ("  %s%s|r"):format(GRAY, Duration(rate > 0 and left / rate * 3600 or math.huge))
                    end
                end
                table.insert(tip, "Click: set the turn-in · drop an item here: the item you hand in")
                table.insert(out, { icon = "Interface\\Icons\\Achievement_Reputation_01", text = text, tip = tip, target = i, kind = "rep" })
                if sub then
                    table.insert(out, { icon = Icon(t.turnin.item), text = GRAY .. sub .. "|r", tip = tip, target = i, itemID = t.turnin.item })
                end
            end
        elseif t.type == "xp" then
            local xp, max = UnitXP("player"), UnitXPMax("player")
            local rate = PerHour(s.xp)
            local left = (max or 0) - (xp or 0)
            table.insert(out, { icon = "Interface\\Icons\\XP_Icon", target = i,
                text = ("XP  +%s %s(%s/h) · level in %s|r"):format(Comma(s.xp), GRAY, Comma(rate), Duration(rate > 0 and left / rate * 3600 or math.huge)),
                tip = { ("%s XP to level %d"):format(Comma(left), (UnitLevel("player") or 0) + 1) } })
        end
    end

    -- best loot this session (that isn't tracked already)
    local tracked = {}
    for _, t in ipairs(F().targets) do if t.type == "item" then tracked[t.id] = true end end
    local best = {}
    for id, n in pairs(s.items) do
        if not tracked[id] then table.insert(best, { id = id, n = n, v = n * (ns.ItemValue and ns.ItemValue(id) or 0) }) end
    end
    table.sort(best, function(a, b) return a.v > b.v end)
    for i = 1, math.min(3, #best) do
        local b = best[i]
        table.insert(out, { icon = Icon(b.id), itemID = b.id, untracked = true,
            text = ("%s%s ×%s · %s|r"):format(GRAY, Name(b.id), Comma(b.n), M(b.v)),
            tip = { "Click: track it" } })
    end
    return out
end

-- === PANEL ====================================================================

local panel
local MAX_LINES = 12

local function AddTarget(t)
    for _, have in ipairs(F().targets) do
        if have.type == t.type and have.id == t.id then return have end
    end
    table.insert(F().targets, t)
    if t.type == "rep" then ReadReps() end
    if not S().start then Reset() end
    ns.RefreshFarm()
    return t
end

local function AddItem(itemID, goal)
    if not itemID then return end
    local t = AddTarget({ type = "item", id = itemID })
    if goal then t.goal = goal end
    ns.RefreshFarm()
end

local function AddRep(factionID)
    factionID = factionID or WatchedFaction()
    if not factionID then ns.Print("Pick a reputation to watch first (in the reputation window), then click + Rep.") return end
    local t = AddTarget({ type = "rep", id = factionID })
    -- Capital cities take cloth: default to Runecloth, 20 for 50 rep (change with /stealthui farm turnin).
    if t.turnin == nil and CAPITALS[factionID] then t.turnin = { item = RUNECLOTH, per = 20, rep = 50 } end
    ns.RefreshFarm()
end

-- A goal for an item, and the turn-in for a reputation, asked in a small box (no command to type).
local function AskGoal(t)
    if not t then return end
    ns.Ask(("How many %s do you want? (0 = no goal)"):format(Name(t.id)), function(text)
        local n = tonumber(text)
        if not n then return end
        t.goal = n > 0 and math.floor(n) or nil
        ns.RefreshFarm()
    end, t.goal or "")
end

local function AskTurnIn(t, itemID)
    if not t then return end
    local ti = type(t.turnin) == "table" and t.turnin or nil
    itemID = itemID or (ti and ti.item) or RUNECLOTH
    ns.Ask(("Turn-in with %s: items per turn-in, then rep per turn-in (\"off\" for none)"):format(Name(itemID)), function(text)
        if text:lower() == "off" then t.turnin = false ns.RefreshFarm() return end
        local per, rep = text:match("(%d+)%D+(%d+)")
        if not per then return end
        t.turnin = { item = itemID, per = tonumber(per), rep = tonumber(rep) }
        ns.RefreshFarm()
    end, ti and ("%d %d"):format(ti.per, ti.rep) or "20 50")
end

local function FromCursor()
    local kind, itemID = GetCursorInfo()
    if kind == "item" and itemID then ClearCursor(); AddItem(itemID) return true end
end

local function LineButton(i)
    local b = panel.lines[i]
    if b then return b end
    b = CreateFrame("Button", nil, panel)
    b:SetHeight(18)
    b:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -30 - (i - 1) * 19)
    b:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT")
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
    b.text:SetPoint("RIGHT")
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
        local line = self.line
        if not line then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if line.itemID then GameTooltip:SetItemByID(line.itemID) GameTooltip:AddLine(" ") end
        for _, t in ipairs(line.tip or {}) do GameTooltip:AddLine(t, 0.9, 0.9, 0.9, true) end
        if line.target then GameTooltip:AddLine("Right-click: stop tracking", 0.5, 0.5, 0.5) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnClick", function(self, mouse)
        local line = self.line
        if not line then return end
        if mouse == "RightButton" and line.target then
            table.remove(F().targets, line.target)
            ns.RefreshFarm()
        elseif line.untracked then
            AddItem(line.itemID)
        elseif IsControlKeyDown() and line.itemID then
            local al = ns.ArtisanLedger and ns.ArtisanLedger()
            if al and al.StartFarm then al.StartFarm(line.itemID) end
        elseif line.kind == "item" then
            AskGoal(F().targets[line.target])
        elseif line.kind == "rep" then
            AskTurnIn(F().targets[line.target])
        end
    end)
    b:SetScript("OnReceiveDrag", function(self)
        local line = self.line
        local t = line and line.kind == "rep" and F().targets[line.target]
        local kind, itemID = GetCursorInfo()
        if t and kind == "item" and itemID then -- an item dropped on a reputation: the one you hand in
            ClearCursor()
            AskTurnIn(t, itemID)
        else
            FromCursor()
        end
    end)
    panel.lines[i] = b
    return b
end

local function SmallButton(label, width, onClick, tip)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(width, 18)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(tip, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function Build()
    panel = CreateFrame("Frame", "SCUI_Farm", UIParent, "BackdropTemplate")
    panel:SetSize(360, 80)
    panel:SetFrameStrata("MEDIUM")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    if panel.SetBackdrop then
        panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        panel:SetBackdropColor(0.03, 0.04, 0.07, 0.82)
        panel:SetBackdropBorderColor(0.6, 0.5, 0.25, 0.8)
    end
    local p = ns.charDB.farmPoint
    panel:SetPoint(p[1], UIParent, p[1], p[2], p[3])
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.charDB.farmPoint = { point, x, y }
    end)
    ns.Scalable(panel, "farm", function(point, x, y) ns.charDB.farmPoint = { point, x, y } end)
    panel:SetScript("OnReceiveDrag", FromCursor)
    panel:SetScript("OnMouseUp", FromCursor)

    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    panel.title:SetPoint("TOPLEFT", 10, -9)
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", 1, 1)
    close:SetScript("OnClick", function() panel:Hide(); ns.charDB.farmShown = false end)
    panel.pause = SmallButton("Pause", 50, function()
        local s = S()
        if not s.start then Reset() return ns.RefreshFarm() end
        if s.paused then s.paused, s.start = false, time()
        else s.banked, s.paused = (s.banked or 0) + (time() - s.start), true end
        ns.RefreshFarm()
    end, "Pause or resume the clock (loot isn't counted while paused).")
    panel.pause:SetPoint("TOPRIGHT", -24, -6)
    panel.reset = SmallButton("Reset", 46, function() Reset(); ns.RefreshFarm() end, "Start a new session (keeps what you track).")
    panel.reset:SetPoint("RIGHT", panel.pause, "LEFT", -2, 0)
    panel.xp = SmallButton("+ XP", 40, function() AddTarget({ type = "xp", id = 0 }) end, "Track experience: per hour and time to your next level.")
    panel.xp:SetPoint("RIGHT", panel.reset, "LEFT", -2, 0)
    panel.rep = SmallButton("+ Rep", 44, function() AddRep() end, "Track the reputation you're watching (pick it in the reputation window).")
    panel.rep:SetPoint("RIGHT", panel.xp, "LEFT", -2, 0)

    panel.lines = {}
    panel.hint = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.hint:SetPoint("BOTTOMLEFT", 10, 7)
    panel.hint:SetText("Drop an item here to track it")
    panel:Hide()
end

function ns.RefreshFarm()
    if not (panel and panel:IsShown() and ns.charDB) then return end
    local s = S()
    panel.title:SetText(("Farming %s%s|r"):format(GRAY, s.start and (Duration(Elapsed()) .. (s.paused and " · paused" or "")) or ""))
    panel.pause:SetText(not s.start and "Start" or (s.paused and "Resume" or "Pause"))
    local lines = s.start and Lines() or {}
    local n = math.min(#lines, MAX_LINES)
    for i = 1, MAX_LINES do
        local line = lines[i]
        if line and i <= n then
            local b = LineButton(i)
            b.line = line
            b.icon:SetTexture(line.icon)
            b.text:SetText(line.text)
            b:Show()
        elseif panel.lines[i] then
            panel.lines[i]:Hide()
            panel.lines[i].line = nil
        end
    end
    panel:SetHeight(30 + math.max(n, 1) * 19 + 22)
end

function ns.ToggleFarm(show)
    if not panel then Build() end
    if show == nil then show = not panel:IsShown() end
    panel:SetShown(show)
    ns.charDB.farmShown = show
    if show then
        if not S().start then Reset() end
        ReadReps()
        ns.RefreshFarm()
    end
end

ns.OnLoad(function()
    -- The clock starts the first time you open the panel (or press Start), not at login.
    if not F().session then F().session = { banked = 0, items = {}, money = 0, xp = 0, rep = {} } end
    if ns.charDB.farmShown then C_Timer.After(1, function() ns.ToggleFarm(true) end) end
    C_Timer.NewTicker(1, function() if panel and panel:IsShown() then ns.RefreshFarm() end end)
end)
-- Artisan Ledger may load after us: hook up to its price updates once everything has loaded.
ns.On("PLAYER_LOGIN", function()
    local al = ns.ArtisanLedger and ns.ArtisanLedger()
    if al and al.OnPricesChanged then al.OnPricesChanged(function() ns.RefreshFarm() end) end
end)

if HandleModifiedItemClick then
    hooksecurefunc("HandleModifiedItemClick", function(link)
        if panel and panel:IsShown() and IsShiftKeyDown() and not (SCUI_Restock and SCUI_Restock:IsShown())
            and not (ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()) then
            AddItem(ns.ItemIDFromLink(link))
        end
    end)
end

-- === COMMAND ==================================================================

ns.Command("farm", function(rest)
    local args = rest or ""
    local cmd = (args:match("^(%S+)") or ""):lower()
    if cmd == "reset" then
        Reset(); ns.RefreshFarm(); ns.Print("New farming session.")
    elseif cmd == "add" then
        local id = ns.ItemIDFromLink(args)
        local goal = tonumber(args:match("|r%s*(%d+)%s*$"))
        if not id then ns.Print("Usage: /stealthui farm add [item] [goal]") return end
        AddItem(id, goal)
        ns.ToggleFarm(true)
    elseif cmd == "rep" then
        AddRep()
        ns.ToggleFarm(true)
    elseif cmd == "xp" then
        AddTarget({ type = "xp", id = 0 })
        ns.ToggleFarm(true)
    elseif cmd == "turnin" then
        -- /stealthui farm turnin [item] 20 50   (or "off"): for the reputations you track
        local reps = {}
        for _, t in ipairs(F().targets) do if t.type == "rep" then table.insert(reps, t) end end
        if #reps == 0 then ns.Print("Track a reputation first (+ Rep).") return end
        if args:lower():find("off") then
            for _, t in ipairs(reps) do t.turnin = false end
            ns.Print("Turn-ins off.")
        else
            local id = ns.ItemIDFromLink(args)
            local per, rep = args:match("(%d+)%s+(%d+)%s*$")
            per, rep = tonumber(per), tonumber(rep)
            if not (id and per and rep) then ns.Print("Usage: /stealthui farm turnin [item] <items per turn-in> <rep per turn-in>") return end
            for _, t in ipairs(reps) do t.turnin = { item = id, per = per, rep = rep } end
            ns.Print(("Turn-in: %d %s for %d rep."):format(per, Name(id), rep))
        end
        ns.RefreshFarm()
    elseif cmd == "goal" then
        local id = ns.ItemIDFromLink(args)
        local n = tonumber(args:match("|r%s*(%d+)%s*$"))
        for _, t in ipairs(F().targets) do if t.type == "item" and t.id == id then t.goal = (n and n > 0) and n or nil end end
        ns.RefreshFarm()
    else
        ns.ToggleFarm()
    end
end, "farming tracker (add [item] [goal], rep, xp, turnin, goal, reset)", 9)
end)
