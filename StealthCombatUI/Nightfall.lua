-- StealthCombatUI — Nightfall pop-up (warlocks)
-- When Nightfall procs (the Shadow Trance buff: your next Shadow Bolt is instant), two flares of
-- violet shadowflame with fel-green hearts rise either side of your character, smoke curling
-- behind them, a faint sigil ring on the ground and wisps drifting up. It bursts in, breathes
-- while the buff lasts (faster in its last 3 seconds when the game shows the time), and fades
-- quickly once your instant Shadow Bolt uses it. Like the spell alerts of later expansions, but
-- in your own warlock's colours (the art is drawn by tools/art/nightfall_art.py, the whoosh by
-- tools/music/nightfall_sound.py).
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
local IN, OUT, TEST = 0.22, 0.30, 4.5
local WISPS = 10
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

-- === THE POP-UP ===============================================================

local f = CreateFrame("Frame", "SCUI_Nightfall", UIParent)
f:SetFrameStrata("BACKGROUND") -- behind every window, over the world
f:SetSize(1, 1)
f:SetPoint("CENTER")
f:EnableMouse(false)
f:Hide()
N.frame = f

local function Tex(file, layer, blend, sub)
    local t = f:CreateTexture(nil, layer, nil, sub or 0)
    t:SetTexture(TEX .. file)
    t:SetBlendMode(blend)
    return t
end

-- two sides, mirrored: smoke behind (dark, blended), the flare over it (light, added)
local function Side(dir)
    local s = { dir = dir }
    s.smoke = Tex("nightfall_smoke", "BACKGROUND", "BLEND")
    s.flare = Tex("nightfall_flare", "ARTWORK", "ADD")
    if dir > 0 then -- the art is the left side; the right is its mirror
        s.smoke:SetTexCoord(1, 0, 0, 1)
        s.flare:SetTexCoord(1, 0, 0, 1)
    end
    return s
end
N.left, N.right = Side(-1), Side(1)
N.ring = Tex("nightfall_ring", "BORDER", "ADD")
N.flash = Tex("glow", "OVERLAY", "ADD")
N.flash:SetVertexColor(0.72, 0.42, 1.0)
N.wisps = {}
for i = 1, WISPS do
    local w = Tex("nightfall_wisp", "OVERLAY", "ADD", 1)
    w:Hide()
    N.wisps[i] = w
end

-- sizes, from the screen's height so it looks the same at any UI scale (and on a 4K TV)
local L = {}
function N.Layout()
    local db = DB()
    local H = ns.Hidden.Num(UIParent:GetHeight()) or 768
    local u = H * (tonumber(db.size) or 1)
    L.u = u
    L.cy = H * (tonumber(db.height) or 0) / 100
    L.fw, L.fh = 0.20 * u, 0.40 * u
    L.sw, L.sh = 0.25 * u, 0.48 * u
    L.gap = 0.20 * u * (tonumber(db.spread) or 1)
    L.rw, L.rh, L.ry = 0.50 * u, 0.125 * u, -0.19 * u
    L.wisp = 0.045 * u
    N.ring:SetSize(L.rw, L.rh)
    N.ring:ClearAllPoints()
    N.ring:SetPoint("CENTER", f, "CENTER", 0, L.cy + L.ry)
    for _, s in ipairs({ N.left, N.right }) do
        s.flare:SetSize(L.fw, L.fh)
        s.smoke:SetSize(L.sw, L.sh)
    end
end
ns.On("UI_SCALE_CHANGED", function() N.Layout() end)
ns.On("DISPLAY_SIZE_CHANGED", function() N.Layout() end)

-- one side at a scale (s) and pushed out (push), the smoke drifting (drift)
local function PlaceSide(side, s, push, drift)
    local x = side.dir * (L.gap + L.fw * 0.5 * s + push)
    side.flare:SetSize(L.fw * s, L.fh * s)
    side.flare:ClearAllPoints()
    side.flare:SetPoint("CENTER", f, "CENTER", x, L.cy)
    side.smoke:SetSize(L.sw * s, L.sh * s)
    side.smoke:ClearAllPoints()
    side.smoke:SetPoint("CENTER", f, "CENTER", x + side.dir * L.u * 0.015, L.cy - L.u * 0.02 + drift)
end

-- wisps: little shadowflames rising off the flares and the ring
local function Spawn(w)
    local fromRing = math.random() < 0.4
    if fromRing then
        local a = math.random() * PI2
        w.x, w.y = math.cos(a) * L.rw * 0.42, L.ry + math.sin(a) * L.rh * 0.42
    else
        local dir = math.random() < 0.5 and -1 or 1
        w.x = dir * (L.gap + L.fw * (0.3 + math.random() * 0.5))
        w.y = (math.random() - 0.6) * L.fh * 0.8
    end
    w.vx, w.vy = (math.random() - 0.5) * L.u * 0.03, L.u * (0.06 + math.random() * 0.08)
    w.life, w.age = 1.1 + math.random() * 0.9, 0
    w.size = L.wisp * (0.6 + math.random() * 0.8)
    if math.random() < 0.3 then w:SetVertexColor(0.55, 1.0, 0.35) else w:SetVertexColor(0.75, 0.45, 1.0) end
    w:Show()
end

local t, phase, outFrom, stopAt = 0, 0, 1, nil
local function Animate(_, elapsed)
    elapsed = math.min(elapsed or 0, 0.1)
    t, phase = t + elapsed, phase + elapsed
    local now = GetTime()
    local alpha, s, push, flash = 1, 1, 0, 0
    if N.state == "in" then
        local k = math.min(1, t / IN)
        local e = 1 - (1 - k) * (1 - k)
        alpha, s, flash = e, 1.35 - 0.35 * e, (1 - k) * 0.9
        if N.soft then s, flash = 1, 0 end
        if k >= 1 then N.state, t = "loop", 0 end
    elseif N.state == "loop" then
        local fast = N.endsAt and N.endsAt - now < 3
        local rate = fast and 2.4 or 0.9
        alpha = 0.80 + 0.17 * math.sin(phase * PI2 * rate) + 0.03 * math.sin(phase * 23.7)
        s = 1 + 0.025 * math.sin(phase * PI2 * rate * 0.5)
        if stopAt and now >= stopAt then N.Check(true) end
    elseif N.state == "out" then
        local k = math.min(1, t / OUT)
        alpha, s, push = outFrom * (1 - k), 1 + 0.12 * k, L.u * 0.05 * k
        if k >= 1 then N.Hide() return end
    end
    f:SetAlpha(math.max(0, math.min(1, alpha)))
    local drift = math.sin(phase * 1.3) * L.u * 0.012
    PlaceSide(N.left, s, push, drift)
    PlaceSide(N.right, s, push, -drift)
    N.ring:SetAlpha(0.55 + 0.25 * math.sin(phase * 2.1))
    if flash > 0 then
        N.flash:SetSize(L.u * (0.55 + 0.5 * (1 - flash)), L.u * (0.55 + 0.5 * (1 - flash)))
        N.flash:SetAlpha(flash)
        N.flash:Show()
    else
        N.flash:Hide()
    end
    for _, w in ipairs(N.wisps) do
        if not w.life or w.age >= w.life then
            if N.state ~= "out" and math.random() < elapsed * 3 then Spawn(w) else w:Hide() end
        end
        if w.life and w.age < w.life then
            w.age = w.age + elapsed
            w.x, w.y = w.x + w.vx * elapsed, w.y + w.vy * elapsed
            local k = w.age / w.life
            w:SetSize(w.size * (1 - 0.5 * k), w.size * (1 - 0.5 * k))
            w:ClearAllPoints()
            w:SetPoint("CENTER", f, "CENTER", w.x, L.cy + w.y)
            w:SetAlpha(math.sin(math.min(1, k) * math.pi) * 0.9)
        end
    end
end

function N.Hide()
    f:SetScript("OnUpdate", nil)
    f:Hide()
    N.state, N.source = nil, nil
    for _, w in ipairs(N.wisps) do w.life = nil; w:Hide() end
end

local function Show(source, quiet, soft)
    N.source = source
    if N.state == "in" or N.state == "loop" then return end
    N.Layout()
    if N.state == "out" then -- back before it finished fading: rise again from where it is
        t = IN * (f:GetAlpha() or 0)
    else
        t, phase = 0, 0
        if not quiet then ns.PlayEffect("nightfall_proc.ogg", DB().volume, "SFX") end
    end
    N.state, N.soft = "in", soft and true or nil
    f:SetScript("OnUpdate", Animate)
    f:Show()
    Animate(f, 0)
end

local function Fade()
    if N.state == nil or N.state == "out" then return end
    outFrom, t, N.state = f:GetAlpha() or 1, 0, "out"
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
