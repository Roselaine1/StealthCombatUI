-- StealthCombatUI — Intel call
-- Target an enemy while you're stealthed and a short codec-style briefing appears beside it:
--   · its live 3D portrait, name, level and rank, health, and what it is
--   · whether you can Sap it or pick its pocket (and whether you already have), and whether it casts
--   · from the quest database (MobIntelData.lua): its title, level range, where it lives and how
--     many spawn points it has there, the quests that need it killed, the quest items it drops and
--     what for, and drops that start a quest
--   · for quests in your log, your progress ("Defias Pillager slain: 3/10")
--   · from the classic world database (MobStatsData.lua, cMaNGOS): how hard and fast it hits, its
--     armor, what it's immune to (stun, Sap, Gouge, bleeds, Kick, poisons...), the spells it casts,
--     the coin it carries, and its pickpocket, loot and skinning tables with drop chances
--   · from ForeverDB, if you have it installed (a free data addon for WoW: Forever, loaded only when
--     needed): Forever's own titles, levels and ranks, coin per kill, drop and skinning chances
--     counted on Forever, respawn times and hand-checked tips. Forever's data wins where it has any.
--   · what you've seen yourself: every pickpocket and every corpse you loot is remembered per kind
--     of mob (account-wide), so the briefing gets truer to Forever the more you play
-- It goes away when you change or clear your target, when a fight starts, or on right-click.
-- It opens and closes with the codec's opening and hang-up sounds (yours, in Sounds), never the ring,
-- and goes quietly when a fight starts.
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

local function Plain(v) if ns.IsSecret(v) then return nil end return v end
local function InFight()
    if InCombatLockdown() then return true end
    local v = UnitAffectingCombat("player")
    return not ns.IsSecret(v) and v and true or false
end
local function DB() return ns.db.intel end
local function Learned() ns.db.intelLearned = ns.db.intelLearned or {}; return ns.db.intelLearned end

-- Mechanic immunities a rogue cares about (bit n-1 of the database's mask), and magic schools.
local IMMUNE = { { 12, "Stun" }, { 30, "Sap" }, { 14, "Gouge" }, { 15, "Bleeds" }, { 26, "Kick" }, { 11, "Slows" }, { 3, "Disarm" } }
local SCHOOLS = { { 2, "Holy" }, { 4, "Fire" }, { 8, "Nature (poisons)" }, { 16, "Frost" }, { 32, "Shadow" }, { 64, "Arcane" } }
local function HasBit(mask, value) return math.floor((mask or 0) / value) % 2 == 1 end
local function Mech(mask, n) return HasBit(mask, 2 ^ (n - 1)) end

local function Coin(copper)
    copper = math.floor(copper or 0)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "|cffffd700g|r" end
    if s > 0 then parts[#parts + 1] = s .. "|cffc7c7cfs|r" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "|cffeda55fc|r" end
    return table.concat(parts, " ")
end
local function Pct(tenths)
    if tenths >= 100 then return ("%d%%"):format(math.floor(tenths / 10 + 0.5)) end
    return ("%.1f%%"):format(tenths / 10)
end
local QUALITY_HEX = { [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000" }
local FDB = nil -- ForeverDB, once loaded
local function ItemText(id)
    local it = ns.MOB_STAT_ITEMS and ns.MOB_STAT_ITEMS[id] or (FDB and FDB.item and FDB.item[id])
    local name = it and it[1] or (C_Item and C_Item.GetItemNameByID and Plain(C_Item.GetItemNameByID(id))) or ("item " .. id)
    return ("|cff%s%s|r"):format(QUALITY_HEX[it and it[2] or 1] or "ffffff", name)
end
-- "Thieves' Tools 9% · Flash Powder 3.7%" from { id, tenths, id, tenths, ... }
local function ItemList(list, n)
    local out = {}
    for i = 1, math.min(#list, n * 2), 2 do out[#out + 1] = ItemText(list[i]) .. " " .. Pct(list[i + 1]) end
    return table.concat(out, "  ·  ")
end
-- === FOREVERDB (optional) =====================================================
-- A big LoadOnDemand data addon: loaded the first time a briefing needs it (never in a fight), then
-- an index from each mob to its drops and skinning is built once.
local fdbTried, fdbIndex = false, nil
local fdbWrong = false -- an addon called ForeverDB is there, but it isn't the data library

-- What the game says about the addon in the ForeverDB folder: installed?, its title and notes, why it can't load.
local function ForeverAddOn()
    local ok, name, title, notes, loadable, reason = pcall(function()
        if C_AddOns and C_AddOns.GetAddOnInfo then return C_AddOns.GetAddOnInfo("ForeverDB") end
        if GetAddOnInfo then return GetAddOnInfo("ForeverDB") end
    end)
    if not ok or not name or reason == "MISSING" then return nil end
    return { title = Plain(title), notes = Plain(notes), loadable = loadable, reason = reason }
end
-- The data library is by Fatedfr and describes itself as a database; foreverdb.net's addon of the
-- same name is a quest helper.
local function LooksLikeLibrary(a)
    local notes = (a and a.notes or ""):lower()
    return notes:find("database", 1, true) ~= nil and not notes:find("quest helper", 1, true)
end
-- Why the game wouldn't load it, in words. The AddOns list keeps its tick by folder name, so an
-- addon that used the ForeverDB folder before can leave the library unticked.
local function WhyNotLoaded(reason)
    reason = tostring(reason or "")
    if reason == "DISABLED" then
        return "it's unticked in the AddOns list. Tick ForeverDB there on the character screen, then restart"
    elseif reason == "INTERFACE_VERSION" then
        return "the game marks it out of date. Tick \"Load out of date AddOns\" in the AddOns list, then restart"
    elseif reason == "" or reason == "nil" then
        return "the game didn't say why. Check that ForeverDB is ticked in the AddOns list"
    end
    return "the game says " .. reason .. ". Check ForeverDB in the AddOns list"
end

local function ForeverData()
    if FDB then return FDB end
    if fdbTried or not DB().foreverDB or InFight() then return nil end
    fdbTried = true
    local D = rawget(_G, "ForeverDB")
    local why
    if not (D and D.npc) then
        local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if load then
            local ok, loaded, reason = pcall(load, "ForeverDB")
            if ok and not loaded then why = reason end
        end
        D = rawget(_G, "ForeverDB")
    end
    if not (D and D.npc) then
        local a = ForeverAddOn()
        if a and LooksLikeLibrary(a) then
            ns.Print("Intel: ForeverDB is installed but didn't load: " .. WhyNotLoaded(why or a.reason) .. ".")
        elseif a then
            fdbWrong = true
            ns.Print("Intel: the addon installed as ForeverDB isn't the ForeverDB data library (it may be foreverdb.net's quest helper, which has the same name). /stealthui intel says more.")
        end
        return nil
    end
    FDB = D
    fdbIndex = {}
    for key, tbl in pairs({ d = D.drop, s = D.skin }) do
        for itemID, list in pairs(tbl or {}) do
            for i = 1, #list - 1, 2 do
                local npc, chance = list[i], list[i + 1]
                if type(npc) == "number" then
                    local e = fdbIndex[npc] or {}
                    fdbIndex[npc] = e
                    e[key] = e[key] or {}
                    table.insert(e[key], { itemID, chance })
                end
            end
        end
    end
    return FDB
end
ns.IntelForeverDB = ForeverData
ns.IntelForeverDBReset = function() FDB, fdbTried, fdbIndex, fdbWrong = nil, false, nil, false end -- for the tests

-- ForeverDB's drops (or skinning) for a mob, as { itemID, tenths of a %, ... } for ItemList.
local function ForeverList(npc, key, n, minTenths, keep)
    local e = fdbIndex and fdbIndex[npc]
    local list = e and e[key]
    if not list then return nil end
    local sorted = {}
    for _, d in ipairs(list) do
        local tenths = d[2] / 10 -- per 10000 -> tenths of a percent
        if tenths >= minTenths and (not keep or keep(d[1])) then sorted[#sorted + 1] = { d[1], tenths } end
    end
    table.sort(sorted, function(a, b) return a[2] > b[2] end)
    local out = {}
    for i = 1, math.min(n, #sorted) do out[#out + 1] = sorted[i][1]; out[#out + 1] = sorted[i][2] end
    return #out > 0 and out or nil
end
local function Quality(itemID)
    local it = FDB and FDB.item and FDB.item[itemID]
    return it and it[2] or 1
end

local function Duration(secs)
    secs = math.floor(secs + 0.5)
    if secs >= 3600 then return ("%dh %dm"):format(secs / 3600, (secs % 3600) / 60) end
    if secs >= 60 then return ("%dm %ds"):format(secs / 60, secs % 60) end
    return secs .. "s"
end

local function SpellName(id)
    local ok, name = pcall(function()
        if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
        return GetSpellInfo and GetSpellInfo(id)
    end)
    name = ok and Plain(name) or nil
    return name or (ns.MOB_SPELL_NAMES and ns.MOB_SPELL_NAMES[id])
end
local function Safe(fn, ...) local ok, a, b, c = pcall(fn, ...) if ok then return Plain(a), Plain(b), Plain(c) end end

local function Stealthed()
    local ok, v = pcall(IsStealthed)
    return ok and not ns.IsSecret(v) and v and true or false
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
    local F = id and ForeverData()
    local fnpc = F and F.npc and F.npc[id]

    -- level, rank, health
    local level = Safe(UnitLevel, unit)
    local class = Safe(UnitClassification, unit)
    local rank = CLASSIFICATION[class or ""] or (fnpc and RANKS[fnpc[5] or 0]) or (info and RANKS[info[3]])
    local lvl = (not level or level < 0) and "??" or tostring(level)
    local lo, hi = fnpc and fnpc[3], fnpc and fnpc[4]
    if not (lo and hi) and info then lo, hi = info[1], info[2] end
    if lo and hi and hi > lo then lvl = lvl .. (" (%d–%d)"):format(lo, hi) end
    local hp = Safe(UnitHealthMax, unit)
    out.sub = ("Level %s%s%s"):format(lvl, rank and (" " .. rank) or "", hp and hp > 0 and ("  ·  %s health"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(hp) or hp) or "")
    local title = (fnpc and fnpc[2]) or (info and info[6])
    if title then out.title = "<" .. title .. ">" end

    -- what it is, and what you can do to it
    local typeName, typeID = Safe(UnitCreatureType, unit)
    local sap = typeID and SAPPABLE[typeID] or (not typeID and typeName and SAPPABLE_NAME[typeName])
    local humanoid = typeID == HUMANOID or (not typeID and typeName == "Humanoid")
    local guid = Safe(UnitGUID, unit)
    local picked = guid and ns.WasPickpocketed and ns.WasPickpocketed(guid)
    local stats = id and ns.MOB_STATS and ns.MOB_STATS[id]
    if stats and Mech(stats[8], 30) then sap = false end -- immune to Sap
    local can = { (typeName or "Unknown type") }
    if ns.IsClass and ns.IsClass("ROGUE") then
        table.insert(can, "Sap " .. (sap and YES or NO))
        local pocket = humanoid and (picked and "|cffaaaaaaalready picked|r" or (stats and not stats[11] and "|cffaaaaaaempty pockets|r") or YES) or NO
        table.insert(can, "Pick Pocket " .. pocket)
    end
    add(table.concat(can, "  ·  "))
    local power = Safe(UnitPowerType, unit)
    local mana = power == 0 and (Safe(UnitPowerMax, unit, 0) or 0) > 0
    if mana and not (stats and stats[10]) then add("|cff88bbffCasts spells: keep Kick ready|r") end
    if Safe(UnitIsTapDenied, unit) then add("|cffaaaaaaTagged by someone else|r") end
    -- where it lives
    if info and info[4] and info[4] > 0 then
        local zone = ns.MOB_ZONES and ns.MOB_ZONES[info[4]]
        if zone then
            add(("Lives in %s%s"):format(zone, (info[5] or 0) > 1 and (" (%d spawn points)"):format(info[5]) or ""))
        end
    end

    -- from the classic world database: how it fights, what it shrugs off, what it casts, what it carries
    if stats then
        if (stats[2] or 0) > 0 then
            add(("Hits %d–%d every %.1fs  ·  Armor %s"):format(stats[1], stats[2], (stats[3] or 20) / 10,
                BreakUpLargeNumbers and BreakUpLargeNumbers(stats[4] or 0) or (stats[4] or 0)))
        end
        local immune = {}
        for _, m in ipairs(IMMUNE) do if Mech(stats[8], m[1]) then immune[#immune + 1] = m[2] end end
        for _, sc in ipairs(SCHOOLS) do if HasBit(stats[9], sc[1]) then immune[#immune + 1] = sc[2] end end
        if #immune > 0 then add("|cffff6666Immune: " .. table.concat(immune, ", ") .. "|r") end
        if stats[10] then
            local names, seenName = {}, {}
            for _, sid in ipairs(stats[10]) do
                local n = SpellName(sid)
                if n and not seenName[n] and #names < 5 then seenName[n] = true; names[#names + 1] = n end
            end
            if #names > 0 then add("|cff88bbffCasts: " .. table.concat(names, ", ") .. "  (keep Kick ready)|r") end
        end
    end

    -- what it carries: Forever's own counts (ForeverDB) where there are any, else the classic database
    local gold = F and F.gold and F.gold[id]
    if gold then
        add(("Carries about %s  |cff888888(%s – %s, %d kills on Forever)|r"):format(Coin(gold[1]), Coin(gold[2]), Coin(gold[3]), gold[4] or 0))
    elseif stats and (stats[6] or 0) > 0 then
        add("Carries " .. Coin(stats[5]) .. " – " .. Coin(stats[6]))
    end
    if stats and stats[11] and ns.IsClass and ns.IsClass("ROGUE") then add("|cffffd100Pockets:|r " .. ItemList(stats[11], 3)) end
    local fdrops
    if F then
        local good = ForeverList(id, "d", 4, 3, function(it) return Quality(it) >= 2 end)
        local common = ForeverList(id, "d", 3, 80, function(it) return Quality(it) <= 1 end)
        if good or common then
            fdrops = {}
            for _, l in ipairs({ good or {}, common or {} }) do for _, v in ipairs(l) do fdrops[#fdrops + 1] = v end end
        end
    end
    if fdrops then add("|cffffd100Drops:|r " .. ItemList(fdrops, 7))
    elseif stats and stats[12] then add("|cffffd100Drops:|r " .. ItemList(stats[12], 4)) end
    local fskin = F and ForeverList(id, "s", 2, 20)
    if fskin then add("|cffffd100Skinning:|r " .. ItemList(fskin, 2))
    elseif stats and stats[13] then add("|cffffd100Skinning:|r " .. ItemList(stats[13], 2)) end
    local resp = F and F.resp and F.resp["c" .. (id or 0)]
    if resp then add("Respawns in about " .. Duration(resp)) end
    local rare = F and F.rare and F.rare[id]
    if rare and (rare.n or 0) > 0 then
        add(("|cffff9933Rare: seen %d time%s on Forever%s|r"):format(rare.n, rare.n == 1 and "" or "s",
            rare.gap and ("; about " .. Duration(rare.gap) .. " between sightings") or ""))
    end
    local note = F and F.note and F.note["c" .. (id or 0)]
    if note then add("|cffbbbbbbTip: " .. note .. "|r") end

    -- what you've seen yourself
    local seen = id and Learned()[id]
    local function Mine(rec, label)
        if not (rec and (rec.n or 0) > 0) then return end
        local list = {}
        for itemID, count in pairs(rec.i or {}) do list[#list + 1] = { itemID, count } end
        table.sort(list, function(a, b) return a[2] > b[2] end)
        local parts = {}
        for i = 1, math.min(3, #list) do parts[#parts + 1] = ItemText(list[i][1]) .. " ×" .. list[i][2] end
        local coin = (rec.cn or 0) > 0 and (" avg " .. Coin((rec.c or 0) / rec.cn)) or ""
        add(("|cff66ccff%s (%d):|r%s%s%s"):format(label, rec.n, coin, #parts > 0 and "  ·  " or "", table.concat(parts, ", ")))
    end
    if seen then
        Mine(seen.p, "Your picks")
        Mine(seen.k, "Your loot")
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
    if not info and not stats and not fnpc then add("|cff888888Nothing in the databases about it.|r") end
    return out
end

-- === LEARNING AS YOU PLAY =====================================================
-- Every pickpocket and every corpse you loot, per kind of mob: how often, what coin, what items.
local PICK_POCKET = 921
local lastPick = -100
local recorded = {}  -- [kind .. guid] = true: each corpse or pocket counts once
local open = nil     -- the loot window being watched: { kind, npc, money }

local function NoteLoot()
    local kind = GetTime() - lastPick < 3 and "p" or "k"
    local sources, firstNpc = {}, nil
    for slot = 1, GetNumLootItems() or 0 do
        local ok, guid = pcall(GetLootSourceInfo, slot)
        guid = ok and Plain(guid) or nil
        local npc = guid and guid:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")
        npc = tonumber(npc)
        if npc then
            sources[guid] = npc
            firstNpc = firstNpc or npc
            local key = kind .. guid
            if not recorded[key] then
                local link = Plain(GetLootSlotLink(slot))
                local itemID = link and ns.ItemIDFromLink(link)
                if itemID then
                    local _, _, qty = GetLootSlotInfo(slot)
                    local mob = Learned()[npc] or {}
                    Learned()[npc] = mob
                    mob[kind] = mob[kind] or { n = 0, i = {} }
                    mob[kind].i[itemID] = (mob[kind].i[itemID] or 0) + (Plain(qty) or 1)
                end
            end
        end
    end
    local count = 0
    for guid, npc in pairs(sources) do
        local key = kind .. guid
        if not recorded[key] then
            recorded[key] = true
            local mob = Learned()[npc] or {}
            Learned()[npc] = mob
            mob[kind] = mob[kind] or { n = 0, i = {} }
            mob[kind].n = mob[kind].n + 1
        end
        count = count + 1
    end
    -- coin: only when the loot came from one creature (otherwise there's no telling whose it was)
    if count == 1 then open = { kind = kind, npc = firstNpc, money = GetMoney() } else open = nil end
end
ns.IntelNoteLoot = NoteLoot

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" or ns.IsSecret(spellID) or not spellID then return end
    if spellID == PICK_POCKET then lastPick = GetTime() return end
    local ok, name, pick = pcall(function()
        local get = C_Spell and C_Spell.GetSpellName or GetSpellInfo
        return get and get(spellID), get and get(PICK_POCKET)
    end)
    if ok and name and not ns.IsSecret(name) and name == pick then lastPick = GetTime() end
end)
ns.On("LOOT_OPENED", function() pcall(NoteLoot) end)
ns.On("LOOT_CLOSED", function()
    local o = open
    open = nil
    if not o then return end
    C_Timer.After(0.3, function()
        local gained = GetMoney() - o.money
        if gained > 0 then
            local rec = Learned()[o.npc] and Learned()[o.npc][o.kind]
            if rec then rec.c, rec.cn = (rec.c or 0) + gained, (rec.cn or 0) + 1 end
        end
    end)
end)

-- === THE PANEL ================================================================

local panel, lastOpen, lastClose = nil, -100, -100

-- The codec's own opening and hang-up sounds (your my_codec_open and my_codec_close files in
-- Sounds), never the ring. Without an opening sound of yours, a soft click.
local SOUNDS = "Interface\\AddOns\\StealthCombatUI\\Sounds\\"
-- Which of the names is there is remembered after the first try (false: none is), so a missing
-- file isn't looked for on disk every time the panel opens: that look can hitch the game.
local found = {}
local function PlayFirst(names)
    local key = names[1]
    if found[key] == false then return false end
    if found[key] then
        local ok, willPlay = pcall(PlaySoundFile, SOUNDS .. found[key], "Master")
        return ok and willPlay and true or false
    end
    for _, name in ipairs(names) do
        local ok, willPlay = pcall(PlaySoundFile, SOUNDS .. name, "Master")
        if ok and willPlay then found[key] = name return true end
    end
    found[key] = false
    return false
end
ns.IntelSoundReset = function() wipe(found) end -- for the tests
local function OpenSound()
    if not DB().sound or GetTime() - lastOpen < 1 then return end
    lastOpen = GetTime()
    if not PlayFirst({ "my_codec_open.ogg", "my_codec_open.mp3" }) then
        PlaySound((SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) or 856, "SFX")
    end
end
local function CloseSound()
    if not DB().sound or GetTime() - lastClose < 1 then return end
    lastClose = GetTime()
    PlayFirst({ "my_codec_close.ogg", "my_codec_close.mp3" })
end
-- Every way it goes away comes through here, so the hang-up sound plays once. Quiet when a fight
-- starts; your opener breaks stealth a moment before the fight does, so wait a beat to tell.
local function Close()
    if panel and panel:IsShown() then
        panel:Hide()
        if InFight() then return end
        C_Timer.After(0.3, function() if not InFight() then CloseSound() end end)
    end
end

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
    f:SetScript("OnClick", function(self) self.dismissed = Safe(UnitGUID, "target"); Close() end)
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

-- How long the last briefing took, in milliseconds, part by part (/stealthui intel shows it).
local function Clock() return debugprofilestop and debugprofilestop() or GetTime() * 1000 end
ns.IntelTimings = nil

local function Refresh()
    if not Wanted() then
        Close()
        return
    end
    if not panel then Build() end
    local guid = Safe(UnitGUID, "target")
    if panel.dismissed and panel.dismissed == guid then return end -- you closed it for this one
    panel.dismissed = nil
    local t0 = Clock()
    local intel = ns.IntelFor("target")
    if not intel then Close() return end
    local t1 = Clock()
    local wasShown = panel:IsShown()
    panel.name:SetText(intel.name)
    panel.title:SetText(intel.title or "")
    panel.sub:SetText(intel.sub or "")
    panel.body:SetText(table.concat(intel.lines, "\n"))
    local textH = tonumber(Plain(panel.body:GetStringHeight())) or (#intel.lines * 15)
    panel:SetHeight(math.max(PORTRAIT_H + 16, 64 + textH + 10))
    panel:Show()
    local t2 = Clock()
    panel.model:SetUnit("target")
    if panel.model.SetPortraitZoom then panel.model:SetPortraitZoom(0.9) end
    panel.guid = guid
    local t3 = Clock()
    if not wasShown then OpenSound() end
    local t4 = Clock()
    ns.IntelTimings = { data = t1 - t0, text = t2 - t1, model = t3 - t2, sound = t4 - t3, total = t4 - t0 }
end
ns.IntelRefresh = Refresh

ns.On("PLAYER_TARGET_CHANGED", Refresh)
-- ForeverDB is big: load it while the loading screen is still up, not on your first target.
ns.On("PLAYER_LOGIN", function() pcall(ForeverData) end)
ns.On("PLAYER_ENTERING_WORLD", function() pcall(ForeverData) end)
ns.On("UPDATE_STEALTH", function() C_Timer.After(0.1, Refresh) end)
ns.On("PLAYER_REGEN_DISABLED", Close)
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
        local t = ns.IntelTimings
        if t then
            print(("  Last briefing took %.1f ms: databases %.1f, text %.1f, 3D portrait %.1f, sound %.1f."):format(
                t.total, t.data, t.text, t.model, t.sound))
        end
        local state
        if FDB then
            state = "|cff66ff66loaded|r" .. (FDB.meta and FDB.meta.build and (" (data from " .. FDB.meta.build .. ")") or "")
        else
            local a = ForeverAddOn()
            if not a then
                state = "|cffaaaaaanot installed|r (optional: see the README)"
            elseif not db.foreverDB then
                state = "installed, switched off in the Intel settings"
            elseif fdbWrong or not LooksLikeLibrary(a) then
                state = ("|cffff6666the addon in your ForeverDB folder is \"%s\"|r: %s. That isn't the ForeverDB data library the intel reads "
                    .. "(foreverdb.net's quest helper has the same name). The data library is github.com/foreverfraddons/forever-db, "
                    .. "or forever-db on CurseForge; its notes start \"World of Warcraft: Forever database\"."):format(
                    tostring(a.title or "?"), tostring(a.notes or "no description"))
            elseif a.loadable == false or fdbTried then
                state = "|cffff6666installed, but not loaded|r: " .. WhyNotLoaded(a.reason)
            else
                state = "installed, loads with the first briefing"
            end
        end
        print("  ForeverDB: " .. state)
        print("  |cffffd100/stealthui intel show|r — brief me on my target now")
        print("  |cffffd100/stealthui intel always|r — also when you're not stealthed (or back to stealth only)")
        print("  |cffffd100/stealthui intel reset|r — put the panel back in its place")
    end
end, "a briefing on the enemy you target", 6)

end)
