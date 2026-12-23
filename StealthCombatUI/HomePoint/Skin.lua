-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- The look: striped glass with a rule above and below, pill buttons, letter-spaced text.
-- Every size in this addon is written for a 1920x1080 screen and scaled to fit the real one.
local _, ns = ...

ns.themes = {
    { name = "Indigo", bg = { .15, .11, .36 }, rule = { .82, .80, .97 }, pill = { .56, .58, .90 } },
    { name = "Wine",   bg = { .33, .08, .16 }, rule = { .97, .82, .80 }, pill = { .82, .47, .53 } },
    { name = "Pine",   bg = { .06, .25, .19 }, rule = { .80, .95, .84 }, pill = { .42, .72, .57 } },
    { name = "Slate",  bg = { .13, .14, .18 }, rule = { .86, .87, .90 }, pill = { .56, .59, .66 } },
    { name = "Ocean",    bg = { .03, .17, .42 } },
    { name = "Teal",     bg = { .02, .27, .30 } },
    { name = "Violet",   bg = { .27, .08, .40 } },
    { name = "Rose",     bg = { .44, .12, .27 } },
    { name = "Ember",    bg = { .42, .15, .04 } },
    { name = "Amber",    bg = { .36, .24, .04 } },
    { name = "Moss",     bg = { .20, .25, .07 } },
    { name = "Cocoa",    bg = { .24, .15, .10 } },
    { name = "Midnight", bg = { .03, .04, .12 } },
    { name = "Black",    bg = { .02, .02, .02 }, rule = { .80, .80, .80 }, pill = { .46, .46, .48 } },
    { name = "Your own", own = true },
}
-- Lines and buttons are worked out from the background, so every color comes as a matching set.
local function match(t)
    local r, g, b = unpack(t.bg)
    local top = math.max(r, g, b, .05)
    local function lift(v, floor, high) return floor + (high - floor) * v / top end
    t.rule = { lift(r, .74, 1), lift(g, .74, 1), lift(b, .74, 1) }
    t.pill = { lift(r, .40, .90), lift(g, .40, .90), lift(b, .40, .90) }
end
for _, t in ipairs(ns.themes) do if t.bg and not t.rule then match(t) end end
function ns.ThemeNames()
    local n = {}
    for i, t in ipairs(ns.themes) do n[i] = t.name end
    return n
end
ns.INK = { 1, 1, .98 }
ns.DIM = { .62, .62, .68 }
ns.GOLD = { 1, .90, .62 }
ns.HOT = { 1, .66, .30 }        -- the selected button
local FONT = { text = "Fonts\\text.ttf", menu = "Fonts\\menu.ttf", label = "Fonts\\label.ttf" }
function ns.Font(kind) return ns.PATH .. FONT[kind or "text"] end
local skinned, pills, roots = {}, {}, {}

function ns.Text(parent, size, justify, kind)
    local t = parent:CreateFontString(nil, "OVERLAY")
    t:SetFont(ns.Font(kind), size or 14, "OUTLINE")
    t:SetShadowOffset(1, -1)
    t:SetShadowColor(0, 0, 0, .9)
    t:SetTextColor(unpack(ns.INK))
    t:SetJustifyH(justify or "LEFT")
    t:SetWordWrap(false)
    return t
end

-- Swaps button names for their pictures. With Circle set to confirm, Cross and Circle trade places.
local PADS = { "Cross", "Circle", "Square", "Triangle", "L1", "R1", "L2", "R2", "L3", "R3", "D-pad" }
local OTHER = { Cross = "Circle", Circle = "Cross" }
function ns.Keys(text, size)
    if not text or not ns.db then return text end
    local swap = ns.db.swap and not text:find("Swaps", 1, true)
    for i, w in ipairs(PADS) do text = text:gsub("%f[%w]" .. w:gsub("%-", "%%-") .. "%f[%W]", "\1" .. i .. "\2") end
    text = text:gsub("\1(%d+)\2( ?o?f?)", function(i, after)
        local w = PADS[tonumber(i)]
        if after == " of" then return w .. after end            -- part of a spell's name
        if swap then w = OTHER[w] or w end
        if not ns.db.glyphs then return w .. after end
        return ("|T%sArt\\pad_%s.tga:%d:%d|t"):format(ns.PATH, w:lower():gsub("%-", ""), size or 20, size or 20) .. after
    end)
    if ns.db.glyphs then text = text:gsub("(pad_%w+%.tga:%d+:%d+|t):", "%1") end        -- a picture needs no colon
    return text
end

local function theme()
    local t = ns.themes[ns.db and ns.db.theme or 1] or ns.themes[1]
    if t.own then
        t.bg = { ns.db.red / 25, ns.db.green / 25, ns.db.blue / 25 }      -- kept dark enough for white text
        match(t)
    end
    return t
end
function ns.ThemeColor() return theme().bg end
local function art(f, name, layer, sub)
    local t = f:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetTexture(ns.PATH .. "Art\\" .. name .. ".tga")
    return t
end
local function rules(f, c)
    for _, r in ipairs({ f.topA, f.topB, f.low }) do r:SetVertexColor(c[1], c[2], c[3]) end
end
local function paint(f)
    local t = theme()
    local solid = (ns.db and ns.db.glass or 9) / 10
    f.base:SetAlpha(solid * 1.1)
    f.tint:SetVertexColor(t.bg[1], t.bg[2], t.bg[3], solid)
    f.lines:SetVertexColor(t.rule[1], t.rule[2], t.rule[3], .10)
    f.lines:SetShown(not ns.db or ns.db.stripes)
    if not f.lit then rules(f, t.rule) end
end

-- label sits in a gap in the top rule, near the right
function ns.Window(name, parent, w, h, label)
    local f = CreateFrame("Frame", name, parent or UIParent)
    f:SetSize(w, h)
    f.base = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.base:SetAllPoints()
    f.base:SetColorTexture(.02, .02, .05, .52)
    f.tint = art(f, "tint", "BACKGROUND", -7)
    f.tint:SetAllPoints()
    f.lines = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    f.lines:SetTexture(ns.PATH .. "Art\\lines.tga", "REPEAT", "REPEAT")
    f.lines:SetHorizTile(true)
    f.lines:SetVertTile(true)
    f.lines:SetAllPoints()
    f.low = art(f, "line", "BORDER", 1)
    f.low:SetPoint("BOTTOMLEFT", 0, -3)
    f.low:SetPoint("BOTTOMRIGHT", 0, -3)
    f.low:SetHeight(6)
    f.label = ns.Text(f, 11, "CENTER", "label")
    f.label:SetPoint("CENTER", f, "TOPRIGHT", -58, 0)
    f.label:SetText(label or "")
    f.topA, f.topB = art(f, label and "rule" or "line", "BORDER", 1), art(f, "rule", "BORDER", 1)
    f.topA:SetHeight(6)
    f.topB:SetHeight(6)
    f.topA:SetPoint("TOPLEFT", 0, 3)
    if label then
        f.topA:SetPoint("RIGHT", f.label, "LEFT", 6, 0)
        f.topB:SetPoint("TOPRIGHT", 0, 3)
        f.topB:SetPoint("LEFT", f.label, "RIGHT", -2, 0)
        f.topB:SetTexCoord(1, 0, 0, 1)
    else
        f.topA:SetPoint("TOPRIGHT", 0, 3)
        f.topB:Hide()
    end
    function f:Light(on)      -- gold rules: focused, or locked on
        self.lit = on or nil
        if on then rules(self, ns.GOLD) else rules(self, theme().rule) end
    end
    skinned[#skinned + 1] = f
    paint(f)
    return f
end
function ns.Repaint()
    for _, f in ipairs(skinned) do paint(f) end
    for _, p in ipairs(pills) do p:Pick(p.on) end
end

function ns.Pill(parent, w, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b.skin = art(b, "pill", "ARTWORK")
    b.skin:SetAllPoints()
    b.text = ns.Text(b, h * .82, "LEFT", "menu")
    b.text:SetPoint("LEFT", 5, 1)
    b.text:SetPoint("RIGHT", -4, 1)
    b.more = art(b, "more", "OVERLAY")
    b.more:SetSize(h * .75, h * .75)
    b.more:SetPoint("RIGHT", -1, 0)
    b.more:Hide()
    function b:Pick(on)
        self.on = on
        local c = theme().pill
        if on then self.skin:SetVertexColor(.62, .38, .20) else self.skin:SetVertexColor(c[1], c[2], c[3]) end
        self.text:SetTextColor(unpack(on and ns.HOT or self.dim and ns.DIM or ns.INK))
    end
    pills[#pills + 1] = b
    b:Pick(false)
    return b
end

-- One design pixel in UI units. 1080 of them fill the screen at WoW's normal UI scale, and they shrink and grow
-- with WoW's own UI Scale setting like everything else does.
function ns.Unit() return 768 / 1080 * ns.db.scale end
function ns.Size(key) return ns.db.size[key] or 1 end
function ns.Has(key) return ns.Up() and not ns.db.off[key] end        -- is this window switched on?
-- auto(d, frame) may adjust the default spot, for windows that sit against something else.
-- opt: fixed (can't be switched off), place (a function that does its own placing), stretch (width and lines instead)
function ns.Root(key, f, label, point, rel, x, y, auto, opt)
    local r = opt or {}
    r.key, r.frame, r.label, r.d, r.auto = key, f, label, { point, rel, x, y }, auto
    roots[#roots + 1] = r
    roots[key] = r
    if f then f:SetFrameStrata("HIGH") end
    return r
end
function ns.Spot(r)
    if r.auto then r.auto(r.d, r.frame) end
    return ns.db.pos[r.key] or r.d
end
function ns.Place()
    if not ns.db then return end
    for _, r in ipairs(roots) do
        local p = ns.Spot(r)
        if r.place then
            r.place(p)
        else
            local z = ns.Size(r.key)
            r.frame:SetScale(ns.Unit() * z)
            r.frame:ClearAllPoints()
            r.frame:SetPoint(p[1], UIParent, p[2], p[3] / z, p[4] / z)      -- margins stay put when a window grows
        end
    end
end
ns.roots = roots
function ns.ScreenWidth() return UIParent:GetWidth() / ns.Unit() end
function ns.ScreenHeight() return UIParent:GetHeight() / ns.Unit() end
-- Menus and the compass stand on top of the chat log, wherever it is and however tall.
function ns.AboveChat(d)
    d[3], d[4] = 16, 40
    if ns.Has("log") then
        local p = ns.Spot(roots.log)
        if p[1] == "BOTTOMLEFT" and p[4] < 300 then d[3], d[4] = p[3], p[4] + ns.LogHeight() * ns.Size("log") + 4 end
        return
    end
    local top = ChatFrame1 and ChatFrame1:GetTop()
    if top and not (issecretvalue and issecretvalue(top)) and top < UIParent:GetHeight() * .5 then d[4] = top / ns.Unit() + 12 end
end

function ns.Cursor(parent)
    local c = CreateFrame("Frame", nil, parent)       -- its own frame, so it always draws on top
    c:SetFrameLevel(parent:GetFrameLevel() + 10)
    c:SetSize(26, 26)
    art(c, "pointer", "OVERLAY"):SetAllPoints()
    return c
end

function ns.Bar(parent, w, h, r, g, b)
    local s = CreateFrame("StatusBar", nil, parent)
    s:SetSize(w, h)
    s:SetStatusBarTexture(ns.PATH .. "Art\\bar.tga")
    s:SetStatusBarColor(r, g, b)
    local bg = s:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -1, 1)
    bg:SetPoint("BOTTOMRIGHT", 1, -1)
    bg:SetColorTexture(.05, .04, .08, .85)
    s.back = bg
    return s
end

-- A list with a pointer. items = { { text=, right=, icon=, dim=, k= }, ... }
-- Commands are pill buttons. Spells, items and settings are plain rows.
local function follow(f, title, items, index, each)
    local n = #items
    local first = math.max(1, math.min(index - math.floor(f.max / 2), n - f.max + 1))
    f.heading = title
    f.count = n > f.max and (index .. "/" .. n) or ""
    f.cursor:Hide()
    for i, r in ipairs(f.rows) do
        local at = first + i - 1
        local it = items[at]
        r.index = it and at or nil
        r:SetShown(it ~= nil)
        if it then
            each(r, it, at == index)
            if at == index then
                f.cursor:ClearAllPoints()
                f.cursor:SetPoint("RIGHT", r, "LEFT", 3, 0)
                f.cursor:Show()
            end
        end
    end
    return math.max(1, math.min(n, f.max))
end
local function clicks(f, r) r:SetScript("OnClick", function() if f.click and r.index then f.click(r.index) end end) end

function ns.Commands(name, rows)
    local f = ns.Window(name, UIParent, 128, rows * 17 + 8)
    f.rows, f.max = {}, rows
    for i = 1, rows do
        local r = ns.Pill(f, 100, 16)
        r:SetPoint("TOPLEFT", 23, -4 - (i - 1) * 17)
        clicks(f, r)
        f.rows[i] = r
    end
    f.cursor = ns.Cursor(f)
    f:Hide()
    function f:Set(title, items, index)
        local shown = follow(self, title, items, index, function(r, it, on)
            r.dim = it.dim
            r.text:SetText(it.text)
            r.more:SetShown(it.k == "menu")
            r:Pick(on)
        end)
        self:SetHeight(shown * 17 + 8)
        self:Show()
    end
    return f
end

function ns.List(name, width, rows)
    local f = ns.Window(name, UIParent, width, rows * 20 + 10)
    f.rows, f.max = {}, rows
    for i = 1, rows do
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(20)
        r:SetPoint("TOPLEFT", 24, -5 - (i - 1) * 20)
        r:SetPoint("RIGHT", -10, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 2, 0)
        r.icon:SetTexCoord(.07, .93, .07, .93)
        r.right = ns.Text(r, 14, "RIGHT")
        r.right:SetPoint("RIGHT")
        r.text = ns.Text(r, 14)
        clicks(f, r)
        f.rows[i] = r
    end
    f.cursor = ns.Cursor(f)
    f:Hide()
    function f:Set(title, items, index)
        local shown = follow(self, title, items, index, function(r, it, on)
            r.icon:SetShown(it.icon ~= nil)
            if it.icon then r.icon:SetTexture(it.icon) end
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", it.icon and 26 or 4, 0)
            r.text:SetPoint("RIGHT", r.right, "LEFT", -8, 0)
            r.text:SetText(it.text)
            r.right:SetText(it.right or "")
            r.text:SetTextColor(unpack(on and ns.GOLD or it.dim and ns.DIM or ns.INK))
            local reach = it.k == "spell" and ns.SlotReach(it)      -- spell lists say what's in range
            if reach ~= nil and it.k == "spell" then r.right:SetText(reach and "In range" or "Out of range") end
            r.right:SetTextColor(unpack(it.k ~= "spell" and ns.INK or reach and ns.GREEN or ns.RED))
        end)
        self:SetHeight(shown * 20 + 10)
        self:Show()
    end
    return f
end

-- The bar across the top: what's open on the left, what it does on the right.
local bar = ns.Window("HomePointHelp", UIParent, 1888, 30, "Help")
ns.Root("help", bar, "Help bar", "TOPLEFT", "TOPLEFT", 16, -16, function(_, f) f:SetWidth((ns.ScreenWidth() - 32) / ns.Size("help")) end, { fixed = true })
bar.title = ns.Text(bar, 15)
bar.title:SetPoint("LEFT", 5, -1)
bar.split = bar:CreateTexture(nil, "BORDER")
bar.split:SetSize(1, 26)
bar.split:SetPoint("LEFT", 112, 0)
bar.split:SetColorTexture(1, 1, 1, .28)
bar.text = ns.Text(bar, 15)
bar.text:SetPoint("LEFT", bar.split, "RIGHT", 8, -1)
bar.text:SetPoint("RIGHT", bar, "RIGHT", -120, -1)
bar:Hide()
function ns.BarTitle(t)
    bar.title:SetText(t)
    bar.split:SetPoint("LEFT", math.max(112, (bar.title:GetStringWidth() or 0) + 14), 0)
end
function ns.Help(title, text)
    if not title then return bar:Hide() end
    ns.BarTitle(title)
    bar.text:SetText(ns.Keys(text or ""))
    bar:Show()
end
ns.bar = bar
end)
