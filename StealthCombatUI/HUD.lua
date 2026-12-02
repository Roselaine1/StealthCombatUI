-- StealthCombatUI — HUD
-- What you need with the bars hidden:
--   * a slim health / power (mana, rage or energy) display just under your character,
--     with combo points for rogues and druids,
--     shown whenever the action bars would be (combat, enemy target, peek...)
--   * darkened screen edges while you're stealthed
--   * (rogues) gold coin glints over humanoids you haven't picked yet, while stealthed
--   * (rogues, shamans) timer bars: Slice and Dice, and the poison / imbue on each weapon
--
-- Health and power can be secret in combat on the modern client. Status bars are allowed
-- to take secret values directly, so the bars are fed the raw numbers and never do maths.

local _, ns = ...
ns.Define("HUD", function() -- runs only while this module is on (see Core.lua, MODULES)
local IsSafeFrame = ns.IsSafeFrame

local COMBO_POWER = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
local COIN_COLOR = { 1.00, 0.78, 0.25 }
local HUMANOID_ID = 7

-- === BARS =====================================================================

local hud = CreateFrame("Frame", "SCUI_HUD", UIParent)
hud:SetSize(170, 34)
hud:SetFrameStrata("LOW")
hud:SetAlpha(0)

local function MakeBar(height, yOffset, r, g, b)
    local bar = CreateFrame("StatusBar", nil, hud)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(r, g, b)
    bar:SetHeight(height)
    bar:SetPoint("TOPLEFT", 0, yOffset)
    bar:SetPoint("TOPRIGHT", 0, yOffset)
    bar:SetMinMaxValues(0, 1)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.55)
    return bar
end

local healthBar = MakeBar(7, 0, 0.28, 0.80, 0.38)
local powerBar  = MakeBar(5, -9, 1.00, 0.85, 0.20)
local comboBar  = MakeBar(4, -16, 0.95, 0.30, 0.25)

-- Timers under the combo points: Slice and Dice (rogues), then the poison or imbue on each
-- weapon (rogues and shamans). Each bar empties as its time runs out and hides when it's off.
local sndBar = MakeBar(3, -22, 1.00, 0.62, 0.10)
local mhBar = MakeBar(2, -27, 0.35, 0.95, 0.35)
local ohBar = MakeBar(2, -31, 0.25, 0.75, 0.30)
local SND = { 5171, 6774, 315496 } -- Slice and Dice: classic ranks and the modern spell
ns.hudBars = { snd = sndBar, mh = mhBar, oh = ohBar }

-- Dividers turn the combo bar into 5 pips.
for i = 1, 4 do
    local div = comboBar:CreateTexture(nil, "OVERLAY")
    div:SetColorTexture(0, 0, 0, 0.9)
    div:SetSize(2, 4)
    div:SetPoint("LEFT", comboBar, "LEFT", 170 * i / 5 - 1, 0)
end

local function SafeSet(bar, value, max)
    pcall(bar.SetMinMaxValues, bar, 0, max)
    pcall(bar.SetValue, bar, value)
end

local function UsesCombo()
    return ns.IsClass("ROGUE") or ns.IsClass("DRUID")
end

local function UpdateBars()
    SafeSet(healthBar, UnitHealth("player"), UnitHealthMax("player"))
    SafeSet(powerBar, UnitPower("player"), UnitPowerMax("player"))
    local token = select(2, UnitPowerType("player"))
    local color = token and PowerBarColor and PowerBarColor[token]
    if color then powerBar:SetStatusBarColor(color.r, color.g, color.b) end
    comboBar:SetShown(UsesCombo())
    SafeSet(comboBar, UnitPower("player", COMBO_POWER), 5)
end

-- Remaining / full duration of Slice and Dice, or nil. The game may hide aura timers in combat
-- on this client (secret values): then the bar is driven by the game's own duration object
-- when there is one, and otherwise simply hidden rather than guessed.
-- Found by spell ID first, then by name, since the server's spell ID for it can differ.
local sndName
local function SliceAndDiceName()
    if sndName then return sndName end
    local n
    if C_Spell and C_Spell.GetSpellName then n = select(2, pcall(C_Spell.GetSpellName, 5171)) end
    if type(n) ~= "string" and GetSpellInfo then n = select(2, pcall(GetSpellInfo, 5171)) end
    sndName = (type(n) == "string" and not ns.IsSecret(n)) and n or "Slice and Dice"
    return sndName
end

local function SliceAndDice()
    if not C_UnitAuras then return nil end
    if C_UnitAuras.GetPlayerAuraBySpellID then
        for _, id in ipairs(SND) do
            local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
            if ok and a then return a end
        end
    end
    local name = SliceAndDiceName()
    if C_UnitAuras.GetAuraDataBySpellName then
        local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if ok and a then return a end
    end
    if C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not a then break end
            if not ns.IsSecret(a.name) and a.name == name then return a end
        end
    end
end

local function SetTimer(bar, left, full)
    if ns.IsSecret(left) or ns.IsSecret(full) or not left or not full or full <= 0 or left <= 0 then
        bar:Hide()
        return
    end
    pcall(bar.SetMinMaxValues, bar, 0, full)
    pcall(bar.SetValue, bar, left)
    bar:Show()
end

local POISON_FULL = 30 * 60 -- poisons last 30 minutes; shaman imbues 5
local function UpdateTimers()
    local db = ns.db and ns.db.hud
    local rogue, shaman = ns.IsClass("ROGUE"), ns.IsClass("SHAMAN")
    if not (db and db.timers and (rogue or shaman)) then
        sndBar:Hide(); mhBar:Hide(); ohBar:Hide()
        return
    end
    if rogue then
        local a = SliceAndDice()
        if a and not ns.IsSecret(a.expirationTime) then
            SetTimer(sndBar, (a.expirationTime or 0) - GetTime(), a.duration)
        elseif a and sndBar.SetTimerDuration and C_UnitAuras.GetAuraDuration and a.auraInstanceID then
            local ok, d = pcall(C_UnitAuras.GetAuraDuration, "player", a.auraInstanceID)
            if ok and d then pcall(sndBar.SetTimerDuration, sndBar, d) sndBar:Show() else sndBar:Hide() end
        else
            sndBar:Hide()
        end
    else
        sndBar:Hide()
    end
    local full = rogue and POISON_FULL or 300
    if GetWeaponEnchantInfo then
        local hasMain, mainMs, _, _, hasOff, offMs = GetWeaponEnchantInfo()
        SetTimer(mhBar, hasMain and (mainMs or 0) / 1000 or 0, full)
        SetTimer(ohBar, hasOff and (offMs or 0) / 1000 or 0, full)
    end
end
ns.UpdateHUDTimers = UpdateTimers
ns.On("UNIT_AURA", function(_, unit) if unit == "player" then UpdateTimers() end end)
ns.On("UNIT_INVENTORY_CHANGED", function(_, unit) if unit == "player" then UpdateTimers() end end)
local timerTick = 0
hud:SetScript("OnUpdate", function(_, elapsed)
    timerTick = timerTick + elapsed
    if timerTick >= 0.2 then timerTick = 0; UpdateTimers() end
end)

for _, ev in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
    ns.On(ev, function(_, unit) if unit == "player" then UpdateBars() end end)
end
ns.On("PLAYER_ENTERING_WORLD", UpdateBars)

local function PlaceHUD()
    local p = ns.db.hud.point
    hud:ClearAllPoints()
    hud:SetPoint(p[1], UIParent, p[1], p[2], p[3])
end
ns.OnLoad(PlaceHUD)

-- MOVING IT: hold your peek key (Alt by default) and drag the bars. While the key is held
-- they get a faint outline and grab the mouse; let go and clicks pass straight through again.
-- (/stealthui hud move does the same without holding a key; /stealthui hud reset puts it back.)
local moving = false
local dragReady = false
hud:SetMovable(true)
hud:SetClampedToScreen(true)
hud:RegisterForDrag("LeftButton")

local outline = hud:CreateTexture(nil, "BACKGROUND", nil, -1)
outline:SetPoint("TOPLEFT", -6, 6)
outline:SetPoint("BOTTOMRIGHT", 6, -6)
outline:SetColorTexture(0.40, 0.80, 1.00, 0.22)
outline:Hide()
local dragHint = hud:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
dragHint:SetPoint("BOTTOM", hud, "TOP", 0, 6)
dragHint:SetText("|cff66ccffdrag to move|r")
dragHint:Hide()

local function SetDragReady(ready)
    if ready == dragReady then return end
    dragReady = ready
    hud:EnableMouse(ready)
    outline:SetShown(ready)
    dragHint:SetShown(ready)
end
hud:SetScript("OnDragStart", hud.StartMoving)
hud:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint()
    ns.db.hud.point = { point, x, y }
end)
ns.Scalable(hud, "hud", function(point, x, y) ns.db.hud.point = { point, x, y } end)

-- === STEALTH VIGNETTE =========================================================

-- Soft darkening along all four screen edges; the middle of the screen stays clear.
-- Each edge is a stack of thin bands, darkest at the edge and fading to nothing, pinned to
-- the full length of that edge (so it always reaches the corners, whatever your screen size).
local VIGNETTE_DEPTH = 0.18                 -- how far in from each edge, as a share of the screen
local VIGNETTE_STEPS = 24                   -- bands per edge (more = smoother)
local EDGE_COLOR = { 0.02, 0.01, 0.06 }     -- deep blue-black
local EDGE_ALPHA = 0.65                     -- darkness at the very edge

local vignette = CreateFrame("Frame", nil, UIParent)
vignette:SetAllPoints(UIParent)
vignette:SetFrameStrata("BACKGROUND")
vignette:SetAlpha(0)

local bands = {}
for _, side in ipairs({ "LEFT", "RIGHT", "TOP", "BOTTOM" }) do
    for i = 1, VIGNETTE_STEPS do
        local t = vignette:CreateTexture(nil, "BACKGROUND")
        local fade = 1 - (i - 1) / VIGNETTE_STEPS
        t:SetColorTexture(EDGE_COLOR[1], EDGE_COLOR[2], EDGE_COLOR[3], EDGE_ALPHA * fade * fade)
        t.side, t.step = side, i
        table.insert(bands, t)
    end
end

local function LayoutVignette()
    local w, h = vignette:GetWidth(), vignette:GetHeight()
    if not w or w <= 0 or not h or h <= 0 then return end
    local size = math.min(w, h) * VIGNETTE_DEPTH / VIGNETTE_STEPS
    for _, t in ipairs(bands) do
        local offset = (t.step - 1) * size
        t:ClearAllPoints()
        if t.side == "LEFT" then
            t:SetPoint("TOPLEFT", vignette, "TOPLEFT", offset, 0)
            t:SetPoint("BOTTOMLEFT", vignette, "BOTTOMLEFT", offset, 0)
            t:SetWidth(size)
        elseif t.side == "RIGHT" then
            t:SetPoint("TOPRIGHT", vignette, "TOPRIGHT", -offset, 0)
            t:SetPoint("BOTTOMRIGHT", vignette, "BOTTOMRIGHT", -offset, 0)
            t:SetWidth(size)
        elseif t.side == "TOP" then
            t:SetPoint("TOPLEFT", vignette, "TOPLEFT", 0, -offset)
            t:SetPoint("TOPRIGHT", vignette, "TOPRIGHT", 0, -offset)
            t:SetHeight(size)
        else
            t:SetPoint("BOTTOMLEFT", vignette, "BOTTOMLEFT", 0, offset)
            t:SetPoint("BOTTOMRIGHT", vignette, "BOTTOMRIGHT", 0, offset)
            t:SetHeight(size)
        end
    end
end
-- Re-lay out whenever the screen size or UI scale changes (and once the UI has settled).
vignette:SetScript("OnSizeChanged", LayoutVignette)
ns.On("PLAYER_ENTERING_WORLD", LayoutVignette)
LayoutVignette()

local stealthed = false
local function IsStealthedNow()
    local ok, v = pcall(IsStealthed)
    return ok and not ns.IsSecret(v) and v and true or false
end

-- === PICKPOCKET COINS =========================================================
-- Nameplate GUIDs stay the same for one mob all session, so we remember who you've picked.

local picked, coins = {}, {}

local function PlateGUID(unit)
    local ok, guid = pcall(UnitGUID, unit)
    return ok and ns.Plain(guid) and guid or nil
end

local function IsHumanoid(unit)
    local ok, name, typeID = pcall(UnitCreatureType, unit)
    if not ok or ns.IsSecret(typeID) or ns.IsSecret(name) then return false end
    return typeID == HUMANOID_ID or name == "Humanoid"
end

local function UpdateCoin(unit)
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit(unit)
    if not IsSafeFrame(plate) then return end
    local guid = PlateGUID(unit)
    local show = ns.db.hud.pickMarks and ns.IsClass("ROGUE") and stealthed and not UnitAffectingCombat("player")
        and guid and not picked[guid] and UnitCanAttack("player", unit) and not UnitIsPlayer(unit)
        and not UnitIsDead(unit) and IsHumanoid(unit)
    if show then
        if not coins[plate] then
            coins[plate] = ns.CreateGlint(plate, COIN_COLOR, 22)
            coins[plate]:SetPoint("BOTTOM", plate, "TOP", 0, 2)
        end
        coins[plate]:Show()
    elseif coins[plate] then
        coins[plate]:Hide()
    end
end

local function RefreshCoins()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit then pcall(UpdateCoin, unit) end
    end
end

-- Called by the ledger when Pick Pocket lands on your target.
function ns.OnPickPocket()
    local guid = PlateGUID("target")
    if guid then picked[guid] = true end
    RefreshCoins()
end

ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) pcall(UpdateCoin, unit) end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(_, unit)
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit(unit)
    if plate and coins[plate] then coins[plate]:Hide() end
end)
ns.On("UPDATE_STEALTH", function()
    stealthed = IsStealthedNow()
    RefreshCoins()
end)
ns.On("PLAYER_REGEN_DISABLED", RefreshCoins)
ns.On("PLAYER_REGEN_ENABLED", RefreshCoins)
ns.On("PLAYER_ENTERING_WORLD", function()
    stealthed = IsStealthedNow()
    RefreshCoins()
end)

-- === FADING ===================================================================
-- The HUD shows whenever the action bars would, and while you're stealthed (combo points
-- from openers matter). The vignette eases in and out with stealth.

ns.AddFadeStep(function(elapsed, ctx)
    local db = ns.db.hud
    local goal = 0
    if db.enabled then
        goal = math.max(ctx.barsAlpha or 0, stealthed and 0.85 or 0)
        if moving then goal = 1 end
    end
    ns.ApplyAlpha(hud, goal)
    SetDragReady(db.enabled and (moving or ctx.peek) and true or false)

    local vGoal = (db.vignette and stealthed) and 1 or 0
    local cur = vignette:GetAlpha()
    if cur ~= vGoal then
        local step = elapsed * 2.5
        vignette:SetAlpha(cur < vGoal and math.min(vGoal, cur + step) or math.max(vGoal, cur - step))
    end
end)

-- === COMMANDS =================================================================

ns.Command("hud", function(rest)
    local sub = string.lower(rest or "")
    local db = ns.db.hud
    if sub == "move" then
        moving = not moving
        ns.Print(moving and "Drag the HUD where you want it, then /stealthui hud move again to lock it. "
            .. "(Tip: you can also just hold " .. ns.db.peekKey .. " and drag it any time.)"
            or "HUD locked in place.")
    elseif sub == "reset" then
        db.point = { "CENTER", 0, -150 }
        PlaceHUD()
        ns.Print("HUD back under your character.")
    elseif sub == "vignette" then
        db.vignette = not db.vignette
        ns.Print("Darkened screen edges while stealthed: " .. ns.OnOff(db.vignette) .. ".")
    elseif sub == "coins" then
        db.pickMarks = not db.pickMarks
        RefreshCoins()
        ns.Print("Coins over humanoids you haven't picked: " .. ns.OnOff(db.pickMarks) .. ".")
    elseif sub == "" then
        db.enabled = not db.enabled
        ns.Print("Health/power HUD: " .. ns.OnOff(db.enabled) .. ".")
    else
        ns.Print("Usage: /stealthui hud [move||reset||vignette||coins]")
    end
end, "HUD on/off (move, reset, vignette, coins)", 50)
end)
