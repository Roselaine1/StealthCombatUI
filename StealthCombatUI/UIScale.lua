-- StealthCombatUI — UI scale
-- Lets you shrink the whole interface below the game's 64% minimum (handy on 4K screens),
-- and keeps your choice: the game re-applies its own scale on every login, reload and
-- resolution change, so this puts yours back each time.
--
-- The interface can't be rescaled during combat (part of it is protected), so if the game
-- resets it mid-fight, your scale comes back the moment combat ends.

local _, ns = ...
ns.Define("UIScale", function() -- runs only while this module is on (see Core.lua, MODULES)

local MIN_SCALE, MAX_SCALE = 0.30, 1.00
local applying = false
local pending = false

-- The sharpest scale for your screen: one interface pixel per screen pixel.
function ns.PixelPerfectScale()
    local _, height = GetPhysicalScreenSize()
    if not height or height <= 0 then return 0.64 end
    return math.max(MIN_SCALE, math.min(MAX_SCALE, 768 / height))
end

local function Wanted()
    local s = ns.db and ns.db.uiScale
    if not (s and s.enabled) then return nil end
    return math.max(MIN_SCALE, math.min(MAX_SCALE, s.value or 0.5))
end

local function Apply()
    local scale = Wanted()
    if not scale or applying then return end
    if InCombatLockdown() then pending = true return end
    if math.abs(UIParent:GetScale() - scale) < 0.0005 then return end
    applying = true
    UIParent:SetScale(scale)
    applying = false
    pending = false
end
ns.ApplyUIScale = Apply

-- Put the game's own scale back when you turn this off.
local function Restore()
    if InCombatLockdown() then return end
    local useScale = ns.GetSetting("useUiScale") == "1"
    local gameScale = tonumber(ns.GetSetting("uiScale")) or 1
    applying = true
    UIParent:SetScale(useScale and gameScale or 1)
    applying = false
end

-- Whenever the game sets its own scale, set ours again right after.
hooksecurefunc(UIParent, "SetScale", function()
    if applying or not Wanted() then return end
    C_Timer.After(0, Apply)
end)

ns.On("PLAYER_ENTERING_WORLD", function()
    Apply()
    C_Timer.After(1, Apply) -- the game sometimes rescales a moment after loading
end)
for _, ev in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
    ns.On(ev, function() C_Timer.After(0, Apply) end)
end
ns.On("PLAYER_REGEN_ENABLED", function() if pending then Apply() end end)
ns.OnLoad(function() Apply() end)

function ns.SetUIScale(value, enabled)
    local s = ns.db.uiScale
    if value then s.value = math.max(MIN_SCALE, math.min(MAX_SCALE, value)) end
    if enabled ~= nil then s.enabled = enabled end
    if s.enabled then Apply() else Restore() end
end

ns.Command("scale", function(rest)
    local arg = string.lower(rest or "")
    local s = ns.db.uiScale
    if arg == "off" then
        ns.SetUIScale(nil, false)
        ns.Print("Custom UI scale off; the game's own scale is back.")
    elseif arg == "pixel" then
        ns.SetUIScale(ns.PixelPerfectScale(), true)
        ns.Print(("UI scale set to %d%% (pixel perfect for your screen)."):format(math.floor(s.value * 100 + 0.5)))
    else
        local n = tonumber((arg:gsub("%%", "")))
        if n then
            if n > 1 then n = n / 100 end -- accept 45 or 0.45
            ns.SetUIScale(n, true)
            ns.Print(("UI scale set to %d%%."):format(math.floor(s.value * 100 + 0.5)))
        else
            ns.Print(("UI scale: %s, %d%%. Pixel perfect for your screen: %d%%."):format(
                ns.OnOff(s.enabled), math.floor((s.value or 0.5) * 100 + 0.5), math.floor(ns.PixelPerfectScale() * 100 + 0.5)))
            print("  |cffffd100/stealthui scale 45|r — set 45% (30–100)")
            print("  |cffffd100/stealthui scale pixel|r — sharpest size for your screen")
            print("  |cffffd100/stealthui scale off|r — back to the game's own scale")
        end
    end
end, "<30-100>||pixel||off — UI scale below the game's 64% limit", 5)

-- Sizes of the addon's own windows, one by one (see ns.Scalable in Core.lua).
ns.Command("size", function(rest)
    local key, value = string.match(string.lower(rest or ""), "^(%S+)%s*(%S*)")
    local n = tonumber(((value or ""):gsub("%%", "")))
    if key and ns.SEGMENT_LABELS[key] and n then
        if n > 3 then n = n / 100 end
        local v = ns.SetSegmentScale(key, n)
        ns.Print(("%s: %d%%."):format(ns.SEGMENT_LABELS[key], math.floor(v * 100 + 0.5)))
        return
    end
    ns.Print("Window sizes (hold Ctrl and scroll over a window to change it):")
    for _, k in ipairs(ns.SEGMENT_ORDER) do
        if (k ~= "lockpick" and k ~= "ledger") or ns.IsClass("ROGUE") then
            print(("  |cffffd100%s|r %s — %d%%"):format(k, ns.SEGMENT_LABELS[k], math.floor(ns.SegmentScale(k) * 100 + 0.5)))
        end
    end
    print("  |cffffd100/stealthui size kit 130|r — set one (50–200)")
end, "<window> <50-200> — resize one of the addon's windows", 5)
end)
