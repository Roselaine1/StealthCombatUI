-- StealthCombatUI — Slice and Dice over the mob you hover (rogues)
-- Hover a mob you can attack (or with nothing hovered, your target) and the Slice and Dice icon
-- shows just above its nameplate (or by your cursor, when it has none), with the seconds your buff
-- has left written on it: white, yellow under 6 seconds, red and pulsing under 3. In a fight
-- without it, the icon is greyed and says "off".

local _, ns = ...
ns.Define("SliceTimer", function() -- runs only while this module is on (see Core.lua, MODULES)

local ST = {}
ns.SliceTimer = ST

local RANKS = { 5171, 6774 } -- Slice and Dice, ranks 1 and 2
local ICON = 132306

local function SpellName()
    for _, id in ipairs(RANKS) do
        local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
        if n then return n end
    end
    return "Slice and Dice"
end

local function IsSnD(id, name, wanted)
    if not ns.IsSecret(id) and (id == RANKS[1] or id == RANKS[2]) then return true end
    return not ns.IsSecret(name) and name == wanted
end

-- Your Slice and Dice buff, checked whichever way this client allows: by spell ID, by name, going
-- through your buffs one by one, or the old UnitBuff. Returns seconds left (true: it's on but the
-- game hides the time; nil: it's off), and its icon.
local function Left()
    local name = SpellName()
    local A = C_UnitAuras
    local exp, icon, found
    local function take(d)
        if d then found, exp, icon = true, d.expirationTime, d.icon end
        return d ~= nil
    end
    if A then
        if A.GetPlayerAuraBySpellID then
            for _, id in ipairs(RANKS) do
                local ok, d = pcall(A.GetPlayerAuraBySpellID, id)
                if ok and take(d) then break end
            end
        end
        if not found and A.GetAuraDataBySpellName then
            local ok, d = pcall(A.GetAuraDataBySpellName, "player", name, "HELPFUL")
            if ok then take(d) end
        end
        local byIndex = A.GetBuffDataByIndex or A.GetAuraDataByIndex
        if not found and byIndex then
            for i = 1, 40 do
                local ok, d
                if A.GetBuffDataByIndex then ok, d = pcall(A.GetBuffDataByIndex, "player", i)
                else ok, d = pcall(A.GetAuraDataByIndex, "player", i, "HELPFUL") end
                if not ok or not d then break end
                if IsSnD(d.spellId, d.name, name) then take(d) break end
            end
        end
    end
    if not found and UnitBuff then
        for i = 1, 40 do
            local ok, bName, bIcon, _, _, _, bExp, _, _, _, bID = pcall(UnitBuff, "player", i)
            if not ok or not bName then break end
            if IsSnD(bID, bName, name) then found, exp, icon = true, bExp, bIcon break end
        end
    end
    if not found then return nil end
    if ns.IsSecret(exp) or type(exp) ~= "number" or exp == 0 then return true, icon end
    return math.max(0, exp - GetTime()), icon
end

-- The Slice and Dice icon, with the seconds left written on it.
local SIZE = 30
local f = CreateFrame("Frame", "SCUI_SliceTimer", UIParent)
f:SetSize(SIZE, SIZE)
f:SetFrameStrata("HIGH")
f.icon = f:CreateTexture(nil, "ARTWORK")
f.icon:SetAllPoints()
f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
f.icon:SetTexture(ICON)
f.rim = f:CreateTexture(nil, "OVERLAY", nil, 1)
f.rim:SetPoint("TOPLEFT", -1, 1)
f.rim:SetPoint("BOTTOMRIGHT", 1, -1)
f.rim:SetColorTexture(0, 0, 0, 0.9)
f.rim:SetDrawLayer("BACKGROUND")
f.text = f:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
f.text:SetPoint("CENTER", f.icon, "CENTER", 0, 0)
if f.text.SetShadowOffset then f.text:SetShadowOffset(1, -1) end
f:Hide()
ST.frame = f

-- The mob to show it over: the one under your mouse, or else your target.
local function Mob()
    if UnitExists("mouseover") and UnitCanAttack("player", "mouseover") then return "mouseover" end
    if UnitExists("target") and UnitCanAttack("player", "target") then return "target" end
end

local pulse = 0
local function Update(elapsed)
    local unit = ns.db.sliceTimer and ns.db.sliceTimer.enabled and Mob()
    if not unit then f:Hide() return end
    local left, icon = Left()
    local inFight = UnitAffectingCombat("player")
    if not left and not inFight then f:Hide() return end
    -- where: just above the mob's nameplate, or by the cursor
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
    f:ClearAllPoints()
    if plate then
        f:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    else
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale() or 1
        f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale + 14, y / scale + 14)
    end
    f.icon:SetTexture((not ns.IsSecret(icon) and icon) or ICON)
    f.low = nil
    if not left then
        f.text:SetText("|cffff5050off|r")
        f.icon:SetDesaturated(true)
        f:SetAlpha(1)
    elseif left == true then
        f.text:SetText("")
        f.icon:SetDesaturated(false)
        f:SetAlpha(1)
    else
        f.icon:SetDesaturated(false)
        local color = left < 3 and "ff4040" or left < 6 and "ffd100" or "ffffff"
        f.text:SetText(("|cff%s%s|r"):format(color, left < 10 and ("%.1f"):format(left) or tostring(math.floor(left))))
        if left < 3 then
            f.low = true
            pulse = pulse + (elapsed or 0)
            f:SetAlpha(0.55 + 0.45 * math.abs(math.sin(pulse * 5)))
        else
            f:SetAlpha(1)
        end
    end
    f:Show()
end
ST.Update = Update

local watcher = CreateFrame("Frame")
local acc = 0
watcher:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    if acc < 0.1 then return end
    Update(acc)
    acc = 0
end)
ns.On("PLAYER_TARGET_CHANGED", function() Update(0) end)
ns.On("UPDATE_MOUSEOVER_UNIT", function() Update(0) end)

end)
