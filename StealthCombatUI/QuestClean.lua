-- StealthCombatUI — Quest items
-- Every quest item in your bags gets its story in the tooltip: which quest it's for, who takes it
-- and where (zone and coordinates), whether that's a repeatable turn-in, or which quest it starts.
-- Items for level 50+ quests are known from the start (QuestItemData.lua, from QuestieDB's Forever
-- data: the quest, who takes it and where, whether it repeats), for your faction. More is learned
-- as you play, for all your characters, and what's learned in the game wins where they differ:
--   * a quest giver asks you for it (a turn-in, repeatable or not): the quest, the NPC, the place
--   * you accept a quest whose objective is the item: the quest, and where you picked it up
--   * it's for a quest in your log, or it starts a quest: read straight from the game
-- /stealthui questitems lists every quest item in your bags with what's known about it.
--
-- And it can clear out the dead ones, in one click after you check the list (/stealthui questclean).
-- Only items known to be finished are ever offered: from a quest you abandoned or completed that
-- isn't repeatable, or a quest starter for a quest you've done. Repeatable turn-ins, summoning
-- items and anything whose purpose isn't known are never offered. Right-click to always keep one.

local _, ns = ...
ns.Define("QuestClean", function() -- runs only while this module is on (see Core.lua, MODULES)

local QUEST_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12

local function Plain(v) if ns.IsSecret(v) then return nil end return v end
local function Keep() return ns.charDB.questKeep end
local function Known() return ns.db.questItems end          -- [itemID] = { [quest title] = info }
local function KnownByName() return ns.db.questItemNames end -- [item name] = { [quest title] = info } until its ID is seen

local function Instant(id) return (C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant)(id) end

local function ItemName(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name and GetItemInfo then name = GetItemInfo(id) end
    return Plain(name)
end

-- === WHERE YOU ARE (to remember where a quest giver stands) ====================

local function Here()
    local M = C_Map
    if not (M and M.GetBestMapForUnit) then return nil end
    local map = M.GetBestMapForUnit("player")
    if not map then return nil end
    local info = M.GetMapInfo and M.GetMapInfo(map)
    local pos = M.GetPlayerMapPosition and M.GetPlayerMapPosition(map, "player")
    local x, y
    if pos and pos.GetXY then x, y = pos:GetXY() end
    x, y = Plain(x), Plain(y)
    return { zone = info and Plain(info.name) or nil, x = x and math.floor(x * 1000 + 0.5) / 10, y = y and math.floor(y * 1000 + 0.5) / 10 }
end

local function Npc()
    local name = UnitName and UnitName("npc")
    return Plain(name)
end

-- === LEARNING ===================================================================

local function Remember(store, key, title, info)
    if not (key and title) then return end
    store[key] = store[key] or {}
    local old = store[key][title] or {}
    for k, v in pairs(info) do old[k] = v end
    store[key][title] = old
end

local function InLog(questID)
    local Q = C_QuestLog
    return questID and Q and Q.GetLogIndexForQuestID and Q.GetLogIndexForQuestID(questID) ~= nil or false
end

-- A quest giver asks for items: that's what they're for, and where.
ns.On("QUEST_PROGRESS", function()
    local title = Plain(GetTitleText())
    if not title or not GetNumQuestItems then return end
    local questID = GetQuestID and Plain(GetQuestID()) or nil
    local here = Here() or {}
    for i = 1, GetNumQuestItems() or 0 do
        local link = GetQuestItemLink and GetQuestItemLink("required", i)
        local id = type(link) == "string" and ns.ItemIDFromLink(link)
        if id then
            Remember(Known(), id, title, { npc = Npc(), zone = here.zone, x = here.x, y = here.y, questID = questID,
                turnin = true, repeatable = not InLog(questID) or nil, done = false })
        end
    end
end)

-- You accept a quest: its item objectives are for it (by name until the item turns up).
local function ObjectiveNames(questID)
    local names = {}
    for _, o in ipairs(C_QuestLog and C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(questID) or {}) do
        local text = Plain(o.text)
        if text and (o.type == "item" or o.type == nil) then
            local name = text:match("^(.-):%s*%d+%s*/%s*%d+$") or text:match("^%d+%s*/%s*%d+%s+(.+)$")
            if name then table.insert(names, name) end
        end
    end
    return names
end

local function QuestTitle(questID)
    local Q = C_QuestLog
    return Q and Q.GetTitleForQuestID and Plain(Q.GetTitleForQuestID(questID)) or nil
end

ns.On("QUEST_ACCEPTED", function(_, a, b)
    local questID = Plain(b or a) -- the client passes (questID) or (logIndex, questID)
    if type(questID) ~= "number" then return end
    local title = QuestTitle(questID) or Plain(GetTitleText and GetTitleText())
    if not title then return end
    local here = Here() or {}
    for _, name in ipairs(ObjectiveNames(questID)) do
        Remember(KnownByName(), name, title, { npc = Npc(), zone = here.zone, x = here.x, y = here.y, questID = questID, objective = true, done = false })
    end
end)

-- A quest you turned in or abandoned: its items are finished with, unless it's repeatable.
local function MarkDone(questID)
    if type(questID) ~= "number" then return end
    for _, store in ipairs({ Known(), KnownByName() }) do
        for _, quests in pairs(store) do
            for _, info in pairs(quests) do
                if info.questID == questID and not info.repeatable then info.done = true end
            end
        end
    end
end
ns.On("QUEST_TURNED_IN", function(_, questID) MarkDone(Plain(questID)) end)
ns.On("QUEST_REMOVED", function(_, questID) C_Timer.After(0.5, function() if not InLog(questID) then MarkDone(Plain(questID)) end end) end)

-- What the built-in data says about an item, for your faction: { [quest title] = info }.
local function Builtin(id)
    local entries = ns.QUEST_ITEM_DATA and ns.QUEST_ITEM_DATA[id]
    if not entries then return nil end
    local mine = (UnitFactionGroup and UnitFactionGroup("player")) == "Horde" and "H" or "A"
    local out
    for _, e in ipairs(entries) do
        local title, npc, zone, x, y, repeatable, fac, questID = e[1], e[2], e[3], e[4], e[5], e[6], e[7], e[8]
        if fac == "B" or fac == mine then
            out = out or {}
            -- the same quest from several NPCs: keep the first (the data lists the main one first)
            if not out[title] then
                out[title] = { npc = npc, zone = zone, x = x, y = y, questID = questID, turnin = true,
                               repeatable = repeatable or nil, builtin = true }
            end
        end
    end
    return out
end

-- An item seen in your bags under a name we learned: file it under its ID from now on. The answer
-- merges the built-in data with what's been learned (learned wins for the same quest).
local function Resolve(id)
    local name = ItemName(id)
    local byName = name and KnownByName()[name]
    if byName then
        for title, info in pairs(byName) do Remember(Known(), id, title, info) end
        KnownByName()[name] = nil
    end
    local learned, built = Known()[id], Builtin(id)
    if not built then return learned end
    local merged = {}
    for title, info in pairs(built) do
        local copy = {}
        for k, v in pairs(info) do copy[k] = v end
        copy.done = info.questID and not info.repeatable and ns.QuestDoneFlag and ns.QuestDoneFlag(info.questID) or false
        merged[title] = copy
    end
    for title, info in pairs(learned or {}) do merged[title] = info end
    return merged
end

-- === YOUR QUEST LOG RIGHT NOW ====================================================

-- All the text of your quest log, and the titles of the quests whose text names each item.
local function LogQuests()
    local quests, ids = {}, {}
    local function add(list, t) if type(t) == "string" and not ns.IsSecret(t) and t ~= "" then table.insert(list, t:lower()) end end
    local Q = C_QuestLog
    if Q and Q.GetNumQuestLogEntries and Q.GetInfo then
        local selected = Q.GetSelectedQuest and Q.GetSelectedQuest()
        for i = 1, Q.GetNumQuestLogEntries() or 0 do
            local info = Q.GetInfo(i)
            if info and not info.isHeader and info.questID then
                local q = { title = Plain(info.title) or QuestTitle(info.questID) or "a quest", texts = {} }
                for _, o in ipairs(Q.GetQuestObjectives and Q.GetQuestObjectives(info.questID) or {}) do add(q.texts, o.text) end
                if Q.SetSelectedQuest and GetQuestLogQuestText then
                    Q.SetSelectedQuest(info.questID)
                    local desc, obj = GetQuestLogQuestText()
                    add(q.texts, desc); add(q.texts, obj)
                end
                local link = GetQuestLogSpecialItemInfo and GetQuestLogSpecialItemInfo(i)
                local id = type(link) == "string" and ns.ItemIDFromLink(link)
                if id then ids[id] = q.title end
                table.insert(quests, q)
            end
        end
        if Q.SetSelectedQuest and selected then Q.SetSelectedQuest(selected) end
    elseif GetNumQuestLogEntries then -- the older quest log
        local was = GetQuestLogSelection and GetQuestLogSelection()
        for i = 1, GetNumQuestLogEntries() or 0 do
            local title, _, _, isHeader = GetQuestLogTitle(i)
            if not isHeader then
                local q = { title = Plain(title) or "a quest", texts = {} }
                for j = 1, GetNumQuestLeaderBoards and GetNumQuestLeaderBoards(i) or 0 do add(q.texts, (GetQuestLogLeaderBoard(j, i))) end
                if SelectQuestLogEntry and GetQuestLogQuestText then
                    SelectQuestLogEntry(i)
                    local desc, obj = GetQuestLogQuestText()
                    add(q.texts, desc); add(q.texts, obj)
                end
                local link = GetQuestLogSpecialItemInfo and GetQuestLogSpecialItemInfo(i)
                local id = type(link) == "string" and ns.ItemIDFromLink(link)
                if id then ids[id] = q.title end
                table.insert(quests, q)
            end
        end
        if SelectQuestLogEntry and was and was > 0 then SelectQuestLogEntry(was) end
    end
    return quests, ids
end

local function LogQuestFor(id, name, quests, ids)
    if ids[id] then return ids[id] end
    if not name then return nil end
    local n = name:lower()
    for _, q in ipairs(quests) do
        for _, t in ipairs(q.texts) do if t:find(n, 1, true) then return q.title end end
    end
end

local function QuestDone(questID)
    local Q = C_QuestLog
    return Q and Q.IsQuestFlaggedCompleted and Q.IsQuestFlaggedCompleted(questID) and true or false
end
ns.QuestDoneFlag = QuestDone

-- === WHAT EACH QUEST ITEM IS FOR ==================================================

-- { id, name, icon, count, inLog = title, starts = questID, startsDone, known = { [title] = info }, state }
-- state: "log" (a quest you're on), "starter", "turnin" (repeatable or still to hand in),
-- "done" (known to be finished: safe to drop), "unknown"
local function QuestItems()
    local quests, ids = LogQuests()
    local found, order = {}, {}
    if not (C_Container and C_Container.GetContainerNumSlots) then return {} end
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id then
                local _, _, _, _, icon, classID = Instant(id)
                local q = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
                if classID == QUEST_CLASS or (q and (q.isQuestItem or q.questID)) or Known()[id] or (ns.QUEST_ITEM_DATA and ns.QUEST_ITEM_DATA[id]) then
                    if not found[id] then
                        local name = ItemName(id)
                        local it = { id = id, name = name or ("item " .. id), icon = icon, count = 0, known = Resolve(id) }
                        it.inLog = LogQuestFor(id, name, quests, ids)
                        if q and q.questID then it.starts = q.questID; it.startsDone = QuestDone(q.questID) and not q.isActive end
                        if it.inLog then it.state = "log"
                        elseif it.starts and not it.startsDone then it.state = "starter"
                        elseif it.known then
                            local allDone = true
                            for _, info in pairs(it.known) do
                                if info.repeatable or not info.done then allDone = false end
                            end
                            it.state = allDone and "done" or "turnin"
                        elseif it.starts and it.startsDone then it.state = "done"
                        else it.state = "unknown" end
                        found[id] = it
                        table.insert(order, it)
                    end
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    found[id].count = found[id].count + ((info and info.stackCount) or 1)
                end
            end
        end
    end
    table.sort(order, function(a, b) return a.name < b.name end)
    return order
end
ns.QuestItems = QuestItems

-- Only the ones known to be finished, and not on your always-keep list.
local function Leftovers()
    local list = {}
    for _, it in ipairs(QuestItems()) do
        if it.state == "done" and not Keep()[it.id] then table.insert(list, it) end
    end
    return list
end
ns.QuestLeftovers = Leftovers

local function Where(info)
    local parts = {}
    if info.npc then table.insert(parts, info.npc) end
    if info.zone then
        table.insert(parts, info.zone .. ((info.x and info.y) and (" (%.1f, %.1f)"):format(info.x, info.y) or ""))
    end
    return table.concat(parts, ", ")
end

-- Lines describing an item, for the tooltip and the list.
local function Describe(it)
    local lines = {}
    if it.inLog then table.insert(lines, "For a quest you're on: " .. it.inLog) end
    if it.starts then
        local t = QuestTitle(it.starts)
        table.insert(lines, (it.startsDone and "Started a quest you've done" or "Starts a quest") .. (t and (": " .. t) or ""))
    end
    for title, info in pairs(it.known or {}) do
        local how = info.turnin and (info.repeatable and "repeatable turn-in" or "turn in") or "objective"
        local where = Where(info)
        table.insert(lines, ("Quest: %s (%s)%s%s"):format(title, how, where ~= "" and (info.turnin and " to " or ", picked up at ") .. where or "",
            info.done and not info.repeatable and ", done" or ""))
    end
    if #lines == 0 then table.insert(lines, "Not linked to a quest yet: it's learned when a quest giver asks for it") end
    return lines
end
ns.QuestItemLines = Describe

-- === TOOLTIPS =====================================================================

if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
        pcall(function()
            if not (ns.db.questClean.tooltips and data and data.id) or ns.IsSecret(data.id) then return end
            local id = data.id
            local _, _, _, _, _, classID = Instant(id)
            if classID ~= QUEST_CLASS and not Known()[id] and not (ns.QUEST_ITEM_DATA and ns.QUEST_ITEM_DATA[id]) then return end
            local it = { id = id, name = ItemName(id), known = Resolve(id) }
            local quests, ids = LogQuests()
            it.inLog = LogQuestFor(id, it.name, quests, ids)
            for _, line in ipairs(Describe(it)) do tooltip:AddLine("|cffffd100" .. line .. "|r", 1, 1, 1, true) end
        end)
    end)
end

-- === DELETING (only after you press Delete) ======================================

-- Deletes every stack of an item in your bags. Only ever deletes the item it picked up.
local function DeleteItem(id)
    local deleted = 0
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            if C_Container.GetContainerItemID(bag, slot) == id then
                ClearCursor()
                C_Container.PickupContainerItem(bag, slot)
                local kind, _, held = GetCursorInfo()
                if kind == "item" and held == id then
                    DeleteCursorItem()
                    deleted = deleted + 1
                else
                    ClearCursor() -- not what we expected on the cursor: put it back, delete nothing
                end
            end
        end
    end
    return deleted
end
ns.QuestDeleteItem = DeleteItem

-- === THE WINDOW ====================================================================

local win, rows = nil, {}
local ROW = 26

local function Build()
    win = CreateFrame("Frame", "SCUI_QuestClean", UIParent, "BackdropTemplate")
    win:SetSize(360, 120)
    win:SetPoint("CENTER", 0, 120)
    win:SetFrameStrata("DIALOG")
    win:EnableMouse(true); win:SetMovable(true); win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if win.SetBackdrop then
        win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        win:SetBackdropColor(0.06, 0.06, 0.08, 0.96)
        win:SetBackdropBorderColor(0.45, 0.45, 0.5, 1)
    end
    table.insert(UISpecialFrames, "SCUI_QuestClean")
    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 14, -12)
    title:SetText("Finished quest items")
    local hint = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    hint:SetTextColor(0.65, 0.65, 0.7)
    hint:SetText("Their quests are done. Untick to keep; right-click: always keep.")
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    win.delete = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    win.delete:SetSize(130, 24)
    win.delete:SetPoint("BOTTOMRIGHT", -12, 10)
    win.delete:SetScript("OnClick", function()
        if InCombatLockdown() then ns.Print("Not in combat.") return end
        local n = 0
        for _, r in ipairs(rows) do
            if r:IsShown() and r.check:GetChecked() and r.item then
                if DeleteItem(r.item.id) > 0 then n = n + 1 end
            end
        end
        ns.Print(n > 0 and ("Deleted %d finished quest item%s."):format(n, n == 1 and "" or "s") or "Nothing deleted.")
        win:Hide()
    end)
    win.none = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    win.none:SetPoint("TOPLEFT", 14, -54)
    win.none:SetPoint("RIGHT", -14, 0)
    win.none:SetJustifyH("LEFT")
    win.none:SetText("Nothing known to be finished. Hover a quest item to see what it's for, or click List my quest items in chat (Quest items settings).")
    win:Hide()
end

local function Row(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Button", nil, win)
    r:SetSize(336, ROW)
    r:SetPoint("TOPLEFT", 12, -48 - (i - 1) * ROW)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
    r.check:SetSize(22, 22); r.check:SetPoint("LEFT", 0, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20); r.icon:SetPoint("LEFT", r.check, "RIGHT", 4, 0)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetJustifyH("LEFT")
    r:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" and self.item then
            Keep()[self.item.id] = true
            ns.Print(("%s will always be kept."):format(self.item.name))
            ns.ShowQuestClean()
        else
            self.check:SetChecked(not self.check:GetChecked())
        end
    end)
    r:SetScript("OnEnter", function(self)
        if not self.item then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.item.id) else GameTooltip:SetText(self.item.name) end
        GameTooltip:AddLine("Right-click: always keep this item", 0.5, 0.8, 1)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
end

function ns.ShowQuestClean()
    if not win then Build() end
    local list = Leftovers()
    for i, item in ipairs(list) do
        local r = Row(i)
        r.item = item
        r.icon:SetTexture(item.icon)
        r.name:SetText(item.name .. (item.count > 1 and ("  |cffaaaaaax" .. item.count .. "|r") or ""))
        r.check:SetChecked(true)
        r:Show()
    end
    for i = #list + 1, #rows do rows[i]:Hide(); rows[i].item = nil end
    win.none:SetShown(#list == 0)
    win.delete:SetShown(#list > 0)
    win.delete:SetText(("Delete %d"):format(#list))
    win:SetHeight(math.max(120, 64 + #list * ROW + 40))
    win:Show()
    return list
end

-- === TELLING YOU ====================================================================

local lastTold = -100
local function Tell()
    if not ns.db.questClean.notify or InCombatLockdown() then return end
    local n = #Leftovers()
    if n > 0 and GetTime() - lastTold > 60 then
        lastTold = GetTime()
        ns.Print(("%d finished quest item%s in your bags: Clear out finished quest items (Quest items settings) clears them out."):format(n, n == 1 and "" or "s"))
    end
end
local pending = false
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(1.5, function() pending = false; Tell() end)
end
ns.On("QUEST_TURNED_IN", Soon)
ns.On("QUEST_REMOVED", Soon)

local LABEL = { log = "|cff66ff66on a quest|r", starter = "|cff66ccffstarts a quest|r", turnin = "|cffffd100turn-in|r",
                done = "|cffff8866finished|r", unknown = "|cff999999not known yet|r" }
ns.Command("questitems", function()
    local list = QuestItems()
    if #list == 0 then ns.Print("No quest items in your bags.") return end
    ns.Print(("%d quest items in your bags:"):format(#list))
    for _, it in ipairs(list) do
        print(("  %s%s — %s"):format(it.name, it.count > 1 and (" x" .. it.count) or "", LABEL[it.state]))
        for _, line in ipairs(Describe(it)) do
            if it.state ~= "unknown" then print("      " .. line) end
        end
    end
end, "every quest item in your bags and what it's for", 4)

ns.Command("questclean", function(rest)
    local arg = (rest or ""):lower()
    if arg == "keep" then
        local names = {}
        for id in pairs(Keep()) do table.insert(names, ItemName(id) or ("item " .. id)) end
        table.sort(names)
        ns.Print(#names > 0 and ("Always kept: " .. table.concat(names, ", ") .. ". (Forget my always-keep list, in its settings, clears it.)") or "Nothing on your always-keep list.")
    elseif arg == "forget" then
        wipe(Keep()); ns.Print("Always-keep list cleared.")
    else
        ns.ShowQuestClean()
    end
end, "clear out quest items whose quests are finished (you see the list first)", 4)

end)
