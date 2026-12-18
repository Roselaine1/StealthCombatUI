-- StealthCombatUI — Turn-ins
-- Talk to a reputation quartermaster and the reputation turn-ins hand themselves in, one after
-- another, for as long as you have the items:
--
--   Cloth      the cloth quartermasters in every capital: A Donation of Wool / Silk /
--              Mageweave / Runecloth, then Additional Runecloth (repeatable)
--   Motes      Archmage Celindra in Dalaran (Nuara Tremorhoof for the Horde): Unstable Magic,
--              then More Unstable Magic (repeatable, until Honored)
--   Your own   any other quest: open it at its quest giver and type /stealthui turnin add
--
-- Hold Shift while you talk to the NPC to do it by hand. It never picks a quest reward for
-- you: if a quest offers a choice, the window stays open for you to choose.
-- Only Blizzard's ordinary quest buttons are pressed (the same ones you'd click).

local _, ns = ...
ns.Define("TurnIns", function() -- runs only while this module is on (see Core.lua, MODULES)

local GROUPS = {
    cloth = { "A Donation of Wool", "A Donation of Silk", "A Donation of Mageweave",
              "A Donation of Runecloth", "Additional Runecloth" },
    motes = { "Unstable Magic", "More Unstable Magic" },
}
local MAX_IN_A_ROW = 60 -- a safety net: never more than this many from one visit

local stuck = {}       -- [title] = true: tried this visit and you didn't have enough
local inARow = 0
local needed           -- { id, count } for the item the open turn-in asks for

local function DB() return ns.db.turnIns end

local function Wanted(title)
    if type(title) ~= "string" or ns.IsSecret(title) then return false end
    local db = DB()
    if not db.enabled or IsShiftKeyDown() or stuck[title] or inARow >= MAX_IN_A_ROW then return false end
    for group, titles in pairs(GROUPS) do
        if db[group] then
            for _, t in ipairs(titles) do if t == title then return true end end
        end
    end
    return db.extra[title] and true or false
end
ns.TurnInWanted = Wanted

local function EndVisit() wipe(stuck); inARow = 0 end

-- The NPC's list of quests: hand in what's finished first, then take what can be turned in.
local function FromGossip()
    if not C_GossipInfo then return end
    for _, q in ipairs(C_GossipInfo.GetActiveQuests and C_GossipInfo.GetActiveQuests() or {}) do
        if q.isComplete and Wanted(q.title) then C_GossipInfo.SelectActiveQuest(q.questID) return end
    end
    for _, q in ipairs(C_GossipInfo.GetAvailableQuests and C_GossipInfo.GetAvailableQuests() or {}) do
        if Wanted(q.title) then C_GossipInfo.SelectAvailableQuest(q.questID) return end
    end
end

-- The same for quest givers that skip the chat and show a plain quest list.
local function FromGreeting()
    for i = 1, GetNumActiveQuests() or 0 do
        local title, complete = GetActiveTitle(i)
        if complete and Wanted(title) then SelectActiveQuest(i) return end
    end
    for i = 1, GetNumAvailableQuests() or 0 do
        if Wanted(GetAvailableTitle(i)) then SelectAvailableQuest(i) return end
    end
end

ns.On("GOSSIP_SHOW", FromGossip)
ns.On("QUEST_GREETING", FromGreeting)
ns.On("GOSSIP_CLOSED", EndVisit)

ns.On("QUEST_DETAIL", function()
    if Wanted(GetTitleText()) then AcceptQuest() end
end)

ns.On("QUEST_PROGRESS", function()
    local title = GetTitleText()
    if not Wanted(title) then return end
    needed = nil
    local link = GetQuestItemLink and GetQuestItemLink("required", 1)
    local _, _, count = GetQuestItemInfo("required", 1)
    local id = link and ns.ItemIDFromLink(link)
    if id and tonumber(count) then needed = { id = id, count = tonumber(count) } end
    if IsQuestCompletable() then
        CompleteQuest()
    else
        stuck[title] = true -- not enough: leave it open, and don't try again this visit
        ns.Print(("Not enough for %s yet."):format(title))
    end
end)

ns.On("QUEST_COMPLETE", function()
    local title = GetTitleText()
    if not Wanted(title) then return end
    if (GetNumQuestChoices() or 0) > 1 then
        ns.Print(("%s: pick your reward."):format(title))
        return
    end
    -- counted before handing in, while this turn-in's items are still in your bags
    local more = ""
    if needed and needed.count > 0 then
        local have = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(needed.id)) or GetItemCount(needed.id) or 0
        local left = math.floor(math.max(0, have - needed.count) / needed.count)
        more = left > 0 and (" (%d more in your bags)"):format(left) or " (that's the last one)"
    end
    inARow = inARow + 1
    DB().count = (DB().count or 0) + 1
    ns.Print(("Turned in %s%s."):format(title, more))
    GetQuestReward(1)
end)

-- === COMMANDS =================================================================

local function OpenQuestTitle()
    if QuestFrame and QuestFrame:IsShown() then
        local t = GetTitleText()
        if type(t) == "string" and t ~= "" then return t end
    end
end

ns.Command("turnin", function(rest)
    local db = DB()
    local cmd, arg = (rest or ""):match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if cmd == "add" then
        local t = arg ~= "" and arg or OpenQuestTitle()
        if not t then ns.Print("Open the quest at its quest giver first, or use Add a quest by name (Turn-ins settings).") return end
        db.extra[t] = true
        ns.Print(("%s will be turned in for you."):format(t))
    elseif cmd == "remove" then
        local t = arg ~= "" and arg or OpenQuestTitle()
        if t and db.extra[t] then db.extra[t] = nil; ns.Print(("%s removed."):format(t))
        else ns.Print("That quest isn't on your own list.") end
    else
        ns.Print(("Turn-ins: %s. Cloth %s, motes %s. %d turned in so far."):format(ns.OnOff(db.enabled),
            ns.OnOff(db.cloth), ns.OnOff(db.motes), db.count or 0))
        local list = {}
        for t in pairs(db.extra) do table.insert(list, t) end
        table.sort(list)
        if #list > 0 then print("  Your own: " .. table.concat(list, ", ")) end
        ns.Help("  |cffffd100/stealthui turnin add|r — with a quest open, turn it in for you from now on")
        ns.Help("  |cffffd100/stealthui turnin remove|r — stop turning it in")
        print("  Hold Shift while talking to an NPC to do it by hand.")
    end
end, "reputation turn-ins (runecloth, motes, your own)", 3)

end)
