-- StealthCombatUI — Lockpicking tumblers
-- While Pick Lock casts (from the lockpicking window, a door, a chest), a lock appears above
-- the cast bar, seen from the side: five pin stacks clicking up to the shear line one by one
-- over the cast. Picked, the plug turns with a heavier clack and it fades; interrupted, the
-- pins drop with a rattle. Only for show: the spell does the work.
--
-- Sounds (made by tools/music/lock_sounds.py): Sounds\lock_click.ogg for each pin,
-- lock_open.ogg as it turns, lock_fail.ogg as the pins drop, at "Tumbler volume". The art is
-- rendered in code by tools/art/render_assets.py.

local _, ns = ...
ns.Define("Tumblers", function() -- runs only while this module is on (see Core.lua, MODULES)

local T = {}
ns.Tumblers = T

local PICK_LOCK = 1804
local PINS = 5
local WHITE = "Interface\\Buttons\\WHITE8X8"
local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local W, H = 230, 92
local PIN_W, GAP = 14, 30
local SHEAR = 40      -- the shear line, up from the lock's bottom
local SET_LIFT = 7    -- how far a pin rises when it sets: the gap between its pins onto the shear line
local LINGER = 0.9    -- seconds it stays after it's picked or fails, before fading
local FADE = 0.5

local function Sound(name)
    ns.PlayEffect(name, ns.db.tumblers and ns.db.tumblers.volume, "SFX")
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

-- The art (tools/art/render_assets.py): shaded steel and brass, at twice the size it shows.
local function Art(parent, layer, file, w, h, tw, th, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub or 0)
    t:SetTexture(TEX .. file)
    t:SetTexCoord(0, w * 2 / tw, 0, h * 2 / th)
    return t
end

-- the backing plate, the steel housing (above the shear line, its five pin chambers) and the
-- brass plug (below it, with the keyway and the chambers' lower ends)
local plate = Art(f, "BACKGROUND", "lock_plate", W, H, 512, 256)
plate:SetAllPoints()
local housing = Art(f, "BORDER", "lock_housing", 210, 44, 512, 128)
housing:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, SHEAR)
housing:SetSize(210, 44)
local plug = Art(f, "BORDER", "lock_plug", 210, 30, 512, 64)
plug:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 10, 10)
plug:SetSize(210, 30)
-- the gleam as the plug turns
local turn = Rect(f, "OVERLAY", 1, 0.82, 0.45, 0)
turn:SetPoint("TOPLEFT", plug, "TOPLEFT")
turn:SetPoint("BOTTOMRIGHT", plug, "BOTTOMRIGHT")
turn:SetBlendMode("ADD")
turn:SetDrawLayer("OVERLAY", 7)

-- each pin stack: a brass key pin under a steel driver pin, a spring above
T.pins = {}
local firstX = (W - (PINS - 1) * GAP) / 2
local UNSET, SET = 0.86, 1 -- the key pins catch the light once they're set
for i = 1, PINS do
    local x = firstX + (i - 1) * GAP
    local spring = Art(f, "ARTWORK", "lock_spring", 10, 64, 32, 128)
    spring:SetWidth(10)
    local driver = Art(f, "OVERLAY", "lock_driver", 14, 18, 32, 64)
    driver:SetSize(PIN_W, 18)
    local key = Art(f, "OVERLAY", "lock_keypin", 14, 24, 32, 64)
    key:SetSize(PIN_W, 12 + (i * 7) % 9) -- each key pin its own length
    key:SetVertexColor(UNSET, UNSET, UNSET)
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
        p.key:SetVertexColor(UNSET, UNSET, UNSET)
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
    p.key:SetVertexColor(SET, SET, SET)
    Sound("lock_click.ogg")
end

local function Finish(ok)
    if not cast or cast.done then return end
    cast.done, cast.doneAt, cast.ok = true, GetTime(), ok
    if ok then
        for _, p in ipairs(T.pins) do
            if not p.set then p.set, p.want = true, SET_LIFT; p.key:SetVertexColor(SET, SET, SET) end
        end
        T.opened = true
        turn:SetAlpha(0.55)
        Sound("lock_open.ogg")
    else
        for _, p in ipairs(T.pins) do
            p.set, p.want = false, 0
            p.key:SetVertexColor(UNSET, UNSET, UNSET)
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
