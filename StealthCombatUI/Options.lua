-- StealthCombatUI — Options
-- Every setting (each belongs to a module; the settings window in Modules.lua shows them),
-- the minimap button, and the /stealthui command that routes to every module's commands.

local _, ns = ...

-- === SETTINGS =================================================================
-- { section } or { path, label, tooltip, onChange, range }. Sections are only for reading
-- this list; the window sorts settings by module.

local function Refresh() if ns.RefreshAllPlates then ns.RefreshAllPlates() end end

local OPTIONS = {
    { "Hiding the UI" },
    { "alwaysShow", "UI Lock", "Keep everything visible all the time." },
    { "showOnEnemyTarget", "Show bars when targeting an enemy", "You're probably about to pull, so your cooldowns appear." },
    { "showWhenRecovering", "Show bars while recovering", "Health or mana not full: eating, drinking, bandaging." },
    { "hideWhenMounted", "Stay hidden while mounted", "Out of combat on a mount, only hover or the peek key shows the UI." },
    { "linger", "Stays after combat", "How long the bars stay on screen once a fight is over.", nil, { 0, 15, 1, "%d s" } },
    { "showMenusInTown", "Menus and bags in town", "In a city or inn, the micro menu and bags stay visible." },
    { "chat.fade", "Fade chat when quiet", "Chat comes back when you hover it, type, or get a whisper, party or guild message." },
    { "cursorTooltip", "Tooltips follow the cursor", "Tooltips appear next to your mouse instead of the corner." },
    { "autoDarnassian", "Night Elves speak Darnassian", "Switch the chat language to Darnassian when you log in." },

    { "Screen" },
    { "uiScale.enabled", "Custom UI scale", "Use the size below instead of the game's own UI scale. It can go smaller than the game's 64% limit, and it stays put after relogs.",
        function(value) if ns.SetUIScale then ns.SetUIScale(nil, value) end end },
    { "uiScale.value", "UI size", "How big the whole interface is. Sharpest size for my screen (below) picks it for you.",
        function(value) if ns.SetUIScale then ns.SetUIScale(value) end end, { 0.30, 1.00, 0.01 } },

    { "Portraits" },
    { "portraitFX.effects", "Portrait effects", "Your class's effect around the portraits on Blizzard's player and target frames. Subtle out of combat, stronger in it." },
    { "portraitFX.stealth", "Stealth effects", "In stealth, smoke ribbons wrap your portrait and your frame fades half see-through." },
    { "portraitFX.target", "Effects on the target", "The target's portrait gets its class's effect too (gold motes for elites)." },
    { "portraitFX.combo", "Combo points on the target", "Five sparks around your target's portrait light up as you build combo points, and a red ring glows at five.", nil, nil, classes = { ROGUE = true, DRUID = true } },
    { "portraitFX.party", "Party portraits", "A thin ring in each party member's class colour, brighter while they're fighting, with a slow red heartbeat when they drop under a third of their health.", function() if ns.RefreshPartyGlows then ns.RefreshPartyGlows() end end },
    { "portraitFX.strength", "Effect strength", "How strong the portrait effects are.", nil, { 0.25, 2.00, 0.05 } },

    { "CLASS" }, -- shows as your class name
    { "hud.enabled", "Health / power HUD", "A slim health and mana, rage or energy display under your character (with combo points for rogues and druids). Hold your peek key (Alt) and drag it to move it." },
    { "controller.enabled", "Controller", "The gamepad interface, and swapping to it when you touch the pad." },
    { "interrupt.enabled", "Interrupt cue", "Your interrupt glows blue on your bars while the target casts something you can stop.",
        function() if ns.RebuildInterruptGlow then ns.RebuildInterruptGlow(); ns.CheckInterrupt() end end },
    { "cooldowns.enabled", "Cooldown strip", "Your big cooldowns in a row under your character, with a flash when each is ready.",
        function() if ns.UpdateCooldownStrip then ns.UpdateCooldownStrip() end end },
    { "hud.timers", "Poison timers", "Thin bars under the HUD for the poison (or imbue) on each weapon.", function() if ns.UpdateHUDTimers then ns.UpdateHUDTimers() end end, nil, classes = { ROGUE = true, SHAMAN = true } },
    { "hud.finisher", "Finishers glow at full combo points", "Eviscerate, Slice and Dice, Rupture and your other finishers glow gold on your bars at 5 combo points.", function() if ns.RebuildFinisherGlow then ns.RebuildFinisherGlow() end end, nil, classes = { ROGUE = true, DRUID = true } },
    { "spellFX.enabled", "Glowing spell presses", "Pressing an action button lights it up in the spell's element: fire, frost, arcane, shadow, holy, nature, lightning, or sparks for physical attacks. Try Show every effect (below)." },
    { "spellFX.size", "Spell effect size", "How big and busy the spell effects are.", nil, { 0.50, 1.50, 0.05 } },
    { "kit.enabled", "Class tools bar", "One-click buttons for your class's chores that only appear when needed: conjuring, healthstones, poisons, pets, armor, resurrecting... Right-click one to hide it for 15 minutes. Turn single tools on or off with the buttons below.",
        function() if ns.KitRefresh then ns.KitRefresh() end end },
    { "kit.waterTarget", "Water to keep conjured", "The Conjure Water button shows until you have this many.",
        function() if ns.KitRefresh then ns.KitRefresh() end end, { 0, 100, 5, "%d" }, classes = { MAGE = true } },
    { "kit.foodTarget", "Food to keep conjured", "The Conjure Food button shows until you have this many.",
        function() if ns.KitRefresh then ns.KitRefresh() end end, { 0, 100, 5, "%d" }, classes = { MAGE = true } },
    { "buffs.enabled", "Buff helper", "A button on the tools bar that buffs whoever is missing yours, at the highest rank their level allows. Pick which buffs below.",
        function() if ns.KitRefresh then ns.KitRefresh() end end, nil, classes = { MAGE = true, PRIEST = true, DRUID = true, PALADIN = true } },
    { "buffs.strangers", "Buff people outside your group too", "The button also buffs your target when they're not in your party or raid.",
        function() if ns.KitRefresh then ns.KitRefresh() end end, nil, classes = { MAGE = true, PRIEST = true, DRUID = true, PALADIN = true } },
    { "hud.vignette", "Dark screen edges in stealth", "The edges of the screen darken while you're stealthed (Stealth, Prowl or Shadowmeld)." },
    { "hud.pickMarks", "Coins over unpicked humanoids", "While stealthed, a gold coin glints over humanoids you haven't pickpocketed.", only = "ROGUE" },

    { "World" },
    { "sparkles.hover", "Sparkles on objects", "Stars drift up when you point at a chest, quest object, herb, ore or other object on the ground. Never on players or NPCs." },
    { "sparkles.npcs", "Glints over friendly NPCs", "Turns on friendly NPC nameplates and shows only a glint.",
        function(value) if ns.SetNPCGlints then ns.SetNPCGlints(value) end end },
    { "wisp.enabled", "Wisp over your contacts", "Friends, guildmates and people you often play with.", Refresh },
    { "wisp.friends", "Friends are contacts", "Everyone on your friends list gets a wisp.", Refresh },
    { "wisp.guild", "Guildmates are contacts", "Everyone in your guild gets a wisp.", Refresh },
    { "wisp.quietPlates", "Hide other friendly nameplates", "Only your contacts keep anything over their heads.", Refresh },

    { "afkScreen.enabled", "AFK screen", "A screen in your class's style while you're AFK. Move or click to return. Preview it with See it now (below)." },
    { "afkScreen.music", "AFK music", "Plays your class's track while the AFK screen is up. Included for every class but warlock; your own Sounds\\my_afk_<class>.ogg (or .mp3) takes its place. A class without one stays quiet. The Frontier look plays its own (my_afk_frontier.ogg), else your class's." },
    { "afkScreen.spin", "Camera circles", "The camera slowly circles your character while you're AFK." },
    { "afkScreen.cheapWorld", "Draw the world cheaply behind the scene", "While a painted scene (Noir or Frontier) covers the screen, the game still draws the world behind it, and the scene waits on that every frame. With this on, the world is drawn at the lowest render scale while you're away (the scene stays sharp), so the scene plays smoothly; your render scale comes back when you return. Off by default: changing render scale makes the screen flash (a quick minimize and maximize) as you come back." },
    { "afkScreen.rainVolume", "Scene ambience volume", "How loud the painted scenes' ambience is: the noir rain, the frontier fire (the game's Ambience volume counts too). All the way down: silent.", nil, { 0, 1, 0.25 } },
    { "afkScreen.noirRain", "Scene ambience sound", "The painted scenes' own sound, on the game's Ambience channel. Noir: the rain's patter (from the street video), muffled through the window in the office, all around you on the street. Frontier: the fire crackling, in the hearth or at the camp. The Ambience volume sets how loud." },
    { "afkScreen.noirOutfit", "Noir outfit", "In the noir scenes she wears a tuxedo (jacket, shirt, pants and dress shoes) instead of her gear. Off: her own gear, weapons still out of sight.", nil, nil, classes = { ROGUE = true } },
    { "stealthMusic.enabled", "Stealth soundtrack", "Music while you're stealthed (Sounds\\stealth.ogg, or your own: Music file... below). Music must be on in the game's Sound settings; set how loud below." },
    { "stealthMusic.alert", "Alert when knocked out of stealth", "Your alert sound (Sounds\\my_alert.ogg) when something knocks you out of stealth into a fight. Opening on a mob yourself plays nothing. Without the file, nothing plays." },
    { "stealthMusic.alertMusic", "Alert music", "Then your alert music (Sounds\\my_alertphase.ogg) until you drop combat, then the zone music." },
    { "stealthMusic.exclaim", "Red \"!\" when you're spotted", "Knocked out of stealth into a fight: a red ! pops over each mob that has you targeted (needs enemy nameplates: V), or over you if there are none. Hear the alert (below) shows it." },
    { "stealthMusic.evasion", "Evasion theme", "Use Evasion and your theme (Sounds\\my_evasion.ogg) plays, looping, until Evasion wears off; it takes over from the alert music. Until the fight ends instead: the button below. Hear it: Hear the Evasion theme (below)." },
    { "stealthMusic.volume", "Volume of these sounds", "The stealth music, the alert and the AFK music. While one plays, the game's Music volume is set to this, and put back when it stops. Hear it with Play or stop the music (below).",
        function() if ns.ApplyOurVolume then ns.ApplyOurVolume() end end, { 0.00, 1.00, 0.05 } },
    { "intel.enabled", "Intel call on your target", "A briefing on the enemy you target: Sap and Pick Pocket, caster, level range, where it lives, the quests it's part of and your progress. Right-click to close; Shift-drag to move." },
    { "intel.stealthOnly", "Only while stealthed", "Off: the briefing also appears when you target an enemy out of stealth (never in a fight)." },
    { "intel.sound", "Intel sounds", "The codec opening sound when the briefing appears and the hang-up sound when it goes away (your my_codec_open and my_codec_close files in Sounds; a soft click without them). Never the ring, and no hang-up when a fight starts." },
    { "intel.foreverDB", "Use ForeverDB if installed", "ForeverDB is a free data addon for WoW: Forever (CurseForge, or github.com/foreverfraddons/forever-db). With it, the briefing shows Forever's own coin per kill, drop and skinning chances counted on Forever, respawn times and tips. It's loaded the first time a briefing needs it, never in a fight." },
    { "codec.enabled", "Codec calls for whispers", "Whispers arrive as a codec call: left-click to reply, right-click to hang up, Shift-drag to move. Try it: Make a test call (below)." },
    { "codec.sound", "Codec sounds", "The ring when a call comes in (Sounds\\codec.ogg, or your own my_codec.ogg), and your own my_codec_open.ogg when it opens and my_codec_close.ogg when you hang up." },
    { "codec.silhouette", "Silhouettes for faraway callers", "Someone nearby or in your group shows their real face. Anyone else shows their race and sex as a black silhouette that talks; turn this off to see their race in full colour." },
    { "codec.autoAnswer", "Answer calls by themselves", "On: the CALL sign blinks, then the codec opens. Off: it waits for you to click the CALL sign (right-click declines)." },
    { "codec.replies", "Show your replies", "Your answers show on your side of the call while it's open." },
    { "codec.bnet", "Battle.net whispers too", "Whispers from Battle.net friends come through as calls as well." },
    { "codec.inCombat", "Calls during fights", "Off: calls wait until the fight is over, and a fight hangs up the call on screen. On: they come through at once." },
    { "pvpSounds.enabled", "PvP sounds", "Your own sound files (in the addon's Sounds folder) on honorable kills and PvP deaths." },
    { "pvpSounds.duels", "Duel sounds", "Winning a duel plays the kill sound; losing plays the death sound." },

    { "wardrobe.greyOut", "Grey out protected items in bags", "Set pieces, and your gear while a set is on, look greyed out with a lock. They can't be sold." },
    { "wardrobe.enabled", "Automatic gear swapping (Wardrobe)", "Travel, pickpocket and gathering sets swap on by themselves. Set them up in the Wardrobe (Open the Wardrobe, below, or Shift-click the minimap button)." },

    { "Bags" },
    { "bags.autoSort", "Keep bags in order", "Consumables at the top, gear in the middle, quest items and sellable grays at the bottom. Sorts when you open your bags, and after the broom." },
    { "bags.openReagentBag", "B opens the reagent bag too", "Your Open All Bags key (B) also opens and closes your reagent bag, the same as clicking its bag slot. Needs the combined bag window." },

    { "Loot & gold" },
    { "toasts.enabled", "Loot pop-ups", "Loot and coins appear briefly beside your character." },
    { "toasts.quietChat", "Keep loot out of chat", "Loot and coin lines are left out of the chat window." },
    { "lure.enabled", "One-click lure button", "While a fishing pole is equipped, one click puts your best lure on it, with a timer." },
    { "narrator.enabled", "Narrator captions", "Now and then, a line in a noir detective's voice at the bottom of the screen after something worth one. Play a caption now (below) for a line now." },
    { "narrator.clean", "Clean language", "The narrator's clean lines instead of the salty ones." },
    { "tumblers.enabled", "Lockpicking tumblers", "While Pick Lock casts, a lock's pins click up one by one above the cast bar. Show the lock (below) for a look.", nil, nil, classes = { ROGUE = true } },
    { "tumblers.volume", "Tumbler volume", "How loud the pins' clicks, the plug turning and the pins dropping are. All the way down: silent.", nil, { 0, 1, 0.25 }, classes = { ROGUE = true } },
    { "killcam.enabled", "Kill-cam", "When your Eviscerate is the killing blow, the target's last look plays in a small window: its face drained gray, a slash, CASE CLOSED. Show it (below) to see it and drag it where you want it.", nil, nil, classes = { ROGUE = true } },
    { "killcam.volume", "Kill-cam volume", "How loud the kill-cam's slash and stamp sounds are. All the way down: silent. When the kill is a player's and your PvP kill sound is on, they stay quiet so your kill sound plays alone.", nil, { 0, 1, 0.25 }, classes = { ROGUE = true } },
    { "nightfall.enabled", "Nightfall pop-up", "A shadow mist coiling round your character while Shadow Trance makes your next Shadow Bolt instant.", nil, nil, classes = { WARLOCK = true } },
    { "nightfall.size", "Nightfall mist size", "How big the mist is, measured from your screen's height (so it looks the same at any UI scale). It is already made smaller for gnomes and dwarves; this scales it further.", function() if ns.Nightfall then ns.Nightfall.Layout() end end, { 0.5, 2, 0.05 }, classes = { WARLOCK = true } },
    { "nightfall.height", "Nightfall mist height", "Up or down from the middle of the screen (% of its height), so the mist rises from your feet.", function() if ns.Nightfall then ns.Nightfall.Layout() end end, { -30, 30, 1, "%d%%" }, classes = { WARLOCK = true } },
    { "nightfall.spread", "Nightfall mist width", "How wide the mist coils round your character.", function() if ns.Nightfall then ns.Nightfall.Layout() end end, { 0.5, 2, 0.05 }, classes = { WARLOCK = true } },
    { "nightfall.volume", "Nightfall sound volume", "How loud the shadowy whoosh is when it procs. All the way down: silent.", nil, { 0, 1, 0.25 }, classes = { WARLOCK = true } },
    { "nightfall.deferToGame", "Step aside for the game's own alert", "If the game shows its own spell alert for Shadow Trance, this one stays hidden so it isn't doubled. Off: both show.", nil, nil, classes = { WARLOCK = true } },
    { "camp.enabled", "Camp button", "At a campfire with room, a button opens a ring of your camp items: click one to put it down. Right-click the button: not at this fire." },
    { "lockpick.enabled", "One-click lockpicking window", "When a lockbox is in your bags, one button picks it, then opens it.", only = "ROGUE" },
    { "restock.enabled", "Restock at vendors", "Buys what's missing from your restock list when you open a vendor that sells it. Edit the list with the button below, or the Restock button on your bags and vendor windows." },
    { "warnings.durability", "Warn when gear durability is low", "A pop-up once when your gear drops below 25% (and again below 10%)." },
    { "warnings.bags", "Warn when bags are nearly full", "A pop-up once at 2 free slots, and again when they're full." },
    { "rareAlert.enabled", "Rare alerts", "A pop-up, chat line and sound when a rare or rare elite shows up. Turn on enemy nameplates (V) so they're seen as soon as they're on screen." },
    { "rareAlert.sound", "Rare alert sound", "Play a warning sound with the alert." },
    { "rareAlert.flash", "Flash the taskbar", "Flash the game's taskbar icon when a rare shows up while you're tabbed out." },
    { "questClean.enabled", "Quest items", "What each quest item is for, and clearing out finished ones (the buttons below). Never deletes on its own." },
    { "questClean.tooltips", "Quest item tooltips", "A quest item's tooltip says which quest it's for, who takes it and where (zone and coordinates), learned as you play." },
    { "questClean.notify", "Tell me about finished items", "After you turn in or abandon a quest, a line in chat says if quest items whose quests are finished are waiting." },
    { "turnIns.enabled", "Auto turn-ins", "Hands in reputation turn-ins at quest givers. Hold Shift while talking to do it by hand." },
    { "turnIns.cloth", "Cloth donations", "Wool, silk, mageweave and runecloth for reputation with each capital, including the repeatable Additional Runecloth." },
    { "turnIns.motes", "Motes of Unstable Magic", "Unstable Magic and More Unstable Magic for Archmage Celindra in Dalaran (Nuara Tremorhoof for the Horde)." },
    { "merchant.sellJunk", "Sell junk at vendors", "Gray items are sold when you open a vendor." },
    { "merchant.repair", "Repair at vendors", "Gear is repaired when the vendor can." },
    { "merchant.guildRepair", "Use guild bank for repairs", "When your guild allows it." },
    { "auction.autoScan", "Scan the auction house on open", "A full price scan, at most once every 15 minutes." },
    { "auction.tooltip", "Auction prices in tooltips", "Show the typical auction price on items." },

    { "Sizes" }, -- tip: you can also hold Ctrl and scroll over any of these windows
}
for _, key in ipairs(ns.SEGMENT_ORDER) do
    table.insert(OPTIONS, { "scales." .. key, ns.SEGMENT_LABELS[key],
        "How big this window is. You can also hold Ctrl and scroll over it.",
        function() ns.ApplySegmentScale(key, true) end, { 0.50, 2.00, 0.05 },
        only = (key == "lockpick" or key == "ledger") and "ROGUE" or nil })
end

ns.OPTION_LIST = OPTIONS

local function Resolve(path)
    local tbl, key = ns.db, path
    local parent, child = path:match("^(%w+)%.(%w+)$")
    if parent then tbl, key = ns.db[parent], child end
    return tbl, key
end

local function Lookup(tbl, key, path)
    local parent, child = path:match("^(%w+)%.(%w+)$")
    if parent then return ns.DEFAULTS[parent][child] end
    return ns.DEFAULTS[key]
end

-- === SETTINGS, BY MODULE ======================================================
-- Every setting above belongs to a module; the settings window (Modules.lua) shows each one
-- in its module's pane. Settings that are a module's own on/off switch (see the setting =
-- field in Core.lua's MODULE_INFO) are shown as that switch instead.

local PATH_MODULE = {
    alwaysShow = "Fader", showOnEnemyTarget = "Fader", showWhenRecovering = "Fader", hideWhenMounted = "Fader",
    showMenusInTown = "Fader", linger = "Fader", chat = "Fader", cursorTooltip = "Cursor", autoDarnassian = "Language",
    uiScale = "UIScale", portraitFX = "PortraitFX", hud = "HUD", controller = "Controller", interrupt = "Interrupt", cooldowns = "Cooldowns",
    spellFX = "SpellFX", kit = "ClassKit", buffs = "Buffs", sparkles = "Cursor", wisp = "Wisp", pvpSounds = "PvPSounds", stealthMusic = "StealthMusic", afkScreen = "AFKScreen",
    wardrobe = "Wardrobe", bags = "Bags", toasts = "Toasts", lure = "Lure", lockpick = "Lockpick", restock = "Restock",
    warnings = "Warnings", merchant = "Merchant", auction = "Auction", turnIns = "TurnIns", questClean = "QuestClean", rareAlert = "RareAlert", codec = "Codec", intel = "Intel", camp = "Camp",
    narrator = "Narrator", tumblers = "Tumblers", killcam = "KillCam", nightfall = "Nightfall",
}
local PATH_EXCEPTIONS = { ["hud.finisher"] = "Finisher", ["sparkles.npcs"] = "Wisp" }
local SEGMENT_MODULE = { kit = "ClassKit", hud = "HUD", lure = "Lure", toasts = "Toasts", farm = "FarmTracker",
    restock = "Restock", wardrobe = "Wardrobe", lockpick = "Lockpick", ledger = "Ledger", cooldowns = "Cooldowns", codec = "Codec", intel = "Intel", camp = "Camp", killcam = "KillCam" }

function ns.OptionModule(path)
    if PATH_EXCEPTIONS[path] then return PATH_EXCEPTIONS[path] end
    local seg = path:match("^scales%.(%w+)$")
    if seg then return SEGMENT_MODULE[seg] end
    return PATH_MODULE[path:match("^(%w+)") or path]
end

-- The settings shown in a module's pane (for this class), in order.
function ns.ModuleOptions(key)
    local switch = ns.moduleInfoByKey[key] and ns.moduleInfoByKey[key].setting
    local list = {}
    for _, opt in ipairs(OPTIONS) do
        if #opt > 1 and ns.OptionModule(opt[1]) == key and opt[1] ~= switch
            and not (opt.only and opt.only ~= ns.CLASS) and not (opt.classes and not opt.classes[ns.CLASS or ""]) then
            table.insert(list, opt)
        end
    end
    return list
end

function ns.GetOption(path)
    local tbl, key = Resolve(path)
    if type(tbl) ~= "table" then return nil end
    local v = tbl[key]
    if v == nil then v = Lookup(tbl, key, path) end
    return v
end

function ns.SetOption(opt, value)
    local tbl, key = Resolve(opt[1])
    if type(tbl) ~= "table" then return end
    tbl[key] = value
    if opt[4] then pcall(opt[4], value) end
end

-- Blizzard's settings list (Esc > Options > AddOns) gets one page with a button to the
-- addon's own settings window.
local function BuildBlizzardPage()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local page = CreateFrame("Frame")
    local title = page:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("StealthCombatUI")
    local text = page:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -10)
    text:SetWidth(520)
    text:SetJustifyH("LEFT")
    text:SetText("All of StealthCombatUI's settings are in its own window, sorted by module: switch any part " ..
        "on or off and change its settings in one place. Open it by right-clicking the minimap button.")
    local open = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
    open:SetSize(220, 26)
    open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -14)
    open:SetText("Open StealthCombatUI settings")
    open:SetScript("OnClick", function()
        if HideUIPanel and SettingsPanel then pcall(HideUIPanel, SettingsPanel) end
        if ns.OpenSettings then ns.OpenSettings() end
    end)
    local category = Settings.RegisterCanvasLayoutCategory(page, "StealthCombatUI")
    Settings.RegisterAddOnCategory(category)
end

local function OpenSettings()
    if ns.OpenSettings then ns.OpenSettings() end
end

ns.OnLoad(function()
    local ok, err = pcall(BuildBlizzardPage)
    if not ok then geterrorhandler()(err) end
end)

-- === COMMAND LIST =============================================================

local function PrintHelp()
    print("|cff66ccff=== StealthCombatUI — Commands ===|r")
    local list = {}
    for name, c in pairs(ns.commands) do table.insert(list, { name = name, c = c }) end
    table.sort(list, function(a, b) return a.c.order < b.c.order end)
    for _, e in ipairs(list) do
        ns.Help("  |cffffd100/stealthui " .. e.name .. "|r — " .. e.c.help)
    end
    ns.Help("  |cffffd100/stealthui options|r — the settings window")
    print("  |cffffd100/leave|r — leave your party or raid")
    print("  |cffaaaaaaMinimap button: Left UI Lock · Right settings · " .. (ns.IsClass("ROGUE") and "Middle ledger · " or "")
        .. "Shift wardrobe · Drag to move|r")
end

SLASH_STEALTHUI1 = "/stealthui"
SlashCmdList["STEALTHUI"] = function(msg)
    if not ns.db then return end
    local cmd, rest = string.match(strtrim(msg or ""), "^(%S*)%s*(.-)$")
    cmd = string.lower(cmd or "")
    if cmd == "options" or cmd == "config" or cmd == "settings" then
        OpenSettings()
    elseif ns.commands[cmd] then
        ns.commands[cmd].fn(rest)
    else
        PrintHelp()
    end
end

SLASH_QUICKLEAVE1 = "/leave"
SlashCmdList["QUICKLEAVE"] = function()
    if C_PartyInfo and C_PartyInfo.LeaveParty then C_PartyInfo.LeaveParty()
    elseif LeaveParty then LeaveParty() end
end

-- === MINIMAP BUTTON ===========================================================

local btn = CreateFrame("Button", "StealthCombatUI_MinimapBtn", Minimap)
btn:SetSize(31, 31)
btn:SetFrameStrata("MEDIUM")
btn:SetFrameLevel(8)
btn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
btn:RegisterForDrag("LeftButton")
btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local border = btn:CreateTexture(nil, "OVERLAY")
border:SetSize(53, 53)
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
border:SetPoint("TOPLEFT")

local icon = btn:CreateTexture(nil, "BACKGROUND")
icon:SetSize(20, 20)
icon:SetPoint("CENTER")
icon:SetTexture("Interface\\Icons\\Ability_Stealth")
-- Your class's own icon (the stealth eye stays for rogues).
local CLASS_ICON = {
    MAGE = "Spell_Frost_IceStorm", WARLOCK = "Spell_Shadow_DeathCoil", PRIEST = "Spell_Holy_PowerWordShield",
    DRUID = "Ability_Druid_Maul", SHAMAN = "Spell_Nature_BloodLust", PALADIN = "Spell_Holy_SealOfMight",
    HUNTER = "INV_Weapon_Bow_07", WARRIOR = "INV_Sword_27",
}
ns.OnLoad(function()
    local name = CLASS_ICON[ns.CLASS or ""]
    if name then icon:SetTexture("Interface\\Icons\\" .. name) end
end)
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

local function PlaceButton()
    if ns.db and ns.db.mmHidden then btn:Hide() return end
    btn:Show()
    local rad = math.rad(ns.db and ns.db.mmAngle or 185)
    -- Just outside the rim, whatever size the minimap is (Forever reskins and resizes it
    -- after addons load, so this runs again whenever its size changes).
    local w = Minimap:GetWidth() or 140
    if w <= 0 then w = 140 end
    local radius = w / 2 + 10
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * radius, math.sin(rad) * radius)
end
ns.OnLoad(PlaceButton)
ns.On("PLAYER_ENTERING_WORLD", function()
    PlaceButton()
    if C_Timer then C_Timer.After(1, PlaceButton) end -- after the minimap's own setup
end)
if Minimap.HookScript then Minimap:HookScript("OnSizeChanged", function() PlaceButton() end) end

ns.Command("minimap", function()
    ns.db.mmHidden = not ns.db.mmHidden
    PlaceButton()
    print("|cff66ccffStealthCombatUI|r: minimap button " .. (ns.db.mmHidden and "hidden (show it again from Esc > Options > AddOns > StealthCombatUI)" or "shown"))
end, "show or hide the minimap button", 90)

btn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        ns.db.mmAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
        PlaceButton()
    end)
end)
btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)

btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("StealthCombatUI", 0.4, 0.8, 1.0)
    GameTooltip:AddLine("Left-Click: UI Lock " .. (ns.db and ns.OnOff(ns.db.alwaysShow) or ""), 0.9, 0.9, 0.9)
    GameTooltip:AddLine("Right-Click: Settings", 0.7, 0.85, 1.0)
    if ns.IsClass("ROGUE") then GameTooltip:AddLine("Middle-Click: Shadow Ledger", 0.7, 0.85, 1.0) end
    GameTooltip:AddLine("Shift-Click: Wardrobe (gear sets)", 0.7, 0.85, 1.0)
    GameTooltip:AddLine("Ctrl-Click: Modules (switch parts on or off)", 0.7, 0.85, 1.0)
    GameTooltip:AddLine("Hold " .. (ns.db and ns.db.peekKey or "ALT") .. ": peek at the whole UI", 0.7, 0.85, 1.0)
    GameTooltip:AddLine("Everything else: right-click for the settings", 0.6, 0.6, 0.6)
    -- the last action the game blocked because of StealthCombatUI, and where it came from
    local last = ns.db and ns.db.blockedLast
    local info = last and ns.db.blockedLog and ns.db.blockedLog[last]
    if info then
        GameTooltip:AddLine(("Last blocked by the game: %s%s"):format(last, info.where and (" from " .. info.where) or ""), 1, 0.4, 0.4, true)
    end
    GameTooltip:Show()
end)
btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

btn:SetScript("OnClick", function(_, button)
    if not ns.db then return end
    if IsControlKeyDown() then
        if ns.ToggleModules then ns.ToggleModules() end
    elseif IsShiftKeyDown() then
        if ns.ToggleWardrobe then ns.ToggleWardrobe() else ns.Print("The Wardrobe module is off (Ctrl-click for modules).") end
    elseif button == "RightButton" then
        OpenSettings()
    elseif button == "MiddleButton" and ns.IsClass("ROGUE") then
        if ns.ToggleLedger then ns.ToggleLedger() end
    else
        if ns.commands.toggle then ns.commands.toggle.fn() else ns.Print("The Fader module is off (Ctrl-click for modules).") end
    end
end)
