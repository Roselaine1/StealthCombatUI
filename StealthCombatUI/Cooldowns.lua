-- StealthCombatUI — Cooldown strip
-- A slim row of your big cooldowns under the Slice and Dice tracker (or the HUD): Vanish,
-- Evasion, Sprint, Blind, Kick, Kidney Shot, Adrenaline Rush... Each icon sweeps dark while
-- its cooldown runs and flashes when it's ready again. Only spells you know are shown, and the
-- strip shows in combat, or out of it while something is still cooling down.
--
-- Cooldowns can be hidden from addons in combat. The game's cooldown swipes can take those
-- hidden values directly, and a hidden "this is just the global cooldown" goes straight to
-- the game too (SetAlphaFromBoolean), so the strip doesn't flicker on every global cooldown.
--
-- Hold Alt and drag to move it; Ctrl+scroll to resize. /stealthui cooldowns for options.

local _, ns = ...
ns.Define("Cooldowns", function() -- runs only while this module is on (see Core.lua, MODULES)

local SPELLS = {
    ROGUE = { "Kick", "Kidney Shot", "Gouge", "Blind", "Vanish", "Evasion", "Sprint", "Adrenaline Rush",
        "Blade Flurry", "Cold Blood", "Preparation", "Premeditation" },
    WARRIOR = { "Pummel", "Shield Bash", "Charge", "Intercept", "Intimidating Shout", "Bloodrage", "Shield Wall",
        "Recklessness", "Retaliation", "Death Wish", "Berserker Rage" },
    MAGE = { "Counterspell", "Blink", "Frost Nova", "Ice Block", "Cold Snap", "Evocation", "Presence of Mind",
        "Arcane Power", "Combustion", "Ice Barrier" },
    PRIEST = { "Psychic Scream", "Fade", "Silence", "Inner Focus", "Power Infusion", "Desperate Prayer" },
    WARLOCK = { "Death Coil", "Howl of Terror", "Shadowburn", "Amplify Curse", "Fel Domination", "Soul Link" },
    DRUID = { "Bash", "Feral Charge", "Barkskin", "Innervate", "Nature's Swiftness", "Tiger's Fury", "Frenzied Regeneration" },
    SHAMAN = { "Earth Shock", "Grounding Totem", "Mana Tide Totem", "Nature's Swiftness", "Elemental Mastery", "Reincarnation" },
    PALADIN = { "Hammer of Justice", "Divine Shield", "Blessing of Protection", "Lay on Hands", "Divine Favor", "Repentance" },
    HUNTER = { "Rapid Fire", "Feign Death", "Freezing Trap", "Scatter Shot", "Intimidation", "Bestial Wrath", "Deterrence" },
}
local SIZE, GAP = 26, 4
local GCD = 1.6 -- anything this short is only the global cooldown

local function Plain(v) if ns.IsSecret(v) then return nil end return v end
local function Clear(cd)
    if cd.Clear then pcall(cd.Clear, cd) elseif CooldownFrame_Clear then CooldownFrame_Clear(cd) end
    if cd.SetAlpha then cd:SetAlpha(1) end
end

local strip = CreateFrame("Frame", "SCUI_Cooldowns", UIParent)
strip:SetSize(SIZE, SIZE)
strip:SetFrameStrata("LOW")
strip:SetMovable(true)
strip:SetClampedToScreen(true)
strip:RegisterForDrag("LeftButton")
strip:SetScript("OnDragStart", function(self) if IsAltKeyDown() then self:StartMoving() end end)
strip:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint()
    ns.db.cooldowns.point = { point, x, y }
end)
strip:EnableMouse(false)
strip:Hide()

local icons = {}
ns.cooldownIcons = icons

local function Flash(ic)
    if ic.flashAnim then ic.flash:Show(); ic.flashAnim:Stop(); ic.flashAnim:Play() end
end

local function NewIcon(i)
    local ic = CreateFrame("Frame", nil, strip)
    ic:SetSize(SIZE, SIZE)
    ic.tex = ic:CreateTexture(nil, "ARTWORK")
    ic.tex:SetAllPoints()
    ic.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local border = ic:CreateTexture(nil, "BACKGROUND")
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0, 0, 0, 0.9)
    ic.cd = CreateFrame("Cooldown", nil, ic, "CooldownFrameTemplate")
    ic.cd:SetAllPoints()
    if ic.cd.SetDrawEdge then ic.cd:SetDrawEdge(false) end
    if ic.cd.SetHideCountdownNumbers then ic.cd:SetHideCountdownNumbers(false) end
    -- ready again: a bright flash over the icon (an animation that plays once)
    ic.flash = ic:CreateTexture(nil, "OVERLAY")
    ic.flash:SetPoint("CENTER")
    ic.flash:SetSize(SIZE * 1.9, SIZE * 1.9)
    ic.flash:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    ic.flash:SetBlendMode("ADD")
    ic.flash:SetVertexColor(1, 0.9, 0.5)
    ic.flash:Hide()
    local ag = ic.flash.CreateAnimationGroup and ic.flash:CreateAnimationGroup()
    if ag then
        local a = ag:CreateAnimation("Alpha")
        if a then a:SetFromAlpha(1); a:SetToAlpha(0); a:SetDuration(0.7) end
        ag:SetScript("OnFinished", function() ic.flash:Hide() end)
        ic.flashAnim = ag
    end
    ic.cd:SetScript("OnCooldownDone", function()
        -- only for a real cooldown we saw start, not the global cooldown
        if ic.longCD then ic.longCD = false; Flash(ic) end
    end)
    icons[i] = ic
    return ic
end

-- The spells you know from your class's list, as { id, icon }.
local function Known()
    local list = {}
    for _, name in ipairs(SPELLS[ns.CLASS or ""] or {}) do
        local id, texture
        if C_Spell and C_Spell.GetSpellInfo then
            local ok, info = pcall(C_Spell.GetSpellInfo, name)
            if ok and info then id, texture = Plain(info.spellID), info.iconID end
        elseif GetSpellInfo then
            local _, _, tex, _, _, _, sid = GetSpellInfo(name)
            id, texture = sid, tex
        end
        if id and (not IsPlayerSpell or IsPlayerSpell(id)) then
            table.insert(list, { id = id, icon = texture, name = name })
        end
    end
    return list
end

local shown = 0
local function Layout()
    local list = ns.db.cooldowns.enabled and Known() or {}
    shown = #list
    for i, sp in ipairs(list) do
        local ic = icons[i] or NewIcon(i)
        ic.spell = sp.id
        ic.tex:SetTexture(sp.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        ic:ClearAllPoints()
        ic:SetPoint("LEFT", strip, "LEFT", (i - 1) * (SIZE + GAP), 0)
        ic:Show()
    end
    for i = #list + 1, #icons do icons[i]:Hide(); icons[i].spell = nil end
    strip:SetWidth(math.max(SIZE, shown * (SIZE + GAP) - GAP))
end

-- One spell's cooldown onto its icon. Returns true if it's on a real (longer than global) cooldown.
local function Apply(ic)
    local cd = ic.cd
    if not (C_Spell and C_Spell.GetSpellCooldown) then
        if GetSpellCooldown then
            local start, dur = GetSpellCooldown(ic.spell)
            if start and dur and dur > GCD then cd:SetCooldown(start, dur); ic.longCD = true; return true end
        end
        Clear(cd); return false
    end
    local ok, info = pcall(C_Spell.GetSpellCooldown, ic.spell)
    if not ok or not info then Clear(cd); return false end
    local start, dur = Plain(info.startTime), Plain(info.duration)
    if start and dur then
        if dur > GCD then
            cd:SetAlpha(1)
            cd:SetCooldown(start, dur)
            ic.longCD = true
            return true
        end
        Clear(cd)
        return false
    end
    -- hidden values: give them to the game, and let it hide the swipe on a global cooldown
    pcall(cd.SetCooldown, cd, info.startTime, info.duration)
    if info.isOnGCD ~= nil and cd.SetAlphaFromBoolean then pcall(cd.SetAlphaFromBoolean, cd, info.isOnGCD, 0, 1) end
    return false
end

local function Update()
    if shown == 0 then strip:Hide() return end
    local cooling = false
    for i = 1, shown do
        if Apply(icons[i]) then cooling = true end
    end
    local fight = Plain(UnitAffectingCombat("player")) and true or false
    strip:SetShown(fight or cooling)
end
ns.UpdateCooldownStrip = Update

local queued = false
local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.1, function() queued = false; Update() end)
end

local function Place()
    local p = ns.db.cooldowns.point
    strip:ClearAllPoints()
    if p then
        strip:SetPoint(p[1], UIParent, p[1], p[2], p[3])
    elseif _G.SCUI_SliceDice and ns.IsClass("ROGUE") then
        strip:SetPoint("TOP", _G.SCUI_SliceDice, "BOTTOM", 0, -6)
    elseif _G.SCUI_HUD then
        strip:SetPoint("TOP", _G.SCUI_HUD, "BOTTOM", 0, -8)
    else
        strip:SetPoint("CENTER", UIParent, "CENTER", 0, -280)
    end
end

-- Hold Alt over it to drag (the rest of the time clicks pass straight through).
ns.On("MODIFIER_STATE_CHANGED", function()
    if InCombatLockdown() then return end
    strip:EnableMouse(IsAltKeyDown() and true or false)
end)
ns.On("SPELL_UPDATE_COOLDOWN", Soon)
for _, ev in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do ns.On(ev, Soon) end
for _, ev in ipairs({ "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP" }) do
    ns.On(ev, function() Layout(); Soon() end)
end
ns.OnLoad(function()
    Place()
    ns.Scalable(strip, "cooldowns", function(point, x, y) ns.db.cooldowns.point = { point, x, y } end)
end)

ns.Command("cooldowns", function(rest)
    local arg = string.lower(rest or "")
    if arg == "reset" then
        ns.db.cooldowns.point = nil
        Place()
        ns.Print("Cooldown strip moved back.")
        return
    end
    ns.db.cooldowns.enabled = not ns.db.cooldowns.enabled
    Layout(); Update()
    ns.Print("Cooldown strip: " .. ns.OnOff(ns.db.cooldowns.enabled) .. ". (/stealthui cooldowns reset moves it back; Alt-drag to move)")
end, "your big cooldowns in a row under your character (reset)", 8)

end)
