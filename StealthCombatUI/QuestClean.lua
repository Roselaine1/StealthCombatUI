-- StealthCombatUI — Quest item cleanup
-- Finds quest items in your bags that nothing needs any more, and lets you delete them in one
-- click. It never deletes on its own: you see the list first, untick anything to keep, and press
-- Delete. A quest item is kept when:
--   * a quest in your log needs it (an objective names it, the quest's text mentions it, or it's
--     the quest's usable item), or
--   * it starts a quest you haven't done yet, or
--   * you've told it to always keep that item (right-click it in the list).
-- After you turn in or abandon a quest, a line in chat says if leftovers are waiting.
-- Open it with /stealthui questclean. Only quest items are ever looked at.

local _, ns = ...
ns.Define("QuestClean", function() -- runs only while this module is on (see Core.lua, MODULES)

local QUEST_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Questitem) or 12

local function Plain(v) if ns.IsSecret(v) then return nil end return v end
local function Keep() return ns.charDB.questKeep end

-- === WHAT YOUR QUESTS NEED =====================================================

-- All the text of your quest log (objectives, descriptions) and the usable quest items.
local function QuestNeeds()
    local texts, ids = {}, {}
    local function addText(t) if type(t) == "string" and not ns.IsSecret(t) and t ~= "" then table.insert(texts, t:lower()) end end
    local Q = C_QuestLog
    if Q and Q.GetNumQuestLogEntries and Q.GetInfo then
        local selected = Q.GetSelectedQuest and Q.GetSelectedQuest()
        for i = 1, Q.GetNumQuestLogEntries() or 0 do
            local info = Q.GetInfo(i)
            if info and not info.isHeader and info.questID then
                for _, o in ipairs(Q.GetQuestObjectives and Q.GetQuestObjectives(info.questID) or {}) do addText(o.text) end
                if Q.SetSelectedQuest and GetQuestLogQuestText then
                    Q.SetSelectedQuest(info.questID)
                    local desc, obj = GetQuestLogQuestText()
                    addText(desc); addText(obj)
                end
                local link = GetQuestLogSpecialItemInfo and GetQuestLogSpecialItemInfo(i)
                local id = type(link) == "string" and ns.ItemIDFromLink(link)
                if id then ids[id] = true end
            end
        end
        if Q.SetSelectedQuest and selected then Q.SetSelectedQuest(selected) end
    elseif GetNumQuestLogEntries then -- the older quest log
        local was = GetQuestLogSelection and GetQuestLogSelection()
        for i = 1, GetNumQuestLogEntries() or 0 do
            local _, _, _, isHeader = GetQuestLogTitle(i)
            if not isHeader then
                for j = 1, GetNumQuestLeaderBoards and GetNumQuestLeaderBoards(i) or 0 do addText((GetQuestLogLeaderBoard(j, i))) end
                if SelectQuestLogEntry and GetQuestLogQuestText then
                    SelectQuestLogEntry(i)
                    local desc, obj = GetQuestLogQuestText()
                    addText(desc); addText(obj)
                end
                local link = GetQuestLogSpecialItemInfo and GetQuestLogSpecialItemInfo(i)
                local id = type(link) == "string" and ns.ItemIDFromLink(link)
                if id then ids[id] = true end
            end
        end
        if SelectQuestLogEntry and was and was > 0 then SelectQuestLogEntry(was) end
    end
    return texts, ids
end

local function Mentioned(name, texts)
    local n = name:lower()
    for _, t in ipairs(texts) do
        if t:find(n, 1, true) then return true end
    end
    return false
end

local function QuestDone(questID)
    local Q = C_QuestLog
    if Q and Q.IsQuestFlaggedCompleted then return Q.IsQuestFlaggedCompleted(questID) and true or false end
    return false
end

-- === WHAT'S LEFT OVER ==========================================================

local function ItemName(id)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name and GetItemInfo then name = GetItemInfo(id) end
    return Plain(name)
end

-- { { id, name, icon, count }, ... }: quest items in your bags that nothing needs.
local function Leftovers()
    local texts, needIDs = QuestNeeds()
    local found, order = {}, {}
    if not (C_Container and C_Container.GetContainerNumSlots) then return {} end
    for bag = 0, 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and not Keep()[id] and not needIDs[id] then
                local _, _, _, _, icon, classID = (C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant)(id)
                local q = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
                local isQuest = classID == QUEST_CLASS or (q and q.isQuestItem)
                local starts = q and q.questID
                local keepStarter = starts and (q.isActive or not QuestDone(starts))
                if isQuest and not keepStarter then
                    local name = ItemName(id)
                    -- name unknown yet (not loaded): skip it this time rather than guess
                    if name and not Mentioned(name, texts) then
                        if not found[id] then
                            found[id] = { id = id, name = name, icon = icon, count = 0 }
                            table.insert(order, found[id])
                        end
                        local info = C_Container.GetContainerItemInfo(bag, slot)
                        found[id].count = found[id].count + ((info and info.stackCount) or 1)
                    end
                end
            end
        end
    end
    table.sort(order, function(a, b) return a.name < b.name end)
    return order
end
ns.QuestLeftovers = Leftovers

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

-- === THE WINDOW ================================================================

local win, rows = nil, {}
local ROW = 26

local function Build()
    win = CreateFrame("Frame", "SCUI_QuestClean", UIParent, "BackdropTemplate")
    win:SetSize(340, 120)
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
    title:SetText("Leftover quest items")
    local hint = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    hint:SetTextColor(0.65, 0.65, 0.7)
    hint:SetText("No quest in your log needs these. Untick to keep; right-click: always keep.")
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
        ns.Print(n > 0 and ("Deleted %d leftover quest item%s."):format(n, n == 1 and "" or "s") or "Nothing deleted.")
        win:Hide()
    end)
    win.none = win:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    win.none:SetPoint("TOPLEFT", 14, -54)
    win.none:SetText("Nothing left over: every quest item in your bags is needed.")
    win:Hide()
end

local function Row(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Button", nil, win)
    r:SetSize(316, ROW)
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
            ns.Print(("%s will always be kept. (/stealthui questclean keep to see the list)"):format(self.item.name))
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

-- === TELLING YOU ===============================================================

local lastTold = -100
local function Tell()
    if not ns.db.questClean.notify or InCombatLockdown() then return end
    local n = #Leftovers()
    if n > 0 and GetTime() - lastTold > 60 then
        lastTold = GetTime()
        ns.Print(("%d leftover quest item%s in your bags: |cffffd100/stealthui questclean|r to clear them out."):format(n, n == 1 and "" or "s"))
    end
end
ns.QuestCleanTell = Tell
local pending = false
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(1.5, function() pending = false; Tell() end)
end
ns.On("QUEST_TURNED_IN", Soon)
ns.On("QUEST_REMOVED", Soon)

ns.Command("questclean", function(rest)
    local arg = (rest or ""):lower()
    if arg == "keep" then
        local names = {}
        for id in pairs(Keep()) do table.insert(names, ItemName(id) or ("item " .. id)) end
        table.sort(names)
        ns.Print(#names > 0 and ("Always kept: " .. table.concat(names, ", ") .. ". (/stealthui questclean forget to clear)") or "Nothing on your always-keep list.")
    elseif arg == "forget" then
        wipe(Keep()); ns.Print("Always-keep list cleared.")
    else
        ns.ShowQuestClean()
    end
end, "find quest items no quest needs any more, and delete them (you see the list first)", 4)

end)
