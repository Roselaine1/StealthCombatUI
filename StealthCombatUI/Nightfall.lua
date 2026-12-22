-- StealthCombatUI — Nightfall pop-up (warlocks)
-- When Nightfall procs (the Shadow Trance buff: your next Shadow Bolt is instant), a living
-- shadow mist coils round your character: near-black violet smoke with a faint fel-green glow
-- inside, rising from the ground round your feet and curling up your sides, always moving. It
-- billows in, swirls and breathes while the buff lasts (quicker in its last 3 seconds when the game
-- shows the time), and disperses outward and up once your instant Shadow Bolt uses it. Like the
-- spell alerts of later expansions, but your own: a soft base mist drawn in code
-- (tools/art/nightfall_art.py), curling wisps cut from Rose's own smoke clip
-- (tools/art/nightfall_wisps.py), and a whoosh (tools/music/nightfall_sound.py).
--
-- How it knows (whichever the game allows):
--   1. your buffs: Shadow Trance by spell number, name or icon (C_UnitAuras, then UnitBuff)
--   2. when a fight hides your buffs' details: Shadow Bolt's cast time (0 = instant = the proc)
--   3. the game's own glow on Shadow Bolt (SPELL_ACTIVATION_OVERLAY_GLOW_SHOW/HIDE), if it has one
--   Any of them saying it's up shows it (a fight can drop the buff from the list addons see); the
--   glow counts only when the buffs can't be read. Casting Shadow Bolt ends it at once, and if it
--   comes back within a second it fades in quietly, without a second burst or whoosh. When nothing can be read it keeps what it last saw, and
--   never stays longer than Shadow Trance's 10 seconds. A hidden (secret) value is never
--   compared or counted with: it's treated as "can't tell".
-- If the game shows its own spell alert for Shadow Trance (SPELL_ACTIVATION_OVERLAY_SHOW), this
-- one steps aside so it's never doubled ("Step aside for the game's own alert" in settings). That
-- alert never sticks: it's cleared when its end comes with an unreadable spell number, on a
-- loading screen, and when the buff ends.
--
-- Only a plain frame on UIParent, never protected, so nothing taints. Its OnUpdate is set only
-- while it shows and cleared when it hides: nothing runs per frame the rest of the time.

local _, ns = ...
ns.Define("Nightfall", function() -- runs only while this module is on (see Core.lua, MODULES)

local N = {}
ns.Nightfall = N

local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local TRANCE = 17941   -- Shadow Trance, the buff Nightfall gives
local TRANCE_ICON = 136223 -- Spell_Shadow_Twilight
local LASTS = 10       -- Shadow Trance's duration
local SHADOW_BOLT = { 686, 695, 705, 1088, 1106, 7641, 11659, 11660, 11661, 25307 } -- ranks 1-10
local IN, OUT, TEST = 0.40, 0.50, 4.5
local PI2 = math.pi * 2

local function DB() return ns.db.nightfall end
local function S(fn, ...) -- a game call that may be missing or error: its first result, or nil
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return v end
end

-- === SPELLS ===================================================================

local names, boltIDs
local function Learn()
    local G = C_Spell and C_Spell.GetSpellName
    names = { trance = ns.Hidden.Str(S(G, TRANCE)) or "Shadow Trance", bolt = ns.Hidden.Str(S(G, 686)) or "Shadow Bolt" }
    boltIDs = {}
    for _, id in ipairs(SHADOW_BOLT) do boltIDs[id] = true end
    local info = C_Spell and S(C_Spell.GetSpellInfo, names.bolt) -- Forever's own number in your spellbook
    local id = type(info) == "table" and ns.Hidden.Num(info.spellID)
    if id then boltIDs[id] = true end
end
Learn()
ns.On("SPELLS_CHANGED", function() Learn() end)

local function IsBolt(spellID)
    local id = ns.Hidden.Num(spellID)
    if not id then return false end
    if boltIDs[id] then return true end
    local nm = C_Spell and ns.Hidden.Str(S(C_Spell.GetSpellName, id))
    return nm == names.bolt
end
local function IsTranceID(spellID)
    local id = ns.Hidden.Num(spellID)
    if not id then return false end
    if id == TRANCE then return true end
    local nm = C_Spell and ns.Hidden.Str(S(C_Spell.GetSpellName, id))
    return nm == names.trance
end

-- Is this buff Shadow Trance? By number, name or icon, whichever isn't hidden.
local function IsTrance(id, name, icon)
    if ns.Hidden.Num(id) == TRANCE then return true end
    if ns.Hidden.Str(name) == names.trance then return true end
    return ns.Hidden.Num(icon) == TRANCE_ICON
end

-- === IS IT UP? ================================================================

-- From your buffs: true (with its end time, when shown), false, or nil when the game hides them.
local function FromAuras()
    local A = C_UnitAuras
    local hidden, asked = false, false
    local function found(d) return true, ns.Hidden.Num(d.expirationTime) end
    if A and A.GetPlayerAuraBySpellID then
        local ok, d = pcall(A.GetPlayerAuraBySpellID, TRANCE)
        if ok and type(d) == "table" then return found(d) end
        if ok and d == nil then return false end -- a plain answer: not on (no need to go through them all)
    end
    local byIndex = A and (A.GetBuffDataByIndex or A.GetAuraDataByIndex)
    if byIndex then
        asked = true
        for i = 1, 40 do
            local d
            if A.GetBuffDataByIndex then d = S(A.GetBuffDataByIndex, "player", i)
            else d = S(A.GetAuraDataByIndex, "player", i, "HELPFUL") end
            if type(d) ~= "table" then break end
            if IsTrance(d.spellId, d.name, d.icon) then return found(d) end
            if ns.IsSecret(d.spellId) and ns.IsSecret(d.name) and ns.IsSecret(d.icon) then hidden = true end
        end
    elseif UnitBuff then
        asked = true
        for i = 1, 40 do
            local ok, bName, bIcon, _, _, _, bExp, _, _, _, bID = pcall(UnitBuff, "player", i)
            if not ok or bName == nil then break end
            if IsTrance(bID, ns.Hidden.Value(bName), bIcon) then return true, ns.Hidden.Num(bExp) end
            if ns.Hidden.Value(bName) == nil then hidden = true end
        end
    end
    if hidden or not asked then return nil end
    return false
end

-- From Shadow Bolt's cast time: instant means the trance is on. nil when it can't be read.
local function FromCastTime()
    local info = C_Spell and S(C_Spell.GetSpellInfo, names.bolt)
    local ms = type(info) == "table" and ns.Hidden.Num(info.castTime)
    if not ms then return nil end
    return ms <= 0
end

local glow = nil       -- the game's glow on Shadow Bolt: true / false once it has said, nil before
local gameAlert = false -- the game's own spell alert for Shadow Trance is up
local guardUntil = 0   -- just after a Shadow Bolt: don't believe a buff list that hasn't caught up
local lastBolt = -100  -- when you last cast Shadow Bolt (a re-show soon after is quiet)

local function GameAlertShowing()
    if not gameAlert or not DB().deferToGame then return false end
    local cv = (C_CVar and S(C_CVar.GetCVar, "displaySpellActivationOverlays")) or S(GetCVar, "displaySpellActivationOverlays")
    return ns.Hidden.Str(cv) ~= "0" -- switched off: the game draws nothing, so ours shows
end

-- === THE MIST ================================================================
-- Soft puffs of smoke, each a flipbook (Textures\nightfall_mist: 16 frames of curling smoke in a
-- 4x4 atlas, seamless in time) crossfading frame to frame so it never steps. They rise from the
-- ground round your feet and coil up your sides, circling you (half one way, half the other),
-- turning as they go, growing and thinning out toward your head so you stay readable:
--   dark   near-black violet, blended: the shadow itself
--   violet faint violet light, added: so it still reads on a dark night
--   fel    a faint fel-green glow low inside it
-- On a proc the mist billows out from you and thickens; while it lasts it keeps swirling and
-- breathes slowly; when your Shadow Bolt uses it, it disperses outward and up.

local f = CreateFrame("Frame", "SCUI_Nightfall", UIParent)
f:SetFrameStrata("BACKGROUND") -- behind every window, over the world
f:SetSize(1, 1)
f:SetPoint("CENTER")
f:EnableMouse(false)
f:Hide()
N.frame = f

local CELLS, GRID = 16, 4
local KINDS = {
    --          count blend    sub colour                    alpha  size (x u)   rise (x u)   fps
    { "dark",   14,  "BLEND", 0, { 0.09, 0.03, 0.13 },     0.62, 0.42, 0.78, 0.18, 0.34, 4, 7 },
    { "violet",  6,  "ADD",   2, { 0.40, 0.15, 0.70 },     0.38, 0.46, 0.80, 0.16, 0.30, 3, 6 },
    { "fel",     3,  "ADD",   3, { 0.26, 0.80, 0.16 },     0.24, 0.40, 0.56, 0.04, 0.10, 4, 6 },
}
N.puffs = {}
local function Layer(kind)
    local t = f:CreateTexture(nil, "ARTWORK", nil, kind[4])
    t:SetTexture(TEX .. "nightfall_mist")
    t:SetBlendMode(kind[3])
    t:SetVertexColor(kind[5][1], kind[5][2], kind[5][3])
    return t
end
for _, kind in ipairs(KINDS) do
    for i = 1, kind[2] do
        local p = { kind = kind, dir = (i % 2 == 0) and 1 or -1 }
        p.a, p.b = Layer(kind), Layer(kind) -- two frames, crossfading
        table.insert(N.puffs, p)
    end
end

-- Curling wisps up your sides, from Rose's own smoke clip (Textures\nightfall_wisps: 32 frames of
-- one column of smoke, 8x4 cells of 128x256, a seamless 12 fps loop; tools/art/nightfall_wisps.py).
-- The right side is the left mirrored, out of step with it. Each is drawn dark (the shadow) and
-- faintly violet (so it shows at night), crossfading frame to frame like the puffs.
local WISP_CELLS, WISP_COLS, WISP_ROWS = 32, 8, 4
N.wisps = {}
for i, dir in ipairs({ -1, 1 }) do
    local w = { dir = dir, off = (i - 1) * 13 }
    for _, look in ipairs({ { "dark", "BLEND", 1, { 0.08, 0.02, 0.12 }, 0.50 }, { "violet", "ADD", 4, { 0.46, 0.24, 0.78 }, 0.20 } }) do
        local pair = { look = look }
        for j = 1, 2 do
            local t = f:CreateTexture(nil, "ARTWORK", nil, look[3])
            t:SetTexture(TEX .. "nightfall_wisps")
            t:SetBlendMode(look[2])
            t:SetVertexColor(look[4][1], look[4][2], look[4][3])
            pair[j] = t
        end
        table.insert(w, pair)
    end
    table.insert(N.wisps, w)
end

-- sizes, from the screen's height so it looks the same at any UI scale (and on a 4K TV)
local L = {}
N.L = L
-- how tall each race stands next to a human, so the mist hugs the character it's drawn round
-- (the size slider then scales that)
N.RACE_SIZE = { Gnome = 0.55, Dwarf = 0.8, Goblin = 0.6, Tauren = 1.15 }
function N.RaceSize()
    local _, race = UnitRace("player")
    race = ns.Hidden.Str(race)
    return race and N.RACE_SIZE[race] or 1
end
function N.Layout()
    local db = DB()
    local H = ns.Hidden.Num(UIParent:GetHeight()) or 768
    local u = H * (tonumber(db.size) or 1) * N.RaceSize()
    L.u = u
    L.cy = H * (tonumber(db.height) or 0) / 100
    L.ground = -0.20 * u                          -- your feet
    L.rx = 0.15 * u * (tonumber(db.spread) or 1)  -- how wide the mist coils round you
    L.ry = 0.045 * u                              -- the coil seen at a slant
    L.size = 0.72 * u                             -- (a puff fills most of its turned square)
    L.ww, L.wh = 0.30 * u, 0.50 * u               -- a wisp column
end
ns.On("UI_SCALE_CHANGED", function() N.Layout() end)
ns.On("DISPLAY_SIZE_CHANGED", function() N.Layout() end)

local function rand(a, b) return a + math.random() * (b - a) end

-- a puff starts again at the ground somewhere round you (part way through its life: when the
-- mist first comes, so it's already full)
local function Spawn(p, partway)
    local k = p.kind
    p.ang = rand(0, PI2)
    p.spin = p.dir * rand(0.45, 1.0)          -- round you, radians a second
    p.life = rand(2.4, 3.8)
    p.age = partway and rand(0, p.life * 0.8) or 0
    p.rise = rand(k[9], k[10]) * L.u           -- how high it climbs over its life
    p.s0, p.s1 = k[7] * rand(0.85, 1.1), k[8] * rand(0.85, 1.15)
    p.rot, p.vrot = rand(0, PI2), -p.dir * rand(0.15, 0.45)
    p.fps, p.off = rand(k[11], k[12]), rand(0, CELLS)
    p.reach = rand(0.75, 1.15)
end

-- A puff's cell, turned: the turn is done in texture space (SetTexCoord with its four corners),
-- sampling a square turned round the cell's middle whose corners sit half a cell from it, so
-- every corner stays inside the cell at any angle (the puff fits that square's inner circle).
-- Returns UL, LL, UR, LR (x, y each).
local HALF = 0.5 / GRID
local SQ = 1 / math.sqrt(2)
function N.CellCoords(c, rot)
    local cu, cv = (c % GRID + 0.5) / GRID, (math.floor(c / GRID) + 0.5) / GRID
    -- a screen corner (dx, dy: up is +) samples the middle + that corner turned back;
    -- with |dx| = |dy| = 1 the four corners only need these two sums (no closure per call)
    local k = SQ * HALF
    local cs, sn = math.cos(rot) * k, math.sin(rot) * k
    local p, q = cs + sn, cs - sn -- (dx*cs + dy*sn) and (-dx*sn + dy*cs) for the corners
    local ulx, uly = cu - q, cv - p
    local llx, lly = cu - p, cv + q
    local urx, ury = cu + p, cv - q
    local lrx, lry = cu + q, cv + p
    return ulx, uly, llx, lly, urx, ury, lrx, lry
end
local function Cell(t, c, rot) t:SetTexCoord(N.CellCoords(c, rot)) end

-- Crossfading two frames so the sum stays even (no flicker at the frame rate): added light
-- splits its strength; blended smoke splits its cover, so the two layers together cover as one.
local function Crossfade(t1, t2, a, w, add)
    if add then
        t1:SetAlpha(a * (1 - w)); t2:SetAlpha(a * w)
    else
        a = math.min(a, 0.999)
        t1:SetAlpha(1 - (1 - a) ^ (1 - w)); t2:SetAlpha(1 - (1 - a) ^ w)
    end
end

local function WispCell(tex, c, dir)
    local x, y = c % WISP_COLS, math.floor(c / WISP_COLS)
    local l, r = x / WISP_COLS, (x + 1) / WISP_COLS
    if dir > 0 then l, r = r, l end -- the right side: mirrored
    tex:SetTexCoord(l, r, y / WISP_ROWS, (y + 1) / WISP_ROWS)
end

-- the wisp columns: rooted at your feet either side, swaying a little; they rise as the mist
-- billows in, and blow outward and up as it disperses
local function DrawWisps(E, burst, phase)
    local fr0 = phase * 12
    for _, w in ipairs(N.wisps) do
        local fr = (fr0 + w.off) % WISP_CELLS
        local c0 = math.floor(fr)
        local k = fr - c0
        local h = L.wh * (0.55 + 0.45 * E) * (1 + 0.3 * burst)
        local wd = L.ww * (1 + 0.5 * burst)
        local x = w.dir * (L.rx * 0.9 * E * (1 + 1.4 * burst) + math.sin(phase * 0.7 + w.off) * L.u * 0.01)
        local y = L.ground - 0.15 * h + h * 0.5 + burst * L.u * 0.18
        for _, pair in ipairs(w) do
            local a = pair.look[5]
            WispCell(pair[1], c0, w.dir); WispCell(pair[2], (c0 + 1) % WISP_CELLS, w.dir)
            for j = 1, 2 do
                pair[j]:SetSize(wd, h)
                pair[j]:ClearAllPoints()
                pair[j]:SetPoint("CENTER", f, "CENTER", x, L.cy + y)
            end
            Crossfade(pair[1], pair[2], a, k, pair.look[2] == "ADD")
        end
    end
end

local t, phase, outFrom, stopAt = 0, 0, 1, nil
-- where the billow starts from (a fresh proc: from nothing, gathered in close; back while it was
-- dispersing: from where it was), and where the last frame left it
local from = { I = 0, E = 0.45, burst = 0 }
local last = { E = 1, burst = 0 }
local outE = 1

local function PlacePuff(tex, size, x, y)
    tex:SetSize(size, size)
    tex:ClearAllPoints()
    tex:SetPoint("CENTER", f, "CENTER", x, y)
end

local function Animate(_, elapsed)
    elapsed = math.min(elapsed or 0, 0.1)
    t, phase = t + elapsed, phase + elapsed
    local now = GetTime()
    local I, E, burst = 1, 1, 0     -- intensity, how far out it has billowed, dispersal (0..1)
    if N.state == "in" then
        local k = math.min(1, t / IN)
        local e = 1 - (1 - k) * (1 - k)
        I = from.I + (1 - from.I) * e
        E = from.E + (1 - from.E) * e
        burst = from.burst * (1 - e)
        if k >= 1 then N.state, t = "loop", 0 end
    elseif N.state == "loop" then
        local fast = N.endsAt and N.endsAt - now < 3
        I = fast and (0.80 + 0.20 * math.sin(phase * PI2 * 1.1)) or (0.90 + 0.10 * math.sin(phase * PI2 * 0.3))
        if stopAt and now >= stopAt then N.Check(true) end
    elseif N.state == "out" then
        local k = math.min(1, t / OUT)
        burst = 1 - (1 - k) * (1 - k)
        I, E = outFrom * (1 - k), outE -- (dispersing from however far it had billowed)
        if k >= 1 then N.Hide() return end
    end
    f:SetAlpha(math.max(0, math.min(1, I)))
    last.E, last.burst = E, burst
    DrawWisps(E, burst, phase)
    for _, p in ipairs(N.puffs) do
        p.age = p.age + elapsed
        if p.age >= p.life then Spawn(p) end
        p.ang = p.ang + p.spin * elapsed * (1 + burst)
        p.rot = p.rot + p.vrot * elapsed
        local k = p.age / p.life
        local side = math.sin(p.ang)
        local front = math.cos(p.ang)
        local coil = L.rx * E * p.reach * (1 - 0.35 * k) * (1 + 1.6 * burst) -- curls in as it climbs
        local x = side * coil
        local y = L.ground + p.rise * k - front * L.ry * E + burst * L.u * 0.22
        local size = L.size * (p.s0 + (p.s1 - p.s0) * k) * (0.7 + 0.3 * E) * (1 + 0.6 * burst)
        -- thickest low and at your sides; thin in front of you and toward your head
        local a = p.kind[6] * math.sin(math.min(1, k) * math.pi) ^ 0.8 * (1 - 0.45 * k)
        a = a * (p.kind[1] == "fel" and (0.45 + 0.55 * math.abs(side)) or (0.25 + 0.75 * math.abs(side)))
        -- the flipbook: two frames, crossfading
        local fr = (phase * p.fps + p.off) % CELLS
        local c0 = math.floor(fr)
        p.frame, p.alpha = c0, a
        Cell(p.a, c0, p.rot); Cell(p.b, (c0 + 1) % CELLS, p.rot)
        PlacePuff(p.a, size, x, L.cy + y)
        PlacePuff(p.b, size, x, L.cy + y)
        Crossfade(p.a, p.b, a, fr - c0, p.kind[3] == "ADD")
    end
end

function N.Hide()
    f:SetScript("OnUpdate", nil)
    f:Hide()
    N.state, N.source = nil, nil
end

local function Show(source, quiet, soft)
    N.source = source
    if N.state == "in" or N.state == "loop" then return end
    N.Layout()
    t = 0
    if N.state == "out" then -- back before it finished dispersing: gather again from where it is
        from.I, from.E, from.burst = f:GetAlpha() or 0, last.E, last.burst
    else
        phase = 0
        from.I, from.E, from.burst = 0, soft and 1 or 0.45, 0
        for _, p in ipairs(N.puffs) do Spawn(p, true) end
        if not quiet then ns.PlayEffect("nightfall_proc.ogg", DB().volume, "SFX") end
    end
    N.state, N.soft = "in", soft and true or nil
    f:SetScript("OnUpdate", Animate)
    f:Show()
    Animate(f, 0)
end

local function Fade()
    if N.state == nil or N.state == "out" then return end
    outFrom, outE, t, N.state = f:GetAlpha() or 1, last.E, 0, "out"
end

-- === STATE ====================================================================

N.on = false
-- Looks again at whether the trance is up, and shows or fades the pop-up to match.
-- atDeadline: its 10 seconds (or the buff's end) have come; can't tell now = it's over.
function N.Check(atDeadline)
    local db = DB()
    if N.source == "test" then
        if GetTime() < (N.testUntil or 0) then return end
        N.source = nil
    end
    if not db.enabled then N.on = false; Fade() return end
    local now = GetTime()
    local auras, endsAt = FromAuras()
    local cast = FromCastTime()
    -- any sign it's up wins (a fight can drop it from the buff list addons see); the glow only
    -- counts when the buffs can't be read
    local on, source
    if auras == true then on, source = true, "buff"
    elseif cast == true then on, source, endsAt = true, "cast time", nil
    elseif glow == true and auras == nil then on, source, endsAt = true, "glow", nil
    elseif auras == false or cast == false or glow == false then on = false
    end
    if endsAt and endsAt <= 0 then endsAt = nil end
    if on and now < guardUntil then on = false end
    if on == nil then -- can't tell: keep what it last saw, up to Shadow Trance's length
        on = N.on and not atDeadline
        source = N.source or source
    end
    local was = N.on
    N.on = on and true or false
    if not N.on then
        if was then gameAlert = false end -- the buff is over, so the game's alert is too (if it never said)
        N.endsAt, stopAt = nil, nil
        Fade()
        return
    end
    if not was or endsAt or atDeadline then
        N.endsAt = endsAt
        stopAt = endsAt and math.max(endsAt + 0.1, now + 0.25) or (now + LASTS + 0.5)
    end
    if GameAlertShowing() then Fade() return end
    -- the whoosh and burst only for a new proc; back within a second of a Shadow Bolt (a buff
    -- list catching up, or the next proc straight away) it just fades in
    local soft = now - lastBolt < 1
    Show(source, was or soft, soft)
end

-- Plays it for a few seconds, so you can see it and set its size and place (the Test button).
function N.Test()
    N.testUntil = GetTime() + TEST
    N.Hide()
    N.Layout()
    Show("test")
    stopAt = N.testUntil
end

ns.On("UNIT_AURA", function(_, unit) if unit == "player" then N.Check() end end)
ns.On("PLAYER_ENTERING_WORLD", function() gameAlert = false; N.Check() end) -- (no alert outlives a loading screen)
ns.On("PLAYER_DEAD", function() N.Check() end)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" or not IsBolt(spellID) then return end
    lastBolt = GetTime()
    guardUntil = lastBolt + 0.3 -- the trance is spent, whatever the buff list says this instant
    if N.source ~= "test" then N.on = false; N.endsAt, stopAt = nil, nil; Fade() end
    C_Timer.After(0.35, function() N.Check() end)
end)
-- the game's glow on Shadow Bolt's button, if this client lights it for Shadow Trance
ns.On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", function(_, spellID) if IsBolt(spellID) then glow = true; N.Check() end end)
ns.On("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", function(_, spellID) if IsBolt(spellID) then glow = false; N.Check() end end)
-- the game's own spell alert at the screen's centre, if this client shows one for Shadow Trance
ns.On("SPELL_ACTIVATION_OVERLAY_SHOW", function(_, spellID)
    if IsTranceID(spellID) or IsBolt(spellID) then gameAlert = true; N.Check() end
end)
ns.On("SPELL_ACTIVATION_OVERLAY_HIDE", function(_, spellID)
    -- no number, or one that can't be read: it may be ours, so don't let it stick
    if ns.Hidden.Num(spellID) == nil or IsTranceID(spellID) or IsBolt(spellID) then gameAlert = false; N.Check() end
end)

N.Layout()

ns.Command("nightfall", function() N.Test() end, "Nightfall pop-up: play it now", 58)

end)
