-- StealthCombatUI — Settings window
-- One window for everything, Leatrix-style:
--   * left: Overview and the categories
--   * middle: the modules in that category, each with its on/off switch and what it's doing
--   * right: the selected module — what it does, all its settings (checkboxes, sliders), the
--     size of its window, and buttons for its own windows
-- Switching a module on or off applies after a reload (a module that's off doesn't load at
-- all); the Reload UI button glows when a change is waiting. Settings apply straight away.
--
-- Open it with /stealthui options (or /stealthui modules), right-click or Ctrl-click the
-- minimap button, or from Blizzard's settings (Esc > Options > AddOns > StealthCombatUI).

local _, ns = ...

local W, H = 920, 560
local SIDE, LIST = 170, 300
local ROW = 38
local PANE_W = W - (SIDE + LIST + 26) - 18 -- the settings pane's width (text wraps to it)

local win, sideButtons = nil, {}
local rows = {}
ns.ModuleRows = rows
local current, selected = "overview", nil
local pane, paneWidgets = nil, {}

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

-- What a module is doing now, and what it will do after a reload.
local function Status(key)
    local wanted, loaded = ns.ModuleWanted(key), ns.moduleLoaded[key] and true or false
    local blocked, req = ns.ModuleBlocked(key)
    local willLoad = wanted and not blocked
    if blocked == "class" then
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

-- Buttons for everything a module can do beyond its settings, so nothing needs a typed command.
-- { label, "command" }            runs that /stealthui command
-- { label, fn }                   runs fn
-- ask = "question", default = ... asks for a name or number first ("%s" in the command is the answer)
-- confirm = "question"            asks yes or no first (for things that can't be undone)
-- delay = seconds, note = "..."   runs it after a moment (to point the mouse at something first)
-- A label can be a function (the button then shows the current state); a module's whole list
-- can be a function (buttons made from what the module has, like the class tools).
local function Kit() return ns.Kit end
local function OnOffWord(v) return v and "on" or "off" end
local function Music(key, default)
    return function() local db = ns.db.stealthMusic return db and db[key] or default end
end

local ACTIONS = {
    UIScale = {
        { "Sharpest size for my screen", "scale pixel" },
        { "Back to the game's own scale", "scale off" },
    },
    Fader = {
        { function() return "Peek key: " .. (ns.db.peekKey or "ALT") end, "peek next" },
        { "Check my action bars", "bars" },
    },
    HUD = {
        { "Move the HUD (click again to lock)", "hud move" },
        { "Put the HUD back", "hud reset" },
    },
    Controller = {
        { "Controller settings", "controller" },
        { function()
            local hp = _G.HomePoint
            return "Swap by itself: " .. OnOffWord(hp and hp.db and hp.db.auto)
        end, "controller swap" },
    },
    SpellFX = { { "Show every effect", "fx test" } },
    Cooldowns = { { "Put the strip back", "cooldowns reset" } },
    PvPSounds = {
        { "Hear the kill sound", "pvpsound test" },
        { "Hear the death sound", "pvpsound test death" },
        { "Kill sound file...", "pvpsound honor %s", ask = "Sound file for an honorable kill (in the addon's Sounds folder):",
            default = function() return ns.db.pvpSounds.honor end },
        { "Death sound file...", "pvpsound death %s", ask = "Sound file for a PvP death (in the addon's Sounds folder):",
            default = function() return ns.db.pvpSounds.death end },
    },
    ClassKit = function()
        local list = {
            { "List my tools in chat", "kit" },
            { "Put the bar back", "kit reset" },
            { "Bring back hidden tools", "kit wake" },
        }
        local kit = Kit()
        for _, t in ipairs(kit and kit.Tools and kit.Tools() or {}) do
            table.insert(list, { function() return ("%s: %s"):format(t.name, OnOffWord(not ns.db.kit.off[t.key])) end,
                "kit tool " .. t.key, base = "kit tool" })
        end
        return list
    end,
    Buffs = function()
        local list = { { "List my buffs in chat", "buffs" } }
        local kit = Kit()
        for _, b in ipairs(kit and kit.BuffList and kit.BuffList() or {}) do
            table.insert(list, { function() return ("%s: %s"):format(b.name, OnOffWord(not ns.db.buffs.skip[b.name])) end,
                "buffs " .. b.name:lower(), base = "buffs" })
        end
        return list
    end,
    Ledger = {
        { "Open the Shadow Ledger", "ledger" },
        { "Start a new session", "ledger reset" },
        { "Clear all-time totals", "ledger reset all",
            confirm = "Clear this character's all-time pickpocket and lockbox totals? This can't be undone." },
    },
    Lockpick = { { "What it sees in my bags", "lockpick status" } },
    Wardrobe = {
        { "Open the Wardrobe", "wardrobe" },
        { "Save the gear I'm wearing", "wardrobe save" },
        { "What's on, and why", "wardrobe status" },
        { "Check what's under my mouse", "wardrobe check", delay = 3,
            note = "Point the mouse at the corpse, herb or ore now: checking in 3 seconds." },
    },
    QuestClean = {
        { "Clear out finished quest items", "questclean" },
        { "List my quest items in chat", "questitems" },
        { "Show my always-keep list", "questclean keep" },
        { "Forget my always-keep list", "questclean forget", confirm = "Forget every item you chose to always keep?" },
    },
    Bags = { { "Sort my bags now", "sort" } },
    Narrator = { { "Play a caption now", "narrator" } },
    BRDRoute = {
        { "Start the run over", "brd restart" },
        { "Put the window back", "brd reset" },
    },
    Tumblers = { { "Show the lock", "tumblers" } },
    Nightfall = { { "Test: play the pop-up", "nightfall" } },
    KillCam = {
        { "Show it (drag to move)", "killcam" },
        { "Put it back", "killcam reset" },
    },
    Camp = {
        { "What it sees here", "camp" },
        { "Put the button back", "camp reset" },
    },
    Auction = {
        { "Scan the auction house now", "ah scan" },
        { "Price status", "ah" },
    },
    Restock = { { "Edit the restock list", "restock" } },
    RareAlert = {
        { "Show a test alert", "rare test" },
        { "Alert again for rares seen", "rare reset" },
    },
    TurnIns = {
        { "Show my turn-ins in chat", "turnin" },
        { "Add the quest I have open", "turnin add" },
        { "Remove the quest I have open", "turnin remove" },
        { "Add a quest by name...", "turnin add %s", ask = "Name of the quest to hand in for you:" },
        { "Remove a quest by name...", "turnin remove %s", ask = "Name of the quest to take off your list:" },
    },
    FarmTracker = {
        { "Open the farming tracker", "farm" },
        { "Start a new session", "farm reset" },
        { "Track experience", "farm xp" },
        { "Track my watched reputation", "farm rep" },
    },
    Wisp = {
        { "Add my target", "wisp target" },
        { "Add someone by name...", "wisp add %s", ask = "Name of the person to give a wisp (First Surname):" },
        { "Remove someone...", "wisp remove %s", ask = "Name of the person to take the wisp from:" },
        { "List my contacts in chat", "wisp list" },
        { "Automatic contacts...", "wisp auto %s", ask = "How often you need to group with someone before they get a wisp by themselves (0 = never):",
            default = function() return ns.db.wisp.autoThreshold end },
        { "Turn on friendly nameplates", "wisp nameplates" },
        { function() local m = ns.db.wisp.model or 0 return "Wisp look: " .. (m > 0 and ("model " .. m) or "2D orb") end, "wisp model next" },
    },
    AFKScreen = function()
        local list = {
            -- what the look is, in words (and whether its paintings are here yet)
            { function() return ns.AFKLookStatus and ns.AFKLookStatus() or "" end, info = true },
            { "See it now (click it to close)", "afk test" },
        }
        -- the look, per character: the chosen one marked
        local function Look(look, name)
            table.insert(list, { function()
                local on = ns.AFKLook and ns.AFKLook() == look
                return on and ("|cffffd100" .. name .. " look (chosen)|r") or (name .. " look")
            end, "afk look " .. look, base = "afk look" })
        end
        Look("classic", "Classic")
        local rogue = ns.IsClass and ns.IsClass("ROGUE")
        if rogue then Look("noir", "Noir") end
        Look("frontier", "Frontier")
        local look = ns.AFKLook and ns.AFKLook() or "classic"
        if rogue then
            table.insert(list, { "See the office scene", "afk test office" })
            table.insert(list, { "See the street scene", "afk test street" })
        end
        if look == "frontier" then
            table.insert(list, { "See the cabin scene", "afk test cabin" })
            table.insert(list, { "See the campfire scene", "afk test campfire" })
        end
        if rogue or look ~= "classic" then
            local function T() return ns.AFKThemes and ns.AFKThemes[look] or ns.AFKNoir end
            table.insert(list, { function() return "Me painted in: " .. OnOffWord(T() and T().Painted()) end, "afk painted" })
            table.insert(list, { function() return "Videos: " .. OnOffWord(T() and T().Motion()) end, "afk motion" })
        end
        table.insert(list, { "What typing did last time", "afk chat" })
        return list
    end,
    StealthMusic = {
        { "Play or stop the music", "stealthmusic test" },
        { "Hear the alert", "stealthmusic testalert" },
        { "Hear the Evasion theme", "stealthmusic testevasion" },
        { "Why don't I hear it?", "stealthmusic check" },
        { "What happened last time", "stealthmusic why" },
        { "Music file...", "stealthmusic file %s", ask = "Music file to play in stealth (in the addon's Sounds folder):",
            default = Music("file", "stealth.ogg") },
        { "Alert sound file...", "stealthmusic alert %s", ask = "Sound file for the alert when you're knocked out of stealth:",
            default = Music("alertFile") },
        { "Alert music file...", "stealthmusic alertmusic %s", ask = "Music that plays after the alert (or a number of seconds for the test):",
            default = Music("alertMusicFile") },
        { "Evasion theme file...", "stealthmusic evasion %s", ask = "Music file for Evasion:", default = Music("evasionFile") },
        { "Evasion theme: while Evasion lasts", "stealthmusic evasion buff" },
        { "Evasion theme: until the fight ends", "stealthmusic evasion fight" },
    },
    Intel = {
        { "Show the briefing now", "intel show" },
        { "Is the quest database loaded?", "intel" },
        { "Put the briefing back", "intel reset" },
    },
    Codec = {
        { "Make a test call", "codec test" },
        { "Put the codec back", "codec reset" },
    },
}

local function ActionsFor(key)
    local list = ACTIONS[key]
    if type(list) == "function" then list = list() end
    return list or {}
end

local function LabelOf(action)
    return type(action[1]) == "function" and action[1]() or action[1]
end

-- Every command the window's buttons run ("wisp add" for one that asks a name first): the
-- tests check that nothing needs typing.
function ns.ButtonCommands()
    local set = { minimap = true } -- the minimap button's own button along the bottom
    for key in pairs(ACTIONS) do
        for _, a in ipairs(ActionsFor(key)) do
            if type(a[2]) == "string" then set[(a[2]:gsub("%s*%%s$", ""))] = true end
            if a.base then set[a.base] = true end
        end
    end
    return set
end

local function RunCommand(line)
    local cmd, rest = line:match("^(%S+)%s*(.-)$")
    if ns.commands[cmd] then
        ns.fromButton = true -- (no typed-command help after a button)
        local ok, err = pcall(ns.commands[cmd].fn, rest)
        ns.fromButton = nil
        if not ok then geterrorhandler()(err) end
    else ns.Print(Label(selected) .. " isn't running right now.") end
end

local RefreshLabels
local function Run(action)
    local what = action[2]
    if type(what) == "function" then
        what()
    elseif action.ask then
        local default = action.default
        if type(default) == "function" then default = default() end
        ns.Ask(action.ask, function(text)
            RunCommand((what:gsub("%%s", function() return text end)))
            RefreshLabels()
        end, default)
    elseif action.confirm then
        ns.Confirm(action.confirm, function() RunCommand(what); RefreshLabels() end)
    elseif action.delay then
        if action.note then ns.Print(action.note) end
        C_Timer.After(action.delay, function() RunCommand(what) end)
    else
        RunCommand(what)
    end
    RefreshLabels()
end

-- === WIDGETS ==================================================================

local function Button(parent, text, w)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 110, 24)
    b:SetText(text)
    return b
end

local function Line(parent, a, b, horizontal)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(1, 1, 1, 0.08)
    if horizontal then t:SetHeight(1) else t:SetWidth(1) end
    t:SetPoint(a[1], a[2], a[3]); t:SetPoint(b[1], b[2], b[3])
    return t
end

local function Percent(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end

-- A setting with a tick box.
local function CheckSetting(parent, opt, y)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, y)
    f:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
    local check = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", 0, 0)
    check:SetChecked(ns.GetOption(opt[1]) and true or false)
    check:SetScript("OnClick", function(self) ns.SetOption(opt, self:GetChecked() and true or false) end)
    local name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("TOPLEFT", check, "TOPRIGHT", 4, -4)
    name:SetWidth(PANE_W - 30) -- a set width, so wrapped text measures right straight away
    name:SetJustifyH("LEFT")
    name:SetText(opt[2])
    local tip = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    tip:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
    tip:SetWidth(PANE_W - 30)
    tip:SetJustifyH("LEFT")
    tip:SetTextColor(0.65, 0.65, 0.7)
    tip:SetText(opt[3] or "")
    local tipH = tonumber(tip.GetStringHeight and tip:GetStringHeight()) or 12
    local nameH = tonumber(name.GetStringHeight and name:GetStringHeight()) or 14
    local height = 10 + math.max(14, nameH) + math.max(12, tipH)
    f:SetHeight(height)
    f.check, f.path = check, opt[1]
    return f, height + 8
end

-- A setting with a slider.
local function SliderSetting(parent, opt, y)
    local range = opt[5]
    local function Show(v) return range[4] and range[4]:format(v) or Percent(v) end
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, y)
    f:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
    f:SetHeight(46)
    local name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    name:SetPoint("TOPLEFT", 4, 0)
    name:SetText(opt[2])
    local value = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    value:SetPoint("TOPRIGHT", -4, 0)
    local slider = CreateFrame("Slider", nil, f, "BackdropTemplate")
    slider:SetOrientation("HORIZONTAL")
    slider:SetPoint("TOPLEFT", 4, -20)
    slider:SetPoint("RIGHT", f, "RIGHT", -4, 0)
    slider:SetHeight(16)
    if slider.SetBackdrop then
        slider:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background",
            edgeFile = "Interface\\Buttons\\UI-SliderBar-Border", edgeSize = 8, tile = true, tileSize = 8,
            insets = { left = 3, right = 3, top = 6, bottom = 6 } })
    end
    slider:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    slider:SetMinMaxValues(range[1], range[2])
    slider:SetValueStep(range[3])
    if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
    local v = tonumber(ns.GetOption(opt[1])) or range[1]
    f.setting = true
    slider:SetValue(v)
    value:SetText(Show(v))
    f.setting = false
    slider:SetScript("OnValueChanged", function(_, val)
        if f.setting then return end
        val = math.floor(val / range[3] + 0.5) * range[3]
        value:SetText(Show(val))
        ns.SetOption(opt, val)
    end)
    if opt[3] then
        f:EnableMouse(true)
        f:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(opt[2], 1, 0.82, 0)
            GameTooltip:AddLine(opt[3], 1, 1, 1, true)
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    f.slider, f.value, f.path = slider, value, opt[1]
    return f, 52
end

-- === THE RIGHT-HAND PANE ======================================================

local function ClearPane()
    for _, w in ipairs(paneWidgets) do w:Hide(); w:ClearAllPoints() end
    wipe(paneWidgets)
end

local function ShowModule(key)
    selected = key
    ClearPane()
    for _, row in ipairs(rows) do row.sel:SetShown(row.key == key) end
    if not key then pane:Hide() return end
    pane:Show()
    local m = ns.moduleInfoByKey[key]
    pane.title:SetText(m.label)
    pane.desc:SetText(m.desc)
    local needs = ""
    if m.requires then
        local list = {}
        for _, r in ipairs(m.requires) do table.insert(list, Label(r)) end
        needs = "   ·   needs " .. table.concat(list, ", ")
    end
    pane.needs = needs
    pane.status:SetText(Status(key) .. "|cff888888" .. needs .. "|r")
    local y = 0
    local opts = ns.ModuleOptions(key)
    if #opts == 0 then
        local none = pane.body:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        none:SetPoint("TOPLEFT", 4, y)
        none:SetText("Nothing to set: it's either on or off.")
        table.insert(paneWidgets, none)
        y = y - 24
    end
    for _, opt in ipairs(opts) do
        local w, h
        if opt[5] then w, h = SliderSetting(pane.body, opt, y) else w, h = CheckSetting(pane.body, opt, y) end
        table.insert(paneWidgets, w)
        y = y - h
    end
    local actions = {}
    for _, action in ipairs(ActionsFor(key)) do
        if action.info then
            -- a line of words, the width of the pane (wrapping, never cut)
            local line = pane.body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            line:SetPoint("TOPLEFT", 4, y - 6)
            line:SetWidth(PANE_W - 8)
            line:SetJustifyH("LEFT")
            if line.SetWordWrap then line:SetWordWrap(true) end
            line:SetText(LabelOf(action))
            line.labelFn = action[1]
            table.insert(paneWidgets, line)
            y = y - 6 - math.max(18, (line.GetStringHeight and line:GetStringHeight() or 0) + 4)
        else
            actions[#actions + 1] = action
        end
    end
    for i, action in ipairs(actions) do
        local b = Button(pane.body, LabelOf(action), 190)
        b:SetPoint("TOPLEFT", ((i - 1) % 2) * 200, y - 6 - math.floor((i - 1) / 2) * 30)
        b:SetScript("OnClick", function() Run(action) end)
        b:SetEnabled(ns.moduleLoaded[key] and true or false)
        if type(action[1]) == "function" then b.labelFn = action[1] end
        table.insert(paneWidgets, b)
    end
    y = y - 6 - math.ceil(#actions / 2) * 30
    pane.widgets = paneWidgets
    -- the pane scrolls when a module has more than fits
    pane.body.height = -y + 10
    pane.body:SetHeight(pane.body.height)
    pane.scroll.offset = 0
    pane.scroll:SetVerticalScroll(0)
    pane.afkLook = key == "AFKScreen" and ns.AFKLook and ns.AFKLook() or nil
end

RefreshLabels = function()
    -- choosing another look changes which buttons the AFK screen has: shown afresh, where it was
    -- scrolled to (any other button only updates its label)
    if selected == "AFKScreen" and pane and pane:IsShown() and ns.AFKLook and ns.AFKLook() ~= pane.afkLook then
        local offset = pane.scroll.offset or 0
        ShowModule(selected)
        local most = math.max(0, (pane.body.height or 0) - (tonumber(pane.scroll:GetHeight()) or 0))
        pane.scroll.offset = math.min(offset, most)
        pane.scroll:SetVerticalScroll(pane.scroll.offset)
    end
    for _, w in ipairs(paneWidgets) do if w.labelFn then w:SetText(w.labelFn()) end end
    if win and win.minimapToggle then win.minimapToggle:SetText(win.minimapToggle.labelFn()) end
end

-- === BUILDING =================================================================

local function BuildRow(list, m, y)
    local row = CreateFrame("Button", nil, list)
    row:SetPoint("TOPLEFT", 0, y)
    row:SetPoint("RIGHT", list, "RIGHT", 0, 0)
    row:SetHeight(ROW)
    row.sel = row:CreateTexture(nil, "BACKGROUND")
    row.sel:SetAllPoints()
    row.sel:SetColorTexture(0.3, 0.55, 1, 0.18)
    row.sel:Hide()
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.05)
    local check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("LEFT", 2, 0)
    check:SetScript("OnClick", function(self) SetWanted(m.key, self:GetChecked() and true or false) end)
    local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("TOPLEFT", check, "TOPRIGHT", 4, 1)
    name:SetText(m.label)
    local status = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
    local arrow = row:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    arrow:SetPoint("RIGHT", -6, 0)
    arrow:SetText(">")
    row:SetScript("OnClick", function() ShowModule(m.key) end)
    row.check, row.name, row.status, row.key, row.cat = check, name, status, m.key, m.cat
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
    sub:SetText("Settings" .. (version and ("  ·  " .. version) or ""))
    sub:SetTextColor(0.6, 0.6, 0.65)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    Line(win, { "TOPLEFT", 10, -44 }, { "TOPRIGHT", -10, -44 }, true)
    Line(win, { "BOTTOMLEFT", 10, 46 }, { "BOTTOMRIGHT", -10, 46 }, true)
    Line(win, { "TOPLEFT", SIDE, -46 }, { "BOTTOMLEFT", SIDE, 48 })
    Line(win, { "TOPLEFT", SIDE + LIST + 12, -46 }, { "BOTTOMLEFT", SIDE + LIST + 12, 48 })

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
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.06)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        b.text:SetPoint("LEFT", 10, 0)
        b.text:SetText(item.label)
        b.key = item.key
        b:SetScript("OnClick", function()
            current = item.key
            local first
            for _, row in ipairs(rows) do if row.cat == current and not first then first = row.key end end
            ShowModule(first)
            Refresh()
        end)
        sideButtons[i] = b
    end

    -- the middle: one list of modules per category, and the overview text
    win.lists = {}
    for _, c in ipairs(ns.MODULE_CATEGORIES) do
        local list = CreateFrame("Frame", nil, win)
        list:SetPoint("TOPLEFT", SIDE + 6, -52)
        list:SetSize(LIST, H - 110)
        local y = 0
        for _, m in ipairs(ns.MODULE_INFO) do
            if m.cat == c.key then BuildRow(list, m, y); y = y - ROW end
        end
        win.lists[c.key] = list
    end
    local overview = CreateFrame("Frame", nil, win)
    overview:SetPoint("TOPLEFT", SIDE + 18, -56)
    overview:SetPoint("BOTTOMRIGHT", -18, 56)
    overview.text = overview:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    overview.text:SetPoint("TOPLEFT")
    overview.text:SetPoint("RIGHT")
    overview.text:SetJustifyH("LEFT")
    if overview.text.SetSpacing then overview.text:SetSpacing(4) end
    win.overview = overview

    -- the right: the selected module
    pane = CreateFrame("Frame", nil, win)
    pane:SetPoint("TOPLEFT", SIDE + LIST + 26, -54)
    pane:SetPoint("BOTTOMRIGHT", -18, 54)
    pane.title = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    pane.title:SetPoint("TOPLEFT", 0, 0)
    pane.desc = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    pane.desc:SetPoint("TOPLEFT", pane.title, "BOTTOMLEFT", 0, -6)
    pane.desc:SetWidth(PANE_W)
    pane.desc:SetJustifyH("LEFT")
    pane.status = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pane.status:SetPoint("TOPLEFT", pane.desc, "BOTTOMLEFT", 0, -6)
    local sep = pane:CreateTexture(nil, "ARTWORK")
    sep:SetColorTexture(1, 1, 1, 0.08)
    sep:SetHeight(1)
    sep:SetPoint("TOPLEFT", pane.status, "BOTTOMLEFT", 0, -10)
    sep:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
    pane.scroll = CreateFrame("ScrollFrame", nil, pane)
    pane.scroll:SetPoint("TOPLEFT", sep, "BOTTOMLEFT", 0, -10)
    pane.scroll:SetPoint("BOTTOMRIGHT", pane, "BOTTOMRIGHT", 0, 0)
    pane.body = CreateFrame("Frame", nil, pane.scroll)
    pane.body:SetSize(PANE_W, 1)
    pane.scroll:SetScrollChild(pane.body)
    pane.scroll:EnableMouseWheel(true)
    pane.scroll:SetScript("OnMouseWheel", function(self, delta)
        self.viewHeight = tonumber(self:GetHeight()) or 0
        local most = math.max(0, (pane.body.height or 0) - self.viewHeight)
        self.offset = math.max(0, math.min(most, (self.offset or 0) - delta * 40))
        self:SetVerticalScroll(self.offset)
    end)
    pane:Hide()
    win.pane = pane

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
    local mm = Button(win, "", 190)
    mm:SetPoint("LEFT", none, "RIGHT", 8, 0)
    mm.labelFn = function() return ns.db.mmHidden and "Show the minimap button" or "Hide the minimap button" end
    mm:SetText(mm.labelFn())
    mm:SetScript("OnClick", function() RunCommand("minimap"); RefreshLabels() end)
    win.minimapToggle = mm
    local reload = Button(win, "Reload UI", 120)
    reload:SetPoint("BOTTOMRIGHT", -14, 14)
    reload:SetScript("OnClick", function() ReloadUI() end)
    reload.glow = reload:CreateTexture(nil, "OVERLAY")
    reload.glow:SetPoint("TOPLEFT", -6, 6)
    reload.glow:SetPoint("BOTTOMRIGHT", 6, -6)
    reload.glow:SetTexture("Interface\\Buttons\\UI-Panel-Button-Glow")
    reload.glow:SetTexCoord(0, 0.75, 0, 0.609375)
    reload.glow:SetBlendMode("ADD")
    reload.glow:Hide()
    local pulse = reload.glow.CreateAnimationGroup and reload.glow:CreateAnimationGroup()
    if pulse then -- an animation, not per-frame code
        local a = pulse:CreateAnimation("Alpha")
        if a then a:SetFromAlpha(0.2); a:SetToAlpha(0.9); a:SetDuration(0.6) end
        pulse:SetLooping("BOUNCE")
        reload.pulse = pulse
    end
    win.reload = reload
    win.note = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    win.note:SetPoint("RIGHT", reload, "LEFT", -12, 0)
    win:Hide()
    ns.Scalable(win, "settings")
end

-- === FILLING IN ===============================================================

function Refresh()
    if not win then return end
    for _, b in ipairs(sideButtons) do b.sel:SetShown(b.key == current) end
    for key, list in pairs(win.lists) do list:SetShown(key == current) end
    win.overview:SetShown(current == "overview")
    if current == "overview" then pane:Hide() end
    for _, row in ipairs(rows) do
        row.check:SetChecked(ns.ModuleWanted(row.key))
        row.status:SetText((Status(row.key)))
        local dim = ns.ModuleBlocked(row.key) == "class"
        row.name:SetTextColor(dim and 0.5 or 1, dim and 0.5 or 0.82, dim and 0.5 or 0)
    end
    if selected and pane:IsShown() then
        pane.status:SetText(Status(selected) .. "|cff888888" .. (pane.needs or "") .. "|r")
    end
    local running, total = 0, 0
    for _, m in ipairs(ns.MODULE_INFO) do
        total = total + 1
        if ns.moduleLoaded[m.key] then running = running + 1 end
    end
    win.overview.text:SetText(
        ("|cffffd100%d of %d modules are running.|r\n\n"):format(running, total) ..
        "Pick a category on the left. Each module has a switch, and clicking its name shows " ..
        "everything you can set for it on the right. Settings apply straight away; switching a " ..
        "module on or off applies after a reload, and a module that's off doesn't load at all.\n\n" ..
        "|cffffd100Tracking a problem down|r\n" ..
        "1.  Click |cffffffffDisable all|r, then |cffffffffReload UI|r. If the problem is gone, it's " ..
        "one of the modules.\n" ..
        "2.  Switch a few modules back on, reload, and check again.\n" ..
        "3.  When the problem comes back, it's in the last few you switched on. Turn those off " ..
        "one at a time to find which.\n\n" ..
        "Your settings for a module are kept while it's off. Hold Ctrl and scroll over this window to resize it.")
    local pending = PendingCount()
    win.pending = pending > 0
    win.note:SetText(pending > 0 and ("|cffffcc33%d change%s waiting for a reload|r"):format(pending, pending == 1 and "" or "s") or "")
    win.reload.glow:SetShown(pending > 0)
    if win.reload.pulse then
        if pending > 0 then win.reload.pulse:Play() else win.reload.pulse:Stop() end
    end
end

function ns.ToggleModules()
    if not win then Build() end
    if win:IsShown() then win:Hide() else win:Show(); Refresh() end
end

-- Opens the window, at a module's settings if one is named.
function ns.OpenSettings(key)
    if not win then Build() end
    win:Show()
    if key and ns.moduleInfoByKey[key] then
        current = ns.moduleInfoByKey[key].cat
        ShowModule(key)
    end
    Refresh()
end

ns.Command("modules", function() ns.ToggleModules() end, "the settings window: every part of the addon, its switch and its settings", 1)
