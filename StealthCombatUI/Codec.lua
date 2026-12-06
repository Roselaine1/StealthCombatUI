-- StealthCombatUI — Codec calls
-- A whisper arrives as a codec call. A red CALL sign blinks with the ring; then the codec opens
-- the way it does in the game: the middle panel's outline draws itself, PTT, the signal meter and
-- the caller's frequency light up, the frame slides open to both sides with the caller's face on
-- the left and yours on the right, and the subtitle box appears below with their words typing
-- out while the meter jumps. Answer them and your reply shows on your side.
-- Several messages from the same person play one after another.
--
-- CALL sign: left-click answers, right-click declines (it answers by itself unless you turn that off).
-- Open codec: left-click replies, right-click hangs up. Shift-drag moves it, Ctrl-scroll sizes it.
-- During a fight it stays out of the way: calls wait and come through when combat ends (or when
-- you're back from the AFK screen). The whisper is still in chat as usual.
--
-- Sounds (in the Sounds folder; files starting with my_ stay on your computer):
--   the ring      my_codec.ogg / .mp3, otherwise codec.ogg (made for this addon)
--   opening       my_codec_open.ogg / .mp3 as the frame slides open (nothing without one)
--   hanging up    my_codec_close.ogg / .mp3 (nothing without one)
-- Faces: someone nearby or in your group shows their real face. Anyone else shows their race
-- (the game tells the addon each caller's race and sex) as a black silhouette, or in full colour
-- with "Silhouettes for faraway callers" off. Whoever is speaking moves as they talk.
-- Voices: their words are read aloud with the game's own text-to-speech (Windows voices; install
-- more in Windows for more variety). Men in a measured, deep, commanding tone; women brisk and
-- confident; each race shifts the pitch and pace (a tauren deep and slow, a gnome high and quick),
-- and each person gets their own voice and their own touch of pitch and pace, always the same.
-- /stealthui codec voices lists the voices you have; /stealthui codec voice male|female <number>.
-- Font: Orbitron (SIL Open Font License, Fonts\OFL.txt).

local _, ns = ...
ns.Define("Codec", function() -- runs only while this module is on (see Core.lua, MODULES)

local ADDON = "Interface\\AddOns\\StealthCombatUI\\"
local FOLDER = ADDON .. "Sounds\\"
local FONT, FONT_BOLD = ADDON .. "Fonts\\Orbitron-Medium.ttf", ADDON .. "Fonts\\Orbitron-Bold.ttf"
local TRIANGLE = ADDON .. "Textures\\triangle.tga"

-- colours, measured from the codec screen
local BG    = { 0.008, 0.059, 0.067, 0.93 }
local LINE  = { 0.20, 0.40, 0.39 }
local LIT   = { 0.09, 0.56, 0.56 }
local DIM   = { 0.00, 0.17, 0.165 }
local DIGIT = { 0.45, 0.80, 0.82 }
local LABEL = { 0.24, 0.43, 0.43 }
local RED   = { 0.72, 0.05, 0.00 }

-- sizes (the codec's own proportions)
local WIDTH, OUTER_H, PANEL_W = 640, 150, 226
local SIDE_W = (WIDTH - PANEL_W) / 2
local PORTRAIT_W, PORTRAIT_H = 118, 138
local GAP, SUB_PAD = 14, 40

-- timing
local RING_TIME = 1.8          -- the CALL sign blinks this long, then it answers by itself
local RING_AGAIN = 4           -- not answering by itself: it rings again every 4 seconds, 3 times
local STEPS = { draw = 0.22, fill = 0.30, widen = 0.55, sub = 0.15 } -- the opening sound plays as it widens
local NEXT_STEP = { draw = "fill", fill = "widen", widen = "sub", sub = "talk" }
local CLOSE_TIME = 0.25
local CHARS_PER_SEC = 45       -- how fast the words type out
local FADE = 18                -- characters in the soft edge of the typing
local NEXT_GAP = 2.5           -- seconds a finished line waits when another is already waiting
local QUEUE_MAX = 5            -- calls waiting (a fight, the AFK screen)
local LINES_MAX = 8            -- messages kept per waiting call

local codec, current = nil, nil
local queue = {}

local function DB() return ns.db.codec end
local function Plain(v) if ns.IsSecret(v) then return nil end return v end

local function InFight()
    if InCombatLockdown() then return true end
    local v = UnitAffectingCombat("player")
    return not ns.IsSecret(v) and v and true or false
end

local function CanShow()
    if InFight() and not DB().inCombat then return false end
    if ns.AFKScreenShown and ns.AFKScreenShown() then return false end
    return true
end

-- Each contact gets a frequency of their own, always the same: 140.00 to 142.99.
local function Frequency(key)
    key = Plain(key)
    if not key or key == "" then return "---.--" end
    key = tostring(key):lower()
    local h = 0
    for i = 1, #key do h = (h * 31 + key:byte(i)) % 1000003 end
    return ("%.2f"):format(140 + (h % 300) / 100)
end
ns.CodecFrequency = Frequency

local function Same(a, b)
    a, b = Plain(a), Plain(b)
    return a ~= nil and b ~= nil and a == b
end

-- Their unit, if they're somewhere the game can show them (target, group, nearby).
local function UnitFor(guid)
    guid = Plain(guid)
    if not guid or guid == "" then return nil end
    if UnitTokenFromGUID then
        local ok, u = pcall(UnitTokenFromGUID, guid)
        if ok and Plain(u) then return u end
    end
    local list = { "target", "mouseover", "focus" }
    for i = 1, 4 do list[#list + 1] = "party" .. i end
    for i = 1, 40 do list[#list + 1] = "raid" .. i end
    for _, u in ipairs(list) do
        if UnitExists(u) and Plain(UnitGUID(u)) == guid then return u end
    end
end

-- What the game knows about a caller from their ID: class, race and sex (also when they're far away).
local function WhoIs(guid)
    guid = Plain(guid)
    if not (guid and GetPlayerInfoByGUID) then return nil end
    local ok, _, class, _, race, sex = pcall(GetPlayerInfoByGUID, guid)
    if not ok then return nil end
    return Plain(class), Plain(race), Plain(sex)
end

-- A Battle.net friend playing WoW on this game: their character's ID.
local function BNetGUID(bnetID)
    bnetID = Plain(bnetID)
    if not (bnetID and C_BattleNet and C_BattleNet.GetAccountInfoByID) then return nil end
    local ok, info = pcall(C_BattleNet.GetAccountInfoByID, bnetID)
    local game = ok and type(info) == "table" and info.gameAccountInfo
    return game and Plain(game.playerGuid) or nil
end

-- Each race's model (file IDs from the game's file list): { male, female }, newest model first.
local RACE_MODELS = {
    Human    = { { 1011653, 119940 }, { 1000764, 119563 } },
    Dwarf    = { { 878772, 118355 },  { 950080, 118135 } },
    NightElf = { { 974343, 120791 },  { 921844, 120590 } },
    Gnome    = { { 900914, 119159 },  { 940356, 119063 } },
    Draenei  = { { 1005887, 117721 }, { 1022598, 117437 } },
    Worgen   = { { 307454 },          { 307453 } },
    Orc      = { { 917116, 121287 },  { 949470, 121087 } },
    Scourge  = { { 959310, 121768 },  { 997378, 121608 } },
    Tauren   = { { 968705, 122055 },  { 986648, 121961 } },
    Troll    = { { 1022938, 122560 }, { 1018060, 122414 } },
    BloodElf = { { 1100087, 117170 }, { 1100258, 116921 } },
    Goblin   = { { 119376 },          { 119369 } },
}
ns.CODEC_RACE_MODELS = RACE_MODELS
local TALK_ANIM, STAND_ANIM = 60, 0   -- the game's "talk" and standing animations

local function ShortName(call)
    if call.bnet then return call.sender end -- a Battle.net name, shown as the game gives it
    local s = Plain(call.sender)
    if not s then return call.sender end
    if Ambiguate then s = Ambiguate(s, "short") else s = (s:gsub("%-.*$", "")) end
    return s:upper()
end

local function HoldFor(text)
    text = Plain(text)
    if not text then return 8 end
    return math.min(12, 3 + #text / 15)
end

local function Ease(p) return 1 - (1 - p) * (1 - p) end

-- === VOICES ===================================================================
-- The game's text-to-speech: Windows voices, with SAPI tags for the pitch.

-- How each kind of caller sounds: rate (-10 slow .. 10 fast) and pitch (-10 deep .. 10 high).
local BASE = { male = { rate = -1, pitch = -4 },   -- measured, deep, commanding
               female = { rate = 1, pitch = 0 } }  -- brisk, confident
local RACE_VOICE = {
    Human    = { 0, 0 },   Dwarf  = { -1, -2 }, NightElf = { -1, -1 }, Gnome  = { 2, 6 },
    Draenei  = { -1, -1 }, Worgen = { -1, -3 }, Orc      = { -1, -3 }, Scourge = { 0, -2 },
    Tauren   = { -2, -4 }, Troll  = { 0, -1 },  BloodElf = { 0, 1 },   Goblin = { 2, 4 },
}
ns.CODEC_VOICE = { BASE = BASE, RACE = RACE_VOICE }

-- Voice names (Windows, and Microsoft's natural voices: US, UK, Australia, Canada, Ireland, India...).
local MALE = { "david", "mark", "guy", "davis", "christopher", "eric", "andrew", "brian", "roger", "steffan",
    "george", "james", "ryan", "william", "thomas", "liam", "tony", "jason", "richard", "paul", "sean", "connor",
    "mitchell", "luke", "wayne", "sam", "prabhat", "abeo", "elimu", "chilemba", "ravi", "male" }
local FEMALE = { "zira", "hazel", "susan", "jenny", "aria", "ava", "emma", "michelle", "sonia", "libby",
    "natasha", "clara", "catherine", "linda", "heera", "eva", "jane", "nancy", "sara", "emily", "molly", "leah",
    "luna", "yan", "neerja", "ezinne", "rosa", "imani", "asilia", "female" }
local CHILD = { "ana", "maisie" } -- children's voices: never used for callers

local function Voices()
    if not (C_VoiceChat and C_VoiceChat.GetTtsVoices) then return {} end
    local ok, list = pcall(C_VoiceChat.GetTtsVoices)
    return ok and type(list) == "table" and list or {}
end

local function Matches(name, words)
    name = " " .. (name or ""):lower() .. " "
    for _, w in ipairs(words) do if name:find("%f[%a]" .. w .. "%f[%A]") then return true end end
    return false
end

-- The voices for "male" or "female": the one you picked, otherwise all that sound right (English
-- ones, if you have any), otherwise every voice you have.
local function VoicesFor(kind)
    local list = Voices()
    local picked = DB()[kind == "female" and "voiceFemale" or "voiceMale"]
    for _, v in ipairs(list) do if picked and v.name == picked then return { v.voiceID } end end
    local words = kind == "female" and FEMALE or MALE
    local english, any = {}, {}
    for _, v in ipairs(list) do
        if Matches(v.name, words) and not Matches(v.name, CHILD) then
            table.insert(any, v.voiceID)
            if (v.name or ""):lower():find("english") then table.insert(english, v.voiceID) end
        end
    end
    if #english > 0 then return english end
    if #any > 0 then return any end
    local all = {}
    for _, v in ipairs(list) do table.insert(all, v.voiceID) end
    return all
end

-- Everyone sounds like themselves: a number from their name picks their voice and nudges its
-- pitch (-3 .. 3) and pace (-2 .. 2), on top of their race. Always the same for the same person.
local function Personal(key)
    key = Plain(key)
    if not key or key == "" then return 0, 0, 0 end
    key = tostring(key):lower()
    local h = 5381
    for i = 1, #key do h = (h * 33 + key:byte(i)) % 2147483647 end
    return (h % 7) - 3, (math.floor(h / 7) % 5) - 2, math.floor(h / 35)
end
ns.CodecPersonal = Personal

local function VoiceFor(kind, pick)
    local list = VoicesFor(kind)
    if #list == 0 then return nil end
    return list[(pick or 0) % #list + 1]
end

local function Clean(text) -- item links read as their names; no colour codes, icons or raid marks
    text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("{.-}", "")
    return text
end
local function Escape(t) return (t:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
local function Clamp(v) return math.max(-10, math.min(10, v)) end

-- Reads a caller's words aloud. Returns about how long it takes, in seconds.
local function Speak(text, who)
    local db = DB()
    if not (db.voice and C_VoiceChat and C_VoiceChat.SpeakText) then return nil end
    text = Plain(text)
    if not text then return nil end
    text = Clean(text)
    if not text:find("%w") then return nil end
    local kind = who.sex == 3 and "female" or "male"
    local myPitch, myRate, pick = Personal(who.bnet and who.bnetID or who.sender)
    local voice = VoiceFor(kind, pick)
    if not voice then return nil end
    local base, race = BASE[kind], RACE_VOICE[who.race or ""] or { 0, 0 }
    local rate = Clamp(base.rate + race[1] + myRate + (db.voiceRate or 0))
    local pitch = Clamp(base.pitch + race[2] + myPitch)
    local said = ('<pitch absmiddle="%d">%s</pitch>'):format(pitch, Escape(text))
    local volume = math.floor((db.voiceVolume or 1) * 100 + 0.5)
    local ok = pcall(C_VoiceChat.SpeakText, voice, said, rate, volume, false)
    if not ok then -- before Midnight's change: (voiceID, text, destination, rate, volume)
        local dest = Enum and Enum.VoiceTtsDestination and Enum.VoiceTtsDestination.LocalPlayback or 1
        ok = pcall(C_VoiceChat.SpeakText, voice, said, dest, rate, volume)
    end
    if not ok then return nil end
    return #text / (14 * 1.07 ^ rate) + 0.4 -- about 14 letters a second at normal speed
end
ns.CodecSpeak = Speak

local function StopSpeaking()
    if C_VoiceChat and C_VoiceChat.StopSpeakingText then pcall(C_VoiceChat.StopSpeakingText) end
end

-- Plays the first of these files that's there.
local function PlayFirst(names)
    for _, name in ipairs(names) do
        local ok, willPlay = pcall(PlaySoundFile, FOLDER .. name, "Master")
        if ok and willPlay then return true end
    end
    return false
end
local function Ring() if DB().sound then PlayFirst({ "my_codec.ogg", "my_codec.mp3", "codec.ogg" }) end end
local function OpenSound() if DB().sound then PlayFirst({ "my_codec_open.ogg", "my_codec_open.mp3" }) end end
local function CloseSound() if DB().sound then PlayFirst({ "my_codec_close.ogg", "my_codec_close.mp3" }) end end

-- === DRAWING ==================================================================

local function Tex(parent, layer, c, a)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
    return t
end

local function Border(f, c, size)
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = Tex(f, "BORDER", c)
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(size)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(size)
        end
    end
end

local function Text(parent, font, size, c)
    local s = parent:CreateFontString(nil, "OVERLAY")
    s:SetFont(font, size, "")
    s:SetTextColor(c[1], c[2], c[3])
    return s
end

local function Arrow(parent, c, rotation)
    local t = parent:CreateTexture(nil, "OVERLAY")
    t:SetTexture(TRIANGLE)
    t:SetSize(9, 9)
    t:SetVertexColor(c[1], c[2], c[3])
    if rotation and t.SetRotation then t:SetRotation(rotation) end
    return t
end

local function Portrait(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(PORTRAIT_W, PORTRAIT_H)
    Tex(box, "BACKGROUND", { 0.01, 0.07, 0.075, 1 }):SetAllPoints()
    local function NewModel()
        local m = CreateFrame("PlayerModel", nil, box)
        m:SetPoint("TOPLEFT", 1, -1); m:SetPoint("BOTTOMRIGHT", -1, 1)
        m:Hide()
        return m
    end
    local model = NewModel()                 -- a real character (someone nearby, or you)
    local race = NewModel()                  -- their race, in full colour
    local shadow = NewModel()                -- their race, blacked out
    -- black it out: no light and black fog (whichever this version of the game supports)
    if shadow.SetFogColor then
        pcall(shadow.SetFogColor, shadow, 0, 0, 0); pcall(shadow.SetFogNear, shadow, 0); pcall(shadow.SetFogFar, shadow, 0.05)
    end
    if shadow.SetLight then
        local ok = CreateVector3D and CreateColor and pcall(shadow.SetLight, shadow, true, { omnidirectional = false,
            point = CreateVector3D(0, 0, 0), ambientIntensity = 0, ambientColor = CreateColor(0, 0, 0),
            diffuseIntensity = 0, diffuseColor = CreateColor(0, 0, 0) })
        if not ok then pcall(shadow.SetLight, shadow, true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0) end
    end
    for _, m in ipairs({ race, shadow }) do
        pcall(m.SetScript, m, "OnModelLoaded", function(self)
            self.loaded = true
            if self.SetPortraitZoom then self:SetPortraitZoom(0.9) end
            if self.talking ~= nil then pcall(self.SetAnimation, self, self.talking and TALK_ANIM or STAND_ANIM) end
        end)
    end
    local icon = box:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER"); icon:SetSize(84, 84)
    -- teal glass over the face: a tint, scanlines and the frame, above the 3D model
    local glass = CreateFrame("Frame", nil, box)
    glass:SetAllPoints(); glass:SetFrameLevel(box:GetFrameLevel() + 5)
    local tint = Tex(glass, "ARTWORK", { 0.15, 0.75, 0.75, 0.10 })
    tint:SetAllPoints(); tint:SetBlendMode("ADD")
    for y = 0, PORTRAIT_H, 3 do
        local t = Tex(glass, "OVERLAY", { 0, 0, 0, 0.28 })
        t:SetPoint("TOPLEFT", 0, -y); t:SetPoint("TOPRIGHT", 0, -y); t:SetHeight(1)
    end
    local shade = Tex(glass, "OVERLAY", { 0, 0, 0, 1 })  -- dims the side that isn't talking
    shade:SetAllPoints(); shade:SetAlpha(0)
    Border(glass, LINE, 1)
    box.model, box.race, box.shadow, box.icon, box.shade = model, race, shadow, icon, shade
    return box
end

local loadedIDs = {} -- model files that have loaded this session (no need to check them again)

local function Crest(box, class, bnet)
    box.model:Hide(); box.race:Hide(); box.shadow:Hide(); box.icon:Show(); box.raceModelID = nil
    if bnet then
        box.icon:SetTexture("Interface\\FriendsFrame\\Battlenet-Battleneticon"); box.icon:SetTexCoord(0, 1, 0, 1)
    elseif class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class] then
        box.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        box.icon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class]))
    else
        box.icon:SetTexture("Interface\\CharacterFrame\\TempPortrait"); box.icon:SetTexCoord(0, 1, 0, 1)
    end
end

-- Their race's model; if a file doesn't load in this version of the game, the next one, then the crest.
local function RaceFace(box, m, ids, i, class)
    local id = ids[i]
    if not id then Crest(box, class) return end
    box.raceModelID = id
    m.loaded = false
    pcall(m.SetModel, m, id)
    if m.SetPortraitZoom then m:SetPortraitZoom(0.9) end
    if loadedIDs[id] or not (m.HasScript and m:HasScript("OnModelLoaded")) then return end
    local token = (box.faceToken or 0) + 1
    box.faceToken = token
    C_Timer.After(1.5, function()
        if box.faceToken ~= token or box.raceModelID ~= id then return end -- another face since
        if m.loaded then loadedIDs[id] = true else RaceFace(box, m, ids, i + 1, class) end
    end)
end

-- who = { unit, class, race, sex, bnet }
local function SetFace(box, who)
    box.talking = nil
    box.faceToken = (box.faceToken or 0) + 1
    if who.unit and UnitExists(who.unit) then
        box.icon:Hide(); box.race:Hide(); box.shadow:Hide(); box.model:Show(); box.raceModelID = nil
        box.model:SetUnit(who.unit)
        if box.model.SetPortraitZoom then box.model:SetPortraitZoom(0.9) end
        box.live = box.model
        return
    end
    local ids = who.race and RACE_MODELS[who.race] and RACE_MODELS[who.race][who.sex == 3 and 2 or 1]
    if ids then
        local m = DB().silhouette and box.shadow or box.race
        box.icon:Hide(); box.model:Hide(); box.race:Hide(); box.shadow:Hide(); m:Show()
        box.live = m
        RaceFace(box, m, ids, 1, who.class)
        return
    end
    box.live = nil
    Crest(box, who.class, who.bnet)
end

-- The face on this side moves as they talk.
local function Talking(box, on)
    if box.talking == on then return end
    box.talking = on
    local m = box.live
    if m and m:IsShown() and m.SetAnimation then
        m.talking = on
        pcall(m.SetAnimation, m, on and TALK_ANIM or STAND_ANIM)
    end
end

-- The signal meter: a column of bars up the left, then an arm along the top. level 0..1.
local COLUMN_SHARE, ARM_SHARE = 0.6, 0.3   -- the rest (0.1) is the thin top strip, lit only when loud
local function Meter(f, level)
    f.level = level
    local n = #f.column
    local lit = math.floor(math.min(level, COLUMN_SHARE) / COLUMN_SHARE * n + 0.5)
    for i, b in ipairs(f.column) do
        local c = i <= lit and LIT or DIM
        b:SetColorTexture(c[1], c[2], c[3], 1)
    end
    local arm = math.max(0, math.min(1, (level - COLUMN_SHARE) / ARM_SHARE))
    f.armLit:SetWidth(math.max(0.01, f.armLit.full * arm)); f.armLit:SetShown(arm > 0)
    local top = math.max(0, math.min(1, (level - COLUMN_SHARE - ARM_SHARE) / (1 - COLUMN_SHARE - ARM_SHARE)))
    f.topLit:SetWidth(math.max(0.01, f.topLit.full * top)); f.topLit:SetShown(top > 0)
end

local Close, Flush, Answer -- below

local function Reply()
    local c = current
    if not c or not Plain(c.sender) then return end
    if c.bnet then
        if ChatFrame_SendBNetTell then pcall(ChatFrame_SendBNetTell, c.sender) end
    elseif ChatFrame_SendTell then pcall(ChatFrame_SendTell, c.sender)
    elseif ChatFrameUtil and ChatFrameUtil.SendTell then pcall(ChatFrameUtil.SendTell, c.sender) end
end

local function SavePlace(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint()
    DB().point = { point, x, y }
end

local function Build()
    local f = CreateFrame("Button", "SCUI_Codec", UIParent)
    f:SetSize(WIDTH, OUTER_H + GAP + SUB_PAD + 36)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    local p = DB().point
    if p then f:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else f:SetPoint("TOP", UIParent, "TOP", 0, -120) end
    f:Hide()

    -- the outer frame, which slides open to both sides
    local outer = CreateFrame("Frame", nil, f)
    outer:SetPoint("TOP"); outer:SetSize(PANEL_W, OUTER_H)
    Tex(outer, "BACKGROUND", BG):SetAllPoints()
    Border(outer, LINE, 1)
    for _, c in ipairs({ { "TOP", "TOPLEFT", -7, -4 }, { "BOTTOM", "BOTTOMLEFT", -7, 4 },
                         { "TOP", "TOPRIGHT", 7, -4 }, { "BOTTOM", "BOTTOMRIGHT", 7, 4 } }) do
        local tick = Tex(outer, "BORDER", LINE)
        tick:SetSize(4, 11)
        tick:SetPoint(c[1], outer, c[2], c[3], c[4])
    end
    f.outer = outer

    f.left = Portrait(f)
    f.left:SetPoint("TOPLEFT", SIDE_W / 2 - PORTRAIT_W / 2, -(OUTER_H - PORTRAIT_H) / 2)
    f.right = Portrait(f)
    f.right:SetPoint("TOPRIGHT", -(SIDE_W / 2 - PORTRAIT_W / 2), -(OUTER_H - PORTRAIT_H) / 2)

    -- the middle panel: PTT, the signal meter, the frequency, MEM. and TUNE
    local panel = CreateFrame("Frame", nil, f)
    panel:SetPoint("TOP"); panel:SetSize(PANEL_W, OUTER_H)
    panel:SetFrameLevel(outer:GetFrameLevel() + 3)
    panel.bg = Tex(panel, "BACKGROUND", BG); panel.bg:SetAllPoints()
    -- the outline, which draws itself
    panel.top = Tex(panel, "BORDER", LINE);    panel.top:SetPoint("TOPLEFT");        panel.top:SetHeight(1)
    panel.right = Tex(panel, "BORDER", LINE);  panel.right:SetPoint("TOPRIGHT");     panel.right:SetWidth(1)
    panel.bottom = Tex(panel, "BORDER", LINE); panel.bottom:SetPoint("BOTTOMRIGHT"); panel.bottom:SetHeight(1)
    panel.left = Tex(panel, "BORDER", LINE);   panel.left:SetPoint("BOTTOMLEFT");    panel.left:SetWidth(1)
    local inside = CreateFrame("Frame", nil, panel)
    inside:SetAllPoints()
    panel.inside = inside
    local ptt = Text(inside, FONT, 10, LABEL)
    ptt:SetPoint("TOPLEFT", 17, -9); ptt:SetText("PTT")
    -- the meter: the top strip, the arm under it, and the column of bars
    local topDim = Tex(inside, "ARTWORK", DIM); topDim:SetPoint("TOPLEFT", 19, -26); topDim:SetSize(146, 9)
    f.topLit = Tex(inside, "OVERLAY", LIT); f.topLit:SetPoint("TOPLEFT", 19, -26); f.topLit:SetHeight(9); f.topLit.full = 146
    local armDim = Tex(inside, "ARTWORK", DIM); armDim:SetPoint("TOPLEFT", 19, -36); armDim:SetSize(112, 10)
    f.armLit = Tex(inside, "OVERLAY", LIT); f.armLit:SetPoint("TOPLEFT", 19, -36); f.armLit:SetHeight(10); f.armLit.full = 112
    f.column = {}
    for i = 1, 7 do
        local b = Tex(inside, "ARTWORK", DIM)
        b:SetSize(35, 10)
        b:SetPoint("BOTTOMLEFT", inside, "TOPLEFT", 14, -124 + (i - 1) * 11)
        f.column[i] = b
    end
    local freq = Text(inside, FONT_BOLD, 17, DIGIT)
    freq:SetPoint("RIGHT", inside, "TOPRIGHT", -16, -89)
    f.freq = freq
    local strip = Tex(inside, "BORDER", LINE)
    strip:SetPoint("TOPLEFT", 0, -131); strip:SetPoint("TOPRIGHT", 0, -131); strip:SetHeight(1)
    local down = Arrow(inside, LABEL, -math.pi / 2); down:SetPoint("LEFT", inside, "TOPLEFT", 7, -140.5)
    local mem = Text(inside, FONT, 8, LABEL); mem:SetPoint("LEFT", down, "RIGHT", 3, 0); mem:SetText("MEM.")
    local right = Arrow(inside, LABEL, 0); right:SetPoint("RIGHT", inside, "TOPRIGHT", -7, -140.5)
    local tune = Text(inside, FONT, 8, LABEL); tune:SetPoint("RIGHT", right, "LEFT", -6, 0); tune:SetText("TUNE")
    local left = Arrow(inside, LABEL, math.pi); left:SetPoint("RIGHT", tune, "LEFT", -6, 0)
    f.panel = panel

    -- the subtitle box
    local subbox = CreateFrame("Frame", nil, f)
    subbox:SetPoint("TOPLEFT", 0, -(OUTER_H + GAP)); subbox:SetPoint("TOPRIGHT", 0, -(OUTER_H + GAP))
    subbox:SetHeight(SUB_PAD + 36)
    Tex(subbox, "BACKGROUND", BG):SetAllPoints()
    Border(subbox, LINE, 1)
    local speaker = subbox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    speaker:SetPoint("TOP", 0, -10)
    f.speaker = speaker
    local sub = subbox:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sub:SetFont("Fonts\\FRIZQT__.TTF", 14, "")
    sub:SetPoint("TOP", speaker, "BOTTOM", 0, -5)
    sub:SetWidth(WIDTH - 48)
    sub:SetJustifyH("CENTER")
    sub:SetWordWrap(true)
    f.sub, f.subbox = sub, subbox

    -- the CALL sign
    local call = CreateFrame("Button", nil, f)
    call:SetSize(98, 19)
    call:SetPoint("CENTER", f, "TOP", 0, -OUTER_H / 2 + 6)
    Tex(call, "BACKGROUND", RED):SetAllPoints()
    local callText = Text(call, FONT_BOLD, 13, { 0.18, 0, 0 })
    callText:SetPoint("CENTER", 0, 0); callText:SetText("CALL")
    local push = Text(call, FONT, 8, { 0.85, 0.85, 0.85 })
    push:SetPoint("TOP", call, "BOTTOM", 0, -3); push:SetText("CLICK TO ANSWER")
    call:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    call:RegisterForDrag("LeftButton")
    call:SetScript("OnClick", function(_, button)
        if button == "RightButton" then Close() else Answer() end
    end)
    call:SetScript("OnDragStart", function() if IsShiftKeyDown() then f:StartMoving() end end)
    call:SetScript("OnDragStop", function() SavePlace(f) end)
    call:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Incoming call", 1, 0.3, 0.2)
        if current then GameTooltip:AddLine(current.shortName, 1, 1, 1) end
        GameTooltip:AddLine("Left-click: answer. Right-click: decline.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    call:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.call = call

    f.playerName = (Plain(UnitName("player")) or "YOU"):upper()

    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnClick", function(_, button)
        if button == "RightButton" then Close() else Reply() end
    end)
    f:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", SavePlace)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Codec", DIGIT[1], DIGIT[2], DIGIT[3])
        GameTooltip:AddLine("Left-click: reply. Right-click: hang up.", 1, 1, 1)
        GameTooltip:AddLine("Shift-drag: move. Ctrl-scroll: size.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)

    codec = f
    ns.Scalable(f, "codec", function(point, x, y) DB().point = { point, x, y } end)
    if ns.SEGMENTS.codec then
        ns.SEGMENTS.codec.after = function() -- 3D models don't follow a size change by themselves
            if current and f:IsShown() then SetFace(f.right, { unit = "player" }) end
        end
    end
end

-- How far each step of the opening has got (p from 0 to 1).
local function Render(f, step, p)
    local panel = f.panel
    if step == "draw" then
        local w, h = PANEL_W * p, OUTER_H * p
        panel.top:SetWidth(math.max(0.01, w)); panel.bottom:SetWidth(math.max(0.01, w))
        panel.right:SetHeight(math.max(0.01, h)); panel.left:SetHeight(math.max(0.01, h))
        panel.bg:SetAlpha(p)
    elseif step == "fill" then
        panel.inside:SetAlpha(p)
    elseif step == "widen" then
        f.outer:SetAlpha(1)
        f.outer:SetWidth(PANEL_W + (WIDTH - PANEL_W) * Ease(p))
        local face = math.max(0, (p - 0.5) * 2)
        f.left:SetAlpha(face); f.right:SetAlpha(face)
    elseif step == "sub" then
        f.subbox:SetAlpha(p)
    end
end

-- Everything as it is before the codec opens: only the CALL sign.
local function Reset(f)
    for _, step in ipairs({ "draw", "fill", "widen", "sub" }) do Render(f, step, 0) end
    f.outer:SetAlpha(0)
    f.outer:SetWidth(PANEL_W)
    f.left:SetAlpha(0); f.right:SetAlpha(0)
    Meter(f, 0)
end

local function PrepareLine()
    local f, line = codec, current.lines[current.idx]
    local mine = line.side == "right"
    f.left.shade:SetAlpha(mine and 0.55 or 0)
    f.right.shade:SetAlpha(mine and 0 or 0.55)
    if mine then
        f.speaker:SetText(f.playerName)
        f.speaker:SetTextColor(DIGIT[1], DIGIT[2], DIGIT[3])
    else
        f.speaker:SetText(current.shortName)
        local c = current.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[current.class]
        if current.bnet then f.speaker:SetTextColor(0.51, 0.77, 1)
        elseif c then f.speaker:SetTextColor(c.r, c.g, c.b)
        else f.speaker:SetTextColor(1, 1, 1) end
    end
    f.sub:SetText(line.text)
    local plain = Plain(line.text)
    f.textLen = plain and math.min(#plain, 400) or 255
    f.progress, f.typing, f.meterClock = 0, false, 0
    if f.sub.SetAlphaGradient then f.sub:SetAlphaGradient(0, FADE) end
    local h = math.max(18, tonumber(Plain(f.sub:GetStringHeight())) or 36)
    f.subbox:SetHeight(SUB_PAD + h)
    f:SetHeight(OUTER_H + GAP + SUB_PAD + h)
end

local function StartTyping()
    local f = codec
    f.typing = true
    local line = current.lines[current.idx]
    local mine = line.side == "right"
    Talking(f.left, not mine); Talking(f.right, mine)
    f.speechEnd = nil
    if not mine then
        local secs = Speak(line.text, current)
        if secs then f.speechEnd = GetTime() + secs end
    end
end

local function StillSpeaking(f) return f.speechEnd and GetTime() < f.speechEnd end

local function MeterJump(f, elapsed)
    f.meterClock = (f.meterClock or 0) + elapsed
    if f.meterClock > 0.08 then
        f.meterClock = 0
        Meter(f, (f.level or 0) * 0.35 + (0.25 + math.random() * 0.75) * 0.65) -- jumps with the "voice"
    end
end

local function ShowLine()
    PrepareLine()
    StartTyping()
end

local function Talk(f, elapsed)
    if f.typing then
        f.progress = f.progress + elapsed * CHARS_PER_SEC
        if f.sub.SetAlphaGradient then f.sub:SetAlphaGradient(math.floor(f.progress), FADE) end
        MeterJump(f, elapsed)
        if f.progress >= f.textLen + FADE then
            f.typing = false
            if f.sub.SetAlphaGradient then f.sub:SetAlphaGradient(1024, FADE) end
            if not StillSpeaking(f) then Meter(f, 0); Talking(f.left, false); Talking(f.right, false) end
            f.holdLeft = HoldFor(current.lines[current.idx].text)
            if current.idx < #current.lines then f.holdLeft = math.min(f.holdLeft, NEXT_GAP) end
            if f.speechEnd then f.holdLeft = math.max(f.holdLeft, f.speechEnd - GetTime() + 0.3) end -- let them finish
        end
        return
    end
    -- the words are all there; the voice may still be going
    if f.speechEnd then
        if StillSpeaking(f) then MeterJump(f, elapsed)
        else f.speechEnd = nil; Meter(f, 0); Talking(f.left, false); Talking(f.right, false) end
    end
    if f:IsMouseOver() then return end -- reading it: it waits
    f.holdLeft = (f.holdLeft or 0) - elapsed
    if f.holdLeft > 0 then return end
    if current.idx < #current.lines then
        current.idx = current.idx + 1
        ShowLine()
    else
        Close()
    end
end

local function OnUpdate(f, elapsed)
    if f.closing then
        f.closeT = f.closeT + elapsed
        local p = math.min(1, f.closeT / CLOSE_TIME)
        f:SetAlpha(1 - p)
        f.outer:SetWidth(WIDTH - (WIDTH - PANEL_W) * p)
        if p >= 1 then f.closing = false; f:Hide() end
        return
    end
    -- a big step (a lag spike, or the tests) runs through as many steps as it covers
    while current and elapsed > 0 do
        local step = f.step
        if step == "ring" then
            f.t = f.t + elapsed
            elapsed = 0
            f.call:SetAlpha(math.floor(f.t / 0.3) % 2 == 0 and 1 or 0.15)
            if DB().autoAnswer then
                if f.t >= RING_TIME then elapsed = f.t - RING_TIME; Answer() end
            elseif f.t >= f.nextRing and f.rings < 3 then
                f.rings, f.nextRing = f.rings + 1, f.nextRing + RING_AGAIN
                Ring()
            end
        elseif STEPS[step] then
            local left = STEPS[step] - f.t
            if elapsed < left then
                f.t = f.t + elapsed; elapsed = 0
                Render(f, step, f.t / STEPS[step])
            else
                elapsed = elapsed - left
                Render(f, step, 1)
                f.step, f.t = NEXT_STEP[step], 0
                if f.step == "widen" then OpenSound() end -- in the game, the sound comes as the frame slides open
                if f.step == "talk" then StartTyping() end
            end
        else -- talking
            Talk(f, elapsed)
            elapsed = 0
        end
    end
end

local function Open(call)
    if not codec then Build(); codec:SetScript("OnUpdate", OnUpdate) end
    local f = codec
    current = call
    call.idx = 1
    call.shortName = ShortName(call)
    local guid = call.bnet and BNetGUID(call.bnetID) or call.guid
    local class, race, sex = WhoIs(guid)
    call.class, call.race, call.sex = class, race, sex
    f.freq:SetText(Frequency(call.bnet and call.bnetID or call.sender))
    f.closing = false
    Reset(f)
    f:SetAlpha(1)
    f:EnableMouse(false) -- only the CALL sign takes clicks until it's answered
    f.call:Show(); f.call:SetAlpha(1)
    f.step, f.t, f.rings, f.nextRing = "ring", 0, 1, RING_AGAIN
    f:Show()
    -- faces once the window is showing (3D models only take a character while shown)
    SetFace(f.left, { unit = UnitFor(guid), class = class, race = race, sex = sex, bnet = call.bnet and not race })
    SetFace(f.right, { unit = "player" })
    PrepareLine()
    Ring()
end

function Answer()
    local f = codec
    if not (current and f and f.step == "ring") then return end
    f.call:Hide()
    f:EnableMouse(true)
    f.step, f.t = "draw", 0
end

function Close(now)
    if not codec then return end
    local wasOpen = current and codec.step ~= "ring"
    current = nil
    codec.typing, codec.speechEnd = false, nil
    if wasOpen then StopSpeaking() end
    if now or not codec:IsShown() then
        codec.closing = false
        codec:Hide()
    else
        if wasOpen then CloseSound() end
        codec.closing, codec.closeT = true, 0
        C_Timer.After(CLOSE_TIME + 0.05, function() if not current then codec.closing = false; codec:Hide() end end)
    end
    C_Timer.After(0.5, function() Flush() end)
end

function Flush()
    if current or #queue == 0 or not CanShow() then return end
    Open(table.remove(queue, 1))
end

local function Enqueue(call)
    for _, q in ipairs(queue) do
        if q.bnet == call.bnet and Same(q.sender, call.sender) then
            table.insert(q.lines, call.lines[1])
            if #q.lines > LINES_MAX then table.remove(q.lines, 1) end
            return
        end
    end
    table.insert(queue, call)
    if #queue > QUEUE_MAX then table.remove(queue, 1) end
end

-- Another line for the call on screen (theirs or your reply).
local function AddLine(text, side)
    table.insert(current.lines, { text = text, side = side })
    if codec.step == "talk" and not codec.typing then
        codec.holdLeft = math.min(codec.holdLeft or 0, NEXT_GAP)
        if codec.speechEnd then codec.holdLeft = math.max(codec.holdLeft, codec.speechEnd - GetTime() + 0.3) end
    end
end

-- Spam blockers and other chat filters get their say first.
local function Filtered(event, ...)
    if not ChatFrame_GetMessageEventFilters then return false end
    local ok, filters = pcall(ChatFrame_GetMessageEventFilters, event)
    if not ok or type(filters) ~= "table" then return false end
    for _, fn in ipairs(filters) do
        local ok2, stop = pcall(fn, ChatFrame1, event, ...)
        if ok2 and not ns.IsSecret(stop) and stop == true then return true end
    end
    return false
end

local function Incoming(call)
    local db = DB()
    if not db.enabled or (call.bnet and not db.bnet) then return end
    if current and codec and codec:IsShown() and current.bnet == call.bnet and Same(current.sender, call.sender) then
        AddLine(call.lines[1].text, "left") -- the same person keeps talking
        return
    end
    if current or not CanShow() then Enqueue(call) return end
    Open(call)
end
ns.CodecIncoming = Incoming

ns.On("CHAT_MSG_WHISPER", function(event, ...)
    local text, sender, _, _, _, flags = ...
    local guid = select(12, ...)
    if Filtered(event, ...) then return end
    if Same(sender, UnitName("player")) then return end
    Incoming({ text = text, sender = sender, guid = guid, gm = Plain(flags) == "GM", lines = { { text = text, side = "left" } } })
end)

ns.On("CHAT_MSG_BN_WHISPER", function(event, ...)
    local text, sender = ...
    local bnetID = select(13, ...)
    if Filtered(event, ...) then return end
    Incoming({ text = text, sender = sender, bnet = true, bnetID = bnetID, lines = { { text = text, side = "left" } } })
end)

-- Your answers show on your side, if that call is on screen.
ns.On("CHAT_MSG_WHISPER_INFORM", function(_, text, target)
    if not (DB().replies and current and codec and codec:IsShown()) or current.bnet then return end
    if Same(current.sender, target) or Same(Ambiguate and Plain(current.sender) and Ambiguate(current.sender, "short"), target) then
        AddLine(text, "right")
    end
end)
ns.On("CHAT_MSG_BN_WHISPER_INFORM", function(_, text, ...)
    local bnetID = select(12, ...)
    if not (DB().replies and current and codec and codec:IsShown()) or not current.bnet then return end
    if Same(current.bnetID, bnetID) then AddLine(text, "right") end
end)

-- A fight starts: hang up (it's still in chat). Calls that came in wait until it's over.
ns.On("PLAYER_REGEN_DISABLED", function()
    if current and not DB().inCombat then Close(true) end
end)
ns.On("PLAYER_REGEN_ENABLED", function() C_Timer.After(1, Flush) end)
ns.On("PLAYER_FLAGS_CHANGED", function() C_Timer.After(0.5, Flush) end) -- back from the AFK screen

ns.Command("codec", function(rest)
    local db = DB()
    local cmd = (rest or ""):lower():match("^(%S*)")
    if cmd == "test" then
        local unit = UnitExists("target") and UnitIsPlayer and Plain(UnitIsPlayer("target")) and "target" or nil
        local sender = unit and Plain(UnitName(unit)) or "Shadow Contact"
        local text = "This is a test call. Left-click to reply, right-click to hang up. Shift-drag to move me, Ctrl-scroll to resize."
        if current then Close(true) end
        Incoming({ text = text, sender = sender, guid = unit and Plain(UnitGUID(unit)) or nil, lines = { { text = text, side = "left" } } })
        if #queue > 0 and not current then ns.Print("Codec: the call is waiting until you're out of combat.") end
    elseif cmd == "sound" then
        db.sound = not db.sound
        ns.Print("Codec sounds: " .. ns.OnOff(db.sound) .. ".")
    elseif cmd == "voices" then
        local list = Voices()
        if #list == 0 then ns.Print("Codec: no text-to-speech voices found (add them in Windows: Settings, Time & language, Speech).") return end
        ns.Print(("Codec voices: men share %d, women %d (each caller keeps one of them, with their own pitch and pace):"):format(
            #VoicesFor("male"), #VoicesFor("female")))
        for _, v in ipairs(list) do print(("  %d. %s"):format(v.voiceID, v.name or "?")) end
        print("  |cffffd100/stealthui codec voice male <number>|r or |cffffd100female <number>|r: everyone of that sex in one voice")
        print("  (still with their own pitch and pace); |cffffd100/stealthui codec voice male|r alone shares them out again.")
    elseif cmd == "voice" then
        local kind, num = (rest or ""):lower():match("^%S+%s+(%a+)%s*(%d*)")
        if kind ~= "male" and kind ~= "female" then ns.Print("Use: /stealthui codec voice male|female <number> (see /stealthui codec voices).") return end
        local key = kind == "female" and "voiceFemale" or "voiceMale"
        if num == "" then db[key] = nil; ns.Print(("Codec: %s callers share out all the voices again."):format(kind)) return end
        for _, v in ipairs(Voices()) do
            if v.voiceID == tonumber(num) then db[key] = v.name; ns.Print(("Codec: %s voice is now %s."):format(kind, v.name)) return end
        end
        ns.Print("Codec: no voice with that number (see /stealthui codec voices).")
    elseif cmd == "answer" then
        db.autoAnswer = not db.autoAnswer
        ns.Print("Calls answer by themselves: " .. ns.OnOff(db.autoAnswer) .. (db.autoAnswer and "." or " (click the CALL sign)."))
    elseif cmd == "reset" then
        db.point = nil
        if codec then codec:ClearAllPoints(); codec:SetPoint("TOP", UIParent, "TOP", 0, -120) end
        ns.Print("Codec window back in its place.")
    else
        ns.Print(("Codec calls for whispers: %s. Sounds: %s. Answer by themselves: %s."):format(
            ns.OnOff(db.enabled), ns.OnOff(db.sound), ns.OnOff(db.autoAnswer)))
        print("  |cffffd100/stealthui codec test|r — a test call (from your target if it's a player)")
        print("  |cffffd100/stealthui codec sound|r — sounds on or off (your own: Sounds\\my_codec, my_codec_open, my_codec_close)")
        print("  |cffffd100/stealthui codec answer|r — calls answer by themselves, or wait for your click")
        print("  |cffffd100/stealthui codec voices|r — the voices that read callers' words aloud, and picking them")
        print("  |cffffd100/stealthui codec reset|r — put the window back in its place")
    end
end, "whispers arrive as a codec call", 6)

end)
