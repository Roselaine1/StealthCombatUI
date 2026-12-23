-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- The macro strip that appears along the top while L2 or R2 is held.
local _, ns = ...
local SLOTW = 104

local f = ns.Window("HomePointPalette", UIParent, 112 + SLOTW * 10, 30)
ns.Root("palette", f, "Macro palette", "TOPLEFT", "TOPLEFT", 16, -16, nil, { fixed = true })
f.title = ns.Text(f, 15)
f.title:SetPoint("LEFT", f, "TOPLEFT", 5, -16)
local slots = {}
for i = 1, 10 do
    local s = CreateFrame("Frame", nil, f)
    s:SetSize(SLOTW, 30)
    s:SetPoint("TOPLEFT", 112 + (i - 1) * SLOTW, 0)
    s.lit = s:CreateTexture(nil, "ARTWORK")
    s.lit:SetPoint("TOPLEFT", 2, -3)
    s.lit:SetPoint("BOTTOMRIGHT", f, "TOPLEFT", 110 + i * SLOTW, -27)
    s.lit:SetColorTexture(1, .62, .26, .30)
    s.reach = s:CreateTexture(nil, "OVERLAY")       -- green underline in range, red out of range
    s.reach:SetPoint("BOTTOMLEFT", 6, 3)
    s.reach:SetPoint("BOTTOMRIGHT", -6, 3)
    s.reach:SetHeight(2)
    s.name = ns.Text(s, 14, "CENTER")
    s.name:SetPoint("LEFT", 2, -1)
    s.name:SetPoint("RIGHT", -2, -1)
    s.pic = CreateFrame("Frame", nil, s)           -- the ability's picture, under its name
    s.pic:SetSize(36, 36)
    s.pic:SetPoint("TOP", 0, -31)
    s.pic.back = s.pic:CreateTexture(nil, "BACKGROUND")
    s.pic.back:SetPoint("TOPLEFT", -1, 1)
    s.pic.back:SetPoint("BOTTOMRIGHT", 1, -1)
    s.pic.back:SetColorTexture(0, 0, 0, .9)
    s.pic.icon = s.pic:CreateTexture(nil, "ARTWORK")
    s.pic.icon:SetAllPoints()
    s.pic.icon:SetTexCoord(.07, .93, .07, .93)
    s.cd = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
    s.cd:SetDrawEdge(false)
    local line = s:CreateTexture(nil, "BORDER")
    line:SetWidth(1)
    line:SetPoint("TOPLEFT", 0, -2)
    line:SetPoint("BOTTOM", f, "BOTTOM", 0, 2)
    line:SetColorTexture(1, 1, 1, .28)
    slots[i] = s
end
local cursor = ns.Cursor(f)
f:Hide()

local side, set, cur = "L", 1, 1
local function cooldowns()
    for i = 1, 10 do
        local e, s = ns.Slot(side, set, i), slots[i]
        s.cd:Clear()
        if e and e.k == "spell" then
            pcall(function() s.cd:SetCooldownFromDurationObject(C_Spell.GetSpellCooldownDuration(e.v, true)) end)
        end
    end
end
function ns.PaintReach()
    for i, s in ipairs(slots) do
        local r = ns.SlotReach(ns.Slot(side, set, i))
        s.reach:SetShown(r ~= nil)
        if r ~= nil then s.reach:SetColorTexture(unpack(r and ns.GREEN or ns.RED)) end
        if r == false then s.pic.icon:SetVertexColor(1, .42, .40) else s.pic.icon:SetVertexColor(1, 1, 1) end
        s.name:SetTextColor(unpack(r == false and ns.RED or i == cur and ns.HOT or ns.INK))
    end
end
function ns.DrawPalette(a, b, c)
    side, set, cur = a, b, c
    if ns.db.palette == 3 then return f:Hide() end
    f:SetScale(ns.Unit() * ns.Size("palette") * (ns.db.palette == 2 and .75 or 1))
    f.title:SetText(ns.Keys(side == "L" and "L2" or "R2", 22) .. "  Set " .. set)
    local pics = ns.db.icons
    f:SetHeight(pics and 72 or 30)
    for i, s in ipairs(slots) do
        local e = ns.Slot(side, set, i)
        s.name:SetText(e and e.name or "")
        local icon = pics and ns.SlotIcon(e)
        s.pic:SetShown(icon and true or false)
        if icon then s.pic.icon:SetTexture(icon) end
        s.cd:ClearAllPoints()
        if pics then s.cd:SetAllPoints(s.pic) else
            s.cd:SetPoint("TOPLEFT", 2, -3)
            s.cd:SetPoint("BOTTOMRIGHT", -2, 3)
        end
        s.lit:SetShown(i == cur)
    end
    ns.PaintReach()
    cursor:ClearAllPoints()
    cursor:SetPoint("RIGHT", slots[cur], "LEFT", 11, 0)
    cooldowns()
    f:Show()
end
function ns.HidePalette() f:Hide() end
ns.On("SPELL_UPDATE_COOLDOWN", function() if f:IsShown() then cooldowns() end end)
function ns.header:Fired() end
function ns.header:Empty() ns.Sound("deny") ns.Buzz(.5) end
end)
