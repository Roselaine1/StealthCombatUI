local ns = ...
local results = {}
local function ok(cond, label) assert(cond, "FAILED: " .. label); table.insert(results, "ok  " .. label) end

-- === a small world: you, a party, a target ===
units = { player = { name = "Rose", level = 60, power = 0, auras = {} } }
known, knownNames, ranksText = {}, {}, {}
spellNames = {}
local function learn(id, name, rank) known[id] = true; spellNames[id] = name; knownNames[name] = id; ranksText[id] = rank end
UnitExists = function(u) return units[u] ~= nil end
UnitGUID = function(u) return units[u] and ("Player-" .. units[u].name) or nil end
UnitIsPlayer = function(u) return units[u] ~= nil and not units[u].npc end
UnitCanAssist = function(_, u) return units[u] ~= nil end
UnitLevel = function(u) return units[u] and units[u].level or 1 end
UnitPowerType = function(u) return units[u] and units[u].power or 0 end
UnitIsPVP = function() return false end
UnitIsConnected = function() return true end
UnitIsDeadOrGhost = function(u) return units[u] and units[u].dead or false end
UnitIsDead = function(u) return units[u] and units[u].dead or false end
UnitIsGhost = function() return false end
UnitIsVisible = function(u) return units[u] ~= nil end
UnitInParty = function(u) return units[u] and units[u].party end
UnitInRaid = function() return false end
UnitName = function(u) return units[u] and units[u].name end
local realClass = UnitClass
UnitClass = function(u) if u and u ~= "player" and units[u] then return units[u].class, units[u].class end return realClass(u) end
C_UnitAuras = { GetAuraDataByIndex = function(u, i) return units[u] and units[u].auras[i] end }
IsPlayerSpell = function(id) return known[id] or false end
C_Spell.GetSpellName = function(id) return spellNames[id] end
C_Spell.GetSpellInfo = function(name) if knownNames[name] then return { spellID = knownNames[name] } end end
C_Spell.GetSpellSubtext = function(id) return ranksText[id] end
C_Spell.GetSpellTexture = function() return 136000 end
C_Spell.IsSpellInRange = function(_, u) return not (units[u] and units[u].far) end
C_Item.GetItemCount = function(id) return itemCounts[id] or 0 end
IsMounted = function() return false end
local function aura(name, spellId, left, mine)
  return { name = name, spellId = spellId, expirationTime = left and (GetTime() + left) or 0, sourceUnit = mine and "player" or "party1" }
end

fire("ADDON_LOADED", "StealthCombatUI")
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", true, false)
runTimers()
for _ = 1, 10 do tick(0.05) end
ok(ns.CLASS == MOCK_CLASS, "class is " .. MOCK_CLASS)
local themeFx = ({ MAGE = "arcane", WARLOCK = "demonic", PRIEST = "holy", PALADIN = "radiance", DRUID = "leaves",
  SHAMAN = "storm", HUNTER = "wilds", WARRIOR = "embers" })[MOCK_CLASS]
ok(ns.PortraitOverlays.player and ns.PortraitOverlays.player.effect == ns.PFX_EFFECTS[themeFx], "your portrait wears the " .. themeFx .. " effect")
for _ = 1, 30 do tick(0.1) end
ok(ns.commands.ledger == nil and ns.commands.lockpick == nil, "no ledger or lockpick commands")
ok(ns.commands.fx and ns.commands.wardrobe and ns.commands.hud and ns.commands.kit, "shared commands kept")
local pick = false
for _, opt in ipairs(ns.ModuleOptions("HUD")) do if opt[1] == "hud.pickMarks" then pick = true end end
ok(not pick and ns.ModuleBlocked("Lockpick") == "class", "no rogue-only settings or modules for a " .. ns.ClassName())
ok(ns.WardrobeAdd("pickpocket", "|Hitem:2105::::|h[Shirt]|h") == false, "no pickpocket set")
do
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local s = SCUI_AFKScreen
  local theme = ({ MAGE = "Lost in study", WARLOCK = "Bargaining", PRIEST = "In quiet prayer", PALADIN = "Keeping vigil",
    DRUID = "Resting in the Dream", SHAMAN = "Listening", HUNTER = "Making camp", WARRIOR = "Catching breath" })[MOCK_CLASS]
  ok(s and s:IsShown() and s.title.text:find(theme), "AFK screen in the " .. ns.ClassName() .. "'s style: " .. tostring(s and s.title.text))
  local first = s.rowsShown[1] and s.rowsShown[1][1]
  ok(first and first ~= "Gold" or MOCK_CLASS == "HUNTER", "a " .. ns.ClassName() .. "'s own things first: " .. tostring(first))
  for _ = 1, 10 do tick(0.05) end
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player")
  for _ = 1, 25 do tick(0.05) end -- (it fades out into the world)
  ok(not s:IsShown() and #errors == 0, "and back, cleanly " .. table.concat(errors, " | "))
end
-- the AFK screen's look: Classic unless chosen; Noir is a rogue's; Frontier waits for its paintings
do
  local FS = ns.AFKFrontier.SCENES
  local arts = { FS.cabin.art, FS.campfire.art, FS.cabin.painted.art, FS.campfire.painted.art }
  FS.cabin.art, FS.campfire.art, FS.cabin.painted.art, FS.campfire.painted.art = nil, nil, nil, nil -- (before they came)
  ns.charDB.afkLook = nil
  ok(ns.AFKLook() == "classic", "AFK look: a " .. ns.ClassName() .. " starts on Classic")
  SlashCmdList.STEALTHUI("afk look noir")
  ok(ns.charDB.afkLook == nil and ns.AFKLook() == "classic", "AFK look: Noir is a rogue's look")
  SlashCmdList.STEALTHUI("afk look frontier")
  ok(ns.AFKLook() == "frontier" and ns.AFKLookStatus():find("paintings not added yet", 1, true), "AFK look: Frontier, any class")
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local s = SCUI_AFKScreen
  ok(s:IsShown() and s.stage:IsShown() and s.frontier == nil, "AFK look Frontier without paintings: the classic " .. ns.ClassName() .. " screen")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player")
  for _ = 1, 25 do tick(0.05) end
  ok(not s:IsShown() and #errors == 0, "and back, cleanly " .. table.concat(errors, " | "))
  printed = {}
  SlashCmdList.STEALTHUI("afk test office")
  ok(s:IsShown() and s.noir == nil and s.stage:IsShown() and table.concat(printed, " "):find("rogue's look", 1, true),
    "AFK preview of a noir scene: a rogue's, so your own screen")
  SlashCmdList.STEALTHUI("afk test")
  for _ = 1, 25 do tick(0.05) end
  ns.charDB.afkLook = nil
  FS.cabin.art, FS.campfire.art, FS.cabin.painted.art, FS.campfire.painted.art = unpack(arts)
end
if MOCK_CLASS == "DRUID" then
  ok(ns.WardrobeAdd("stealth", "|Hitem:7030::::|h[Boots]|h") ~= false, "druids have a Stealth set (Prowl)")
else
  ok(ns.WardrobeAdd("stealth", "|Hitem:7030::::|h[Boots]|h") == false, "no Stealth set for a " .. ns.ClassName())
end
local fallback = ({ MAGE = "arcane", PRIEST = "holy", WARRIOR = "physical", DRUID = "nature", WARLOCK = "shadow",
  PALADIN = "holy", SHAMAN = "nature", HUNTER = "physical" })[MOCK_CLASS]
ok(ns.SpellSchool("Some Unknown Spell") == fallback, "unknown spells get the class element: " .. fallback)
printed = {}
SlashCmdList.STEALTHUI("help")
ok(not table.concat(printed, "\n"):find("ledger"), "help has no ledger")

-- the bar: what's on it now
local function Bar()
  ns.KitRefresh()
  local jobs = {}
  for i = 1, 10 do
    local b = _G["SCUI_KitButton" .. i]
    if b and b.shown and b.job then table.insert(jobs, { key = b.tool.key, macro = b.attrs.macrotext, badge = b.badge.text, tip = b.job.tip, menu = b.job.menu }) end
  end
  return jobs
end
local function Find(key) for _, j in ipairs(Bar()) do if j.key == key then return j end end end
-- a fight: the bar arms itself just before the lockdown, and is left alone during it
local function KitButton(key)
  for i = 1, 10 do
    local b = _G["SCUI_KitButton" .. i]
    if b and b.tool and b.tool.key == key and (b.shown or (stateDrivers[b] and stateDrivers[b].visibility)) then return b end
  end
end
local function Lock(on) combat = on; InCombatLockdown = function() return combat end end
local function FightStart() Lock(false); fire("PLAYER_REGEN_DISABLED"); if SCUI_ClassKit then guardKitFrames() end; Lock(true) end
local function FightEnd() Lock(false); fire("PLAYER_REGEN_ENABLED"); runTimers() end
ok(#Bar() == 0, "nothing to do: no bar")
ok(not SCUI_ClassKit or not SCUI_ClassKit.shown, "bar hidden when empty")

if MOCK_CLASS == "MAGE" then
  learn(1459, "Arcane Intellect", "Rank 1"); learn(1460, "Arcane Intellect", "Rank 2"); learn(1461, "Arcane Intellect", "Rank 3")
  learn(10156, "Arcane Intellect", "Rank 4"); learn(10157, "Arcane Intellect", "Rank 5")
  learn(10140, "Conjure Water", "Rank 7"); learn(28612, "Conjure Food", "Rank 7"); learn(10054, "Conjure Mana Ruby")
  learn(10220, "Ice Armor", "Rank 4"); learn(999001, "Comprehend Scroll")
  knownNames["Arcane Intellect"] = 10157
  itemCounts[8079] = 5
  units.party1 = { name = "Brakka", level = 20, power = 1, class = "WARRIOR", auras = {}, party = true }
  units.party2 = { name = "Lumi", level = 30, power = 0, class = "PRIEST", auras = {}, party = true }
  units.target = { name = "Stranger", level = 50, power = 0, class = "MAGE", auras = {} }
  bags[3] = { itemID = 777001, stackCount = 2, hyperlink = "|cffffffff|Hitem:777001::::|h[Scroll: KWYJIBO]|h|r", iconFileID = 1 }
  local b = Find("buffs")
  ok(b and b.macro == "/cast [@target] Arcane Intellect(Rank 5)", "AI rank 5 on the level 50 stranger: " .. tostring(b and b.macro))
  ok(b.badge == "3", "3 people need it (you, the stranger, the priest — not the warrior): " .. tostring(b.badge))
  units.target.auras[1] = aura("Arcane Intellect", 10157, 1800)
  units.player.auras[1] = aura("Arcane Brilliance", 23028, 3600)
  b = Find("buffs")
  ok(b and b.macro == "/cast [@party2] Arcane Intellect(Rank 3)", "level 30 gets rank 3 (rank 4 is level 42): " .. tostring(b and b.macro))
  units.party2.auras[1] = aura("Arcane Intellect", 1460, 1800)
  b = Find("buffs")
  ok(b and b.macro:find("Rank 3") and table.concat(b.tip, " "):find("lower rank"), "rank 2 gets upgraded to rank 3")
  units.party2.auras[1] = aura("Arcane Intellect", 1461, 1800)
  ok(not Find("buffs"), "everyone buffed: button gone")
  units.party2.auras[1] = aura("Arcane Intellect", 1461, 100)
  ok(Find("buffs"), "running low: rebuff")
  units.party2.auras[1] = aura("Arcane Intellect", 1461, 1800)
  units.party2.far = true; units.party2.auras = {}
  ok(not Find("buffs"), "out of range: waits")
  units.party2.far = nil; units.party2.auras[1] = aura("Arcane Intellect", 1461, 1800)
  local w = Find("water")
  ok(w and w.macro == "/cast Conjure Water" and w.badge == "5", "conjure water (5 of 40)")
  ok(Find("food") and Find("food").macro == "/cast Conjure Food", "conjure food")
  ok(Find("gem") and Find("gem").macro == "/cast Conjure Mana Ruby", "mana gem")
  ok(Find("armor") and Find("armor").macro == "/cast Ice Armor", "Ice Armor reminder")
  local s = Find("scroll")
  ok(s and s.macro == "/cast Comprehend Scroll\n/use 0 3" and s.badge == "2", "decipher scroll in bag 0 slot 3")
  itemCounts[8079] = 40
  ok(not Find("water"), "enough water: button gone")
  SlashCmdList.STEALTHUI("kit water 60")
  ok(Find("water"), "/stealthui kit water 60")
  -- right-click snoozes
  local btn
  for i = 1, 10 do local x = _G["SCUI_KitButton" .. i]; if x.shown and x.tool.key == "water" then btn = x end end
  scripts[btn].PostClick(btn, "RightButton")
  ok(not Find("water"), "right-click hides it for now")
  SlashCmdList.STEALTHUI("kit wake")
  ok(Find("water"), "kit wake")
  SlashCmdList.STEALTHUI("kit tool water")
  ok(not Find("water"), "kit tool water turns it off")
  -- combat: nothing changes
  combat = true; InCombatLockdown = function() return true end
  itemCounts[8079] = 0; SlashCmdList.STEALTHUI("kit tool water")
  ok(btn.attrs.macrotext ~= nil, "no changes in combat")
  combat = false; InCombatLockdown = function() return false end
  bags[3] = nil
  ok(not Find("scroll"), "no scrolls left")
elseif MOCK_CLASS == "WARLOCK" then
  learn(11730, "Create Healthstone (Major)"); learn(20757, "Create Soulstone (Major)"); learn(697, "Summon Voidwalker")
  learn(688, "Summon Imp"); learn(11735, "Demon Armor", "Rank 5")
  itemCounts[6265] = 3
  ok(Find("healthstone") and Find("healthstone").macro == "/cast Create Healthstone (Major)" and Find("healthstone").badge == "3", "healthstone with 3 shards")
  ok(Find("soulstone") and Find("soulstone").macro == "/cast Create Soulstone (Major)", "create soulstone")
  local d = Find("demon")
  ok(d and d.menu and d.menu[1].macro == "/cast Summon Voidwalker" and d.menu[1].current and d.menu[2].macro == "/cast Summon Imp",
    "demon menu: Voidwalker (current) and Imp")
  ok(Find("demonarmor") and Find("demonarmor").macro == "/cast Demon Armor", "demon armor")
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 688)
  ok(Find("demon").menu[1].macro == "/cast Summon Imp", "remembers the imp")
  itemCounts[9421] = 1; itemCounts[16896] = 1
  ok(not Find("healthstone") and not Find("soulstone"), "stones made: buttons gone")
  local u = Find("usesoulstone")
  ok(u and u.macro == "/use [@target,help,nodead][@player] item:16896", "use soulstone")
  units.player.auras[1] = aura("Soulstone Resurrection", 20763, 1800, true)
  ok(not Find("usesoulstone"), "soulstone already out")
  itemCounts[6265] = 0; itemCounts[9421] = 0
  ok(not Find("healthstone"), "no shards: no healthstone button")
  ok(Find("demon").macro == "/cast Summon Imp" and not Find("demon").menu, "no shards: only the imp, cast straight away")
  -- demons in combat: the button is armed before the fight, and the game shows it when the demon dies
  itemCounts[6265] = 3
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 697)
  units.pet = { name = "Vox", level = 60, auras = {} }
  ok(not Find("demon"), "demon out: no demon button")
  FightStart()
  local b = KitButton("demon")
  ok(b and b.attrs.macrotext == "/cast Summon Voidwalker" and b.attrs.type == "macro",
    "fight starts: demon button armed with your Voidwalker: " .. tostring(b and b.attrs.macrotext))
  ok(b and stateDrivers[b] and stateDrivers[b].visibility == "[@player,dead] hide; [nopet] show; [@pet,dead] show; hide", "the game shows it (not while you're dead) when you have no demon or it's dead")
  ok(b and not (attrDrivers[b] and attrDrivers[b].type), "armed: not switched off in combat")
  ok(b and b.alpha == 1 and SCUI_ClassKit.alpha == 1, "armed button at full strength in combat")
  local hs = KitButton("healthstone")
  ok(hs and hs.alpha < 0.5 and attrDrivers[hs].type == "[combat] none; macro", "other buttons still step back and do nothing in combat")
  ok(not (stateDrivers[SCUI_ClassKit] and stateDrivers[SCUI_ClassKit].visibility), "bar has other buttons: it stays shown")
  units.pet.dead = true
  fire("UNIT_PET", "player"); fire("UNIT_HEALTH", "pet"); fire("BAG_UPDATE_DELAYED"); runTimers(); runTickers(1)
  printed = {}
  scripts[b].PostClick(b, "LeftButton", false); scripts[b].PostClick(b, "RightButton", false)
  ok(table.concat(printed, " "):find("after this fight"), "right-click in a fight: hidden after this fight " .. table.concat(printed, " "))
  ok(#errors == 0, "demon dies mid-fight: nothing protected touched in combat " .. table.concat(errors, " | "))
  FightEnd()
  ok(activeStateDrivers() == 0, "fight over: drivers removed")
  ok(attrDrivers[b].type == "[combat] none; macro", "and the button back to its usual combat switch")
  SlashCmdList.STEALTHUI("kit wake") -- (the right-click above snoozed it)
  ok(Find("demon") and Find("demon").menu, "out of combat the demon button is back to normal (with its choices)")
  -- a tool whose combat form breaks: reported once, not every fight
  local boomOn = true
  ns.Kit.Register({ key = "boomtest", name = "Boom", check = function() end, combat = function() if boomOn then error("boom in combat form") end end })
  local before = #errors
  FightStart(); FightEnd(); FightStart(); FightEnd()
  local booms = 0
  for i = #errors, before + 1, -1 do if errors[i]:find("boom in combat form") then booms = booms + 1; table.remove(errors, i) end end
  ok(booms == 1, "a broken combat form is reported once: " .. booms)
  boomOn = false
  units.pet.dead = false; itemCounts[6265] = 0
  FightStart()
  b = KitButton("demon")
  ok(b and b.attrs.macrotext == "/cast Summon Imp", "no shards: the Imp is armed: " .. tostring(b and b.attrs.macrotext))
  FightEnd()
  units.pet = nil
elseif MOCK_CLASS == "PRIEST" then
  for i, id in ipairs({ 1243, 1244, 1245, 2791, 10937, 10938 }) do learn(id, "Power Word: Fortitude", "Rank " .. i) end
  learn(10952, "Inner Fire", "Rank 6"); learn(20770, "Resurrection", "Rank 5")
  units.party1 = { name = "Brakka", level = 8, power = 1, class = "WARRIOR", auras = {}, party = true }
  units.player.auras[1] = aura("Prayer of Fortitude", 21564, 3600)
  local b = Find("buffs")
  ok(b and b.macro == "/cast [@party1] Power Word: Fortitude(Rank 2)", "level 8 warrior gets Fortitude rank 2 (level 12): " .. tostring(b and b.macro))
  ok(Find("innerfire") and Find("innerfire").macro == "/cast Inner Fire", "inner fire")
  units.party1.dead = true
  local r = Find("res")
  ok(r and r.macro == "/cast [@party1] Resurrection", "resurrect party1")
  ok(not Find("buffs"), "no buffing the dead")
  printed = {}
  SlashCmdList.STEALTHUI("buffs")
  ok(table.concat(printed, " "):find("Shadow Protection"), "buffs list")
  SlashCmdList.STEALTHUI("buffs fortitude")
  ok(ns.db.buffs.skip["Power Word: Fortitude"], "buffs <name> toggles")
elseif MOCK_CLASS == "PALADIN" then
  learn(19742, "Blessing of Wisdom", "Rank 1"); learn(19740, "Blessing of Might", "Rank 1"); learn(19834, "Blessing of Might", "Rank 2")
  learn(465, "Devotion Aura", "Rank 1"); learn(7328, "Redemption", "Rank 1")
  units.party1 = { name = "Brakka", level = 20, power = 1, class = "WARRIOR", auras = {}, party = true }
  units.party2 = { name = "Lumi", level = 20, power = 0, class = "PRIEST", auras = {}, party = true }
  units.player.auras[1] = aura("Blessing of Wisdom", 19742, 300, true)
  local b = Find("buffs")
  ok(b and b.macro == "/cast [@party1] Blessing of Might(Rank 2)", "warrior gets Might: " .. tostring(b and b.macro))
  units.party1.auras[1] = aura("Blessing of Might", 19834, 300, true)
  b = Find("buffs")
  ok(b and b.macro == "/cast [@party2] Blessing of Wisdom(Rank 1)", "priest gets Wisdom: " .. tostring(b and b.macro))
  ok(Find("aura") and Find("aura").macro == "/cast Devotion Aura", "aura reminder")
  units.player.auras[2] = aura("Retribution Aura", 7294, nil, true)
  ok(not Find("aura"), "aura on")
elseif MOCK_CLASS == "SHAMAN" then
  learn(324, "Lightning Shield", "Rank 1"); learn(8017, "Rockbiter Weapon", "Rank 1"); learn(2008, "Ancestral Spirit", "Rank 1")
  equipped[16] = "|cffffffff|Hitem:7010::::|h[Axe]|h|r"
  C_Item.GetItemInfoInstant = function(id) if id == 7010 then return id, "Weapon", "Axe", "INVTYPE_WEAPON", 1, 2, 0 end end
  ok(Find("shield") and Find("shield").macro == "/cast Lightning Shield", "lightning shield")
  ok(Find("imbue") and Find("imbue").macro == "/cast Rockbiter Weapon", "rockbiter")
  lureLeftMs = 200000
  ok(not Find("imbue"), "imbued: gone")
elseif MOCK_CLASS == "HUNTER" then
  learn(883, "Call Pet"); learn(982, "Revive Pet"); learn(136, "Mend Pet", "Rank 1"); learn(13165, "Aspect of the Hawk", "Rank 1")
  local p = Find("pet")
  ok(p and p.macro:find("Call Pet") and p.macro:find("Revive Pet"), "call or revive pet")
  ok(Find("aspect") and Find("aspect").macro == "/cast Aspect of the Hawk", "aspect")
  units.pet = { name = "Kitty", level = 60, auras = {} }
  UnitHealth = function(u) return u == "pet" and 30 or 50 end; UnitHealthMax = function() return 100 end
  ok(Find("pet") and Find("pet").macro == "/cast Mend Pet", "mend hurt pet")
  -- the pet in combat: call it, or revive it if it died
  UnitHealth = function() return 100 end
  units.player.auras[1] = aura("Aspect of the Hawk", 13165, nil, true)
  Bar()
  ok(not SCUI_ClassKit.shown, "pet out and healthy, aspect on: nothing to do, no bar")
  FightStart()
  local b = KitButton("pet")
  ok(b and b.attrs.macrotext == "/cast [@pet,dead] Revive Pet; [nopet] Call Pet\n/cast [nopet] Revive Pet",
    "fight starts: pet button armed (revive a dead pet, else call it): " .. tostring(b and b.attrs.macrotext))
  ok(b and stateDrivers[b].visibility == "[@player,dead] hide; [nopet] show; [@pet,dead] show; hide", "shown only when the pet is gone or dead")
  ok(stateDrivers[SCUI_ClassKit] and stateDrivers[SCUI_ClassKit].visibility == "[@player,dead] hide; [nopet] show; [@pet,dead] show; hide",
    "nothing else on the bar: the bar shows with it")
  units.pet.dead = true; fire("UNIT_PET", "player"); runTimers(); runTickers(1)
  ok(#errors == 0, "pet dies mid-fight: nothing protected touched " .. table.concat(errors, " | "))
  FightEnd()
  ok(activeStateDrivers() == 0 and Find("pet"), "fight over: drivers gone, the normal pet button back")
  units.pet = nil
elseif MOCK_CLASS == "WARRIOR" then
  learn(6673, "Battle Shout", "Rank 1")
  UnitPower = function() return 5 end
  ok(not Find("shout"), "no rage: no shout")
  UnitPower = function() return 20 end
  ok(Find("shout") and Find("shout").macro == "/cast Battle Shout", "battle shout")
elseif MOCK_CLASS == "DRUID" then
  for i, id in ipairs({ 1126, 5232, 6756, 5234, 8907, 9884, 9885 }) do learn(id, "Mark of the Wild", "Rank " .. i) end
  local b = Find("buffs")
  ok(b and b.macro == "/cast [@player] Mark of the Wild(Rank 7)", "mark of the wild on yourself")
end

-- classes without combat buttons: a fight changes nothing on the bar
if MOCK_CLASS ~= "WARLOCK" and MOCK_CLASS ~= "HUNTER" then
  FightStart()
  ok(activeStateDrivers() == 0, "no " .. ns.ClassName() .. " button is armed for combat")
  FightEnd()
end

-- Nightfall: a pop-up around your character while Shadow Trance makes your next Shadow Bolt instant
if MOCK_CLASS ~= "WARLOCK" then
  ok(not ns.moduleLoaded.Nightfall and ns.Nightfall == nil and SCUI_Nightfall == nil, "no Nightfall pop-up for a " .. ns.ClassName())
else
  local N, f = ns.Nightfall, SCUI_Nightfall
  ok(ns.moduleLoaded.Nightfall and N and f, "Nightfall pop-up loaded for a warlock")
  ok(not f:IsShown() and f:GetScript("OnUpdate") == nil, "Nightfall: hidden, and nothing runs every frame")
  do -- the mist is sized to the character's race: a gnome gets a smaller one than a night elf
    local real = UnitRace
    N.Layout(); local tall = N.L.u
    UnitRace = function() return "Gnome", "Gnome" end
    N.Layout(); local small = N.L.u
    UnitRace = real; N.Layout()
    ok(small < tall * 0.6 and small > 0, "Nightfall: a gnome's mist is smaller (" .. math.floor(small) .. " vs " .. math.floor(tall) .. ")")
  end
  learn(25307, "Shadow Bolt", "Rank 10")
  local trance = { name = "Shadow Trance", spellId = 17941, icon = 136223 }
  local auraList, sbCast, restricted, byIdCalls = {}, 3.0, false, 0
  C_UnitAuras = {
    GetPlayerAuraBySpellID = function(id)
      byIdCalls = byIdCalls + 1
      if restricted then error("restricted in combat") end
      for _, a in ipairs(auraList) do if not issecretvalue(a.spellId) and a.spellId == id then return a end end end,
    GetAuraDataByIndex = function(u, i) byIndexCalls = (byIndexCalls or 0) + 1; return u == "player" and auraList[i] or nil end,
  }
  local spellInfo = C_Spell.GetSpellInfo
  C_Spell.GetSpellInfo = function(name)
    if name == "Shadow Bolt" or name == 25307 then return { spellID = 25307, name = "Shadow Bolt", castTime = sbCast } end
    return spellInfo(name)
  end
  local function Played(file) for _, p in ipairs(played) do if p:find(file, 1, true) then return true end end end
  local function Settle(s) for _ = 1, math.floor((s or 1) / 0.05 + 0.5) do clock = clock + 0.05; tick(0.05) end end
  local function Proc(a) trance.expirationTime = GetTime() + 10; auraList = { a or trance }; fire("UNIT_AURA", "player") end
  local function Gone() auraList = {}; fire("UNIT_AURA", "player") end

  -- a proc: it bursts in with a whoosh, then loops
  played = {}
  ns.db.nightfall.volume = 0.5
  Proc()
  ok(f:IsShown() and N.state == "in" and f:GetScript("OnUpdate") ~= nil, "Nightfall proc: the pop-up bursts in")
  ok(Played("nightfall_proc_50.ogg"), "Nightfall proc: its whoosh, at half volume")
  Settle(0.6)
  ok(N.state == "loop" and f:GetAlpha() > 0.5, "Nightfall: then pulses while it lasts")
  -- your instant Shadow Bolt uses it: a quick fade, then nothing per frame
  Gone()
  ok(N.state == "out", "Nightfall used: it fades")
  Settle(0.6)
  ok(not f:IsShown() and N.state == nil and f:GetScript("OnUpdate") == nil, "Nightfall used: hidden, no per-frame work")
  -- volume all the way down: silent
  played = {}
  ns.db.nightfall.volume = 0
  Proc(); Settle(0.5)
  ok(f:IsShown() and not Played("nightfall_proc"), "Nightfall volume at 0: shown, silent")
  Gone(); Settle(0.6)
  ns.db.nightfall.volume = 0.5
  -- an aura seen on a Shadow Bolt cast ends it even before the buff list updates
  Proc(); Settle(0.5)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 25307)
  ok(N.state == "out", "Nightfall: an instant Shadow Bolt ends it")
  Gone(); Settle(0.6)

  -- in a fight the game can hide every buff's details: no errors, and Shadow Bolt's cast time tells
  restricted = true
  local hidden = { name = SECRET, spellId = SECRET, icon = SECRET, expirationTime = SECRET, duration = SECRET }
  sbCast = 0
  auraList = { hidden }; fire("UNIT_AURA", "player")
  ok(f:IsShown() and N.source == "cast time" and #errors == 0, "Nightfall, buffs hidden: seen from the instant Shadow Bolt " .. table.concat(errors, " | "))
  sbCast = 3.0; fire("UNIT_AURA", "player")
  ok(N.state == "out", "Nightfall, buffs hidden: Shadow Bolt back to its cast time ends it")
  Settle(0.6)
  -- nothing readable at all: it never guesses on, never errors, and doesn't stay up forever
  sbCast = 0; fire("UNIT_AURA", "player"); Settle(0.5)
  sbCast = SECRET; fire("UNIT_AURA", "player")
  ok(f:IsShown() and #errors == 0, "Nightfall, everything hidden: it keeps what it last saw")
  Settle(11)
  ok(not f:IsShown() and f:GetScript("OnUpdate") == nil, "Nightfall, everything hidden: gone after Shadow Trance's 10 seconds")
  fire("UNIT_AURA", "player")
  ok(not f:IsShown(), "Nightfall, everything hidden: never comes on from nothing")
  -- the game's own glow on Shadow Bolt says so too
  fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 25307)
  ok(f:IsShown(), "Nightfall: the game lighting up Shadow Bolt shows it")
  fire("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 25307)
  ok(N.state == "out", "Nightfall: and the glow going ends it")
  Settle(0.6)
  fire("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", SECRET); fire("SPELL_ACTIVATION_OVERLAY_SHOW", SECRET, SECRET, SECRET)
  ok(not f:IsShown() and #errors == 0, "Nightfall: hidden spell numbers in the game's events change nothing")
  restricted = false
  auraList = {}; sbCast = 3.0; fire("UNIT_AURA", "player"); Settle(0.6)

  -- a fight can drop Shadow Trance from the list addons see: an instant Shadow Bolt still shows it
  sbCast = 0; fire("UNIT_AURA", "player")
  ok(f:IsShown() and N.source == "cast time", "Nightfall: buff not listed, but Shadow Bolt is instant: shown")
  sbCast = 3.0; fire("UNIT_AURA", "player"); Settle(0.6)
  ok(not f:IsShown(), "Nightfall: and Shadow Bolt's cast time back: gone")

  -- the game answers plainly that Shadow Trance isn't on: no need to go through every buff
  auraList = { { name = "Demon Armor", spellId = 11735 } }; byIndexCalls = 0; fire("UNIT_AURA", "player")
  ok(byIndexCalls == 0, "Nightfall: Shadow Trance plainly not on: the buffs aren't gone through one by one")
  auraList = {}
  -- a buff end time already past (or 0) never makes it look again every frame
  local stale = { name = "Shadow Trance", spellId = 17941, icon = 136223, expirationTime = GetTime() - 1 }
  auraList = { stale }; fire("UNIT_AURA", "player")
  byIdCalls = 0; Settle(1)
  ok(f:IsShown() and byIdCalls <= 6, "Nightfall: an end time in the past: looked at a few times a second, not every frame (" .. byIdCalls .. ")")
  stale.expirationTime = 0; fire("UNIT_AURA", "player")
  byIdCalls = 0; Settle(1)
  ok(f:IsShown() and byIdCalls <= 6 and N.endsAt == nil, "Nightfall: an end time of 0 is no end time (" .. byIdCalls .. ")")
  Gone(); Settle(0.6)

  -- the buff list a moment behind your Shadow Bolt: if it comes back, quietly, no second burst
  Proc(); Settle(0.5)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 25307)
  played = {}
  Settle(0.4); runTimers()
  ok(f:IsShown() and N.soft and not Played("nightfall_proc"), "Nightfall: back within a second of a Shadow Bolt: quiet, no burst")
  Settle(0.5)
  Gone(); Settle(0.6)

  -- the game's own spell alert for Shadow Trance: ours steps aside, so it's never doubled
  cvars.displaySpellActivationOverlays = "1"
  fire("SPELL_ACTIVATION_OVERLAY_SHOW", 17941, 449486, "LEFT", 1, 255, 255, 255)
  Proc()
  ok(not f:IsShown() and N.on, "Nightfall: the game's own spell alert is up, so ours stays hidden")
  fire("SPELL_ACTIVATION_OVERLAY_HIDE", 17941)
  ok(f:IsShown(), "Nightfall: the game's alert gone while it lasts: ours comes")
  fire("SPELL_ACTIVATION_OVERLAY_SHOW", 17941, 449486, "LEFT", 1, 255, 255, 255)
  ok(N.state == "out", "Nightfall: the game's alert back: ours steps aside")
  Settle(0.6)
  ns.db.nightfall.deferToGame = false; N.Check()
  ok(f:IsShown(), "Nightfall: set to show beside the game's: both")
  ns.db.nightfall.deferToGame = true; N.Check(); Settle(0.6)
  cvars.displaySpellActivationOverlays = "0"; N.Check()
  ok(f:IsShown(), "Nightfall: the game's spell alerts switched off: ours shows")
  fire("SPELL_ACTIVATION_OVERLAY_HIDE"); Gone(); Settle(0.6)
  cvars.displaySpellActivationOverlays = "1"
  -- the game's alert never sticks: a hidden spell number when it goes, a loading screen, or the buff ending
  fire("SPELL_ACTIVATION_OVERLAY_SHOW", 17941); Proc()
  ok(not f:IsShown(), "Nightfall: (the game's alert up)")
  fire("SPELL_ACTIVATION_OVERLAY_HIDE", SECRET)
  ok(f:IsShown(), "Nightfall: the game's alert gone with a hidden spell number: ours comes")
  Gone(); Settle(0.6)
  fire("SPELL_ACTIVATION_OVERLAY_SHOW", 17941); fire("PLAYER_ENTERING_WORLD", false, true); Proc()
  ok(f:IsShown(), "Nightfall: a loading screen clears the game's alert")
  Gone(); Settle(0.6)
  fire("SPELL_ACTIVATION_OVERLAY_SHOW", 17941); Proc()
  ok(not f:IsShown(), "Nightfall: (the game's alert up again)")
  Gone(); Settle(0.6); Proc()
  ok(f:IsShown(), "Nightfall: the buff ended without the game saying its alert went: the next proc shows ours")
  Gone(); Settle(0.6)
  cvars.displaySpellActivationOverlays = nil

  -- the module switched off in settings: it goes quiet straight away
  ns.db.nightfall.enabled = false
  Proc()
  ok(not f:IsShown(), "Nightfall switched off: nothing shows")
  Gone(); ns.db.nightfall.enabled = true

  -- size and place: follow the settings, sized to the screen
  N.Layout(); local size0, rx0 = N.L.size, N.L.rx
  ns.db.nightfall.size = 1.5; N.Layout()
  ok(N.L.size > size0 * 1.4, "Nightfall: the size setting makes it bigger")
  ns.db.nightfall.size = 1; ns.db.nightfall.spread = 2; N.Layout()
  ok(N.L.rx > rx0 * 1.9 and math.abs(N.L.size - size0) < 1e-6, "Nightfall: spread makes the mist coil wider")
  ns.db.nightfall.spread = 1; N.Layout()

  -- the mist moves: puffs swirl round you, rise and turn; their flipbook frames advance and crossfade
  N.Test(); Settle(0.5)
  local p = N.puffs[1]
  local x1, rot1 = p.a.anchors[#p.a.anchors][4], p.rot
  local frames1 = {}
  for i, q in ipairs(N.puffs) do frames1[i] = q.frame end
  Settle(0.5)
  ok(p.a.anchors[#p.a.anchors][4] ~= x1 and p.rot ~= rot1, "Nightfall: the mist keeps moving (swirling, turning)")
  local advanced = 0
  for i, q in ipairs(N.puffs) do if q.frame ~= frames1[i] then advanced = advanced + 1 end end
  ok(advanced >= #N.puffs - 2, ("Nightfall: flipbook frames advance over time (%d of %d puffs)"):format(advanced, #N.puffs))
  -- the two crossfading frames together are exactly the puff's strength: no flicker at the frame rate
  local even, mixed = true, false
  for _, q in ipairs(N.puffs) do
    local A, B = q.a.alpha, q.b.alpha
    if A > 0.01 and B > 0.01 then mixed = true end
    local sum = q.kind[3] == "ADD" and (A + B) or (1 - (1 - A) * (1 - B))
    if math.abs(sum - math.min(q.alpha, 0.999)) > 1e-6 then even = false end
  end
  ok(mixed and even, "Nightfall: frames crossfade, and the pair adds up to one puff (added light and blended smoke)")
  -- turning is done in texture space and never reaches outside the puff's own cell
  local inside = true
  for c = 0, 15 do
    local x0, y0 = (c % 4) / 4, math.floor(c / 4) / 4
    for k = 0, 71 do
      local co = { N.CellCoords(c, k * math.pi / 36 + 0.013) }
      for n = 1, 8, 2 do
        if co[n] < x0 - 1e-9 or co[n] > x0 + 0.25 + 1e-9 or co[n + 1] < y0 - 1e-9 or co[n + 1] > y0 + 0.25 + 1e-9 then inside = false end
      end
    end
  end
  ok(inside and #p.a.texCoord == 8, "Nightfall: a turned puff's texture corners always stay inside its own cell")
  local wl, wr = N.wisps[1][1][1], N.wisps[2][1][1]
  local wc, wa = wl.texCoord[1], wl.alpha
  ok(wr.texCoord[1] > wr.texCoord[2] and wl.texCoord[1] < wl.texCoord[2], "Nightfall: the right wisps mirror the left")
  Settle(0.2)
  ok(wl.texCoord[1] ~= wc or math.abs(wl.alpha - wa) > 1e-4, "Nightfall: the wisps' smoke plays on")
  local dark, glow = 0, 0
  for _, q in ipairs(N.puffs) do if q.kind[3] == "BLEND" then dark = dark + 1 else glow = glow + 1 end end
  ok(dark >= 10 and glow >= 6 and #N.puffs * 2 <= 48, ("Nightfall: %d dark puffs, %d glowing ones"):format(dark, glow))
  -- consumed: it disperses outward and up, not just fading
  local function Spread()
    local sx, sy = 0, 0
    for _, q in ipairs(N.puffs) do local a = q.a.anchors[#q.a.anchors]; sx = sx + math.abs(a[4]); sy = sy + a[5] end
    return sx / #N.puffs, sy / #N.puffs
  end
  local bx, by = Spread()
  N.testUntil = clock; N.Check(true); Settle(0.3)
  local ax, ay = Spread()
  ok(N.state == "out" and ax > bx + 0.08 * N.L.u and ay > by + 0.08 * N.L.u,
    ("Nightfall: used, the mist disperses outward (%.1f -> %.1f) and up (%.1f -> %.1f)"):format(bx, ax, by, ay))
  -- back while it disperses: it gathers from where it is, no snap inward
  ns.db.nightfall.volume = 0
  N.Test(); Settle(0.0)
  N.testUntil = clock; N.Check(true); Settle(0.25)
  local ox = Spread()
  N.testUntil = nil; Proc(); Settle(0.05)
  local rx = Spread()
  ok(N.state == "in" and rx > ox * 0.85, ("Nightfall: back mid-dispersal, no snap inward (%.1f -> %.1f)"):format(ox, rx))
  Gone(); Settle(0.6)
  -- used mid-billow: it disperses from where it had got to, no snap outward
  Proc(); Settle(0.1)
  local mx = Spread()
  Gone(); Settle(0.05)
  local nx = Spread()
  ok(N.state == "out" and nx < mx * 1.45, ("Nightfall: used mid-billow, no snap outward (%.1f -> %.1f)"):format(mx, nx))
  Settle(0.6)
  ns.db.nightfall.volume = 0.5
  -- the Test button in its settings plays it, out of combat, then it fades by itself
  ns.OpenSettings("Nightfall")
  local test
  for _, w in ipairs(SCUI_ModulesWindow.pane.widgets) do
    if w.kind == "Button" and type(w.text) == "string" and w.text:find("Test", 1, true) then test = w end
  end
  ok(test ~= nil, "Nightfall: a Test button in its settings")
  played = {}
  if test then scripts[test].OnClick(test) end
  ok(f:IsShown() and N.source == "test" and Played("nightfall_proc"), "Nightfall Test: plays the pop-up and its sound")
  Settle(6)
  ok(not f:IsShown() and f:GetScript("OnUpdate") == nil, "Nightfall Test: fades by itself")
  SCUI_ModulesWindow:Hide()
  C_Spell.GetSpellInfo = spellInfo
  C_UnitAuras = { GetAuraDataByIndex = function(u, i) return units[u] and units[u].auras[i] end }
end

-- every settings button for this class runs without an error (buffs, tools, conjure amounts)
do
  local clicked, buffButtons = 0, 0
  for _, m in ipairs(ns.MODULE_INFO) do
    ns.OpenSettings(m.key)
    for _, w in ipairs(SCUI_ModulesWindow.pane.widgets) do
      if w.kind == "Button" and scripts[w] and scripts[w].OnClick then
        if m.key == "Buffs" and w.labelFn then buffButtons = buffButtons + 1 end
        scripts[w].OnClick(w); clicked = clicked + 1
        if SCUI_Ask and SCUI_Ask:IsShown() then scripts[SCUI_Ask.cancel].OnClick(SCUI_Ask.cancel) end
      end
    end
  end
  runTimers()
  if ns.AFKScreenShown and ns.AFKScreenShown() then SlashCmdList.STEALTHUI("afk test") end
  SCUI_ModulesWindow:Hide()
  ok(clicked > 30, ("%d settings buttons clicked"):format(clicked))
  if ns.CLASS == "MAGE" or ns.CLASS == "PRIEST" or ns.CLASS == "DRUID" or ns.CLASS == "PALADIN" then
    ok(buffButtons > 0, ("an on/off button for each of your buffs (%d)"):format(buffButtons))
  end
end

ok(#errors == 0, "no errors " .. table.concat(errors, " | "))
return table.concat(results, "\n")
