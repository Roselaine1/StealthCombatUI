-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- The controller engine. Everything here runs inside Blizzard's restricted environment, which is what lets
-- the cursor, the menus, the palettes and the party picker keep working during combat. The visible windows
-- are ordinary frames that are only told what to draw (CallMethod), so they can never block a button press.
local _, ns = ...

local header = CreateFrame("Frame", "HomePointHeader", UIParent, "SecureHandlerStateTemplate")
local btn = CreateFrame("Button", "HomePointInput", UIParent, "SecureActionButtonTemplate")
btn:RegisterForClicks("AnyDown", "AnyUp")
btn:SetAttribute("useOnKeyDown", true)
ns.header, ns.input = header, btn
SecureHandlerSetFrameRef(header, "btn", btn)

-- Physical buttons. Bottom = Cross, right = Circle, left = Square, top = Triangle.
ns.keys = {
    OK = "PAD1", NO = "PAD2", MENU = "PAD3", WIN = "PAD4",
    UP = "PADDUP", DOWN = "PADDDOWN", LEFT = "PADDLEFT", RIGHT = "PADDRIGHT",
    L1 = "PADLSHOULDER", R1 = "PADRSHOULDER", L2 = "PADLTRIGGER", R2 = "PADRTRIGGER",
    L3 = "PADLSTICK", R3 = "PADRSTICK", START = "PADFORWARD", SELECT = "PADBACK",
}

local function snippet(name, body) header:SetAttribute(name, body) end

-- Points each button at the right job for the current mode. Only touches bindings that changed.
snippet("rebind", [[
    local on = self:GetAttribute("on")
    local inter = MODE == "field" and (TK == "d" or TK == "o" or (TK == "f" and NPC) or (TK == "n" and SOFT))
    for name in gmatch("OK NO MENU WIN UP DOWN LEFT RIGHT L1 R1 L2 R2 L3 R3 START SELECT", "%S+") do
        local want = "click"
        if not on then
            want = "none"
        elseif name == "START" then
            want = "TOGGLEGAMEMENU"
        elseif name == "SELECT" then
            want = "TOGGLEUI"
        elseif name == "L1" and not (MODE == "win" or MODE == "menu" or (MODE == "pal" and self:GetAttribute("opt-pins"))) then
            want = "TOGGLEAUTORUN"
        elseif name == "L3" and MODE == "field" and TK == "n" then
            want = "SITORSTAND"
        elseif name == "WIN" and (MODE == "field" or (MODE == "pal" and not self:GetAttribute("opt-pins"))) then
            want = "JUMP"
        elseif name == "OK" and inter then
            want = "INTERACTTARGET"
        elseif MODE == "ptr" and (name == "OK" or name == "MENU") then
            want = "none"
        elseif MODE == "ptr" and name == "NO" then
            want = "TOGGLEGAMEMENU"
        end
        local key = self:GetAttribute("key-" .. name)
        local mark = key and (want .. key)
        if mark and BOUND[name] ~= mark then
            if want == "click" then
                self:SetBindingClick(true, key, "HomePointInput", name)
            elseif want == "none" then
                self:ClearBinding(key)
            else
                self:SetBinding(true, key, want)
            end
            BOUND[name] = mark
        end
    end
]])

-- mode, then whatever that mode needs to draw itself
snippet("draw", [[
    local sound = ...
    if MODE == "pal" then
        self:CallMethod("Draw", MODE, sound, SIDE, SETNO, CUR)
    elseif MODE == "menu" then
        self:CallMethod("Draw", MODE, sound, LS[D], IX[D], LS[1])
    elseif MODE == "st" then
        self:CallMethod("Draw", MODE, sound, SUB, PEND)
    else
        self:CallMethod("Draw", MODE, sound)
    end
]])

snippet("go", [[
    local mode, sound = ...
    MODE = mode
    if mode ~= "st" then PEND = nil end
    self:RunAttribute("rebind")
    self:RunAttribute("draw", sound)
]])

-- Loads the action button from a stored entry. Returns "go" when the press should be carried out.
snippet("apply", [[
    local p, unit = ...
    local kind, value = self:GetAttribute(p .. ":k"), self:GetAttribute(p .. ":v")
    if not kind or not value then return false end
    if not unit then
        local t = self:GetAttribute(p .. ":t")
        if t == "me" then unit = "player"
        elseif t == "focus" then unit = "focus"
        elseif t == "tt" then unit = "targettarget" end
    end
    local b = self:GetFrameRef("btn")
    b:SetAttribute("type", kind)
    b:SetAttribute("unit", kind ~= "macro" and unit or nil)
    if kind == "macro" then
        value = gsub(value, "<st>", unit or "target")
        b:SetAttribute("macrotext", value)
    else
        b:SetAttribute(kind, value)
    end
    return "go"
]])

-- Uses a stored entry, stopping first to pick a party member if it asks for one.
snippet("use", [[
    local p = ...
    if self:GetAttribute(p .. ":t") == "st" then
        FROM = MODE
        SUB = "player"
        -- A friend outside the party can be picked too, and comes first when targeted.
        ALLY = UnitExists("target") and PlayerCanAssist("target") and not UnitPlayerOrPetInParty("target")
        for u in gmatch("player party1 party2 party3 party4 pet", "%S+") do
            if u == LASTSUB and UnitExists(u) then SUB = u end
        end
        if ALLY then SUB = "target" end
        PEND = p
        self:RunAttribute("go", "st", "open")
        return false
    end
    return self:RunAttribute("apply", p)
]])

snippet("press", [[
    local key, down = ...
    local trig = (key == "L2" and "L") or (key == "R2" and "R") or nil

    if not down then
        if trig and trig == HELD then
            HELD = nil
            if MODE == "pal" then
                if self:GetAttribute("opt-tap") and not USED then
                    STAY = trig
                else
                    self:RunAttribute("go", BACK or "field", "none")
                end
            end
        end
        return false
    end

    if trig then
        if MODE == "pal" and STAY == trig then
            STAY = nil
            self:RunAttribute("go", BACK or "field", "close")
            return false
        end
        if MODE ~= "pal" and MODE ~= "st" then BACK = (MODE ~= "win" and MODE) or "field" end     -- the palette closes windows, so there is none to go back to
        SIDE, HELD, STAY, USED = trig, trig, nil, nil
        CUR = self:GetAttribute("opt-start") or 1
        self:RunAttribute("go", "pal", "none")
        return false
    end

    if key == "R1" and MODE ~= "win" and MODE ~= "menu" and MODE ~= "st" and MODE ~= "chat" then
        return self:RunAttribute("apply", "e")
    end
    if key == "R3" then
        self:CallMethod("ToggleView")
        return false
    end

    if MODE == "pal" then
        USED = true
        local slot
        if key == "LEFT" then CUR = (CUR + 8) % 10 + 1
        elseif key == "RIGHT" then CUR = CUR % 10 + 1
        elseif key == "UP" or key == "DOWN" then        -- on to the next set with anything in it
            local step, want = (key == "UP" and 8) or 0
            local s = SETNO
            for _ in gmatch("123456789", "%d") do
                s = (s + step) % 10 + 1
                if not want then
                    for i in gmatch("1 2 3 4 5 6 7 8 9 10", "%d+") do
                        if self:GetAttribute("s:L:" .. s .. ":" .. i .. ":k") or self:GetAttribute("s:R:" .. s .. ":" .. i .. ":k") then want = s end
                    end
                end
            end
            SETNO = want or SETNO
        elseif key == "OK" then slot = CUR
        elseif key == "NO" then
            if not HELD then STAY = nil self:RunAttribute("go", BACK or "field", "close") end
            return false
        elseif self:GetAttribute("opt-pins") then
            slot = (key == "MENU" and 1) or (key == "WIN" and 2) or (key == "L1" and 3) or nil
        end
        if slot then
            local p = "s:" .. SIDE .. ":" .. SETNO .. ":" .. slot
            if not self:GetAttribute(p .. ":k") then
                self:CallMethod("Empty")
                return false
            end
            self:CallMethod("Fired", slot)
            return self:RunAttribute("use", p)
        end
        self:RunAttribute("draw", (key == "UP" or key == "DOWN") and "open" or "tick")
        return false
    end

    if MODE == "st" then
        if key == "OK" then
            local p, u = PEND, SUB
            if u ~= "target" then LASTSUB = u end
            self:RunAttribute("go", (HELD and "pal") or "field", "ok")
            return self:RunAttribute("apply", p, u)
        elseif key == "NO" then
            self:RunAttribute("go", (HELD and "pal") or (FROM == "menu" and "menu") or "field", "close")     -- one step back
        elseif key == "UP" or key == "DOWN" or key == "LEFT" or key == "RIGHT" then
            local list = "player party1 party2 party3 party4 pet"
            if key == "UP" or key == "LEFT" then list = "pet party4 party3 party2 party1 player" end
            if ALLY then list = ((key == "UP" or key == "LEFT") and (list .. " target")) or ("target " .. list) end
            local first, pick, take
            for u in gmatch(list, "%S+") do
                if UnitExists(u) then
                    first = first or u
                    if take and not pick then pick = u end
                    if u == SUB then take = true end
                end
            end
            SUB = pick or first or "player"
            self:RunAttribute("draw", "tick")
        end
        return false
    end

    if MODE == "menu" then
        local list = LS[D]
        local n = self:GetAttribute("n:" .. list) or 0
        local i = IX[D]
        if key == "MENU" then
            if list == "main" then
                LS[1], IX[1], D = "main2", 1, 1
                self:RunAttribute("draw", "open")
            else
                self:RunAttribute("go", "field", "close")
            end
        elseif key == "NO" then
            D = D - 1
            if D < 1 then self:RunAttribute("go", "field", "close") else self:RunAttribute("draw", "close") end
        elseif key == "WIN" then
            self:RunAttribute("go", "field", "close")
        elseif n > 0 then
            if key == "UP" then i = (i + n - 2) % n + 1
            elseif key == "DOWN" then i = i % n + 1
            elseif (key == "LEFT" or key == "RIGHT") and (list == "main" or list == "main2") then
                LS[D], IX[D] = (list == "main" and "main2") or "main", 1
                self:RunAttribute("draw", "open")
                return false
            elseif key == "LEFT" or key == "L1" then i = max(1, i - 8)
            elseif key == "RIGHT" or key == "R1" then i = min(n, i + 8)
            elseif key == "OK" then
                local p = "m:" .. list .. ":" .. i
                local kind, value = self:GetAttribute(p .. ":k"), self:GetAttribute(p .. ":v")
                if kind == "menu" then
                    D = D + 1
                    LS[D], IX[D] = value, 1
                    self:RunAttribute("draw", "ok")
                elseif kind == "cmd" then
                    self:RunAttribute("go", "field", "ok")
                    self:CallMethod("Cmd", value)
                elseif kind == "chat" then
                    self:RunAttribute("go", "chat", "ok")
                elseif kind == "ptr" then
                    self:RunAttribute("go", "ptr", "ok")
                    self:CallMethod("Pointer", true)
                elseif kind == "btn" then
                    self:RunAttribute("go", "ptr", "ok")
                    self:CallMethod("Pointer", true)
                    local b = self:GetFrameRef("btn")
                    b:SetAttribute("unit", nil)     -- a leftover unit from the last cast would cancel this
                    return "mb" .. value
                elseif kind then
                    if self:GetAttribute(p .. ":t") ~= "st" then self:RunAttribute("go", "field", "ok") end
                    return self:RunAttribute("use", p)
                end
                return false
            end
            IX[D] = i
            self:RunAttribute("draw", "tick")
        end
        return false
    end

    if MODE == "chat" then
        if key == "NO" or key == "WIN" then
            self:RunAttribute("go", "field", "close")
        else
            self:CallMethod("ChatKey", key)
        end
        return false
    end

    if MODE == "win" then
        if key == "NO" and PlayerInCombat() then self:RunAttribute("go", "field", "close") end
        self:CallMethod("WinKey", key)
        return false
    end

    if MODE == "ptr" then
        if key == "WIN" then
            self:RunAttribute("go", "field", "close")
            self:CallMethod("Pointer", false)
        end
        return false
    end

    -- Out in the field
    local b = self:GetFrameRef("btn")
    if key == "LEFT" or key == "RIGHT" then
        b:SetAttribute("type", "macro")
        b:SetAttribute("unit", nil)
        b:SetAttribute("macrotext", self:GetAttribute(key == "LEFT" and "mt-prev" or "mt-next"))
        return "go"
    elseif key == "UP" or key == "DOWN" then
        local first, pick, take
        local list = "player party1 party2 party3 party4"
        if key == "UP" then list = "party4 party3 party2 party1 player" end
        for u in gmatch(list, "%S+") do
            if UnitExists(u) then
                first = first or u
                if take and not pick then pick = u end
                if u == PARTY then take = true end
            end
        end
        PARTY = pick or first or "player"
        b:SetAttribute("type", "target")
        b:SetAttribute("unit", PARTY)
        return "go"
    elseif key == "NO" then
        b:SetAttribute("type", "target")
        b:SetAttribute("unit", "none")
        return "go"
    elseif key == "MENU" then
        D, LS[1], IX[1] = 1, "main", 1
        self:RunAttribute("go", "menu", "open")
    elseif key == "OK" then
        D, IX[1] = 1, 1
        LS[1] = (TK == "e" and "enemy") or (TK == "f" and "friend") or "self"
        self:RunAttribute("go", "menu", "open")
    elseif key == "L3" then
        self:CallMethod("Lock")
        return false
    end
    return false
]])

-- What the current target is: enemy, friend, dead (loot it), other (a sign, a chest) or nothing.
snippet("_onstate-tk", [[ TK = newstate if MODE then self:RunAttribute("rebind") end ]])
snippet("_onstate-npc", [[ NPC = newstate == "1" if MODE then self:RunAttribute("rebind") end ]])
snippet("_onstate-soft", [[ SOFT = newstate == "1" if MODE then self:RunAttribute("rebind") end ]])
snippet("_onstate-ask", [[
    if newstate == "none" or not MODE then return end
    if newstate == "reset" then D = 1 MODE = "field" end
    self:RunAttribute("go", (newstate == "reset" and "field") or newstate, "none")
]])
-- Stealth, stances and forms bring their own macro set, and the old one comes back afterwards.
snippet("_onstate-form", [[
    if not MODE then return end
    local set = self:GetAttribute("auto-" .. newstate)
    if set then
        if not AUTO then BASE = SETNO end
        AUTO, SETNO = true, set
    elseif AUTO then
        AUTO, SETNO = nil, BASE or 1
    end
    if MODE == "pal" then self:RunAttribute("draw", "none") end
]])

SecureHandlerWrapScript(btn, "OnClick", header, [[ return control:RunAttribute("press", button, down) ]])

header:SetAttribute("mt-next", "/targetenemy\n/targetfriend [noharm]")
header:SetAttribute("mt-prev", "/targetenemy 1\n/targetfriend [noharm] 1")

SecureHandlerExecute(header, [[
    MODE, D, SIDE, CUR, SETNO, TK = "field", 1, "L", 1, 1, "n"
    LS, IX, BOUND = newtable(), newtable(), newtable()
    LS[1], IX[1] = "main", 1
]])
RegisterStateDriver(header, "tk", "[harm,nodead] e; [help] f; [dead] d; [exists] o; n")

function ns.SetMode(mode)       -- only ever called out of combat
    if InCombatLockdown() then return end
    header:SetAttribute("state-ask", "none")
    header:SetAttribute("state-ask", mode)
end

local OPTS = { "tap", "pins", "start" }
function ns.ApplyKeys()
    ns.Safe("keys", function()
        local db = ns.db
        for name, key in pairs(ns.keys) do
            if db.swap and name == "OK" then key = ns.keys.NO elseif db.swap and name == "NO" then key = ns.keys.OK end
            header:SetAttribute("key-" .. name, key)
        end
        for _, o in ipairs(OPTS) do header:SetAttribute("opt-" .. o, db[o] or nil) end
        header:SetAttribute("on", ns.Up() or nil)
        SecureHandlerExecute(header, [[
            self:ClearBindings()
            BOUND = wipe(BOUND)
            self:RunAttribute("rebind")
        ]])
    end)
end

-- Friendly NPCs and nearby objects are talked to instead of opening the action menu.
local function look()
    if InCombatLockdown() then return end
    local npc = UnitExists("target") and not UnitIsPlayer("target") and not UnitCanAttack("player", "target")
        and not (UnitIsUnit("target", "pet"))
    header:SetAttribute("state-npc", npc and "1" or "0")
end
ns.On("PLAYER_TARGET_CHANGED", look)
ns.On("PLAYER_REGEN_ENABLED", look)
local near = false
ns.On("PLAYER_REGEN_ENABLED", function() header:SetAttribute("state-soft", near and "1" or "0") end)
ns.On("PLAYER_SOFT_INTERACT_CHANGED", function(_, new)
    near = new ~= nil           -- kept up during a fight, so a chest still answers afterwards
    if InCombatLockdown() then return end
    header:SetAttribute("state-soft", new ~= nil and "1" or "0")
end)
ns.On("PLAYER_REGEN_DISABLED", function()   -- last chance before the lockdown starts
    if InCombatLockdown() then return end
    header:SetAttribute("state-npc", "0")
    header:SetAttribute("state-soft", "0")
end)
end)
