-- BRDCheck: "what does the game let an addon see in here?", tested in a few seconds.
--
-- Blizzard keeps closing what addons may read inside instances, and each December 2026 hotfix
-- changed it again. This tries each thing the BRD route could use to find you, once, and writes
-- down what happened: "works", "hidden" (the game hands over a secret value), "blocked" (it gives
-- nothing, or refuses), "missing" (this game has no such thing), or "not seen" (nothing to test,
-- like no nameplates in view). Every result is kept in StealthCombatUIDB.brdChecks (the account's
-- SavedVariables file) with the game build, the date and the raw values, so it can be read later.
--
-- It borrows your tracking for a moment (as the position finder does) and always gives it back,
-- even when something errors: your tracked quest, map pin and pin tracking, exactly as they were.
-- Never in a fight: it won't start in one and stops if one starts.
local _, ns = ...

local C = {}
ns.BRDCheck = C

local WAIT = 3          -- frames for the marker to move after switching what's tracked
local PING_TIME = 4     -- seconds at the end to ping a mob, if you want to test pings
local KEEP = 5          -- checks kept in your saved variables
local BRD = 230

local function H() return ns.Hidden end

-- A value as it can be saved: secret ones as "secret", nothing as "nil".
local function Raw(v)
    if v == nil then return "nil" end
    if ns.IsSecret(v) then return "secret" end
    local t = type(v)
    if t == "number" then return math.floor(v * 1000 + 0.5) / 1000 end
    if t == "string" or t == "boolean" then return v end
    return t
end
C.Raw = Raw

-- Call a game function and say how it went: "works", "hidden", "blocked" (an error, or nothing
-- back), "missing" (no such function). Also gives the first two values, and raw copies of them.
local function Try(fn, ...)
    if type(fn) ~= "function" then return "missing", nil, nil, { "missing" } end
    local ok, a, b = pcall(fn, ...)
    if not ok then return "blocked", nil, nil, { "error: " .. tostring(a) } end
    local raw = { Raw(a), Raw(b) }
    if ns.IsSecret(a) or ns.IsSecret(b) then return "hidden", nil, nil, raw end
    if a == nil then return "blocked", nil, nil, raw end
    return "works", a, b, raw
end
C.Try = Try

local function InFight()
    if InCombatLockdown and InCombatLockdown() then return true end
    local ok, c = pcall(UnitAffectingCombat or function() return false end, "player")
    return ok and not ns.IsSecret(c) and c == true
end

-- === THE PIECES ================================================================
-- Each adds { key, label, verdict, say, raw } to the results.

local function Add(res, key, label, verdict, say, raw)
    res.items[#res.items + 1] = { key = key, label = label, verdict = verdict, say = say, raw = raw or {} }
end

-- Where the navigation marker is for whatever's tracked now, and the distance to it.
local function ReadMarker(out)
    local N = C_Navigation
    out = out or {}
    if not (N and N.GetFrame) then return "missing", out end
    local st, nf = Try(N.GetFrame)
    out.frame = st == "works" and "shown" or st
    if st ~= "works" then
        local ds, d = Try(N.GetDistance)
        out.distance, out.distanceRead = d, ds
        return st == "blocked" and "blocked" or st, out
    end
    if N.HasValidScreenPosition then
        local vs, v = Try(N.HasValidScreenPosition)
        out.validScreen = vs == "works" and v or vs
    end
    if nf.IsAnchoringRestricted then
        local rs, r = Try(nf.IsAnchoringRestricted, nf)
        out.restricted = rs == "works" and r or rs
    end
    local cs, x, y, raw = Try(nf.GetCenter, nf)
    out.x, out.y, out.centerRead = raw[1], raw[2], cs
    local ds, _, _, draw = Try(N.GetDistance)
    out.distance, out.distanceRead = draw[1], ds
    local verdict = cs
    if out.validScreen == false then verdict = "blocked" end
    if out.restricted == true then verdict = "hidden" end
    if verdict == "works" and not (type(x) == "number" and type(y) == "number") then verdict = "blocked" end
    return verdict, out
end

local function MarkerSay(verdict, m, what)
    if verdict == "works" then
        return ("The marker shows for %s: on screen at %s, %s%s."):format(what, tostring(m.x), tostring(m.y),
            m.distanceRead == "works" and (", %s yd away"):format(tostring(m.distance)) or "")
    elseif verdict == "hidden" then
        return ("The marker for %s is there but its place on screen is hidden from addons."):format(what)
    elseif verdict == "missing" then
        return "This game has no navigation marker for addons to read."
    end
    return ("No marker on screen for %s (the game shows none, or hides it in here)."):format(what)
        .. (m.distanceRead == "works" and (" Distance still reads: %s yd."):format(tostring(m.distance)) or "")
end

-- e. The room name over the minimap.
local function RoomText(res)
    for _, p in ipairs({ { "GetSubZoneText", GetSubZoneText }, { "GetMinimapZoneText", GetMinimapZoneText } }) do
        local st, v, _, raw = Try(p[2])
        if st == "works" and v == "" then st = "blocked" end
        Add(res, "room_" .. p[1], ("Room name (%s)"):format(p[1]), st,
            st == "works" and ("Reads \"%s\"."):format(tostring(v))
            or st == "hidden" and "Hidden from addons in here."
            or st == "missing" and "Not in this game."
            or "Gives nothing in here.", raw)
    end
end

-- f. Your position and facing.
local function Coordinates(res, map)
    local st, x, y, raw = Try(UnitPosition, "player")
    Add(res, "unitposition", "Your position (UnitPosition)", st,
        st == "works" and ("Reads %s, %s."):format(tostring(x), tostring(y))
        or st == "hidden" and "Hidden from addons in here." or st == "missing" and "Not in this game."
        or "Gives nothing in here.", raw)
    if map then
        local ms, pos, _, mraw = Try(C_Map and C_Map.GetPlayerMapPosition, map, "player")
        local px, py
        if ms == "works" and type(pos) == "table" then
            px, py = pos.x, pos.y
            if pos.GetXY then px, py = H().Call(pos.GetXY, pos) end
            if ns.IsSecret(pos.x) then ms = "hidden" end
            mraw = { Raw(px), Raw(py) }
            if ms == "works" and not (type(px) == "number" and type(py) == "number") then ms = "blocked" end
        end
        Add(res, "mapposition", "Your spot on the map (GetPlayerMapPosition)", ms,
            ms == "works" and ("Reads %s, %s on map %d."):format(tostring(px), tostring(py), map)
            or ms == "hidden" and "Hidden from addons in here." or ms == "missing" and "Not in this game."
            or "Gives nothing in here.", mraw)
    else
        Add(res, "mapposition", "Your spot on the map (GetPlayerMapPosition)", "missing",
            "The game gives no map for where you are (WoW: Forever's files have no map of BRD), so there's nothing to read it on.", { "no map" })
    end
    local fs, face, _, fraw = Try(GetPlayerFacing)
    Add(res, "facing", "Which way you face (GetPlayerFacing)", fs,
        fs == "works" and ("Reads %s."):format(tostring(face))
        or fs == "hidden" and "Hidden from addons in here." or fs == "missing" and "Not in this game."
        or "Gives nothing in here.", fraw)
end

-- c. Nameplates.
local function Nameplates(res)
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then
        Add(res, "nameplates", "Nameplates (which mob, where on screen)", "missing", "Not in this game.", {})
        return
    end
    local st, plates, _, raw = Try(C_NamePlate.GetNamePlates)
    if st ~= "works" or type(plates) ~= "table" then
        Add(res, "nameplates", "Nameplates (which mob, where on screen)", st == "works" and "blocked" or st, "The list of nameplates can't be read.", raw)
        return
    end
    if #plates == 0 then
        Add(res, "nameplates", "Nameplates (which mob, where on screen)", "not seen",
            "No nameplates in view: stand near some mobs (nameplates on) and check again.", { count = 0 })
        return
    end
    local list, ids, places = {}, 0, 0
    for i = 1, math.min(#plates, 8) do
        local plate = plates[i]
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        local e = { unit = Raw(unit) }
        local cs, x, y, craw = Try(plate.GetCenter, plate)
        e.center, e.x, e.y = cs, craw[1], craw[2]
        if cs == "works" and type(x) == "number" and type(y) == "number" then places = places + 1 end
        local gs, guid, _, graw = Try(UnitGUID, unit)
        e.guid, e.guidRead = graw[1], gs
        local id = gs == "works" and type(guid) == "string" and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
        if id then ids = ids + 1 e.npc = id end
        local ns_, _, _, nraw = Try(UnitName, unit)
        e.name, e.nameRead = nraw[1], ns_
        list[#list + 1] = e
    end
    local verdict = ids > 0 and "works" or (list[1] and list[1].guidRead == "hidden") and "hidden" or "blocked"
    Add(res, "nameplates", "Nameplates (which mob, where on screen)", verdict,
        ("%d in view: which mob for %d, place on screen for %d."):format(#plates, ids, places),
        { count = #plates, plates = list })
end

-- === THE RUN ===================================================================
local run       -- the check running now: { co, res, saved, frame, ... }
local frame     -- its frame: an OnUpdate only while running, the ping event only while running
local onProgress, onDone

function C.Running() return run ~= nil end
function C.Progress() return run and run.progress or nil end
function C.Last()
    local list = ns.db and ns.db.brdChecks
    return list and list[#list] or nil
end

local function Say(text)
    if not run then return end
    run.progress = text
    if onProgress then pcall(onProgress, text) end
end

local function Wait(frames)
    for _ = 1, frames do coroutine.yield() end
end

-- a. and b.: track something, wait, read the marker.
local function Marker(res, saved)
    local Loc = ns.BRDLocate
    local S = C_SuperTrack
    -- a. flight points (another map: the way the finder worked until December 2026)
    Say("Checking: flight-point marker...")
    if not (S and S.SetSuperTrackedMapPin and C_Navigation) then
        Add(res, "taxi", "Flight-point marker (the way it worked before)", "missing", "This game can't track flight points or has no navigation marker.", {})
    else
        local nodes = Loc and Loc.Anchors() or {}
        if #nodes == 0 then
            Add(res, "taxi", "Flight-point marker (the way it worked before)", "blocked", "The game won't say where flight points are.", {})
        else
            local tries, best, bestM = {}, nil, nil
            local order = { "works", "hidden", "blocked", "missing" }
            local rank = {} for i, v in ipairs(order) do rank[v] = i end
            for i = 1, math.min(3, #nodes) do
                Loc.Track(nodes[i], saved)
                Loc.HideMarker(run.marker)
                Wait(WAIT)
                local v, m = ReadMarker({ node = nodes[i].id })
                tries[#tries + 1] = m
                if not best or rank[v] < rank[best] then best, bestM = v, m end
                if v == "works" then break end
            end
            Add(res, "taxi", "Flight-point marker (the way it worked before)", best, MarkerSay(best, bestM, "a flight point"), { tries = tries })
        end
    end
    -- b. a pin on the map you're on (the same map as you)
    Say("Checking: map pin on this map...")
    local map = Loc and Loc.HereMap()
    local M = C_Map
    local key, label = "pin", "Map pin on this map (same map as you)"
    if not (M and M.SetUserWaypoint and M.CanSetUserWaypointOnMap and UiMapPoint and S and S.SetSuperTrackedUserWaypoint) then
        Add(res, key, label, "missing", "This game can't put or track map pins.", {})
    elseif not map then
        Add(res, key, label, "missing", "The game gives no map for where you are (WoW: Forever's files have no map of BRD), so there's no map to put a pin on.", { map = "nil" })
    elseif saved.pinUnknown then
        Add(res, key, label, "skipped", "Your own map pin can't be read in here, so it was left alone and this wasn't tried.", { map = map })
    else
        local cs, can, _, craw = Try(M.CanSetUserWaypointOnMap, map)
        if cs ~= "works" or can ~= true then
            Add(res, key, label, cs == "works" and "blocked" or cs, ("The game won't let a pin go on this map (map %d)."):format(map), { map = map, canSet = craw[1] })
        else
            local ent = ns.BRD_ROUTES and ns.BRD_ROUTES.entrance or { 458.3, 26.5 }
            local mx, my = Loc.MapPos(map, ent[1], ent[2])
            local where = mx and "the entrance" or "the middle of the map"
            Loc.Track({ pin = true, map = map, mx = mx or 0.5, my = my or 0.5 }, saved)
            Loc.HideMarker(run.marker)
            Wait(WAIT)
            local v, m = ReadMarker({ map = map, mx = Raw(mx or 0.5), my = Raw(my or 0.5) })
            Add(res, key, label, v, MarkerSay(v, m, "a pin at " .. where), m)
        end
    end
end

local function Body(res)
    -- f., e., c.: read straight away
    Say("Checking: room name, position, nameplates...")
    RoomText(res)
    local map = ns.BRDLocate and ns.BRDLocate.HereMap()
    res.map = Raw(map)
    Coordinates(res, map)
    Nameplates(res)
    coroutine.yield()
    -- a., b.: borrow the tracking, then give it straight back
    Marker(res, run.saved)
    ns.BRDLocate.ShowMarker(run.marker)
    ns.BRDLocate.Restore(run.saved, "brdCheckSaved")
    run.restored = true
    -- d. pings: whatever was pinged while it ran
    local stop = GetTime() + PING_TIME
    while GetTime() < stop and not run.ping do
        Say(("Ping a mob now to test pings (%d s)..."):format(math.max(1, math.ceil(stop - GetTime()))))
        coroutine.yield()
    end
    local hasPing = C_Ping ~= nil or C_PingSecure ~= nil
    local p = run.ping
    if p then
        local verdict = p.center
        if verdict == "works" and not (type(p.x) == "number" and type(p.y) == "number") then verdict = "blocked" end
        Add(res, "ping", "Pings (where a ping lands on screen)", verdict,
            verdict == "works" and ("A ping showed at %s, %s on screen (anyone's ping counts: yours or your group's)."):format(tostring(p.x), tostring(p.y))
            or verdict == "hidden" and "A ping showed, but where it is on screen is hidden from addons."
            or "A ping showed, but addons can't read where.", { center = p.center, x = p.x, y = p.y, worldPoint = p.worldPoint, cPing = hasPing })
    else
        Add(res, "ping", "Pings (where a ping lands on screen)", hasPing and "not seen" or "missing",
            hasPing and "Nothing was pinged during the check: ping a mob while it runs to test this." or "This game has no pings for addons.",
            { cPing = hasPing })
    end
end

local function Finish(err)
    local r = run
    if not r then return end
    run = nil
    if frame then
        frame:SetScript("OnUpdate", nil)
        pcall(frame.UnregisterEvent, frame, "PING_PIN_FRAME_ADDED")
        pcall(frame.UnregisterEvent, frame, "PLAYER_REGEN_DISABLED")
    end
    -- always: what you were tracking, back as it was
    ns.BRDLocate.ShowMarker(r.marker)
    if not r.restored and r.saved then ns.BRDLocate.Restore(r.saved, "brdCheckSaved") end
    if ns.BRDLocate then ns.BRDLocate.paused = false end
    local res = r.res
    if err then res.error = tostring(err) end
    res.done = not err
    ns.db.brdChecks = ns.db.brdChecks or {}
    local list = ns.db.brdChecks
    list[#list + 1] = res
    while #list > KEEP do table.remove(list, 1) end
    if onDone then pcall(onDone, res) end
end

local function Step()
    if not run then return end
    local ok, err = coroutine.resume(run.co, run.res)
    if not ok then Finish(err) return end
    if coroutine.status(run.co) == "dead" then Finish() end
end
C.Step = Step

local function Frame()
    if frame then return frame end
    frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", function(_, event, pin, _, isWorld)
        if not run then return end
        if event == "PLAYER_REGEN_DISABLED" then
            Finish("A fight started, so the check stopped. Try again once it's over.")
        elseif event == "PING_PIN_FRAME_ADDED" and not run.ping then
            local p = { worldPoint = Raw(isWorld) }
            local cs, _, _, raw = Try(pin and pin.GetCenter, pin)
            p.center, p.x, p.y = cs, raw[1], raw[2]
            run.ping = p
        end
    end)
    return frame
end

-- Start the check. done(results) when it's over; progress(text) as it goes. Returns false and why
-- when it can't start.
function C.Start(done, progress)
    if run then return false, "It's already running." end
    if InFight() then return false, "Not in a fight: check again once it's over." end
    onDone, onProgress = done, progress
    local Loc = ns.BRDLocate
    if Loc and Loc.Busy() then Loc.Reset() end -- the finder gives your tracking back first
    local inInst, kind = false, nil
    if IsInInstance then
        local ok, a, b = pcall(IsInInstance)
        if ok then inInst, kind = (not ns.IsSecret(a)) and a == true, Raw(b) end
    end
    local name, _, _, _, _, _, _, id = H().Call(GetInstanceInfo)
    local version, build = H().Call(GetBuildInfo)
    local res = {
        build = ("%s.%s"):format(tostring(version), tostring(build)),
        date = date and date("%Y-%m-%d %H:%M") or "?",
        where = Raw(name), instanceMap = Raw(id), kind = kind,
        inInstance = inInst, inBRD = id == BRD,
        items = {},
    }
    run = { res = res, co = coroutine.create(Body), marker = {} }
    local okUp, err = pcall(function()
        run.saved = Loc.Remember("brdCheckSaved")
        local f = Frame()
        pcall(f.RegisterEvent, f, "PING_PIN_FRAME_ADDED")
        pcall(f.RegisterEvent, f, "PLAYER_REGEN_DISABLED")
        f:SetScript("OnUpdate", Step)
    end)
    if not okUp then
        -- nothing half-started: not running, the finder not paused, nothing to give back
        if frame then frame:SetScript("OnUpdate", nil) end
        run = nil
        if ns.charDB then ns.charDB.brdCheckSaved = nil end
        return false, "The check couldn't start: " .. tostring(err)
    end
    if Loc then Loc.paused = true end
    Say("Checking...")
    return true
end

-- A /reload in the middle: the check just stops (nothing given back now; the saved copy brings
-- your tracking back at login).
function C.Abandon()
    run = nil
    if frame then frame:SetScript("OnUpdate", nil) end
    if ns.BRDLocate then ns.BRDLocate.paused = false end
end

-- Stop it now (the window closed, you left): tracking given back, what it had so far kept.
function C.Stop(why)
    if run then Finish(why or "Stopped before the end.") end
end
