-- StealthCombatUI — Training tab
-- A tab of its own in the spellbook, after the game's school tabs: every spell your class
-- learns, level by level, as WoW: Forever's trainers teach it. What you can train now is at the
-- top, with its price; what's left comes level by level after it; what you already know is
-- hidden (a box shows it again). The arrows at the top show any other class.
--
-- Where the list comes from: TrainingData.lua (read from the Forever client, see
-- tools/training/make_training_data.py). Each visit to your class trainer reads the trainer's
-- own list too, which wins: real levels, real prices (reputation discount included), and any
-- spell the list didn't know.
--
-- The tab and its page are this addon's own frames laid over the book: nothing of the game's
-- spellbook is changed, so casting from the book is never affected. Clicking any of the game's
-- tabs (or searching) closes the page.

local _, ns = ...
ns.Define("Training", function() -- runs only while this module is on (see Core.lua, MODULES)

local T = {}
ns.Training = T

local ROW_H = 44
local ICONS = "Interface\\Icons\\"
local TAB_ICON = ICONS .. "INV_Misc_Book_11"
local INK = { 0.20, 0.12, 0.05 }      -- the book's own dark ink
local FADED = { 0.45, 0.36, 0.24 }    -- spells further off
local GOLD = { 0.55, 0.36, 0.0 }      -- train now
local LEARNED = { 0.10, 0.38, 0.10 }
local TALENT = { 0.40, 0.18, 0.50 }
local CLASS_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local RACE_NAMES = { NightElf = "Night Elf", Scourge = "Undead" }

local function DB() return ns.db.training end

-- === WHAT YOU KNOW ==============================================================
-- The highest rank of every spell in your spellbook (0 for a spell without ranks).

function T.KnownRanks()
    local known = {}
    local sb = C_SpellBook
    if not (sb and sb.GetNumSpellBookSkillLines and sb.GetSpellBookSkillLineInfo and sb.GetSpellBookItemName) then return known end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    local future = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
    for line = 1, sb.GetNumSpellBookSkillLines() or 0 do
        local info = sb.GetSpellBookSkillLineInfo(line)
        if info and info.itemIndexOffset and info.numSpellBookItems then
            for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                local item = sb.GetSpellBookItemInfo and sb.GetSpellBookItemInfo(slot, bank)
                if not (item and future and item.itemType == future) then
                    local name, sub = sb.GetSpellBookItemName(slot, bank)
                    if type(name) == "string" and not ns.Hidden.Is(name) then
                        local rank = tonumber(type(sub) == "string" and sub:match("(%d+)") or nil) or 0
                        if (known[name] or -1) < rank then known[name] = rank end
                    end
                end
            end
        end
    end
    return known
end

-- === THE LIST =====================================================================
-- Every spell of a class with each rank's level, corrected by what its trainer listed.

function T.Spells(class)
    local data = ns.TRAINING_DATA and ns.TRAINING_DATA[class]
    local seen = DB().trainer[class] or {}
    local list, byName = {}, {}
    for _, s in ipairs(data or {}) do
        local spell = { name = s[1], school = data.schools[s[2]], icon = ICONS .. s[3], first = s[4],
            ranks = {}, new = s.new, changed = s.changed, only = s.only, talent = s.talent, unsure = s.unsure }
        for i, level in ipairs(s[5]) do
            local rank = s[4] == 0 and 0 or s[4] + i - 1
            spell.ranks[#spell.ranks + 1] = { rank = rank, level = level }
        end
        list[#list + 1] = spell
        byName[spell.name] = spell
    end
    -- the trainer's own list wins
    for name, info in pairs(seen) do
        local spell = byName[name]
        if not spell then
            spell = { name = name, school = "", icon = info.icon or TAB_ICON, ranks = {} }
            list[#list + 1] = spell
            byName[name] = spell
        end
        spell.unsure = nil
        for rank, r in pairs(info.ranks or {}) do
            local found
            for _, have in ipairs(spell.ranks) do if have.rank == rank then found = have end end
            if not found then
                found = { rank = rank }
                table.insert(spell.ranks, found)
            end
            found.level, found.cost = r.l or found.level, r.c
        end
        table.sort(spell.ranks, function(a, b) return a.rank < b.rank end)
    end
    return list
end

-- Whether a spell is for this character's faction and race.
local function ForMe(spell)
    if not spell.only then return true end
    local faction = UnitFactionGroup("player")
    local _, raceToken = UnitRace("player")
    local race = RACE_NAMES[raceToken or ""] or raceToken
    for _, who in ipairs(spell.only) do
        if who == faction or who == race then return true end
    end
    return false
end

-- The rows for a class: one per rank, each with its level and where you stand with it.
-- status: "known", "now" (you can train it), "talent" (its first rank is a talent), "later".
function T.Rows(class)
    local mine = class == ns.CLASS
    local level = UnitLevel("player") or 1
    local known = mine and T.KnownRanks() or {}
    local rows = {}
    for _, spell in ipairs(T.Spells(class)) do
        if not spell.unsure and (not mine or ForMe(spell)) then
            local have = known[spell.name]
            local function Add(rank, lvl, cost, fromTalent)
                local status
                if mine then
                    if have and have >= rank then status = "known"
                    elseif fromTalent then status = "talent"
                    elseif spell.talent and not have then status = "needsTalent"
                    elseif lvl <= level then status = "now"
                    else status = "later" end
                end
                rows[#rows + 1] = { spell = spell, rank = rank, level = lvl, cost = cost, status = status }
            end
            if spell.talent then Add(1, spell.talent, nil, true) end
            for _, r in ipairs(spell.ranks) do
                if r.level then Add(r.rank, r.level, r.cost) end
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        if a.spell.name ~= b.spell.name then return a.spell.name < b.spell.name end
        return a.rank < b.rank
    end)
    return rows
end

-- What the page shows: a heading per level (or "Train now"), then its spells.
function T.Lines(class)
    local mine = class == ns.CLASS
    local showKnown = DB().showKnown
    local lines, now, nowCost, nowUnpriced = {}, {}, 0, false
    local lastLevel
    for _, row in ipairs(T.Rows(class)) do
        if row.status == "now" then
            now[#now + 1] = row
            if row.cost then nowCost = nowCost + row.cost else nowUnpriced = true end
        elseif row.status ~= "known" or showKnown or not mine then
            if row.level ~= lastLevel then
                lines[#lines + 1] = { header = "Level " .. row.level, level = row.level }
                lastLevel = row.level
            end
            lines[#lines + 1] = row
        end
    end
    if #now > 0 then
        local head = { { header = "Train now", now = true } }
        for _, row in ipairs(now) do head[#head + 1] = row end
        for i = #head, 1, -1 do table.insert(lines, 1, head[i]) end
    end
    return lines, #now, nowCost, nowUnpriced
end

-- === THE TRAINER'S OWN LIST ======================================================
-- Each visit reads every spell the trainer lists, with its rank, level and price.

local function ReadTrainer()
    if not (GetNumTrainerServices and GetTrainerServiceInfo) then return end
    if IsTradeskillTrainer and IsTradeskillTrainer() then return end
    if C_Trainer and C_Trainer.GetTrainerType and Enum and Enum.TrainerType then
        local kind = C_Trainer.GetTrainerType()
        if kind == Enum.TrainerType.Pet or kind == Enum.TrainerType.Tradeskills then return end
    end
    local class = ns.CLASS
    local data = ns.TRAINING_DATA and ns.TRAINING_DATA[class]
    if not data then return end
    local names = {}
    for _, s in ipairs(data) do names[s[1]] = true end
    local found, isMine = {}, false
    for i = 1, GetNumTrainerServices() or 0 do
        local name, _, icon, level, sub = GetTrainerServiceInfo(i)
        if type(name) == "string" and name ~= "" and not ns.Hidden.Is(name) then
            local rank = tonumber(type(sub) == "string" and sub:match("(%d+)") or nil) or 0
            local cost = GetTrainerServiceCost and GetTrainerServiceCost(i)
            found[#found + 1] = { name = name, rank = rank, icon = icon, level = level, cost = cost }
            if names[name] then isMine = true end
        end
    end
    if not isMine then return end -- a weapon master or someone else's trainer
    local seen = DB().trainer[class] or {}
    DB().trainer[class] = seen
    for _, f in ipairs(found) do
        local info = seen[f.name] or { ranks = {} }
        seen[f.name] = info
        info.icon = type(f.icon) == "number" and f.icon or (type(f.icon) == "string" and f.icon) or info.icon
        info.ranks[f.rank] = { l = tonumber(f.level) or nil, c = tonumber(f.cost) or nil }
    end
    if T.Refresh then T.Refresh() end
end
ns.On("TRAINER_SHOW", ReadTrainer)
ns.On("TRAINER_UPDATE", ReadTrainer)

-- === THE PAGE ======================================================================

local book, panel, tab, catcher
local views, pager = {}, {}
local viewClass
local page = 1
local open = false

local function Color(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end

local function Money(copper)
    if not copper then return nil end
    if GetCoinTextureString then return GetCoinTextureString(copper) end
    return tostring(copper) .. "c"
end

local function ClassName(class)
    return (LOCALIZED_CLASS_NAMES_FEMALE and LOCALIZED_CLASS_NAMES_FEMALE[class])
        or (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class])
        or (class:sub(1, 1) .. class:sub(2):lower())
end

local STATUS = {
    known = { "Learned", LEARNED },
    now = { "Train now", GOLD },
    talent = { "From a talent", TALENT },
    needsTalent = { "Needs the talent", TALENT },
}

local function ShowTooltip(row)
    local line = row.line
    if not (line and line.spell) then return end
    local s = line.spell
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetText(s.name, 1, 1, 1)
    if line.rank > 0 then GameTooltip:AddLine("Rank " .. line.rank, 0.8, 0.8, 0.8) end
    if s.school and s.school ~= "" then GameTooltip:AddLine(s.school, 0.8, 0.8, 0.8) end
    GameTooltip:AddLine(line.status == "talent" and ("Take the talent from level " .. line.level)
        or ("Trained at level " .. line.level), 1, 0.82, 0)
    if line.cost then GameTooltip:AddLine("Price: " .. Money(line.cost), 1, 1, 1) end
    if line.status == "needsTalent" then GameTooltip:AddLine("The trainer sells this rank once you have the talent.", 0.8, 0.6, 1, true) end
    if s.only then GameTooltip:AddLine("Only for: " .. table.concat(s.only, ", "), 0.8, 0.8, 0.8, true) end
    if s.new then GameTooltip:AddLine("New in WoW: Forever", 0.4, 0.8, 1)
    elseif s.changed then GameTooltip:AddLine("Changed in WoW: Forever", 0.4, 0.8, 1) end
    if not line.cost and line.status ~= "known" and viewClass == ns.CLASS then
        GameTooltip:AddLine("The price shows once you've visited your trainer.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:Show()
end

local function MakeRow(view)
    local r = CreateFrame("Button", nil, view)
    r:SetHeight(ROW_H)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(36, 36)
    r.icon:SetPoint("LEFT", 6, 0)
    r.border = r:CreateTexture(nil, "BORDER")
    r.border:SetPoint("TOPLEFT", r.icon, -2, 2)
    r.border:SetPoint("BOTTOMRIGHT", r.icon, 2, -2)
    r.border:SetColorTexture(0.25, 0.15, 0.06, 0.9)
    r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -1)
    r.name:SetPoint("RIGHT", r, "RIGHT", -120, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetShadowOffset(0, 0)
    r.sub = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
    r.sub:SetPoint("RIGHT", r, "RIGHT", -120, 0)
    r.sub:SetJustifyH("LEFT")
    r.sub:SetShadowOffset(0, 0)
    r.status = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    r.status:SetPoint("TOPRIGHT", -4, -6)
    r.status:SetJustifyH("RIGHT")
    r.status:SetShadowOffset(0, 0)
    r.cost = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    r.cost:SetPoint("TOPRIGHT", r.status, "BOTTOMRIGHT", 0, -3)
    r.cost:SetJustifyH("RIGHT")
    r.cost:SetShadowOffset(0, 0)
    r.header = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    r.header:SetPoint("BOTTOMLEFT", 4, 8)
    r.header:SetShadowOffset(0, 0)
    r.rule = r:CreateTexture(nil, "ARTWORK")
    r.rule:SetHeight(2)
    r.rule:SetPoint("BOTTOMLEFT", 2, 4)
    r.rule:SetPoint("BOTTOMRIGHT", -2, 4)
    r.rule:SetColorTexture(0.45, 0.25, 0.10, 0.6)
    r:SetScript("OnEnter", ShowTooltip)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

local function FillRow(r, line)
    r.line = line
    local isHeader = line.header ~= nil
    r.header:SetShown(isHeader)
    r.rule:SetShown(isHeader)
    for _, part in ipairs({ r.icon, r.border, r.name, r.sub, r.status, r.cost }) do part:SetShown(not isHeader) end
    if isHeader then
        r.header:SetText(line.header)
        Color(r.header, line.now and GOLD or INK)
        return
    end
    local s = line.spell
    r.icon:SetTexture(s.icon)
    local later = line.status == "later" or line.status == "needsTalent"
    r.icon:SetDesaturated(later)
    r.icon:SetAlpha(later and 0.75 or 1)
    r.name:SetText(s.name)
    Color(r.name, later and FADED or INK)
    local sub = {}
    if line.rank > 0 then sub[#sub + 1] = "Rank " .. line.rank end
    if s.school and s.school ~= "" then sub[#sub + 1] = s.school end
    if s.new then sub[#sub + 1] = "New" end
    r.sub:SetText(table.concat(sub, " · "))
    Color(r.sub, FADED)
    local st = STATUS[line.status]
    if st then
        r.status:SetText(st[1])
        Color(r.status, st[2])
    elseif line.status == "later" then
        r.status:SetText("Level " .. line.level)
        Color(r.status, FADED)
    else
        r.status:SetText("Level " .. line.level)
        Color(r.status, INK)
    end
    r.cost:SetText(line.status ~= "known" and Money(line.cost) or "")
    Color(r.cost, INK)
end

local function RowsPerView()
    local h = views[1] and views[1]:GetHeight() or 0
    if not h or h <= 0 then h = 520 end
    return math.max(4, math.floor((h - 100) / ROW_H))
end

function T.Refresh()
    if not (panel and open) then return end
    local class = viewClass or ns.CLASS
    local lines, nowCount, nowCost, nowUnpriced = T.Lines(class)
    local mine = class == ns.CLASS
    local twoPages = not book.isMinimized
    views[2]:SetShown(twoPages)
    panel.bgLeft:SetShown(twoPages)
    panel.bgRight:SetShown(twoPages)
    panel.bgHalved:SetShown(not twoPages)

    -- the heading: which class, and what's waiting at the trainer
    panel.title:SetText("Training")
    panel.className:SetText(ClassName(class))
    if mine then
        if nowCount > 0 then
            local price = nowCost > 0 and Money(nowCost) or nil
            panel.summary:SetText(("%d to train now%s%s"):format(nowCount, price and (" · " .. price) or "",
                nowUnpriced and (price and " + more" or " (prices once you visit your trainer)") or ""))
        else
            local nextLevel
            for _, l in ipairs(lines) do if l.level and not l.now then nextLevel = l.level break end end
            panel.summary:SetText(nextLevel and ("Nothing to train now · next at level " .. nextLevel) or "You know everything your trainer teaches")
        end
    else
        panel.summary:SetText("Every spell a " .. ClassName(class) .. " learns, by level")
    end
    panel.showKnown:SetShown(mine)
    panel.showKnown:SetChecked(DB().showKnown and true or false)

    -- the pages: the first view leaves room for the heading
    local perView = RowsPerView()
    local firstView = perView - 2
    -- page 1 holds firstView (+ perView on the right); later pages hold perView per view
    local slots = {}
    local idx = 1
    local p = 1
    while idx <= #lines or p == 1 do
        slots[p] = {}
        for v = 1, twoPages and 2 or 1 do
            local cap = (p == 1 and v == 1) and firstView or perView
            slots[p][v] = { from = idx, to = math.min(#lines, idx + cap - 1) }
            idx = idx + cap
        end
        if idx > #lines then break end
        p = p + 1
    end
    local pages = #slots
    page = math.min(math.max(1, page), pages)
    for v = 1, 2 do
        local view = views[v]
        view.rows = view.rows or {}
        local slot = slots[page][v]
        local top = (page == 1 and v == 1) and -100 or 0
        local n = 0
        if slot and view:IsShown() then
            for i = slot.from, slot.to do
                n = n + 1
                local r = view.rows[n] or MakeRow(view)
                view.rows[n] = r
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, top - (n - 1) * ROW_H)
                r:SetPoint("RIGHT", view, "RIGHT", 0, 0)
                FillRow(r, lines[i])
                r:Show()
            end
        end
        for i = n + 1, #view.rows do view.rows[i]:Hide() end
    end
    pager.text:SetText(("Page %d/%d"):format(page, pages))
    pager.prev:SetEnabled(page > 1)
    pager.next:SetEnabled(page < pages)
    panel.pages = pages
    panel.empty:SetShown(#lines == 0)
end

-- The game's selected tab looks selected while this page is open; dim it, and cover it with a
-- button so clicking it (it's disabled while selected) closes this page.
local function GameTabs()
    local sys = book and book.CategoryTabSystem
    return sys, sys and sys.tabs and sys.selectedTabID and sys.tabs[sys.selectedTabID]
end

local function TabLook(selected)
    tab.bg:SetShown(not selected)
    tab.active:SetShown(selected)
    tab.glow:SetShown(selected)
end

function T.Open()
    if not panel then return end
    open = true
    viewClass = viewClass or ns.CLASS
    page = 1
    panel:Show()
    TabLook(true)
    local _, cur = GameTabs()
    if cur then
        if cur.SquareBackgroundActive then cur.SquareBackgroundActive:Hide() end
        if cur.SquareBackgroundActiveGlow then cur.SquareBackgroundActiveGlow:Hide() end
        if cur.SquareBackground then cur.SquareBackground:Show() end
        catcher:ClearAllPoints()
        catcher:SetAllPoints(cur)
        catcher:Show()
    end
    T.Refresh()
end

function T.Close()
    if not open then return end
    open = false
    panel:Hide()
    TabLook(false)
    catcher:Hide()
    local _, cur = GameTabs()
    if cur and cur.isSelected then
        if cur.SquareBackgroundActive then cur.SquareBackgroundActive:Show() end
        if cur.SquareBackgroundActiveGlow then cur.SquareBackgroundActiveGlow:Show() end
        if cur.SquareBackground then cur.SquareBackground:Hide() end
    end
end

function T.IsOpen() return open end

local function SmallButton(parent, text, w)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 28, 24)
    b:SetText(text)
    return b
end

local function Build()
    local spells = PlayerSpellsFrame and PlayerSpellsFrame.SpellBookFrame
    if not spells or panel or not spells.CategoryTabSystem or not spells.PagedSpellsFrame then return end
    book = spells
    local paged = book.PagedSpellsFrame

    -- the page, laid over the game's spell pages (its own copy of the book's paper on top)
    panel = CreateFrame("Frame", "SCUI_TrainingPage", book)
    panel:SetAllPoints(paged)
    panel:SetFrameLevel(paged:GetFrameLevel() + 40)
    panel:EnableMouse(true)
    panel:SetClipsChildren(true)
    panel:Hide()
    local paper = CreateFrame("Frame", nil, panel)
    paper:SetAllPoints(book)
    paper:SetFrameLevel(panel:GetFrameLevel())
    panel.bgLeft = paper:CreateTexture(nil, "BACKGROUND")
    panel.bgLeft:SetAtlas("spellbook-Page-Left-C60")
    panel.bgLeft:SetPoint("TOPLEFT")
    panel.bgLeft:SetPoint("BOTTOMRIGHT", book, "BOTTOM")
    panel.bgRight = paper:CreateTexture(nil, "BACKGROUND")
    panel.bgRight:SetAtlas("spellbook-Page-Right-C60")
    panel.bgRight:SetPoint("TOPLEFT", book, "TOP")
    panel.bgRight:SetPoint("BOTTOMRIGHT")
    panel.bgHalved = paper:CreateTexture(nil, "BACKGROUND")
    panel.bgHalved:SetAtlas("spellbook-Page-Right-C60")
    panel.bgHalved:SetAllPoints(book)

    -- two pages, where the game's own two pages are
    views[1] = CreateFrame("Frame", nil, panel)
    views[1]:SetSize(448, 520)
    views[1]:SetPoint("TOPLEFT", 85, -45)
    views[2] = CreateFrame("Frame", nil, panel)
    views[2]:SetSize(448, 520)
    views[2]:SetPoint("TOPRIGHT", -50, -45)
    for _, v in ipairs(views) do v:SetFrameLevel(panel:GetFrameLevel() + 2) end

    local head = views[1]
    panel.title = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
    panel.title:SetPoint("TOPLEFT", 4, -14)
    panel.title:SetShadowOffset(0, 0)
    Color(panel.title, INK)
    panel.summary = head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    panel.summary:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -10)
    panel.summary:SetPoint("RIGHT", head, "RIGHT", -4, 0)
    panel.summary:SetJustifyH("LEFT")
    panel.summary:SetShadowOffset(0, 0)
    Color(panel.summary, INK)
    local rule = head:CreateTexture(nil, "ARTWORK")
    rule:SetHeight(2)
    rule:SetPoint("TOPLEFT", 0, -88)
    rule:SetPoint("TOPRIGHT", 0, -88)
    rule:SetColorTexture(0.45, 0.25, 0.10, 0.7)

    -- which class: arrows either side of its name
    panel.nextClass = SmallButton(head, ">")
    panel.nextClass:SetPoint("TOPRIGHT", -2, -16)
    panel.className = head:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    panel.className:SetPoint("RIGHT", panel.nextClass, "LEFT", -8, 0)
    panel.className:SetShadowOffset(0, 0)
    Color(panel.className, INK)
    panel.prevClass = SmallButton(head, "<")
    panel.prevClass:SetPoint("RIGHT", panel.className, "LEFT", -8, 0)
    local function Step(dir)
        local at = 1
        for i, c in ipairs(CLASS_ORDER) do if c == (viewClass or ns.CLASS) then at = i end end
        viewClass = CLASS_ORDER[(at - 1 + dir) % #CLASS_ORDER + 1]
        page = 1
        T.Refresh()
    end
    panel.prevClass:SetScript("OnClick", function() Step(-1) end)
    panel.nextClass:SetScript("OnClick", function() Step(1) end)

    -- show what you already know
    panel.showKnown = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
    panel.showKnown:SetSize(26, 26)
    panel.showKnown:SetPoint("BOTTOMLEFT", 80, 22)
    panel.showKnown.label = panel.showKnown:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    panel.showKnown.label:SetPoint("LEFT", panel.showKnown, "RIGHT", 2, 0)
    panel.showKnown.label:SetText("Show what I know")
    panel.showKnown.label:SetShadowOffset(0, 0)
    Color(panel.showKnown.label, INK)
    panel.showKnown:SetScript("OnClick", function(self)
        DB().showKnown = self:GetChecked() and true or false
        page = 1
        T.Refresh()
    end)

    panel.empty = views[1]:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    panel.empty:SetPoint("TOPLEFT", 4, -110)
    panel.empty:SetText("Nothing left to learn.")
    panel.empty:SetShadowOffset(0, 0)
    Color(panel.empty, FADED)

    -- paging, like the book's own
    pager.next = SmallButton(panel, ">")
    pager.next:SetPoint("BOTTOMRIGHT", -60, 22)
    pager.prev = SmallButton(panel, "<")
    pager.prev:SetPoint("RIGHT", pager.next, "LEFT", -6, 0)
    pager.text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    pager.text:SetPoint("RIGHT", pager.prev, "LEFT", -10, 0)
    pager.text:SetShadowOffset(0, 0)
    Color(pager.text, INK)
    pager.prev:SetScript("OnClick", function() page = page - 1; T.Refresh() end)
    pager.next:SetScript("OnClick", function() page = page + 1; T.Refresh() end)
    panel:EnableMouseWheel(true)
    panel:SetScript("OnMouseWheel", function(_, delta)
        local to = math.min(math.max(1, page - delta), panel.pages or 1)
        if to ~= page then page = to; T.Refresh() end
    end)

    -- the tab, after the game's school tabs, drawn like them
    tab = CreateFrame("Button", "SCUI_TrainingTab", book)
    local sys = book.CategoryTabSystem
    local first = sys.tabs and sys.tabs[1]
    local w, h = 44, 46
    if first and first.GetSize then
        local fw, fh = first:GetSize()
        if (tonumber(fw) or 0) > 0 then w = fw end
        if (tonumber(fh) or 0) > 0 then h = fh end
    end
    tab:SetSize(w, h)
    tab:SetPoint("BOTTOMLEFT", sys, "BOTTOMRIGHT", 0, 0)
    tab:SetFrameLevel(sys:GetFrameLevel() + 5)
    tab.icon = tab:CreateTexture(nil, "ARTWORK")
    tab.icon:SetSize(36, 35)
    tab.icon:SetPoint("BOTTOM")
    tab.icon:SetTexture(TAB_ICON)
    if tab.CreateMaskTexture then
        local mask = tab:CreateMaskTexture()
        mask:SetAtlas("SquareMask")
        mask:SetPoint("TOPLEFT", tab.icon, 0, -2)
        mask:SetPoint("BOTTOMRIGHT", tab.icon, -2, 0)
        tab.icon:AddMaskTexture(mask)
    end
    tab.bg = tab:CreateTexture(nil, "ARTWORK", nil, 1)
    tab.bg:SetAtlas("spellbook-Tab-Frame-C60", true)
    tab.bg:SetPoint("BOTTOM", 0, 1)
    tab.active = tab:CreateTexture(nil, "ARTWORK", nil, 1)
    tab.active:SetAtlas("spellbook-Tab-Frame-Glow-C60", true)
    tab.active:SetPoint("BOTTOM", 0, 1)
    tab.glow = tab:CreateTexture(nil, "ARTWORK", nil, 1)
    tab.glow:SetAtlas("spellbook-Tab-Frame-glow-gradient-C60", true)
    tab.glow:SetPoint("BOTTOM")
    tab:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    TabLook(false)
    tab:SetScript("OnClick", function()
        if open then return end
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_SPELLBOOK_OPEN then PlaySound(SOUNDKIT.IG_SPELLBOOK_OPEN) end
        T.Open()
    end)
    tab:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Training")
        GameTooltip:AddLine("Every spell you learn, and at which level.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    tab:SetScript("OnLeave", function() GameTooltip:Hide() end)

    catcher = CreateFrame("Button", nil, book)
    catcher:SetFrameLevel(sys:GetFrameLevel() + 20)
    catcher:Hide()
    catcher:SetScript("OnClick", function() T.Close() end)

    -- the game's own tabs, its search, and closing the book all close this page
    hooksecurefunc(book, "SetTab", function() T.Close() end)
    if book.SetMinimized then hooksecurefunc(book, "SetMinimized", function() T.Refresh() end) end
    book:HookScript("OnHide", function() T.Close() end)
end

local function Changed() if open then T.Refresh() end end
ns.On("SPELLS_CHANGED", Changed)
ns.On("LEARNED_SPELL_IN_SKILL_LINE", Changed)
ns.On("PLAYER_LEVEL_UP", Changed)

-- The spellbook loads with the game's Blizzard_PlayerSpells addon (the first time it opens).
ns.On("ADDON_LOADED", function(_, name) if name == "Blizzard_PlayerSpells" then Build() end end)
ns.On("PLAYER_LOGIN", Build)
Build()

end)
