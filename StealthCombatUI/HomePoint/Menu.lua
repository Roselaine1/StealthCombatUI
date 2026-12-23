-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- Command menus. The contents are handed to the secure engine between fights; it does the navigating.
local _, ns = ...
ns.menus = {}

-- Actions open at the lower left, on top of the chat log. The main menu opens on the right.
local act = { pills = ns.Commands("HomePointAction", 11), rows = ns.List("HomePointActionList", 270, 14) }
local main = { pills = ns.Commands("HomePointMainMenu", 11), rows = ns.List("HomePointMainList", 270, 18) }
ns.Root("menu", act.pills, "Action menu", "BOTTOMLEFT", "BOTTOMLEFT", 16, 262, ns.AboveChat, { fixed = true })
ns.Root("menulist", act.rows, "Spells and items", "BOTTOMLEFT", "BOTTOMLEFT", 16, 262, ns.AboveChat, { fixed = true })
ns.Root("main", main.pills, "Main menu", "TOPRIGHT", "TOPRIGHT", -15, -96, function(d) ns.UnderMap(d) end, { fixed = true })
ns.Root("mainlist", main.rows, "Main menu lists", "TOPRIGHT", "TOPRIGHT", -15, -96, function(d) ns.UnderMap(d) end, { fixed = true })
local PILLS = { main = true, main2 = true, enemy = true, friend = true, self = true, phrases = true }
local function hideMenus() for _, m in ipairs({ act, main }) do m.pills:Hide() m.rows:Hide() end end

function ns.PushMenu(key, title, items)
    local old = ns.menus[key]
    ns.menus[key] = { title = title, items = items }
    local h = ns.header
    h:SetAttribute("n:" .. key, #items)
    for i = 1, math.max(#items, old and #old.items or 0) do ns.Put("m:" .. key .. ":" .. i, items[i]) end
end

local function item(text, k, v, tip, t) return { text = text, k = k, v = v, tip = tip, t = t } end
local MICRO = {
    status = "CharacterMicroButton", spells = "SpellbookMicroButton", talents = "TalentMicroButton",
    quests = "QuestLogMicroButton", crafts = "ProfessionMicroButton", guild = "GuildMicroButton", group = "LFDMicroButton",
}

function ns.BuildMenus()
    ns.Safe("menus", function()
        local magic, skills, goods, all = {}, {}, {}, {}
        for _, s in ipairs(ns.ReadSpells()) do
            local e = { text = s.name, icon = s.icon, k = "spell", v = s.name, t = s.help and s.magic and "st" or nil, tip = s.line }
            table.insert(s.magic and magic or skills, e)
        end
        for _, b in ipairs(ns.ReadBags()) do
            local can = b.use or b.wear
            local e = { text = b.name, right = b.count > 1 and tostring(b.count) or nil, icon = b.icon, dim = not can,
                k = can and "item" or "cmd", v = can and b.name or "nouse",
                tip = b.use and "Use this item" or b.wear and "Equip this item" or "Nothing to do with this by itself" }
            table.insert(all, e)
            if b.use then table.insert(goods, e) end
        end
        for key, name in pairs(MICRO) do
            local b = _G[name]
            ns.input:SetAttribute("type-mb" .. key, b and "click" or "none")   -- "none" so a missing button does nothing
            ns.input:SetAttribute("clickbutton-mb" .. key, b)
        end
        ns.PushMenu("magic", "Magic", magic)
        ns.PushMenu("abilities", "Abilities", skills)
        ns.PushMenu("useitems", "Items", goods)
        ns.PushMenu("items", "Inventory", all)
        ns.PushMenu("phrases", "Phrases", {
            item("Hello!", "macro", "/s Hello!"), item("Thank you!", "macro", "/s Thank you!"),
            item("Ready.", "macro", "/p Ready."), item("Wait, please.", "macro", "/p Wait, please."),
            item("I need healing!", "macro", "/healme"), item("Out of mana.", "macro", "/oom"),
            item("Follow me.", "macro", "/followme"), item("Wave", "macro", "/wave"), item("Bow", "macro", "/bow"),
        })
        local function menus(first)
            local t = { first }
            if #magic > 0 then t[#t + 1] = item("Magic", "menu", "magic", "Cast a spell.") end
            if #skills > 0 then t[#t + 1] = item("Abilities", "menu", "abilities", "Use an ability.") end
            t[#t + 1] = item("Items", "menu", "useitems", "Use an item.")
            return t
        end
        local enemy = menus(item("Attack", "macro", "/startattack", "Engage the target."))
        if UnitExists("pet") then table.insert(enemy, item("Pet: attack", "macro", "/petattack", "Send your pet.")) end
        table.insert(enemy, item("Set focus", "macro", "/focus", "Remember this enemy as your focus."))
        table.insert(enemy, item("Disengage", "macro", "/stopattack", "Stop attacking."))
        ns.PushMenu("enemy", "Commands", enemy)
        local friend = menus(item("Check", "cmd", "inspect", "Look at this player's gear."))
        for _, e in ipairs({
            item("Trade", "cmd", "trade", "Open a trade."), item("Invite", "cmd", "invite", "Invite to your party."),
            item("Follow", "macro", "/follow", "Follow this player."), item("Assist", "macro", "/assist", "Target what they're fighting."),
            item("Set focus", "macro", "/focus", "Remember this player as your focus."),
            item("Tell", "cmd", "tell", "Whisper. Needs a keyboard."),
        }) do table.insert(friend, e) end
        ns.PushMenu("friend", "Commands", friend)
        local self = menus(item("Phrases", "menu", "phrases", "Quick things to say and do."))
        ns.PushMenu("self", "Commands", self)
        ns.PushMenu("main", "Menu", {
            item("Status", "cmd", "status", "Your stats and equipment."),
            item("Equipment", "btn", "status", "Change equipment in the character window."),
            item("Magic", "menu", "magic", "Spells that use mana."),
            item("Items", "menu", "items", "Everything you're carrying."),
            item("Abilities", "menu", "abilities", "Everything else you can do."),
            item("Synthesis", "btn", "crafts", "Professions."),
            item("Party", "btn", "group", "Find or manage a group."),
            item("Guild", "btn", "guild", "Guild and friends."),
            item("Map", "cmd", "map", "World map."),
            item("Chat log", "chat", 1, "Scroll the chat log and change its window."),
        })
        ns.PushMenu("main2", "Menu 2", {
            item("Macros", "cmd", "macros", "Choose the abilities on L2 and R2."),
            item("Quests", "btn", "quests", "Quest log."),
            item("Talents", "btn", "talents", "Spend talent points."),
            item("Spellbook", "btn", "spells", "The full spellbook."),
            item("Phrases", "menu", "phrases", "Quick things to say and do."),
            item("Chat", "cmd", "chat", "Type a message. Needs a keyboard."),
            item("Pointer", "ptr", 1, "Move a mouse pointer with the stick. Triangle leaves."),
            item("Config", "cmd", "config", "Look, sound and controls."),
            item("Log out", "cmd", "logout", "Return to the character screen."),
        })
    end)
end

function ns.header:Draw(mode, sound, a, b, c)
    ns.pending = mode == "st" and b or nil
    if sound and sound ~= "none" then
        ns.Sound(sound)
        if sound == "tick" and mode == "pal" then ns.Buzz(.15) end
    end
    ns.mode = mode
    local left = mode == "menu" and c ~= "main" and c ~= "main2"
    if mode ~= "win" and ns.win then ns.CloseWin(true) end
    if mode == "pal" then ns.DrawPalette(a, b, c) else ns.HidePalette() end
    if ns.compass then ns.compass:SetShown(ns.Has("compass") and not left) end
    hideMenus()
    if mode == "menu" then
        local m = ns.menus[a]
        if m then
            local box = (left and act or main)[PILLS[a] and "pills" or "rows"]
            box:Set(m.title, #m.items > 0 and m.items or { { text = "Nothing here", dim = true } }, b)
            local it = m.items[b]
            ns.Help(m.title, it and it.tip)
            if box.count ~= "" then ns.BarTitle(m.title .. " " .. b) end
        end
    elseif mode == "st" then
        ns.Help("Target", "")
        ns.bar.text:SetFormattedText(ns.Keys("Use on whom?   %s      Cross: use   Circle: back"), UnitName(a) or "")
    elseif mode == "chat" then
        ns.Help("Chat log", "Up and down scroll.  Left and right change window.  Cross types.  Circle leaves.")
    elseif mode == "ptr" then
        ns.Help("Pointer", "The stick moves it.  Cross clicks.  Square right-clicks.  Triangle leaves.")
    elseif mode ~= "win" then
        ns.Help(nil)
    end
    if ns.MarkSub then ns.MarkSub(mode == "st" and a or nil, mode == "chat") end
end

local view = false
function ns.header:ToggleView()
    view = not view
    if view then CameraZoomIn(50) else CameraZoomOut(8) end
end

function ns.header:ChatKey(key)
    local frame = SELECTED_DOCK_FRAME or ChatFrame1
    if key == "UP" then frame:ScrollUp()
    elseif key == "DOWN" then frame:ScrollDown()
    elseif key == "OK" then ns.OpenChat("")
    elseif key == "LEFT" or key == "RIGHT" then
        local docked, at = {}, 1
        for i = 1, (NUM_CHAT_WINDOWS or 10) do
            local f = _G["ChatFrame" .. i]
            if f and f.isDocked then docked[#docked + 1] = f if f == frame then at = #docked end end
        end
        if #docked > 1 then
            at = (at - 1 + (key == "RIGHT" and 1 or -1)) % #docked + 1
            FCF_SelectDockFrame(docked[at])
            ns.NameLog()
            ns.Sound("tick")
        end
    end
end
function ns.OpenChat(text) if ChatFrameUtil and ChatFrameUtil.OpenChat then ChatFrameUtil.OpenChat(text) else ChatFrame_OpenChat(text) end end

local CMD = {
    status = function() ns.ShowStatus() end,
    macros = function() ns.ShowMacros() end,
    config = function() ns.ShowConfig() end,
    map = function() ToggleWorldMap() end,
    chat = function() ns.OpenChat("") end,
    tell = function() local n = UnitName("target") if n then ns.OpenChat("/w " .. n .. " ") end end,
    inspect = function() InspectUnit("target") end,
    trade = function() InitiateTrade("target") end,
    invite = function() C_PartyInfo.InviteUnit(UnitName("target")) end,
    logout = function() Logout() end,
    nouse = function() ns.Sound("deny") end,
}
local CALM = { status = true, macros = true, config = true, map = true, inspect = true }
function ns.header:Cmd(name)
    if CALM[name] and InCombatLockdown() then
        ns.Sound("deny")
        return ns.Say("That has to wait until the fight is over.")
    end
    if CMD[name] then CMD[name]() end
end

local queued
local function later()
    if queued or not ns.ready then return end
    queued = true
    C_Timer.After(.4, function() 
        queued = false
        if ns.db.on and not ns.char.book then ns.PushBook() end
        if ns.db.on then ns.Learn() end
        ns.BuildMenus()
    end)
end
ns.On("BAG_UPDATE_DELAYED", later)
ns.On("SPELLS_CHANGED", later)
ns.On("UNIT_PET", later)
ns.On("UPDATE_SHAPESHIFT_FORMS", function() if ns.ready then ns.PushForms() end end)
end)
