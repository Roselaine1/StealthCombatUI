-- StealthCombatUI — Minimap button gatherer
-- One button on the minimap's edge holds every other addon's minimap button (Questie, Details,
-- Atlas, anything made with LibDBIcon, parked on the minimap or hung on the screen against its edge,
-- and addons that only sit in the game's addon list menu): click it and they open in a small
-- panel beside it, click again and they tuck away. The game's own minimap buttons (tracking, mail,
-- the clock, zoom...) and StealthCombatUI's own button stay where they are. Buttons an addon makes
-- later are gathered too. Drag the gatherer around the minimap's edge to move it; it keeps clear of the
-- game's own minimap buttons (the dungeon finder's queue button above all), sliding along the edge
-- while one of them is shown where it sits.
-- (The same idea as MinimapButtonButton by syndenbock, written for this UI.)

local _, ns = ...
ns.Define("MinimapGather", function() -- runs only while this module is on (see Core.lua, MODULES)

local G = {}
-- WoW's Lua 5.1 has math.atan2 (its math.atan takes one argument); newer Lua's math.atan takes two.
local Atan2 = math.atan2 or math.atan
ns.MinimapGather = G

local SIZE, GAP, PAD, HEAD = 32, 3, 7, 16
-- Where the gatherer sits by default: straight below the minimap, between the bottom-left buttons
-- (the expansion landing page and the dungeon finder's queue button, around 225°) and the zoom
-- buttons (bottom-right), and away from StealthCombatUI's own button (185°). The old default, 225°,
-- was right under the queue button.
local DEFAULT_ANGLE, OLD_DEFAULT = 265, 225
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local STRATA_NAME = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local ICON = "Interface\\Icons\\INV_Misc_Bag_10_Black"

-- The game's own minimap parts: never gathered.
local BLIZZARD = {
    MinimapZoomIn = true, MinimapZoomOut = true, MiniMapTracking = true, MiniMapTrackingButton = true,
    MiniMapTrackingFrame = true, MiniMapMailFrame = true, MiniMapWorldMapButton = true, GameTimeFrame = true,
    TimeManagerClockButton = true, MinimapZoneTextButton = true, MiniMapBattlefieldFrame = true,
    MiniMapLFGFrame = true, LFGMinimapFrame = true, QueueStatusMinimapButton = true, QueueStatusButton = true,
    MinimapBackdrop = true, MinimapCompassTexture = true, MiniMapInstanceDifficulty = true,
    GuildInstanceDifficulty = true, MiniMapChallengeMode = true, ExpansionLandingPageMinimapButton = true,
    AddonCompartmentFrame = true, MinimapCluster = true, MiniMapVoiceChatFrame = true, MinimapNorthTag = true,
    MinimapBorder = true, MinimapBorderTop = true, MinimapToggleButton = true, MiniMapMeetingStoneFrame = true,
    StealthCombatUI_MinimapBtn = true, SCUI_MinimapGather = true,
}

local function DB() return ns.db.minimapGather end

local function Call(frame, method, ...)
    local fn = frame and frame[method]
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c, d, e = pcall(fn, frame, ...)
    if ok then return a, b, c, d, e end
end

local gathered, order = {}, {}
local button, panel, backdrop

-- A plain number from the game, or nil (a hidden value is never compared).
local function Num(v)
    if v == nil or ns.IsSecret(v) or type(v) ~= "number" then return nil end
    return v
end
local function Rank(f)
    local s = Call(f, "GetFrameStrata")
    if s == nil or ns.IsSecret(s) or type(s) ~= "string" then return nil end
    return STRATA[s]
end

-- === WHICH BUTTONS ============================================================

-- Whether an addon made this frame: the game marks the names its own code set as secure. Anything the
-- game made is never touched, whatever it's called (Forever adds minimap buttons of its own).
local function MadeByAddon(name)
    if not issecurevariable then return true end
    local ok, secure = pcall(issecurevariable, name)
    return ok and not secure
end

local function Gatherable(f)
    if gathered[f] or f == button or f == panel then return false end
    local name = Call(f, "GetName")
    if type(name) ~= "string" or ns.IsSecret(name) then return false end
    if BLIZZARD[name] or name:match("^SCUI_") or name:match("^StealthCombatUI") then return false end
    if not MadeByAddon(name) then return false end
    if Call(f, "IsForbidden") or Call(f, "IsProtected") then return false end
    local kind = Call(f, "GetObjectType")
    if kind ~= "Button" and kind ~= "Frame" and kind ~= "CheckButton" then return false end
    if name:match("^LibDBIcon10_") then return true end
    -- anything else parked on the minimap's edge: button-sized and shown
    local w = Call(f, "GetWidth") or 0
    if w < 10 or w > 60 then return false end
    if name:match("^Minimap") or name:match("^MiniMap") then return false end
    return Call(f, "IsShown") and true or false
end

-- === THE PANEL ================================================================

local placing = false -- while the panel itself is placing buttons (so its own moves don't re-trigger)

-- The buttons shown: one its addon hides (you turned it off there) stays hidden and isn't counted.
-- One its addon only faded out (LibDBIcon's "show on mouse-over", minimap-fading addons) is a real
-- button: in the panel it's shown in full (see Lift).
local function Visible(f)
    return Call(f, "IsShown") and true or false
end

local function Shown()
    local list = {}
    for _, f in ipairs(order) do if Visible(f) then list[#list + 1] = f end end
    return list
end

-- Every gathered button draws above the panel's dark background, all of it. Why some didn't:
-- LibDBIcon-1.0 (most addons' minimap buttons) builds its buttons with SetFixedFrameStrata(true)
-- and SetFixedFrameLevel(true) at MEDIUM / level 8, and on a fixed frame SetFrameStrata and
-- SetFrameLevel silently do nothing, so they stayed MEDIUM under the DIALOG panel. Others hold their
-- icon in a child frame with a strata or level of its own. So: unfix and lift the button AND every
-- frame inside it (each child kept above its parent, in the same order), and lift again whenever its
-- addon lowers any of them (secure hooks; the addon's functions are never replaced). The background
-- is a frame of its own below the panel (see Build), dropped lower still if something can't be lifted.
local lifting = false
local relift = setmetatable({}, { __mode = "k" }) -- frame -> the gathered button it belongs to
local stuck -- the lowest strata a gathered frame was left in, if any couldn't be lifted to DIALOG

local Lift
local function Watch(f, root)
    if relift[f] then relift[f] = root return end
    relift[f] = root
    local function again(self) local r = relift[self] if r then Lift(r) end end
    pcall(hooksecurefunc, f, "SetFrameLevel", again)
    pcall(hooksecurefunc, f, "SetFrameStrata", again)
end

local function Kids(f)
    if not (f and f.GetChildren) then return {} end
    local kids = { pcall(f.GetChildren, f) }
    if not table.remove(kids, 1) then return {} end
    return kids
end

-- f and everything inside it to DIALOG, f at least at level; returns how many frames it touched
local function LiftTree(f, level, root, depth, budget)
    if budget <= 0 or Call(f, "IsForbidden") then return 0 end
    -- a secure frame inside an addon's button can't be changed in a fight: left for after it
    -- (the panel is laid out again when the fight ends, see PLAYER_REGEN_ENABLED)
    if InCombatLockdown and InCombatLockdown() and Call(f, "IsProtected") then return 0 end
    Watch(f, root)
    -- the children's places before the parent moves (the client shifts unfixed ones itself)
    local kids, was = Kids(f), Num(Call(f, "GetFrameLevel")) or 0
    local before = {}
    for i, k in ipairs(kids) do before[i] = Num(Call(k, "GetFrameLevel")) end
    -- only what's below is unfixed and moved (a frame already above is left as its addon made it)
    local r = Rank(f)
    if not r or r < STRATA.DIALOG then
        Call(f, "SetFixedFrameStrata", false)
        Call(f, "SetFrameStrata", "DIALOG")
    end
    local cur = Num(Call(f, "GetFrameLevel"))
    if not cur or cur < level then
        Call(f, "SetFixedFrameLevel", false)
        Call(f, "SetFrameLevel", level)
    end
    r = Rank(f)
    if r and r < STRATA.DIALOG and (not stuck or r < stuck) then stuck = r end
    local now = Num(Call(f, "GetFrameLevel")) or level
    local used = 1
    if depth < 6 then
        for i, k in ipairs(kids) do
            if type(k) == "table" then
                local gap = math.max(1, (before[i] or 0) - was)
                used = used + LiftTree(k, math.min(now + gap, 9000), root, depth + 1, budget - used)
            end
        end
    end
    return used
end

-- The background sits a strata under the panel (HIGH), or lower still, under anything that
-- couldn't be lifted (an addon that fixes its strata again in a way that can't be undone).
local function SinkBackdrop()
    if not backdrop then return end
    local r = math.min(STRATA.HIGH, stuck and stuck - 1 or STRATA.HIGH)
    if r < 1 then r = 1 end
    Call(backdrop, "SetFrameStrata", STRATA_NAME[r])
    Call(backdrop, "SetFrameLevel", 0)
end

-- Shown in full: stop a fade its addon started, and undo one it already applied. Cheap: this is
-- all an addon's own fading (SetAlpha, maybe every frame) ever runs.
local function Unfade(f)
    if not (panel and Call(panel, "IsShown")) then return end
    if type(f.fadeOut) == "table" and f.fadeOut.Stop then pcall(f.fadeOut.Stop, f.fadeOut) end
    local a = Num(Call(f, "GetAlpha"))
    if a and a < 1 then Call(f, "SetAlpha", 1) end
end

-- Only while the panel is open: closed, the buttons are hidden with it, and opening lays them out
-- (and lifts them) again.
function Lift(f)
    if lifting or not panel or not Call(panel, "IsShown") then return end
    lifting = true
    pcall(LiftTree, f, (Call(panel, "GetFrameLevel") or 1) + 3, f, 0, 200)
    if stuck then SinkBackdrop() end
    Unfade(f)
    lifting = false
end

local function Layout()
    local shown = Shown()
    local n = #shown
    -- even rows: as few rows as the width allows, then as narrow as that number of rows needs
    local rows = math.max(1, math.ceil(n / math.max(1, DB().columns or 6)))
    local cols = math.max(1, math.ceil(n / rows))
    panel:SetSize(PAD * 2 + cols * SIZE + (cols - 1) * GAP, PAD * 2 + HEAD + rows * SIZE + (rows - 1) * GAP)
    if panel.count then panel.count:SetText(n) end
    placing = true
    stuck = nil
    for i, f in ipairs(shown) do
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        Lift(f)
        -- centre each button in its slot, whatever size its addon made it
        local w = Call(f, "GetWidth") or SIZE
        local h = Call(f, "GetHeight") or w
        local x = PAD + col * (SIZE + GAP) + (SIZE - w) / 2
        local y = PAD + HEAD + row * (SIZE + GAP) + (SIZE - h) / 2
        pcall(function()
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -y)
        end)
    end
    placing = false
    SinkBackdrop()
    -- beside the button, toward the middle of the screen (so it doesn't sit over the minimap)
    local bx = Call(button, "GetCenter") or 0
    local half = (Call(UIParent, "GetWidth") or 0) / 2
    panel:ClearAllPoints()
    if bx > half then panel:SetPoint("TOPRIGHT", button, "TOPLEFT", -4, 4)
    else panel:SetPoint("TOPLEFT", button, "TOPRIGHT", 4, 4) end
    if button.count then button.count:SetText(n > 0 and tostring(n) or "") end
end

-- Its addon moved it (back to the minimap's edge, on drag or when it reloads its settings): put it
-- back in the panel. A secure hook runs after their move; the button's own functions are never
-- replaced (replacing them can get this addon blamed for actions the game blocks).
local function KeepInPanel(self)
    if placing or not gathered[self] then return end
    Layout()
end

-- Take a button off the minimap and into the panel. Shown or hidden is left to its addon.
local function Gather(f)
    gathered[f] = { parent = Call(f, "GetParent") }
    order[#order + 1] = f
    Call(f, "SetParent", panel)
    Lift(f)
    pcall(hooksecurefunc, f, "SetPoint", KeepInPanel)
    pcall(hooksecurefunc, f, "SetAlpha", Unfade)
    if type(f.fadeOut) == "table" then pcall(hooksecurefunc, f.fadeOut, "Play", function() Unfade(f) end) end
    if f.HookScript then
        pcall(f.HookScript, f, "OnShow", function() if not placing then Layout() end end)
        pcall(f.HookScript, f, "OnHide", function() if not placing then Layout() end end)
    end
end

-- Placed against the minimap (an older addon's button hung on the screen, anchored to it).
local MINIMAP = {}
local function OnMinimap(f)
    local ok, _, rel = pcall(f.GetPoint, f, 1)
    return ok and rel ~= nil and MINIMAP[rel] or false
end

-- Addons with no minimap button that sit in the game's addon list menu (AddonCompartmentFrame) get
-- a button of their own in the panel, doing what their menu entry does. Skipped when the addon
-- already has a minimap button here (its name shows in the button's).
G.compartment = {}
local function Squash(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[^%w]", ""):lower()) end
local function Compartment()
    local acf = AddonCompartmentFrame
    local list = acf and acf.registeredAddons
    if type(list) ~= "table" then return false end
    local have = {}
    for _, f in ipairs(order) do have[#have + 1] = Squash(Call(f, "GetName")) end
    local added = false
    for _, info in ipairs(list) do
        local key = Squash(info.text)
        local dupe = key == "" or key:find("stealthcombatui", 1, true)
        for _, n in ipairs(have) do if key ~= "" and n:find(key, 1, true) then dupe = true end end
        if not dupe and not G.compartment[key] then
            local b = CreateFrame("Button", nil, panel)
            b:SetSize(31, 31)
            local icon = b:CreateTexture(nil, "BACKGROUND")
            icon:SetSize(20, 20)
            icon:SetPoint("CENTER")
            icon:SetTexture(info.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            local border = b:CreateTexture(nil, "OVERLAY")
            border:SetSize(53, 53)
            border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
            border:SetPoint("TOPLEFT")
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", function(self, mouse) if info.func then pcall(info.func, info.text, mouse) end end)
            b:SetScript("OnEnter", function(self)
                if info.funcOnEnter then pcall(info.funcOnEnter, self) return end
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:AddLine(tostring(info.text or ""))
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function(self)
                if info.funcOnLeave then pcall(info.funcOnLeave, self) end
                GameTooltip:Hide()
            end)
            b.parent = panel
            b:Show()
            G.compartment[key] = b
            G.compartment[#G.compartment + 1] = b
            gathered[b] = { own = true }
            order[#order + 1] = b
            added = true
        end
    end
    return added
end

function G.Scan()
    if not panel then return end
    local found = false
    MINIMAP[Minimap] = true
    if MinimapBackdrop then MINIMAP[MinimapBackdrop] = true end
    if MinimapCluster then MINIMAP[MinimapCluster] = true end
    -- (built without gaps: ipairs stops at the first missing one, and not every client has them all)
    local parents = {}
    for _, p in pairs({ Minimap, MinimapBackdrop or false, MinimapCluster or false, UIParent }) do
        if p then parents[#parents + 1] = p end
    end
    for _, parent in ipairs(parents) do
        if parent.GetChildren then
            local kids = { pcall(parent.GetChildren, parent) }
            if table.remove(kids, 1) then
                for _, f in ipairs(kids) do
                    if type(f) == "table" and (parent ~= UIParent or OnMinimap(f)) and Gatherable(f) then Gather(f) found = true end
                end
            end
        end
    end
    if Compartment() then found = true end
    if found then
        table.sort(order, function(a, b) return (Call(a, "GetName") or "") < (Call(b, "GetName") or "") end)
        Layout()
    end
end

function G.Count() return #Shown() end

-- === THE BUTTON ===============================================================

-- The game's own minimap buttons it must keep clear of: the named ones above, and every frame the
-- game made up to 3 levels under the minimap and its cluster (Forever's own buttons, and the modern
-- layout's nameless ones such as the queue button inside MinimapCluster.IndicatorFrame). Addons'
-- frames (map pins, their buttons) never move it. Only places are read; game frames are never changed.
local watched = {}
local Place

-- Made by the game: a name the game's code set, or (no name) a key on its parent the game's code set.
local function GameMade(f, parent)
    local name = Call(f, "GetName")
    if name ~= nil then
        if ns.IsSecret(name) or type(name) ~= "string" then return false end
        if name:match("^SCUI_") or name:match("^StealthCombatUI") then return false end
        return issecurevariable ~= nil and not MadeByAddon(name)
    end
    if not (issecurevariable and parent) then return false end
    local game = false
    pcall(function()
        for k, v in pairs(parent) do
            if type(k) == "string" and rawequal(v, f) then
                local ok, secure = pcall(issecurevariable, parent, k)
                game = ok and secure and true or false
                return
            end
        end
    end)
    return game
end

local cache, cacheSig, dirty = nil, nil, true
local function Signature()
    local a = Num(Call(Minimap, "GetNumChildren"))
    local b = MinimapCluster and Num(Call(MinimapCluster, "GetNumChildren")) or 0
    if not (a and b) then return nil end
    return a * 10000 + b
end

local function Obstacles()
    local sig = Signature()
    if cache and not dirty and sig and sig == cacheSig then return cache end
    local list, seen = {}, {}
    local function add(f)
        if type(f) ~= "table" or seen[f] or f == button or f == panel or gathered[f] then return end
        seen[f] = true
        list[#list + 1] = f
    end
    for name in pairs(BLIZZARD) do
        if not (name:match("^SCUI_") or name:match("^StealthCombatUI")) then add(_G[name]) end
    end
    local function walk(parent, depth)
        for _, f in ipairs(Kids(parent)) do
            if type(f) == "table" and f ~= button and f ~= panel and not gathered[f] and GameMade(f, parent) then
                add(f)
                if depth < 3 then walk(f, depth + 1) end
            end
        end
    end
    walk(Minimap, 1)
    if MinimapCluster then walk(MinimapCluster, 1) end
    cache, cacheSig, dirty = list, sig, false
    return list
end

-- A shown, button-sized frame's box on the screen (in screen pixels), or nil.
local function Box(f)
    if not (Call(f, "IsVisible") or (f.IsVisible == nil and Call(f, "IsShown"))) then return nil end
    local l, b, w, h = Call(f, "GetRect")
    l, b, w, h = Num(l), Num(b), Num(w), Num(h)
    if not (l and b and w and h) or w < 10 or h < 10 or w > 64 or h > 64 then return nil end -- not a button (the cluster, the border, a dot)
    local s = Num(Call(f, "GetEffectiveScale")) or 1
    return l * s, b * s, (l + w) * s, (b + h) * s
end

-- Re-check when one of them shows or hides (once per frame; out of combat, so no game frame is
-- touched while it matters). Only our own button ever moves.
local function WatchObstacle(f)
    if watched[f] or not f.HookScript then return end
    if InCombatLockdown and InCombatLockdown() then return end
    watched[f] = true
    pcall(f.HookScript, f, "OnShow", G.Soon)
    pcall(f.HookScript, f, "OnHide", G.Soon)
end

local function Spot(deg, r)
    local rad = math.rad(deg)
    return math.cos(rad) * r, math.sin(rad) * r
end

-- Your chosen spot, or the nearest clear one along the edge while a game button is shown there.
local function ClearAngle(want, r)
    local mx, my = Call(Minimap, "GetCenter")
    mx, my = Num(mx), Num(my)
    if not (mx and my) then return want end
    local s = Num(Call(Minimap, "GetEffectiveScale")) or 1
    local half = (SIZE / 2) * s
    local boxes = {}
    for _, f in ipairs(Obstacles()) do
        WatchObstacle(f)
        local l, b, rt, t = Box(f)
        if l then boxes[#boxes + 1] = { l, b, rt, t } end
    end
    local function free(deg)
        local dx, dy = Spot(deg, r)
        local x, y = (mx + dx) * s, (my + dy) * s
        for _, o in ipairs(boxes) do
            if x + half > o[1] + 1 and x - half < o[3] - 1 and y + half > o[2] + 1 and y - half < o[4] - 1 then return false end
        end
        return true
    end
    if free(want) then return want end
    for step = 5, 180, 5 do
        if free(want + step) then return want + step end
        if free(want - step) then return want - step end
    end
    return want
end

local dragging = false
function Place()
    local db = DB()
    -- the old default sat right under the dungeon finder's queue button: move it, unless you put it there
    if not db.moved and db.angle == OLD_DEFAULT then db.angle = DEFAULT_ANGLE end
    local want = db.angle or DEFAULT_ANGLE
    local w = Num(Call(Minimap, "GetWidth")) or 140
    if w <= 0 then w = 140 end
    local r = w / 2 + 10
    local deg = dragging and want or ClearAngle(want, r)
    local x, y = Spot(deg, r)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end
-- From outside (log-in, a queue event, the minimap resized): look for the game's buttons again.
G.Place = function() dirty = true if button then Place() end end
-- Once, on the next frame, however many shows, hides and events arrive together.
local pending = false
function G.Soon()
    if pending then return end
    pending = true
    C_Timer.After(0, function() pending = false if button then Place() end end)
end

local function Toggle()
    if panel:IsShown() then panel:Hide() DB().open = false
    else panel:Show() G.Scan() Layout() DB().open = true end
end

local function Build()
    button = CreateFrame("Button", "SCUI_MinimapGather", Minimap)
    button:SetSize(31, 31)
    -- the game's minimap buttons' own strata, high in it: it slides off them rather than covering them
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(40)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER")
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    button.count:SetPoint("BOTTOMRIGHT", -3, 3)
    button:SetScript("OnClick", function() Toggle() end)
    button:SetScript("OnDragStart", function(self)
        dragging = true
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            DB().angle = (math.deg(Atan2(cy / scale - my, cx / scale - mx)) + 360) % 360
            DB().moved = true
            Place()
        end)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
        dragging = false
        Place() -- dropped on a game button: slide clear of it
        Layout()
    end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Addon buttons", 0.4, 0.8, 1.0)
        GameTooltip:AddLine(("Click: show or hide them (%d)"):format(G.Count()), 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Drag: move this around the minimap", 0.7, 0.85, 1.0)
        GameTooltip:AddLine("(it steps aside while the game's own buttons, like the dungeon finder's, are there)", 0.55, 0.55, 0.6, true)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- hidden mid-drag (the minimap hidden, a loading screen): the drag ends there
    button:SetScript("OnHide", function(self)
        if dragging then dragging = false self:SetScript("OnUpdate", nil) end
    end)
    G.button = button

    panel = CreateFrame("Frame", "SCUI_MinimapGatherPanel", UIParent)
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(5)
    panel:SetClampedToScreen(true)
    -- The dark background is a frame of its own, a strata under the panel (and lower still if a
    -- button can't be lifted, see SinkBackdrop), so no gathered button can ever end up under it.
    backdrop = CreateFrame("Frame", "SCUI_MinimapGatherBack", panel)
    backdrop:SetAllPoints(panel)
    backdrop:SetFrameStrata("HIGH")
    backdrop:SetFrameLevel(0)
    -- a soft shadow, the dark body, a faint lighter band along the top, and a thin brass edge
    local shadow = backdrop:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetPoint("TOPLEFT", -3, 3); shadow:SetPoint("BOTTOMRIGHT", 3, -3)
    shadow:SetColorTexture(0, 0, 0, 0.45)
    local bg = backdrop:CreateTexture(nil, "BACKGROUND", nil, -7)
    bg:SetAllPoints()
    bg:SetColorTexture(0.04, 0.05, 0.08, 0.94)
    local band = backdrop:CreateTexture(nil, "BACKGROUND", nil, -6)
    band:SetPoint("TOPLEFT", 1, -1); band:SetPoint("TOPRIGHT", -1, -1); band:SetHeight(PAD + HEAD - 2)
    band:SetColorTexture(1, 1, 1, 0.04)
    G.backdrop = backdrop
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", PAD + 1, -PAD + 1)
    title:SetText("Addons")
    title:SetTextColor(0.85, 0.72, 0.42)
    local count = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    count:SetPoint("TOPRIGHT", -PAD - 1, -PAD + 1)
    count:SetTextColor(0.6, 0.6, 0.65)
    panel.count = count
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }) do
        local t = backdrop:CreateTexture(nil, "BORDER")
        t:SetColorTexture(0.62, 0.5, 0.26, 0.85)
        t:SetPoint(e[1]); t:SetPoint(e[2])
        if e[3] == 1 then t:SetWidth(1) else t:SetHeight(1) end
    end
    panel:Hide()
    G.panel = panel
    Place()
end

ns.OnLoad(function()
    Build()
    G.Scan()
    if DB().open then panel:Show() Layout() end
end)

-- Addons make their minimap buttons at different times: look again a few times after logging in,
-- and whenever LibDBIcon registers a new one.
local hooked
ns.On("PLAYER_ENTERING_WORLD", function()
    if not panel then return end
    G.Place()
    G.Scan()
    for _, t in ipairs({ 1, 3, 6, 12 }) do C_Timer.After(t, function() G.Scan() end) end
    if not hooked and LibStub then
        local ok, lib = pcall(LibStub, "LibDBIcon-1.0", true)
        if ok and lib and lib.Register then
            hooked = true
            hooksecurefunc(lib, "Register", function() C_Timer.After(0, G.Scan) end)
        end
    end
end)
if Minimap.HookScript then Minimap:HookScript("OnSizeChanged", function() G.Place() end) end
-- a secure frame inside an addon's button is left alone in a fight: lift it once the fight ends
ns.On("PLAYER_REGEN_ENABLED", function() if panel and panel:IsShown() then Layout() end end)
-- queueing (dungeon finder, battlegrounds) shows and hides the game's queue button by the minimap
for _, ev in ipairs({ "LFG_UPDATE", "LFG_QUEUE_STATUS_UPDATE", "UPDATE_BATTLEFIELD_STATUS" }) do
    ns.On(ev, function() dirty = true G.Soon() end)
end

end)
