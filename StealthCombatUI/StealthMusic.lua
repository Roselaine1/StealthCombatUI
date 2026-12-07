-- StealthCombatUI — Stealth soundtrack
-- Music while you're stealthed (Stealth, Prowl or Shadowmeld): it takes the place of the zone
-- music, loops as long as you stay stealthed, and stops the moment you leave stealth.
--
-- The alert: if something knocks you out of stealth into a fight (not when you open on a mob
-- yourself), your alert sound plays, then your alert music until you drop combat, then the zone music.
--
-- Evasion: use the rogue's Evasion and your theme (my_evasion.ogg) plays, looping, while Evasion
-- lasts (or until the fight ends: /stealthui stealthmusic evasion fight), then the zone music.
-- In a fight the game may hide which spell you cast, so it also watches for Evasion itself: its
-- buff on you, or your dodge past 50%.
-- The addon doesn't include alert sounds: put your own in the Sounds folder as my_alert.ogg and
-- my_alertphase.ogg (or set other names). Without them, nothing plays.
--
-- Use your own: put it in the addon's Sounds folder as my_stealth.ogg (or .mp3; files starting with
-- my_ never get uploaded) and fully restart the game: it only finds new files at start-up. It's
-- picked up by itself. Without a file, nothing plays and the zone music carries on.
-- The music plays on the game's Music channel, so Music needs to be on in the game's Sound settings. How loud: the
-- "Volume of these sounds" slider (see VOLUME below).

local _, ns = ...

-- === VOLUME ====================================================================
-- The game has no volume per sound file. So while the stealth music, the alert or the AFK music
-- plays, the game's Music volume is set to your slider (Options: "Volume of these sounds"), and put
-- back the moment they stop. If you change the game's Music volume yourself meanwhile, yours stays.
local volumeUsers = {}   -- [who] = true while that sound plays

-- The game may refuse a settings change mid-fight. The music must play all the same (at whatever
-- the Music volume is), so a refusal is kept for /stealthui stealthmusic check, never raised.
local function SetMusicVolume(v)
    local ok, err = pcall(SetCVar, "Sound_MusicVolume", v)
    if not ok then ns.musicVolumeRefused = tostring(err) end
    return ok
end

local function SetOurVolume()
    local db = ns.db.stealthMusic
    local want = tonumber(db.volume)
    if not want or not (GetCVar and SetCVar) then return end
    local now = GetCVar("Sound_MusicVolume")
    if db.savedMusicVolume == nil or (db.setMusicVolume and tonumber(now) ~= tonumber(db.setMusicVolume)) then
        db.savedMusicVolume = now -- yours, to put back afterwards
    end
    db.setMusicVolume = ("%.2f"):format(want)
    SetMusicVolume(db.setMusicVolume)
end

local function PutVolumeBack()
    local db = ns.db and ns.db.stealthMusic
    if not db or db.savedMusicVolume == nil or not (GetCVar and SetCVar) then return end
    local now = GetCVar("Sound_MusicVolume")
    if db.setMusicVolume == nil or tonumber(now) == tonumber(db.setMusicVolume) then
        SetMusicVolume(db.savedMusicVolume)
    end
    db.savedMusicVolume, db.setMusicVolume = nil, nil
end

-- who = "stealth", "alert" or "afk"; on = it's playing now.
function ns.OurMusicVolume(who, on)
    volumeUsers[who] = on and true or nil
    if next(volumeUsers) then SetOurVolume() else PutVolumeBack() end
end
-- The slider moved: heard straight away if one of them is playing.
function ns.ApplyOurVolume() if next(volumeUsers) then SetOurVolume() end end

ns.On("PLAYER_LOGIN", function()
    PutVolumeBack() -- the game closed while one was playing
    local db = ns.db.stealthMusic
    if db.volume == nil and GetCVar then db.volume = tonumber(GetCVar("Sound_MusicVolume")) or 1 end -- starts at your Music volume
end)
ns.On("PLAYER_LOGOUT", function() volumeUsers = {}; PutVolumeBack() end) -- /reload and logging out

ns.Define("StealthMusic", function() -- runs only while this module is on (see Core.lua, MODULES)

local FOLDER = "Interface\\AddOns\\StealthCombatUI\\Sounds\\"
local START_DELAY = 0.3   -- a quick stealth/unstealth doesn't start the music

local SPOTTED_WINDOW = 3   -- a fight starting this soon after stealth ends, not by your doing: spotted
local OWN_ACTION = 1.0     -- an action of yours this soon before stealth ended: you broke it

local playing = false
local alerting = false
local generation = 0       -- cancels a pending start when stealth changes again
local ownActionAt, brokeAt = -100, nil
local warnedMusicOff = false
local alertToken = 0       -- which alert the volume is held for
local evading = false      -- your Evasion theme is playing
local evasionToken = 0

local function DB() return ns.db.stealthMusic end

-- What the Evasion theme saw lately, for /stealthui stealthmusic check (finding out why it's silent).
local evasionLog = {}
local castsSeen, castsHidden = 0, 0
local function Note(text)
    table.insert(evasionLog, { at = GetTime(), text = text })
    while #evasionLog > 10 do table.remove(evasionLog, 1) end
end

-- Anything else that changes the music while your theme plays (another addon, another part of this
-- one, the game's own UI) is noted with who did it: the first addon file on the call's stack.
local ourMusicCall = false
local function WhoCalled()
    local ok, stack = pcall(debugstack, 3)
    if not ok or type(stack) ~= "string" then return "?" end
    for file in stack:gmatch("AddOns[/\\]([^:\"%]]-%.lua)") do
        if not file:find("StealthMusic.lua", 1, true) then return file end
    end
    return "the game"
end
if hooksecurefunc then
    hooksecurefunc("PlayMusic", function(file)
        if evading and not ourMusicCall then Note("PlayMusic by " .. WhoCalled() .. ": " .. tostring(file)) end
    end)
    hooksecurefunc("StopMusic", function()
        if evading and not ourMusicCall then Note("StopMusic by " .. WhoCalled()) end
    end)
end

local function Stealthed()
    local ok, v = pcall(IsStealthed)
    return ok and not ns.IsSecret(v) and v and true or false
end

local function InCombat()
    local v = UnitAffectingCombat("player")
    return not ns.IsSecret(v) and v and true or false
end

-- Is a sound file there? The game says whether it found a file when asked to play it, so it's
-- started and stopped at once (too short to hear).
local function FileThere(name)
    if not (name and name ~= "") then return false end
    local ok, willPlay, handle = pcall(PlaySoundFile, FOLDER .. name, "Master")
    if ok and handle and StopSound then pcall(StopSound, handle, 0) end
    return ok and willPlay and true or false
end
ns.StealthFileThere = FileThere

-- Why you might not hear it: the game's own sound settings.
local function SoundProblem()
    if not GetCVar then return nil end
    if GetCVar("Sound_EnableAllSound") == "0" then return "all sound is off in the game's Sound settings" end
    if GetCVar("Sound_EnableMusic") == "0" then return "Music is off in the game's Sound settings" end
    if tonumber(DB().volume) == 0 then return "the volume slider for these sounds is at 0 (/stealthui options)" end
    if not tonumber(DB().volume) and tonumber(GetCVar("Sound_MusicVolume") or "1") == 0 then return "the Music volume is at 0 in the game's Sound settings" end
    return nil
end

local checked = {} -- [file name] = true once it's been looked for this session
local function Start()
    if playing then return end
    local file = DB().file or "stealth.ogg"
    if not FileThere(file) then
        -- not there: the included track if there is one, otherwise stay quiet (the zone music plays on)
        local fallback = file ~= "stealth.ogg" and FileThere("stealth.ogg") and "stealth.ogg" or nil
        if not checked[file] then
            checked[file] = true
            ns.Print(("Stealth music: can't find Sounds\\%s%s. Check the file's name, and fully restart the game after adding files (/stealthui stealthmusic check)."):format(
                file, fallback and ", so the included track plays instead" or ""))
        end
        if not fallback then return end
        file = fallback
    end
    playing, alerting = true, false
    alertToken = alertToken + 1; ns.OurMusicVolume("alert", false) -- back in stealth (Vanish): the alert is over
    if evading then evading = false; evasionToken = evasionToken + 1; ns.OurMusicVolume("evasion", false); Note("stopped: you went into stealth") end
    ns.OurMusicVolume("stealth", true)
    PlayMusic(FOLDER .. file)
    if not warnedMusicOff then
        local problem = SoundProblem()
        if problem then
            warnedMusicOff = true
            ns.Print("Stealth music: " .. problem .. ", so you won't hear it.")
        end
    end
end

-- Your own files are found by themselves: my_stealth, my_alert and my_alertphase, as .ogg or .mp3.
local function FindYourFiles()
    local db = DB()
    local function pick(key, base, default)
        if db[key] and db[key] ~= default and FileThere(db[key]) then return end -- you chose one and it's there
        for _, ext in ipairs({ ".ogg", ".mp3" }) do
            if FileThere(base .. ext) then
                if db[key] ~= base .. ext then
                    db[key] = base .. ext
                    ns.Print(("Stealth music: using your Sounds\\%s."):format(base .. ext))
                end
                return
            end
        end
    end
    pick("file", "my_stealth", "stealth.ogg")
    pick("alertFile", "my_alert", "my_alert.ogg")
    pick("alertMusicFile", "my_alertphase", "my_alertphase.ogg")
    pick("evasionFile", "my_evasion", "my_evasion.ogg")
end
ns.FindStealthFiles = FindYourFiles
ns.On("PLAYER_LOGIN", function() C_Timer.After(3, FindYourFiles) end)

local function Stop()
    if not playing then return end
    playing = false
    StopMusic() -- the zone music comes back by itself
    ns.OurMusicVolume("stealth", false)
end

-- Your alert: the sound, then (only if the sound file is there) the alert music for a while.
-- The alert music plays as long as the fight lasts and ends the moment you drop combat.
local function StopAlert()
    alertToken = alertToken + 1 -- cancels a pending stop
    if alerting then alerting = false; StopMusic() end
    ns.OurMusicVolume("alert", false)
end

local function Alert()
    local db = DB()
    if not db.alert or not db.alertFile or db.alertFile == "" then return end
    -- On the Music channel so the volume slider covers it; with Music off in the game, on Master.
    local channel = GetCVar and GetCVar("Sound_EnableMusic") == "0" and "Master" or "Music"
    -- while your Evasion theme plays: just the sound, the theme carries on
    local withMusic = db.alertMusic and db.alertMusicFile and db.alertMusicFile ~= "" and not evading
    ns.OurMusicVolume("alert", true)
    local willPlay = PlaySoundFile(FOLDER .. db.alertFile, channel)
    if willPlay == false then ns.OurMusicVolume("alert", false) return end -- no such file: stay quiet, leave the zone music alone
    alertToken = alertToken + 1
    local token = alertToken
    if withMusic then
        alerting = true
        PlayMusic(FOLDER .. db.alertMusicFile)
        -- In a fight: until combat drops (PLAYER_REGEN_ENABLED). Not in one (a test): alertLength seconds.
        if not InCombat() then
            C_Timer.After(db.alertLength or 21, function() if token == alertToken then StopAlert() end end)
        end
    else
        C_Timer.After(5, function() if token == alertToken then ns.OurMusicVolume("alert", false) end end) -- just the sound
    end
end
ns.On("PLAYER_REGEN_ENABLED", function() if alerting then StopAlert() end end)

-- === EVASION ==================================================================
-- Your theme while you dodge everything: from the moment you use Evasion until it wears off
-- (or, in "fight" mode, until the fight ends). It takes over from the alert music.
local EVASION_IDS = { [5277] = true, [26669] = true }
local evasionName = nil
local function IsEvasion(spellID)
    if ns.IsSecret(spellID) or not spellID then return false end
    if EVASION_IDS[spellID] then return true end
    if not evasionName then
        local ok, name = pcall(function() return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(5277) or (GetSpellInfo and GetSpellInfo(5277)) end)
        evasionName = ok and not ns.IsSecret(name) and name or "Evasion"
    end
    local ok, name = pcall(function() return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID) or (GetSpellInfo and GetSpellInfo(spellID)) end)
    return ok and not ns.IsSecret(name) and name == evasionName or false
end

-- How long Evasion lasts, from its description ("... for 15 sec."); 15 if it can't be read.
local function EvasionSeconds(spellID)
    local ok, text = pcall(function() return C_Spell and C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(spellID) or (GetSpellDescription and GetSpellDescription(spellID)) end)
    local secs = ok and not ns.IsSecret(text) and type(text) == "string" and tonumber(text:match("(%d+) sec")) or nil
    return secs or 15
end

local function StopEvasion(why)
    if not evading then return end
    Note("stopped: " .. (why or "?"))
    evading = false
    evasionToken = evasionToken + 1
    ourMusicCall = true
    StopMusic() -- the zone music comes back by itself
    ourMusicCall = false
    ns.OurMusicVolume("evasion", false)
end

local saidNoEvasionFile = false
local function StartEvasion(spellID)
    local db = DB()
    if not (db.evasion and db.evasionFile and db.evasionFile ~= "") then Note("Evasion seen, but the theme is switched off") return end
    if not FileThere(db.evasionFile) then
        Note("Evasion seen, but Sounds\\" .. db.evasionFile .. " wasn't found")
        if not saidNoEvasionFile then
            saidNoEvasionFile = true
            ns.Print(("Evasion theme: can't find Sounds\\%s (or my_evasion.mp3). Check the file's name, and fully restart the game after adding files."):format(db.evasionFile))
        end
        return
    end
    if not warnedMusicOff then
        local problem = SoundProblem()
        if problem then warnedMusicOff = true; ns.Print("Evasion theme: " .. problem .. ", so you won't hear it.") end
    end
    if alerting then alerting = false; alertToken = alertToken + 1; ns.OurMusicVolume("alert", false) end -- it takes over
    evading = true
    evasionToken = evasionToken + 1
    local mine = evasionToken
    ns.musicVolumeRefused = nil
    ns.OurMusicVolume("evasion", true)
    if ns.musicVolumeRefused then Note("the game wouldn't let the music volume be set: " .. ns.musicVolumeRefused) end
    ourMusicCall = true
    PlayMusic(FOLDER .. db.evasionFile) -- loops by itself
    ourMusicCall = false
    Note("started: Sounds\\" .. db.evasionFile)
    -- In "buff" mode it ends with Evasion; otherwise when the fight does (or with Evasion, if no fight comes).
    C_Timer.After(EvasionSeconds(spellID or 5277), function()
        if mine == evasionToken and (db.evasionUntil == "buff" or not InCombat()) then StopEvasion("Evasion's time ran out") end
    end)
end
ns.StealthEvasion, ns.StealthEvasionPlaying = StartEvasion, function() return evading end

-- Evasion itself, for when the game hides the spell: its buff on you, or your dodge past 50% (Evasion
-- adds 50%; nothing else gets a rogue near that). true: it's up; false: no sign of it; nil: neither
-- could be read.
local EVASION_DODGE = 50
local lastLook = "nothing looked at yet"
local function EvasionUp()
    local known
    local buff, dodgeSaid = "can't look", "can't read"
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        buff = "hidden"
        for id in pairs(EVASION_IDS) do
            local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
            if ok and aura ~= nil and not ns.IsSecret(aura) then buff = "on you"; known = true end
            if ok and aura == nil and buff == "hidden" then buff = "not found"; known = known or false end
        end
    end
    if GetDodgeChance then
        local ok, dodge = pcall(GetDodgeChance)
        if ok and not ns.IsSecret(dodge) and type(dodge) == "number" then
            dodgeSaid = ("%.0f%%"):format(dodge)
            if dodge >= EVASION_DODGE then known = true else known = known or false end
        elseif ok then
            dodgeSaid = "hidden"
        end
    end
    lastLook = ("buff %s, dodge %s"):format(buff, dodgeSaid)
    return known
end

-- Evasion seen coming on starts the theme; seen going off ends it (in "buff" mode). Only changes
-- count, so the theme isn't started again by a buff that's still on after the theme was stopped,
-- and it only goes off once it's been seen on.
local evasionSeen = false
local function WatchEvasion()
    local up = EvasionUp()
    if up == nil then return end
    if up and not evasionSeen then
        Note("Evasion came on (" .. lastLook .. ")")
        if not evading then StartEvasion(5277) end
    elseif not up and evasionSeen then
        Note("Evasion went off (" .. lastLook .. ")")
        if evading and DB().evasionUntil == "buff" then StopEvasion("Evasion went off") end
    end
    evasionSeen = up
end

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" then return end
    castsSeen = castsSeen + 1
    -- (evasionSeen stays what the buff and dodge have shown: on some clients neither shows Evasion,
    -- and not finding them mustn't count as it going off)
    if IsEvasion(spellID) then Note("Evasion cast (spell " .. spellID .. ")"); StartEvasion(spellID) return end
    if ns.IsSecret(spellID) then -- which spell, hidden: see whether it was Evasion
        castsHidden = castsHidden + 1
        WatchEvasion()
        Note("a cast, the game hid which spell (" .. lastLook .. ")")
        C_Timer.After(0.2, WatchEvasion)
    end
end)
ns.On("UNIT_AURA", function(_, unit) if unit == "player" then WatchEvasion() end end)
ns.On("PLAYER_REGEN_ENABLED", function() if evading and DB().evasionUntil ~= "buff" then StopEvasion("the fight ended") end end)
-- The first version played it until the fight ended; now it stops with Evasion unless you've chosen otherwise.
ns.On("PLAYER_LOGIN", function() local db = DB(); if not db.evasionUntilChosen then db.evasionUntil = "buff" end end)
ns.StealthAlert = Alert

-- === SPOTTED: THE RED "!" =====================================================
-- Knocked out of stealth into a fight: a red "!" pops over each mob that has you targeted
-- (on its nameplate; turn enemy nameplates on with V). In a fight the game may hide who a
-- mob is targeting from addons; then that yes/no is handed straight to the game to show or
-- hide the "!" (SetAlphaFromBoolean). No nameplates: one "!" over your character.
local MARK_FONT = "Fonts\\FRIZQT__.TTF"
local marks = {}         -- pool of "!" frames
local markFor = {}       -- [nameplate] = its "!" for the current spotting

local function NewMark()
    local m = CreateFrame("Frame", nil, UIParent)
    m:SetSize(40, 64)
    m:SetFrameStrata("HIGH")
    local inner = CreateFrame("Frame", nil, m) -- shown or hidden by "is it targeting you?"
    inner:SetAllPoints()
    local white = inner:CreateFontString(nil, "ARTWORK")
    white:SetFont(MARK_FONT, 54, "THICKOUTLINE")
    white:SetText("!"); white:SetTextColor(1, 1, 1)
    white:SetPoint("BOTTOM", 0, 0)
    local red = inner:CreateFontString(nil, "OVERLAY")
    red:SetFont(MARK_FONT, 48, "THICKOUTLINE")
    red:SetText("!"); red:SetTextColor(0.95, 0.07, 0.04)
    red:SetPoint("BOTTOM", 0, 3)
    m.inner = inner
    -- pop up past full size, settle, hold, fade
    local ag = m:CreateAnimationGroup()
    local grow = ag:CreateAnimation("Scale")
    if grow.SetScaleFrom then grow:SetScaleFrom(0.2, 0.2); grow:SetScaleTo(1.35, 1.35) end
    grow:SetDuration(0.12); grow:SetOrder(1)
    if grow.SetOrigin then grow:SetOrigin("BOTTOM", 0, 0) end
    local settle = ag:CreateAnimation("Scale")
    if settle.SetScaleFrom then settle:SetScaleFrom(1.35, 1.35); settle:SetScaleTo(1, 1) end
    settle:SetDuration(0.1); settle:SetOrder(2)
    if settle.SetOrigin then settle:SetOrigin("BOTTOM", 0, 0) end
    local fade = ag:CreateAnimation("Alpha")
    if fade.SetFromAlpha then fade:SetFromAlpha(1); fade:SetToAlpha(0) end
    fade:SetStartDelay(1.3); fade:SetDuration(0.4); fade:SetOrder(3)
    ag:SetScript("OnFinished", function() m:Hide() end)
    m.pop = ag
    m:Hide()
    return m
end

local function FreeMark()
    local taken = {}
    for _, m in pairs(markFor) do taken[m] = true end -- still this spotting's, even once faded
    for _, m in ipairs(marks) do if not m:IsShown() and not taken[m] then return m end end
    local m = NewMark()
    table.insert(marks, m)
    return m
end

local function Pop(m, token)
    m.popToken = token
    m:SetAlpha(1)
    m:Show()
    m.pop:Stop(); m.pop:Play()
    C_Timer.After(2, function() if m.popToken == token then m:Hide() end end) -- in case the animation can't finish
end

local spotToken = 0
-- Mark the mobs targeting you; again a moment later for any that turn on you just after.
local function Spotted(again)
    if not again and ns.OnSpotted then pcall(ns.OnSpotted) end -- (the narrator)
    if not DB().exclaim then return end
    if not again then spotToken = spotToken + 1; wipe(markFor) end
    local token = spotToken
    local plates = C_NamePlate and C_NamePlate.GetNamePlates and select(2, pcall(C_NamePlate.GetNamePlates)) or nil
    local shown = 0
    if type(plates) == "table" then
        for _, plate in ipairs(plates) do
            local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            local forbidden = plate.IsForbidden and plate:IsForbidden()
            if unit and not forbidden then
                local ok, onYou = pcall(UnitIsUnit, unit .. "target", "player")
                if ok and (ns.IsSecret(onYou) or onYou) then
                    local m = markFor[plate]
                    local fresh = not m
                    if fresh then m = FreeMark(); markFor[plate] = m end
                    m:ClearAllPoints()
                    m:SetPoint("BOTTOM", plate, "TOP", 0, 2)
                    if ns.IsSecret(onYou) then
                        if m.inner.SetAlphaFromBoolean then pcall(m.inner.SetAlphaFromBoolean, m.inner, onYou, 1, 0) end
                    else
                        m.inner:SetAlpha(1)
                    end
                    if fresh then Pop(m, token) end
                    shown = shown + 1
                end
            end
        end
    end
    if shown == 0 and not again then -- no nameplates to go on: one over your character
        local m = FreeMark()
        m:ClearAllPoints()
        m:SetPoint("BOTTOM", UIParent, "CENTER", 0, 90)
        m.inner:SetAlpha(1)
        Pop(m, token)
    end
    if not again then C_Timer.After(0.5, function() if token == spotToken then Spotted(true) end end) end
end
ns.StealthSpotted = Spotted

-- What happened the last time stealth ended, for /stealthui stealthmusic why.
local lastBreak = nil
local wasStealthed = false

-- Stealth ended at brokeAt. Called when a fight starts, and once more when the window closes.
local function Decide(final)
    local at = brokeAt
    if not at then return end
    if Stealthed() then brokeAt = nil; lastBreak.result = "you went back into stealth" return end
    if ownActionAt >= at - OWN_ACTION then
        brokeAt = nil; lastBreak.result = "you broke stealth yourself (a spell or an attack just before): no alert" return
    end
    if InCombat() then
        brokeAt = nil
        local db = DB()
        Spotted()
        if not db.alert then lastBreak.result = "knocked out of stealth, but the alert is switched off" return end
        if not FileThere(db.alertFile) then
            lastBreak.result = ("knocked out of stealth, but Sounds\\%s wasn't found"):format(db.alertFile or "?") return
        end
        lastBreak.result = "knocked out of stealth into a fight: alert played"
        Alert()
        return
    end
    if final then brokeAt = nil; lastBreak.result = "no fight started within 3 seconds: no alert" end
end

local function Check()
    if not DB().enabled then Stop() return end
    generation = generation + 1
    local mine = generation
    if Stealthed() then
        wasStealthed = true
        brokeAt = nil
        if playing then return end
        C_Timer.After(START_DELAY, function()
            if mine == generation and Stealthed() then Start() end
        end)
    else
        if playing then Stop() end -- out of stealth: the music stops at once
        if wasStealthed then
            wasStealthed = false
            brokeAt = GetTime()
            lastBreak = { at = brokeAt, result = "still deciding" }
            C_Timer.After(0.3, function() if mine == generation then Decide(false) end end)
            C_Timer.After(SPOTTED_WINDOW, function() if mine == generation then Decide(true) end end)
        end
    end
end
-- A fight starting just after stealth ended: decide straight away.
ns.On("PLAYER_REGEN_DISABLED", function() if brokeAt and GetTime() - brokeAt <= SPOTTED_WINDOW then Decide(false) end end)
ns.CheckStealthMusic = Check
-- Something else played music over ours (the AFK screen): start ours again if still stealthed.
ns.ResumeStealthMusic = function() playing = false; Check() end
ns.StealthMusicPlaying = function() return playing, alerting, evading end

-- Anything you do yourself (an opener, any spell, starting to swing) counts as you breaking stealth.
local function OwnAction(_, unit) if unit == nil or unit == "player" then ownActionAt = GetTime() end end
for _, ev in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_CHANNEL_START" }) do
    ns.On(ev, OwnAction)
end
ns.On("PLAYER_ENTER_COMBAT", function() ownActionAt = GetTime() end)

ns.On("UPDATE_STEALTH", Check)
ns.On("PLAYER_ENTERING_WORLD", function() playing = false; Check() end) -- a loading screen ends any music

ns.Command("stealthmusic", function(rest)
    local db = DB()
    local cmd, arg = (rest or ""):match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if cmd == "file" and arg ~= "" then
        db.file = arg; if playing then playing = false; Start() end
        ns.Print(("Stealth music: Sounds\\%s. New files need a full game restart."):format(arg))
    elseif cmd == "alert" and arg ~= "" then
        local a = arg:lower()
        if a == "off" then db.alert = false; ns.Print("Alert off.")
        elseif a == "on" then db.alert = true; ns.Print("Alert on.")
        else db.alertFile = arg; db.alert = true; ns.Print(("Alert sound: Sounds\\%s."):format(arg)) end
    elseif cmd == "alertmusic" and arg ~= "" then
        local a, secs = arg:lower(), tonumber(arg)
        if a == "off" then db.alertMusic = false; ns.Print("Alert music off: just the sound.")
        elseif a == "on" then db.alertMusic = true; ns.Print("Alert music on.")
        elseif secs then db.alertLength = secs; ns.Print(("Alert music in a test (testalert) plays for %d seconds; in a fight it plays until combat ends."):format(secs))
        else db.alertMusicFile = arg; db.alertMusic = true; ns.Print(("Alert music: Sounds\\%s."):format(arg)) end
    elseif cmd == "evasion" and arg ~= "" then
        local a = arg:lower()
        if a == "off" then db.evasion = false; StopEvasion(); ns.Print("Evasion theme off.")
        elseif a == "on" then db.evasion = true; ns.Print("Evasion theme on.")
        elseif a == "buff" then db.evasionUntil, db.evasionUntilChosen = "buff", true; ns.Print("Evasion theme: while Evasion lasts.")
        elseif a == "fight" then db.evasionUntil, db.evasionUntilChosen = "fight", true; ns.Print("Evasion theme: from Evasion until the fight ends.")
        else db.evasionFile = arg; db.evasion = true; ns.Print(("Evasion theme: Sounds\\%s."):format(arg)) end
    elseif cmd == "testevasion" then
        if evading then StopEvasion(); ns.Print("Stopped.") else StartEvasion(5277); ns.Print("Playing your Evasion theme (15 seconds, or /stealthui stealthmusic testevasion again to stop).") end
    elseif cmd == "check" then
        FindYourFiles()
        local file = db.file or "stealth.ogg"
        local yes, no = "|cff66ff66", "|cffff6666"
        local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("StealthCombatUI", "Version")
            or (GetAddOnMetadata and GetAddOnMetadata("StealthCombatUI", "Version"))
        ns.Print(("Stealth music check (Version %s):"):format(version or "?"))
        print(("  Module: %s"):format(db.enabled and (yes .. "on|r") or (no .. "off|r (turn it on in /stealthui options)")))
        print(("  Music file: Sounds\\%s — %s"):format(file, FileThere(file) and (yes .. "found|r")
            or (no .. "not found|r: check the name; new files need a full game restart")))
        local problem = SoundProblem()
        print("  Game sound: " .. (problem and (no .. problem .. "|r") or (yes .. "Music is on|r")))
        print(("  Stealthed right now: %s"):format(Stealthed() and (yes .. "yes|r") or "no"))
        print(("  Alert: %s — Sounds\\%s %s, Sounds\\%s %s"):format(ns.OnOff(db.alert), db.alertFile or "?",
            FileThere(db.alertFile) and (yes .. "found|r") or (no .. "not found|r"), db.alertMusicFile or "?",
            FileThere(db.alertMusicFile) and (yes .. "found|r") or (no .. "not found|r")))
        print(("  Evasion theme: %s, %s — Sounds\\%s %s"):format(ns.OnOff(db.evasion),
            db.evasionUntil == "buff" and "while Evasion lasts" or "until the fight ends", db.evasionFile or "?",
            FileThere(db.evasionFile) and (yes .. "found|r") or (no .. "not found|r: check the name; new files need a full game restart")))
        print(("  Your casts since the reload: %d seen, the spell hidden in %d. Evasion right now: %s."):format(
            castsSeen, castsHidden, (EvasionUp() and "on" or "off") .. " (" .. lastLook .. ")"))
        if #evasionLog == 0 then print("  Evasion: nothing seen since the reload.") end
        for _, e in ipairs(evasionLog) do
            print(("  %ds ago: %s"):format(math.floor(GetTime() - e.at + 0.5), e.text))
        end
    elseif cmd == "why" then
        if not lastBreak then ns.Print("You haven't left stealth since the last reload.") return end
        ns.Print(("Last time you left stealth (%d seconds ago): %s."):format(math.floor(GetTime() - lastBreak.at), lastBreak.result))
    elseif cmd == "testalert" then
        Spotted()
        Alert()
    elseif cmd == "test" then
        if playing then Stop(); ns.Print("Stopped.") else Start(); ns.Print("Playing the stealth music. /stealthui stealthmusic test again to stop.") end
    else
        ns.Print(("Stealth soundtrack: %s. Music: Sounds\\%s."):format(ns.OnOff(db.enabled), db.file or "stealth.ogg"))
        print("  |cffffd100/stealthui stealthmusic check|r — find out why you don't hear it")
        print("  |cffffd100/stealthui stealthmusic why|r — what happened the last time you left stealth")
        print("  |cffffd100/stealthui stealthmusic test|r — hear it now (again to stop)")
        print("  |cffffd100/stealthui stealthmusic file <name>|r — your own music from the Sounds folder (name it my_...)")
        print(("  Alert: %s, sound Sounds\\%s, then Sounds\\%s until the fight ends."):format(ns.OnOff(db.alert), db.alertFile or "?",
            db.alertMusicFile or "?"))
        print("  |cffffd100/stealthui stealthmusic alert <name>||on||off|r, |cffffd100alertmusic <name>||<seconds>||on||off|r, |cffffd100testalert|r")
        print(("  Evasion theme: %s, Sounds\\%s, %s. |cffffd100evasion <name>||on||off||fight||buff|r, |cffffd100testevasion|r"):format(
            ns.OnOff(db.evasion), db.evasionFile or "?", db.evasionUntil == "buff" and "while Evasion lasts" or "until the fight ends"))
    end
end, "music while you're stealthed, and your alert when you're knocked out of it", 6)

end)
