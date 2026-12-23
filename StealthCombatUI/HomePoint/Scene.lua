-- Generated from HomePoint 0.10.0 by tools/carry_homepoint.py: do not edit here, edit HomePoint and run that again.
-- luacheck: ignore
local _, StealthUI = ...
table.insert(StealthUI.homePointFiles, function(...)
-- Quests as cutscenes: letterbox bars, a moving camera, cuts to a close-up of the speaker, and lines one at a time.
-- An addon can turn, zoom and shift the camera, but it always stays on your character. Cuts hide the moves between angles.
local _, ns = ...
local BAR = 142             -- height of each black bar
local SPIN = 180            -- degrees a second at camera speed 1, unless the game says otherwise

---------------------------------------------------------------- the picture
local stage = CreateFrame("Frame", "HomePointStage")        -- no parent, so it stays when the interface fades out
stage:SetFrameStrata("FULLSCREEN_DIALOG")
stage:SetAllPoints(UIParent)
stage:Hide()
local function black(layer, sub)
    local t = stage:CreateTexture(nil, layer, nil, sub or 0)
    t:SetColorTexture(0, 0, 0, 1)
    return t
end
local room = stage:CreateTexture(nil, "BACKGROUND", nil, -8)       -- behind the close-up
room:SetAllPoints()
local glow = stage:CreateTexture(nil, "BACKGROUND", nil, -7)
glow:SetTexture(ns.PATH .. "Art\\tint.tga")
glow:SetAllPoints()
local face = CreateFrame("PlayerModel", nil, stage)
face:SetPoint("BOTTOM", 0, 0)
local top = CreateFrame("Frame", nil, stage)        -- bars, words and fades ride above the model
top:SetAllPoints()
top:SetFrameLevel(face:GetFrameLevel() + 5)
local function strip() local t = top:CreateTexture(nil, "ARTWORK") t:SetColorTexture(0, 0, 0, 1) return t end
local upper, lower = strip(), strip()
upper:SetPoint("TOPLEFT") upper:SetPoint("TOPRIGHT")
lower:SetPoint("BOTTOMLEFT") lower:SetPoint("BOTTOMRIGHT")
local cut = top:CreateTexture(nil, "BORDER")        -- the flash of black between shots, under the bars and words
cut:SetAllPoints()
cut:SetColorTexture(0, 0, 0, 1)
local who = ns.Text(top, 25, "CENTER", "label")
local line = ns.Text(top, 27, "CENTER")
line:SetWordWrap(true)
line:SetSpacing(4)
local title = ns.Text(top, 22, "LEFT", "label")
local keys = ns.Text(top, 15, "RIGHT", "menu")
keys:SetTextColor(unpack(ns.DIM))

---------------------------------------------------------------- the camera
local cam = { yaw = 0, pitch = 0, vx = 0, vy = 0, zoom = 0 }
local function stopTurn()
    for _, f in ipairs({ "MoveViewLeftStop", "MoveViewRightStop", "MoveViewUpStop", "MoveViewDownStop" }) do if _G[f] then _G[f]() end end
end
local function turn(x, y)       -- degrees a second, right and up
    stopTurn()
    cam.vx, cam.vy = x, y
    if x > 0 then MoveViewRightStart(x / SPIN) elseif x < 0 then MoveViewLeftStart(-x / SPIN) end
    if y > 0 and MoveViewUpStart then MoveViewUpStart(y / SPIN) elseif y < 0 and MoveViewDownStart then MoveViewDownStart(-y / SPIN) end
end
local function zoomTo(z)
    local now = GetCameraZoom()
    if z < now then CameraZoomIn(now - z) elseif z > now then CameraZoomOut(z - now) end
end
local function shoulder(v) pcall(C_CVar.SetCVar, "test_cameraOverShoulder", tostring(v)) end

local CVARS = { "test_cameraOverShoulder", "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement", "cameraYawMoveSpeed", "cameraZoomSpeed" }
local function borrow()
    ns.QuietCamera()
    local saved = {}
    for _, n in ipairs(CVARS) do
        local ok, was = pcall(C_CVar.GetCVar, n)
        if ok and was ~= nil then saved[n] = was end
    end
    ns.db.sceneSaved = saved                       -- kept in the settings, so a crash mid-scene is put right next login
    SPIN = tonumber(saved.cameraYawMoveSpeed) or 180
    pcall(C_CVar.SetCVar, "CameraKeepCharacterCentered", "0")
    pcall(C_CVar.SetCVar, "CameraReduceUnexpectedMovement", "0")
    pcall(C_CVar.SetCVar, "cameraZoomSpeed", "50")          -- so a cut is over while the screen is black
end
local function giveBack()
    ns.QuietCamera()
    for n, was in pairs(ns.db.sceneSaved or {}) do pcall(C_CVar.SetCVar, n, was) end
    ns.db.sceneSaved = nil
end
ns.On("PLAYER_LOGIN", giveBack)
ns.On("PLAYER_LOGOUT", function() if ns.db.sceneSaved then giveBack() end end)

---------------------------------------------------------------- the shots
-- Each world shot sets a zoom and shoulder, then drifts. "face" is the close-up of whoever is talking.
local SHOTS = {
    over  = { zoom = 4.5, side = 1.4, x = 3 },
    wide  = { zoom = 13, side = 0, x = 5 },
    low   = { zoom = 6, side = -1.2, x = -3, y = -1.5 },
    push  = { zoom = 7, side = .8, creep = -.45 },
    pull  = { zoom = 4, side = 0, creep = .9, x = 2 },
    face  = { face = true },
    faceL = { face = true, near = .95, lean = -90 },
}
local GRAVE = { "dead", "death", "died", "blood", "murder", "slain", "grave", "fear", "dark", "lost", "curse", "plague", "undead", "danger", "betray" }
local ROAD = { "journey", "travel", "road", "far ", "north", "south", "east", "west", "across", "mountain", "lands" }
local function has(text, words)
    text = text:lower()
    for _, w in ipairs(words) do if text:find(w, 1, true) then return true end end
end
local function pick(i, n, text, short)
    if short then return "over" end
    if i == 1 then return "over" end
    if i == n then return "pull" end
    if has(text, GRAVE) then return i % 2 == 0 and "faceL" or "push" end
    if has(text, ROAD) then return "wide" end
    return ({ "face", "low", "faceL", "wide" })[(i - 2) % 4 + 1]
end

---------------------------------------------------------------- lines of dialogue
local function split(text)
    local out = {}
    for raw in (text .. "\n"):gmatch("(.-)\n") do
        local para = raw:gsub("^%s+", ""):gsub("%s+$", "")
        local hold = ""
        for s in (para .. " "):gmatch("(.-[%.%!%?]+[\"'%)]*)%s+") do
            if hold ~= "" and #hold + #s > 150 then out[#out + 1] = hold hold = s
            else hold = hold == "" and s or hold .. " " .. s end
        end
        local tail = para:match("[%.%!%?][\"'%)]*%s+([^%.%!%?]+)$") or (not para:find("[%.%!%?]") and para) or ""
        if tail ~= "" then hold = hold == "" and tail or hold .. " " .. tail end
        if hold ~= "" then out[#out + 1] = hold end
    end
    return out
end
ns.SplitLines = split

---------------------------------------------------------------- playing it
local now           -- the scene that's playing
local TALK, SHOUT, ASK = 60, 64, 65
local function gesture(s)
    local want = now.lines[now.i] or ""
    local a = want:find("!") and SHOUT or want:find("?", 1, true) and ASK or TALK
    if s then a = TALK end
    if face.HasAnimation and not face:HasAnimation(a) then a = TALK end
    pcall(face.SetAnimation, face, a)
end
face:SetScript("OnAnimFinished", function() if now and now.closeup and now.age < now.hold - .8 then gesture(true) else pcall(face.SetAnimation, face, 0) end end)

local function frameShot()
    local s = SHOTS[now.shot]
    now.closeup = s.face and now.model or false
    room:SetShown(now.closeup)
    -- In first person your character is out of the picture, so the real place can stand behind the close-up.
    local place = now.closeup and ns.db.scenePlace and ns.db.sceneMove
    glow:SetShown(now.closeup and not place)
    if place then room:SetColorTexture(0, 0, 0, .22) else room:SetColorTexture(.02, .02, .04, 1) end
    now.aim = nil
    face:SetShown(now.closeup)
    if now.closeup then
        local c = ns.ThemeColor()
        glow:SetVertexColor(c[1], c[2], c[3], .8)
        face:ClearAllPoints()
        face:SetPoint("BOTTOM", s.lean or 0, BAR - 20)
        pcall(face.SetPortraitZoom, face, s.near or .82)
        gesture()
        turn(0, 0)
        if place then
            shoulder(0)
            zoomTo(0)
            now.aim = 0
            turn(-cam.yaw * 5, -cam.pitch * 5)          -- a fifth of a second back to where you were facing
            now.turnback = .2
        end
        return
    end
    if not ns.db.sceneMove then return end
    shoulder(s.side or 0)
    now.aim = s.zoom or 8
    zoomTo(now.aim)
    turn(s.x or 0, s.y or 0)
    now.creep = s.creep
end
local function say()
    local text = now.lines[now.i]
    now.age, now.hold = 0, 1.6 + #text * .055
    local want = pick(now.i, #now.lines, text, now.short)
    if want ~= now.shot then
        now.shot = want
        if now.i == 1 then frameShot() else now.cutting, now.swapped, now.clear = 0, nil, nil end     -- the change happens while the screen is black
    elseif now.closeup then gesture() end
    line:SetText(text)
    line:SetAlpha(0)
    keys:SetText(now.i .. "/" .. #now.lines .. ns.Keys("    Cross: next    Circle: skip"))
end
local function finish()
    local s = now
    if s then s.done() end          -- opens the choices, and that puts this scene away
end
local function nextLine()
    if now.i >= #now.lines then return finish() end
    now.i = now.i + 1
    say()
end

function ns.SceneWanted(text)
    local m = ns.db.scenes
    if m == 4 or InCombatLockdown() or not text or #text < 20 then return end
    if m == 3 then return "short" end
    return (m == 2 or #text >= 280) and "full" or "short"
end

-- Returns a window for the controller engine. done() is called when the last line has been read or skipped.
function ns.Scene(heading, speaker, text, kind, done)
    local w = { title = heading }
    local lines = split(text)
    if kind == "short" and #lines > 3 then lines = { lines[1], lines[2], lines[#lines] } end
    w.lines, w.i, w.done, w.short, w.t, w.age, w.hold = lines, 1, done, kind == "short", 0, 0, 3
    function w.draw()
        if now == w then return end
        now = w
        local k = 768 / 1080 * UIParent:GetEffectiveScale()
        top:SetScale(k)
        face:SetScale(k)
        face:SetSize(900, 760)
        w.unit = UnitExists("questnpc") and "questnpc" or UnitExists("npc") and "npc"
        w.model = w.unit and not UnitIsPlayer(w.unit) and pcall(face.SetUnit, face, w.unit) or false
        for _, t in ipairs({ who, line, title, keys }) do t:ClearAllPoints() end
        who:SetPoint("BOTTOM", 0, BAR + 8)
        line:SetPoint("CENTER", top, "BOTTOM", 0, BAR / 2 + 2)
        line:SetWidth(1400)
        title:SetPoint("TOPLEFT", 40, -BAR / 2 + 10)
        keys:SetPoint("BOTTOMRIGHT", -28, 12)
        who:SetText(speaker or "")
        title:SetText(heading or "")
        w.zoom = GetCameraZoom()
        cam.yaw, cam.pitch = 0, 0
        ns.Unlock(true)                 -- lock-on and the scene would fight over the camera
        if ns.db.sceneMove then borrow() end
        w.wasAlpha = UIParent:GetAlpha()
        cut:SetAlpha(0)
        upper:SetHeight(1)
        lower:SetHeight(1)
        room:Hide() glow:Hide() face:Hide()
        stage:Show()
        say()
    end
    function w.key(_, key)
        if key == "OK" or key == "RIGHT" then ns.Sound("tick") nextLine()
        elseif key == "NO" then ns.Sound("close") finish() end
        return true
    end
    function w.hide()
        if now ~= w then return end
        now = nil
        stage:Hide()
        UIParent:SetAlpha(w.wasAlpha or 1)
        if ns.db.sceneSaved then
            zoomTo(w.zoom)
            -- wind the drift back to where the player had the camera
            local back = 6
            local x, y = -cam.yaw * back, -cam.pitch * back
            turn(x, y)
            C_Timer.After(1 / back, function() if not now then stopTurn() cam.vx, cam.vy = 0, 0 end end)
            giveBack()
        end
    end
    return w
end

stage:SetScript("OnUpdate", function(_, dt)
    local s = now
    if not s then return end
    s.t, s.age = s.t + dt, s.age + dt
    local open = math.min(1, s.t / .6)
    open = 1 - (1 - open) * (1 - open)
    upper:SetHeight(math.max(1, BAR * open))
    lower:SetHeight(math.max(1, BAR * open))
    UIParent:SetAlpha((s.wasAlpha or 1) * (1 - open))
    for _, t in ipairs({ who, title, keys }) do t:SetAlpha(open) end
    line:SetAlpha(math.min(1, math.max(0, s.age - .15) * 3))
    cam.yaw, cam.pitch = cam.yaw + cam.vx * dt, cam.pitch + cam.vy * dt
    if s.turnback then
        s.turnback = s.turnback - dt
        if s.turnback <= .001 then s.turnback = nil turn(0, 0) end
    end
    if s.creep and not s.closeup and ns.db.sceneMove then
        local z = GetCameraZoom()
        if s.creep < 0 and z > 2.5 then CameraZoomIn(-s.creep * dt) elseif s.creep > 0 and z < 15 then CameraZoomOut(s.creep * dt) end
    end
    if s.cutting then
        s.cutting = s.cutting + dt
        if s.cutting >= .14 and not s.swapped then s.swapped = true frameShot() end
        -- stays black until the camera has settled, for a second at most
        if s.swapped and not s.clear and s.cutting >= .4 and (s.cutting > 1 or s.age > .4 and (not s.aim or math.abs(GetCameraZoom() - s.aim) < .6)) then s.clear = s.cutting end
        cut:SetAlpha(s.cutting < .14 and s.cutting / .14 or s.clear and math.max(0, 1 - (s.cutting - s.clear) / .2) or 1)
        if s.clear and s.cutting > s.clear + .2 then s.clear = nil s.cutting, s.swapped = nil, nil cut:SetAlpha(0) end
    end
    if ns.db.sceneAuto and s.age > s.hold then nextLine() end
end)

-- An attack ends the scene and closes the conversation, so you're never fighting blind.
ns.On("PLAYER_REGEN_DISABLED", function() if now then ns.CloseWin() end end)
end)
