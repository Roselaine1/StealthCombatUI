-- StealthCombatUI — Interrupt cue
-- While your target casts something you can interrupt, your interrupt (Kick, Pummel, Shield
-- Bash, Counterspell, Earth Shock, Silence...) glows bright blue on your action bars, so you
-- catch the cast in a busy fight.
--
-- Whether a cast can be interrupted can be hidden from addons in combat. When the game
-- offers SetAlphaFromBoolean, the glow hands that hidden yes/no straight to the game, which
-- shows or hides it; otherwise a hidden answer counts as "can be interrupted".

local _, ns = ...
ns.Define("Interrupt", function() -- runs only while this module is on (see Core.lua, MODULES)

local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\frame"
local INTERRUPTS = {
    ROGUE = { "kick" },
    WARRIOR = { "pummel", "shield bash" },
    MAGE = { "counterspell" },
    SHAMAN = { "earth shock", "wind shear" },
    PRIEST = { "silence" },
    DRUID = { "skull bash" },
    PALADIN = { "rebuke" },
    HUNTER = { "counter shot", "muzzle" },
}
local COLOR = { 0.35, 0.8, 1 }

local names
local glows = {} -- [button] = glow
local casting = { on = false, locked = nil }
ns.interruptGlows, ns.interruptState = glows, casting

local function Plain(v) if ns.IsSecret(v) then return nil end return v end

local function NewGlow()
    local g = CreateFrame("Frame", nil, UIParent)
    g:SetFrameStrata("HIGH")
    g.tex = g:CreateTexture(nil, "OVERLAY")
    g.tex:SetAllPoints()
    g.tex:SetTexture(TEX)
    g.tex:SetBlendMode("ADD")
    g.tex:SetVertexColor(COLOR[1], COLOR[2], COLOR[3])
    local ag = g.tex.CreateAnimationGroup and g.tex:CreateAnimationGroup()
    if ag then -- a quick, urgent pulse (an animation: no per-frame code)
        local a = ag:CreateAnimation("Alpha")
        if a then a:SetFromAlpha(1); a:SetToAlpha(0.3); a:SetDuration(0.28) end
        ag:SetLooping("BOUNCE")
        g.pulse = ag
    end
    g:Hide()
    return g
end

local function Place(g, b)
    local ok, cx, cy = pcall(b.GetCenter, b)
    if not ok or not cx or ns.IsSecret(cx) then return false end
    local bs, us = b:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local w = (b:GetWidth() or 36) * bs / us * 1.65
    g:ClearAllPoints()
    g:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * bs / us, cy * bs / us)
    g:SetSize(w, w)
    return true
end

local function Enabled()
    return ns.db and ns.db.interrupt.enabled and INTERRUPTS[ns.CLASS or ""] ~= nil
end

local follower = CreateFrame("Frame") -- keeps the glows on the bars' fading, only while lit
follower:Hide()

local function Show()
    local any = false
    for b, g in pairs(glows) do
        if g.placed then
            g:Show()
            if g.pulse and not g.pulse:IsPlaying() then g.pulse:Play() end
            -- hidden "can't be interrupted": let the game decide whether the glow shows
            if casting.secretLock ~= nil and g.SetAlphaFromBoolean then
                pcall(g.SetAlphaFromBoolean, g, casting.secretLock, 0, 1)
            end
            any = true
        end
    end
    follower:SetShown(any)
end

local function HideAll()
    for _, g in pairs(glows) do
        if g.pulse then g.pulse:Stop() end
        g:Hide()
    end
    follower:Hide()
end

local function Rebuild()
    for _, g in pairs(glows) do g:Hide(); g.placed = false end
    if not Enabled() or not ns.ActionButtonsWithSpells then return end
    if not names then
        names = {}
        for _, n in ipairs(INTERRUPTS[ns.CLASS]) do names[n] = true end
    end
    for _, b in ipairs(ns.ActionButtonsWithSpells(names)) do
        local g = glows[b] or NewGlow()
        glows[b] = g
        g.placed = Place(g, b)
    end
    if casting.on then Show() end
end
ns.RebuildInterruptGlow = Rebuild

-- Is the target casting something you could interrupt?
local function Check()
    casting.on, casting.secretLock = false, nil
    if not Enabled() or not UnitExists("target") then HideAll() return end
    if not Plain(UnitCanAttack("player", "target")) then HideAll() return end
    local name, _, _, _, _, _, _, locked = UnitCastingInfo("target")
    if name == nil then
        local cname, _, _, _, _, _, clocked = UnitChannelInfo("target")
        name, locked = cname, clocked
    end
    if name == nil then HideAll() return end
    if ns.IsSecret(locked) then
        casting.secretLock = locked
    elseif locked then
        HideAll() return -- this one can't be interrupted
    end
    casting.on = true
    Show()
end
ns.CheckInterrupt = Check

local tick = 0
follower:SetScript("OnUpdate", function(_, elapsed)
    tick = tick + elapsed
    if tick < 0.1 then return end
    tick = 0
    for b, g in pairs(glows) do
        if g:IsShown() then
            local ok, a = pcall(b.GetEffectiveAlpha, b)
            if not ok or ns.IsSecret(a) or type(a) ~= "number" then a = 1 end
            if casting.secretLock == nil then g:SetAlpha(b:IsVisible() and a or 0) end
        end
    end
end)

local function TargetEvent(_, unit) if unit == "target" then Check() end end
for _, ev in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "UNIT_SPELLCAST_DELAYED" }) do
    ns.On(ev, TargetEvent)
end
ns.On("PLAYER_TARGET_CHANGED", Check)
for _, ev in ipairs({ "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "SPELLS_CHANGED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_REGEN_ENABLED" }) do
    ns.On(ev, function() C_Timer.After(0.2, Rebuild) end)
end
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(3.5, Rebuild) end)

ns.Command("interrupt", function()
    ns.db.interrupt.enabled = not ns.db.interrupt.enabled
    Rebuild(); Check()
    ns.Print("Interrupt glow: " .. ns.OnOff(ns.db.interrupt.enabled) .. ".")
end, "your interrupt glows while the target casts something you can stop", 8)

end)
