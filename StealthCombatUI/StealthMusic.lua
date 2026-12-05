-- StealthCombatUI — Stealth soundtrack
-- Sneaking music while you're stealthed (Stealth, Prowl or Shadowmeld): it takes the place of
-- the zone music, loops as long as you stay stealthed, and stops the moment you leave stealth.
-- If something knocks you out of stealth into a fight, an alert sting plays, then about 20
-- seconds of alert music, then the zone music again. Breaking stealth yourself (an opener, any
-- ability, starting to swing) plays no alert.
--
-- The included stealth.ogg, alert.ogg and alertphase.ogg are original pieces made for this addon
-- (tools/music has the scripts that made them). To use your own, put the file in the addon's
-- Sounds folder and type /stealthui stealthmusic file <name> (or alert <name>), then fully
-- restart the game: it only finds new files at start-up.
-- The music plays at your Music volume, so Music needs to be on in the game's Sound settings.

local _, ns = ...
ns.Define("StealthMusic", function() -- runs only while this module is on (see Core.lua, MODULES)

local FOLDER = "Interface\\AddOns\\StealthCombatUI\\Sounds\\"
local START_DELAY = 0.3   -- a quick stealth/unstealth doesn't start the music
local SPOTTED_WINDOW = 0.4 -- in a fight this soon after stealth ends, and not by your doing: spotted

local ALERT_LENGTH = 20.4 -- seconds of alertphase.ogg: stopped in its silent last moment, before it would loop

local playing = false     -- the stealth music
local alerting = false    -- the alert music after you were spotted
local generation = 0       -- cancels a pending start or stop when stealth changes again
local warnedMusicOff = false

local function DB() return ns.db.stealthMusic end

local function Stealthed()
    local ok, v = pcall(IsStealthed)
    return ok and not ns.IsSecret(v) and v and true or false
end

local function InCombat()
    local v = UnitAffectingCombat("player")
    return not ns.IsSecret(v) and v and true or false
end

local function Start()
    if playing then return end
    playing, alerting = true, false
    PlayMusic(FOLDER .. (DB().file or "stealth.ogg"))
    if not warnedMusicOff and GetCVar and GetCVar("Sound_EnableMusic") == "0" then
        warnedMusicOff = true
        ns.Print("Stealth soundtrack: music is off in the game's Sound settings, so you won't hear it.")
    end
end

local function Stop()
    if not playing then return end
    playing = false
    StopMusic() -- the zone music comes back by itself
end

local function Alert()
    local db = DB()
    if not db.alert then return end
    if db.alertFile and db.alertFile ~= "" then PlaySoundFile(FOLDER .. db.alertFile, "Master") end
    if db.alertMusic and db.alertMusicFile and db.alertMusicFile ~= "" then
        alerting = true
        generation = generation + 1
        local mine = generation
        PlayMusic(FOLDER .. db.alertMusicFile)
        C_Timer.After(ALERT_LENGTH, function()
            if mine == generation and alerting then alerting = false; StopMusic() end
        end)
    end
end
ns.StealthAlert = Alert

-- Who broke stealth? Anything you do yourself (an opener, any spell, starting to swing) counts
-- as you; being knocked out of stealth into a fight without having done anything is being spotted.
local OWN_ACTION = 1.0     -- an action of yours this soon before stealth ended: you broke it
local ownActionAt = -100
local brokeAt = nil        -- when stealth ended while the music played, until it's decided

local function Decide()
    local at = brokeAt
    brokeAt = nil
    if not at or Stealthed() or not InCombat() then return end
    if ownActionAt >= at - OWN_ACTION then return end -- you attacked: no alert
    Alert()
end

local function Check()
    if not DB().enabled then Stop() return end
    generation = generation + 1
    local mine = generation
    if Stealthed() then
        brokeAt = nil
        if playing then return end
        C_Timer.After(START_DELAY, function()
            if mine == generation and Stealthed() then Start() end
        end)
    elseif playing then
        Stop() -- out of stealth: the music stops at once
        brokeAt = GetTime()
        -- a moment to see whether you're in a fight, and whether it was your doing
        C_Timer.After(SPOTTED_WINDOW, function() if mine == generation then Decide() end end)
    end
end
ns.CheckStealthMusic = Check
ns.StealthMusicPlaying = function() return playing, alerting end

local function OwnAction(_, unit)
    if unit == nil or unit == "player" then ownActionAt = GetTime() end
end
for _, ev in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_CHANNEL_START" }) do
    ns.On(ev, OwnAction)
end
ns.On("PLAYER_ENTER_COMBAT", function() ownActionAt = GetTime() end) -- you started auto-attacking

ns.On("UPDATE_STEALTH", Check)
ns.On("PLAYER_ENTERING_WORLD", function() playing = false; Check() end) -- a loading screen ends any music

ns.Command("stealthmusic", function(rest)
    local db = DB()
    local cmd, arg = (rest or ""):match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if cmd == "file" and arg ~= "" then
        db.file = arg; if playing then playing = false; Start() end
        ns.Print(("Stealth music: Sounds\\%s. New files need a full game restart."):format(arg))
    elseif cmd == "alertmusic" and arg ~= "" then
        if arg:lower() == "off" then db.alertMusic = false; ns.Print("Alert music off: just the sting.")
        elseif arg:lower() == "on" then db.alertMusic = true; ns.Print("Alert music on.")
        else db.alertMusicFile = arg; db.alertMusic = true; ns.Print(("Alert music: Sounds\\%s."):format(arg)) end
    elseif cmd == "alert" and arg ~= "" then
        if arg:lower() == "off" then db.alert = false; ns.Print("Alert sting off.")
        elseif arg:lower() == "on" then db.alert = true; ns.Print("Alert sting on.")
        else db.alertFile = arg; db.alert = true; ns.Print(("Alert sting: Sounds\\%s."):format(arg)) end
    elseif cmd == "test" then
        if playing then Stop(); ns.Print("Stopped.") else Start(); ns.Print("Playing the stealth music. /stealthui stealthmusic test again to stop.") end
    elseif cmd == "testalert" then
        Alert()
    else
        ns.Print(("Stealth soundtrack: %s. Music: Sounds\\%s. Alert sting: %s (Sounds\\%s)."):format(ns.OnOff(db.enabled),
            db.file or "stealth.ogg", ns.OnOff(db.alert), db.alertFile or "alert.ogg"))
        print("  |cffffd100/stealthui stealthmusic test|r / |cffffd100testalert|r — hear them now")
        print("  |cffffd100/stealthui stealthmusic file <name>|r — your own music from the Sounds folder")
        print("  |cffffd100/stealthui stealthmusic alert <name>||on||off|r — the sting when you're spotted")
        print("     included: alert_blade.ogg (default), alert_orchestra.ogg, alert_impact.ogg")
        print("  |cffffd100/stealthui stealthmusic alertmusic <name>||on||off|r — the 20 seconds of alert music after it")
    end
end, "sneaking music while stealthed, and an alert sting when you're spotted", 6)

end)
