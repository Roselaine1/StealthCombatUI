-- StealthCombatUI — Wisp
-- A floating 3D wisp over the heads of people you regularly have contact with, and
-- (optionally) twinkling glints over friendly NPCs.
--
-- The game only lets addons put things over a character's head through their nameplate,
-- so friendly nameplates must be on (/stealthui wisp nameplates). With "quiet plates",
-- friendly player nameplates are made invisible for everyone who isn't a contact, so the
-- only thing you see over people's heads is the wisp.

local _, ns = ...
ns.Define("Wisp", function() -- runs only while this module is on (see Core.lua, MODULES)
local IsSafeFrame, Plain, Print = ns.IsSafeFrame, ns.Plain, ns.Print

local WISP_GLOW_COLOR = { 0.30, 0.70, 1.00 }
local WISP_CORE_COLOR = { 0.75, 0.92, 1.00 }
local GLINT_COLOR = { 1.00, 0.84, 0.45 }
local INTERACTION_COOLDOWN = 600       -- a conversation or group counts once per 10 minutes
local FORGET_AFTER = 60 * 24 * 60 * 60 -- forget never-promoted strangers after 60 days

-- 3D models are creature "display IDs", the numbers Wowhead's 3D viewer uses.
local WISP_MODELS = { wisp = 10045, forest = 12432, ancient = 17607, summer = 16587 }

local friendNames, guildNames = {}, {}
local orbs, glints = {}, {} -- [nameplate] = frame

-- === NAMES ON WOW: FOREVER ====================================================
-- No realms: every character has a first name and a surname, and the pair is unique.
-- The game hands the same person to addons as "Rose Laine", "Rose-Laine" (surname where
-- the realm used to be) or just "Rose", so everyone is stored as "rose laine", and a
-- record with only a first name still matches.

local function FullName(name)
    if not Plain(name) then return nil end
    name = name:gsub("%-", " "):gsub("%s+", " "):match("^%s*(.-)%s*$")
    return name ~= "" and name or nil
end

local function Key(name)
    name = FullName(name)
    return name and string.lower(name) or nil
end

-- "First Surname" for a unit token, or nil if unknown or secret.
local function UnitIdentity(unit)
    if not unit or not UnitExists(unit) then return nil end
    local name, surname = (UnitFullName or UnitName)(unit)
    if not Plain(name) or name == UNKNOWNOBJECT then return nil end
    if Plain(surname) then return FullName(name .. " " .. surname) end
    return FullName(name)
end
ns.UnitIdentity = UnitIdentity

local function Lookup(t, key)
    if t[key] then return t[key] end
    local first = key:match("^(%S+)")
    return first ~= key and t[first] or nil
end

local function IsContact(key)
    local w = ns.db.wisp
    if not key or w.blocked[key] then return false end
    local c = Lookup(w.contacts, key)
    if c and c.manual then return true end
    if w.friends and Lookup(friendNames, key) then return true end
    if w.guild and Lookup(guildNames, key) then return true end
    local threshold = w.autoThreshold or 0
    return threshold > 0 and c ~= nil and (c.score or 0) >= threshold
end

-- === THE ORB ==================================================================

local function ApplyWispModel(orb)
    local id = ns.db.wisp.model or 0
    if id > 0 and orb.model and orb.model.displayID == id then return end
    orb.core:SetShown(true) -- the 2D core stays until the 3D model has actually loaded
    if id <= 0 then
        if orb.model then orb.model:Hide(); orb.model.displayID = nil end
        orb.glow:SetAlpha(1)
        return
    end
    if not orb.model then
        local m = CreateFrame("PlayerModel", nil, orb)
        m:SetSize(56, 56)
        m:SetPoint("CENTER", orb, "CENTER", 0, 4)
        -- Models forget what they show when hidden, so set it again each time.
        m:SetScript("OnShow", function(self)
            if self.displayID then pcall(self.SetDisplayInfo, self, self.displayID) end
        end)
        m:SetScript("OnModelLoaded", function(self)
            self:SetCamDistanceScale(1.6)
            self:SetFacing(0)
            orb.core:Hide()
        end)
        orb.model = m
    end
    orb.model.displayID = id
    orb.model:Show()
    pcall(orb.model.SetDisplayInfo, orb.model, id)
    orb.glow:SetAlpha(0.5)
end

local function CreateOrb(plate)
    local orb = CreateFrame("Frame", nil, plate)
    orb:SetSize(20, 20)
    orb:SetPoint("BOTTOM", plate, "TOP", 0, 4)

    local glow = orb:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture("Interface\\Cooldown\\star4")
    glow:SetSize(42, 42)
    glow:SetPoint("CENTER")
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(unpack(WISP_GLOW_COLOR))

    local core = orb:CreateTexture(nil, "ARTWORK")
    core:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
    core:SetSize(11, 11)
    core:SetPoint("CENTER")
    core:SetBlendMode("ADD")
    core:SetVertexColor(unpack(WISP_CORE_COLOR))

    local bob = orb:CreateAnimationGroup()          -- gentle up-and-down float
    bob:SetLooping("BOUNCE")
    local move = bob:CreateAnimation("Translation")
    move:SetOffset(0, 6); move:SetDuration(1.4); move:SetSmoothing("IN_OUT")
    bob:Play()

    local spin = glow:CreateAnimationGroup()        -- slowly turning sparkle
    spin:SetLooping("REPEAT")
    local turn = spin:CreateAnimation("Rotation")
    turn:SetDegrees(-360); turn:SetDuration(9)
    spin:Play()

    local pulse = glow:CreateAnimationGroup()       -- soft breathing glow
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.45); fade:SetToAlpha(0.9); fade:SetDuration(1.8); fade:SetSmoothing("IN_OUT")
    pulse:Play()

    orb.glow, orb.core = glow, core
    ApplyWispModel(orb)
    orbs[plate] = orb
    return orb
end

local function CreateNPCGlint(plate)
    local g = ns.CreateGlint(plate, GLINT_COLOR, 26)
    g:SetPoint("CENTER", plate, "CENTER", 0, 8)
    glints[plate] = g
    return g
end

-- Friendly, alive, not a player and not a pet. Neutral critters don't count.
local function IsFriendlyNPC(unit)
    return not UnitIsPlayer(unit) and UnitIsFriend("player", unit)
        and not UnitPlayerControlled(unit) and not UnitIsDead(unit)
end

local quietPlates = {} -- kept here rather than written onto Blizzard's nameplates
local function SetQuiet(plate, quiet)
    local uf = plate.UnitFrame
    if not IsSafeFrame(uf) then return end
    if quiet then
        uf:SetAlpha(0)
        quietPlates[plate] = true
    elseif quietPlates[plate] then
        uf:SetAlpha(1) -- only restore plates we hid, so other nameplate addons are left alone
        quietPlates[plate] = nil
    end
end

-- === NAMEPLATES ===============================================================

local function UpdatePlate(unit)
    if not C_NamePlate then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not IsSafeFrame(plate) then return end
    local w = ns.db.wisp

    -- nameplates draw over everything, the AFK screen too: nothing of ours on them while it's up
    local away = ns.AFKScreenShown and ns.AFKScreenShown()
    local isOtherPlayer = UnitIsPlayer(unit) and not UnitIsUnit(unit, "player")
    local isContact = not away and w.enabled and isOtherPlayer and IsContact(Key(UnitIdentity(unit)))
    if isContact then
        (orbs[plate] or CreateOrb(plate)):Show()
    elseif orbs[plate] then
        orbs[plate]:Hide()
    end

    local isGlintNPC = not away and ns.db.sparkles.npcs and IsFriendlyNPC(unit)
    if isGlintNPC then
        (glints[plate] or CreateNPCGlint(plate)):Show()
    elseif glints[plate] then
        glints[plate]:Hide()
    end

    -- while away, every plate we may touch goes quiet too, so no names show through the screen
    SetQuiet(plate, away or isGlintNPC or (w.enabled and w.quietPlates and isOtherPlayer
        and UnitIsFriend("player", unit) and not isContact))
end

-- Unit details can be secret in combat and instances; one bad plate must not break the rest.
local function SafeUpdatePlate(unit) pcall(UpdatePlate, unit) end

local function ClearPlate(unit)
    if not C_NamePlate then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not IsSafeFrame(plate) then return end
    if orbs[plate] then orbs[plate]:Hide() end
    if glints[plate] then glints[plate]:Hide() end
    SetQuiet(plate, false) -- nameplates are reused for other units
end

local function RefreshAllPlates()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit then SafeUpdatePlate(unit) end
    end
end
ns.RefreshAllPlates = RefreshAllPlates

-- === CONTACTS =================================================================

local function RebuildFriends()
    wipe(friendNames)
    pcall(function()
        if C_FriendList and C_FriendList.GetNumFriends then
            for i = 1, C_FriendList.GetNumFriends() do
                local info = C_FriendList.GetFriendInfoByIndex(i)
                local key = info and Key(info.name)
                if key then friendNames[key] = true end
            end
        end
    end)
    -- Battle.net friends online in WoW right now (most friends on the modern client).
    pcall(function()
        if not (BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo) then return end
        for i = 1, (BNGetNumFriends()) or 0 do
            local game = (C_BattleNet.GetFriendAccountInfo(i) or {}).gameAccountInfo
            if game and game.isOnline and game.clientProgram == BNET_CLIENT_WOW then
                local key = Key(game.characterName)
                if key then friendNames[key] = true end
            end
        end
    end)
end

local function RebuildGuild()
    wipe(guildNames)
    pcall(function()
        if IsInGuild() and GetNumGuildMembers then
            for i = 1, GetNumGuildMembers() do
                local key = Key((GetGuildRosterInfo(i)))
                if key then guildNames[key] = true end
            end
        end
    end)
end

-- A whisper, group or trade. Each person earns at most one point per 10 minutes, so it
-- takes contact on several separate occasions before their wisp appears.
local function NoteInteraction(name)
    local key = Key(name)
    if not key or key == Key(UnitIdentity("player")) then return end
    local contacts = ns.db.wisp.contacts
    local c = contacts[key]
    if not c then
        c = { name = FullName(name), score = 0, counted = 0 }
        contacts[key] = c
    end
    local now = time()
    c.last = now
    if now - (c.counted or 0) >= INTERACTION_COOLDOWN then
        local wasContact = IsContact(key)
        c.score = (c.score or 0) + 1
        c.counted = now
        if not wasContact and IsContact(key) then
            Print("Your wisp now follows |cff66ccff" .. c.name .. "|r.")
            RefreshAllPlates()
        end
    end
end

local currentGroup = {}
local function ScanGroup()
    local seen = {}
    local raid = IsInRaid()
    local count = (GetNumGroupMembers() or 0) - (raid and 0 or 1)
    for i = 1, count do
        local unit = (raid and "raid" or "party") .. i
        if UnitExists(unit) and UnitIsPlayer(unit) and not UnitIsUnit(unit, "player") then
            local name = UnitIdentity(unit)
            local key = Key(name)
            if key then
                seen[key] = true
                if not currentGroup[key] then NoteInteraction(name) end
            end
        end
    end
    currentGroup = seen
end

local function ForgetStrangers()
    local cutoff = time() - FORGET_AFTER
    for key, c in pairs(ns.db.wisp.contacts) do
        if not c.manual and (c.last or 0) < cutoff and not IsContact(key) then
            ns.db.wisp.contacts[key] = nil
        end
    end
end

-- === EVENTS ===================================================================

local friendRebuildPending = false
ns.On("NAME_PLATE_UNIT_ADDED", function(_, unit) SafeUpdatePlate(unit) end)
ns.On("NAME_PLATE_UNIT_REMOVED", function(_, unit) ClearPlate(unit) end)
ns.On("FRIENDLIST_UPDATE", function() RebuildFriends(); RefreshAllPlates() end)
ns.On("GUILD_ROSTER_UPDATE", function() RebuildGuild(); RefreshAllPlates() end)
ns.On("BN_FRIEND_INFO_CHANGED", function()
    if friendRebuildPending then return end -- fires in bursts: rebuild once, a moment later
    friendRebuildPending = true
    C_Timer.After(2, function()
        friendRebuildPending = false
        RebuildFriends(); RefreshAllPlates()
    end)
end)
ns.On("CHAT_MSG_WHISPER", function(_, _, sender) NoteInteraction(sender) end)
ns.On("CHAT_MSG_WHISPER_INFORM", function(_, _, target) NoteInteraction(target) end)
ns.On("GROUP_ROSTER_UPDATE", ScanGroup)
ns.On("TRADE_SHOW", function() NoteInteraction(UnitIdentity("npc")) end) -- "npc" = trade partner

ns.On("PLAYER_ENTERING_WORLD", function(_, isLogin, isReload)
    if not (isLogin or isReload) then return end
    if C_FriendList and C_FriendList.ShowFriends then C_FriendList.ShowFriends() end
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster()
    elseif GuildRoster then GuildRoster() end
    ForgetStrangers()
    currentGroup = {}
    ScanGroup()
end)

-- Friendly NPC nameplates have to be on for NPC glints to have somewhere to sit.
-- We remember whether we switched them on, so turning glints off puts things back.
function ns.SetNPCGlints(on)
    if InCombatLockdown() then Print("Can't change nameplate settings in combat.") return end
    local s = ns.db.sparkles
    s.npcs = on
    if on then
        if ns.GetSetting("nameplateShowFriendlyNPCs") ~= "1" then
            ns.ChangeSetting("nameplateShowFriendlyNPCs", "1")
            s.setNPCPlates = true
        end
        if ns.GetSetting("nameplateShowFriends") ~= "1" then ns.ChangeSetting("nameplateShowFriends", "1") end
    elseif s.setNPCPlates then
        ns.ChangeSetting("nameplateShowFriendlyNPCs", "0")
        s.setNPCPlates = false
    end
    RefreshAllPlates()
end

-- === COMMANDS =================================================================

ns.Command("wisp", function(rest)
    local sub, arg = string.match(rest or "", "^(%S*)%s*(.-)$")
    sub = string.lower(sub or "")
    local w = ns.db.wisp

    if sub == "add" or sub == "target" then
        local name = (sub == "target") and (UnitIsPlayer("target") and UnitIdentity("target")) or arg
        local key = Key(name)
        if not key then Print("Usage: /stealthui wisp add <name>, or target a player and use /stealthui wisp target") return end
        w.blocked[key] = nil
        w.contacts[key] = w.contacts[key] or { score = 0, counted = 0 }
        w.contacts[key].manual = true
        w.contacts[key].name = FullName(name)
        w.contacts[key].last = time()
        Print("Your wisp now follows |cff66ccff" .. FullName(name) .. "|r.")
    elseif sub == "remove" then
        local key = Key(arg)
        if not key then Print("Usage: /stealthui wisp remove <name>") return end
        w.contacts[key] = nil
        w.blocked[key] = true
        Print("Your wisp will ignore |cff66ccff" .. arg .. "|r. (Add someone by name, in Wisps settings, undoes it.)")
    elseif sub == "list" then
        local names = {}
        for key, c in pairs(w.contacts) do
            if IsContact(key) then table.insert(names, (c.name or key) .. (c.manual and "*" or "")) end
        end
        table.sort(names)
        Print("Wisp contacts (* = added by you; friends and guild also count): "
            .. (#names > 0 and table.concat(names, ", ") or "none yet"))
    elseif sub == "friends" then
        w.friends = not w.friends
        Print("Friends list counts as contacts: " .. ns.OnOff(w.friends))
    elseif sub == "guild" then
        w.guild = not w.guild
        Print("Guild members count as contacts: " .. ns.OnOff(w.guild))
    elseif sub == "auto" then
        local n = tonumber(arg)
        if not n then Print("Usage: /stealthui wisp auto <number>  (0 turns automatic contacts off)") return end
        w.autoThreshold = math.max(0, math.floor(n))
        Print("Automatic contacts after " .. w.autoThreshold .. " separate occasions" .. (w.autoThreshold == 0 and " (off)." or "."))
    elseif sub == "quiet" then
        w.quietPlates = not w.quietPlates
        Print("Hide friendly nameplates of non-contacts: " .. ns.OnOff(w.quietPlates))
    elseif sub == "nameplates" then
        if InCombatLockdown() then Print("Can't change nameplate settings in combat.") return end
        ns.ChangeSetting("nameplateShowFriends", "1")
        Print("Friendly nameplates turned on. Wisps can now appear over your contacts.")
    elseif sub == "model" then
        local choice = string.lower(arg or "")
        if choice == "next" then -- the settings window's button: the next look in turn
            local order, at = { "wisp", "forest", "ancient", "summer", "off" }, 0
            for n, name in ipairs(order) do if (WISP_MODELS[name] or 0) == (w.model or 0) then at = n end end
            choice = order[at % #order + 1]
        end
        local id = WISP_MODELS[choice] or tonumber(choice) or (choice == "off" and 0) or nil
        if not id then
            Print("Usage: /stealthui wisp model wisp||forest||ancient||summer||off, or any creature display ID")
            return
        end
        w.model = math.max(0, math.floor(id))
        for _, orb in pairs(orbs) do ApplyWispModel(orb) end
        Print("Wisp look: " .. (w.model > 0 and ("3D model " .. w.model) or "2D orb") .. ".")
    elseif sub == "on" or sub == "off" then
        w.enabled = (sub == "on")
        Print("Wisp orbs: " .. ns.OnOff(w.enabled))
    else
        Print("Wisp commands:")
        ns.Help("  |cffffd100/stealthui wisp target|r — follow the player you're targeting")
        ns.Help("  |cffffd100/stealthui wisp add <name>|r / |cffffd100remove <name>|r / |cffffd100list|r")
        ns.Help("  |cffffd100/stealthui wisp friends|r / |cffffd100guild|r — toggle whether they count")
        ns.Help("  |cffffd100/stealthui wisp auto <n>|r — contact after n occasions (now " .. w.autoThreshold .. ")")
        ns.Help("  |cffffd100/stealthui wisp quiet|r — toggle hiding other friendly nameplates")
        ns.Help("  |cffffd100/stealthui wisp nameplates|r — turn on friendly nameplates (required)")
        ns.Help("  |cffffd100/stealthui wisp model wisp||forest||ancient||summer||off|r — the wisp's look (now "
            .. (w.model > 0 and w.model or "2D orb") .. ")")
        ns.Help("  |cffffd100/stealthui wisp on|r / |cffffd100off|r")
        return
    end
    RefreshAllPlates()
end, "Wisp contact orb commands", 30)
end)
