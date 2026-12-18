-- StealthCombatUI — Class tools bar
-- A small row of one-click buttons for your class's chores. A button only appears when it
-- has something to do (no water left, a party member missing a buff, no healthstone...),
-- and the whole bar hides when there's nothing to do.
--
--   left-click   do it
--   right-click  not now (hides that button for 15 minutes)
--   drag the grip on the left to move the bar
--
-- The buttons are secure macro buttons (the game runs the cast on your click), so they can
-- only be changed out of combat. In combat the bar dims and the buttons do nothing.
--
-- The tools themselves live in ClassTools.lua and Buffs.lua; this file is the bar plus the
-- small helpers they share (ns.Kit).

local _, ns = ...
ns.Define("ClassKit", function() -- runs only while this module is on (see Core.lua, MODULES)
local Kit = {}
ns.Kit = Kit

local MAX_BUTTONS = 10
local SIZE, GAP, GRIP = 36, 6, 14
local SNOOZE = 15 * 60

-- === HELPERS FOR TOOLS ========================================================

local function SafeCall(fn, ...)
    if not fn then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if ok then return a, b, c, d end
end

-- Does the player know this spell (by ID)?
function Kit.Known(id)
    if type(id) ~= "number" then return false end
    if IsPlayerSpell and SafeCall(IsPlayerSpell, id) then return true end
    if IsSpellKnown and SafeCall(IsSpellKnown, id) then return true end
    return false
end

-- Does the player know a spell with this name? (Used for Forever's new spells, whose IDs
-- aren't published.)
function Kit.KnownName(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = SafeCall(C_Spell.GetSpellInfo, name)
        if type(info) == "table" and info.spellID then return Kit.Known(info.spellID) end
        return false
    end
    return GetSpellInfo and SafeCall(GetSpellInfo, name) ~= nil
end

function Kit.SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return SafeCall(C_Spell.GetSpellName, id) end
    return GetSpellInfo and (SafeCall(GetSpellInfo, id))
end

function Kit.SpellIcon(idOrName)
    if C_Spell and C_Spell.GetSpellTexture then
        local t = SafeCall(C_Spell.GetSpellTexture, idOrName)
        if t then return t end
    end
    if GetSpellTexture then return SafeCall(GetSpellTexture, idOrName) end
end

-- "Arcane Intellect(Rank 3)" for /cast, so a lower rank can be chosen on purpose.
function Kit.CastText(id)
    local name = Kit.SpellName(id)
    if not name then return nil end
    local rank = C_Spell and C_Spell.GetSpellSubtext and SafeCall(C_Spell.GetSpellSubtext, id)
    if type(rank) == "string" and rank:find("%d") then return name .. "(" .. rank .. ")" end
    return name
end

-- ranks = { { spellID, level }, ... } lowest first. Returns the highest known rank,
-- limited to what a target of `targetLevel` can receive (rank level - 10, the game's rule).
function Kit.BestRank(ranks, targetLevel)
    for i = #ranks, 1, -1 do
        local r = ranks[i]
        if Kit.Known(r[1]) and (not targetLevel or targetLevel >= r[2] - 10) then return r[1], i end
    end
end

function Kit.RankIndex(ranks, spellID)
    for i, r in ipairs(ranks) do if r[1] == spellID then return i end end
end

-- The first of `names` the unit has as a buff: { name, spellId, left (seconds), mine }.
function Kit.Aura(unit, names)
    local want = {}
    for _, n in ipairs(names) do want[n] = true end
    for i = 1, 40 do
        local name, spellId, expires, source
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local a = SafeCall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
            if not a then break end
            name, spellId, expires, source = a.name, a.spellId, a.expirationTime, a.sourceUnit
        elseif UnitBuff then
            local n, _, _, _, _, exp, src, _, _, sid = UnitBuff(unit, i)
            if not n then break end
            name, spellId, expires, source = n, sid, exp, src
        else
            break
        end
        if not ns.IsSecret(name) and want[name] then
            local left = math.huge
            if not ns.IsSecret(expires) and type(expires) == "number" and expires > 0 then left = expires - GetTime() end
            return { name = name, spellId = not ns.IsSecret(spellId) and spellId or nil, left = left,
                mine = not ns.IsSecret(source) and source == "player" }
        end
    end
end

function Kit.Count(itemID)
    if C_Item and C_Item.GetItemCount then return SafeCall(C_Item.GetItemCount, itemID) or 0 end
    return GetItemCount and SafeCall(GetItemCount, itemID) or 0
end

-- The first item from `ids` you have, checked in order (put the best first).
function Kit.FirstOwned(ids)
    for _, id in ipairs(ids) do
        if Kit.Count(id) > 0 then return id end
    end
end

function Kit.CountAll(ids)
    local n = 0
    for _, id in ipairs(ids) do n = n + Kit.Count(id) end
    return n
end

function Kit.ItemIcon(id)
    if C_Item and C_Item.GetItemIconByID then return SafeCall(C_Item.GetItemIconByID, id) end
    return GetItemIcon and SafeCall(GetItemIcon, id)
end

function Kit.ItemName(id)
    local name = C_Item and C_Item.GetItemInfo and SafeCall(C_Item.GetItemInfo, id)
    return type(name) == "string" and name or ("item " .. tostring(id))
end

-- Every bag slot: fn(bag, slot, info) — stop early by returning true.
function Kit.EachBagItem(fn)
    if not (C_Container and C_Container.GetContainerNumSlots) then return end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and fn(bag, slot, info) then return end
        end
    end
end

-- Group members you could help: target first (even a stranger), then you, party, raid.
function Kit.FriendlyUnits()
    local list, seen = {}, {}
    local function add(unit)
        if not UnitExists(unit) then return end
        local guid = UnitGUID(unit)
        if ns.IsSecret(guid) or not guid or seen[guid] then return end
        if not UnitIsPlayer(unit) or not UnitCanAssist("player", unit) then return end
        seen[guid] = true
        table.insert(list, unit)
    end
    add("target")
    add("player")
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do add("raid" .. i) end
    else
        for i = 1, 4 do add("party" .. i) end
    end
    return list
end

function Kit.InRange(spellID, unit)
    if unit == "player" then return true end
    if UnitIsVisible and not UnitIsVisible(unit) then return false end
    local r
    if C_Spell and C_Spell.IsSpellInRange then
        r = SafeCall(C_Spell.IsSpellInRange, spellID, unit)
    elseif IsSpellInRange then
        r = SafeCall(IsSpellInRange, Kit.SpellName(spellID), unit)
    end
    if ns.IsSecret(r) then return true end
    return r ~= false and r ~= 0
end

function Kit.UnitName(unit)
    local name = UnitName(unit)
    if not ns.Plain(name) then return unit end
    return unit == "player" and "you" or name
end

-- Remembers your last choice of something (armor, demon, aspect...) for this character.
function Kit.Remember(key, value) ns.charDB.kitMemory[key] = value end
function Kit.Recall(key) return ns.charDB.kitMemory[key] end

-- === TOOLS ====================================================================
-- A tool: { key, name, classes = { MAGE = true } or nil for everyone, check = function() }
-- check() returns nil (nothing to do) or { icon, macro, badge, corner, tip = { lines... } }.
-- A tool with choices (poisons, armors, demons...) returns menu = { entries }: each entry is
-- { icon, macro, name, count, current, pick = function() remember it end, tip }. With only a
-- menu, clicking the button opens it. With a menu and a macro too (the poisons), one click does
-- the macro and Shift-click opens the menu to choose something else.

local tools = {}
-- This class's tools, in order (the settings window makes an on/off button for each).
function Kit.Tools()
    local out = {}
    for _, t in ipairs(tools) do if not t.classes or t.classes[ns.CLASS or ""] then table.insert(out, t) end end
    return out
end
function Kit.Register(tool)
    tool.order = tool.order or (#tools + 1)
    table.insert(tools, tool)
    table.sort(tools, function(a, b) return a.order < b.order end)
end

local function ForMe(tool)
    if tool.classes and not tool.classes[ns.CLASS or ""] then return false end
    return not ns.db.kit.off[tool.key]
end

-- === THE BAR ==================================================================

local bar, grip, menu
local buttons = {}
local snoozed = {} -- [tool key] = GetTime() until which it's hidden

local function ShowTip(self)
    local t = self.job
    if not t then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(self.tool.name, 1, 0.82, 0.2)
    for _, line in ipairs(t.tip or {}) do GameTooltip:AddLine(line, 0.9, 0.9, 0.9, true) end
    if t.menu and not t.macro then GameTooltip:AddLine("Click: choose", 0.5, 0.8, 1) end
    GameTooltip:AddLine("Right-click: not now (15 min)", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

-- === THE CHOICE MENU ==========================================================
-- A row of secure buttons that pops up above a tool button. Each one does its entry's
-- macro (e.g. "/use Instant Poison VI" then "/use 16") and remembers it as your choice.

local function MenuTip(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(e.name or "?", 1, 1, 1)
    if e.count then GameTooltip:AddLine(e.count .. " in your bags", 0.8, 0.8, 0.8) end
    for _, line in ipairs(e.tip or {}) do GameTooltip:AddLine(line, 0.8, 0.8, 0.8, true) end
    if e.current then GameTooltip:AddLine("Your current choice", 0.4, 1, 0.4) end
    GameTooltip:Show()
end

local function HideMenu()
    if menu and menu:IsShown() and not InCombatLockdown() then menu:Hide() end
end

local function BuildMenu()
    menu = CreateFrame("Frame", "SCUI_KitMenu", bar, "BackdropTemplate")
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    if menu.SetBackdrop then
        menu:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        menu:SetBackdropColor(0.03, 0.04, 0.07, 0.95)
        menu:SetBackdropBorderColor(0.45, 0.7, 0.9, 0.9)
    end
    menu.buttons = {}
    for i = 1, MAX_BUTTONS do
        local b = CreateFrame("Button", "SCUI_KitMenuButton" .. i, menu, "SecureActionButtonTemplate")
        b:SetSize(SIZE - 4, SIZE - 4)
        b:SetPoint("LEFT", menu, "LEFT", 6 + (i - 1) * (SIZE - 4 + 4), 0)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", "macro")
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.ring = b:CreateTexture(nil, "OVERLAY")
        b.ring:SetAllPoints()
        b.ring:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        b.ring:SetBlendMode("ADD")
        b.ring:SetVertexColor(0.4, 1, 0.4)
        b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.count:SetPoint("BOTTOMRIGHT", -1, 1)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetScript("OnEnter", MenuTip)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:HookScript("PostClick", function(self, _, down)
            if down then return end
            if self.entry and self.entry.pick then self.entry.pick() end
            HideMenu()
            Kit.Soon()
        end)
        if RegisterAttributeDriver then RegisterAttributeDriver(b, "type", "[combat] none; macro") end
        b:Hide()
        menu.buttons[i] = b
    end
    menu:Hide()
end

local function OpenMenu(owner)
    if InCombatLockdown() or not owner.job or not owner.job.menu then return end
    if not menu then BuildMenu() end
    if menu:IsShown() and menu.owner == owner then HideMenu() return end
    local entries = owner.job.menu
    local n = math.min(#entries, MAX_BUTTONS)
    for i, b in ipairs(menu.buttons) do
        local e = entries[i]
        if e and i <= n then
            b.entry = e
            b:SetAttribute("macrotext", e.macro)
            b.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            b.count:SetText(e.count and tostring(e.count) or "")
            b.ring:SetShown(e.current and true or false)
            b:Show()
        else
            b.entry = nil
            b:Hide()
        end
    end
    menu:SetSize(8 + n * SIZE, SIZE + 4)
    menu:ClearAllPoints()
    menu:SetPoint("BOTTOM", owner, "TOP", 0, 6)
    menu.owner = owner
    menu:Show()
end

-- Click anywhere else: the menu closes.
ns.On("GLOBAL_MOUSE_DOWN", function()
    if not (menu and menu:IsShown()) then return end
    if menu:IsMouseOver() or (menu.owner and menu.owner:IsMouseOver()) then return end
    HideMenu()
end)
ns.On("PLAYER_REGEN_DISABLED", function() if menu and menu:IsShown() then menu:Hide() end end)

local function Build()
    bar = CreateFrame("Frame", "SCUI_ClassKit", UIParent, "BackdropTemplate")
    bar:SetSize(GRIP + SIZE + GAP * 2, SIZE + GAP * 2)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    if bar.SetBackdrop then
        bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        bar:SetBackdropColor(0.03, 0.04, 0.07, 0.8)
        bar:SetBackdropBorderColor(0.25, 0.45, 0.65, 0.8)
    end
    local p = ns.charDB.kitPoint
    bar:SetPoint(p[1], UIParent, p[1], p[2], p[3])
    ns.Scalable(bar, "kit", function(point, x, y) ns.charDB.kitPoint = { point, x, y } end)

    -- The grip: drag here to move the bar.
    grip = CreateFrame("Frame", nil, bar)
    grip:SetPoint("TOPLEFT", 3, -3)
    grip:SetPoint("BOTTOMLEFT", 3, 3)
    grip:SetWidth(GRIP)
    grip:EnableMouse(true)
    grip:RegisterForDrag("LeftButton")
    for i = 1, 3 do
        local dot = grip:CreateTexture(nil, "OVERLAY")
        dot:SetColorTexture(0.5, 0.7, 0.9, 0.6)
        dot:SetSize(4, 4)
        dot:SetPoint("CENTER", 0, (i - 2) * 8)
    end
    grip:SetScript("OnDragStart", function() if not InCombatLockdown() then bar:StartMoving() end end)
    grip:SetScript("OnDragStop", function()
        bar:StopMovingOrSizing()
        local point, _, _, x, y = bar:GetPoint()
        ns.charDB.kitPoint = { point, x, y }
    end)
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(ns.ClassName() .. " tools", 1, 0.82, 0.2)
        GameTooltip:AddLine("Drag to move. Options: right-click the minimap button > Class tools bar.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)

    for i = 1, MAX_BUTTONS do
        local b = CreateFrame("Button", "SCUI_KitButton" .. i, bar, "SecureActionButtonTemplate")
        b:SetSize(SIZE, SIZE)
        b:SetPoint("LEFT", bar, "LEFT", 3 + GRIP + GAP + (i - 1) * (SIZE + GAP), 0)
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type", "macro")
        b:SetAttribute("type2", "none") -- right-click runs nothing; it snoozes (below)
        b:SetAttribute("shift-type1", "none") -- Shift-click runs nothing; it opens the choices (below)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetAllPoints()
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
        b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
        b.badge = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        b.badge:SetPoint("BOTTOMRIGHT", -2, 2)
        -- A small second icon in the corner (e.g. the poison chosen for this weapon).
        b.corner = b:CreateTexture(nil, "OVERLAY")
        b.corner:SetSize(16, 16)
        b.corner:SetPoint("TOPRIGHT", 3, 3)
        b.corner:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        -- An attention glow (e.g. green when a weapon has no poison). The pulse is an animation,
        -- so it costs nothing per frame.
        b.alert = b:CreateTexture(nil, "OVERLAY", nil, 2)
        b.alert:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
        b.alert:SetBlendMode("ADD")
        b.alert:SetPoint("CENTER")
        b.alert:SetSize(SIZE * 1.9, SIZE * 1.9)
        b.alert:Hide()
        local pulse = b.alert:CreateAnimationGroup()
        if pulse then
            local a = pulse:CreateAnimation("Alpha")
            if a then a:SetFromAlpha(0.35); a:SetToAlpha(1); a:SetDuration(0.5) end
            pulse:SetLooping("BOUNCE")
            b.alertPulse = pulse
        end
        b.arrow = b:CreateTexture(nil, "OVERLAY")
        b.arrow:SetSize(12, 12)
        b.arrow:SetPoint("TOP", b, "TOP", 0, 7)
        b.arrow:SetTexture("Interface\\Buttons\\Arrow-Up-Up")
        b:SetScript("OnEnter", ShowTip)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:HookScript("PostClick", function(self, mouse, down)
            if down then return end -- clicks arrive as press + release; act once
            if mouse == "RightButton" and self.tool then
                snoozed[self.tool.key] = GetTime() + SNOOZE
                ns.Print(self.tool.name .. ": hidden for 15 minutes. (Bring back hidden tools, in the Class tools bar settings, brings it back.)")
                Kit.Refresh()
            elseif mouse == "LeftButton" and self.job and self.job.menu and (not self.job.macro or IsShiftKeyDown()) then
                OpenMenu(self)
            elseif self.job and self.job.after then
                self.job.after()
            end
        end)
        if RegisterAttributeDriver then RegisterAttributeDriver(b, "type", "[combat] none; macro") end
        b:Hide()
        buttons[i] = b
    end
    bar:Hide()
end

local function Refresh()
    if not ns.db or InCombatLockdown() then return end
    if not ns.db.kit.enabled then
        if bar then bar:Hide() end
        return
    end
    local jobs = {}
    local now = GetTime()
    for _, tool in ipairs(tools) do
        if #jobs < MAX_BUTTONS and ForMe(tool) and (snoozed[tool.key] or 0) < now then
            local ok, job = pcall(tool.check)
            if not ok then
                if not tool.reported then tool.reported = true; geterrorhandler()(job) end
            elseif job and (job.macro or job.menu) then
                job.tool = tool
                table.insert(jobs, job)
            end
        end
    end
    if #jobs == 0 then
        HideMenu()
        if bar then bar:Hide() end
        return
    end
    if not bar then Build() end
    for i, b in ipairs(buttons) do
        local job = jobs[i]
        if job then
            if menu and menu:IsShown() and menu.owner == b and (b.tool ~= job.tool) then HideMenu() end
            b.tool, b.job = job.tool, job
            b:SetAttribute("macrotext", job.macro or "") -- a menu-only button casts nothing itself
            b.icon:SetTexture(job.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            b.badge:SetText(job.badge and tostring(job.badge) or "")
            b.corner:SetTexture(job.corner)
            b.corner:SetShown(job.corner ~= nil)
            b.arrow:SetShown(job.menu ~= nil)
            if job.alert then
                b.alert:SetVertexColor(job.alert[1], job.alert[2], job.alert[3])
                if not b.alert:IsShown() then
                    b.alert:Show()
                    if b.alertPulse then b.alertPulse:Play() end
                end
            elseif b.alert:IsShown() then
                b.alert:Hide()
                if b.alertPulse then b.alertPulse:Stop() end
            end
            b:Show()
        else
            if menu and menu.owner == b then HideMenu() end
            b.tool, b.job = nil, nil
            b.alert:Hide()
            if b.alertPulse then b.alertPulse:Stop() end
            b:Hide()
        end
    end
    -- An open menu follows its tool's latest choices (e.g. a poison stack ran out).
    if menu and menu:IsShown() and menu.owner and menu.owner.job then
        menu:Hide(); OpenMenu(menu.owner)
    end
    bar:SetWidth(3 + GRIP + GAP + #jobs * (SIZE + GAP) + 3)
    bar.alerting = false
    for _, job in ipairs(jobs) do if job.alert then bar.alerting = true end end
    bar:Show()
    if GameTooltip:IsOwned(bar) then GameTooltip:Hide() end
end
Kit.Refresh = Refresh
ns.KitRefresh = Refresh

-- Many events come in bursts: refresh at most four times a second.
local queued = false
local function Soon()
    if queued then return end
    queued = true
    C_Timer.After(0.25, function() queued = false; Refresh() end)
end
Kit.Soon = Soon

for _, ev in ipairs({ "BAG_UPDATE_DELAYED", "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "SPELLS_CHANGED",
    "UNIT_PET", "PLAYER_ENTERING_WORLD", "UNIT_INVENTORY_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_ALIVE",
    "PLAYER_UNGHOST", "ZONE_CHANGED_NEW_AREA" }) do
    ns.On(ev, Soon)
end
ns.On("UNIT_AURA", function(_, unit)
    if type(unit) == "string" and (unit == "player" or unit == "target" or unit:find("^party") or unit:find("^raid") or unit == "pet") then
        Soon()
    end
end)
ns.On("UNIT_HEALTH", function(_, unit) if unit == "pet" or (type(unit) == "string" and unit:find("^party")) then Soon() end end)
ns.On("PLAYER_REGEN_ENABLED", function() if bar then bar:SetAlpha(1) end Soon() end)
-- In combat the bar steps back (its buttons can't be used then), but not so far that a
-- glowing warning (no poison on a weapon) gets lost.
ns.On("PLAYER_REGEN_DISABLED", function() if bar then bar:SetAlpha(bar.alerting and 0.85 or 0.35) end end)
-- Range, timers and buffs running low don't all announce themselves: look again every 2s.
ns.OnLoad(function() C_Timer.NewTicker(2, function() if not InCombatLockdown() then Refresh() end end) end)

-- === COMMAND ==================================================================

ns.Command("kit", function(rest)
    local args = {}
    for w in string.gmatch(string.lower(rest or ""), "%S+") do table.insert(args, w) end
    local db = ns.db.kit
    if args[1] == "on" or args[1] == "off" then
        db.enabled = (args[1] == "on")
        ns.Print(ns.ClassName() .. " tools bar: " .. ns.OnOff(db.enabled) .. ".")
        if not db.enabled and bar and not InCombatLockdown() then bar:Hide() end
        Refresh()
    elseif args[1] == "reset" then
        ns.charDB.kitPoint = { "CENTER", 0, -260 }
        if bar and not InCombatLockdown() then bar:ClearAllPoints(); bar:SetPoint("CENTER", UIParent, "CENTER", 0, -260) end
        ns.Print("Tools bar moved back to the middle of the screen.")
    elseif args[1] == "wake" then
        wipe(snoozed)
        Refresh()
        ns.Print("All tools are back.")
    elseif args[1] == "tool" and args[2] then
        local found
        for _, t in ipairs(tools) do if t.key == args[2] then found = t end end
        if not found then ns.Print("No tool called " .. args[2] .. ". /stealthui kit lists them.") return end
        db.off[found.key] = not db.off[found.key] or nil
        ns.Print(found.name .. ": " .. ns.OnOff(not db.off[found.key]) .. ".")
        Refresh()
    elseif args[1] and Kit.commands and Kit.commands[args[1]] then
        Kit.commands[args[1]](args)
    else
        ns.Print(ns.ClassName() .. " tools bar: " .. ns.OnOff(db.enabled) .. ". Tools for your class:")
        for _, t in ipairs(tools) do
            if not t.classes or t.classes[ns.CLASS or ""] then
                print(("  |cffffd100%s|r %s — %s"):format(t.key, ns.OnOff(not db.off[t.key]), t.name .. (t.help and (": " .. t.help) or "")))
            end
        end
        ns.Help("  |cffffd100/stealthui kit tool <name>|r turns one on or off · |cffffd100kit on||off|r · |cffffd100kit reset|r · |cffffd100kit wake|r")
        if Kit.extraHelp then for _, line in ipairs(Kit.extraHelp) do ns.Help(line) end end
    end
end, "your class's one-click tools bar (on/off, tool <name>, reset)", 7)
Kit.commands = {}
Kit.extraHelp = {}
end)
