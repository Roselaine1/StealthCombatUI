-- StealthCombatUI — AFK screen
-- Go AFK and the interface fades away: the camera slowly circles your character, and a screen
-- in your class's colours and style takes over: your class's effect around your character,
-- your name, how long you've been away, a line in your class's voice, and the things your
-- class keeps track of (a rogue's pickpocket haul and lockboxes, a warlock's soul shards, a
-- hunter's pet and ammo, a mage's runes...).
-- Move, or click the screen, and you're back. A fight ends it at once. Chat stays usable on top.
--
-- Music: your class's track plays while the screen is up, in place of the zone music, and stops
-- when you're back. Included for every class but warlock (afk_rogue.ogg, afk_mage.ogg...). Your own
-- Sounds\my_afk_<class>.ogg (or .mp3) wins over the included one; a class with neither stays quiet.
-- The Frontier look plays its own: my_afk_frontier.ogg (or .mp3), then afk_frontier.ogg, else
-- your class's track.
--
-- Scene look (per character, in its settings): Classic (this screen), Noir (rogues: AFKNoir.lua)
-- or Frontier (anyone: AFKFrontier.lua), the painted scenes staged by AFKScenes.lua.
--
-- Only our own frame is shown (on the game world, not the interface), and the interface is
-- faded rather than hidden, so nothing Blizzard owns is moved or changed.

local _, ns = ...
ns.Define("AFKScreen", function() -- runs only while this module is on (see Core.lua, MODULES)

-- === EACH CLASS ===============================================================

local CLASSES = {
    ROGUE = { title = "Gone to ground", lines = {
        "The shadows are keeping my seat warm.", "Every coin purse tells a story.",
        "Back before anyone notices I was gone.", "Patience is a blade too.",
        "Somewhere, a lockbox is waiting for me." } },
    MAGE = { title = "Lost in study", lines = {
        "The arcane doesn't wait. I do.", "Somewhere, a portal is humming my name.",
        "Conjuring snacks. Please hold.", "Theory first, fireballs after." } },
    WARLOCK = { title = "Bargaining with the dark", lines = {
        "My demon is watching the door.", "Every shard has a story. Most end badly.",
        "The pact holds. I'll be back.", "Don't touch the soul shards." } },
    PRIEST = { title = "In quiet prayer", lines = {
        "The Light keeps its own hours.", "Healing takes patience.",
        "Even candles need a moment.", "Faith is mostly waiting, done well." } },
    PALADIN = { title = "Keeping vigil", lines = {
        "The Light stands watch while I'm away.", "Armor polished, oath unbroken.",
        "Justice can wait a few minutes.", "A short rest, then back to the line." } },
    DRUID = { title = "Resting in the Dream", lines = {
        "The forest breathes slowly.", "Roots go deep. So does patience.",
        "Moonglade is lovely this time of year.", "Somewhere, a bear is napping too." } },
    SHAMAN = { title = "Listening to the elements", lines = {
        "The earth is patient. So am I.", "The winds will tell me when to return.",
        "Spirits, mind the totems.", "Storms gather slowly." } },
    HUNTER = { title = "Making camp", lines = {
        "My pet is on watch.", "Tracking resumes shortly.",
        "Every trail goes cold eventually. Not mine.", "Fletching arrows by the fire." } },
    WARRIOR = { title = "Catching breath", lines = {
        "The blade rests. The warrior doesn't.", "Sharpening, mending, waiting.",
        "Rage regenerates. Eventually.", "Back to the front soon." } },
}

local function Count(id)
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) or 0 end
    return GetItemCount and GetItemCount(id) or 0
end

-- What each class keeps track of: { label, value } rows.
local CLASS_ROWS = {
    ROGUE = function(rows)
        local l = ns.charDB and ns.charDB.ledger
        if l then
            table.insert(rows, { "Pockets picked", ("%d  ·  %s"):format(l.pick.picks or 0, ns.Money(l.pick.coins or 0)) })
            table.insert(rows, { "Lockboxes opened", ("%d  ·  %s"):format(l.box.opened or 0, ns.Money(l.box.coins or 0)) })
        end
        table.insert(rows, { "Flash Powder", Count(5140) })
    end,
    MAGE = function(rows)
        table.insert(rows, { "Arcane Powder", Count(17020) })
        table.insert(rows, { "Runes of Teleportation", Count(17031) })
        table.insert(rows, { "Runes of Portals", Count(17032) })
    end,
    WARLOCK = function(rows)
        table.insert(rows, { "Soul Shards", Count(6265) })
        table.insert(rows, { "Infernal Stones", Count(5565) })
        table.insert(rows, { "Demonic Figurines", Count(16583) })
    end,
    PRIEST = function(rows)
        table.insert(rows, { "Holy Candles", Count(17028) })
        table.insert(rows, { "Sacred Candles", Count(17029) })
        table.insert(rows, { "Light Feathers", Count(17056) })
    end,
    PALADIN = function(rows)
        table.insert(rows, { "Symbols of Divinity", Count(17033) })
        table.insert(rows, { "Symbols of Kings", Count(21177) })
    end,
    SHAMAN = function(rows)
        table.insert(rows, { "Ankhs", Count(17030) })
    end,
    DRUID = function(rows)
        table.insert(rows, { "Maple Seeds", Count(17034) })
        table.insert(rows, { "Ironwood Seeds", Count(17038) })
        table.insert(rows, { "Wild Thornroot", Count(17026) })
    end,
    HUNTER = function(rows)
        if UnitExists("pet") then
            local mood = GetPetHappiness and GetPetHappiness()
            local moods = { "unhappy", "content", "happy" }
            table.insert(rows, { "Pet", (UnitName("pet") or "?") .. (mood and moods[mood] and ("  ·  " .. moods[mood]) or "") })
        end
        table.insert(rows, { "Ammo", GetInventoryItemCount and GetInventoryItemCount("player", 0) or 0 })
    end,
    WARRIOR = function(rows)
        local _, armor = UnitArmor("player")
        table.insert(rows, { "Armor", armor or 0 })
    end,
}

local function Durability()
    local lowest
    for slot = 1, 19 do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and max > 0 then
            local p = cur / max
            if not lowest or p < lowest then lowest = p end
        end
    end
    return lowest
end

local function Rows()
    local rows = {}
    local fn = CLASS_ROWS[ns.CLASS]
    if fn then pcall(fn, rows) end
    table.insert(rows, { "Gold", ns.Money(GetMoney() or 0) })
    local d = Durability()
    if d then table.insert(rows, { "Gear", ("%d%%"):format(math.floor(d * 100 + 0.5)) }) end
    local max = UnitXPMax("player") or 0
    if max > 0 and (UnitLevel("player") or 0) < (GetMaxPlayerLevel and GetMaxPlayerLevel() or 60) then
        table.insert(rows, { "Experience", ("%d%%"):format(math.floor((UnitXP("player") or 0) / max * 100)) })
    end
    return rows
end

-- === THE SCREEN ===============================================================

local screen, driver
local afkSince, lastLine, lineIndex = 0, 0, 1
local uiAlpha
local spinning = false
-- a painted scene instead of the classic screen: its theme (ns.AFKNoir, ns.AFKFrontier) while it
-- shows, its layer screen[theme.KEY] (screen.noir, screen.frontier); a preview's scene and theme
local theme, forcedScene, forcedTheme = nil, nil, nil
local fading, Fade, Finish -- coming back: the screen fading out (see Leave, below)
local KeepMusic, KeepTyping -- each frame while it shows: the soundtrack, and the typing box (below)
local MAX_ROWS = 8

local function ClassColor()
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[ns.CLASS or ""]
    return c and { c.r, c.g, c.b } or { 0.8, 0.8, 0.8 }
end

local function Accent()
    local theme = ns.PFX_CLASS and ns.PFX_CLASS[ns.CLASS or ""]
    return theme and theme.glow or ClassColor()
end

local function Gradient(t, orientation, a1, a2, col)
    if t.SetGradient and CreateColor then
        pcall(t.SetGradient, t, orientation, CreateColor(col[1], col[2], col[3], a1), CreateColor(col[1], col[2], col[3], a2))
    else
        t:SetVertexColor(col[1], col[2], col[3], (a1 + a2) / 2)
    end
end

local LeavePreview -- set once Leave is defined (further down)

local function Build()
    local cc, acc = ClassColor(), Accent()
    screen = CreateFrame("Frame", "SCUI_AFKScreen", WorldFrame)
    screen:SetAllPoints(WorldFrame)
    screen:SetFrameStrata("FULLSCREEN")
    screen:EnableMouse(true)
    screen:Hide()

    -- darkened, class-tinted edges and a band along the bottom
    local shade = screen:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints(); shade:SetColorTexture(0, 0, 0, 0.25)
    local top = screen:CreateTexture(nil, "BORDER")
    top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(160)
    top:SetTexture("Interface\\Buttons\\WHITE8X8"); Gradient(top, "VERTICAL", 0, 0.75, { 0, 0, 0 })
    local band = screen:CreateTexture(nil, "BORDER")
    band:SetPoint("BOTTOMLEFT"); band:SetPoint("BOTTOMRIGHT"); band:SetHeight(260)
    band:SetTexture("Interface\\Buttons\\WHITE8X8"); Gradient(band, "VERTICAL", 0.92, 0, { 0, 0, 0 })
    local tint = screen:CreateTexture(nil, "BORDER", nil, 1)
    tint:SetPoint("BOTTOMLEFT"); tint:SetPoint("BOTTOMRIGHT"); tint:SetHeight(320)
    tint:SetTexture("Interface\\Buttons\\WHITE8X8"); Gradient(tint, "VERTICAL", 0.35, 0, acc)
    local line = screen:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT", 0, 200); line:SetPoint("BOTTOMRIGHT", 0, 200); line:SetHeight(2)
    line:SetColorTexture(cc[1], cc[2], cc[3], 0.8)
    screen.line = line
    screen.classic = { shade, top, band, tint, line } -- hidden while a painted scene shows

    -- your character, with your class's effect behind and around it
    local stage = CreateFrame("Frame", nil, screen)
    stage:SetSize(420, 520)
    stage:SetPoint("BOTTOMLEFT", 40, 20)
    screen.stage = stage
    table.insert(screen.classic, stage)
    local halo = stage:CreateTexture(nil, "BACKGROUND")
    halo:SetTexture(ns.FX and (ns.FX.TEX .. "glow") or "Interface\\Buttons\\WHITE8X8")
    halo:SetPoint("CENTER", 0, -20); halo:SetSize(520, 520)
    halo:SetBlendMode("ADD"); halo:SetVertexColor(acc[1], acc[2], acc[3]); halo:SetAlpha(0.35)
    screen.halo = halo
    if ns.FX then
        local fx = CreateFrame("Frame", nil, stage)
        fx:SetPoint("CENTER", 0, -10); fx:SetSize(300, 300)
        fx.live, fx.pool, fx.W, fx.acc, fx.t, fx.max = {}, {}, 300, 0, 0, 140
        fx.style = { color = acc }
        fx.heat = 1
        screen.fx = fx
        local theme = ns.PFX_CLASS and ns.PFX_CLASS[ns.CLASS or ""]
        screen.effect = theme and ns.PFX_EFFECTS and ns.PFX_EFFECTS[theme.fx]
    end
    local model = CreateFrame("PlayerModel", nil, stage)
    model:SetAllPoints()
    model:SetFrameLevel(stage:GetFrameLevel() + 5)
    screen.model = model

    -- the crest, the name and the class's title
    local crest = screen:CreateTexture(nil, "ARTWORK")
    crest:SetSize(84, 84)
    crest:SetPoint("BOTTOMLEFT", 470, 112)
    crest:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[ns.CLASS or ""]
    if coords then crest:SetTexCoord(unpack(coords)) end
    local ring = screen:CreateTexture(nil, "ARTWORK", nil, 1)
    ring:SetPoint("CENTER", crest); ring:SetSize(130, 130)
    ring:SetTexture(ns.FX and (ns.FX.TEX .. "ring") or "Interface\\Buttons\\WHITE8X8")
    ring:SetBlendMode("ADD"); ring:SetVertexColor(acc[1], acc[2], acc[3]); ring:SetAlpha(0.6)
    screen.ring = ring

    local name = screen:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    name:SetPoint("BOTTOMLEFT", crest, "TOPRIGHT", 14, -40)
    name:SetTextColor(cc[1], cc[2], cc[3])
    local font, _, flags = name:GetFont()
    if font then name:SetFont(font, 40, flags or "OUTLINE") end
    screen.name = name
    local sub = screen:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 2, -6)
    sub:SetTextColor(0.85, 0.85, 0.85)
    screen.sub = sub
    local title = screen:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -10)
    title:SetTextColor(acc[1], acc[2], acc[3])
    screen.title = title
    local quote = screen:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    quote:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    quote:SetTextColor(0.75, 0.75, 0.8)
    screen.quote = quote
    for _, r in ipairs({ crest, ring, name, sub, title, quote }) do table.insert(screen.classic, r) end

    -- how long you've been away, top centre
    local away = screen:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    away:SetPoint("TOP", 0, -40)
    local f2, _, fl2 = away:GetFont()
    if f2 then away:SetFont(f2, 30, fl2 or "OUTLINE") end
    away:SetTextColor(1, 1, 1)
    screen.away = away
    local hint = screen:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    hint:SetPoint("TOP", away, "BOTTOM", 0, -6)
    hint:SetText("Move or click to return")
    screen.hint = hint

    -- what your class keeps track of, on the right
    screen.rows = {}
    for i = 1, MAX_ROWS do
        local label = screen:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("BOTTOMRIGHT", -260, 196 - i * 22)
        label:SetJustifyH("RIGHT")
        label:SetTextColor(acc[1], acc[2], acc[3])
        local value = screen:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        value:SetPoint("LEFT", label, "RIGHT", 14, 0)
        value:SetJustifyH("LEFT")
        screen.rows[i] = { label = label, value = value }
        table.insert(screen.classic, label); table.insert(screen.classic, value)
    end

    screen:SetScript("OnMouseDown", function()
        -- clicking ends AFK the same way typing /afk again does; clicking a preview closes it
        if UnitIsAFK("player") then SendChatMessage("", "AFK") elseif LeavePreview then LeavePreview() end
    end)

    -- one driver while it's showing: the timer, the quotes, the effect (30 updates a second). A
    -- painted scene moves on every frame the game draws: held to 30 a second, a 60 Hz screen only
    -- got 20 uneven ones (two frames fall a hair short of 1/30), and her video stuttered.
    driver = CreateFrame("Frame", nil, screen)
    local pending = 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        if theme then pcall(theme.Step, screen[theme.KEY], math.min(elapsed, 0.1), GetTime()) end
        if fading then Fade(math.min(elapsed, 0.1)) else KeepTyping() end
        pending = pending + elapsed
        if pending < 1 / 30 then return end
        local dt = math.min(pending, 0.1); pending = 0
        local now = GetTime()
        local secs = math.floor(now - afkSince)
        screen.away:SetText(("Away  %d:%02d"):format(math.floor(secs / 60), secs % 60))
        if now - lastLine > 15 then ns.AFKNextLine() end
        KeepMusic()
        if theme then return end
        local fx = screen.fx
        if fx and screen.effect then
            fx.acc = fx.acc + dt * (screen.effect.rate or 8) * 0.8
            while fx.acc >= 1 do pcall(screen.effect.emit, fx); fx.acc = fx.acc - 1 end
            ns.FX.Step(fx, dt)
        end
        local pulse = 0.5 + 0.5 * math.sin(now * 1.4)
        screen.halo:SetAlpha(0.25 + 0.15 * pulse)
        screen.ring:SetAlpha(0.4 + 0.3 * pulse)
        if screen.ring.SetRotation then screen.ring:SetRotation(now * 0.3) end
    end)
    screen:SetScale(UIParent:GetEffectiveScale() / math.max(0.01, WorldFrame:GetEffectiveScale()))
end

local function Lines()
    if theme then return theme.LINES[screen[theme.KEY].which] or theme.LINES[theme.RESTED] end
    return (CLASSES[ns.CLASS or ""] or CLASSES.WARRIOR).lines
end

function ns.AFKNextLine()
    local lines = Lines()
    lineIndex = lineIndex % #lines + 1
    local quote = theme and screen[theme.KEY].quote or screen.quote
    quote:SetText("\"" .. lines[lineIndex] .. "\"")
    lastLine = GetTime()
end

local function Zone() return (GetMinimapZoneText and GetMinimapZoneText()) or (GetRealZoneText and GetRealZoneText()) or "" end

local function FillScene()
    local L = screen[theme.KEY]
    L.name:SetText(UnitName("player") or "")
    L.sub:SetText(("Level %d %s"):format(UnitLevel("player") or 0, UnitRace("player") or ""))
    L.title:SetText((theme.TITLES[L.which] or "") .. "   ·   " .. Zone())
    lineIndex = math.random(#Lines()) - 1
    ns.AFKNextLine()
end

local function Fill()
    if theme then return FillScene() end
    local c = CLASSES[ns.CLASS or ""] or CLASSES.WARRIOR
    screen.name:SetText(UnitName("player") or "")
    local guild = GetGuildInfo and GetGuildInfo("player")
    local race = UnitRace("player") or ""
    screen.sub:SetText(("Level %d %s %s%s"):format(UnitLevel("player") or 0, race, ns.ClassName and ns.ClassName() or "",
        guild and ("   ·   <" .. guild .. ">") or ""))
    screen.title:SetText(c.title .. "   ·   " .. Zone())
    lineIndex = math.random(#c.lines) - 1
    ns.AFKNextLine()
    local rows = Rows()
    for i, r in ipairs(screen.rows) do
        local row = rows[i]
        r.label:SetText(row and row[1] or "")
        r.value:SetText(row and tostring(row[2]) or "")
    end
    screen.rowsShown = rows
end

-- === MUSIC ====================================================================

local FOLDER = "Interface\\AddOns\\StealthCombatUI\\Sounds\\"
local musicOn = false

local function FileThere(name)
    local ok, willPlay, handle = pcall(PlaySoundFile, FOLDER .. name, "Master")
    if ok and handle and StopSound then pcall(StopSound, handle, 0) end
    return ok and willPlay and true or false
end

local function OneTrack(key)
    for _, name in ipairs({ "my_afk_" .. key .. ".ogg", "my_afk_" .. key .. ".mp3", "afk_" .. key .. ".ogg" }) do
        if FileThere(name) then return name end
    end
end

-- Whose music: the Frontier look's own (key "frontier"), then your class's.
local function MusicKeys()
    local class = (ns.CLASS or ""):lower()
    if ns.AFKLook and ns.AFKLook() == "frontier" then return { "frontier", class } end
    return { class }
end

local function ClassMusic()
    for _, key in ipairs(MusicKeys()) do
        local file = OneTrack(key)
        if file then return file end
    end
end

-- A soundtrack: my_afk_<class>.ogg (or .mp3), then my_afk_<class>_2, _3 ... up to _9, your
-- own; with none of your own, the addon's afk_<class>, then afk_<class>_2 ... the same way.
-- With two or more, they play one after another, round and round, from a random one; the
-- game's music channel plays a moment of silence on a loop meanwhile, to hold the zone music
-- off. One track loops on its own, as before.
local SILENCE = "silence.ogg"
local tracks, trackAt, trackHandle, trackStarted

local function Series(prefix)
    local list = {}
    for i = 1, 9 do
        local base = prefix .. (i > 1 and ("_" .. i) or "")
        for _, ext in ipairs({ ".ogg", ".mp3" }) do
            if FileThere(base .. ext) then list[#list + 1] = base .. ext; break end
        end
    end
    return list
end

local function Soundtrack()
    for _, key in ipairs(MusicKeys()) do
        local own = Series("my_afk_" .. key)
        if #own > 0 then return own end
        local included = Series("afk_" .. key)
        if #included > 0 then return included end
    end
    return {}
end

local function PlayTrack()
    local ok, _, handle = pcall(PlaySoundFile, FOLDER .. tracks[trackAt], "Music")
    trackHandle = ok and handle or nil
    trackStarted = GetTime()
end

-- (from the driver) the track has ended: the next one
function KeepMusic()
    if not (tracks and trackHandle and C_Sound and C_Sound.IsPlaying) then return end
    if GetTime() - (trackStarted or 0) < 2 then return end -- give it a moment to start
    if not C_Sound.IsPlaying(trackHandle) then
        trackAt = trackAt % #tracks + 1
        PlayTrack()
    end
end

local function StartMusic()
    if not ns.db.afkScreen.music then return end
    local list = Soundtrack()
    if #list >= 2 and C_Sound and C_Sound.IsPlaying then
        tracks, trackAt = list, math.random(#list)
        if ns.OurMusicVolume then ns.OurMusicVolume("afk", true) end
        PlayMusic(FOLDER .. SILENCE); musicOn = true
        PlayTrack()
        return
    end
    local file = ClassMusic()
    if file then
        if ns.OurMusicVolume then ns.OurMusicVolume("afk", true) end
        PlayMusic(FOLDER .. file); musicOn = true
    end
end

local function StopMusicHere()
    if not musicOn then return end
    musicOn = false
    if trackHandle and StopSound then pcall(StopSound, trackHandle, 1000) end
    tracks, trackHandle = nil, nil
    StopMusic()
    if ns.OurMusicVolume then ns.OurMusicVolume("afk", false) end
    if ns.ResumeStealthMusic then ns.ResumeStealthMusic() end -- still stealthed? its music comes back
end

-- === CHAT =====================================================================
-- The interface fades while you're away, but chat stays usable: the chat windows and their
-- typing boxes are lifted onto the screen (above it) and put back where they were after.

local lifted = {}

-- Onto the screen, above it. A frame comes out of the faded interface unless it rides on one
-- that's already been lifted (a chat window's own typing box goes with its window).
local function Lift(f, toScreen)
    if not (f and f.GetFrameStrata and not lifted[f]) then return end
    local parent = f.GetParent and f:GetParent()
    lifted[f] = { parent = parent, strata = f:GetFrameStrata() }
    if toScreen and parent ~= screen and not lifted[parent] then f:SetParent(screen) end
    f:SetFrameStrata("FULLSCREEN_DIALOG")
end

local boxNames = {}
local function TypingBoxes()
    local boxes = {}
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local name = "ChatFrame" .. i .. "EditBox"
        local b = _G[name]
        if b then boxes[#boxes + 1] = b; boxNames[b] = name end
    end
    local d = _G.DEFAULT_CHAT_FRAME
    if d and d.editBox then boxes[#boxes + 1] = d.editBox; boxNames[d.editBox] = boxNames[d.editBox] or "the chat's typing box" end
    return boxes
end

-- What the typing boxes did while away, for "/stealthui afk chat" (the last few things).
local chatLog = {}
local function Name(f)
    if f == nil then return "nothing" end
    if f == screen then return "the AFK screen" end
    if f == UIParent then return "the interface" end
    return boxNames[f] or (f.GetName and f:GetName()) or "a frame"
end
local function Note(box, what)
    table.insert(chatLog, ("%s %s: %s"):format(date and date("%H:%M:%S") or "", Name(box), what))
    if #chatLog > 12 then table.remove(chatLog, 1) end
end

-- Whichever typing box the game opens when you start to type: above the screen, in full.
local function ShowTyping(box)
    if not (screen and screen:IsShown() and box and box.GetFrameStrata) then return end
    Note(box, ("typing: on %s, layer %s, alpha %.2f"):format(Name(box.GetParent and box:GetParent()),
        tostring(box:GetFrameStrata()), box.GetAlpha and box:GetAlpha() or -1))
    if not lifted[box] then Lift(box, true) end
    box:SetFrameStrata("FULLSCREEN_DIALOG")
    box:SetAlpha(1)
    if box.Raise then box:Raise() end
end
if hooksecurefunc then pcall(hooksecurefunc, "ChatEdit_ActivateChat", ShowTyping) end

-- Newer clients open chat through other functions, so each typing box is watched itself: when
-- it shows, and when it takes the keyboard (you've started typing).
local watched = {}
local function WatchTyping()
    for _, b in ipairs(TypingBoxes()) do
        if not watched[b] and b.HookScript then
            watched[b] = true
            pcall(b.HookScript, b, "OnShow", ShowTyping)
            pcall(b.HookScript, b, "OnEditFocusGained", ShowTyping)
        end
    end
end

-- Each frame while it shows: opening chat, the game puts the typing box back on its own layer
-- (below the screen) after it's been lifted, and can move it, so it's kept out and above.
function KeepTyping()
    if not (screen and screen:IsShown()) or fading then return end
    for _, b in ipairs(TypingBoxes()) do
        if b.IsShown and b:IsShown() and b.GetFrameStrata then
            local parent = b.GetParent and b:GetParent()
            if parent ~= screen and not lifted[parent] then
                Note(b, "moved out of " .. Name(parent))
                if lifted[b] then b:SetParent(screen) else Lift(b, true) end
            end
            local layer = b:GetFrameStrata()
            if layer ~= nil and layer ~= "FULLSCREEN_DIALOG" then
                Note(b, "raised from layer " .. tostring(layer))
                b:SetFrameStrata("FULLSCREEN_DIALOG")
            end
            if b.HasFocus and b:HasFocus() and b.GetAlpha and b:GetAlpha() < 1 then b:SetAlpha(1) end
        end
    end
end

local function LiftChat()
    Lift(_G.GeneralDockManager, true)
    for i = 1, NUM_CHAT_WINDOWS or 10 do Lift(_G["ChatFrame" .. i], true) end
    for _, b in ipairs(TypingBoxes()) do Lift(b, true) end
    WatchTyping()
end

local function PutChatBack()
    for f, was in pairs(lifted) do
        pcall(function()
            if was.parent and f:GetParent() ~= was.parent then f:SetParent(was.parent) end
            if was.strata then f:SetFrameStrata(was.strata) end
        end)
    end
    wipe(lifted)
end

-- Which side of the screen your chat is on, so words on the screen can keep clear of it.
local function ChatSide()
    local cf = _G.DEFAULT_CHAT_FRAME or _G.ChatFrame1
    local x = cf and cf.GetCenter and cf:GetCenter()
    local w = UIParent:GetWidth()
    if x and w and x < w / 2 then return "left" end
    return "right"
end

-- === THE WORLD BEHIND IT =====================================================
-- A painted scene covers the whole screen, but the game still draws the 3D world behind
-- it every frame, and the two share each frame. So while one is up, the world is drawn at the
-- lowest render scale (the interface, the scene with it, stays sharp), and yours comes back
-- after: on returning, or at the next login if the game closed while you were away. Changed by
-- you in the meantime, yours stays.
local CHEAP = "0.33"
local function CheapWorld(on)
    local db = ns.db and ns.db.afkScreen
    if not (db and GetCVar and SetCVar) then return end
    if on then
        if db.cheapWorld ~= true then return end
        if db.savedRenderScale == nil then db.savedRenderScale = GetCVar("renderScale") end
        pcall(SetCVar, "renderScale", CHEAP)
    elseif db.savedRenderScale ~= nil then
        if tonumber(GetCVar("renderScale")) == tonumber(CHEAP) then pcall(SetCVar, "renderScale", db.savedRenderScale) end
        db.savedRenderScale = nil
    end
end
ns.On("PLAYER_LOGIN", function()
    -- Changing render scale makes the game rebuild what it draws into: on coming back that showed as
    -- a flash, the game window seeming to minimize and maximize. So it's off unless you choose it;
    -- settings saved with it on (it used to be on by default) are turned off once.
    local db = ns.db and ns.db.afkScreen
    if db and not db.cheapWorldOffOnce then
        db.cheapWorld = false
        db.cheapWorldOffOnce = true
    end
    CheapWorld(false)
end)

local function Enter()
    local db = ns.db.afkScreen
    if fading then -- away again in the middle of the fade: back to the screen in full
        local scene, sceneTheme = forcedScene, forcedTheme
        Finish()
        forcedScene, forcedTheme = scene, sceneTheme
    end
    if not db.enabled or InCombatLockdown() or (screen and screen:IsShown()) then return end
    if not screen then Build() end
    afkSince = GetTime()
    -- this character's painted scenes, if they're ready (their paintings are here) and this client
    -- can stage them
    local want = forcedTheme or (ns.AFKThemes and ns.AFKThemes[ns.AFKLook and ns.AFKLook() or ""])
    if want and not want.Ready() then want = nil end
    if want and not screen[want.KEY] then screen[want.KEY] = want.Build(screen) end
    theme = want and screen[want.KEY] and want or nil
    for _, r in ipairs(screen.classic) do r:SetShown(not theme) end
    for key, other in pairs(ns.AFKThemes or {}) do
        if screen[key] and other ~= theme then other.Hide(screen[key]) end
    end
    if theme then
        local L = screen[theme.KEY]
        theme.Show(L, forcedScene or theme.Which())
        theme.PlaceText(L, ChatSide() == "left" and "right" or "left")
    end
    Fill()
    if not theme then
        screen.model:SetUnit("player")
        if screen.model.SetFacing then screen.model:SetFacing(0.5) end
    end
    uiAlpha = UIParent:GetAlpha()
    UIParent:SetAlpha(0)
    screen:Show()
    wipe(chatLog)
    pcall(LiftChat)
    if theme and screen[theme.KEY].painted then CheapWorld(true) end
    if ns.RefreshAllPlates then pcall(ns.RefreshAllPlates) end -- wisps and glints off the nameplates
    if db.spin and not theme and MoveViewLeftStart then MoveViewLeftStart(db.spinSpeed or 0.035); spinning = true end
    StartMusic()
end

-- Back: the screen fades out into the world as the interface fades in (FADE seconds), the
-- painted scene still playing under it; then the rest is put away. A fight, death or a loading
-- screen cuts it short: straight back.
local FADE = 0.8 -- (fading: the seconds of it left, while it fades)

function Finish()
    fading = nil
    screen:Hide()
    screen:SetAlpha(1)
    screen:EnableMouse(true)
    PutChatBack()
    if ns.RefreshAllPlates then pcall(ns.RefreshAllPlates) end -- and back on
    for key, T in pairs(ns.AFKThemes or {}) do if screen[key] then T.Hide(screen[key]) end end
    theme, forcedScene, forcedTheme = nil, nil, nil
    UIParent:SetAlpha(uiAlpha or 1)
    if ns.OnAFKBack then pcall(ns.OnAFKBack) end -- (the narrator)
end

local function Leave(now)
    if not (screen and screen:IsShown()) then return end
    if fading and not now then return end
    if not fading then
        CheapWorld(false) -- the world drawn in full again, as it comes back into view
        if spinning and MoveViewLeftStop then MoveViewLeftStop() end
        spinning = false
        StopMusicHere()
        if theme then theme.StopRain(screen[theme.KEY]) end -- (it fades)
    end
    if now then return Finish() end
    fading = FADE
    screen:EnableMouse(false) -- clicks go through to the world while it fades
end

-- each frame of the fade (from the driver)
function Fade(elapsed)
    if not fading then return end
    fading = fading - elapsed
    if fading <= 0 then return Finish() end
    local k = fading / FADE
    screen:SetAlpha(k)
    UIParent:SetAlpha((uiAlpha or 1) * (1 - k))
end

ns.AFKEnter, ns.AFKLeave = Enter, Leave
-- (fading out, it's already on its way: not shown)
ns.AFKScreenShown = function() return screen and screen:IsShown() and not fading or false end

local function Check()
    local fighting = UnitAffectingCombat("player")
    if UnitIsAFK("player") and not fighting then Enter() else Leave(fighting) end
end
local function LeaveNow() Leave(true) end
LeavePreview = function() Leave() end

ns.On("PLAYER_FLAGS_CHANGED", function(_, unit) if unit == "player" then Check() end end)
ns.On("PLAYER_REGEN_DISABLED", LeaveNow)
ns.On("PLAYER_LEAVING_WORLD", LeaveNow)
ns.On("PLAYER_DEAD", LeaveNow)
-- in or out of a rested area while away: the other scene
ns.On("PLAYER_UPDATE_RESTING", function()
    if not (theme and screen and screen:IsShown()) or forcedScene then return end
    local which, L = theme.Which(), screen[theme.KEY]
    if which == L.which then return end
    theme.Show(L, which)
    FillScene()
end)

-- a pet called or dismissed while away: by the fire, or gone
ns.On("UNIT_PET", function(_, unit)
    if unit == "player" and theme and screen and screen:IsShown() then theme.RefreshPet(screen[theme.KEY]) end
end)

-- The theme a scene belongs to ("office" is noir's, "cabin" the frontier's...), or nil.
local function SceneTheme(scene)
    for _, T in pairs(ns.AFKThemes or {}) do if T.SCENES[scene] then return T end end
end

-- The look's theme for the buttons and commands (painted in, videos): the chosen look's, or noir's
-- for a rogue on Classic (as before the looks).
local function LookTheme()
    local T = ns.AFKThemes and ns.AFKThemes[ns.AFKLook()]
    return T or ns.AFKNoir
end

local LOOK_NAMES = { classic = "Classic", noir = "Noir", frontier = "Frontier" }

-- What the settings say about the look, for this character.
function ns.AFKLookStatus()
    local look = ns.AFKLook()
    local line = "Scene look (this character): " .. LOOK_NAMES[look] .. "."
    local F = ns.AFKFrontier
    if look == "frontier" and F and not F.Ready() then
        line = line .. " Frontier scenes: paintings not added yet, so the Classic screen shows for now."
    end
    return line
end

ns.Command("afk", function(rest)
    local db = ns.db.afkScreen
    local arg = (rest or ""):lower()
    local test, scene = arg:match("^(test)%s*(%a*)$")
    local look = arg:match("^look%s+(%a+)$")
    if test then
        if ns.AFKScreenShown() then Leave() else
            local T = scene ~= "" and SceneTheme(scene)
            if T and not ns.AFKScenes.Allowed(T.KEY) then
                ns.Print(T.LABEL .. " is a rogue's look. Here's your own screen.")
                forcedTheme = nil
            elseif T and T.Ready() then
                forcedScene, forcedTheme = T.Available(scene) and scene or T.Which(), T
            elseif T then
                ns.Print(T.LABEL .. " scenes: paintings not added yet. Here's the Classic screen.")
                forcedTheme = nil
            end
            local was = db.enabled; db.enabled = true; Enter(); db.enabled = was
            ns.Print("AFK screen preview. Click it to close it.")
        end
    elseif arg == "spin" then db.spin = not db.spin; ns.Print("Camera circles while AFK: " .. ns.OnOff(db.spin) .. ".")
    elseif look then
        if not LOOK_NAMES[look] then
            ns.Print("Scene looks: classic, noir or frontier.")
        elseif not ns.AFKScenes.Allowed(look) then
            ns.Print(LOOK_NAMES[look] .. " is a rogue's look.")
        else
            ns.charDB.afkLook = look
            ns.Print(ns.AFKLookStatus())
        end
    elseif arg == "painted" then
        local T = LookTheme()
        local key = T.KEY .. "Painted"
        ns.charDB[key] = not T.Painted()
        ns.Print(T.LABEL .. " scenes with you painted in (this character): " .. ns.OnOff(ns.charDB[key]) .. ".")
    elseif arg == "chat" then
        if #chatLog == 0 then
            ns.Print("No typing seen during the last AFK screen. Go AFK (or use See it now in its settings), press Enter,"
                .. " type a little, come back and run this again.")
        else
            ns.Print("What the typing boxes did during the last AFK screen:")
            for _, line in ipairs(chatLog) do print("  " .. line) end
        end
        ns.Print(("Chat opens through: %s%s."):format(_G.ChatEdit_ActivateChat and "ChatEdit_ActivateChat" or "no ChatEdit_ActivateChat",
            (_G.ChatFrameUtil and _G.ChatFrameUtil.ActivateChat) and ", ChatFrameUtil.ActivateChat" or ""))
    elseif arg == "rain" then
        db.noirRain = db.noirRain == false
        ns.Print("Painted scenes' ambience (the noir rain, the frontier fire): " .. ns.OnOff(db.noirRain)
            .. " (the game's Ambience volume sets how loud).")
    elseif arg == "motion" then
        local T = LookTheme()
        if not T.HaveMotion() then
            ns.Print("The " .. T.KEY .. " videos aren't in this copy of the addon: they come with a GitHub Desktop copy"
                .. " of its repository, not the download. The painted stills show instead.")
            return
        end
        local key = T.KEY .. "Motion"
        ns.charDB[key] = not T.Motion()
        ns.Print(T.LABEL .. " scenes play your videos (this character): " .. ns.OnOff(ns.charDB[key])
            .. (ns.charDB[key] and "." or ". The painted stills show instead."))
    else
        ns.Print(("AFK screen: %s, camera spin %s."):format(ns.OnOff(db.enabled), ns.OnOff(db.spin)))
        ns.Help("  |cffffd100/stealthui afk test|r — see it now (again to close)")
        ns.Help("  |cffffd100/stealthui afk look classic|r, |cffffd100noir|r (rogues) or |cffffd100frontier|r — the screen's look (this character)")
        ns.Help("  |cffffd100/stealthui afk test cabin|r or |cffffd100campfire|r — a frontier scene, wherever you are")
        if ns.CLASS == "ROGUE" then
            ns.Help("  |cffffd100/stealthui afk test office|r or |cffffd100street|r — a noir scene, wherever you are")
            ns.Help("  |cffffd100/stealthui afk painted|r — you painted into the scenes, or your 3D self (this character)")
            ns.Help("  |cffffd100/stealthui afk motion|r — the painted scenes as your videos, or as stills (this character)")
            ns.Help("  |cffffd100/stealthui afk rain|r — the rain's patter in the noir scenes on or off")
        end
        ns.Help("  |cffffd100/stealthui afk spin|r — the camera circling on or off")
        ns.Help("  |cffffd100/stealthui afk chat|r — what chat's typing box did during the last AFK screen")
    end
end, "a screen in your class's style while you're AFK", 6)

end)
