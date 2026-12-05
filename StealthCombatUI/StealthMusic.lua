-- StealthCombatUI — Stealth soundtrack
-- Music while you're stealthed (Stealth, Prowl or Shadowmeld): it takes the place of the zone
-- music, loops as long as you stay stealthed, and stops the moment you leave stealth.
--
-- The included stealth.ogg is an original piece made for this addon (tools/music has the
-- scripts that made it). To use your own, put the file in the addon's Sounds folder with a
-- name starting with my_ (those never get uploaded), type /stealthui stealthmusic file <name>,
-- then fully restart the game: it only finds new files at start-up.
-- The music plays at your Music volume, so Music needs to be on in the game's Sound settings.

local _, ns = ...
ns.Define("StealthMusic", function() -- runs only while this module is on (see Core.lua, MODULES)

local FOLDER = "Interface\\AddOns\\StealthCombatUI\\Sounds\\"
local START_DELAY = 0.3   -- a quick stealth/unstealth doesn't start the music

local playing = false
local generation = 0       -- cancels a pending start when stealth changes again
local warnedMusicOff = false

local function DB() return ns.db.stealthMusic end

local function Stealthed()
    local ok, v = pcall(IsStealthed)
    return ok and not ns.IsSecret(v) and v and true or false
end

local function Start()
    if playing then return end
    playing = true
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

local function Check()
    if not DB().enabled then Stop() return end
    generation = generation + 1
    local mine = generation
    if Stealthed() then
        if playing then return end
        C_Timer.After(START_DELAY, function()
            if mine == generation and Stealthed() then Start() end
        end)
    else
        Stop() -- out of stealth: the music stops at once
    end
end
ns.CheckStealthMusic = Check
ns.StealthMusicPlaying = function() return playing end

ns.On("UPDATE_STEALTH", Check)
ns.On("PLAYER_ENTERING_WORLD", function() playing = false; Check() end) -- a loading screen ends any music

ns.Command("stealthmusic", function(rest)
    local db = DB()
    local cmd, arg = (rest or ""):match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if cmd == "file" and arg ~= "" then
        db.file = arg; if playing then playing = false; Start() end
        ns.Print(("Stealth music: Sounds\\%s. New files need a full game restart."):format(arg))
    elseif cmd == "test" then
        if playing then Stop(); ns.Print("Stopped.") else Start(); ns.Print("Playing the stealth music. /stealthui stealthmusic test again to stop.") end
    else
        ns.Print(("Stealth soundtrack: %s. Music: Sounds\\%s."):format(ns.OnOff(db.enabled), db.file or "stealth.ogg"))
        print("  |cffffd100/stealthui stealthmusic test|r — hear it now (again to stop)")
        print("  |cffffd100/stealthui stealthmusic file <name>|r — your own music from the Sounds folder (name it my_...)")
    end
end, "music while you're stealthed", 6)

end)
