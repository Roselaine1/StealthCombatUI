-- BRDLocate: where you are in Blackrock Depths, and which way you face.
--
-- The game hides your position and facing from addons in BRD, but it still draws its navigation
-- marker on screen for whatever you track. Where that marker lands is the direction the camera sees
-- that spot in. Read a few known spots one after another while you and the camera stand still, and
-- only one camera spot and direction fits all of them: that's where you are.
--
-- Two kinds of known spot ("anchors"), tried in this order, the first that works being used:
--   1. a map pin (user waypoint) put on BRD's own map at a known spot of the route: same map as you;
--   2. flight points on the Eastern Kingdoms map (another map: Blizzard's December 2026 client patch
--      is said to stop this one inside instances).
-- A kind that shows no marker twice is set aside and tried again a minute later. When neither works,
-- the route window falls back to the room you're in (BRDRooms.lua).
--
-- How it runs: every second or two, while you stand still with the BRD route map open, it tracks
-- each anchor for a couple of frames, reads the marker (and the distance, where the game gives it),
-- then gives back what you were tracking: your quest, pin or map waypoint, exactly as it was.
--
-- The idea of reading the navigation marker comes from DungeonNav (Dungeon Maps Navigation, by
-- smitrovic). This is our own implementation; none of DungeonNav's code or data is in it.
local _, ns = ...

local L = {}
ns.BRDLocate = L

local cos, sin, tan, rad, sqrt, abs = math.cos, math.sin, math.tan, math.rad, math.sqrt, math.abs
local EK = 1415                 -- Eastern Kingdoms (the continent BRD's flight points are on)
local FOV_SHARE = 0.3           -- half the screen's height spans this share of cameraFov (degrees)
local WAIT_FRAMES = 2           -- frames for the marker to move after switching what's tracked
local MOST = 12                 -- anchors read per round
local STILL = 2                 -- the first one read again at the end: within this many units, nothing moved
local GOOD = 4                  -- a fit this close (screen units) is a fix
local Z_GUESS = 60              -- flight point heights aren't given; most sit about this high
local BOX = { 150, 1600, -700, 500 } -- BRD in world x (north) and y (west): a fix outside it is wrong
local BRD = 230                 -- BRD's instance map (world positions are on it)
local FAILS = 2                 -- rounds in a row with no marker at all: that kind of anchor is set aside
local RETRY = 60                -- seconds before a kind set aside is tried again (no marker: blocked)
local RETRY_SOFT = 15           -- ...when it was set aside for no spot (facing away, a bad fit)

local function Known(v)
    if ns.IsSecret and ns.IsSecret(v) then return nil end
    return v
end
local function Num(v) v = Known(v) return type(v) == "number" and v or nil end
local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return ns.Hidden.Call(fn, ...)
end

L.active = false   -- set by the route map: on while it's shown
L.paused = false   -- set by the game check (BRDCheck.lua) while it runs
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

-- === PINS ON BRD'S OWN MAP =====================================================
-- The map you're on, as the game names it (nil when it has none or hides it). WoW: Forever's files
-- (builds 1.60.1.71427 and .71542) have no map of BRD at all, so this is expected to be nil there.
function L.HereMap()
    local M = C_Map
    return M and Num(Call(M.GetBestMapForUnit, "player")) or nil
end

-- Whether a pin can go on that map, and the game has what's needed to put one there and track it.
function L.CanPin(map)
    local M, S = C_Map, C_SuperTrack
    if not (map and M and M.SetUserWaypoint and M.CanSetUserWaypointOnMap and S and S.SetSuperTrackedUserWaypoint
        and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
    return Known(Call(M.CanSetUserWaypointOnMap, map)) == true
end

-- A world spot in BRD as a spot on that map (0..1 across), or nil.
function L.MapPos(map, x, y)
    local M = C_Map
    if not (M and M.GetMapPosFromWorldPos and CreateVector2D) then return nil end
    local _, pos = Call(M.GetMapPosFromWorldPos, BRD, CreateVector2D(x, y), map)
    if type(pos) ~= "table" then return nil end
    local mx, my = pos.x, pos.y
    if pos.GetXY then mx, my = Call(pos.GetXY, pos) end
    mx, my = Num(mx), Num(my)
    if mx and my and mx >= 0 and mx <= 1 and my >= 0 and my <= 1 then return mx, my end
end

-- Pins at the route's stops (every route, each spot once), on the map you're on.
local pinsFor, pins = nil, nil
function L.SetPins(list) pins, pinsFor = list, list and "set" or nil end
function L.Pins(map)
    if pinsFor == "set" then return pins end
    if pinsFor == map and pins then return pins end
    local list, seen = {}, {}
    local R = ns.BRD_ROUTES or {}
    for _, key in ipairs(R.order or {}) do
        for _, step in ipairs((R[key] or {}).steps or {}) do
            for _, st in ipairs(step.stops) do
                local k = math.floor(st[1] / 5) .. ":" .. math.floor(st[2] / 5)
                if not seen[k] then
                    seen[k] = true
                    local mx, my = L.MapPos(map, st[1], st[2])
                    if mx then list[#list + 1] = { pin = true, map = map, mx = mx, my = my, x = st[1], y = st[2], z = st[3] } end
                end
            end
        end
    end
    pins, pinsFor = list, map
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
            r[#r + 1] = 1000 -- (two lines: "r[#r+1], r[#r+1] = ..." would fill one slot)
            r[#r + 1] = 1000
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
-- A yes/no from the game: true, false, "hidden" (a secret, or it errored), or nil (no such function).
local function Flag(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok or ns.IsSecret(v) then return "hidden" end
    return v == true
end

local function Read()
    local N = C_Navigation
    local okF, nf = pcall(N and N.GetFrame or function() end)
    if not okF or not nf or ns.IsSecret(nf) then return nil, "none" end
    local restricted = Flag(nf.IsAnchoringRestricted, nf)
    if restricted == true or restricted == "hidden" then return nil, "hidden" end
    local valid = Flag(N.HasValidScreenPosition)
    if valid == "hidden" then return nil, "hidden" end
    if valid == false then return nil, "none" end
    local clamped = Flag(N.WasClampedToScreen)
    if clamped == "hidden" then return nil, "hidden" end
    if clamped == true then return nil, "edge" end
    local ok, x, y = pcall(nf.GetCenter, nf)
    x, y = ok and Known(x), ok and Known(y)
    if type(x) ~= "number" or type(y) ~= "number" then return nil, "hidden" end
    local s = (nf.GetEffectiveScale and nf:GetEffectiveScale() or 1) / (WorldFrame:GetEffectiveScale() or 1)
    return x * s - WorldFrame:GetWidth() / 2, y * s - WorldFrame:GetHeight() / 2
end

-- Yards to what's tracked, where the game says (nil when it doesn't, or hides it).
local function Distance()
    local N = C_Navigation
    return N and Num(Call(N.GetDistance)) or nil
end

local function PinKind()
    local E = Enum and Enum.SuperTrackingMapPinType
    return E and E.TaxiNode or 2
end

-- === WHAT YOU WERE TRACKING ====================================================
-- Kept in your saved variables while a read runs, so a /reload in the middle still gives it back
-- (at the next login screen-in). key: where in your character's saved variables.
-- Your own map pin (user waypoint) is kept too: a read that puts its own pins puts yours back after,
-- or takes its own away when you had none. If yours can't be read, pins aren't used at all.
local function PinSpot(p)
    if type(p) ~= "table" then return nil end
    local pos = p.position
    local mx, my = pos and pos.x, pos and pos.y
    if type(pos) == "table" and pos.GetXY then mx, my = Call(pos.GetXY, pos) end
    local map, x, y = Num(p.uiMapID), Num(mx), Num(my)
    if map and x and y then return { map = map, x = x, y = y } end
    return false
end

function L.Remember(key)
    local S, M, r = C_SuperTrack, C_Map, {}
    if S then
        if S.GetSuperTrackedQuestID then r.quest = Num(Call(S.GetSuperTrackedQuestID)) end
        if S.GetSuperTrackedMapPin then
            local k, i = Call(S.GetSuperTrackedMapPin)
            r.kind, r.id = Known(k), Known(i)
        end
        if S.IsSuperTrackingUserWaypoint then r.trackingPin = Known(Call(S.IsSuperTrackingUserWaypoint)) == true end
    end
    if M and M.GetUserWaypoint then
        local ok, p = pcall(M.GetUserWaypoint)
        if not ok or (p ~= nil and ns.IsSecret(p)) then
            r.pinUnknown = true
        elseif p ~= nil then
            local spot = PinSpot(p)
            if spot then r.pin = spot else r.pinUnknown = true end
        end
    end
    if ns.charDB then ns.charDB[key or "brdLocateSaved"] = r end
    return r
end

function L.Restore(r, key)
    local S, M = C_SuperTrack, C_Map
    -- 1. let go of what the read tracked (a clear may clear whatever is tracked, so it comes first)
    if r and S then
        if S.ClearSuperTrackedMapPin then pcall(S.ClearSuperTrackedMapPin) end
        if r.placed and S.SetSuperTrackedUserWaypoint then pcall(S.SetSuperTrackedUserWaypoint, false) end
    end
    -- 2. your own map pin back where it was, or the read's pin taken away
    if r and M then
        if r.placed and r.pin and M.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
            pcall(M.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(r.pin.map, r.pin.x, r.pin.y))
        elseif r.placed and not r.pin and not r.pinUnknown and M.ClearUserWaypoint then
            pcall(M.ClearUserWaypoint)
        end
    end
    -- 3. your quest, then the pin or waypoint you were tracking (only one is tracked at a time)
    if r and S then
        if r.quest and r.quest ~= 0 and S.SetSuperTrackedQuestID then pcall(S.SetSuperTrackedQuestID, r.quest) end
        if r.trackingPin and (r.pin or r.pinUnknown) and S.SetSuperTrackedUserWaypoint then
            pcall(S.SetSuperTrackedUserWaypoint, true)
        elseif r.kind and r.id and S.SetSuperTrackedMapPin then
            pcall(S.SetSuperTrackedMapPin, r.kind, r.id)
        end
    end
    if ns.charDB then ns.charDB[key or "brdLocateSaved"] = nil end
end

-- Track one anchor: a flight point, or a pin put on the map (r: what Remember gave, to note it).
function L.Track(a, r)
    local S, M = C_SuperTrack, C_Map
    if a.pin then
        if r then r.placed = true end
        pcall(M.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(a.map, a.mx, a.my))
        pcall(S.SetSuperTrackedUserWaypoint, true)
    else
        pcall(S.SetSuperTrackedMapPin, PinKind(), a.id)
    end
end

if ns.On then
    ns.On("PLAYER_ENTERING_WORLD", function()
        for _, key in ipairs({ "brdLocateSaved", "brdCheckSaved" }) do
            local r = ns.charDB and ns.charDB[key]
            if r then L.Restore(r, key) end
        end
    end)
end

-- The marker is hidden while it reads, so it doesn't flick between anchors on your screen.
local function HideMarker(round)
    local nf = C_Navigation and C_Navigation.GetFrame and C_Navigation.GetFrame()
    if nf and nf.SetAlpha and not round.marker then
        local okA, a = pcall(nf.GetAlpha or function() end, nf)
        a = okA and Num(a) or nil -- (a hidden alpha: put back fully shown after)
        round.marker, round.markerAlpha = nf, (a and a > 0) and a or 1
        pcall(nf.SetAlpha, nf, 0)
    end
end
local function ShowMarker(round)
    if round and round.marker then pcall(round.marker.SetAlpha, round.marker, round.markerAlpha or 1) round.marker = nil end
end
L.HideMarker, L.ShowMarker = HideMarker, ShowMarker -- (the game check hides it too while it reads)

-- === WITH DISTANCES ALONE ======================================================
-- Where the game gives the distance to each pin (and the pins' heights are known), three or more
-- pins place you without the camera: the spot whose distances fit them all. No facing from this.
-- list: { a = anchor, d = yards }. Returns x, y, z, how far off the fit is (yards); or nil.
function L.Trilaterate(list, guess)
    if #list < 3 then return nil end
    local gz = guess and guess.z or -50
    local px, py = guess and guess.x or 700, guess and guess.y or -100
    local function Want(e)
        local dz = e.a.z - gz
        return sqrt(math.max(0, e.d * e.d - dz * dz))
    end
    for _ = 1, 40 do
        local a11, a12, a22, b1, b2 = 0, 0, 0, 0, 0
        for _, e in ipairs(list) do
            local dx, dy = px - e.a.x, py - e.a.y
            local r = math.max(1e-6, sqrt(dx * dx + dy * dy))
            local jx, jy, res = dx / r, dy / r, r - Want(e)
            a11, a12, a22 = a11 + jx * jx, a12 + jx * jy, a22 + jy * jy
            b1, b2 = b1 - jx * res, b2 - jy * res
        end
        local det = a11 * a22 - a12 * a12
        if abs(det) < 1e-9 then return nil end
        local sx, sy = (b1 * a22 - b2 * a12) / det, (a11 * b2 - a12 * b1) / det
        px, py = px + sx, py + sy
        if abs(sx) + abs(sy) < 0.01 then break end
    end
    local s = 0
    for _, e in ipairs(list) do s = s + (sqrt((px - e.a.x) ^ 2 + (py - e.a.y) ^ 2) - Want(e)) ^ 2 end
    return px, py, gz, sqrt(s / #list)
end

-- === THE ROUND =================================================================
local fix, status, round, nextAt, pending = nil, "idle", nil, 0, nil
L.rounds = 0
local JUMP = 25    -- yards a fix may move from the last without a second read agreeing (plus walking)

-- Each kind of anchor: rounds in a row that showed no marker, and when it may be tried again.
L.KINDS = { "pin", "taxi" }
local kinds = { pin = { fails = 0, retryAt = 0 }, taxi = { fails = 0, retryAt = 0 } }
local method -- the kind the last round used, or "none" when neither can be used right now

function L.Fix()
    if not fix then return nil end
    return fix.x, fix.y, fix.face, GetTime() - fix.t, fix.z, fix.kind
end
function L.Status() return status end
function L.Busy() return round ~= nil end
-- "pin", "taxi", "none" (neither works here right now), or nil (not tried yet)
function L.Method() return method end
local function EndRound()
    if not round then return end
    ShowMarker(round)
    L.Restore(round.saved)
    round = nil
end
function L.Reset()
    fix, status, nextAt, pending, method = nil, "idle", 0, nil, nil
    for _, k in pairs(kinds) do k.fails, k.retryAt, k.soft, k.hard = 0, 0, nil, nil end
    EndRound()
end
-- (a /reload: the read just stops, nothing restored; the saved copy brings it back at login)
function L.Abandon() round = nil end

local function CanRun()
    if InCombatLockdown and InCombatLockdown() then return false, "fight" end
    if IsPlayerMoving and IsPlayerMoving() then return false, "moving" end
    if WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown() then return false, "map" end
    if not (C_SuperTrack and C_Navigation and WorldFrame) then return false, "unsupported" end
    return true
end

-- The anchors of a kind, when that kind can be used now (and isn't set aside).
local function Ready(kind, now)
    if now < kinds[kind].retryAt then return nil end
    local list
    if kind == "pin" then
        local map = L.HereMap()
        if pinsFor ~= "set" and not L.CanPin(map) then return nil end
        if pinsFor == "set" and not (UiMapPoint and C_Map and C_Map.SetUserWaypoint) then return nil end
        list = L.Pins(map)
    else
        if not C_SuperTrack.SetSuperTrackedMapPin then return nil end
        list = L.Anchors()
    end
    return #list >= 3 and list or nil
end

-- A round of that kind gave nothing. soft: there was a marker but no spot (facing away, a bad fit):
-- tried again sooner, and the hint to turn the camera stays meanwhile.
local function Fail(kind, soft)
    local k = kinds[kind]
    k.fails = k.fails + 1
    k.hard = k.hard or not soft
    if k.fails >= FAILS then
        k.soft = not k.hard
        k.fails, k.retryAt, k.hard = 0, GetTime() + (k.soft and RETRY_SOFT or RETRY), nil
    end
end

-- The anchors worth reading: with a fix, the ones in view; without, the nearest first.
local function Pick(list)
    local F = Focal()
    local out = {}
    if fix and F and fix.cx then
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

-- A new spot: far from the last fix, sooner than you could walk there, it waits for the next read
-- to agree. Returns whether it was taken.
local function Accept(new)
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
                return false
            end
        end
    end
    pending = nil
    fix = new
    status = "found"
    kinds[new.kind].fails = 0
    nextAt = GetTime() + 1.5
    return true
end

local function InBox(x, y) return x >= BOX[1] and x <= BOX[2] and y >= BOX[3] and y <= BOX[4] end

local function FromDistances(rd)
    local x, y, z, off = L.Trilaterate(rd.dists, L.guess)
    if not x or off > 3 or not InBox(x, y) then return false end
    return Accept({ x = x, y = y, z = z, t = GetTime(), kind = rd.kind })
end

local function Finish()
    local rd = round
    -- a marker that was there but off screen or too few in view (not hidden): facing away, soon again
    local soft = not rd.hidden and not (#rd.readings == 0 and #rd.dists > 0)
    EndRound()
    L.rounds = L.rounds + 1
    nextAt = GetTime() + 1
    if not rd.sawMarker then status = "nomarker" Fail(rd.kind) return end
    local first, again = rd.readings[1], rd.again
    if first and again and (abs(first.sx - again.sx) > STILL or abs(first.sy - again.sy) > STILL) then
        status = "still"
        nextAt = GetTime() + 0.3
        return
    end
    -- a round that gives no spot counts against its kind of anchor, like one with no marker: a marker
    -- that's there but hidden, or distances from flight points alone, would otherwise have the finder
    -- switching your tracking round every second for ever
    if #rd.readings < 3 then
        if FromDistances(rd) then return end
        status = "look"
        Fail(rd.kind, soft)
        return
    end
    local F = Focal()
    local p, rms = L.Solve(rd.readings, L.guess, F)
    if not p or rms > GOOD then
        if FromDistances(rd) then return end
        local z = GetCameraZoom and Known(GetCameraZoom()) or 0
        status = (z > 12) and "zoom" or "unsure"
        Fail(rd.kind, soft)
        return
    end
    -- you stand where the camera looks at, its zoom away
    local zoom = (GetCameraZoom and Known(GetCameraZoom())) or 0
    local px = p.x + zoom * cos(p.pitch) * cos(p.yaw)
    local py = p.y + zoom * cos(p.pitch) * sin(p.yaw)
    if not InBox(px, py) then status = "unsure" Fail(rd.kind, true) return end
    Accept({ x = px, y = py, z = p.z + zoom * sin(p.pitch), face = p.yaw, pitch = p.pitch,
        cx = p.x, cy = p.y, cz = p.z, t = GetTime(), rms = rms, kind = rd.kind })
end

function L.Tick()
    if not L.active or L.paused then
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
        local d = Distance()
        if d then
            round.sawMarker = true
            if a.pin and not (round.i > #round.list - 1 and round.checking) then round.dists[#round.dists + 1] = { a = a, d = d } end
        end
        if sx then
            round.sawMarker = true
            if round.i > #round.list - 1 and round.checking then
                round.again = { sx = sx, sy = sy }
            else
                round.readings[#round.readings + 1] = { a = a, sx = sx, sy = sy }
            end
        elseif sy ~= "none" then
            round.sawMarker = true
            if sy == "hidden" then round.hidden = true end
        end
        round.i = round.i + 1
        if round.i > #round.list then Finish() return end
        L.Track(round.list[round.i], round.saved)
        HideMarker(round)
        round.wait = WAIT_FRAMES
        return
    end
    if GetTime() < nextAt then return end
    local okRun, why = CanRun()
    if not okRun then status = why nextAt = GetTime() + 0.5 return end
    -- the first kind of anchor that can be used: a pin on this map, else flight points
    local now, kind, list = GetTime(), nil, nil
    local saved = L.Remember()
    for _, k in ipairs(L.KINDS) do
        local l = Ready(k, now)
        -- (a pin of your own that can't be read is never touched: no pins this round)
        if l and not (k == "pin" and saved.pinUnknown) then kind, list = k, l break end
    end
    if not kind then
        if ns.charDB then ns.charDB.brdLocateSaved = nil end -- (nothing was changed: nothing to give back)
        -- set aside only for facing away or a bad fit: keep saying how to help
        local soft = false
        for _, k in pairs(kinds) do if k.soft and now < k.retryAt then soft = true end end
        method, status, nextAt = "none", soft and "lookaside" or "nokind", now + 1
        return
    end
    method = kind
    list = Pick(list)
    -- read them all, then the first again: if it moved, you or the camera moved
    local seq = {}
    for i, a in ipairs(list) do seq[i] = a end
    seq[#seq + 1] = list[1]
    round = { list = seq, i = 1, wait = WAIT_FRAMES, readings = {}, dists = {}, saved = saved, checking = true, kind = kind }
    L.Track(seq[1], saved)
    HideMarker(round)
end

-- What to tell you while there's no fix.
L.SAY = {
    moving = "Stand still a moment to find your spot.",
    still = "Hold the camera still a moment to find your spot.",
    look = "Turn the camera around slowly to find your spot.",
    unsure = "Finding your spot: turn the camera a little.",
    zoom = "Finding your spot: zoom the camera in closer (walls push it in and throw the reading off).",
    nomarker = "The game shows no marker in here for this, so trying another way.",
    nokind = "",
    lookaside = "Turn the camera slowly to find you again.",
    fight = "",
    map = "",
    unsupported = "",
    idle = "",
}
