-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- Lock-on (L3): the camera holds the enemy and your character faces it, so the left stick circles.
-- This leans on WoW's experimental "target focus" camera, which Blizzard could change or remove.
local _, ns = ...

local function wanted()
    local pull = ns.db.pull / 10
    return {
        test_cameraTargetFocusEnemyEnable = "1",
        test_cameraTargetFocusEnemyStrengthYaw = tostring(pull),
        test_cameraTargetFocusEnemyStrengthPitch = tostring(pull * .5),
        CameraKeepCharacterCentered = "0",       -- these two comfort settings cancel the focus camera
        CameraReduceUnexpectedMovement = "0",
        GamePadTurnWithCamera = "2",             -- always face where the camera faces
        GamePadFaceMovementMaxAngle = "0",       -- sidestep instead of turning away
        GamePadFaceMovementMaxAngleCombat = "0",
    }
end

local function set(name, value) return pcall(C_CVar.SetCVar, name, value) end

-- WoW warns whenever an addon uses an experimental camera setting. Pressing L3 is the yes, so only a warning
-- that arrives right after our own change is closed. Any other addon's warning still shows.
local ours = 0
if StaticPopup_Show and StaticPopup_Hide then
    hooksecurefunc("StaticPopup_Show", function(which)
        if which == "EXPERIMENTAL_CVAR_WARNING" and GetTime() - ours < 1 then StaticPopup_Hide(which) end
    end)
end

function ns.QuietCamera() ours = GetTime() end       -- the quest scenes use the same kind of setting

local function lockable()
    return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")
end

function ns.Unlock(quiet)
    -- The old values live in the saved settings, so a crash or reload in mid-lock still puts them back.
    if ns.db.lockSaved then
        ours = GetTime()
        for name, was in pairs(ns.db.lockSaved) do set(name, was) end
        ns.db.lockSaved = nil
    end
    if ns.locked then
        ns.locked = nil
        ns.MarkLock()
        if not quiet then ns.Sound("close") end
    end
end

function ns.LockOn()
    if not lockable() then return ns.Sound("deny") end
    local ok, now = pcall(C_CVar.GetCVar, "test_cameraTargetFocusEnemyEnable")
    if not ok or now == nil then
        ns.Sound("deny")
        return ns.Say("This version of the game doesn't have the camera setting lock-on needs.")
    end
    local saved = {}
    for name in pairs(wanted()) do
        local fine, was = pcall(C_CVar.GetCVar, name)
        if fine and was ~= nil then saved[name] = was end
    end
    ns.db.lockSaved = saved
    ours = GetTime()
    for name, value in pairs(wanted()) do if saved[name] ~= nil then set(name, value) end end
    ns.locked = true
    ns.MarkLock()
    ns.Sound("ok")
    ns.Buzz(.3)
end

function ns.LockStrength()
    if not ns.locked then return end
    ours = GetTime()
    for name, value in pairs(wanted()) do if name:find("Strength") then set(name, value) end end
end

function ns.header:Lock() if ns.locked then ns.Unlock() else ns.LockOn() end end

-- Switching to another enemy keeps the lock. Losing the target, or killing it, lets go.
local function check() if ns.locked and not lockable() then ns.Unlock() end end
ns.On("PLAYER_TARGET_CHANGED", check)
ns.On("UNIT_FLAGS", function(u) if u == "target" then check() end end)
ns.On("UNIT_HEALTH", function(u) if u == "target" then check() end end)
ns.On("PLAYER_REGEN_DISABLED", function()
    if ns.live and ns.db.autolock and not ns.locked and lockable() then ns.LockOn() end
end)
ns.On("PLAYER_LOGIN", function() ns.Unlock(true) end)
ns.On("PLAYER_LOGOUT", function() ns.Unlock(true) end)
end)
