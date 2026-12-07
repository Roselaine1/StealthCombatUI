-- StealthCombatUI — Noir AFK scenes (rogues)
-- The rogue's AFK screen as a gray film-noir still: a painted backdrop (Rose's own art, in
-- Textures/noir_*.tga) with your own character placed into it, drained of colour.
--   · rested (an inn, a city): the office. She sits in the armchair by the fire, smoking.
--   · anywhere else: the street. She leans on the lamppost in the rain, by a chalk outline.
-- The game has no cigarette, so its ember and smoke are drawn on top, with the rain, the fog,
-- the firelight's flicker and the lamp's halo.
-- Painted in (Rose's own portraits), the scenes play from her videos of the paintings (MOTION
-- below), or show the still paintings with a few frames of her taking a drag.
--
-- Used by AFK.lua when you play a rogue and "Noir scenes" is on. Without a ModelScene (an old
-- client) it gives up and the classic rogue screen shows.
--
-- Lining her up: everything in SCENES is measured on the painting, from its top-left corner
-- (0, 0) to its bottom-right (1, 1). me.feet is where her feet go; me.height is how tall she
-- stands, as a share of the painting's height (she's sized from her own model, so every race
-- fits). ember is her hand, in her own standing heights: across (+ is right) and up from her
-- feet.

local _, ns = ...
local Noir = {}
ns.AFKNoir = Noir

local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local SIT_CHAIR, STAND, DRAG = 103, 0, 61 -- DRAG is EmoteEat: her hand to her mouth

-- She stands this far in front of the camera; any distance works, as she's sized to the painting.
Noir.CAMERA = { distance = 12, z = 1.5, fov = 0.8 }

Noir.SCENES = {
    office = {
        art = "noir_office", aspect = 1376 / 768,
        me = { feet = { 0.478, 0.811 }, height = 0.80, yaw = math.pi + 0.25, anim = SIT_CHAIR },
        light = { dir = { 0.5, 0.6, -0.6 }, ambient = 0.42, diffuse = 0.9 },
        ember = { 0.367, 0.078 },           -- her hands, clasped over her knees
        fire = { 0.865, 0.63, 0.16 },       -- the fireplace's opening: across, down, size
        -- Rose painted into the scene (her own art): no 3D model; the ember and smoke on her
        -- painted cigarette and her eyes' glow, all measured on the painting
        painted = { art = "noir_office_rose", ember = { 0.5254, 0.3639 },
                    eyes = { { 0.6341, 0.3418 }, { 0.6584, 0.3424 } }, eyeSize = 0.035,
                    fire = { 0.872, 0.612, 0.16 },
                    -- taking a drag: these frames fade in over the area around her, one after
                    -- another, then back; tip is where the cigarette's end is in each
                    region = { 0.4491, 0.125, 0.7805, 0.7448 },
                    frames = { { file = "noir_office_rose_half", tip = { 0.6065, 0.3815 } },
                               { file = "noir_office_rose_lips", tip = { 0.6132, 0.3793 } } },
                    mouth = { 0.6483, 0.3854 },
                    -- rain running down the two window panes, and the fireplace's opening
                    -- (clip) with the line the flames rise from (bed: left, right, down)
                    glass = { { 0.1235, 0.1563, 0.2311, 0.5703 }, { 0.2456, 0.1563, 0.3532, 0.5625 } },
                    hearth = { clip = { 0.8081, 0.4427, 0.9448, 0.7135 }, bed = { 0.835, 0.93, 0.69 } },
                    -- her video of this painting (see MOTION below), from its 4K clip, every
                    -- frame (24 a second): the window's rain, the fire, and her with her smoke
                    -- (on top)
                    motion = { base = "noir_office_motion", frames = 223, fps = 24, parts = {
                        { file = "noir_office_motion_window", count = 12, cols = 5, rows = 4, cw = 731, ch = 922,
                          size = 4096, region = { 0.1124, 0.0208, 0.3643, 0.5903 } },
                        { file = "noir_office_motion_fire", count = 8, cols = 6, rows = 5, cw = 645, ch = 720,
                          size = 4096, region = { 0.7946, 0.4028, 0.9612, 0.7361 } },
                        { file = "noir_office_motion", count = 25, cols = 3, rows = 3, cw = 1365, ch = 1365,
                          size = 4096, region = { 0.3372, 0.0, 0.7713, 0.75 } } } } },
    },
    street = {
        art = "noir_street", aspect = 1376 / 768,
        me = { feet = { 0.30, 0.865 }, height = 0.47, yaw = math.pi - 0.35, roll = 0.12, anim = STAND, drags = true },
        light = { dir = { 0.3, 0.6, -0.75 }, ambient = 0.4, diffuse = 0.85 },
        ember = { 0.13, 0.47 },             -- her hand at her side
        mouth = { 0.02, 0.88 },             -- where the ember goes while she takes a drag
        lamp = { 0.235, 0.10, 0.20 },       -- the lantern
        rain = true, fog = true,
        painted = { art = "noir_street_rose", ember = { 0.3770, 0.2978 },
                    eyes = { { 0.3177, 0.2757 }, { 0.3317, 0.2777 } }, eyeSize = 0.03,
                    lamp = { 0.234, 0.098, 0.20 },
                    region = { 0.2166, 0.1667, 0.4128, 0.5833 },
                    frames = { { file = "noir_street_rose_half", tip = { 0.3575, 0.2987 } },
                               { file = "noir_street_rose_lips", tip = { 0.3601, 0.2947 } } },
                    mouth = { 0.3256, 0.3099 },
                    splash = { 0.0, 0.70, 1.0, 0.99 },  -- where the rain splashes on the cobbles
                    -- her video, of a new painting (no chalk outline, a taller lamp), from its 4K
                    -- clip, every frame (24 a second): the rain falls over the whole picture, so
                    -- the whole frame plays, one frame to each 4096 x 2048 atlas
                    motion = { base = "noir_street_motion", frames = 168, fps = 24, parts = {
                        { file = "noir_street_motion", count = 168, cols = 1, rows = 1, cw = 3641, ch = 2048,
                          size = 4096, sizeH = 2048, region = { 0.0039, 0.0, 0.9961, 1.0 } } },
                        -- the clip is one draw on the cigarette and one breath of smoke; looped, she
                        -- chain-smokes. She rests (tools/noir_rest.py) and smokes every minute or so.
                        rest = { file = "noir_street_motion_rest", region = { 0.2197, 0.0000, 0.5467, 0.8945 },
                                 coords = { 0, 0.58594, 0, 0.89453 }, window = { 0, 3 }, fade = 0.4,
                                 first = { 20, 40 }, every = { 50, 110 } } } },
    },
}

-- Dressed for the part ("Noir outfit" in the AFK settings): the classic Tuxedo Shirt, Tuxedo
-- Pants and Tuxedo Jacket, with Dress Shoes. Off, she wears her own gear.
Noir.OUTFIT = { 10034, 10035, 10036, 6836 }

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
        "Somebody drew a line around the last fellow who leaned here. I don't plan on needing one.",
        "Every footstep out here has a price. I'm just here to collect.",
        "Somewhere a guard is counting coins that aren't there anymore.",
    },
}

function Noir.Wanted()
    return ns.CLASS == "ROGUE" and ns.db and ns.db.afkScreen and ns.db.afkScreen.noir ~= false
end

-- Rose painted into the scenes: per character ("/stealthui afk painted"); not chosen yet, it's
-- on for the character it was painted for.
function Noir.Painted()
    local chosen = ns.charDB and ns.charDB.noirPainted
    if chosen ~= nil then return chosen end
    return (UnitName("player")) == "Rose"
end

function Noir.Which()
    return (IsResting and IsResting()) and "office" or "street"
end

-- === MOTION ===================================================================
-- Rose's videos of her paintings (Google Veo, image to video), on by default for the painted
-- scenes ("/stealthui afk motion" turns them off, per character). Each scene's video is cut
-- down by tools/noir_motion.py to a still backdrop (<base>_base.blp, the whole picture) and
-- the parts of it that move (up to three: her, the fire, the window; or the whole frame where
-- rain falls everywhere). Each part is a loop of frames packed into atlases (<file>_1.blp
-- onwards, cols x rows cells of cw x ch pixels each) with a soft-edged mask (<file>_mask.tga),
-- played over its region (measured on the painting like everything else). All parts play the
-- same frame at fps, each fading into the next. Nothing is drawn on top while the video plays:
-- its rain, fire, smoke, ember and eyes are all its own.

-- The videos are Rose's alone: they come with a GitHub Desktop copy of the repository, not
-- the download (Textures/.gitattributes keeps them out of the zip). Whether they're here: a
-- tiny silent sound that comes with them, which the game only plays if it's there. Without
-- them, the painted stills show.
local MARKER = "Interface\\AddOns\\StealthCombatUI\\Sounds\\noir_motion_here.ogg"
function Noir.HaveMotion()
    if Noir.haveMotion == nil then
        local ok, willPlay, handle = pcall(PlaySoundFile, MARKER, "Master")
        if ok and handle and StopSound then pcall(StopSound, handle, 0) end
        Noir.haveMotion = (ok and willPlay) and true or false
    end
    return Noir.haveMotion
end

function Noir.Motion()
    return not (ns.charDB and ns.charDB.noirMotion == false) and Noir.HaveMotion()
end

-- Frame i (from 0) of a moving part: which atlas (from 1), and its cell's left, right, top and bottom,
-- half a texel in from each edge so the cell beside it never bleeds in.
function Noir.MotionCell(part, i)
    local per = part.cols * part.rows
    local cell = i % per
    local col, row = cell % part.cols, math.floor(cell / part.cols)
    local sw, sh = part.size, part.sizeH or part.size -- atlases are size wide, sizeH (or size) tall
    return math.floor(i / per) + 1,
        (col * part.cw + 0.5) / sw, ((col + 1) * part.cw - 0.5) / sw,
        (row * part.ch + 0.5) / sh, ((row + 1) * part.ch - 0.5) / sh
end

local function SetCell(tex, part, i)
    local n, l, r, t, b = Noir.MotionCell(part, i)
    local file = TEX .. part.file .. "_" .. n .. ".blp"
    if tex.motionFile ~= file then tex:SetTexture(file); tex.motionFile = file end
    tex:SetTexCoord(l, r, t, b)
end

local function Between(range) return range[1] + math.random() * (range[2] - range[1]) end

-- Her at rest (a motion's `rest`): a still of her, cut from a resting frame, lies over her video so
-- she doesn't smoke every loop. Now and then it lifts, but only while the video is at its resting
-- frames too (window), so nothing jumps: it fades out, the video plays one round (the draw on the
-- cigarette, the smoke), and once the video is back at rest the still fades back in.
local function Rest(L, m, i, now)
    local R, st, tex = m.rest, L.rest, L.motionRest
    local atRest = i >= R.window[1] and i <= R.window[2]
    if st.state == "rest" then
        if now >= st.next and atRest then st.state, st.t0 = "out", now end
    elseif st.state == "out" then
        if now - st.t0 >= R.fade then st.state, st.t0 = "smoking", now end
    elseif st.state == "smoking" then
        if atRest and now - st.t0 >= m.frames / m.fps * 0.5 then st.state, st.t0 = "in", now end
    elseif now - st.t0 >= R.fade then -- "in"
        st.state, st.next = "rest", now + Between(R.every)
    end
    local a = (st.state == "rest" and 1) or (st.state == "smoking" and 0)
        or (st.state == "out" and 1 - (now - st.t0) / R.fade) or (now - st.t0) / R.fade
    tex:SetAlpha(math.max(0, math.min(1, a)))
end

-- Where the video is at this moment, in every part: the frame due shows in full (A), the next
-- fades in over it (B). It runs from the clock, so a hitch never slows it down.
function Noir.ApplyMotion(L, now)
    local m = L.motion
    -- a whisker forward, so a whole frame's worth of time lands on that frame
    local pos = ((now - (L.motionStart or now)) * m.fps + 1e-6) % m.frames
    local i = math.floor(pos)
    local j = (i + 1) % m.frames
    for k, part in ipairs(m.parts) do
        local slot = L.motionParts[k]
        SetCell(slot.A, part, i)
        SetCell(slot.B, part, j)
        slot.A:SetAlpha(1)
        slot.B:SetAlpha(pos - i)
    end
    if m.rest then Rest(L, m, i, now) end
end

-- Her video's moving parts (m, measured with Spot on a pw x ph painting), or none (m nil),
-- which also lets their textures go.
function Noir.ShowMotion(L, m, Spot, pw, ph)
    L.motion = m
    local parts = m and m.parts or {}
    if #parts > 3 then error("a noir video has at most three moving parts") end
    L.motionParts = L.motionParts or {}
    L.motionPreload = L.motionPreload or {}
    for k = 1, math.max(#parts, #L.motionParts) do
        local part, slot = parts[k], L.motionParts[k]
        if part and not slot then
            -- two layers per part, each part above the one before, all above the backdrop
            slot = { A = L:CreateTexture(nil, "BACKGROUND", nil, 2 * k),
                     B = L:CreateTexture(nil, "BACKGROUND", nil, 2 * k + 1) }
            -- soft edges: a mask over both (an old client without masks gets hard ones)
            local mask = L.CreateMaskTexture and L:CreateMaskTexture()
            if mask then
                mask:SetAllPoints(slot.A)
                slot.A:AddMaskTexture(mask)
                slot.B:AddMaskTexture(mask)
                slot.mask = mask
            end
            L.motionParts[k] = slot
        end
        if slot then
            for _, tex in ipairs({ slot.A, slot.B }) do
                tex.motionFile = nil
                if part then
                    local r = part.region
                    local left, top = Spot(r[1], r[2])
                    tex:ClearAllPoints()
                    tex:SetPoint("TOPLEFT", L, "CENTER", left, top)
                    tex:SetSize((r[3] - r[1]) * pw, (r[4] - r[2]) * ph)
                    tex:Show()
                else
                    tex:SetTexture(nil)
                    tex:Hide()
                end
            end
            if part and slot.mask then
                slot.mask:SetTexture(TEX .. part.file .. "_mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            end
        end
    end
    -- every atlas of every part set on a speck of a texture up front, so each is loaded before
    -- it's needed
    local files = {}
    for _, part in ipairs(parts) do
        for n = 1, part.count do files[#files + 1] = TEX .. part.file .. "_" .. n .. ".blp" end
    end
    for k = 1, math.max(#files, #L.motionPreload) do
        local p = L.motionPreload[k]
        if not p and files[k] then
            p = L:CreateTexture(nil, "BACKGROUND", nil, 0)
            p:SetPoint("BOTTOMLEFT", L, "BOTTOMLEFT", 0, 0)
            p:SetSize(1, 1)
            p:SetAlpha(0)
            L.motionPreload[k] = p
        end
        if p then
            p:SetTexture(files[k])
            p:SetShown(files[k] ~= nil)
        end
    end
    -- her at rest over it, above every part
    local R = m and m.rest
    if R and not L.motionRest then L.motionRest = L:CreateTexture(nil, "BACKGROUND", nil, 7) end
    if L.motionRest then
        if R then
            local sub = 2 * #parts + 2
            if sub > 7 then error("a noir video at rest has at most two moving parts") end
            L.motionRest:SetDrawLayer("BACKGROUND", sub)
            L.motionRest:SetTexture(TEX .. R.file)
            L.motionRest:SetTexCoord(unpack(R.coords))
            local left, top = Spot(R.region[1], R.region[2])
            L.motionRest:ClearAllPoints()
            L.motionRest:SetPoint("TOPLEFT", L, "CENTER", left, top)
            L.motionRest:SetSize((R.region[3] - R.region[1]) * pw, (R.region[4] - R.region[2]) * ph)
            L.motionRest:SetAlpha(1)
            L.motionRest:Show()
        else
            L.motionRest:SetTexture(nil)
            L.motionRest:Hide()
        end
    end
    if not m then return end
    L.motionStart = GetTime()
    L.rest = R and { state = "rest", next = L.motionStart + Between(R.first) } or nil
    Noir.ApplyMotion(L, L.motionStart)
end

-- === THE RAIN'S PATTER ========================================================
-- Cut from Rose's street video (its quiet stretches, stitched): 20.5 s loops with half-second
-- fades at each end, on the Ambience channel. The next copy starts half a second before one
-- ends, so they overlap and the rain never breaks. Indoors it's muffled, through the window.
Noir.RAIN = { office = "noir_rain_inside.ogg", street = "noir_rain_outside.ogg", length = 20.5, overlap = 0.5 }

function Noir.StopRain(L)
    for _, h in ipairs(L.rainHandles or {}) do
        if StopSound then pcall(StopSound, h, 1500) end
    end
    L.rainHandles, L.rainFile, L.rainNext = {}, nil, nil
end

local function PlayRain(L, now)
    local ok, _, handle = ns.PlayEffect(L.rainFile, ns.db.afkScreen and ns.db.afkScreen.rainVolume, "Ambience")
    if ok and handle then
        table.insert(L.rainHandles, handle)
        if #L.rainHandles > 2 then table.remove(L.rainHandles, 1) end -- that one has finished
    end
    L.rainNext = now + Noir.RAIN.length - Noir.RAIN.overlap
end

function Noir.StartRain(L, which)
    local on = ns.db and ns.db.afkScreen and ns.db.afkScreen.noirRain ~= false
    local file = on and Noir.RAIN[which] or nil
    if file == L.rainFile then return end
    Noir.StopRain(L)
    if not file then return end
    L.rainFile = file
    PlayRain(L, GetTime())
end

local function Try(obj, method, ...)
    local fn = obj and obj[method]
    if fn then return pcall(fn, obj, ...) end
end

-- === THE PAINTING AND THE SCENE ===============================================

-- The painting's size on a w x h layer: it covers the whole layer at its own shape, so on a
-- screen of another shape a little is cut off the sides or the top and bottom.
function Noir.Fit(which, w, h)
    local aspect = Noir.SCENES[which].aspect
    if w / h > aspect then return w, w / aspect end
    return h * aspect, h
end

-- How the scene's yards map to layer pixels where she stands, measured with the game's own
-- projection (it mirrors: +y lands on the left), or worked out from the camera if this client
-- can't project. Returns yards across per pixel right (signed), and yards up per pixel up.
local function Measure(scene, w, h)
    local c = Noir.CAMERA
    local P = scene and scene.Project3DPointTo2D
    if P then
        local ok0, x0, y0 = pcall(P, scene, 0, 0, c.z)
        local ok1, x1 = pcall(P, scene, 0, 1, c.z)
        local ok2, _, y2 = pcall(P, scene, 0, 0, c.z + 1)
        if ok0 and ok1 and ok2 and type(x0) == "number" and type(y0) == "number" and type(x1) == "number"
            and type(y2) == "number" and x1 ~= x0 and y2 ~= y0 then
            -- the centre says which units: -1..1 (centre 0), 0..1 (centre 0.5) or pixels (centre = half the size)
            local halfX = math.abs(x0) < 0.1 and 1 or math.abs(x0)
            local halfY = math.abs(y0) < 0.1 and 1 or math.abs(y0)
            local perPxX, perPxY = halfX / (w / 2), halfY / (h / 2)
            return perPxX / (x1 - x0), perPxY / math.abs(y2 - y0), true
        end
    end
    local k = c.distance * math.tan(c.fov / 2) / (w / 2)
    return -k, k, false
end

-- A point on the painting (0..1 across and down) as a place in the scene, in yards (y, z) at the
-- depth she stands, and how many yards one layer pixel is there.
function Noir.PaintingToScene(which, u, v, w, h, scene)
    local pw, ph = Noir.Fit(which, w, h)
    local ox, oy = (u - 0.5) * pw, (0.5 - v) * ph
    local across, up = Measure(scene, w, h)
    return ox * across, Noir.CAMERA.z + oy * up, up
end

-- A point on the painting as an offset in layer pixels from the layer's centre.
local function PaintingToLayer(which, u, v, w, h)
    local pw, ph = Noir.Fit(which, w, h)
    return (u - 0.5) * pw, (0.5 - v) * ph
end

-- How tall a loaded model stands, in yards (its bounding box), or nil.
local function ModelHeight(a)
    if not a.GetActiveBoundingBox then return nil end
    local ok, b, t, c, _, _, f = pcall(a.GetActiveBoundingBox, a)
    if not ok then return nil end
    if type(b) == "number" and type(f) == "number" then return f - c end -- six numbers: min x, y, z, max x, y, z
    local function Z(v)
        if type(v) ~= "table" then return nil end
        if v.z then return v.z end
        if v.GetXYZ then return select(3, v:GetXYZ()) end
    end
    local bz, tz = Z(b), Z(t)
    if bz and tz then return tz - bz end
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

-- The layer over the AFK screen: the painting, her in a 3D scene, the weather, the ember and
-- the words. Returns nil (and gives up for the session) when this client can't stage a scene.
function Noir.Build(screen)
    if Noir.failed then return nil end
    local L = CreateFrame("Frame", nil, screen)
    L:Hide()
    local ok, err = pcall(function()
        L:SetAllPoints(screen)
        L:SetFrameLevel((screen:GetFrameLevel() or 1) + 1)
        local back = L:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints(); back:SetColorTexture(0.03, 0.03, 0.035, 1)
        L.art = L:CreateTexture(nil, "BACKGROUND", nil, 1)

        local scene = CreateFrame("ModelScene", nil, L)
        scene:SetAllPoints(L)
        scene:SetFrameLevel(L:GetFrameLevel() + 1)
        local me = scene.CreateActor and scene:CreateActor()
        if not me then error("this client can't put actors in a scene") end
        L.scene, L.me = scene, me

        -- everything 2D in front of her sits on a frame above the scene
        local top = CreateFrame("Frame", nil, L)
        top:SetAllPoints(L)
        top:SetFrameLevel(scene:GetFrameLevel() + 5)
        L.top = top

        L.firelight = Glow(top, "BACKGROUND", 200, 200, 1, 0.5, 0.15, 0.12)
        L.halo = Glow(top, "BACKGROUND", 200, 200, 1, 1, 0.95, 0.12)
        -- rain
        -- rain, near and far: near drops are longer, brighter and faster
        L.rain = {}
        for i = 1, 120 do
            local near = i % 3 == 0
            local d = top:CreateTexture(nil, "ARTWORK")
            d:SetTexture(WHITE); d:SetVertexColor(0.8, 0.82, 0.88); d:SetAlpha(near and 0.2 or 0.1)
            d:SetSize(near and 1.5 or 1, near and 36 or 20)
            if d.SetRotation then d:SetRotation(0.08) end
            L.rain[i] = { tex = d, x = math.random() * 1.1, y = math.random() * 1.05,
                v = near and (1.5 + math.random() * 0.4) or (0.9 + math.random() * 0.4) }
        end
        -- splashes where it hits the ground
        L.splashes = {}
        for i = 1, 24 do
            local t = Glow(top, "ARTWORK", 6, 3, 0.9, 0.92, 1, 0)
            t:Hide()
            L.splashes[i] = { tex = t, age = 0, life = 0 }
        end
        L.splashAcc = 0
        -- rain on the window glass: fast streaks and slow drops running down, clipped to each pane
        L.panes, L.glass = {}, {}
        for p = 1, 2 do
            local pane = CreateFrame("Frame", nil, top)
            if pane.SetClipsChildren then pane:SetClipsChildren(true) end
            pane:Hide()
            L.panes[p] = pane
            for i = 1, 18 do
                local slow = i % 4 == 0
                local d = pane:CreateTexture(nil, "ARTWORK")
                d:SetTexture(WHITE); d:SetBlendMode("ADD"); d:SetVertexColor(0.85, 0.88, 0.95)
                d:SetAlpha(slow and 0.35 or 0.12)
                d:SetSize(slow and 2 or 1, slow and 5 or 18)
                L.glass[#L.glass + 1] = { tex = d, pane = pane, x = math.random(), y = math.random(),
                    v = slow and (0.04 + math.random() * 0.05) or (0.9 + math.random() * 0.6) }
            end
        end
        -- the fire: flames licking up from the logs and sparks rising, clipped to the opening
        local hearth = CreateFrame("Frame", nil, top)
        if hearth.SetClipsChildren then hearth:SetClipsChildren(true) end
        hearth:Hide()
        L.hearth = hearth
        local function Emitter(max, color)
            local f = CreateFrame("Frame", nil, hearth)
            f:SetAllPoints(hearth)
            f.live, f.pool, f.W, f.acc, f.max = {}, {}, 40, 0, max
            f.style = { color = color }
            return f
        end
        L.flames = Emitter(70, { 1, 0.55, 0.15 })
        L.sparks = Emitter(20, { 1, 0.7, 0.3 })
        -- low fog
        L.fog = {}
        for i = 1, 3 do
            local f = Glow(top, "ARTWORK", 1100, 260, 0.55, 0.55, 0.6, 0.08, "BLEND")
            L.fog[i] = { tex = f, x = (i - 2) * 500, speed = 6 + i * 4 }
        end
        -- the cigarette: a thin white stick in her fingers, an ember at its tip, smoke rising
        L.cig = top:CreateTexture(nil, "OVERLAY")
        L.cig:SetTexture(WHITE); L.cig:SetVertexColor(0.93, 0.92, 0.88)
        L.ember = Glow(top, "OVERLAY", 18, 18, 1, 0.45, 0.1, 0.8)
        -- her painted eyes' glow
        L.eyes = {}
        for i = 1, 2 do L.eyes[i] = Glow(top, "ARTWORK", 20, 20, 0.9, 0.95, 1, 0.3) end
        local smoke = CreateFrame("Frame", nil, top)
        smoke:SetSize(60, 60)
        smoke.live, smoke.pool, smoke.W, smoke.acc, smoke.max = {}, {}, 40, 0, 50
        smoke.style = { color = { 0.7, 0.7, 0.72 } }
        L.smoke = smoke
        -- the smoke she breathes out after a drag
        local breath = CreateFrame("Frame", nil, top)
        breath:SetSize(60, 60)
        breath.live, breath.pool, breath.W, breath.max = {}, {}, 60, 40
        breath.style = { color = { 0.85, 0.85, 0.88 } }
        L.breath = breath
        -- frames of her taking a drag, laid over the painting (filled per scene)
        L.frames = {}
        -- the edges darkened, and an old film's flicker
        local edges = {
            { "TOPLEFT", "TOPRIGHT", "VERTICAL", 0, 0.7, "height", 200 },
            { "BOTTOMLEFT", "BOTTOMRIGHT", "VERTICAL", 0.75, 0, "height", 230 },
            { "TOPLEFT", "BOTTOMLEFT", "HORIZONTAL", 0.65, 0, "width", 260 },
            { "TOPRIGHT", "BOTTOMRIGHT", "HORIZONTAL", 0, 0.65, "width", 260 },
        }
        for _, e in ipairs(edges) do
            local t = top:CreateTexture(nil, "BORDER")
            t:SetPoint(e[1]); t:SetPoint(e[2])
            if e[6] == "height" then t:SetHeight(e[7]) else t:SetWidth(e[7]) end
            Gradient(t, e[3], e[4], e[5])
        end
        L.flicker = top:CreateTexture(nil, "OVERLAY")
        L.flicker:SetAllPoints(); L.flicker:SetColorTexture(0, 0, 0, 0.04)

        -- the words, in a bottom corner, plain white
        L.name = Text(top, "GameFontNormalHuge", 34, 0.95, 0.95, 0.95)
        L.sub = Text(top, "GameFontHighlight", 14, 0.65, 0.65, 0.68)
        L.title = Text(top, "GameFontHighlightLarge", 17, 0.85, 0.85, 0.85)
        L.quote = Text(top, "GameFontHighlight", 15, 1, 1, 1)
        L.quote:SetWidth(620)
        Noir.PlaceText(L, "left")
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

local function Outfit() return ns.db and ns.db.afkScreen and ns.db.afkScreen.noirOutfit ~= false end

-- Her size, outfit and pose, once her model has loaded and could be measured standing.
local function Pose(L)
    local S = Noir.SCENES[L.which]
    if Outfit() then
        Try(L.me, "Undress")
        for _, id in ipairs(Noir.OUTFIT) do Try(L.me, "TryOn", "item:" .. id) end
    end
    local scale = S.me.height * L.ph * L.k / (L.myHeight or 2.2)
    Try(L.me, "SetScale", math.max(0.05, math.min(50, scale)))
    Try(L.me, "SetAnimation", S.me.anim)
    Try(L.me, "SetAlpha", 1)
    L.posing = false
end

function Noir.Show(L, which)
    local S = Noir.SCENES[which] or Noir.SCENES.office
    L.which = which
    L.painted = Noir.Painted() and S.painted or nil
    Noir.StartRain(L, which)
    if L.painted then return Noir.ShowPainted(L, which) end
    Noir.ShowMotion(L, nil)
    L.ember:Show()
    L.flicker:Show()
    for _, e in ipairs(L.eyes) do e:Hide() end
    for _, f in ipairs(L.frames) do f:Hide() end
    for _, pane in ipairs(L.panes) do pane:Hide() end
    L.hearth:Hide()
    for _, sp in ipairs(L.splashes) do sp.tex:Hide(); sp.life = 0 end
    L.splashArea = nil
    L.cig:Show()
    local w, h = L:GetWidth(), L:GetHeight()
    local pw, ph = Noir.Fit(which, w, h)
    L.art:SetTexture(TEX .. S.art)
    L.art:ClearAllPoints()
    L.art:SetPoint("CENTER", L, "CENTER", 0, 0)
    L.art:SetSize(pw, ph)

    local scene, c, l = L.scene, Noir.CAMERA, S.light
    Try(scene, "SetCameraPosition", -c.distance, 0, c.z)
    Try(scene, "SetCameraOrientationByYawPitchRoll", 0, 0, 0)
    Try(scene, "SetCameraFieldOfView", c.fov)
    Try(scene, "SetCameraNearClip", 0.05)
    Try(scene, "SetCameraFarClip", 200)
    Try(scene, "SetLightVisible", true)
    Try(scene, "SetLightType", 0) -- Enum.ModelLightType: 0 directional, 1 point
    Try(scene, "SetLightDirection", l.dir[1], l.dir[2], l.dir[3])
    Try(scene, "SetLightAmbientColor", l.ambient, l.ambient, l.ambient)
    Try(scene, "SetLightDiffuseColor", l.diffuse, l.diffuse, l.diffuse)

    -- her: dressed as she is now, weapons out of sight (no enchant glow), in gray; feet where
    -- the painting wants them
    local me = L.me
    local y, z, k = Noir.PaintingToScene(which, S.me.feet[1], S.me.feet[2], w, h, scene)
    L.ph, L.k = ph, k
    Try(me, "SetModelByUnit", "player", true, not Outfit(), true)
    Try(me, "SetDesaturation", 1)
    Try(me, "SetPosition", 0, y, z)
    Try(me, "SetYaw", S.me.yaw or math.pi)
    Try(me, "SetRoll", S.me.roll or 0)
    Try(me, "SetPitch", 0)
    Try(me, "Show")
    -- once her model is in: measured standing (the first time), dressed, sized and posed;
    -- hidden until then so she doesn't pop
    if not L.myHeight then Try(me, "SetScale", 1) end
    Try(me, "SetAnimation", STAND)
    Try(me, "SetAlpha", 0)
    L.posing = true

    -- the 2D touches, on the painting
    local function At(tex, spot)
        tex:SetShown(spot ~= nil)
        if not spot then return end
        local x, yy = PaintingToLayer(which, spot[1], spot[2], w, h)
        tex:ClearAllPoints(); tex:SetPoint("CENTER", L, "CENTER", x, yy)
        tex:SetSize(spot[3] * ph, spot[3] * ph)
    end
    At(L.firelight, S.fire)
    At(L.halo, S.lamp)
    for _, d in ipairs(L.rain) do d.tex:SetShown(S.rain and true or false) end
    for _, f in ipairs(L.fog) do f.tex:SetShown(S.fog and true or false) end
    -- the ember at her hand (and at her mouth while she takes a drag)
    local fx, fy = PaintingToLayer(which, S.me.feet[1], S.me.feet[2], w, h)
    local tall = S.me.height * ph
    L.handAt = { fx + S.ember[1] * tall, fy + S.ember[2] * tall }
    L.mouthAt = S.mouth and { fx + S.mouth[1] * tall, fy + S.mouth[2] * tall } or L.handAt
    L.cigLen = math.max(10, 0.017 * ph)
    L.cig:SetSize(L.cigLen, math.max(2, 0.0028 * ph))
    Noir.HoldCigarette(L, L.handAt)
    L.smoke:ClearAllPoints(); L.smoke:SetPoint("CENTER", L.ember, "CENTER", 0, 0)
    L.drag, L.nextDrag, L.dragging = 0, GetTime() + 4, false
    L:Show()
end

-- Rose painted into the scene: the painting, then only what moves on it (ember, smoke, eyes,
-- weather, fire, lamp). Her 3D model stays hidden.
function Noir.ShowPainted(L, which)
    local S, P = Noir.SCENES[which], L.painted
    -- her video, if there is one: its own backdrop, and nothing drawn on top of it (its rain,
    -- fire, lamp, smoke and eyes are its own)
    local M = Noir.Motion() and P.motion or nil
    local function Drawn(key)
        if M then return nil end
        return P[key]
    end
    local w, h = L:GetWidth(), L:GetHeight()
    local pw, ph = Noir.Fit(which, w, h)
    L.art:SetTexture(TEX .. (M and (M.base .. "_base.blp") or P.art))
    L.art:ClearAllPoints()
    L.art:SetPoint("CENTER", L, "CENTER", 0, 0)
    L.art:SetSize(pw, ph)
    Try(L.me, "Hide")
    L.posing = false
    L.cig:Hide()
    local function Spot(u, v) return PaintingToLayer(which, u, v, w, h) end
    local function At(tex, spot)
        tex:SetShown(spot ~= nil)
        if not spot then return end
        local x, y = Spot(spot[1], spot[2])
        tex:ClearAllPoints(); tex:SetPoint("CENTER", L, "CENTER", x, y)
        tex:SetSize(spot[3] * ph, spot[3] * ph)
    end
    At(L.firelight, Drawn("fire"))
    At(L.halo, Drawn("lamp"))
    for _, d in ipairs(L.rain) do d.tex:SetShown(S.rain and not M or false) end
    for _, f in ipairs(L.fog) do f.tex:SetShown(S.fog and not M or false) end
    L.flicker:SetShown(not M)
    local ex, ey = Spot(P.ember[1], P.ember[2])
    L.handAt = { ex, ey }
    L.mouthAt = L.handAt
    L.ember:ClearAllPoints(); L.ember:SetPoint("CENTER", L, "CENTER", ex, ey)
    L.ember:SetShown(not M)
    L.smoke:ClearAllPoints(); L.smoke:SetPoint("CENTER", L.ember, "CENTER", 0, 0)
    for i, e in ipairs(L.eyes) do
        local eye = not M and P.eyes[i] or nil
        e:SetShown(eye ~= nil)
        if eye then
            local x, y = Spot(eye[1], eye[2])
            e:ClearAllPoints(); e:SetPoint("CENTER", L, "CENTER", x, y)
            e:SetSize(P.eyeSize * ph, P.eyeSize * ph)
        end
    end
    -- the frames of her taking a drag, over the area around her, hidden until she does (none
    -- while her video plays)
    local still = not M and P.frames or nil
    local n = still and #still or 0
    local tips = { { ex, ey } }
    for i = 1, math.max(n, #L.frames) do
        local f = still and still[i]
        local tex = L.frames[i]
        if f and not tex then
            tex = L:CreateTexture(nil, "BACKGROUND", nil, math.min(7, 1 + i))
            L.frames[i] = tex
        end
        if tex then
            tex:SetShown(f ~= nil)
            if f then
                local r = P.region
                local left, top = Spot(r[1], r[2])
                tex:SetTexture(TEX .. f.file)
                tex:ClearAllPoints()
                tex:SetPoint("TOPLEFT", L, "CENTER", left, top)
                tex:SetSize((r[3] - r[1]) * pw, (r[4] - r[2]) * ph)
                tex:SetAlpha(0)
                tips[i + 1] = { Spot(f.tip[1], f.tip[2]) }
            end
        end
    end
    L.tips, L.nframes = tips, n
    -- the window panes, the fireplace and where rain splashes
    local function Rect(frame, r)
        local left, top = Spot(r[1], r[2])
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", L, "CENTER", left, top)
        frame:SetSize((r[3] - r[1]) * pw, (r[4] - r[2]) * ph)
    end
    local glass, hearth, splash = Drawn("glass"), Drawn("hearth"), Drawn("splash")
    for i, pane in ipairs(L.panes) do
        local r = glass and glass[i]
        pane:SetShown(r ~= nil)
        if r then Rect(pane, r) end
    end
    for _, d in ipairs(L.glass) do d.tex:SetShown(glass ~= nil) end
    L.hearth:SetShown(hearth ~= nil)
    if hearth then
        Rect(L.hearth, hearth.clip)
        local c = hearth.clip
        local cx, cy = Spot((c[1] + c[3]) / 2, (c[2] + c[4]) / 2)
        local x0 = Spot(hearth.bed[1], hearth.bed[3])
        local x1, by = Spot(hearth.bed[2], hearth.bed[3])
        L.bed = { x0 - cx, x1 - cx, by - cy, ph }
    end
    if splash then
        local a = splash
        local x0, y0 = Spot(a[1], a[2])
        local x1, y1 = Spot(a[3], a[4])
        L.splashArea = { x0, x1, y1, y0, ph }
    else
        L.splashArea = nil
        for _, sp in ipairs(L.splashes) do sp.tex:Hide(); sp.life = 0 end
    end
    L.mouth = P.mouth and { Spot(P.mouth[1], P.mouth[2]) } or L.handAt
    L.breath:ClearAllPoints(); L.breath:SetPoint("CENTER", L, "CENTER", L.mouth[1], L.mouth[2])
    L.drawing, L.eyesOpen = nil, 1
    L.drag, L.nextDrag, L.dragging = 0, GetTime() + 4, false
    Noir.ShowMotion(L, M, Spot, pw, ph)
    L:Show()
end

-- Taking a drag in a painted scene: p runs 0 (resting) up to n (the last frame, at her lips),
-- holds, and comes back down. Frame floor(p) shows in full, the next fades in over it.
local UP, HOLD = 0.4, 1.8
local function DragPosition(t, n)
    local up = UP * n
    if t < up then return t / up * n end
    if t < up + HOLD then return n end
    if t < up + HOLD + up then return (1 - (t - up - HOLD) / up) * n end
    return nil
end

local function ApplyDrag(L, p)
    local n = L.nframes
    local lower = math.floor(p)
    local frac = p - lower
    for i, tex in ipairs(L.frames) do
        if i <= n then
            tex:SetAlpha(i == lower and 1 or (i == lower + 1 and frac) or 0)
        end
    end
    local a, b = L.tips[lower + 1], L.tips[math.min(lower + 2, n + 1)]
    local x, y = a[1] + (b[1] - a[1]) * frac, a[2] + (b[2] - a[2]) * frac
    L.ember:ClearAllPoints(); L.ember:SetPoint("CENTER", L, "CENTER", x, y)
    L.eyesOpen = 1 - math.max(0, math.min(1, p - (n - 1)))
end

local function Exhale(L)
    L.exhales = (L.exhales or 0) + 1
    if not ns.FX then return end
    for _ = 1, 10 do
        pcall(ns.FX.Emit, L.breath, { tex = "wisp", blend = "BLEND", col = { 0.86, 0.86, 0.9 }, a = 0.5,
            x = 0, y = 0, vx = ns.FX.rand(-30, 30), vy = ns.FX.rand(10, 40), drag = 0.4,
            wobble = math.random() * 6, life = ns.FX.rand(2.8, 4.0), s0 = 14, s1 = ns.FX.rand(80, 120),
            vrot = ns.FX.rand(-0.5, 0.5), fadeIn = 0.1 })
    end
end

-- The cigarette at a point (her hand, or her mouth for a drag), tilted up, the ember at its tip.
local TILT = 0.35
function Noir.HoldCigarette(L, at)
    L.cig:ClearAllPoints()
    L.cig:SetPoint("CENTER", L, "CENTER", at[1], at[2])
    if L.cig.SetRotation then L.cig:SetRotation(TILT) end
    local half = (L.cigLen or 12) / 2
    L.ember:ClearAllPoints()
    L.ember:SetPoint("CENTER", L, "CENTER", at[1] + half * math.cos(TILT), at[2] + half * math.sin(TILT))
end

-- The words go in a bottom corner: "left" or "right", whichever your chat isn't in.
function Noir.PlaceText(L, side)
    local right = side == "right"
    local corner = right and "BOTTOMRIGHT" or "BOTTOMLEFT"
    L.name:ClearAllPoints()
    L.name:SetPoint(corner, L, corner, right and -70 or 70, 150)
    local inner = right and "TOPRIGHT" or "TOPLEFT"
    local outer = right and "BOTTOMRIGHT" or "BOTTOMLEFT"
    L.sub:ClearAllPoints(); L.sub:SetPoint(inner, L.name, outer, right and -2 or 2, -6)
    L.title:ClearAllPoints(); L.title:SetPoint(inner, L.sub, outer, 0, -12)
    L.quote:ClearAllPoints(); L.quote:SetPoint(inner, L.title, outer, 0, -8)
    for _, fs in ipairs({ L.name, L.sub, L.title, L.quote }) do fs:SetJustifyH(right and "RIGHT" or "LEFT") end
end

function Noir.Hide(L)
    if not L then return end
    L:Hide()
    Noir.ShowMotion(L, nil) -- her video's textures go until the next time
    Noir.StopRain(L)
end

-- === EACH FRAME ===============================================================

function Noir.Step(L, dt, now)
    local S = Noir.SCENES[L.which or "office"]
    -- her model has come in: measure her standing, then size and pose her
    if L.posing then
        local me = L.me
        if not me.IsLoaded or me:IsLoaded() then
            if not L.myHeight then
                local tall = ModelHeight(me)
                if tall and tall > 0.2 then L.myHeight = tall end
            end
            Pose(L)
        end
    end
    -- her video plays, and the rain patters on
    if L.motion then Noir.ApplyMotion(L, now) end
    if L.rainFile and now >= (L.rainNext or math.huge) then PlayRain(L, now) end
    -- painted, with frames: now and then she raises the cigarette to her lips, draws on it, lowers
    -- it and breathes the smoke out
    local paintedDrag = L.painted and (L.nframes or 0) > 0
    if paintedDrag then
        if not L.drawing and now >= (L.nextDrag or 0) then L.drawing, L.nextDrag = 0, nil end
        if L.drawing then
            L.drawing = L.drawing + dt
            local p = DragPosition(L.drawing, L.nframes)
            if p then
                ApplyDrag(L, p)
                L.drag = (p >= L.nframes) and 1 or 0 -- the ember flares while it's at her lips
            else
                ApplyDrag(L, 0)
                L.drawing, L.drag, L.nextDrag = nil, 0, now + 9 + math.random() * 5
                Exhale(L)
            end
        end
    end
    -- the ember: glows, and now and then she draws on it and a puff of smoke follows; standing,
    -- she lifts it to her mouth for that (hand to mouth, then back)
    if not paintedDrag and now >= (L.nextDrag or 0) then
        L.drag, L.nextDrag = S.me.drags and 2.2 or 1.2, now + 8 + math.random() * 5
        if S.me.drags and not L.posing and not L.painted then
            Try(L.me, "SetAnimation", DRAG)
            L.dragging = true
            Noir.HoldCigarette(L, L.mouthAt)
        end
    end
    local drawing = (L.drag or 0) > 0
    if drawing and not paintedDrag then L.drag = L.drag - dt end
    if L.dragging and not drawing then
        L.dragging = false
        Try(L.me, "SetAnimation", S.me.anim)
        Noir.HoldCigarette(L, L.handAt)
    end
    L.ember:SetAlpha(drawing and 1 or (0.6 + 0.15 * math.sin(now * 3)))
    L.ember:SetSize(drawing and 26 or 18, drawing and 26 or 18)
    local fx = L.smoke
    if ns.FX and fx then
        fx.acc = fx.acc + dt * ((L.drawing and not drawing) and 1 or (drawing and 9 or 3.5))
        if L.motion then fx.acc = 0 end -- the video has its own smoke
        while fx.acc >= 1 do
            fx.acc = fx.acc - 1
            pcall(ns.FX.Emit, fx, { tex = "wisp", blend = "BLEND", col = { 0.88, 0.88, 0.9 },
                a = drawing and 0.65 or 0.45, x = 0, y = 4, vx = ns.FX.rand(-6, 8), vy = ns.FX.rand(24, 38),
                wobble = math.random() * 6, life = ns.FX.rand(3.0, 4.2), s0 = 9, s1 = drawing and 80 or 56,
                vrot = ns.FX.rand(-0.6, 0.6), fadeIn = 0.15 })
        end
        pcall(ns.FX.Step, fx, dt)
        if L.breath then pcall(ns.FX.Step, L.breath, dt) end
    end
    -- the fire flickers, the lamp breathes, her painted eyes glow
    -- (the random flickers change about 20 times a second, however fast the screen)
    local flick = now >= (L.nextFlick or 0)
    if flick then L.nextFlick = now + 0.05 end
    if flick and L.firelight:IsShown() then L.firelight:SetAlpha(0.08 + 0.1 * math.random()) end
    if L.halo:IsShown() then L.halo:SetAlpha(0.1 + 0.04 * math.sin(now * 1.3)) end
    if L.painted then
        local glow = (0.22 + 0.12 * math.sin(now * 0.9)) * (L.eyesOpen or 1)
        for _, e in ipairs(L.eyes) do e:SetAlpha(glow) end
    end
    -- rain falls, fog drifts
    local w, h = L:GetWidth() or 1920, L:GetHeight() or 1080
    if S.rain and not L.motion then
        for _, d in ipairs(L.rain) do
            d.y = d.y - dt * d.v * 0.9
            d.x = d.x - dt * d.v * 0.12
            if d.y < 0 then d.y, d.x = d.y + 1.05, math.random() * 1.1 end
            if d.x < 0 then d.x = d.x + 1.1 end
            d.tex:ClearAllPoints()
            d.tex:SetPoint("CENTER", L, "BOTTOMLEFT", d.x * w, d.y * h)
        end
    end
    -- rain on the window glass
    for _, d in ipairs(L.glass) do
        if d.pane:IsShown() then
            d.y = d.y + dt * d.v
            if d.y > 1.1 then d.y, d.x = -0.1, math.random() end
            local pw2, ph2 = d.pane:GetWidth() or 100, d.pane:GetHeight() or 100
            d.tex:ClearAllPoints()
            d.tex:SetPoint("CENTER", d.pane, "TOPLEFT", d.x * pw2, -d.y * ph2)
        end
    end
    -- the fire: flames lick up from the logs, sparks drift out
    if L.hearth:IsShown() and L.bed and ns.FX then
        local b = L.bed
        local size = b[4] * 0.05
        L.flames.acc = L.flames.acc + dt * 22
        while L.flames.acc >= 1 do
            L.flames.acc = L.flames.acc - 1
            pcall(ns.FX.Emit, L.flames, { tex = "flame", blend = "ADD",
                col = ns.FX.pick({ { 1, 0.45, 0.1 }, { 1, 0.6, 0.2 }, { 1, 0.78, 0.35 } }),
                a = 0.5, x = ns.FX.rand(b[1], b[2]), y = b[3], vx = ns.FX.rand(-4, 4), vy = ns.FX.rand(0.5, 1.1) * size,
                life = ns.FX.rand(0.45, 0.85), s0 = size * ns.FX.rand(0.7, 1.1), s1 = size * 0.2, flicker = true, fadeIn = 0.15 })
        end
        L.sparks.acc = L.sparks.acc + dt * 2.5
        while L.sparks.acc >= 1 do
            L.sparks.acc = L.sparks.acc - 1
            pcall(ns.FX.Emit, L.sparks, { tex = "spark", blend = "ADD", a = 0.9,
                x = ns.FX.rand(b[1], b[2]), y = b[3] + size * 0.4, vx = ns.FX.rand(-8, 8), vy = ns.FX.rand(1.2, 2.2) * size,
                wobble = math.random() * 6, life = ns.FX.rand(1.0, 1.8), s0 = 4, s1 = 1.5, fadeIn = 0.05 })
        end
        pcall(ns.FX.Step, L.flames, dt)
        pcall(ns.FX.Step, L.sparks, dt)
    end
    -- rain splashing on the ground
    if L.splashArea then
        local a = L.splashArea
        L.splashAcc = L.splashAcc + dt * 30
        for _, sp in ipairs(L.splashes) do
            if sp.life > 0 then
                sp.age = sp.age + dt
                local k = sp.age / sp.life
                if k >= 1 then sp.life = 0; sp.tex:Hide() else
                    local scale = a[5] * 0.008
                    sp.tex:SetSize(scale * (1 + 2 * k), scale * (0.5 + k))
                    sp.tex:SetAlpha(0.45 * (1 - k))
                end
            elseif L.splashAcc >= 1 then
                L.splashAcc = L.splashAcc - 1
                sp.age, sp.life = 0, 0.22 + math.random() * 0.12
                sp.tex:ClearAllPoints()
                sp.tex:SetPoint("CENTER", L, "CENTER", a[1] + (a[2] - a[1]) * math.random(), a[3] + (a[4] - a[3]) * math.random())
                sp.tex:Show()
            end
        end
        if L.splashAcc > 1 then L.splashAcc = 1 end
    end
    if S.fog and not L.motion then
        for _, f in ipairs(L.fog) do
            f.x = f.x + f.speed * dt
            if f.x > w * 0.6 then f.x = -w * 0.6 end
            f.tex:ClearAllPoints()
            f.tex:SetPoint("CENTER", L, "BOTTOM", f.x, 50)
        end
    end
    -- an old film's flicker
    if flick then L.flicker:SetAlpha(0.02 + 0.04 * math.random()) end
end
