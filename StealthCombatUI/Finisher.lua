-- StealthCombatUI — Finisher glow
-- At full combo points your finishers (Eviscerate, Slice and Dice, Rupture, Kidney Shot,
-- Expose Armor; Ferocious Bite and Rip for druids) glow gold on your action bars, so you never
-- waste a point.
--
-- Combo points can be secret in combat on this client, so the addon can't even ask "is it 5?".
-- The trick: each glow is a status bar that runs from 4 to 5 and gets the raw combo points.
-- Below 5 it's empty; at 5 it's full and the glow shows. The game does the comparing.

local _, ns = ...
ns.Define("Finisher", function() -- runs only while this module is on (see Core.lua, MODULES)

local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\frame"
local COMBO_POWER = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
local FINISHERS = {
    ROGUE = { "eviscerate", "slice and dice", "rupture", "kidney shot", "expose armor", "envenom" },
    DRUID = { "ferocious bite", "rip" },
}

local names
local glows = {} -- [button] = glow
ns.finisherGlows = glows
local driver = CreateFrame("Frame")

local function Enabled()
    return ns.db and ns.db.hud.finisher and FINISHERS[ns.CLASS or ""] ~= nil
end

local function NewGlow()
    local g = CreateFrame("StatusBar", nil, UIParent)
    g:SetFrameStrata("HIGH")
    g:SetStatusBarTexture(TEX)
    local t = g:GetStatusBarTexture()
    if t then t:SetBlendMode("ADD") end
    g:SetStatusBarColor(1, 0.8, 0.25)
    g:SetMinMaxValues(4, 5)
    g:SetValue(0)
    local ag = g.CreateAnimationGroup and g:CreateAnimationGroup()
    if ag then
        ag:SetLooping("BOUNCE")
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(1)
        a:SetToAlpha(0.45)
        a:SetDuration(0.6)
        ag:Play()
        g.pulse = ag
    end
    return g
end

local function Place(g, b)
    local ok, cx, cy = pcall(b.GetCenter, b)
    if not ok or not cx or ns.IsSecret(cx) then g:Hide() return end
    local bs, us = b:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local w = (b:GetWidth() or 36) * bs / us * 1.65
    g:ClearAllPoints()
    g:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * bs / us, cy * bs / us)
    g:SetSize(w, w)
    g:Show()
end

local function Value()
    local ok, cp = pcall(UnitPower, "player", COMBO_POWER)
    return ok and cp or 0
end

local function Update()
    local cp = Value()
    for _, g in pairs(glows) do pcall(g.SetValue, g, cp) end
end

-- Find the finisher buttons again (bars change, spells move).
local function Rebuild()
    for b, g in pairs(glows) do g:Hide() end
    if not Enabled() then return end
    if not names then
        names = {}
        for _, n in ipairs(FINISHERS[ns.CLASS]) do names[n] = true end
    end
    if not ns.ActionButtonsWithSpells then return end
    for _, b in ipairs(ns.ActionButtonsWithSpells(names)) do
        local g = glows[b] or NewGlow()
        glows[b] = g
        g.button = b
        Place(g, b)
    end
    Update()
end
ns.RebuildFinisherGlow = Rebuild

-- Follow the bars' fading: no glow where the button is hidden.
local tick = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    tick = tick + elapsed
    if tick < 0.1 then return end
    tick = 0
    for b, g in pairs(glows) do
        if g:IsShown() then
            local ok, a = pcall(b.GetEffectiveAlpha, b)
            if not ok or ns.IsSecret(a) or type(a) ~= "number" then a = 1 end
            g:SetAlpha(b:IsVisible() and a or 0)
        end
    end
end)

ns.On("UNIT_POWER_FREQUENT", function(_, unit) if unit == "player" then Update() end end)
ns.On("PLAYER_TARGET_CHANGED", Update)
for _, ev in ipairs({ "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "SPELLS_CHANGED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_REGEN_ENABLED" }) do
    ns.On(ev, function() C_Timer.After(0.2, Rebuild) end)
end
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(3.5, Rebuild) end)
end)
