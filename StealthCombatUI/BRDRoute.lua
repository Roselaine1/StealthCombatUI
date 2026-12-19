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
-- The map is the game's own map of Blackrock Depths (read from your client, the floor you're on),
-- with the route drawn over it; without it, a plain dark map. Where the game shows which way you
-- face, an arrow on the map shows it (at the group you last picked, or where you are if the game
-- shows that too), and a line says whether you're heading for the next group or which way it is.
-- Each time you come in counts against Forever's 5 entries an hour (once per instance: back into
-- the same one after dying doesn't count), and the window shows how many you've used. Coming in,
-- a line in chat says what the game lets the addon see in here. The route and where each group stands come from
-- BRDRouteData.lua (tools/questdata/make_brd_route.py). Back and Skip move along it by hand;
-- Restart starts the run over, and a run you come back to after a reset's worth of time
-- (20 minutes) starts over by itself.

local _, ns = ...

-- The Pick bar's keys in the game's Key Bindings (Bindings.xml), named even while the module is off.
BINDING_HEADER_SCUI_BRD = "StealthCombatUI: BRD route"
_G["BINDING_NAME_CLICK SCUI_BRDPick:LeftButton"] = "Pick (BRD)"
_G["BINDING_NAME_CLICK SCUI_BRDPickSap:LeftButton"] = "Pick + Sap (BRD)"

ns.Define("BRDRoute", function() -- runs only while this module is on (see Core.lua, MODULES)

local R = {}
-- WoW's Lua 5.1 has math.atan2 (its math.atan takes one argument); newer Lua's math.atan takes two.
local Atan2 = math.atan2 or math.atan
-- (defined further down, but the window's every-frame update needs them, so named up here)
local Floor, floorDrawn
ns.BRDRoute = R

local PICK_POCKET = 921
local BRD = 230
local STALE = 20 * 60
local LOOP_TIME = 12 * 60
local W, H, MAP_W, MAP_H = 324, 474, 300, 200
local ENTRIES, HOUR = 5, 3600
local ARROW = "Interface\\Minimap\\MinimapArrow"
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
            flat[#flat + 1] = { step = s, index = i, x = stop[1], y = stop[2], z = stop[3], ids = stop[4], say = stop[5],
                boss = stop[6] == true or nil, spots = stop[7] }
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

-- What the map shows: "step", the area of the step you're on, zoomed in with its packs numbered;
-- or "route", the whole route.
function R.View() return DB().view == "route" and "route" or "step" end
function R.SetView(v)
    DB().view = v
    if R.DrawMap then R.DrawMap() R.Refresh() end
end

local function InBRD()
    local ok, _, _, _, _, _, _, _, id = pcall(GetInstanceInfo)
    return ok and Known(id) == BRD
end

-- === ENTRIES THIS HOUR ========================================================

local function Entries()
    local c = ns.charDB
    c.brdEntries = c.brdEntries or {}
    local list, cut = c.brdEntries, time() - HOUR
    for i = #list, 1, -1 do if list[i].t < cut then table.remove(list, i) end end
    return list
end

-- Which copy of BRD this is: creatures' GUIDs carry it. The first one seen after coming in tells
-- whether it's the same copy as last time (back in after dying) or a new one (a reset).
local function NoteInstance(guid)
    local uid = (guid or ""):match("^Creature%-%d+%-%d+%-%d+%-(%d+)%-")
    if not uid then return end
    local list = Entries()
    local cur = list[#list]
    if not cur or cur.uid then return end
    cur.uid = uid
    local prev = list[#list - 1]
    if prev and prev.uid == uid then table.remove(list) end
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

-- === THE PICK BAR =============================================================
-- Two buttons that are there only in Blackrock Depths, holding the macros (so nothing lands in your
-- macro list or stays on your bars). Pick: mash it through safe mobs. Pick + Sap: picks, then saps
-- the same mob in the same press, so if the pick is resisted (the mob would turn on you) it's
-- already asleep. Both work on the mob under your mouse (or your target, or the nearest enemy), and
-- put you back in Stealth if it dropped. Pick Pocket has no cooldown, so both fire at once. (It
-- still fails while you're moving: stop, then press.) Give them keys in the game's Key Bindings,
-- under StealthCombatUI (Bindings.xml); outside BRD the keys do nothing. The game won't let these
-- buttons change in a fight, so leaving BRD mid-fight hides them when it ends.

local MACROS = {
    pick = { name = "SCUI Pick", icon = "INV_Misc_Bag_11", body = table.concat({
        "#showtooltip Pick Pocket",
        "/cleartarget [dead][help]",
        "/targetenemy [noexists]",
        "/cast [@mouseover,harm,nodead][] Pick Pocket",
        "/cast [nostealth,nocombat] Stealth",
    }, "\n"), tip = "Pick: picks the pocket of the mob under your mouse (or your target). Mash it through mobs that can't see you." },
    sap = { name = "SCUI Pick+Sap", icon = "Ability_Sap", body = table.concat({
        "#showtooltip Sap",
        "/cleartarget [dead][help]",
        "/targetenemy [noexists]",
        "/cast [@mouseover,harm,nodead][] Pick Pocket",
        "/cast [@mouseover,harm,nodead][] Sap",
        "/cast [nostealth,nocombat] Stealth",
    }, "\n"), tip = "Pick + Sap: picks, then saps the same mob in one press, so a resisted pick can't turn it on you. For the one facing you, a patrol, or a pack you'll walk through." },
}
R.MACROS = MACROS

local bar, pendingBar

local function BarButton(key, name, x)
    local m = MACROS[key]
    local b = CreateFrame("Button", name, bar, "SecureActionButtonTemplate")
    b:SetSize(40, 40)
    b:SetPoint("LEFT", bar, "LEFT", x, 0)
    b:RegisterForClicks("AnyUp")
    b:SetAttribute("macrotext", m.body)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture("Interface\\Icons\\" .. m.icon)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.key = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
    b.key:SetPoint("TOPRIGHT", -2, -2)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText((m.name:gsub("^SCUI ", ""))) -- (brackets: gsub also returns a count)
        GameTooltip:AddLine(m.tip, 1, 1, 1, true)
        GameTooltip:AddLine("Keys: the game's Key Bindings, under StealthCombatUI. Drag the bar by its edge.", 0.6, 0.8, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function BuildBar()
    bar = CreateFrame("Frame", "SCUI_BRDPickBar", UIParent)
    bar:SetSize(100, 52)
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", bar.StartMoving)
    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        DB().barPoint = { point, x, y }
    end)
    local p = DB().barPoint
    if p then bar:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 230) end
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.03, 0.04, 0.07, 0.85)
    R.pickBtn = BarButton("pick", "SCUI_BRDPick", 6)
    R.sapBtn = BarButton("sap", "SCUI_BRDPickSap", 54)
    bar:Hide()
    R.bar = bar
end

local function KeyText(name)
    if not GetBindingKey then return "" end
    local ok, k = pcall(GetBindingKey, "CLICK " .. name .. ":LeftButton")
    return ok and k and GetBindingText and select(2, pcall(GetBindingText, k, true)) or (ok and k) or ""
end

-- Show the bar (and make its keys work) only in BRD, and never change it mid-fight.
local function SetBar(on)
    if InCombatLockdown and InCombatLockdown() then pendingBar = on return end
    pendingBar = nil
    if not bar then
        if not on then return end
        BuildBar()
    end
    for _, b in ipairs({ R.pickBtn, R.sapBtn }) do
        b:SetAttribute("type", on and "macro" or nil)
        b.key:SetText(KeyText(b == R.pickBtn and "SCUI_BRDPick" or "SCUI_BRDPickSap"))
    end
    bar:SetShown(on)
end

ns.On("PLAYER_REGEN_ENABLED", function() if pendingBar ~= nil then SetBar(pendingBar) end end)
ns.On("UPDATE_BINDINGS", function() if bar and not (InCombatLockdown and InCombatLockdown()) then SetBar(bar:IsShown()) end end)

-- The route window used to make "SCUI Pick" and "SCUI Pick+Sap" macros; the bar replaces them, so
-- they're cleared away once.
function R.ClearOldMacros()
    if ns.charDB.brdOldMacrosGone or (InCombatLockdown and InCombatLockdown()) then return end
    if not (GetMacroIndexByName and DeleteMacro) then return end
    for _, name in ipairs({ "SCUI Pick+Sap", "SCUI Pick" }) do
        local ok, idx = pcall(GetMacroIndexByName, name)
        if ok and idx and idx > 0 then pcall(DeleteMacro, idx) end
    end
    ns.charDB.brdOldMacrosGone = true
end

-- === THE WINDOW ===============================================================

local f, dots, lines, labels, pulse, tick = nil, {}, {}, {}, 0, 0
local mobDots = {}
R.mobDots = mobDots

-- The mobs of stop i still to pick: { id, name, x, y }. Picks count by kind of mob, so with three
-- Soldiers and one picked, the first Soldier's spot is the one ticked off.
function R.Left(i)
    local s = flat[i]
    if not s or s.boss then return {} end
    local got = (State().got[i]) or {}
    local names = ROUTES.names or {}
    local seen, out = {}, {}
    for k, id in ipairs(s.ids) do
        seen[id] = (seen[id] or 0) + 1
        if seen[id] > (got[id] or 0) then
            local sp = s.spots and s.spots[k]
            out[#out + 1] = { id = id, name = names[id] or "a mob", x = sp and sp[1] or s.x, y = sp and sp[2] or s.y, k = k }
        end
    end
    return out
end

-- "2 Anvilrage Soldiers, Anvilrage Medic"
local function NameList(list)
    local count, order = {}, {}
    for _, m in ipairs(list) do
        if not count[m.name] then order[#order + 1] = m.name end
        count[m.name] = (count[m.name] or 0) + 1
    end
    local parts = {}
    for _, n in ipairs(order) do parts[#parts + 1] = count[n] > 1 and (count[n] .. " " .. n .. "s") or n end
    return table.concat(parts, ", ")
end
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

-- Map position of a world spot: north up, west left, in the world rect shown (view: the whole of
-- BRD, or the step you're on), or with no map pictures, the whole route fitted in.
local bounds        -- (worked out again for each route)
local view          -- the world rect shown: x0 north edge, x1 south, y0 west, y1 east (nil: fit it all)
-- The stacked 2.5D view (tilt3d, while it's drawn): BRD seen from above at a slant, turned by the
-- turn buttons, each floor a tilted sheet raised to its own height, so the floors stack up.
local TILT, LIFT = 0.55, 1.0 -- how flat the floors lie (1: straight down), and how far up a yard of height goes
local tilt3d -- { cx, cy, cz: the spot in the middle; c, s: the turn; S: map pixels a yard }
local function MapXY(x, y, z)
    if tilt3d then
        local P = tilt3d
        local east, north = P.cy - y, x - P.cx
        local u = east * P.c - north * P.s
        local v = east * P.s + north * P.c
        local up = v * TILT + ((z or P.cz) - P.cz) * LIFT
        return MAP_W / 2 + u * P.S, -MAP_H / 2 + up * P.S
    end
    if view then
        return (view.y0 - y) / (view.y0 - view.y1) * MAP_W, -(view.x0 - x) / (view.x0 - view.x1) * MAP_H
    end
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

-- === THE LIVE MAP ==============================================================
-- The game won't tell an addon where you are in BRD, but its own minimap knows: it draws BRD's floors
-- (the dungeon's minimap art, in the game's files) and your arrow. So the live map moves the game's
-- minimap into this window, big and square, and puts it back exactly as it was when you switch to
-- the route map, turn the map off, or leave BRD. (Idea from DungeonNav by smitrovic; written here.)
local docked -- the minimap's own place, saved while it's in the window
local function Undock()
    if not docked then return end
    local d = docked
    docked = nil
    pcall(Minimap.SetParent, Minimap, d.parent)
    pcall(Minimap.ClearAllPoints, Minimap)
    for _, pt in ipairs(d.points) do pcall(Minimap.SetPoint, Minimap, unpack(pt)) end
    if d.w and d.h then pcall(Minimap.SetSize, Minimap, d.w, d.h) end
    if d.strata then pcall(Minimap.SetFrameStrata, Minimap, d.strata) end
    if d.level then pcall(Minimap.SetFrameLevel, Minimap, d.level) end
    pcall(Minimap.SetMaskTexture, Minimap, d.mask or "Interface\\Masks\\CircleMaskScalable")
    if MinimapCluster and d.alpha then pcall(MinimapCluster.SetAlpha, MinimapCluster, d.alpha) end
    if d.zoom then pcall(Minimap.SetZoom, Minimap, d.zoom) end
end

local function Get(obj, m, ...)
    local fn = obj and obj[m]
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, obj, ...)
    if ok then return a, b end
end

local function Dock()
    if docked or not f or not f.map or not Minimap then return end
    local d = { parent = Get(Minimap, "GetParent"), points = {} }
    for i = 1, Get(Minimap, "GetNumPoints") or 0 do
        local pt = { pcall(Minimap.GetPoint, Minimap, i) }
        if table.remove(pt, 1) and pt[1] then d.points[#d.points + 1] = pt end
    end
    d.w, d.h = Get(Minimap, "GetSize")
    d.strata, d.level = Get(Minimap, "GetFrameStrata"), Get(Minimap, "GetFrameLevel")
    d.mask, d.zoom = Get(Minimap, "GetMaskTexture"), Get(Minimap, "GetZoom")
    if type(d.mask) ~= "string" then d.mask = nil end
    d.alpha = MinimapCluster and Get(MinimapCluster, "GetAlpha")
    docked = d
    local side = math.min(MAP_W, MAP_H)
    pcall(Minimap.SetParent, Minimap, f.map)
    pcall(Minimap.ClearAllPoints, Minimap)
    pcall(Minimap.SetPoint, Minimap, "CENTER", f.map, "CENTER", 0, 0)
    pcall(Minimap.SetSize, Minimap, side, side)
    pcall(Minimap.SetFrameStrata, Minimap, f:GetFrameStrata() or "MEDIUM")
    pcall(Minimap.SetFrameLevel, Minimap, (f.map:GetFrameLevel() or 1) + 5)
    pcall(Minimap.SetMaskTexture, Minimap, "Interface\\Buttons\\WHITE8x8")
    -- the empty frame, zone text and buttons the minimap leaves behind
    if MinimapCluster then pcall(MinimapCluster.SetAlpha, MinimapCluster, 0) end
    -- nudge the zoom so the minimap redraws at its new size
    local z = d.zoom
    if z and Minimap.SetZoom then
        local most = (Get(Minimap, "GetZoomLevels") or 1) - 1
        pcall(Minimap.SetZoom, Minimap, z > 0 and z - 1 or math.min(most, z + 1))
        pcall(Minimap.SetZoom, Minimap, z)
    end
end

function R.Live() return DB().live == true and not DB().mapOff end

-- The position finder runs while the route map is up (it borrows the quest arrow while it reads, so
-- not on the live map, with the map off, or out of BRD), starting from the pack you're heading for.
function R.UpdateLocator()
    local Loc = ns.BRDLocate
    if not Loc then return end
    local on = (f and f:IsShown() and InBRD() and not DB().mapOff and not R.Live()) and true or false
    local was = Loc.active
    Loc.active = on
    if was and not on then Loc.Tick() end -- gives the quest arrow back mid-read
    local s = flat[State().at]
    if s then Loc.guess = { x = s.x, y = s.y, z = s.z } end
end

-- Map on or off, live or route: set the window to match.
local function ApplyMap()
    if not f then return end
    local off = DB().mapOff and true or false
    for _, part in ipairs(f.foldable or {}) do part:SetShown(not off) end
    if off and f.checkPanel then f.checkPanel:Hide() end
    f:SetHeight(off and 34 or H)
    if f.mapBtn then f.mapBtn:SetText(off and "Map on" or "Map off") end
    if f.liveBtn then f.liveBtn:SetText(R.Live() and "Route map" or "Live map") end
    if f:IsShown() and R.Live() then Dock() else Undock() end
    R.UpdateLocator()
end

R.MapXY = function(x, y, z) return MapXY(x, y, z) end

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
    f.switch:SetPoint("TOPRIGHT", -8, -26)
    f.viewBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.viewBtn:SetSize(96, 20)
    f.viewBtn:SetPoint("RIGHT", f.switch, "LEFT", -4, 0)
    f.viewBtn:SetScript("OnClick", function() R.SetView(R.View() == "step" and "route" or "step") end)
    f.switch:SetScript("OnClick", function() R.SetRoute(R.NextRoute()) end)

    -- the map
    local map = CreateFrame("Frame", nil, f)
    map:SetSize(MAP_W, MAP_H)
    map:SetPoint("TOP", 0, -50)
    map:SetFrameLevel((f:GetFrameLevel() or 1) + 4)
    -- under the route: the background and BRD's own map pictures, in a frame that cuts them off at
    -- the map's edges (the route's marks stay on top, on the map itself)
    local under = CreateFrame("Frame", nil, f)
    under:SetAllPoints(map)
    under:SetFrameLevel((f:GetFrameLevel() or 1) + 1)
    under:SetClipsChildren(true)
    local mbg = under:CreateTexture(nil, "BACKGROUND", nil, -8)
    mbg:SetAllPoints()
    mbg:SetColorTexture(0.06, 0.08, 0.13, 1)
    R.tileFrame = CreateFrame("Frame", nil, under)
    R.tileFrame:SetAllPoints(under)
    map:HookScript("OnShow", function() under:Show() end)
    map:HookScript("OnHide", function() under:Hide() end)
    f.mapUnder = under
    f.map = map
    -- where you start (the instance entrance) and where you end (the last group, then back out)
    local function Mark(r, g, b, text)
        local ring = map:CreateTexture(nil, "ARTWORK", nil, -2) -- under the route's dots, so a dot still shows inside
        ring:SetTexture(DOT)
        ring:SetSize(18, 18)
        ring:SetVertexColor(r, g, b)
        local hole = map:CreateTexture(nil, "ARTWORK", nil, -1)
        hole:SetTexture(DOT)
        hole:SetSize(9, 9)
        hole:SetVertexColor(0.05, 0.06, 0.1)
        hole:SetPoint("CENTER", ring, "CENTER")
        local label = map:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetTextColor(r, g, b)
        label:SetShadowOffset(1, -1)
        label:SetText(text)
        label:SetPoint("LEFT", ring, "RIGHT", 2, 0)
        return ring, label
    end
    R.startMark, R.startLabel = Mark(0.45, 0.92, 0.5, "Start")
    R.endMark, R.endLabel = Mark(0.98, 0.42, 0.4, "End")
    R.startLine = map:CreateLine(nil, "ARTWORK")
    R.startLine:SetThickness(2.5)
    R.startLine:SetColorTexture(0.45, 0.92, 0.5, 0.9)
    R.exitLine = map:CreateLine(nil, "BORDER")
    R.exitLine:SetThickness(1.5)
    R.exitLine:SetColorTexture(0.98, 0.42, 0.4, 0.45)

    R.arrow = map:CreateTexture(nil, "OVERLAY")
    R.arrow:SetTexture(ARROW)
    R.arrow:SetSize(20, 20)
    R.arrow:Hide()
    map:SetClipsChildren(true)
    -- the stacked view's buttons, in the map's top corner: Flat (or 3D), and turn it either way
    local function MapButton(text, w, onClick)
        local b = CreateFrame("Button", nil, map, "UIPanelButtonTemplate")
        b:SetSize(w, 18)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        return b
    end
    f.flatBtn = MapButton("Flat", 40, function()
        DB().flat = not DB().flat
        R.DrawMap()
        R.Refresh()
    end)
    f.flatBtn:SetPoint("TOPLEFT", map, "TOPLEFT", 4, -4)
    f.turnL = MapButton("<", 22, function() DB().turn = ((DB().turn or 0) + 45) % 360 R.DrawMap() R.Refresh() end)
    f.turnL:SetPoint("LEFT", f.flatBtn, "RIGHT", 2, 0)
    f.turnR = MapButton(">", 22, function() DB().turn = ((DB().turn or 0) - 45) % 360 R.DrawMap() R.Refresh() end)
    f.turnR:SetPoint("LEFT", f.turnL, "RIGHT", 2, 0)
    -- what the game lets an addon see in here: a short check, its results over the map (BRDCheck.lua)
    f.checkBtn = MapButton("Check game", 84, function() R.Check() end)
    f.checkBtn:SetPoint("TOPRIGHT", map, "TOPRIGHT", -4, -4)
    f.checkBtn:SetFrameLevel((map:GetFrameLevel() or 1) + 12) -- (over the live map too)
    f.checkBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Check what the game allows")
        GameTooltip:AddLine("Tests, in a few seconds, each way this window could find where you are in here, and shows what works. Ping a mob while it runs to test pings too. Not in a fight.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    f.checkBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- how it knows where you are, along the map's bottom edge
    f.method = map:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.method:SetPoint("BOTTOMLEFT", map, "BOTTOMLEFT", 6, 5)
    f.method:SetWidth(MAP_W - 12)
    f.method:SetJustifyH("LEFT")
    f.method:SetShadowOffset(1, -1)
    -- the room you're in (when that's all that's known): soft glows over it, and over the likely pack
    R.roomMarks = {}
    for i = 1, 5 do
        local g = map:CreateTexture(nil, "ARTWORK", nil, -4)
        g:SetTexture(DOT)
        g:SetBlendMode("ADD")
        g:Hide()
        R.roomMarks[i] = g
    end
    -- you, where your spot is known but not which way you face
    R.youDot = map:CreateTexture(nil, "OVERLAY")
    R.youDot:SetTexture(DOT)
    R.youDot:SetSize(12, 12)
    R.youDot:SetVertexColor(0.55, 0.85, 1)
    R.youDot:Hide()
    function R.ShowTurn(on)
        f.turnL:SetShown(on)
        f.turnR:SetShown(on)
        f.flatBtn:SetText(on and "Flat" or "3D")
    end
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
    f.heading = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.heading:SetPoint("TOPLEFT", f.next, "BOTTOMLEFT", 0, -6)
    f.heading:SetWidth(MAP_W)
    f.heading:SetJustifyH("LEFT")
    f.entries = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.entries:SetPoint("BOTTOMLEFT", 12, 74)
    f.clock = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.clock:SetPoint("BOTTOMLEFT", 12, 56)
    local ml = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.ml = ml
    ml:SetPoint("BOTTOMLEFT", 12, 96)
    ml:SetTextColor(0.65, 0.7, 0.8)
    ml:SetText("Pick bar: in BRD only. Keys: Key Bindings, StealthCombatUI.")
    f.tally = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.tally:SetPoint("BOTTOMLEFT", 12, 38)
    f.back = Button("Back", function() R.Jump(State().at - 1) end)
    f.back:SetPoint("BOTTOMLEFT", 10, 10)
    f.skip = Button("Skip", function() R.Jump(State().at + 1) end)
    f.skip:SetPoint("BOTTOM", 0, 10)
    f.restart = Button("Restart", function() R.Restart() end)
    -- live map or route map, and the whole map off (a normal BRD run): a small bar stays to turn it on
    f.liveBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.liveBtn:SetSize(84, 20)
    f.liveBtn:SetPoint("RIGHT", f.viewBtn, "LEFT", -4, 0)
    f.liveBtn:SetScript("OnClick", function() DB().live = not R.Live() ApplyMap() end)
    f.mapBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    f.mapBtn:SetSize(70, 18)
    f.mapBtn:SetPoint("TOPRIGHT", -8, -7)
    f.mapBtn:SetScript("OnClick", function()
        DB().mapOff = not DB().mapOff
        ApplyMap()
        pcall(R.MarkPlates)
    end)
    f.foldable = { f.map, f.mapUnder, f.switch, f.viewBtn, f.liveBtn, f.step, f.tip, f.next, f.heading, f.entries,
        f.clock, f.ml, f.tally, f.back, f.skip, f.restart }
    f.restart:SetPoint("BOTTOMRIGHT", -10, 10)

    -- the stop you're heading for glows
    f:SetScript("OnUpdate", function(_, elapsed)
        if ns.BRDLocate and ns.BRDLocate.active then ns.BRDLocate.Tick() end
        pulse = pulse + elapsed
        R.Walk(elapsed)
        local d = dots[State().at]
        if d then d:SetAlpha(0.65 + 0.35 * math.sin(pulse * 4)) end
        tick = tick + elapsed
        if tick >= 0.2 then
            tick = 0
            R.Heading()
            pcall(R.MarkPlates)
            local fl = Floor()
            if fl and fl ~= floorDrawn then R.DrawMap() R.Refresh() end
            R.Clock()
        end
    end)
    R.frame = f
end

-- === THE GAME'S MAP ===========================================================

R.art = {}

Floor = function()
    local M = C_Map
    if not (M and M.GetBestMapForUnit) then return nil end
    local ok, id = pcall(M.GetBestMapForUnit, "player")
    return ok and Known(id) or nil
end

-- The step you're on, with where you come in from: the area the map zooms to.
local drawnStep
R.DrawMap = function() R.DrawMapOnly() if R.DrawMobs then R.DrawMobs() end end

local function StepPoints()
    local at = math.min(State().at, #flat)
    local here = flat[at]
    if not here then return nil end
    drawnStep = here.step
    local pts = {}
    for i, st in ipairs(flat) do
        if st.step == here.step then
            pts[#pts + 1] = st
            if #pts == 1 then
                local prev = flat[i - 1]
                local ent = ROUTES.entrance
                pts[#pts + 1] = prev or (ent and { x = ent[1], y = ent[2] })
            end
        end
    end
    return pts
end

local function StepView()
    local pts = StepPoints()
    if not pts then return nil end
    local x0, x1, y0, y1 = -math.huge, math.huge, -math.huge, math.huge
    for _, p in ipairs(pts) do
        x0, x1 = math.max(x0, p.x), math.min(x1, p.x)
        y0, y1 = math.max(y0, p.y), math.min(y1, p.y)
    end
    local cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    local hw = math.max(40, math.max((y0 - y1) / 2, (x0 - x1) / 2 * MAP_W / MAP_H) + 25)
    local hh = hw * MAP_H / MAP_W
    return { x0 = cx + hh, x1 = cx - hh, y0 = cy + hw, y1 = cy - hw }
end

local mapSource
function R.MapSource() return mapSource end

-- All of BRD, square, with a little room round it.
local function WholeView(T)
    local cx, cy = (T.north + T.south) / 2, (T.west + T.east) / 2
    local half = math.max(T.north - T.south, (T.west - T.east) * MAP_H / MAP_W) / 2 + 8
    local hw = half * MAP_W / MAP_H
    return { x0 = cx + half, x1 = cx - half, y0 = cy + hw, y1 = cy - hw }
end

-- BRD, drawn by the game from its own minimap pictures of the dungeon (BRDTileData.lua lists each
-- picture's file number and where it lies; nothing of the pictures is in this addon). Whole route
-- shows all of BRD; This step zooms to the step. The floor of the pack you're on is in full, the
-- rooms above and below it dimmed. Returns whether it drew.
-- The stacked view is drawn by moving each picture's four corners (the game's SetVertexOffset);
-- without that, or with Flat chosen, the flat map.
function R.ThreeD()
    if DB().flat then return false end
    local t = R.art[1] or (R.tileFrame and R.tileFrame:CreateTexture(nil, "BACKGROUND"))
    if t and not R.art[1] then t:Hide() R.art[1] = t end
    return t ~= nil and type(t.SetVertexOffset) == "function"
end

-- Where the stacked view looks: the step you're on (This step), or all of BRD (Whole route).
local function Tilt3D(T)
    local a = math.rad(DB().turn or 0)
    local P = { c = math.cos(a), s = math.sin(a) }
    local pts = R.View() == "step" and StepPoints() or nil
    local zs = {}
    if pts and #pts > 0 then
        local sx, sy = 0, 0
        for _, p in ipairs(pts) do
            sx, sy = sx + p.x, sy + p.y
            if p.z then zs[#zs + 1] = p.z end
        end
        P.cx, P.cy = sx / #pts, sy / #pts
        local r = 40
        for _, p in ipairs(pts) do r = math.max(r, math.sqrt((p.x - P.cx) ^ 2 + (p.y - P.cy) ^ 2) + 25) end
        P.S = MAP_W / (2 * r)
    else
        P.cx, P.cy = (T.north + T.south) / 2, (T.west + T.east) / 2
        for _, s in ipairs(flat) do zs[#zs + 1] = s.z end
        P.S = MAP_W / (math.max(T.north - T.south, T.west - T.east) * 1.02)
    end
    table.sort(zs)
    P.cz = zs[math.ceil(#zs / 2)] or -60
    return P
end

local function LieFlat(tex)
    if tex.SetVertexOffset and tex.tilted then
        for i = 1, 4 do tex:SetVertexOffset(i, 0, 0) end
        tex.tilted = nil
    end
end

local function DrawArt()
    for _, t in ipairs(R.art) do t:Hide() end
    mapSource, view, tilt3d = nil, nil, nil
    floorDrawn = Floor()
    local T = ns.BRD_TILES
    if not (T and T.tiles and #T.tiles > 0 and R.tileFrame) then return false end
    MAP_H = MAP_W
    f.map:SetSize(MAP_W, MAP_H)
    f:SetHeight(H - 200 + MAP_H)
    local here = flat[math.min(State().at, #flat)]
    local z = here and here.z
    local n = 0
    if R.ThreeD() then
        tilt3d = Tilt3D(T)
        local packZ = (R.View() == "step" and z) or tilt3d.cz
        for _, tl in ipairs(T.tiles) do
            local fz = tl[9] or tl[6]
            local ux, uy = MapXY(tl[2], tl[3], fz)
            local lx, ly = MapXY(tl[2] - tl[4], tl[3], fz)
            local rx, ry = MapXY(tl[2], tl[3] - tl[5], fz)
            local bx, by = MapXY(tl[2] - tl[4], tl[3] - tl[5], fz)
            local l, r = math.min(ux, lx, rx, bx), math.max(ux, lx, rx, bx)
            local t, b = math.max(uy, ly, ry, by), math.min(uy, ly, ry, by)
            if r > 0 and l < MAP_W and t > -MAP_H and b < 0 and r - l > 0.5 and t - b > 0.5 then
                n = n + 1
                local tex = R.art[n]
                if not tex then
                    tex = R.tileFrame:CreateTexture(nil, "BACKGROUND")
                    R.art[n] = tex
                end
                -- lower floors first, the ones above drawn over them
                tex:SetDrawLayer("BACKGROUND", math.max(-8, math.min(7, math.floor((fz + 130) / 20) - 8)))
                tex:SetTexture(tl[1])
                tex:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
                tex:ClearAllPoints()
                tex:SetPoint("TOPLEFT", R.tileFrame, "TOPLEFT", l, t)
                tex:SetSize(r - l, t - b)
                tex:SetVertexOffset(1, ux - l, uy - t)
                tex:SetVertexOffset(2, lx - l, ly - b)
                tex:SetVertexOffset(3, rx - r, ry - t)
                tex:SetVertexOffset(4, bx - r, by - b)
                tex.tilted = true
                -- floors above the pack you're on see-through (the route under them shows), far below dimmed
                local above, below = fz > packZ + 20, fz < packZ - 30
                tex:SetAlpha(above and 0.3 or 1)
                tex.dimmed = (above or below) or nil
                if below then tex:SetVertexColor(0.55, 0.55, 0.6) else tex:SetVertexColor(1, 1, 1) end
                tex:Show()
            end
        end
        mapSource = "tiles"
        if R.ShowTurn then R.ShowTurn(true) end
        return true
    end
    if R.ShowTurn then R.ShowTurn(false) end
    view = (R.View() == "step" and StepView()) or WholeView(T)
    for _, tl in ipairs(T.tiles) do
        -- { file, north edge x, west edge y, yards south, yards east, floor z low, z high, layer }
        local l, t = MapXY(tl[2], tl[3])
        local r, b = MapXY(tl[2] - tl[4], tl[3] - tl[5])
        if r > 0 and l < MAP_W and t > -MAP_H and b < 0 then
            n = n + 1
            local tex = R.art[n]
            if not tex then
                tex = R.tileFrame:CreateTexture(nil, "BACKGROUND")
                R.art[n] = tex
            end
            LieFlat(tex)
            tex:SetAlpha(1)
            tex:SetDrawLayer("BACKGROUND", tl[8]) -- caverns first, the rooms in them on top
            tex:SetTexture(tl[1])
            -- the game lays these pictures a quarter turn round: corners UL, LL, UR, LR of the picture
            tex:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT", R.tileFrame, "TOPLEFT", l, t)
            tex:SetSize(r - l, t - b)
            local off = z and (z < tl[6] - 12 or z > tl[7] + 12) or false
            tex.dimmed = off or nil
            if off then tex:SetVertexColor(0.4, 0.4, 0.45) else tex:SetVertexColor(1, 1, 1) end
            tex:Show()
        end
    end
    mapSource = "tiles"
    return true
end

-- === WHICH WAY YOU'RE GOING ===================================================

-- The game hides where you are in dungeons, so it's worked out from how you walk: from the group
-- you last picked (you were right beside it), along the way you face, at the speed you move. Each
-- pick puts it back on that group, so it never drifts far.
local lastPick, est
function R.Stop(i) return flat[i] end
function R.SetLastPick(i)
    lastPick = i
    est = flat[i] and { x = flat[i].x, y = flat[i].y } or nil
end
function R.Estimate() if est then return est.x, est.y end end

-- === WHAT THE GAME ALLOWS =====================================================
-- The Check game button runs BRDCheck: a few seconds, a line saying what it's on, then a list over
-- the map of what works in here. Each result is kept in your saved variables too.
local VERDICT_LOOK = {
    works      = { "WORKS",   "|cff7dff8a" },
    hidden     = { "HIDDEN",  "|cffffc24a" },
    blocked    = { "BLOCKED", "|cffff6a5a" },
    missing    = { "MISSING", "|cff9aa3b5" },
    ["not seen"] = { "NOT SEEN", "|cff9aa3b5" },
    skipped    = { "SKIPPED", "|cff9aa3b5" },
}

local function CheckPanel()
    if f.checkPanel then return f.checkPanel end
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", f.map, "TOPLEFT", 0, 0)
    p:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 36)
    p:SetFrameLevel((f.map:GetFrameLevel() or 1) + 20)
    p:EnableMouse(true)
    local bg = p:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.02, 0.025, 0.04, 0.96)
    local rule = p:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 0, 0)
    rule:SetPoint("TOPRIGHT", 0, 0)
    rule:SetHeight(2)
    rule:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.8)
    p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.title:SetPoint("TOPLEFT", 10, -10)
    p.title:SetText("What the game allows in here")
    p.sub = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    p.sub:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -4)
    p.sub:SetWidth(MAP_W - 20)
    p.sub:SetJustifyH("LEFT")
    p.sub:SetTextColor(0.65, 0.7, 0.8)
    p.rows = {}
    -- the rows scroll (mouse wheel) inside the panel, so a long list never runs off the window,
    -- however big the window is scaled
    p.scroll = CreateFrame("ScrollFrame", nil, p)
    p.scroll:SetPoint("TOPLEFT", p.sub, "BOTTOMLEFT", 0, -8)
    p.scroll:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -8, 32)
    p.scroll:SetClipsChildren(true)
    p.content = CreateFrame("Frame", nil, p.scroll)
    p.content:SetSize(MAP_W - 28, 1)
    p.scroll:SetScrollChild(p.content)
    p.scroll:EnableMouseWheel(true)
    p.more = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    p.more:SetPoint("BOTTOM", 0, 10)
    p.more:SetText("scroll for more")
    p.more:Hide()
    -- "scroll for more" while there's more below; gone at the end
    local function More(self, range)
        range = range or self:GetVerticalScrollRange() or 0
        p.more:SetShown(range > 1 and (self:GetVerticalScroll() or 0) < range - 1)
    end
    p.scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange() or 0
        local v = (self:GetVerticalScroll() or 0) - delta * 30
        self:SetVerticalScroll(math.max(0, math.min(range, v)))
        More(self, range)
    end)
    p.scroll:SetScript("OnVerticalScroll", function(self) More(self) end)
    p.scroll:SetScript("OnScrollRangeChanged", function(self, _, yRange) More(self, yRange) end)
    p.close = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    p.close:SetSize(70, 20)
    p.close:SetPoint("BOTTOMRIGHT", -6, 6)
    p.close:SetText("Close")
    p.close:SetScript("OnClick", function() p:Hide() end)
    p.again = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    p.again:SetSize(96, 20)
    p.again:SetPoint("BOTTOMLEFT", 6, 6)
    p.again:SetText("Check again")
    p.again:SetScript("OnClick", function() R.Check() end)
    p:Hide()
    f.checkPanel = p
    return p
end

local function Row(p, i)
    local r = p.rows[i]
    if r then return r end
    r = {}
    local c = p.content
    r.tag = c:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.tag:SetWidth(62)
    r.tag:SetJustifyH("RIGHT")
    r.text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.text:SetWidth(MAP_W - 100)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(true)
    if i == 1 then
        r.text:SetPoint("TOPLEFT", c, "TOPLEFT", 68, 0)
    else
        r.text:SetPoint("TOPLEFT", p.rows[i - 1].text, "BOTTOMLEFT", 0, -5)
    end
    r.tag:SetPoint("TOPRIGHT", r.text, "TOPLEFT", -6, 0)
    p.rows[i] = r
    return r
end

-- Show a check's results (or the progress line while it runs).
function R.ShowCheck(res, progress)
    -- not over the folded bar (Map off), nor with the window away
    if not (f and f:IsShown()) or DB().mapOff then
        if f and f.checkPanel then f.checkPanel:Hide() end
        return
    end
    local p = CheckPanel()
    p:Show()
    for _, r in ipairs(p.rows) do r.tag:Hide() r.text:Hide() end
    if progress then
        p.sub:SetText(progress)
        p.again:Hide()
        return
    end
    p.again:Show()
    if not res then p.sub:SetText("") return end
    local where = res.inBRD and "in Blackrock Depths" or res.inInstance and ("in " .. tostring(res.where))
        or "|cffffb050not in an instance|r: this is what the open world allows, not BRD"
    p.sub:SetText(("Game %s, %s, %s.%s"):format(tostring(res.build), tostring(res.date), where,
        res.error and ("\n|cffff6a5a" .. res.error .. "|r") or ""))
    for i, it in ipairs(res.items) do
        local r = Row(p, i)
        local look = VERDICT_LOOK[it.verdict] or { tostring(it.verdict):upper(), "|cffffffff" }
        r.tag:SetText(look[2] .. look[1] .. "|r")
        r.text:SetText(("|cffffd100%s|r\n%s"):format(it.label, it.say))
        r.tag:Show()
        r.text:Show()
    end
    -- the list's full height, so all of it can be scrolled to (nothing cut short)
    local total = 0
    for i = 1, #res.items do
        local h = p.rows[i].text:GetStringHeight()
        total = total + ((type(h) == "number" and not ns.IsSecret(h)) and h or 26) + 5
    end
    p.content:SetHeight(math.max(1, total))
    p.scroll:SetVerticalScroll(0)
end

function R.Check()
    local C = ns.BRDCheck
    if not C then return end
    if C.Running() then R.ShowCheck(nil, C.Progress()) return end
    local okStart, why = C.Start(function(res)
        R.ShowCheck(res)
        if ns.BRDLocate then ns.BRDLocate.Reset() end -- (start the finder afresh with what's allowed now)
    end, function(text) R.ShowCheck(nil, text) end)
    if not okStart then
        R.ShowCheck(C.Last())
        if f.checkPanel and f.checkPanel:IsShown() then f.checkPanel.sub:SetText("|cffff6a5a" .. tostring(why) .. "|r") end
    end
end

-- === THE ROOM YOU'RE IN =======================================================
-- When neither live way works, the room name over the minimap, the mobs in view and the bosses down
-- this run say roughly where you are (BRDRooms.lua). Not worked out in a fight (kept as it was).
local roomGuess
function R.RoomGuess() return roomGuess end

local function GuessRoom()
    local Rooms = ns.BRDRooms
    if not Rooms then return nil end
    if InCombatLockdown and InCombatLockdown() then return roomGuess end
    local st = State()
    local killed = {}
    for i, g in pairs(st.got) do if g.killed then killed[i] = true end end
    roomGuess = Rooms.Guess(flat, st.at, killed, Rooms.PlateIDs(), Rooms.Text())
    return roomGuess
end

local GLOW_MAX = 140 -- the widest a room's glow gets, in map pixels

local function HideRoom()
    for _, g in ipairs(R.roomMarks or {}) do g:Hide() end
end

local function DrawRoom(guess)
    HideRoom()
    if not (guess and R.roomMarks) then return end
    local n = 0
    local boxes = guess.room and ns.BRDRooms.Boxes(guess.room, flat) or {}
    for _, b in ipairs(boxes) do
        if n >= #R.roomMarks - 1 then break end
        local cx, cy, cz = (b[2] + b[3]) / 2, (b[4] + b[5]) / 2, (b[6] + b[7]) / 2
        local mx, my = MapXY(cx, cy, cz)
        local ex, ey = MapXY(b[3], b[5], cz)
        -- (capped: the big caverns' boxes would wash the whole map out)
        local size = math.max(16, math.min(GLOW_MAX, 2 * math.sqrt((ex - mx) ^ 2 + (ey - my) ^ 2)))
        n = n + 1
        local g = R.roomMarks[n]
        g:ClearAllPoints()
        g:SetPoint("CENTER", f.map, "TOPLEFT", mx, my)
        g:SetSize(size, size)
        g:SetVertexColor(1, 0.62, 0.2)
        g:SetAlpha(size >= GLOW_MAX and 0.18 or 0.28)
        g:Show()
    end
    local s = guess.stop and flat[guess.stop]
    if s then
        local g = R.roomMarks[#R.roomMarks]
        local mx, my = MapXY(s.x, s.y, s.z)
        g:ClearAllPoints()
        g:SetPoint("CENTER", f.map, "TOPLEFT", mx, my)
        g:SetSize(34, 34)
        g:SetVertexColor(1, 0.85, 0.35)
        g:SetAlpha(guess.seen > 0 and 0.75 or 0.4)
        g:Show()
    end
end

-- How it knows where you are, in plain words (the line along the map's bottom).
local function MethodLine(source, guess)
    if source == "found" or source == "game" then return "|cff7dff8aLive position|r" end
    if R.Live() then return "|cff9aa3b5Live map:|r the game's own map and arrow" end
    if source == "room" and guess then
        local s = guess.stop and flat[guess.stop]
        local near = s and guess.seen > 0 and (", by pack %d"):format(s.index) or ""
        return ("|cffffc24aRoom:|r %s%s"):format(guess.room or "?", near)
    end
    local Loc = ns.BRDLocate
    local m = Loc and Loc.active and Loc.Method()
    if (m == "pin" or m == "taxi") and Loc.Status() ~= "nomarker" then return "|cff9aa3b5Finding your spot...|r" end
    return "|cffff6a5aNo position:|r press Check game to see what the game allows"
end

-- === WHERE YOU ARE ============================================================
-- The game hides your position and facing in BRD; the built-in position finder (BRDLocate.lua) works
-- them out from where the game's navigation marker shows flight points on screen.
local function FromLocator()
    local Loc = ns.BRDLocate
    if not Loc then return nil end
    local x, y, face, age, z = Loc.Fix()
    if x and age and age <= 10 then return x, y, face, z end
end

local posSource
function R.PositionSource() return posSource end

local function Facing()
    if GetPlayerFacing then
        local ok, a = pcall(GetPlayerFacing)
        a = ok and Known(a)
        if type(a) == "number" then return a end
    end
    return dnFix and dnFix.face or nil
end

function R.Walk(dt)
    if not est or not GetUnitSpeed then return end
    local ok, speed = pcall(GetUnitSpeed, "player")
    speed = ok and Known(speed)
    if type(speed) ~= "number" or speed <= 0 then return end
    local facing = Facing()
    if not facing then return end
    est.x = est.x + math.cos(facing) * speed * dt -- facing 0 is north (+x), turning west (+y)
    est.y = est.y + math.sin(facing) * speed * dt
end

-- Where you are, when the game shows it: world x (north), y (west).
local function Where()
    if UnitPosition then
        local ok, x, y = pcall(UnitPosition, "player")
        if ok and Known(x) and Known(y) then return x, y end
    end
    if dnFix then return dnFix.x, dnFix.y end
end

local COMPASS = { "north", "northwest", "west", "southwest", "south", "southeast", "east", "northeast" }

function R.Heading()
    if not f then return end
    local st = State()
    local target = flat[st.at]
    R.UpdateLocator()
    local dx, dy, dface, dz = FromLocator()
    dnFix = dx and { x = dx, y = dy, face = dface, z = dz } or nil
    local facing = Facing()
    local x, y = Where()
    posSource = dnFix and x == dnFix.x and y == dnFix.y and "found" or (x and "game") or nil
    if dnFix and posSource == "found" then
        est = est or {}
        est.x, est.y = dnFix.x, dnFix.y -- so walking on from here starts from the real spot
    end
    if not x and est then x, y = est.x, est.y end
    local fromStop = not x
    if fromStop then
        local s = flat[lastPick or 0] or flat[st.at - 1]
        if s then x, y = s.x, s.y end
    end
    -- nothing live: the room you're in, as near as the room name and the mobs in view say
    local guess = nil
    if not posSource then
        guess = GuessRoom()
        if guess then posSource = "room" end
    end
    if f.method then f.method:SetText(MethodLine(posSource, guess)) end
    if posSource == "room" then DrawRoom(guess) else HideRoom() end
    if R.youDot then R.youDot:Hide() end
    if not (facing and x and target) then
        R.arrow:Hide()
        if R.guide then R.guide:Hide() end
        local Loc = ns.BRDLocate
        local hint = Loc and Loc.active and Loc.SAY[Loc.Status()] or ""
        if posSource == "found" and target and R.youDot then
            -- your spot, but not which way you face: a dot, and how far the next group is
            local mx, my = MapXY(x, y, (dnFix and dnFix.z) or target.z)
            R.youDot:ClearAllPoints()
            R.youDot:SetPoint("CENTER", f.map, "TOPLEFT", math.max(6, math.min(MAP_W - 6, mx)), math.min(-6, math.max(-MAP_H + 6, my)))
            R.youDot:Show()
            hint = ("You're at the blue dot (the game hides which way you face). Next group: %d yd."):format(
                math.floor(math.sqrt((target.x - x) ^ 2 + (target.y - y) ^ 2) + 0.5))
        elseif posSource == "room" and guess then
            local s = guess.stop and flat[guess.stop]
            local where = ("You're in %s"):format(guess.room or "a room the map doesn't know")
            if s and guess.seen > 0 then
                where = where .. (", by pack %d (its mobs are in view)"):format(s.index)
            elseif s then
                where = where .. (", most likely near pack %d"):format(s.index)
            end
            hint = where .. "." .. (hint ~= "" and ("\n" .. hint) or "")
        end
        f.heading:SetText(hint)
        return
    end
    local mx, my = MapXY(x, y, (dnFix and dnFix.z) or target.z)
    -- zoomed in on this step and you're farther off: the arrow waits on the map's edge
    mx = math.max(6, math.min(MAP_W - 6, mx))
    my = math.min(-6, math.max(-MAP_H + 6, my))
    R.arrow:ClearAllPoints()
    R.arrow:SetPoint("CENTER", f.map, "TOPLEFT", mx, my)
    R.arrow:SetRotation(facing)
    R.arrow:Show()
    local bearing = Atan2(target.y - y, target.x - x)
    local diff = (facing - bearing + math.pi) % (2 * math.pi) - math.pi
    local far = ""
    if not fromStop then
        far = (" %d yd away."):format(math.floor(math.sqrt((target.x - x) ^ 2 + (target.y - y) ^ 2) + 0.5))
    end
    local missed = (not fromStop) and R.MissedText(R.Missed(x, y)) or nil
    if missed then
        f.heading:SetText(missed)
    elseif math.abs(diff) <= math.pi / 4 then
        f.heading:SetText("|cff88ff88On course|r for the next group." .. far)
    else
        local i = math.floor((bearing % (2 * math.pi)) / (math.pi / 4) + 0.5) % 8 + 1
        f.heading:SetText(("|cffffb050Off course:|r the next group is %s%s (turn %s).%s"):format(COMPASS[i],
            fromStop and " of your last pick" or "", diff > 0 and "right" or "left", far))
    end
    R.Guide(x, y, facing, not fromStop, missed)
end

-- === THE GUIDE ARROW ===========================================================
-- A big arrow on screen that turns to show the way to go from where you face: to the pack you're
-- heading for, and once you're at it, to the nearest mob in it still to pick. When the pack's all
-- picked the route moves on, and so does the arrow. Only while your spot is known.
local function BuildGuide()
    local g = CreateFrame("Frame", "SCUI_BRDGuide", UIParent)
    g:SetSize(220, 96)
    g:SetFrameStrata("MEDIUM")
    g:SetClampedToScreen(true)
    g:SetMovable(true)
    g:EnableMouse(true)
    g:RegisterForDrag("LeftButton")
    g:SetScript("OnDragStart", g.StartMoving)
    g:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, gx, gy = self:GetPoint()
        DB().guidePoint = { point, gx, gy }
    end)
    ns.Scalable(g, "brdguide", function(point, gx, gy) DB().guidePoint = { point, gx, gy } end)
    local p = DB().guidePoint
    if p then g:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else g:SetPoint("TOP", UIParent, "TOP", 0, -140) end
    g.arrow = g:CreateTexture(nil, "ARTWORK")
    g.arrow:SetTexture(ARROW)
    g.arrow:SetSize(56, 56)
    g.arrow:SetPoint("TOP", 0, -2)
    g.text = g:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    g.text:SetPoint("TOP", g.arrow, "BOTTOM", 0, -2)
    g.text:SetWidth(220)
    g:Hide()
    R.guide = g
    return g
end

function R.Guide(x, y, facing, known, missed)
    local g = R.guide or BuildGuide()
    local st = State()
    local here = flat[st.at]
    if not (known and here and f and f:IsShown() and not DB().mapOff) then g:Hide() return end
    local tx, ty, label = here.x, here.y, nil
    local packDist = math.sqrt((here.x - x) ^ 2 + (here.y - y) ^ 2)
    if not here.boss and packDist <= 30 then
        local best, bd
        for _, m in ipairs(R.Left(st.at)) do
            local d = (m.x - x) ^ 2 + (m.y - y) ^ 2
            if not bd or d < bd then best, bd = m, d end
        end
        if best then tx, ty, label = best.x, best.y, ("Pack %d: %s"):format(here.index, best.name) end
    end
    label = label or (here.boss and ("|cffff5050Boss|r: " .. here.say:match("^[^:.]*")) or ("Pack %d"):format(here.index))
    local dist = math.floor(math.sqrt((tx - x) ^ 2 + (ty - y) ^ 2) + 0.5)
    g.arrow:SetRotation(Atan2(ty - y, tx - x) - facing)
    g.text:SetText(("%s  |cffffd100%d yd|r%s"):format(label, dist, missed and ("\n" .. missed) or ""))
    g:Show()
end

-- Once a session, on coming in: what the game lets the addon see in here.
local reported
local function Report()
    if reported then return end
    reported = true
    local x = Where()
    ns.Print(("BRD route: you're in Blackrock Depths (entry %d of %d this hour). The game shows your facing: %s. Your position: %s. Its own map of BRD: %s.")
        :format(#Entries(), ENTRIES, Facing() and "yes, the arrow on the map is you" or "no",
        x and "yes" or "hidden, so the arrow follows how you walk from each pick", mapSource == "atlas" and "not in this game's files, so the window shows Atlas's map of BRD"
        or mapSource == "drawn" and "not in this game's files, so the window shows a map drawn from where everything in BRD stands"
        or type(mapSource) == "number" and ("yes (map %d in the game's files), the route is drawn on it"):format(mapSource)
        or "none, a plain map instead"))
end

R.doorMarks = {}
local DOOR_LOOK = {
    open     = { icon = "Interface\\Icons\\INV_Misc_Key_03", r = 1, g = 0.82, b = 0.25 },
    avoid    = { icon = "Interface\\Buttons\\UI-GroupLoot-Pass-Up", r = 1, g = 0.35, b = 0.3 },
    optional = { icon = "Interface\\Icons\\INV_Box_02", r = 0.75, g = 0.75, b = 0.8 },
}

-- Draw the chosen route on the map: a dot per stop, a line between each, the step numbers.
function R.DrawMapOnly()
    if not f then return end
    local map = f.map
    bounds = nil
    if not DrawArt() then
        MAP_H = 200
        map:SetSize(MAP_W, MAP_H)
        f:SetHeight(H)
        if R.View() == "step" then view = StepView() end
    end
    for _, t in pairs(dots) do t:Hide() end
    for _, t in pairs(lines) do t:Hide() end
    for _, t in pairs(labels) do t:Hide() end
    local lastStep, nLabel = nil, 0
    for i, s in ipairs(flat) do
        local mx, my = MapXY(s.x, s.y, s.z)
        s.line = nil
        if i > 1 and map.CreateLine then
            local line = lines[i]
            if not line then
                line = map:CreateLine(nil, "BORDER")
                line:SetThickness(1.5)
                line:SetColorTexture(0.45, 0.5, 0.7, 0.55)
                lines[i] = line
            end
            local px, py = MapXY(flat[i - 1].x, flat[i - 1].y, flat[i - 1].z)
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
            n:SetShown(R.View() == "route")
        end
    end
    for i = #flat + 1, #dots do dots[i].done, dots[i].current = nil, nil end
    -- Start at the entrance, End at the last group, and the walk out again
    local ent = ROUTES.entrance
    if R.startMark and ent and flat[1] then
        local ex, ey = MapXY(ent[1], ent[2], ent[3] or flat[1].z)
        local fx, fy = MapXY(flat[1].x, flat[1].y, flat[1].z)
        local lx, ly = MapXY(flat[#flat].x, flat[#flat].y, flat[#flat].z)
        R.startMark:ClearAllPoints()
        R.startMark:SetPoint("CENTER", map, "TOPLEFT", ex, ey)
        R.startMark:Show()
        R.startLine:SetStartPoint("TOPLEFT", map, ex, ey)
        R.startLine:SetEndPoint("TOPLEFT", map, fx, fy)
        R.startLine:Show()
        R.endMark:ClearAllPoints()
        R.endMark:SetPoint("CENTER", map, "TOPLEFT", lx, ly)
        R.endMark:Show()
        R.exitLine:SetStartPoint("TOPLEFT", map, lx, ly)
        R.exitLine:SetEndPoint("TOPLEFT", map, ex, ey)
        R.exitLine:Show()
    end
    -- the doors on the way: gates to Pick Lock, the Shadowforge Lock to leave alone, coffers
    for _, d in ipairs(R.doorMarks) do d:Hide() d.label:Hide() end
    local n = 0
    for _, door in ipairs(ROUTES.doors or {}) do
        if door[7] and door[7][R.Route()] then
            n = n + 1
            local d = R.doorMarks[n]
            if not d then
                d = map:CreateTexture(nil, "OVERLAY", nil, 4)
                d:SetSize(14, 14)
                d.label = map:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                d.label:SetShadowOffset(1, -1)
                d.label:SetPoint("LEFT", d, "RIGHT", 2, 0)
                R.doorMarks[n] = d
            end
            local kind = DOOR_LOOK[door[6]] or DOOR_LOOK.open
            d:SetTexture(kind.icon)
            d.label:SetText(door[4])
            d.label:SetTextColor(kind.r, kind.g, kind.b)
            d.tip = door[5]
            local x, y = MapXY(door[1], door[2], door[3])
            d:ClearAllPoints()
            d:SetPoint("CENTER", map, "TOPLEFT", x, y)
            d:Show()
            d.label:Show()
        end
    end
end
function R.Count() return #flat end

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

-- The routes in turn: the 12-minute loop, the boss run, the full lap.
function R.NextRoute()
    local order, cur = ROUTES.order, R.Route()
    for i, k in ipairs(order) do if k == cur then return order[i % #order + 1] end end
    return order[1]
end

function R.SetRoute(key)
    if not ROUTES[key] then return end
    DB().route = key
    Flatten()
    R.DrawMap()
    R.Restart()
end

R.nums = {}

-- Every mob of this step on the map, each where it stands: picked ones greyed.
function R.DrawMobs()
    if not f or not f.map then return end
    for _, d in pairs(mobDots) do d:Hide() end
    local st = State()
    local here = flat[st.at]
    if not here then return end
    local n = 0
    for i, s in ipairs(flat) do
        if s.step == here.step and not s.boss and s.spots then
            local left = {}
            for _, m in ipairs(R.Left(i)) do left[m.k] = true end
            for k, sp in ipairs(s.spots) do
                n = n + 1
                local d = mobDots[n]
                if not d then
                    d = f.map:CreateTexture(nil, "ARTWORK", nil, -3)
                    d:SetTexture(DOT)
                    d:SetSize(5, 5)
                    mobDots[n] = d
                end
                local mx, my = MapXY(sp[1], sp[2], sp[3] or s.z)
                d:ClearAllPoints()
                d:SetPoint("CENTER", f.map, "TOPLEFT", mx, my)
                d.picked = not left[k]
                if d.picked then d:SetVertexColor(0.45, 0.45, 0.5) d:SetAlpha(0.6)
                elseif i == st.at then d:SetVertexColor(1, 0.35, 0.3) d:SetAlpha(1)
                else d:SetVertexColor(0.95, 0.6, 0.4) d:SetAlpha(0.85) end
                d:Show()
            end
        end
    end
end

-- Stops of this step you walked past with mobs left (not ones you skipped), and, when you're
-- standing at the next pack with this one unfinished, this one.
function R.Missed(x, y)
    local st = State()
    local here = flat[st.at]
    local out = {}
    if not here then return out end
    for j = 1, st.at - 1 do
        local s = flat[j]
        if s.step == here.step and not s.boss and not (st.skipped and st.skipped[j]) and #R.Left(j) > 0 and st.got[j] then
            out[#out + 1] = j
        end
    end
    local nxt = flat[st.at + 1]
    if x and nxt and not here.boss and #R.Left(st.at) > 0
        and (nxt.x - x) ^ 2 + (nxt.y - y) ^ 2 < 15 * 15 and (here.x - x) ^ 2 + (here.y - y) ^ 2 > 15 * 15 then
        out[#out + 1] = st.at
    end
    return out
end

function R.MissedText(list)
    if #list == 0 then return nil end
    local parts = {}
    for _, j in ipairs(list) do
        parts[#parts + 1] = ("Pack %d (%s)"):format(flat[j].index, NameList(R.Left(j)))
    end
    return "|cffff5050Missed:|r " .. table.concat(parts, "; ")
end

function R.Refresh()
    if not f then return end
    local st = State()
    local here = flat[st.at]
    if R.View() == "step" and here and here.step ~= drawnStep then R.DrawMap() end
    R.DrawMobs()
    for i = 1, #flat do
        local d, s = dots[i], flat[i]
        d.done, d.current, d.boss = i < st.at, i == st.at, s.boss
        if s.boss and i > st.at then
            d:SetSize(11, 11); d:SetVertexColor(1, 0.3, 0.25); d:SetAlpha(1)
        elseif i == st.at then
            d:SetSize(12, 12); d:SetVertexColor(GOLD[1], GOLD[2], GOLD[3]); d:SetAlpha(1)
        elseif i < st.at then
            d:SetSize(6, 6); d:SetVertexColor(0.45, 0.45, 0.5); d:SetAlpha(0.5)
        elseif here and s.step == here.step then
            d:SetSize(8, 8); d:SetVertexColor(1, 1, 1); d:SetAlpha(1)
        else
            d:SetSize(7, 7); d:SetVertexColor(0.55, 0.65, 0.9); d:SetAlpha(0.8)
        end
        if s.line then s.line:SetAlpha(i <= st.at and 0.25 or 0.6) end
        -- this step's view: only this step's packs and path, and the spot you come in from
        if R.View() == "step" and here then
            local mine = s.step == here.step
            local from = flat[i + 1] and flat[i + 1].step == here.step and s.step ~= here.step
            d:SetShown(mine or from)
            if s.line then s.line:SetShown(mine) end
        else
            d:Show()
            if s.line then s.line:Show() end
        end
    end
    -- this step's packs, numbered in the order to pick them
    for _, n in ipairs(R.nums) do n:Hide() end
    local inStep = 0
    if here then
        for i, s in ipairs(flat) do
            if s.step == here.step then
                inStep = inStep + 1
                local n = R.nums[inStep]
                if not n then
                    n = f.map:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    n:SetShadowOffset(1, -1)
                    R.nums[inStep] = n
                end
                n:ClearAllPoints()
                n:SetPoint("BOTTOM", dots[i], "TOP", 0, 1)
                n:SetText(tostring(s.index))
                if i == st.at then n:SetFontObject("GameFontNormalLarge") n:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
                elseif i < st.at then n:SetFontObject("GameFontNormal") n:SetTextColor(0.5, 0.5, 0.55)
                else n:SetFontObject("GameFontNormal") n:SetTextColor(1, 1, 1) end
                n:Show()
            end
        end
    end
    f.viewBtn:SetText(R.View() == "step" and "Whole route" or "This step")
    local route = ROUTES[R.Route()]
    f.route:SetText(route and route.name or "")
    local nxt = ROUTES[R.NextRoute()]
    f.switch:SetText(nxt and nxt.name or "")
    if here then
        local step = Steps()[here.step]
        f.step:SetText(("Step %d of %d: |cffffd100%s|r"):format(here.step, #Steps(), step.title))
        f.tip:SetText(step.tip)
        local got = st.got[st.at] and st.got[st.at].total or 0
        if here.boss then
            f.next:SetText(("Next: |cffff5050Boss|r (%d of %d): %s"):format(here.index, inStep, here.say))
        else
            local left = R.Left(st.at)
            f.next:SetText(("Next: |cffffd100Pack %d of %d|r: %s%s"):format(here.index, inStep, here.say,
                got > 0 and ("  |cff88ff88(%d/%d picked)|r  Left: %s"):format(got, #here.ids, NameList(left)) or ""))
        end
    else
        f.step:SetText("|cff88ff88Route done.|r")
        f.tip:SetText("Leave, reset the instance, and come back in for the next run.")
        f.next:SetText("")
    end
    f.tally:SetText(("This run: %d picks, %s from pockets"):format(st.picks, Coin(st.copper)))
    local list = Entries()
    local n = #list
    local line = ("Entry %d of %d this hour"):format(n, ENTRIES)
    if n >= ENTRIES and list[1] then
        line = line .. ("  |cffff8060next entry frees in %d min|r"):format(math.ceil((list[1].t + HOUR - time()) / 60))
    end
    f.entries:SetText(line)
    R.Clock()
    R.Heading()
end

-- === WHERE YOU'VE GOT TO ======================================================

function R.At() return State().at end
function R.Jump(i)
    local st = State()
    local to = math.max(1, math.min(#flat + 1, i))
    st.skipped = st.skipped or {}
    for k = st.at, to - 1 do st.skipped[k] = true end -- skipped on purpose: not "missed"
    st.at = to
    R.Refresh()
end
function R.Restart()
    local c = ns.charDB
    c.brdRoute = nil
    lastPick, est = nil, nil
    State().seen = GetTime()
    State().started = GetTime()
    R.Refresh()
end

-- A pocket picked: count it on the stop it belongs to (this one, or a few ahead if you've moved
-- on), and once a stop's group is all picked, head for the next.
-- Past every stop that's done: a pack all picked, a boss dead.
function R.Advance()
    local st = State()
    while flat[st.at] do
        local g, s = st.got[st.at], flat[st.at]
        if not g then break end
        if s.boss then if not g.killed then break end
        elseif g.total < #s.ids then break end
        st.at = st.at + 1
    end
end

local function Picked(id)
    local st = State()
    st.picks = st.picks + 1
    st.seen = GetTime()
    if not id then R.Refresh() return end
    for i = st.at, math.min(#flat, st.at + 6) do
        local s = flat[i]
        if not s.boss then -- (bosses are done by killing them, not picking)
            local want = 0
            for _, sid in ipairs(s.ids) do if sid == id then want = want + 1 end end
            local got = st.got[i] or { total = 0 }
            if want > (got[id] or 0) then
                got[id] = (got[id] or 0) + 1
                got.total = got.total + 1
                st.got[i] = got
                st.at = i
                R.SetLastPick(i)
                R.Advance()
                break
            end
        end
    end
    R.Refresh()
end

local function Show()
    if #flat == 0 then Flatten() end
    local want = DB().enabled and InBRD() and #flat > 0
    if want then
        if not ns.charDB.brdInside then -- coming in (a /reload inside isn't)
            ns.charDB.brdInside = true
            table.insert(Entries(), { t = time() })
        end
        if not f then Build() end
        local st = State()
        local now = GetTime()
        if not st.seen or now - st.seen > STALE or now < st.seen then R.Restart() end
        State().seen = now
        SetBar(true)
        R.ClearOldMacros()
        f:Show()
        R.DrawMap()
        R.Refresh()
        ApplyMap()
        if not DB().mapOff then Report() end
    else
        if not InBRD() then ns.charDB.brdInside = nil end
        SetBar(false)
        Undock()
        if ns.BRDCheck then ns.BRDCheck.Stop("You left, so the check stopped.") end
        if f then
            if f:IsShown() then State().seen = GetTime() end
            f:Hide()
            R.UpdateLocator()
            pcall(R.MarkPlates)
        end
    end
end
R.Show = Show

ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(0.5, Show) end)
ns.On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(0.5, Show) end)

-- === THE MOBS TO PICK =========================================================
-- The mobs in the pack you're heading for get its number over their nameplates (the same number as
-- on the map), until you've picked them.

R.badges = {}

local function Badge(plate)
    local b = CreateFrame("Frame", nil, plate)
    b:SetSize(26, 26)
    b:SetPoint("BOTTOM", plate, "TOP", 0, 22)
    local disc = b:CreateTexture(nil, "ARTWORK")
    disc:SetAllPoints()
    disc:SetTexture(DOT)
    disc:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
    b.num = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    b.num:SetPoint("CENTER")
    b.num:SetTextColor(0.08, 0.06, 0.02)
    R.badges[plate] = b
    return b
end

function R.MarkPlates()
    for _, b in pairs(R.badges) do b:Hide() end
    local st = State()
    local here = flat[st.at]
    if not (here and f and f:IsShown()) or DB().mapOff then return end
    local want = {}
    for _, id in ipairs(here.ids) do want[id] = true end
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return end
    for _, plate in ipairs(plates) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        local guid = unit and Known(UnitGUID(unit))
        local id = guid and tonumber(guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
        if id and want[id] and not (ns.WasPickpocketed and ns.WasPickpocketed(guid)) then
            local b = R.badges[plate] or Badge(plate)
            b.num:SetText(tostring(here.index))
            b:Show()
        end
    end
end

-- A boss dies: its stop is done. Seen on the unit itself (your target, or its nameplate) being dead:
-- this game client doesn't let addons read the combat log (registering COMBAT_LOG_EVENT_UNFILTERED
-- is blocked, and the game blames the addon for it).
local function BossDied(id)
    local st = State()
    for i = st.at, math.min(#flat, st.at + 4) do
        local s = flat[i]
        local mine = false
        for _, sid in ipairs(s.boss and s.ids or {}) do if sid == id then mine = true end end
        if mine then
            local g = st.got[i] or { total = 0 }
            if g.killed then return end
            g.killed = true
            st.got[i] = g
            R.Advance()
            R.Refresh()
            return
        end
    end
end

local function CheckDead(unit)
    if not (f and f:IsShown() and unit) then return end
    local id = NPCID(unit)
    if not id then return end
    local ok, dead = pcall(UnitIsDead, unit)
    if ok and Known(dead) then BossDied(id) end
end

ns.On("UNIT_HEALTH", function(_, unit)
    if unit == "target" or (type(unit) == "string" and unit:match("^nameplate%d")) then CheckDead(unit) end
end)
ns.On("LOOT_OPENED", function() CheckDead("target") end)

ns.On("NAME_PLATE_UNIT_ADDED", function() if f and f:IsShown() then pcall(R.MarkPlates) end end)

ns.On("PLAYER_TARGET_CHANGED", function()
    if f and f:IsShown() then NoteInstance(Known(UnitGUID("target"))) CheckDead("target") R.Refresh() end
end)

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
        ns.Print("BRD route: opens by itself in Blackrock Depths. Its settings have Start the run over and Put the window back.")
    end
end, "BRD pickpocket route: restart the run, or reset the window's place", 59)

end)
