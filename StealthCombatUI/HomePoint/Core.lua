-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- HomePoint: saved settings, events, sounds and small helpers.
local ADDON, ns = ...
_G.HomePoint = ns
function ns.Up() return ns.db ~= nil and ns.db.on and not ns.asleep end      -- on, and not stepped aside for the keyboard
ns.PATH = ns.PATH or "Interface\\AddOns\\" .. ADDON .. "\\"        -- StealthCombatUI sets its own when it carries HomePoint
ns.SETS, ns.SLOTS = 10, 10

-- Shared by every character
ns.defaults = { volume = 3, buzz = true, saved = {} }
-- Kept per character, so each one can have its own screen. A new character starts from the last finished setup.
ns.look = {
    on = false, welcomed = false, setup = false,
    theme = 1, scale = 1,
    glass = 9, stripes = true,          -- how solid the windows are out of 10, and the fine lines across them
    red = 3, green = 6, blue = 9,       -- the mix-your-own color, each out of 15
    palette = 1,          -- 1 full, 2 small, 3 hidden
    start = 1,            -- slot the palette cursor starts on
    tap = false,          -- tapping a trigger keeps the palette open
    pins = false,         -- Square / Triangle / L1 fire slots 1-3 while a palette is held
    swap = false,         -- Japanese layout: Circle confirms, Cross cancels
    autoset = true,       -- stance, form and stealth change the macro set
    pull = 10, autolock = false,        -- lock-on: camera strength out of 10, and locking by itself in fights
    hideFrames = true, hideBars = true, npc = true,
    chatW = 520, chatL = 8,        -- chat log width and lines
    glyphs = true,                      -- button pictures in the help text, instead of their names
    icons = true,                       -- pictures under the names on the macro bar
    scenes = 1,                         -- quest scenes: 1 full for longer stories, 2 always full, 3 short, 4 off
    auto = true,                        -- swap with the keyboard and mouse by itself
    sceneMove = true, sceneAuto = true, -- camera movement, and lines that go on by themselves
    scenePlace = true,                  -- close-ups stand in the real place, not on a plain color
    ranges = true,                      -- green and red range colors on macros, spell lists and the party picker
    pos = {}, size = {}, off = {},              -- per window: where, how big, and which are switched off
}

local function fill(t, d)
    for k, v in pairs(d) do
        if t[k] == nil then
            if type(v) == "table" then t[k] = {} else t[k] = v end
        end
    end
    return t
end

local frame = CreateFrame("Frame")
local handlers = {}
function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        pcall(frame.RegisterEvent, frame, event)   -- a renamed event must not stop the addon loading
    end
    table.insert(handlers[event], fn)
end
frame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(handlers[event] or {}) do fn(...) end
end)

-- Secure frames can't be changed in a fight, so that work waits here until it ends.
local waiting, order = {}, {}
function ns.Safe(key, fn)
    if InCombatLockdown() then
        if not waiting[key] then table.insert(order, key) end
        waiting[key] = fn
        return false
    end
    fn()
    return true
end
ns.On("PLAYER_REGEN_ENABLED", function()
    local list, jobs = order, waiting
    order, waiting = {}, {}
    for _, key in ipairs(list) do jobs[key]() end
end)

function ns.Say(text) print("|cffd9b36cHomePoint|r " .. text) end

-- Sounds ship at four loudness levels, because WoW can't set a volume per sound.
local last = {}
function ns.Sound(name)
    local v = ns.db and ns.db.volume or 0
    if v < 1 then return end
    local now = GetTime()
    if last[name] and now - last[name] < 0.03 then return end
    last[name] = now
    pcall(PlaySoundFile, ns.PATH .. "Sounds\\" .. name .. v .. ".ogg", "Master")
end
function ns.Buzz(strength)
    if not (ns.db and ns.db.buzz and C_GamePad and C_GamePad.SetVibration) then return end
    pcall(C_GamePad.SetVibration, "Low", strength or 0.3)
    C_Timer.After(0.08, function() pcall(C_GamePad.StopVibration) end)
end

local shared
function ns.Load(all, char)          -- the settings every character shares, and this character's own
    shared = fill(all, ns.defaults)
    if shared.layout ~= 5 then        -- earlier versions kept one look for everybody, in other units
        for k in pairs(ns.look) do shared[k] = nil end
        shared.layout = 5
    end
    if not char.look then char.look = { off = { map = true, gear = true } } end
    if char.look.ranges == nil and char.look.off then char.look.off.gear = true end     -- new in 0.7, starts hidden
    fill(char.look, ns.look)
    ns.char = char
    ns.db = setmetatable({}, {
        __index = function(_, k) if ns.look[k] ~= nil then return char.look[k] end return shared[k] end,
        __newindex = function(_, k, v) if ns.look[k] ~= nil then char.look[k] = v else shared[k] = v end end,
    })
end
ns.On("ADDON_LOADED", function(name)
    if name ~= ADDON or ns.carried then return end         -- carried: StealthCombatUI loads the settings itself
    HomePointDB, HomePointCharDB = HomePointDB or {}, HomePointCharDB or {}
    ns.Load(HomePointDB, HomePointCharDB)
end)

local function copy(t)
    if type(t) ~= "table" then return t end
    local n = {}
    for k, v in pairs(t) do n[k] = copy(v) end
    return n
end
function ns.RememberSetup() shared.lastLook = copy(ns.char.look) end
function ns.HasSetup() return shared.lastLook ~= nil end
function ns.UseLastSetup()
    for k, v in pairs(copy(shared.lastLook)) do ns.char.look[k] = v end
end
end)
