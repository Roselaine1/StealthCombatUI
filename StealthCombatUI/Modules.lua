-- StealthCombatUI — Modules window
-- A Leatrix-style panel with a switch for every module, by category, so any part of the addon
-- can be turned off on its own to test it. Changes apply after a reload (a switched-off module
-- doesn't load at all), and the Reload UI button lights up when one is waiting.
--
-- Open it with /stealthui modules, or Ctrl-click the minimap button.
-- To track a problem down: Disable all, Reload UI, then switch modules back on a few at a time.

local _, ns = ...

local W, H = 720, 500
local SIDE = 170
local ROW = 46

local win, pages, sideButtons, rows = nil, {}, {}, {}
ns.ModuleRows = rows
local current = "overview"

local function Label(key)
    local m = ns.moduleInfoByKey[key]
    return m and m.label or key
end

local function ClassList(classes)
    local names = {}
    for class in pairs(classes) do
        table.insert(names, (LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[class]) or class:sub(1, 1) .. class:sub(2):lower())
    end
    table.sort(names)
    return table.concat(names, " and ")
end

-- What a module is doing right now, and what it will do after a reload.
local function Status(key)
    local wanted, loaded = ns.ModuleWanted(key), ns.moduleLoaded[key] and true or false
    local blocked, req = ns.ModuleBlocked(key)
    local willLoad = wanted and not blocked
    if blocked == "class" and wanted then
        return "|cff888888" .. ClassList(ns.moduleInfoByKey[key].classes) .. " only|r", false
    end
    if willLoad ~= loaded then
        return willLoad and "|cffffcc33on after reload|r" or "|cffffcc33off after reload|r", true
    end
    if blocked == "needs" and wanted then return "|cffff6655off: needs " .. Label(req) .. "|r", false end
    if loaded then return "|cff55dd66running|r", false end
    return "|cff888888off|r", false
end

local function PendingCount()
    local n = 0
    for _, m in ipairs(ns.MODULE_INFO) do
        local _, pending = Status(m.key)
        if pending then n = n + 1 end
    end
    return n
end

local Refresh

local function SetWanted(key, on)
    ns.SetModuleWanted(key, on)
    if on then -- switching something on also switches on what it needs
        for _, req in ipairs(ns.moduleInfoByKey[key].requires or {}) do
            if not ns.ModuleWanted(req) then
                ns.SetModuleWanted(req, true)
                ns.Print(Label(key) .. " needs " .. Label(req) .. ", so that's on too.")
            end
        end
    end
    Refresh()
end

-- === BUILDING =================================================================

local function Button(parent, text, w)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 110, 24)
    b:SetText(text)
    return b
end

local function BuildRow(page, m, y)
    local row = CreateFrame("Frame", nil, page)
    row:SetPoint("TOPLEFT", 0, y)
    row:SetPoint("RIGHT", page, "RIGHT", 0, 0)
    row:SetHeight(ROW)
    local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    check:SetSize(26, 26)
    check:SetPoint("TOPLEFT", 0, -2)
    check:SetScript("OnClick", function(self) SetWanted(m.key, self:GetChecked() and true or false) end)
    local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("TOPLEFT", check, "TOPRIGHT", 4, -5)
    name:SetText(m.label)
    local status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -7)
    status:SetJustifyH("RIGHT")
    local desc = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    desc:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
    desc:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    desc:SetJustifyH("LEFT")
    desc:SetTextColor(0.72, 0.72, 0.76)
    desc:SetText(m.desc)
    row.check, row.name, row.status, row.desc, row.key = check, name, status, desc, m.key
    table.insert(rows, row)
    return row
end

local function Build()
    win = CreateFrame("Frame", "SCUI_ModulesWindow", UIParent, "BackdropTemplate")
    win:SetSize(W, H)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if win.SetBackdrop then
        win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        win:SetBackdropColor(0.06, 0.06, 0.08, 0.96)
        win:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
    end
    table.insert(UISpecialFrames, "SCUI_ModulesWindow") -- Esc closes it

    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -16)
    title:SetText("StealthCombatUI")
    local sub = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("LEFT", title, "RIGHT", 10, -1)
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("StealthCombatUI", "Version")
        or (GetAddOnMetadata and GetAddOnMetadata("StealthCombatUI", "Version"))
    sub:SetText("Modules" .. (version and ("  ·  " .. version) or ""))
    sub:SetTextColor(0.6, 0.6, 0.65)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    local divider = win:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(1, 1, 1, 0.08)
    divider:SetPoint("TOPLEFT", SIDE, -46)
    divider:SetPoint("BOTTOMLEFT", SIDE, 48)
    divider:SetWidth(1)
    local line = win:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.08)
    line:SetPoint("TOPLEFT", 10, -44)
    line:SetPoint("TOPRIGHT", -10, -44)
    line:SetHeight(1)
    local bottomLine = win:CreateTexture(nil, "ARTWORK")
    bottomLine:SetColorTexture(1, 1, 1, 0.08)
    bottomLine:SetPoint("BOTTOMLEFT", 10, 46)
    bottomLine:SetPoint("BOTTOMRIGHT", -10, 46)
    bottomLine:SetHeight(1)

    -- the menu down the left
    local menu = { { key = "overview", label = "Overview" } }
    for _, c in ipairs(ns.MODULE_CATEGORIES) do table.insert(menu, c) end
    for i, item in ipairs(menu) do
        local b = CreateFrame("Button", nil, win)
        b:SetSize(SIDE - 24, 24)
        b:SetPoint("TOPLEFT", 12, -52 - (i - 1) * 26)
        b.sel = b:CreateTexture(nil, "BACKGROUND")
        b.sel:SetAllPoints()
        b.sel:SetColorTexture(0.3, 0.55, 1, 0.22)
        b.hl = b:CreateTexture(nil, "HIGHLIGHT")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(1, 1, 1, 0.06)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b.text:SetPoint("LEFT", 10, 0)
        b.text:SetText(item.label)
        b.key = item.key
        b:SetScript("OnClick", function() current = item.key; Refresh() end)
        sideButtons[i] = b
    end

    -- one page per category
    local overview = CreateFrame("Frame", nil, win)
    overview:SetPoint("TOPLEFT", SIDE + 18, -56)
    overview:SetPoint("BOTTOMRIGHT", -18, 56)
    local text = overview:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT")
    text:SetPoint("RIGHT")
    text:SetJustifyH("LEFT")
    text:SetSpacing(4)
    overview.text = text
    pages.overview = overview
    for _, c in ipairs(ns.MODULE_CATEGORIES) do
        local page = CreateFrame("Frame", nil, win)
        page:SetPoint("TOPLEFT", SIDE + 18, -56)
        page:SetPoint("BOTTOMRIGHT", -18, 56)
        local y = 0
        for _, m in ipairs(ns.MODULE_INFO) do
            if m.cat == c.key then
                BuildRow(page, m, y)
                y = y - ROW
            end
        end
        pages[c.key] = page
    end

    -- the buttons along the bottom
    local all = Button(win, "Enable all")
    all:SetPoint("BOTTOMLEFT", 14, 14)
    all:SetScript("OnClick", function()
        for _, m in ipairs(ns.MODULE_INFO) do ns.SetModuleWanted(m.key, true) end
        Refresh()
    end)
    local none = Button(win, "Disable all")
    none:SetPoint("LEFT", all, "RIGHT", 8, 0)
    none:SetScript("OnClick", function()
        for _, m in ipairs(ns.MODULE_INFO) do ns.SetModuleWanted(m.key, false) end
        Refresh()
    end)
    local reload = Button(win, "Reload UI", 120)
    reload:SetPoint("BOTTOMRIGHT", -14, 14)
    reload:SetScript("OnClick", function() ReloadUI() end)
    reload.glow = reload:CreateTexture(nil, "OVERLAY")
    reload.glow:SetPoint("TOPLEFT", -6, 6)
    reload.glow:SetPoint("BOTTOMRIGHT", 6, -6)
    reload.glow:SetTexture("Interface\\Buttons\\UI-Panel-Button-Glow")
    reload.glow:SetTexCoord(0, 0.75, 0, 0.609375)
    reload.glow:SetBlendMode("ADD")
    reload.glow:SetAlpha(0)
    win.reload = reload
    local note = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("RIGHT", reload, "LEFT", -12, 0)
    note:SetJustifyH("RIGHT")
    win.note = note

    local t = 0
    win:SetScript("OnUpdate", function(_, elapsed)
        t = t + elapsed
        reload.glow:SetAlpha(win.pending and (0.45 + 0.45 * math.sin(t * 4)) or 0)
    end)
    win:Hide()
end

-- === FILLING IN ===============================================================

function Refresh()
    if not win then return end
    for _, b in ipairs(sideButtons) do b.sel:SetShown(b.key == current) end
    for key, page in pairs(pages) do page:SetShown(key == current) end
    for _, row in ipairs(rows) do
        local wanted = ns.ModuleWanted(row.key)
        row.check:SetChecked(wanted)
        local status = Status(row.key)
        row.status:SetText(status)
        local blocked = ns.ModuleBlocked(row.key)
        local dim = blocked == "class"
        row.name:SetTextColor(dim and 0.5 or 1, dim and 0.5 or 0.82, dim and 0.5 or 0)
    end
    local running, total = 0, 0
    for _, m in ipairs(ns.MODULE_INFO) do
        total = total + 1
        if ns.moduleLoaded[m.key] then running = running + 1 end
    end
    pages.overview.text:SetText(
        ("|cffffd100%d of %d modules are running.|r\n\n"):format(running, total) ..
        "Every part of StealthCombatUI is a module you can switch off on its own. A module " ..
        "that's off doesn't load at all, so it can't affect the game in any way.\n\n" ..
        "|cffffd100Tracking a problem down|r\n" ..
        "1.  Click |cffffffffDisable all|r, then |cffffffffReload UI|r. If the problem is gone, it's " ..
        "one of the modules.\n" ..
        "2.  Switch a few modules back on, reload, and check again.\n" ..
        "3.  When the problem comes back, it's in the last few you switched on. Turn those off " ..
        "one at a time to find which.\n\n" ..
        "Changes apply after a reload. The |cffffffffReload UI|r button glows when a change is waiting.\n" ..
        "Your settings for a module are kept while it's off.")
    local pending = PendingCount()
    win.pending = pending > 0
    win.note:SetText(pending > 0 and ("|cffffcc33%d change%s waiting for a reload|r"):format(pending, pending == 1 and "" or "s") or "")
end

function ns.ToggleModules()
    if not win then Build() end
    if win:IsShown() then win:Hide() else win:Show(); Refresh() end
end

ns.Command("modules", function() ns.ToggleModules() end, "switch each part of the addon on or off (for testing)", 1)
