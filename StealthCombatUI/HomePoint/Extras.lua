-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- The helpers FFXI players add to their screens: distance, range colors, recast timers, bag counts, XP and gear.
-- WoW won't tell an addon exactly how far away an enemy is. It will say whether each of your abilities reaches,
-- during fights too, so the distance shown is the gap between the ones that do and the ones that don't.
local _, ns = ...
local GREEN, RED = { .45, 1, .50 }, { 1, .42, .40 }
ns.GREEN, ns.RED = GREEN, RED
local function open(v) return not (issecretvalue and issecretvalue(v)) end      -- readable by an addon

-- true, false, or nil when the question doesn't apply
function ns.Reaches(spell, unit)
    if not spell or not UnitExists(unit or "target") then return end
    local ok, r = pcall(C_Spell.IsSpellInRange, spell, unit or "target")
    if ok and open(r) then return r end
end

---------------------------------------------------------------- what this character can measure with
local rulers, melee, ranged, nuke = { harm = {}, help = {} }
local SHOTS = { "Auto Shot", "Throw", "Shoot", "Shoot Bow", "Shoot Gun", "Shoot Crossbow" }
local function learn()
    rulers.harm, rulers.help, melee, ranged, nuke = {}, {}, nil, nil, nil
    local far = 0
    for _, s in ipairs(ns.spells) do
        local ok, info = pcall(C_Spell.GetSpellInfo, s.name)
        local has = ok and info and C_Spell.SpellHasRange(s.name)
        if has then
            local hi, lo = info.maxRange, info.minRange
            local close = hi <= 5
            if close then hi = 5 end
            local harm = not s.help
            table.insert(harm and rulers.harm or rulers.help, { spell = s.name, lo = lo, hi = hi })
            if harm and close and not melee and not s.magic then melee = s.name end
            if harm and s.magic and hi > far then nuke, far = s.name, hi end
        end
    end
    for _, n in ipairs(SHOTS) do if not ranged and ns.spellByName and ns.spellByName[n] then ranged = n end end
    melee = melee or 6603       -- plain auto attack
end
ns.LearnRanges = learn

-- Returns the nearest and farthest the unit could be. Either can be missing.
local STEPS = { { 3, 10 }, { 4, 28 } }       -- duel and follow distances, only allowed outside fights
function ns.Distance(unit)
    if not UnitExists(unit) then return end
    local ok, sq, good = pcall(UnitDistanceSquared, unit)          -- exact, but only for your own group
    if ok and open(sq) and open(good) and good and sq and sq > 0 then
        local d = math.sqrt(sq)
        return d, d
    end
    local lo, hi = 0, nil
    for _, r in ipairs(UnitCanAttack("player", unit) and rulers.harm or rulers.help) do
        local yes = ns.Reaches(r.spell, unit)
        if yes then
            hi = math.min(hi or r.hi, r.hi)
            lo = math.max(lo, r.lo)
        elseif yes == false and r.lo == 0 then
            lo = math.max(lo, r.hi)
        end
    end
    if not InCombatLockdown() then
        for _, s in ipairs(STEPS) do
            local fine, near = pcall(CheckInteractDistance, unit, s[1])
            if fine and open(near) then if near then hi = math.min(hi or s[2], s[2]) else lo = math.max(lo, s[2]) end end
        end
    end
    if hi and lo > hi then lo = 0 end
    return lo, hi
end
local function words(lo, hi)
    if not lo then return "" end
    if lo == hi then return string.format("%.1f yd", lo) end
    if hi and lo > 0 then return lo .. "-" .. hi .. " yd" end
    if hi then return "within " .. hi .. " yd" end
    return lo > 0 and "over " .. lo .. " yd" or ""
end

---------------------------------------------------------------- distance, under the target window
local dist = ns.Window("HomePointDistance", UIParent, 210, 40, "Distance")
ns.Root("distance", dist, "Distance", "BOTTOMRIGHT", "BOTTOMRIGHT", -15, 200, function(d)
    local t = ns.Spot(ns.roots.target)
    d[3], d[4] = t[3], t[4] + (ns.Has("target") and 36 * ns.Size("target") + 42 or 0)
end)
dist.num = ns.Text(dist, 15)
dist.num:SetPoint("TOPLEFT", 8, -5)
dist.eye = ns.Text(dist, 12, "RIGHT")
dist.eye:SetPoint("TOPRIGHT", -8, -7)
dist.eye:SetPoint("LEFT", dist.num, "RIGHT", 6, 0)
dist.tags = {}
for i, n in ipairs({ "Melee", "Ranged", "Spells" }) do
    local t = ns.Text(dist, 12, "LEFT", "menu")
    t:SetPoint("BOTTOMLEFT", 8 + (i - 1) * 66, 5)
    t:SetText(n)
    dist.tags[i] = t
end
dist:Hide()
local function tag(t, spell, unit)
    local r = ns.Reaches(spell, unit)
    t:SetShown(spell ~= nil)
    t:SetTextColor(unpack(r == true and GREEN or r == false and RED or ns.DIM))
    return r
end
local function measure()
    if not ns.live or not ns.Has("distance") or not UnitExists("target") or UnitIsUnit("target", "player") then return dist:Hide() end
    local lo, hi = ns.Distance("target")
    dist.num:SetText(words(lo, hi))
    local foe = UnitCanAttack("player", "target")
    if foe then
        local a = tag(dist.tags[1], melee, "target")
        local b = tag(dist.tags[2], ranged, "target")
        local c = tag(dist.tags[3], nuke, "target")
        -- The number is green when your main way of fighting reaches.
        local main = c
        if not nuke then if ranged == "Auto Shot" then main = b else main = a end end
        dist.num:SetTextColor(unpack(main == true and GREEN or main == false and RED or ns.INK))
    else
        for _, t in ipairs(dist.tags) do t:Hide() end
        local near = hi and hi <= 40
        dist.num:SetTextColor(unpack(near and GREEN or (lo or 0) >= 28 and RED or ns.INK))
    end
    dist:SetHeight(foe and 40 or 24)
    if UnitExists("targettarget") then dist.eye:SetFormattedText("> %s", UnitName("targettarget")) else dist.eye:SetText("") end
    dist:Show()
end

---------------------------------------------------------------- range colors on macros, lists and the party picker
local function spellOf(e)
    if not e then return end
    if e.k == "spell" then return e.v end
    if e.k == "macro" then return (e.v:match("/cast%s+%[[^%]]*%]%s*([^;\n]+)") or e.v:match("/cast%s+([^;\n]+)")) end
end
-- The picture for a macro. A written macro borrows the one from the first spell it casts.
function ns.SlotIcon(e)
    if not e then return end
    local s = ns.spellByName and ns.spellByName[spellOf(e) or ""]
    return s and s.icon or e.icon
end
function ns.SlotReach(e)
    if not e or e.t == "me" or not ns.db.ranges then return end
    local unit = e.t == "focus" and "focus" or e.t == "tt" and "targettarget" or "target"
    if e.k == "item" then
        if InCombatLockdown() or not UnitExists(unit) then return end     -- the game only answers for items outside fights
        local ok, r = pcall(C_Item.IsItemInRange, e.v, unit)
        if ok and open(r) then return r end
        return
    end
    return ns.Reaches(spellOf(e), unit)
end
function ns.PendingReach(unit)
    local p = ns.pending
    if not p or not ns.db.ranges then return end
    local side, set, i = p:match("^s:(%a):(%d+):(%d+)$")
    local e
    if side then e = ns.Slot(side, tonumber(set), tonumber(i)) else
        local menu, at = p:match("^m:(%w+):(%d+)$")
        e = menu and ns.menus[menu] and ns.menus[menu].items[tonumber(at)]
    end
    return ns.Reaches(spellOf(e), unit)
end

---------------------------------------------------------------- recast timers
local recast = ns.Window("HomePointRecast", UIParent, 210, 30, "Recast")
ns.Root("recast", recast, "Recast timers", "RIGHT", "RIGHT", -15, 60)
recast.rows = {}
for i = 1, 8 do
    local r = CreateFrame("Frame", nil, recast)
    r:SetSize(210, 20)
    r:SetPoint("TOPLEFT", 0, -5 - (i - 1) * 20)
    r.name = ns.Text(r, 13)
    r.name:SetPoint("TOPLEFT", 8, 0)
    r.name:SetWidth(150)
    r.left = ns.Text(r, 13, "RIGHT", "menu")
    r.left:SetPoint("TOPRIGHT", -8, 0)
    r.bar = ns.Bar(r, 194, 3, .50, .82, .98)
    r.bar:SetPoint("BOTTOMLEFT", 8, 1)
    recast.rows[i] = r
end
recast:Hide()
local cooling, order = {}, {}
local function recasts()
    if not ns.live or not ns.Has("recast") then return recast:Hide() end
    for _, s in ipairs(ns.spells) do
        local ok, c = pcall(C_Spell.GetSpellCooldown, s.name)
        local busy = ok and c and c.isActive and not c.isOnGCD
        if busy and not cooling[s.name] then
            cooling[s.name] = true
            table.insert(order, s.name)
        elseif not busy and cooling[s.name] then
            cooling[s.name] = nil
            for i, n in ipairs(order) do if n == s.name then table.remove(order, i) break end end
        end
    end
    for i, r in ipairs(recast.rows) do
        local n = order[i]
        r:SetShown(n ~= nil)
        r.time = nil
        if n then
            r.name:SetText(n)
            pcall(function()
                r.time = C_Spell.GetSpellCooldownDuration(n, true)
                r.bar:SetTimerDuration(r.time, Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate, Enum.StatusBarTimerDirection.RemainingTime)
            end)
        end
    end
    recast:SetHeight(math.min(#order, 8) * 20 + 10)
    recast:SetShown(#order > 0)
end
local function countdown()
    if not recast:IsShown() then return end
    for _, r in ipairs(recast.rows) do
        if r.time then
            pcall(function()
                local s = r.time:GetRemainingDuration()
                if not open(s) then r.left:SetFormattedText("%d", s)
                elseif s >= 60 then r.left:SetFormattedText("%d:%02d", math.floor(s / 60), math.floor(s % 60))
                else r.left:SetFormattedText("%d", math.ceil(s)) end
            end)
        end
    end
end

---------------------------------------------------------------- bag space, and how many you have left of items on your macros
local bags = ns.Window("HomePointBags", UIParent, 150, 30)
ns.Root("bags", bags, "Bag space and supplies", "BOTTOMLEFT", "BOTTOMLEFT", 560, 18, function(d)
    d[3], d[4] = 16, 18
    if not ns.Has("log") then return end
    local p = ns.Spot(ns.roots.log)
    if p[1] == "BOTTOMLEFT" then d[3], d[4] = p[3] + ns.db.chatW * ns.Size("log") + 12, p[4] end
end)
bags.space = ns.Text(bags, 14)
bags.space:SetPoint("TOPLEFT", 8, -5)
bags.counts = {}
for i = 1, 6 do
    bags.counts[i] = ns.Text(bags, 12)
    bags.counts[i]:SetPoint("TOPLEFT", 8, -6 - i * 16)
    bags.counts[i]:SetPoint("RIGHT", -6, 0)
end
local function supplies()
    bags:SetShown(ns.Has("bags"))
    if not ns.Has("bags") then return end
    local free, all = 0, 0
    for b = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5) do
        local f, kind = C_Container.GetContainerNumFreeSlots(b)
        if (kind or 0) == 0 then free, all = free + (f or 0), all + C_Container.GetContainerNumSlots(b) end     -- not quivers or soul bags
    end
    bags.space:SetText("Bags  " .. (all - free) .. "/" .. all)
    bags.space:SetTextColor(unpack(free == 0 and RED or free <= 4 and ns.GOLD or ns.INK))
    local seen, n = {}, 0
    for _, set in ipairs(ns.Book().sets) do
        for _, side in ipairs({ "L", "R" }) do
            for i = 1, ns.SLOTS do
                local e = set[side][i]
                if e and e.k == "item" and not seen[e.v] and n < 6 then
                    seen[e.v] = true
                    n = n + 1
                    local have = C_Item.GetItemCount(e.v)
                    bags.counts[n]:SetText(e.name .. ": " .. have)
                    bags.counts[n]:SetTextColor(unpack(have == 0 and RED or have <= 3 and ns.GOLD or ns.INK))
                end
            end
        end
    end
    for i, l in ipairs(bags.counts) do l:SetShown(i <= n) end
    bags:SetHeight(26 + n * 16)
end
ns.Supplies = supplies

---------------------------------------------------------------- XP bar, a thin line under the chat log
local xp = CreateFrame("Frame", "HomePointXP", UIParent)
xp:SetSize(520, 10)
ns.Root("xp", xp, "XP bar", "BOTTOMLEFT", "BOTTOMLEFT", 16, 3)
xp.rest = ns.Bar(xp, 460, 5, .36, .42, .85)
xp.rest:SetPoint("LEFT", 0, 0)
xp.bar = ns.Bar(xp, 460, 5, .98, .80, .45)
xp.bar:SetPoint("LEFT", 0, 0)
xp.bar:SetFrameLevel(xp.rest:GetFrameLevel() + 1)
xp.pct = ns.Text(xp, 11, "LEFT", "menu")
xp.pct:SetPoint("LEFT", xp.bar, "RIGHT", 6, 0)
local function level()
    local max = UnitXPMax("player")
    local on = ns.Has("xp") and max > 0 and not (GameRulesUtil and GameRulesUtil.IsPlayerAtEffectiveMaxLevel())
    xp:SetShown(on)
    ns.xpShown = on
    if not on then return end
    local now = UnitXP("player")
    xp.rest:SetMinMaxValues(0, max)
    xp.rest:SetValue(math.min(max, now + (GetXPExhaustion() or 0)))
    xp.bar:SetMinMaxValues(0, max)
    xp.bar:SetValue(now)
    xp.pct:SetFormattedText("%.1f%%", now / max * 100)
end
xp.bar.back:Hide()       -- so the rested part shows through

---------------------------------------------------------------- what you're wearing, as a small grid
local gear = ns.Window("HomePointGear", UIParent, 116, 116)
ns.Root("gear", gear, "Equipment grid", "BOTTOMRIGHT", "BOTTOMRIGHT", -240, 16)
local WORN = { 16, 17, 18, 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13 }
gear.cells = {}
for i, slot in ipairs(WORN) do
    local t = gear:CreateTexture(nil, "ARTWORK")
    t:SetSize(26, 26)
    t:SetPoint("TOPLEFT", 4 + (i - 1) % 4 * 27.5, -4 - math.floor((i - 1) / 4) * 27.5)
    t:SetTexCoord(.07, .93, .07, .93)
    gear.cells[i] = t
end
local function worn()
    gear:SetShown(ns.Has("gear"))
    for i, slot in ipairs(WORN) do
        local icon = GetInventoryItemTexture("player", slot)
        gear.cells[i]:SetShown(icon ~= nil)
        if icon then gear.cells[i]:SetTexture(icon) end
    end
end

---------------------------------------------------------------- keeping it all up to date
function ns.RefreshExtras()
    learn()
    measure()
    recasts()
    supplies()
    level()
    worn()
end
local tick, quick = CreateFrame("Frame"), 0
tick:SetScript("OnUpdate", function(_, dt)
    if not ns.live then return end
    quick = quick + dt
    if quick < .1 then return end
    quick = 0
    measure()
    countdown()
    if ns.mode == "pal" then ns.PaintReach() elseif ns.mode == "st" or ns.partyTinted then ns.PaintParty() end
end)
local function when(events, fn) for _, e in ipairs(events) do ns.On(e, function() if ns.live then fn() end end) end end
when({ "SPELLS_CHANGED" }, function() C_Timer.After(.6, learn) end)
when({ "SPELL_UPDATE_COOLDOWN" }, recasts)
when({ "BAG_UPDATE_DELAYED" }, supplies)
when({ "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_LEVEL_UP" }, level)
when({ "PLAYER_EQUIPMENT_CHANGED" }, worn)
end)
