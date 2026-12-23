-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- Vitals, status icons, cast gauge, party list, target window, compass and chat log.
-- Health is a "secret value" on this client: it can be shown, never read or compared.
local _, ns = ...
local RED, YELLOW, BLUE = { 1, .56, .56 }, { .98, .96, .60 }, { .50, .82, .98 }
local POWER = { [0] = YELLOW, [1] = { .95, .45, .38 }, [2] = { .95, .70, .42 }, [3] = YELLOW }
local PNAME = { [0] = "MP", [1] = "RP", [2] = "FP", [3] = "EP" }
local _, CLASS = UnitClass("player")
local function kindOf(u)
    local k = UnitPowerType(u)
    if issecretvalue and issecretvalue(k) then k = 0 end
    return POWER[k] and k or 0
end

---------------------------------------------------------------- top left: HP, MP, and combo points where TP was
local mine = ns.Window("HomePointVitals", UIParent, 128, 42)
ns.Root("vitals", mine, "HP and MP", "TOPLEFT", "TOPLEFT", 16, -50)
mine.rows = {}
for i, c in ipairs({ RED, YELLOW, BLUE }) do
    local y = -5 - (i - 1) * 11
    local r = { bar = ns.Bar(mine, 64, 6, unpack(c)) }
    r.bar:SetPoint("TOPLEFT", 24, y - 1)
    r.tag = ns.Text(mine, 10, "LEFT", "menu")
    r.tag:SetPoint("LEFT", r.bar, "LEFT", -19, 0)
    r.tag:SetTextColor(unpack(c))
    r.num = ns.Text(mine, 12, "RIGHT", "menu")
    r.num:SetPoint("RIGHT", mine, "TOPRIGHT", -3, y - 4)
    mine.rows[i] = r
end
mine.rows[1].tag:SetText("HP")
mine.rows[3].tag:SetText("CP")
local function vitals()
    local a, b, c = unpack(mine.rows)
    a.bar:SetMinMaxValues(0, UnitHealthMax("player"))
    a.bar:SetValue(UnitHealth("player"))
    a.num:SetFormattedText("%d", UnitHealth("player"))
    local k = kindOf("player")
    b.tag:SetText(PNAME[k])
    b.tag:SetTextColor(unpack(POWER[k]))
    b.bar:SetStatusBarColor(unpack(POWER[k]))
    b.bar:SetMinMaxValues(0, UnitPowerMax("player"))
    b.bar:SetValue(UnitPower("player"))
    b.num:SetFormattedText("%d", UnitPower("player"))
    local combo = CLASS == "ROGUE" or CLASS == "DRUID"
    c.bar:SetShown(combo)
    c.tag:SetShown(combo)
    c.num:SetShown(combo)
    mine:SetHeight(combo and 42 or 31)
    if combo then
        pcall(function()
            c.bar:SetMinMaxValues(0, 5)
            c.bar:SetValue(UnitPower("player", Enum.PowerType.ComboPoints))
            c.num:SetFormattedText("%d", UnitPower("player", Enum.PowerType.ComboPoints))
        end)
    end
end

---------------------------------------------------------------- status icons beside them
local status = CreateFrame("Frame", "HomePointStatus", UIParent)
status:SetSize(32 * 26, 40)
-- With pictures on, the macro bar is taller, so these sit just under it and never have to jump.
ns.Root("status", status, "Status icons", "TOPLEFT", "TOPLEFT", 148, -50, function(d) d[4] = ns.db.icons and -92 or -50 end)
local icons = {}
for i = 1, 32 do
    local a = CreateFrame("Frame", nil, status)
    a:SetSize(24, 24)
    a:SetPoint("TOPLEFT", (i - 1) % 32 * 26, 0)
    a.icon = a:CreateTexture(nil, "ARTWORK")
    a.icon:SetAllPoints()
    a.icon:SetTexCoord(.07, .93, .07, .93)
    a.time = ns.Text(a, 10, "CENTER", "menu")
    a.time:SetPoint("TOP", a, "BOTTOM", 0, 5)
    a:Hide()
    icons[i] = a
end
local function short(s)
    if s >= 3600 then return math.ceil(s / 3600) .. "h" elseif s >= 60 then return math.ceil(s / 60) .. "m" end
    return math.max(0, math.floor(s)) .. ""
end
local function statusIcons()
    local n = 0
    local function add(icon, left, bad)
        n = n + 1
        local a = icons[n]
        if not a then return end
        a.icon:SetTexture(icon)
        a.time:SetText(left and left > 0 and short(left) or "")
        a.time:SetTextColor(unpack(bad and RED or ns.INK))
        a:Show()
    end
    for _, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
        for i = 1, 24 do
            local ok, d = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, filter)
            if not ok or not d then break end
            local left                      -- hidden by the game during fights, so the icon stands alone then
            pcall(function() if d.expirationTime > 0 then left = d.expirationTime - GetTime() end end)
            add(d.icon, left, filter == "HARMFUL")
        end
    end
    pcall(function()                        -- poisons and other weapon coatings
        for _, slot in pairs(Enum.WeaponSlot) do
            for _, e in pairs(C_Item.GetWeaponEnchantInfo(slot)) do
                if e.hasEnchant then add(e.enchantIconID, (e.timeLeft or 0) / 1000) end
            end
        end
    end)
    for i = n + 1, #icons do icons[i]:Hide() end
end

---------------------------------------------------------------- cast gauge, upper left
local cast = ns.Window("HomePointCast", UIParent, 128, 28)
ns.Root("cast", cast, "Cast gauge", "TOPLEFT", "TOPLEFT", 16, -98)
cast.name = ns.Text(cast, 12)
cast.name:SetPoint("TOPLEFT", 5, -3)
cast.name:SetPoint("RIGHT", -4, 0)
cast.bar = ns.Bar(cast, 118, 5, unpack(BLUE))
cast.bar:SetPoint("BOTTOMLEFT", 5, 5)
cast:Hide()
local function castStart(u, channel)
    if u ~= "player" or not ns.live or not ns.Has("cast") then return end
    local ok = pcall(function()
        cast.name:SetText((channel and UnitChannelInfo or UnitCastingInfo)("player"))
        cast.bar:SetTimerDuration((channel and UnitChannelDuration or UnitCastingDuration)("player"))
    end)
    cast:SetShown(ok)
    -- If the game won't share the timing, Blizzard's own bar stays visible instead.
    if PlayerCastingBarFrame then PlayerCastingBarFrame:SetAlpha(ok and 0 or 1) end
end
ns.On("UNIT_SPELLCAST_START", function(u) castStart(u) end)
ns.On("UNIT_SPELLCAST_CHANNEL_START", function(u) castStart(u, true) end)
for _, e in ipairs({ "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTED" }) do
    ns.On(e, function(u) if u == "player" then cast:Hide() end end)
end

---------------------------------------------------------------- party list, bottom right, growing upward
local W, ROW = 160, 31
local UNITS = { "player", "party1", "party2", "party3", "party4", "pet" }
local party = ns.Window("HomePointParty", UIParent, W, ROW + 6, "Party")
ns.Root("party", party, "Party list", "BOTTOMRIGHT", "BOTTOMRIGHT", -15, 16)
local rows = {}
for i, unit in ipairs(UNITS) do
    local r = CreateFrame("Frame", nil, party)
    r:SetSize(W, ROW)
    r.unit = unit
    r.hp = ns.Bar(r, W - 38, 7, unpack(RED))
    r.hp:SetPoint("TOPLEFT", 26, -12)
    r.mp = ns.Bar(r, 72, 5, unpack(YELLOW))
    r.mp:SetPoint("TOPRIGHT", -8, -23)
    r.top = CreateFrame("Frame", nil, r)          -- text rides above both bars
    r.top:SetAllPoints()
    r.top:SetFrameLevel(r.hp:GetFrameLevel() + 2)
    r.name = ns.Text(r.top, 14)
    r.name:SetPoint("TOPLEFT", 9, -2)
    r.name:SetWidth(94)
    r.num = ns.Text(r.top, 13, "RIGHT")
    r.num:SetPoint("TOPRIGHT", -14, -4)
    r.pw = ns.Text(r.top, 11, "RIGHT")
    r.pw:SetPoint("TOPRIGHT", r.mp, "TOPLEFT", -6, 4)
    r.pw:SetTextColor(unpack(BLUE))
    r.mark = ns.Cursor(r.top)
    r.mark:SetPoint("RIGHT", r, "LEFT", 6, 2)
    r.mark:Hide()
    r.far = ns.Text(r.top, 10, "LEFT", "menu")      -- yards away, for people in your group
    r.far:SetPoint("TOPLEFT", 10, -18)
    r.lit = r:CreateTexture(nil, "BACKGROUND")
    r.lit:SetAllPoints()
    r.lit:SetColorTexture(1, .62, .26, .24)
    r.lit:Hide()
    rows[i] = r
end
function ns.PaintParty()
    local picking = ns.mode == "st"
    ns.partyTinted = picking
    for _, r in ipairs(rows) do
        if r:IsShown() then
            local yes = nil
            if picking then yes = ns.PendingReach(r.unit) end
            r.name:SetTextColor(unpack(yes == true and ns.GREEN or yes == false and ns.RED or ns.INK))
        end
    end
end
local function yards()
    for _, r in ipairs(rows) do
        r.far:SetText("")
        if r:IsShown() and r.unit ~= "player" and ns.Has("distance") then
            local lo, hi = ns.Distance(r.unit)
            if lo and lo == hi then
                r.far:SetFormattedText("%d", lo)
                r.far:SetTextColor(unpack(lo <= 40 and ns.GREEN or ns.RED))
            end
        end
    end
end
local function member(r)
    local u = r.unit
    r.hp:SetMinMaxValues(0, UnitHealthMax(u))
    r.hp:SetValue(UnitHealth(u))
    r.mp:SetMinMaxValues(0, UnitPowerMax(u))
    r.mp:SetValue(UnitPower(u))
    r.mp:SetStatusBarColor(unpack(POWER[kindOf(u)]))
    if UnitIsConnected(u) == false then r.num:SetText("Away")
    elseif UnitIsDeadOrGhost(u) then r.num:SetText("K.O.")
    else r.num:SetFormattedText("%d", UnitHealth(u)) end
    r.pw:SetFormattedText("%d", UnitPower(u))
end
local function layout()
    local n, raid = 0, IsInRaid()
    for i = #rows, 1, -1 do
        local r = rows[i]
        local on = UnitExists(r.unit) and not (raid and r.unit:find("party"))
        r:SetShown(on)
        if on then
            r:ClearAllPoints()
            r:SetPoint("BOTTOM", party, "BOTTOM", 0, 2 + n * ROW)
            r.name:SetText(UnitName(r.unit))
            member(r)
            n = n + 1
        end
    end
    party:SetHeight(n * ROW + 6)
    ns.Place()     -- the target window rides on top of the party list
end

---------------------------------------------------------------- target window, riding on the party list
local tgt = ns.Window("HomePointTarget", UIParent, 210, 36, "Target")
ns.Root("target", tgt, "Target", "BOTTOMRIGHT", "BOTTOMRIGHT", -15, 90, function(d) 
    local p = ns.Spot(ns.roots.party)
    d[3], d[4] = -15, 16
    if ns.Has("party") and p[1] == "BOTTOMRIGHT" then d[3], d[4] = p[3], p[4] + party:GetHeight() * ns.Size("party") + 14 end
end)
tgt.name = ns.Text(tgt, 15)
tgt.name:SetPoint("TOPLEFT", 8, -5)
tgt.name:SetPoint("RIGHT", -48, 0)
tgt.lvl = ns.Text(tgt, 12, "RIGHT", "menu")
tgt.lvl:SetPoint("TOPRIGHT", -8, -8)
tgt.hp = ns.Bar(tgt, 194, 6, unpack(RED))
tgt.hp:SetPoint("BOTTOMLEFT", 8, 6)
tgt.focus = ns.Text(tgt, 12, "RIGHT")
tgt.focus:SetPoint("BOTTOMRIGHT", tgt, "TOPRIGHT", -4, 88)
tgt.auras = {}
for i = 1, 8 do
    local a = CreateFrame("Frame", nil, tgt)
    a:SetSize(22, 22)
    a:SetPoint("BOTTOMLEFT", tgt, "TOPLEFT", (i - 1) * 24, 10)
    a.icon = a:CreateTexture(nil, "ARTWORK")
    a.icon:SetAllPoints()
    a.icon:SetTexCoord(.07, .93, .07, .93)
    a.cd = CreateFrame("Cooldown", nil, a, "CooldownFrameTemplate")
    a.cd:SetAllPoints()
    a.cd:SetReverse(true)
    tgt.auras[i] = a
end
tgt:Hide()
local function auras()
    for i, a in ipairs(tgt.auras) do
        a:Hide()
        pcall(function()      -- icons may be shown but not inspected during combat
            local d = C_UnitAuras.GetAuraDataByIndex("target", i, "HARMFUL|PLAYER")
            if d then
                a.icon:SetTexture(d.icon)
                a:Show()
                a.cd:Clear()
                a.cd:SetCooldownFromDurationObject(C_UnitAuras.GetAuraDuration("target", d.auraInstanceID))
            end
        end)
    end
end
local function health() tgt.hp:SetMinMaxValues(0, UnitHealthMax("target")) tgt.hp:SetValue(UnitHealth("target")) end
local function target()
    if not ns.live or not ns.Has("target") or not UnitExists("target") then return tgt:Hide() end
    tgt.name:SetText(UnitName("target"))
    local lv = UnitLevel("target")
    tgt.lvl:SetText(lv and lv > 0 and ("Lv." .. lv) or "Lv.??")
    local c = ns.INK
    if UnitIsDead("target") then c = ns.DIM
    elseif UnitIsPlayer("target") and not UnitCanAttack("player", "target") then c = { .66, .92, 1 }
    elseif UnitCanAttack("player", "target") then
        if UnitIsTapDenied("target") then c = { .82, .62, .94 }
        elseif UnitAffectingCombat("target") then c = { 1, .50, .50 }
        else c = { 1, .96, .62 } end
    else c = { .62, .96, .66 } end
    tgt.name:SetTextColor(unpack(c))
    if UnitExists("focus") then tgt.focus:SetFormattedText("Focus: %s", UnitName("focus")) else tgt.focus:SetText("") end
    health()
    auras()
    ns.MarkLock()
    tgt:Show()
end
function ns.MarkLock()
    tgt.label:SetText(ns.locked and "Locked on" or "Target")
    tgt:Light(ns.locked == true)
end
function ns.MarkSub(unit, chat)
    for _, r in ipairs(rows) do
        r.mark:SetShown(r.unit == unit)
        r.lit:SetShown(r.unit == unit)
    end
    if ns.log then ns.log:Light(chat) end
end

---------------------------------------------------------------- compass and clock, just above the log
local comp = ns.Window("HomePointCompass", UIParent, 176, 46)
ns.Root("compass", comp, "Compass", "BOTTOMLEFT", "BOTTOMLEFT", 16, 262, ns.AboveChat)
ns.compass = comp
local dial = comp:CreateTexture(nil, "ARTWORK")
dial:SetTexture(ns.PATH .. "Art\\dial.tga")
dial:SetSize(40, 40)
dial:SetPoint("LEFT", 4, 0)
local letters = {}
for i, t in ipairs({ "N", "W", "S", "E" }) do
    letters[i] = ns.Text(comp, 10, "CENTER", "menu")
    letters[i]:SetText(t)
    if i == 1 then letters[i]:SetTextColor(unpack(ns.HOT)) end
end
comp.time = ns.Text(comp, 15, "LEFT", "menu")
comp.time:SetPoint("TOPLEFT", 52, -6)
comp.zone = ns.Text(comp, 12)
comp.zone:SetPoint("BOTTOMLEFT", 52, 7)
comp.zone:SetPoint("RIGHT", -4, 0)
local function heading()
    local ok, a = pcall(GetPlayerFacing)
    if not ok or a == nil or (issecretvalue and issecretvalue(a)) then a = 0 end    -- hidden inside dungeons
    dial:SetRotation(-a)
    for i, l in ipairs(letters) do
        local at = math.pi / 2 + (i - 1) * math.pi / 2 - a
        l:SetPoint("CENTER", dial, "CENTER", math.cos(at) * 13, math.sin(at) * 13)
    end
end
local function clock()
    local h, m = GetGameTime()
    comp.time:SetFormattedText("%d:%02d", h, m)
    comp.zone:SetText(GetMinimapZoneText())
end

---------------------------------------------------------------- chat log: the left half of the bottom
local log = ns.Window("HomePointLog", UIParent, 520, 140, "Window 1")
ns.log = log
function ns.LogHeight() return ns.db.chatL * 16 + 12 end
local SIDE = { "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton" }
local BACKING = { "Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture", "BottomRightTexture",
    "LeftTexture", "RightTexture", "BottomTexture", "TopTexture" }
-- The game keeps fading its chat pieces back in, so they're put in a hidden frame instead. Turning HomePoint off reloads and returns them.
local attic = CreateFrame("Frame")
attic:Hide()
local homes, places = {}, {}
local function stow(f)
    if f and f:GetParent() ~= attic then
        homes[f] = f:GetParent()
        pcall(f.SetParent, f, attic)
    end
end
local function remember(f)       -- where Blizzard had it, for when HomePoint steps aside
    if places[f] then return end
    local p = { w = f:GetWidth(), h = f:GetHeight(), scale = f:GetScale() }
    for i = 1, f:GetNumPoints() do p[i] = { f:GetPoint(i) } end
    if f.GetFont then p.font = { f:GetFont() } end
    if f.GetSpacing then p.spacing = f:GetSpacing() end
    if f.GetClampRectInsets then p.clamp = { f:GetClampRectInsets() } end
    places[f] = p
end
local function putBack(f, sized)
    local p = f and places[f]
    if not p then return end
    places[f] = nil
    if p[1] then
        f:ClearAllPoints()
        for _, a in ipairs(p) do f:SetPoint(unpack(a)) end
    end
    if sized then f:SetSize(p.w, p.h) end
    f:SetScale(p.scale or 1)
    if p.font and p.font[1] then f:SetFont(unpack(p.font)) end
    if p.spacing then pcall(f.SetSpacing, f, p.spacing) end
    if p.clamp and p.clamp[1] then pcall(f.SetClampRectInsets, f, unpack(p.clamp)) end
end
function ns.GiveBack()          -- the chat and minimap as they were
    for f, home in pairs(homes) do pcall(f.SetParent, f, home) end
    wipe(homes)
    putBack(ChatFrame1, true)
    putBack(ChatFrame1EditBox)
    for i = 2, (NUM_CHAT_WINDOWS or 10) do
        local f = _G["ChatFrame" .. i]
        local p = f and places[f]
        if p then       -- docked windows follow the first, so only their letters were changed
            places[f] = nil
            if p.font and p.font[1] then f:SetFont(unpack(p.font)) end
            if p.spacing then pcall(f.SetSpacing, f, p.spacing) end
        end
    end
    putBack(MinimapCluster)
end
local tabs, busy = {}, false
local function quiet(tab)       -- tabs show when the mouse is on the chat log, or when one is flashing for you
    if not tab or tabs[tab] then return end
    tabs[tab] = true
    local function check(_, a)
        if busy or not (ns.live and ns.Has("log")) or a >= 1 or ChatFrame1:IsMouseOver(40, 0, 0, 0) then return end
        busy = true
        tab:SetAlpha(0)
        busy = false
    end
    hooksecurefunc(tab, "SetAlpha", check)
    check(tab, .5)
end
local ruler = log:CreateFontString(nil, "OVERLAY")
ruler:Hide()
local function spacing(size)        -- what it takes to make each line 16 high, whatever the font's own height is
    ruler:SetFont(ns.Font("text"), size, "OUTLINE")
    ruler:SetText("Ag")
    local one = ruler:GetStringHeight()
    ruler:SetText("Ag\nAg")
    local each = ruler:GetStringHeight() - one
    return math.max(0, size * 16 / 14 - (each > 0 and each or size))
end
local function chat(p)
    log:SetShown(ns.live and ns.Has("log"))
    if not (ns.live and ns.Has("log") and ChatFrame1) then return end
    local z = ns.Size("log")
    local k = ns.Unit() * z
    remember(ChatFrame1)
    if ChatFrame1EditBox then remember(ChatFrame1EditBox) end
    local w = math.min(ns.db.chatW, (ns.ScreenWidth() - 32) / z)
    log:SetScale(k)
    log:SetSize(w, ns.LogHeight())
    log:ClearAllPoints()
    log:SetPoint(p[1], UIParent, p[2], p[3] / z, p[4] / z)
    pcall(ChatFrame1.SetClampRectInsets, ChatFrame1, 0, 0, 0, 0)
    ChatFrame1:ClearAllPoints()
    ChatFrame1:SetPoint("BOTTOMLEFT", log, "BOTTOMLEFT", 5, 4)
    ChatFrame1:SetSize((w - 12) * k, (ns.db.chatL * 16 - 3) * k)       -- a touch short, so no slice of another line shows
    local gap = spacing(14 * k)
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local f = _G["ChatFrame" .. i]
        if f and (i == 1 or f.isDocked) then
            remember(f)
            f:SetFont(ns.Font("text"), 14 * k, "OUTLINE")
            pcall(f.SetSpacing, f, gap)
            for _, t in ipairs(BACKING) do stow(_G["ChatFrame" .. i .. t]) end
            stow(f.ScrollBar)
            stow(f.ScrollToBottomButton)
            stow(f.buttonFrame)
            quiet(_G["ChatFrame" .. i .. "Tab"])
        end
    end
    if ChatFrame1EditBox then
        ChatFrame1EditBox:ClearAllPoints()
        ChatFrame1EditBox:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", 0, 10 * k)
        ChatFrame1EditBox:SetPoint("BOTTOMRIGHT", ChatFrame1, "TOPRIGHT", 0, 10 * k)
    end
    for _, n in ipairs(SIDE) do stow(_G[n]) end
end
ns.Root("log", log, "Chat log", "BOTTOMLEFT", "BOTTOMLEFT", 16, 18, nil, { place = chat, stretch = true })
log:SetFrameStrata("BACKGROUND")

---------------------------------------------------------------- Blizzard's minimap, wherever you want it
local function map(p)
    if not (ns.live and ns.Has("map") and MinimapCluster) then return end
    ns.Safe("map", function()
        local z = ns.Size("map")
        remember(MinimapCluster)
        MinimapCluster:SetScale(z)
        MinimapCluster:ClearAllPoints()
        MinimapCluster:SetPoint(p[1], UIParent, p[2], p[3] * ns.Unit() / z, p[4] * ns.Unit() / z)
    end)
end
ns.Root("map", nil, "Minimap", "TOPRIGHT", "TOPRIGHT", -8, -50, nil, { place = map })
ns.roots.map.frame = MinimapCluster or Minimap
-- The main menu drops below the minimap when the map is in its corner.
function ns.UnderMap(d)
    d[4] = -96
    if ns.Has("map") and MinimapCluster then
        local p = ns.Spot(ns.roots.map)
        if p[1] == "TOPRIGHT" and p[3] > -300 and p[4] > -250 then
            d[4] = p[4] - MinimapCluster:GetHeight() * ns.Size("map") / ns.Unit() - 8
        end
    end
end

function ns.NameLog()
    local f = SELECTED_DOCK_FRAME
    log.label:SetText(f and f.name and f.name ~= "" and f.name or "Window 1")
end
ns.On("EDIT_MODE_LAYOUTS_UPDATED", function() C_Timer.After(.2, ns.Place) end)
ns.On("UI_SCALE_CHANGED", function() if ns.live then ns.Place() end end)
ns.On("DISPLAY_SIZE_CHANGED", function() if ns.live then ns.Place() end end)

---------------------------------------------------------------- Blizzard's own pieces, tucked away
local FRAMES = { "PlayerFrame", "TargetFrame", "FocusFrame", "PartyFrame" }
local BUFFS = { "BuffFrame", "DebuffFrame" }
local BARS = { "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight",
    "MultiBar5", "MultiBar6", "MultiBar7", "StanceBar", "PetActionBar", "MicroMenuContainer", "BagsBar" }
local MAP = { "MinimapCluster" }
local XP = { "StatusTrackingBarManager" }
local hidden = {}
local function tuck(names, yes)
    for _, n in ipairs(names) do
        local f = _G[n]
        if f and yes and not hidden[n] then
            hidden[n] = f:IsShown() and "was" or "not"
            RegisterStateDriver(f, "visibility", "hide")
        elseif f and not yes and hidden[n] then
            local was = hidden[n]
            hidden[n] = nil
            UnregisterStateDriver(f, "visibility")
            if n == "TargetFrame" or n == "FocusFrame" then was = UnitExists(n == "TargetFrame" and "target" or "focus") and "was" end
            if was == "was" then f:Show() end        -- a bar you had switched off stays off
        end
    end
end

function ns.RefreshHUD()
    local db, on = ns.db, ns.Up()
    ns.live = on
    party:SetShown(ns.Has("party"))
    mine:SetShown(ns.Has("vitals"))
    status:SetShown(ns.Has("status"))
    comp:SetShown(ns.Has("compass"))
    ns.Safe("tuck", function()
        tuck(FRAMES, on and db.hideFrames)
        tuck(BUFFS, ns.Has("status"))
        tuck(BARS, on and db.hideBars)
        tuck(MAP, on and db.off.map)
        ns.RefreshExtras()
        tuck(XP, on and ns.xpShown)
    end)
    if PlayerCastingBarFrame then PlayerCastingBarFrame:SetAlpha(1) end
    layout()
    vitals()
    statusIcons()
    target()
    clock()
    if ns.PlaceGem then ns.PlaceGem() end
end

local byUnit = {}
for _, r in ipairs(rows) do byUnit[r.unit] = r end
local function changed(u)
    if not ns.live then return end
    if byUnit[u] and byUnit[u]:IsShown() then member(byUnit[u]) end
    if u == "target" then health() end
    if u == "player" then vitals() end
end
for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION" }) do ns.On(e, changed) end
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "UNIT_PET", "PLAYER_ENTERING_WORLD", "UNIT_NAME_UPDATE" }) do
    ns.On(e, function() if ns.live then layout() end end)
end
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(1, ns.Place) end)
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED" }) do ns.On(e, target) end
ns.On("UNIT_FLAGS", function(u) if u == "target" then target() end end)
ns.On("UNIT_AURA", function(u)
    if not ns.live then return end
    if u == "target" and UnitExists("target") then auras() elseif u == "player" then statusIcons() end
end)

local tick, spin, slow = CreateFrame("Frame"), 0, 0
tick:SetScript("OnUpdate", function(_, dt)
    if not ns.live then return end
    spin, slow = spin + dt, slow + dt
    if spin > .05 and comp:IsShown() then spin = 0 heading() end
    if slow > 1 then slow = 0 clock() statusIcons() yards() end
end)
for _, e in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do ns.On(e, clock) end
end)
