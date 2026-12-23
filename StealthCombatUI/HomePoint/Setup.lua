-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- The setup run for each new character, the window arranger, and Config.
local _, ns = ...

local function apply() ns.Place() ns.RefreshHUD() end
local function percent(n) return math.floor(n * 100 + .5) .. "%" end
local function wrap(v, d, lo, hi, step)       -- wraps round, so clicking with a mouse can reach every value
    v = math.floor((v + d * step) / step + .5) * step
    return v > hi + .001 and lo or v < lo - .001 and hi or v
end

-- Builds the rows of a settings page. Left and right, or a click, change a row.
local function page(title, tip)
    local items = {}
    local w = { title = title, items = items, tip = tip }
    function w.row(text, show, turn, note)
        local it = { text = text, tip = note, show = show }
        it.turn = function(d) turn(d) for _, x in ipairs(items) do if x.show then x.right = x.show() end end end
        it.go = function() it.turn(1) ns.DrawWin() end
        it.right = show()
        items[#items + 1] = it
    end
    function w.flag(text, key, note, after)
        w.row(text, function() return ns.db[key] and "On" or "Off" end, function() ns.db[key] = not ns.db[key] if after then after() end end, note)
    end
    function w.window(text, key, note)
        w.row(text, function() return ns.db.off[key] and "Hidden" or "Shown" end, function() ns.db.off[key] = not ns.db.off[key] or nil apply() end, note)
    end
    function w.range(text, key, lo, hi, step, fmt, note, after)
        w.row(text, function() return fmt(ns.db[key]) end, function(d) ns.db[key] = wrap(ns.db[key], d, lo, hi, step); (after or apply)() end, note)
    end
    function w.size(text, key, note)
        w.row(text, function() return percent(ns.Size(key)) end, function(d) ns.db.size[key] = wrap(ns.Size(key), d, .5, 2, .05) apply() end, note)
    end
    function w.wheel(text, key, names, note, after)
        w.row(text, function() return names[ns.db[key]] end, function(d) ns.db[key] = (ns.db[key] - 1 + d) % #names + 1 if after then after() end end, note)
    end
    function w.link(text, go, note) items[#items + 1] = { text = text, go = go, tip = note } end
    return w
end

---------------------------------------------------------------- pieces shared by setup and config
local function colors(w)
    w.wheel("Window color", "theme", ns.ThemeNames(), "Left and right try each one. The last is a color you mix yourself.", ns.Repaint)
    for _, c in ipairs({ { "red", "Red" }, { "green", "Green" }, { "blue", "Blue" } }) do
        w.range("    " .. c[2], c[1], 0, 15, 1, function(v) return v .. "" end, "Changing this switches to your own color.", function()
            ns.db.theme = #ns.themes
            ns.Repaint()
        end)
    end
    w.range("How solid", "glass", 2, 10, 1, function(v) return v * 10 .. "%" end, "Lower lets more of the world show through.", ns.Repaint)
    w.flag("Fine stripes", "stripes", "The thin lines across every window.", ns.Repaint)
end
local function sizes(w)
    w.range("Everything", "scale", .5, 2, .05, percent, "Every HomePoint window at once. It also follows WoW's own UI Scale setting.")
    w.row("Menus and lists", function() return percent(ns.Size("menu")) end, function(d)
        local z = wrap(ns.Size("menu"), d, .5, 2, .05)
        for _, k in ipairs({ "menu", "menulist", "main", "mainlist", "list" }) do ns.db.size[k] = z end
        apply()
    end, "Command menus, spell lists, shops and these settings.")
    w.size("Macro palette and help bar", "palette", "The strip along the top.")
    local bar = w.items[#w.items]
    local turn = bar.turn
    bar.turn = function(d) turn(d) ns.db.size.help = ns.db.size.palette apply() end
end
local function chatlog(w)
    w.window("Chat log", "log", "Shown restyles the chat window. Hiding it again leaves Blizzard's, after the next reload.")
    w.range("Width", "chatW", 280, 1200, 40, function(v) return v .. "" end, "How far across the screen it reaches.")
    w.range("Lines", "chatL", 3, 20, 1, function(v) return v .. "" end, "How tall it is.")
    w.size("Text and window size", "log", "Makes the letters and the window bigger or smaller together.")
end

-- Corner presets for the minimap. Anywhere else can be reached with Arrange windows.
local SPOTS = {
    { "Top right", { "TOPRIGHT", "TOPRIGHT", -8, -50 } },
    { "Top left", { "TOPLEFT", "TOPLEFT", 8, -140 } },
    { "Bottom right", { "BOTTOMRIGHT", "BOTTOMRIGHT", -235, 12 } },
    { "Bottom middle", { "BOTTOM", "BOTTOM", 0, 8 } },
}
local function spotNow()
    if ns.db.off.map then return 0 end
    local p = ns.db.pos.map
    if not p then return 1 end
    for i, s in ipairs(SPOTS) do if s[2][1] == p[1] and s[2][3] == p[3] and s[2][4] == p[4] then return i end end
    return -1
end
local function minimap(w)
    w.row("Minimap", function()
        local i = spotNow()
        return i == 0 and "Hidden" or i == -1 and "Your own spot" or SPOTS[i][1]
    end, function(d)
        local i = (math.max(0, spotNow()) + d) % (#SPOTS + 1)
        ns.db.off.map = i == 0 or nil
        if i > 0 then ns.db.pos.map = { unpack(SPOTS[i][2]) } end
        apply()
    end, "Left and right try each place. Hidden also hides tracking and mail icons.")
    w.size("Minimap size", "map")
    w.window("Compass and clock", "compass", "Direction, time and place name, above the chat log.")
end
local function pieces(w)
    w.window("Party list", "party", "Bottom right.")
    w.window("Your HP and energy", "vitals", "Top left.")
    w.window("Target", "target", "On top of the party list.")
    w.window("Buffs and debuffs", "status", "Icons at the top left, in place of Blizzard's.")
    w.window("Cast gauge", "cast", "Under your HP, in place of Blizzard's cast bar.")
    w.flag("Put away Blizzard's unit frames", "hideFrames", "Player, target and party frames.", ns.RefreshHUD)
    w.flag("Put away Blizzard's action bars", "hideBars", "Bars and the small menu buttons.", ns.RefreshHUD)
end

local function scenes(w)
    w.wheel("Quest scenes", "scenes", { "Full for stories", "Always full", "Always short", "Off" }, "Full cuts between angles and close-ups. Short is one gentle shot and the key lines.")
    w.flag("Camera movement", "sceneMove", "Turn this off if it makes you queasy. The bars and close-ups stay.")
    w.flag("Real place behind close-ups", "scenePlace", "The town or forest you're in. Off gives a plain color.")
    w.flag("Lines go on by themselves", "sceneAuto", "Off waits for Cross after every line.")
end
local function helpers(w)
    w.window("Distance to target", "distance", "Yards away, who it's fighting, and whether melee, ranged and spells reach.")
    w.flag("Pictures on the macro bar", "icons", "The ability's icon under its name. Your buffs sit a little lower to make room.", apply)
    w.flag("Range colors", "ranges", "Green reaches and red doesn't, on macros, spell lists and the party picker.")
    w.window("Recast timers", "recast", "Abilities you're waiting on.")
    w.window("Bag space and supplies", "bags", "Also counts every item you've put on a macro.")
    w.window("XP bar", "xp", "A thin line under the chat log. It goes away at the highest level.")
    w.window("Equipment grid", "gear", "Icons of what you're wearing.")
end

---------------------------------------------------------------- arranger: move, resize, show and hide each window
local spot, sizing = 1, false
function ns.ShowArrange(done)
    local w = { title = "Arrange" }
    local function shown(r) if r.frame then return r.frame:IsShown() end end
    local was = {}
    for _, r in ipairs(ns.roots) do was[r.key] = shown(r) end
    local function reveal()
        for i, r in ipairs(ns.roots) do
            local f = r.frame
            if f and r.key ~= "help" then
                local here = i == spot
                if r.key ~= "map" then f:SetShown(here or (was[r.key] and not ns.db.off[r.key])) end
                f:SetAlpha(here and (ns.db.off[r.key] and .5 or 1) or .35)
            end
        end
    end
    function w.draw()
        local r = ns.roots[spot]
        ns.BarTitle(r.label .. (ns.db.off[r.key] and "  (hidden)" or ""))
        local how = sizing and (r.stretch and "SIZING:  left and right set the width,  up and down the lines." or "SIZING:  up is bigger,  down is smaller.  Now " .. percent(ns.Size(r.key)) .. ".")
            or "MOVING:  use the D-pad."
        ns.bar.text:SetText(ns.Keys(how .. "   Cross: " .. (sizing and "move" or "size") .. "   L1 R1: next window   Square: reset"
            .. (r.fixed and "" or "   Triangle: show or hide") .. "   Circle: done"))
        reveal()
    end
    local STEP = { LEFT = { -1, 0 }, RIGHT = { 1, 0 }, UP = { 0, 1 }, DOWN = { 0, -1 } }
    function w.key(_, key)
        local r, db = ns.roots[spot], ns.db
        local s = STEP[key]
        if key == "NO" then return false
        elseif key == "L1" or key == "R1" then
            repeat spot = (spot - 1 + (key == "R1" and 1 or -1)) % #ns.roots + 1 until ns.roots[spot].key ~= "help"
        elseif key == "OK" then sizing = not sizing
        elseif key == "WIN" then if not r.fixed then db.off[r.key] = not db.off[r.key] or nil end
        elseif key == "MENU" then
            db.pos[r.key], db.size[r.key] = nil, nil
            if r.stretch then db.chatW, db.chatL = ns.look.chatW, ns.look.chatL end
        elseif s and sizing and r.stretch then
            db.chatW = math.max(280, math.min(1200, db.chatW + s[1] * 40))
            db.chatL = math.max(3, math.min(20, db.chatL + s[2]))
        elseif s and sizing then
            db.size[r.key] = math.max(.5, math.min(2, ns.Size(r.key) + (s[1] + s[2]) * .05))
        elseif s then
            local p = { unpack(ns.Spot(r)) }
            p[3], p[4] = p[3] + s[1] * 12, p[4] + s[2] * 12
            db.pos[r.key] = p
        else return true end
        ns.Sound("tick")
        ns.RefreshHUD()
        ns.Place()
        ns.DrawWin()
        return true
    end
    function w.hide()
        for _, r in ipairs(ns.roots) do
            if r.frame then
                r.frame:SetAlpha(1)
                if r.fixed then r.frame:Hide() end
            end
        end
        ns.RefreshHUD()
    end
    w.back = done
    if ns.roots[spot].key == "help" then spot = 2 end
    sizing = false
    ns.OpenWin(w)
end

---------------------------------------------------------------- setup run
local SWAP = "Touch the pad and HomePoint comes up. Use the keyboard or mouse and it steps aside. In a fight it waits."
local at = 1
local PAGES
local function show(i)
    at = i
    local w = page("Setup " .. i .. " of " .. #PAGES)
    PAGES[i](w)
    if i < #PAGES then
        w.link("Next", function() show(i + 1) end, i == 1 and "Move up to read more about a button.  Cross goes on." or "Left and right change a setting. You'll see it change on the screen.")
    else
        w.link("Finish", function()
            ns.db.setup = true
            ns.RememberSetup()
            ns.CloseWin()
            ns.Say("Setup saved for this character. Change anything later: Square, then Square again, then Config.")
        end, "Saves this for " .. (UnitName("player") or "this character") .. ".")
    end
    if i > 1 then w.link("Back", function() show(i - 1) end) end
    w.back = function() if i > 1 then show(i - 1) else ns.CloseWin() end end
    ns.OpenWin(w)
end
PAGES = {
    function(w)
        local function line(keys, text, tip) w.items[#w.items + 1] = { text = ns.Keys(keys) .. "   " .. text, tip = tip } end
        line("R2 L2", "Hold: your abilities", "Hold one, left and right pick, Cross uses it. Up and down change set.")
        line("Cross", "Talk, loot, attack", "Acts on whatever is in front of you or targeted.")
        line("Square", "Main menu", "Spells, items, map and Config. Press Square again for page 2.")
        line("Circle", "Back, or drop your target")
        line("D-pad", "Targets and party", "Left and right for enemies. Up and down for your party.")
        line("R1", "Emergency ability", "Fires at once, with nothing held.")
        line("L1", "Run by yourself")
        line("L3", "Lock on to your target", "Click the left stick. Click it again to let go. With no target you sit.")
        line("Triangle", "Jump, or swim up")
        w.at = 10
    end,
    function(w) colors(w) end,
    function(w) sizes(w) end,
    function(w) chatlog(w) end,
    function(w) minimap(w) end,
    function(w) pieces(w) end,
    function(w) helpers(w) end,
    function(w) scenes(w) end,
    function(w)
        w.flag("Swap with the keyboard", "auto", SWAP, ns.SetAuto)
        w.wheel("Macro palette", "palette", { "Full", "Small", "Hidden" }, "Hidden still works the same, for when your hands know it.")
        w.flag("Button pictures", "glyphs", "Shows Cross, Square and the rest as pictures. Off spells them out.")
    w.flag("Circle confirms", "swap", "Swaps Cross and Circle, like Japanese consoles.", ns.ApplyKeys)
        w.link("Arrange windows", function() ns.ShowArrange(function() show(#PAGES) end) end, "Move, resize, show or hide each window by itself.")
    end,
}
function ns.ShowSetup() show(1) end

---------------------------------------------------------------- config
local function sub(title, build)
    return function()
        local w = page(title, "Left and right change a setting")
        build(w)
        w.back = ns.ShowConfig
        ns.OpenWin(w)
    end
end
local controls = sub("Controls", function(w)
    w.flag("Swap with the keyboard", "auto", SWAP, ns.SetAuto)
    w.wheel("Macro palette", "palette", { "Full", "Small", "Hidden" }, "Hidden still works exactly the same, for when your hands know it.")
    w.row("Cursor starts on", function() return "Slot " .. ns.db.start end,
        function(d) ns.db.start = (ns.db.start - 1 + d) % 10 + 1 ns.ApplyKeys() end, "The palette cursor begins here every time, so presses never change.")
    w.flag("Tap keeps palette open", "tap", "Tap L2 or R2 to leave the palette up. Holding still works.", ns.ApplyKeys)
    w.flag("Quick slots", "pins", "While holding a trigger: Square, Triangle and L1 fire slots 1, 2 and 3.", ns.ApplyKeys)
    w.flag("Sets follow stealth and stance", "autoset", "Stealth, stances and forms bring up their own set.", ns.PushForms)
    w.flag("Button pictures", "glyphs", "Shows Cross, Square and the rest as pictures. Off spells them out.")
    w.flag("Circle confirms", "swap", "Swaps Cross and Circle, like Japanese consoles.", ns.ApplyKeys)
    w.range("Lock-on strength", "pull", 1, 10, 1, function(v) return v * 10 .. "%" end, "How firmly the camera holds your target. Lower is gentler.", ns.LockStrength)
    w.flag("Lock on by itself", "autolock", "Locks onto your target when a fight starts. L3 lets go.")
    w.flag("Talk and shop windows", "npc", "Quests, dialogue and vendors in HomePoint windows.")
end)
function ns.ShowConfig()
    local w = page("Config", "Left and right change a setting")
    w.range("Sound volume", "volume", 0, 4, 1, function(v) return v == 0 and "Off" or v .. " of 4" end, "Cursor and menu sounds.", function() ns.Sound("ok") end)
    w.flag("Rumble", "buzz", "A light pulse as the palette cursor moves.")
    w.link("Arrange windows", function() ns.ShowArrange(ns.ShowConfig) end, "Move, resize, show or hide each window by itself.")
    w.link("Window colors", sub("Colors", colors))
    w.link("Sizes", sub("Sizes", sizes))
    w.link("Chat log", sub("Chat log", chatlog))
    w.link("Minimap and compass", sub("Minimap", minimap))
    w.link("Windows shown", sub("Windows", pieces))
    w.link("Distance, timers and counts", sub("Helpers", helpers))
    w.link("Quest scenes", sub("Scenes", scenes))
    w.link("Controls", controls)
    w.link("Run setup again", ns.ShowSetup, "Goes through the pages a new character sees.")
    w.link("Rebuild starter macros", function()
        ns.OpenWin({ title = "Replace all your macros?", at = 1, back = ns.ShowConfig, items = {
            { text = "Keep mine", go = ns.ShowConfig },
            { text = "Replace them", go = function() ns.char.book = ns.Starter() ns.PushBook() ns.ShowMacros() end },
        } })
    end, "Replaces all 10 sets on this character. This can't be undone.")
    w.link("Turn HomePoint off", function() ns.CloseWin() ns.TurnOff() end, "On this character. Puts Blizzard's screen and controls back.")
    ns.OpenWin(w)
end
end)
