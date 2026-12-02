-- StealthCombatUI — Slice and Dice tracker
-- A clear read on Slice and Dice at a glance, under your character:
--   * a timer bar with the Slice and Dice icon and the seconds left. The bar is split into
--     zones: green while there's plenty of time, yellow under 7 seconds, red under 3, so the
--     colour at its tip tells you when to refresh without reading numbers
--   * under 3 seconds a red glow pulses inside the panel
--   * refreshing it sends a bright sweep across the bar
--   * when it drops in combat: the panel flashes red, the icon pulses, it says
--     "Slice and Dice!" until you put it back up, and (optionally) a sound plays
--
-- In combat the game may hide aura timers from addons. Everything here still works then: the
-- bars and text are fed the game's own (hidden) numbers, which status bars and text are
-- allowed to show, and the colour zones are separate bars, so no maths is ever done on them.
--
-- Hold Alt and drag to move it; Ctrl+scroll to resize. /stealthui snd for options.

local _, ns = ...
ns.Define("SliceDice", function() -- runs only while this module is on (see Core.lua, MODULES)

local SND_IDS = { 5171, 6774, 315496 } -- classic ranks and the modern spell
local W, H, ICON = 190, 16, 26
-- The bar's zones: { first second, last second, share of the bar's width, colour }
local ZONES = {
    { 0, 3, 0.18, { 1.00, 0.22, 0.15 } },
    { 3, 7, 0.22, { 1.00, 0.80, 0.15 } },
    { 7, 40, 0.60, { 0.35, 0.95, 0.35 } },
}
local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local BAR = "Interface\\TargetingFrame\\UI-StatusBar"

local function Plain(v) if ns.IsSecret(v) then return nil end return v end

-- === FINDING SLICE AND DICE ===================================================

local knownID -- the ID this server uses, learned the first time it's seen by name
local sndName

local function SndName()
    if sndName then return sndName end
    local n
    if C_Spell and C_Spell.GetSpellName then n = select(2, pcall(C_Spell.GetSpellName, 5171)) end
    if type(n) ~= "string" and GetSpellInfo then n = select(2, pcall(GetSpellInfo, 5171)) end
    sndName = (type(n) == "string" and not ns.IsSecret(n)) and n or "Slice and Dice"
    return sndName
end

-- In combat the game can hide aura names, so Slice and Dice can only be found by its spell
-- number then. This server's number is learned from your spellbook (and from casting it).
local function LearnID()
    local name = SndName()
    local id
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and info then id = Plain(info.spellID) end
    end
    if not id and GetSpellInfo then
        local ok, _, _, _, _, _, _, sid = pcall(GetSpellInfo, name)
        if ok then id = Plain(sid) end
    end
    if id then knownID = id end
    return id
end

local function Find()
    if not C_UnitAuras then return nil end
    if C_UnitAuras.GetPlayerAuraBySpellID then
        if knownID then
            local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, knownID)
            if ok and a then return a end
        end
        for _, id in ipairs(SND_IDS) do
            local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
            if ok and a then return a end
        end
    end
    local a
    if C_UnitAuras.GetAuraDataBySpellName then
        local ok, r = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", SndName(), "HELPFUL")
        if ok then a = r end
    end
    if not a and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, r = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not r then break end
            if Plain(r.name) == SndName() then a = r break end
        end
    end
    if a and Plain(a.spellId) then knownID = a.spellId end -- so it can be found by ID in combat
    return a
end

local function Known()
    if not knownID then LearnID() end
    if IsPlayerSpell then
        for _, id in ipairs(SND_IDS) do if IsPlayerSpell(id) then return true end end
        if knownID and IsPlayerSpell(knownID) then return true end
    end
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, SndName())
        return ok and info ~= nil
    end
    return GetSpellInfo and GetSpellInfo(SndName()) ~= nil
end

-- Seconds left (maybe a hidden number), or nil if the game gives no way to tell.
local function Remaining(a)
    local exp = Plain(a.expirationTime)
    if exp then
        if exp == 0 then return nil end
        return math.max(0, exp - GetTime())
    end
    if C_UnitAuras.GetAuraDuration and a.auraInstanceID then
        local ok, d = pcall(C_UnitAuras.GetAuraDuration, "player", a.auraInstanceID)
        if ok and d and d.GetRemainingDuration then
            local ok2, left = pcall(d.GetRemainingDuration, d)
            if ok2 then return left end
        end
    end
    return nil
end

-- === BUILDING =================================================================

local panel = CreateFrame("Frame", "SCUI_SliceDice", UIParent, "BackdropTemplate")
panel:SetSize(ICON + 6 + W + 8, ICON + 8)
panel:SetFrameStrata("LOW")
panel:SetMovable(true)
panel:SetClampedToScreen(true)
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart", function(self) if IsAltKeyDown() then self:StartMoving() end end)
panel:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint()
    ns.db.snd.point = { point, x, y }
end)
if panel.SetBackdrop then
    panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    panel:SetBackdropColor(0.05, 0.05, 0.07, 0.85)
    panel:SetBackdropBorderColor(0.4, 0.4, 0.45, 0.9)
end
panel:Hide()

-- the red "running low" glow, and a cover over it that's full while there's more than 3s left
local lowGlow = panel:CreateTexture(nil, "BACKGROUND", nil, 2)
lowGlow:SetPoint("TOPLEFT", 3, -3)
lowGlow:SetPoint("BOTTOMRIGHT", -3, 3)
lowGlow:SetTexture(TEX .. "uf2_housing_glow")
lowGlow:SetVertexColor(1, 0.15, 0.1)
lowGlow:SetBlendMode("ADD")
local lowCover = CreateFrame("StatusBar", nil, panel)
lowCover:SetPoint("TOPLEFT", 3, -3)
lowCover:SetPoint("BOTTOMRIGHT", -3, 3)
lowCover:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
lowCover:SetStatusBarColor(0.05, 0.05, 0.07, 1)
lowCover:SetMinMaxValues(2.999, 3)
lowCover:SetValue(10)

local icon = panel:CreateTexture(nil, "ARTWORK")
icon:SetSize(ICON, ICON)
icon:SetPoint("LEFT", 4, 0)
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
icon:SetTexture((C_Spell and C_Spell.GetSpellTexture and select(2, pcall(C_Spell.GetSpellTexture, 5171)))
    or "Interface\\Icons\\Ability_Rogue_SliceDice")

-- the bar: one status bar per colour zone, side by side, all fed the same seconds left
local track = CreateFrame("Frame", nil, panel)
track:SetSize(W, H)
track:SetPoint("LEFT", icon, "RIGHT", 6, 0)
track:SetFrameLevel(lowCover:GetFrameLevel() + 2)
local trackBg = track:CreateTexture(nil, "BACKGROUND")
trackBg:SetAllPoints()
trackBg:SetColorTexture(0, 0, 0, 0.6)
local zones = {}
local x = 0
for i, z in ipairs(ZONES) do
    local bar = CreateFrame("StatusBar", nil, track)
    bar:SetStatusBarTexture(BAR)
    bar:SetStatusBarColor(z[4][1], z[4][2], z[4][3])
    bar:SetMinMaxValues(z[1], z[2])
    bar:SetValue(0)
    bar:SetSize(W * z[3], H)
    bar:SetPoint("LEFT", track, "LEFT", x, 0)
    x = x + W * z[3]
    if i > 1 then -- a thin notch where the zones meet
        local notch = track:CreateTexture(nil, "OVERLAY")
        notch:SetColorTexture(0, 0, 0, 0.8)
        notch:SetSize(1, H)
        notch:SetPoint("LEFT", bar, "LEFT", 0, 0)
    end
    zones[i] = bar
end
-- a single bar the game drives itself, for clients that can only give a timer object
local solo = CreateFrame("StatusBar", nil, track)
solo:SetAllPoints()
solo:SetStatusBarTexture(BAR)
solo:SetStatusBarColor(1, 0.75, 0.2)
solo:Hide()

local textHolder = CreateFrame("Frame", nil, track)
textHolder:SetAllPoints()
textHolder:SetFrameLevel(track:GetFrameLevel() + 5)
local secs = textHolder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
secs:SetPoint("RIGHT", -4, 0)
secs:SetShadowOffset(1, -1)
local label = textHolder:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
label:SetPoint("LEFT", 4, 0)
label:SetShadowOffset(1, -1)

-- the sweep of light when you refresh it
local sweepClip = CreateFrame("Frame", nil, track)
sweepClip:SetAllPoints()
sweepClip:SetFrameLevel(track:GetFrameLevel() + 4)
if sweepClip.SetClipsChildren then sweepClip:SetClipsChildren(true) end
local sweep = sweepClip:CreateTexture(nil, "OVERLAY")
sweep:SetTexture(TEX .. "glow")
sweep:SetBlendMode("ADD")
sweep:SetSize(60, H * 3)
sweep:SetVertexColor(1, 0.95, 0.7)
sweep:SetAlpha(0)

-- Pulses are animations (no per-frame work): the low glow always pulses, it only shows
-- when the cover above it empties; the "down" pulse runs while Slice and Dice is down.
local function Pulse(region, from, to, secondsEach)
    if not region.CreateAnimationGroup then return nil end
    local g = region:CreateAnimationGroup()
    if not g then return nil end
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(from); a:SetToAlpha(to); a:SetDuration(secondsEach)
    g:SetLooping("BOUNCE")
    return g
end
local lowPulse = Pulse(lowGlow, 0.25, 1, 0.35)
if lowPulse then lowPulse:Play() end

local downFlash = panel:CreateTexture(nil, "BACKGROUND", nil, 3)
downFlash:SetPoint("TOPLEFT", 3, -3)
downFlash:SetPoint("BOTTOMRIGHT", -3, 3)
downFlash:SetTexture(TEX .. "uf2_housing_glow")
downFlash:SetVertexColor(1, 0.1, 0.05)
downFlash:SetBlendMode("ADD")
downFlash:Hide()
local downPulse = Pulse(downFlash, 0.3, 1, 0.45)
local iconPulse = Pulse(icon, 0.45, 1, 0.45)

-- === STATE ====================================================================

local state = { up = false, down = false, sweepT = nil }
ns.sndTracker = { panel = panel, zones = zones, secs = secs, label = label, lowCover = lowCover, state = state,
    solo = solo, downFlash = downFlash }

local function InFight()
    local c = Plain(UnitAffectingCombat("player"))
    if not c then return false end
    local hostile = UnitExists("target") and Plain(UnitCanAttack("player", "target"))
    return hostile and true or false
end

local function Feed(left)
    for _, bar in ipairs(zones) do pcall(bar.SetValue, bar, left) end
    pcall(lowCover.SetValue, lowCover, left)
    if not pcall(secs.SetFormattedText, secs, "%.0f", left) then secs:SetText("") end
end

local function ShowDown(on)
    if state.down == on then return end
    state.down = on
    downFlash:SetShown(on)
    if on then
        if downPulse then downPulse:Play() end
        if iconPulse then iconPulse:Play() end
        if icon.SetDesaturated then icon:SetDesaturated(true) end
        label:SetText("|cffff4433Slice and Dice!|r")
        Feed(0)
        secs:SetText("") -- after Feed, which writes the seconds
        if ns.db.snd.sound and PlaySound and SOUNDKIT then
            pcall(PlaySound, SOUNDKIT.RAID_WARNING or 8959, "Master")
        end
    else
        if downPulse then downPulse:Stop() end
        if iconPulse then iconPulse:Stop() end
        icon:SetAlpha(1)
        downFlash:SetAlpha(0)
        if icon.SetDesaturated then icon:SetDesaturated(false) end
        label:SetText("")
    end
end

local function Sweep() state.sweepT = 0 end
ns.SndSweep = Sweep

-- Runs only while the panel shows (a hidden frame gets no updates).
local tick = 0
panel:SetScript("OnUpdate", function(_, elapsed)
    if state.sweepT then
        state.sweepT = state.sweepT + elapsed
        local k = state.sweepT / 0.45
        if k >= 1 then state.sweepT = nil; sweep:SetAlpha(0)
        else
            sweep:ClearAllPoints()
            sweep:SetPoint("CENTER", sweepClip, "LEFT", k * (W + 60) - 30, 0)
            sweep:SetAlpha(math.sin(k * math.pi))
        end
    end
    tick = tick + elapsed
    if tick < 0.05 then return end -- 20 updates a second is plenty for a seconds timer
    tick = 0
    if state.up and state.aura then
        local left = Remaining(state.aura)
        if left ~= nil then
            solo:Hide()
            for _, bar in ipairs(zones) do bar:Show() end
            Feed(left)
        elseif state.timer and solo.SetTimerDuration then
            for _, bar in ipairs(zones) do bar:Hide() end
            solo:Show()
            secs:SetText("")
        else -- no way to read the time: show it as up, full
            Feed(40)
            secs:SetText("")
        end
    end
end)

local function Place()
    local p = ns.db.snd.point
    panel:ClearAllPoints()
    if p then
        panel:SetPoint(p[1], UIParent, p[1], p[2], p[3])
    elseif _G.SCUI_HUD then
        panel:SetPoint("TOP", _G.SCUI_HUD, "BOTTOM", 0, -6)
    else
        panel:SetPoint("CENTER", UIParent, "CENTER", 0, -240)
    end
end

local function Update()
    local db = ns.db.snd
    if not db.enabled or not Known() then panel:Hide() return end
    local a = Find()
    local wasUp = state.up
    state.up, state.aura = a ~= nil, a
    if a then
        ShowDown(false)
        state.timer = nil
        if Plain(a.expirationTime) == nil and C_UnitAuras.GetAuraDuration and a.auraInstanceID and solo.SetTimerDuration then
            local ok, d = pcall(C_UnitAuras.GetAuraDuration, "player", a.auraInstanceID)
            if ok and d and not d.GetRemainingDuration then
                state.timer = d
                pcall(solo.SetTimerDuration, solo, d)
            end
        end
        local id = Plain(a.auraInstanceID)
        if not wasUp or (id and id ~= state.instance) then Sweep() end
        state.instance = id
        panel:Show()
    elseif InFight() and db.warn then
        if wasUp or not state.down then ShowDown(true) end
        panel:Show()
    else
        ShowDown(false)
        panel:Hide()
    end
end
ns.UpdateSndTracker = Update

ns.On("UNIT_AURA", function(_, unit) if unit == "player" then Update() end end)
for _, ev in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "SPELLS_CHANGED",
    "PLAYER_ENTERING_WORLD" }) do
    ns.On(ev, Update)
end
-- Refreshing it on the same aura doesn't always give a new aura: catch the cast itself too.
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" then return end
    local id = Plain(spellID)
    if not id then return end
    local isSnd = id == knownID
    for _, s in ipairs(SND_IDS) do if id == s then isSnd = true end end
    if not isSnd and C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and Plain(n) == SndName() then isSnd = true; knownID = id end -- learn this server's number
    end
    if isSnd then Sweep(); C_Timer.After(0.1, Update) end
end)

ns.On("SPELLS_CHANGED", function() LearnID() end)
ns.On("PLAYER_LOGIN", function() LearnID() end)

ns.OnLoad(function()
    if not ns.IsClass("ROGUE") then return end
    Place()
    ns.Scalable(panel, "snd", function(point, px, py) ns.db.snd.point = { point, px, py } end)
end)

ns.Command("snd", function(rest)
    local db = ns.db.snd
    local arg = string.lower(rest or "")
    if arg == "sound" then
        db.sound = not db.sound
        ns.Print("Sound when Slice and Dice drops in combat: " .. ns.OnOff(db.sound) .. ".")
    elseif arg == "warn" then
        db.warn = not db.warn
        ns.Print("Warning when Slice and Dice is down in combat: " .. ns.OnOff(db.warn) .. ".")
    elseif arg == "reset" then
        db.point = nil
        Place()
        ns.Print("Slice and Dice tracker moved back under your character.")
    elseif arg == "check" then
        -- what the tracker sees, and which of the game's lookups still work right now (in a
        -- fight some of them may be hidden): tell Claude these lines
        LearnID()
        local inFight = Plain(UnitAffectingCombat("player"))
        ns.Print(("Slice and Dice check: number %s, known %s, in combat %s."):format(
            tostring(knownID), tostring(Known()), tostring(inFight)))
        local function Show(label, a)
            if a == nil then return label .. " nothing" end
            local left = ns.IsSecret(a.expirationTime) and "hidden" or tostring(a.expirationTime and math.floor(a.expirationTime - GetTime()))
            return ("%s found (spell %s, time %s, instance %s)"):format(label, ns.IsSecret(a.spellId) and "hidden" or tostring(a.spellId),
                left, ns.IsSecret(a.auraInstanceID) and "hidden" or tostring(a.auraInstanceID))
        end
        local lines = {}
        if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
            local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, knownID or 6774)
            table.insert(lines, ok and Show("by number:", a) or "by number: error")
        end
        if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
            local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", SndName(), "HELPFUL")
            table.insert(lines, ok and Show("by name:", a) or "by name: error")
        end
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local n, hiddenNames = 0, 0
            for k = 1, 40 do
                local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", k, "HELPFUL")
                if not ok or not a then break end
                n = n + 1
                if ns.IsSecret(a.name) then hiddenNames = hiddenNames + 1 end
            end
            table.insert(lines, ("buff list: %d buffs, %d with hidden names"):format(n, hiddenNames))
        end
        if state.instance and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID then
            local ok, a = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, "player", state.instance)
            table.insert(lines, ok and Show("by instance " .. state.instance .. ":", a) or "by instance: error")
        end
        table.insert(lines, "timer object: " .. tostring(C_UnitAuras and C_UnitAuras.GetAuraDuration ~= nil))
        for _, line in ipairs(lines) do print("  " .. line) end
    elseif arg == "test" then
        state.up, state.aura = true, { expirationTime = GetTime() + 12, duration = 21 }
        Sweep()
        panel:Show()
        ns.Print("Showing a 12-second Slice and Dice.")
        C_Timer.After(14, Update)
    else
        db.enabled = not db.enabled
        Update()
        ns.Print("Slice and Dice tracker: " .. ns.OnOff(db.enabled) .. ".")
        print("  |cffffd100/stealthui snd sound||warn||test||reset||check|r — sound on drop, warning when down, try it, move it back, what it sees")
        print("  Hold Alt and drag to move it; Ctrl+scroll to resize.")
    end
end, "Slice and Dice tracker (sound, warn, test, reset)", 7)

end)
