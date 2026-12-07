-- StealthCombatUI — Kill-cam
-- When your Eviscerate is the killing blow, the target's last look plays in a small window: its
-- own face as the game's 3D model, drained gray, between letterbox bars; a flash, a red slash,
-- it falls, and a CASE CLOSED stamp lands; then the window fades. It never takes clicks in a fight.
--
-- Two looks. Rose's own: her 1940s film viewer with the face on its glass, her ink slash and her
-- rubber stamp (pictures she made, cut out by tools/art/own_assets.py). They come with her GitHub
-- Desktop copy only (StealthCombatUI/.gitattributes keeps them out of the download), with a silent
-- marker sound that says they're here. Without them: a gunmetal frame, slash and stamp rendered in
-- code (tools/art/render_assets.py).
-- Both play a slash sound as the slash is drawn and a stamp's thud as it lands (made in code by
-- tools/music/killcam_sounds.py), at "Kill-cam volume", and not at all when the kill was a
-- player's while your own PvP kill sound is on, so they never talk over it.
--
-- Which kills: your Eviscerate going off, and the target dead within WINDOW seconds. When the
-- game keeps the spell hidden mid-fight, combo points spent while the target still lives tell
-- it was a finisher (they also vanish when a target dies, which doesn't count).
--
-- /stealthui killcam: a look at it, to see it and drag it where you want it; Ctrl-scroll on it
-- sizes it.

local _, ns = ...
ns.Define("KillCam", function() -- runs only while this module is on (see Core.lua, MODULES)

local K = {}
ns.KillCam = K

local EVISCERATE = { [2098] = true, [6760] = true, [6761] = true, [6762] = true, [8623] = true,
    [8624] = true, [11299] = true, [11300] = true, [31016] = true, [26865] = true }
local WINDOW = 0.6        -- seconds: the target dead this soon after the finisher is its kill
local HOLD, FADE = 2.6, 0.5
local PREVIEW_HOLD = 7
local SLASH_AT, STAMP_AT, FALL_AT = 0.10, 0.55, 0.30
local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local MARKER = "Interface\\AddOns\\StealthCombatUI\\Sounds\\killcam_own_here.ogg"
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function DB() return ns.db.killcam end

-- a value the game didn't hide, or nil (secret values can be shown but not tested)
local function Known(v) if ns.IsSecret(v) then return nil end return v end

local function Try(obj, method, ...)
    local fn = obj and obj[method]
    if fn then return pcall(fn, obj, ...) end
end

-- === THE WINDOW ===============================================================
-- Each look: the window's size; the screen (left, top, width, height from the top left) where the
-- face shows; the housing drawn over it and its texture's used part; the glass (if any); the
-- slash (its middle's offset from the screen's middle, and size: the whole texture is shown) and
-- the stamp (same, and its tilt); the caption's size; and the sounds (nil: silent).

local LOOKS = {
    own = {
        w = 200, h = 187, screen = { 24.6, 24.2, 150.8, 120.3 },
        housing = "killcam_viewer", housingCoords = { 0, 1, 0, 479 / 512 },
        glass = "killcam_glass", glassCoords = { 0, 386 / 512, 0, 308 / 512 },
        slash = "killcam_slash_ink", slashAt = { 0, 8 }, slashSize = { 140, 35 },
        stamp = "killcam_stamp_ink", stampAt = { 26, -24 }, stampSize = { 108, 54 }, tilt = 0.14,
        font = 9, nameOnly = true, captionInset = 36,
    },
    rendered = {
        w = 256, h = 168, screen = { 10, 10, 236, 148 },
        housing = "killcam_frame", housingCoords = { 0, 1, 0, 336 / 512 },
        slash = "killcam_slash", slashAt = { 0, 14 }, slashSize = { 196, 49 },
        stamp = "killcam_stamp", stampAt = { 52, -22 }, stampSize = { 112, 56 }, tilt = 0.16,
        font = 10, captionInset = 10,
    },
}
-- the same two sounds in both (tools/music/killcam_sounds.py)
for _, L in pairs(LOOKS) do L.slashSound, L.stampSound = "killcam_slash.ogg", "killcam_stamp.ogg" end

-- Rose's pictures are here if their silent marker plays (the game only plays files it has).
local function Mine()
    local ok, willPlay, handle = pcall(PlaySoundFile, MARKER, "Master")
    if ok and handle and StopSound then pcall(StopSound, handle, 0) end
    return ok and willPlay and true or false
end

local f, scene, actor, slash, stamp, flash, caption, housing, glass, back, topBar, bottomBar
local look
local show -- { start, hold, fell, slashed, stamped, quiet }

local function Place()
    f:ClearAllPoints()
    local p = DB().point
    if p then f:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else f:SetPoint("CENTER", UIParent, "CENTER", 360, -150) end
end

local function Build()
    f = CreateFrame("Frame", "SCUI_KillCam", UIParent)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:Hide()
    Place()
    back = f:CreateTexture(nil, "BACKGROUND")
    back:SetColorTexture(0.07, 0.07, 0.075, 1)

    scene = CreateFrame("ModelScene", nil, f)
    scene:SetFrameLevel(f:GetFrameLevel() + 1)
    actor = scene.CreateActor and scene:CreateActor() or nil
    Try(scene, "SetCameraFieldOfView", 0.6)
    Try(scene, "SetCameraNearClip", 0.05)
    Try(scene, "SetCameraFarClip", 100)
    Try(scene, "SetLightVisible", true)
    Try(scene, "SetLightType", 0) -- directional (1 is a point light: a black silhouette)
    Try(scene, "SetLightDirection", 0.6, -0.5, -0.4)
    Try(scene, "SetLightAmbientColor", 0.45, 0.45, 0.45)
    Try(scene, "SetLightDiffuseColor", 0.95, 0.95, 0.95)

    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints()
    over:SetFrameLevel(scene:GetFrameLevel() + 5)
    topBar = over:CreateTexture(nil, "BORDER")
    topBar:SetColorTexture(0, 0, 0, 1)
    bottomBar = over:CreateTexture(nil, "BORDER")
    bottomBar:SetColorTexture(0, 0, 0, 1)
    flash = over:CreateTexture(nil, "ARTWORK", nil, 1)
    flash:SetTexture(WHITE)
    flash:SetAlpha(0)
    slash = over:CreateTexture(nil, "ARTWORK", nil, 2)
    slash:Hide()
    caption = over:CreateFontString(nil, "OVERLAY") -- over the glass (its shading would dim it), under the housing
    caption:SetTextColor(0.92, 0.91, 0.88)
    caption:SetWordWrap(false)
    glass = over:CreateTexture(nil, "ARTWORK", nil, 5)
    housing = over:CreateTexture(nil, "OVERLAY", nil, 6)
    housing:SetAllPoints()
    stamp = over:CreateTexture(nil, "OVERLAY", nil, 7)
    stamp:Hide()

    -- drag it where you want it (in a look at it), Ctrl-scroll to size it
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        DB().point = { point, x, y }
    end)
    ns.Scalable(f, "killcam", function(point, x, y) DB().point = { point, x, y } end)

    K.frame, K.actor, K.slash, K.stamp, K.caption, K.housing, K.glass = f, actor, slash, stamp, caption, housing, glass
end

-- Lay the window out in a look.
local function Dress(L)
    look = L
    f:SetSize(L.w, L.h)
    local sx, sy, sw, sh = L.screen[1], L.screen[2], L.screen[3], L.screen[4]
    local function OnScreen(region, grow)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", f, "TOPLEFT", sx - grow, -(sy - grow))
        region:SetSize(sw + 2 * grow, sh + 2 * grow)
    end
    OnScreen(back, 1)
    OnScreen(scene, 1)  -- a little under the housing all round: no gap at its edges
    OnScreen(flash, 0)
    local bar = math.floor(sh * 0.13)
    for i, b in ipairs({ topBar, bottomBar }) do
        b:ClearAllPoints()
        b:SetPoint(i == 1 and "TOPLEFT" or "BOTTOMLEFT", f, "TOPLEFT", sx - 1, i == 1 and -(sy - 1) or -(sy + sh + 1))
        b:SetSize(sw + 2, bar + 1)
    end
    caption:SetFont("Fonts\\FRIZQT__.TTF", L.font, "")
    caption:ClearAllPoints()
    caption:SetPoint("CENTER", bottomBar, "CENTER", 0, 0)
    caption:SetWidth(sw - L.captionInset) -- clear of the screen's rounded corners
    if L.glass then
        OnScreen(glass, 0)
        glass:SetTexture(TEX .. L.glass)
        glass:SetTexCoord(unpack(L.glassCoords))
        glass:Show()
    else
        glass:Hide()
    end
    housing:SetTexture(TEX .. L.housing)
    housing:SetTexCoord(unpack(L.housingCoords))
    local cx, cy = sx + sw / 2, sy + sh / 2
    slash:SetTexture(TEX .. L.slash)
    slash:ClearAllPoints()
    slash:SetPoint("LEFT", f, "TOPLEFT", cx - L.slashSize[1] / 2 + L.slashAt[1], -cy + L.slashAt[2])
    slash:SetHeight(L.slashSize[2])
    stamp:SetTexture(TEX .. L.stamp)
    stamp:ClearAllPoints()
    stamp:SetPoint("CENTER", f, "TOPLEFT", cx + L.stampAt[1], -cy + L.stampAt[2])
    if stamp.SetRotation then stamp:SetRotation(L.tilt) end
end

-- The camera on the face: in front of the model, at head height, near enough to fill the screen.
local function FrameFace(push)
    local tall = 2
    if actor and actor.GetActiveBoundingBox then
        local ok, b, t, c, _, _, top = pcall(actor.GetActiveBoundingBox, actor)
        if ok then
            if type(b) == "number" and type(top) == "number" then tall = top - c
            elseif type(b) == "table" and type(t) == "table" and b.z and t.z then tall = t.z - b.z end
        end
    end
    if not (tall and tall > 0.2) then tall = 2 end
    local head = tall * 0.86
    local dist = tall * 0.7 * (push or 1)
    Try(scene, "SetCameraPosition", -dist, 0, head)
    Try(scene, "SetCameraOrientationByYawPitchRoll", 0, 0, 0)
end

local function Sound(file)
    if file and not show.quiet then ns.PlayEffect(file, DB().volume, "SFX") end
end

-- Your own PvP kill sound plays when a player dies; the kill-cam keeps quiet under it.
local function UnderKillSound(unit)
    local pvp = ns.db.pvpSounds
    local killSound = pvp and pvp.enabled and pvp.honor and pvp.honor ~= "" and ns.ModuleWanted("PvPSounds")
    return killSound and Known(UnitIsPlayer(unit)) == true or false
end

local function Start(unit, hold, what)
    if not f then Build() end
    Dress(Mine() and LOOKS.own or LOOKS.rendered)
    local name = Known(UnitName(unit))
    if name == "" then name = nil end
    if look.nameOnly and name then what = nil end -- on the viewer's small screen: just the name
    caption:SetText(what and name and (what .. "  ·  " .. name) or what or name or "")
    if actor then
        Try(actor, "SetModelByUnit", unit, false, true, true)
        Try(actor, "SetDesaturation", 1)
        Try(actor, "SetPosition", 0, 0, 0)
        Try(actor, "SetYaw", math.pi)
        Try(actor, "SetAnimation", 0)
        Try(actor, "Show")
    end
    show = { start = GetTime(), hold = hold or HOLD, quiet = UnderKillSound(unit) }
    FrameFace(1.08)
    flash:SetAlpha(0)
    slash:Hide()
    stamp:Hide()
    caption:SetAlpha(0)
    f:EnableMouse(false) -- a real kill never catches your clicks (a look at it turns this back on)
    f:SetAlpha(0)
    f:Show()
end
K.Start = Start

local function Finish()
    show = nil
    f:Hide()
    f:EnableMouse(false)
    if actor then Try(actor, "ClearModel") end
end

local function Animate()
    if not show then return end
    local t = GetTime() - show.start
    local hold = show.hold
    -- in, and out again
    if t >= hold + FADE then return Finish() end
    f:SetAlpha(t < 0.12 and t / 0.12 or (t > hold and 1 - (t - hold) / FADE) or 1)
    -- a slow push in on the face
    FrameFace(1 + 0.08 * math.max(0, 1 - t / 0.9))
    -- the flash
    flash:SetAlpha(t > 0.06 and math.max(0, 0.7 * (1 - (t - 0.06) / 0.18)) or 0)
    -- the slash, drawn left to right
    local k = math.min(1, math.max(0, (t - SLASH_AT) / 0.12))
    slash:SetShown(k > 0)
    if k > 0 then
        if not show.slashed then show.slashed = true; Sound(look.slashSound) end
        slash:SetWidth(look.slashSize[1] * k)
        slash:SetTexCoord(0, k, 0, 1)
    end
    -- it falls
    if t >= FALL_AT and not show.fell then
        show.fell = true
        if actor then Try(actor, "SetAnimation", 1) end
    end
    caption:SetAlpha(math.min(1, math.max(0, (t - 0.35) / 0.2)))
    -- the stamp slams down
    local s = math.min(1, math.max(0, (t - STAMP_AT) / 0.12))
    stamp:SetShown(t >= STAMP_AT)
    if t >= STAMP_AT then
        local grow = 1.8 - 0.8 * s
        stamp:SetSize(look.stampSize[1] * grow, look.stampSize[2] * grow)
        stamp:SetAlpha(0.95 * s)
        if s >= 1 and not show.stamped then show.stamped = true; Sound(look.stampSound) end
    end
end

-- === WHICH KILLS ==============================================================

local finisherAt, finisherName, secretCastAt, lastCombo, lastShownGUID

ns.On("UNIT_SPELLCAST_SUCCEEDED", function(_, unit, _, spellID)
    if unit ~= "player" then return end
    if ns.IsSecret(spellID) then secretCastAt = GetTime() return end
    if EVISCERATE[spellID] then finisherAt, finisherName = GetTime(), "Eviscerate" end
end)

ns.On("UNIT_POWER_UPDATE", function(_, unit, kind)
    if unit ~= "player" or kind ~= "COMBO_POINTS" then return end
    local cp = Known(UnitPower("player", Enum.PowerType.ComboPoints))
    if type(cp) ~= "number" then return end
    local now = GetTime()
    -- spent (not lost with a dying target) right after a spell the game kept hidden: a finisher
    if lastCombo and lastCombo > 0 and cp == 0 and secretCastAt and now - secretCastAt < 0.3
        and Known(UnitIsDead("target")) == false and not (finisherAt and now - finisherAt < 0.3) then
        finisherAt, finisherName = now, nil
    end
    lastCombo = cp
end)

local function CheckKill()
    if not (finisherAt and DB().enabled) then return end
    local now = GetTime()
    if now - finisherAt > WINDOW then finisherAt = nil return end
    if not UnitExists("target") or Known(UnitIsDead("target")) ~= true then return end
    local guid = Known(UnitGUID("target"))
    if guid and guid == lastShownGUID then return end
    lastShownGUID = guid
    local what = finisherName
    finisherAt, finisherName = nil, nil
    Start("target", HOLD, what)
end

ns.On("UNIT_HEALTH", function(_, unit) if unit == "target" then CheckKill() end end)
ns.On("UNIT_FLAGS", function(_, unit) if unit == "target" then CheckKill() end end)

local driver = CreateFrame("Frame", nil, UIParent)
driver:SetScript("OnUpdate", function()
    if finisherAt then CheckKill() end
    if show then Animate() end
end)

ns.Command("killcam", function(rest)
    if (rest or ""):lower() == "reset" then
        DB().point = nil
        if f then Place() end
        ns.Print("Kill-cam back in its place.")
        return
    end
    local unit = UnitExists("target") and "target" or "player"
    Start(unit, PREVIEW_HOLD, "Eviscerate")
    f:EnableMouse(true)
    ns.Print("Kill-cam: drag it where you want it; Ctrl-scroll on it to size it. /stealthui killcam reset puts it back.")
end, "kill-cam: a look at it (drag it to move it; reset puts it back)", 58)

end)
