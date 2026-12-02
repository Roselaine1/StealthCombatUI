-- StealthCombatUI — Spell effects
-- Pressing an action button lights it up in the spell's element:
--   fire      embers and licking flames (Fireball, Immolate, Flame Shock...)
--   frost     drifting snowflakes and ice shards (Frostbolt, Frost Nova...)
--   arcane    a turning rune circle and orbiting sparks (Arcane Missiles, Moonfire...)
--   shadow    rising violet smoke (Shadow Bolt, Corruption, Stealth...)
--   holy      turning rays of light and golden motes (Smite, Holy Light, seals...)
--   nature    swirling leaves (Wrath, Rejuvenation, stings, totems...)
--   lightning flickering bolts (Lightning Bolt, Chain Lightning...)
--   physical  steel sparks and a slash (Sinister Strike, Heroic Strike...)
--
-- How it works:
--   * the moment you press (key or click), the button flashes in its element
--   * while a spell is being cast or channelled, the button keeps burning
--   * when the spell goes off, it bursts
-- The effects sit on top of the button and follow its visibility: when the bars are faded
-- out, so are the effects. Nothing here touches the buttons themselves, so it's safe in combat.

local _, ns = ...
ns.Define("SpellFX", function() -- runs only while this module is on (see Core.lua, MODULES)

local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local ASPECT = { flame = 1, ray = 0.25, bolt = 0.5, shard = 0.5, slash = 2 } -- width / height
local PI2 = math.pi * 2

local function rand(a, b) return a + math.random() * (b - a) end
local function pick(list) return list[math.random(#list)] end

-- === WHICH ELEMENT IS A SPELL =================================================

-- Exact names that the keyword rules would get wrong.
local EXACT = {
    ["moonfire"] = "arcane", ["starfire"] = "arcane", ["faerie fire"] = "arcane",
    ["inner fire"] = "holy", ["hunter's mark"] = "arcane", ["arcane shot"] = "arcane",
    ["death coil"] = "shadow", ["death wish"] = "physical", ["thunder clap"] = "lightning",
    ["stealth"] = "shadow", ["vanish"] = "shadow", ["shadowmeld"] = "shadow", ["prowl"] = "shadow",
    ["hammer of justice"] = "holy", ["hammer of wrath"] = "holy", ["holy fire"] = "holy",
    ["remove curse"] = "nature", ["rapid fire"] = "physical", ["whirlwind"] = "physical",
    ["piercing howl"] = "physical",
}

-- Checked in this order; the first word found in the spell's name wins.
local KEYWORDS = {
    { "frost", { "frost", "ice ", "icy", "blizzard", "cone of cold", "chill", "freez", "cold snap", "winter" } },
    { "lightning", { "lightning", "thunder", "storm", "chain light" } },
    { "fire", { "fire", "flame", "pyro", "scorch", "immolat", "combustion", "hellfire", "incinerat", "searing",
                "conflagrat", "blast wave", "inferno", "ignite", "burn", "magma", "molten", "lava", "explosive" } },
    { "arcane", { "arcane", "polymorph", "blink", "counterspell", "evocation", "mana ", "presence of mind",
                  "missile", "conjure", "slow fall", "amplify", "dampen", "detect magic", "portal", "teleport",
                  "intellect", "brilliance", "remove lesser curse" } },
    { "shadow", { "shadow", "curse", "corruption", "drain", "fear", "mind ", "void", "siphon", "life tap",
                  "dark", "demon", "summon", "howl", "banish", "psychic", "vampiric", "devouring", "hex", "soul",
                  "health funnel", "healthstone", "enslave", "agony", "doom", "ritual", "cloak", "evasion", "blind", "sap" } },
    { "heal", { "heal", "renew", "rejuven", "regrowth", "tranquil", "mend" } },
    { "holy", { "holy", "light", "smite", "blessing", "seal", "judgement", "divine", "prayer", "resurrect",
                "redemption", "consecrat", "exorcism", "lay on hands", "power word", "cleanse", "purify",
                "fortitude", "sanctity", "crusader", "avenging", "righteous", "spirit", "devotion", "retribution" } },
    { "nature", { "nature", "wrath", "thorn", "entangl", "insect", "swarm", "hurricane", "mark of the wild",
                  "gift of the wild", "earth", "totem", "stoneskin", "grounding", "wind", "sting", "poison",
                  "rockbiter", "tremor", "barkskin", "innervate", "aspect", "abolish", "cure" } },
    -- Druid forms' attacks are claws and teeth, not leaves.
    { "physical", { "claw", "rake", "shred", "maul", "swipe", "bash", "ravage", "pounce", "rip", "ferocious",
                    "growl", "demoralizing roar", "dash", "tiger's fury", "cower" } },
}

-- Healing is holy light for priests and paladins, nature for shamans and druids.
local HEAL_SCHOOL = { SHAMAN = "nature", DRUID = "nature", HUNTER = "nature" }
-- Anything unrecognised gets the class's own element.
local CLASS_SCHOOL = { MAGE = "arcane", WARLOCK = "shadow", PRIEST = "holy", PALADIN = "holy",
    SHAMAN = "nature", DRUID = "nature" }

local function SpellName(spellID)
    if type(spellID) ~= "number" or ns.IsSecret(spellID) then return nil end
    local ok, name = pcall(function()
        if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(spellID) end
        if C_Spell and C_Spell.GetSpellInfo then local i = C_Spell.GetSpellInfo(spellID) return i and i.name end
        return GetSpellInfo and (GetSpellInfo(spellID))
    end)
    return ok and ns.Plain(name) and name or nil
end

local schoolCache = {}
local function SchoolOfName(name)
    local lower = name and name:lower()
    if not lower then return CLASS_SCHOOL[ns.CLASS or ""] or "physical" end
    if schoolCache[lower] then return schoolCache[lower] end
    local school = EXACT[lower]
    if not school then
        for _, rule in ipairs(KEYWORDS) do
            for _, word in ipairs(rule[2]) do
                if (lower .. " "):find(word, 1, true) then school = rule[1] break end
            end
            if school then break end
        end
    end
    if school == "heal" then school = HEAL_SCHOOL[ns.CLASS or ""] or "holy" end
    school = school or CLASS_SCHOOL[ns.CLASS or ""] or "physical"
    schoolCache[lower] = school
    return school
end
ns.SpellSchool = function(spellIDOrName)
    if type(spellIDOrName) == "string" then return SchoolOfName(spellIDOrName) end
    return SchoolOfName(SpellName(spellIDOrName))
end

-- === PARTICLES ================================================================

local function Size() return (ns.db and ns.db.spellFX.size) or 1 end

-- Adds one particle. p: tex, x, y, vx, vy, ax, ay, drag, life, s0, s1, rot, vrot, a, col,
-- blend, fadeIn, orbit = { r, ang, w, rise }, flicker
local function Emit(fx, p)
    if #fx.live >= (fx.max or 70) then return end
    local t = table.remove(fx.pool)
    if not t then t = fx:CreateTexture(nil, "OVERLAY") end
    t:SetTexture(TEX .. p.tex)
    t:SetBlendMode(p.blend or "ADD")
    local c = p.col or fx.style.color
    t:SetVertexColor(c[1], c[2], c[3])
    p.tex_obj = t
    p.age = 0
    p.x, p.y = p.x or 0, p.y or 0
    p.vx, p.vy = p.vx or 0, p.vy or 0
    p.rot = p.rot or 0
    p.s1 = p.s1 or p.s0
    p.a = p.a or 1
    p.aspect = ASPECT[p.tex] or 1
    t:Show()
    table.insert(fx.live, p)
end

local function StepParticles(fx, dt)
    local i = 1
    while i <= #fx.live do
        local p = fx.live[i]
        p.age = p.age + dt
        local k = p.age / p.life
        if k >= 1 then
            p.tex_obj:Hide()
            table.insert(fx.pool, p.tex_obj)
            table.remove(fx.live, i)
        else
            if p.orbit then
                local o = p.orbit
                o.ang = o.ang + o.w * dt
                o.r = o.r + (o.dr or 0) * dt
                p.x, p.y = math.cos(o.ang) * o.r, math.sin(o.ang) * o.r + (o.rise or 0) * p.age
            else
                p.vx = p.vx + (p.ax or 0) * dt
                p.vy = p.vy + (p.ay or 0) * dt
                if p.drag then local d = math.max(0, 1 - p.drag * dt) p.vx, p.vy = p.vx * d, p.vy * d end
                if p.wobble then p.x = p.x + math.sin(p.age * 9 + p.wobble) * fx.W * 0.25 * dt end
                p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
            end
            p.rot = p.rot + (p.vrot or 0) * dt
            local size = p.s0 + (p.s1 - p.s0) * k
            local fadeIn = p.fadeIn or 0.12
            local alpha = p.a * (k < fadeIn and k / fadeIn or (1 - k) / (1 - fadeIn))
            if p.flicker then alpha = alpha * (0.55 + 0.45 * math.random()) end
            local t = p.tex_obj
            t:ClearAllPoints()
            t:SetPoint("CENTER", fx, "CENTER", p.x, p.y)
            t:SetSize(size * p.aspect, size)
            if t.SetRotation then t:SetRotation(p.rot) end
            t:SetAlpha(alpha)
            i = i + 1
        end
    end
end

-- === ELEMENTS =================================================================
-- Each element: color (glow), palette (particle colors), aura (optional turning layer),
-- hold(fx) = one particle while the spell burns, burst(fx) = when it goes off.
-- Distances are in button widths (W), so effects scale with your bars.

local function Radial(fx, n, tex, speed, size, life, col, extra)
    for i = 1, n do
        local a = (i / n) * PI2 + rand(-0.2, 0.2)
        local v = rand(speed[1], speed[2]) * fx.W
        local p = { tex = tex, x = math.cos(a) * fx.W * 0.25, y = math.sin(a) * fx.W * 0.25,
            vx = math.cos(a) * v, vy = math.sin(a) * v, drag = 3.5, life = rand(life[1], life[2]),
            s0 = size * fx.W, s1 = size * fx.W * 0.3, col = col or pick(fx.style.palette), fadeIn = 0.05 }
        if extra then extra(p, a) end
        Emit(fx, p)
    end
end

-- A point on the button's edge: "top", "sides" or anywhere around it. Particles start
-- there so they don't cover the spell's icon.
local function EdgePoint(fx, where)
    local W, s = fx.W, rand(-0.45, 0.45)
    local side = where or pick({ "top", "top", "left", "right", "bottom" })
    if side == "sides" then side = pick({ "left", "right" }) end
    if side == "top" then return s * W, 0.47 * W end
    if side == "bottom" then return s * W, -0.47 * W end
    if side == "left" then return -0.47 * W, s * W end
    return 0.47 * W, s * W
end

local function Ring(fx, col, grow)
    Emit(fx, { tex = "ring", s0 = fx.W * 0.7, s1 = fx.W * (grow or 2.0), life = 0.45, a = 0.9,
        col = col or fx.style.color, fadeIn = 0.04 })
end

-- Shared with the unit frames' portrait effects.
ns.FX = { Emit = Emit, Step = StepParticles, TEX = TEX, EdgePoint = EdgePoint, rand = rand, pick = pick }

local STYLES = {}

STYLES.fire = {
    color = { 1.00, 0.42, 0.06 }, core = { 1.00, 0.80, 0.40 },
    palette = { { 1, 0.55, 0.10 }, { 1, 0.35, 0.05 }, { 1, 0.75, 0.30 } },
    rate = 30,
    hold = function(fx)
        local W = fx.W
        if math.random() < 0.65 then
            local x, y = EdgePoint(fx, pick({ "top", "top", "top", "sides" }))
            Emit(fx, { tex = "flame", x = x, y = y, vx = rand(-0.1, 0.1) * W,
                vy = rand(0.9, 1.5) * W, life = rand(0.35, 0.6), s0 = rand(0.4, 0.6) * W, s1 = 0.15 * W,
                col = pick(fx.style.palette), a = 0.85, fadeIn = 0.15 })
        else
            local x, y = EdgePoint(fx)
            Emit(fx, { tex = "ember", x = x, y = y, vx = rand(-0.2, 0.2) * W,
                vy = rand(0.8, 1.8) * W, life = rand(0.7, 1.2), s0 = rand(0.1, 0.17) * W, s1 = 0.04 * W,
                col = pick(fx.style.palette), wobble = rand(0, 6), flicker = true })
        end
    end,
    burst = function(fx)
        Ring(fx)
        Radial(fx, 14, "ember", { 1.5, 3.2 }, 0.16, { 0.5, 0.9 })
        for _ = 1, 5 do fx.style.hold(fx) end
    end,
}

STYLES.frost = {
    color = { 0.45, 0.80, 1.00 }, core = { 0.85, 0.95, 1.00 },
    palette = { { 0.70, 0.90, 1 }, { 0.45, 0.75, 1 }, { 0.90, 0.97, 1 } },
    rate = 14,
    hold = function(fx)
        local W, a = fx.W, rand(0, PI2)
        if math.random() < 0.7 then
            Emit(fx, { tex = "snow", x = math.cos(a) * W * 0.5, y = math.sin(a) * W * 0.5,
                vx = math.cos(a) * W * 0.15, vy = rand(-0.25, 0.15) * W, life = rand(1.0, 1.6),
                s0 = rand(0.2, 0.32) * W, s1 = rand(0.12, 0.2) * W, rot = rand(0, PI2), vrot = rand(-2, 2),
                col = pick(fx.style.palette), fadeIn = 0.25 })
        else
            Emit(fx, { tex = "shard", x = math.cos(a) * W * 0.45, y = math.sin(a) * W * 0.45,
                vx = math.cos(a) * W * 0.3, vy = math.sin(a) * W * 0.3, life = 0.5,
                s0 = 0.18 * W, s1 = 0.42 * W, rot = a - math.pi / 2, a = 0.9, fadeIn = 0.2 })
        end
    end,
    burst = function(fx)
        Ring(fx)
        Radial(fx, 10, "shard", { 1.6, 2.6 }, 0.45, { 0.35, 0.55 }, nil,
            function(p, a) p.rot = a - math.pi / 2; p.s1 = p.s0 * 0.6 end)
        for _ = 1, 4 do fx.style.hold(fx) end
    end,
}

STYLES.arcane = {
    color = { 0.80, 0.40, 1.00 }, core = { 1.00, 0.80, 1.00 },
    palette = { { 0.95, 0.55, 1 }, { 0.65, 0.45, 1 }, { 1, 0.85, 1 } },
    aura = "rune", auraSpin = 0.7,
    rate = 18,
    hold = function(fx)
        local W = fx.W
        Emit(fx, { tex = "spark", orbit = { r = rand(0.45, 0.7) * W, ang = rand(0, PI2), w = rand(2.5, 4.5) * (math.random() < 0.5 and -1 or 1),
            rise = rand(0, 0.2) * W, dr = -0.15 * W }, life = rand(0.6, 1.0), s0 = rand(0.18, 0.3) * W, s1 = 0.08 * W,
            vrot = 3, col = pick(fx.style.palette), flicker = true })
    end,
    burst = function(fx)
        Ring(fx)
        Ring(fx, fx.style.core, 1.4)
        Radial(fx, 12, "spark", { 1.4, 2.6 }, 0.26, { 0.45, 0.75 })
    end,
}

STYLES.shadow = {
    color = { 0.50, 0.15, 0.85 }, core = { 0.80, 0.55, 1.00 },
    palette = { { 0.55, 0.2, 0.9 }, { 0.35, 0.1, 0.6 }, { 0.75, 0.4, 1 } },
    rate = 16,
    hold = function(fx)
        local W = fx.W
        local x, y = EdgePoint(fx, pick({ "top", "sides", "sides" }))
        Emit(fx, { tex = "wisp", x = x, y = y, vx = x * 0.4, vy = rand(0.4, 0.8) * W, life = rand(0.8, 1.2), s0 = 0.3 * W, s1 = 0.75 * W, rot = rand(0, PI2),
            vrot = rand(-1, 1), col = pick(fx.style.palette), a = 0.6, fadeIn = 0.25, wobble = rand(0, 6) })
        if math.random() < 0.35 then -- a darker curl of smoke
            local x, y = EdgePoint(fx, "top")
            Emit(fx, { tex = "wisp", blend = "BLEND", x = x, y = y,
                vy = rand(0.3, 0.6) * W, life = rand(0.9, 1.3), s0 = 0.35 * W, s1 = 0.8 * W, rot = rand(0, PI2),
                vrot = rand(-0.8, 0.8), col = { 0.08, 0.02, 0.14 }, a = 0.45, fadeIn = 0.3 })
        end
    end,
    burst = function(fx)
        Ring(fx)
        Radial(fx, 9, "wisp", { 0.9, 1.6 }, 0.45, { 0.6, 0.9 }, nil, function(p) p.s1 = p.s0 * 1.5 end)
    end,
}

STYLES.holy = {
    color = { 1.00, 0.85, 0.40 }, core = { 1.00, 0.97, 0.80 },
    palette = { { 1, 0.9, 0.5 }, { 1, 0.97, 0.8 }, { 1, 0.8, 0.35 } },
    rays = 6, raySpin = 0.5,
    rate = 14,
    hold = function(fx)
        local W = fx.W
        local x, y = EdgePoint(fx)
        Emit(fx, { tex = math.random() < 0.5 and "spark" or "ember", x = x, y = y,
            vy = rand(0.35, 0.8) * W, life = rand(0.8, 1.3), s0 = rand(0.12, 0.24) * W, s1 = 0.05 * W,
            vrot = 1.5, col = pick(fx.style.palette), flicker = true, fadeIn = 0.3 })
    end,
    burst = function(fx)
        Ring(fx, nil, 2.3)
        Ring(fx, fx.style.core, 1.5)
        Radial(fx, 10, "spark", { 1.2, 2.2 }, 0.28, { 0.5, 0.8 })
    end,
}

STYLES.nature = {
    color = { 0.35, 0.90, 0.30 }, core = { 0.80, 1.00, 0.60 },
    palette = { { 0.45, 0.95, 0.3 }, { 0.75, 1, 0.35 }, { 0.3, 0.75, 0.25 } },
    rate = 12,
    hold = function(fx)
        local W = fx.W
        Emit(fx, { tex = "leaf", orbit = { r = rand(0.4, 0.6) * W, ang = rand(0, PI2), w = rand(2, 3.2), rise = 0.35 * W },
            life = rand(1.0, 1.4), s0 = rand(0.2, 0.3) * W, s1 = 0.14 * W, rot = rand(0, PI2), vrot = rand(-4, 4),
            col = pick(fx.style.palette), a = 0.9, fadeIn = 0.2 })
    end,
    burst = function(fx)
        Ring(fx)
        Radial(fx, 9, "leaf", { 1.0, 2.0 }, 0.3, { 0.6, 0.9 }, nil,
            function(p) p.rot = rand(0, PI2); p.vrot = rand(-6, 6) end)
    end,
}

STYLES.lightning = {
    color = { 0.45, 0.70, 1.00 }, core = { 0.90, 0.95, 1.00 },
    palette = { { 0.75, 0.88, 1 }, { 0.5, 0.7, 1 }, { 1, 1, 1 } },
    rate = 20,
    hold = function(fx)
        local W = fx.W
        if math.random() < 0.65 then
            local a = rand(0, PI2)
            Emit(fx, { tex = "bolt", x = math.cos(a) * W * 0.62, y = math.sin(a) * W * 0.62, life = rand(0.08, 0.16),
                s0 = rand(0.7, 1.0) * W, rot = a + rand(-0.5, 0.5), col = pick(fx.style.palette), fadeIn = 0.01, flicker = true })
        else
            Emit(fx, { tex = "ember", x = rand(-0.45, 0.45) * W, y = rand(-0.45, 0.45) * W,
                vx = rand(-1, 1) * W, vy = rand(-1, 1) * W, drag = 4, life = 0.3, s0 = 0.1 * W, s1 = 0.03 * W,
                col = pick(fx.style.palette) })
        end
    end,
    burst = function(fx)
        Ring(fx, fx.style.core)
        for i = 1, 4 do
            local a = i / 4 * PI2 + rand(-0.3, 0.3)
            Emit(fx, { tex = "bolt", x = math.cos(a) * fx.W * 0.6, y = math.sin(a) * fx.W * 0.6, life = 0.18,
                s0 = 1.2 * fx.W, rot = a - math.pi / 2, col = fx.style.core, fadeIn = 0.01, flicker = true })
        end
        Radial(fx, 8, "ember", { 2, 3.5 }, 0.1, { 0.25, 0.45 })
    end,
}

STYLES.physical = {
    color = { 1.00, 0.85, 0.60 }, core = { 1.00, 1.00, 0.90 },
    palette = { { 1, 0.9, 0.6 }, { 1, 0.75, 0.4 }, { 1, 1, 0.9 } },
    rate = 12,
    hold = function(fx)
        local W = fx.W
        local x, y = EdgePoint(fx)
        Emit(fx, { tex = "ember", x = x, y = y, vx = rand(-1.2, 1.2) * W,
            vy = rand(0.2, 1.5) * W, ay = -4 * W, life = rand(0.3, 0.5), s0 = 0.1 * W, s1 = 0.03 * W,
            col = pick(fx.style.palette) })
    end,
    burst = function(fx)
        local W = fx.W
        Emit(fx, { tex = "slash", rot = rand(0.4, 0.8) * (math.random() < 0.5 and -1 or 1), s0 = 0.45 * W, s1 = 0.7 * W,
            life = 0.25, col = fx.style.core, fadeIn = 0.05 })
        Radial(fx, 10, "ember", { 1.8, 3.2 }, 0.12, { 0.25, 0.45 }, nil, function(p) p.ay = -5 * W end)
    end,
}
ns.SPELL_STYLES = STYLES

-- === ONE EFFECT PER BUTTON ====================================================

local effects = {} -- [button] = fx frame

local function Track(fx)
    local b = fx.button
    local okC, cx, cy = pcall(b.GetCenter, b)
    if not okC or not cx or ns.IsSecret(cx) then return false end
    local bs, us = b:GetEffectiveScale(), UIParent:GetEffectiveScale()
    local w = (b:GetWidth() or 36) * bs / us
    fx.W = w * Size()
    fx:ClearAllPoints()
    fx:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx * bs / us, cy * bs / us)
    fx:SetSize(w, w)
    fx.back:SetSize(w * 2.6, w * 2.6)
    fx.edge:SetSize(w * 1.65, w * 1.65)
    fx.inner:SetSize(w * 1.0, w * 1.0)
    fx.aura:SetSize(w * 1.7 * Size(), w * 1.7 * Size())
    for i, r in ipairs(fx.rays) do r:SetSize(w * 0.32, w * 1.3 * Size()) end
    return true
end

local function ButtonAlpha(b)
    if not (b.IsVisible and b:IsVisible()) then return 0 end
    local ok, a = pcall(b.GetEffectiveAlpha, b)
    if not ok or ns.IsSecret(a) or type(a) ~= "number" then return 1 end
    return a
end

local function SetStyle(fx, school)
    local style = STYLES[school] or STYLES.physical
    fx.style, fx.school = style, school
    local c, core = style.color, style.core
    fx.back:SetVertexColor(c[1], c[2], c[3])
    fx.edge:SetVertexColor(c[1], c[2], c[3])
    fx.inner:SetVertexColor(core[1], core[2], core[3])
    if style.aura then
        fx.aura:SetTexture(TEX .. style.aura)
        fx.aura:SetVertexColor(c[1], c[2], c[3])
    end
    for _, r in ipairs(fx.rays) do r:SetVertexColor(core[1], core[2], core[3]) end
end

local function OnUpdate(fx, dt)
    dt = math.min(dt, 0.1)
    fx.t = fx.t + dt
    if fx.holding and fx.t - fx.holdStart > 12 then fx.holding, fx.channel = false, false end -- safety
    local target = fx.holding and 1 or 0
    if fx.heat < target then fx.heat = math.min(target, fx.heat + dt * 4) else fx.heat = math.max(target, fx.heat - dt * 2.5) end
    fx.flash = math.max(0, fx.flash - dt * 2.8)

    local pulse = 0.85 + 0.15 * math.sin(fx.t * 9)
    local g = math.max(fx.heat * 0.75 * pulse, fx.flash)
    fx.back:SetAlpha(g * 0.4)
    fx.edge:SetAlpha(g)
    fx.inner:SetAlpha(g * 0.15) -- just a tint: the icon stays readable

    local auraAlpha = math.max(fx.heat, fx.flash * 0.8)
    if fx.style.aura then
        fx.aura:SetAlpha(auraAlpha * 0.75)
        if fx.aura.SetRotation then fx.aura:SetRotation(fx.t * fx.style.auraSpin) end
    else
        fx.aura:SetAlpha(0)
    end
    for i, r in ipairs(fx.rays) do
        if fx.style.rays and i <= fx.style.rays then
            local a = fx.t * fx.style.raySpin + (i - 1) / fx.style.rays * PI2
            local len = fx.W * 1.3
            r:ClearAllPoints()
            r:SetPoint("CENTER", fx, "CENTER", math.cos(a) * len * 0.5, math.sin(a) * len * 0.5)
            if r.SetRotation then r:SetRotation(a - math.pi / 2) end
            r:SetAlpha(auraAlpha * (0.45 + 0.15 * math.sin(fx.t * 5 + i)))
        else
            r:SetAlpha(0)
        end
    end

    if fx.holding then
        fx.acc = fx.acc + dt * fx.style.rate * Size()
        while fx.acc >= 1 do fx.style.hold(fx); fx.acc = fx.acc - 1 end
    end
    StepParticles(fx, dt)
    fx:SetAlpha(fx.preview and 1 or ButtonAlpha(fx.button))

    if not fx.holding and fx.heat <= 0 and fx.flash <= 0 and #fx.live == 0 then
        fx:SetScript("OnUpdate", nil)
        fx:Hide()
    end
end

local function GetFX(button)
    local fx = effects[button]
    if fx then return fx end
    fx = CreateFrame("Frame", nil, UIParent)
    fx:SetFrameStrata("HIGH")
    fx:Hide()
    fx.button = button
    fx.live, fx.pool, fx.rays = {}, {}, {}
    fx.t, fx.heat, fx.flash, fx.acc, fx.holdStart = 0, 0, 0, 0, 0
    local function layer(tex, sub)
        local t = fx:CreateTexture(nil, "ARTWORK", nil, sub)
        t:SetTexture(TEX .. tex)
        t:SetBlendMode("ADD")
        t:SetPoint("CENTER")
        t:SetAlpha(0)
        return t
    end
    fx.back = layer("glow", -2)
    fx.aura = layer("rune", -1)
    for i = 1, 6 do fx.rays[i] = layer("ray", -1) end
    fx.edge = layer("frame", 0)
    fx.inner = layer("glow", 1)
    effects[button] = fx
    return fx
end

local function Start(fx, school)
    if not Track(fx) then return false end
    if fx.school ~= school then SetStyle(fx, school) end
    if not fx:IsShown() then fx.t = 0 end
    fx:Show()
    fx:SetScript("OnUpdate", OnUpdate)
    return true
end

-- The three moments: press, casting, gone off.
local function Play(button, school, what)
    if not (ns.db and ns.db.spellFX.enabled) or not button then return end
    if not button.preview and ButtonAlpha(button) < 0.05 then return end
    local fx = GetFX(button)
    fx.preview = button.preview
    if not Start(fx, school) then return end
    if what == "press" then
        fx.flash = math.max(fx.flash, 0.8)
        for _ = 1, math.floor(3 * Size() + 0.5) do fx.style.hold(fx) end
    elseif what == "hold" then
        if not fx.holding then fx.holdStart = fx.t end
        fx.holding = true
    elseif what == "channel" then
        if not fx.holding then fx.holdStart = fx.t end
        fx.holding, fx.channel = true, true
    elseif what == "burst" then
        if not fx.channel then fx.holding = false end -- a channel goes off at its start and keeps burning
        fx.flash = 1
        fx.style.burst(fx)
    elseif what == "stop" then
        fx.holding = false
    end
end
ns.PlaySpellFX = Play

-- === FINDING THE ACTION BUTTONS ===============================================

local BAR_NAMES = {
    { "ActionButton", 12 }, { "MultiBarBottomLeftButton", 12 }, { "MultiBarBottomRightButton", 12 },
    { "MultiBarRightButton", 12 }, { "MultiBarLeftButton", 12 }, { "MultiBar5Button", 12 },
    { "MultiBar6Button", 12 }, { "MultiBar7Button", 12 }, { "BonusActionButton", 12 },
    { "BT4Button", 180 }, { "DominosActionButton", 180 },          -- Bartender, Dominos
}
local buttons, known = {}, {}
local lastPress = {} -- [button] = GetTime()
local recent = { at = -10 } -- the last button pressed, for when the game hides which spell it was

local function ButtonSpell(b)
    local slot = b.action
    if type(slot) ~= "number" or ns.IsSecret(slot) then
        local ok, v = pcall(b.GetAttribute, b, "action")
        slot = ok and v or nil
    end
    if (type(slot) ~= "number" or slot == 0) and b.CalculateAction then
        local ok, v = pcall(b.CalculateAction, b)
        slot = ok and v or nil
    end
    if type(slot) ~= "number" or ns.IsSecret(slot) then return nil end
    local getInfo = GetActionInfo or (C_ActionBar and C_ActionBar.GetActionInfo)
    if not getInfo then return nil end
    local ok, kind, id, sub = pcall(getInfo, slot)
    if not ok or ns.IsSecret(kind) or ns.IsSecret(id) then return nil end
    if kind == "spell" then return id end
    if kind == "macro" then
        if sub == "spell" and type(id) == "number" then return id end
        local ok2, s = pcall(GetMacroSpell, id)
        if ok2 and type(s) == "number" and not ns.IsSecret(s) then return s end
    end
    return nil, kind
end

local function SchoolOfButton(b)
    local spell, kind = ButtonSpell(b)
    if spell then return ns.SpellSchool(spell) end
    if kind == "item" then return "physical" end
    return CLASS_SCHOOL[ns.CLASS or ""] or "physical"
end

local function Pressed(b)
    if not b or not ns.db or not ns.db.spellFX.enabled then return end
    local now = GetTime()
    if (lastPress[b] or 0) > now - 0.15 then return end
    lastPress[b] = now
    recent.button, recent.at = b, now
    Play(b, SchoolOfButton(b), "press")
end

local function AddButton(b)
    if not b or known[b] then return end
    known[b] = true
    table.insert(buttons, b)
    if b.HookScript then pcall(b.HookScript, b, "OnClick", function(self) Pressed(self) end) end
end

local function FindButtons()
    if InCombatLockdown() then return end -- hooks are added out of combat only
    for _, bar in ipairs(BAR_NAMES) do
        for i = 1, bar[2] do
            local b = _G[bar[1] .. i]
            if b then AddButton(b) elseif i > 12 then break end
        end
    end
    local events = ActionBarButtonEventsFrame
    if events and type(events.frames) == "table" then
        for _, b in pairs(events.frames) do AddButton(b) end
    end
end

-- Key presses on the default bars go through these; clicks go through OnClick above.
if ActionButtonDown then
    hooksecurefunc("ActionButtonDown", function(id) Pressed(_G["ActionButton" .. tostring(id)]) end)
end
if MultiActionButtonDown then
    hooksecurefunc("MultiActionButtonDown", function(bar, id)
        Pressed(_G[tostring(bar) .. "Button" .. tostring(id)])
    end)
end

-- Visible action buttons whose spell is one of `names` (a set of lowercase names, any rank).
function ns.ActionButtonsWithSpells(names)
    local found = {}
    for _, b in ipairs(buttons) do
        if b:IsVisible() then
            local s = ButtonSpell(b)
            local n = s and SpellName(s)
            if n and names[n:lower()] then table.insert(found, b) end
        end
    end
    return found
end

-- All visible buttons holding this spell (matched by ID, or by name for other ranks).
local function ButtonsFor(spellID)
    local found = {}
    if type(spellID) == "number" and not ns.IsSecret(spellID) then
        local name = SpellName(spellID)
        for _, b in ipairs(buttons) do
            if b:IsVisible() then
                local s = ButtonSpell(b)
                if s and (s == spellID or (name and SpellName(s) == name)) then table.insert(found, b) end
            end
        end
    end
    -- The game hid which spell it was: use the button just pressed.
    local unknown = type(spellID) ~= "number" or ns.IsSecret(spellID)
    if #found == 0 and unknown and recent.button and GetTime() - recent.at < 0.6 then
        table.insert(found, recent.button)
    end
    return found
end

local function SchoolFor(spellID, b)
    local name = SpellName(spellID)
    if name then return SchoolOfName(name) end
    return SchoolOfButton(b)
end

-- Auto Attack, Auto Shot and wand Shoot repeat on their own: no burst every swing.
local REPEATING = { [6603] = true, [75] = true, [5019] = true }

local function CastEvent(what)
    return function(_, unit, a, b, c)
        if unit ~= "player" or not (ns.db and ns.db.spellFX.enabled) then return end
        -- UNIT_SPELLCAST_SENT is (unit, target, castGUID, spellID); the rest are (unit, castGUID, spellID).
        local spellID = (what == "sent") and c or b
        if not ns.IsSecret(spellID) and REPEATING[spellID] then return end
        for _, button in ipairs(ButtonsFor(spellID)) do
            Play(button, SchoolFor(spellID, button), what == "sent" and "hold" or what)
        end
    end
end

ns.On("UNIT_SPELLCAST_SENT", CastEvent("sent"))
ns.On("UNIT_SPELLCAST_START", CastEvent("hold"))
ns.On("UNIT_SPELLCAST_CHANNEL_START", CastEvent("channel"))
ns.On("UNIT_SPELLCAST_SUCCEEDED", CastEvent("burst"))
for _, ev in ipairs({ "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_FAILED_QUIET", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_STOP" }) do
    ns.On(ev, function(_, unit)
        if unit ~= "player" then return end
        for _, fx in pairs(effects) do if not fx.channel then fx.holding = false end end
    end)
end
ns.On("UNIT_SPELLCAST_CHANNEL_STOP", function(_, unit)
    if unit ~= "player" then return end
    for _, fx in pairs(effects) do fx.holding, fx.channel = false, false end
end)

ns.On("PLAYER_ENTERING_WORLD", function() FindButtons(); C_Timer.After(3, FindButtons) end)
ns.On("PLAYER_REGEN_ENABLED", FindButtons)
ns.On("ADDON_LOADED", function(_, name)
    if ns.db and (name == "Bartender4" or name == "Dominos") then C_Timer.After(0.5, FindButtons) end
end)
ns.FindSpellButtons = FindButtons

-- === PREVIEW ==================================================================
-- /stealthui fx test: a row of eight buttons in the middle of the screen, one per element.

local PREVIEW = {
    { "fire", "Spell_Fire_FlameBolt", "Fire" }, { "frost", "Spell_Frost_FrostBolt02", "Frost" },
    { "arcane", "Spell_Nature_StarFall", "Arcane" }, { "shadow", "Spell_Shadow_ShadowBolt", "Shadow" },
    { "holy", "Spell_Holy_HolyBolt", "Holy" }, { "nature", "Spell_Nature_AbolishMagic", "Nature" },
    { "lightning", "Spell_Nature_Lightning", "Lightning" }, { "physical", "Ability_Gouge", "Physical" },
}
local preview

local function ShowPreview()
    if not preview then
        preview = CreateFrame("Frame", nil, UIParent)
        preview:SetSize(8 * 58, 70)
        preview:SetPoint("CENTER", 0, 120)
        preview.buttons = {}
        for i, p in ipairs(PREVIEW) do
            local b = CreateFrame("Frame", nil, preview)
            b:SetSize(44, 44)
            b:SetPoint("LEFT", (i - 1) * 58 + 7, 6)
            local icon = b:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints()
            icon:SetTexture("Interface\\Icons\\" .. p[2])
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            local label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            label:SetPoint("TOP", b, "BOTTOM", 0, -4)
            label:SetText(p[3])
            b.preview, b.school = true, p[1]
            preview.buttons[i] = b
        end
    end
    preview:Show()
    local step = 0
    local ticker
    ticker = C_Timer.NewTicker(0.5, function()
        step = step + 1
        for i, b in ipairs(preview.buttons) do
            local phase = (step + i) % 6
            if phase == 0 then Play(b, b.school, "press") Play(b, b.school, "hold")
            elseif phase == 4 then Play(b, b.school, "burst") end
        end
        if step >= 24 then
            ticker:Cancel()
            C_Timer.After(1.2, function() preview:Hide() end)
        end
    end)
end

-- === COMMAND ==================================================================

ns.Command("fx", function(rest)
    local arg = string.lower(rest or "")
    local db = ns.db.spellFX
    if arg == "test" or arg == "preview" then
        if not db.enabled then db.enabled = true ns.Print("Spell effects turned on.") end
        ShowPreview()
    elseif arg == "on" or arg == "off" then
        db.enabled = (arg == "on")
        ns.Print("Glowing spell presses: " .. ns.OnOff(db.enabled) .. ".")
    elseif arg:match("^size") then
        local n = tonumber(arg:match("(%d+)"))
        if n then
            db.size = math.max(0.5, math.min(1.5, n / 100))
            ns.Print(("Spell effect size: %d%%."):format(math.floor(db.size * 100 + 0.5)))
        else
            ns.Print("Usage: /stealthui fx size 50-150")
        end
    elseif arg:match("^what ") then
        local name = rest:sub(6)
        ns.Print(("%s looks like: %s."):format(name, ns.SpellSchool(name)))
    else
        ns.Print("Glowing spell presses: " .. ns.OnOff(db.enabled) .. (", size %d%%."):format(math.floor(db.size * 100 + 0.5)))
        print("  |cffffd100/stealthui fx test|r — preview every element in the middle of the screen")
        print("  |cffffd100/stealthui fx on||off|r")
        print("  |cffffd100/stealthui fx size 50-150|r — how big and busy the effects are")
        print("  |cffffd100/stealthui fx what <spell name>|r — which element a spell gets")
    end
end, "glowing spell presses (test, on/off, size)", 6)
end)
