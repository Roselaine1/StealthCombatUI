-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- Notices whether you're on the controller or the keyboard and mouse, and swaps the whole screen to match.
-- Any pad button or a real push of a stick wakes HomePoint. Two quick key presses or clicks put it to sleep:
-- one alone could be a bump, and typing in chat never counts.
local _, ns = ...
local listeners = {}
function ns.OnSwap(fn) listeners[#listeners + 1] = fn end        -- fn(true) when HomePoint comes up, fn(false) when it steps aside
local function tell() for _, fn in ipairs(listeners) do fn(ns.Up()) end end
ns.TellSwap = tell

local want                  -- where we're headed; a swap asked for in a fight waits, and the last wish wins
local function go(up)
    if not ns.live and not ns.asleep then return end       -- never turned on
    want = up
    if want == not ns.asleep then return end
    ns.Safe("swap", function()
        if want == not ns.asleep then return end
        if want then ns.Wake() else ns.Sleep() end
    end)
end

local lastPad = -10
local function pressed()
    local ok, s = pcall(C_GamePad.GetDeviceMappedState)
    if not ok or not s then return false end
    for _, down in pairs(s.buttons or {}) do if down then return true end end
    for _, k in pairs(s.sticks or {}) do if (k.len or 0) > .5 then return true end end       -- past any drift
    return false
end
local function pad()
    lastPad = GetTime()
    go(true)
end
local presses = {}
local function other()
    local now = GetTime()
    if not ns.db.auto or ns.asleep or now - lastPad < 1.5 then return end     -- the pad's own pointer clicks like a mouse
    if ns.mode == "chat" or (GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()) then return end
    if presses[1] and now - presses[1] < 1.5 then
        presses[1] = nil
        return go(false)
    end
    presses[1] = now
end

local QUIET = { ENTER = true, NUMPADENTER = true, SLASH = true, ["/"] = true, ESCAPE = true, PRINTSCREEN = true, TAB = true,
    LALT = true, RALT = true, LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LMETA = true, RMETA = true, UNKNOWN = true }
local ear = CreateFrame("Frame", "HomePointEar", UIParent)
ns.On("PLAYER_LOGIN", function()
    ns.Safe("ear", function()
        ear:EnableKeyboard(true)
        ear:SetPropagateKeyboardInput(true)          -- it only listens; every key still does its job
        ear:SetScript("OnKeyDown", function(_, key)
            if not QUIET[key] and not key:find("^PAD") then other() end
        end)
    end)
end)
ns.On("GLOBAL_MOUSE_DOWN", other)

local since = 0
ear:SetScript("OnUpdate", function(_, dt)
    since = since + dt
    if since < .08 then return end
    since = 0
    if ns.db and ns.db.on and ns.db.auto and C_GamePad and C_GamePad.GetDeviceMappedState and pressed() then pad() end
end)
function ns.SetAuto() if not ns.db.auto then go(true) end end        -- switched off: HomePoint stays up
end)
