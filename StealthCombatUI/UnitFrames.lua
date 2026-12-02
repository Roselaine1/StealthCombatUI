-- StealthCombatUI — Unit frames
-- Player, target and target-of-target frames in a modern card layout (rounded portrait, level
-- pill, name, health and power with numbers), beside the middle of the screen like retail, with:
--   * a 3D portrait (a flat one when the unit is too far away to draw)
--   * a class theme: border colour and a living effect around the portrait. Rogues trail
--     shadow smoke, mages a turning arcane rune, warlocks fel flames, priests holy rays,
--     paladins golden radiance, druids leaves, shamans crackling lightning, hunters drifting
--     wilds, warriors embers. Effects stay subtle out of combat and flare up in it.
--   * targets wear their own class's theme when they're players; NPCs are red / yellow / green
--     by how they feel about you, gold for elites, silver for rares, burning for bosses
--   * a cast bar under the target (gold when you can interrupt it, grey when you can't)
--
-- Click a frame to target, right-click for the usual menu. They fade in and out with the rest
-- of the interface. Hold Alt and drag to move, Ctrl+scroll to resize. /stealthui frames preview
-- shows every class theme on the target frame.
--
-- In combat this client may hide exact health and power from addons. The bars always work
-- (status bars accept hidden values); the numbers show whenever the game lets them.

local _, ns = ...

local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local PORTRAIT = 70
local PI2 = math.pi * 2

local function rand(a, b) return a + math.random() * (b - a) end
local function pick(t) return t[math.random(#t)] end

-- === THEMES ===================================================================

local CLASS_THEMES = {
    ROGUE   = { fx = "smoke",    border = { 0.42, 0.38, 0.50 }, glow = { 0.55, 0.30, 0.90 } },
    MAGE    = { fx = "arcane",   border = { 0.45, 0.60, 0.95 }, glow = { 0.80, 0.45, 1.00 } },
    WARLOCK = { fx = "fel",      border = { 0.40, 0.55, 0.30 }, glow = { 0.40, 1.00, 0.30 } },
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
    elite     = { fx = "gold",   border = { 1.00, 0.80, 0.30 }, label = "Elite" },
    rareelite = { fx = "silver", border = { 1.00, 0.80, 0.30 }, label = "Rare Elite" },
    rare      = { fx = "silver", border = { 0.80, 0.82, 0.88 }, label = "Rare" },
    worldboss = { fx = "embers", border = { 1.00, 0.45, 0.20 }, label = "Boss" },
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
local function Edge(fx, where) return ns.FX.EdgePoint(fx, where) end

local EFFECTS = {
    smoke = { rate = 16, emit = function(fx)
        local W = fx.W
        local x, y = Edge(fx, pick({ "top", "sides", "sides", "bottom" }))
        E(fx, { tex = "wisp", blend = "BLEND", x = x, y = y, vx = x * 0.35, vy = rand(0.15, 0.45) * W,
            life = rand(1.4, 2.2), s0 = 0.25 * W, s1 = 0.65 * W, rot = rand(0, PI2), vrot = rand(-0.6, 0.6),
            col = { 0.05, 0.03, 0.09 }, a = 0.6, fadeIn = 0.3 })
        if math.random() < 0.85 then
            E(fx, { tex = "wisp", x = x, y = y, vx = x * 0.3, vy = rand(0.2, 0.5) * W, life = rand(1.0, 1.6),
                s0 = 0.3 * W, s1 = 0.7 * W, rot = rand(0, PI2), vrot = rand(-1, 1), col = fx.style.color, a = 0.5, fadeIn = 0.3 })
        end
        if math.random() < 0.12 then -- a drop of poison
            local px, py = Edge(fx, "bottom")
            E(fx, { tex = "ember", x = px, y = py, vy = -0.3 * W, ay = -0.8 * W, life = 0.8, s0 = 0.08 * W, s1 = 0.04 * W,
                col = { 0.35, 1, 0.3 }, a = 0.9 })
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
-- A modern card: a dark rounded panel with the 3D portrait in a rounded square at one end,
-- name and a level pill on top, health and power bars below. Around it, in your class
-- colour: a softly pulsing edge, a light that travels around the card, and a sheen that
-- sweeps across it now and then. The portrait has the class effect (smoke, runes...).

local CW, CH = 300, 84
local PAD = 7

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

local RefreshModel, RefreshModelSoon, FadeFrame -- defined further down

local function Build(key, unit, mirrored)
    local f = CreateFrame("Button", "SCUI_" .. key .. "Frame", UIParent, "SecureUnitButtonTemplate")
    f.key, f.unit, f.mirrored = key, unit, mirrored
    f:SetSize(CW, CH)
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
    f:SetScript("OnDragStart", function(self) if IsAltKeyDown() and not InCombatLockdown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.db.unitFrames[key:lower()] = { point, x, y }
    end)

    -- the card
    f.card = Tex(f, "BACKGROUND", "uf_card")
    f.card:SetAllPoints()
    f.card:SetVertexColor(0.07, 0.07, 0.09)
    f.card:SetAlpha(0.93)
    f.tint = Tex(f, "BACKGROUND", "uf_card", 1) -- a whisper of class colour
    f.tint:SetAllPoints()
    f.tint:SetBlendMode("ADD")
    f.tint:SetAlpha(0.10)

    -- light along the edge, and the sheen (clipped to the card)
    local deco = CreateFrame("Frame", nil, f)
    deco:SetAllPoints()
    deco:SetFrameLevel(f:GetFrameLevel() + 1)
    f.glowOut = Tex(f, "BACKGROUND", "uf_card_glow", -1) -- soft light spilling past the edge
    f.glowOut:SetPoint("TOPLEFT", -14, 14)
    f.glowOut:SetPoint("BOTTOMRIGHT", 14, -14)
    f.glowOut:SetBlendMode("ADD")
    f.edge = Tex(deco, "ARTWORK", "uf_card_edge")
    f.edge:SetAllPoints()
    f.edge:SetBlendMode("ADD")
    f.comet = Tex(deco, "OVERLAY", "glow")
    f.comet:SetSize(34, 34)
    f.comet:SetBlendMode("ADD")
    f.comet2 = Tex(deco, "OVERLAY", "glow")
    f.comet2:SetSize(14, 14)
    f.comet2:SetBlendMode("ADD")
    local clip = CreateFrame("Frame", nil, f)
    clip:SetPoint("TOPLEFT", 4, -4)
    clip:SetPoint("BOTTOMRIGHT", -4, 4)
    clip:SetFrameLevel(f:GetFrameLevel() + 1)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    f.sheen = Tex(clip, "ARTWORK", "uf_sheen")
    f.sheen:SetSize(CH * 1.6, CH * 1.6)
    f.sheen:SetBlendMode("ADD")
    f.sheen:SetAlpha(0)
    f.clip = clip

    -- portrait box
    local pb = CreateFrame("Frame", nil, f)
    pb:SetSize(PORTRAIT, PORTRAIT)
    pb:SetPoint(mirrored and "RIGHT" or "LEFT", mirrored and -PAD or PAD, 0)
    pb:SetFrameLevel(f:GetFrameLevel() + 2)
    f.pbox = pb
    f.pbg = Tex(pb, "BACKGROUND")
    f.pbg:SetAllPoints()
    f.pbg:SetColorTexture(1, 1, 1, 1)

    -- behind the portrait: halo, arcane rune, holy rays
    f.back = CreateFrame("Frame", nil, pb)
    f.back:SetAllPoints()
    f.back:SetFrameLevel(pb:GetFrameLevel() + 1)
    f.halo = Tex(f.back, "BACKGROUND", "glow")
    f.halo:SetPoint("CENTER")
    f.halo:SetSize(PORTRAIT * 1.9, PORTRAIT * 1.9)
    f.halo:SetBlendMode("ADD")
    f.halo:SetAlpha(0)
    f.aura = Tex(f.back, "ARTWORK")
    f.aura:SetPoint("CENTER")
    f.aura:SetSize(PORTRAIT * 1.5, PORTRAIT * 1.5)
    f.aura:SetBlendMode("ADD")
    f.aura:SetAlpha(0)
    f.rays = {}
    for i = 1, 6 do
        local r = Tex(f.back, "ARTWORK", "ray")
        r:SetBlendMode("ADD")
        r:SetSize(PORTRAIT * 0.3, PORTRAIT * 0.95)
        r:SetAlpha(0)
        f.rays[i] = r
    end

    -- the 3D portrait, with a flat one for units too far away to draw
    f.model = CreateFrame("PlayerModel", nil, pb)
    f.model:SetAllPoints()
    f.model:SetFrameLevel(pb:GetFrameLevel() + 2)
    f.model:SetScript("OnShow", function() RefreshModelSoon(f) end) -- models forget what they show when hidden
    f.flat = Tex(pb, "ARTWORK")
    f.flat:SetAllPoints()
    f.flat:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    f.flat:Hide()

    -- rounded corners (painted card colour), rim, combat glow, dead shade
    local top = CreateFrame("Frame", nil, pb)
    top:SetAllPoints()
    top:SetFrameLevel(pb:GetFrameLevel() + 4)
    f.shade = Tex(top, "BACKGROUND")
    f.shade:SetAllPoints()
    f.shade:SetColorTexture(0, 0, 0, 0.6)
    f.shade:Hide()
    f.corners = Tex(top, "BORDER", "uf_corner")
    f.corners:SetAllPoints()
    f.corners:SetVertexColor(0.07, 0.07, 0.09)
    f.border = Tex(top, "ARTWORK", "uf_rim")
    f.border:SetAllPoints()
    f.border:SetBlendMode("ADD")
    f.combat = Tex(top, "OVERLAY", "frame")
    f.combat:SetPoint("CENTER")
    f.combat:SetSize(PORTRAIT * 1.5, PORTRAIT * 1.5)
    f.combat:SetBlendMode("ADD")
    f.combat:SetVertexColor(1, 0.2, 0.15)
    f.combat:SetAlpha(0)

    -- particles around the portrait
    local fx = CreateFrame("Frame", nil, f)
    fx:SetPoint("CENTER", pb, "CENTER")
    fx:SetSize(PORTRAIT, PORTRAIT)
    fx:SetFrameLevel(pb:GetFrameLevel() + 6)
    fx.live, fx.pool, fx.W, fx.acc, fx.t = {}, {}, PORTRAIT, 0, 0
    fx.style = { color = { 1, 1, 1 } }
    f.fx = fx

    -- text and bars
    local content = CreateFrame("Frame", nil, f)
    content:SetPoint("TOPLEFT", mirrored and PAD + 4 or PAD + PORTRAIT + 10, -8)
    content:SetPoint("BOTTOMRIGHT", mirrored and -(PAD + PORTRAIT + 10) or -(PAD + 4), 8)
    content:SetFrameLevel(f:GetFrameLevel() + 3)
    f.panel = content

    local pill = CreateFrame("Frame", nil, content)
    pill:SetSize(34, 17)
    pill:SetPoint(mirrored and "TOPLEFT" or "TOPRIGHT", 0, 0)
    f.badgeTex = Tex(pill, "ARTWORK", "uf_pill")
    f.badgeTex:SetAllPoints()
    f.level = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.level:SetPoint("CENTER", 0, 0)

    f.name = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.name:SetPoint(mirrored and "TOPRIGHT" or "TOPLEFT", 0, -1)
    f.name:SetPoint(mirrored and "LEFT" or "RIGHT", pill, mirrored and "RIGHT" or "LEFT", mirrored and 6 or -6, 0)
    f.name:SetJustifyH(mirrored and "RIGHT" or "LEFT")
    f.name:SetWordWrap(false)
    f.tag = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.tag:SetPoint(mirrored and "TOPLEFT" or "TOPRIGHT", pill, mirrored and "BOTTOMLEFT" or "BOTTOMRIGHT", 0, -1)
    f.tag:SetJustifyH(mirrored and "LEFT" or "RIGHT")

    f.health = Bar(content, 20, 0.18, 0.78, 0.30)
    f.health:SetPoint("TOPLEFT", 0, -22)
    f.health:SetPoint("TOPRIGHT", 0, -22)
    f.power = Bar(content, 11, 1, 0.85, 0.2)
    f.power:SetPoint("TOPLEFT", f.health, "BOTTOMLEFT", 0, -4)
    f.power:SetPoint("TOPRIGHT", f.health, "BOTTOMRIGHT", 0, -4)
    f.power.text:SetFontObject("GameFontHighlightSmall")

    frames[key] = f
    return f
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
        return { fx = c.fx, border = c.border, glow = base.glow, label = c.label }, nameColor
    end
    return base, nameColor
end

local function ApplyTheme(f, theme, nameColor)
    f.theme = theme
    local b, g = theme.border, theme.glow
    f.border:SetVertexColor(b[1], b[2], b[3])
    f.badgeTex:SetVertexColor(b[1], b[2], b[3])
    f.edge:SetVertexColor(b[1], b[2], b[3])
    f.glowOut:SetVertexColor(g[1], g[2], g[3])
    f.tint:SetVertexColor(g[1], g[2], g[3])
    f.comet:SetVertexColor(g[1], g[2], g[3])
    f.comet2:SetVertexColor(1, 1, 1)
    f.sheen:SetVertexColor(g[1] * 0.6 + 0.4, g[2] * 0.6 + 0.4, g[3] * 0.6 + 0.4)
    f.pbg:SetGradient("VERTICAL", CreateColor(g[1] * 0.08, g[2] * 0.08, g[3] * 0.08, 1),
        CreateColor(g[1] * 0.3, g[2] * 0.3, g[3] * 0.3, 1))
    f.name:SetTextColor(nameColor[1], nameColor[2], nameColor[3])
    f.tag:SetText(theme.label or "")
    f.tag:SetTextColor(b[1], b[2], b[3])
    f.fx.style = { color = g }
    f.halo:SetVertexColor(g[1], g[2], g[3])
    local effect = theme.fx and EFFECTS[theme.fx]
    f.effect = effect
    if effect and effect.aura then
        f.aura:SetTexture(TEX .. effect.aura)
        f.aura:SetVertexColor(g[1], g[2], g[3])
    else
        f.aura:SetAlpha(0)
    end
    for _, r in ipairs(f.rays) do r:SetVertexColor(g[1], g[2], g[3]); r:SetAlpha(0) end
end

-- 3D models keep their camera from when they were set up: after a resize they draw the head
-- in the wrong place, so point the camera at the unit again.
function RefreshModel(f)
    local m = f.model
    if not m or not m:IsShown() or not UnitExists(f.unit) then return end
    m:ClearAllPoints()
    m:SetAllPoints(m:GetParent())
    pcall(m.SetUnit, m, f.unit)
    pcall(m.SetPortraitZoom, m, 1)
    pcall(m.SetCamDistanceScale, m, 1)
    if m.RefreshCamera then pcall(m.RefreshCamera, m) end
end

function RefreshModelSoon(f)
    if not C_Timer then RefreshModel(f) return end
    C_Timer.After(0, function() RefreshModel(f) end)     -- after the new size is laid out
    C_Timer.After(0.2, function() RefreshModel(f) end)   -- and once more, after the model reloads
end

local function UpdatePortrait(f)
    local unit = f.unit
    if not UnitExists(unit) then return end
    local visible = UnitIsVisible(unit)
    if f.modelFaded then -- the frame is faded out: models ignore fading, so keep it hidden
        f.model:Hide()
        f.flat:Hide()
    elseif visible and not ns.IsSecret(visible) then
        f.flat:Hide()
        f.model:Show()
        pcall(f.model.SetUnit, f.model, unit)
        pcall(f.model.SetPortraitZoom, f.model, 1)
        pcall(f.model.SetCamDistanceScale, f.model, 1)
    else
        f.model:Hide()
        if SetPortraitTexture then pcall(SetPortraitTexture, f.flat, unit) end
        f.flat:Show()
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
    if c then f.power:SetStatusBarColor(c.r, c.g, c.b) end
end

local function UpdateInfo(f)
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
    UpdatePortrait(f)
end
ns.UpdateUnitFrame = UpdateInfo

-- === EFFECTS LOOP =============================================================

-- A point on the card's rounded edge, `s` from 0 to 1 around it (clockwise from top left).
local function EdgePath(s)
    local hw, hh, r = CW / 2 - 3, CH / 2 - 3, 13
    local sx, sy = 2 * (hw - r), 2 * (hh - r)
    local arc = math.pi * r / 2
    local total = 2 * sx + 2 * sy + 4 * arc
    local d = (s % 1) * total
    local segs = {
        { sx, function(t) return -hw + r + t, hh end },
        { arc, function(t) local a = math.pi / 2 - t / r return hw - r + math.cos(a) * r, hh - r + math.sin(a) * r end },
        { sy, function(t) return hw, hh - r - t end },
        { arc, function(t) local a = -t / r return hw - r + math.cos(a) * r, -hh + r + math.sin(a) * r end },
        { sx, function(t) return hw - r - t, -hh end },
        { arc, function(t) local a = -math.pi / 2 - t / r return -hw + r + math.cos(a) * r, -hh + r + math.sin(a) * r end },
        { sy, function(t) return -hw, -hh + r + t end },
        { arc, function(t) local a = math.pi - t / r return -hw + r + math.cos(a) * r, hh - r + math.sin(a) * r end },
    }
    for _, seg in ipairs(segs) do
        if d <= seg[1] then return seg[2](d) end
        d = d - seg[1]
    end
    return -hw + r, hh
end

local function Effects(f, dt)
    local fx = f.fx
    fx.t = fx.t + dt
    local db = ns.db.unitFrames
    local strength = db.effectStrength or 1
    local on = db.effects and f:GetEffectiveAlpha() > 0.05 and UnitExists(f.unit)
    local inCombat = on and UnitAffectingCombat(f.unit)
    if ns.IsSecret(inCombat) then inCombat = false end
    local intensity = on and (inCombat and 1 or 0.5) or 0
    fx.heat = (fx.heat or 0) + ((intensity - (fx.heat or 0)) * math.min(1, dt * 2))
    local heat = fx.heat * strength
    local e = f.effect

    -- the card: pulsing edge, a travelling light, a sheen now and then
    local pulse = 0.8 + 0.2 * math.sin(fx.t * 2.2)
    f.edge:SetAlpha(on and math.min(1, 0.45 + 0.35 * heat) * pulse or 0.4)
    f.glowOut:SetAlpha(on and math.min(0.9, 0.15 + 0.35 * heat) * pulse or 0)
    if on then
        f.cometS = (f.cometS or 0) + dt * (0.08 + 0.10 * fx.heat) * (f.mirrored and -1 or 1)
        local x, y = EdgePath(f.cometS)
        f.comet:ClearAllPoints(); f.comet:SetPoint("CENTER", f, "CENTER", x, y)
        f.comet2:ClearAllPoints(); f.comet2:SetPoint("CENTER", f, "CENTER", x, y)
        f.comet:SetAlpha(math.min(1, 0.4 + 0.6 * heat))
        f.comet2:SetAlpha(math.min(1, 0.3 + 0.5 * heat))
        local cycle = (fx.t + (f.mirrored and 3 or 0)) % 7
        if cycle < 1.4 then
            local k = cycle / 1.4
            f.sheen:ClearAllPoints()
            f.sheen:SetPoint("CENTER", f.clip, "CENTER", (k - 0.5) * (CW + CH * 1.6), 0)
            f.sheen:SetAlpha(math.sin(k * math.pi) * math.min(0.5, 0.25 + 0.25 * heat))
        else
            f.sheen:SetAlpha(0)
        end
    else
        f.comet:SetAlpha(0); f.comet2:SetAlpha(0); f.sheen:SetAlpha(0)
    end

    -- the portrait's class effect
    f.halo:SetAlpha(e and on and math.min(0.8, (0.18 + 0.3 * heat)) * (0.85 + 0.15 * math.sin(fx.t * 2)) or 0)
    if on and e then
        fx.acc = fx.acc + dt * e.rate * heat
        while fx.acc >= 1 do e.emit(fx); fx.acc = fx.acc - 1 end
        if e.aura then
            f.aura:SetAlpha(math.min(1, 0.25 + 0.45 * heat))
            if f.aura.SetRotation then f.aura:SetRotation(fx.t * e.auraSpin) end
        end
        if e.rays then
            for i, r in ipairs(f.rays) do
                local a = fx.t * e.raySpin + (i - 1) / #f.rays * PI2
                local len = PORTRAIT * 0.95
                r:ClearAllPoints()
                r:SetPoint("CENTER", f.back, "CENTER", math.cos(a) * len * 0.5, math.sin(a) * len * 0.5)
                if r.SetRotation then r:SetRotation(a - math.pi / 2) end
                r:SetAlpha(math.min(1, (0.2 + 0.35 * heat)) * (0.75 + 0.25 * math.sin(fx.t * 3 + i)))
            end
        end
    end
    ns.FX.Step(fx, dt)
    -- combat: the portrait's edge glows red
    f.combat:SetAlpha(inCombat and (0.35 + 0.25 * math.sin(fx.t * 4)) or 0)
end
ns.UnitFrameEdgePath = EdgePath

-- === CAST BAR (target) ========================================================

local function BuildCastBar(f)
    local c = CreateFrame("StatusBar", nil, f)
    c:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    c:SetHeight(11)
    c:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 24, -6)
    c:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", -8, -6)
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

local hidden = CreateFrame("Frame")
hidden:Hide()
local blizzardHidden = false
local function HideBlizzard()
    if blizzardHidden or InCombatLockdown() then return end
    for _, bf in ipairs({ PlayerFrame, TargetFrame }) do
        if bf and bf.UnregisterAllEvents then
            pcall(bf.UnregisterAllEvents, bf)
            pcall(bf.Hide, bf)
            pcall(bf.SetParent, bf, hidden)
        end
    end
    blizzardHidden = true
end

function ns.UnitFramesActive() return ns.db and ns.db.unitFrames.enabled and frames.Player ~= nil end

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
    tot:SetPoint("TOPRIGHT", target, "BOTTOMRIGHT", -6, -22)
    Place(player, "player")
    Place(target, "target")
    ns.Scalable(player, "playerframe", function(point, x, y) ns.db.unitFrames.player = { point, x, y } end)
    ns.Scalable(target, "targetframe", function(point, x, y) ns.db.unitFrames.target = { point, x, y } end)
    ns.SEGMENTS.playerframe.after = function() RefreshModelSoon(player) end
    ns.SEGMENTS.targetframe.after = function() RefreshModelSoon(target) end
    if RegisterUnitWatch then RegisterUnitWatch(target); RegisterUnitWatch(tot) end
    ns.ufPlayer, ns.ufTarget = player, target
    if ns.db.unitFrames.hideBlizzard then HideBlizzard() end
    UpdateInfo(player)
    if UnitExists("target") then UpdateInfo(target) end

    local tick = 0
    local driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", function(_, dt)
        dt = math.min(dt, 0.1)
        Effects(player, dt)
        Effects(target, dt)
        tick = tick + dt
        if tick >= 0.2 then
            tick = 0
            if UnitExists("targettarget") then UpdateInfo(tot) end -- no events for target-of-target
        end
    end)
end

-- 3D models don't follow their frame's fading, so fade (and at the bottom, hide) them by hand.
function FadeFrame(f, alpha)
    f:SetAlpha(alpha)
    local m = f.model
    if alpha < 0.05 then
        if not f.modelFaded then f.modelFaded = true; m:Hide() end
        return
    end
    if f.modelFaded then f.modelFaded = nil; UpdatePortrait(f) end
    if m.SetModelAlpha then pcall(m.SetModelAlpha, m, alpha) end
    m:SetAlpha(alpha)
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
        print("  |cffffd100/stealthui frames on||off|r (then /reload) · |cffffd100frames reset|r · hold Alt and drag to move")
    end
end, "player / target frames (preview, effects, numbers, on/off, reset)", 6)
