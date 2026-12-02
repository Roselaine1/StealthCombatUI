-- StealthCombatUI — Loot toasts
-- Loot and coins pop up briefly beside your character and drift away, instead of
-- piling up in chat. Pickpocket and lockbox loot is tagged so you can see where it came from.

local _, ns = ...
ns.Define("Toasts", function() -- runs only while this module is on (see Core.lua, MODULES)

local MAX_TOASTS, LIFE, RISE = 6, 3.2, 34

local anchor = CreateFrame("Frame", "SCUI_Toasts", UIParent)
anchor:SetSize(10, 10)
anchor:SetPoint("CENTER", UIParent, "CENTER", 120, -60)
anchor:SetFrameStrata("HIGH")
ns.Scalable(anchor, "toasts")

local active, pool = {}, {}

local function GetToast()
    local t = table.remove(pool)
    if t then return t end
    t = CreateFrame("Frame", nil, anchor)
    t:SetSize(240, 18)
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetSize(16, 16)
    t.icon:SetPoint("LEFT")
    t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    t.text = t:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t.text:SetPoint("LEFT", t.icon, "RIGHT", 5, 0)
    t.text:SetJustifyH("LEFT")
    t.text:SetShadowOffset(1, -1)
    return t
end

local Animate -- below

function ns.Toast(text, icon)
    if not (ns.db and ns.db.toasts.enabled) then return end
    if #active >= MAX_TOASTS then
        local oldest = table.remove(active, 1)
        oldest:Hide()
        table.insert(pool, oldest)
    end
    local t = GetToast()
    t.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_Coin_01")
    t.text:SetText(text)
    t.age = 0
    t:SetAlpha(0)
    t:Show()
    table.insert(active, t)
    anchor:SetScript("OnUpdate", Animate) -- runs only while there are toasts to move
end

Animate = function(_, elapsed)
    for i = #active, 1, -1 do
        local t = active[i]
        t.age = t.age + elapsed
        if t.age >= LIFE then
            t:Hide()
            table.remove(active, i)
            table.insert(pool, t)
        end
    end
    -- Newest at the bottom; each toast rises as it ages and fades at the end.
    for i, t in ipairs(active) do
        local p = t.age / LIFE
        t:SetPoint("LEFT", anchor, "LEFT", 0, (#active - i) * 19 + p * RISE)
        t:SetAlpha(p < 0.1 and p / 0.1 or (p > 0.7 and (1 - p) / 0.3 or 1))
    end
    if #active == 0 then anchor:SetScript("OnUpdate", nil) end
end

local function Tag()
    return ns.lootKind and (" |cff8c8c8c· " .. ns.lootKind .. "|r") or ""
end

-- === COINS ====================================================================
-- Any coin gain away from vendors, mail, trade and the auction house.

local lastMoney
local busyFrames = { "MerchantFrame", "MailFrame", "TradeFrame", "AuctionHouseFrame", "GuildBankFrame" }

ns.On("PLAYER_ENTERING_WORLD", function() lastMoney = GetMoney() end)
ns.On("PLAYER_MONEY", function()
    local now = GetMoney()
    local gained = now - (lastMoney or now)
    lastMoney = now
    if gained <= 0 then return end
    for _, name in ipairs(busyFrames) do
        if _G[name] and _G[name]:IsShown() then return end
    end
    ns.Toast("+" .. ns.Money(gained) .. Tag(), "Interface\\Icons\\INV_Misc_Coin_01")
end)

-- === ITEMS ====================================================================
-- Read the game's own "You receive loot" lines (so quest rewards and the like show too),
-- show them as toasts, and keep them out of chat if you like.

local function ToPattern(fmt)
    if type(fmt) ~= "string" then return nil end
    fmt = fmt:gsub("%%%d%$", "%%")                       -- positional %1$s -> %s
    fmt = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")  -- escape magic characters
    fmt = fmt:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    return "^" .. fmt .. "$"
end

-- Multiple-item forms first, since the single forms would also match them.
local LOOT_PATTERNS = {}
for _, name in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE",
    "LOOT_ITEM_CREATED_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_CREATED_SELF" }) do
    local p = ToPattern(_G[name])
    if p then table.insert(LOOT_PATTERNS, p) end
end

local lastLine

local function MatchLoot(msg)
    for _, pattern in ipairs(LOOT_PATTERNS) do
        local link, qty = msg:match(pattern)
        if link then return link, tonumber(qty) or 1 end
    end
end

local function LootFilter(_, _, msg, ...)
    if not (ns.db and ns.db.toasts.enabled) or not ns.Plain(msg) then return false end
    local link, qty = MatchLoot(msg)
    if not link then return false end
    local lineID = select(10, ...)
    if lineID == nil or lineID ~= lastLine then -- the filter runs once per chat window; toast once
        lastLine = lineID
        local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(ns.ItemIDFromLink(link) or 0)
        ns.Toast(link .. (qty > 1 and (" ×" .. qty) or "") .. Tag(), icon)
    end
    return ns.db.toasts.quietChat
end

local function MoneyFilter()
    return ns.db and ns.db.toasts.enabled and ns.db.toasts.quietChat or false
end

local addFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
if addFilter then
    addFilter("CHAT_MSG_LOOT", LootFilter)
    addFilter("CHAT_MSG_MONEY", MoneyFilter)
end

ns.Command("toasts", function(rest)
    local t = ns.db.toasts
    if string.lower(rest or "") == "chat" then
        t.quietChat = not t.quietChat
        ns.Print("Keep loot lines out of chat: " .. ns.OnOff(t.quietChat) .. ".")
    else
        t.enabled = not t.enabled
        ns.Print("Loot pop-ups by your character: " .. ns.OnOff(t.enabled) .. ".")
    end
end, "Loot pop-ups on/off (chat: keep loot lines out of chat)", 45)
end)
