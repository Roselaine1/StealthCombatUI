-- StealthCombatUI — Language
-- Night Elf characters speak Darnassian when they log in.

local _, ns = ...
ns.Define("Language", function() -- runs only while this module is on (see Core.lua, MODULES)

local DARNASSIAN_ID = 2

local function FindLanguage(wantedID)
    if not (GetNumLanguages and GetLanguageByIndex) then return nil end
    for i = 1, GetNumLanguages() do
        local name, id = GetLanguageByIndex(i)
        if id == wantedID then return name, id end
    end
end

-- The chat box remembers the language by name and by ID; set both on every chat window,
-- which is exactly what picking a language from the chat menu does.
local function SetChatLanguage(name, id)
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local editBox = _G["ChatFrame" .. i .. "EditBox"]
        if editBox then
            editBox.language = name -- read by the game (the chat box speaks this language)
            editBox.languageID = id -- read by the game
        end
    end
end

local waitingForList = false

local function TrySpeakDarnassian()
    if not ns.db.autoDarnassian then return true end
    local _, raceFile = UnitRace("player")
    if raceFile ~= "NightElf" then return true end
    local name, id = FindLanguage(DARNASSIAN_ID)
    if not name then return false end -- language list not ready yet
    SetChatLanguage(name, id)
    ns.Print("Speaking |cffb48cff" .. name .. "|r. Use the chat language button to switch back to Common.")
    return true
end

ns.On("LANGUAGE_LIST_CHANGED", function()
    if waitingForList and TrySpeakDarnassian() then waitingForList = false end
end)

-- Only on login or /reload, not every loading screen, so switching back to Common sticks.
-- The short delay lets Blizzard's chat set its own default language first.
ns.On("PLAYER_ENTERING_WORLD", function(_, isLogin, isReload)
    if not (isLogin or isReload) then return end
    C_Timer.After(2, function()
        if not TrySpeakDarnassian() then waitingForList = true end
    end)
end)

ns.Command("darnassian", function()
    ns.db.autoDarnassian = not ns.db.autoDarnassian
    ns.Print("Night Elves speak Darnassian on login: " .. ns.OnOff(ns.db.autoDarnassian) .. ".")
end, "Night Elves speak Darnassian on login", 40)
end)
