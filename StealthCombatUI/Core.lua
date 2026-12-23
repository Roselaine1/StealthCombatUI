-- StealthCombatUI — Core
-- The shared foundation every other file builds on: saved settings, small helpers,
-- one event dispatcher, and the list of slash commands.
--
-- WHY SEVERAL FILES: Lua stops loading a file that has more than 200 local variables at
-- its top level ("too many local variables (limit is 200)"). Each file here gets its own
-- 200, and the files share what they need through one table, `ns`, which WoW hands to
-- every file of the same addon (that's what `local addonName, ns = ...` receives).

local addonName, ns = ...
ns.name = addonName

-- === CLASS ====================================================================
-- One addon for every class: shared parts work for everyone, and the rogue-only parts
-- (pickpocket coins, Shadow Ledger, lockpicking, the Pickpocket gear set) only appear on rogues.
ns.CLASS = select(2, UnitClass("player"))
function ns.IsClass(class) return ns.CLASS == class end
function ns.ClassName()
    local name = UnitClass("player")
    return type(name) == "string" and name or "Class"
end

-- === SETTINGS =================================================================

-- Every setting, with its default. On load, anything missing from your saved settings is
-- filled in from here, so new options appear after an update and your choices are kept.
ns.DEFAULTS = {
    alwaysShow          = false,  -- "UI Lock": everything always visible
    mmAngle             = 185,    -- minimap button position (degrees around the rim)
    peekKey             = "ALT",  -- hold to see everything: ALT, CTRL, SHIFT or NONE
    linger              = 4,      -- seconds the UI stays up after combat ends
    meterLinger         = 12,     -- seconds damage meters stay up after combat
    showOnEnemyTarget   = true,   -- show bars when you target something attackable
    showWhenRecovering  = true,   -- show bars + player frame while health or mana isn't full
    hideWhenMounted     = true,   -- mounted and out of combat: only hover or peek shows the UI
    showMenusInTown     = true,   -- in a city or inn: micro menu and bags stay visible
    autoDarnassian      = true,   -- Night Elves speak Darnassian when they log in
    cursorTooltip       = true,   -- tooltips follow the mouse
    chat = {
        fade      = true,         -- chat fades out when nothing's happening
        holdTime  = 15,           -- seconds chat stays up after a whisper/party/guild message
    },
    sparkles = {
        hover        = true,      -- sparkles at the cursor over clickable things
        npcs         = false,     -- twinkling glints over friendly NPCs
        setNPCPlates = false,     -- true if WE turned friendly NPC nameplates on
    },
    hud = {
        enabled  = true,          -- small health / energy / combo display under your character
        point    = { "CENTER", 0, -150 },
        vignette = true,          -- darkened screen edges while stealthed
        pickMarks = true,         -- coin glints over humanoids you haven't pickpocketed (while stealthed)
        timers   = true,          -- Slice and Dice and weapon poison / imbue bars (rogues, shamans)
        finisher = true,          -- finisher buttons glow at full combo points (rogues, druids)
    },
    controller = { enabled = false }, -- the gamepad interface (Controller.lua), and swapping to it by itself
    interrupt = { enabled = true }, -- your interrupt glows while the target casts something you can stop
    cooldowns = { enabled = true }, -- your big cooldowns in a row under your character
    portraitFX = {                -- effects around Blizzard's player and target portraits
        effects = true,           -- your class's effect (smoke, runes, flames...)
        stealth = true,           -- smoke ribbons and a half see-through frame in stealth
        target = true,            -- effects on the target's portrait too
        combo = true,             -- combo points as sparks around the target's portrait
        party = true,             -- a quiet class-colour ring on party portraits
        strength = 1,             -- 0.25 - 2
    },
    warnings = {
        durability   = true,      -- a heads-up when your gear gets low
        durabilityAt = 25,        -- percent
        bags         = true,      -- a heads-up when your bags are nearly full
        bagsAt       = 2,         -- free slots
    },
    toasts = {
        enabled   = true,         -- loot and coin pop up briefly near your character
        quietChat = true,         -- ...and those lines are left out of chat
    },
    wardrobe = {
        enabled = true,           -- automatic gear swapping (sets are per character)
        greyOut = true,           -- grey out (and lock) items in your bags that the Wardrobe protects
    },
    afkScreen = {
        enabled   = true,         -- a screen in your class's style while you're AFK
        spin      = true,         -- the camera slowly circles your character
        spinSpeed = 0.035,
        music     = true,         -- play Sounds\\my_afk_<class>.ogg while the screen is up, if you have one
        noir      = true,         -- (from before the scene looks) rogues' default look is Noir unless this is false;
                                  -- the look itself is per character, charDB.afkLook (AFKScenes.lua)
        noirOutfit = true,        -- dressed in a tuxedo for those scenes (off: her own gear)
        noirRain  = true,         -- the rain's patter in those scenes (on the Ambience channel)
        rainVolume = 1,           -- how loud
        cheapWorld = false,       -- the world behind a painted scene drawn at the lowest render scale (off: changing
                                  -- render scale flashes the screen, a quick minimize and maximize, on coming back)
    },
    stealthMusic = {
        enabled   = true,         -- music while stealthed (Sounds\\stealth.ogg, or your own my_ file)
        file      = "stealth.ogg",
        alert     = true,         -- when something knocks you out of stealth: your alert sound...
        alertFile = "my_alert.ogg",
        alertMusic = true,        -- ...then your alert music until combat drops (alertLength seconds in a test)
        alertMusicFile = "my_alertphase.ogg",
        alertLength = 21,
        exclaim   = true,         -- a red "!" over the mobs that spotted you
        evasion   = true,         -- use Evasion: your theme (my_evasion.ogg), looping...
        evasionFile = "my_evasion.ogg",
        evasionUntil = "buff",    -- ...while Evasion lasts ("fight": until the fight ends)
    },
    pvpSounds = {
        enabled = true,           -- play your own sound files on honorable kills and PvP deaths
        honor   = "honor.ogg",    -- file in the addon's Sounds folder
        death   = "death.ogg",
        duels   = true,           -- win a duel = kill sound, lose one = death sound
        channel = "Master",
    },
    bags = {
        autoSort = true,          -- keep bags in order: consumables, gear, other, space, quest, junk
        openReagentBag = true,    -- B also opens the reagent bag
    },
    bank = {
        autoSort = true,          -- at the bank, put it in the same order as your bags
    },
    lure = {
        enabled = true,           -- one-click lure button while a fishing pole is equipped
    },
    narrator = {
        enabled = true,           -- a noir voice-over as subtitles, now and then (Narrator.lua)
        clean   = false,          -- clean lines instead of salty ones
    },
    minimapGather = {
        enabled = true,           -- one minimap button holding every addon's minimap button (MinimapGather.lua)
        angle   = 265,            -- where it sits on the minimap's edge (below it, clear of the game's buttons)
        moved   = false,          -- you dragged it (the old default, 225, is only moved off if you didn't)
        columns = 6,              -- buttons per row in its panel
        open    = false,
    },
    sliceTimer = {
        enabled = true,           -- Slice and Dice time left, over the mob you hover (rogues)
    },
    nightfall = {
        enabled = true,           -- the pop-up round your character when Nightfall procs (Nightfall.lua, warlocks)
        size    = 1,              -- how big, from the screen's height
        height  = 0,              -- up or down from the screen's centre, in % of its height
        spread  = 1,              -- how wide the mist coils round you
        volume  = 0.5,            -- its whoosh (0: silent)
        deferToGame = true,       -- hide it while the game shows its own spell alert for Shadow Trance
    },
    brdRoute = {
        enabled = true,           -- the Blackrock Depths pickpocket route window and map (BRDRoute.lua)
    },
    training = {
        showKnown = false,
        trainer = {},   -- [class][spell name] = { icon, ranks = { [rank] = { l = level, c = price } } }, from the trainer
    },
    tumblers = {
        enabled = true,           -- a lock's pins clicking up while Pick Lock casts (Tumblers.lua)
        volume  = 1,              -- how loud their clicks are (0: silent)
    },
    killcam = {
        enabled = true,           -- the target's last look when Eviscerate kills it (KillCam.lua)
        volume  = 1,              -- how loud its sting is (0: silent)
        point   = nil,            -- where you moved it
    },
    camp = {
        enabled = true,           -- the camp button at a campfire with room (Camp.lua)
        point   = nil,            -- where you moved it
    },
    lockpick = {
        enabled = true,           -- one-click lockpicking window when a lockbox is in your bags
    },
    intel = {
        enabled     = true,       -- a briefing on the enemy you target (Intel.lua)
        stealthOnly = true,       -- only while you're stealthed
        sound       = true,       -- the codec opening and hang-up sounds (no ring)
        foreverDB   = true,       -- use ForeverDB (a separate data addon) if it's installed
    },
    codec = {
        enabled  = true,          -- whispers arrive as a codec call (Codec.lua)
        sound    = true,          -- the ring (Sounds\\codec.ogg, or my_codec.ogg), my_codec_open, my_codec_close
        autoAnswer = true,        -- the CALL sign blinks, then the codec opens by itself (off: click to answer)
        silhouette = true,        -- faraway callers: their race as a black silhouette (off: in full colour)
        bnet     = true,          -- Battle.net whispers too
        replies  = true,          -- your answers show on your side of the call
        inCombat = false,         -- during a fight calls wait until it's over
    },
    rareAlert = {
        enabled = true,           -- a pop-up, chat line and sound when a rare shows up
        sound   = true,
        flash   = true,           -- flash the game's taskbar icon if you're tabbed out
    },
    questClean = {
        enabled  = true,          -- quest items: what they're for, and clearing out finished ones
        tooltips = true,          -- quest item tooltips say which quest, who takes it and where
        notify   = true,          -- after turning in or abandoning a quest, say if finished items are waiting
    },
    questItems = {},              -- [itemID] = { [quest title] = { npc, zone, x, y, questID, turnin, repeatable, done } }
    questItemNames = {},          -- the same by item name, until the item is seen in your bags
    turnIns = {
        enabled = true,           -- hand in reputation turn-ins at quest givers (hold Shift to skip)
        cloth   = true,           -- wool, silk, mageweave and runecloth donations in the capitals
        motes   = true,           -- Motes of Unstable Magic in Dalaran
        extra   = {},             -- [quest title] = true: your own turn-ins (/stealthui turnin add)
        count   = 0,
    },
    merchant = {
        sellJunk    = true,       -- sell gray items when you open a vendor
        repair      = true,       -- repair gear at vendors that can
        guildRepair = false,      -- pay for repairs from the guild bank when allowed
    },
    modules = {},                 -- [key] = false for a module switched off in the modules window
    scales = {                    -- size of each window (0.5 - 2.0)
        kit = 1, hud = 1, lure = 1, toasts = 1, wardrobe = 1, lockpick = 1, ledger = 1, farm = 1, restock = 1, cooldowns = 1, settings = 1,
    },
    restock = {
        enabled = true,           -- buy the missing amount of your restock list when a vendor opens
    },
    restockSeen = {},             -- [itemID] = true for items a vendor you visited sells
    kit = {
        enabled     = true,       -- the class tools bar (only shows when a tool has something to do)
        waterTarget = 40,         -- mage: conjure water until you have this many
        foodTarget  = 20,         -- mage: ...and food
        poisonMH    = "instant",  -- rogue: poison for each weapon
        poisonOH    = "instant",
        off         = {},         -- [tool key] = true for tools you've turned off
    },
    buffs = {
        enabled   = true,         -- buff helper on the tools bar (mage, priest, druid, paladin)
        strangers = true,         -- also buff your target when they're not in your group
        skip      = { ["Thorns"] = true, ["Shadow Protection"] = true }, -- buffs it doesn't hand out
    },
    spellFX = {
        enabled = true,           -- action buttons light up in the spell's element when pressed
        size    = 1.00,           -- 0.5 - 1.5: how big and busy the effects are
    },
    uiScale = {
        enabled = false,          -- use our own UI scale (can go below the game's 64% minimum)
        value   = 0.50,           -- 0.30 - 1.00
    },
    auction = {
        autoScan = true,          -- full scan when you open the auction house (once per 15 min)
        tooltip  = true,          -- show auction prices in item tooltips
        lastScan = 0,             -- time of the last full scan REQUEST (the 15-minute limit is account-wide)
        lastComplete = 0,         -- time the last scan actually FINISHED and saved prices
        prices   = {},            -- [market key] = { [itemID] = { latest, seen, hist = { {day, price}, ... } } }
    },
    wisp = {
        enabled       = true,
        friends       = true,
        guild         = true,
        autoThreshold = 3,
        quietPlates   = true,
        model         = 10045,    -- 3D model display ID for the wisp; 0 = 2D orb
        contacts      = {},
        blocked       = {},
    },
}

-- Per-character data (the gold ledger), kept separate so each character has its own.
ns.CHAR_DEFAULTS = {
    ledgerShown = false,
    ledgerPoint = { "CENTER", 260, 80 },
    lockpickPoint = { "CENTER", 260, -60 },
    lurePoint = { "CENTER", 0, -230 },
    kitPoint = { "CENTER", 0, -260 },
    restock = {},             -- [itemID] = how many to keep
    questKeep = {},           -- [itemID] = true: quest items the cleanup never offers to delete
    poisonRecipes = {},       -- [made itemID] = { made = how many one craft makes, r = { { id, q }, ... } }, read from your Poisons window
    restockPoint = { "CENTER", 0, 80 },
    farm = { targets = {} },  -- what the farming tracker tracks, and its session
    farmPoint = { "TOPRIGHT", -240, -220 },
    farmShown = false,
    kitMemory = {},           -- your last armor, aura, demon, aspect, imbue
    ledger = {
        pick = { coins = 0, items = {}, picks = 0, loots = 0, activeTime = 0 },
        box  = { coins = 0, items = {}, opened = 0 },
    },
}

local function ApplyDefaults(target, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            -- Empty default tables (contacts, prices, items...) hold data, not settings: only create them.
            if type(target[k]) ~= "table" then target[k] = {} end
            if next(v) ~= nil and #v == 0 then ApplyDefaults(target[k], v) end
            if #v > 0 and #target[k] == 0 then -- list defaults like a saved position
                for i, item in ipairs(v) do target[k][i] = item end
            end
        elseif target[k] == nil then
            target[k] = v
        end
    end
end

-- Modules ask to be told once settings are loaded: ns.OnLoad(function(db, charDB) ... end)
local loadCallbacks = {}
function ns.OnLoad(fn) table.insert(loadCallbacks, fn) end

-- === HELPERS ==================================================================

-- A sound effect at its own volume (0 to 1). WoW can't set one sound's volume, so each effect
-- comes in four copies in Sounds: name.ogg at full, name_75, name_50 and name_25 (made by
-- tools/music/volume_copies.py). Nothing at 0. Returns what PlaySoundFile does (after pcall's ok).
function ns.PlayEffect(file, volume, channel)
    volume = tonumber(volume) or 1
    if volume <= 0.01 then return false end
    local level = math.min(4, math.max(1, math.floor(volume * 4 + 0.5)))
    local name = level < 4 and file:gsub("%.ogg$", "_" .. (level * 25) .. ".ogg") or file
    return pcall(PlaySoundFile, "Interface\\AddOns\\StealthCombatUI\\Sounds\\" .. name, channel or "SFX")
end

function ns.Print(msg)
    print("|cff66ccffStealthCombatUI:|r " .. msg)
end

-- The item buttons a bag or bank window shows. The bags list them as (index, button); the bank
-- window lists them from a pool, as (button, true): take whichever is the button.
function ns.ItemButtons(frame)
    local list = {}
    if not (type(frame) == "table" and frame.EnumerateValidItems and frame.IsShown and frame:IsShown()) then return list end
    local iter, state, start = frame:EnumerateValidItems()
    if type(iter) ~= "function" then return list end
    for k, v in iter, state, start do
        local b = type(v) == "table" and v or type(k) == "table" and k or nil
        if b then list[#list + 1] = b end
    end
    return list
end

-- An item button's bag and slot. Bank buttons name their tab and slot their own way.
function ns.ButtonSlot(b)
    local bag = (b.GetBankTabID and b:GetBankTabID()) or (b.GetBagID and b:GetBagID())
    local slot = (b.GetContainerSlotID and b:GetContainerSlotID()) or (b.GetID and b:GetID())
    return bag, slot
end

-- A line of typed-command help: only when the command was typed, not run by a settings button.
function ns.Help(text) if not ns.fromButton then print(text) end end

function ns.OnOff(v) return v and "|cff55ff77ON|r" or "|cffff5555OFF|r" end

function ns.IsSafeFrame(frame)
    return frame and (not frame.IsForbidden or not frame:IsForbidden())
end

-- Only touch a frame's alpha when it actually needs to change.
function ns.ApplyAlpha(frame, alpha)
    if ns.IsSafeFrame(frame) and frame.GetAlpha and math.abs(frame:GetAlpha() - alpha) > 0.001 then
        frame:SetAlpha(alpha)
    end
end

-- SECRET VALUES. Forever runs on the modern (Midnight) client: in combat and in instances
-- the game can hand addons "secret" values (names, health, casts...) that addon code may
-- display but not compare, do maths on, or test with if/and/or. Check before touching.
ns.IsSecret = ns.Hidden.Is   -- (Hidden.lua: shared with the other addons)

function ns.Plain(s)
    return not ns.IsSecret(s) and type(s) == "string" and s ~= ""
end

-- Glows drawn over action buttons ({ [button] = glow }) fade with their button, so a bar the
-- Fader has hidden shows no glow. Used by the finisher and interrupt glows.
function ns.MatchButtonAlpha(glows)
    for b, g in pairs(glows) do
        if g:IsShown() then
            local ok, a = pcall(b.GetEffectiveAlpha, b)
            if not ok or ns.IsSecret(a) or type(a) ~= "number" then a = 1 end
            g:SetAlpha(b:IsVisible() and a or 0)
        end
    end
end

-- Game settings (CVars): modern client keeps these under C_CVar.
function ns.GetSetting(name)
    if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
    return GetCVar and GetCVar(name)
end
function ns.ChangeSetting(name, value)
    if C_CVar and C_CVar.SetCVar then return pcall(C_CVar.SetCVar, name, value) end
    return pcall(SetCVar, name, value)
end

-- Money as text with coin icons, e.g. 1g 79s 3c.
function ns.Money(copper)
    copper = math.floor(copper or 0)
    if GetMoneyString then return GetMoneyString(copper, true) end
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    return (g > 0 and (g .. "g ") or "") .. ((g > 0 or s > 0) and (s .. "s ") or "") .. c .. "c"
end

function ns.ItemIDFromLink(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

-- A cluster of twinkling stars on a frame. Used for NPC glints and pickpocket coins.
function ns.CreateGlint(parent, color, size)
    local glint = CreateFrame("Frame", nil, parent)
    size = size or 26
    glint:SetSize(size, size)
    local stars = { { 0, 0, 0.7, 0 }, { -0.35, 0.25, 0.4, 0.35 }, { 0.3, -0.2, 0.35, 0.7 } }
    for _, s in ipairs(stars) do
        local star = glint:CreateTexture(nil, "ARTWORK")
        star:SetTexture("Interface\\Cooldown\\star4")
        star:SetBlendMode("ADD")
        star:SetVertexColor(color[1], color[2], color[3])
        star:SetSize(size * s[3], size * s[3])
        star:SetPoint("CENTER", size * s[1], size * s[2])
        star:SetAlpha(0)

        local twinkle = star:CreateAnimationGroup()
        twinkle:SetLooping("REPEAT")
        local appear = twinkle:CreateAnimation("Alpha")
        appear:SetFromAlpha(0); appear:SetToAlpha(1)
        appear:SetDuration(0.4); appear:SetStartDelay(s[4]); appear:SetSmoothing("OUT"); appear:SetOrder(1)
        local turn = twinkle:CreateAnimation("Rotation")
        turn:SetDegrees(-90); turn:SetDuration(1.0); turn:SetStartDelay(s[4]); turn:SetOrder(1)
        local vanish = twinkle:CreateAnimation("Alpha")
        vanish:SetFromAlpha(1); vanish:SetToAlpha(0)
        vanish:SetDuration(0.6); vanish:SetSmoothing("IN"); vanish:SetOrder(2)
        local rest = twinkle:CreateAnimation("Alpha")
        rest:SetFromAlpha(0); rest:SetToAlpha(0); rest:SetDuration(1.2); rest:SetOrder(3)
        twinkle:Play()
    end
    return glint
end

-- === EVENTS ===================================================================
-- One frame listens for everything; modules subscribe with ns.On(event, handler).
-- A handler that errors is reported once and doesn't stop the others.

local handlers = {}
local eventFrame = CreateFrame("Frame")
local reported = {}

-- An event this version of the game doesn't have is skipped quietly (the handler just never
-- runs), so a name that only exists in another client can't break loading.
function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
        if not ok then ns.unknownEvents = ns.unknownEvents or {}; ns.unknownEvents[event] = true end
    end
    table.insert(handlers[event], fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    if event ~= "ADDON_LOADED" and not ns.db then return end
    for _, fn in ipairs(handlers[event]) do
        local ok, err = pcall(fn, event, ...)
        if not ok and not reported[err] then
            reported[err] = true
            geterrorhandler()(err)
        end
    end
end)

-- === SLASH COMMANDS ===========================================================
-- Modules add their own: ns.Command("hud", handler, "help text", order)

ns.commands = {}
function ns.Command(name, fn, help, order)
    ns.commands[name] = { fn = fn, help = help, order = order or 50 }
end

-- === SIZES ====================================================================
-- Every window of the addon can be resized on its own: hold Ctrl and scroll over it, use the
-- sliders in settings, or /stealthui size. Sizes are kept per window (account-wide);
-- positions stay where they were.

ns.SEGMENTS = {}
ns.SEGMENT_LABELS = {
    kit = "Class tools bar", hud = "Health / power HUD", lure = "Lure button", toasts = "Loot pop-ups",
    wardrobe = "Wardrobe window", lockpick = "Lockpicking window", ledger = "Shadow Ledger",
    farm = "Farming tracker", restock = "Restock list", cooldowns = "Cooldown strip", settings = "Settings window",
    codec = "Codec window", intel = "Intel panel", camp = "Camp button", killcam = "Kill-cam",
}
ns.SEGMENT_ORDER = { "cooldowns", "kit", "hud", "lure", "toasts", "farm", "restock", "wardrobe", "lockpick", "ledger", "codec", "intel", "camp", "killcam" }
local MIN_SIZE, MAX_SIZE = 0.5, 2.0

local function SegmentScale(key) return (ns.db and ns.db.scales[key]) or 1 end
ns.SegmentScale = SegmentScale

-- keepPlace: the window was already showing at another size; keep it on the same spot.
function ns.ApplySegmentScale(key, keepPlace)
    local seg = ns.SEGMENTS[key]
    if not seg or not ns.db then return end
    local f = seg.frame
    if InCombatLockdown() and f.IsProtected and f:IsProtected() then seg.pending = true return end
    local new, old = SegmentScale(key), f:GetScale() or 1
    if math.abs(new - old) < 0.001 then return end
    local point, rel, relPoint, x, y = f:GetPoint()
    f:SetScale(new)
    if keepPlace and point and type(x) == "number" and type(y) == "number" then
        x, y = x * old / new, y * old / new
        f:ClearAllPoints()
        f:SetPoint(point, rel, relPoint, x, y)
        if seg.save then seg.save(point, x, y) end
    end
    if seg.after then seg.after(new) end -- e.g. 3D models, which don't follow a scale change by themselves
end

function ns.SetSegmentScale(key, value)
    value = math.floor(math.max(MIN_SIZE, math.min(MAX_SIZE, value)) * 20 + 0.5) / 20
    ns.db.scales[key] = value
    ns.ApplySegmentScale(key, true)
    return value
end

-- Registers a window: save(point, x, y) stores its position after a resize.
function ns.Scalable(frame, key, save)
    ns.SEGMENTS[key] = { frame = frame, save = save }
    if ns.db then ns.ApplySegmentScale(key, false) end
    frame:SetScript("OnMouseWheel", function(self, delta)
        if not IsControlKeyDown() or InCombatLockdown() then return end
        local v = ns.SetSegmentScale(key, SegmentScale(key) + delta * 0.05)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(("%s: %d%%"):format(ns.SEGMENT_LABELS[key] or key, math.floor(v * 100 + 0.5)))
        GameTooltip:Show()
    end)
end

ns.On("MODIFIER_STATE_CHANGED", function()
    if InCombatLockdown() then return end
    local ctrl = IsControlKeyDown() and true or false -- the wheel only belongs to us while Ctrl is held
    for _, seg in pairs(ns.SEGMENTS) do
        if seg.frame.EnableMouseWheel then seg.frame:EnableMouseWheel(ctrl) end
    end
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    for key, seg in pairs(ns.SEGMENTS) do
        if seg.pending then seg.pending = false; ns.ApplySegmentScale(key, true) end
    end
end)

-- === MODULES ==================================================================
-- Each part of the addon is a module that can be switched off on its own (the modules window,
-- /stealthui modules), so a problem can be tracked down by turning things off one at a time.
-- A module file wraps its code in ns.Define(key, function() ... end); the code only runs at
-- load if the module is on, so a switched-off module adds nothing at all to the game.
-- requires: modules it can't work without. classes: only loads for these classes.
-- setting: a module that already had its own on/off setting uses that same setting.

ns.MODULE_CATEGORIES = {
    { key = "interface", label = "Interface" },
    { key = "combat",    label = "Combat" },
    { key = "class",     label = "Class tools" },
    { key = "gear",      label = "Gear & bags" },
    { key = "economy",   label = "Economy & farming" },
    { key = "social",    label = "Social & fun" },
}
ns.MODULE_INFO = {
    { key = "UIScale",     cat = "interface", label = "UI scale",            desc = "Shrink the whole interface below the game's 64% minimum, and keep your choice." },
    { key = "Fader",       cat = "interface", label = "Fader",               desc = "Hides the default UI while you explore; each part comes back in combat, on hover, or while you hold Alt." },
    { key = "HUD",         cat = "interface", label = "HUD",                 desc = "Slim health, energy and combo bars under your character, with Slice and Dice and poison timers.", requires = { "Fader" }, setting = "hud.enabled" },
    { key = "Controller",  cat = "interface", label = "Controller",          desc = "Play with a gamepad: a Final Fantasy XI-style interface (hold L2 or R2 for macros, menus with a pointing hand) comes up when you touch the pad, and steps aside when you use the keyboard or mouse. In a fight the swap waits until it's over.", setting = "controller.enabled" },
    { key = "PortraitFX",  cat = "interface", label = "Portrait effects",    desc = "Your class's effect around the portraits on Blizzard's player and target frames; smoke ribbons in stealth, a red glow in combat.", requires = { "SpellFX" } },
    { key = "Cursor",      cat = "interface", label = "Cursor",              desc = "Tooltips follow the mouse, and things you can click in the world sparkle under it." },
    { key = "Toasts",      cat = "interface", label = "Loot pop-ups",        desc = "Loot and coins pop up beside your character instead of piling up in chat.", setting = "toasts.enabled" },
    { key = "Warnings",    cat = "interface", label = "Warnings",            desc = "A heads-up when your gear is about to break or your bags are nearly full.", requires = { "Toasts" } },
    { key = "SpellFX",     cat = "combat",    label = "Spell effects",       desc = "Pressing an action button lights it up in the spell's element: fire, frost, shadow, and so on.", setting = "spellFX.enabled" },
    { key = "Cooldowns",   cat = "combat",    label = "Cooldown strip",      desc = "Your big cooldowns in a row under your character: a dark sweep while they recharge, a flash when they're ready.", setting = "cooldowns.enabled" },
    { key = "Interrupt",   cat = "combat",    label = "Interrupt cue",       desc = "Your interrupt (Kick, Pummel, Counterspell...) glows blue while the target casts something you can stop.", requires = { "SpellFX" }, setting = "interrupt.enabled" },
    { key = "Finisher",    cat = "combat",    label = "Finisher glow",       desc = "Your finishers glow gold on your bars at full combo points.", requires = { "SpellFX" }, classes = { ROGUE = true, DRUID = true }, setting = "hud.finisher" },
    { key = "PvPSounds",   cat = "combat",    label = "PvP sounds",          desc = "Your own sounds on an honorable kill, a PvP death, and duels.", setting = "pvpSounds.enabled" },
    { key = "ClassKit",    cat = "class",     label = "Class tools bar",     desc = "A small row of one-click buttons for your class's chores. Only shows a button when there's something to do.", setting = "kit.enabled" },
    { key = "ClassTools",  cat = "class",     label = "Class tools buttons", desc = "The buttons on that bar: poisons, food and water, healthstones, scrolls and the rest.", requires = { "ClassKit" } },
    { key = "Buffs",       cat = "class",     label = "Buff helper",         desc = "One button that buffs whoever is missing your buff, at the best rank for their level.", requires = { "ClassKit" }, setting = "buffs.enabled" },
    { key = "SliceTimer",  cat = "class",     label = "Slice and Dice timer", desc = "The Slice and Dice icon at the start of your cooldown strip, with the seconds your buff has left on it: yellow under 6, red and pulsing under 3, greyed \"off\" in a fight without it.", classes = { ROGUE = true }, setting = "sliceTimer.enabled" },
    { key = "Nightfall",   cat = "class",     label = "Nightfall pop-up",    desc = "When Nightfall procs (Shadow Trance: your next Shadow Bolt is instant), a living shadow mist coils round your character: dark violet smoke with a faint fel-green glow, rising from your feet and curling up your sides. It disperses as your instant Shadow Bolt uses it. Test it (below) to see it and set its size and place.", classes = { WARLOCK = true }, setting = "nightfall.enabled" },
    { key = "Ledger",      cat = "class",     label = "Shadow Ledger",       desc = "Counts what pickpocketing and lockboxes earn you, with gold per hour.", classes = { ROGUE = true } },
    { key = "Lockpick",    cat = "class",     label = "Lockpicking",         desc = "One-click lockpicking: a button that picks the lock, then opens the box.", requires = { "Ledger" }, classes = { ROGUE = true }, setting = "lockpick.enabled" },
    { key = "Wardrobe",    cat = "gear",      label = "Wardrobe",            desc = "Automatic gear swapping for each situation: gathering, fishing, swimming, running, stealth." },
    { key = "QuestClean",  cat = "gear",      label = "Quest items",         desc = "Quest item tooltips say which quest each is for, who takes it and where (learned as you play). Clears out items whose quests are finished, in one click after you check the list; repeatable turn-ins and unknown items are never offered.", setting = "questClean.enabled" },
    { key = "Bags",        cat = "gear",      label = "Bags",                desc = "Keeps your bags in a fixed order, and B opens the reagent bag too." },
    { key = "Bank",        cat = "gear",      label = "Bank",                desc = "Sorts your bank like your bags, banks your locked gear in one click, and shows your bank from anywhere (the Bank button on your bags)." },
    { key = "Merchant",    cat = "gear",      label = "Merchant",            desc = "Sells gray items and repairs your gear at vendors." },
    { key = "Lure",        cat = "gear",      label = "Lure button",         desc = "One click puts your best lure on your fishing pole.", setting = "lure.enabled" },
    { key = "Narrator",    cat = "social",    label = "Narrator captions",   desc = "A detective's voice-over as subtitles, now and then: a lockbox cracked, a fat pickpocket haul, slipping out of a fight, a rare dead, a capital at night, dying. Rarely, and never mid-fight. Salty unless you pick clean language.", setting = "narrator.enabled" },
    { key = "MinimapGather", cat = "interface", label = "Minimap button gatherer", desc = "One button on the minimap holds every other addon's minimap button: click it to show or hide them. The game's own minimap buttons and StealthCombatUI's stay put. Drag it around the minimap's edge; it steps aside while the game's own buttons (the dungeon finder's) are where it sits.", setting = "minimapGather.enabled" },
    { key = "BRDRoute",    cat = "class",     label = "BRD pickpocket route", desc = "In Blackrock Depths, a window with a map of the best-coin pickpocket route from the entrance to the end: the next group to pick glows, done stops fade, and it moves on as you pick. Counts the run's picks and coin.", classes = { ROGUE = true }, setting = "brdRoute.enabled" },
    { key = "Training",    cat = "class",     label = "Training tab", desc = "A Training tab in your spellbook, after the school tabs: every spell your class learns in WoW: Forever, level by level. What you can train now comes first with its price, then what's left; arrows show the other classes. Visiting your trainer fills in real prices and corrects levels." },
    { key = "Tumblers",    cat = "class",     label = "Lockpicking tumblers", desc = "While Pick Lock casts, a lock above the cast bar: its pins click up one by one, then the plug turns (or the pins drop if it fails).", classes = { ROGUE = true }, setting = "tumblers.enabled" },
    { key = "KillCam",     cat = "class",     label = "Kill-cam", desc = "When your Eviscerate kills, the target's last look in a small window: its face drained gray, a slash, CASE CLOSED. Show it (below) to see it and move it.", classes = { ROGUE = true }, setting = "killcam.enabled" },
    { key = "Camp",        cat = "social",    label = "Camp button",         desc = "At a campfire with room, a button opens a ring of the camp items in your bags (Camp Tent, Camp Chair...) to put one down. It stays away once the game says the camp is full, and while your hour is running.", setting = "camp.enabled" },
    { key = "Auction",     cat = "economy",   label = "Auction prices",      desc = "Auction house prices in tooltips (Artisan Ledger's prices when it's installed)." },
    { key = "Restock",     cat = "economy",   label = "Restock",             desc = "Keeps reagents, poisons and the like topped up at vendors." },
    { key = "RareAlert",   cat = "economy",   label = "Rare alerts",         desc = "A pop-up, chat line and sound when a rare or rare elite shows up on your nameplates, target, mouseover or minimap.", setting = "rareAlert.enabled" },
    { key = "TurnIns",     cat = "economy",   label = "Turn-ins",            desc = "Hands in reputation turn-ins for you: runecloth in the capitals, Motes of Unstable Magic in Dalaran, and any you add. Hold Shift to do it by hand.", setting = "turnIns.enabled" },
    { key = "FarmTracker", cat = "economy",   label = "Farming tracker",     desc = "Times your farming and shows items, reputation, gold and XP per hour." },
    { key = "Wisp",        cat = "social",    label = "Wisps",               desc = "A floating wisp over people you often play with, and glints over friendly NPCs.", setting = "wisp.enabled" },
    { key = "AFKScreen",   cat = "social",    label = "AFK screen",          desc = "Go AFK and the interface fades: the camera circles your character, and a screen in your class's style shows your class's effect, a line in its voice and what your class keeps track of.", setting = "afkScreen.enabled" },
    { key = "StealthMusic", cat = "social",   label = "Stealth soundtrack",  desc = "Music while you're stealthed, in place of the zone music. It stops the moment you leave stealth. Use the included track or your own.", setting = "stealthMusic.enabled" },
    { key = "Intel",       cat = "combat",    label = "Intel call",          desc = "Target an enemy while stealthed and a briefing appears: can you Sap it or pick its pocket, does it cast, its level range, where it lives, and every quest it's part of (kill it, quest items it drops), with your progress. From the quest database.", setting = "intel.enabled" },
    { key = "Codec",       cat = "social",    label = "Codec calls",         desc = "Whispers arrive as a codec call: a ring, the caller's face and yours, their own frequency, and their words typed out. Left-click to reply. Calls wait until a fight is over.", setting = "codec.enabled" },
    { key = "Language",    cat = "social",    label = "Darnassian",          desc = "Night Elf characters speak Darnassian when they log in." },
}
local moduleInfo = {}
for _, m in ipairs(ns.MODULE_INFO) do moduleInfo[m.key] = m end
ns.moduleInfoByKey = moduleInfo

local defined, definedOrder = {}, {}
ns.moduleLoaded = {}  -- [key] = true when it ran at this load

function ns.Define(key, body)
    defined[key] = body
    table.insert(definedOrder, key)
end

local function SettingValue(path)
    local t = ns.db
    for part in path:gmatch("[^.]+") do
        if type(t) ~= "table" then return nil end
        t = t[part]
    end
    return t
end

-- Whether you've left the module switched on (requirements aside).
function ns.ModuleWanted(key)
    if not ns.db then return true end
    local m = moduleInfo[key]
    if m and m.setting then return SettingValue(m.setting) and true or false end
    return ns.db.modules[key] ~= false
end

function ns.SetModuleWanted(key, on)
    local m = moduleInfo[key]
    if m and m.setting then
        local t = ns.db
        local parts = {}
        for part in m.setting:gmatch("[^.]+") do table.insert(parts, part) end
        for i = 1, #parts - 1 do t[parts[i]] = t[parts[i]] or {}; t = t[parts[i]] end
        t[parts[#parts]] = on and true or false
        ns.db.modules[key] = nil -- the setting is the switch
        return
    end
    if on then ns.db.modules[key] = nil else ns.db.modules[key] = false end
end

-- Why a module won't load even though it's switched on (nil if nothing stops it).
function ns.ModuleBlocked(key)
    local m = moduleInfo[key]
    if not m then return nil end
    if m.classes and not m.classes[ns.CLASS or ""] then return "class" end
    for _, req in ipairs(m.requires or {}) do
        if not ns.ModuleWanted(req) or ns.ModuleBlocked(req) then return "needs", req end
    end
    return nil
end

local function RunModules()
    -- A module switched off in the window before its switch became its own setting: carry it over.
    for _, m in ipairs(ns.MODULE_INFO) do
        if m.setting and ns.db.modules[m.key] == false then
            ns.SetModuleWanted(m.key, false)
            ns.db.modules[m.key] = nil
        end
    end
    for _, key in ipairs(definedOrder) do
        if ns.ModuleWanted(key) and not ns.ModuleBlocked(key) then
            local ok, err = pcall(defined[key])
            ns.moduleLoaded[key] = ok
            if not ok then geterrorhandler()(err) end
        end
    end
end

-- === STARTUP ==================================================================

ns.On("ADDON_LOADED", function(_, loaded)
    if loaded ~= addonName then return end
    StealthCombatUIDB = StealthCombatUIDB or {}
    StealthCombatUICharDB = StealthCombatUICharDB or {}
    ApplyDefaults(StealthCombatUIDB, ns.DEFAULTS)
    ApplyDefaults(StealthCombatUICharDB, ns.CHAR_DEFAULTS)
    ns.db, ns.charDB = StealthCombatUIDB, StealthCombatUICharDB
    ns.CLASS = select(2, UnitClass("player")) or ns.CLASS
    RunModules()
    for key in pairs(ns.SEGMENTS) do ns.ApplySegmentScale(key, false) end
    for _, fn in ipairs(loadCallbacks) do
        local ok, err = pcall(fn, ns.db, ns.charDB)
        if not ok then geterrorhandler()(err) end
    end
end)

-- === ASKING ===================================================================
-- A small box in the middle of the screen, so a setting that needs a name or a number never
-- needs a typed command: ns.Ask(question, onAccept(text), default) shows a text box;
-- ns.Confirm(question, onYes) asks yes or no (for things that can't be undone).

local ask
local function AskButton(text)
    local b = CreateFrame("Button", nil, ask, "UIPanelButtonTemplate")
    b:SetSize(110, 24)
    b:SetText(text)
    return b
end

local function BuildAsk()
    ask = CreateFrame("Frame", "SCUI_Ask", UIParent, "BackdropTemplate")
    ask:SetSize(400, 150)
    ask:SetPoint("CENTER", 0, 140)
    ask:SetFrameStrata("FULLSCREEN_DIALOG")
    ask:SetToplevel(true)
    ask:EnableMouse(true)
    if ask.SetBackdrop then
        ask:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        ask:SetBackdropColor(0.06, 0.06, 0.08, 0.97)
        ask:SetBackdropBorderColor(0.6, 0.5, 0.25, 1)
    end
    ask.question = ask:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    ask.question:SetPoint("TOP", 0, -18)
    ask.question:SetWidth(360)
    ask.question:SetJustifyH("CENTER")
    ask.edit = CreateFrame("EditBox", nil, ask, "InputBoxTemplate")
    ask.edit:SetSize(320, 24)
    ask.edit:SetPoint("BOTTOM", 0, 52)
    ask.edit:SetAutoFocus(false)
    ask.ok = AskButton("OK")
    ask.ok:SetPoint("BOTTOMRIGHT", ask, "BOTTOM", -6, 16)
    ask.cancel = AskButton("Cancel")
    ask.cancel:SetPoint("BOTTOMLEFT", ask, "BOTTOM", 6, 16)
    local function Accept()
        local fn, text = ask.onAccept, strtrim(ask.edit:GetText() or "")
        ask.edit:ClearFocus()
        ask:Hide()
        if fn and (ask.yesNo or text ~= "") then fn(text) end
    end
    local function Cancel() ask.edit:ClearFocus(); ask:Hide() end
    ask.ok:SetScript("OnClick", Accept)
    ask.cancel:SetScript("OnClick", Cancel)
    ask.edit:SetScript("OnEnterPressed", Accept)
    ask.edit:SetScript("OnEscapePressed", Cancel)
    table.insert(UISpecialFrames, "SCUI_Ask") -- Esc closes it
end

local function ShowAsk(question, onAccept, default, yesNo)
    if not ask then BuildAsk() end
    ask.onAccept, ask.yesNo = onAccept, yesNo
    ask.question:SetText(question)
    ask.ok:SetText(yesNo and "Yes" or "OK")
    ask.cancel:SetText(yesNo and "No" or "Cancel")
    ask.edit:SetText(default and tostring(default) or "")
    ask.edit:SetShown(not yesNo)
    ask:Show()
    if not yesNo then ask.edit:SetFocus(); ask.edit:HighlightText() end
end

function ns.Ask(question, onAccept, default) ShowAsk(question, onAccept, default, false) end
function ns.Confirm(question, onYes) ShowAsk(question, onYes, nil, true) end
