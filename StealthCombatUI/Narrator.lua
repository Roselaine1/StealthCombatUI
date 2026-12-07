-- StealthCombatUI — Narrator captions
-- A detective's voice-over as subtitles, now and then, after something worth a line: a lockbox
-- cracked, a fat pickpocket haul, slipping out of a fight, a rare dead, a capital at night,
-- dying, a long stalk, being spotted, a Sap landing, coming back from AFK.
--
-- Rarely: each kind of moment has a chance, there's at most one line every few minutes (a
-- death or a rare kill comes through anyway), and a line earned mid-fight waits for the fight
-- to end. No line repeats until the rest of its kind have been said. Salty by default; "Clean
-- language" in the settings swaps each line for its clean twin.

local _, ns = ...
ns.Define("Narrator", function() -- runs only while this module is on (see Core.lua, MODULES)

local N = {}
ns.Narrator = N

local COOLDOWN = 180        -- seconds between lines
local TYPE_SPEED = 40       -- characters a second as it types out
local HOLD = 5              -- seconds the whole line stays up
local FADE = 1.2            -- seconds it takes to fade
local AFTER_FIGHT = 1       -- a line earned mid-fight shows this long after it ends
local STALK = 120           -- seconds stealthed for "a long stalk"
local ESCAPE_WINDOW = 10    -- stealth gained mid-fight, and the fight over within this: an escape
local FAT_HAUL = 5000       -- copper: a pickpocket haul worth a line
local SAP = { [6770] = true, [2070] = true, [11297] = true }
local CAPITALS = { ["Stormwind City"] = true, ["Ironforge"] = true, ["Darnassus"] = true,
    ["Orgrimmar"] = true, ["Thunder Bluff"] = true, ["Undercity"] = true }

-- How likely each moment gets a line, and how long before that kind can come again.
N.CHANCE = { lockbox = 0.35, pickpocket = 0.4, escape = 1, rare = 1, city = 1, death = 1,
    stalk = 0.6, spotted = 0.5, sap = 0.25, back = 0.5 }
N.AGAIN = { city = 1800 }
N.ALWAYS = { death = true, rare = true } -- past the cooldown, and never pushed aside

-- { salty, clean } pairs. {coins}, {name} and {city} are filled in.
N.LINES = {
    lockbox = {
        { "Another lockbox. Another fucking lie about what's worth protecting.", "Another lockbox. Another lie about what's worth protecting." },
        { "Somebody paid good money for that lock. Sucker.", "Somebody paid good money for that lock. Pity." },
        { "Locks are honest. They tell you exactly how stupid they think you are.", "Locks are honest. They tell you exactly how stupid they think you are." },
        { "A few pins, a little patience, and some bastard's life savings.", "A few pins, a little patience, and somebody's life savings." },
        { "Whoever packed this box wanted it to stay shut. Tough shit.", "Whoever packed this box wanted it to stay shut. Tough luck." },
        { "Every box tells a story. This one ends with me getting paid.", "Every box tells a story. This one ends with me getting paid." },
    },
    pickpocket = {
        { "Lifted {coins} off a bastard who'll blame his wife for it.", "Lifted {coins} off a fool who'll blame his wife for it." },
        { "His purse was heavier than his conscience. Now neither's his problem.", "His purse was heavier than his conscience. Now neither's his problem." },
        { "{coins}. He'll miss it come payday. I won't.", "{coins}. He'll miss it come payday. I won't." },
        { "Never touched him. Never even breathed on the son of a bitch.", "Never touched him. Never even breathed on him." },
        { "Some people guard their coin like it matters. Cute.", "Some people guard their coin like it matters. Cute." },
        { "Easy money's a myth. This was just cheap as hell.", "Easy money's a myth. This was just cheap." },
    },
    escape = {
        { "When the room turns on you, you don't argue. You leave. Fast as hell.", "When the room turns on you, you don't argue. You leave. Fast." },
        { "One second they had me. The next, they had a whole lot of nothing.", "One second they had me. The next, they had a whole lot of nothing." },
        { "I don't run from fights. I just stop being in them.", "I don't run from fights. I just stop being in them." },
        { "They're still swinging at the spot where I used to be. Idiots.", "They're still swinging at the spot where I used to be. Poor things." },
        { "Smoke, shadow, gone. Let the bastards wonder.", "Smoke, shadow, gone. Let them wonder." },
    },
    rare = {
        { "Somebody's going to miss {name}. Not me.", "Somebody's going to miss {name}. Not me." },
        { "{name}. Big reputation, small funeral.", "{name}. Big reputation, small funeral." },
        { "They write songs about bastards like {name}. Short ones, now.", "They write songs about the likes of {name}. Short ones, now." },
        { "{name} had a good run. Mine was better.", "{name} had a good run. Mine was better." },
        { "Word gets around about {name}. Word's about to get real damn quiet.", "Word gets around about {name}. Word's about to get real quiet." },
    },
    city = {
        { "{city} after midnight. The guards are bored, the drunks are honest, and everybody's for sale.", "{city} after midnight. The guards are bored, the drunks are honest, and everybody's for sale." },
        { "{city} at night. Every lantern's a witness, and every one of them can be bought.", "{city} at night. Every lantern's a witness, and every one of them can be bought." },
        { "{city}. Pretty by day. By night it shows you what it is: a goddamn pickpocket's paradise.", "{city}. Pretty by day. By night it shows you what it is: a pickpocket's paradise." },
        { "Back in {city}. The streets remember me. Most of them wish they didn't.", "Back in {city}. The streets remember me. Most of them wish they didn't." },
        { "Nobody in {city} sleeps well. They just stop asking questions after dark.", "Nobody in {city} sleeps well. They just stop asking questions after dark." },
    },
    death = {
        { "Well. Shit.", "Well. That happened." },
        { "Face-down in the dirt. Hell of a way to make a point.", "Face-down in the dirt. Some way to make a point." },
        { "Died the way I lived: outnumbered and too damn proud to run.", "Died the way I lived: outnumbered and too proud to run." },
        { "Somebody's going to have to explain this one to the spirit healer. Fuck.", "Somebody's going to have to explain this one to the spirit healer." },
        { "Note to self: that was a terrible fucking idea.", "Note to self: that was a terrible idea." },
    },
    stalk = {
        { "Two minutes in the dark. Nobody's looked my way once.", "Two minutes in the dark. Nobody's looked my way once." },
        { "Patience. Shadows. Shut your mouth and let the world walk past.", "Patience. Shadows. Keep quiet and let the world walk past." },
        { "The trick to being invisible? Nobody ever really looks. Lazy bastards.", "The trick to being invisible? Nobody ever really looks." },
        { "Still here. Still unseen. Still deciding who gets robbed first.", "Still here. Still unseen. Still deciding who gets robbed first." },
    },
    spotted = {
        { "Somebody saw me. Somebody's about to regret having eyes.", "Somebody saw me. Somebody's about to regret having eyes." },
        { "Shit. So much for subtle.", "Well. So much for subtle." },
        { "Made. Fine. Plan B is a lot more stabbing.", "Made. Fine. Plan B is a lot more stabbing." },
        { "Spotted. Somewhere a guard just earned his pay. Lucky bastard.", "Spotted. Somewhere a guard just earned his pay. Lucky him." },
    },
    sap = {
        { "Sweet dreams, sunshine.", "Sweet dreams, sunshine." },
        { "Lights out. Don't wake up on my account.", "Lights out. Don't wake up on my account." },
        { "One tap behind the ear. Works on everybody. Even assholes like him.", "One tap behind the ear. Works on everybody." },
        { "Nap time. I'll handle the paperwork.", "Nap time. I'll handle the paperwork." },
    },
    back = {
        { "Back from the dark. The world didn't wait. It never fucking does.", "Back from the dark. The world didn't wait. It never does." },
        { "Smoke break's over. Back to business.", "Smoke break's over. Back to business." },
        { "Rain's still falling. Work's still waiting. Let's go.", "Rain's still falling. Work's still waiting. Let's go." },
        { "Coffee, cigarettes, and a city full of other people's money. Back to it.", "Coffee, cigarettes, and a city full of other people's money. Back to it." },
    },
}

N.roll = math.random
N.lastAt = -1e9
local kindAt, bags = {}, {}
N.bags = bags
local queued   -- { kind, args, at } (at nil: waiting for the fight to end)

local function InFight()
    return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end

function N.Fill(text, args)
    return (text:gsub("{(%a+)}", function(k) return args and args[k] or k end))
end

local function Coins(copper)
    local g, s = math.floor(copper / 10000), math.floor(copper % 10000 / 100)
    if g > 0 then return s > 0 and ("%d gold %d silver"):format(g, s) or ("%d gold"):format(g) end
    return ("%d silver"):format(s)
end

-- The next line of a kind, from a shuffled bag: none again until the rest have been said.
function N.Next(kind)
    local bag = bags[kind]
    if not bag or #bag == 0 then
        bag = {}
        for i = 1, #N.LINES[kind] do bag[i] = i end
        for i = #bag, 2, -1 do
            local j = math.random(i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        bags[kind] = bag
    end
    return table.remove(bag)
end

-- === THE CAPTION ==============================================================

local f = CreateFrame("Frame", nil, UIParent)
f:SetFrameStrata("HIGH")
f:SetSize(900, 60)
f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 210)
f:Hide()
local text = f:CreateFontString(nil, "OVERLAY")
text:SetFont("Fonts\\FRIZQT__.TTF", 19, "")
text:SetShadowOffset(1.5, -1.5)
text:SetShadowColor(0, 0, 0, 0.95)
text:SetTextColor(0.96, 0.95, 0.92)
text:SetPoint("CENTER")
text:SetWidth(900)
text:SetJustifyH("CENTER")
N.frame, N.text = f, text

local shownAt -- when the line started typing

local function Show(kind, args)
    local clean = ns.db.narrator and ns.db.narrator.clean
    local pair = N.LINES[kind][N.Next(kind)]
    N.kind, N.args = kind, args or {}
    N.line = N.Fill(clean and pair[2] or pair[1], N.args)
    N.lastAt, kindAt[kind] = GetTime(), GetTime()
    shownAt = GetTime()
    text:SetText("")
    f:SetAlpha(1)
    f:Show()
end
N.Show = Show

-- A moment worth a line, maybe. forced: past the dice and the cooldown (a preview).
function N.Say(kind, args, forced)
    if not N.LINES[kind] then return end
    if not forced then
        if N.roll() >= (N.CHANCE[kind] or 0) then return end
        if queued and N.ALWAYS[queued.kind] and not N.ALWAYS[kind] then return end
    end
    local q = { kind = kind, args = args, forced = forced }
    if InFight() and kind ~= "death" then queued = q return end -- waits for the fight to end
    N.Present(q)
end

function N.Present(q)
    local now = GetTime()
    if not (q.forced or N.ALWAYS[q.kind]) then
        if now - N.lastAt < COOLDOWN then return end
        if N.AGAIN[q.kind] and now - (kindAt[q.kind] or -1e9) < N.AGAIN[q.kind] then return end
    end
    Show(q.kind, q.args)
end

-- === WHAT'S WORTH A LINE ======================================================

function ns.OnLedgerLoot(kind, copper)
    if kind == "box" then N.Say("lockbox")
    elseif kind == "pick" and (copper or 0) >= FAT_HAUL then N.Say("pickpocket", { coins = Coins(copper) }) end
end
function ns.OnSpotted() N.Say("spotted") end
function ns.OnAFKBack() N.Say("back") end

local escapeAt, stalkFrom, stalkSaid, rareGUID, rareName

ns.On("UPDATE_STEALTH", function()
    local now = GetTime()
    if IsStealthed() then
        if InFight() then escapeAt = now end
        if not stalkFrom then stalkFrom, stalkSaid = now, false end
    else
        stalkFrom = nil
    end
end)

ns.On("PLAYER_REGEN_ENABLED", function()
    local now = GetTime()
    if escapeAt and now - escapeAt <= ESCAPE_WINDOW then N.Say("escape") end
    escapeAt = nil
    if rareGUID and UnitExists("target") and UnitIsDead("target") and ns.Plain(UnitGUID("target")) == rareGUID then
        N.Say("rare", { name = rareName })
    end
    if queued and not queued.at then queued.at = now + AFTER_FIGHT end
end)

ns.On("PLAYER_TARGET_CHANGED", function()
    local c = ns.Plain(UnitClassification("target"))
    if c == "rare" or c == "rareelite" then
        rareGUID, rareName = ns.Plain(UnitGUID("target")), ns.Plain(UnitName("target"))
    end
end)

ns.On("PLAYER_DEAD", function() N.Say("death") end)

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit == "player" and not ns.IsSecret(spellID) and SAP[spellID] then N.Say("sap") end
end)

local function CityAtNight()
    local zone = GetRealZoneText and GetRealZoneText()
    if not (zone and CAPITALS[zone]) then return end
    local hour = GetGameTime and GetGameTime()
    if hour and (hour >= 20 or hour < 5) then N.Say("city", { city = zone }) end
end
ns.On("ZONE_CHANGED_NEW_AREA", CityAtNight)
ns.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(3, CityAtNight) end)

-- === EACH FRAME ===============================================================

local driver = CreateFrame("Frame", nil, UIParent)
driver:SetScript("OnUpdate", function()
    local now = GetTime()
    -- a long stalk
    if stalkFrom and not stalkSaid and now - stalkFrom >= STALK and not InFight() then
        stalkSaid = true
        N.Say("stalk")
    end
    -- the waiting line, once its moment comes (out of a fight)
    if queued and queued.at and now >= queued.at and (queued.kind == "death" or not InFight()) then
        local q = queued
        queued = nil
        N.Present(q)
    end
    -- the caption: typing, holding, fading
    if shownAt and f:IsShown() then
        local t = now - shownAt
        local line = N.line or ""
        local typed = math.min(#line, math.floor(t * TYPE_SPEED))
        text:SetText(line:sub(1, typed))
        local typedFor = #line / TYPE_SPEED
        local fadeAt = typedFor + HOLD
        if t >= fadeAt + FADE then
            f:Hide()
            shownAt = nil
        elseif t >= fadeAt then
            f:SetAlpha(1 - (t - fadeAt) / FADE)
        end
    end
end)

-- === COMMANDS =================================================================

ns.Command("narrator", function(rest)
    local kind = (rest or ""):lower():match("^(%a+)")
    if not (kind and N.LINES[kind]) then
        local kinds = {}
        for k in pairs(N.LINES) do kinds[#kinds + 1] = k end
        kind = kinds[math.random(#kinds)]
    end
    N.Present({ kind = kind, forced = true, args = { coins = "1 gold 20 silver", name = "Old Murk-Eye", city = "Stormwind City" } })
end, "narrator captions: a line now (or: narrator lockbox, pickpocket, escape, rare, city, death, stalk, spotted, sap, back)", 66)

end)
