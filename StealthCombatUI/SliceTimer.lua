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

-- Slice and Dice's spell numbers: the standard ranks, plus whatever number your spellbook has for
-- it (Forever can use its own).
local ids
local function SnDIDs()
    if ids then return ids end
    ids = { [RANKS[1]] = true, [RANKS[2]] = true }
    local list = { RANKS[1], RANKS[2] }
    local S = C_Spell
    if S and S.GetSpellInfo then
        local ok, info = pcall(S.GetSpellInfo, SpellName())
        local id = ok and type(info) == "table" and info.spellID
        if id and not ns.IsSecret(id) and not ids[id] then ids[id] = true table.insert(list, 1, id) end
    end
    ids.list = list
    return ids
end
function ST.Relearn() ids = nil end
ns.On("SPELLS_CHANGED", function() ids = nil end)

-- Is this buff Slice and Dice? By spell number, by name, or (when the game hides those in a
-- fight) by its icon.
local function IsSnD(id, name, wanted, icon)
    if not ns.IsSecret(id) and id and SnDIDs()[id] then return true end
    if not ns.IsSecret(name) and name == wanted then return true end
    return not ns.IsSecret(icon) and icon == ICON
end

-- Your Slice and Dice buff, checked whichever way this client allows: by spell ID, by name, going
-- through your buffs one by one, or the old UnitBuff. Returns seconds left (true: it's on but the
-- game hides the time; nil: it's off), and its icon.
local function Left()
    local name = SpellName()
    local A = C_UnitAuras
    ST.hidden = false
    local exp, icon, found, aura
    local function take(d)
        if d then found, exp, icon, aura = true, d.expirationTime, d.icon, d end
        return d ~= nil
    end
    if A then
        if A.GetPlayerAuraBySpellID then
            for _, id in ipairs(SnDIDs().list) do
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
                if IsSnD(d.spellId, d.name, name, d.icon) then take(d) break end
                if ns.IsSecret(d.spellId) and ns.IsSecret(d.name) and ns.IsSecret(d.icon) then ST.hidden = true end
            end
        end
    end
    if not found and UnitBuff then
        for i = 1, 40 do
            local ok, bName, bIcon, _, _, _, bExp, _, _, _, bID = pcall(UnitBuff, "player", i)
            if not ok or not bName then break end
            if IsSnD(bID, bName, name, bIcon) then found, exp, icon = true, bExp, bIcon break end
        end
    end
    if not found then return nil end
    if ns.IsSecret(exp) or type(exp) ~= "number" or exp == 0 then return true, icon, aura end
    if aura and not ns.IsSecret(aura.duration) and type(aura.duration) == "number" then ST.Learn(aura.duration) end
    return math.max(0, exp - GetTime()), icon, aura
end

-- === WHEN THE GAME HIDES THE TIME =============================================
-- In a fight the game can hide a buff's end time from addons. Then the time is counted from your
-- cast: how long Slice and Dice lasts for the combo points you spent, learnt from your own buff
-- whenever its time is shown (so your talents are counted), or else the usual 9 seconds plus 3
-- a point.
local lastCP, castAt, castCP = 0, nil, nil
function ST.Learn(duration)
    if castCP and castAt and GetTime() - castAt < 2 and duration > 0 then
        ns.charDB.sndDuration = ns.charDB.sndDuration or {}
        ns.charDB.sndDuration[castCP] = duration
    end
end
local function LastsFor(cp)
    local learnt = ns.charDB.sndDuration and ns.charDB.sndDuration[cp]
    return learnt or (6 + 3 * math.max(1, cp))
end
ns.On("UNIT_POWER_UPDATE", function(_, unit)
    if unit ~= "player" then return end
    local cp = UnitPower("player", 4)
    if not ns.IsSecret(cp) and type(cp) == "number" and cp > 0 then lastCP = cp end
end)
function ST.ForgetCast() castAt, castCP = nil, nil end
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" or ns.IsSecret(spellID) or not spellID then return end
    local nm = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    if SnDIDs()[spellID] or (nm and not ns.IsSecret(nm) and nm == SpellName()) then
        castAt, castCP = GetTime(), math.max(1, lastCP)
        lastCP = 0
    end
end)
local function FromCast()
    if not castAt then return nil end
    local left = castAt + LastsFor(castCP or 1) - GetTime()
    return left > 0 and left or nil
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
-- the game's own countdown on the icon: runs even when the time is hidden from addons
f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
f.cd:SetAllPoints(f.icon)
if f.cd.SetReverse then f.cd:SetReverse(true) end
if f.cd.SetDrawEdge then f.cd:SetDrawEdge(false) end
if f.cd.SetHideCountdownNumbers then f.cd:SetHideCountdownNumbers(true) end
f.textHolder = CreateFrame("Frame", nil, f)
f.textHolder:SetAllPoints()
f.textHolder:SetFrameLevel((f:GetFrameLevel() or 1) + 5)
f.text = f.textHolder:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
f.text:SetPoint("CENTER", f.icon, "CENTER", 0, 0)
if f.text.SetShadowOffset then f.text:SetShadowOffset(1, -1) end
f:Hide()
ST.frame = f

-- A unit's nameplate: the game's quick lookup, or else whichever plate on screen is that unit.
local function PlateOf(unit)
    local P = C_NamePlate
    if not P then return nil end
    local plate = P.GetNamePlateForUnit and P.GetNamePlateForUnit(unit)
    if plate then return plate end
    for _, p in ipairs(P.GetNamePlates and P.GetNamePlates() or {}) do
        local token = p.namePlateUnitToken
        if type(token) ~= "string" and type(p.UnitFrame) == "table" then token = p.UnitFrame.unit end
        if type(token) == "string" then
            local ok, same = pcall(UnitIsUnit, token, unit)
            if ok and not ns.IsSecret(same) and same then return p end
        end
    end
end

-- The mob to show it over: the one under your mouse, or else your target.
local function Mob()
    if UnitExists("mouseover") and UnitCanAttack("player", "mouseover") then return "mouseover" end
    if UnitExists("target") and UnitCanAttack("player", "target") then return "target" end
end

local pulse = 0
local function Update(elapsed)
    local unit = ns.db.sliceTimer and ns.db.sliceTimer.enabled and Mob()
    if not unit then f:Hide() return end
    local left, icon, aura = Left()
    local inFight = UnitAffectingCombat("player")
    -- not found among your buffs: timed from your cast if you cast it; and when the game hid
    -- every buff's details, don't claim it's off
    if not left then
        left = FromCast()
        if not left and ST.hidden then f:Hide() return end
    end
    if not left and not inFight then f:Hide() return end
    -- where: just above the mob's nameplate; with no nameplate, a fixed spot above your character
    local plate = PlateOf(unit)
    f:ClearAllPoints()
    if plate then
        f:SetPoint("BOTTOM", plate, "TOP", 0, 2)
    else
        f:SetPoint("BOTTOM", UIParent, "CENTER", 0, 160)
    end
    -- the time hidden: the game's own countdown on the icon, or counted from your cast
    local gameCounts = false
    if left == true then
        local A, id = C_UnitAuras, aura and aura.auraInstanceID
        if A and A.GetAuraDuration and id and not ns.IsSecret(id) and f.cd.SetCooldownFromDurationObject then
            local ok, d = pcall(A.GetAuraDuration, "player", id)
            if ok and d then
                pcall(f.cd.SetCooldownFromDurationObject, f.cd, d)
                gameCounts = true
            end
        end
        if not gameCounts then left = FromCast() or true end
    elseif type(left) == "number" and aura and not ns.IsSecret(aura.duration) and type(aura.duration) == "number" then
        pcall(f.cd.SetCooldown, f.cd, GetTime() + left - aura.duration, aura.duration)
    end
    if f.cd.SetHideCountdownNumbers then f.cd:SetHideCountdownNumbers(not gameCounts) end
    f.cd:SetShown(left ~= nil)
    f.icon:SetTexture((not ns.IsSecret(icon) and icon) or ICON)
    f.low = nil
    if not left then
        f.text:SetText("|cffff5050off|r")
        f.icon:SetDesaturated(true)
        f:SetAlpha(1)
    elseif left == true or gameCounts then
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
