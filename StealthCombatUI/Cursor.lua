-- StealthCombatUI — Cursor
-- Tooltips follow the mouse, and things you can click in the world sparkle under it.

local _, ns = ...
ns.Define("Cursor", function() -- runs only while this module is on (see Core.lua, MODULES)

-- === TOOLTIP ON THE CURSOR ====================================================
-- Blizzard places world and many UI tooltips with GameTooltip_SetDefaultAnchor (bottom-right
-- corner). We let it run, then move the tooltip next to the cursor and keep it there.
-- Tooltips placed somewhere on purpose (like the minimap button's) are left alone.

local TOOLTIP_OFFSET = 22
local tooltipFollows = false

local function MoveTooltipToCursor(tip)
    local scale = tip:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    cx, cy = cx / scale, cy / scale
    local screenW = GetScreenWidth() * UIParent:GetEffectiveScale() / scale
    tip:ClearAllPoints()
    -- Up and to the right of the cursor; flip left near the right edge (it's clamped to the screen).
    if cx > screenW * 0.7 then
        tip:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", cx - TOOLTIP_OFFSET, cy + TOOLTIP_OFFSET)
    else
        tip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cx + TOOLTIP_OFFSET, cy + TOOLTIP_OFFSET)
    end
end

hooksecurefunc(GameTooltip, "SetOwner", function() tooltipFollows = false end)
if GameTooltip_SetDefaultAnchor then
    hooksecurefunc("GameTooltip_SetDefaultAnchor", function(tip)
        if tip ~= GameTooltip or not ns.db or not ns.db.cursorTooltip then return end
        tooltipFollows = true
        MoveTooltipToCursor(tip)
    end)
end
GameTooltip:HookScript("OnUpdate", function(self)
    if tooltipFollows then MoveTooltipToCursor(self) end
end)
GameTooltip:HookScript("OnHide", function() tooltipFollows = false; ns.tooltipFading = false end)

-- When the mouse leaves a unit or object, the game fades its tooltip out over a moment.
-- A tooltip glued to the cursor makes that look like it's trailing after you, so a
-- following tooltip is hidden straight away instead.
if GameTooltip.FadeOut then
    hooksecurefunc(GameTooltip, "FadeOut", function(self)
        ns.tooltipFading = true
        if tooltipFollows and ns.db and ns.db.cursorTooltip then self:Hide() end
    end)
end
hooksecurefunc(GameTooltip, "SetOwner", function() ns.tooltipFading = false end)

-- === SPARKLES UNDER THE CURSOR ================================================
-- Addons can't find chests, herbs or ore in the world, but the game does tell us what the
-- mouse is over. Point at an object on the ground and gold stars drift up. Players, NPCs,
-- enemies and corpses never sparkle: only objects (chests, quest objects, herbs, ore...).

local SPARKLE_COLORS = {
    object = { 1.00, 0.82, 0.35 },
}
local SPARKLES_PER_SECOND, MAX_SPARKLES = 22, 40

local function MouseFocus()
    if GetMouseFoci then
        local foci = GetMouseFoci()
        return foci and foci[1]
    end
    return GetMouseFocus and GetMouseFocus()
end

-- Is the mouse over an object in the world? Any unit (player, NPC, enemy, corpse) is
-- skipped; an object is what's left when the world tooltip is up with no unit under the mouse.
local function HoverKind()
    local focus = MouseFocus()
    if focus and focus ~= WorldFrame then return nil end -- over the UI
    if UnitExists("mouseover") then return nil end       -- a character of any kind
    -- Not a tooltip that's on its way out, and not one about a unit (a pet or player you just
    -- moved off still has its tooltip up for a moment).
    if ns.tooltipFading or not GameTooltip:IsShown() or GameTooltip:GetOwner() ~= UIParent
        or GameTooltip:GetAlpha() < 0.9 then return nil end
    local _, unit = GameTooltip:GetUnit()
    if unit then return nil end
    local data = GameTooltip.GetTooltipData and GameTooltip:GetTooltipData()
    if data and Enum.TooltipDataType and data.type == Enum.TooltipDataType.Unit then return nil end
    return "object"
end
ns.HoverKind = HoverKind

local layer = CreateFrame("Frame", nil, UIParent)
layer:SetAllPoints(UIParent)
layer:SetFrameStrata("HIGH")

local live, spare = {}, {}
local budget, checkTimer, hoverKind = 0, 0, nil

local function Spawn(x, y, color)
    local p = table.remove(spare)
    if not p then
        p = layer:CreateTexture(nil, "OVERLAY")
        p:SetTexture("Interface\\Cooldown\\star4")
        p:SetBlendMode("ADD")
    end
    local angle, dist = math.random() * 2 * math.pi, math.random() * 14
    p.x, p.y = x + math.cos(angle) * dist, y + math.sin(angle) * dist
    p.vx, p.vy = (math.random() - 0.5) * 24, 18 + math.random() * 26
    p.size, p.spin, p.rot = 7 + math.random() * 9, (math.random() - 0.5) * 6, math.random() * math.pi
    p.age, p.life = 0, 0.55 + math.random() * 0.5
    p:SetVertexColor(color[1], color[2], color[3])
    p:SetAlpha(0)
    p:Show()
    table.insert(live, p)
end

layer:SetScript("OnUpdate", function(_, elapsed)
    if not ns.db then return end
    checkTimer = checkTimer - elapsed
    if checkTimer <= 0 then
        checkTimer = 0.05
        local ok, kind = pcall(HoverKind)
        hoverKind = ns.db.sparkles.hover and ok and kind or nil
    end

    if hoverKind then
        local scale = layer:GetEffectiveScale()
        local cx, cy = GetCursorPosition()
        budget = budget + elapsed * SPARKLES_PER_SECOND
        while budget >= 1 and #live < MAX_SPARKLES do
            Spawn(cx / scale, cy / scale, SPARKLE_COLORS[hoverKind])
            budget = budget - 1
        end
        budget = math.min(budget, 1)
    else
        budget = 0
    end

    for i = #live, 1, -1 do
        local p = live[i]
        p.age = p.age + elapsed
        if p.age >= p.life then
            p:Hide()
            table.remove(live, i)
            table.insert(spare, p)
        else
            local t = p.age / p.life
            p.x, p.y = p.x + p.vx * elapsed, p.y + p.vy * elapsed
            p.rot = p.rot + p.spin * elapsed
            local size = p.size * (1 - 0.6 * t)
            p:SetSize(size, size)
            p:SetRotation(p.rot)
            p:SetAlpha(t < 0.15 and (t / 0.15) or (1 - t) / 0.85)
            p:SetPoint("CENTER", layer, "BOTTOMLEFT", p.x, p.y)
        end
    end
end)

-- === COMMANDS =================================================================

ns.Command("tooltip", function()
    ns.db.cursorTooltip = not ns.db.cursorTooltip
    ns.Print("Tooltips follow the mouse cursor: " .. ns.OnOff(ns.db.cursorTooltip) .. ".")
end, "Tooltips follow the mouse cursor", 20)

ns.Command("sparkle", function(rest)
    local sub = string.lower(rest or "")
    local s = ns.db.sparkles
    if sub == "hover" then
        s.hover = not s.hover
        ns.Print("Sparkles at the cursor over objects on the ground: " .. ns.OnOff(s.hover) .. ".")
    elseif sub == "npcs" then
        if ns.SetNPCGlints then ns.SetNPCGlints(not s.npcs) else s.npcs = not s.npcs end
        ns.Print("Glints over friendly NPCs: " .. ns.OnOff(s.npcs) .. ".")
    else
        ns.Print("Sparkle commands:")
        ns.Help("  |cffffd100/stealthui sparkle hover|r — sparkles over chests, quest objects, herbs, ore...: " .. ns.OnOff(s.hover))
        ns.Help("  |cffffd100/stealthui sparkle npcs|r — glints over friendly NPCs (hides their nameplate bars): " .. ns.OnOff(s.npcs))
    end
end, "hover||npcs — sparkles on objects on the ground", 21)
end)
