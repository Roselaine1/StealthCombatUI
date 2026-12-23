-- StealthCombatUI — Fader
-- Hides the default UI while you explore and brings each part back when you need it:
-- in combat, on hover, when you target an enemy, while you recover, or while you hold
-- the "peek" key. Chat fades too, and comes back for whispers, party and guild talk.

local _, ns = ...
ns.Define("Fader", function() -- runs only while this module is on (see Core.lua, MODULES)
local IsSafeFrame, ApplyAlpha = ns.IsSafeFrame, ns.ApplyAlpha

local ACTION_BAR_NAMES = {
    "MainMenuBar", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight",
    "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7",
    "StanceBar", "PetActionBar", "PetActionBarFrame", "OverrideActionBar",
    "MainMenuBarArtFrame", "StatusTrackingBarManager",
}

local DAMAGE_METER_NAMES = {
    "DamageMeter", "DamageMeterSessionWindow1", "DetailsBaseFrame1", "DetailsBaseFrame2",
    "SkadaBarWindowSkada", "Recount_MainWindow",
}

-- Chat pieces that fade together. Missing names are simply skipped.
local CHAT_EXTRA_NAMES = {
    "GeneralDockManager", "ChatFrameMenuButton", "ChatFrameChannelButton", "QuickJoinToastButton",
    "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton", "ChatAlertFrame",
}
local NUM_CHAT = NUM_CHAT_WINDOWS or 10

-- === HOVER SENSORS ============================================================
-- Invisible frames around each UI area, a little bigger than it, so moving the mouse
-- "towards" something is enough to reveal it.

local function CreateHoverSensor(name, anchorFrame, fallbackW, fallbackH, point, x, y, pad)
    local sensor = CreateFrame("Frame", name, UIParent)
    sensor:SetFrameStrata("BACKGROUND")
    if IsSafeFrame(anchorFrame) then
        sensor:SetPoint("TOPLEFT", anchorFrame, "TOPLEFT", -pad, pad)
        sensor:SetPoint("BOTTOMRIGHT", anchorFrame, "BOTTOMRIGHT", pad, -pad)
    else
        sensor:SetSize(fallbackW, fallbackH)
        sensor:SetPoint(point, UIParent, point, x, y)
    end
    return sensor
end

local sensors = {
    player = CreateHoverSensor("SCUI_PlayerSensor", PlayerFrame, 230, 100, "TOPLEFT", 15, -15, 15),
    target = CreateHoverSensor("SCUI_TargetSensor", TargetFrame, 230, 100, "TOPLEFT", 260, -15, 15),
    barsBottom = CreateHoverSensor("SCUI_BarSensorBottom", nil, 760, 160, "BOTTOM", 0, 0, 0),
    barsRight = CreateHoverSensor("SCUI_BarSensorRight", nil, 110, 460, "RIGHT", 0, 0, 0),
    party = CreateHoverSensor("SCUI_PartySensor", PartyFrame, 220, 320, "TOPLEFT", 10, -150, 15),
    buffs = CreateHoverSensor("SCUI_BuffSensor", BuffFrame, 380, 150, "TOPRIGHT", -210, -10, 25),
    micro = CreateHoverSensor("SCUI_MicroSensor", MicroMenuContainer or MicroMenu, 340, 70, "BOTTOMRIGHT", 0, 0, 20),
    chat = CreateHoverSensor("SCUI_ChatSensor", ChatFrame1, 440, 200, "BOTTOMLEFT", 0, 40, 25),
}

-- === USABLE QUEST ITEMS =======================================================
-- The quest tracker stays visible while a quest has an item you can use.

local hasUsableQuestItem = false
local function ScanForUsableQuestItems()
    hasUsableQuestItem = false
    pcall(function()
        if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and GetQuestLogSpecialItemInfo) then return end
        for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
            local info = C_QuestLog.GetInfo(i)
            if info and not info.isHeader and info.questID and GetQuestLogSpecialItemInfo(i) then
                hasUsableQuestItem = true
                return
            end
        end
    end)
end
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_WATCH_LIST_CHANGED", "BAG_UPDATE_DELAYED" }) do
    ns.On(ev, ScanForUsableQuestItems)
end

-- === "DO I NEED TO SEE THIS?" CHECKS ==========================================

local function MouseOver(frame)
    return IsSafeFrame(frame) and frame:IsShown() and frame:IsMouseOver()
end

local function IsOverBars()
    if sensors.barsBottom:IsMouseOver() or sensors.barsRight:IsMouseOver() then return true end
    for _, name in ipairs(ACTION_BAR_NAMES) do
        if MouseOver(_G[name]) then return true end
    end
    return false
end

local function IsOverBuffs()
    if sensors.buffs:IsMouseOver() or MouseOver(BuffFrame) or MouseOver(DebuffFrame) then return true end
    if IsSafeFrame(BuffFrame) and BuffFrame.AuraContainer then
        for _, child in ipairs({ BuffFrame.AuraContainer:GetChildren() }) do
            if MouseOver(child) then return true end
        end
    end
    return false
end

local PEEK_CHECKS = { ALT = IsAltKeyDown, CTRL = IsControlKeyDown, SHIFT = IsShiftKeyDown }
local function IsPeeking()
    local check = PEEK_CHECKS[ns.db.peekKey]
    return check and check() or false
end

local function IsEditModeOpen()
    return EditModeManagerFrame and EditModeManagerFrame:IsShown() or false
end

local function HasEnemyTarget()
    return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")
end

-- Not at full health or mana. Values that are secret count as "full" (we can't compare them).
local function IsRecovering()
    local ok, result = pcall(function()
        if UnitIsDeadOrGhost("player") then return false end
        local hp, maxHp = UnitHealth("player"), UnitHealthMax("player")
        if ns.IsSecret(hp) or ns.IsSecret(maxHp) then return false end
        if maxHp and maxHp > 0 and hp < maxHp then return true end
        local mana, maxMana = UnitPower("player", 0), UnitPowerMax("player", 0)
        if ns.IsSecret(mana) or ns.IsSecret(maxMana) then return false end
        return maxMana and maxMana > 0 and mana < maxMana or false
    end)
    return ok and result or false
end

-- A secret spell name still means you're casting something.
local function IsCasting()
    for _, info in ipairs({ UnitCastingInfo, UnitChannelInfo }) do
        local spell = info and info("player")
        if ns.IsSecret(spell) or spell ~= nil then return true end
    end
    return false
end

local function IsInVehicleUI()
    return (HasVehicleActionBar and HasVehicleActionBar())
        or (HasOverrideActionBar and HasOverrideActionBar())
        or (IsPossessBarVisible and IsPossessBarVisible())
        or false
end

local function IsTypingInChat()
    for i = 1, NUM_CHAT do
        local box = _G["ChatFrame" .. i .. "EditBox"]
        if box and box:HasFocus() then return true end
    end
    return false
end

-- Chat comes back for a while when someone talks to you or your group.
local lastChatPing = -1000
for _, ev in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
    "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT",
    "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER" }) do
    ns.On(ev, function() lastChatPing = GetTime() end)
end

-- === SMOOTH FADING ============================================================

local state = {}
for _, k in ipairs({ "player", "target", "bars", "party", "buffs", "micro", "tracker", "meters", "chat" }) do
    state[k] = { alpha = 0, hold = 0 }
end

-- The 0.45s hold stops flicker while the mouse crosses small gaps between buttons.
local function UpdateGroupAlpha(slot, shouldShow, elapsed)
    if shouldShow then
        slot.hold = 0.45
    elseif slot.hold > 0 then
        slot.hold = slot.hold - elapsed
        shouldShow = true
    end
    local goal = shouldShow and 1 or 0
    if slot.alpha < goal then
        slot.alpha = math.min(goal, slot.alpha + elapsed * 8)
    elseif slot.alpha > goal then
        slot.alpha = math.max(goal, slot.alpha - elapsed * 3.5)
    end
    return slot.alpha
end

local lastCombatEnd = -1000
ns.On("PLAYER_REGEN_ENABLED", function() lastCombatEnd = GetTime() end)

-- Other modules (the HUD) read the same situation every frame through ns.fadeContext
-- and can add their own per-frame step with ns.AddFadeStep(fn).
local fadeSteps = {}
function ns.AddFadeStep(fn) table.insert(fadeSteps, fn) end
local ctx = {}
ns.fadeContext = ctx

-- 40 updates a second is smooth to the eye; on a high refresh rate screen running on every
-- frame would do the same work two or three times over.
local STEP = 1 / 40
local pending = 0
local driver = CreateFrame("Frame")
driver:SetScript("OnUpdate", function(_, frameTime)
    local db = ns.db
    if not db then return end
    pending = pending + frameTime
    if pending < STEP then return end
    local elapsed = math.min(pending, 0.25)
    pending = 0

    local now         = GetTime()
    local inCombat    = UnitAffectingCombat("player")
    local combatish   = inCombat or (now - lastCombatEnd < db.linger)
    local forceShow   = db.alwaysShow or IsEditModeOpen()
    local peek        = IsPeeking()
    -- Mounted and out of combat: travelling, so only hover and peek bring things back.
    local travelling  = db.hideWhenMounted and not combatish and IsMounted and IsMounted()
    local enemyTarget = db.showOnEnemyTarget and not travelling and HasEnemyTarget()
    local recovering  = not combatish and not travelling and db.showWhenRecovering and IsRecovering()
    local base        = combatish or forceShow or peek or ns.padUp -- on the controller, HomePoint decides what's on screen

    ctx.combatish, ctx.forceShow, ctx.peek, ctx.enemyTarget = combatish, forceShow, peek, enemyTarget
    ctx.recovering, ctx.travelling = recovering, travelling

    -- Player frame (half see-through in stealth when the portrait effects are on)
    local pAlpha = UpdateGroupAlpha(state.player,
        base or recovering or sensors.player:IsMouseOver() or MouseOver(PlayerFrame), elapsed)
    ctx.playerAlpha = pAlpha
    if IsSafeFrame(PlayerFrame) then
        if not InCombatLockdown() and not ns.padUp and not PlayerFrame:IsShown() then PlayerFrame:Show() end
        ApplyAlpha(PlayerFrame, pAlpha * (ns.PortraitStealthFade and ns.PortraitStealthFade() or 1))
    end

    -- Target frame
    local hasTarget = UnitExists("target")
    local tAlpha = UpdateGroupAlpha(state.target,
        hasTarget and (base or enemyTarget or sensors.target:IsMouseOver() or MouseOver(TargetFrame)), elapsed)
    ApplyAlpha(TargetFrame, tAlpha)

    -- Action bars: fade, never Hide(), so keybinds always work
    local bAlpha = UpdateGroupAlpha(state.bars,
        base or enemyTarget or recovering or IsCasting() or IsInVehicleUI() or IsOverBars(), elapsed)
    for _, name in ipairs(ACTION_BAR_NAMES) do ApplyAlpha(_G[name], bAlpha) end
    ctx.barsAlpha = bAlpha

    -- Party frames (party only, not raid); members sit inside PartyFrame
    if IsInGroup() and not IsInRaid() then
        ApplyAlpha(PartyFrame, UpdateGroupAlpha(state.party,
            base or sensors.party:IsMouseOver() or MouseOver(PartyFrame), elapsed))
    end

    -- Buffs & debuffs
    local bfAlpha = UpdateGroupAlpha(state.buffs, base or IsOverBuffs(), elapsed)
    for _, f in ipairs({ BuffFrame, DebuffFrame }) do
        if IsSafeFrame(f) then
            if not f:IsShown() and not ns.padUp then f:Show() end
            ApplyAlpha(f, bfAlpha)
        end
    end

    -- Micro menu & bags: also in town (resting), where you shop and sort bags
    local inTown = db.showMenusInTown and IsResting() and not travelling
    local micro = MicroMenuContainer or MicroMenu
    local mAlpha = UpdateGroupAlpha(state.micro, base or inTown or sensors.micro:IsMouseOver()
        or MouseOver(micro) or MouseOver(BagsBar), elapsed)
    ApplyAlpha(micro, mAlpha)
    ApplyAlpha(BagsBar, mAlpha)

    -- Quest tracker: a usable quest item, hover, or peek
    ApplyAlpha(ObjectiveTrackerFrame, UpdateGroupAlpha(state.tracker,
        hasUsableQuestItem or forceShow or peek or MouseOver(ObjectiveTrackerFrame), elapsed))

    -- Damage meters: combat plus a longer linger to read results
    local dmAlpha = UpdateGroupAlpha(state.meters,
        inCombat or (now - lastCombatEnd < db.meterLinger) or forceShow or peek, elapsed)
    for _, name in ipairs(DAMAGE_METER_NAMES) do ApplyAlpha(_G[name], dmAlpha) end

    -- Chat: typing, hover, a recent whisper/party/guild message, or peek
    if db.chat.fade and not ns.padUp then
        local cAlpha = UpdateGroupAlpha(state.chat, forceShow or peek or IsTypingInChat()
            or sensors.chat:IsMouseOver() or (now - lastChatPing < db.chat.holdTime), elapsed)
        for i = 1, NUM_CHAT do
            ApplyAlpha(_G["ChatFrame" .. i], cAlpha)
            ApplyAlpha(_G["ChatFrame" .. i .. "Tab"], cAlpha)
            ApplyAlpha(_G["ChatFrame" .. i .. "ButtonFrame"], cAlpha)
        end
        for _, name in ipairs(CHAT_EXTRA_NAMES) do ApplyAlpha(_G[name], cAlpha) end
        ctx.chatFaded = true
    elseif ctx.chatFaded then
        -- Fading was just turned off: put chat back once.
        for i = 1, NUM_CHAT do
            ApplyAlpha(_G["ChatFrame" .. i], 1); ApplyAlpha(_G["ChatFrame" .. i .. "Tab"], 1)
            ApplyAlpha(_G["ChatFrame" .. i .. "ButtonFrame"], 1)
        end
        for _, name in ipairs(CHAT_EXTRA_NAMES) do ApplyAlpha(_G[name], 1) end
        ctx.chatFaded = false
    end

    for _, step in ipairs(fadeSteps) do step(elapsed, ctx) end
end)

-- === STARTUP ==================================================================

ns.On("PLAYER_ENTERING_WORLD", function()
    if ns.padUp then return end
    if IsSafeFrame(MinimapCluster) then MinimapCluster:Show(); MinimapCluster:SetAlpha(1) end
    if IsSafeFrame(Minimap) then Minimap:Show(); Minimap:SetAlpha(1) end
    if IsSafeFrame(PlayerFrame) and not InCombatLockdown() and not PlayerFrame:IsShown() then
        PlayerFrame:Show()
    end
end)

-- === COMMANDS =================================================================

ns.Command("toggle", function()
    ns.db.alwaysShow = not ns.db.alwaysShow
    ns.Print("Force-show UI everywhere: " .. ns.OnOff(ns.db.alwaysShow) .. ".")
end, "Lock all UI visible (UI Lock)", 1)

ns.Command("peek", function(rest)
    local key = string.upper(rest or "")
    if key == "NEXT" then -- the settings window's button: the next key in turn
        local order = { ALT = "CTRL", CTRL = "SHIFT", SHIFT = "NONE", NONE = "ALT" }
        key = order[ns.db.peekKey] or "ALT"
    end
    if key ~= "ALT" and key ~= "CTRL" and key ~= "SHIFT" and key ~= "NONE" then
        ns.Print("Usage: /stealthui peek alt||ctrl||shift||none") return
    end
    ns.db.peekKey = key
    ns.Print("Peek key: " .. key .. ".")
end, "alt||ctrl||shift||none — hold to see everything", 2)

ns.Command("linger", function(rest)
    local n = tonumber(rest)
    if not n then ns.Print("Usage: /stealthui linger <seconds>") return end
    ns.db.linger = math.max(0, n)
    ns.Print("UI stays up for " .. ns.db.linger .. "s after combat.")
end, "<sec> — how long the UI stays after combat", 3)

ns.Command("chat", function()
    ns.db.chat.fade = not ns.db.chat.fade
    ns.Print("Chat fades when quiet: " .. ns.OnOff(ns.db.chat.fade) .. ".")
end, "Fade chat when nothing's happening", 10)

-- === BAR CHECKS ===============================================================
-- If the game ever blocks a protected action because of StealthCombatUI (for example the bar
-- switching to its stealth page), say so in chat, once per action, so it can be fixed.
local blockedSeen = {}   -- StealthCombatUI's, reported straight away
local blockedOther = {}  -- other addons', listed by /stealthui bars
for _, ev in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
    ns.On(ev, function(event, addon, func)
        local key = tostring(func)
        if addon ~= "StealthCombatUI" then
            blockedOther[tostring(addon) .. ": " .. key] = true
            return
        end
        -- Where in StealthCombatUI it came from: the game raises this while the blocked call is
        -- still running, so the call chain leads to it (past this handler and the event dispatch).
        -- An UNKNOWN() block can only be found this way.
        local where
        local ok, stack = pcall(debugstack, 2, 40, 0)
        for file, line in tostring(ok and stack or ""):gmatch("AddOns[/\\]StealthCombatUI[/\\]([%w_]+%.lua)%D+(%d+)") do
            if file ~= "Fader.lua" and file ~= "Core.lua" then where = file .. ":" .. line break end
        end
        ns.db.blockedLog = ns.db.blockedLog or {}
        ns.db.blockedLog[key] = { where = where, t = time(), stack = ok and stack and tostring(stack):sub(1, 600) or nil }
        ns.db.blockedLast = key
        if blockedSeen[key] then return end
        blockedSeen[key] = true
        ns.Print(("|cffff5555The game blocked %s because of StealthCombatUI%s.|r Please tell Claude this line."):format(key,
            where and (" (from " .. where .. ")") or ""))
    end)
end

-- /stealthui bars: what the game thinks your action bar page is right now.
ns.Command("bars", function()
    local function v(fn, ...) if type(fn) ~= "function" then return "n/a" end local ok, r = pcall(fn, ...) return ok and tostring(r) or "error" end
    local b = _G.ActionButton1
    local slot = b and (b.action or (b.GetAttribute and b:GetAttribute("action"))) or "n/a"
    ns.Print(("Bars: stealthed %s, bonus bar %s, page %s, button 1 shows slot %s, override bar %s."):format(
        v(IsStealthed), v(GetBonusBarOffset), v(GetActionBarPage), tostring(slot), v(HasOverrideActionBar)))
    local function list(t) local out = {} for k in pairs(t) do out[#out + 1] = k end table.sort(out) return out end
    local mine, other = list(blockedSeen), list(blockedOther)
    print(#mine == 0 and "  No actions blocked by StealthCombatUI this session."
        or ("  |cffff5555Blocked because of StealthCombatUI:|r " .. table.concat(mine, ", ")))
    print(#other == 0 and "  No actions blocked by other addons either."
        or ("  |cffffaa33Blocked because of other addons:|r " .. table.concat(other, ", ")))
end, "check your action bar page (for stealth bar problems)", 95)
end)
