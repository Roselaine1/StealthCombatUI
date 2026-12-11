-- StealthCombatUI — Minimap button gatherer
-- One button on the minimap's edge holds every other addon's minimap button (Questie, Details,
-- Atlas, anything made with LibDBIcon, parked on the minimap or hung on the screen against its edge,
-- and addons that only sit in the game's addon list menu): click it and they open in a small
-- panel beside it, click again and they tuck away. The game's own minimap buttons (tracking, mail,
-- the clock, zoom...) and StealthCombatUI's own button stay where they are. Buttons an addon makes
-- later are gathered too. Drag the gatherer around the minimap's edge to move it.
-- (The same idea as MinimapButtonButton by syndenbock, written for this UI.)

local _, ns = ...
ns.Define("MinimapGather", function() -- runs only while this module is on (see Core.lua, MODULES)

local G = {}
-- WoW's Lua 5.1 has math.atan2 (its math.atan takes one argument); newer Lua's math.atan takes two.
local Atan2 = math.atan2 or math.atan
ns.MinimapGather = G

local SIZE, GAP, PAD, HEAD = 32, 3, 7, 16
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
local button, panel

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

-- Every gathered button draws above the panel's background. Some addons keep their button at a
-- low frame level (or set it again later), which put it under the dark background: still
-- clickable, but dimmed. Lift it, and lift it again whenever its addon lowers it.
local lifting = false
local function Lift(f)
    if lifting or not panel then return end
    lifting = true
    Call(f, "SetFrameStrata", "DIALOG")
    Call(f, "SetFrameLevel", (Call(panel, "GetFrameLevel") or 1) + 3)
    -- shown in full: stop a fade its addon started, and undo one it already applied
    if type(f.fadeOut) == "table" and f.fadeOut.Stop then pcall(f.fadeOut.Stop, f.fadeOut) end
    local a = Call(f, "GetAlpha")
    if a and a < 1 then Call(f, "SetAlpha", 1) end
    lifting = false
end
G.Lift = Lift

local function Layout()
    local shown = Shown()
    local n = #shown
    -- even rows: as few rows as the width allows, then as narrow as that number of rows needs
    local rows = math.max(1, math.ceil(n / math.max(1, DB().columns or 6)))
    local cols = math.max(1, math.ceil(n / rows))
    panel:SetSize(PAD * 2 + cols * SIZE + (cols - 1) * GAP, PAD * 2 + HEAD + rows * SIZE + (rows - 1) * GAP)
    if panel.count then panel.count:SetText(n) end
    placing = true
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
    Call(f, "SetFrameStrata", "DIALOG")
    pcall(hooksecurefunc, f, "SetPoint", KeepInPanel)
    pcall(hooksecurefunc, f, "SetFrameLevel", Lift)
    pcall(hooksecurefunc, f, "SetFrameStrata", Lift)
    pcall(hooksecurefunc, f, "SetAlpha", Lift)
    if type(f.fadeOut) == "table" then pcall(hooksecurefunc, f.fadeOut, "Play", function() Lift(f) end) end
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

local function Place()
    local rad = math.rad(DB().angle or 225)
    local w = Minimap:GetWidth() or 140
    if w <= 0 then w = 140 end
    local r = w / 2 + 10
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * r, math.sin(rad) * r)
end

local function Toggle()
    if panel:IsShown() then panel:Hide() DB().open = false
    else G.Scan() Layout() panel:Show() DB().open = true end
end
G.Toggle = Toggle

local function Build()
    button = CreateFrame("Button", "SCUI_MinimapGather", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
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
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            DB().angle = math.deg(Atan2(cy / scale - my, cx / scale - mx))
            Place()
        end)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) Layout() end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Addon buttons", 0.4, 0.8, 1.0)
        GameTooltip:AddLine(("Click: show or hide them (%d)"):format(G.Count()), 0.9, 0.9, 0.9)
        GameTooltip:AddLine("Drag: move this around the minimap", 0.7, 0.85, 1.0)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    G.button = button

    panel = CreateFrame("Frame", "SCUI_MinimapGatherPanel", UIParent, "BackdropTemplate")
    panel:SetFrameStrata("DIALOG")
    panel:SetFrameLevel(5)
    panel:SetClampedToScreen(true)
    -- a soft shadow, the dark body, a faint lighter band along the top, and a thin brass edge
    local shadow = panel:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetPoint("TOPLEFT", -3, 3); shadow:SetPoint("BOTTOMRIGHT", 3, -3)
    shadow:SetColorTexture(0, 0, 0, 0.45)
    local bg = panel:CreateTexture(nil, "BACKGROUND", nil, -7)
    bg:SetAllPoints()
    bg:SetColorTexture(0.04, 0.05, 0.08, 0.94)
    local band = panel:CreateTexture(nil, "BACKGROUND", nil, -6)
    band:SetPoint("TOPLEFT", 1, -1); band:SetPoint("TOPRIGHT", -1, -1); band:SetHeight(PAD + HEAD - 2)
    band:SetColorTexture(1, 1, 1, 0.04)
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", PAD + 1, -PAD + 1)
    title:SetText("Addons")
    title:SetTextColor(0.85, 0.72, 0.42)
    local count = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    count:SetPoint("TOPRIGHT", -PAD - 1, -PAD + 1)
    count:SetTextColor(0.6, 0.6, 0.65)
    panel.count = count
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 1 }, { "TOPLEFT", "BOTTOMLEFT", 1, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 1, 0 } }) do
        local t = panel:CreateTexture(nil, "BORDER")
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
    if DB().open then Layout() panel:Show() end
end)

-- Addons make their minimap buttons at different times: look again a few times after logging in,
-- and whenever LibDBIcon registers a new one.
local hooked
ns.On("PLAYER_ENTERING_WORLD", function()
    if not panel then return end
    Place()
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
if Minimap.HookScript then Minimap:HookScript("OnSizeChanged", function() if button then Place() end end) end

end)
