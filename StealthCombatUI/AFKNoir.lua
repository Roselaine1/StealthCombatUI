-- StealthCombatUI — Noir AFK scenes (rogues)
-- The rogue's AFK screen as a gray detective-film still, built from the game's own models:
--   · rested (an inn, a city): the office. She sits in a chair at a desk, smoking, with a
--     lantern, a book and a mug, a fireplace to one side and light falling through blinds.
--   · anywhere else: the street. She leans on a Duskwood lamppost in its cone of light, in
--     the rain.
-- Everything is drained of colour but the fire and the cigarette's ember. The game has no
-- cigarette, so the ember and its smoke are drawn on top.
--
-- Used by AFK.lua when you play a rogue and "Noir scenes" is on. Without a ModelScene (an old
-- client) it gives up and the classic rogue screen shows.
-- To line the pieces up, edit SCENES below: positions are in yards, x away from the camera,
-- y to the left, z up; yaw in radians, where pi faces the camera.

local _, ns = ...
local Noir = {}
ns.AFKNoir = Noir

local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"

local DESK, CHAIR, LANTERN, BOOK, MUG = 198175, 198114, 198327, 198016, 198360
local FIREPLACE, BRAZIER, LAMPPOST = 1934825, 198067, 198303
local SIT_CHAIR, STAND = 103, 0

Noir.SCENES = {
    office = {
        camera = { pos = { -4.2, 0, 1.45 }, yaw = 0, pitch = 0.12, fov = 0.85 },
        light = { dir = { 0.4, -0.9, -0.5 }, ambient = 0.30, diffuse = 0.95 },
        me = { pos = { 0.35, 0, 0 }, yaw = math.pi, anim = SIT_CHAIR },
        props = {
            { file = CHAIR, pos = { 0.45, 0, 0 }, yaw = math.pi },
            { file = DESK, pos = { -0.55, 0, 0 }, yaw = math.pi / 2 },
            { file = LANTERN, pos = { -0.6, 0.55, 0.92 }, scale = 0.6 },
            { file = BOOK, pos = { -0.6, -0.35, 0.92 }, yaw = 0.4 },
            { file = MUG, pos = { -0.65, -0.65, 0.92 } },
            -- Kul Tiras's fireplace, if this game has it; the Stormwind brazier if not
            { file = FIREPLACE, fallback = BRAZIER, pos = { 1.6, 2.1, 0 }, yaw = -math.pi / 2, colour = true },
        },
        ember = { 70, -95 },        -- the cigarette, in screen pixels from the centre
        fire = { -330, -40 },       -- where the firelight comes from
        blinds = true,
    },
    street = {
        camera = { pos = { -4.6, 0, 1.3 }, yaw = 0, pitch = 0.05, fov = 0.8 },
        light = { dir = { 0.2, 0.3, -1 }, ambient = 0.22, diffuse = 1.0 },
        me = { pos = { 0, 0, 0 }, yaw = math.pi - 0.35, roll = -0.1, anim = STAND },
        props = {
            { file = LAMPPOST, pos = { 0.25, -0.5, 0 }, yaw = math.pi },
        },
        ember = { 45, -40 },
        lamp = { 150, 260 },        -- the lamp's head, where its cone of light starts
        rain = true, fog = true,
    },
}

Noir.TITLES = { office = "After hours", street = "Waiting in the rain" }
Noir.LINES = {
    office = {
        "Rain on the glass. Coin on the desk. Nobody asking where either came from.",
        "Every lockbox in this town has a story. Most of them end with me.",
        "The fire's dying down. So is the trail. Neither of us is in a hurry.",
        "I keep the lights low. People talk more when they can't see your face.",
        "Another night, another pocket lighter than its owner thinks.",
        "Somebody always knows something. I make sure it's me.",
    },
    street = {
        "This city never sleeps. It just closes one eye.",
        "The lamp keeps me honest. The shadows keep me employed.",
        "Rain washes the streets. It never washes the names.",
        "I don't go looking for trouble. I lean on a lamppost and let it find me.",
        "Every footstep out here has a price. I'm just here to collect.",
        "Somewhere a guard is counting coins that aren't there anymore.",
    },
}

function Noir.Wanted()
    return ns.CLASS == "ROGUE" and ns.db and ns.db.afkScreen and ns.db.afkScreen.noir ~= false
end

function Noir.Which()
    return (IsResting and IsResting()) and "office" or "street"
end

local function Try(obj, method, ...)
    local fn = obj and obj[method]
    if fn then return pcall(fn, obj, ...) end
end

-- === BUILDING =================================================================

local function Gradient(t, orientation, a1, a2)
    t:SetTexture(WHITE)
    if t.SetGradient and CreateColor then
        pcall(t.SetGradient, t, orientation, CreateColor(0, 0, 0, a1), CreateColor(0, 0, 0, a2))
    else
        t:SetVertexColor(0, 0, 0, (a1 + a2) / 2)
    end
end

local function Text(L, template, size, r, g, b)
    local fs = L:CreateFontString(nil, "OVERLAY", template)
    local font, _, flags = fs:GetFont()
    if font then fs:SetFont(font, size, flags or "") end
    fs:SetTextColor(r, g, b)
    fs:SetJustifyH("LEFT")
    return fs
end

local function Glow(L, layer, w, h, r, g, b, a, blend)
    local t = L:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(TEX .. "glow")
    t:SetSize(w, h)
    t:SetBlendMode(blend or "ADD")
    t:SetVertexColor(r, g, b)
    t:SetAlpha(a)
    return t
end

-- The layer over the AFK screen: a dark room, the 3D scene, the light, the weather, the text.
-- Returns nil (and gives up for the session) when this client can't stage a scene.
function Noir.Build(screen)
    if Noir.failed then return nil end
    local L = CreateFrame("Frame", nil, screen)
    L:Hide()
    local ok, err = pcall(function()
        L:SetAllPoints(screen)
        L:SetFrameLevel((screen:GetFrameLevel() or 1) + 1)
        local back = L:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints(); back:SetColorTexture(0.075, 0.075, 0.08, 1)

        local scene = CreateFrame("ModelScene", nil, L)
        scene:SetAllPoints(L)
        scene:SetFrameLevel(L:GetFrameLevel() + 1)
        local probe = scene.CreateActor and scene:CreateActor()
        if not probe then error("this client can't put actors in a scene") end
        probe:Hide()
        L.scene, L.sets = scene, {}

        -- everything 2D sits on a frame above the scene
        local top = CreateFrame("Frame", nil, L)
        top:SetAllPoints(L)
        top:SetFrameLevel(scene:GetFrameLevel() + 5)
        L.top = top

        -- light through the blinds: diagonal stripes across the right of the room
        L.blinds = {}
        for i = 1, 9 do
            local s = top:CreateTexture(nil, "BACKGROUND")
            s:SetTexture(WHITE); s:SetBlendMode("ADD")
            s:SetVertexColor(0.85, 0.85, 0.9); s:SetAlpha(0.045)
            s:SetSize(1800, 20)
            s:SetPoint("CENTER", L, "CENTER", 260 + i * 18, 220 - i * 46)
            if s.SetRotation then s:SetRotation(-0.42) end
            L.blinds[i] = s
        end
        -- firelight, warm: the only colour in the room besides the ember
        L.firelight = Glow(top, "BACKGROUND", 900, 900, 1, 0.55, 0.2, 0.22)
        -- the street lamp's cone and its bulb
        L.cone = Glow(top, "BACKGROUND", 420, 820, 0.9, 0.9, 0.85, 0.13)
        L.bulb = Glow(top, "ARTWORK", 90, 90, 1, 1, 0.92, 0.6)
        -- rain
        L.rain = {}
        for i = 1, 70 do
            local d = top:CreateTexture(nil, "ARTWORK")
            d:SetTexture(WHITE); d:SetVertexColor(0.8, 0.82, 0.88); d:SetAlpha(0.16)
            d:SetSize(1, 26)
            if d.SetRotation then d:SetRotation(0.14) end
            L.rain[i] = { tex = d, x = math.random() * 1.1, y = math.random() * 1.05, v = 0.8 + math.random() * 0.5 }
        end
        -- low fog
        L.fog = {}
        for i = 1, 3 do
            local f = Glow(top, "ARTWORK", 1100, 300, 0.55, 0.55, 0.6, 0.12, "BLEND")
            L.fog[i] = { tex = f, x = (i - 2) * 500, speed = 6 + i * 4 }
        end
        -- the cigarette: an ember, and smoke rising from it
        L.ember = Glow(top, "OVERLAY", 16, 16, 1, 0.45, 0.1, 0.7)
        local smoke = CreateFrame("Frame", nil, top)
        smoke:SetSize(60, 60)
        smoke.live, smoke.pool, smoke.W, smoke.acc, smoke.max = {}, {}, 40, 0, 50
        smoke.style = { color = { 0.7, 0.7, 0.72 } }
        L.smoke = smoke
        -- the edges darkened, and an old film's flicker
        local edges = {
            { "TOPLEFT", "TOPRIGHT", "VERTICAL", 0, 0.85, "height", 220 },
            { "BOTTOMLEFT", "BOTTOMRIGHT", "VERTICAL", 0.9, 0, "height", 260 },
            { "TOPLEFT", "BOTTOMLEFT", "HORIZONTAL", 0.8, 0, "width", 300 },
            { "TOPRIGHT", "BOTTOMRIGHT", "HORIZONTAL", 0, 0.8, "width", 300 },
        }
        for _, e in ipairs(edges) do
            local t = top:CreateTexture(nil, "BORDER")
            t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[6] == "height" then t:SetHeight(e[7]) else t:SetWidth(e[7]) end
            Gradient(t, e[3], e[4], e[5])
        end
        L.flicker = top:CreateTexture(nil, "OVERLAY")
        L.flicker:SetAllPoints(); L.flicker:SetColorTexture(0, 0, 0, 0.05)

        -- the words, bottom left, plain white
        L.name = Text(top, "GameFontNormalHuge", 34, 0.95, 0.95, 0.95)
        L.name:SetPoint("BOTTOMLEFT", L, "BOTTOMLEFT", 70, 150)
        L.sub = Text(top, "GameFontHighlight", 14, 0.65, 0.65, 0.68)
        L.sub:SetPoint("TOPLEFT", L.name, "BOTTOMLEFT", 2, -6)
        L.title = Text(top, "GameFontHighlightLarge", 17, 0.85, 0.85, 0.85)
        L.title:SetPoint("TOPLEFT", L.sub, "BOTTOMLEFT", 0, -12)
        L.quote = Text(top, "GameFontHighlight", 15, 1, 1, 1)
        L.quote:SetPoint("TOPLEFT", L.title, "BOTTOMLEFT", 0, -8)
        L.quote:SetWidth(620)
    end)
    if not ok then
        Noir.failed = true
        -- say why once, so a screenshot of chat tells us what this client is missing
        if ns.Print and not tostring(err):find("can't put actors", 1, true) then
            ns.Print("Noir AFK scene unavailable (" .. tostring(err) .. "); showing the classic rogue screen.")
        end
        return nil
    end
    return L
end

-- === SHOWING A SCENE ==========================================================

local function Place(actor, spec)
    local p = spec.pos
    Try(actor, "SetPosition", p[1], p[2], p[3])
    Try(actor, "SetYaw", spec.yaw or 0)
    Try(actor, "SetPitch", spec.pitch or 0)
    Try(actor, "SetRoll", spec.roll or 0)
    Try(actor, "SetScale", spec.scale or 1)
end

local function BuildSet(L, which)
    local S = Noir.SCENES[which]
    local set = { props = {} }
    set.me = L.scene:CreateActor()
    Place(set.me, S.me)
    Try(set.me, "SetDesaturation", 1)
    for i, spec in ipairs(S.props) do
        local a = L.scene:CreateActor()
        a:SetModelByFileID(spec.file)
        Place(a, spec)
        if not spec.colour then Try(a, "SetDesaturation", 1) end
        set.props[i] = { actor = a, spec = spec }
    end
    L.sets[which] = set
    return set
end

local function ShowSet(set, on)
    if not set then return end
    Try(set.me, on and "Show" or "Hide")
    for _, p in ipairs(set.props) do Try(p.actor, on and "Show" or "Hide") end
end

function Noir.Show(L, which)
    local S = Noir.SCENES[which] or Noir.SCENES.office
    L.which = which
    for name, set in pairs(L.sets) do if name ~= which then ShowSet(set, false) end end
    local set = L.sets[which] or BuildSet(L, which)
    ShowSet(set, true)
    -- her, as she is now (gear changes between visits), weapons put away
    Try(set.me, "SetModelByUnit", "player", true, true)
    Try(set.me, "SetAnimation", S.me.anim)
    Try(set.me, "SetDesaturation", 1)

    local scene, c, l = L.scene, S.camera, S.light
    Try(scene, "SetCameraPosition", c.pos[1], c.pos[2], c.pos[3])
    Try(scene, "SetCameraOrientationByYawPitchRoll", c.yaw, c.pitch, 0)
    Try(scene, "SetCameraFieldOfView", c.fov)
    Try(scene, "SetCameraNearClip", 0.05)
    Try(scene, "SetCameraFarClip", 100)
    Try(scene, "SetLightVisible", true)
    Try(scene, "SetLightType", 1) -- directional
    Try(scene, "SetLightDirection", l.dir[1], l.dir[2], l.dir[3])
    Try(scene, "SetLightAmbientColor", l.ambient, l.ambient, l.ambient)
    Try(scene, "SetLightDiffuseColor", l.diffuse, l.diffuse, l.diffuse)

    for _, s in ipairs(L.blinds) do s:SetShown(S.blinds and true or false) end
    L.firelight:SetShown(S.fire and true or false)
    if S.fire then L.firelight:ClearAllPoints(); L.firelight:SetPoint("CENTER", L, "CENTER", S.fire[1], S.fire[2]) end
    L.cone:SetShown(S.lamp and true or false); L.bulb:SetShown(S.lamp and true or false)
    if S.lamp then
        L.bulb:ClearAllPoints(); L.bulb:SetPoint("CENTER", L, "CENTER", S.lamp[1], S.lamp[2])
        L.cone:ClearAllPoints(); L.cone:SetPoint("TOP", L.bulb, "CENTER", 0, 0)
    end
    for _, d in ipairs(L.rain) do d.tex:SetShown(S.rain and true or false) end
    for _, f in ipairs(L.fog) do f.tex:SetShown(S.fog and true or false) end
    L.ember:ClearAllPoints(); L.ember:SetPoint("CENTER", L, "CENTER", S.ember[1], S.ember[2])
    L.smoke:ClearAllPoints(); L.smoke:SetPoint("CENTER", L.ember, "CENTER", 0, 0)
    L.drag, L.nextDrag = 0, GetTime() + 4

    L:Show()
    -- a fireplace this game doesn't have never loads: put the fallback in its place
    local token = {}
    L.token = token
    C_Timer.After(2, function()
        if L.token ~= token or not L:IsShown() or L.which ~= which then return end
        for _, p in ipairs(set.props) do
            local a = p.actor
            if p.spec.fallback and a.IsLoaded and not a:IsLoaded() then
                a:SetModelByFileID(p.spec.fallback)
                Place(a, p.spec)
            end
        end
    end)
end

function Noir.Hide(L)
    if not L then return end
    L.token = nil
    L:Hide()
end

-- === EACH FRAME ===============================================================

function Noir.Step(L, dt, now)
    local S = Noir.SCENES[L.which or "office"]
    -- the ember: glows, and now and then she draws on it and a puff of smoke follows
    if now >= (L.nextDrag or 0) then L.drag, L.nextDrag = 1.2, now + 6 + math.random() * 4 end
    local drawing = (L.drag or 0) > 0
    if drawing then L.drag = L.drag - dt end
    L.ember:SetAlpha(drawing and 1 or (0.5 + 0.15 * math.sin(now * 3)))
    L.ember:SetSize(drawing and 20 or 15, drawing and 20 or 15)
    local fx = L.smoke
    if ns.FX and fx then
        fx.acc = fx.acc + dt * (drawing and 9 or 3.5)
        while fx.acc >= 1 do
            fx.acc = fx.acc - 1
            pcall(ns.FX.Emit, fx, { tex = "wisp", blend = "BLEND", col = { 0.72, 0.72, 0.74 },
                a = drawing and 0.45 or 0.3, x = 0, y = 4, vx = ns.FX.rand(-6, 8), vy = ns.FX.rand(22, 34),
                wobble = math.random() * 6, life = ns.FX.rand(2.6, 3.6), s0 = 8, s1 = drawing and 64 or 44,
                vrot = ns.FX.rand(-0.6, 0.6), fadeIn = 0.15 })
        end
        pcall(ns.FX.Step, fx, dt)
    end
    -- firelight flickers
    if S.fire then L.firelight:SetAlpha(0.17 + 0.09 * math.random()) end
    -- rain falls, fog drifts
    local w, h = L:GetWidth() or 1920, L:GetHeight() or 1080
    if S.rain then
        for _, d in ipairs(L.rain) do
            d.y = d.y - dt * d.v * 0.9
            d.x = d.x - dt * d.v * 0.12
            if d.y < 0 then d.y, d.x = d.y + 1.05, math.random() * 1.1 end
            if d.x < 0 then d.x = d.x + 1.1 end
            d.tex:ClearAllPoints()
            d.tex:SetPoint("CENTER", L, "BOTTOMLEFT", d.x * w, d.y * h)
        end
    end
    if S.fog then
        for _, f in ipairs(L.fog) do
            f.x = f.x + f.speed * dt
            if f.x > w * 0.6 then f.x = -w * 0.6 end
            f.tex:ClearAllPoints()
            f.tex:SetPoint("CENTER", L, "BOTTOM", f.x, 60)
        end
    end
    -- an old film's flicker
    L.flicker:SetAlpha(0.03 + 0.05 * math.random())
end
