-- StealthCombatUI — Lockpicking tumblers
-- While Pick Lock casts (from the lockpicking window, a door, a chest), a lock appears above
-- the cast bar, seen from the side: five pin stacks clicking up to the shear line one by one
-- over the cast. Picked, the plug turns with a heavier clack and it fades; interrupted, the
-- pins drop with a rattle. Only for show: the spell does the work.
--
-- Sounds (made by tools/music/lock_sounds.py): Sounds\lock_click.ogg for each pin,
-- lock_open.ogg as it turns, lock_fail.ogg as the pins drop. "Tumbler sounds" turns them off.

local _, ns = ...
ns.Define("Tumblers", function() -- runs only while this module is on (see Core.lua, MODULES)

local T = {}
ns.Tumblers = T

local PICK_LOCK = 1804
local PINS = 5
local SOUNDS = "Interface\\AddOns\\StealthCombatUI\\Sounds\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local W, H = 230, 92
local PIN_W, GAP = 14, 30
local SHEAR = 40      -- the shear line, up from the lock's bottom
local SET_LIFT = 7    -- how far a pin rises when it sets: the gap between its pins onto the shear line
local LINGER = 0.9    -- seconds it stays after it's picked or fails, before fading
local FADE = 0.5

local function Sound(name)
    if ns.db.tumblers and ns.db.tumblers.sound == false then return end
    pcall(PlaySoundFile, SOUNDS .. name, "SFX")
end

local function Rect(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(WHITE)
    t:SetVertexColor(r, g, b, a or 1)
    return t
end

-- === THE LOCK =================================================================

local f = CreateFrame("Frame", nil, UIParent)
f:SetSize(W, H)
f:SetFrameStrata("HIGH")
f:Hide()
T.frame = f

local function Place()
    f:ClearAllPoints()
    local bar = _G.PlayerCastingBarFrame or _G.CastingBarFrame
    if bar and bar.IsShown and bar:IsShown() then
        f:SetPoint("BOTTOM", bar, "TOP", 0, 22)
    else
        f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 250)
    end
end

-- the housing (above the shear line) and the plug (below it), with a dark backing plate
local plate = Rect(f, "BACKGROUND", 0.04, 0.04, 0.05, 0.82)
plate:SetAllPoints()
local housing = Rect(f, "BORDER", 0.30, 0.31, 0.33)
housing:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, SHEAR)
housing:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -8)
local plug = Rect(f, "BORDER", 0.52, 0.53, 0.55)
plug:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 10, SHEAR)
plug:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 10)
local shear = Rect(f, "ARTWORK", 0.85, 0.72, 0.38, 0.55)
shear:SetHeight(1)
shear:SetPoint("LEFT", f, "BOTTOMLEFT", 10, SHEAR)
shear:SetPoint("RIGHT", f, "BOTTOMRIGHT", -10, SHEAR)
local keyway = Rect(f, "ARTWORK", 0.08, 0.08, 0.09)
keyway:SetSize(W - 40, 6)
keyway:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 16)
-- the gleam as the plug turns
local turn = Rect(f, "OVERLAY", 1, 0.82, 0.45, 0)
turn:SetPoint("TOPLEFT", plug, "TOPLEFT")
turn:SetPoint("BOTTOMRIGHT", plug, "BOTTOMRIGHT")
turn:SetBlendMode("ADD")

-- each pin stack: a brass key pin under a steel driver pin, in its channel, a spring above
T.pins = {}
local firstX = (W - (PINS - 1) * GAP) / 2
for i = 1, PINS do
    local x = firstX + (i - 1) * GAP
    local channel = Rect(f, "ARTWORK", 0.10, 0.10, 0.11)
    channel:SetSize(PIN_W + 4, H - 30)
    channel:SetPoint("BOTTOM", f, "BOTTOMLEFT", x, 22)
    local spring = Rect(f, "ARTWORK", 0.62, 0.62, 0.64, 0.8)
    spring:SetSize(2, 1)
    local driver = Rect(f, "OVERLAY", 0.78, 0.79, 0.82)
    driver:SetSize(PIN_W, 18)
    local key = Rect(f, "OVERLAY", 0.78, 0.60, 0.26)
    key:SetSize(PIN_W, 12 + (i * 7) % 9) -- each key pin its own length
    T.pins[i] = { x = x, key = key, driver = driver, spring = spring, lift = 0, want = 0, set = false }
end

-- Where a pin stack sits. Resting, the driver pin reaches down across the shear line and jams
-- the plug; set, it's lifted so the gap between the two pins lands on the line.
local function Lay(p)
    local keyTop = SHEAR - 7 + p.lift
    p.key:ClearAllPoints()
    p.key:SetPoint("TOP", f, "BOTTOMLEFT", p.x, keyTop)
    p.driver:ClearAllPoints()
    p.driver:SetPoint("BOTTOM", f, "BOTTOMLEFT", p.x, keyTop)
    local springBottom = keyTop + 18
    p.spring:ClearAllPoints()
    p.spring:SetPoint("BOTTOM", f, "BOTTOMLEFT", p.x, springBottom)
    p.spring:SetHeight(math.max(1, H - 10 - springBottom))
end

-- === A CAST ===================================================================

local cast -- { start, finish, done, doneAt, ok }

local function Reset()
    T.opened = false
    turn:SetAlpha(0)
    f:SetAlpha(1)
    for _, p in ipairs(T.pins) do
        p.set, p.lift, p.want = false, 0, 0
        p.key:SetVertexColor(0.78, 0.60, 0.26)
        Lay(p)
    end
end

local function Start()
    local _, _, _, startMs, endMs = UnitCastingInfo("player")
    local now = GetTime()
    local start = startMs and startMs / 1000 or now
    local finish = endMs and endMs / 1000 or now + 5
    if finish <= start then finish = start + 5 end
    cast = { start = start, finish = finish }
    Reset()
    Place()
    f:Show()
end

local function SetPin(p)
    if p.set then return end
    p.set, p.want = true, SET_LIFT
    p.key:SetVertexColor(0.95, 0.78, 0.38)
    Sound("lock_click.ogg")
end

local function Finish(ok)
    if not cast or cast.done then return end
    cast.done, cast.doneAt, cast.ok = true, GetTime(), ok
    if ok then
        for _, p in ipairs(T.pins) do
            if not p.set then p.set, p.want = true, SET_LIFT; p.key:SetVertexColor(0.95, 0.78, 0.38) end
        end
        T.opened = true
        turn:SetAlpha(0.55)
        Sound("lock_open.ogg")
    else
        for _, p in ipairs(T.pins) do
            p.set, p.want = false, 0
            p.key:SetVertexColor(0.78, 0.60, 0.26)
        end
        Sound("lock_fail.ogg")
    end
end
T.Finish = Finish

f:SetScript("OnUpdate", function(_, elapsed)
    if not cast then return end
    local now = GetTime()
    if not cast.done then
        -- pins set one by one, spread over the cast (the last a little before it ends)
        local k = (now - cast.start) / (cast.finish - cast.start)
        local due = math.min(PINS, math.floor(k * (PINS + 1)))
        for i = 1, due do SetPin(T.pins[i]) end
        if now > cast.finish + 1.5 then Finish(false) end -- no word of how it went: let it drop
    end
    -- pins slide toward where they want to be; a failed lock rattles
    local step = math.min(1, (elapsed or 0.016) * 22)
    for _, p in ipairs(T.pins) do
        local jitter = (cast.done and not cast.ok and now - cast.doneAt < 0.25) and (math.random() - 0.5) * 3 or 0
        p.lift = p.lift + (p.want - p.lift) * step
        local was = p.lift
        p.lift = p.lift + jitter
        Lay(p)
        p.lift = was
    end
    if cast.done then
        local t = now - cast.doneAt
        if cast.ok then turn:SetAlpha(math.max(0, 0.55 - t * 0.9)) end
        if t >= LINGER + FADE then
            f:Hide()
            cast = nil
        elseif t >= LINGER then
            f:SetAlpha(1 - (t - LINGER) / FADE)
        end
    end
end)

local function IsPickLock(unit, spellID)
    return unit == "player" and not ns.IsSecret(spellID) and spellID == PICK_LOCK
end

ns.On("UNIT_SPELLCAST_START", function(_, unit, _, spellID) if IsPickLock(unit, spellID) then Start() end end)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID) if IsPickLock(unit, spellID) then Finish(true) end end)
ns.On("UNIT_SPELLCAST_INTERRUPTED", function(_, unit, _, spellID) if IsPickLock(unit, spellID) then Finish(false) end end)
ns.On("UNIT_SPELLCAST_FAILED", function(_, unit, _, spellID) if IsPickLock(unit, spellID) and cast then Finish(false) end end)

-- A look at it: a five-second pick that succeeds.
ns.Command("tumblers", function()
    local now = GetTime()
    cast = { start = now, finish = now + 5 }
    Reset(); Place(); f:Show()
    C_Timer.After(5, function() Finish(true) end)
end, "lockpicking tumblers: watch a lock being picked", 57)

end)
