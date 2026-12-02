-- StealthCombatUI — Unit frames
-- Player, target and target-of-target frames in retail's shape, beside the middle of the screen:
-- a round 3D portrait in a metal ring at the outer end, with the name, health and power running
-- out from it in a slim housing, and the level on a medallion under the ring.
--   * a class theme: rogues get a glint of steel and drops of poison, mages a turning arcane rune, warlocks fel flames,
--     (warlocks: shadow smoke, fel fire and a turning demonic sigil), priests holy rays, paladins golden radiance, druids leaves, shamans crackling lightning,
--     hunters drifting wilds, warriors embers. A light circles the ring.
--   * the frame reacts: in stealth it fades into the shadows with ribbons of smoke round the ring; a
--     brighter ring and red glow in combat, light spiralling in while you cast, a red heartbeat
--     at low health
--   * combo points as gems under your bars (rogues, and druids in cat form)
--   * targets wear their own class's theme when they're players; NPCs are red / yellow / green
--     by how they feel about you; elites get Blizzard's gold dragon border, rares the silver one
--   * a cast bar under the target (gold when you can interrupt it, grey when you can't)
--
-- Click a frame to target, right-click for the usual menu. They fade with the rest of the
-- interface. To move them: open Edit Mode, or /stealthui frames move (or hold Alt and drag).
-- Ctrl+scroll resizes. /stealthui frames preview shows every class theme on the target frame.
--
-- In combat this client may hide exact health and power from addons. The bars always work
-- (status bars accept hidden values); the numbers show whenever the game lets them.

local _, ns = ...
ns.Define("UnitFrames", function() -- runs only while this module is on (see Core.lua, MODULES)

local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local PORTRAIT = 70
local PI2 = math.pi * 2

local function rand(a, b) return a + math.random() * (b - a) end
local function pick(t) return t[math.random(#t)] end

-- === THEMES ===================================================================

local CLASS_THEMES = {
    ROGUE   = { fx = "blade",    border = { 0.42, 0.38, 0.50 }, glow = { 0.55, 0.30, 0.90 } },
    MAGE    = { fx = "arcane",   border = { 0.45, 0.60, 0.95 }, glow = { 0.80, 0.45, 1.00 } },
    WARLOCK = { fx = "demonic",  border = { 0.48, 0.30, 0.58 }, glow = { 0.45, 1.00, 0.25 } },
    PRIEST  = { fx = "holy",     border = { 0.85, 0.85, 0.80 }, glow = { 1.00, 0.92, 0.60 } },
    PALADIN = { fx = "radiance", border = { 0.95, 0.75, 0.35 }, glow = { 1.00, 0.85, 0.40 } },
    DRUID   = { fx = "leaves",   border = { 0.55, 0.42, 0.22 }, glow = { 0.45, 0.95, 0.35 } },
    SHAMAN  = { fx = "storm",    border = { 0.25, 0.45, 0.80 }, glow = { 0.55, 0.75, 1.00 } },
    HUNTER  = { fx = "wilds",    border = { 0.50, 0.62, 0.35 }, glow = { 0.95, 0.75, 0.35 } },
    WARRIOR = { fx = "embers",   border = { 0.60, 0.45, 0.32 }, glow = { 1.00, 0.45, 0.15 } },
}
local CREATURE_THEMES = {
    hostile  = { border = { 0.55, 0.20, 0.17 }, glow = { 1.00, 0.25, 0.20 } },
    neutral  = { border = { 0.62, 0.56, 0.22 }, glow = { 1.00, 0.90, 0.30 } },
    friendly = { border = { 0.22, 0.52, 0.26 }, glow = { 0.30, 1.00, 0.40 } },
}
local CLASSIFICATION = {
    elite     = { fx = "gold",   border = { 1.00, 0.80, 0.30 }, label = "Elite",      wings = { 1.00, 0.80, 0.38 },
                  dragon = { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold" } },
    rareelite = { fx = "silver", border = { 1.00, 0.80, 0.30 }, label = "Rare Elite", wings = { 0.88, 0.90, 0.98 },
                  dragon = { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Silver", "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold" } },
    rare      = { fx = "silver", border = { 0.80, 0.82, 0.88 }, label = "Rare",       wings = { 0.88, 0.90, 0.98 },
                  dragon = { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Silver" } },
    worldboss = { fx = "embers", border = { 1.00, 0.45, 0.20 }, label = "Boss",       wings = { 1.00, 0.70, 0.30 },
                  dragon = { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold-Winged", "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold" } },
}

local function ClassColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return { c.r, c.g, c.b } end
    return { 1, 1, 1 }
end

-- === PORTRAIT EFFECTS =========================================================
-- Each effect emits particles around the portrait (W = portrait width) through the same
-- little particle engine as the spell glows. rate = particles per second in combat.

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
ns.UF_EFFECTS = EFFECTS

-- === BUILDING A FRAME =========================================================
-- Retail's shape: the 3D portrait sits in a round metal ring at the outer end, and the name,
-- health and power run out from it in a slim housing. Around the ring, in your class colour:
-- a glow that breathes, a spark that circles the ring, and the class effect (smoke, runes...).
-- Elite targets get gold dragon wings behind the ring, rares silver ones.

local D = 84                      -- the ring's diameter
local FW, FH = 300, 88            -- the whole frame
local HOUSING_TOP, HOUSING_H = 22, 46
local MODEL = math.floor(D * 0.68 + 0.5) -- the 3D view: a square that fits inside the ring
local PIPS = 5

local function Bar(parent, height, r, g, b)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture(TEX .. "uf_bar")
    bar:SetStatusBarColor(r, g, b)
    bar:SetHeight(height)
    bar:SetMinMaxValues(0, 1)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.55)
    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.text:SetPoint("CENTER", 0, 0)
    bar.text:SetShadowOffset(1, -1)
    return bar
end

local frames = {}

local function OnEnter(self)
    if not self.unit or not UnitExists(self.unit) then return end
    GameTooltip_SetDefaultAnchor(GameTooltip, self)
    GameTooltip:SetUnit(self.unit)
    GameTooltip:Show()
end

local function Tex(parent, layer, name, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    if name then t:SetTexture(TEX .. name) end
    return t
end

local RefreshModel, RefreshModelSoon, FadeFrame, UpdatePips, HookEditMode, UpdateInfo, ShowDragon -- defined further down

local function Build(key, unit, mirrored)
    local f = CreateFrame("Button", "SCUI_" .. key .. "Frame", UIParent, "SecureUnitButtonTemplate")
    f.key, f.unit, f.mirrored = key, unit, mirrored
    f:SetSize(FW, FH)
    f:SetFrameStrata("LOW")
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetScript("OnEnter", OnEnter)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if (self.unlocked or IsAltKeyDown()) and not InCombatLockdown() then self:StartMoving() end
    end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.db.unitFrames[key:lower()] = { point, x, y }
    end)
    local sx = mirrored and -1 or 1            -- +1: the ring is on the left
    local ringX = mirrored and (FW - D / 2) or D / 2

    -- the housing for the name and bars, tucked behind the ring
    local housing = CreateFrame("Frame", nil, f)
    housing:SetPoint("TOPLEFT", mirrored and 0 or D - 16, -HOUSING_TOP)
    housing:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", mirrored and -(D - 16) or 0, -(HOUSING_TOP + HOUSING_H))
    housing:SetFrameLevel(f:GetFrameLevel() + 1)
    f.housing = housing
    f.hglow = Tex(housing, "BACKGROUND", "uf2_housing_glow")
    f.hglow:SetPoint("TOPLEFT", -10, 10) -- the glow texture has a matching margin round the housing
    f.hglow:SetPoint("BOTTOMRIGHT", 10, -10)
    f.hglow:SetBlendMode("ADD")
    f.hbody = Tex(housing, "BORDER", "uf2_housing")
    f.hbody:SetAllPoints()
    f.hbody:SetVertexColor(0.85, 0.82, 0.78)
    if mirrored then f.hbody:SetTexCoord(1, 0, 0, 1) end

    -- the ring and everything in and around it
    local ring = CreateFrame("Frame", nil, f)
    ring:SetSize(D, D)
    ring:SetPoint("CENTER", f, "TOPLEFT", ringX, -FH / 2)
    ring:SetFrameLevel(f:GetFrameLevel() + 3)
    f.pbox = ring

    f.wings = Tex(f, "BACKGROUND", "uf2_wings", -2) -- elites: dragon wings behind the ring
    local WS = D * 256 / 112 * 0.78
    f.wings:SetSize(WS, WS)
    f.wings:SetPoint("CENTER", ring, "CENTER", -sx * WS * 64 / 256, 0)
    if not mirrored then f.wings:SetTexCoord(1, 0, 0, 1) end
    f.wings:Hide()

    f.halo = Tex(f, "BACKGROUND", "glow", -1) -- a soft light behind the ring
    f.halo:SetPoint("CENTER", ring, "CENTER")
    f.halo:SetSize(D * 1.9, D * 1.9)
    f.halo:SetBlendMode("ADD")
    f.halo:SetAlpha(0)

    f.auraOut = Tex(f, "BACKGROUND", nil, 0) -- a big sigil turning behind the whole ring (warlocks)
    f.auraOut:SetPoint("CENTER", ring, "CENTER")
    f.auraOut:SetSize(D * 1.6, D * 1.6)
    f.auraOut:SetBlendMode("ADD")
    f.auraOut:SetAlpha(0)

    f.back = CreateFrame("Frame", nil, ring) -- behind the head: disc, arcane rune, holy rays
    f.back:SetAllPoints()
    f.back:SetFrameLevel(ring:GetFrameLevel() + 1)
    f.disc = Tex(f.back, "BACKGROUND", "uf2_disc")
    f.disc:SetAllPoints()
    f.aura = Tex(f.back, "ARTWORK")
    f.aura:SetPoint("CENTER")
    f.aura:SetSize(D * 0.95, D * 0.95)
    f.aura:SetBlendMode("ADD")
    f.aura:SetAlpha(0)
    f.rays = {}
    for i = 1, 6 do
        local r = Tex(f.back, "ARTWORK", "ray")
        r:SetBlendMode("ADD")
        r:SetSize(D * 0.22, D * 0.62)
        r:SetAlpha(0)
        f.rays[i] = r
    end

    -- the 3D head, in a square that fits inside the ring (models can't be cut round), and a
    -- flat portrait for units too far away to draw
    local hold = CreateFrame("Frame", nil, ring)
    hold:SetSize(MODEL, MODEL)
    hold:SetPoint("CENTER")
    hold:SetFrameLevel(ring:GetFrameLevel() + 2)
    f.model = CreateFrame("PlayerModel", nil, hold)
    f.model:SetAllPoints()
    f.model:SetScript("OnShow", function() RefreshModelSoon(f) end) -- models forget what they show when hidden
    f.flat = Tex(f.back, "ARTWORK", nil, 2)
    f.flat:SetPoint("CENTER")
    f.flat:SetSize(D * 0.80, D * 0.80)
    f.flat:Hide()

    -- over the head: shading at the edge, stealth / combat light, the metal ring, dead shade
    local top = CreateFrame("Frame", nil, ring)
    top:SetAllPoints()
    top:SetFrameLevel(ring:GetFrameLevel() + 4)
    f.vignette = Tex(top, "BACKGROUND", "uf2_vignette")
    f.vignette:SetAllPoints()
    f.shade = Tex(top, "BORDER", "uf2_disc")
    f.shade:SetAllPoints()
    f.shade:SetVertexColor(0, 0, 0)
    f.shade:SetAlpha(0.65)
    f.shade:Hide()
    f.inner = Tex(top, "BORDER", "uf2_inner", 1) -- darkens the edge of the portrait in stealth
    f.inner:SetAllPoints()
    f.inner:SetVertexColor(0, 0, 0)
    f.inner:SetAlpha(0)
    f.innerLight = Tex(top, "ARTWORK", "uf2_inner") -- red in combat, a heartbeat at low health
    f.innerLight:SetAllPoints()
    f.innerLight:SetBlendMode("ADD")
    f.innerLight:SetAlpha(0)
    f.ringGlow = Tex(top, "ARTWORK", "uf2_ringglow", 1)
    f.ringGlow:SetPoint("CENTER")
    f.ringGlow:SetSize(D * 1.3, D * 1.3)
    f.ringGlow:SetBlendMode("ADD")
    f.border = Tex(top, "OVERLAY", "uf2_ring")
    f.border:SetAllPoints()
    f.spark = Tex(top, "OVERLAY", "glow", 1) -- a light circling the ring
    f.spark:SetSize(26, 26)
    f.spark:SetBlendMode("ADD")
    f.spark2 = Tex(top, "OVERLAY", "glow", 2)
    f.spark2:SetSize(10, 10)
    f.spark2:SetBlendMode("ADD")

    -- Blizzard's elite / rare dragon (targets only), drawn over the ring as retail does
    f.dragon = Tex(top, "OVERLAY", nil, 3)
    f.dragon:Hide()

    -- level medallion under the ring
    local badge = CreateFrame("Frame", nil, ring)
    badge:SetSize(26, 26)
    badge:SetPoint("CENTER", ring, "BOTTOM", sx * 22, 8)
    badge:SetFrameLevel(ring:GetFrameLevel() + 6)
    f.badgeTex = Tex(badge, "ARTWORK", "uf_badge")
    f.badgeTex:SetAllPoints()
    f.level = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.level:SetPoint("CENTER", 0, 0)

    -- particles around the ring
    local fx = CreateFrame("Frame", nil, f)
    fx:SetPoint("CENTER", ring, "CENTER")
    fx:SetSize(PORTRAIT, PORTRAIT)
    fx:SetFrameLevel(ring:GetFrameLevel() + 8)
    fx.live, fx.pool, fx.W, fx.acc, fx.t, fx.max = {}, {}, PORTRAIT, 0, 0, 120
    fx.style = { color = { 1, 1, 1 } }
    f.fx = fx

    -- stealth: two smoke ribbons wrapping the ring (they turn slowly), and a shimmer that
    -- passes over the whole frame
    -- The ribbons live on their own layer so they stay clear while the frame fades in stealth;
    -- the effects loop keeps it on the ring, at the frame's size and the interface's fade.
    local rlayer = CreateFrame("Frame", nil, UIParent)
    rlayer:SetSize(D, D)
    rlayer:SetFrameStrata("LOW")
    rlayer:SetFrameLevel(ring:GetFrameLevel() + 9)
    f.ribbonLayer = rlayer
    f.ribbons = {}
    for i, spec in ipairs({ { 1.36, -0.28, 0.0 }, { 1.50, 0.20, 3.3 } }) do
        local body = Tex(rlayer, "ARTWORK", "uf2_ribbon")
        body:SetPoint("CENTER", rlayer, "CENTER")
        body:SetBlendMode("BLEND")
        body:SetVertexColor(0.09, 0.06, 0.15)
        local edge = Tex(rlayer, "ARTWORK", "uf2_ribbon_edge", 1)
        edge:SetPoint("CENTER", rlayer, "CENTER")
        edge:SetBlendMode("ADD")
        edge:SetVertexColor(0.70, 0.52, 1)
        body:SetAlpha(0); edge:SetAlpha(0)
        f.ribbons[i] = { body = body, edge = edge, size = D * spec[1], spin = spec[2], ang = spec[3] }
    end
    local shim = CreateFrame("Frame", nil, f)
    shim:SetAllPoints()
    shim:SetFrameLevel(f:GetFrameLevel() + 12)
    if shim.SetClipsChildren then shim:SetClipsChildren(true) end
    f.shimmer = Tex(shim, "OVERLAY", "uf_sheen")
    f.shimmer:SetSize(FH * 1.8, FH * 1.8)
    f.shimmer:SetBlendMode("ADD")
    f.shimmer:SetVertexColor(0.6, 0.58, 0.9)
    f.shimmer:SetAlpha(0)
    f.shimClip = shim

    -- name above the housing, bars inside it
    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", mirrored and 10 or D + 4, -2)
    content:SetPoint("BOTTOMRIGHT", f, "TOPRIGHT", mirrored and -(D + 4) or -10, -(HOUSING_TOP + HOUSING_H - 7))
    content:SetFrameLevel(f:GetFrameLevel() + 2)
    f.panel = content
    f.name = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.name:SetPoint(mirrored and "TOPRIGHT" or "TOPLEFT", mirrored and -4 or 4, -3)
    f.name:SetJustifyH(mirrored and "RIGHT" or "LEFT")
    f.name:SetWordWrap(false)
    f.tag = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.tag:SetPoint(mirrored and "TOPLEFT" or "TOPRIGHT", mirrored and 4 or -4, -4)
    f.tag:SetJustifyH(mirrored and "LEFT" or "RIGHT")
    f.name:SetPoint(mirrored and "LEFT" or "RIGHT", f.tag, mirrored and "RIGHT" or "LEFT", mirrored and 6 or -6, 0)

    f.health = Bar(content, 18, 0.18, 0.78, 0.30)
    f.health:SetPoint("TOPLEFT", 0, -(HOUSING_TOP + 5))
    f.health:SetPoint("TOPRIGHT", 0, -(HOUSING_TOP + 5))
    f.power = Bar(content, 10, 1, 0.85, 0.2)
    f.power:SetPoint("TOPLEFT", f.health, "BOTTOMLEFT", 0, -4)
    f.power:SetPoint("TOPRIGHT", f.health, "BOTTOMRIGHT", 0, -4)
    f.power.text:SetFontObject("GameFontHighlightSmall")

    -- shown while you move the frames (Edit Mode or /stealthui frames move)
    local box = CreateFrame("Frame", nil, f)
    box:SetPoint("TOPLEFT", -4, 4)
    box:SetPoint("BOTTOMRIGHT", 4, -4)
    box:SetFrameLevel(f:GetFrameLevel() + 20)
    local boxBg = box:CreateTexture(nil, "BACKGROUND")
    boxBg:SetAllPoints()
    boxBg:SetColorTexture(0.25, 0.55, 1, 0.18)
    local boxEdge = Tex(box, "BORDER", "uf_card_edge")
    boxEdge:SetAllPoints()
    boxEdge:SetVertexColor(0.4, 0.75, 1)
    box.label = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    box.label:SetPoint("BOTTOM", box, "TOP", 0, 2)
    box.label:SetText((mirrored and "Target" or "Player") .. " frame: drag to move, Ctrl+scroll to resize")
    box:Hide()
    f.moveBox = box

    frames[key] = f
    return f
end

-- Combo points as gems under the player's bars. Each gem is a tiny status bar that fills
-- between n-1 and n points, so it works even when the game hides the number in combat.
local function BuildPips(f)
    local row = CreateFrame("Frame", nil, f)
    row:SetSize(PIPS * 16, 14)
    row:SetPoint("TOPLEFT", f, "TOPLEFT", D + 8, -(HOUSING_TOP + HOUSING_H + 4))
    row:SetFrameLevel(f:GetFrameLevel() + 3)
    row.gems = {}
    for i = 1, PIPS do
        local bg = Tex(row, "BACKGROUND", "uf2_pip_bg")
        bg:SetSize(14, 14)
        bg:SetPoint("LEFT", (i - 1) * 16, 0)
        local gem = CreateFrame("StatusBar", nil, row)
        gem:SetSize(10, 10)
        gem:SetPoint("CENTER", bg, "CENTER")
        gem:SetStatusBarTexture(TEX .. "uf2_pip")
        gem:SetMinMaxValues(i - 1, i)
        gem:SetValue(0)
        if gem.SetOrientation then gem:SetOrientation("VERTICAL") end
        row.gems[i] = gem
    end
    row:Hide()
    f.pips = row
    return row
end

local function BuildSmall(key, unit, parent)
    local f = CreateFrame("Button", "SCUI_" .. key .. "Frame", parent, "SecureUnitButtonTemplate")
    f.key, f.unit, f.small = key, unit, true
    f:SetSize(150, 28)
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetScript("OnEnter", OnEnter)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local bg = Tex(f, "BACKGROUND", "uf_card")
    bg:SetAllPoints()
    bg:SetVertexColor(0.07, 0.07, 0.09)
    bg:SetAlpha(0.9)
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetPoint("TOPLEFT", 8, -3)
    f.name:SetPoint("TOPRIGHT", -8, -3)
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.health = Bar(f, 6, 0.18, 0.78, 0.30)
    f.health:SetPoint("BOTTOMLEFT", 8, 5)
    f.health:SetPoint("BOTTOMRIGHT", -8, 5)
    f.health.text:Hide()
    frames[key] = f
    return f
end

-- === FILLING IN ===============================================================

local function SafeBar(bar, value, max)
    pcall(bar.SetMinMaxValues, bar, 0, max)
    pcall(bar.SetValue, bar, value)
end

-- "4,708 / 4,708" when the numbers are readable; when the game hides them, it can still
-- print them for us (formatting a hidden number is allowed, doing maths with it isn't).
local function Numbers(fs, value, max)
    if not (ns.db and ns.db.unitFrames.numbers) then fs:SetText("") return end
    if not ns.IsSecret(value) and not ns.IsSecret(max) and type(value) == "number" and type(max) == "number" then
        if max <= 0 then fs:SetText("") return end
        local fmt = BreakUpLargeNumbers or tostring
        fs:SetText(fmt(value) .. " / " .. fmt(max))
        return
    end
    if not pcall(fs.SetFormattedText, fs, "%d / %d", value, max) then fs:SetText("") end
end

local function Theme(unit)
    if UnitIsPlayer(unit) then
        local _, class = UnitClass(unit)
        local t = CLASS_THEMES[class or ""] or CLASS_THEMES.WARRIOR
        return t, ClassColor(class)
    end
    local reaction = UnitReaction(unit, "player")
    if ns.IsSecret(reaction) then reaction = 4 end
    local base = (reaction or 4) <= 3 and CREATURE_THEMES.hostile or (reaction or 4) == 4 and CREATURE_THEMES.neutral
        or CREATURE_THEMES.friendly
    local nameColor = { base.glow[1], base.glow[2] * 0.95, base.glow[3] }
    local cls = UnitClassification and UnitClassification(unit)
    local c = not ns.IsSecret(cls) and CLASSIFICATION[cls or ""]
    if c then
        return { fx = c.fx, border = c.border, glow = base.glow, label = c.label, wings = c.wings, dragon = c.dragon }, nameColor
    end
    return base, nameColor
end

-- Places Blizzard's dragon around the ring the way the game's own target frame does. Measured
-- from Blizzard's frame in game, in widths of the portrait ring: the dragon art is 1.37 rings
-- tall, its top-right corner 0.85 to the right of the ring's centre and 0.69 above it.
local DRAGON_TALL, DRAGON_RIGHT, DRAGON_UP = 1.372, 0.847, 0.690
function ShowDragon(f, names)
    if not (C_Texture and C_Texture.GetAtlasInfo and f.dragon.SetAtlas) then return false end
    for _, name in ipairs(names) do
        local ok, info = pcall(C_Texture.GetAtlasInfo, name)
        if ok and info and info.width and info.width > 0 then
            f.dragon:SetAtlas(name)
            f.dragon:SetVertexColor(1, 1, 1)
            local h = DRAGON_TALL * D
            f.dragon:SetSize(h * info.width / (info.height > 0 and info.height or info.width), h)
            f.dragon:ClearAllPoints()
            f.dragon:SetPoint("TOPRIGHT", f.pbox, "CENTER", DRAGON_RIGHT * D, DRAGON_UP * D)
            f.dragon:Show()
            return true
        end
    end
    return false
end

local function ApplyTheme(f, theme, nameColor)
    f.theme = theme
    local b, g = theme.border, theme.glow
    -- the metal keeps its own colour, with a hint of the theme
    f.border:SetVertexColor(0.70 + 0.30 * b[1], 0.68 + 0.30 * b[2], 0.66 + 0.30 * b[3])
    f.badgeTex:SetVertexColor(0.70 + 0.30 * b[1], 0.68 + 0.30 * b[2], 0.66 + 0.30 * b[3])
    f.hglow:SetVertexColor(g[1], g[2], g[3])
    f.ringGlow:SetVertexColor(g[1], g[2], g[3])
    f.spark:SetVertexColor(g[1], g[2], g[3])
    f.spark2:SetVertexColor(1, 1, 1)
    f.disc:SetVertexColor(g[1] * 0.35, g[2] * 0.35, g[3] * 0.35)
    f.name:SetTextColor(nameColor[1], nameColor[2], nameColor[3])
    f.nameColor = nameColor
    f.tag:SetText(theme.label or "")
    f.tag:SetTextColor(b[1], b[2], b[3])
    f.fx.style = { color = g }
    f.halo:SetVertexColor(g[1], g[2], g[3])
    -- elites and rares: Blizzard's dragon around the portrait; drawn wings only if this
    -- client doesn't have Blizzard's art. Never on your own frame.
    f.dragon:Hide()
    f.wings:Hide()
    if f.mirrored and theme.dragon and not ShowDragon(f, theme.dragon) and theme.wings then
        f.wings:SetVertexColor(theme.wings[1], theme.wings[2], theme.wings[3])
        f.wings:Show()
    end
    local effect = theme.fx and EFFECTS[theme.fx]
    f.effect = effect
    f.aura:SetAlpha(0)
    f.auraOut:SetAlpha(0)
    f.auraTex = nil
    if effect and effect.aura then
        f.auraTex = effect.auraOut and f.auraOut or f.aura
        f.auraTex:SetTexture(TEX .. effect.aura)
        f.auraTex:SetVertexColor(g[1], g[2], g[3])
    end
    for _, r in ipairs(f.rays) do r:SetVertexColor(g[1], g[2], g[3]); r:SetAlpha(0) end
end

-- 3D models keep their camera from when they were set up: after a resize they draw the head
-- in the wrong place, so point the camera at the unit again.
-- Shows the flat 2D portrait instead of the 3D one.
local function ShowFlat(f)
    f.model:Hide()
    if SetPortraitTexture then pcall(SetPortraitTexture, f.flat, f.unit) end
    f.flat:Show()
end

-- Loads the unit into the 3D portrait. The old model is cleared first: if the game can't
-- draw this unit, a model frame quietly keeps showing whoever it showed before (that's how
-- your own face ended up on a target). If loading fails outright, the flat portrait is used.
local function LoadModel(f, fresh)
    local m = f.model
    if fresh and m.ClearModel then pcall(m.ClearModel, m) end -- only for a new unit: clearing blinks
    local ok = pcall(m.SetUnit, m, f.unit)
    pcall(m.SetPortraitZoom, m, 1)
    pcall(m.SetCamDistanceScale, m, 1)
    if m.RefreshCamera then pcall(m.RefreshCamera, m) end
    if not ok then ShowFlat(f) end
end

function RefreshModel(f)
    local m = f.model
    if not m or not m:IsShown() or not UnitExists(f.unit) then return end
    m:ClearAllPoints()
    m:SetAllPoints(m:GetParent())
    LoadModel(f)
end

function RefreshModelSoon(f)
    if not C_Timer then RefreshModel(f) return end
    C_Timer.After(0, function() RefreshModel(f) end)     -- after the new size is laid out
    C_Timer.After(0.2, function() RefreshModel(f) end)   -- and once more, after the model reloads
end

local function UpdatePortrait(f, fresh)
    if f.small or not f.model then return end -- target-of-target has no portrait
    local unit = f.unit
    if not UnitExists(unit) then return end
    local visible = UnitIsVisible(unit)
    if f.modelFaded then -- the frame is faded out: models ignore fading, so keep it hidden
        f.model:Hide()
        f.flat:Hide()
    elseif visible and not ns.IsSecret(visible) then
        f.flat:Hide()
        f.model:Show()
        LoadModel(f, fresh)
    else
        ShowFlat(f)
    end
end

local function UpdateHealth(f)
    local hp, max = UnitHealth(f.unit), UnitHealthMax(f.unit)
    SafeBar(f.health, hp, max)
    if not f.small then Numbers(f.health.text, hp, max) end
    local dead = UnitIsDeadOrGhost(f.unit)
    if f.shade then f.shade:SetShown(dead and not ns.IsSecret(dead) or false) end
end

local function UpdatePower(f)
    if f.small then return end
    local p, max = UnitPower(f.unit), UnitPowerMax(f.unit)
    SafeBar(f.power, p, max)
    Numbers(f.power.text, p, max)
    local _, token = UnitPowerType(f.unit)
    local c = token and PowerBarColor and PowerBarColor[token]
    if c then f.powerColor = { c.r, c.g, c.b }; f.power:SetStatusBarColor(c.r, c.g, c.b) end
end

function UpdateInfo(f)
    local unit = f.unit
    if not UnitExists(unit) then return end
    local name = UnitName(unit)
    pcall(f.name.SetText, f.name, name or "")
    if f.small then
        UpdateHealth(f)
        return
    end
    local level = UnitLevel(unit)
    if ns.IsSecret(level) then pcall(f.level.SetText, f.level, level)
    elseif level and level > 0 then f.level:SetText(level); f.level:SetTextColor(1, 0.82, 0)
    else f.level:SetText("??"); f.level:SetTextColor(1, 0.2, 0.2) end
    local theme, nameColor
    if f.previewClass then
        theme, nameColor = CLASS_THEMES[f.previewClass], ClassColor(f.previewClass)
        f.name:SetText(LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[f.previewClass] or f.previewClass)
    else
        theme, nameColor = Theme(unit)
    end
    ApplyTheme(f, theme, nameColor)
    UpdateHealth(f)
    UpdatePower(f)
    UpdatePortrait(f, true) -- a new target, or the frame's first fill
end
ns.UpdateUnitFrame = UpdateInfo

-- === EFFECTS LOOP =============================================================
-- On top of the class effect, the portrait reacts to what you're doing:
--   stealth  you fade into the shadows: the whole frame turns half see-through and cold grey,
--            a shimmer passes over it now and then, two ribbons of smoke wrap the ring and turn
--            slowly, and a glint like a drawn blade catches on them
--   combat   the ring burns brighter and the inside glows red, the effect flares up
--   casting  light spirals into the portrait while you cast or channel
--   low life a red heartbeat inside the ring (when the game lets addons read your health)

local STEALTH_GLOW = { 0.55, 0.50, 0.90 } -- cold moonlit violet

-- A point on the ring, `where` = "top", "sides", "bottom" or anywhere.
local function RingPoint(fx, where, rScale)
    local a
    if where == "top" then a = rand(0.2, 0.8) * math.pi
    elseif where == "bottom" then a = -rand(0.2, 0.8) * math.pi
    elseif where == "sides" then a = (math.random() < 0.5 and 0 or math.pi) + rand(-0.6, 0.6)
    else a = rand(0, PI2) end
    local r = fx.W * 0.62 * (rScale or 1)
    return math.cos(a) * r, math.sin(a) * r, a
end

local COLD = { 0.50, 0.52, 0.62 }
local HEALTH = { 0.18, 0.78, 0.30 }

-- Casting: light drawn in from the ring to the portrait.
local function Gather(fx, col)
    local W = fx.W
    local a = rand(0, PI2)
    local r = W * rand(0.7, 0.85)
    E(fx, { tex = "spark", orbit = { r = r, ang = a, w = rand(2.5, 4) * (math.random() < 0.5 and -1 or 1), dr = -r * 1.4 },
        life = 0.6, s0 = rand(0.12, 0.2) * W, s1 = 0.04 * W, col = col, flicker = true, fadeIn = 0.2 })
end

local function Lerp(a, b, k) return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k } end
local function Approach(cur, target, dt, speed) return cur + (target - cur) * math.min(1, dt * speed) end

-- Your health as 0..1 when the game lets addons read it (nil in combat on this client).
local function HealthFraction(unit)
    local hp, max = UnitHealth(unit), UnitHealthMax(unit)
    if ns.IsSecret(hp) or ns.IsSecret(max) or type(hp) ~= "number" or type(max) ~= "number" or max <= 0 then return nil end
    return hp / max
end

local function IsCasting(unit)
    local c = UnitCastingInfo(unit)
    if c == nil then c = UnitChannelInfo(unit) end
    return c ~= nil
end

local function Effects(f, dt)
    local fx = f.fx
    fx.t = fx.t + dt
    local db = ns.db.unitFrames
    local strength = db.effectStrength or 1
    local on = db.effects and f:GetEffectiveAlpha() > 0.05 and UnitExists(f.unit)
    local inCombat = on and UnitAffectingCombat(f.unit)
    if ns.IsSecret(inCombat) then inCombat = false end
    inCombat = inCombat and true or false
    local isPlayer = UnitIsUnit and UnitIsUnit(f.unit, "player")
    if ns.IsSecret(isPlayer) then isPlayer = false end

    -- states, eased so they fade in and out
    local stealthed = on and isPlayer and IsStealthed and IsStealthed()
    if ns.IsSecret(stealthed) then stealthed = false end
    stealthed = stealthed and true or false
    f.st = Approach(f.st or 0, stealthed and 1 or 0, dt, 2.2)
    if f.st < 0.002 then f.st = 0 elseif f.st > 0.998 then f.st = 1 end
    f.cb = Approach(f.cb or 0, inCombat and 1 or 0, dt, 3)
    local casting = on and isPlayer and IsCasting(f.unit)
    f.cs = Approach(f.cs or 0, casting and 1 or 0, dt, 5)
    local hpf = on and HealthFraction(f.unit)
    local low = hpf and hpf > 0 and hpf < 0.35
    f.lo = Approach(f.lo or 0, low and 1 or 0, dt, 3)

    local intensity = on and (inCombat and 1 or 0.5) or 0
    fx.heat = Approach(fx.heat or 0, intensity, dt, 2)
    local heat = fx.heat * strength
    local st, cb = f.st, f.cb
    local e = f.effect
    local g = f.theme and f.theme.glow or { 1, 1, 1 }
    local glow = Lerp(Lerp(g, { 1, 0.25, 0.15 }, cb * 0.35), STEALTH_GLOW, st * 0.8)

    -- the ring: a breathing glow and a light that circles it
    local pulse = 0.8 + 0.2 * math.sin(fx.t * (2.2 + 1.8 * cb))
    f.ringGlow:SetVertexColor(glow[1], glow[2], glow[3])
    f.ringGlow:SetAlpha(on and math.max(0, math.min(1, (0.22 + 0.4 * heat - 0.12 * st))) * pulse or 0)
    f.hglow:SetAlpha(on and math.min(0.8, 0.12 + 0.25 * heat) * pulse * (1 - 0.6 * st) or 0)
    f.halo:SetVertexColor(glow[1], glow[2], glow[3])
    f.halo:SetAlpha(e and on and math.min(0.7, (0.06 + 0.22 * heat + 0.15 * st)) * (0.85 + 0.15 * math.sin(fx.t * 2)) or 0)
    if on then
        f.sparkA = (f.sparkA or 0) + dt * (1.1 + 1.6 * cb - 0.5 * st) * (f.mirrored and -1 or 1)
        local r = D * 0.45
        local x, y = math.cos(f.sparkA) * r, math.sin(f.sparkA) * r
        f.spark:ClearAllPoints(); f.spark:SetPoint("CENTER", f.pbox, "CENTER", x, y)
        f.spark2:ClearAllPoints(); f.spark2:SetPoint("CENTER", f.pbox, "CENTER", x, y)
        f.spark:SetVertexColor(glow[1], glow[2], glow[3])
        f.spark:SetAlpha(math.min(1, 0.45 + 0.55 * heat))
        f.spark2:SetAlpha(math.min(1, 0.35 + 0.5 * heat))
    else
        f.spark:SetAlpha(0); f.spark2:SetAlpha(0)
    end

    -- inside the ring: stealth darkens the edge; combat glows red; low health beats
    f.inner:SetAlpha(on and st * 0.6 or 0)
    local beat = f.lo > 0.01 and (math.max(0, math.sin(fx.t * 7)) ^ 4) * f.lo or 0
    local red = math.max(cb * (0.25 + 0.15 * math.sin(fx.t * 4)), beat * 0.9)
    f.innerLight:SetVertexColor(1, 0.15 + 0.1 * (1 - beat), 0.1)
    f.innerLight:SetAlpha(on and red * (1 - 0.6 * st) or 0)
    f.disc:SetVertexColor(glow[1] * (0.35 - 0.2 * st), glow[2] * (0.35 - 0.2 * st), glow[3] * (0.35 - 0.2 * st))

    -- stealth: the frame fades half see-through, its colours turn cold
    local frameA = (f.fadeAlpha or 1) * (1 - 0.45 * st)
    if math.abs(frameA - (f.frameA or -1)) > 0.005 then f.frameA = frameA; f:SetAlpha(frameA) end
    if st > 0.002 or (f.coldWas or 0) > 0.002 then
        f.coldWas = st
        local k = 0.7 * st
        local h = Lerp(HEALTH, COLD, k)
        f.health:SetStatusBarColor(h[1], h[2], h[3])
        local pc = Lerp(f.powerColor or { 1, 0.85, 0.2 }, COLD, k)
        f.power:SetStatusBarColor(pc[1], pc[2], pc[3])
        local nc = Lerp(f.nameColor or { 1, 1, 1 }, { 0.7, 0.7, 0.78 }, k)
        f.name:SetTextColor(nc[1], nc[2], nc[3])
        local mc = Lerp({ 0.82, 0.8, 0.78 }, { 0.62, 0.64, 0.75 }, k)
        f.border:SetVertexColor(mc[1], mc[2], mc[3])
    end
    -- the smoke ribbons: they wind in as you slip into stealth and drift apart as you leave
    local rl = f.ribbonLayer
    if st > 0 then
        if not rl:IsShown() then rl:Show() end
        local scale = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        if math.abs(scale - (rl.lastScale or 0)) > 0.001 then rl.lastScale = scale; rl:SetScale(scale) end
        rl:ClearAllPoints()
        rl:SetPoint("CENTER", f.pbox, "CENTER")
        rl:SetAlpha(f.fadeAlpha or 1)
    elseif rl:IsShown() then
        rl:Hide()
    end
    for _, rb in ipairs(f.ribbons) do
        rb.ang = rb.ang + dt * rb.spin
        local sz = rb.size * (1 + 0.35 * (1 - st))
        local a = on and st * st or 0
        for _, t in ipairs({ rb.body, rb.edge }) do
            t:SetSize(sz, sz)
            if t.SetRotation then t:SetRotation(rb.ang) end
        end
        rb.body:SetAlpha(a * 0.8)
        rb.edge:SetAlpha(a * (0.7 + 0.3 * math.sin(fx.t * 1.3 + rb.ang)))
    end
    -- a slow shimmer across the frame every few seconds
    if on and st > 0.05 then
        local cycle = (fx.t % 4.5) / 1.6
        if cycle < 1 then
            f.shimmer:ClearAllPoints()
            f.shimmer:SetPoint("CENTER", f.shimClip, "CENTER", (cycle - 0.5) * (FW + FH * 1.8) * (f.mirrored and -1 or 1), 0)
            f.shimmer:SetAlpha(math.sin(cycle * math.pi) * 0.4 * st)
        else
            f.shimmer:SetAlpha(0)
        end
        f.glintAcc = (f.glintAcc or 0) + dt * 0.35 * st
        if f.glintAcc >= 1 then -- a glint, like a blade catching the light
            f.glintAcc = 0
            local x, y = RingPoint(fx, "top", 1.15)
            E(fx, { tex = "spark", x = x, y = y, life = 0.45, s0 = 0.22 * fx.W, s1 = 0.03 * fx.W, vrot = 4, col = { 1, 0.96, 1 }, fadeIn = 0.25 })
        end
    else
        f.shimmer:SetAlpha(0)
    end

    -- the 3D head: dims in stealth (models don't follow fading, so it's done by hand)
    local m = f.model
    if m:IsShown() then
        local a = (f.fadeAlpha or 1) * (1 - 0.5 * st)
        if math.abs(a - (f.modelAlpha or -1)) > 0.01 then
            f.modelAlpha = a
            if m.SetModelAlpha then pcall(m.SetModelAlpha, m, a) end
            m:SetAlpha(a)
        end
    end

    -- particles: the class effect (quieter in stealth), cast light
    if on and e then
        fx.acc = fx.acc + dt * e.rate * heat * (1 - 0.7 * st)
        while fx.acc >= 1 do e.emit(fx); fx.acc = fx.acc - 1 end
        local at = f.auraTex
        if at then
            at:SetAlpha(math.min(1, 0.25 + 0.45 * heat) * (1 - 0.5 * st) * (e.auraOut and (0.75 + 0.25 * math.sin(fx.t * 1.7)) or 1))
            if at.SetRotation then at:SetRotation(fx.t * e.auraSpin) end
        end
        if e.rays then
            for i, r in ipairs(f.rays) do
                local a = fx.t * e.raySpin + (i - 1) / #f.rays * PI2
                local len = D * 0.62
                r:ClearAllPoints()
                r:SetPoint("CENTER", f.back, "CENTER", math.cos(a) * len * 0.5, math.sin(a) * len * 0.5)
                if r.SetRotation then r:SetRotation(a - math.pi / 2) end
                r:SetAlpha(math.min(1, (0.2 + 0.35 * heat)) * (0.75 + 0.25 * math.sin(fx.t * 3 + i)) * (1 - 0.6 * st))
            end
        end
    end
    if on and f.cs > 0.05 then
        f.castAcc = (f.castAcc or 0) + dt * 18 * f.cs * strength
        while f.castAcc >= 1 do Gather(fx, Lerp(g, { 1, 1, 1 }, 0.3)); f.castAcc = f.castAcc - 1 end
    end
    ns.FX.Step(fx, dt)
end
ns.UnitFrameRingPoint = RingPoint
ns.UF_GATHER = Gather

-- === CAST BAR (target) ========================================================

local function BuildCastBar(f)
    local c = CreateFrame("StatusBar", nil, f)
    c:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    c:SetHeight(11)
    c:SetPoint("TOPLEFT", f.housing, "BOTTOMLEFT", 26, -6)
    c:SetPoint("TOPRIGHT", f.housing, "BOTTOMRIGHT", -14, -6)
    local bg = c:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.7)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(13, 13)
    c.icon:SetPoint("RIGHT", c, "LEFT", -3, 0)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.text:SetPoint("CENTER")
    c:Hide()
    c:SetScript("OnUpdate", function(self)
        pcall(self.SetValue, self, GetTime() * 1000)
    end)
    f.cast = c
    return c
end

local function UpdateCast(f)
    local c = f.cast
    if not c then return end
    local unit = f.unit
    local name, _, icon, startMS, endMS, _, _, notInterruptible = UnitCastingInfo(unit)
    if not name then
        name, _, icon, startMS, endMS, _, notInterruptible = UnitChannelInfo(unit)
    end
    if not name then c:Hide() return end
    pcall(c.SetMinMaxValues, c, startMS, endMS)
    pcall(c.text.SetText, c.text, name)
    pcall(c.icon.SetTexture, c.icon, icon)
    local locked = not ns.IsSecret(notInterruptible) and notInterruptible
    if locked then c:SetStatusBarColor(0.55, 0.55, 0.6) else c:SetStatusBarColor(1, 0.75, 0.2) end
    c:Show()
end

-- === BLIZZARD'S FRAMES ========================================================

local blizzardHidden = false
-- Blizzard's player and target frames belong to Edit Mode, like the action bars. Moving them
-- (SetParent / SetPoint) from addon code taints Edit Mode, and that can stop protected action
-- bar code, such as switching to the stealth bar, from running. So they stay where they are:
-- silenced, see-through and unclickable.
local function HideBlizzard()
    if blizzardHidden or InCombatLockdown() then return end
    for _, bf in ipairs({ PlayerFrame, TargetFrame }) do
        if bf and bf.UnregisterAllEvents then
            pcall(bf.UnregisterAllEvents, bf)
            pcall(bf.SetAlpha, bf, 0)
            pcall(bf.EnableMouse, bf, false)
        end
    end
    blizzardHidden = true
end

function ns.UnitFramesActive() return ns.db and ns.db.unitFrames.enabled and frames.Player ~= nil end

-- === COMBO POINT GEMS =========================================================

local COMBO_POWER = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
local ENERGY = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3

function UpdatePips(f)
    local row = f.pips
    if not row then return end
    local show = ns.IsClass("ROGUE")
    if not show then -- druids: only in cat form (energy)
        local ok, pt = pcall(UnitPowerType, "player")
        show = ok and not ns.IsSecret(pt) and pt == ENERGY
    end
    if row:IsShown() ~= show then row:SetShown(show) end
    if not show then return end
    local ok, cp = pcall(UnitPower, "player", COMBO_POWER)
    if not ok then return end
    local g = ns.IsClass("ROGUE") and { 1, 0.42, 0.22 } or { 1, 0.62, 0.2 }
    for _, gem in ipairs(row.gems) do
        pcall(gem.SetValue, gem, cp)
        gem:SetStatusBarColor(g[1], g[2], g[3])
    end
end

-- === MOVING THE FRAMES ========================================================
-- Edit Mode unlocks them (and locks them again when you leave it); so does
-- /stealthui frames move. While unlocked they're outlined in blue, stay fully visible, and
-- drag without Alt. The target frame shows you as a stand-in when nothing is targeted.

local function SetUnlocked(on, quiet)
    if InCombatLockdown() then
        if not quiet then ns.Print("You can't move the frames in combat.") end
        return false
    end
    for _, key in ipairs({ "Player", "Target" }) do
        local f = frames[key]
        if f then
            f.unlocked = on or nil
            f.moveBox:SetShown(on and true or false)
            FadeFrame(f, ns.fadeContext and ns.fadeContext[key == "Player" and "playerAlpha" or "targetAlpha"] or 1)
        end
    end
    local t = frames.Target
    if t then
        if on then
            if UnregisterUnitWatch then UnregisterUnitWatch(t) end
            if not UnitExists("target") and not t.previewClass then
                t.placeholder = true
                t.unit = "player"
                t:SetAttribute("unit", "player")
                UpdateInfo(t)
            end
            t:Show()
        else
            if t.placeholder then
                t.placeholder = nil
                t.unit = "target"
                t:SetAttribute("unit", "target")
            end
            if RegisterUnitWatch then RegisterUnitWatch(t) end
            if UnitExists("target") then UpdateInfo(t) end
        end
    end
    return true
end
ns.SetUnitFramesUnlocked = SetUnlocked

local editHooked = false
function HookEditMode()
    if editHooked then return end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("EditMode.Enter", function() SetUnlocked(true, true) end, frames)
        EventRegistry:RegisterCallback("EditMode.Exit", function() SetUnlocked(false, true) end, frames)
        editHooked = true
    elseif EditModeManagerFrame and EditModeManagerFrame.HookScript then
        EditModeManagerFrame:HookScript("OnShow", function() SetUnlocked(true, true) end)
        EditModeManagerFrame:HookScript("OnHide", function() SetUnlocked(false, true) end)
        editHooked = true
    end
end

-- === SET UP ===================================================================

local function Place(f, key)
    local p = ns.db.unitFrames[key]
    f:ClearAllPoints()
    f:SetPoint(p[1], UIParent, p[1], p[2], p[3])
end

local function Setup()
    if frames.Player or not ns.db.unitFrames.enabled then return end
    -- 5.4.1: the frames moved from the top left to either side of the middle, like retail.
    if not ns.db.unitFrames.centred then
        ns.db.unitFrames.player = { "CENTER", -270, -190 }
        ns.db.unitFrames.target = { "CENTER", 270, -190 }
        ns.db.unitFrames.centred = true
    end
    if InCombatLockdown() then return end
    local player = Build("Player", "player", false)
    local target = Build("Target", "target", true)
    BuildCastBar(target)
    local tot = BuildSmall("TargetTarget", "targettarget", target)
    tot:SetPoint("TOPRIGHT", target.housing, "BOTTOMRIGHT", -2, -24)
    if ns.IsClass("ROGUE") or ns.IsClass("DRUID") then BuildPips(player) end
    Place(player, "player")
    Place(target, "target")
    ns.Scalable(player, "playerframe", function(point, x, y) ns.db.unitFrames.player = { point, x, y } end)
    ns.Scalable(target, "targetframe", function(point, x, y) ns.db.unitFrames.target = { point, x, y } end)
    ns.SEGMENTS.playerframe.after = function() RefreshModelSoon(player) end
    ns.SEGMENTS.targetframe.after = function() RefreshModelSoon(target) end
    if RegisterUnitWatch then RegisterUnitWatch(target); RegisterUnitWatch(tot) end
    ns.ufPlayer, ns.ufTarget = player, target
    HookEditMode()
    if ns.db.unitFrames.hideBlizzard then HideBlizzard() end
    UpdateInfo(player)
    if UnitExists("target") then UpdateInfo(target) end

    local tick = 0
    local driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", function(_, dt)
        dt = math.min(dt, 0.1)
        Effects(player, dt)
        Effects(target, dt)
        UpdatePips(player)
        tick = tick + dt
        if tick >= 0.2 then
            tick = 0
            if UnitExists("targettarget") then UpdateInfo(tot) end -- no events for target-of-target
        end
    end)
end

-- 3D models don't follow their frame's fading, so fade (and at the bottom, hide) them by hand.
function FadeFrame(f, alpha)
    if f.unlocked then alpha = 1 end -- always visible while you move it
    f.fadeAlpha = alpha
    f.frameA = alpha * (1 - 0.45 * (f.st or 0)) -- in stealth the frame fades half see-through
    f:SetAlpha(f.frameA)
    local m = f.model
    if alpha < 0.05 then
        if not f.modelFaded then f.modelFaded = true; m:Hide() end
        return
    end
    if f.modelFaded then f.modelFaded = nil; UpdatePortrait(f) end
    local a = alpha * (1 - 0.5 * (f.st or 0)) -- the head also dims in stealth
    f.modelAlpha = a
    if m.SetModelAlpha then pcall(m.SetModelAlpha, m, a) end
    m:SetAlpha(a)
end

ns.UnitFrameFade = function(f, a) FadeFrame(f, a) end

-- Follow the interface's fading (Fader.lua works out the alphas).
ns.AddFadeStep(function()
    local ctx = ns.fadeContext
    if not frames.Player or not ctx then return end
    FadeFrame(frames.Player, ctx.playerAlpha or 1)
    FadeFrame(frames.Target, ctx.targetAlpha or 1)
end)

local function ForUnit(unit, fn)
    for _, f in pairs(frames) do if f.unit == unit and not f.previewClass then fn(f) end end
end

ns.On("PLAYER_LOGIN", function() Setup() end)
ns.On("PLAYER_REGEN_ENABLED", function() if not frames.Player then Setup() end end)
ns.On("PLAYER_ENTERING_WORLD", function() for _, f in pairs(frames) do UpdateInfo(f) end end)
ns.On("PLAYER_TARGET_CHANGED", function()
    if frames.Target then UpdateInfo(frames.Target); UpdateCast(frames.Target) end
end)
for _, ev in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH" }) do
    ns.On(ev, function(_, unit) ForUnit(unit, UpdateHealth) end)
end
for _, ev in ipairs({ "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
    ns.On(ev, function(_, unit) ForUnit(unit, UpdatePower) end)
end
for _, ev in ipairs({ "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_FACTION", "UNIT_CLASSIFICATION_CHANGED", "PLAYER_LEVEL_UP" }) do
    ns.On(ev, function(_, unit) ForUnit(unit or "player", UpdateInfo) end)
end
for _, ev in ipairs({ "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" }) do
    ns.On(ev, function(_, unit) ForUnit(unit, UpdatePortrait) end)
end
for _, ev in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" }) do
    ns.On(ev, function(_, unit) if unit == "target" and frames.Target then UpdateCast(frames.Target) end end)
end

-- === PREVIEW ==================================================================
-- Shows your own character on the target frame in every class theme, a few seconds each.

local PREVIEW_ORDER = { "ROGUE", "MAGE", "WARLOCK", "PRIEST", "PALADIN", "DRUID", "SHAMAN", "HUNTER", "WARRIOR" }
local function Preview()
    local t = frames.Target
    if not t then ns.Print("Unit frames are off (/stealthui frames on).") return end
    if InCombatLockdown() then ns.Print("Not in combat.") return end
    t.unit = "player"
    t:SetAttribute("unit", "player")
    local i = 0
    local ticker
    ticker = C_Timer.NewTicker(3, function()
        i = i + 1
        if i > #PREVIEW_ORDER or InCombatLockdown() then
            ticker:Cancel()
            t.previewClass = nil
            t.unit = "target"
            if not InCombatLockdown() then t:SetAttribute("unit", "target") end
            UpdateInfo(t)
            return
        end
        t.previewClass = PREVIEW_ORDER[i]
        UpdateInfo(t)
    end)
    t.previewClass = PREVIEW_ORDER[1]
    UpdateInfo(t)
    ns.Print("Showing each class theme on the target frame for a few seconds.")
end
ns.PreviewUnitFrames = Preview

-- === COMMAND ==================================================================

ns.Command("frames", function(rest)
    local arg = string.lower(rest or "")
    local db = ns.db.unitFrames
    if arg == "on" or arg == "off" then
        db.enabled = (arg == "on")
        ns.Print("Unit frames: " .. ns.OnOff(db.enabled) .. ". Type /reload to apply.")
    elseif arg == "preview" or arg == "test" then
        Preview()
    elseif arg:match("^strength") then
        local n = tonumber(arg:match("(%d+)"))
        if n then db.effectStrength = math.max(0.25, math.min(2, n / 100)) end
        ns.Print(("Effect strength: %d%%."):format(math.floor((db.effectStrength or 1) * 100 + 0.5)))
    elseif arg == "art" then
        -- Which of Blizzard's own frame art and class crests this client has (for future looks).
        local names = { "UI-HUD-UnitFrame-Player-PortraitOn", "UI-HUD-UnitFrame-Target-PortraitOn",
            "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold", "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Silver",
            "UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health", "UI-HUD-UnitFrame-Player-Portrait-Mask",
            "classicon-rogue", "classicon-mage", "UI-Frame-DiamondMetal-Header-CornerLeft", "GarrMission_ClassIcon-Rogue" }
        local have, missing = {}, {}
        for _, n in ipairs(names) do
            local ok, info = pcall(C_Texture and C_Texture.GetAtlasInfo or function() end, n)
            table.insert(ok and info and have or missing, n)
        end
        ns.Print(("Built-in art: %d of %d found."):format(#have, #names))
        print("  |cff66ff66have:|r " .. table.concat(have, ", "))
        print("  |cffff6666missing:|r " .. table.concat(missing, ", "))
    elseif arg == "effects" then
        db.effects = not db.effects
        ns.Print("Portrait effects: " .. ns.OnOff(db.effects) .. ".")
    elseif arg == "numbers" then
        db.numbers = not db.numbers
        ns.Print("Health and power numbers: " .. ns.OnOff(db.numbers) .. ".")
        for _, f in pairs(frames) do UpdateInfo(f) end
    elseif arg == "move" or arg == "unlock" or arg == "lock" then
        local f = frames.Player
        if not f then ns.Print("Unit frames are off (/stealthui frames on).") return end
        local on = arg ~= "lock" and not f.unlocked
        if SetUnlocked(on) then
            ns.Print(on and "Frames unlocked: drag them where you like (Ctrl+scroll to resize). Type /stealthui frames move again to lock them."
                or "Frames locked.")
        end
    elseif arg == "reset" then
        db.player, db.target = { "CENTER", -270, -190 }, { "CENTER", 270, -190 }
        if not InCombatLockdown() then
            if frames.Player then Place(frames.Player, "player") end
            if frames.Target then Place(frames.Target, "target") end
        end
        ns.Print("Unit frames moved back beside the middle of the screen.")
    else
        ns.Print("Unit frames: " .. ns.OnOff(db.enabled) .. ", effects " .. ns.OnOff(db.effects) .. ", numbers " .. ns.OnOff(db.numbers) .. ".")
        print("  |cffffd100/stealthui frames preview|r — see every class theme")
        print("  |cffffd100/stealthui frames effects||numbers|r — effects / health numbers on or off")
        print("  |cffffd100/stealthui frames strength 50-200|r — how strong the effects are")
        print("  |cffffd100/stealthui frames move|r — unlock to drag and resize them (Edit Mode does this too)")
        print("  |cffffd100/stealthui frames on||off|r (then /reload) · |cffffd100frames reset|r")
    end
end, "player / target frames (move, preview, effects, numbers, on/off, reset)", 6)
end)
