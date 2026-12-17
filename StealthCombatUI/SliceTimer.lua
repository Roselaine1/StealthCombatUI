-- StealthCombatUI — Slice and Dice over the mob you hover (rogues)
-- Hover a mob you can attack and how long your Slice and Dice has left shows just above its
-- nameplate (or by your cursor, when it has none): white with plenty left, yellow under 6
-- seconds, red and pulsing under 3. In a fight with it off, it says "SnD off".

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

-- Seconds left on Slice and Dice (nil: it's off; true: it's on but the game hides the time).
local function Left()
    local name = SpellName()
    local A = C_UnitAuras
    local data
    if A and A.GetAuraDataBySpellName then
        local ok, d = pcall(A.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if ok then data = d end
    end
    if not data and A and A.GetAuraDataByIndex then
        for i = 1, 40 do
            local ok, d = pcall(A.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok or not d then break end
            local id = d.spellId
            if not ns.IsSecret(id) and (id == RANKS[1] or id == RANKS[2]) then data = d break end
        end
    end
    if not data then return nil end
    local exp = data.expirationTime
    if ns.IsSecret(exp) or type(exp) ~= "number" or exp == 0 then return true, data.icon end
    return math.max(0, exp - GetTime()), data.icon
end

local f = CreateFrame("Frame", "SCUI_SliceTimer", UIParent)
f:SetSize(64, 18)
f:SetFrameStrata("HIGH")
f.icon = f:CreateTexture(nil, "ARTWORK")
f.icon:SetSize(16, 16)
f.icon:SetPoint("LEFT")
f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
f.icon:SetTexture(ICON)
f.text = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
f.text:SetPoint("LEFT", f.icon, "RIGHT", 4, 0)
f:Hide()
ST.frame = f

local function Hovering()
    return UnitExists("mouseover") and UnitCanAttack("player", "mouseover")
end

local pulse = 0
local function Update(elapsed)
    if not (ns.db.sliceTimer and ns.db.sliceTimer.enabled) or not Hovering() then f:Hide() return end
    local left, icon = Left()
    local inFight = UnitAffectingCombat("player")
    if not left and not inFight then f:Hide() return end
    -- where: just above the mob's nameplate, or by the cursor
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit("mouseover")
    f:ClearAllPoints()
    if plate then
        f:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    else
        local x, y = GetCursorPosition()
        local scale = UIParent:GetEffectiveScale() or 1
        f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale + 14, y / scale + 14)
    end
    f.icon:SetTexture(icon or ICON)
    f.low = nil
    if not left then
        f.text:SetText("|cff999999SnD off|r")
        f.icon:SetDesaturated(true)
        f:SetAlpha(1)
    elseif left == true then
        f.text:SetText("|cffffffffSnD|r")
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
ns.On("UPDATE_MOUSEOVER_UNIT", function() Update(0) end)

end)
