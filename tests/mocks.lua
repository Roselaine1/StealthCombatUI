OLD_CLIENT_EVENTS = { TRADE_SKILL_UPDATE = true, CRAFT_SHOW = true, CRAFT_UPDATE = true, CRAFT_CLOSE = true }
-- Minimal WoW API stand-ins for offline testing.
unpack = table.unpack
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
printed = {}
print = function(...) local t = {} for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
  table.insert(printed, table.concat(t, " ")) end
errors = {}
geterrorhandler = function() return function(e) table.insert(errors, tostring(e)) end end

scripts = {}
allFrames = {}
local FrameMT = { __index = function(t, k)
  if type(k) == "string" and k:match("^%u") then return function() end end
end }
function Frame(kind)
  local f = { alpha = 1, shown = true, kind = kind, points = {} }
  f.SetScript = function(self, n, fn) scripts[self] = scripts[self] or {}; scripts[self][n] = fn end
  f.HookScript = function(self, n, fn) scripts[self] = scripts[self] or {}; local old = scripts[self][n]; scripts[self][n] = old and function(...) old(...); fn(...) end or fn end
  f.GetScript = function(self, n) return scripts[self] and scripts[self][n] end
  f.GetAlpha = function(self) return self.alpha end
  f.SetAlpha = function(self, a) self.alpha = a end
  f.SetVertexColor = function(self, r, g, b) self.col = { r, g, b } end
  f.SetTextColor = function(self, r, g, b) self.textColor = { r, g, b } end
  f.SetChecked = function(self, v) self.checked = v and true or false end
  f.GetChecked = function(self) return self.checked end
  f.SetAtlas = function(self, name) self.atlas = name end
  f.IsShown = function(self) return self.shown end
  f.IsVisible = function(self) return self.shown end
  f.Show = function(self) self.shown = true end
  f.Hide = function(self) self.shown = false end
  f.SetShown = function(self, v) self.shown = v and true or false end
  f.GetEffectiveScale = function() return 1 end
  f.IsMouseOver = function() return false end
  f.IsForbidden = function() return false end
  f.GetOwner = function(self) return self.owner end
  f.GetWidth = function() return 140 end
  f.GetHeight = function() return 100 end
  f.SetGradient = function(self, o, a, b) self.grad = { o, a, b }; gradients = gradients or {}; table.insert(gradients, self) end
  f.SetSize = function(self, w, h) self.w, self.h = w, h end
  f.SetWidth = function(self, w) self.w = w end
  f.SetHeight = function(self, h) self.h = h end
  f.EnableMouse = function(self, v) self.mouse = v end
  f.SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end
  f.ClearAllPoints = function(self) self.anchors = {} end
  f.SetPoint = function(self, p, rel, rp, x, y) self.anchors = self.anchors or {}; table.insert(self.anchors, { p, rel, rp, x, y }) end
  f.GetCenter = function() return 100, 100 end
  f.HasFocus = function() return false end
  f.GetPoint = function(self) local a = self.anchors and self.anchors[#self.anchors]
    if a and a[4] then return a[1], a[2], a[3], a[4], a[5] end return "CENTER", nil, nil, 10, 20 end
  f.scale = 1
  f.GetFrameLevel = function(self) return self.frameLevel or 1 end
  f.SetFrameLevel = function(self, v) if not self.fixedLevel then self.frameLevel = v end end
  -- strata and fixed strata/level like the client: a fixed one ignores the setter (silently)
  f.GetFrameStrata = function(self) return self.strata end
  f.SetFrameStrata = function(self, v) if not self.fixedStrata then self.strata = v end end
  f.SetFixedFrameStrata = function(self, v) self.fixedStrata = v and true or false end
  f.SetFixedFrameLevel = function(self, v) self.fixedLevel = v and true or false end
  f.GetEffectiveAlpha = function(self) return self.alpha or 1 end
  f.SetValue = function(self, v) self.value = v end
  f.SetMinMaxValues = function(self, a, b) self.minV, self.maxV = a, b end
  f.SetTexture = function(self, t) self.texture = t end
  f.SetTexCoord = function(self, ...) self.texCoord = { ... } end
  f.SetVertexOffset = function(self, i, x, y) self.vo = self.vo or {}; self.vo[i] = { x, y } end
  f.SetRotation = function(self, r) self.rotation = r end
  f.CreateMaskTexture = function() return Frame("MaskTexture") end
  f.AddMaskTexture = function(self, mask) self.masks = self.masks or {}; table.insert(self.masks, mask) end
  if not f.SetShown then f.SetShown = function(self, v) self.shown = v and true or false end end
  f.GetScale = function(self) return self.scale end
  f.SetScale = function(self, v) self.scale = v end
  f.ClearAllPoints = function(self) self.anchors = {} end
  f.SetText = function(self, s) self.text = s end
  f.SetFormattedText = function(self, fmt, ...) local args = { ... } for i, v in ipairs(args) do if rawequal(v, SECRET) then args[i] = 0; self.secretText = true end end self.text = string.format(fmt, unpack(args)) end
  f.GetText = function(self) return self.text end
  f.RegisterEvent = function(self, e)
    -- events the modern client doesn't have (they error in game, so they error here too)
    if OLD_CLIENT_EVENTS[e] then error('Frame:RegisterEvent(): Attempt to register unknown event "' .. e .. '"') end
    self.events = self.events or {}; self.events[e] = true
  end
  f.CreateTexture = function() return Frame("Texture") end
  f.CreateLine = function() return Frame("Line") end
  f.CreateFontString = function() return Frame("FontString") end
  f.CreateAnimationGroup = function() local g = Frame("AnimGroup"); g.Play = function(s) s.playing = true end; g.Stop = function(s) s.playing = false end; g.CreateAnimation = function() return Frame("Anim") end; return g end
  f.CreateAnimation = function() return Frame("Anim") end
  f.GetChildren = function() end
  f.SetAttribute = function(self, k, v) self.attrs = self.attrs or {}; self.attrs[k] = v end
  table.insert(allFrames, f)
  return setmetatable(f, FrameMT)
end
modelCount, lastDisplay = 0, nil
CreateFrame = function(kind, name, parent, template)
  local f = Frame(kind)
  f.parent = parent
  if kind == "PlayerModel" then
    modelCount = modelCount + 1
    f.SetDisplayInfo = function(self, id) lastDisplay = id end
  end
  if name then _G[name] = f end
  return f
end
UIParent = Frame(); WorldFrame = Frame(); GameTooltip = Frame(); GameTooltip.owner = UIParent
UIParent.scale = 1
UIParent.GetScale = function(self) return self.scale end
UIParent.SetScale = function(self, v) if combat then error("blocked in combat") end self.scale = v
  if hooks.SetScale then hooks.SetScale(self, v) end end
GetPhysicalScreenSize = function() return 3840, 2160 end
MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
GameTooltip.GetUnit = function(self) return self.unitName, self.unitToken end
GameTooltip.FadeOut = function() end
Minimap = Frame(); PlayerFrame = Frame(); TargetFrame = Frame(); ChatFrame1 = Frame()
BLIZZ_MOVED = 0
for _, bf in ipairs({ PlayerFrame, TargetFrame }) do
  bf.SetParent = function() BLIZZ_MOVED = BLIZZ_MOVED + 1 end
  bf.SetPoint = function() BLIZZ_MOVED = BLIZZ_MOVED + 1 end
  bf.ClearAllPoints = function() BLIZZ_MOVED = BLIZZ_MOVED + 1 end
end
MerchantFrame = Frame(); MerchantFrame.shown = false
AuctionHouseFrame = Frame(); AuctionHouseFrame.shown = false
hooks = {}
hooksecurefunc = function(a, b, c)
  if type(a) == "string" then hooks[a] = b else hooks[b] = c end
end
GameTooltip_SetDefaultAnchor = function() end
clock = 1000
GetTime = function() return clock end
now = 1700000000
time = function() return now end
GetCursorPosition = function() return 1500, 600 end
GetScreenWidth = function() return 2560 end
GetMouseFoci = function() return { WorldFrame } end
timers = {}
C_Timer = {
  After = function(_, fn) table.insert(timers, fn) end,
  NewTicker = function(_, fn) local t = { cancelled = false }; t.Cancel = function(s) s.cancelled = true end
    tickers = tickers or {}; table.insert(tickers, { t = t, fn = fn }); return t end,
}
function runTimers() local list = timers; timers = {}; for _, fn in ipairs(list) do fn() end end
function runTickers(n) for _ = 1, n do for _, e in ipairs(tickers or {}) do if not e.t.cancelled then e.fn(e.t) end end end end

SECRET = setmetatable({}, { __eq = function() error("compared a secret") end,
  __lt = function() error("compared a secret") end, __le = function() error("compared a secret") end,
  __concat = function() error("concat a secret") end, __index = function() error("indexed a secret") end })
issecretvalue = function(v) return rawequal(v, SECRET) end

UNKNOWNOBJECT = "Unknown"
UnitExists = function(u) return u == "player" end
UnitIsUnit = function(a, b) return a == b end
UnitIsDead = function() return false end
UnitIsDeadOrGhost = function() return false end
UnitIsConnected = function() return true end
UnitCanAttack = function() return false end
UnitIsPlayer = function(u) return u == "player" end
UnitIsFriend = function() return true end
UnitPlayerControlled = function() return false end
UnitAffectingCombat = function() return false end
UnitFullName = function(u) if u == "player" then return "Rose", "Laine" end end
UnitName = UnitFullName
UnitGUID = function(u) return "Creature-0-0-0-0-100-0000" .. u end
UnitHealth = function() return 50 end
UnitHealthMax = function() return 100 end
UnitPower = function() return 40 end
UnitPowerMax = function() return 100 end
UnitPowerType = function() return 3, "ENERGY" end
MOCK_CLASS = MOCK_CLASS or "ROGUE"
UnitClass = function() return MOCK_CLASS:sub(1, 1) .. MOCK_CLASS:sub(2):lower(), MOCK_CLASS end
UnitRace = function() return "Night Elf", "NightElf" end
UnitFactionGroup = function() return "Alliance" end
UnitCreatureType = function() return "Humanoid", 7 end
GetRealmName = function() return "Forever" end
IsStealthed = function() return stealthNow end
IsMounted = function() return false end
IsResting = function() return false end
IsInGroup = function() return false end
IsInRaid = function() return false end
IsInGuild = function() return false end
InCombatLockdown = function() return false end
IsAltKeyDown = function() return altDown == true end
ctrlDown = false
xpNow, xpMax = 1000, 5000
durability = {}
GetInventoryItemDurability = function(slot) local d = durability[slot]; if d then return d[1], d[2] end end
freeSlots = 10
UnitLevel = UnitLevel or function() return 58 end
UnitXP = function() return xpNow end
UnitXPMax = function() return xpMax end
IsControlKeyDown = function() return ctrlDown end
GetInventoryItemTexture = function(_, slot) return 1000 + slot end
IsShiftKeyDown = function() return false end
UnitCastingInfo = function() return nil end
UnitChannelInfo = function() return nil end
GetNumGroupMembers = function() return 0 end
money = 10000
GetMoney = function() return money end
cvars = {}
GetCVar = function(k) return cvars[k] or "0" end
SetCVar = function(k, v) cvars[k] = v end
GetMoneyString = function(c) return tostring(math.floor(c)) .. "c" end
SlashCmdList = {}
NUM_CHAT_WINDOWS = 2
C_NamePlate = { GetNamePlates = function() return platesList or {} end,
  GetNamePlateForUnit = function(u) return plateFor and plateFor[u] end }
C_Spell = { GetSpellName = function(id) return ({ [921] = "Pick Pocket", [1804] = "Pick Lock", [8613] = "Skinning",
  [133] = "Fireball", [143] = "Fireball", [116] = "Frostbolt", [1752] = "Sinister Strike", [10] = "Blizzard" })[id] end }
actionInfo = {}
GetActionInfo = function(slot) local a = actionInfo[slot]; if a then return a[1], a[2], a[3] end end
itemInfo = { [2589] = { "Linen Cloth", 13 }, [16883] = { "Worn Junkbox", 0 }, [5000] = { "Coarse Gorilla Hair", 25 } }
C_Item = {
  GetItemInfo = function(id) local i = itemInfo[id]; if not i then return nil end
    return i[1], nil, nil, nil, nil, nil, nil, nil, nil, nil, i[2] end,
  GetItemIconByID = function() return 134400 end,
  GetItemInfoInstant = function(id) local loc = ({ [11122] = "INVTYPE_TRINKET", [7001] = "INVTYPE_HAND", [7002] = "INVTYPE_HAND",
    [7003] = "INVTYPE_HAND", [7004] = "INVTYPE_FEET", [7005] = "INVTYPE_FEET", [7006] = "INVTYPE_TRINKET", [2589] = "",
    [6256] = "INVTYPE_2HWEAPON", [7010] = "INVTYPE_WEAPON", [7011] = "INVTYPE_WEAPON",
    [7020] = "INVTYPE_TRINKET", [7021] = "INVTYPE_TRINKET", [7022] = "INVTYPE_TRINKET", [12846] = "INVTYPE_TRINKET",
    [7030] = "INVTYPE_FEET", [7031] = "INVTYPE_FEET", [7032] = "INVTYPE_HAND", [7033] = "INVTYPE_HAND" })[id]
    if id == 6256 then return id, "Weapon", "Fishing Poles", loc, 1, 2, 20 end
    return id, "Armor", "Misc", loc, 1, 4, 0 end,
  GetItemCount = function(id) return itemCounts[id] or 0 end,
  GetItemQualityByID = function(id) return 2 end,
}
bags = {}
C_Container = {
  GetContainerNumSlots = function(bag) return bag == 0 and 8 or 0 end,
  GetContainerItemLink = function(bag, slot) return bag == 0 and bagLinks[slot] or nil end,
  PickupContainerItem = function(bag, slot)
    if cursor then local here = bagLinks[slot]; bagLinks[slot] = cursor.link; cursor = here and { link = here, bag = slot } or nil
    else if bagLinks[slot] then cursor = { link = bagLinks[slot], bag = slot }; bagLinks[slot] = nil end end
  end,
  GetContainerItemInfo = function(bag, slot) return bags[slot] end,
  GetContainerItemID = function(bag, slot) return bags[slot] and bags[slot].itemID end,
  UseContainerItem = function(bag, slot) used = (used or 0) + 1 end,
}
Enum = { TooltipDataType = { Item = 0, Unit = 2 }, PowerType = { ComboPoints = 4 }, ItemQuality = { Poor = 0 }, TooltipDataType = { Item = 0 } }
tooltipPost = nil
tooltipHooks = {}
tooltipPost = function(tip, data) for _, fn in ipairs(tooltipHooks) do fn(tip, data) end end
TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) table.insert(tooltipHooks, fn) end }
chatFilters = {}
ChatFrame_AddMessageEventFilter = function(ev, fn) chatFilters[ev] = fn end
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
-- Auction house
replicate = {}
C_AuctionHouse = {
  ReplicateItems = function() replicateCalled = true end,
  GetNumReplicateItems = function() return #replicate end,
  GetReplicateItemInfo = function(i) local r = replicate[i + 1]
    return nil, nil, r.count, 1, true, 1, nil, 0, 0, r.buyout, 0, nil, nil, nil, nil, 0, r.id, true end,
}
-- Loot window
lootSlots = {}
lootSource = ""
GetNumLootItems = function() return #lootSlots end
GetLootSlotLink = function(s) return lootSlots[s] and lootSlots[s].link end
GetLootSlotInfo = function(s) return 1, "x", lootSlots[s] and lootSlots[s].qty end
GetLootSourceInfo = function() return lootSource, 1 end
-- Merchant
CanMerchantRepair = function() return true end
GetRepairAllCost = function() return 500, true end
RepairAllItems = function() repaired = true end
-- Settings
settingsCount = 0
Settings = {
  RegisterVerticalLayoutCategory = function(name) local c = { GetID = function() return 7 end }
    return c, { AddInitializer = function() end } end,
  RegisterAddOnSetting = function(cat, var, key, tbl, vtype, label, default)
    assert(type(tbl) == "table", "settings table for " .. var)
    assert(tbl[key] ~= nil, "setting value exists: " .. var)
    assert(vtype == "boolean" or vtype == "number", "boolean or number " .. var)
    if vtype == "number" then sliderSettings = (sliderSettings or 0) + 1 end
    settingsCount = settingsCount + 1
    return { SetValueChangedCallback = function() end } end,
  CreateCheckbox = function() end,
  CreateSliderOptions = function(lo, hi, step) return { lo = lo, hi = hi, step = step,
    SetLabelFormatter = function(self, _, fn) self.fmt = fn end } end,
  CreateSlider = function(_, _, options) sliderMade = options end,
  RegisterCanvasLayoutCategory = function(frame, name) blizzardPage = frame; return { GetID = function() return 7 end } end,
  RegisterAddOnCategory = function() end,
  OpenToCategory = function(id) openedSettings = id end,
}
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
played = {}
soundsPlayed = {}
PlaySound = function(kit) table.insert(soundsPlayed, kit) end
SOUNDKIT = SOUNDKIT or { RAID_WARNING = 8959 }
music = nil
afkFlag = false
UnitIsAFK = function(u) return u == "player" and afkFlag end
cameraSpin = nil
MoveViewLeftStart = function(speed) cameraSpin = speed end
MoveViewLeftStop = function() cameraSpin = nil end
chatSent = {}
SendChatMessage = function(msg, kind) table.insert(chatSent, kind) end
GetGuildInfo = function() return "Los Sombras" end
GetMinimapZoneText = function() return "Eastern Plaguelands" end
UnitArmor = function() return 1200, 1200 end
GetInventoryItemCount = function() return 200 end
GetMaxPlayerLevel = function() return 60 end
CLASS_ICON_TCOORDS = { ROGUE = { 0.5, 0.73828125, 0, 0.25 } }
PlayMusic = function(path) music = path end
StopMusic = function() music = nil end
PlaySoundFile = function(path, channel) table.insert(played, path)
  return path:find("honor") ~= nil or path:find("noir_motion_here", 1, true) ~= nil end
IsInInstance = function() return false, instanceKind or "none" end
DUEL_WINNER_KNOCKOUT = "%1$s has defeated %2$s in a duel"
DUEL_WINNER_RETREAT = "%2$s has fled from %1$s in a duel"
bagLinks, equipped = {}, {}
GetInventoryItemLink = function(_, slot) return equipped[slot] end
PickupInventoryItem = function(slot)
  if cursor then local old = equipped[slot]; equipped[slot] = cursor.link
    if cursor.bag then bagLinks[cursor.bag] = old; cursor = nil else cursor = old and { link = old } or nil end
    swaps = (swaps or 0) + 1
  elseif equipped[slot] then cursor = { link = equipped[slot] }; equipped[slot] = nil end
end
ClearCursor = function() if cursor and cursor.bag then bagLinks[cursor.bag] = cursor.link end cursor = nil end
CursorHasItem = function() return cursor ~= nil end
SpellIsTargeting = function() return false end
mounted = false
IsMounted = function() return mounted end
UIErrorsFrame = { AddMessage = function(_, m) lastError = m end }
UISpecialFrames = {}
reloads = 0
ReloadUI = function() reloads = reloads + 1 end
NUM_BAG_SLOTS = 0
C_TooltipInfo = C_TooltipInfo or {}
buyback = {}
GetNumBuybackItems = function() return #buyback end
GetBuybackItemLink = function(i) return buyback[i] end
BuybackItem = function(i) local l = table.remove(buyback, i); boughtBackLink = l end
itemCounts = {}
GetWeaponEnchantInfo = function() if lureLeftMs then return true, lureLeftMs end return false end
swimming = false
IsSwimming = function() return swimming end
cursorItem = nil
GetCursorInfo = function() if cursorItem then return "item", 0, cursorItem end end
ITEM_QUALITY_COLORS = { [1] = { r = 1, g = 1, b = 1 }, [2] = { r = 0.12, g = 1, b = 0 } }
LOCKED = "Locked"
lockedSlots = {}
C_TooltipInfo = { GetBagItem = function(bag, slot)
  return { lines = { { leftText = "Box" }, lockedSlots[slot] and { leftText = "Locked" } or { leftText = "x" } } } end }
IsPlayerSpell = function(id) return id == 1804 end
attrDrivers, stateDrivers = {}, {}
RegisterAttributeDriver = function(f, attr, val) driverSet = val; driverAttr = attr
  attrDrivers[f] = attrDrivers[f] or {}; attrDrivers[f][attr] = val end
UnregisterAttributeDriver = function(f, attr) if attrDrivers[f] then attrDrivers[f][attr] = nil end end
RegisterStateDriver = function(f, state, val) stateDrivers[f] = stateDrivers[f] or {}; stateDrivers[f][state] = val end
UnregisterStateDriver = function(f, state) if stateDrivers[f] then stateDrivers[f][state] = nil end end
combat = false
InCombatLockdown = function() return combat end
sectionTitles = {}
CreateSettingsListSectionHeaderInitializer = function(t) table.insert(sectionTitles, t); return {} end

-- Anything else: nil (a missing API), like a real client without it.
setmetatable(_G, { __index = function() return nil end })

function fire(ev, ...)
  for f, s in pairs(scripts) do
    if s.OnEvent and f.events and f.events[ev] then s.OnEvent(f, ev, ...) end
  end
end
function tick(dt)
  for f, s in pairs(scripts) do if s.OnUpdate and f.shown ~= false then s.OnUpdate(f, dt or 0.05) end end
end
C_Container.GetContainerNumFreeSlots = function(bag) if bag == 0 then return freeSlots, 0 end return 0, 0 end
UnitIsVisible = UnitIsVisible or function() return true end
UnitReaction = UnitReaction or function() return 2 end
UnitClassification = UnitClassification or function() return "normal" end
SetPortraitTexture = SetPortraitTexture or function() end
CreateColor = CreateColor or function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
BreakUpLargeNumbers = BreakUpLargeNumbers or function(n)
  local s = tostring(math.floor(n)); while true do local k; s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2"); if k == 0 then return s end end end
UnitCastingInfo = UnitCastingInfo or function() return nil end
UnitChannelInfo = UnitChannelInfo or function() return nil end
RegisterUnitWatch = RegisterUnitWatch or function(f) unitWatched = unitWatched or {}; unitWatched[f] = true end
UnregisterUnitWatch = function(f) if unitWatched then unitWatched[f] = nil end end
C_Texture = { GetAtlasInfo = function(name)
  if atlasMissing or not name:find("^UI%-HUD") or name:find("Winged") then return nil end
  return { width = 99, height = 81 } end }
EventRegistry = { callbacks = {} }
function EventRegistry:RegisterCallback(name, fn, owner) self.callbacks[name] = self.callbacks[name] or {}; table.insert(self.callbacks[name], fn) end
function EventRegistry:TriggerEvent(name, ...) for _, fn in ipairs(self.callbacks[name] or {}) do fn(...) end end
GameTooltip_SetDefaultAnchor = GameTooltip_SetDefaultAnchor or function() end
RAID_CLASS_COLORS = RAID_CLASS_COLORS or { ROGUE = { r = 1, g = 0.96, b = 0.41 }, MAGE = { r = 0.25, g = 0.78, b = 0.92 } }
UnitPowerMax = UnitPowerMax or function() return 100 end
-- In combat the game blocks changes to secure frames: the class tools bar's frames error here
-- if they are changed while InCombatLockdown() is true (call after the bar exists).
function guardKitFrames()
  local frames = { SCUI_ClassKit, SCUI_KitMenu }
  for i = 1, 10 do table.insert(frames, _G["SCUI_KitButton" .. i]); table.insert(frames, _G["SCUI_KitMenuButton" .. i]) end
  for _, f in pairs(frames) do
    if f and not f.guarded then
      f.guarded = true
      for _, m in ipairs({ "SetAttribute", "Show", "Hide", "SetShown", "SetPoint", "ClearAllPoints", "SetWidth", "SetSize" }) do
        local orig = f[m]
        f[m] = function(...) if InCombatLockdown() then error("protected change in combat: " .. m) end return orig(...) end
      end
    end
  end
  if not driversGuarded then
    driversGuarded = true
    for _, n in ipairs({ "RegisterStateDriver", "UnregisterStateDriver", "RegisterAttributeDriver", "UnregisterAttributeDriver" }) do
      local orig = _G[n]
      _G[n] = function(...) if InCombatLockdown() then error(n .. " in combat") end return orig(...) end
    end
  end
end
function activeStateDrivers()
  local n = 0
  for _, t in pairs(stateDrivers) do for _ in pairs(t) do n = n + 1 end end
  return n
end
return true
