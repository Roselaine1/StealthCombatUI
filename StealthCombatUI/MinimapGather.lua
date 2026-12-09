-- StealthCombatUI — Minimap button gatherer
-- One button on the minimap's edge holds every other addon's minimap button (Questie, Details,
-- Atlas, anything made with LibDBIcon or parked on the minimap): click it and they open in a small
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

local SIZE, GAP = 32, 4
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

-- The buttons you can see: one its addon hides (you turned it off there) stays hidden and isn't counted.
local function Shown()
    local list = {}
    for _, f in ipairs(order) do if Call(f, "IsShown") then list[#list + 1] = f end end
    return list
end

local function Layout()
    local shown = Shown()
    local n = #shown
    local cols = math.max(1, math.min(n, DB().columns or 6))
    local rows = math.max(1, math.ceil(n / cols))
    panel:SetSize(cols * (SIZE + GAP) + GAP, rows * (SIZE + GAP) + GAP)
    placing = true
    for i, f in ipairs(shown) do
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        pcall(function()
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", panel, "TOPLEFT", GAP + col * (SIZE + GAP), -(GAP + row * (SIZE + GAP)))
        end)
    end
    placing = false
    -- open toward the middle of the screen
    local bx = Call(button, "GetCenter") or 0
    local half = (Call(UIParent, "GetWidth") or 0) / 2
    panel:ClearAllPoints()
    if bx > half then panel:SetPoint("TOPRIGHT", button, "BOTTOMLEFT", 0, 0)
    else panel:SetPoint("TOPLEFT", button, "BOTTOMRIGHT", 0, 0) end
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
    if f.HookScript then
        pcall(f.HookScript, f, "OnShow", function() if not placing then Layout() end end)
        pcall(f.HookScript, f, "OnHide", function() if not placing then Layout() end end)
    end
end

function G.Scan()
    if not panel then return end
    local found = false
    for _, parent in ipairs({ Minimap, MinimapBackdrop, MinimapCluster }) do
        if parent and parent.GetChildren then
            local kids = { pcall(parent.GetChildren, parent) }
            if table.remove(kids, 1) then
                for _, f in ipairs(kids) do
                    if type(f) == "table" and Gatherable(f) then Gather(f) found = true end
                end
            end
        end
    end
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
    else Layout() panel:Show() DB().open = true end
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
    panel:SetClampedToScreen(true)
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.03, 0.04, 0.07, 0.92)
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
