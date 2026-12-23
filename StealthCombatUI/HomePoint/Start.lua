-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- Switching on and off, first-run welcome, the stick pointer and the minimap button.
local ADDON, ns = ...

-- Settings HomePoint needs while it's on. The old values are kept and put back when it's turned off.
local CVARS = {
    GamePadEnable = "1",
    InputDeviceInterfaceStyle = "0",      -- Forever's own gamepad layout off, so only one scheme is active
    GamePadEmulateShift = "none", GamePadEmulateCtrl = "none", GamePadEmulateAlt = "none", GamePadEmulateEsc = "none",
    GamePadCursorLeftClick = "PAD1", GamePadCursorRightClick = "PAD3",
    GamePadCursorAutoEnable = "0",
    SoftTargetInteract = "3",
    autoLootDefault = "1",
}
local STAY = { GamePadEnable = true, InputDeviceInterfaceStyle = true }     -- kept while asleep, so the next pad press is still heard
local function settings()
    for name, want in pairs(CVARS) do
        local ok, now = pcall(C_CVar.GetCVar, name)
        if ok and now ~= nil then
            if ns.db.saved[name] == nil then ns.db.saved[name] = now end
            pcall(C_CVar.SetCVar, name, want)
        end
    end
end
function ns.TurnOn()
    ns.Safe("power", function()
        ns.db.on, ns.db.welcomed, ns.asleep = true, true, nil
        if HomePointWelcome then HomePointWelcome:Hide() end
        settings()
        ns.ApplyKeys()
        ns.PushBook()
        ns.PushForms()
        ns.BuildMenus()
        ns.RefreshHUD()
        ns.Place()
        ns.TellSwap()
    end)
end
-- Steps aside for the keyboard and mouse, and comes back, without a reload. Only ever called out of combat.
function ns.Sleep()
    if ns.win then ns.CloseWin() end
    ns.SetMode("field")
    pcall(SetGamePadCursorControl, false)
    ns.Unlock(true)
    ns.asleep, ns.db.slept = true, true
    for name, was in pairs(ns.db.saved) do if not STAY[name] then pcall(C_CVar.SetCVar, name, was) ns.db.saved[name] = nil end end
    ns.ApplyKeys()
    ns.GiveBack()
    ns.RefreshHUD()
    ns.Place()
    ns.TellSwap()
end
function ns.Wake()
    ns.asleep, ns.db.slept = nil, false
    settings()
    ns.ApplyKeys()
    ns.RefreshHUD()
    ns.Place()
    ns.TellSwap()
end
function ns.TurnOff()
    ns.Safe("power", function()
        ns.Unlock(true)
        ns.db.on, ns.asleep = false, nil
        ns.TellSwap()
        for name, was in pairs(ns.db.saved) do pcall(C_CVar.SetCVar, name, was) end
        ns.db.saved = {}
        ns.ApplyKeys()
        ns.RefreshHUD()
        ns.Say("Off. Blizzard's controls are back. The crystal by the minimap turns HomePoint on again.")
        ReloadUI()       -- the cleanest way to give Blizzard's windows their own places back
    end)
end

---------------------------------------------------------------- stick pointer for Blizzard's own windows
local PANELS = { "GameMenuFrame", "SettingsPanel", "CharacterFrame", "PlayerSpellsFrame", "SpellBookFrame", "ClassTalentFrame", "WorldMapFrame",
    "QuestLogFrame", "ProfessionsFrame", "ProfessionsBookFrame", "CommunitiesFrame", "GuildFrame", "FriendsFrame", "MailFrame", "AuctionHouseFrame",
    "TradeFrame", "ClassTrainerFrame", "BankFrame", "InspectFrame", "TaxiFrame", "FlightMapFrame", "PetStableFrame", "StableFrame", "TabardFrame",
    "ItemTextFrame", "LootFrame", "GroupLootContainer", "PVEFrame", "LFGListFrame", "AddonList", "HelpFrame", "MacroFrame", "DressUpFrame",
    "StaticPopup1", "StaticPopup2", "ContainerFrameCombinedBags", "ContainerFrame1", "ReadyCheckFrame" }
local auto
function ns.header:Pointer(on)
    auto = false
    pcall(SetGamePadCursorControl, on)
end
local function open()
    for _, n in ipairs(PANELS) do
        local f = _G[n]
        if f and f.IsVisible and f:IsVisible() and f:GetAlpha() > 0 then return true end
    end
end
local tick, since = CreateFrame("Frame"), 0
tick:SetScript("OnUpdate", function(_, dt)
    since = since + dt
    if since < .15 then return end
    since = 0
    if not ns.live or InCombatLockdown() or ns.win then return end
    local yes = open()
    if yes and ns.mode ~= "ptr" and ns.mode ~= "pal" and not ns.dismissed then
        auto = true
        ns.SetMode("ptr")
        pcall(SetGamePadCursorControl, true)
    elseif not yes then
        ns.dismissed = nil
        if ns.mode == "ptr" and auto then
            auto = false
            pcall(SetGamePadCursorControl, false)
            ns.SetMode("field")
        end
    end
end)
hooksecurefunc(ns.header, "Pointer", function(_, on)
    if not on and open() then ns.dismissed = true end      -- Triangle left the pointer with a window still up
    if on then auto = open() and true or false end
end)

---------------------------------------------------------------- welcome, once for every character
local hello
local function begin() ns.TurnOn() ns.Safe("setup", ns.ShowSetup) end
local function welcome()
    if not hello then
        hello = ns.Window("HomePointWelcome", UIParent, 560, 260)
        hello:SetPoint("TOP", 0, -30)
        hello:SetFrameStrata("DIALOG")
        local t = ns.Text(hello, 20)
        t:SetPoint("TOPLEFT", 22, -18)
        t:SetTextColor(unpack(ns.GOLD))
        t:SetText("HomePoint")
        local b = ns.Text(hello, 15)
        b:SetPoint("TOPLEFT", 22, -52)
        b:SetWidth(516)
        b:SetWordWrap(true)
        b:SetSpacing(4)
        b:SetText("New character. Set up the screen the way you want it: sizes, chat log, minimap, and which windows to show.\n\n"
            .. "Turning HomePoint on switches Forever's own gamepad layout off and turns auto loot on. Config can turn it off and put those settings back.")
        hello.buttons = {}
        for i, text in ipairs({ "Set it up", "Use my last setup", "Not now" }) do
            local c = ns.Pill(hello, 165, 26)
            c:SetPoint("BOTTOM", (i - 2) * 177, 20)
            c.text:SetText(text)
            c:SetScript("OnEnter", function() c:Pick(true) end)
            c:SetScript("OnLeave", function() c:Pick(false) end)
            hello.buttons[i] = c
        end
        hello.buttons[1]:SetScript("OnClick", function() hello:Hide() begin() end)
        hello.buttons[2]:SetScript("OnClick", function() hello:Hide() ns.UseLastSetup() ns.Repaint() ns.TurnOn() end)
        hello.buttons[3]:SetScript("OnClick", function() hello:Hide() ns.db.welcomed = true end)
        -- HomePoint's buttons aren't on yet, so this window listens to the pad itself
        local at = 1
        local function mark(i) at = i for j, c in ipairs(hello.buttons) do c:Pick(j == i) end end
        hello.mark = mark
        hello:SetScript("OnGamePadButtonDown", function(_, key)
            local step = (key == "PADDLEFT" or key == "PADLSHOULDER") and -1 or (key == "PADDRIGHT" or key == "PADRSHOULDER") and 1
            if step then
                repeat at = (at - 1 + step) % 3 + 1 until hello.buttons[at]:IsShown()
                ns.Sound("tick")
                mark(at)
            elseif key == "PAD1" then ns.Sound("ok") hello.buttons[at]:Click()
            elseif key == "PAD2" then ns.Sound("close") hello.buttons[3]:Click() end
        end)
        hello:EnableGamePadButton(true)
    end
    hello.buttons[2]:SetShown(ns.HasSetup())
    hello.mark(1)
    hello:SetScale(768 / 1080 * 1.2)
    hello:Show()
end

function ns.Welcome() welcome() end

local gem = CreateFrame("Button", "HomePointMinimapButton", Minimap)
gem:SetSize(30, 30)
gem:SetFrameStrata("MEDIUM")
gem:SetFrameLevel(8)
function ns.PlaceGem()       -- it needs somewhere to live when the minimap is hidden
    gem:ClearAllPoints()
    if ns.Up() and ns.db.off.map then
        gem:SetParent(UIParent)
        gem:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -10, -38)
    else
        gem:SetParent(Minimap)
        gem:SetPoint("CENTER", Minimap, "CENTER", -76, -30)
    end
end
local face = gem:CreateTexture(nil, "ARTWORK")
face:SetAllPoints()
face:SetTexture(ns.PATH .. "Art\\gem.tga")
local function toggle()
    if InCombatLockdown() then return ns.Say("That has to wait until the fight is over.") end
    if not ns.db.on then welcome() elseif ns.asleep then ns.Wake() ns.ShowConfig() elseif ns.win then ns.CloseWin() else ns.ShowConfig() end
end
gem:SetScript("OnClick", toggle)
SLASH_HOMEPOINT1 = "/homepoint"
SlashCmdList.HOMEPOINT = toggle
gem:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_LEFT")
    GameTooltip:SetText("HomePoint")
    GameTooltip:AddLine(ns.db.on and "Click for config" or "Click to turn on", 1, 1, 1)
    GameTooltip:Show()
end)
gem:SetScript("OnLeave", function() GameTooltip:Hide() end)

ns.On("PLAYER_LOGIN", function()
    ns.Place()
    ns.RefreshHUD()
    C_Timer.After(1.5, function()     -- the spellbook is filled in by now
        ns.ready = true
        ns.Safe("boot", function()
            if ns.db.on then
                local slept = ns.db.auto and ns.db.slept and ns.db.setup
                ns.TurnOn()
                if slept then ns.Sleep() end                    -- you left on the keyboard, so start there
                if not ns.db.setup then ns.ShowSetup() end      -- last time it was left unfinished
                return
            end
            -- Another character may have had it on. Put the shared game settings back for this one.
            for name, was in pairs(ns.db.saved) do pcall(C_CVar.SetCVar, name, was) end
            ns.db.saved = {}
            if not ns.db.welcomed then welcome() end
        end)
    end)
end)
ns.On("UNIT_SPELLCAST_FAILED", function(u) if u == "player" and ns.live then ns.Sound("deny") end end)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(u) if u == "player" and ns.live and ns.mode == "pal" then ns.Sound("ok") end end)
end)
