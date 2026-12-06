-- StealthCombatUI — Intel call
-- Target an enemy while you're stealthed and a short codec-style briefing appears beside it:
--   · its live 3D portrait, name, level and rank, health, and what it is
--   · whether you can Sap it or pick its pocket (and whether you already have), and whether it casts
--   · from the quest database (MobIntelData.lua): its title, level range, where it lives and how
--     many spawn points it has there, the quests that need it killed, the quest items it drops and
--     what for, and drops that start a quest
--   · for quests in your log, your progress ("Defias Pillager slain: 3/10")
-- It goes away when you change or clear your target, when a fight starts, or on right-click.
-- Shift-drag moves it; Ctrl-scroll sizes it. "Only while stealthed" can be turned off.

local _, ns = ...
ns.Define("Intel", function() -- runs only while this module is on (see Core.lua, MODULES)

local ADDON = "Interface\\AddOns\\StealthCombatUI\\"
local FONT = ADDON .. "Fonts\\Orbitron-Medium.ttf"
local BG    = { 0.008, 0.059, 0.067, 0.93 }
local LINE  = { 0.20, 0.40, 0.39 }
local LABEL = { 0.24, 0.43, 0.43 }
local DIGIT = { 0.45, 0.80, 0.82 }
local WIDTH, PORTRAIT_W, PORTRAIT_H = 340, 74, 88
local RANKS = { [1] = "Elite", [2] = "Rare Elite", [3] = "Boss", [4] = "Rare" }
local CLASSIFICATION = { elite = "Elite", rare = "Rare", rareelite = "Rare Elite", worldboss = "Boss" }
-- Creature types (UnitCreatureType's second value) Sap works on, and the one Pick Pocket works on.
local SAPPABLE = { [1] = true, [2] = true, [3] = true, [7] = true } -- beast, dragonkin, demon, humanoid
local SAPPABLE_NAME = { Beast = true, Dragonkin = true, Demon = true, Humanoid = true }
local HUMANOID = 7
local YES, NO = "|cff66ff66yes|r", "|cffff6666no|r"

local function DB() return ns.db.intel end
local function Plain(v) if ns.IsSecret(v) then return nil end return v end
local function Safe(fn, ...) local ok, a, b, c = pcall(fn, ...) if ok then return Plain(a), Plain(b), Plain(c) end end

local function Stealthed()
    local ok, v = pcall(IsStealthed)
    return ok and not ns.IsSecret(v) and v and true or false
end
local function InFight()
    if InCombatLockdown() then return true end
    local v = UnitAffectingCombat("player")
    return not ns.IsSecret(v) and v and true or false
end

-- The creature's ID from its GUID ("Creature-0-1234-0-5678-<npcID>-<spawn>").
local function NPCID(unit)
    local guid = Safe(UnitGUID, unit)
    if not guid then return nil end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
end
ns.IntelNPCID = NPCID

-- === WHAT YOUR QUEST LOG SAYS =================================================

local function InLog(qid)
    return C_QuestLog and C_QuestLog.GetLogIndexForQuestID and Plain(C_QuestLog.GetLogIndexForQuestID(qid)) ~= nil
end
local function Done(qid)
    return C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and Plain(C_QuestLog.IsQuestFlaggedCompleted(qid)) and true or false
end
-- Your progress on the objective that mentions this name ("Defias Pillager slain: 3/10").
local function Progress(qid, name)
    if not (name and C_QuestLog and C_QuestLog.GetQuestObjectives) then return nil end
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, qid)
    if not ok or type(list) ~= "table" then return nil end
    for _, o in ipairs(list) do
        local text = Plain(o.text)
        if text and text:find(name, 1, true) then
            local have, need = Plain(o.numFulfilled), Plain(o.numRequired)
            if have and need then return ("%d/%d"):format(have, need), o.finished end
            return text, o.finished
        end
    end
end

local function MyFaction()
    local f = Safe(UnitFactionGroup, "player")
    return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end
local function ForMe(qid)
    local q = ns.MOB_QUESTS and ns.MOB_QUESTS[qid]
    if not q then return false end
    local mine = MyFaction()
    return q[3] == "B" or not mine or q[3] == mine
end
local function QuestName(qid)
    local q = ns.MOB_QUESTS and ns.MOB_QUESTS[qid]
    return q and q[1] or ("quest " .. qid), q and q[2] or 0
end
local function ItemName(id)
    local it = ns.MOB_ITEMS and ns.MOB_ITEMS[id]
    return it and it[1] or ("item " .. id)
end

-- === THE BRIEFING =============================================================

-- Everything known about a unit, as a title, a subtitle and lines of text.
function ns.IntelFor(unit)
    local name = Safe(UnitName, unit)
    if not name then return nil end
    local out = { name = name, lines = {} }
    local function add(text) table.insert(out.lines, text) end
    local id = NPCID(unit)
    local info = id and ns.MOB_INTEL and ns.MOB_INTEL[id]

    -- level, rank, health
    local level = Safe(UnitLevel, unit)
    local class = Safe(UnitClassification, unit)
    local rank = CLASSIFICATION[class or ""] or (info and RANKS[info[3]])
    local lvl = (not level or level < 0) and "??" or tostring(level)
    if info and info[2] and info[2] > info[1] then lvl = lvl .. (" (%d–%d)"):format(info[1], info[2]) end
    local hp = Safe(UnitHealthMax, unit)
    out.sub = ("Level %s%s%s"):format(lvl, rank and (" " .. rank) or "", hp and hp > 0 and ("  ·  %s health"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(hp) or hp) or "")
    if info and info[6] then out.title = "<" .. info[6] .. ">" end

    -- what it is, and what you can do to it
    local typeName, typeID = Safe(UnitCreatureType, unit)
    local sap = typeID and SAPPABLE[typeID] or (not typeID and typeName and SAPPABLE_NAME[typeName])
    local humanoid = typeID == HUMANOID or (not typeID and typeName == "Humanoid")
    local guid = Safe(UnitGUID, unit)
    local picked = guid and ns.WasPickpocketed and ns.WasPickpocketed(guid)
    local can = { (typeName or "Unknown type") }
    if ns.IsClass and ns.IsClass("ROGUE") then
        table.insert(can, "Sap " .. (sap and YES or NO))
        table.insert(can, "Pick Pocket " .. (humanoid and (picked and "|cffaaaaaaalready picked|r" or YES) or NO))
    end
    add(table.concat(can, "  ·  "))
    local power = Safe(UnitPowerType, unit)
    local mana = power == 0 and (Safe(UnitPowerMax, unit, 0) or 0) > 0
    if mana then add("|cff88bbffCasts spells: keep Kick ready|r") end
    if Safe(UnitIsTapDenied, unit) then add("|cffaaaaaaTagged by someone else|r") end

    -- where it lives
    if info and info[4] and info[4] > 0 then
        local zone = ns.MOB_ZONES and ns.MOB_ZONES[info[4]]
        if zone then
            add(("Lives in %s%s"):format(zone, (info[5] or 0) > 1 and (" (%d spawn points)"):format(info[5]) or ""))
        end
    end

    -- quests: yours first, with progress; then others it's wanted for
    local yours, others, seen = {}, {}, {}
    local function quest(qid, what, objective)
        if seen[qid .. what] or not ForMe(qid) then return end
        seen[qid .. what] = true
        local title, qlevel = QuestName(qid)
        if InLog(qid) then
            local progress, finished = Progress(qid, objective)
            table.insert(yours, ("|cffffd100%s|r %s%s"):format(what, title,
                progress and ("  |cff%s%s|r"):format(finished and "66ff66" or "ffffff", progress) or ""))
        elseif not Done(qid) then
            table.insert(others, { qlevel, ("%s %s |cff888888(%d)|r"):format(what, title, qlevel) })
        end
    end
    if info then
        for _, qid in ipairs(info[7] or {}) do quest(qid, "Kill for", name) end
        for _, d in ipairs(info[8] or {}) do
            local item = ItemName(d[1])
            for _, qid in ipairs(d[2]) do quest(qid, ("Drops %s for"):format(item), item) end
        end
    end
    for _, line in ipairs(yours) do add(line) end
    table.sort(others, function(a, b) return a[1] > b[1] end)
    for i = 1, math.min(3, #others) do add(others[i][2]) end
    if #others > 3 then add(("|cff888888...and %d more quests|r"):format(#others - 3)) end
    if info and info[9] then
        for _, item in ipairs(info[9]) do
            local it = ns.MOB_ITEMS and ns.MOB_ITEMS[item]
            local qid = it and it[2]
            if qid and ForMe(qid) and not Done(qid) and not InLog(qid) then
                add(("|cffffd100May drop %s|r, which starts %s"):format(it[1], (QuestName(qid))))
            end
        end
    end
    if not info then add("|cff888888Nothing in the quest database about it.|r") end
    return out
end

-- === THE PANEL ================================================================

local panel, lastSound = nil, -100

local function Tex(parent, layer, c)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    return t
end
local function Border(f, c)
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = Tex(f, "BORDER", c)
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(1)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(1)
        end
    end
end

local function Build()
    local f = CreateFrame("Button", "SCUI_Intel", UIParent)
    f:SetSize(WIDTH, 120)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    local p = DB().point
    if p then f:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else f:SetPoint("LEFT", UIParent, "CENTER", 160, 120) end
    Tex(f, "BACKGROUND", BG):SetAllPoints()
    Border(f, LINE)

    local box = CreateFrame("Frame", nil, f)
    box:SetSize(PORTRAIT_W, PORTRAIT_H)
    box:SetPoint("TOPLEFT", 8, -8)
    Tex(box, "BACKGROUND", { 0.01, 0.07, 0.075, 1 }):SetAllPoints()
    local model = CreateFrame("PlayerModel", nil, box)
    model:SetPoint("TOPLEFT", 1, -1); model:SetPoint("BOTTOMRIGHT", -1, 1)
    local glass = CreateFrame("Frame", nil, box)
    glass:SetAllPoints(); glass:SetFrameLevel(box:GetFrameLevel() + 5)
    local tint = Tex(glass, "ARTWORK", { 0.15, 0.75, 0.75, 0.10 }); tint:SetAllPoints(); tint:SetBlendMode("ADD")
    for y = 0, PORTRAIT_H, 3 do
        local t = Tex(glass, "OVERLAY", { 0, 0, 0, 0.28 })
        t:SetPoint("TOPLEFT", 0, -y); t:SetPoint("TOPRIGHT", 0, -y); t:SetHeight(1)
    end
    Border(glass, LINE)
    f.model = model

    local label = f:CreateFontString(nil, "OVERLAY")
    label:SetFont(FONT, 8, "")
    label:SetTextColor(LABEL[1], LABEL[2], LABEL[3])
    label:SetPoint("TOPRIGHT", -8, -7)
    label:SetText("INTEL")
    local name = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    name:SetPoint("TOPLEFT", box, "TOPRIGHT", 10, 0)
    name:SetPoint("RIGHT", label, "LEFT", -6, 0)
    name:SetJustifyH("LEFT"); name:SetWordWrap(false)
    f.name = name
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    title:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
    title:SetTextColor(DIGIT[1], DIGIT[2], DIGIT[3])
    f.title = title
    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    f.sub = sub
    local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    body:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -6)
    body:SetWidth(WIDTH - PORTRAIT_W - 26)
    body:SetJustifyH("LEFT"); body:SetJustifyV("TOP")
    body:SetSpacing(3)
    f.body = body

    f:RegisterForClicks("RightButtonUp")
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnClick", function(self) self:Hide(); self.dismissed = Safe(UnitGUID, "target") end)
    f:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        DB().point = { point, x, y }
    end)
    f:Hide()
    panel = f
    ns.Scalable(f, "intel", function(point, x, y) DB().point = { point, x, y } end)
    if ns.SEGMENTS.intel then
        ns.SEGMENTS.intel.after = function() if f:IsShown() then f.model:SetUnit("target") end end
    end
end

local function Wanted()
    local db = DB()
    if not db.enabled or InFight() then return false end
    if db.stealthOnly and not Stealthed() then return false end
    if not UnitExists("target") or Safe(UnitIsPlayer, "target") or Safe(UnitIsDead, "target") then return false end
    return Safe(UnitCanAttack, "player", "target") and true or false
end

local function Refresh()
    if not Wanted() then
        if panel then panel:Hide() end
        return
    end
    if not panel then Build() end
    local guid = Safe(UnitGUID, "target")
    if panel.dismissed and panel.dismissed == guid then return end -- you closed it for this one
    panel.dismissed = nil
    local intel = ns.IntelFor("target")
    if not intel then panel:Hide() return end
    local wasShown = panel:IsShown()
    panel.name:SetText(intel.name)
    panel.title:SetText(intel.title or "")
    panel.sub:SetText(intel.sub or "")
    panel.body:SetText(table.concat(intel.lines, "\n"))
    local textH = tonumber(Plain(panel.body:GetStringHeight())) or (#intel.lines * 15)
    panel:SetHeight(math.max(PORTRAIT_H + 16, 64 + textH + 10))
    panel:Show()
    panel.model:SetUnit("target")
    if panel.model.SetPortraitZoom then panel.model:SetPortraitZoom(0.9) end
    panel.guid = guid
    if not wasShown and DB().sound and GetTime() - lastSound > 3 then
        lastSound = GetTime()
        PlaySound((SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) or 856, "SFX")
    end
end
ns.IntelRefresh = Refresh

ns.On("PLAYER_TARGET_CHANGED", Refresh)
ns.On("UPDATE_STEALTH", function() C_Timer.After(0.1, Refresh) end)
ns.On("PLAYER_REGEN_DISABLED", function() if panel then panel:Hide() end end)
ns.On("PLAYER_REGEN_ENABLED", function() C_Timer.After(0.5, Refresh) end)
ns.On("QUEST_LOG_UPDATE", function() if panel and panel:IsShown() then Refresh() end end)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit)
    if unit == "player" and panel and panel:IsShown() then C_Timer.After(0.3, Refresh) end -- e.g. just picked its pocket
end)

ns.Command("intel", function(rest)
    local db = DB()
    local cmd = (rest or ""):lower():match("^(%S*)")
    if cmd == "always" then
        db.stealthOnly = not db.stealthOnly
        ns.Print("Intel only while stealthed: " .. ns.OnOff(db.stealthOnly) .. ".")
        Refresh()
    elseif cmd == "reset" then
        db.point = nil
        if panel then panel:ClearAllPoints(); panel:SetPoint("LEFT", UIParent, "CENTER", 160, 120) end
        ns.Print("Intel panel back in its place.")
    elseif cmd == "show" then
        local was = db.stealthOnly
        db.stealthOnly = false; if panel then panel.dismissed = nil end
        Refresh()
        db.stealthOnly = was
    else
        ns.Print(("Intel on your target: %s (only while stealthed: %s)."):format(ns.OnOff(db.enabled), ns.OnOff(db.stealthOnly)))
        print("  |cffffd100/stealthui intel show|r — brief me on my target now")
        print("  |cffffd100/stealthui intel always|r — also when you're not stealthed (or back to stealth only)")
        print("  |cffffd100/stealthui intel reset|r — put the panel back in its place")
    end
end, "a briefing on the enemy you target", 6)

end)
