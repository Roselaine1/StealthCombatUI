-- StealthCombatUI — BRD pickpocket route
-- In Blackrock Depths, a small window guides your pickpocket run: which step you're on, what to
-- watch out for there, and the next group to pick. Two routes: the 12-minute loop for repeat runs
-- (the Highway, the Ring of Law's middle floor, Loregrain's room, the hallway skip to the
-- Manufactory and the Bar, Plugger, the window, then the Highway and the Ring again: 5 runs fill
-- the 5 entries an hour), and the full lap (16 to 20 minutes, adding the upper path past the Bar
-- and the lower path). A clock says when 12 minutes are up: leaving sooner wastes an entry. A map draws the whole route from the entrance to the end:
-- the stops you've done fade, the one you're heading for glows. It moves on by itself as you pick
-- the group's pockets, and counts your picks and the coin from them this run.
--
-- The game hides where you are inside dungeons, so there's no arrow: the map shows the path and
-- where you've got to by what you've picked. The route and where each group stands come from
-- BRDRouteData.lua (tools/questdata/make_brd_route.py). Back and Skip move along it by hand;
-- Restart starts the run over, and a run you come back to after a reset's worth of time
-- (20 minutes) starts over by itself.

local _, ns = ...
ns.Define("BRDRoute", function() -- runs only while this module is on (see Core.lua, MODULES)

local R = {}
ns.BRDRoute = R

local PICK_POCKET = 921
local BRD = 230
local STALE = 20 * 60
local LOOP_TIME = 12 * 60
local W, H, MAP_W, MAP_H = 300, 390, 276, 200
local DOT = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask" -- a soft round white mark
local GOLD = { 1, 0.82, 0.25 }

local function DB() return ns.db.brdRoute end
local function Known(v) if ns.IsSecret(v) then return nil end return v end

local ROUTES = ns.BRD_ROUTES or { order = {} }

function R.Route()
    local key = DB().route
    if not ROUTES[key] then key = ROUTES.order[1] end
    return key
end
local function Steps() local r = ROUTES[R.Route()] return r and r.steps or {} end

-- Every stop of the chosen route in order, each knowing its step.
local flat = {}
local function Flatten()
    wipe(flat)
    for s, step in ipairs(Steps()) do
        for i, stop in ipairs(step.stops) do
            flat[#flat + 1] = { step = s, index = i, x = stop[1], y = stop[2], z = stop[3], ids = stop[4], say = stop[5] }
        end
    end
end

local function State()
    local c = ns.charDB
    c.brdRoute = c.brdRoute or {}
    local st = c.brdRoute
    st.at = st.at or 1
    st.got = st.got or {}
    st.picks = st.picks or 0
    st.copper = st.copper or 0
    return st
end

local function InBRD()
    local ok, _, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
    return ok and Known(id) == BRD
end

local function NPCID(unit)
    local guid = Known(UnitGUID(unit))
    local kind, id = (guid or ""):match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" then return tonumber(id) end
end

local function Coin(copper)
    copper = math.floor(copper or 0)
    local g, s = math.floor(copper / 10000), math.floor(copper / 100) % 100
    if g > 0 then return ("%dg %ds"):format(g, s) end
    return ("%ds %dc"):format(s, copper % 100)
end

-- === THE WINDOW ===============================================================

local f, dots, lines, labels, pulse, tick = nil, {}, {}, {}, 0, 0
R.dots = dots

local function Place()
    f:ClearAllPoints()
    local p = DB().point
    if p then f:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else f:SetPoint("RIGHT", UIParent, "RIGHT", -60, 60) end
end

local function Button(label, onClick)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(84, 22)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

-- Map position of a world spot: north up, east right, the whole route fitted in.
local bounds -- (worked out again for each route)
local function MapXY(x, y)
    if not bounds then
        local minU, maxU, minV, maxV = math.huge, -math.huge, math.huge, -math.huge
        for _, s in ipairs(flat) do
            minU, maxU = math.min(minU, -s.y), math.max(maxU, -s.y)
            minV, maxV = math.min(minV, -s.x), math.max(maxV, -s.x)
        end
        local scale = math.min((MAP_W - 20) / math.max(1, maxU - minU), (MAP_H - 20) / math.max(1, maxV - minV))
        bounds = { minU = minU, minV = minV, scale = scale,
            offU = (MAP_W - (maxU - minU) * scale) / 2, offV = (MAP_H - (maxV - minV) * scale) / 2 }
    end
    local b = bounds
    return b.offU + (-y - b.minU) * b.scale, -(b.offV + (-x - b.minV) * b.scale)
end

local function Build()
    f = CreateFrame("Frame", "SCUI_BRDRoute", UIParent)
    f:SetSize(W, H)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        DB().point = { point, x, y }
    end)
    ns.Scalable(f, "brdroute", function(point, x, y) DB().point = { point, x, y } end)
    Place()
    f:Hide()
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.03, 0.04, 0.07, 0.9)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("BRD pickpocket route")
    f.route = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.route:SetPoint("LEFT", title, "RIGHT", 8, 0)
    f.route:SetTextColor(1, 0.82, 0.25)
    f.switch = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.switch:SetSize(86, 20)
    f.switch:SetPoint("TOPRIGHT", -8, -6)
    f.switch:SetScript("OnClick", function() R.SetRoute(R.Route() == "loop" and "full" or "loop") end)

    -- the map
    local map = CreateFrame("Frame", nil, f)
    map:SetSize(MAP_W, MAP_H)
    map:SetPoint("TOP", 0, -30)
    local mbg = map:CreateTexture(nil, "BACKGROUND")
    mbg:SetAllPoints()
    mbg:SetColorTexture(0.06, 0.08, 0.13, 1)
    f.map = map
    R.DrawMap()

    f.step = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.step:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 0, -8)
    f.step:SetWidth(MAP_W)
    f.step:SetJustifyH("LEFT")
    f.tip = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.tip:SetPoint("TOPLEFT", f.step, "BOTTOMLEFT", 0, -4)
    f.tip:SetWidth(MAP_W)
    f.tip:SetJustifyH("LEFT")
    f.tip:SetTextColor(0.75, 0.75, 0.75)
    f.next = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.next:SetPoint("TOPLEFT", f.tip, "BOTTOMLEFT", 0, -6)
    f.next:SetWidth(MAP_W)
    f.next:SetJustifyH("LEFT")
    f.clock = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.clock:SetPoint("BOTTOMLEFT", 12, 56)
    f.tally = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.tally:SetPoint("BOTTOMLEFT", 12, 38)
    f.back = Button("Back", function() R.Jump(State().at - 1) end)
    f.back:SetPoint("BOTTOMLEFT", 10, 10)
    f.skip = Button("Skip", function() R.Jump(State().at + 1) end)
    f.skip:SetPoint("BOTTOM", 0, 10)
    f.restart = Button("Restart", function() R.Restart() end)
    f.restart:SetPoint("BOTTOMRIGHT", -10, 10)

    -- the stop you're heading for glows
    f:SetScript("OnUpdate", function(_, elapsed)
        pulse = pulse + elapsed
        local d = dots[State().at]
        if d then d:SetAlpha(0.65 + 0.35 * math.sin(pulse * 4)) end
        tick = tick + elapsed
        if tick >= 1 then tick = 0 R.Clock() end
    end)
    R.frame = f
end

-- Draw the chosen route on the map: a dot per stop, a line between each, the step numbers.
function R.DrawMap()
    if not f then return end
    local map = f.map
    bounds = nil
    for _, t in pairs(dots) do t:Hide() end
    for _, t in pairs(lines) do t:Hide() end
    for _, t in pairs(labels) do t:Hide() end
    local lastStep, nLabel = nil, 0
    for i, s in ipairs(flat) do
        local mx, my = MapXY(s.x, s.y)
        s.line = nil
        if i > 1 and map.CreateLine then
            local line = lines[i]
            if not line then
                line = map:CreateLine(nil, "BORDER")
                line:SetThickness(1.5)
                line:SetColorTexture(0.45, 0.5, 0.7, 0.55)
                lines[i] = line
            end
            local px, py = MapXY(flat[i - 1].x, flat[i - 1].y)
            line:SetStartPoint("TOPLEFT", map, px, py)
            line:SetEndPoint("TOPLEFT", map, mx, my)
            line:Show()
            s.line = line
        end
        local d = dots[i]
        if not d then
            d = map:CreateTexture(nil, "ARTWORK")
            d:SetTexture(DOT)
            dots[i] = d
        end
        d:SetSize(7, 7)
        d:ClearAllPoints()
        d:SetPoint("CENTER", map, "TOPLEFT", mx, my)
        d:Show()
        if s.step ~= lastStep then -- the step's number by its first stop
            lastStep = s.step
            nLabel = nLabel + 1
            local n = labels[nLabel]
            if not n then
                n = map:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                n:SetTextColor(0.75, 0.8, 1)
                labels[nLabel] = n
            end
            n:ClearAllPoints()
            n:SetPoint("BOTTOMLEFT", d, "TOPRIGHT", 0, -2)
            n:SetText(tostring(s.step))
            n:Show()
        end
    end
    for i = #flat + 1, #dots do dots[i].done, dots[i].current = nil, nil end
end

local function Clock(sec)
    sec = math.max(0, math.floor(sec))
    return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

-- How long this run has gone; on the loop, when to leave (sooner wastes one of the 5 entries an hour).
function R.Clock()
    if not f then return end
    local st = State()
    local ran = GetTime() - (st.started or GetTime())
    if R.Route() ~= "loop" then
        f.clock:SetText("Run " .. Clock(ran))
    elseif ran >= LOOP_TIME then
        f.clock:SetText(("Run %s  |cff88ff88leave and reset now|r"):format(Clock(ran)))
    else
        f.clock:SetText(("Run %s  |cffaaaaaa(leave at %s)|r"):format(Clock(ran), Clock(LOOP_TIME)))
    end
end

function R.SetRoute(key)
    if not ROUTES[key] then return end
    DB().route = key
    Flatten()
    R.DrawMap()
    R.Restart()
end

function R.Refresh()
    if not f then return end
    local st = State()
    local here = flat[st.at]
    for i = 1, #flat do
        local d, s = dots[i], flat[i]
        d.done, d.current = i < st.at, i == st.at
        if i == st.at then
            d:SetSize(12, 12); d:SetVertexColor(GOLD[1], GOLD[2], GOLD[3]); d:SetAlpha(1)
        elseif i < st.at then
            d:SetSize(6, 6); d:SetVertexColor(0.45, 0.45, 0.5); d:SetAlpha(0.5)
        elseif here and s.step == here.step then
            d:SetSize(8, 8); d:SetVertexColor(1, 1, 1); d:SetAlpha(1)
        else
            d:SetSize(7, 7); d:SetVertexColor(0.55, 0.65, 0.9); d:SetAlpha(0.8)
        end
        if s.line then s.line:SetAlpha(i <= st.at and 0.25 or 0.6) end
    end
    local route = ROUTES[R.Route()]
    f.route:SetText(route and route.name or "")
    f.switch:SetText(R.Route() == "loop" and "Full lap" or "12-min loop")
    if here then
        local step = Steps()[here.step]
        f.step:SetText(("Step %d of %d: |cffffd100%s|r"):format(here.step, #Steps(), step.title))
        f.tip:SetText(step.tip)
        local got = st.got[st.at] and st.got[st.at].total or 0
        f.next:SetText(("Next: %s%s"):format(here.say, got > 0 and ("  |cff88ff88(%d/%d)|r"):format(got, #here.ids) or ""))
    else
        f.step:SetText("|cff88ff88Route done.|r")
        f.tip:SetText("Leave, reset the instance, and come back in for the next run.")
        f.next:SetText("")
    end
    f.tally:SetText(("This run: %d picks, %s from pockets"):format(st.picks, Coin(st.copper)))
    R.Clock()
end

-- === WHERE YOU'VE GOT TO ======================================================

function R.At() return State().at end
function R.Jump(i)
    State().at = math.max(1, math.min(#flat + 1, i))
    R.Refresh()
end
function R.Restart()
    local c = ns.charDB
    c.brdRoute = nil
    State().seen = GetTime()
    State().started = GetTime()
    R.Refresh()
end

-- A pocket picked: count it on the stop it belongs to (this one, or a few ahead if you've moved
-- on), and once a stop's group is all picked, head for the next.
local function Picked(id)
    local st = State()
    st.picks = st.picks + 1
    st.seen = GetTime()
    if not id then R.Refresh() return end
    for i = st.at, math.min(#flat, st.at + 6) do
        local s = flat[i]
        local want = 0
        for _, sid in ipairs(s.ids) do if sid == id then want = want + 1 end end
        local got = st.got[i] or { total = 0 }
        if want > (got[id] or 0) then
            got[id] = (got[id] or 0) + 1
            got.total = got.total + 1
            st.got[i] = got
            st.at = i
            while flat[st.at] and st.got[st.at] and st.got[st.at].total >= #flat[st.at].ids do st.at = st.at + 1 end
            break
        end
    end
    R.Refresh()
end

local function Show()
    if #flat == 0 then Flatten() end
    local want = DB().enabled and InBRD() and #flat > 0
    if want then
        if not f then Build() end
        local st = State()
        local now = GetTime()
        if not st.seen or now - st.seen > STALE or now < st.seen then R.Restart() end
        State().seen = now
        f:Show()
        R.Refresh()
    elseif f then
        if f:IsShown() then State().seen = GetTime() end
        f:Hide()
    end
end
R.Show = Show

ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(0.5, Show) end)
ns.On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(0.5, Show) end)

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" or not (f and f:IsShown()) then return end
    if ns.IsSecret(spellID) or spellID ~= PICK_POCKET then return end
    Picked(NPCID("target"))
end)

ns.lootListeners = ns.lootListeners or {}
table.insert(ns.lootListeners, function(kind, copper)
    if kind == "pick" and (copper or 0) > 0 and f and f:IsShown() then
        State().copper = State().copper + copper
        R.Refresh()
    end
end)

ns.Command("brd", function(rest)
    rest = (rest or ""):lower()
    if rest == "reset" then
        DB().point = nil
        if f then Place() end
        ns.Print("BRD route window back in its place.")
    elseif rest == "restart" then
        R.Restart()
        ns.Print("BRD route: from the start.")
    else
        ns.Print("BRD route: opens by itself in Blackrock Depths. /stealthui brd restart starts the run over; /stealthui brd reset puts the window back.")
    end
end, "BRD pickpocket route: restart the run, or reset the window's place", 59)

end)
