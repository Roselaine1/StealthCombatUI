-- StealthCombatUI — Unit frames
-- Player, target and target-of-target frames in the classic layout (portrait, level medallion,
-- name, health and power with numbers), with:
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
local PORTRAIT = 64
local PANEL_W, PANEL_H = 170, 60
local W, H = PORTRAIT + 8 + PANEL_W, PORTRAIT + 8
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

local function Bar(parent, height, r, g, b)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar:SetStatusBarColor(r, g, b)
    bar:SetHeight(height)
    bar:SetMinMaxValues(0, 1)
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0, 0, 0, 0.6)
    local gloss = bar:CreateTexture(nil, "OVERLAY", nil, 1)
    gloss:SetAllPoints()
    gloss:SetTexture(TEX .. "uf_gloss")
    gloss:SetBlendMode("ADD")
    gloss:SetAlpha(0.35)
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

local function Build(key, unit, mirrored, small)
    local f = CreateFrame("Button", "SCUI_" .. key .. "Frame", UIParent, "SecureUnitButtonTemplate")
    f.key, f.unit, f.mirrored = key, unit, mirrored
    f:SetSize(W, H)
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

    -- portrait box
    local pb = CreateFrame("Frame", nil, f)
    pb:SetSize(PORTRAIT, PORTRAIT)
    pb:SetPoint(mirrored and "TOPRIGHT" or "TOPLEFT", mirrored and -4 or 4, -4)
    f.pbox = pb
    f.pbg = pb:CreateTexture(nil, "BACKGROUND")
    f.pbg:SetPoint("TOPLEFT", 3, -3)
    f.pbg:SetPoint("BOTTOMRIGHT", -3, 3)
    f.pbg:SetColorTexture(1, 1, 1, 1)

    -- behind the portrait: the arcane rune / holy rays
    f.back = CreateFrame("Frame", nil, pb)
    f.back:SetAllPoints()
    f.back:SetFrameLevel(pb:GetFrameLevel() + 1)
    -- a soft halo in the theme's colour, glowing past the border
    f.halo = f.back:CreateTexture(nil, "BACKGROUND")
    f.halo:SetPoint("CENTER")
    f.halo:SetSize(PORTRAIT * 1.9, PORTRAIT * 1.9)
    f.halo:SetTexture(TEX .. "glow")
    f.halo:SetBlendMode("ADD")
    f.halo:SetAlpha(0)
    f.aura = f.back:CreateTexture(nil, "ARTWORK")
    f.aura:SetPoint("CENTER")
    f.aura:SetSize(PORTRAIT * 1.5, PORTRAIT * 1.5)
    f.aura:SetBlendMode("ADD")
    f.aura:SetAlpha(0)
    f.rays = {}
    for i = 1, 6 do
        local r = f.back:CreateTexture(nil, "ARTWORK")
        r:SetTexture(TEX .. "ray")
        r:SetBlendMode("ADD")
        r:SetSize(PORTRAIT * 0.3, PORTRAIT * 0.95)
        r:SetAlpha(0)
        f.rays[i] = r
    end

    -- the 3D portrait, with a flat one for units too far away to draw
    f.model = CreateFrame("PlayerModel", nil, pb)
    f.model:SetPoint("TOPLEFT", 4, -4)
    f.model:SetPoint("BOTTOMRIGHT", -4, 4)
    f.model:SetFrameLevel(pb:GetFrameLevel() + 2)
    f.flat = pb:CreateTexture(nil, "ARTWORK")
    f.flat:SetPoint("TOPLEFT", 4, -4)
    f.flat:SetPoint("BOTTOMRIGHT", -4, 4)
    f.flat:SetTexCoord(0.12, 0.88, 0.12, 0.88)
    f.flat:Hide()

    -- border, combat glow, dead shade
    local top = CreateFrame("Frame", nil, pb)
    top:SetAllPoints()
    top:SetFrameLevel(pb:GetFrameLevel() + 4)
    f.shade = top:CreateTexture(nil, "BACKGROUND")
    f.shade:SetPoint("TOPLEFT", 4, -4)
    f.shade:SetPoint("BOTTOMRIGHT", -4, 4)
    f.shade:SetColorTexture(0, 0, 0, 0.6)
    f.shade:Hide()
    f.border = top:CreateTexture(nil, "ARTWORK")
    f.border:SetPoint("TOPLEFT", -2, 2)
    f.border:SetPoint("BOTTOMRIGHT", 2, -2)
    f.border:SetTexture(TEX .. "uf_border")
    f.combat = top:CreateTexture(nil, "OVERLAY")
    f.combat:SetPoint("CENTER")
    f.combat:SetSize(PORTRAIT * 1.5, PORTRAIT * 1.5)
    f.combat:SetTexture(TEX .. "frame")
    f.combat:SetBlendMode("ADD")
    f.combat:SetVertexColor(1, 0.2, 0.15)
    f.combat:SetAlpha(0)

    -- particles in front
    local fx = CreateFrame("Frame", nil, f)
    fx:SetPoint("CENTER", pb, "CENTER")
    fx:SetSize(PORTRAIT, PORTRAIT)
    fx:SetFrameLevel(pb:GetFrameLevel() + 6)
    fx.live, fx.pool, fx.W, fx.acc, fx.t = {}, {}, PORTRAIT, 0, 0
    fx.style = { color = { 1, 1, 1 } }
    f.fx = fx

    -- level medallion
    local badge = CreateFrame("Frame", nil, f)
    badge:SetSize(26, 26)
    badge:SetPoint("CENTER", pb, mirrored and "BOTTOMRIGHT" or "BOTTOMLEFT", mirrored and -4 or 4, 4)
    badge:SetFrameLevel(pb:GetFrameLevel() + 8)
    f.badgeTex = badge:CreateTexture(nil, "ARTWORK")
    f.badgeTex:SetAllPoints()
    f.badgeTex:SetTexture(TEX .. "uf_badge")
    f.level = badge:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.level:SetPoint("CENTER", 0, 0)

    -- panel: name, health, power
    local panel = CreateFrame("Frame", nil, f)
    panel:SetSize(PANEL_W, PANEL_H)
    panel:SetPoint(mirrored and "TOPRIGHT" or "TOPLEFT", pb, mirrored and "TOPLEFT" or "TOPRIGHT", mirrored and -4 or 4, -2)
    f.panel = panel
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.03, 0.03, 0.05, 0.78)
    f.trimTop = panel:CreateTexture(nil, "BORDER")
    f.trimTop:SetTexture(TEX .. "uf_trim")
    f.trimTop:SetBlendMode("ADD")
    f.trimTop:SetPoint("BOTTOMLEFT", panel, "TOPLEFT", 0, -3)
    f.trimTop:SetPoint("BOTTOMRIGHT", panel, "TOPRIGHT", 0, -3)
    f.trimTop:SetHeight(6)
    f.trimBottom = panel:CreateTexture(nil, "BORDER")
    f.trimBottom:SetTexture(TEX .. "uf_trim")
    f.trimBottom:SetBlendMode("ADD")
    f.trimBottom:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 0, 3)
    f.trimBottom:SetPoint("TOPRIGHT", panel, "BOTTOMRIGHT", 0, 3)
    f.trimBottom:SetHeight(6)

    f.name = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.name:SetPoint("TOP", 0, -4)
    f.name:SetWidth(PANEL_W - 12)
    f.name:SetWordWrap(false)
    f.tag = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.tag:SetPoint(mirrored and "TOPLEFT" or "TOPRIGHT", mirrored and 4 or -4, -5)
    f.health = Bar(panel, 18, 0.18, 0.75, 0.22)
    f.health:SetPoint("TOPLEFT", 4, -21)
    f.health:SetPoint("TOPRIGHT", -4, -21)
    f.power = Bar(panel, 12, 1, 0.85, 0.2)
    f.power:SetPoint("TOPLEFT", f.health, "BOTTOMLEFT", 0, -3)
    f.power:SetPoint("TOPRIGHT", f.health, "BOTTOMRIGHT", 0, -3)

    frames[key] = f
    return f
end

local function BuildSmall(key, unit, parent)
    local f = CreateFrame("Button", "SCUI_" .. key .. "Frame", parent, "SecureUnitButtonTemplate")
    f.key, f.unit, f.small = key, unit, true
    f:SetSize(120, 24)
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    f:SetScript("OnEnter", OnEnter)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.03, 0.03, 0.05, 0.75)
    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.name:SetPoint("TOPLEFT", 4, -2)
    f.name:SetPoint("TOPRIGHT", -4, -2)
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.health = Bar(f, 6, 0.18, 0.75, 0.22)
    f.health:SetPoint("BOTTOMLEFT", 3, 3)
    f.health:SetPoint("BOTTOMRIGHT", -3, 3)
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
    f.pbg:SetGradient("VERTICAL", CreateColor(g[1] * 0.08, g[2] * 0.08, g[3] * 0.08, 1),
        CreateColor(g[1] * 0.28, g[2] * 0.28, g[3] * 0.28, 1))
    f.trimTop:SetVertexColor(nameColor[1], nameColor[2], nameColor[3])
    f.trimBottom:SetVertexColor(b[1], b[2], b[3])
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

local function UpdatePortrait(f)
    local unit = f.unit
    if not UnitExists(unit) then return end
    local visible = UnitIsVisible(unit)
    if visible and not ns.IsSecret(visible) then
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

local function Effects(f, dt)
    local fx = f.fx
    fx.t = fx.t + dt
    local on = ns.db.unitFrames.effects and f.effect and f:GetEffectiveAlpha() > 0.05 and UnitExists(f.unit)
    local inCombat = on and UnitAffectingCombat(f.unit)
    if ns.IsSecret(inCombat) then inCombat = false end
    local intensity = on and (inCombat and 1 or 0.5) or 0
    fx.heat = (fx.heat or 0) + ((intensity - (fx.heat or 0)) * math.min(1, dt * 2))
    local e = f.effect
    f.halo:SetAlpha(e and on and (0.18 + 0.3 * fx.heat) * (0.85 + 0.15 * math.sin(fx.t * 2)) or 0)
    if on and e then
        fx.acc = fx.acc + dt * e.rate * fx.heat
        while fx.acc >= 1 do e.emit(fx); fx.acc = fx.acc - 1 end
        if e.aura then
            f.aura:SetAlpha(0.25 + 0.45 * fx.heat)
            if f.aura.SetRotation then f.aura:SetRotation(fx.t * e.auraSpin) end
        end
        if e.rays then
            for i, r in ipairs(f.rays) do
                local a = fx.t * e.raySpin + (i - 1) / #f.rays * PI2
                local len = PORTRAIT * 0.95
                r:ClearAllPoints()
                r:SetPoint("CENTER", f.back, "CENTER", math.cos(a) * len * 0.5, math.sin(a) * len * 0.5)
                if r.SetRotation then r:SetRotation(a - math.pi / 2) end
                r:SetAlpha((0.2 + 0.35 * fx.heat) * (0.75 + 0.25 * math.sin(fx.t * 3 + i)))
            end
        end
    end
    ns.FX.Step(fx, dt)
    -- combat: the portrait's edge glows red
    local glow = inCombat and (0.35 + 0.25 * math.sin(fx.t * 4)) or 0
    f.combat:SetAlpha(glow)
end

-- === CAST BAR (target) ========================================================

local function BuildCastBar(f)
    local c = CreateFrame("StatusBar", nil, f)
    c:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    c:SetHeight(11)
    c:SetPoint("TOPLEFT", f.panel, "BOTTOMLEFT", 16, -6)
    c:SetPoint("TOPRIGHT", f.panel, "BOTTOMRIGHT", 0, -6)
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
    if InCombatLockdown() then return end
    local player = Build("Player", "player", false)
    local target = Build("Target", "target", true)
    BuildCastBar(target)
    local tot = BuildSmall("TargetTarget", "targettarget", target)
    tot:SetPoint("TOPRIGHT", target.panel, "BOTTOMRIGHT", 0, -22)
    Place(player, "player")
    Place(target, "target")
    ns.Scalable(player, "playerframe", function(point, x, y) ns.db.unitFrames.player = { point, x, y } end)
    ns.Scalable(target, "targetframe", function(point, x, y) ns.db.unitFrames.target = { point, x, y } end)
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

-- Follow the interface's fading (Fader.lua works out the alphas).
ns.AddFadeStep(function()
    local ctx = ns.fadeContext
    if not frames.Player or not ctx then return end
    frames.Player:SetAlpha(ctx.playerAlpha or 1)
    frames.Target:SetAlpha(ctx.targetAlpha or 1)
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
    elseif arg == "effects" then
        db.effects = not db.effects
        ns.Print("Portrait effects: " .. ns.OnOff(db.effects) .. ".")
    elseif arg == "numbers" then
        db.numbers = not db.numbers
        ns.Print("Health and power numbers: " .. ns.OnOff(db.numbers) .. ".")
        for _, f in pairs(frames) do UpdateInfo(f) end
    elseif arg == "reset" then
        db.player, db.target = { "TOPLEFT", 20, -24 }, { "TOPLEFT", 290, -24 }
        if not InCombatLockdown() then
            if frames.Player then Place(frames.Player, "player") end
            if frames.Target then Place(frames.Target, "target") end
        end
        ns.Print("Unit frames moved back to the top left.")
    else
        ns.Print("Unit frames: " .. ns.OnOff(db.enabled) .. ", effects " .. ns.OnOff(db.effects) .. ", numbers " .. ns.OnOff(db.numbers) .. ".")
        print("  |cffffd100/stealthui frames preview|r — see every class theme")
        print("  |cffffd100/stealthui frames effects||numbers|r — portrait effects / health numbers on or off")
        print("  |cffffd100/stealthui frames on||off|r (then /reload) · |cffffd100frames reset|r · hold Alt and drag to move")
    end
end, "player / target frames (preview, effects, numbers, on/off, reset)", 6)
