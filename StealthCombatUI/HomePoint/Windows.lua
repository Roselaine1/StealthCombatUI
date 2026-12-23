-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- Windows used between fights: talking to NPCs, shops, quests, the macro editor, status and config.
local _, ns = ...

local list = ns.List("HomePointList", 420, 16)
ns.Root("list", list, "Lists and choices", "BOTTOMLEFT", "BOTTOMLEFT", 16, 262, ns.AboveChat, { fixed = true })
local talk = ns.Window("HomePointTalk", UIParent, 760, 150)
ns.Root("talk", talk, "NPC speech", "TOP", "TOP", 0, -92, nil, { fixed = true })
talk.scroll = CreateFrame("ScrollFrame", nil, talk)
talk.scroll:SetPoint("TOPLEFT", 12, -10)
talk.scroll:SetPoint("BOTTOMRIGHT", -12, 8)
talk.page = CreateFrame("Frame", nil, talk.scroll)
talk.page:SetSize(736, 10)
talk.scroll:SetScrollChild(talk.page)
talk.text = ns.Text(talk.page, 15)
talk.text:SetPoint("TOPLEFT")
talk.text:SetWidth(736)
talk.text:SetWordWrap(true)
talk.text:SetSpacing(2)
talk:Hide()

function ns.Speak(who, text)
    if not text or text == "" then return talk:Hide() end
    talk.text:SetText((who and who ~= "" and "|cffffe69e" .. who .. "|r : " or "") .. text)
    local h = talk.text:GetStringHeight()
    talk.page:SetHeight(h)
    talk:SetHeight(math.min(h, 150) + 20)
    talk.over = math.max(0, h - 150)
    talk.scroll:SetVerticalScroll(0)
    talk:Show()
    if talk.over > 0 then ns.Help(ns.win and ns.win.title or "", "L1 and R1 scroll the text.") end
end
local function read(by)
    local to = math.max(0, math.min(talk.over or 0, talk.scroll:GetVerticalScroll() + by))
    talk.scroll:SetVerticalScroll(to)
end

-- One window at a time: { title=, items=, at=, back=, key=, draw= }
function ns.OpenWin(win, quiet)
    if InCombatLockdown() then return false end
    if ns.win and ns.win ~= win and ns.win.hide then ns.win.hide() end
    ns.win = win
    win.at = math.max(1, math.min(win.at or 1, win.items and #win.items or 1))
    if ns.mode ~= "win" then ns.SetMode("win") end
    if not quiet then ns.Sound("open") end
    ns.DrawWin()
    return true
end
function ns.DrawWin()
    local w = ns.win
    if not w then return end
    if ns.compass then ns.compass:SetShown(ns.Has("compass") and not w.items) end
    if w.items then
        list:Set(w.title, #w.items > 0 and w.items or { { text = "Nothing here", dim = true } }, w.at)
        local it = w.items[w.at]
        ns.Help(w.title, it and it.tip or w.tip)
    else
        list:Hide()
        ns.Help(w.title, w.tip)
    end
    if w.draw then w.draw(w) end
end
function ns.CloseWin(fromEngine)
    ns.StopTyping()
    local w = ns.win
    ns.win = nil
    list:Hide()
    talk:Hide()
    if ns.compass then ns.compass:SetShown(ns.Has("compass")) end
    ns.Help(nil)
    if w and w.hide then w.hide() end
    if w and w.left then w.left() end
    if not fromEngine then ns.SetMode("field") end
end
local function back()
    if ns.StopTyping() then return ns.Sound("close") end
    local w = ns.win
    ns.Sound("close")
    if w.back then w.back() else ns.CloseWin() end
end
local function choose()
    local w = ns.win
    local it = w.items and w.items[w.at]
    if it and it.go then ns.Sound("ok") it.go(it) else ns.Sound("deny") end
end

function ns.header:WinKey(key)
    local w = ns.win
    if not w then return ns.SetMode("field") end
    if w.key and w.key(w, key) then return end
    if key == "NO" then return back() end
    if key == "L1" then return read(-80) elseif key == "R1" then return read(80) end
    if not w.items then return end
    local n = #w.items
    if key == "OK" then return choose() end
    local it = w.items[w.at]
    if (key == "LEFT" or key == "RIGHT") and it and it.turn then
        it.turn(key == "RIGHT" and 1 or -1)
        ns.Sound("tick")
        return ns.DrawWin()
    end
    if n == 0 then return end
    if key == "UP" then w.at = (w.at - 2) % n + 1
    elseif key == "DOWN" then w.at = w.at % n + 1
    elseif key == "LEFT" then w.at = math.max(1, w.at - 10)
    elseif key == "RIGHT" then w.at = math.min(n, w.at + 10)
    else return end
    ns.Sound("tick")
    ns.DrawWin()
end
list.click = function(i) if ns.win and ns.win.items then ns.win.at = i ns.DrawWin() choose() end end

---------------------------------------------------------------- typing (needs a keyboard)
local typer = ns.Window("HomePointTyper", UIParent, 460, 150)
function ns.StopTyping()        -- leaves without saving
    if not typer:IsShown() then return end
    typer.box:ClearFocus()
    typer:Hide()
    return true
end
typer:SetPoint("TOP", 0, -300)
typer:SetFrameStrata("DIALOG")
typer:Hide()
typer.label = ns.Text(typer, 14)
typer.label:SetPoint("TOPLEFT", 14, -12)
typer.label:SetTextColor(unpack(ns.GOLD))
local function ask(label, text, many, done)
    typer.label:SetText(label .. (many and "   (Escape when finished)" or "   (Enter to save)"))
    if typer.box then typer.box:Hide() end
    typer.boxes = typer.boxes or {}
    local box = typer.boxes[many and 2 or 1]
    if not box then
        box = CreateFrame("EditBox", nil, typer)
        box:SetPoint("TOPLEFT", 16, -38)
        box:SetPoint("BOTTOMRIGHT", -16, 14)
        box:SetFont(ns.Font("text"), 15, "")
        box:SetAutoFocus(false)
        box:SetMultiLine(many)
        typer.boxes[many and 2 or 1] = box
    end
    typer.box = box
    box:SetMaxLetters(many and 250 or 10)
    local function finish()
        local t = box:GetText()
        box:ClearFocus()
        typer:Hide()
        done(t)
    end
    box:SetScript("OnEscapePressed", finish)
    box:SetScript("OnEnterPressed", many and function(b) b:Insert("\n") end or finish)
    typer:SetScale(ns.Unit())
    typer:SetHeight(many and 170 or 84)
    box:SetText(text or "")
    box:Show()
    typer:Show()
    box:SetFocus()
end
ns.Ask = ask

---------------------------------------------------------------- macro editor
local ed = ns.Window("HomePointMacros", UIParent, 10 * 106 + 60, 84, "Macros")
ns.Root("macros", ed, "Macro editor", "TOPLEFT", "TOPLEFT", 16, -140, nil, { fixed = true })
ed:Hide()
ed.cells = { {}, {} }
for r = 1, 2 do
    local tag = ns.Text(ed, 15, "LEFT", "menu")
    tag:SetPoint("TOPLEFT", 12, -14 - (r - 1) * 36)
    ed.cells[r].tag = tag
    for c = 1, 10 do
        local b = ns.Pill(ed, 100, 28)
        b:SetPoint("TOPLEFT", 48 + (c - 1) * 106, -9 - (r - 1) * 36)
        b.text:SetFont(ns.Font("menu"), 14, "OUTLINE")
        ed.cells[r][c] = b
    end
end
ed.cursor = ns.Cursor(ed)
local at = { row = 1, col = 1, set = 1 }
local held
local SIDES = { "L", "R" }
local function row() return ns.Book().sets[at.set][SIDES[at.row]] end
local macroWin
local function saved() ns.PushBook() ns.Supplies() ns.OpenWin(macroWin, true) end
local function put(slot) row()[at.col] = slot saved() end
local TARGETS = { { nil, "Current target" }, { "st", "Choose who (party picker)" }, { "me", "Yourself" }, { "focus", "Your focus" }, { "tt", "Your target's target" } }
local function targetName(t) for _, x in ipairs(TARGETS) do if x[1] == t then return x[2] end end end

local slotMenu
local function pickFrom(title, items) ns.OpenWin({ title = title, items = items, back = slotMenu }) end
slotMenu = function()
    local s = row()[at.col]
    local items = {
        { text = "Choose a spell or ability", go = function()
            local t = {}
            for _, e in ipairs(ns.ReadSpells()) do
                t[#t + 1] = { text = e.name, icon = e.icon, right = e.line, go = function() put(ns.SpellSlot(e.name, e.help and e.magic and "st" or nil)) end }
            end
            pickFrom("Spells and abilities", t)
        end },
        { text = "Choose an item", go = function()
            local t = {}
            for _, b in ipairs(ns.ReadBags()) do
                if b.use or b.wear then
                    t[#t + 1] = { text = b.name, icon = b.icon, go = function() put({ name = ns.Short(b.name), k = "item", v = b.name, icon = b.icon }) end }
                end
            end
            pickFrom("Items", t)
        end },
        { text = "Write a macro", tip = "Same commands as WoW macros. Write <st> where the party picker's choice should go.", go = function()
            ask("Macro text", s and s.k == "macro" and s.v or s and ("/cast " .. s.v) or "/cast ", true, function(text)
                if text:gsub("%s", "") == "" then return ns.OpenWin(macroWin, true) end
                put({ name = s and s.name or "Macro", k = "macro", v = text, t = text:find("<st>") and "st" or nil })
            end)
        end },
    }
    if s then
        if s.k ~= "macro" then
            table.insert(items, { text = "Use on", right = targetName(s.t), go = function()
                local t = {}
                for _, x in ipairs(TARGETS) do t[#t + 1] = { text = x[2], go = function() s.t = x[1] saved() end } end
                pickFrom("Use on whom?", t)
            end })
        end
        table.insert(items, { text = "Rename", right = s.name, go = function()
            ask("Name, up to 10 letters", s.name, false, function(t) if t ~= "" then s.name = t end saved() end)
        end })
        table.insert(items, { text = "Move", tip = "Then pick another slot to trade places with.", go = function()
            held = { row = row(), col = at.col, name = s.name }
            ns.OpenWin(macroWin, true)
        end })
        table.insert(items, { text = "Make this the R1 button", tip = "R1 fires it at any time outside a menu, with nothing held.", go = function()
            ns.Book().panic = { name = s.name, k = s.k, v = s.v, t = s.t ~= "st" and s.t or nil }
            ns.Say("R1 is now " .. s.name .. ".")
            saved()
        end })
        table.insert(items, { text = "Clear", go = function() put(nil) end })
    end
    ns.OpenWin({ title = (at.row == 1 and "L2" or "R2") .. ",  slot " .. at.col, items = items, back = function() ns.OpenWin(macroWin, true) end })
end

macroWin = {
    title = "Macros",
    tip = "L1 and R1 change set.  Cross edits.  Circle leaves.",
    hide = function() ed:Hide() end,
    draw = function()
        local p = ns.Book().panic
        ns.Help("Set " .. at.set .. " of " .. ns.SETS, (held and "Moving " .. held.name .. ".  Pick where it goes." or macroWin.tip) .. "      R1: " .. (p and p.name or "empty"))
        for r = 1, 2 do
            ed.cells[r].tag:SetText(ns.Keys(r == 1 and "L2" or "R2", 26))
            for c = 1, 10 do
                local e = ns.Book().sets[at.set][SIDES[r]][c]
                local b, on = ed.cells[r][c], r == at.row and c == at.col
                b.text:SetText(e and e.name or "")
                b:Pick(on)
            end
        end
        ed.cursor:ClearAllPoints()
        ed.cursor:SetPoint("RIGHT", ed.cells[at.row][at.col], "LEFT", 6, 0)
        ed:Show()
    end,
    key = function(_, key)
        if key == "LEFT" then at.col = (at.col - 2) % 10 + 1
        elseif key == "RIGHT" then at.col = at.col % 10 + 1
        elseif key == "UP" or key == "DOWN" then at.row = 3 - at.row
        elseif key == "L1" then at.set = (at.set - 2) % ns.SETS + 1
        elseif key == "R1" then at.set = at.set % ns.SETS + 1
        elseif key == "OK" then
            ns.Sound("ok")
            if held then
                local a, b = held, row()
                a.row[a.col], b[at.col] = b[at.col], a.row[a.col]
                held = nil
                ns.PushBook()
                return true, ns.DrawWin()
            end
            slotMenu()
            return true
        elseif key == "NO" and held then held = nil
        else return false end
        ns.Sound("tick")
        ns.DrawWin()
        return true
    end,
}
for r = 1, 2 do
    for c = 1, 10 do
        ed.cells[r][c]:SetScript("OnClick", function()
            if ns.win == macroWin then at.row, at.col = r, c macroWin.key(macroWin, "OK") end
        end)
    end
end
function ns.ShowMacros() held = nil ns.OpenWin(macroWin) end

---------------------------------------------------------------- status
function ns.ShowStatus()
    local items = {}
    local function add(a, b) items[#items + 1] = { text = a, right = b and tostring(b) or nil } end
    add(UnitName("player") .. ",  " .. (UnitClass("player")), "Lv." .. UnitLevel("player"))
    pcall(function()
        for i, n in ipairs({ "Strength", "Agility", "Stamina", "Intellect", "Spirit" }) do
            local _, v = UnitStat("player", i)
            if v and not (issecretvalue and issecretvalue(v)) then add(n, v) end
        end
    end)
    add("Gold", C_CurrencyInfo.GetCoinTextureString(GetMoney()))
    if UnitXPMax("player") > 0 then add("To next level", UnitXPMax("player") - UnitXP("player")) end
    for slot, n in pairs({ [16] = "Main hand", [17] = "Off hand" }) do
        local id = GetInventoryItemID("player", slot)
        if id then add(n, C_Item.GetItemNameByID(id)) end
    end
    ns.OpenWin({ title = "Status", items = items })
end

---------------------------------------------------------------- NPCs
local ghosts = {}
local function ghost(f)      -- Blizzard's window has to stay open underneath, so it's only made invisible
    if f and not ghosts[f] then ghosts[f] = true f:SetAlpha(0) end
end
local function unghost()
    for f in pairs(ghosts) do f:SetAlpha(1) end
    wipe(ghosts)
end
local npcOpen
local function npcWin(kind, win)
    npcOpen = kind
    win.left = function() npcOpen = nil unghost() if win.leave then win.leave() end end
    ns.OpenWin(win)
end
local function ready() return ns.Up() and ns.db.npc and not InCombatLockdown() end
local function npcGone(kind)
    if npcOpen == kind and ns.win then
        ns.win.leave = nil
        ns.CloseWin()
    end
end
local function swapTo() if ns.win then ns.win.left = nil end end    -- moving between pages of one conversation

ns.On("GOSSIP_SHOW", function()
    if not ready() then return end
    local G, items = C_GossipInfo, {}
    for _, q in ipairs(G.GetActiveQuests()) do
        items[#items + 1] = { text = q.title, right = q.isComplete and "Complete" or "In progress", dim = not q.isComplete, go = function() G.SelectActiveQuest(q.questID) end }
    end
    for _, q in ipairs(G.GetAvailableQuests()) do
        items[#items + 1] = { text = q.title, right = "New quest", go = function() G.SelectAvailableQuest(q.questID) end }
    end
    local opts = G.GetOptions()
    table.sort(opts, function(a, b) return (a.orderIndex or 0) < (b.orderIndex or 0) end)
    for _, o in ipairs(opts) do
        items[#items + 1] = { text = o.name, icon = o.overrideIconID or o.icon, go = function() G.SelectOption(o.gossipOptionID) end }
    end
    items[#items + 1] = { text = "Leave", go = function() ns.CloseWin() end }
    ghost(GossipFrame)
    swapTo()
    npcWin("gossip", { title = "Choose", items = items, leave = function() G.CloseGossip() end })
    ns.Speak(UnitName("npc"), G.GetText())
end)
ns.On("GOSSIP_CLOSED", function() npcGone("gossip") end)

local function quest(title, text, items, scene)
    ghost(QuestFrame)
    swapTo()
    local speaker = UnitName("npc") or UnitName("questnpc")
    local function menu()
        swapTo()
        npcWin("quest", { title = title, items = items, leave = function() CloseQuest() end })
        ns.Speak(speaker, text)
    end
    local kind = scene and ns.SceneWanted(scene)
    if not kind then return menu() end
    npcWin("quest", ns.Scene(title, speaker, scene, kind, menu))
    if ns.win then ns.win.leave = function() CloseQuest() end end
end
local function rewards()
    local t = {}
    for _, kind in ipairs({ "choice", "reward" }) do
        local n = kind == "choice" and GetNumQuestChoices() or GetNumQuestRewards()
        for i = 1, n do
            local name, icon, count = GetQuestItemInfo(kind, i)
            t[#t + 1] = { text = name or "?", icon = icon, right = count and count > 1 and tostring(count) or (kind == "choice" and "Pick one" or nil), kind = kind, index = i }
        end
    end
    local money = GetRewardMoney()
    if money > 0 then t[#t + 1] = { text = "Money", right = C_CurrencyInfo.GetCoinTextureString(money), kind = "money" } end
    return t
end
ns.On("QUEST_GREETING", function()
    if not ready() then return end
    local items = {}
    for i = 1, GetNumActiveQuests() do items[#items + 1] = { text = (GetActiveTitle(i)), right = "In progress", go = function() SelectActiveQuest(i) end } end
    for i = 1, GetNumAvailableQuests() do items[#items + 1] = { text = (GetAvailableTitle(i)), right = "New quest", go = function() SelectAvailableQuest(i) end } end
    items[#items + 1] = { text = "Leave", go = function() ns.CloseWin() end }
    quest("Quests", GetGreetingText(), items)
end)
ns.On("QUEST_DETAIL", function()
    if not ready() then return end
    local items = { { text = "Accept", go = function() AcceptQuest() end }, { text = "Decline", go = function() ns.CloseWin() end } }
    for _, r in ipairs(rewards()) do r.dim = true items[#items + 1] = r end
    quest(GetTitleText(), GetQuestText() .. "\n\n" .. GetObjectiveText(), items, GetQuestText())
end)
ns.On("QUEST_PROGRESS", function()
    if not ready() then return end
    local items = {}
    if IsQuestCompletable() then items[1] = { text = "Continue", go = function() CompleteQuest() end } end
    for i = 1, GetNumQuestItems() do
        local name, icon, count = GetQuestItemInfo("required", i)
        items[#items + 1] = { text = name or "?", icon = icon, right = tostring(count or 1) .. " needed", dim = true }
    end
    items[#items + 1] = { text = "Leave", go = function() ns.CloseWin() end }
    quest(GetTitleText(), GetProgressText(), items)
end)
ns.On("QUEST_COMPLETE", function()
    if not ready() then return end
    local items, gifts = {}, rewards()
    if GetNumQuestChoices() > 1 then
        for _, r in ipairs(gifts) do
            if r.kind == "choice" then r.go = function() GetQuestReward(r.index) end else r.dim = true end
            items[#items + 1] = r
        end
    else
        items[1] = { text = "Finish quest", go = function() GetQuestReward(GetNumQuestChoices()) end }
        for _, r in ipairs(gifts) do r.dim = true items[#items + 1] = r end
    end
    items[#items + 1] = { text = "Not yet", go = function() ns.CloseWin() end }
    quest(GetTitleText(), GetRewardText(), items, GetRewardText())
end)
ns.On("QUEST_FINISHED", function() npcGone("quest") end)

local coin = function(n) return C_CurrencyInfo.GetCoinTextureString(n) end
local shop, shopRoot
local function buyList()
    local t = {}
    for i = 1, GetMerchantNumItems() do
        local m = C_MerchantFrame.GetItemInfo(i)
        if m and m.name then
            local left = m.numAvailable
            t[#t + 1] = { text = m.name .. (m.stackCount > 1 and " x" .. m.stackCount or "") .. (left >= 0 and "  (" .. left .. " left)" or ""),
                icon = m.texture, right = m.hasExtendedCost and "Special" or coin(m.price), dim = not m.isPurchasable or left == 0,
                tip = m.hasExtendedCost and "Costs something besides money. Use the Pointer to buy it." or "Cross buys one",
                go = function() if m.hasExtendedCost then ns.Sound("deny") else BuyMerchantItem(i) end end }
        end
    end
    return t
end
local function sellList()
    local t = {}
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local it = C_Container.GetContainerItemInfo(bag, slot)
            if it and not it.hasNoValue then
                local price = select(11, C_Item.GetItemInfo(it.itemID)) or 0
                t[#t + 1] = { text = C_Item.GetItemNameByID(it.itemID) or it.itemName or "?", icon = it.iconFileID, right = coin(price * it.stackCount),
                    tip = "Cross sells the whole stack", go = function() C_Container.UseContainerItem(bag, slot) end }
            end
        end
    end
    return t
end
local function page(kind, title, fill)
    local w = { title = title, items = fill(), fill = fill, back = shopRoot }
    shop = w
    npcWin("shop", w)
    w.leave = CloseMerchant
end
shopRoot = function()
    swapTo()
    shop = nil
    local items = {
        { text = "Buy", go = function() swapTo() page("buy", "Buy", buyList) end },
        { text = "Sell", go = function() swapTo() page("sell", "Sell", sellList) end },
    }
    if CanMerchantRepair() then
        local cost, can = GetRepairAllCost()
        items[#items + 1] = { text = "Repair everything", right = cost > 0 and coin(cost) or "Nothing to repair", dim = not can or cost == 0,
            go = function() if can and cost > 0 then RepairAllItems() C_Timer.After(.3, function() if npcOpen == "shop" and not shop then shopRoot() end end) end end }
    end
    items[#items + 1] = { text = "Leave", go = function() ns.CloseWin() end }
    npcWin("shop", { title = "Shop", items = items, leave = CloseMerchant })
end
ns.On("MERCHANT_SHOW", function()
    if not ready() then return end
    ghost(MerchantFrame)
    shopRoot()
end)
ns.On("MERCHANT_CLOSED", function() npcGone("shop") end)
local function restock()
    if npcOpen == "shop" and shop and ns.win == shop then
        shop.items = shop.fill()
        shop.at = math.max(1, math.min(shop.at, #shop.items))
        ns.DrawWin()
    end
end
ns.On("MERCHANT_UPDATE", restock)
ns.On("BAG_UPDATE_DELAYED", restock)
end)
