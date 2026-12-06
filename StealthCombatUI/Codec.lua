-- StealthCombatUI — Codec calls
-- A whisper arrives as a codec call: the window opens with a burst of static and a ring, the
-- caller's face on the left (their 3D portrait when they're nearby or in your group, otherwise
-- their class crest), yours on the right, a radio frequency of their own in the middle, and
-- their words typed out underneath while the signal bars jump. Answer them and your reply
-- shows on your side. Several messages from the same person play one after another.
--
-- Left-click: reply. Right-click: hang up. Shift-drag: move. Ctrl-scroll: size.
-- During a fight it stays out of the way: calls wait and come through when combat ends (or
-- when you're back from the AFK screen). The whisper is still in chat as usual.
--
-- The ring: Sounds\codec.ogg (made for this addon), or your own Sounds\my_codec.ogg / .mp3.

local _, ns = ...
ns.Define("Codec", function() -- runs only while this module is on (see Core.lua, MODULES)

local FOLDER = "Interface\\AddOns\\StealthCombatUI\\Sounds\\"
local GREEN = { 0.45, 1, 0.55 }
local CHARS_PER_SEC = 45     -- how fast the words type out
local FADE = 18              -- characters in the soft edge of the typing
local NEXT_GAP = 2.5         -- seconds a finished line waits when another is already waiting
local QUEUE_MAX = 5          -- calls waiting (a fight, the AFK screen)
local LINES_MAX = 8          -- messages kept per waiting call
local WIDTH, BASE_H = 520, 206
local PORTRAIT_W, PORTRAIT_H = 118, 148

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

local function ClassOf(guid)
    guid = Plain(guid)
    if not (guid and GetPlayerInfoByGUID) then return nil end
    local ok, _, class = pcall(GetPlayerInfoByGUID, guid)
    return ok and Plain(class) or nil
end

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

-- === THE WINDOW ===============================================================

local function Border(f, r, g, b, a, size)
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetColorTexture(r, g, b, a)
        if side == "TOP" or side == "BOTTOM" then
            t:SetPoint(side .. "LEFT"); t:SetPoint(side .. "RIGHT"); t:SetHeight(size)
        else
            t:SetPoint("TOP" .. side); t:SetPoint("BOTTOM" .. side); t:SetWidth(size)
        end
    end
end

local function Scanlines(f, height)
    for y = 0, height, 3 do
        local t = f:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(0, 0, 0, 0.28)
        t:SetPoint("TOPLEFT", 0, -y); t:SetPoint("TOPRIGHT", 0, -y); t:SetHeight(1)
    end
end

local function Portrait(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(PORTRAIT_W, PORTRAIT_H)
    local bg = box:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); bg:SetColorTexture(0.02, 0.09, 0.04, 1)
    local model = CreateFrame("PlayerModel", nil, box)
    model:SetPoint("TOPLEFT", 2, -2); model:SetPoint("BOTTOMRIGHT", -2, 2)
    local icon = box:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER"); icon:SetSize(84, 84)
    -- green glass over the face: a tint, scanlines and the frame (above the 3D model)
    local glass = CreateFrame("Frame", nil, box)
    glass:SetAllPoints(); glass:SetFrameLevel(box:GetFrameLevel() + 5)
    local tint = glass:CreateTexture(nil, "ARTWORK")
    tint:SetAllPoints(); tint:SetColorTexture(0.2, 1, 0.35, 0.10); tint:SetBlendMode("ADD")
    Scanlines(glass, PORTRAIT_H)
    Border(glass, GREEN[1], GREEN[2], GREEN[3], 0.9, 2)
    local name = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    name:SetPoint("TOP", box, "BOTTOM", 0, -4)
    name:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    box.model, box.icon, box.name = model, icon, name
    return box
end

local function SetFace(box, unit, class, bnet)
    if unit and UnitExists(unit) then
        box.icon:Hide(); box.model:Show()
        box.model:SetUnit(unit)
        if box.model.SetPortraitZoom then box.model:SetPortraitZoom(0.9) end
        return
    end
    box.model:Hide(); box.icon:Show()
    if bnet then
        box.icon:SetTexture("Interface\\FriendsFrame\\Battlenet-Battleneticon"); box.icon:SetTexCoord(0, 1, 0, 1)
    elseif class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class] then
        box.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        box.icon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class]))
    else
        box.icon:SetTexture("Interface\\CharacterFrame\\TempPortrait"); box.icon:SetTexCoord(0, 1, 0, 1)
    end
end

local function Bars(f, live)
    for _, b in ipairs(f.bars) do b:SetHeight(live and (6 + math.random() * 34) or 3) end
end

local Close, Flush -- below

local function ShowLine()
    local f, line = codec, current.lines[current.idx]
    local mine = line.side == "right"
    f.left:SetAlpha(mine and 0.45 or 1)
    f.right:SetAlpha(mine and 1 or 0.45)
    if mine then
        f.speaker:SetText(f.playerName)
        f.speaker:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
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
    f.progress, f.typing, f.barClock = 0, true, 0
    if f.sub.SetAlphaGradient then f.sub:SetAlphaGradient(0, FADE) end
    local h = tonumber(Plain(f.sub:GetStringHeight())) or 36
    f:SetHeight(BASE_H + math.max(18, h))
end

local function OnUpdate(f, elapsed)
    if not current then return end
    if f.typing then
        f.progress = f.progress + elapsed * CHARS_PER_SEC
        if f.sub.SetAlphaGradient then f.sub:SetAlphaGradient(math.floor(f.progress), FADE) end
        f.barClock = f.barClock + elapsed
        if f.barClock > 0.07 then f.barClock = 0; Bars(f, true) end
        if f.progress >= f.textLen + FADE then
            f.typing = false
            if f.sub.SetAlphaGradient then f.sub:SetAlphaGradient(1024, FADE) end
            Bars(f, false)
            f.holdLeft = HoldFor(current.lines[current.idx].text)
            if current.idx < #current.lines then f.holdLeft = math.min(f.holdLeft, NEXT_GAP) end
        end
        return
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

local function Reply()
    local c = current
    if not c or not Plain(c.sender) then return end
    if c.bnet then
        if ChatFrame_SendBNetTell then pcall(ChatFrame_SendBNetTell, c.sender) end
    elseif ChatFrame_SendTell then pcall(ChatFrame_SendTell, c.sender)
    elseif ChatFrameUtil and ChatFrameUtil.SendTell then pcall(ChatFrameUtil.SendTell, c.sender) end
end

local function Build()
    local f = CreateFrame("Button", "SCUI_Codec", UIParent)
    f:SetSize(WIDTH, BASE_H + 36)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    local p = DB().point
    if p then f:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else f:SetPoint("TOP", UIParent, "TOP", 0, -120) end
    f:Hide()

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); bg:SetColorTexture(0, 0.03, 0.01, 0.9)
    Border(f, GREEN[1], GREEN[2], GREEN[3], 0.7, 1)

    f.left = Portrait(f)
    f.left:SetPoint("TOPLEFT", 14, -14)
    f.right = Portrait(f)
    f.right:SetPoint("TOPRIGHT", -14, -14)

    -- the middle: push-to-talk, the frequency, the signal bars
    local ptt = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ptt:SetPoint("TOP", 0, -20); ptt:SetText("PTT"); ptt:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    local freq = f:CreateFontString(nil, "OVERLAY")
    freq:SetFont("Fonts\\ARIALN.TTF", 36, "OUTLINE")
    freq:SetPoint("TOP", 0, -38); freq:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    f.freq = freq
    local tune = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tune:SetPoint("TOP", freq, "BOTTOM", 0, -4); tune:SetText("< TUNE >"); tune:SetTextColor(GREEN[1], GREEN[2], GREEN[3], 0.6)
    f.bars = {}
    local count, w, gap = 12, 7, 4
    local startX = -((count * w + (count - 1) * gap) / 2)
    for i = 1, count do
        local b = f:CreateTexture(nil, "ARTWORK")
        b:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 0.85)
        b:SetWidth(w); b:SetHeight(3)
        b:SetPoint("BOTTOMLEFT", f, "TOP", startX + (i - 1) * (w + gap), -(14 + PORTRAIT_H))
        f.bars[i] = b
    end

    -- the words, under the faces
    local speaker = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    speaker:SetPoint("TOP", 0, -(14 + PORTRAIT_H + 22))
    f.speaker = speaker
    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sub:SetFont("Fonts\\FRIZQT__.TTF", 14, "")
    sub:SetPoint("TOP", speaker, "BOTTOM", 0, -5)
    sub:SetWidth(WIDTH - 40)
    sub:SetJustifyH("CENTER")
    sub:SetWordWrap(true)
    f.sub = sub

    -- static on opening, and the window opening out from a line (and closing back into one)
    local static = f:CreateTexture(nil, "OVERLAY")
    static:SetAllPoints(); static:SetColorTexture(0.6, 1, 0.7, 0); static:SetBlendMode("ADD")
    local flash = static:CreateAnimationGroup()
    local fa = flash:CreateAnimation("Alpha")
    if fa.SetFromAlpha then fa:SetFromAlpha(0.55); fa:SetToAlpha(0) end
    fa:SetDuration(0.3)
    f.flash = flash
    local open = f:CreateAnimationGroup()
    local os_ = open:CreateAnimation("Scale")
    if os_.SetScaleFrom then os_:SetScaleFrom(1, 0.03); os_:SetScaleTo(1, 1) end
    os_:SetDuration(0.16)
    f.openAnim = open
    local close = f:CreateAnimationGroup()
    local cs = close:CreateAnimation("Scale")
    if cs.SetScaleFrom then cs:SetScaleFrom(1, 1); cs:SetScaleTo(1, 0.03) end
    cs:SetDuration(0.14)
    local ca = close:CreateAnimation("Alpha")
    if ca.SetFromAlpha then ca:SetFromAlpha(1); ca:SetToAlpha(0) end
    ca:SetDuration(0.14)
    if close.SetToFinalAlpha then close:SetToFinalAlpha(true) end
    close:SetScript("OnFinished", function() if not current then f:Hide() end end)
    f.closeAnim = close

    f.playerName = (Plain(UnitName("player")) or "YOU"):upper()

    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnClick", function(_, button)
        if button == "RightButton" then Close() else Reply() end
    end)
    f:SetScript("OnDragStart", function(self) if IsShiftKeyDown() then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        DB().point = { point, x, y }
    end)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("Codec", GREEN[1], GREEN[2], GREEN[3])
        GameTooltip:AddLine("Left-click: reply. Right-click: hang up.", 1, 1, 1)
        GameTooltip:AddLine("Shift-drag: move. Ctrl-scroll: size.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetScript("OnUpdate", OnUpdate)

    codec = f
    ns.Scalable(f, "codec", function(point, x, y) DB().point = { point, x, y } end)
    if ns.SEGMENTS.codec then
        ns.SEGMENTS.codec.after = function() -- 3D models don't follow a size change by themselves
            if current and f:IsShown() then SetFace(f.right, "player") end
        end
    end
end

local function Ring()
    if not DB().sound then return end
    for _, name in ipairs({ "my_codec.ogg", "my_codec.mp3", "codec.ogg" }) do
        local ok, willPlay = pcall(PlaySoundFile, FOLDER .. name, "Master")
        if ok and willPlay then return end
    end
end

local function Open(call)
    if not codec then Build() end
    local f = codec
    current = call
    call.idx = 1
    call.shortName = ShortName(call)
    if not call.bnet then call.class = ClassOf(call.guid) end
    f.freq:SetText(Frequency(call.bnet and call.bnetID or call.sender))
    f.left.name:SetText(call.shortName)
    SetFace(f.left, (not call.bnet) and UnitFor(call.guid) or nil, call.class, call.bnet)
    f.right.name:SetText(f.playerName)
    f.closeAnim:Stop()
    f:SetAlpha(1)
    f:Show()
    SetFace(f.right, "player")
    f.openAnim:Play()
    f.flash:Play()
    Ring()
    ShowLine()
end

function Close(now)
    if not codec then return end
    current = nil
    codec.typing = false
    if now then
        codec:Hide()
    else
        codec.closeAnim:Play()
        C_Timer.After(0.25, function() if not current then codec:Hide() end end)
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
    if not codec.typing then codec.holdLeft = math.min(codec.holdLeft or 0, NEXT_GAP) end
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
        ns.Print("Codec ring: " .. ns.OnOff(db.sound) .. ".")
    elseif cmd == "reset" then
        db.point = nil
        if codec then codec:ClearAllPoints(); codec:SetPoint("TOP", UIParent, "TOP", 0, -120) end
        ns.Print("Codec window back in its place.")
    else
        ns.Print(("Codec calls for whispers: %s. Ring: %s."):format(ns.OnOff(db.enabled), ns.OnOff(db.sound)))
        print("  |cffffd100/stealthui codec test|r — a test call (from your target if it's a player)")
        print("  |cffffd100/stealthui codec sound|r — the ring on or off (your own: Sounds\\my_codec.ogg)")
        print("  |cffffd100/stealthui codec reset|r — put the window back in its place")
    end
end, "whispers arrive as a codec call", 6)

end)
