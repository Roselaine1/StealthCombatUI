-- StealthCombatUI — Portrait effects
-- Living effects around the portraits on Blizzard's own player and target frames:
--   * your class's effect: a glint of steel and poison for rogues, a turning arcane rune for
--     mages, a demonic sigil with fel fire for warlocks, holy rays, radiance, leaves, lightning,
--     drifting wilds, embers. Targets wear their class's effect, or gold / silver motes for
--     elites and rares. A light circles the portrait. Subtle out of combat, stronger in it.
--   * stealth: two ribbons of smoke wrap your portrait and turn slowly, the portrait darkens,
--     a glint catches now and then, and your frame fades half see-through (with the Fader)
--   * combat: a red glow inside the portrait; casting: light spirals in; low health: a heartbeat
--
-- The effects sit in their own frames, laid over Blizzard's portraits. Blizzard's frames are
-- never moved, re-parented or changed (that taints Edit Mode and the action bars).

local _, ns = ...
ns.Define("PortraitFX", function() -- runs only while this module is on (see Core.lua, MODULES)

local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local PI2 = math.pi * 2
local PORTRAIT = 60 -- Blizzard's portrait size the effects are tuned for; they follow the real size

local function rand(a, b) return a + math.random() * (b - a) end
local function pick(t) return t[math.random(#t)] end

local CLASS_FX = {
    ROGUE = { fx = "blade", glow = { 0.55, 0.30, 0.90 } },    MAGE = { fx = "arcane", glow = { 0.80, 0.45, 1.00 } },
    WARLOCK = { fx = "demonic", glow = { 0.45, 1.00, 0.25 } }, PRIEST = { fx = "holy", glow = { 1.00, 0.92, 0.60 } },
    PALADIN = { fx = "radiance", glow = { 1.00, 0.85, 0.40 } }, DRUID = { fx = "leaves", glow = { 0.45, 0.95, 0.35 } },
    SHAMAN = { fx = "storm", glow = { 0.55, 0.75, 1.00 } },   HUNTER = { fx = "wilds", glow = { 0.95, 0.75, 0.35 } },
    WARRIOR = { fx = "embers", glow = { 1.00, 0.45, 0.15 } },
}
local CREATURE_GLOW = { hostile = { 1.00, 0.25, 0.20 }, neutral = { 1.00, 0.90, 0.30 }, friendly = { 0.30, 1.00, 0.40 } }
local CLASSIFICATION_FX = { elite = "gold", rareelite = "silver", rare = "silver", worldboss = "embers" }

-- === EFFECTS ==================================================================
-- Each effect emits particles around the portrait (W = its width) through the same little
-- particle engine as the spell glows. rate = particles per second in combat.

local function E(fx, p) ns.FX.Emit(fx, p) end
-- A point just outside the round portrait: "top", "sides", "bottom" or anywhere.
local function Edge(fx, where)
    local a
    if where == "top" then a = rand(0.15, 0.85) * math.pi
    elseif where == "bottom" then a = -rand(0.15, 0.85) * math.pi
    elseif where == "sides" then a = (math.random() < 0.5 and 0 or math.pi) + rand(-0.7, 0.7)
    else a = rand(0, PI2) end
    return math.cos(a) * fx.W * 0.6, math.sin(a) * fx.W * 0.6
end

local EFFECTS = {
    -- rogues: a glint of steel sweeps across the portrait now and then, and a drop of poison falls
    blade = { rate = 1.4, emit = function(fx)
        local W = fx.W
        local roll = math.random()
        if roll < 0.45 then
            local a = rand(0.55, 0.85) -- a diagonal sweep, top left to bottom right
            local dir = math.random() < 0.5 and 1 or -1
            E(fx, { tex = "slash", x = -0.55 * W * dir, y = 0.25 * W, vx = 2.6 * W * dir, vy = -1.2 * W, life = 0.42,
                s0 = 0.55 * W, s1 = 0.45 * W, rot = -a * dir, col = { 0.92, 0.9, 1 }, a = 0.55, fadeIn = 0.3 })
            E(fx, { tex = "spark", x = -0.3 * W * dir, y = 0.15 * W, vx = 2.6 * W * dir, vy = -1.2 * W, life = 0.3,
                s0 = 0.16 * W, s1 = 0.05 * W, vrot = 3, col = { 1, 1, 1 }, a = 0.9, fadeIn = 0.4 })
        elseif roll < 0.8 then -- a drop of poison running off the bottom of the ring
            local px, py = Edge(fx, "bottom")
            E(fx, { tex = "ember", x = px * 0.6, y = py, vy = -0.25 * W, ay = -0.9 * W, life = 0.9, s0 = 0.09 * W, s1 = 0.05 * W,
                col = pick({ { 0.35, 1, 0.3 }, { 0.5, 0.95, 0.2 } }), a = 0.9 })
        else -- a faint mote of shadow drifting off the ring
            local x, y = Edge(fx, "top")
            E(fx, { tex = "spark", x = x, y = y, vy = rand(0.15, 0.35) * W, life = rand(1.0, 1.5), s0 = 0.08 * W, s1 = 0.02 * W,
                col = fx.style.color, flicker = true, fadeIn = 0.3 })
        end
    end },
    arcane = { rate = 12, aura = "rune", auraSpin = 0.5, emit = function(fx)
        local W = fx.W
        E(fx, { tex = "spark", orbit = { r = rand(0.55, 0.72) * W, ang = rand(0, PI2), w = rand(1.5, 3) * (math.random() < 0.5 and -1 or 1) },
            life = rand(0.8, 1.4), s0 = rand(0.12, 0.22) * W, s1 = 0.05 * W, vrot = 2, col = pick({ { 0.95, 0.55, 1 }, { 0.6, 0.6, 1 } }), flicker = true })
    end },
    fel = { rate = 18, emit = function(fx)
        local W = fx.W
        local x, y = Edge(fx, pick({ "top", "top", "sides" }))
        if math.random() < 0.65 then
            E(fx, { tex = "flame", x = x, y = y, vy = rand(0.7, 1.2) * W, life = rand(0.4, 0.65), s0 = rand(0.3, 0.45) * W,
                s1 = 0.1 * W, col = pick({ { 0.4, 1, 0.3 }, { 0.6, 1, 0.2 }, { 0.25, 0.85, 0.2 } }), a = 0.8, fadeIn = 0.15 })
        else
            E(fx, { tex = "ember", x = x, y = y, vy = rand(0.6, 1.4) * W, life = rand(0.7, 1.1), s0 = 0.09 * W, s1 = 0.03 * W,
                col = { 0.5, 1, 0.3 }, wobble = rand(0, 6), flicker = true })
        end
    end },
    -- warlocks: shadow smoke curling round the ring, fel fire licking up through it, purple
    -- shadowflame embers, and a demonic sigil turning behind the portrait
    demonic = { rate = 22, aura = "sigil", auraSpin = -0.35, auraOut = true, emit = function(fx)
        local W = fx.W
        local roll = math.random()
        if roll < 0.38 then
            local x, y = Edge(fx, pick({ "sides", "bottom", "top" }))
            E(fx, { tex = "wisp", blend = "BLEND", x = x, y = y, vx = x * 0.3, vy = rand(0.15, 0.4) * W, life = rand(1.3, 2.0),
                s0 = 0.3 * W, s1 = 0.7 * W, rot = rand(0, PI2), vrot = rand(-0.7, 0.7), col = { 0.06, 0.02, 0.08 }, a = 0.65, fadeIn = 0.3 })
        elseif roll < 0.75 then
            local x, y = Edge(fx, pick({ "top", "top", "sides" }))
            E(fx, { tex = "flame", x = x, y = y, vy = rand(0.7, 1.2) * W, life = rand(0.4, 0.65), s0 = rand(0.3, 0.45) * W,
                s1 = 0.1 * W, col = pick({ { 0.4, 1, 0.25 }, { 0.6, 1, 0.2 }, { 0.3, 0.85, 0.15 } }), a = 0.8, fadeIn = 0.15 })
        elseif roll < 0.92 then
            local x, y = Edge(fx)
            E(fx, { tex = "ember", x = x, y = y, vx = rand(-0.2, 0.2) * W, vy = rand(0.5, 1.1) * W, life = rand(0.8, 1.2),
                s0 = 0.1 * W, s1 = 0.03 * W, col = pick({ { 0.7, 0.3, 1 }, { 0.55, 0.2, 0.9 } }), wobble = rand(0, 6), flicker = true })
        else -- a lick of purple shadowflame
            local x, y = Edge(fx, "top")
            E(fx, { tex = "flame", x = x, y = y, vy = rand(0.8, 1.3) * W, life = rand(0.35, 0.55), s0 = rand(0.3, 0.4) * W,
                s1 = 0.08 * W, col = { 0.6, 0.25, 1 }, a = 0.75, fadeIn = 0.15 })
        end
    end },
    holy = { rate = 10, rays = 6, raySpin = 0.35, emit = function(fx)
        local W = fx.W
        local x, y = Edge(fx)
        E(fx, { tex = pick({ "spark", "ember" }), x = x, y = y, vy = rand(0.25, 0.55) * W, life = rand(1.0, 1.6),
            s0 = rand(0.08, 0.16) * W, s1 = 0.03 * W, col = pick({ { 1, 0.95, 0.7 }, { 1, 0.85, 0.5 } }), flicker = true, fadeIn = 0.3 })
    end },
    radiance = { rate = 16, emit = function(fx)
        local W = fx.W
        local x, y = Edge(fx)
        E(fx, { tex = "spark", x = x, y = y, vx = x * 0.4, vy = rand(0.3, 0.8) * W, life = rand(0.8, 1.3),
            s0 = rand(0.16, 0.26) * W, s1 = 0.05 * W, vrot = 1.5, col = { 1, 0.85, 0.4 }, flicker = true })
    end },
    leaves = { rate = 9, emit = function(fx)
        local W = fx.W
        E(fx, { tex = "leaf", orbit = { r = rand(0.55, 0.7) * W, ang = rand(0, PI2), w = rand(1.2, 2), rise = 0.15 * W },
            life = rand(1.5, 2.2), s0 = rand(0.2, 0.28) * W, s1 = 0.14 * W, rot = rand(0, PI2), vrot = rand(-3, 3),
            col = pick({ { 0.45, 0.9, 0.3 }, { 0.75, 0.95, 0.35 }, { 0.9, 0.6, 0.2 } }), a = 0.9, fadeIn = 0.2 })
    end },
    storm = { rate = 14, emit = function(fx)
        local W = fx.W
        local a = rand(0, PI2)
        if math.random() < 0.6 then
            E(fx, { tex = "bolt", x = math.cos(a) * W * 0.58, y = math.sin(a) * W * 0.58, life = rand(0.08, 0.16),
                s0 = rand(0.45, 0.7) * W, rot = a + rand(-0.5, 0.5), col = pick({ { 0.75, 0.88, 1 }, { 1, 1, 1 } }), fadeIn = 0.01, flicker = true })
        else
            local x, y = Edge(fx)
            E(fx, { tex = "ember", x = x, y = y, vx = rand(-0.8, 0.8) * W, vy = rand(-0.8, 0.8) * W, drag = 4, life = 0.3,
                s0 = 0.07 * W, s1 = 0.02 * W, col = { 0.7, 0.85, 1 } })
        end
    end },
    wilds = { rate = 9, emit = function(fx)
        local W = fx.W
        local x, y = Edge(fx, pick({ "top", "sides" }))
        E(fx, { tex = "leaf", x = x, y = y, vx = rand(0.2, 0.5) * W, vy = rand(-0.3, -0.1) * W, life = rand(1.6, 2.4),
            s0 = rand(0.18, 0.26) * W, s1 = 0.14 * W, rot = rand(0, PI2), vrot = rand(-2, 2), wobble = rand(0, 6),
            col = pick({ { 0.95, 0.7, 0.3 }, { 0.75, 0.6, 0.25 }, { 0.6, 0.8, 0.35 } }), a = 0.85, fadeIn = 0.2 })
    end },
    embers = { rate = 20, emit = function(fx)
        local W = fx.W
        local x, y = Edge(fx)
        E(fx, { tex = "ember", x = x, y = y, vx = rand(-0.15, 0.15) * W, vy = rand(0.5, 1.2) * W, life = rand(0.8, 1.3),
            s0 = rand(0.1, 0.16) * W, s1 = 0.03 * W, col = pick({ { 1, 0.5, 0.1 }, { 1, 0.3, 0.05 }, { 1, 0.75, 0.3 } }),
            wobble = rand(0, 6), flicker = true })
    end },
    gold = { rate = 8, emit = function(fx)
        local x, y = Edge(fx)
        E(fx, { tex = "spark", x = x, y = y, vy = rand(0.2, 0.5) * fx.W, life = rand(0.9, 1.4), s0 = 0.14 * fx.W, s1 = 0.04 * fx.W,
            col = { 1, 0.82, 0.35 }, flicker = true })
    end },
    silver = { rate = 8, emit = function(fx)
        local x, y = Edge(fx)
        E(fx, { tex = "spark", x = x, y = y, vy = rand(0.2, 0.5) * fx.W, life = rand(0.9, 1.4), s0 = 0.14 * fx.W, s1 = 0.04 * fx.W,
            col = { 0.85, 0.9, 1 }, flicker = true })
    end },
}
ns.PFX_EFFECTS = EFFECTS
ns.PFX_CLASS = CLASS_FX -- each class's effect and glow colour (the AFK screen uses them too)

local STEALTH_GLOW = { 0.55, 0.50, 0.90 } -- cold moonlit violet

local function RingPoint(fx, where, rScale)
    local a
    if where == "top" then a = rand(0.2, 0.8) * math.pi
    elseif where == "bottom" then a = -rand(0.2, 0.8) * math.pi
    else a = rand(0, PI2) end
    local r = fx.W * 0.62 * (rScale or 1)
    return math.cos(a) * r, math.sin(a) * r
end

-- Casting: light drawn in from the edge to the portrait.
local function Gather(fx, col)
    local W = fx.W
    local r = W * rand(0.7, 0.85)
    E(fx, { tex = "spark", orbit = { r = r, ang = rand(0, PI2), w = rand(2.5, 4) * (math.random() < 0.5 and -1 or 1), dr = -r * 1.4 },
        life = 0.6, s0 = rand(0.12, 0.2) * W, s1 = 0.04 * W, col = col, flicker = true, fadeIn = 0.2 })
end

local function Lerp(a, b, k) return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k } end
local function Approach(cur, target, dt, speed) return cur + (target - cur) * math.min(1, dt * speed) end
local function Plain(v) if ns.IsSecret(v) then return nil end return v end

local function HealthFraction(unit)
    local hp, max = Plain(UnitHealth(unit)), Plain(UnitHealthMax(unit))
    if type(hp) ~= "number" or type(max) ~= "number" or max <= 0 then return nil end
    return hp / max
end

local function IsCasting(unit)
    local c = UnitCastingInfo(unit)
    if c == nil then c = UnitChannelInfo(unit) end
    return c ~= nil
end

-- What effect and colour a unit wears.
local function ThemeOf(unit)
    if UnitIsPlayer(unit) then
        local _, class = UnitClass(unit)
        return CLASS_FX[Plain(class) or ""] or CLASS_FX.WARRIOR
    end
    local reaction = Plain(UnitReaction(unit, "player")) or 4
    local glow = reaction <= 3 and CREATURE_GLOW.hostile or reaction == 4 and CREATURE_GLOW.neutral or CREATURE_GLOW.friendly
    local cls = UnitClassification and Plain(UnitClassification(unit))
    return { fx = CLASSIFICATION_FX[cls or ""], glow = glow }
end

-- === FINDING BLIZZARD'S PORTRAITS =============================================

local function BlizzardFrame(which) return which == "player" and PlayerFrame or TargetFrame end
local function Field(t, k)
    local v = type(t) == "table" and rawget(t, k) or nil
    if v == nil and type(t) == "table" then local ok, x = pcall(function() return t[k] end); v = ok and x or nil end
    return type(v) == "table" and v or nil
end
local function BlizzardPortrait(which)
    if which == "player" then
        return Field(Field(PlayerFrame, "PlayerFrameContainer"), "PlayerPortrait") or Field(_G, "PlayerPortrait")
    end
    return Field(Field(TargetFrame, "TargetFrameContainer"), "Portrait") or Field(_G, "TargetFramePortrait")
end

-- === THE OVERLAY ==============================================================
-- Two layers per portrait, both our own frames: one behind Blizzard's frame (the halo, the
-- arcane rune or demonic sigil, holy rays) and one over it (light, shade, ribbons, particles).

local overlays = {}

local function Tex(parent, layer, name, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    if name then t:SetTexture(TEX .. name) end
    return t
end

local function Build(which, unit)
    local o = { which = which, unit = unit }
    local under = CreateFrame("Frame", nil, UIParent)
    under:SetFrameStrata("BACKGROUND")
    under:SetSize(PORTRAIT, PORTRAIT)
    local over = CreateFrame("Frame", nil, UIParent)
    over:SetFrameStrata("LOW")
    over:SetFrameLevel(40)
    over:SetSize(PORTRAIT, PORTRAIT)
    o.under, o.over = under, over

    o.halo = Tex(under, "BACKGROUND", "glow")
    o.halo:SetPoint("CENTER"); o.halo:SetBlendMode("ADD"); o.halo:SetAlpha(0)
    o.aura = Tex(under, "ARTWORK")
    o.aura:SetPoint("CENTER"); o.aura:SetBlendMode("ADD"); o.aura:SetAlpha(0)
    o.rays = {}
    for i = 1, 6 do
        local r = Tex(under, "ARTWORK", "ray")
        r:SetBlendMode("ADD"); r:SetAlpha(0)
        o.rays[i] = r
    end

    o.inner = Tex(over, "BACKGROUND", "uf2_inner")     -- darkens the portrait's edge in stealth
    o.inner:SetPoint("CENTER"); o.inner:SetVertexColor(0, 0, 0); o.inner:SetAlpha(0)
    o.innerLight = Tex(over, "BORDER", "uf2_inner")    -- red in combat, a heartbeat at low health
    o.innerLight:SetPoint("CENTER"); o.innerLight:SetBlendMode("ADD"); o.innerLight:SetAlpha(0)
    o.ringGlow = Tex(over, "ARTWORK", "uf2_ringglow")
    o.ringGlow:SetPoint("CENTER"); o.ringGlow:SetBlendMode("ADD"); o.ringGlow:SetAlpha(0)
    o.spark = Tex(over, "OVERLAY", "glow")
    o.spark:SetBlendMode("ADD"); o.spark:SetAlpha(0)
    o.spark2 = Tex(over, "OVERLAY", "glow", 1)
    o.spark2:SetBlendMode("ADD"); o.spark2:SetVertexColor(1, 1, 1); o.spark2:SetAlpha(0)
    o.ribbons = {}
    for i, spec in ipairs({ { 1.36, -0.28, 0.0 }, { 1.50, 0.20, 3.3 } }) do
        local body = Tex(over, "ARTWORK", "uf2_ribbon", 2)
        body:SetPoint("CENTER"); body:SetVertexColor(0.09, 0.06, 0.15); body:SetAlpha(0)
        local edge = Tex(over, "ARTWORK", "uf2_ribbon_edge", 3)
        edge:SetPoint("CENTER"); edge:SetBlendMode("ADD"); edge:SetVertexColor(0.70, 0.52, 1); edge:SetAlpha(0)
        o.ribbons[i] = { body = body, edge = edge, size = spec[1], spin = spec[2], ang = spec[3] }
    end
    local fx = CreateFrame("Frame", nil, over)
    fx:SetPoint("CENTER")
    fx:SetSize(PORTRAIT, PORTRAIT)
    fx:SetFrameLevel(over:GetFrameLevel() + 2)
    fx.live, fx.pool, fx.W, fx.acc, fx.t, fx.max = {}, {}, PORTRAIT * 0.86, 0, 0, 100
    fx.style = { color = { 1, 1, 1 } }
    o.fx = fx
    -- Combo points around the target's portrait (rogues; druids in cat form): five sparks on
    -- an arc, and a red ring at five. Each is a tiny status bar that fills between n-1 and n
    -- points, so they work even when the game hides the number in combat.
    if which == "target" and (ns.IsClass("ROGUE") or ns.IsClass("DRUID")) then
        local combo = CreateFrame("Frame", nil, over)
        combo:SetAllPoints()
        combo:SetFrameLevel(over:GetFrameLevel() + 6)
        combo.sparks, combo.sockets = {}, {}
        for i = 1, 5 do
            local socket = combo:CreateTexture(nil, "BACKGROUND")
            socket:SetTexture(TEX .. "glow")
            socket:SetVertexColor(0, 0, 0)
            socket:SetAlpha(0.55)
            combo.sockets[i] = socket
            local bar = CreateFrame("StatusBar", nil, combo)
            bar:SetStatusBarTexture(TEX .. "spark")
            local c = i == 5 and { 1, 0.3, 0.15 } or { 1, 0.75 - i * 0.08, 0.2 }
            bar:SetStatusBarColor(c[1], c[2], c[3])
            bar:SetMinMaxValues(i - 1, i)
            bar:SetValue(0)
            local core = bar:CreateTexture(nil, "OVERLAY")
            core:SetTexture(TEX .. "glow")
            core:SetBlendMode("ADD")
            core:SetVertexColor(c[1], c[2], c[3])
            core:SetAlpha(0)
            combo.sparks[i] = bar
        end
        local ring = CreateFrame("StatusBar", nil, combo)
        ring:SetPoint("CENTER")
        ring:SetStatusBarTexture(TEX .. "uf2_ringglow")
        ring:SetStatusBarColor(1, 0.25, 0.1)
        ring:SetMinMaxValues(4.999, 5)
        ring:SetValue(0)
        local pulse = ring.CreateAnimationGroup and ring:CreateAnimationGroup()
        if pulse then -- always pulsing: only seen while the ring is lit
            local a = pulse:CreateAnimation("Alpha")
            if a then a:SetFromAlpha(1); a:SetToAlpha(0.45); a:SetDuration(0.4) end
            pulse:SetLooping("BOUNCE")
            pulse:Play()
        end
        combo.ring = ring
        o.combo = combo
    end
    o.size = PORTRAIT
    overlays[which] = o
    return o
end

-- Keeps the overlay on Blizzard's portrait, at its size. Returns false when there's nothing to show.
local function Follow(o)
    local frame, portrait = BlizzardFrame(o.which), BlizzardPortrait(o.which)
    if not (frame and portrait and frame:IsVisible() and UnitExists(o.unit)) then return false end
    if o.anchoredTo ~= portrait then
        o.anchoredTo = portrait
        for _, l in ipairs({ o.under, o.over }) do
            l:ClearAllPoints()
            l:SetPoint("CENTER", portrait, "CENTER")
        end
    end
    local scale = (portrait:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local w = (portrait:GetWidth() or PORTRAIT) * scale
    if w < 8 then w = PORTRAIT end
    if math.abs(w - o.size) > 0.5 then
        o.size = w
        local P, D = w, w * 1.12 -- the portrait, and the ring round it
        o.under:SetSize(P, P); o.over:SetSize(P, P)
        o.halo:SetSize(D * 1.9, D * 1.9)
        o.aura:SetSize(D * (o.auraOut and 1.6 or 0.95), D * (o.auraOut and 1.6 or 0.95))
        for _, r in ipairs(o.rays) do r:SetSize(D * 0.22, D * 0.62) end
        o.inner:SetSize(P * 1.2, P * 1.2); o.innerLight:SetSize(P * 1.2, P * 1.2)
        o.ringGlow:SetSize(D * 1.3, D * 1.3)
        o.spark:SetSize(D * 0.3, D * 0.3); o.spark2:SetSize(D * 0.12, D * 0.12)
        o.fx:SetSize(P, P)
        o.fx.W = D * 70 / 84
        if o.combo then -- the sparks follow the portrait's outer edge, top right round to bottom right
            local r, size = D * 0.66, math.max(10, D * 0.24)
            for i = 1, 5 do
                local a = math.rad(55 - (i - 1) * 27.5)
                local x, y = math.cos(a) * r, math.sin(a) * r
                local bar, socket = o.combo.sparks[i], o.combo.sockets[i]
                bar:ClearAllPoints(); bar:SetPoint("CENTER", o.over, "CENTER", x, y); bar:SetSize(size, size)
                socket:ClearAllPoints(); socket:SetPoint("CENTER", o.over, "CENTER", x, y); socket:SetSize(size * 0.8, size * 0.8)
            end
            o.combo.ring:SetSize(D * 1.3, D * 1.3)
        end
    end
    local a = frame:GetEffectiveAlpha() or 1
    o.under:SetAlpha(a); o.over:SetAlpha(a)
    return a > 0.03
end

local function ApplyTheme(o)
    local theme = ThemeOf(o.unit)
    o.theme = theme
    local g = theme.glow
    o.fx.style = { color = g }
    local e = theme.fx and EFFECTS[theme.fx]
    o.effect = e
    o.aura:SetAlpha(0)
    o.auraOut = e and e.auraOut
    o.size = -1 -- re-lay out (the aura's size depends on the effect)
    if e and e.aura then
        o.aura:SetTexture(TEX .. e.aura)
        o.aura:SetVertexColor(g[1], g[2], g[3])
    end
    for _, r in ipairs(o.rays) do r:SetVertexColor(g[1], g[2], g[3]); r:SetAlpha(0) end
end

local COMBO_POWER = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
local ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
local function FeedCombo(o)
    local combo = o.combo
    if not combo then return end
    local show = ns.db.portraitFX.combo and Plain(UnitCanAttack("player", "target")) and true or false
    if show and ns.IsClass("DRUID") then -- druids: only in cat form (energy)
        local ok, pt = pcall(UnitPowerType, "player")
        show = ok and Plain(pt) == ENERGY
    end
    if combo:IsShown() ~= show then combo:SetShown(show) end
    if not show then return end
    local ok, cp = pcall(UnitPower, "player", COMBO_POWER)
    if not ok then return end
    for _, bar in ipairs(combo.sparks) do pcall(bar.SetValue, bar, cp) end
    pcall(combo.ring.SetValue, combo.ring, cp)
end
ns.FeedTargetCombo = function() if overlays.target then FeedCombo(overlays.target) end end

local function Quiet(o)
    o.under:Hide(); o.over:Hide()
end

local function Step(o, dt)
    local db = ns.db.portraitFX
    local fx = o.fx
    if (o.which == "target" and not db.target) or not Follow(o) then Quiet(o) return end
    o.under:Show(); o.over:Show()
    fx.t = fx.t + dt
    local strength = db.strength or 1
    local inCombat = Plain(UnitAffectingCombat(o.unit)) and true or false
    local isPlayer = o.which == "player"
    local stealthed = isPlayer and db.stealth and Plain(IsStealthed and IsStealthed()) and true or false
    o.st = Approach(o.st or 0, stealthed and 1 or 0, dt, 2.2)
    if o.st < 0.002 then o.st = 0 elseif o.st > 0.998 then o.st = 1 end
    o.cb = Approach(o.cb or 0, inCombat and 1 or 0, dt, 3)
    o.cs = Approach(o.cs or 0, (isPlayer and IsCasting(o.unit)) and 1 or 0, dt, 5)
    local hpf = HealthFraction(o.unit)
    o.lo = Approach(o.lo or 0, (hpf and hpf > 0 and hpf < 0.35) and 1 or 0, dt, 3)
    fx.heat = Approach(fx.heat or 0, inCombat and 1 or 0.5, dt, 2)
    local heat, st, cb = fx.heat * strength, o.st, o.cb
    local g = o.theme and o.theme.glow or { 1, 1, 1 }
    local glow = Lerp(Lerp(g, { 1, 0.25, 0.15 }, cb * 0.35), STEALTH_GLOW, st * 0.8)
    local e = o.effect
    local D = o.size * 1.12

    -- a breathing glow round the portrait, a light circling it
    local pulse = 0.8 + 0.2 * math.sin(fx.t * (2.2 + 1.8 * cb))
    o.ringGlow:SetVertexColor(glow[1], glow[2], glow[3])
    o.ringGlow:SetAlpha(math.max(0, math.min(1, 0.18 + 0.35 * heat - 0.1 * st)) * pulse)
    o.halo:SetVertexColor(glow[1], glow[2], glow[3])
    o.halo:SetAlpha(e and math.min(0.6, 0.05 + 0.2 * heat + 0.12 * st) * (0.85 + 0.15 * math.sin(fx.t * 2)) or 0)
    o.sparkA = (o.sparkA or 0) + dt * (1.1 + 1.6 * cb - 0.5 * st) * (isPlayer and 1 or -1)
    local r = D * 0.5
    local x, y = math.cos(o.sparkA) * r, math.sin(o.sparkA) * r
    for _, s in ipairs({ o.spark, o.spark2 }) do s:ClearAllPoints(); s:SetPoint("CENTER", o.over, "CENTER", x, y) end
    o.spark:SetVertexColor(glow[1], glow[2], glow[3])
    o.spark:SetAlpha(math.min(1, 0.4 + 0.5 * heat)); o.spark2:SetAlpha(math.min(1, 0.3 + 0.45 * heat))

    -- inside: stealth darkens the edge, combat glows red, low health beats
    o.inner:SetAlpha(st * 0.6)
    local beat = o.lo > 0.01 and (math.max(0, math.sin(fx.t * 7)) ^ 4) * o.lo or 0
    o.innerLight:SetVertexColor(1, 0.15 + 0.1 * (1 - beat), 0.1)
    o.innerLight:SetAlpha(math.max(cb * (0.22 + 0.13 * math.sin(fx.t * 4)), beat * 0.9) * (1 - 0.6 * st))

    -- stealth: smoke ribbons wind in round the portrait, and a glint catches now and then
    for _, rb in ipairs(o.ribbons) do
        if st == 0 and rb.idle then break end -- out of stealth: nothing to do once they're gone
        rb.idle = st == 0
        rb.ang = rb.ang + dt * rb.spin
        local sz = D * rb.size * (1 + 0.35 * (1 - st))
        for _, t in ipairs({ rb.body, rb.edge }) do
            t:SetSize(sz, sz)
            if t.SetRotation then t:SetRotation(rb.ang) end
        end
        rb.body:SetAlpha(st * st * 0.8)
        rb.edge:SetAlpha(st * st * (0.7 + 0.3 * math.sin(fx.t * 1.3 + rb.ang)))
    end
    if st > 0.5 then
        o.glintAcc = (o.glintAcc or 0) + dt * 0.35
        if o.glintAcc >= 1 then
            o.glintAcc = 0
            local gx, gy = RingPoint(fx, "top", 1.15)
            E(fx, { tex = "spark", x = gx, y = gy, life = 0.45, s0 = 0.22 * fx.W, s1 = 0.03 * fx.W, vrot = 4, col = { 1, 0.96, 1 }, fadeIn = 0.25 })
        end
    end

    -- the class effect (quieter in stealth), and light gathering while you cast
    if e and db.effects then
        fx.acc = fx.acc + dt * e.rate * heat * (1 - 0.7 * st)
        while fx.acc >= 1 do e.emit(fx); fx.acc = fx.acc - 1 end
        if e.aura then
            o.aura:SetAlpha(math.min(1, 0.25 + 0.45 * heat) * (1 - 0.5 * st) * (e.auraOut and (0.75 + 0.25 * math.sin(fx.t * 1.7)) or 1))
            if o.aura.SetRotation then o.aura:SetRotation(fx.t * e.auraSpin) end
        end
        if e.rays then
            for i, ray in ipairs(o.rays) do
                local a = fx.t * e.raySpin + (i - 1) / #o.rays * PI2
                ray:ClearAllPoints()
                ray:SetPoint("CENTER", o.under, "CENTER", math.cos(a) * D * 0.31, math.sin(a) * D * 0.31)
                if ray.SetRotation then ray:SetRotation(a - math.pi / 2) end
                ray:SetAlpha(math.min(1, 0.2 + 0.35 * heat) * (0.75 + 0.25 * math.sin(fx.t * 3 + i)) * (1 - 0.6 * st))
            end
        end
    else
        o.aura:SetAlpha(0)
        for _, ray in ipairs(o.rays) do ray:SetAlpha(0) end
    end
    if o.cs > 0.05 then
        o.castAcc = (o.castAcc or 0) + dt * 18 * o.cs * strength
        while o.castAcc >= 1 do Gather(fx, Lerp(g, { 1, 1, 1 }, 0.3)); o.castAcc = o.castAcc - 1 end
    end
    FeedCombo(o)
    ns.FX.Step(fx, dt)
end

-- In stealth your frame fades half see-through: the Fader multiplies your frame's alpha by this.
function ns.PortraitStealthFade()
    local o = overlays.player
    if not (o and ns.db.portraitFX.stealth) then return 1 end
    return 1 - 0.45 * (o.st or 0)
end

-- === SET UP ===================================================================

local function Setup()
    if overlays.player then return end
    local p, t = Build("player", "player"), Build("target", "target")
    ApplyTheme(p)
    ApplyTheme(t)
    -- At most 60 updates a second, whatever the screen's refresh rate.
    local pending = 0
    local driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", function(_, frameTime)
        pending = pending + frameTime
        if pending < 1 / 60 then return end
        local dt = math.min(pending, 0.1)
        pending = 0
        Step(p, dt)
        Step(t, dt)
    end)
end
ns.PortraitOverlays = overlays

ns.On("PLAYER_LOGIN", Setup)
ns.On("PLAYER_ENTERING_WORLD", function() for _, o in pairs(overlays) do ApplyTheme(o) end end)
ns.On("PLAYER_TARGET_CHANGED", function() if overlays.target then ApplyTheme(overlays.target) end end)
for _, ev in ipairs({ "UNIT_FACTION", "UNIT_CLASSIFICATION_CHANGED" }) do
    ns.On(ev, function(_, unit)
        if unit == "target" and overlays.target then ApplyTheme(overlays.target) end
    end)
end

-- === PARTY PORTRAITS ==========================================================
-- Kept quiet on purpose: a thin ring in each member's class colour, a little brighter while
-- they're in combat, and a slow red heartbeat when they drop under a third of their health.
-- No particles and no per-frame code: everything updates on the game's health and combat
-- events, and the heartbeat is an animation. The ring is our own frame, a child of Blizzard's
-- party frame so it shows, hides, fades and scales with it; Blizzard's frame isn't changed.

local LOW = 0.35 -- the heartbeat starts under this much health
local partyGlows = {}
ns.PartyGlows = partyGlows

local function PartyPortrait(i)
    local frame = Field(Field(_G, "PartyFrame"), "MemberFrame" .. i) or Field(_G, "PartyMemberFrame" .. i)
    local portrait = Field(frame, "Portrait") or Field(_G, "PartyMemberFrame" .. i .. "Portrait")
    return frame, portrait
end

local function BuildPartyGlow(i)
    local frame, portrait = PartyPortrait(i)
    if not (frame and portrait) then return nil end
    local g = CreateFrame("Frame", nil, frame)
    g:SetPoint("CENTER", portrait, "CENTER")
    g:SetFrameLevel((frame:GetFrameLevel() or 1) + 5)
    g.unit, g.portrait = "party" .. i, portrait
    g.ring = Tex(g, "ARTWORK", "uf2_ringglow")
    g.ring:SetAllPoints(); g.ring:SetBlendMode("ADD")
    g.fight = Tex(g, "ARTWORK", "uf2_ringglow", 1) -- the extra brightness in combat
    g.fight:SetAllPoints(); g.fight:SetBlendMode("ADD"); g.fight:SetAlpha(0)
    -- the heartbeat: a bar that's either full or empty, so a hidden health value can drive it
    local low = CreateFrame("StatusBar", nil, g)
    low:SetAllPoints()
    low:SetStatusBarTexture(TEX .. "uf2_ringglow")
    low:SetStatusBarColor(1, 0.12, 0.08)
    low:SetMinMaxValues(0, 1)
    low:SetValue(0)
    local beat = low.CreateAnimationGroup and low:CreateAnimationGroup()
    if beat then -- always beating: only seen while the bar is lit
        local a = beat:CreateAnimation("Alpha")
        if a then a:SetFromAlpha(1); a:SetToAlpha(0.25); a:SetDuration(0.55) end
        beat:SetLooping("BOUNCE")
        beat:Play()
    end
    g.low, g.beat = low, beat
    partyGlows[i] = g
    return g
end

local function UpdatePartyGlow(g)
    local db = ns.db.portraitFX
    local unit = g.unit
    if not (db.party and UnitExists(unit)) or Plain(UnitIsConnected(unit)) == false then g:Hide() return end
    g:Show()
    local w = (g.portrait:GetWidth() or 37)
    if w < 8 then w = 37 end
    if g.w ~= w then g.w = w; g:SetSize(w * 1.35, w * 1.35) end
    local _, class = UnitClass(unit)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[Plain(class) or ""] or { r = 0.8, g = 0.8, b = 0.8 }
    local dead = Plain(UnitIsDeadOrGhost(unit)) == true
    g.ring:SetVertexColor(c.r, c.g, c.b)
    g.fight:SetVertexColor(c.r, c.g, c.b)
    g.ring:SetAlpha(dead and 0.1 or 0.35)
    -- brighter in combat (handed straight to the game if it's hidden from addons)
    local fighting = UnitAffectingCombat(unit)
    if ns.IsSecret(fighting) then
        if g.fight.SetAlphaFromBoolean then pcall(g.fight.SetAlphaFromBoolean, g.fight, fighting, 0.45, 0) end
    else
        g.fight:SetAlpha((fighting and not dead) and 0.45 or 0)
    end
    -- low health
    if dead then g.low:SetMinMaxValues(0, 1); g.low:SetValue(0) return end
    local frac = HealthFraction(unit)
    if frac then
        g.low:SetMinMaxValues(1 - LOW - 0.0001, 1 - LOW) -- full when more than 65% is missing
        g.low:SetValue(1 - frac)
        return
    end
    local max = Plain(UnitHealthMax(unit))
    if UnitHealthMissing and type(max) == "number" and max > 0 then
        local edge = max * (1 - LOW)
        g.low:SetMinMaxValues(edge - 0.01, edge)
        pcall(g.low.SetValue, g.low, UnitHealthMissing(unit))
    else -- nothing to go on: no heartbeat rather than a wrong one
        g.low:SetMinMaxValues(0, 1); g.low:SetValue(0)
    end
end

local function UpdateParty()
    for i = 1, 4 do
        local g = partyGlows[i] or BuildPartyGlow(i)
        if g then UpdatePartyGlow(g) end
    end
end
ns.RefreshPartyGlows = UpdateParty

ns.On("PLAYER_LOGIN", UpdateParty)
for _, ev in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
    ns.On(ev, UpdateParty)
end
for _, ev in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_FLAGS", "UNIT_CONNECTION", "UNIT_NAME_UPDATE" }) do
    ns.On(ev, function(_, unit)
        local i = type(unit) == "string" and tonumber(unit:match("^party(%d)$"))
        if i and partyGlows[i] then UpdatePartyGlow(partyGlows[i]) end
    end)
end

ns.Command("portraits", function(rest)
    local db = ns.db.portraitFX
    local arg = string.lower(rest or "")
    if arg == "target" then db.target = not db.target; ns.Print("Effects on the target's portrait: " .. ns.OnOff(db.target) .. ".")
    elseif arg == "stealth" then db.stealth = not db.stealth; ns.Print("Stealth effects: " .. ns.OnOff(db.stealth) .. ".")
    elseif arg == "party" then db.party = not db.party; UpdateParty(); ns.Print("Party portrait glows: " .. ns.OnOff(db.party) .. ".")
    elseif arg == "effects" then db.effects = not db.effects; ns.Print("Class effects: " .. ns.OnOff(db.effects) .. ".")
    elseif arg:match("^strength") then
        local n = tonumber(arg:match("(%d+)"))
        if n then db.strength = math.max(0.25, math.min(2, n / 100)) end
        ns.Print(("Effect strength: %d%%."):format(math.floor((db.strength or 1) * 100 + 0.5)))
    else
        ns.Print("Portrait effects: class effects " .. ns.OnOff(db.effects) .. ", stealth " .. ns.OnOff(db.stealth)
            .. ", on the target " .. ns.OnOff(db.target) .. ", party " .. ns.OnOff(db.party) .. ".")
        print("  |cffffd100/stealthui portraits effects||stealth||target||party|r — switch each on or off")
        print("  |cffffd100/stealthui portraits strength 50-200|r — how strong the effects are")
        print("  To turn them all off, use the modules window (/stealthui modules).")
    end
end, "effects around Blizzard's portraits (effects, stealth, target, party, strength)", 6)

end)
