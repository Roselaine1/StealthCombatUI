-- StealthCombatUI — Kill-cam
-- When your Eviscerate is the killing blow, the target's last look plays in a small window: its
-- own face as the game's 3D model, drained gray, between letterbox bars; a flash, a red slash,
-- it falls, and a CASE CLOSED stamp lands; then the window fades. Rose's own sting plays with it
-- (Sounds/killcam_sting.ogg, in her GitHub Desktop copy only; without it, silent), at "Kill-cam volume". It never takes clicks in a fight.
--
-- Which kills: your Eviscerate going off, and the target dead within WINDOW seconds. When the
-- game keeps the spell hidden mid-fight, combo points spent while the target still lives tell
-- it was a finisher (they also vanish when a target dies, which doesn't count).
--
-- The art (frame, slash, stamp) is rendered in code by tools/art/render_assets.py.
-- /stealthui killcam: a look at it, to see it and drag it
-- where you want it; Ctrl-scroll on it sizes it.

local _, ns = ...
ns.Define("KillCam", function() -- runs only while this module is on (see Core.lua, MODULES)

local K = {}
ns.KillCam = K

local EVISCERATE = { [2098] = true, [6760] = true, [6761] = true, [6762] = true, [8623] = true,
    [8624] = true, [11299] = true, [11300] = true, [31016] = true, [26865] = true }
local WINDOW = 0.6        -- seconds: the target dead this soon after the finisher is its kill
local KW, KH, BEZ = 256, 168, 10
local HOLD, FADE = 2.6, 0.5
local PREVIEW_HOLD = 7
local TEX = "Interface\\AddOns\\StealthCombatUI\\Textures\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"

local function DB() return ns.db.killcam end

-- a value the game didn't hide, or nil (secret values can be shown but not tested)
local function Known(v) if ns.IsSecret(v) then return nil end return v end

local function Try(obj, method, ...)
    local fn = obj and obj[method]
    if fn then return pcall(fn, obj, ...) end
end

-- === THE WINDOW ===============================================================

local f, scene, actor, slash, stamp, flash, caption
local SLASH_W, SLASH_H = 196, 49
local STAMP_W, STAMP_H = 112, 56
local show -- { start, hold, unit, fell, framed }

local function Place()
    f:ClearAllPoints()
    local p = DB().point
    if p then f:SetPoint(p[1], UIParent, p[1], p[2], p[3]) else f:SetPoint("CENTER", UIParent, "CENTER", 360, -150) end
end

local function Build()
    f = CreateFrame("Frame", "SCUI_KillCam", UIParent)
    f:SetSize(KW, KH)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(false)
    f:Hide()
    Place()
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetPoint("TOPLEFT", BEZ, -BEZ)
    back:SetPoint("BOTTOMRIGHT", -BEZ, BEZ)
    back:SetColorTexture(0.07, 0.07, 0.075, 1)

    scene = CreateFrame("ModelScene", nil, f)
    scene:SetPoint("TOPLEFT", BEZ, -BEZ)
    scene:SetPoint("BOTTOMRIGHT", -BEZ, BEZ)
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
    local innerH = KH - 2 * BEZ
    local function Bar(point)
        local b = over:CreateTexture(nil, "BORDER")
        b:SetColorTexture(0, 0, 0, 1)
        b:SetPoint(point .. "LEFT", f, point .. "LEFT", BEZ, point == "TOP" and -BEZ or BEZ)
        b:SetPoint(point .. "RIGHT", f, point .. "RIGHT", -BEZ, point == "TOP" and -BEZ or BEZ)
        b:SetHeight(math.floor(innerH * 0.14))
        return b
    end
    Bar("TOP")
    local bottom = Bar("BOTTOM")
    flash = over:CreateTexture(nil, "ARTWORK", nil, 1)
    flash:SetTexture(WHITE)
    flash:SetPoint("TOPLEFT", BEZ, -BEZ)
    flash:SetPoint("BOTTOMRIGHT", -BEZ, BEZ)
    flash:SetAlpha(0)
    slash = over:CreateTexture(nil, "ARTWORK", nil, 2)
    slash:SetTexture(TEX .. "killcam_slash")
    slash:SetPoint("LEFT", f, "CENTER", -SLASH_W / 2, 14)
    slash:SetHeight(SLASH_H)
    slash:Hide()
    stamp = over:CreateTexture(nil, "ARTWORK", nil, 3)
    stamp:SetTexture(TEX .. "killcam_stamp")
    stamp:SetPoint("CENTER", f, "CENTER", 52, -22)
    if stamp.SetRotation then stamp:SetRotation(0.16) end
    stamp:Hide()
    caption = over:CreateFontString(nil, "OVERLAY")
    caption:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
    caption:SetTextColor(0.92, 0.91, 0.88)
    caption:SetPoint("CENTER", bottom, "CENTER", 0, 0)
    local bezel = over:CreateTexture(nil, "OVERLAY", nil, 7)
    bezel:SetTexture(TEX .. "killcam_frame")
    bezel:SetTexCoord(0, 1, 0, KH * 2 / 512)
    bezel:SetAllPoints()

    -- drag it where you want it (in a look at it), Ctrl-scroll to size it
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        DB().point = { point, x, y }
    end)
    ns.Scalable(f, "killcam", function(point, x, y) DB().point = { point, x, y } end)

    K.frame, K.actor, K.slash, K.stamp, K.caption = f, actor, slash, stamp, caption
end

-- The camera on the face: in front of the model, at head height, near enough to fill the window.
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

local function Start(unit, hold, what)
    if not f then Build() end
    local name = Known(UnitName(unit))
    if name == "" then name = nil end
    caption:SetText(what and name and (what .. "   ·   " .. name) or what or name or "")
    if actor then
        Try(actor, "SetModelByUnit", unit, false, true, true)
        Try(actor, "SetDesaturation", 1)
        Try(actor, "SetPosition", 0, 0, 0)
        Try(actor, "SetYaw", math.pi)
        Try(actor, "SetAnimation", 0)
        Try(actor, "Show")
    end
    show = { start = GetTime(), hold = hold or HOLD, unit = unit, fell = false }
    FrameFace(1.08)
    flash:SetAlpha(0)
    slash:Hide()
    stamp:Hide()
    caption:SetAlpha(0)
    f:EnableMouse(false) -- a real kill never catches your clicks (a look at it turns this back on)
    f:SetAlpha(0)
    f:Show()
    ns.PlayEffect("killcam_sting.ogg", DB().volume, "SFX")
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
    local k = math.min(1, math.max(0, (t - 0.1) / 0.12))
    slash:SetShown(k > 0)
    if k > 0 then
        slash:SetWidth(SLASH_W * k)
        slash:SetTexCoord(0, k, 0, 1)
    end
    -- it falls
    if t >= 0.3 and not show.fell then
        show.fell = true
        if actor then Try(actor, "SetAnimation", 1) end
    end
    caption:SetAlpha(math.min(1, math.max(0, (t - 0.35) / 0.2)))
    -- the stamp slams down
    local s = math.min(1, math.max(0, (t - 0.55) / 0.12))
    stamp:SetShown(t >= 0.55)
    if t >= 0.55 then
        local grow = 1.8 - 0.8 * s
        stamp:SetSize(STAMP_W * grow, STAMP_H * grow)
        stamp:SetAlpha(0.95 * s)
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
