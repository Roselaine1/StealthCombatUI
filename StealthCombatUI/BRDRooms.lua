-- BRDRooms: which room of Blackrock Depths you're in, when the game won't say where you stand.
--
-- The game writes the room's name above the minimap (GetSubZoneText / GetMinimapZoneText): "The Grim
-- Guzzler", "Ring of the Law" and so on. BRDRoomData.lua (tools/questdata/make_brd_rooms.py) has the
-- box each named piece of BRD fits in, from the game's own files, so a room name gives the part of
-- the map you're in. Within it, the mobs whose nameplates you can see (their NPC IDs) and how far
-- along the route you are pick the pack you're most likely at.
local _, ns = ...

local Rooms = {}
ns.BRDRooms = Rooms

local MARGIN = 4      -- yards a spot may sit outside a room's box and still count as in it
local NEAR = 6        -- stops ahead of the route's current one that count as "where you're heading"
local ZONE = "Blackrock Depths" -- the dungeon's own name: says nothing about the room

local function H() return ns.Hidden end

local function List()
    local d = ns.BRD_ROOMS
    return d and d.rooms or {}
end

local known
local function Known(s)
    if not known then
        known = {}
        for _, r in ipairs(List()) do known[r[1]:lower()] = r[1] end
    end
    return known[s:lower()]
end

-- The room name the game shows right now, as BRD's data spells it; or nil (none, hidden, just the
-- dungeon's name, or a name that isn't one of BRD's rooms).
function Rooms.Text()
    local h = H()
    for i = 1, 2 do -- (not ipairs: it would stop at a missing first one)
        local fn = (i == 1) and GetSubZoneText or GetMinimapZoneText
        local s = h.Str(h.Call(fn))
        if s then
            s = s:gsub("^%s+", ""):gsub("%s+$", "")
            if s ~= "" and s ~= ZONE and Known(s) then return Known(s) end
        end
    end
    return nil
end

-- Every room name in the data, once each, in order.
function Rooms.Names()
    local seen, out = {}, {}
    for _, r in ipairs(List()) do
        if not seen[r[1]] then seen[r[1]] = true out[#out + 1] = r[1] end
    end
    return out
end

local function Inside(r, x, y, z)
    if x < r[2] - MARGIN or x > r[3] + MARGIN or y < r[4] - MARGIN or y > r[5] + MARGIN then return false end
    return z == nil or (z >= r[6] - MARGIN and z <= r[7] + MARGIN)
end

-- Whether the spot is in a room of that name.
function Rooms.Contains(name, x, y, z)
    for _, r in ipairs(List()) do
        if r[1] == name and Inside(r, x, y, z) then return true end
    end
    return false
end

-- The room a spot is in: the smallest named piece it fits in.
function Rooms.At(x, y, z)
    local best, size
    for _, r in ipairs(List()) do
        if Inside(r, x, y, z) then
            local s = (r[3] - r[2]) * (r[5] - r[4])
            if not size or s < size then best, size = r[1], s end
        end
    end
    return best
end

-- The boxes of a room, to draw it: only the pieces that hold a stop of the route (the big caverns
-- share names with whole districts), or every piece of that name when none does.
function Rooms.Boxes(name, stops)
    local all, used = {}, {}
    for _, r in ipairs(List()) do
        if r[1] == name then
            all[#all + 1] = r
            for _, s in ipairs(stops or {}) do
                if Inside(r, s.x, s.y, s.z) then used[#used + 1] = r break end
            end
        end
    end
    return #used > 0 and used or all
end

-- NPC IDs of the mobs whose nameplates are up (readable ones only): { [id] = how many }.
function Rooms.PlateIDs()
    local h, out = H(), {}
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return out end
    local plates = h.Call(C_NamePlate.GetNamePlates)
    if type(plates) ~= "table" then return out end
    for _, plate in ipairs(plates) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        local guid = unit and h.Str(h.Call(UnitGUID, unit))
        local id = guid and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
        if id then out[id] = (out[id] or 0) + 1 end
    end
    return out
end

-- Where you most likely are, from the room name, the mobs in view and the route.
-- stops: the route's stops in order ({ x, y, z, ids, boss }); at: the one you're heading for;
-- killed: { [stop index] = true } for bosses dead this run; plates: Rooms.PlateIDs().
-- Returns nil when nothing points anywhere, else { room = name or nil, stop = index or nil,
-- seen = mobs in view that belong to that stop }.
function Rooms.Guess(stops, at, killed, plates, room)
    plates = plates or {}
    killed = killed or {}
    at = at or 1
    local lastKill = 0
    for i in pairs(killed) do if i > lastKill then lastKill = i end end
    local best, bestScore, bestSeen
    for i, s in ipairs(stops) do
        local inRoom = room and Rooms.Contains(room, s.x, s.y, s.z)
        if inRoom or not room then
            local seen, left = 0, {}
            for id, n in pairs(plates) do left[id] = n end
            for _, id in ipairs(s.ids or {}) do
                if (left[id] or 0) > 0 then seen = seen + 1 left[id] = left[id] - 1 end
            end
            local score = math.min(seen, 6) * 2
            if inRoom then score = score + 4 end
            if i >= at - 1 and i <= at + NEAR then score = score + 1.5 end
            if i < lastKill then score = score - 2 end
            if s.boss and killed[i] then score = score - 3 end
            -- without a room name, only mobs in view can point at a stop
            if (room or seen > 0) and (not bestScore or score > bestScore) then
                best, bestScore, bestSeen = i, score, seen
            end
        end
    end
    if not room and not best then return nil end
    -- a room the route never goes through: the room alone
    return { room = room or (best and Rooms.At(stops[best].x, stops[best].y, stops[best].z)), stop = best,
        seen = bestSeen or 0 }
end
