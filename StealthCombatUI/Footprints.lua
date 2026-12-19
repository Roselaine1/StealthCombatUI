-- StealthCombatUI — Shadow footprints
-- While you're stealthed, faint glowing boot prints trail behind you, left, right, left, and
-- fade after a few seconds. Only for looks.
--
-- How they stay on the ground: each print is dropped at your place in the world (the game's
-- own position when it gives one, else worked out from your speed and facing, as in dungeons),
-- then drawn every frame where it sits on screen, through the same camera model the BRD map
-- uses (the camera behind you, looking down a little, your zoom away). Turning the camera with
-- the mouse while standing still isn't seen by addons, so prints follow your facing.
--
-- Art: Textures\footprint.tga and footprint_glow.tga, drawn by tools/art/footprint.py.

local _, ns = ...
ns.Define("Footprints", function() -- runs only while this module is on (see Core.lua, MODULES)

local F = {}
ns.Footprints = F

local cos, sin, tan, rad, atan2, sqrt = math.cos, math.sin, math.tan, math.rad, math.atan2 or math.atan, math.sqrt
local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local STRIDE = 0.8        -- yards walked between one print and the next
local SIDE = 0.17         -- yards each foot sits off your centre line
local LENGTH = 0.5        -- a print's length on the ground, in yards
local EYE = 1.6           -- the camera looks at about this height above your feet
local PITCH = rad(20)     -- and down at about this angle (the game's usual)
local FOV_SHARE = 0.3     -- as in BRDLocate.lua: half the screen's height spans this share of cameraFov
local MAX = 40
local FADE_IN = 0.25

F.COLOURS = {
    { key = "shadow",   label = "Shadow violet", rgb = { 0.62, 0.48, 1.0 } },
    { key = "moon",     label = "Moonlight",     rgb = { 0.70, 0.85, 1.0 } },
    { key = "fel",      label = "Fel green",     rgb = { 0.45, 1.0, 0.45 } },
    { key = "ember",    label = "Ember",         rgb = { 1.0, 0.55, 0.25 } },
    { key = "class",    label = "Class colour" },
}

local function Known(v)
    if ns.IsSecret and ns.IsSecret(v) then return nil end
    return v
end

local function Colour()
    local want = ns.db.footprints.colour
    for _, c in ipairs(F.COLOURS) do
        if c.key == want then
            if c.rgb then return c.rgb[1], c.rgb[2], c.rgb[3], c.label end
            local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[ns.CLASS or ""]
            if cc then return cc.r, cc.g, cc.b, c.label end
        end
    end
    local d = F.COLOURS[1]
    return d.rgb[1], d.rgb[2], d.rgb[3], d.label
end
function F.ColourName() return select(4, Colour()) end

-- === WHERE YOU ARE ==============================================================
-- world x (north), y (west), z (up); the game's own position outdoors, else walked from your
-- speed and facing (dungeons hide your position from addons).

local est = { x = 0, y = 0, z = 0 }
local lastGame

local function Facing()
    if not GetPlayerFacing then return nil end
    local ok, a = pcall(GetPlayerFacing)
    a = ok and Known(a)
    return type(a) == "number" and a or nil
end

local function Speed()
    if not GetUnitSpeed then return 0 end
    local ok, v = pcall(GetUnitSpeed, "player")
    v = ok and Known(v)
    return type(v) == "number" and v or 0
end

local function Where(dt, facing, speed)
    if UnitPosition then
        local ok, x, y, z = pcall(UnitPosition, "player")
        if ok and type(Known(x)) == "number" and type(Known(y)) == "number" then
            lastGame = true
            est.x, est.y, est.z = x, y, type(Known(z)) == "number" and z or 0
            return est.x, est.y, est.z
        end
    end
    if lastGame then lastGame = false end
    if facing and speed > 0 then
        est.x = est.x + cos(facing) * speed * dt
        est.y = est.y + sin(facing) * speed * dt
    end
    return est.x, est.y, est.z
end

-- === THE CAMERA =================================================================
-- Where ground point (x, y, z) sits on screen, in units from the middle, and how many screen
-- units a yard there is; nil when it's behind the camera.

local function Focal(H)
    local fov
    if C_CVar and C_CVar.GetCVar then fov = tonumber(C_CVar.GetCVar("cameraFov")) end
    fov = fov or (GetCVar and tonumber(GetCVar("cameraFov"))) or 90
    if fov < 30 or fov > 150 then fov = 90 end
    return (H / 2) / tan(rad(FOV_SHARE * fov))
end

local cam = {}
local function SetCamera(px, py, pz, facing)
    local zoom = GetCameraZoom and Known(GetCameraZoom())
    zoom = type(zoom) == "number" and zoom > 0.5 and zoom or 8
    local cp, sp = cos(PITCH), sin(PITCH)
    cam.x = px - zoom * cp * cos(facing)
    cam.y = py - zoom * cp * sin(facing)
    cam.z = pz + EYE + zoom * sp
    cam.cy, cam.sy, cam.cp, cam.sp = cos(facing), sin(facing), cos(-PITCH), sin(-PITCH)
end

function F.Project(x, y, z, Fl)
    local dx, dy, dz = x - cam.x, y - cam.y, z - cam.z
    local ahead = dx * cam.cp * cam.cy + dy * cam.cp * cam.sy + dz * cam.sp
    if ahead <= 0.5 then return nil end
    local right = dx * cam.sy - dy * cam.cy
    local up = -dx * cam.sp * cam.cy - dy * cam.sp * cam.sy + dz * cam.cp
    return Fl * right / ahead, Fl * up / ahead, Fl / ahead
end

-- === THE PRINTS ==================================================================

local layer = CreateFrame("Frame", "SCUI_Footprints", WorldFrame)
layer:SetAllPoints(WorldFrame)
layer:SetFrameStrata("BACKGROUND")
layer:SetFrameLevel(1)
layer:Hide()

local pool, live = {}, {}
local function NewPrint()
    local p = table.remove(pool)
    if p then return p end
    p = {}
    p.glow = layer:CreateTexture(nil, "BACKGROUND")
    p.glow:SetTexture(TEX .. "footprint_glow")
    p.glow:SetBlendMode("ADD")
    p.tex = layer:CreateTexture(nil, "ARTWORK")
    p.tex:SetTexture(TEX .. "footprint")
    p.tex:SetBlendMode("ADD")
    return p
end

local function Release(p)
    p.tex:Hide()
    p.glow:Hide()
    pool[#pool + 1] = p
end

local leftNext, travelled = true, 0
local testUntil = 0

local function Drop(x, y, z, facing)
    if #live >= MAX then Release(table.remove(live, 1)) end
    local p = NewPrint()
    local side = leftNext and SIDE or -SIDE -- your left is facing turned a quarter toward west (+y)
    p.x = x - sin(facing) * side
    p.y = y + cos(facing) * side
    p.z = z
    p.face = facing
    p.left = leftNext
    p.born = GetTime()
    local mirror = not leftNext
    p.tex:SetTexCoord(mirror and 1 or 0, mirror and 0 or 1, 0, 1)
    p.glow:SetTexCoord(mirror and 1 or 0, mirror and 0 or 1, 0, 1)
    leftNext = not leftNext
    live[#live + 1] = p
end

local function Draw(p, now, Fl, cx, cy, life, strength, r, g, b)
    local age = now - p.born
    if age >= life then return false end
    local fade = math.min(1, age / FADE_IN) * (1 - (age / life) ^ 2)
    local half = LENGTH / 2
    local hx, hy = cos(p.face) * half, sin(p.face) * half
    local tx, ty, scale = F.Project(p.x + hx, p.y + hy, p.z, Fl)  -- the toe
    local bx, by = F.Project(p.x - hx, p.y - hy, p.z, Fl)          -- the heel
    if not (tx and bx) then p.tex:Hide() p.glow:Hide() return true end
    local len = sqrt((tx - bx) ^ 2 + (ty - by) ^ 2)
    local width = LENGTH * 0.5 * scale
    if len < 2 or width < 1 then p.tex:Hide() p.glow:Hide() return true end
    local mx, my = (tx + bx) / 2, (ty + by) / 2
    local angle = atan2(ty - by, tx - bx) - math.pi / 2
    p.tex:ClearAllPoints()
    p.tex:SetPoint("CENTER", layer, "CENTER", cx + mx, cy + my)
    p.tex:SetSize(width, math.max(len, width * 1.2))
    p.tex:SetRotation(angle)
    p.tex:SetVertexColor(r, g, b, strength * fade)
    p.tex:Show()
    p.glow:ClearAllPoints()
    p.glow:SetPoint("CENTER", p.tex, "CENTER")
    p.glow:SetSize(width * 1.6, math.max(len, width * 1.2) * 1.3)
    p.glow:SetRotation(angle)
    p.glow:SetVertexColor(r, g, b, strength * fade * 0.6)
    p.glow:SetShown(ns.db.footprints.glow)
    return true
end

local function Stealthed()
    if not IsStealthed then return false end
    local ok, v = pcall(IsStealthed)
    return ok and Known(v) and true or false
end

local function Update(_, dt)
    local now = GetTime()
    local walking = Stealthed() or now < testUntil
    local facing = Facing()
    local speed = Speed()
    if not facing then
        for i = #live, 1, -1 do Release(table.remove(live, i)) end
        if not walking then layer:Hide() end
        return
    end
    local x, y, z = Where(dt, facing, speed)
    if walking and speed > 0 then
        travelled = travelled + speed * dt
        if travelled >= STRIDE then
            travelled = travelled - STRIDE
            Drop(x, y, z, facing)
        end
    end
    local H = WorldFrame:GetHeight() or 0
    if H <= 0 then return end
    SetCamera(x, y, z, facing)
    local Fl = Focal(H)
    local db = ns.db.footprints
    local r, g, b = Colour()
    for i = #live, 1, -1 do
        local p = live[i]
        if not Draw(p, now, Fl, 0, 0, db.life, db.strength, r, g, b) then Release(table.remove(live, i)) end
    end
    if not walking and #live == 0 then layer:Hide() end
end
layer:SetScript("OnUpdate", Update)

local function Wake()
    if Stealthed() or GetTime() < testUntil then
        travelled = STRIDE * 0.5
        layer:Show()
    end
end
ns.On("UPDATE_STEALTH", Wake)
ns.On("PLAYER_ENTERING_WORLD", function()
    for i = #live, 1, -1 do Release(table.remove(live, i)) end
    Wake()
end)

-- Prints without stealth for a little while, to see them (the settings' button).
function F.Test(seconds)
    testUntil = GetTime() + (seconds or 20)
    layer:Show()
end

function F.NextColour()
    local at = 1
    for i, c in ipairs(F.COLOURS) do if c.key == ns.db.footprints.colour then at = i end end
    ns.db.footprints.colour = F.COLOURS[at % #F.COLOURS + 1].key
end

function F.Prints() return live end -- (for the tests)

ns.Command("footprints", function(rest)
    local sub = string.lower(strtrim(rest or ""))
    if sub == "test" then
        F.Test(20)
        ns.Print("Shadow footprints: walk around for 20 seconds to see them.")
    elseif sub == "colour" or sub == "color" then
        F.NextColour()
        ns.Print("Shadow footprints: " .. F.ColourName() .. ".")
    else
        ns.Help("  |cffffd100/stealthui footprints test|r — prints for 20 seconds without stealth")
        ns.Help("  |cffffd100/stealthui footprints colour|r — the next colour")
    end
end, "glowing footprints behind you in stealth", 60)

end)
