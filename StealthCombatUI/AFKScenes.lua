-- StealthCombatUI — AFK scene engine (the painted AFK scenes)
-- The AFK screen as a painted still: a backdrop (Rose's own art, in Textures\) with your own
-- character placed into it, or painted in, drawn effects on top (rain, fire, smoke, fireflies),
-- Rose's videos of the paintings playing over it, the scene's own ambience and its own music.
--
-- Each look is a theme: a table of data handed to Scenes.New, which fills in the engine's
-- functions on it (Build, Show, Step, Hide...). The themes:
--   · Noir (AFKNoir.lua): the rogue's gray film-noir office and street.
--   · Frontier (AFKFrontier.lua): a frontiersman's log cabin and his campfire in the woods.
-- A theme carries:
--   KEY, LABEL         "noir", "Noir": the saved settings' names (charDB.<KEY>Painted, ...)
--   CLASSES            the classes that may choose it (nil: every class)
--   SCENES, RESTED, AWAY  the scenes, measured on their paintings; which one when rested / not
--   CAMERA             where the scene's camera stands
--   TITLES, LINES      the words
--   AMBIENCE           its looping ambience: { <scene> = "file.ogg", length = s, overlap = s }
--   OUTFIT, OUTFIT_SETTING  dressed for the part (item ids), and the setting that turns it off
--   PAINTED_FOR        the character painted into the scenes (on by default for them)
--   PET                a hunter's pet goes into the scene too (each scene's `pet` spot)
--   FX                 which drawn effects it builds: rain, glass, splashes, fireflies
--   LOOK               its palette: how the 3D character is drained (desat), the backdrop, the
--                      edges, the words, the fog, the firelight, the cigarette or pipe
-- Scene tables are measured on the painting, from its top-left corner (0, 0) to its
-- bottom-right (1, 1); see AFKNoir.lua for every field. A scene without `art` is a placeholder
-- (the painting isn't here yet): it's skipped, and a theme with no scene left isn't offered.

local _, ns = ...
local Scenes = {}
ns.AFKScenes = Scenes
ns.AFKThemes = ns.AFKThemes or {}

local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local SOUNDS = "Interface\\AddOns\\StealthCombatUI\\Sounds\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local STAND, DRAG = 0, 61 -- DRAG is EmoteEat: a hand to the mouth

-- === WHICH LOOK ===============================================================
-- The AFK screen's look, per character: "classic" (the class screen), "noir" or "frontier".
-- Not chosen: rogues get noir (unless "Noir scenes" was turned off, from before the looks),
-- everyone else classic. A look the class can't have counts as not chosen.
Scenes.LOOKS = { "classic", "noir", "frontier" }

local function Allowed(look)
    if look == "classic" then return true end
    local T = ns.AFKThemes[look]
    return T ~= nil and (not T.CLASSES or T.CLASSES[ns.CLASS or ""] == true)
end
Scenes.Allowed = Allowed

function ns.AFKLook()
    local chosen = ns.charDB and ns.charDB.afkLook
    if chosen and Allowed(chosen) then return chosen end
    local db = ns.db and ns.db.afkScreen
    if ns.CLASS == "ROGUE" and db and db.noir ~= false and Allowed("noir") then return "noir" end
    return "classic"
end

-- === HELPERS (every theme) ====================================================

local function Try(obj, method, ...)
    local fn = obj and obj[method]
    if fn then return pcall(fn, obj, ...) end
end

local function Between(range) return range[1] + math.random() * (range[2] - range[1]) end

-- Frame i (from 0) of a moving part: which atlas (from 1), and its cell's left, right, top and bottom,
-- half a texel in from each edge so the cell beside it never bleeds in.
function Scenes.MotionCell(part, i)
    local per = part.cols * part.rows
    local cell = i % per
    local col, row = cell % part.cols, math.floor(cell / part.cols)
    local sw, sh = part.size, part.sizeH or part.size -- atlases are size wide, sizeH (or size) tall
    return math.floor(i / per) + 1,
        (col * part.cw + 0.5) / sw, ((col + 1) * part.cw - 0.5) / sw,
        (row * part.ch + 0.5) / sh, ((row + 1) * part.ch - 0.5) / sh
end

local function SetCell(tex, part, i)
    local n, l, r, t, b = Scenes.MotionCell(part, i)
    local file = TEX .. part.file .. "_" .. n .. ".blp"
    if tex.motionFile ~= file then tex:SetTexture(file); tex.motionFile = file end
    tex:SetTexCoord(l, r, t, b)
end

-- The character at rest (a motion's `rest`): a still cut from a resting frame lies over the
-- video so they don't move every loop. Now and then it lifts, but only while the video is at its
-- resting frames too (window), so nothing jumps: it fades out, the video plays one round, and once
-- the video is back at rest the still fades back in.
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

-- How many frames a part loops over: its own count (part.frames) if it has one, never more than
-- its atlases hold, else the video's.
function Scenes.PartFrames(m, part)
    local held = part.count * part.cols * part.rows
    return math.max(1, math.min(part.frames or m.frames, held))
end

-- Where the video is at this moment, in every part: the frame due shows in full (A), the next
-- fades in over it (B). It runs from the clock, so a hitch never slows it down. A part with fewer
-- frames than the video (cut with another --step or loop) loops on its own count, so it never asks
-- for a frame its atlases don't have.
function Scenes.ApplyMotion(L, now)
    local m = L.motion
    -- a whisker forward, so a whole frame's worth of time lands on that frame
    local t = (now - (L.motionStart or now)) * m.fps + 1e-6
    local pos = t % m.frames
    local i = math.floor(pos)
    for k, part in ipairs(m.parts) do
        local slot = L.motionParts[k]
        local n = Scenes.PartFrames(m, part)
        local p = t % n
        local fi = math.floor(p)
        SetCell(slot.A, part, fi)
        SetCell(slot.B, part, (fi + 1) % n)
        slot.A:SetAlpha(1)
        slot.B:SetAlpha(p - fi)
    end
    if m.rest then Rest(L, m, i, now) end
end

-- A video's moving parts (m, measured with Spot on a pw x ph painting), or none (m nil), which
-- also lets their textures go.
function Scenes.ShowMotion(L, m, Spot, pw, ph)
    L.motion = m
    local parts = m and m.parts or {}
    if #parts > 3 then error("a scene's video has at most three moving parts") end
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
    -- the character at rest over it, above every part
    local R = m and m.rest
    if R and not L.motionRest then L.motionRest = L:CreateTexture(nil, "BACKGROUND", nil, 7) end
    if L.motionRest then
        if R then
            local sub = 2 * #parts + 2
            if sub > 7 then error("a scene's video at rest has at most two moving parts") end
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
    Scenes.ApplyMotion(L, L.motionStart)
end

-- How tall (and long) a loaded model is, in yards (its bounding box), or nil.
local function ModelSize(a)
    if not a.GetActiveBoundingBox then return nil end
    local ok, b, t, c, d, e, f = pcall(a.GetActiveBoundingBox, a)
    if not ok then return nil end
    if type(b) == "number" and type(f) == "number" then -- six numbers: min x, y, z, max x, y, z
        return f - c, math.max(math.abs(d - b), math.abs(e - t))
    end
    local function XYZ(v)
        if type(v) ~= "table" then return nil end
        if v.z then return v.x or 0, v.y or 0, v.z end
        if v.GetXYZ then return v:GetXYZ() end
    end
    local bx, by, bz = XYZ(b)
    local tx, ty, tz = XYZ(t)
    if bz and tz then return tz - bz, math.max(math.abs(tx - bx), math.abs(ty - by)) end
end

local function Gradient(t, orientation, a1, a2, col)
    col = col or { 0, 0, 0 }
    t:SetTexture(WHITE)
    if t.SetGradient and CreateColor then
        pcall(t.SetGradient, t, orientation, CreateColor(col[1], col[2], col[3], a1), CreateColor(col[1], col[2], col[3], a2))
    else
        t:SetVertexColor(col[1], col[2], col[3], (a1 + a2) / 2)
    end
end

local function Text(L, template, style)
    local fs = L:CreateFontString(nil, "OVERLAY", template)
    local font, _, flags = fs:GetFont()
    local set = false
    if style.font then
        local ok, done = pcall(fs.SetFont, fs, style.font, style.size, flags or "")
        set = ok and done ~= false
    end
    if not set and font then fs:SetFont(font, style.size, flags or "") end
    fs:SetTextColor(style[1], style[2], style[3])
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

-- Painted, taking a drag: p runs 0 (resting) up to n (the last frame, at the lips), holds, and
-- comes back down. Frame floor(p) shows in full, the next fades in over it.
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

local function Exhale(L, col)
    L.exhales = (L.exhales or 0) + 1
    if not ns.FX then return end
    for _ = 1, 10 do
        pcall(ns.FX.Emit, L.breath, { tex = "wisp", blend = "BLEND", col = col, a = 0.5,
            x = 0, y = 0, vx = ns.FX.rand(-30, 30), vy = ns.FX.rand(10, 40), drag = 0.4,
            wobble = math.random() * 6, life = ns.FX.rand(2.8, 4.0), s0 = 14, s1 = ns.FX.rand(80, 120),
            vrot = ns.FX.rand(-0.5, 0.5), fadeIn = 0.1 })
    end
end

-- The cigarette (or pipe) at a point (the hand, or the mouth for a drag), tilted up, the ember at
-- its tip.
local TILT = 0.35
function Scenes.HoldCigarette(L, at)
    L.cig:ClearAllPoints()
    L.cig:SetPoint("CENTER", L, "CENTER", at[1], at[2])
    if L.cig.SetRotation then L.cig:SetRotation(TILT) end
    local half = (L.cigLen or 12) / 2
    L.ember:ClearAllPoints()
    L.ember:SetPoint("CENTER", L, "CENTER", at[1] + half * math.cos(TILT), at[2] + half * math.sin(TILT))
end

-- The words go in a bottom corner: "left" or "right", whichever your chat isn't in.
function Scenes.PlaceText(L, side)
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

-- A spot's [u, v] or [u, v, size], or nil when it isn't measured yet.
local function Measured(spot) return type(spot) == "table" and type(spot[1]) == "number" and type(spot[2]) == "number" end

-- === A THEME ==================================================================

function Scenes.New(T)
    ns.AFKThemes[T.KEY] = T
    T.MotionCell, T.ApplyMotion, T.ShowMotion = Scenes.MotionCell, Scenes.ApplyMotion, Scenes.ShowMotion
    T.HoldCigarette, T.PlaceText = Scenes.HoldCigarette, Scenes.PlaceText
    local LOOK, FX = T.LOOK, T.FX or {}

    -- Painted into the scenes: per character; not chosen yet, it's on for the character it was
    -- painted for.
    function T.Painted()
        local chosen = ns.charDB and ns.charDB[T.KEY .. "Painted"]
        if chosen ~= nil then return chosen end
        return T.PAINTED_FOR ~= nil and (UnitName("player")) == T.PAINTED_FOR
    end

    -- A scene this character can be shown: its painting is here (or, painted in, theirs is).
    function T.Available(which)
        local S = T.SCENES[which]
        if not S then return false end
        if S.art then return true end
        return T.Painted() and S.painted ~= nil and S.painted.art ~= nil
    end

    -- Any scene at all? (Not until the paintings are added.)
    function T.Ready()
        for which in pairs(T.SCENES) do if T.Available(which) then return true end end
        return false
    end

    function T.Which()
        local which = (IsResting and IsResting()) and T.RESTED or T.AWAY
        if T.Available(which) then return which end
        local other = which == T.RESTED and T.AWAY or T.RESTED
        if T.Available(other) then return other end
        return which
    end

    -- === MOTION ===
    -- Rose's videos come with a GitHub Desktop copy of the repository, not the download. Whether
    -- they're here: a tiny silent sound that comes with them (Sounds\<KEY>_motion_here.ogg), which
    -- the game only plays if it's there. Without them, the painted stills show.
    local MARKER = SOUNDS .. T.KEY .. "_motion_here.ogg"
    function T.HaveMotion()
        if T.haveMotion == nil then
            local ok, willPlay, handle = pcall(PlaySoundFile, MARKER, "Master")
            if ok and handle and StopSound then pcall(StopSound, handle, 0) end
            T.haveMotion = (ok and willPlay) and true or false
        end
        return T.haveMotion
    end

    function T.Motion()
        return not (ns.charDB and ns.charDB[T.KEY .. "Motion"] == false) and T.HaveMotion()
    end

    -- === AMBIENCE ===
    -- Loops with short fades at each end, on the Ambience channel. The next copy starts `overlap`
    -- seconds before one ends, so they overlap and it never breaks. The setting "afkScreen.noirRain"
    -- (Scene ambience) turns it off; "afkScreen.rainVolume" sets how loud.
    function T.StopRain(L)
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
        L.rainNext = now + T.AMBIENCE.length - T.AMBIENCE.overlap
    end

    function T.StartRain(L, which)
        local on = ns.db and ns.db.afkScreen and ns.db.afkScreen.noirRain ~= false
        local file = on and T.AMBIENCE[which] or nil
        if file == L.rainFile then return end
        T.StopRain(L)
        if not file then return end
        L.rainFile = file
        PlayRain(L, GetTime())
    end

    -- === THE PAINTING AND THE SCENE ===

    -- The painting's size on a w x h layer: it covers the whole layer at its own shape, so on a
    -- screen of another shape a little is cut off the sides or the top and bottom.
    function T.Fit(which, w, h)
        local aspect = T.SCENES[which].aspect
        if w / h > aspect then return w, w / aspect end
        return h * aspect, h
    end

    -- How the scene's yards map to layer pixels where the character stands, measured with the
    -- game's own projection (it mirrors: +y lands on the left), or worked out from the camera if
    -- this client can't project. Returns yards across per pixel right (signed), and yards up per
    -- pixel up.
    local function Measure(scene, w, h)
        local c = T.CAMERA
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

    -- A point on the painting (0..1 across and down) as a place in the scene, in yards (y, z) at
    -- the depth the character stands, and how many yards one layer pixel is there.
    function T.PaintingToScene(which, u, v, w, h, scene)
        local pw, ph = T.Fit(which, w, h)
        local ox, oy = (u - 0.5) * pw, (0.5 - v) * ph
        local across, up = Measure(scene, w, h)
        return ox * across, T.CAMERA.z + oy * up, up
    end

    -- A point on the painting as an offset in layer pixels from the layer's centre.
    local function PaintingToLayer(which, u, v, w, h)
        local pw, ph = T.Fit(which, w, h)
        return (u - 0.5) * pw, (0.5 - v) * ph
    end

    -- === BUILDING ===

    -- The layer over the AFK screen: the painting, the character in a 3D scene, the effects and
    -- the words. Returns nil (and gives up for the session) when this client can't stage a scene.
    function T.Build(screen)
        if T.failed then return nil end
        local L = CreateFrame("Frame", nil, screen)
        L:Hide()
        L.theme = T
        local ok, err = pcall(function()
            L:SetAllPoints(screen)
            L:SetFrameLevel((screen:GetFrameLevel() or 1) + 1)
            local back = L:CreateTexture(nil, "BACKGROUND")
            back:SetAllPoints(); back:SetColorTexture(LOOK.back[1], LOOK.back[2], LOOK.back[3], 1)
            L.art = L:CreateTexture(nil, "BACKGROUND", nil, 1)

            local scene = CreateFrame("ModelScene", nil, L)
            scene:SetAllPoints(L)
            scene:SetFrameLevel(L:GetFrameLevel() + 1)
            local me = scene.CreateActor and scene:CreateActor()
            if not me then error("this client can't put actors in a scene") end
            L.scene, L.me = scene, me
            -- a hunter's pet, by the fire (a second actor; none if the client refuses one)
            if T.PET then
                local made, pet = pcall(scene.CreateActor, scene)
                L.pet = made and pet or nil
            end

            -- everything 2D in front of the character sits on a frame above the scene
            local top = CreateFrame("Frame", nil, L)
            top:SetAllPoints(L)
            top:SetFrameLevel(scene:GetFrameLevel() + 5)
            L.top = top

            local fl = LOOK.firelight
            L.firelight = Glow(top, "BACKGROUND", 200, 200, fl[1], fl[2], fl[3], 0.12)
            L.halo = Glow(top, "BACKGROUND", 200, 200, 1, 1, 0.95, 0.12)
            -- rain, near and far: near drops are longer, brighter and faster
            L.rain = {}
            for i = 1, FX.rain and 120 or 0 do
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
            for i = 1, FX.splashes and 24 or 0 do
                local t = Glow(top, "ARTWORK", 6, 3, 0.9, 0.92, 1, 0)
                t:Hide()
                L.splashes[i] = { tex = t, age = 0, life = 0 }
            end
            L.splashAcc = 0
            -- rain on the window glass: fast streaks and slow drops running down, clipped to each pane
            L.panes, L.glass = {}, {}
            for p = 1, FX.glass and 2 or 0 do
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
            -- the fire: flames licking up from the logs and sparks rising, clipped to its area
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
            L.sparks = Emitter(FX.sparks or 20, { 1, 0.7, 0.3 })
            -- fireflies, winking in the dark
            L.fireflies = {}
            for i = 1, FX.fireflies and 14 or 0 do
                local t = Glow(top, "ARTWORK", 10, 10, 0.85, 1, 0.45, 0)
                t:Hide()
                L.fireflies[i] = { tex = t, x = math.random(), y = math.random(), vx = 0, vy = 0,
                    phase = math.random() * 6.28, speed = 0.6 + math.random() * 0.8 }
            end
            -- low fog (noir), drifting woodsmoke and mist (frontier)
            L.fog = {}
            local fog = LOOK.fog
            for i = 1, 3 do
                local f = Glow(top, "ARTWORK", 1100, 260, fog[1], fog[2], fog[3], fog[4], "BLEND")
                L.fog[i] = { tex = f, x = (i - 2) * 500, speed = (6 + i * 4) * (fog.speed or 1) }
            end
            -- the cigarette (or the pipe's stem): a thin stick in the hand, an ember at its tip,
            -- smoke rising
            L.cig = top:CreateTexture(nil, "OVERLAY")
            L.cig:SetTexture(WHITE); L.cig:SetVertexColor(LOOK.stick[1], LOOK.stick[2], LOOK.stick[3])
            L.ember = Glow(top, "OVERLAY", 18, 18, 1, 0.45, 0.1, 0.8)
            -- painted eyes' glow
            L.eyes = {}
            for i = 1, 2 do L.eyes[i] = Glow(top, "ARTWORK", 20, 20, 0.9, 0.95, 1, 0.3) end
            local smoke = CreateFrame("Frame", nil, top)
            smoke:SetSize(60, 60)
            smoke.live, smoke.pool, smoke.W, smoke.acc, smoke.max = {}, {}, 40, 0, 50
            smoke.style = { color = LOOK.smoke }
            L.smoke = smoke
            -- the smoke breathed out after a drag
            local breath = CreateFrame("Frame", nil, top)
            breath:SetSize(60, 60)
            breath.live, breath.pool, breath.W, breath.max = {}, {}, 60, 40
            breath.style = { color = LOOK.breath }
            L.breath = breath
            -- frames of the character taking a drag, laid over the painting (filled per scene)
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
                Gradient(t, e[3], e[4], e[5], LOOK.edges)
            end
            L.flicker = top:CreateTexture(nil, "OVERLAY")
            L.flicker:SetAllPoints(); L.flicker:SetColorTexture(0, 0, 0, 0.04)

            -- the words, in a bottom corner
            local words = LOOK.words
            L.name = Text(top, "GameFontNormalHuge", words.name)
            L.sub = Text(top, "GameFontHighlight", words.sub)
            L.title = Text(top, "GameFontHighlightLarge", words.title)
            L.quote = Text(top, "GameFontHighlight", words.quote)
            L.quote:SetWidth(620)
            Scenes.PlaceText(L, "left")
        end)
        if not ok then
            T.failed = true
            -- say why once, so a screenshot of chat tells us what this client is missing
            if ns.Print and not tostring(err):find("can't put actors", 1, true) then
                ns.Print(T.LABEL .. " AFK scene unavailable (" .. tostring(err) .. "); showing the classic screen.")
            end
            return nil
        end
        return L
    end

    -- === SHOWING A SCENE ===

    local function Outfit()
        return T.OUTFIT ~= nil and ns.db and ns.db.afkScreen and ns.db.afkScreen[T.OUTFIT_SETTING] ~= false
    end

    -- The character's size, outfit and pose, once the model has loaded and could be measured
    -- standing.
    local function Pose(L)
        local S = T.SCENES[L.which]
        if Outfit() then
            Try(L.me, "Undress")
            for _, id in ipairs(T.OUTFIT) do Try(L.me, "TryOn", "item:" .. id) end
        end
        local scale = S.me.height * L.ph * L.k / (L.myHeight or 2.2)
        Try(L.me, "SetScale", math.max(0.05, math.min(50, scale)))
        Try(L.me, "SetAnimation", S.me.anim)
        Try(L.me, "SetAlpha", 1)
        L.posing = false
    end

    -- The pet, once its model has loaded: sized from its own model (its height or its length,
    -- whichever is more) to its share of the character's height, and laid down.
    local function PosePet(L)
        local spot, pet = L.petSpot, L.pet
        local tall, long = ModelSize(pet)
        local size = math.max(tall or 0, long or 0)
        if size < 0.1 then size = 1.5 end
        local want = spot.size * L.petTall * L.petK
        Try(pet, "SetScale", math.max(0.05, math.min(50, want / size)))
        local anim = spot.anim or 0
        for _, id in ipairs(type(anim) == "table" and anim or { anim }) do
            local ok, has = Try(pet, "HasAnimation", id)
            if not ok or has ~= false then anim = id; break end
        end
        Try(pet, "SetAnimation", type(anim) == "table" and STAND or anim)
        Try(pet, "SetAlpha", 1)
        L.petPosing = false
    end

    -- A hunter's pet by the fire: when there's one out and the scene has a spot measured for it.
    -- height: how tall he'd stand at the fire (a share of the painting's height), to size it by.
    local function ShowPet(L, which, spot, w, h, height)
        local pet = L.pet
        if not pet then return end
        L.petArgs = { which, spot, w, h, height }
        L.petPosing = false
        local here = spot and Measured(spot.feet) and UnitExists and UnitExists("pet")
        if not here then Try(pet, "Hide"); return end
        local set = Try(pet, "SetModelByUnit", "pet")
        if not set then Try(pet, "Hide"); return end -- (the client refused it)
        local y, z, k = T.PaintingToScene(which, spot.feet[1], spot.feet[2], w, h, L.scene)
        local _, ph = T.Fit(which, w, h)
        L.petSpot, L.petK, L.petTall = spot, k, (height or T.SCENES[which].me.height) * ph
        Try(pet, "SetDesaturation", LOOK.desat)
        Try(pet, "SetPosition", spot.depth or 0, y, z)
        Try(pet, "SetYaw", spot.yaw or math.pi)
        Try(pet, "SetRoll", 0)
        Try(pet, "SetPitch", 0)
        Try(pet, "SetScale", 1)
        Try(pet, "SetAlpha", 0)
        Try(pet, "Show")
        L.petPosing = true
    end

    -- The scene's camera, looking down the scene from in front.
    local function Camera(L)
        local scene, c = L.scene, T.CAMERA
        Try(scene, "SetCameraPosition", -c.distance, 0, c.z)
        Try(scene, "SetCameraOrientationByYawPitchRoll", 0, 0, 0)
        Try(scene, "SetCameraFieldOfView", c.fov)
        Try(scene, "SetCameraNearClip", 0.05)
        Try(scene, "SetCameraFarClip", 200)
    end

    -- The scene's light: its direction and colours (warm firelight for the frontier).
    local function Light(L, l)
        local scene = L.scene
        Try(scene, "SetLightVisible", true)
        Try(scene, "SetLightType", 0) -- Enum.ModelLightType: 0 directional, 1 point
        Try(scene, "SetLightDirection", l.dir[1], l.dir[2], l.dir[3])
        local a = l.ambientColor or { 1, 1, 1 }
        local d = l.diffuseColor or { 1, 1, 1 }
        Try(scene, "SetLightAmbientColor", l.ambient * a[1], l.ambient * a[2], l.ambient * a[3])
        Try(scene, "SetLightDiffuseColor", l.diffuse * d[1], l.diffuse * d[2], l.diffuse * d[3])
        L.light = l
    end

    -- The fire's area (clip) and the line its flames rise from (bed), from the spot measured on
    -- the painting, or none.
    local function Hearth(L, hearth, Spot, pw, ph)
        L.hearth:SetShown(hearth ~= nil)
        L.bed = nil
        if not hearth then return end
        local c = hearth.clip
        local left, top = Spot(c[1], c[2])
        L.hearth:ClearAllPoints()
        L.hearth:SetPoint("TOPLEFT", L, "CENTER", left, top)
        L.hearth:SetSize((c[3] - c[1]) * pw, (c[4] - c[2]) * ph)
        local cx, cy = Spot((c[1] + c[3]) / 2, (c[2] + c[4]) / 2)
        local x0 = Spot(hearth.bed[1], hearth.bed[3])
        local x1, by = Spot(hearth.bed[2], hearth.bed[3])
        L.bed = { x0 - cx, x1 - cx, by - cy, ph, hearth.flames ~= false, hearth.sparks or 1 }
    end

    -- Fireflies over the area measured for them (left, top, right, bottom), or none.
    local function Fireflies(L, area, Spot)
        L.fireflyArea = nil
        for _, f in ipairs(L.fireflies) do f.tex:Hide() end
        if not (area and #L.fireflies > 0) then return end
        local x0, y0 = Spot(area[1], area[2])
        local x1, y1 = Spot(area[3], area[4])
        L.fireflyArea = { x0, y1, x1 - x0, y0 - y1 }
        for _, f in ipairs(L.fireflies) do f.tex:Show() end
    end

    function T.Show(L, which)
        if not T.Available(which) then which = T.Which() end
        local S = T.SCENES[which] or T.SCENES[T.RESTED]
        L.which = which
        L.painted = T.Painted() and S.painted and S.painted.art and S.painted or nil
        T.StartRain(L, which)
        if L.painted then return T.ShowPainted(L, which) end
        T.ShowMotion(L, nil)
        L.flicker:Show()
        for _, e in ipairs(L.eyes) do e:Hide() end
        for _, f in ipairs(L.frames) do f:Hide() end
        for _, pane in ipairs(L.panes) do pane:Hide() end
        for _, sp in ipairs(L.splashes) do sp.tex:Hide(); sp.life = 0 end
        L.splashArea = nil
        local w, h = L:GetWidth(), L:GetHeight()
        local pw, ph = T.Fit(which, w, h)
        L.art:SetTexture(TEX .. S.art)
        L.art:ClearAllPoints()
        L.art:SetPoint("CENTER", L, "CENTER", 0, 0)
        L.art:SetSize(pw, ph)

        local scene = L.scene
        Camera(L)
        Light(L, S.light)

        -- the character: dressed as they are now (weapons out of sight in noir: no enchant glow
        -- in the gray), drained to the theme's palette; feet where the painting wants them
        local me = L.me
        local y, z, k = T.PaintingToScene(which, S.me.feet[1], S.me.feet[2], w, h, scene)
        L.ph, L.k = ph, k
        Try(me, "SetModelByUnit", "player", true, not Outfit(), LOOK.hideWeapons)
        Try(me, "SetDesaturation", LOOK.desat)
        Try(me, "SetPosition", 0, y, z)
        Try(me, "SetYaw", S.me.yaw or math.pi)
        Try(me, "SetRoll", S.me.roll or 0)
        Try(me, "SetPitch", 0)
        Try(me, "Show")
        -- once the model is in: measured standing (the first time), dressed, sized and posed;
        -- hidden until then so it doesn't pop
        if not L.myHeight then Try(me, "SetScale", 1) end
        Try(me, "SetAnimation", STAND)
        Try(me, "SetAlpha", 0)
        L.posing = true
        ShowPet(L, which, S.pet, w, h, S.me.height)

        -- the 2D touches, on the painting
        local function Spot(u, v) return PaintingToLayer(which, u, v, w, h) end
        local function At(tex, spot)
            tex:SetShown(spot ~= nil)
            if not spot then return end
            local x, yy = Spot(spot[1], spot[2])
            tex:ClearAllPoints(); tex:SetPoint("CENTER", L, "CENTER", x, yy)
            tex:SetSize(spot[3] * ph, spot[3] * ph)
        end
        At(L.firelight, S.fire)
        At(L.halo, S.lamp)
        for _, d in ipairs(L.rain) do d.tex:SetShown(S.rain and true or false) end
        for _, f in ipairs(L.fog) do f.tex:SetShown(S.fog and true or false) end
        Hearth(L, S.hearth, Spot, pw, ph)
        Fireflies(L, S.fireflies, Spot)
        -- the ember at the hand (and at the mouth while taking a drag); none where nobody smokes
        L.smoking = S.ember ~= nil
        L.cig:SetShown(L.smoking)
        L.ember:SetShown(L.smoking)
        local fx, fy = Spot(S.me.feet[1], S.me.feet[2])
        local tall = S.me.height * ph
        local hand = S.ember or { 0, 0 }
        L.handAt = { fx + hand[1] * tall, fy + hand[2] * tall }
        L.mouthAt = S.mouth and { fx + S.mouth[1] * tall, fy + S.mouth[2] * tall } or L.handAt
        L.cigLen = math.max(10, (LOOK.stick.length or 0.017) * ph)
        L.cig:SetSize(L.cigLen, math.max(2, (LOOK.stick.width or 0.0028) * ph))
        T.HoldCigarette(L, L.handAt)
        L.smoke:ClearAllPoints(); L.smoke:SetPoint("CENTER", L.ember, "CENTER", 0, 0)
        L.drag, L.nextDrag, L.dragging = 0, GetTime() + 4, false
        L:Show()
    end

    -- Painted into the scene: the painting, then only what moves on it (ember, smoke, eyes,
    -- weather, fire, lamp). The character's 3D model stays hidden (a pet still comes along).
    function T.ShowPainted(L, which)
        local S, P = T.SCENES[which], L.painted
        -- the video, if there is one: its own backdrop, and nothing drawn on top of it (its rain,
        -- fire, lamp, smoke and eyes are its own)
        local M = T.Motion() and P.motion or nil
        local function Drawn(key)
            if M then return nil end
            return P[key]
        end
        local w, h = L:GetWidth(), L:GetHeight()
        local pw, ph = T.Fit(which, w, h)
        L.art:SetTexture(TEX .. (M and (M.base .. "_base.blp") or P.art))
        L.art:ClearAllPoints()
        L.art:SetPoint("CENTER", L, "CENTER", 0, 0)
        L.art:SetSize(pw, ph)
        Try(L.me, "Hide")
        L.posing = false
        L.cig:Hide()
        if L.pet then
            -- the pet in its own light, from the scene's
            Light(L, S.light)
            Camera(L)
            ShowPet(L, which, P.pet or S.pet, w, h, P.height or S.me.height)
        end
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
        L.smoking = P.ember ~= nil
        local ex, ey = 0, 0
        if P.ember then ex, ey = Spot(P.ember[1], P.ember[2]) end
        L.handAt = { ex, ey }
        L.mouthAt = L.handAt
        L.ember:ClearAllPoints(); L.ember:SetPoint("CENTER", L, "CENTER", ex, ey)
        L.ember:SetShown(L.smoking and not M)
        L.smoke:ClearAllPoints(); L.smoke:SetPoint("CENTER", L.ember, "CENTER", 0, 0)
        for i, e in ipairs(L.eyes) do
            local eye = not M and P.eyes and P.eyes[i] or nil
            e:SetShown(eye ~= nil)
            if eye then
                local x, y = Spot(eye[1], eye[2])
                e:ClearAllPoints(); e:SetPoint("CENTER", L, "CENTER", x, y)
                e:SetSize(P.eyeSize * ph, P.eyeSize * ph)
            end
        end
        -- the frames of a drag, over the area around the character, hidden until they take one
        -- (none while the video plays)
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
        -- the window panes, the fire and where rain splashes
        local glass, splash = Drawn("glass"), Drawn("splash")
        for i, pane in ipairs(L.panes) do
            local r = glass and glass[i]
            pane:SetShown(r ~= nil)
            if r then
                local left, top = Spot(r[1], r[2])
                pane:ClearAllPoints()
                pane:SetPoint("TOPLEFT", L, "CENTER", left, top)
                pane:SetSize((r[3] - r[1]) * pw, (r[4] - r[2]) * ph)
            end
        end
        for _, d in ipairs(L.glass) do d.tex:SetShown(glass ~= nil) end
        Hearth(L, Drawn("hearth"), Spot, pw, ph)
        Fireflies(L, P.fireflies, Spot) -- (fireflies wink over the video too: it has none of its own)
        if splash and #L.splashes > 0 then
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
        T.ShowMotion(L, M, Spot, pw, ph)
        L:Show()
    end

    -- The pet called or dismissed while the scene shows: by the fire, or gone.
    function T.RefreshPet(L)
        if not (L and L.pet and L.petArgs and L:IsShown()) then return end
        ShowPet(L, unpack(L.petArgs))
    end

    function T.Hide(L)
        if not L then return end
        L:Hide()
        T.ShowMotion(L, nil) -- the video's textures go until the next time
        T.StopRain(L)
        if L.pet then Try(L.pet, "Hide") end
        L.petPosing = false
    end

    -- === EACH FRAME ===

    local fireCols = { { 1, 0.45, 0.1 }, { 1, 0.6, 0.2 }, { 1, 0.78, 0.35 } }

    function T.Step(L, dt, now)
        local S = T.SCENES[L.which or T.RESTED]
        -- the model has come in: measure it standing, then size and pose it
        if L.posing then
            local me = L.me
            if not me.IsLoaded or me:IsLoaded() then
                if not L.myHeight then
                    local tall = ModelSize(me)
                    if tall and tall > 0.2 then L.myHeight = tall end
                end
                Pose(L)
            end
        end
        if L.petPosing then
            local pet = L.pet
            if not pet.IsLoaded or pet:IsLoaded() then PosePet(L) end
        end
        -- the video plays, and the ambience loops on
        if L.motion then T.ApplyMotion(L, now) end
        if L.rainFile and now >= (L.rainNext or math.huge) then PlayRain(L, now) end
        -- painted, with frames: now and then the cigarette goes to the lips, is drawn on, lowered
        -- and the smoke breathed out
        local paintedDrag = L.painted and (L.nframes or 0) > 0
        if paintedDrag then
            if not L.drawing and now >= (L.nextDrag or 0) then L.drawing, L.nextDrag = 0, nil end
            if L.drawing then
                L.drawing = L.drawing + dt
                local p = DragPosition(L.drawing, L.nframes)
                if p then
                    ApplyDrag(L, p)
                    L.drag = (p >= L.nframes) and 1 or 0 -- the ember flares while it's at the lips
                else
                    ApplyDrag(L, 0)
                    L.drawing, L.drag, L.nextDrag = nil, 0, now + 9 + math.random() * 5
                    Exhale(L, LOOK.exhale)
                end
            end
        end
        -- the ember: glows, and now and then it's drawn on and a puff of smoke follows; standing,
        -- the hand goes to the mouth for that (hand to mouth, then back)
        if not paintedDrag and now >= (L.nextDrag or 0) then
            L.drag, L.nextDrag = S.me.drags and 2.2 or 1.2, now + 8 + math.random() * 5
            if S.me.drags and L.smoking and not L.posing and not L.painted then
                Try(L.me, "SetAnimation", DRAG)
                L.dragging = true
                T.HoldCigarette(L, L.mouthAt)
            end
        end
        local drawing = (L.drag or 0) > 0
        if drawing and not paintedDrag then L.drag = L.drag - dt end
        if L.dragging and not drawing then
            L.dragging = false
            Try(L.me, "SetAnimation", S.me.anim)
            T.HoldCigarette(L, L.handAt)
        end
        L.ember:SetAlpha(drawing and 1 or (0.6 + 0.15 * math.sin(now * 3)))
        L.ember:SetSize(drawing and 26 or 18, drawing and 26 or 18)
        local fx = L.smoke
        if ns.FX and fx then
            fx.acc = fx.acc + dt * ((L.drawing and not drawing) and 1 or (drawing and 9 or 3.5))
            if L.motion or not L.smoking then fx.acc = 0 end -- the video has its own smoke
            while fx.acc >= 1 do
                fx.acc = fx.acc - 1
                pcall(ns.FX.Emit, fx, { tex = "wisp", blend = "BLEND", col = LOOK.puff,
                    a = drawing and 0.65 or 0.45, x = 0, y = 4, vx = ns.FX.rand(-6, 8), vy = ns.FX.rand(24, 38),
                    wobble = math.random() * 6, life = ns.FX.rand(3.0, 4.2), s0 = 9, s1 = drawing and 80 or 56,
                    vrot = ns.FX.rand(-0.6, 0.6), fadeIn = 0.15 })
            end
            pcall(ns.FX.Step, fx, dt)
            if L.breath then pcall(ns.FX.Step, L.breath, dt) end
        end
        -- the fire flickers (on the painting, and on the character in its light), the lamp
        -- breathes, painted eyes glow (the random flickers change about 20 times a second,
        -- however fast the screen)
        local flick = now >= (L.nextFlick or 0)
        if flick then L.nextFlick = now + 0.05 end
        local fl = LOOK.firelight
        if flick and L.firelight:IsShown() then L.firelight:SetAlpha(fl.base + fl.range * math.random()) end
        if flick and L.light and L.light.flicker then
            local l, d, k = L.light, L.light.diffuseColor or { 1, 1, 1 }, 1 - L.light.flicker * math.random()
            Try(L.scene, "SetLightDiffuseColor", l.diffuse * d[1] * k, l.diffuse * d[2] * k, l.diffuse * d[3] * k)
        end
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
        -- the fire: flames lick up from the logs, sparks drift out (more, and higher, at a campfire)
        if L.hearth:IsShown() and L.bed and ns.FX then
            local b = L.bed
            local size = b[4] * 0.05
            if b[5] then
                L.flames.acc = L.flames.acc + dt * 22
                while L.flames.acc >= 1 do
                    L.flames.acc = L.flames.acc - 1
                    pcall(ns.FX.Emit, L.flames, { tex = "flame", blend = "ADD", col = ns.FX.pick(fireCols),
                        a = 0.5, x = ns.FX.rand(b[1], b[2]), y = b[3], vx = ns.FX.rand(-4, 4), vy = ns.FX.rand(0.5, 1.1) * size,
                        life = ns.FX.rand(0.45, 0.85), s0 = size * ns.FX.rand(0.7, 1.1), s1 = size * 0.2, flicker = true, fadeIn = 0.15 })
                end
            end
            local more = b[6]
            L.sparks.acc = L.sparks.acc + dt * 2.5 * more
            while L.sparks.acc >= 1 do
                L.sparks.acc = L.sparks.acc - 1
                pcall(ns.FX.Emit, L.sparks, { tex = "spark", blend = "ADD", a = 0.9,
                    x = ns.FX.rand(b[1], b[2]), y = b[3] + size * 0.4, vx = ns.FX.rand(-8, 8), vy = ns.FX.rand(1.2, 2.2) * size,
                    wobble = math.random() * 6, life = ns.FX.rand(1.0, 1.8) * (more > 1 and 1.6 or 1), s0 = 4, s1 = 1.5, fadeIn = 0.05 })
            end
            pcall(ns.FX.Step, L.flames, dt)
            pcall(ns.FX.Step, L.sparks, dt)
        end
        -- fireflies drift and wink
        local area = L.fireflyArea
        if area then
            for _, f in ipairs(L.fireflies) do
                f.vx = math.max(-0.05, math.min(0.05, f.vx + (math.random() - 0.5) * dt * 0.2))
                f.vy = math.max(-0.04, math.min(0.04, f.vy + (math.random() - 0.5) * dt * 0.2))
                f.x, f.y = f.x + f.vx * dt, f.y + f.vy * dt
                if f.x < 0 or f.x > 1 then f.vx = -f.vx; f.x = math.max(0, math.min(1, f.x)) end
                if f.y < 0 or f.y > 1 then f.vy = -f.vy; f.y = math.max(0, math.min(1, f.y)) end
                local s = math.sin(now * f.speed + f.phase)
                f.tex:SetAlpha(s > 0.55 and (s - 0.55) * 1.6 or 0)
                f.tex:ClearAllPoints()
                f.tex:SetPoint("CENTER", L, "CENTER", area[1] + f.x * area[3], area[2] + f.y * area[4])
            end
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
            local fogY = type(S.fog) == "table" and S.fog.y and S.fog.y * h or 50
            for _, f in ipairs(L.fog) do
                f.x = f.x + f.speed * dt
                if f.x > w * 0.6 then f.x = -w * 0.6 end
                f.tex:ClearAllPoints()
                f.tex:SetPoint("CENTER", L, "BOTTOM", f.x, fogY)
            end
        end
        -- an old film's flicker
        if flick then L.flicker:SetAlpha(0.02 + 0.04 * math.random()) end
    end

    return T
end
