-- BRDLocate: where you are in Blackrock Depths, and which way you face.
--
-- The game hides your position and facing from addons in BRD, but it still draws its navigation
-- marker on screen for a tracked flight point. Where that marker lands is the direction the camera
-- sees that flight point in. Read a few flight points one after another while you and the camera
-- stand still, and only one camera spot and direction fits all of them: that's where you are.
--
-- How it runs: every second or two, while you stand still with the BRD route map open, it tracks
-- each flight point for a couple of frames, reads the marker, then gives your tracked quest or pin
-- back. Flight point positions come from the game (C_TaxiMap) at run time.
--
-- The idea of reading the navigation marker comes from DungeonNav (Dungeon Maps Navigation, by
-- smitrovic). This is our own implementation; none of DungeonNav's code or data is in it.
local _, ns = ...

local L = {}
ns.BRDLocate = L

local cos, sin, tan, rad, sqrt, abs, floor = math.cos, math.sin, math.tan, math.rad, math.sqrt, math.abs, math.floor
local EK = 1415                 -- Eastern Kingdoms (the continent BRD's flight points are on)
local FOV_SHARE = 0.3           -- half the screen's height spans this share of cameraFov (degrees)
local WAIT_FRAMES = 2           -- frames for the marker to move after switching what's tracked
local MOST = 12                 -- flight points read per round
local STILL = 2                 -- the first one read again at the end: within this many units, nothing moved
local GOOD = 4                  -- a fit this close (screen units) is a fix
local Z_GUESS = 60              -- flight point heights aren't given; most sit about this high
local BOX = { 150, 1600, -700, 500 } -- BRD in world x (north) and y (west): a fix outside it is wrong

local function Known(v)
    if ns.IsSecret and ns.IsSecret(v) then return nil end
    return v
end

L.active = false   -- set by the route map: on while it's shown
L.guess = nil      -- somewhere near you (the route's current stop), to start the fit from

-- === FLIGHT POINTS =============================================================
local anchors
function L.SetAnchors(list) anchors = list end

function L.Anchors()
    if anchors then return anchors end
    local list = {}
    local T, M = C_TaxiMap, C_Map
    if T and T.GetTaxiNodesForMap and M and M.GetWorldPosFromMapPos then
        local ok, nodes = pcall(T.GetTaxiNodesForMap, EK)
        if ok and type(nodes) == "table" then
            for _, n in ipairs(nodes) do
                local ok2, _, w = pcall(M.GetWorldPosFromMapPos, EK, n.position)
                if ok2 and type(w) == "table" then
                    local x, y = w.x, w.y
                    if w.GetXY then x, y = w:GetXY() end
                    x, y = Known(x), Known(y)
                    if type(x) == "number" and type(y) == "number" and n.nodeID then
                        list[#list + 1] = { id = n.nodeID, x = x, y = y, z = Z_GUESS }
                    end
                end
            end
        end
    end
    if #list > 0 then anchors = list end
    return list
end

-- === THE CAMERA ================================================================
-- yaw 0 looks north (+x) and turns toward west (+y), like the game's facing; pitch up is positive.
-- Returns where point a sits on screen, in units from the middle (right and up positive), or nil
-- when it's behind the camera.
function L.Project(p, a, F)
    local cy, sy, cp, sp = cos(p.yaw), sin(p.yaw), cos(p.pitch), sin(p.pitch)
    local dx, dy, dz = a.x - p.x, a.y - p.y, a.z - p.z
    local ahead = dx * cp * cy + dy * cp * sy + dz * sp
    if ahead <= 1 then return nil end
    local right = dx * sy - dy * cy
    local up = -dx * sp * cy - dy * sp * sy + dz * cp
    return F * right / ahead, F * up / ahead
end

local KEYS = { "x", "y", "z", "yaw", "pitch" }
local STEP = { 0.5, 0.5, 0.5, 1e-4, 1e-4 }

local function Residuals(p, readings, guess, F)
    local r = {}
    for _, rd in ipairs(readings) do
        local sx, sy = L.Project(p, rd.a, F)
        if sx then
            r[#r + 1] = rd.sx - sx
            r[#r + 1] = (rd.sy - sy) * 0.5 -- heights are guessed: up/down counts for less
        else
            r[#r + 1], r[#r + 1] = 1000, 1000
        end
    end
    r[#r + 1] = (p.z - (guess.z or p.z)) * 0.01 -- keep the height near the floor's
    return r
end

local function Score(r, n)
    local s = 0
    for i = 1, n do s = s + r[i] * r[i] end
    return s
end

-- Solve A d = b (5 by 5), by elimination.
local function SolveLinear(A, b)
    local n = #b
    for c = 1, n do
        local best = c
        for r = c + 1, n do if abs(A[r][c]) > abs(A[best][c]) then best = r end end
        if abs(A[best][c]) < 1e-12 then return nil end
        A[c], A[best] = A[best], A[c]
        b[c], b[best] = b[best], b[c]
        for r = c + 1, n do
            local k = A[r][c] / A[c][c]
            for j = c, n do A[r][j] = A[r][j] - k * A[c][j] end
            b[r] = b[r] - k * b[c]
        end
    end
    local x = {}
    for r = n, 1, -1 do
        local s = b[r]
        for j = r + 1, n do s = s - A[r][j] * x[j] end
        x[r] = s / A[r][r]
    end
    return x
end

local function Refine(p, readings, guess, F, rounds)
    local nR = #readings * 2
    local r = Residuals(p, readings, guess, F)
    local cost = Score(r, #r)
    local lambda = 1e-3
    for _ = 1, rounds do
        local J = {}
        for k = 1, 5 do
            local q = { x = p.x, y = p.y, z = p.z, yaw = p.yaw, pitch = p.pitch }
            q[KEYS[k]] = q[KEYS[k]] + STEP[k]
            local r2 = Residuals(q, readings, guess, F)
            local col = {}
            for i = 1, #r do col[i] = (r2[i] - r[i]) / STEP[k] end
            J[k] = col
        end
        local A, g = {}, {}
        for a = 1, 5 do
            A[a] = {}
            for b = 1, 5 do
                local s = 0
                for i = 1, #r do s = s + J[a][i] * J[b][i] end
                A[a][b] = s
            end
            local s = 0
            for i = 1, #r do s = s + J[a][i] * r[i] end
            g[a] = -s
        end
        local improved = false
        for _ = 1, 6 do
            local M = {}
            for a = 1, 5 do
                M[a] = {}
                for b = 1, 5 do M[a][b] = A[a][b] + (a == b and lambda * (A[a][a] + 1e-9) or 0) end
            end
            local d = SolveLinear(M, { g[1], g[2], g[3], g[4], g[5] })
            if not d then break end
            local q = { x = p.x + d[1], y = p.y + d[2], z = p.z + d[3], yaw = p.yaw + d[4], pitch = p.pitch + d[5] }
            if q.pitch > 1.5 then q.pitch = 1.5 elseif q.pitch < -1.5 then q.pitch = -1.5 end
            local r2 = Residuals(q, readings, guess, F)
            local c2 = Score(r2, #r2)
            if c2 < cost then
                p, r, cost, improved = q, r2, c2, true
                lambda = math.max(1e-7, lambda / 4)
                break
            end
            lambda = lambda * 8
        end
        if not improved then break end
    end
    return p, sqrt(Score(r, nR) / math.max(1, nR)), cost
end

-- Where the camera is and where it looks, from sightings { a = flight point, sx, sy }.
function L.Solve(readings, guess, F)
    if #readings < 3 then return nil end
    guess = guess or { x = 700, y = -100, z = -50 }
    local starts = {}
    for i = 0, 15 do
        for _, pitch in ipairs({ -0.4, 0, 0.3 }) do
            local p = { x = guess.x, y = guess.y, z = guess.z or -50, yaw = i * math.pi / 8, pitch = pitch }
            local r = Residuals(p, readings, guess, F)
            starts[#starts + 1] = { p = p, cost = Score(r, #r) }
        end
    end
    table.sort(starts, function(a, b) return a.cost < b.cost end)
    local best, bestRms, bestCost
    for i = 1, math.min(6, #starts) do
        local p, rms, cost = Refine(starts[i].p, readings, guess, F, 40)
        if not bestCost or cost < bestCost then best, bestRms, bestCost = p, rms, cost end
    end
    best.yaw = (best.yaw + math.pi) % (2 * math.pi) - math.pi
    return best, bestRms
end

-- === READING THE MARKER ========================================================
local function Focal()
    local H = Known(WorldFrame and WorldFrame:GetHeight())
    if type(H) ~= "number" or H <= 0 then return nil end
    local fov
    if C_CVar and C_CVar.GetCVar then fov = tonumber(C_CVar.GetCVar("cameraFov")) end
    fov = fov or (GetCVar and tonumber(GetCVar("cameraFov"))) or 90
    return (H / 2) / tan(rad(FOV_SHARE * fov))
end

-- The marker's spot on screen, from the middle: sx, sy; or nil and why ("none", "edge", "hidden").
local function Read()
    local N = C_Navigation
    local nf = N and N.GetFrame and N.GetFrame()
    if not nf then return nil, "none" end
    if nf.IsAnchoringRestricted and nf:IsAnchoringRestricted() then return nil, "hidden" end
    if N.HasValidScreenPosition and not N.HasValidScreenPosition() then return nil, "none" end
    if N.WasClampedToScreen and N.WasClampedToScreen() then return nil, "edge" end
    local ok, x, y = pcall(nf.GetCenter, nf)
    x, y = ok and Known(x), ok and Known(y)
    if type(x) ~= "number" or type(y) ~= "number" then return nil, "hidden" end
    local s = (nf.GetEffectiveScale and nf:GetEffectiveScale() or 1) / (WorldFrame:GetEffectiveScale() or 1)
    return x * s - WorldFrame:GetWidth() / 2, y * s - WorldFrame:GetHeight() / 2
end

local function PinKind()
    local E = Enum and Enum.SuperTrackingMapPinType
    return E and E.TaxiNode or 2
end

-- What you were tracking is kept in your saved variables while it reads, so a /reload in the middle
-- of a read still gives it back (at the next login screen-in).
local function Remember()
    local S, r = C_SuperTrack, {}
    if S.GetSuperTrackedQuestID then r.quest = Known(S.GetSuperTrackedQuestID()) end
    if S.GetSuperTrackedMapPin then
        local k, i = S.GetSuperTrackedMapPin()
        r.kind, r.id = Known(k), Known(i)
    end
    if ns.charDB then ns.charDB.brdLocateSaved = r end
    return r
end

local function Restore(r)
    local S = C_SuperTrack
    if not S then return end
    if r.kind and r.id then pcall(S.SetSuperTrackedMapPin, r.kind, r.id)
    elseif S.ClearSuperTrackedMapPin then pcall(S.ClearSuperTrackedMapPin) end
    if r.quest and r.quest ~= 0 and S.SetSuperTrackedQuestID then pcall(S.SetSuperTrackedQuestID, r.quest) end
    if ns.charDB then ns.charDB.brdLocateSaved = nil end
end

if ns.On then
    ns.On("PLAYER_ENTERING_WORLD", function()
        local r = ns.charDB and ns.charDB.brdLocateSaved
        if r then Restore(r) end
    end)
end

-- The marker is hidden while it reads, so it doesn't flick between flight points on your screen.
local function HideMarker(round)
    local nf = C_Navigation and C_Navigation.GetFrame and C_Navigation.GetFrame()
    if nf and nf.SetAlpha and not round.marker then
        local a = nf.GetAlpha and nf:GetAlpha()
        round.marker, round.markerAlpha = nf, (type(a) == "number" and a > 0) and a or 1
        pcall(nf.SetAlpha, nf, 0)
    end
end
local function ShowMarker(round)
    if round and round.marker then pcall(round.marker.SetAlpha, round.marker, round.markerAlpha or 1) round.marker = nil end
end

-- === THE ROUND =================================================================
local fix, status, round, nextAt, pending = nil, "idle", nil, 0, nil
L.rounds = 0
local JUMP = 25    -- yards a fix may move from the last without a second read agreeing (plus walking)

function L.Fix()
    if not fix then return nil end
    return fix.x, fix.y, fix.face, GetTime() - fix.t, fix.z
end
function L.Status() return status end
function L.Busy() return round ~= nil end
local function EndRound()
    if not round then return end
    ShowMarker(round)
    Restore(round.saved)
    round = nil
end
function L.Reset() fix, status, nextAt, pending = nil, "idle", 0, nil EndRound() end
-- (a /reload: the read just stops, nothing restored; the saved copy brings it back at login)
function L.Abandon() round = nil end

local function CanRun()
    if InCombatLockdown and InCombatLockdown() then return false, "fight" end
    if IsPlayerMoving and IsPlayerMoving() then return false, "moving" end
    if WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown() then return false, "map" end
    if not (C_SuperTrack and C_SuperTrack.SetSuperTrackedMapPin and C_Navigation and WorldFrame) then return false, "unsupported" end
    return true
end

-- The flight points worth reading: with a fix, the ones in view; without, the nearest first.
local function Pick(list)
    local F = Focal()
    local out = {}
    if fix and F then
        local p = { x = fix.cx, y = fix.cy, z = fix.cz, yaw = fix.face, pitch = fix.pitch }
        for _, a in ipairs(list) do
            local sx, sy = L.Project(p, a, F)
            if sx and abs(sx) < WorldFrame:GetWidth() * 0.6 and abs(sy) < WorldFrame:GetHeight() * 0.6 then out[#out + 1] = a end
        end
    end
    if #out < 3 then
        out = {}
        local g = L.guess or { x = 700, y = -100 }
        for _, a in ipairs(list) do out[#out + 1] = a end
        table.sort(out, function(a, b)
            return (a.x - g.x) ^ 2 + (a.y - g.y) ^ 2 < (b.x - g.x) ^ 2 + (b.y - g.y) ^ 2
        end)
    end
    while #out > MOST do table.remove(out) end
    return out
end

local function Finish()
    local rd = round
    EndRound()
    L.rounds = L.rounds + 1
    nextAt = GetTime() + 1
    if not rd.sawMarker then status = "nomarker" return end
    local first, again = rd.readings[1], rd.again
    if first and again and (abs(first.sx - again.sx) > STILL or abs(first.sy - again.sy) > STILL) then
        status = "still"
        nextAt = GetTime() + 0.3
        return
    end
    if #rd.readings < 3 then status = "look" return end
    local F = Focal()
    local p, rms = L.Solve(rd.readings, L.guess, F)
    if not p or rms > GOOD then
        local z = GetCameraZoom and Known(GetCameraZoom()) or 0
        status = (z > 12) and "zoom" or "unsure"
        return
    end
    -- you stand where the camera looks at, its zoom away
    local zoom = (GetCameraZoom and Known(GetCameraZoom())) or 0
    local px = p.x + zoom * cos(p.pitch) * cos(p.yaw)
    local py = p.y + zoom * cos(p.pitch) * sin(p.yaw)
    if px < BOX[1] or px > BOX[2] or py < BOX[3] or py > BOX[4] then status = "unsure" return end
    local new = { x = px, y = py, z = p.z + zoom * sin(p.pitch), face = p.yaw, pitch = p.pitch,
        cx = p.x, cy = p.y, cz = p.z, t = GetTime(), rms = rms }
    -- far from the last fix, sooner than you could walk there: wait for the next read to agree
    if fix then
        local moved = sqrt((new.x - fix.x) ^ 2 + (new.y - fix.y) ^ 2)
        local could = JUMP + 8 * (GetTime() - fix.t)
        if moved > could then
            if pending and sqrt((new.x - pending.x) ^ 2 + (new.y - pending.y) ^ 2) < 8 then
                pending = nil
            else
                pending = new
                status = "unsure"
                nextAt = GetTime() + 0.3
                return
            end
        end
    end
    pending = nil
    fix = new
    status = "found"
    nextAt = GetTime() + 1.5
end

function L.Tick()
    if not L.active then
        EndRound()
        return
    end
    if round then
        local okRun, why = CanRun()
        if not okRun then
            EndRound()
            status = why
            nextAt = GetTime() + 0.5
            return
        end
        round.wait = round.wait - 1
        if round.wait > 0 then return end
        local a = round.list[round.i]
        local sx, sy = Read()
        if sx then
            round.sawMarker = true
            if round.i > #round.list - 1 and round.checking then
                round.again = { sx = sx, sy = sy }
            else
                round.readings[#round.readings + 1] = { a = a, sx = sx, sy = sy }
            end
        elseif sy ~= "none" then
            round.sawMarker = true
        end
        round.i = round.i + 1
        if round.i > #round.list then Finish() return end
        pcall(C_SuperTrack.SetSuperTrackedMapPin, PinKind(), round.list[round.i].id)
        HideMarker(round)
        round.wait = WAIT_FRAMES
        return
    end
    if GetTime() < nextAt then return end
    local okRun, why = CanRun()
    if not okRun then status = why nextAt = GetTime() + 0.5 return end
    local list = Pick(L.Anchors())
    if #list == 0 then status = "unsupported" nextAt = GetTime() + 5 return end
    -- read them all, then the first again: if it moved, you or the camera moved
    local seq = {}
    for i, a in ipairs(list) do seq[i] = a end
    seq[#seq + 1] = list[1]
    round = { list = seq, i = 1, wait = WAIT_FRAMES, readings = {}, saved = Remember(), checking = true }
    pcall(C_SuperTrack.SetSuperTrackedMapPin, PinKind(), seq[1].id)
    HideMarker(round)
end

-- What to tell you while there's no fix.
L.SAY = {
    moving = "Stand still a moment to find your spot.",
    still = "Hold the camera still a moment to find your spot.",
    look = "Turn the camera around slowly to find your spot.",
    unsure = "Finding your spot: turn the camera a little.",
    zoom = "Finding your spot: zoom the camera in closer (walls push it in and throw the reading off).",
    nomarker = "The game shows no flight-point marker in here, so your spot can't be found.",
    fight = "",
    map = "",
    unsupported = "",
    idle = "",
}
