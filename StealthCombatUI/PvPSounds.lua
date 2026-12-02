-- StealthCombatUI — PvP sounds
-- Plays your own sound files on an honorable kill and when you die in PvP,
-- and on duels: winning plays the kill sound, losing plays the death sound.
--
-- Put the files in the addon's Sounds folder:
--   World of Warcraft\_forever_\Interface\AddOns\StealthCombatUI\Sounds\
-- Default names are honor.ogg and death.ogg (.ogg or .mp3 both work). Use other names with
-- /stealthui pvpsound honor <file> and /stealthui pvpsound death <file>.
-- The game only finds NEW files after a full restart of the client (/reload isn't enough).

local _, ns = ...
ns.Define("PvPSounds", function() -- runs only while this module is on (see Core.lua, MODULES)

local FOLDER = "Interface\\AddOns\\StealthCombatUI\\Sounds\\"
local DEDUPE = 1.5        -- one kill can be reported twice; play once
local PVP_WINDOW = 10     -- a hostile player fighting you this recently makes a death a PvP death

local lastHonor, lastHostile, quietUntil = -100, -100, 0
local warned = {}

local function Play(which)
    local s = ns.db.pvpSounds
    if not s.enabled then return end
    local file = s[which]
    if not file or file == "" then return end
    local willPlay = PlaySoundFile(FOLDER .. file, s.channel or "Master")
    if not willPlay and not warned[file] then
        warned[file] = true
        ns.Print(("Couldn't play Sounds\\%s. Put the file in the addon's Sounds folder and restart the game."):format(file))
    end
end
ns.PlayPvPSound = Play

-- === HONORABLE KILLS ==========================================================

local function HonorKill()
    local now = GetTime()
    if now < quietUntil or now - lastHonor < DEDUPE then return end
    lastHonor = now
    Play("honor")
end

ns.On("PLAYER_PVP_KILLS_CHANGED", HonorKill)
ns.On("CHAT_MSG_COMBAT_HONOR_GAIN", function(_, msg)
    -- Only kills: honor from quests or bonuses comes through here too.
    if ns.Plain(msg) then
        local isKill = (type(HONORABLE_KILL) == "string" and msg:lower():find(HONORABLE_KILL:lower(), 1, true))
            or msg:lower():find("honorable kill", 1, true)
        if not isKill then return end
    end
    HonorKill()
end)

-- The kill count can update on login and loading screens; don't play then.
ns.On("PLAYER_ENTERING_WORLD", function() quietUntil = GetTime() + 5 end)

-- === PVP DEATHS ===============================================================
-- The combat log is closed to addons, so the killer isn't known. A death counts as PvP
-- in a battleground or arena, or when an enemy player was in a fight near you just before.

local function IsHostilePlayerFighting(unit)
    local ok, result = pcall(function()
        if not UnitExists(unit) or not UnitIsPlayer(unit) or not UnitCanAttack("player", unit) then return false end
        local fighting = UnitAffectingCombat(unit)
        return not ns.IsSecret(fighting) and fighting and true or false
    end)
    return ok and result
end

local function ScanForEnemies()
    if IsHostilePlayerFighting("target") or IsHostilePlayerFighting("focus") then
        lastHostile = GetTime() return
    end
    if C_NamePlate and C_NamePlate.GetNamePlates then
        for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
            local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            if unit and IsHostilePlayerFighting(unit) then lastHostile = GetTime() return end
        end
    end
end

local scanner
ns.On("PLAYER_REGEN_DISABLED", function()
    ScanForEnemies()
    if not scanner then scanner = C_Timer.NewTicker(0.5, ScanForEnemies) end
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    if scanner then scanner:Cancel(); scanner = nil end
end)

local function InPvPInstance()
    local _, kind = IsInInstance()
    return kind == "pvp" or kind == "arena"
end

ns.On("PLAYER_DEAD", function()
    ScanForEnemies()
    if InPvPInstance() or GetTime() - lastHostile < PVP_WINDOW then Play("death") end
end)

-- === DUELS ====================================================================
-- Win a duel: the kill sound. Lose (or flee) one: the death sound. The game announces the
-- result in a system message ("A has defeated B in a duel", "B has fled from A in a duel").

-- Turn a game text like "%1$s has defeated %2$s in a duel" into a pattern, remembering
-- which capture is which numbered name (some languages put them in a different order).
local function Compile(fmt)
    if type(fmt) ~= "string" then return nil end
    local order, n = {}, 0
    -- 1) swap each %s / %1$s for a marker and note its number, 2) escape the rest,
    -- 3) turn the markers into captures.
    local marked = fmt:gsub("%%(%d*)%$?s", function(num)
        n = n + 1
        order[n] = tonumber(num) or n
        return "\001"
    end)
    marked = marked:gsub("([%(%)%.%+%-%*%?%[%]%^%$%%])", "%%%1")
    return { pattern = "^" .. marked:gsub("\001", "(.+)") .. "$", order = order }
end

local DUEL_TEXTS = {}
for _, name in ipairs({ "DUEL_WINNER_KNOCKOUT", "DUEL_WINNER_RETREAT" }) do
    local c = Compile(_G[name])
    if c then table.insert(DUEL_TEXTS, c) end
end

-- Returns winner, loser if the message is a duel result.
local function ParseDuel(msg)
    for _, c in ipairs(DUEL_TEXTS) do
        local caps = { msg:match(c.pattern) }
        if #caps > 0 then
            local args = {}
            for i, pos in ipairs(c.order) do args[pos] = caps[i] end
            return args[1], args[2] -- %1$s is always the winner, %2$s the loser
        end
    end
end

local function IsMe(name)
    if not ns.Plain(name) then return false end
    name = name:gsub("%-", " "):lower()
    local first = (UnitName("player") or ""):lower()
    local full = (ns.UnitIdentity and ns.UnitIdentity("player") or first):lower()
    return name == first or name == full
end

ns.On("CHAT_MSG_SYSTEM", function(_, msg)
    if not ns.Plain(msg) or not ns.db.pvpSounds.duels then return end
    local winner, loser = ParseDuel(msg)
    if not winner then return end
    if IsMe(winner) then Play("honor") elseif IsMe(loser) then Play("death") end
end)

-- === COMMANDS =================================================================

ns.Command("pvpsound", function(rest)
    local sub, arg = string.match(rest or "", "^(%S*)%s*(.-)$")
    sub = string.lower(sub or "")
    local s = ns.db.pvpSounds
    if sub == "test" then
        local which = (arg == "death") and "death" or "honor"
        warned[s[which]] = nil
        ns.Print("Playing the " .. which .. " sound (Sounds\\" .. s[which] .. ")...")
        Play(which)
    elseif (sub == "honor" or sub == "death") and arg ~= "" then
        s[sub] = arg
        warned[arg] = nil
        ns.Print(("The %s sound is now Sounds\\%s."):format(sub, arg))
    elseif sub == "duels" then
        s.duels = not s.duels
        ns.Print("Sounds for duels (win = kill sound, lose = death sound): " .. ns.OnOff(s.duels) .. ".")
    elseif sub == "on" or sub == "off" then
        s.enabled = (sub == "on")
        ns.Print("PvP sounds: " .. ns.OnOff(s.enabled) .. ".")
    else
        ns.Print("PvP sounds play your own files from the addon's Sounds folder:")
        print("  Honorable kill: |cffffd100Sounds\\" .. s.honor .. "|r   PvP death: |cffffd100Sounds\\" .. s.death .. "|r")
        print("  |cffffd100/stealthui pvpsound test honor||death|r — hear it")
        print("  |cffffd100/stealthui pvpsound honor <file>|r / |cffffd100death <file>|r — use another file name")
        print("  |cffffd100/stealthui pvpsound duels|r — win a duel = kill sound, lose = death sound: " .. ns.OnOff(s.duels))
        print("  |cffffd100/stealthui pvpsound on||off|r — now " .. ns.OnOff(s.enabled))
        print("  |cff8c8c8cNew files need a full game restart before they can play.|r")
    end
end, "Your own sounds on honorable kills, PvP deaths and duels (test, honor, death, duels)", 70)
end)
