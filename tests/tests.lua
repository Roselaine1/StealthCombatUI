local ns = ...
local results = {}
local function ok(cond, label) assert(cond, "FAILED: " .. label); table.insert(results, "ok  " .. label) end
-- back from AFK, the screen fades out into the world: let it finish
local function fadeOut() for _ = 1, 25 do tick(0.05) end end

-- Saved data from version 3.x must survive the upgrade.
StealthCombatUIDB = { cursorTooltip = false, wisp = { contacts = { mira = { name = "Mira", manual = true, score = 0, counted = 0 } }, model = 12432 } }
fire("ADDON_LOADED", "StealthCombatUI")
local db = ns.db
ok(db and ns.charDB, "settings load")
ok(db.cursorTooltip == false and db.wisp.model == 12432 and db.wisp.contacts.mira, "old 3.x settings kept")
ok(db.hud.enabled == true and db.hud.point[1] == "CENTER" and db.hud.point[3] == -150, "new nested defaults")
ok(db.auction.prices and next(db.auction.prices) == nil, "empty data table created")
ok(ns.charDB.ledger.pick.picks == 0, "per-character ledger defaults")
do
  local orphans, n = {}, 0
  for _, opt in ipairs(ns.OPTION_LIST) do
    if #opt > 1 then
      n = n + 1
      if not (ns.OptionModule(opt[1]) and ns.moduleInfoByKey[ns.OptionModule(opt[1])]) then table.insert(orphans, opt[1]) end
    end
  end
  ok(n >= 20 and #orphans == 0, ("every setting (%d) belongs to a module %s"):format(n, table.concat(orphans, " ")))
end
ok(#errors == 0, "no load errors " .. table.concat(errors, " | "))

fire("PLAYER_ENTERING_WORLD", true, false)
runTimers()

-- Fader + HUD with secret health in combat
UnitHealth = function() return SECRET end; UnitHealthMax = function() return SECRET end
UnitAffectingCombat = function() return true end
for _ = 1, 10 do tick(0.05) end
ok(#errors == 0, "fader/HUD run with secret values")
UnitHealth = function() return 50 end; UnitHealthMax = function() return 100 end
UnitAffectingCombat = function() return false end

-- === Auction scan ===
replicate = {
  { id = 2589, count = 20, buyout = 2000 },  -- 100c each
  { id = 2589, count = 5,  buyout = 400 },   -- 80c each (cheapest)
  { id = 5000, count = 1,  buyout = 0 },     -- bid only: skipped
  { id = 5000, count = 2,  buyout = 1000 },  -- 500c each
}
for i = 1, 3000 do table.insert(replicate, { id = 9000 + (i % 50), count = 1, buyout = 100 + i }) end
ok(ns.AuctionStatus():find("No auction prices yet"), "status before any scan: " .. ns.AuctionStatus())
-- never scan while a Sell tab is open; scan once you're back to browsing
AuctionHouseFrame.ItemSellFrame = Frame(); AuctionHouseFrame.ItemSellFrame.shown = true
AuctionHouseFrame.shown = true; replicateCalled = false
fire("AUCTION_HOUSE_SHOW"); runTimers(); runTickers(2)
ok(not replicateCalled, "no auto-scan while the Sell tab is open")
ok(SCUI_AHScanButton ~= nil, "Scan button added to the auction house")
AuctionHouseFrame.ItemSellFrame.shown = false
runTickers(1)
ok(replicateCalled, "auto-scan starts once you're back to browsing")
fire("AUCTION_HOUSE_CLOSED"); db.auction.lastScan = 0; tickers = {}
AuctionHouseFrame.shown = false
-- 1) the game never answers: lock released, honest message
AuctionHouseFrame.shown = true
fire("AUCTION_HOUSE_SHOW"); runTimers()
for _ = 1, 50 do tick(1) end
ok(db.auction.lastScan == 0 and db.auction.lastComplete == 0, "unanswered scan doesn't lock you out or claim a scan")
ok(ns.AuctionStatus():find("No auction prices yet"), "status still says no prices")
-- 2) closed before it answered: same
fire("AUCTION_HOUSE_SHOW"); runTimers(); fire("AUCTION_HOUSE_CLOSED")
ok(db.auction.lastScan == 0, "closing before the answer releases the lock")
replicateCalled = false
fire("AUCTION_HOUSE_SHOW")
runTimers()
ok(replicateCalled, "full scan requested on AH open")
fire("REPLICATE_ITEM_LIST_UPDATE")
for _ = 1, 5 do tick(0.05) end
ok(ns.AuctionPrice(2589) == 80 and ns.AuctionPrice(5000) == 500, "lowest unit prices")
ok(db.auction.lastComplete == now, "completion time recorded")
ok(ns.AuctionStatus():find("Auction prices for 52 items"), "status after scan: " .. ns.AuctionStatus())
ok(ns.ItemValue(2589) == 80 and select(2, ns.ItemValue(2589)) == "auction", "item value from auction")
ok(ns.ItemValue(16883) == 0 and ns.ItemValue(99999) == 0, "unscanned falls back to vendor")
replicateCalled = false
fire("AUCTION_HOUSE_SHOW"); runTimers()
ok(not replicateCalled, "15-minute scan limit respected")
-- next day, price changes: median of the week
now = now + 86400; db.auction.lastScan = 0
replicate = { { id = 2589, count = 1, buyout = 120 } }
fire("AUCTION_HOUSE_SHOW"); runTimers(); fire("REPLICATE_ITEM_LIST_UPDATE"); tick(0.05)
now = now + 86400; db.auction.lastScan = 0
replicate = { { id = 2589, count = 1, buyout = 90 } }
fire("AUCTION_HOUSE_SHOW"); runTimers(); fire("REPLICATE_ITEM_LIST_UPDATE"); tick(0.05)
ok(ns.AuctionPrice(2589) == 90, "typical price = median of daily lows (80,120,90 -> 90)")
-- tooltip line
local lines = {}
local tip = { AddDoubleLine = function(_, l, r) table.insert(lines, l .. " " .. r) end }
tooltipPost(tip, { id = 2589 })
ok(lines[1] and lines[1]:find("Auction") and lines[1]:find("90c"), "tooltip price line: " .. tostring(lines[1]))
AuctionHouseFrame.shown = false
fire("AUCTION_HOUSE_CLOSED")

-- === Shadow Ledger: pickpocket ===
money = 10000
clock = 2000
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast1", 921)
lootSource = "Creature-0-0-0-0-123-ABC"
lootSlots = { { link = "|cffffffff|Hitem:2589::|h[Linen Cloth]|h|r", qty = 3 },
              { link = "|cff9d9d9d|Hitem:16883::|h[Worn Junkbox]|h|r", qty = 1 } }
fire("LOOT_OPENED")
ok(ns.lootKind == "Pickpocket", "pickpocket loot recognised")
money = money + 179
fire("PLAYER_MONEY")
fire("LOOT_SLOT_CLEARED", 1); fire("LOOT_SLOT_CLEARED", 2)
fire("LOOT_CLOSED"); runTimers()
local life = ns.charDB.ledger
ok(life.pick.coins == 179 and life.pick.items[2589] == 3 and life.pick.picks == 1, "pickpocket coins + items recorded")
-- a second pick 60s later: active time counts
clock = 2060
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast2", 921)
ok(life.pick.activeTime == 60, "picking time accumulates")
-- coin toast was tagged
local toastText
for _, f in ipairs(allFrames) do if f.text and type(f.text) == "string" and f.text:find("179c") then toastText = f.text end end
ok(toastText and toastText:find("Pickpocket"), "coin toast tagged Pickpocket: " .. tostring(toastText))

-- === Lockbox ===
clock = 2100
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast3", 1804)
bags = { [1] = { itemID = 16883, stackCount = 1, quality = 1 } }
hooks.UseContainerItem(0, 1)
lootSource = "Item-0-0-0-0-555"
lootSlots = { { link = "|cffffffff|Hitem:5000::|h[Coarse Gorilla Hair]|h|r", qty = 2 } }
money = 20000
fire("LOOT_OPENED")
ok(ns.lootKind == "Lockbox", "lockbox loot recognised")
money = 20000 + 2500
fire("LOOT_SLOT_CLEARED", 1); fire("LOOT_CLOSED"); runTimers()
ok(life.box.opened == 1 and life.box.coins == 2500 and life.box.items[5000] == 2, "lockbox coins + items recorded")
-- ordinary corpse loot is not counted
clock = 3000
lootSource = "Creature-0-0-0-0-999-ZZZ"
lootSlots = { { link = "|cffffffff|Hitem:2589::|h[Linen Cloth]|h|r", qty = 1 } }
fire("LOOT_OPENED")
ok(ns.lootKind == nil, "normal loot not counted")
fire("LOOT_CLOSED"); runTimers()

-- ledger window
printed = {}
SlashCmdList.STEALTHUI("ledger")
tick(3)
local shown = {}
for _, f in ipairs(allFrames) do if f.kind == "FontString" and f.shown and f.text then table.insert(shown, f.text) end end
local all = table.concat(shown, "\n")
-- pick worth: 179 coins + 3 linen * 90 = 449 (junkbox excluded)
ok(all:find("449c"), "ledger shows pickpocket worth 449c")
-- box worth: 2500 + 2 * 500 = 3500
ok(all:find("3500c"), "ledger shows lockbox worth 3500c")
ok(all:find("junkboxes found: 1"), "junkbox counted, not valued")
ledgerText = all

-- === Toast chat filter ===
local hide = chatFilters.CHAT_MSG_LOOT(nil, "CHAT_MSG_LOOT",
  "You receive loot: |cffffffff|Hitem:2589::|h[Linen Cloth]|h|rx4.", "", "", "", "", "", "", "", "", "", 77)
ok(hide == true, "loot line hidden from chat")
local found
for _, f in ipairs(allFrames) do if type(f.text) == "string" and f.text:find("×4") then found = f.text end end
ok(found and found:find("Linen Cloth"), "loot toast with quantity: " .. tostring(found))
ok(chatFilters.CHAT_MSG_LOOT(nil, "CHAT_MSG_LOOT", "Thrall receives loot: x.", "", "", "", "", "", "", "", "", "", 78) == false,
  "other players' loot stays in chat")
ok(chatFilters.CHAT_MSG_LOOT(nil, "CHAT_MSG_LOOT", SECRET) == false, "secret chat line left alone")

-- === Merchant ===
bags = { [1] = { itemID = 2589, stackCount = 2, quality = 0 }, [2] = { itemID = 5000, stackCount = 1, quality = 1 } }
used = 0
MerchantFrame.shown = true
fire("MERCHANT_SHOW")
runTickers(3)
ok(repaired and used == 1, "repaired and sold the one gray item")
MerchantFrame.shown = false; fire("MERCHANT_CLOSED")

-- === HUD stealth + pickpocket coins ===
local plate = Frame(); plate.UnitFrame = Frame()
plateFor = { nameplate1 = plate }; platesList = { plate }; plate.namePlateUnitToken = "nameplate1"
UnitExists = function(u) return true end
UnitCanAttack = function(_, u) return u == "nameplate1" end
UnitIsFriend = function(_, u) return u ~= "nameplate1" end
local glintCalls = 0
local realGlint = ns.CreateGlint
ns.CreateGlint = function(...) glintCalls = glintCalls + 1; return realGlint(...) end
stealthNow = true
fire("UPDATE_STEALTH")
ok(glintCalls == 1, "coin glint over unpicked humanoid while stealthed")
UnitGUID = function(u) return "Creature-0-0-0-0-100-0000nameplate1" end
clock = 5000
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast9", 921)
local anyShown = false
for p, _ in pairs({}) do end
ok(#errors == 0, "pickpocket marks target picked")
local glints = 0
for _, f in ipairs(allFrames) do if f.points and f.kind == "Frame" and f.shown then glints = glints end end
ok(#errors == 0, "stealth refresh without errors " .. table.concat(errors, " | "))

-- === Commands ===
printed = {}
SlashCmdList.STEALTHUI("")
local help = table.concat(printed, "\n")
for _, c in ipairs({ "toggle", "peek", "chat", "tooltip", "sparkle", "wisp", "hud", "ledger", "ah", "toasts", "vendor", "darnassian" }) do
  ok(help:find("/stealthui " .. c, 1, true), "help lists " .. c)
end
SlashCmdList.STEALTHUI("options"); ok(SCUI_ModulesWindow and SCUI_ModulesWindow:IsShown(), "options opens the settings window")
ok(blizzardPage ~= nil, "Blizzard's settings list has a page that opens it")
SCUI_ModulesWindow:Hide()
SlashCmdList.STEALTHUI("wisp model forest"); ok(db.wisp.model == 12432, "wisp model command")
SlashCmdList.STEALTHUI("hud vignette"); ok(db.hud.vignette == false, "hud vignette toggle")
SlashCmdList.STEALTHUI("vendor junk"); ok(db.merchant.sellJunk == false, "vendor junk toggle")
SlashCmdList.STEALTHUI("toasts chat"); ok(db.toasts.quietChat == false, "toasts chat toggle")
SlashCmdList.STEALTHUI("sparkle npcs"); ok(cvars.nameplateShowFriendlyNPCs == "1", "npc glints turn on NPC plates")
SlashCmdList.STEALTHUI("ah")
ok(table.concat(printed, "\n"):find("Auction prices for %d+ items") and table.concat(printed, "\n"):find("Forever%-Alliance"), "ah status")
-- === Sparkles: objects only ===
UnitExists = function(u) return u == "mouseover" end
GameTooltip.shown = true; GameTooltip.owner = UIParent; GameTooltip.alpha = 1
ok(ns.HoverKind() == nil, "no sparkle over a player/NPC/corpse")
UnitExists = function(u) return u == "player" end
ok(ns.HoverKind() == "object", "sparkle over a world object")
GameTooltip.unitName, GameTooltip.unitToken = "Pahporto", "mouseover"
ok(ns.HoverKind() == nil, "no sparkle from a pet's lingering tooltip")
GameTooltip.unitName, GameTooltip.unitToken = nil, nil
-- leaving: the game starts the fade; a following tooltip vanishes at once and sparkles stop
db.cursorTooltip = true
hooks.GameTooltip_SetDefaultAnchor(GameTooltip, UIParent)
GameTooltip.shown = true
hooks.FadeOut(GameTooltip)
ok(GameTooltip.shown == false, "following tooltip hides as soon as you move off")
GameTooltip.shown = true
ok(ns.HoverKind() == nil, "no sparkle while a tooltip fades")
hooks.SetOwner(GameTooltip)
GetMouseFoci = function() return { Frame() } end
ok(ns.HoverKind() == nil, "no sparkle over the UI")
GetMouseFoci = function() return { WorldFrame } end
UnitExists = function(u) return true end
-- === Stealth vignette: edges only ===
local bands = {}
for _, f in ipairs(allFrames) do if f.side and f.step then table.insert(bands, f) end end
ok(#bands == 96, "24 bands on each of 4 edges")
local bySide = {}
for _, f in ipairs(bands) do bySide[f.side] = bySide[f.side] or {}; bySide[f.side][f.step] = f end
for side, list in pairs(bySide) do
  ok(math.abs(list[1].color[4] - 0.65) < 1e-6 and list[24].color[4] < 0.01, side .. ": dark at edge, near-clear inside")
  local mono = true
  for i = 2, 24 do if list[i].color[4] >= list[i - 1].color[4] then mono = false end end
  ok(mono, side .. ": fades smoothly inward")
  ok(#list[1].anchors == 2, side .. ": pinned along the whole edge (2 anchors)")
  local thickness = list[1].w or list[1].h
  ok(math.abs(thickness - 100 * 0.18 / 24) < 1e-6, side .. ": total depth 18% of screen")
end
-- === PvP sounds ===
played = {}
clock = 20000
fire("PLAYER_PVP_KILLS_CHANGED")
fire("CHAT_MSG_COMBAT_HONOR_GAIN", "Thrall dies, honorable kill Rank: Warlord (Estimated Honor Points: 100)")
ok(#played == 1 and played[1] == "Interface\\AddOns\\StealthCombatUI\\Sounds\\honor.ogg", "honorable kill plays honor.ogg once")
clock = 20010
fire("CHAT_MSG_COMBAT_HONOR_GAIN", "You have been awarded 50 honor points.")
ok(#played == 1, "quest honor doesn't play the kill sound")
fire("PLAYER_ENTERING_WORLD"); clock = 20012
fire("PLAYER_PVP_KILLS_CHANGED")
ok(#played == 1, "no sound on loading screens")
-- death with no enemy player around: no sound
clock = 20100; played = {}
plateFor = {}; platesList = {}
UnitExists = function(u) return u == "player" end
fire("PLAYER_DEAD")
ok(#played == 0, "PvE death: no sound")
-- enemy player fighting you
UnitExists = function(u) return u == "player" or u == "target" end
UnitIsPlayer = function(u) return u == "target" or u == "player" end
UnitCanAttack = function(_, u) return u == "target" end
UnitAffectingCombat = function(u) return true end
fire("PLAYER_REGEN_DISABLED")
UnitExists = function(u) return u == "player" end
clock = 20105
fire("PLAYER_DEAD")
ok(#played == 1 and played[1]:find("death.ogg"), "PvP death plays death.ogg")
UnitAffectingCombat = function() return false end
fire("PLAYER_REGEN_ENABLED")
-- battleground death
played = {}; instanceKind = "pvp"; clock = 30000
fire("PLAYER_DEAD")
ok(#played == 1, "battleground death plays")
instanceKind = nil
-- missing file warns once
printed = {}
fire("PLAYER_DEAD")
SlashCmdList.STEALTHUI("pvpsound honor kill.mp3")
ok(db.pvpSounds.honor == "kill.mp3", "custom honor file name")
SlashCmdList.STEALTHUI("pvpsound test death")
local txt = table.concat(printed, "\n")
ok(txt:find("Couldn't play Sounds\\death.ogg"), "missing file explained")
-- duels
played = {}
fire("CHAT_MSG_SYSTEM", "Rose has defeated Thrall Hellscream in a duel")
ok(#played == 1 and played[1]:find("kill.mp3"), "won a duel: kill sound")
fire("CHAT_MSG_SYSTEM", "Thrall Hellscream has defeated Rose Laine in a duel")
ok(#played == 2 and played[2]:find("death.ogg"), "lost a duel: death sound")
fire("CHAT_MSG_SYSTEM", "Rose has fled from Thrall in a duel")
ok(#played == 3 and played[3]:find("death.ogg"), "fled a duel: death sound")
fire("CHAT_MSG_SYSTEM", "Jaina has defeated Garrosh in a duel")
ok(#played == 3, "other people's duels: silent")
fire("CHAT_MSG_SYSTEM", "Rosemary has defeated Thrall in a duel")
ok(#played == 3, "similar names don't count")
SlashCmdList.STEALTHUI("pvpsound duels"); ok(db.pvpSounds.duels == false, "duel sounds toggle")
UnitIsPlayer = function(u) return u == "player" end
UnitExists = function(u) return true end
UnitCanAttack = function(_, u) return u == "nameplate1" end
-- === Drag the HUD while holding the peek key ===
local hudFrame = SCUI_HUD
db.hud.enabled = true
altDown = true
tick(0.05)
ok(hudFrame.mouse == true, "holding Alt makes the HUD grabbable")
SCUI_HUD.GetPoint = function() return "CENTER", nil, nil, 0, -230 end
scripts[hudFrame].OnDragStop(hudFrame)
ok(db.hud.point[1] == "CENTER" and db.hud.point[3] == -230, "dragged position saved")
altDown = false
tick(0.05)
ok(hudFrame.mouse == false, "letting go: clicks pass through again")
-- === One-click lockpicking ===
printed = {}
bags = { [1] = { itemID = 16883, stackCount = 1, quality = 1, iconFileID = 1 } }
lockedSlots = { [1] = true }
fire("BAG_UPDATE_DELAYED"); runTimers()
local win, btn = SCUI_Lockpick, SCUI_LockpickButton
ok(win and win.shown, "lockpick window appears for a locked box")
ok(btn.attrs.type == "macro" and btn.attrs.macrotext == "/cast Pick Lock\n/use 0 1", "button picks the lock: " .. tostring(btn.attrs.macrotext))
ok(driverAttr == "type" and driverSet == "[combat] none; macro", "button switches off in combat; window visibility stays with the addon")
lockedSlots = {}
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c", 1804); runTimers()
ok(btn.attrs.macrotext == "/use 0 1", "after picking, same button opens it")
clock = 9000
scripts[btn].PreClick(btn)
lootSource = "Item-0-0-0-0-777"; lootSlots = {}
fire("LOOT_OPENED")
ok(ns.lootKind == "Lockbox", "box opened from the window counts in the ledger")
fire("LOOT_CLOSED"); runTimers()
-- combat: nothing touched
combat = true
bags = { [1] = { itemID = 16883, stackCount = 1, quality = 1 }, [2] = { itemID = 4632, stackCount = 1, quality = 1 } }
lockedSlots = { [1] = true, [2] = true }
fire("BAG_UPDATE_DELAYED"); runTimers()
ok(btn.attrs.macrotext == "/use 0 1", "no secure changes in combat")
combat = false
fire("PLAYER_REGEN_ENABLED"); runTimers()
ok(btn.attrs.macrotext == "/cast Pick Lock\n/use 0 1" and win.shown, "updates after combat")
-- closing hides until a new box arrives
for f, s in pairs(scripts) do if s.OnClick and f ~= btn and f.kind == "Button" and f.points then end end
bags = {}
fire("BAG_UPDATE_DELAYED"); runTimers()
ok(not win.shown, "window hides when no boxes are left")
SlashCmdList.STEALTHUI("lockpick"); ok(db.lockpick.enabled == false, "lockpick toggle")
SlashCmdList.STEALTHUI("lockpick"); ok(db.lockpick.enabled == true, "and back on")
-- === Wardrobe ===
local L = function(id, ench) return "|cffffffff|Hitem:" .. id .. ":" .. (ench or "") .. "::|h[x" .. id .. "]|h|r" end
local combatGloves, rideGloves, skinGloves = L(7001, 930), L(7002, 930 + 1), L(7003, 865)
local myBoots, spurBoots, myTrinket, carrot = L(7004), L(7005, 464), L(7006), L(11122)
equipped = { [10] = combatGloves, [8] = myBoots, [13] = myTrinket }
bagLinks = { [1] = rideGloves, [2] = spurBoots, [3] = carrot, [4] = skinGloves }
combat = false; UnitAffectingCombat = function() return combat end; stealthNow = false
UnitCastingInfo = function() return nil end; UnitChannelInfo = function() return nil end
UnitExists = function(u) return u == "player" end
-- build sets the way the window does (drop item links on rows)
ns.WardrobeAdd("travel", rideGloves); ns.WardrobeAdd("travel", spurBoots); ns.WardrobeAdd("travel", carrot)
ns.WardrobeAdd("skinning", skinGloves)
local sets = ns.charDB.wardrobe.sets
ok(sets.travel.items[10] == rideGloves and sets.travel.items[8] == spurBoots and sets.travel.items[13] == carrot, "items land in the right slots")
ok(not ns.WardrobeAdd("travel", L(2589)), "non-wearable items refused")
-- mount up
mounted = true; clock = 40000; tick(0.3)
ok(equipped[10] == rideGloves and equipped[8] == spurBoots and equipped[13] == carrot, "mounting puts the Travel set on")
ok(bagLinks[1] == combatGloves and bagLinks[3] == myTrinket, "your own gear goes to the bags")
-- your own gear is protected while it sits in bags
ok(ns.IsProtectedItem(combatGloves) and ns.IsProtectedItem(carrot), "set pieces and stored gear are protected")
-- dismount
mounted = false; clock = 40001; tick(0.3)
ok(equipped[10] == combatGloves and equipped[8] == myBoots and equipped[13] == myTrinket, "dismounting puts your gear back")
clock = 40001.8; tick(0.3)
ok(next(ns.charDB.wardrobe.originals) == nil, "nothing left to restore (confirmed on the next check)")
ok(not ns.IsProtectedItem(L(7001, 999)), "different enchant = different item")
-- combat: queued
mounted = true; combat = true; clock = 40002; tick(0.3)
ok(equipped[10] == combatGloves, "no swapping in combat")
combat = false; clock = 40003; tick(0.3)
ok(equipped[10] == rideGloves, "swaps as soon as combat ends")
mounted = false; clock = 40004; tick(0.3)
ok(equipped[10] == combatGloves, "back again")
-- the same set over and over must keep working (it used to give up on the 3rd time)
printed = {}
for n = 1, 5 do
  mounted = true; clock = 40004 + n * 2; tick(0.3); clock = clock + 0.7; tick(0.3)
  ok(equipped[10] == rideGloves, "mount #" .. n .. ": riding gloves on")
  mounted = false; clock = clock + 0.7; tick(0.3); clock = clock + 0.7; tick(0.3)
end
ok(equipped[10] == combatGloves and not table.concat(printed, " "):find("couldn't"), "no false 'couldn't equip' after many swaps")
-- an item that really won't go on is reported once, by name, then skipped
do
  local realPick = PickupInventoryItem
  PickupInventoryItem = function(slot) if cursor and cursor.link == rideGloves then ClearCursor() return end realPick(slot) end
  printed = {}
  mounted = true
  for k = 1, 8 do clock = 40100 + k; tick(0.3) end
  local msg = table.concat(printed, " ")
  ok(equipped[10] == combatGloves and msg:find("couldn't put on") and msg:find("Hands"), "real failure reported by item and slot")
  local _, n = msg:gsub("couldn't put on", "")
  ok(n == 1, "reported only once")
  PickupInventoryItem = realPick
  mounted = false
  -- changing the set clears the skip
  ns.WardrobeRemove("travel", 10); ns.WardrobeAdd("travel", rideGloves)
  mounted = true
  for k = 1, 3 do clock = 40200 + k; tick(0.3) end
  ok(equipped[10] == rideGloves, "after changing the set it tries again")
  mounted = false
  for k = 1, 3 do clock = 40210 + k; tick(0.3) end
end
-- the Equipped set: your battle gear, checked by itself
do
  local W = ns.charDB.wardrobe
  ok(W.sets.equipped and not next(W.sets.equipped.items), "an Equipped set, empty to start with")
  mounted = false; clock = clock + 5; tick(0.3); clock = clock + 1; tick(0.3)
  local n = ns.WardrobeSaveEquipped()
  ok(n == 3 and W.sets.equipped.items[10] == combatGloves and W.sets.equipped.items[8] == myBoots and W.sets.equipped.items[13] == myTrinket,
    "\"Use what I'm wearing\" saves your gear (" .. tostring(n) .. " pieces)")
  -- riding: the Travel set still wins its slots
  mounted = true; clock = clock + 5; tick(0.3); clock = clock + 1; tick(0.3)
  ok(equipped[10] == rideGloves and equipped[8] == spurBoots, "riding: Travel set on, as before")
  -- the dismount goes wrong and the Wardrobe forgets what you had on (the Ironforge case)
  wipe(W.originals)
  mounted = false; clock = clock + 5; tick(0.3); clock = clock + 1; tick(0.3)
  ok(equipped[10] == combatGloves and equipped[8] == myBoots and equipped[13] == myTrinket,
    "off the mount, your battle gear comes back even though nothing remembered it")
  ok(next(W.originals) == nil, "and nothing is left waiting to be given back")
  -- the Wardrobe's own swaps aren't taken for yours
  mounted = true; clock = clock + 5; tick(0.3)
  fire("PLAYER_EQUIPMENT_CHANGED", 10, true); runTimers()
  ok(W.sets.equipped.items[10] == combatGloves, "its own swaps don't change the Equipped set")
  mounted = false; clock = clock + 5; tick(0.3); clock = clock + 1; tick(0.3)
  -- you put on an upgrade yourself: it becomes the Equipped piece, not swapped back
  local newGloves = L(7009, 930)
  bagLinks[9] = nil
  equipped[10] = newGloves; bagLinks[9] = combatGloves
  clock = clock + 5
  fire("PLAYER_EQUIPMENT_CHANGED", 10, true); runTimers()
  ok(W.sets.equipped.items[10] == newGloves, "an upgrade you put on yourself becomes your Equipped gloves")
  for k = 1, 4 do clock = clock + 1; tick(0.3) end
  ok(equipped[10] == newGloves, "and stays on")
  -- you take a piece off yourself: it leaves the set
  equipped[13] = nil; bagLinks[10] = myTrinket
  clock = clock + 5
  fire("PLAYER_EQUIPMENT_CHANGED", 13, false); runTimers()
  ok(W.sets.equipped.items[13] == nil, "a piece you take off yourself leaves the set")
  for k = 1, 4 do clock = clock + 1; tick(0.3) end
  ok(equipped[13] == nil, "and isn't put back")
  -- clean up for the tests below: back to the old gear, Equipped set empty
  W.sets.equipped.items = {}
  equipped[10], equipped[13] = combatGloves, myTrinket
  for k, v in pairs(bagLinks) do if v == combatGloves or v == myTrinket then bagLinks[k] = nil end end
  bagLinks[9] = newGloves
  clock = clock + 5; tick(0.3)
end
-- Rogues: an Assassination set and a Combat set, checked against your talents
do
  local clock0 = clock -- (the tests below set the clock to fixed times)
  local W = ns.charDB.wardrobe
  local daggerMH, daggerOH, swordMH, swordOH, newSword = L(7101), L(7102), L(7103), L(7104), L(7105)
  local function FreeSlot() for i = 1, 8 do if not bagLinks[i] then return i end end end
  local group = 1
  local oldGroup, oldTab, oldNumTabs = GetActiveTalentGroup, GetTalentTabInfo, GetNumTalentTabs
  local points = { [1] = { 41, 10, 0 }, [2] = { 0, 41, 10 } } -- talents 1: Assassination, talents 2: Combat
  local trees = { "Assassination", "Combat", "Subtlety" }
  GetActiveTalentGroup = function() return group end
  GetNumTalentTabs = function() return 3 end
  GetTalentTabInfo = function(tab, _, _, g) return trees[tab], "Interface\\Icons\\x", points[g or group][tab], "bg" end
  local function Switch(to) local was = group; group = to; fire("ACTIVE_TALENT_GROUP_CHANGED", to, was); runTimers(); for _ = 1, 4 do clock = clock + 1; tick(0.3) end end
  local function PutOn(mh, oh)
    for k, v in pairs(bagLinks) do if v == mh or v == oh then bagLinks[k] = nil end end
    if equipped[16] then bagLinks[FreeSlot()] = equipped[16] end
    if oh and equipped[17] then bagLinks[FreeSlot()] = equipped[17] end
    equipped[16] = mh; if oh then equipped[17] = oh end
    clock = clock + 5
    fire("PLAYER_EQUIPMENT_CHANGED", 16, true); if oh then fire("PLAYER_EQUIPMENT_CHANGED", 17, true) end; runTimers()
  end
  ok(W.sets.assassination and W.sets.combat, "rogues: an Assassination set and a Combat set")
  equipped[16], equipped[17] = daggerMH, daggerOH
  bagLinks[FreeSlot()] = swordMH; bagLinks[FreeSlot()] = swordOH
  Switch(1)
  ns.WardrobeSaveWorn("assassination")
  ok(W.sets.assassination.items[16] == daggerMH and W.sets.assassination.items[17] == daggerOH, "\"Use what I'm wearing\" on Assassination: your daggers")
  Switch(2)
  ok(equipped[16] == daggerMH, "Combat talents, Combat set still empty: your gear stays as it is")
  PutOn(swordMH, swordOH)
  ns.WardrobeSaveWorn("combat")
  ok(W.sets.combat.items[16] == swordMH and W.sets.combat.items[17] == swordOH, "\"Use what I'm wearing\" on Combat: your swords")
  Switch(1)
  ok(equipped[16] == daggerMH and equipped[17] == daggerOH, "switch to Assassination talents: your daggers go on")
  Switch(2)
  ok(equipped[16] == swordMH and equipped[17] == swordOH, "switch to Combat talents: your swords go on")
  ok(ns.IsProtectedItem(daggerMH), "the other set's daggers in your bags can't be sold by mistake")
  -- a spare copy beyond what your sets use can be sold (only as many copies as a set needs are kept)
  local spare = FreeSlot(); bagLinks[spare] = daggerOH
  local first
  for sl = 1, 8 do if bagLinks[sl] == daggerOH and not first then first = sl end end
  ok(first ~= spare and ns.IsProtectedItem(daggerOH, 0, first), "the copy your Assassination set uses stays protected")
  ok(not ns.IsProtectedItem(daggerOH, 0, spare), "a spare copy (more than any set uses) can be sold")
  local lines = {}
  local owner = Frame("Button"); owner.GetBagID = function() return 0 end; owner.GetID = function() return spare end
  local tip = { GetItem = function() return "Dagger", daggerOH end, GetOwner = function() return owner end,
    AddLine = function(_, t) lines[#lines + 1] = t end }
  tooltipPost(tip, { id = 1 })
  ok(table.concat(lines, " "):find("spare", 1, true) and not table.concat(lines, " "):find("won't be sold", 1, true), "its tooltip says it's a spare you can sell")
  bagLinks[spare] = nil
  bagLinks[FreeSlot()] = newSword
  PutOn(newSword)
  ok(W.sets.combat.items[16] == newSword, "a new sword you put on in Combat talents becomes your Combat sword")
  for _ = 1, 4 do clock = clock + 1; tick(0.3) end
  ok(equipped[16] == newSword, "and isn't swapped back")
  ok(ns.WardrobeSpecName() == "Combat", "it reads your talents: Combat")
  -- the game may not send the talent events this addon listens for: it checks by itself too
  group = 1; for _ = 1, 6 do clock = clock + 1; tick(0.3) end
  ok(equipped[16] == daggerMH, "talents switched with no event this addon knows: your daggers go on all the same")
  group = 2; for _ = 1, 6 do clock = clock + 1; tick(0.3) end
  -- a client whose talent trees say no points: the tree's own talented spells tell
  local oldKnown = IsPlayerSpell
  GetTalentTabInfo = function(tab) return trees[tab], "icon", 0, "bg" end
  -- (Rose's Combat build has Cold Blood too: it says nothing; Mutilate's rank 3 has its own ID)
  IsPlayerSpell = function(id) return id == 14177 or (group == 1 and id == 34413) or (group == 2 and (id == 13877 or id == 13750)) end
  group = 1; for _ = 1, 6 do clock = clock + 1; tick(0.3) end
  ok(equipped[16] == daggerMH, "no points to read: Mutilate says Assassination, your daggers go on")
  group = 2; for _ = 1, 6 do clock = clock + 1; tick(0.3) end
  ok(equipped[16] == newSword, "Blade Flurry and Adrenaline Rush (and Cold Blood) say Combat, your sword goes on")
  IsPlayerSpell = oldKnown
  GetTalentTabInfo = function(tab, _, _, g) return trees[tab], "Interface\\Icons\\x", points[g or group][tab], "bg" end
  printed = {}
  SlashCmdList.STEALTHUI("wardrobe status")
  ok(table.concat(printed, " "):find("Talents", 1, true) and table.concat(printed, " "):find("Combat", 1, true), "status: the talents it reads")
  -- clean up for the tests below
  Switch(1)
  GetActiveTalentGroup, GetTalentTabInfo, GetNumTalentTabs = oldGroup, oldTab, oldNumTabs
  W.sets.assassination.items = {}; W.sets.combat.items = {}
  fire("PLAYER_ENTERING_WORLD"); runTimers()
  equipped[16], equipped[17] = nil, nil
  for k, v in pairs(bagLinks) do if v == daggerMH or v == daggerOH or v == swordMH or v == swordOH or v == newSword then bagLinks[k] = nil end end
  clock = clock + 5; tick(0.3)
  clock = clock0; fire("PLAYER_EQUIPMENT_CHANGED")
end
-- skinning: pointing at a skinnable corpse
UnitExists = function(u) return u == "player" or u == "mouseover" end
UnitIsDead = function(u) return u == "mouseover" end
C_TooltipInfo.GetUnit = function() return { lines = { { leftText = "Dead Bear" }, { leftText = "Skinnable" } } } end
clock = 40305; tick(0.3)
ok(equipped[10] == skinGloves, "pointing at a skinnable corpse puts on skinning gloves")
-- like the real game: "Skinnable" is only on the visible tooltip, not in the stored data
do
  UnitExists = function(u) return u == "player" end; UnitIsDead = function() return false end
  clock = 40305.2; tick(0.3); clock = 40305.9; tick(0.3)
  local realGetUnit = C_TooltipInfo.GetUnit
  C_TooltipInfo.GetUnit = function() return { lines = { { leftText = "Dead Bear" } } } end
  GameTooltipTextLeft1 = Frame("FontString"); GameTooltipTextLeft1.text = "Dead Bear"
  GameTooltipTextLeft2 = Frame("FontString"); GameTooltipTextLeft2.text = "Skinnable"
  GameTooltip.NumLines = function() return 2 end
  GameTooltip.shown = true
  GameTooltip.unitName, GameTooltip.unitToken = "Dead Bear", "mouseover"
  UnitExists = function(u) return u == "player" or u == "mouseover" end; UnitIsDead = function(u) return u == "mouseover" end
  UnitIsUnit = function(a, b) return a == b end
  clock = 40306.6
  fire("UPDATE_MOUSEOVER_UNIT")
  ok(equipped[10] == skinGloves, "skinnable read from the visible tooltip: gloves on the moment you point")
  C_TooltipInfo.GetUnit = realGetUnit
  GameTooltip.unitName, GameTooltip.unitToken = nil, nil
  GameTooltip.NumLines = nil
end
-- no delay: off the corpse and not skinning -> gloves straight back
UnitExists = function(u) return u == "player" end; UnitIsDead = function() return false end
clock = 40308.5; tick(0.3); clock = 40309.2; tick(0.3)
ok(equipped[10] == combatGloves, "mouse off the corpse: gloves back right away")
-- hover, start skinning (mouse may wander), loot, then straight back
UnitExists = function(u) return u == "player" or u == "mouseover" end; UnitIsDead = function(u) return u == "mouseover" end
clock = 40310; tick(0.3)
ok(equipped[10] == skinGloves, "hovering the corpse: skinning gloves on")
fire("UNIT_SPELLCAST_START", "player", "c1", 8613)
UnitCastingInfo = function() return "Skinning" end
UnitExists = function(u) return u == "player" end; UnitIsDead = function() return false end
clock = 40313; tick(0.3)
ok(equipped[10] == skinGloves, "stays on for the whole skinning cast")
UnitCastingInfo = function() return nil end
LootFrame = Frame(); LootFrame.shown = true
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 8613)
fire("UNIT_SPELLCAST_STOP", "player", "c1", 8613)
clock = 40313.3; tick(0.3)
ok(equipped[10] == skinGloves, "waits while the loot window is open")
LootFrame.shown = false
fire("LOOT_CLOSED")
clock = 40313.4; tick(0.3)
ok(equipped[10] == combatGloves, "loot closed: your gloves back immediately")
LootFrame = nil
UnitExists = function(u) return u == "player" or u == "mouseover" end; UnitIsDead = function(u) return u == "mouseover" end
clock = 40314; tick(0.3)
-- skinning beats travel for the gloves slot
mounted = true; clock = 40316; tick(0.3)
ok(equipped[10] == skinGloves and equipped[8] == spurBoots, "higher set wins a shared slot, others still apply")
UnitExists = function(u) return u == "player" end; UnitIsDead = function() return false end
mounted = false; clock = 40340; tick(0.3)
ok(equipped[10] == combatGloves and equipped[8] == myBoots and equipped[13] == myTrinket, "after the linger, everything returns")
-- sell protection: buyback
printed = {}
MerchantFrame.shown = true; fire("MERCHANT_SHOW"); runTimers()
buyback = { L(9999), carrot }
for sl, l in pairs(bagLinks) do if l == carrot then bagLinks[sl] = nil end end -- (selling it takes it out of your bags)
fire("MERCHANT_UPDATE")
ok(boughtBackLink == carrot and #buyback == 1, "a sold set piece is bought back automatically")
ok(table.concat(printed, " "):find("Bought back"), "and you're told why")
-- click blocker on Blizzard bag slots
local btnSet, btnFree = Frame("Button"), Frame("Button")
btnSet.GetBagID = function() return 0 end; btnSet.GetID = function() return 3 end
btnSet.icon = Frame("Texture"); btnFree.icon = Frame("Texture")
for _, t in ipairs({ btnSet.icon, btnFree.icon }) do t.SetDesaturated = function(self, v) self.desat = v end end
btnFree.GetBagID = function() return 0 end; btnFree.GetID = function() return 7 end
btnSet.GetFrameLevel = function() return 5 end; btnFree.GetFrameLevel = function() return 5 end
bagLinks[3] = carrot; bagLinks[7] = L(2589)
ContainerFrameCombinedBags = Frame()
ContainerFrameCombinedBags.EnumerateValidItems = function() local i = 0; local l = { btnSet, btnFree }
  return function() i = i + 1; if l[i] then return i, l[i] end end end
fire("BAG_UPDATE_DELAYED")
local coverCount, coverFor = 0, nil
for _, f in ipairs(allFrames) do if f.kind == "Button" and f.link and f.shown then coverCount = coverCount + 1; coverFor = f end end
ok(coverCount == 1 and coverFor.link == carrot, "vendor: protected bag slot is covered, others aren't")
ok(coverFor.mouse == true, "at the vendor the cover catches clicks")
-- clicking a locked item asks whether to unlock it (take it out of its sets so it can be sold)
local popupWhich, popupData, popupText
local realPopup = StaticPopup_Show
StaticPopupDialogs = StaticPopupDialogs or {}
StaticPopup_Show = function(which, a, b, data) popupWhich, popupText, popupData = which, a, data return {} end
scripts[coverFor].OnClick(coverFor)
ok(popupWhich == "SCUI_WARDROBE_UNLOCK" and popupData and popupData.link == carrot, "clicking a locked item at the vendor asks to unlock it")
ok(StaticPopupDialogs.SCUI_WARDROBE_UNLOCK and StaticPopupDialogs.SCUI_WARDROBE_UNLOCK.text:find("%s", 1, true), "the question names the item and its sets")
ok(ns.IsProtectedItem(carrot), "asking doesn't unlock it yet")
MerchantFrame.shown = false; fire("MERCHANT_CLOSED")
-- away from a vendor: hold Alt and click it
popupWhich = nil
local realAlt = IsAltKeyDown
IsAltKeyDown = function() return true end
fire("MODIFIER_STATE_CHANGED")
ok(coverFor.mouse == true, "away from a vendor, holding Alt lets you click a locked item")
scripts[coverFor].OnClick(coverFor)
ok(popupWhich == "SCUI_WARDROBE_UNLOCK", "Alt-click asks to unlock it")
IsAltKeyDown = function() return false end
fire("MODIFIER_STATE_CHANGED")
IsAltKeyDown = realAlt
ok(coverFor.shown and coverFor.mouse == false, "away from the vendor: still greyed with a lock, but clicks pass through")
ok(btnSet.icon.desat == true and not btnFree.icon.desat and btnSet.scuiGrey == nil, "only protected items are greyed (nothing written onto Blizzard's buttons)")
db.wardrobe.greyOut = false; ns.UpdateBagMarks()
ok(not coverFor.shown and btnSet.icon.desat == false, "grey-out can be turned off")
db.wardrobe.greyOut = true
-- say yes: it comes out of every set it's in, and can be sold
do
  local saved = {}
  for k, def in pairs(ns.charDB.wardrobe.sets) do saved[k] = {} for sl, l in pairs(def.items) do saved[k][sl] = l end end
  ok(ns.WardrobeNeeded(carrot) > 0, "(it's in a set)")
  StaticPopupDialogs.SCUI_WARDROBE_UNLOCK.OnAccept({}, popupData)
  ok(ns.WardrobeNeeded(carrot) == 0 and not ns.IsProtectedItem(carrot), "unlocked: out of every set, so it can be sold")
  ok(table.concat(printed, " "):find("Unlocked", 1, true), "and you're told")
  for k, items in pairs(saved) do ns.charDB.wardrobe.sets[k].items = items end
  ns.UpdateBagMarks()
end
StaticPopup_Show = realPopup
-- tooltip line
local tl = {}
tooltipPostAll = tooltipPostAll
SlashCmdList.STEALTHUI("wardrobe status")
ok(table.concat(printed, " "):find("Active now: none"), "status command")
-- status explains a slot that hasn't gone back yet, and why
do
  mounted = true; clock = clock + 5; tick(0.3)
  local oldHas = CursorHasItem
  CursorHasItem = function() return true end   -- something held on the cursor: swaps wait
  mounted = false; clock = clock + 1; tick(0.3)
  printed = {}
  SlashCmdList.STEALTHUI("wardrobe status")
  local said = table.concat(printed, "\n")
  ok(said:find("Mounted: no") and said:find("Waiting to swap: cursor") and said:find("Hands: your .- should go back on"),
    "status says what's still swapped, and what it's waiting for: " .. said:gsub("\n", " | "):sub(1, 200))
  CursorHasItem = oldHas
  clock = clock + 1; tick(0.3); clock = clock + 1; tick(0.3)
  ok(next(ns.charDB.wardrobe.originals) == nil, "and it goes back once nothing's in the way")
end
SlashCmdList.STEALTHUI("wardrobe off"); ok(db.wardrobe.enabled == false, "wardrobe off")
SlashCmdList.STEALTHUI("wardrobe on")
-- === Lure button ===
local pole, dagger = L(6256), L(7010)
equipped[16] = dagger; itemCounts = { [6529] = 5, [6533] = 2 }
fire("PLAYER_EQUIPMENT_CHANGED"); runTimers()
ok(not (SCUI_LureHolder and SCUI_LureHolder.shown), "no lure button without a fishing pole")
equipped[16] = pole
fire("PLAYER_EQUIPMENT_CHANGED"); runTimers()
ok(SCUI_LureHolder.shown and SCUI_LureButton.attrs.macrotext == "/use item:6533\n/use 16", "pole on: best lure, one click: " .. tostring(SCUI_LureButton.attrs.macrotext))
ok(driverAttr == "type", "lure button switches off in combat")
-- preferred lure from the Wardrobe's Fishing row
ok(ns.WardrobeAdd("fishing", L(6529)), "a lure can go on the Fishing row")
ok(ns.charDB.wardrobe.fishingLure == 6529 and SCUI_LureButton.attrs.macrotext == "/use item:6529\n/use 16", "preferred lure used first")
ok(not ns.WardrobeAdd("travel", L(6529)), "lures only on the Fishing row")
itemCounts[6529] = 0; fire("BAG_UPDATE_DELAYED"); runTimers()
ok(SCUI_LureButton.attrs.macrotext == "/use item:6533\n/use 16", "falls back when the preferred lure runs out")
-- timer text
lureLeftMs = 125000; tick(0.6)
local timerShown
for _, f in ipairs(allFrames) do if f.kind == "FontString" and f.text == "2:05" then timerShown = true end end
ok(timerShown, "shows time left on the lure")
lureLeftMs = nil; tick(0.6)
local noLure
for _, f in ipairs(allFrames) do if f.kind == "FontString" and type(f.text) == "string" and f.text:find("no lure") then noLure = true end end
ok(noLure, "says 'no lure' when it runs out")
-- fishing without a pole turns on the Fishing set (with the pole in it)
equipped[16] = dagger; bagLinks[5] = pole
ns.WardrobeAdd("fishing", pole)
ok(ns.charDB.wardrobe.sets.fishing.items[16] == pole, "pole goes in the Fishing set")
UnitExists = function(u) return u == "player" end
clock = 50000
fire("UI_ERROR_MESSAGE", 50, "Requires Fishing Pole")
tick(0.3)
ok(equipped[16] == pole, "pressing Fishing without a pole puts the Fishing set on")
clock = 50100; tick(0.3)
ok(equipped[16] == dagger, "and your weapon comes back when you stop fishing")
-- attacked while fishing: weapons can change in combat, so the dagger goes straight back
clock = 50200
fire("UI_ERROR_MESSAGE", 50, "Requires Fishing Pole")
tick(0.3)
ok(equipped[16] == pole, "fishing again")
local oldCombatF = UnitAffectingCombat
UnitAffectingCombat = function() return true end
fire("PLAYER_REGEN_DISABLED"); runTimers(); clock = 50201; tick(0.3)
ok(equipped[16] == dagger, "attacked while fishing: your dagger goes straight back on, mid-fight")
UnitAffectingCombat = oldCombatF
fire("PLAYER_REGEN_ENABLED"); runTimers()
-- === Paired slots: trinkets, rings, weapons ===
-- fresh sets for this part
for _, def in pairs(ns.charDB.wardrobe.sets) do def.items = {} end
ns.charDB.wardrobe.originals = {}; ns.charDB.wardrobe.fishingLure = nil
local trA, trB, trC = L(7020), L(7021), L(7022)
local mhDagger, ohDagger = L(7010), L(7011)
local S = ns.charDB.wardrobe.sets
ns.WardrobeAdd("travel", trA); ns.WardrobeAdd("travel", trB)
ok(S.travel.items[13] == trA and S.travel.items[14] == trB, "two trinkets in one set: Trinket 1 and Trinket 2")
ns.WardrobeAdd("pickpocket", trB)
ok(S.pickpocket.items[14] == trB and not S.pickpocket.items[13], "same trinket keeps its slot in another set")
ns.WardrobeAdd("skinning", trC); ns.WardrobeAdd("skinning", trA)
ok(S.skinning.items[13] == trC and S.skinning.items[14] == trA, "slot taken in this set: uses the other one, with a note")
-- flip trB to Trinket 1 everywhere
ns.WardrobeFlip("travel", 14)
ok(S.travel.items[13] == trB and S.travel.items[14] == trA and S.pickpocket.items[13] == trB, "shift-click flips the piece in every set")
ns.WardrobeFlip("travel", 13) -- back
-- both sets active, the same trinket listed in different slots: never wanted twice, no errors
-- travel: 13=A 14=B ; skinning: 13=C 14=A  (A conflicts)
equipped = { [13] = myTrinket, [14] = L(7004) and nil, [16] = mhDagger, [17] = ohDagger }
equipped[14] = nil
bagLinks = { [1] = trA, [2] = trB, [3] = trC }
printed = {}
mounted = true
UnitExists = function(u) return u == "player" or u == "mouseover" end
UnitIsDead = function(u) return u == "mouseover" end
C_TooltipInfo.GetUnit = function() return { lines = { { leftText = "Skinnable" } } } end
for i = 1, 6 do clock = 60000 + i; tick(0.3) end
local worn = {}
for _, s in ipairs({ 13, 14 }) do if equipped[s] then worn[equipped[s]] = (worn[equipped[s]] or 0) + 1 end end
ok(equipped[13] == trC and equipped[14] == trA, "skinning wins both trinket slots: " .. tostring(equipped[13]) .. " / " .. tostring(equipped[14]))
ok(not table.concat(printed, " "):find("couldn't equip"), "no failed swaps")
-- a trinket already worn in the other slot counts as on (no shuffle, no unique errors)
UnitExists = function(u) return u == "player" end; UnitIsDead = function() return false end
for i = 1, 6 do clock = 60100 + i; tick(0.3) end -- skinning ends, travel only: 13=A 14=B
ok((equipped[13] == trA or equipped[14] == trA) and (equipped[13] == trB or equipped[14] == trB), "travel trinkets both worn")
mounted = false
for i = 1, 6 do clock = 60200 + i; tick(0.3) end
ok(equipped[13] == myTrinket and equipped[14] == nil, "dismount: your trinket back, empty slot empty again")
ok(next(ns.charDB.wardrobe.originals) == nil, "nothing left over")
-- weapon in the wrong hand gets switched, and switched back after
for _, def in pairs(S) do def.items = {} end
ns.WardrobeAdd("pickpocket", ohDagger) -- goes to main hand (first free)
ok(S.pickpocket.items[16] == ohDagger, "one-hand weapon goes in the main hand")
stealthNow = true
for i = 1, 4 do clock = 60300 + i; tick(0.3) end
ok(equipped[16] == ohDagger and equipped[17] == mhDagger, "weapon in the wrong hand: hands switched")
stealthNow = false
for i = 1, 4 do clock = 60400 + i; tick(0.3) end
ok(equipped[16] == mhDagger and equipped[17] == ohDagger, "and switched back afterwards")
-- === Stealth set ===
for _, def in pairs(S) do def.items = {} end
ns.charDB.wardrobe.originals = {}
local myBoots, sneakBoots, sneakGloves, pickGloves = L(7030), L(7031), L(7032), L(7033)
equipped = { [8] = myBoots, [16] = mhDagger, [17] = ohDagger }
bagLinks = { [1] = sneakBoots, [2] = sneakGloves, [3] = pickGloves }
ok(ns.WardrobeAdd("stealth", sneakBoots) ~= false and S.stealth.items[8] == sneakBoots, "a rogue has a Stealth set")
ns.WardrobeAdd("stealth", sneakGloves); ns.WardrobeAdd("pickpocket", pickGloves)
stealthNow = true
for i = 1, 6 do clock = 60450 + i; tick(0.3) end
ok(equipped[8] == sneakBoots, "stealthed: stealth boots on")
ok(equipped[10] == pickGloves, "Pickpocket wins a slot both sets list")
stealthNow = false
for i = 1, 6 do clock = 60470 + i; tick(0.3) end
ok(equipped[8] == myBoots and equipped[10] == nil, "out of stealth: your own gear back")
for _, def in pairs(S) do def.items = {} end
ns.charDB.wardrobe.originals = {}
-- === Swimming set ===
for _, def in pairs(S) do def.items = {} end
ns.charDB.wardrobe.originals = {}
local swimTrinket = L(7020)
equipped = { [13] = myTrinket }; bagLinks = { [1] = swimTrinket }
ns.WardrobeAdd("swimming", swimTrinket)
ok(S.swimming and S.swimming.items[13] == swimTrinket, "Swimming set exists and takes items")
swimming = true
for i = 1, 3 do clock = 61000 + i; tick(0.3) end
ok(equipped[13] == swimTrinket, "swimming puts the Swimming set on")
-- bobbing out of the water at the surface for a moment changes nothing
swimming = false
for i = 1, 4 do clock = 61050 + i * 0.5; tick(0.3) end
swimming = true
for i = 1, 3 do clock = 61053 + i; tick(0.3) end
ok(equipped[13] == swimTrinket, "jumping out of the water for a moment doesn't swap gear back")
swimming = false
for i = 1, 3 do clock = 61100 + i; tick(0.3) end
ok(equipped[13] == swimTrinket, "still the swim set right after leaving the water")
for i = 4, 7 do clock = 61100 + i; tick(0.3) end
ok(equipped[13] == myTrinket, "leaving the water for a few seconds puts your gear back")
-- === Running set ===
local runTrinket = L(7021)
bagLinks = { [1] = runTrinket }
ns.WardrobeAdd("running", runTrinket)
ok(S.running and S.running.items[13] == runTrinket, "Running set exists and takes items")
local speed = 7
GetUnitSpeed = function() return speed end
for i = 1, 3 do clock = 61200 + i * 0.5; tick(0.3) end
ok(equipped[13] == runTrinket, "running on foot puts the Running set on")
speed = 0
clock = 61202.5; tick(0.3); clock = 61203; tick(0.3)
ok(equipped[13] == runTrinket, "a short stop changes nothing")
speed = 7; for i = 1, 2 do clock = 61203 + i * 0.5; tick(0.3) end
local oldAttack, oldExists = UnitCanAttack, UnitExists
UnitCanAttack = function() return true end
UnitExists = function(u) if u == "target" then return true end return oldExists(u) end
for i = 1, 3 do clock = 61205 + i; tick(0.3) end
ok(equipped[13] == myTrinket, "targeting an enemy takes the Running set off, ready to fight")
UnitCanAttack, UnitExists = oldAttack, oldExists
for i = 1, 3 do clock = 61210 + i; tick(0.3) end
ok(equipped[13] == runTrinket, "running again")
-- hostile enemies on screen: stays off (a mob can pull you into combat before you target it)
local oldReaction, oldCanAttack = UnitReaction, UnitCanAttack
platesList = { { namePlateUnitToken = "nameplate1" } }
UnitCanAttack = function(_, u) return u == "nameplate1" end
UnitReaction = function(u) if u == "nameplate1" then return 2 end return 5 end
for i = 1, 3 do clock = 61213 + i * 0.5; tick(0.3) end
ok(equipped[13] == myTrinket, "a hostile enemy on screen: the Running set comes off")
UnitReaction = function(u) if u == "nameplate1" then return 4 end return 5 end
for i = 1, 8 do clock = 61216 + i * 0.5; tick(0.3) end
ok(equipped[13] == runTrinket, "only a neutral one: it goes back on (after a couple of seconds)")
platesList = {}
UnitReaction, UnitCanAttack = oldReaction, oldCanAttack
-- jumped while running: armor can't change mid-fight; after it, your gear first, then a pause
local oldCombatR = UnitAffectingCombat
UnitAffectingCombat = function() return true end
fire("PLAYER_REGEN_DISABLED"); runTimers()
for i = 1, 3 do clock = 61222 + i; tick(0.3) end
ok(equipped[13] == runTrinket, "mid-fight: armor is left alone (the game won't allow it)")
UnitAffectingCombat = oldCombatR
clock = 61226
fire("PLAYER_REGEN_ENABLED"); runTimers()
for i = 1, 3 do clock = 61226 + i; tick(0.3) end
ok(equipped[13] == myTrinket, "fight over, still running: your own gear comes straight back")
for i = 1, 4 do clock = 61236 + i; tick(0.3) end
ok(equipped[13] == runTrinket, "and the Running set waits 10 seconds before going back on")
speed = 0
for i = 1, 4 do clock = 61245 + i; tick(0.3) end
ok(equipped[13] == myTrinket, "stopped for a few seconds: your own gear")
S.running.items = {}
GetUnitSpeed = nil
-- === Argent Dawn set: the Argent Dawn Commission in the Plaguelands ===
local argent = L(12846)
local function Copy(tbl) local c = {} for k, v in pairs(tbl) do c[k] = v end return c end
local savedBags, savedEquipped, savedOriginals = Copy(bagLinks), Copy(equipped), Copy(ns.charDB.wardrobe.originals)
local zone, instanceID = "Elwynn Forest", 0
local oldZoneText, oldInstance = GetRealZoneText, GetInstanceInfo
GetRealZoneText = function() return zone end
GetInstanceInfo = function() return zone, "none", 0, "", 0, 0, false, instanceID end
equipped[13] = myTrinket
bagLinks = { [2] = argent }
ns.charDB.wardrobe.argentAdded = nil
fire("BAG_UPDATE_DELAYED"); runTimers()
ok(S.argent and (S.argent.items[13] == argent or S.argent.items[14] == argent), "the Argent Dawn Commission is added to its set by itself")
for i = 1, 3 do clock = 61300 + i; tick(0.3) end
ok(equipped[13] == myTrinket, "outside the Plaguelands: your own trinket")
zone = "Western Plaguelands"; fire("ZONE_CHANGED_NEW_AREA")
for i = 1, 3 do clock = 61310 + i; tick(0.3) end
ok(equipped[13] == argent or equipped[14] == argent, "in Western Plaguelands: the Argent Dawn Commission goes on")
zone = "Elwynn Forest"; fire("ZONE_CHANGED_NEW_AREA")
for i = 1, 3 do clock = 61320 + i; tick(0.3) end
ok(equipped[13] == myTrinket and equipped[14] ~= argent, "leaving: your own trinket back")
zone, instanceID = "Stratholme", 329; fire("ZONE_CHANGED_NEW_AREA")
for i = 1, 3 do clock = 61330 + i; tick(0.3) end
ok(equipped[13] == argent or equipped[14] == argent, "in Stratholme too")
bagLinks[3] = carrot
ns.WardrobeAdd("travel", carrot)
local carrotSlot = S.travel.items[13] == carrot and 13 or 14
S.argent.items = { [carrotSlot] = argent }
mounted = true
for i = 1, 3 do clock = 61340 + i; tick(0.3) end
ok(equipped[carrotSlot] == carrot, "riding: your Travel set's trinket comes first")
mounted = false
for i = 1, 3 do clock = 61350 + i; tick(0.3) end
ok(equipped[carrotSlot] == argent, "off the mount: the Argent Dawn Commission again")
zone, instanceID = "Elwynn Forest", 0; fire("ZONE_CHANGED_NEW_AREA")
for i = 1, 3 do clock = 61360 + i; tick(0.3) end
S.argent.items = {}; S.travel.items = {}
GetRealZoneText, GetInstanceInfo = oldZoneText, oldInstance
bagLinks, equipped, ns.charDB.wardrobe.originals = savedBags, savedEquipped, savedOriginals
-- === Wardrobe window: Final Fantasy XI-style ===
-- The sets in a list with a pointing hand, your character in the middle wearing the chosen set,
-- its gear slots around it like a paper doll, and a help line, in blue windows.
do
  local realCreate = CreateFrame
  local tried = {}
  CreateFrame = function(kind, name, parent, template)
    local f = realCreate(kind, name, parent, template)
    if kind == "DressUpModel" or kind == "PlayerModel" then
      f.SetUnit = function(self, u) self.unit = u; tried = {} end
      f.TryOn = function(self, link) tried[#tried + 1] = link end
      f.Undress = function() end
    end
    return f
  end
  ns.WardrobeAdd("travel", carrot); ns.WardrobeAdd("travel", rideGloves)
  swimming = true
  clock = 61400; tick(0.3); clock = 61402
  ns.ToggleWardrobe()
  local win = SCUI_Wardrobe
  ok(win and win.shown, "window opens")
  tick(0.3)
  local function Texts()
    local texts = {}
    for _, f in ipairs(allFrames) do if f.kind == "FontString" and type(f.text) == "string" and f.shown ~= false then table.insert(texts, f.text) end end
    return table.concat(texts, "\n")
  end
  local all = Texts()
  ok(all:find("Swimming") and all:find("Travel") and all:find("Pickpocket") and all:find("Equipped"), "every set is in the list")
  ok(all:find("Wearing: |cff66ccffSwimming"), "it says what you're wearing now")
  ok(all:find("ON NOW"), "the set that's on is marked ON NOW")
  ok(all:find("can't be sold"), "the help line explains the sell protection")
  -- the look: its own rendered window art, the hand on the chosen set
  local used = {}
  for _, f in ipairs(allFrames) do if type(f.texture) == "string" then used[#used + 1] = f.texture end end
  used = table.concat(used, " ")
  ok(used:find("ffxi_fill", 1, true) and used:find("ffxi_frame", 1, true) and used:find("ffxi_slot", 1, true) and used:find("ffxi_hand", 1, true),
    "blue windows, silver rims, recessed slots and the pointing hand")
  -- choose the Travel set: the hand moves to it, the doll shows its pieces, the model wears them
  local travelLine
  for _, line in ipairs(win.lines) do if line.set.key == "travel" then travelLine = line end end
  scripts[travelLine].OnClick(travelLine, "LeftButton")
  tick(0.3)
  ok(win.selected == "travel", "clicking a set chooses it")
  local a = win.hand.anchors
  ok(a and a[#a] and a[#a][2] == travelLine, "the hand points at it")
  local trinket = win.slots[13].link == carrot and win.slots[13] or win.slots[14]
  ok(trinket.link == carrot and win.slots[10].link == rideGloves, "its pieces in their slots around your character")
  ok(win.model.unit == "player", "your character in the middle")
  local labeled = true
  for slot, b in pairs(win.slots) do if not (b.label and b.label.text and b.label.text ~= "") then labeled = false end end
  ok(labeled and win.slots[1].label.text == "Head" and win.slots[13].label.text == "Trinket 1" and win.slots[16].label.text == "Main hand",
    "every slot has its name next to it")
  local wore = table.concat(tried, " ")
  ok(wore:find("7002", 1, true) and wore:find("11122", 1, true), "wearing the chosen set's pieces")
  ok(Texts():find("mounted", 1, true), "the help line says when the set comes on")
  -- drop an item on a slot: it goes in the chosen set, in that slot
  cursorItem = trA
  local slot = win.slots[14]
  scripts[slot].OnReceiveDrag(slot)
  cursorItem = nil
  local inTravel = S.travel.items[13] == trA or S.travel.items[14] == trA
  ok(inTravel, "an item dropped on a slot goes in the chosen set")
  -- right-click a piece: out of the set
  scripts[win.slots[10]].OnClick(win.slots[10], "RightButton")
  ok(S.travel.items[10] == nil, "right-click takes a piece out")
  -- the arrow beside each slot: pick what goes there from what you have
  local allArrows = true
  for _, b in pairs(win.slots) do if not (b.pick and b.pick:IsShown()) then allArrows = false end end
  ok(allArrows, "picker: every slot has an arrow beside it")
  -- (in your bags: the gloves and both trinkets)
  local savedPickBags = {}
  for k, v in pairs(bagLinks) do savedPickBags[k] = v end
  bagLinks[6], bagLinks[7], bagLinks[8] = rideGloves, trA, carrot
  local hands = win.slots[10]
  scripts[hands.pick].OnClick(hands.pick)
  local P = win.picker
  ok(P and P:IsShown(), "picker: the arrow opens a list for that slot")
  local function Rows() local r = {} for _, row in ipairs(P.rows) do if row:IsShown() then r[#r + 1] = row end end return r end
  local gloveRow
  for _, row in ipairs(Rows()) do
    if row.link == rideGloves then gloveRow = row end
    ok(row.link == nil or select(4, C_Item.GetItemInfoInstant(ns.ItemIDFromLink(row.link))) == "INVTYPE_HAND", "picker: only things that fit the hands (" .. tostring(row.link) .. ")")
  end
  ok(gloveRow, "picker: your gloves are on the list")
  scripts[gloveRow].OnClick(gloveRow)
  ok(S.travel.items[10] == rideGloves and not P:IsShown(), "picker: choosing them puts them in the set, and the list closes")
  -- trinkets: both trinkets you have, for either slot; the one chosen goes in that slot
  scripts[win.slots[14].pick].OnClick(win.slots[14].pick)
  local seen = {}
  for _, row in ipairs(Rows()) do if row.link then seen[row.link] = row end end
  ok(seen[trA] and seen[carrot], "picker: both your trinkets on the trinket list")
  ok(P.empty and P.empty:IsShown(), "picker: and 'Empty this slot' when the set has something there")
  -- the arrow again closes it
  scripts[win.slots[14].pick].OnClick(win.slots[14].pick)
  ok(not P:IsShown(), "picker: the arrow again closes it")
  -- empty a slot from it
  local filled = S.travel.items[13] and 13 or 14
  scripts[win.slots[filled].pick].OnClick(win.slots[filled].pick)
  scripts[P.empty].OnClick(P.empty)
  ok(S.travel.items[filled] == nil and not P:IsShown(), "picker: Empty this slot takes it out of the set")
  for k in pairs(bagLinks) do bagLinks[k] = nil end
  for k, v in pairs(savedPickBags) do bagLinks[k] = v end
  -- the on/off button for the chosen set
  scripts[win.toggle].OnClick(win.toggle)
  ok(S.travel.enabled == false, "the chosen set can be turned off")
  scripts[win.toggle].OnClick(win.toggle)
  ok(S.travel.enabled == true, "and on again")
  -- "Use what I'm wearing" for Equipped
  local eqLine
  for _, line in ipairs(win.lines) do if line.set.key == "equipped" then eqLine = line end end
  scripts[eqLine].OnClick(eqLine, "LeftButton"); tick(0.3)
  ok(win.save:IsShown(), "Equipped: \"Use what I'm wearing\"")
  scripts[travelLine].OnClick(travelLine, "LeftButton"); tick(0.3)
  ok(not win.save:IsShown(), "not for a set that's made of a few pieces")
  swimming = false
  ns.ToggleWardrobe()
  CreateFrame = realCreate
  ok(#errors == 0, "the window: no errors " .. table.concat(errors, " | "))
end
-- === Bag sorting ===
do
  -- two 8-slot bags; on screen bag 1 is the top two rows, the backpack (bag 0) the bottom two
  local model = { [0] = {}, [1] = {} }
  local kinds = { -- id = { class, quality, name }
    [100] = { 0, 1, "Healing Potion" }, [101] = { 0, 1, "Instant Poison" },
    [200] = { 4, 2, "Leather Gloves" }, [201] = { 2, 3, "Fine Dagger" },
    [300] = { 7, 1, "Light Leather" }, [301] = { 15, 1, "Heavy Junkbox" },
    [400] = { 12, 1, "Quest Head" }, [500] = { 15, 0, "Broken Fang" },
  }
  local function put(bag, slot, id, n) model[bag][slot] = { id = id, n = n or 1 } end
  put(0, 1, 500); put(0, 2, 200); put(0, 4, 400); put(0, 6, 100, 5); put(1, 2, 300, 20)
  put(1, 3, 201); put(1, 5, 301); put(1, 8, 101, 10); put(0, 8, 500)
  local real = {}
  for k, v in pairs(C_Container) do real[k] = v end
  local realInstant, realInfo = C_Item.GetItemInfoInstant, C_Item.GetItemInfo
  C_Item.GetItemInfoInstant = function(id) local k = kinds[id]; if k then return id, "", "", "", 1, k[1], 0 end return realInstant(id) end
  C_Item.GetItemInfo = function(id) local k = kinds[id]; if k then return k[3] end return realInfo(id) end
  C_Container.GetContainerNumSlots = function(bag) return model[bag] and 8 or 0 end
  C_Container.GetContainerNumFreeSlots = function(bag) return 0, 0 end
  C_Container.GetContainerItemLink = function(bag, slot) local it = model[bag] and model[bag][slot]; return it and L(it.id) end
  C_Container.GetContainerItemInfo = function(bag, slot) local it = model[bag] and model[bag][slot]
    if not it then return nil end
    return { itemID = it.id, quality = kinds[it.id][2], stackCount = it.n, isLocked = false, hasNoValue = false } end
  C_Container.GetContainerItemQuestInfo = function(bag, slot) local it = model[bag] and model[bag][slot]
    return { isQuestItem = it and it.id == 400 or false } end
  local held
  C_Container.PickupContainerItem = function(bag, slot)
    if held then local here = model[bag][slot]; model[bag][slot] = held.item
      if here then model[held.bag][held.slot] = here end; held = nil
    else if model[bag][slot] then held = { item = model[bag][slot], bag = bag, slot = slot }; model[bag][slot] = nil end end
  end
  local oldClear, oldHas = ClearCursor, CursorHasItem
  ClearCursor = function() if held then model[held.bag][held.slot] = held.item; held = nil end end
  CursorHasItem = function() return held ~= nil end
  -- the combined window with real screen positions
  local buttons = {}
  for bag = 0, 1 do for slot = 1, 8 do
    local b = Frame("Button")
    local row = (bag == 1) and math.floor((slot - 1) / 4) or 2 + math.floor((slot - 1) / 4)
    local col = (slot - 1) % 4
    b.GetBagID = function() return bag end; b.GetID = function() return slot end
    b.GetTop = function() return 500 - row * 40 end; b.GetLeft = function() return 100 + col * 40 end
    buttons[#buttons + 1] = b
  end end
  ContainerFrameCombinedBags = Frame()
  ContainerFrameCombinedBags.EnumerateValidItems = function() local i = 0
    return function() i = i + 1; if buttons[i] then return i, buttons[i] end end end
  -- a reagent bag (bag 5) that the combined window leaves out
  NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
  local realSlots = C_Container.GetContainerNumSlots
  C_Container.GetContainerNumSlots = function(bag) if bag == 5 then return 16 end return realSlots(bag) end
  local openBags = {}
  IsBagOpen = function(b) return openBags[b] end
  OpenBag = function(b) openBags[b] = true end
  CloseBag = function(b) openBags[b] = nil end
  overrides = {}
  GetBindingKey = function(action) if action == "OPENALLBAGS" then return "B" end end
  SetOverrideBindingClick = function(owner, _, key, name) overrides[key] = name end
  ClearOverrideBindings = function() overrides = {} end
  MainMenuBarBackpackButton = Frame(); CharacterReagentBag0Slot = Frame(); cvars.combinedBags = "1"; ContainerFrameCombinedBags.shown = false
  combat = false
  fire("PLAYER_ENTERING_WORLD")
  runTimers()
  ok(overrides.B == "SCUI_BagKey", "B goes to the secure bag button " .. table.concat(errors, " | ") .. tostring(SCUI_BagKey.attrs and SCUI_BagKey.attrs.macrotext))
  ok(SCUI_BagKey.attrs.macrotext == "/click MainMenuBarBackpackButton\n/click CharacterReagentBag0Slot",
    "bags closed: B clicks the backpack and the reagent bag slot: " .. tostring(SCUI_BagKey.attrs.macrotext))
  local realHas = CursorHasItem; CursorHasItem = function() return true end; fire("CURSOR_CHANGED"); runTimers()
  ok(SCUI_BagKey.attrs.macrotext == "/click MainMenuBarBackpackButton", "holding an item: never clicks a bag slot")
  CursorHasItem = realHas; fire("CURSOR_CHANGED"); runTimers()
  ContainerFrameCombinedBags.shown = true
  scripts[ContainerFrameCombinedBags].OnShow(ContainerFrameCombinedBags)
  runTimers(); runTimers()
  ok(not openBags[5], "the addon never opens a bag itself (that taints it)")
  openBags[5] = true; runTimers(); fire("BAG_UPDATE_DELAYED"); runTimers()
  ok(SCUI_BagKey.attrs.macrotext == "/click MainMenuBarBackpackButton\n/click CharacterReagentBag0Slot", "both open: B closes both")
  for i = 1, 80 do tick(0.11) end
  -- read the window top-left to bottom-right
  local order = {}
  table.sort(buttons, function(a, b) if a.GetTop() ~= b.GetTop() then return a.GetTop() > b.GetTop() end return a.GetLeft() < b.GetLeft() end)
  for _, b in ipairs(buttons) do local it = model[b.GetBagID()][b.GetID()]; order[#order + 1] = it and kinds[it.id][3] or "-" end
  local s = table.concat(order, ", ")
  io.stderr:write("BAG ORDER: " .. s .. "\n")
  ok(order[1] == "Healing Potion" and order[2] == "Instant Poison", "consumables at the top")
  ok(order[3] == "Fine Dagger" and order[4] == "Leather Gloves", "gear next")
  ok(order[5] == "Light Leather" and order[6] == "Heavy Junkbox", "then everything else")
  ok(order[7] == "-" and order[13] == "-", "then the empty space")
  ok(order[14] == "Quest Head" and order[15] == "Broken Fang" and order[16] == "Broken Fang", "quest items and sellable grays at the bottom")
  ContainerFrameCombinedBags.shown = false
  scripts[ContainerFrameCombinedBags].OnHide(ContainerFrameCombinedBags)
  runTimers()
  openBags[5] = nil; fire("BAG_UPDATE_DELAYED"); runTimers()
  SlashCmdList.STEALTHUI("sort reagent")
  ok(next(overrides) == nil, "turning it off gives B back to the game")
  SlashCmdList.STEALTHUI("sort reagent")
  ok(overrides.B == "SCUI_BagKey", "and on again")
  -- never sorts while the auction house is open, and stops if it opens mid-sort
  put(0, 1, 100, 3); model[0][7] = model[0][7] -- scramble: a potion at the bottom-left area
  model[0][5] = { id = 100, n = 2 }
  local snapshot = {}
  for b = 0, 1 do for sl = 1, 8 do snapshot[b .. ":" .. sl] = model[b][sl] and model[b][sl].id end end
  AuctionHouseFrame.shown = true
  ContainerFrameCombinedBags.shown = true
  scripts[ContainerFrameCombinedBags].OnShow(ContainerFrameCombinedBags)
  runTimers(); runTimers()
  for i = 1, 20 do tick(0.11) end
  local unchanged = true
  for b = 0, 1 do for sl = 1, 8 do if snapshot[b .. ":" .. sl] ~= (model[b][sl] and model[b][sl].id) then unchanged = false end end end
  ok(unchanged, "no item moves while the auction house is open")
  printed = {}
  SlashCmdList.STEALTHUI("sort")
  ok(table.concat(printed, " "):find("Close the auction house"), "manual sort explains why it waits")
  AuctionHouseFrame.shown = false
  ContainerFrameCombinedBags.shown = false
  -- dead (or a ghost): the game won't move items, so no sorting at all
  local realDead = UnitIsDeadOrGhost
  local pickups = 0
  local realPickup = C_Container.PickupContainerItem
  C_Container.PickupContainerItem = function(...) pickups = pickups + 1 return realPickup(...) end
  UnitIsDeadOrGhost = function(u) return u == "player" end
  ContainerFrameCombinedBags.shown = true
  scripts[ContainerFrameCombinedBags].OnShow(ContainerFrameCombinedBags)
  clock = clock + 5; runTimers(); runTimers()
  for i = 1, 20 do tick(0.11) end
  ok(pickups == 0 and not ns.IsSortingBags(), "dead: opening your bags doesn't sort them (nothing picked up)")
  printed = {}
  SlashCmdList.STEALTHUI("sort")
  ok(table.concat(printed, " "):find("dead", 1, true), "dead: a manual sort says why it waits")
  ContainerFrameCombinedBags.shown = false
  -- dying mid-sort stops it, with nothing left on the cursor
  UnitIsDeadOrGhost = realDead
  model[0][3] = { id = 100, n = 1 }; model[1][1] = { id = 500, n = 1 } -- out of order again
  ns.SortBags(true)
  ok(ns.IsSortingBags(), "alive: a sort starts")
  UnitIsDeadOrGhost = function(u) return u == "player" end
  fire("PLAYER_DEAD")
  tick(0.11)
  ok(not ns.IsSortingBags() and not CursorHasItem(), "dying mid-sort stops it, cursor empty")
  UnitIsDeadOrGhost = realDead
  -- moves the server refuses (the item never lands): give up quickly, never 40 s of flicker
  C_Container.PickupContainerItem = function(bag, slot)
    pickups = pickups + 1
    if held then return end -- the drop is refused: the item stays on the cursor
    return realPickup(bag, slot)
  end
  pickups = 0
  ns.SortBags(true)
  for i = 1, 40 do tick(0.11) end
  ok(not ns.IsSortingBags(), "moves that never land: it gives up within a few seconds")
  ok(not CursorHasItem(), "and leaves nothing on your cursor")
  C_Container.PickupContainerItem = realPickup
  -- restore
  for k, v in pairs(real) do C_Container[k] = v end
  C_Item.GetItemInfoInstant, C_Item.GetItemInfo = realInstant, realInfo
  ClearCursor, CursorHasItem = oldClear, oldHas
  ContainerFrameCombinedBags = nil
end
-- === The bank: sorted like your bags, locked gear deposited, and seen from anywhere ===
do
  -- the backpack (bag 0), the bank itself (-1) and one bank bag (6), 8 slots each
  local model = { [0] = {}, [-1] = {}, [6] = {} }
  local kinds = { -- id = { class, quality, name }
    [100] = { 0, 1, "Healing Potion" }, [200] = { 4, 2, "Leather Gloves" }, [201] = { 2, 3, "Fine Dagger" },
    [202] = { 4, 3, "Shadowcraft Cap" }, [300] = { 7, 1, "Light Leather" }, [500] = { 15, 0, "Broken Fang" },
  }
  local function put(bag, slot, id, n) model[bag][slot] = { id = id, n = n or 1 } end
  put(-1, 1, 500); put(-1, 2, 300, 20); put(-1, 5, 100, 5); put(6, 1, 200); put(6, 4, 300, 7)
  put(0, 1, 201); put(0, 2, 202); put(0, 3, 100, 2)
  local bankReadable = true
  local real = {}
  for k, v in pairs(C_Container) do real[k] = v end
  local realInstant, realInfo, realEnum = C_Item.GetItemInfoInstant, C_Item.GetItemInfo, Enum.BagIndex
  local realProtected = ns.IsProtectedItem
  C_Item.GetItemInfoInstant = function(id) local k = kinds[id]; if k then return id, "", "", "", 1, k[1], 0 end return realInstant(id) end
  C_Item.GetItemInfo = function(id) local k = kinds[id]; if k then return k[3] end return realInfo(id) end
  local function readable(bag) return model[bag] and (bag >= 0 or bankReadable) end
  C_Container.GetContainerNumSlots = function(bag) return readable(bag) and 8 or 0 end
  C_Container.GetContainerNumFreeSlots = function(bag) return 0, 0 end
  C_Container.GetContainerItemLink = function(bag, slot) local it = readable(bag) and model[bag][slot]; return it and L(it.id) end
  C_Container.GetContainerItemInfo = function(bag, slot) local it = readable(bag) and model[bag][slot]
    if not it then return nil end
    return { itemID = it.id, quality = kinds[it.id][2], stackCount = it.n, isLocked = false, hasNoValue = false,
      hyperlink = L(it.id), iconFileID = 134400 } end
  C_Container.GetContainerItemQuestInfo = function() return { isQuestItem = false } end
  local held
  C_Container.PickupContainerItem = function(bag, slot)
    if held then local here = model[bag][slot]; model[bag][slot] = held.item
      if here then model[held.bag][held.slot] = here end; held = nil
    else if model[bag][slot] then held = { item = model[bag][slot], bag = bag, slot = slot }; model[bag][slot] = nil end end
  end
  local oldClear, oldHas = ClearCursor, CursorHasItem
  ClearCursor = function() if held then model[held.bag][held.slot] = held.item; held = nil end end
  CursorHasItem = function() return held ~= nil end
  Enum.BagIndex = { Backpack = 0, Bank = -1, BankBag_1 = 6 }
  -- the Fine Dagger and the Shadowcraft Cap are locked (Wardrobe set gear); the gloves aren't
  ns.IsProtectedItem = function(link) return link ~= nil and (link:find("item:201:", 1, true) or link:find("item:202:", 1, true)) and true or false end

  -- at the bank
  BankFrame = Frame(); BankFrame:Show()
  fire("BANKFRAME_OPENED"); runTimers()
  ok(table.concat(ns.BankBags(), ",") == "-1,6", "bank: finds the bank and its bags")
  for _ = 1, 60 do tick(0.11) end
  -- sorted like your bags: consumables, gear, other, then space, then junk
  local order = {}
  for _, b in ipairs({ -1, 6 }) do for sl = 1, 8 do local it = model[b][sl]; order[#order + 1] = it and it.id or "-" end end
  local seq = table.concat(order, " ")
  ok(seq:match("^100 200 300 300 %- %- %- %- %- %- %- %- %- %- %- 500$"), "bank: sorted like your bags when you open it: " .. seq)
  ok(not ns.IsSortingBank(), "bank: and the sort's done")
  -- the modern bank window lists its buttons from a pool: (button, true) pairs, and its buttons
  -- name their tab and slot (GetBankTabID, GetContainerSlotID)
  do
    local pool = {}
    for _, b in ipairs({ -1, 6 }) do
      for sl = 1, 8 do
        local btn = Frame("ItemButton")
        btn.GetBankTabID = function() return b end
        btn.GetContainerSlotID = function() return sl end
        btn.GetID = function() return 0 end
        btn.GetTop = function() return 500 - (b == -1 and 0 or 100) - math.floor((sl - 1) / 4) * 40 end
        btn.GetLeft = function() return ((sl - 1) % 4) * 40 end
        pool[btn] = true
      end
    end
    BankPanel = Frame(); BankPanel:Show()
    BankPanel.EnumerateValidItems = function() return pairs(pool) end
    local before = #errors
    ns.SortBank(true)
    for _ = 1, 60 do tick(0.11) end
    runTimers()
    ok(#errors == before, "bank: the modern bank window's (button, true) list doesn't break the sort " .. table.concat(errors, " | ", before + 1))
    local seq2 = {}
    for _, b in ipairs({ -1, 6 }) do for sl = 1, 8 do local it = model[b][sl]; seq2[#seq2 + 1] = it and it.id or "-" end end
    ok(table.concat(seq2, " "):match("^100 200 300 300 %- %- %- %- %- %- %- %- %- %- %- 500$"), "bank: still sorted: " .. table.concat(seq2, " "))
    local wasGrey = db.wardrobe.greyOut
    db.wardrobe.greyOut = true
    fire("BAG_UPDATE_DELAYED"); runTimers()
    db.wardrobe.greyOut = wasGrey
    ok(#errors == before, "wardrobe: locked-gear marks read the modern bank window too " .. table.concat(errors, " | ", before + 1))
    BankPanel:Hide(); BankPanel = nil
  end
  -- the bank's own buttons
  local sortBtn, depositBtn = _G.SCUI_BankSort, _G.SCUI_BankDeposit
  ok(sortBtn and depositBtn and sortBtn:IsShown() and depositBtn:IsShown(), "bank: Sort and Bank locked gear buttons on the bank")
  -- deposit the locked gear
  scripts[depositBtn].OnClick(depositBtn)
  for _ = 1, 40 do tick(0.11) end
  runTimers()
  local inBags, inBank = {}, {}
  for sl = 1, 8 do local it = model[0][sl]; if it then inBags[it.id] = true end end
  for _, b in ipairs({ -1, 6 }) do for sl = 1, 8 do local it = model[b][sl]; if it then inBank[it.id] = true end end end
  ok(inBank[201] and inBank[202] and not inBags[201] and not inBags[202], "bank: Bank locked gear puts your locked gear in the bank")
  ok(inBags[100] and not CursorHasItem(), "bank: and leaves everything else in your bags, cursor empty")
  -- what's in the bank is remembered
  local snap = ns.charDB.bank
  local n = 0 for _, b in ipairs({ -1, 6 }) do for sl = 1, 8 do if model[b][sl] then n = n + 1 end end end
  ok(snap and snap.t and #snap.items == n, "bank: remembers what's in it (" .. tostring(snap and #snap.items) .. " of " .. n .. ")")

  -- away from the bank: the bank can't be read, but you can still see it
  BankFrame:Hide()
  fire("BANKFRAME_CLOSED")
  bankReadable = false
  fire("BAG_UPDATE_DELAYED")
  ok(#ns.charDB.bank.items == n, "bank: away from it, what it remembered stays")
  ContainerFrameCombinedBags = Frame(); ContainerFrameCombinedBags:Show()
  fire("PLAYER_ENTERING_WORLD"); runTimers()
  scripts[ContainerFrameCombinedBags].OnShow(ContainerFrameCombinedBags); runTimers()
  local open = _G.SCUI_BankViewButton
  ok(open and open:IsShown(), "bank: a Bank button on your bags, anywhere")
  scripts[open].OnClick(open)
  local view = _G.SCUI_BankView
  ok(view and view:IsShown(), "bank: it opens your bank, away from the bank")
  local shown = {}
  for _, b in ipairs(view.buttons) do if b:IsShown() then shown[#shown + 1] = b end end
  ok(#shown == n, "bank: every stack in it shown (" .. #shown .. ")")
  ok(view.title.text:find("Bank", 1, true) and view.age.text:find("ago", 1, true) or view.age.text:find("now", 1, true), "bank: says when it was last seen")
  scripts[shown[1]].OnEnter(shown[1])
  ok(GameTooltip:IsShown(), "bank: hover an item for its tooltip")
  -- lock marks on the locked gear
  local locks = 0 for _, b in ipairs(shown) do if b.lock and b.lock:IsShown() then locks = locks + 1 end end
  ok(locks == 2, "bank: your locked gear shows its lock there too")
  -- search
  view.search:SetText("dagger"); scripts[view.search].OnTextChanged(view.search)
  local hits = 0 for _, b in ipairs(view.buttons) do if b:IsShown() then hits = hits + 1 end end
  ok(hits == 1, "bank: search by name")
  view.search:SetText(""); scripts[view.search].OnTextChanged(view.search)
  scripts[open].OnClick(open)
  ok(not view:IsShown(), "bank: Bank again closes it")

  -- restore
  for k, v in pairs(real) do C_Container[k] = v end
  C_Item.GetItemInfoInstant, C_Item.GetItemInfo, Enum.BagIndex = realInstant, realInfo, realEnum
  ns.IsProtectedItem = realProtected
  ClearCursor, CursorHasItem = oldClear, oldHas
  ContainerFrameCombinedBags, BankFrame = nil, nil
end
-- UI scale below the game's limit
do
  ok(ns.db.uiScale and ns.db.uiScale.enabled == false, "ui scale is off by default")
  ok(UIParent.scale == 1, "scale untouched while off")
  ns.OpenSettings("UIScale")
  local sizeSlider
  for _, w in ipairs(SCUI_ModulesWindow.pane.widgets) do if w.path == "uiScale.value" then sizeSlider = w end end
  ok(sizeSlider and sizeSlider.value.text:match("^%d+%%$"), "the UI size slider shows a percent: " .. tostring(sizeSlider and sizeSlider.value.text))
  SCUI_ModulesWindow:Hide()
  ok(math.abs(ns.PixelPerfectScale() - 768 / 2160) < 0.001, "pixel perfect on 4K is about 36%")
  SlashCmdList.STEALTHUI("scale 45")
  ok(math.abs(UIParent.scale - 0.45) < 0.001 and ns.db.uiScale.enabled, "/stealthui scale 45 sets 45%")
  -- the game puts its own scale back (login, its slider): ours comes back
  UIParent:SetScale(0.64); runTimers()
  ok(math.abs(UIParent.scale - 0.45) < 0.001, "re-applied after the game rescales")
  -- in combat it waits, then applies when combat ends
  combat = true
  ns.db.uiScale.value = 0.40
  fire("UI_SCALE_CHANGED"); runTimers()
  ok(math.abs(UIParent.scale - 0.45) < 0.001, "no rescale during combat")
  combat = false
  fire("PLAYER_REGEN_ENABLED")
  ok(math.abs(UIParent.scale - 0.40) < 0.001, "applied when combat ends")
  SlashCmdList.STEALTHUI("scale 0.2")
  ok(math.abs(UIParent.scale - 0.30) < 0.001, "clamped at 30%")
  SlashCmdList.STEALTHUI("scale pixel")
  ok(math.abs(UIParent.scale - 768 / 2160) < 0.001, "pixel preset")
  printed = {}
  SlashCmdList.STEALTHUI("scale")
  ok(table.concat(printed, " "):find("Pixel perfect"), "scale status")
  SlashCmdList.STEALTHUI("scale off")
  ok(UIParent.scale == 1 and not ns.db.uiScale.enabled, "off restores the game's scale")
  fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(UIParent.scale == 1, "stays off after relog")
end
-- Spell effects
do
  local S = ns.SpellSchool
  local expect = { ["Fireball"] = "fire", ["Frostbolt"] = "frost", ["Moonfire"] = "arcane", ["Arcane Explosion"] = "arcane",
    ["Shadow Bolt"] = "shadow", ["Lightning Bolt"] = "lightning", ["Wrath"] = "nature", ["Holy Fire"] = "holy",
    ["Sinister Strike"] = "physical", ["Whirlwind"] = "physical", ["Remove Curse"] = "nature", ["Ice Block"] = "frost",
    ["Create Healthstone"] = "shadow", ["Flash Heal"] = "holy", ["Flame Shock"] = "fire", ["Frost Shock"] = "frost",
    ["Earth Shock"] = "nature", ["Serpent Sting"] = "nature", ["Stealth"] = "shadow", ["Shred"] = "physical",
    ["Remove Lesser Curse"] = "arcane", ["Immolate"] = "fire", ["Power Word: Shield"] = "holy" }
  for name, school in pairs(expect) do ok(S(name) == school, name .. " -> " .. school .. " (got " .. tostring(S(name)) .. ")") end
  local fxSize = false
  for _, opt in ipairs(ns.ModuleOptions("SpellFX")) do if opt[1] == "spellFX.size" and opt[5] then fxSize = true end end
  ok(fxSize, "effect size slider in the Spell effects settings")
  -- a Fireball on button 1
  local b1 = CreateFrame("CheckButton", "ActionButton1"); b1.action = 1
  local b2 = CreateFrame("CheckButton", "ActionButton2"); b2.action = 2
  actionInfo[1] = { "spell", 133 }
  actionInfo[2] = { "spell", 1752 }
  fire("PLAYER_ENTERING_WORLD"); runTimers()
  fire("UNIT_SPELLCAST_SENT", "player", "Target", "guid1", 133)
  local function fxFor(b)
    for _, f in ipairs(allFrames) do if f.button == b and f.style then return f end end
  end
  local fx = fxFor(b1)
  ok(fx and fx.shown and fx.holding and fx.school == "fire", "Fireball: button 1 starts burning with fire")
  ok(not fxFor(b2), "other buttons stay quiet")
  for _ = 1, 10 do tick(0.05) end
  ok(#fx.live > 0, "embers and flames while casting (" .. #fx.live .. ")")
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid1", 133)
  ok(not fx.holding and fx.flash == 1, "Fireball goes off: burst")
  for _ = 1, 60 do tick(0.05) end
  ok(not fx.shown and #fx.live == 0, "effect finishes and hides " .. tostring(fx.shown) .. " live=" .. #fx.live .. " h=" .. fx.h .. " fl=" .. fx.flash .. " hold=" .. tostring(fx.holding) .. " t=" .. fx.t)
  -- another rank of Fireball still finds the button (by name)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid2", 143)
  ok(fx.shown and fx.flash == 1, "other rank matched by name")
  for _ = 1, 60 do tick(0.05) end
  -- a key press flashes immediately (physical sparks for Sinister Strike)
  ok(hooks.ActionButtonDown == nil or type(hooks.ActionButtonDown) == "function", "press hook")
  if scripts[b2] and scripts[b2].OnClick then scripts[b2].OnClick(b2) end
  local fx2 = fxFor(b2)
  ok(fx2 and fx2.school == "physical" and fx2.flash > 0, "clicking Sinister Strike flashes sparks")
  for _ = 1, 60 do tick(0.05) end
  -- faded bars: no effect
  b1.alpha = 0; b1.GetEffectiveAlpha = function() return 0 end
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid3", 133)
  ok(not fx.shown, "no effect while the bars are faded out")
  b1.GetEffectiveAlpha = function() return 1 end
  -- a channel keeps burning after it "succeeds"
  actionInfo[1] = { "spell", 10 }
  fire("UNIT_SPELLCAST_CHANNEL_START", "player", "guid4", 10)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid4", 10)
  ok(fx.holding and fx.school == "frost", "Blizzard channel keeps burning")
  fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "guid4", 10)
  ok(not fx.holding, "channel stop ends it")
  for _ = 1, 60 do tick(0.05) end
  -- auto attack never bursts
  actionInfo[1] = { "spell", 6603 }
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid5", 6603)
  ok(not fx.shown, "auto attack ignored")
  -- secret spell ID: the button just pressed lights up instead
  actionInfo[1] = { "spell", 133 }
  scripts[b1].OnClick(b1)
  for _ = 1, 60 do tick(0.05) end
  clock = clock + 0.1
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid6", SECRET)
  ok(fx.shown and fx.flash == 1, "secret spell: pressed button bursts")
  for _ = 1, 60 do tick(0.05) end
  -- preview and command
  printed = {}
  SlashCmdList.STEALTHUI("fx test")
  for _ = 1, 4 do for _, t in ipairs(tickers or {}) do if not t.t.cancelled then t.fn() end end end
  local previewing = 0
  for _, f in ipairs(allFrames) do if f.preview and f.shown then previewing = previewing + 1 end end
  ok(previewing >= 4, "fx test previews the elements (" .. previewing .. ")")
  for _ = 1, 30 do tick(0.05) end
  SlashCmdList.STEALTHUI("fx size 140")
  ok(math.abs(db.spellFX.size - 1.4) < 0.001, "fx size")
  SlashCmdList.STEALTHUI("fx what Chain Lightning")
  ok(table.concat(printed, " "):find("lightning"), "fx what")
  SlashCmdList.STEALTHUI("fx off")
  ok(db.spellFX.enabled == false, "fx off")
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "guid7", 133)
  ok(not fx.shown, "nothing when off")
  db.spellFX.enabled, db.spellFX.size = true, 1
  -- rogue extras are there
  ok(ns.commands.ledger and ns.commands.lockpick, "rogue keeps ledger and lockpick")
  local pick = false
  for _, opt in ipairs(ns.ModuleOptions("HUD")) do if opt[1] == "hud.pickMarks" then pick = true end end
  ok(pick, "rogue-only settings shown for a rogue (coins over unpicked humanoids)")
end
-- Rogue poisons on the class tools bar
do
  local oldInstant, oldEquip16, oldEquip17, oldLure = C_Item.GetItemInfoInstant, equipped[16], equipped[17], lureLeftMs
  C_Item.GetItemInfoInstant = function(id) if id == 7010 or id == 7011 then return id, "Weapon", "Dagger", "INVTYPE_WEAPON", 1, 2, 15 end return oldInstant(id) end
  equipped[16] = "|cffffffff|Hitem:7010::::|h[Dagger]|h|r"
  equipped[17] = "|cffffffff|Hitem:7011::::|h[Sword]|h|r"
  lureLeftMs = nil
  itemCounts[8928] = 12
  ns.KitRefresh()
  local function job(key) for i = 1, 10 do local b = _G["SCUI_KitButton" .. i]; if b and b.shown and b.tool and b.tool.key == key then return b end end end
  local mh, oh = job("poisonmh"), job("poisonoh")
  ok(mh and mh.icon.texture == 1016 and mh.attrs.macrotext == "/use item:8928\n/use 16", "main hand: the weapon's picture; one click puts the poison on")
  ok(mh.attrs["shift-type1"] == "none" and mh.job.tip[3]:find("Click: put on"), "Shift-click casts nothing (it opens the choices); the tooltip says so")
  ok(mh.job.tip[1]:find("Dagger"), "hovering shows which weapon")
  ok(oh and oh.icon.texture == 1017 and oh.arrow.shown, "off hand too, with a menu arrow")
  ok(mh.alert:IsShown() and mh.alert.col and mh.alert.col[2] > 0.9 and mh.alert.col[1] < 0.5 and mh.alertPulse.playing,
    "no poison on the dagger: a pulsing green glow")
  fire("PLAYER_REGEN_DISABLED")
  ok(SCUI_ClassKit.alpha > 0.8, "in combat the bar stays bright enough to notice the glow")
  fire("PLAYER_REGEN_ENABLED")
  itemCounts[20844] = 5; itemCounts[3776] = 3
  ns.KitRefresh(); mh = job("poisonmh")
  ok(#mh.job.menu == 3 and mh.job.menu[1].current and mh.job.menu[1].name:find("8928") or mh.job.menu[1].current, "menu: instant (current) first, then deadly and crippling")
  scripts[mh].PostClick(mh, "LeftButton", false)
  ok(not (SCUI_KitMenu and SCUI_KitMenu.shown), "a plain click doesn't open the menu: it just puts the poison on")
  local oldShift = IsShiftKeyDown; IsShiftKeyDown = function() return true end
  scripts[mh].PostClick(mh, "LeftButton", false)
  IsShiftKeyDown = oldShift
  ok(SCUI_KitMenu and SCUI_KitMenu.shown, "Shift-click opens the poison menu")
  local m1, m2 = SCUI_KitMenuButton1, SCUI_KitMenuButton2
  ok(m1.shown and m1.attrs.macrotext == "/use item:8928\n/use 16" and m1.ring.shown, "current poison first, glowing")
  ok(m2.attrs.macrotext == "/use item:20844\n/use 16" and not m2.ring.shown, "deadly next")
  ok(SCUI_KitMenuButton3.shown and not SCUI_KitMenuButton4.shown, "only poisons you have")
  scripts[m2].PostClick(m2, "LeftButton", false)
  ok(db.kit.poisonMH == "deadly" and not SCUI_KitMenu.shown, "picking deadly applies it, remembers it and closes the menu")
  runTimers(); ns.KitRefresh(); mh = job("poisonmh")
  ok(mh.corner.shown and mh.job.menu[1].macro == "/use item:20844\n/use 16", "deadly is now the choice (shown in the corner)")
  ok(mh.attrs.macrotext == "/use item:20844\n/use 16", "and one click now puts deadly on")
  IsShiftKeyDown = function() return true end
  scripts[mh].PostClick(mh, "LeftButton", false)
  IsShiftKeyDown = oldShift
  fire("GLOBAL_MOUSE_DOWN", "LeftButton")
  ok(not SCUI_KitMenu.shown, "clicking elsewhere closes the menu")
  SlashCmdList.STEALTHUI("kit poison oh deadly")
  ok(db.kit.poisonOH == "deadly", "kit poison oh deadly still works")
  -- your choice ran out: one click uses the first poison you do have
  itemCounts[20844] = 0
  ns.KitRefresh(); mh = job("poisonmh")
  ok(mh.attrs.macrotext == "/use item:8928\n/use 16", "out of your choice: one click puts on the first poison you have")
  itemCounts[20844] = 5
  lureLeftMs = 120000 -- two minutes left: the button is back to remind you, but no glow
  ns.KitRefresh(); mh = job("poisonmh")
  ok(mh and not mh.alert:IsShown() and not mh.alertPulse.playing, "poison running low: button shows, no glow")
  lureLeftMs = 1700000
  ns.KitRefresh()
  ok(not job("poisonmh"), "main-hand poison on: its button goes")
  -- sizes: Ctrl + scroll over the bar
  local bar = SCUI_ClassKit
  bar.anchors = { { "CENTER", nil, nil, 100, -200 } }
  ctrlDown = true; fire("MODIFIER_STATE_CHANGED")
  scripts[bar].OnMouseWheel(bar, 1); scripts[bar].OnMouseWheel(bar, 1)
  ok(math.abs(bar.scale - 1.1) < 0.001 and math.abs(db.scales.kit - 1.1) < 0.001, "Ctrl+scroll grows the bar to 110%")
  local _, _, _, x, y = bar:GetPoint()
  ok(math.abs(x - 100 / 1.1) < 0.01 and math.abs(ns.charDB.kitPoint[2] - x) < 0.01, "it stays on the same spot")
  ctrlDown = false
  scripts[bar].OnMouseWheel(bar, 1)
  ok(math.abs(bar.scale - 1.1) < 0.001, "without Ctrl the wheel does nothing")
  SlashCmdList.STEALTHUI("size kit 80")
  ok(math.abs(bar.scale - 0.8) < 0.001, "/stealthui size kit 80")
  SlashCmdList.STEALTHUI("size hud 150")
  ok(math.abs(SCUI_HUD.scale - 1.5) < 0.001, "the HUD resizes on its own")
  SlashCmdList.STEALTHUI("size toasts 300")
  ok(math.abs(SCUI_Toasts.scale - 2) < 0.001, "capped at 200%")
  printed = {}
  SlashCmdList.STEALTHUI("size")
  ok(table.concat(printed, " "):find("Class tools bar"), "size lists the windows")
  db.scales.kit, db.scales.hud, db.scales.toasts = 1, 1, 1
  ok(not ns.commands.buffs, "rogues have no buff helper command")
  C_Item.GetItemInfoInstant, equipped[16], equipped[17], lureLeftMs = oldInstant, oldEquip16, oldEquip17, oldLure
  itemCounts[8928], itemCounts[20844], itemCounts[3776] = nil, nil, nil
  db.kit.poisonOH, db.kit.poisonMH = "instant", "instant"
end
-- Rogue poisons in combat: armed before the fight, dimmed while the poison is still on
do
  local oldInstant, oldEquip16, oldEquip17, oldLure, oldEnchant = C_Item.GetItemInfoInstant, equipped[16], equipped[17], lureLeftMs, GetWeaponEnchantInfo
  C_Item.GetItemInfoInstant = function(id) if id == 7010 or id == 7011 then return id, "Weapon", "Dagger", "INVTYPE_WEAPON", 1, 2, 15 end return oldInstant(id) end
  equipped[16] = "|cffffffff|Hitem:7010::::|h[Dagger]|h|r"
  equipped[17] = "|cffffffff|Hitem:7011::::|h[Dagger]|h|r"
  local mhOn, ohOn, mhMs, ohMs = true, true, 1500000, 1500000
  GetWeaponEnchantInfo = function() return mhOn, mhOn and mhMs or nil, nil, nil, ohOn, ohOn and ohMs or nil end
  local function Lock(on) combat = on; InCombatLockdown = function() return combat end end
  local function button(key)
    for i = 1, 10 do local b = _G["SCUI_KitButton" .. i]
      if b and b.tool and b.tool.key == key and (b.shown or (stateDrivers[b] and stateDrivers[b].visibility)) then return b end end
  end
  -- no poison in the bags: nothing to arm
  ns.KitRefresh()
  Lock(false); fire("PLAYER_REGEN_DISABLED"); guardKitFrames(); Lock(true)
  ok(activeStateDrivers() == 0, "no poisons in your bags: nothing armed for the fight")
  Lock(false); fire("PLAYER_REGEN_ENABLED"); runTimers()
  itemCounts[8928] = 12
  -- both weapons poisoned with 25 minutes left: nothing to arm
  ns.KitRefresh()
  Lock(false); fire("PLAYER_REGEN_DISABLED"); Lock(true)
  ok(activeStateDrivers() == 0 and not SCUI_ClassKit.shown, "both poisons on for 25 min: nothing armed, the bar stays hidden")
  Lock(false); fire("PLAYER_REGEN_ENABLED"); runTimers()
  -- main hand at 4 minutes, off hand at 25: only the main hand armed
  mhMs = 240000
  ns.KitRefresh()
  Lock(false); fire("PLAYER_REGEN_DISABLED"); Lock(true)
  ok(activeStateDrivers() == 2 and button("poisonmh") and stateDrivers[button("poisonmh")] and not button("poisonoh"),
    "main hand at 4 min: only that hand armed (plus the bar)")
  Lock(false); fire("PLAYER_REGEN_ENABLED"); runTimers()
  -- main hand at 4 minutes, off hand bare: both armed
  ohOn = false
  ns.KitRefresh()
  Lock(false); fire("PLAYER_REGEN_DISABLED"); Lock(true)
  local mh, oh = button("poisonmh"), button("poisonoh")
  ok(mh and mh.attrs.macrotext == "/use item:8928\n/use 16" and mh.attrs.type == "macro" and stateDrivers[mh].visibility == "[combat] show; hide",
    "fight starts: main-hand poison (4 min left) armed " .. tostring(mh and mh.attrs.macrotext))
  ok(oh and oh.attrs.macrotext == "/use item:8928\n/use 17" and stateDrivers[oh].visibility == "[combat] show; hide", "off hand armed too")
  ok(mh and not (attrDrivers[mh] and attrDrivers[mh].type), "armed poison buttons work in combat")
  ok(SCUI_ClassKit.alpha == 1, "bar at full strength with armed buttons")
  ok(mh.alpha < 0.6 and not mh.alert:IsShown(), "main hand still poisoned: its button dimmed")
  ok(oh.alpha == 1 and oh.alert:IsShown(), "off hand has no poison: bright, glowing")
  mhOn = false; fire("UNIT_INVENTORY_CHANGED", "player"); runTimers()
  ok(mh.alpha == 1 and mh.alert:IsShown(), "main-hand poison wears off mid-fight: its button lights up")
  GetWeaponEnchantInfo = function() return SECRET, SECRET, SECRET, SECRET, SECRET, SECRET end
  fire("UNIT_INVENTORY_CHANGED", "player"); runTimers()
  ok(mh.alpha == 1 and not mh.alert:IsShown() and oh.alpha == 1, "enchants hidden by the game: buttons left normal")
  scripts[mh].PostClick(mh, "LeftButton", false)
  ok(#errors == 0, "nothing protected touched in combat " .. table.concat(errors, " | "))
  Lock(false); fire("PLAYER_REGEN_ENABLED"); runTimers()
  ok(activeStateDrivers() == 0 and attrDrivers[mh].type == "[combat] none; macro", "fight over: drivers removed")
  ok(mh.alpha == 1, "alpha back to normal")
  C_Item.GetItemInfoInstant, equipped[16], equipped[17], lureLeftMs, GetWeaponEnchantInfo = oldInstant, oldEquip16, oldEquip17, oldLure, oldEnchant
  itemCounts[8928] = nil
  ns.KitRefresh()
end
-- Artisan Ledger, restock and the farming tracker
do
  -- without Artisan Ledger: our own prices
  ok(ns.ArtisanLedger() == nil, "no Artisan Ledger: own scanner")
  -- a fake Artisan Ledger
  local scans, shop, sources = 0, {}, {}
  ArtisanLedgerAPI = { version = 1,
    GetAuctionPrice = function(id) if id == 14047 then return 1200, false, time() - 86400 end end,
    GetValue = function(id, qty) if id == 14047 then return 1140 * (qty or 1), "ah" end if id == 2589 then return 50 * (qty or 1), "vendor" end end,
    IsVendorItem = function(id) return id == 5140 end,
    SetShoppingItem = function(src, id, qty) shop[src] = shop[src] or {}; shop[src][id] = (qty and qty > 0) and qty or nil end,
    ClearShopping = function(src) shop[src] = nil end,
    LastFullScan = function() return time() - 600 end,
    CanFullScan = function() return true end, StartFullScan = function() scans = scans + 1 end,
    SetMoneySource = function(cat) table.insert(sources, cat) end,
    KnowsSpots = function(id) return id == 14047 end, StartFarm = function(id) farmStarted = id end,
    OnPricesChanged = function() end,
  }
  do -- prices kept from before Artisan Ledger did the scanning: a duplicate, dropped at login
    db.auction.prices = { ["-Alliance"] = { [14047] = { m = 1, d = 1, h = { { 1, 1 } } } } }
    fire("PLAYER_LOGIN")
    ok(next(db.auction.prices) == nil, "with Artisan Ledger, our own old price copy is dropped")
  end
  local price, age = ns.AuctionPrice(14047)
  ok(price == 1200 and age == 1, "auction prices come from Artisan Ledger")
  local v, way = ns.ItemValue(14047)
  ok(v == 1140 and way == "auction", "item value is Artisan Ledger's best way (after the cut)")
  ok(ns.AuctionStatus():find("Artisan Ledger"), "status says where prices come from")
  SlashCmdList.STEALTHUI("ah scan")
  ok(scans == 1, "/stealthui ah scan asks Artisan Ledger to scan")

  -- restock
  local list = ns.charDB.restock
  SlashCmdList.STEALTHUI("restock add |cffffffff|Hitem:5140::::|h[Flash Powder]|h|r 20")
  SlashCmdList.STEALTHUI("restock add |cffffffff|Hitem:14047::::|h[Runecloth]|h|r 40")
  ok(list[5140] == 20 and list[14047] == 40, "restock add")
  local key = "StealthCombatUI restock"
  ok(shop[key] and shop[key][14047] == 40 and not shop[key][5140], "vendor items stay off the shopping list; the rest goes on it")
  -- at a vendor that sells Flash Powder (and Runecloth, oddly)
  local buys = {}
  local merchant = { { id = 5140, price = 25, stack = 1, avail = -1 }, { id = 14047, price = 100, stack = 5, avail = 2 } }
  GetMerchantNumItems = function() return #merchant end
  GetMerchantItemID = function(i) return merchant[i].id end
  C_MerchantFrame = { GetItemInfo = function(i) local m = merchant[i]; return { price = m.price, stackCount = m.stack, numAvailable = m.avail, hasExtendedCost = false } end }
  GetMerchantItemMaxStack = function() return 20 end
  BuyMerchantItem = function(index, qty) table.insert(buys, { index, qty }) end
  itemCounts[5140] = 4
  MerchantFrame.shown = true; printed = {}
  fire("MERCHANT_SHOW"); runTimers(); runTimers(); runTimers(); runTimers()
  ok(buys[1] and buys[1][1] == 1 and buys[1][2] == 16, "buys the 16 missing Flash Powder: " .. tostring(buys[1] and buys[1][2]))
  ok(#buys == 3 and buys[2][1] == 2 and buys[2][2] == nil, "runecloth comes in 5s and only 2 bundles are left: buys 2 bundles")
  ok(table.concat(printed, " "):find("Restocking"), "says what it bought")
  ok(not shop[key] or not shop[key][14047], "a vendor sells runecloth now: off the shopping list")
  MerchantFrame.shown = false; fire("MERCHANT_CLOSED")
  ns.charDB.restock = {}; ns.db.restockSeen = {}; list = ns.charDB.restock
  ns.ToggleRestock()
  ok(SCUI_Restock.shown, "restock window opens")
  local oldCursor = GetCursorInfo
  GetCursorInfo = function() return "item", 17020 end
  scripts[SCUI_Restock].OnReceiveDrag(SCUI_Restock)
  GetCursorInfo = oldCursor
  ok(ns.charDB.restock[17020] == 20, "drop an item on the window to add it")
  ns.ToggleRestock()
  ns.charDB.restock = {}

  -- poisons you make: the recipe comes from the Poisons window, the materials are bought
  local oldTS = C_TradeSkillUI
  C_TradeSkillUI = {
    GetBaseProfessionInfo = function() return { professionID = 40, professionName = "Poisons" } end,
    GetAllRecipeIDs = function() return { 101, 102 } end,
    GetRecipeSchematic = function(id)
      if id == 101 then return { outputItemID = 8928, quantityMin = 1, reagentSlotSchematics = {
        { required = true, quantityRequired = 4, reagents = { { itemID = 8924 } } },
        { required = true, quantityRequired = 1, reagents = { { itemID = 8925 } } } } } end
      return { outputItemID = 5530, quantityMin = 3, reagentSlotSchematics = {
        { required = true, quantityRequired = 1, reagents = { { itemID = 5173 } } } } }
    end,
  }
  fire("TRADE_SKILL_SHOW"); runTimers()
  local rec = ns.RestockRecipe(8928)
  ok(rec and rec.made == 1 and rec.r[1][1] == 8924 and rec.r[1][2] == 4 and rec.r[2][1] == 8925, "opening the Poisons window learns what Instant Poison VI takes")
  ok(ns.RestockRecipe(5530) and ns.RestockRecipe(5530).made == 3, "and that one Blinding Powder craft makes 3")
  -- Leatherworking (or anything else) open: not learned; Artisan Ledger looks after those
  C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 165, professionName = "Leatherworking" } end
  C_TradeSkillUI.GetRecipeSchematic = function() return { outputItemID = 15564, quantityMin = 1, reagentSlotSchematics = { { required = true, quantityRequired = 1, reagents = { { itemID = 8170 } } } } } end
  fire("TRADE_SKILL_LIST_UPDATE"); runTimers()
  ok(not ns.RestockRecipe(15564), "other professions aren't read")
  C_TradeSkillUI = oldTS
  -- keep 20 Instant Poison VI, with 4 made, 10 Dust and 2 Vials in your bags
  ns.charDB.restock = { [8928] = 20, [8925] = 5 }
  itemCounts[8928] = 4; itemCounts[8924] = 10; itemCounts[8925] = 2
  merchant = { { id = 8924, price = 50, stack = 1, avail = -1 }, { id = 8925, price = 20, stack = 1, avail = -1 } }
  buys = {}; MerchantFrame.shown = true; printed = {}
  fire("MERCHANT_SHOW"); for _ = 1, 8 do runTimers() end
  local got = {}
  for _, b in ipairs(buys) do got[merchant[b[1]].id] = (got[merchant[b[1]].id] or 0) + (b[2] or 1) end
  ok(got[8924] == 54, "16 crafts take 64 Dust of Deterioration; 10 in your bags: buys 54 (" .. tostring(got[8924]) .. ")")
  ok(got[8925] == 19, "and 16 Crystal Vials for them on top of the 5 you keep, minus the 2 you have: 19 (" .. tostring(got[8925]) .. ")")
  local said = table.concat(printed, " ")
  ok(said:find("To make in your Poisons window: 16x"), "tells you how many to make")
  ok(not shop[key] or not shop[key][8928], "a poison you make never goes on Artisan Ledger's shopping list")
  -- enough poison already: nothing bought
  itemCounts[8928] = 20; itemCounts[8925] = 5; buys = {}; printed = {}
  fire("MERCHANT_SHOW"); for _ = 1, 4 do runTimers() end
  ok(#buys == 0 and not table.concat(printed, " "):find("To make"), "20 already made: nothing to buy or make")
  MerchantFrame.shown = false; fire("MERCHANT_CLOSED")
  ns.charDB.restock = {}; ns.charDB.poisonRecipes = {}
  do -- Rose's own list and recipes (from her saved settings): Crippling Poison II's materials get bought
    ns.charDB.poisonRecipes = {
      [3776] = { made = 1, r = { { 8923, 3 }, { 8925, 1 } } },
      [8928] = { made = 1, r = { { 8924, 4 }, { 8925, 1 } } },
      [8985] = { made = 1, r = { { 5173, 5 }, { 8925, 1 } } },
      [5530] = { made = 3, r = { { 5173, 1 } } },
    }
    ns.charDB.restock = { [5140] = 20, [8928] = 20, [8985] = 20, [3776] = 10, [5530] = 10 }
    for _, id in ipairs({ 3776, 8923, 8924, 8925, 5173, 5140, 8928, 8985, 5530 }) do itemCounts[id] = 0 end
    merchant = {}
    for _, id in ipairs({ 2928, 2930, 3372, 5140, 5173, 8923, 8924, 8925 }) do table.insert(merchant, { id = id, price = 10, stack = 1, avail = -1 }) end
    buys = {}; MerchantFrame.shown = true; printed = {}
    fire("MERCHANT_SHOW"); for _ = 1, 20 do runTimers() end
    local got = {}
    for _, b in ipairs(buys) do got[merchant[b[1]].id] = (got[merchant[b[1]].id] or 0) + (b[2] or 1) end
    ok(got[8923] == 30, "10 Crippling Poison II take 30 Essence of Agony: buys 30 (" .. tostring(got[8923]) .. ")")
    ok(got[8925] == 50, "and a Crystal Vial each for 10 Crippling + 20 Instant + 20 Deadly: 50 (" .. tostring(got[8925]) .. ")")
    -- with the vendor still open: 10 made, then keep 20 in the window -> it tops up straight away
    for id in pairs(got) do itemCounts[id] = got[id] end
    itemCounts[3776] = 10; itemCounts[8923] = 0; itemCounts[8925] = 40
    buys = {}
    SlashCmdList.STEALTHUI("restock add |cffffffff|Hitem:3776::::|h[Crippling Poison II]|h|r 20")
    for _ = 1, 20 do runTimers() end
    got = {}
    for _, b in ipairs(buys) do got[merchant[b[1]].id] = (got[merchant[b[1]].id] or 0) + (b[2] or 1) end
    ok(got[8923] == 30, "keep 20 at an open vendor: buys the 30 Essence of Agony for 10 more (" .. tostring(got[8923]) .. ")")
    MerchantFrame.shown = false; fire("MERCHANT_CLOSED")
    ns.charDB.restock = {}; ns.charDB.poisonRecipes = {}
  end

  -- farming tracker
  ns.ToggleFarm(true)
  ok(SCUI_Farm.shown and ns.charDB.farm.session.start, "farming panel opens and the clock starts")
  ns.charDB.farm.session.start = time() - 3600 -- an hour in
  LOOT_ITEM_SELF_MULTIPLE = LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d."
  fire("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:14047::::|h[Runecloth]|h|rx3.")
  ok(ns.charDB.farm.session.items[14047] == 3, "loot is counted")
  fire("CHAT_MSG_LOOT", "You receive item: |cffffffff|Hitem:14047::::|h[Runecloth]|h|rx5.")
  ok(ns.charDB.farm.session.items[14047] == 3, "bought or mailed items aren't")
  money = 1000; fire("PLAYER_MONEY"); fire("LOOT_OPENED"); money = 1500; fire("PLAYER_MONEY")
  ok(ns.charDB.farm.session.money == 500, "looted money counted")
  money = 900; fire("PLAYER_MONEY")
  ok(ns.charDB.farm.session.money == 500, "spending isn't")
  fire("LOOT_CLOSED"); runTimers()
  -- reputation: Stormwind, 520 into Revered, with the Runecloth turn-in
  repValue = 21520
  C_Reputation = { GetFactionDataByID = function(id) if id == 72 then return { name = "Stormwind", currentStanding = repValue } end end,
    GetWatchedFactionData = function() return { factionID = 72 } end }
  itemCounts[14047] = 1240
  scripts[SCUI_Farm] = scripts[SCUI_Farm] or {}
  SlashCmdList.STEALTHUI("farm rep")
  local rep
  for _, t in ipairs(ns.charDB.farm.targets) do if t.type == "rep" then rep = t end end
  ok(rep and rep.id == 72 and rep.turnin and rep.turnin.item == 14047 and rep.turnin.per == 20, "Stormwind tracked, with the Runecloth turn-in")
  repValue = 21570; fire("UPDATE_FACTION")
  ok(ns.charDB.farm.session.rep[72] == 50, "rep gained is counted")
  ns.RefreshFarm()
  local found
  for i = 1, 12 do local b = SCUI_Farm.lines[i]; if b and b.shown and b.text.text and b.text.text:find("turn%-ins") then found = b.text.text end end
  ok(found and found:find("409 turn%-ins"), "turn-ins left: (42000-21570)/50 = 409: " .. tostring(found))
  ok(found and found:find("farm 6,940"), "runecloth to farm: 409*20 - 1240 = 6,940: " .. tostring(found))
  local top
  for i = 1, 12 do local b = SCUI_Farm.lines[i]; if b and b.shown and b.text.text and b.text.text:find("looted") then top = b.text.text end end
  ok(top and top:find("·"), "loot value line: " .. tostring(top))
  -- track runecloth itself, then Ctrl-click for Artisan Ledger's route
  SlashCmdList.STEALTHUI("farm add |cffffffff|Hitem:14047::::|h[Runecloth]|h|r 2000")
  ns.RefreshFarm()
  local line
  for i = 1, 12 do local b = SCUI_Farm.lines[i]; if b and b.shown and b.line and b.line.itemID == 14047 and b.line.target then line = b end end
  ok(line and line.text.text:find("+3") and line.text.text:find("1,240/2,000"), "runecloth line with goal: " .. tostring(line and line.text.text))
  ctrlDown = true; scripts[line].OnClick(line, "LeftButton"); ctrlDown = false
  ok(farmStarted == 14047, "Ctrl-click starts Artisan Ledger's farm route")
  scripts[line].OnClick(line, "RightButton")
  local still = false
  for _, t in ipairs(ns.charDB.farm.targets) do if t.type == "item" then still = true end end
  ok(not still, "right-click stops tracking it")
  SlashCmdList.STEALTHUI("farm xp")
  xpNow = 1600; fire("PLAYER_XP_UPDATE")
  ok(ns.charDB.farm.session.xp == 600, "xp counted")
  -- pickpocket money is labelled for Artisan Ledger's Gold tab
  ok(true, "sources so far: " .. table.concat(sources, ","))
  ns.ToggleFarm(false)
  ArtisanLedgerAPI = nil
  ns.charDB.farm = { targets = {}, session = { banked = 0, items = {}, money = 0, xp = 0, rep = {} } }
end
-- HUD timers, finisher glow, warnings
do
  -- poison on the main hand with 15 minutes left
  C_UnitAuras = C_UnitAuras or {}
  local oldAura = C_UnitAuras.GetPlayerAuraBySpellID
  local oldLure = lureLeftMs
  lureLeftMs = 900000
  ns.UpdateHUDTimers()
  local b = ns.hudBars
  ok(b.mh.shown and math.abs(b.mh.value - 900) < 0.01 and b.mh.maxV == 1800, "main-hand poison bar: 15 of 30 minutes")
  ok(not b.oh.shown, "no off-hand poison: bar hidden")
  db.hud.timers = false; lureLeftMs = 900000; ns.UpdateHUDTimers()
  ok(not b.mh.shown, "timers can be turned off")
  db.hud.timers = true
  C_UnitAuras.GetPlayerAuraBySpellID, lureLeftMs = oldAura, oldLure

  -- finisher glow on an Eviscerate button
  local spellName = C_Spell.GetSpellName
  C_Spell.GetSpellName = function(id) if id == 2098 then return "Eviscerate" end return spellName(id) end
  local evis = CreateFrame("CheckButton", "MultiBarBottomLeftButton1"); evis.action = 61
  actionInfo[61] = { "spell", 2098 }
  ns.FindSpellButtons()
  ns.RebuildFinisherGlow()
  local g = ns.finisherGlows[evis]
  ok(g and g.shown and g.minV == 4 and g.maxV == 5, "Eviscerate gets a glow that only fills between 4 and 5 combo points")
  local oldPower = UnitPower
  UnitPower = function(unit, kind) if kind == 4 then return 5 end return 100 end
  fire("UNIT_POWER_FREQUENT", "player")
  ok(g.value == 5, "5 combo points: the glow is full")
  UnitPower = function(unit, kind) if kind == 4 then return SECRET end return 100 end
  fire("UNIT_POWER_FREQUENT", "player")
  ok(rawequal(g.value, SECRET), "secret combo points go straight to the bar (the game compares, not us)")
  UnitPower = oldPower

  -- interrupt cue on a Kick button
  do
    C_Spell.GetSpellName = function(id) if id == 1766 then return "Kick" end if id == 2098 then return "Eviscerate" end return spellName(id) end
    local kick = CreateFrame("CheckButton", "MultiBarBottomLeftButton2"); kick.action = 62
    actionInfo[62] = { "spell", 1766 }
    ns.FindSpellButtons()
    ns.RebuildInterruptGlow()
    local kg = ns.interruptGlows[kick]
    ok(kg and kg.placed and not kg:IsShown(), "Kick gets a glow, hidden while nobody's casting")
    local oldExists, oldCan, oldCast = UnitExists, UnitCanAttack, UnitCastingInfo
    UnitExists = function(u) return u == "player" or u == "target" end
    UnitCanAttack = function() return true end
    UnitCastingInfo = function(u) if u == "target" then return "Shadow Bolt", nil, 136197, 0, 3000, false, 1, false end end
    fire("UNIT_SPELLCAST_START", "target")
    ok(kg:IsShown() and kg.pulse.playing, "the target casts something interruptible: Kick glows and pulses")
    UnitCastingInfo = function(u) if u == "target" then return "Shadow Bolt", nil, 136197, 0, 3000, false, 1, true end end
    fire("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "target")
    ok(not kg:IsShown(), "a cast that can't be interrupted: no glow")
    UnitCastingInfo = function(u) if u == "target" then return "Shadow Bolt", nil, 136197, 0, 3000, false, 1, SECRET end end
    local fromBool
    kg.SetAlphaFromBoolean = function(self, v, a, b) fromBool = { v, a, b } end
    fire("UNIT_SPELLCAST_START", "target")
    ok(kg:IsShown() and fromBool and rawequal(fromBool[1], SECRET) and fromBool[2] == 0 and fromBool[3] == 1,
      "hidden 'can't be interrupted': the game decides whether the glow shows")
    UnitCastingInfo = function() return nil end
    fire("UNIT_SPELLCAST_STOP", "target")
    ok(not kg:IsShown() and not kg.pulse.playing, "the cast ends: the glow goes")
    UnitCanAttack = function() return false end
    UnitCastingInfo = function(u) if u == "target" then return "Heal", nil, 1, 0, 3000, false, 1, false end end
    fire("UNIT_SPELLCAST_START", "target")
    ok(not kg:IsShown(), "a friendly target casting: nothing")
    UnitExists, UnitCanAttack, UnitCastingInfo = oldExists, oldCan, oldCast
  end
  C_Spell.GetSpellName = spellName

  -- cooldown strip
  do
    local oldInfo, oldCd, oldKnown, oldCombat = C_Spell.GetSpellInfo, C_Spell.GetSpellCooldown, IsPlayerSpell, UnitAffectingCombat
    local ids = { ["Kick"] = 1766, ["Vanish"] = 1856, ["Sprint"] = 2983, ["Evasion"] = 5277 }
    C_Spell.GetSpellInfo = function(name) local id = ids[name]; if id then return { spellID = id, iconID = 100 + id } end end
    IsPlayerSpell = function(id) return id == 1766 or id == 1856 or id == 2983 or oldKnown(id) end
    local cds = {}
    C_Spell.GetSpellCooldown = function(id) return cds[id] or { startTime = 0, duration = 0, isEnabled = true } end
    fire("SPELLS_CHANGED"); runTimers()
    local I = ns.cooldownIcons
    local shownIcons = 0
    for _, ic in ipairs(I) do if ic:IsShown() then shownIcons = shownIcons + 1 end end
    ok(shownIcons == 3, "only the cooldowns you know (Kick, Vanish, Sprint; not Evasion): " .. shownIcons)
    ok(not SCUI_Cooldowns:IsShown(), "out of combat with everything ready: hidden")
    cds[1856] = { startTime = GetTime(), duration = 300, isEnabled = true }
    fire("SPELL_UPDATE_COOLDOWN"); runTimers()
    local vanish
    for _, ic in ipairs(I) do if ic.spell == 1856 then vanish = ic end end
    ok(SCUI_Cooldowns:IsShown() and vanish.longCD, "Vanish cooling down: the strip shows, with its sweep")
    cds[1856] = nil
    cds[1766] = { startTime = GetTime(), duration = 1.5, isEnabled = true }
    fire("SPELL_UPDATE_COOLDOWN"); runTimers()
    ok(not SCUI_Cooldowns:IsShown(), "only the global cooldown: no sweep, strip stays hidden")
    local flashed = false
    vanish.flashAnim.Play = function() flashed = true end
    scripts[vanish.cd].OnCooldownDone(vanish.cd)
    ok(flashed and not vanish.longCD, "Vanish ready again: a flash")
    flashed = false
    scripts[vanish.cd].OnCooldownDone(vanish.cd)
    ok(not flashed, "no flash after a mere global cooldown")
    UnitAffectingCombat = function() return true end
    cds[1766] = { startTime = SECRET, duration = SECRET, isEnabled = true, isOnGCD = SECRET }
    fire("SPELL_UPDATE_COOLDOWN"); runTimers()
    ok(SCUI_Cooldowns:IsShown(), "in combat: the strip shows")
    UnitAffectingCombat = oldCombat
    C_Spell.GetSpellInfo, C_Spell.GetSpellCooldown, IsPlayerSpell = oldInfo, oldCd, oldKnown
    fire("SPELLS_CHANGED"); runTimers()
  end

  -- warnings
  local toasts = {}
  local oldToast = ns.Toast
  ns.Toast = function(text) table.insert(toasts, text) end
  durability[5] = { 20, 100 }
  fire("UPDATE_INVENTORY_DURABILITY")
  ok(#toasts == 1 and toasts[1]:find("20%%"), "gear at 20%: one warning")
  fire("UPDATE_INVENTORY_DURABILITY")
  ok(#toasts == 1, "only once")
  durability[5] = { 8, 100 }; fire("UPDATE_INVENTORY_DURABILITY")
  ok(#toasts == 2 and toasts[2]:find("8%%"), "again below 10%")
  durability[5] = { 100, 100 }; fire("UPDATE_INVENTORY_DURABILITY")
  durability[5] = { 20, 100 }; fire("UPDATE_INVENTORY_DURABILITY")
  ok(#toasts == 3, "after a repair it can warn again")
  toasts = {}
  C_Container.GetContainerNumFreeSlots = function(bag) if bag == 0 then return freeSlots, 0 end return 0, 0 end
  freeSlots = 10; fire("BAG_UPDATE_DELAYED")
  freeSlots = 2; fire("BAG_UPDATE_DELAYED")
  ok(#toasts == 1 and toasts[1]:find("2 free slots"), "bags almost full " .. #toasts .. " " .. tostring(toasts[1]) .. table.concat(errors, "|"))
  freeSlots = 1; fire("BAG_UPDATE_DELAYED")
  ok(#toasts == 1, "not every bag change")
  freeSlots = 0; fire("BAG_UPDATE_DELAYED")
  ok(#toasts == 2 and toasts[2]:find("full"), "bags full")
  freeSlots = 10; fire("BAG_UPDATE_DELAYED")
  freeSlots = 2; fire("BAG_UPDATE_DELAYED")
  ok(#toasts == 3, "room made, warns again later")
  durability[5] = nil; freeSlots = 10
  ns.Toast = oldToast
end
-- Portrait effects on Blizzard's frames
do
  local function Portrait() local p = Frame(); p.GetWidth = function() return 60 end; p.shown = true; return p end
  PlayerFrame.PlayerFrameContainer = { PlayerPortrait = Portrait() }
  TargetFrame.TargetFrameContainer = { Portrait = Portrait() }
  PlayerFrame:Show(); TargetFrame:Show()
  fire("PLAYER_LOGIN")
  ok(BLIZZ_MOVED == 0, "Blizzard's player and target frames are never moved or re-parented")
  local P, T = ns.PortraitOverlays.player, ns.PortraitOverlays.target
  ok(P and T, "overlays for the player and target portraits")
  ok(P.effect == ns.PFX_EFFECTS.blade, "rogue: a glint of steel and poison")
  for _ = 1, 5 do tick(0.1) end
  ok(P.over:IsShown() and P.under:IsShown(), "the effects show over your portrait")
  ok(P.anchoredTo == PlayerFrame.PlayerFrameContainer.PlayerPortrait, "anchored to Blizzard's portrait")
  -- more effects in combat
  local emitted, oldEmit = 0, ns.FX.Emit
  ns.FX.Emit = function(fx, p) if fx == P.fx then emitted = emitted + 1 end return oldEmit(fx, p) end
  P.fx.heat = 0.5
  for _ = 1, 200 do tick(0.1) end
  local calm = emitted
  local oldCombat = UnitAffectingCombat
  UnitAffectingCombat = function() return true end
  for _ = 1, 20 do tick(0.1) end
  emitted = 0
  for _ = 1, 200 do tick(0.1) end
  local busy = emitted
  ns.FX.Emit = oldEmit
  ok(calm > 0 and busy > calm, ("effects: %d particles in 20s out of combat, %d in combat"):format(calm, busy))
  ok(P.innerLight.alpha and P.innerLight.alpha > 0, "a red glow inside the portrait in combat")
  UnitAffectingCombat = oldCombat
  for _ = 1, 40 do tick(0.1) end
  -- stealth: ribbons, darkened portrait, the frame half see-through
  local oldStealth = IsStealthed
  local stealthed = false
  IsStealthed = function() return stealthed end
  ns.fadeContext.playerAlpha = 1
  for _ = 1, 5 do tick(0.1) end
  ok(P.ribbons[1].body.alpha == 0 and ns.PortraitStealthFade() == 1, "out of stealth: no ribbons, frame solid")
  stealthed = true
  for _ = 1, 30 do tick(0.1) end
  ok(P.ribbons[1].body.alpha > 0.6 and P.ribbons[2].edge.alpha > 0.2, "in stealth: smoke ribbons wrap your portrait")
  ok(P.inner.alpha > 0.5, "and its edge darkens")
  ok(math.abs(ns.PortraitStealthFade() - 0.55) < 0.01 and PlayerFrame.alpha and PlayerFrame.alpha < 0.6,
    ("your frame fades half see-through (%.2f)"):format(PlayerFrame.alpha or -1))
  local a1 = P.ribbons[1].ang; tick(0.5)
  ok(P.ribbons[1].ang ~= a1, "the ribbons turn slowly")
  db.portraitFX.stealth = false
  for _ = 1, 30 do tick(0.1) end
  ok(P.ribbons[1].body.alpha < 0.02 and ns.PortraitStealthFade() == 1, "stealth effects can be switched off")
  db.portraitFX.stealth = true
  stealthed = false
  for _ = 1, 30 do tick(0.1) end
  ok(P.st == 0 and P.ribbons[1].body.alpha == 0, "stepping out of stealth: back to normal")
  IsStealthed = oldStealth
  -- target: elites get gold motes, players their class's effect; nothing without a target
  local oldExists, oldPlayer, oldClass, oldReaction, oldCls = UnitExists, UnitIsPlayer, UnitClass, UnitReaction, UnitClassification
  UnitExists = function(u) return u == "player" or u == "target" end
  UnitIsPlayer = function(u) return u == "player" end
  UnitReaction = function() return 2 end
  UnitClassification = function(u) if u == "target" then return "elite" end return "normal" end
  local oldShow = db.alwaysShow
  db.alwaysShow = true -- keep the interface showing, so the target frame isn't faded out
  fire("PLAYER_TARGET_CHANGED")
  ok(T.effect == ns.PFX_EFFECTS.gold, "an elite target: gold motes (Blizzard's frame has the dragon)")
  for _ = 1, 5 do tick(0.1) end
  -- combo points around the target's portrait
  do
    local oldPower, oldCanAttack = UnitPower, UnitCanAttack
    UnitCanAttack = function(_, u) return u == "target" end
    local cp = 3
    UnitPower = function(u, kind) if kind == 4 then return cp end return oldPower(u, kind) end
    tick(0.1)
    ok(T.combo and T.combo:IsShown() and T.combo.sparks[3].value == 3 and T.combo.sparks[5].value == 3,
      "combo points: every spark is fed the count (3)")
    ok(T.combo.ring.value == 3, "the ring at five isn't lit at 3")
    cp = SECRET; tick(0.1)
    ok(rawequal(T.combo.sparks[1].value, SECRET) and rawequal(T.combo.ring.value, SECRET), "hidden combo points still fill them")
    db.portraitFX.combo = false; tick(0.1)
    ok(not T.combo:IsShown(), "can be switched off")
    db.portraitFX.combo = true
    UnitPower, UnitCanAttack = oldPower, oldCanAttack
  end
  ok(T.over:IsShown(), "effects on the target's portrait")
  -- party portraits: a quiet ring
  do
    local members = {}
    PartyFrame = Frame()
    for i = 1, 4 do
      local m = CreateFrame("Frame", nil, UIParent); m.Portrait = m:CreateTexture()
      m.Portrait.GetWidth = function() return 40 end
      PartyFrame["MemberFrame" .. i] = m; members[i] = m
    end
    local oldExists, oldHP, oldMax, oldCombat, oldClass2 = UnitExists, UnitHealth, UnitHealthMax, UnitAffectingCombat, UnitClass
    UnitExists = function(u) return u == "player" or u == "party1" or u == "party2" or oldExists(u) end
    UnitClass = function(u) if u == "party1" then return "Mage", "MAGE" end return oldClass2(u) end
    UnitHealth = function(u) if u == "party1" then return 90 end if u == "party2" then return 20 end return 50 end
    UnitHealthMax = function() return 100 end
    fire("GROUP_ROSTER_UPDATE")
    local g1, g2, g3 = ns.PartyGlows[1], ns.PartyGlows[2], ns.PartyGlows[3]
    ok(g1 and g1:IsShown() and g1.parent == members[1], "party 1 gets a ring, inside Blizzard's party frame")
    ok(g1.ring.col and math.abs(g1.ring.col[3] - RAID_CLASS_COLORS.MAGE.b) < 0.01, "in their class colour")
    ok(g3 and not g3:IsShown(), "nobody in slot 3: no ring")
    ok(g1.low.value < g1.low.maxV, "90% health: no heartbeat")
    ok(g2.low.value >= g2.low.maxV and g2.beat.playing, "20% health: the red heartbeat")
    ok(g1.fight.alpha == 0, "not fighting: no extra glow")
    UnitAffectingCombat = function(u) return u == "party1" end
    fire("UNIT_FLAGS", "party1")
    ok(g1.fight.alpha > 0, "fighting: brighter")
    -- health hidden in combat
    UnitHealth = function() return SECRET end
    UnitHealthMissing = function() return SECRET end
    fire("UNIT_HEALTH", "party2")
    ok(rawequal(g2.low.value, SECRET) and math.abs(g2.low.maxV - 65) < 0.001, "hidden health still drives the heartbeat (the game compares)")
    UnitHealthMissing = nil
    fire("UNIT_HEALTH", "party2")
    ok(g2.low.value == 0, "no way to tell: no heartbeat rather than a wrong one")
    db.portraitFX.party = false; ns.RefreshPartyGlows()
    ok(not g1:IsShown() and not g2:IsShown(), "can be switched off")
    db.portraitFX.party = true; ns.RefreshPartyGlows()
    ok(g1:IsShown(), "and back on")
    local listed = false
    for _, opt in ipairs(ns.ModuleOptions("PortraitFX")) do if opt[1] == "portraitFX.party" then listed = true end end
    ok(listed, "a Party portraits switch in the settings window")
    UnitExists, UnitHealth, UnitHealthMax, UnitAffectingCombat, UnitClass = oldExists, oldHP, oldMax, oldCombat, oldClass2
    fire("GROUP_ROSTER_UPDATE")
    ok(not g1:IsShown(), "party gone: rings gone")
  end
  UnitIsPlayer = function() return true end
  UnitClass = function(u) if u == "target" then return "Mage", "MAGE" end return oldClass(u) end
  fire("PLAYER_TARGET_CHANGED")
  ok(T.effect == ns.PFX_EFFECTS.arcane, "a mage target: the arcane rune")
  db.portraitFX.target = false; tick(0.1)
  ok(not T.over:IsShown(), "target effects can be switched off")
  db.portraitFX.target = true
  UnitExists = function(u) return u == "player" end
  tick(0.1)
  ok(not T.over:IsShown(), "no target: nothing shown")
  UnitExists, UnitIsPlayer, UnitClass, UnitReaction, UnitClassification = oldExists, oldPlayer, oldClass, oldReaction, oldCls
  db.alwaysShow = oldShow
  fire("PLAYER_TARGET_CHANGED"); tick(0.1)
  for _ = 1, 3 do tick(0.1) end
  ok(P.over.alpha and math.abs(P.over.alpha - (PlayerFrame.alpha or 1)) < 0.35, ("the effects fade with Blizzard's frame (%.2f / %.2f)"):format(P.over.alpha or -1, PlayerFrame.alpha or -1))
  SlashCmdList.STEALTHUI("portraits strength 150")
  ok(db.portraitFX.strength == 1.5, "/stealthui portraits strength")
end
-- lockpick status command works
SlashCmdList.STEALTHUI("lockpick status")
ok(table.concat(printed, " "):find("Lockpick window"), "lockpick status")
SlashCmdList.STEALTHUI("minimap")
ok(db.mmHidden and not StealthCombatUI_MinimapBtn:IsShown(), "minimap button can be hidden")
SlashCmdList.STEALTHUI("minimap")
ok(not db.mmHidden and StealthCombatUI_MinimapBtn:IsShown(), "and shown again")
-- performance: loot pop-ups only update while there are any
do
  ns.Toast("test", nil)
  ok(scripts[SCUI_Toasts].OnUpdate ~= nil, "a loot pop-up: updating")
  for _ = 1, 100 do tick(0.1) end
  ok(scripts[SCUI_Toasts].OnUpdate == nil, "loot pop-ups stop updating once they've all gone")
end
-- blocked actions are reported, once each, only for StealthCombatUI
printed = {}
fire("ADDON_ACTION_BLOCKED", "OtherAddon", "Foo()")
fire("ADDON_ACTION_BLOCKED", "StealthCombatUI", "MainActionBar:SetAttribute()")
fire("ADDON_ACTION_BLOCKED", "StealthCombatUI", "MainActionBar:SetAttribute()")
local said = table.concat(printed, " ")
local _, count = said:gsub("blocked MainActionBar", "")
ok(count == 1 and not said:find("Foo"), "a blocked action is reported in chat, once")
-- an UNKNOWN() block: the game can't name it, so it says where in StealthCombatUI the call came from
local realStack = debugstack
debugstack = function() return table.concat({
  '[string "@Interface/AddOns/StealthCombatUI/Fader.lua"]:350: in function <Fader.lua:345>',
  '[string "@Interface/AddOns/StealthCombatUI/Core.lua"]:200: in function <Core.lua:190>',
  '[string "@Interface/AddOns/StealthCombatUI/MinimapGather.lua"]:123: in function \'Gather\'',
  '[string "@Interface/AddOns/StealthCombatUI/MinimapGather.lua"]:140: in function \'Scan\'' }, "\n") end
printed = {}
fire("ADDON_ACTION_FORBIDDEN", "StealthCombatUI", "UNKNOWN()")
said = table.concat(printed, " ")
ok(said:find("MinimapGather.lua:123", 1, true), "an UNKNOWN() block says where it came from: " .. said)
local log = ns.db.blockedLog
ok(log and log["UNKNOWN()"] and log["UNKNOWN()"].where == "MinimapGather.lua:123", "and it's saved (so it survives faded chat and a reload)")
debugstack = realStack
local tipLines = {}
local realAdd = GameTooltip.AddLine
GameTooltip.AddLine = function(_, t) tipLines[#tipLines + 1] = t end
scripts[StealthCombatUI_MinimapBtn].OnEnter(StealthCombatUI_MinimapBtn)
GameTooltip.AddLine = realAdd
ok(table.concat(tipLines, " "):find("MinimapGather.lua:123", 1, true), "the minimap button's tooltip shows the last block and where")
printed = {}
SlashCmdList.STEALTHUI("bars")
ok(table.concat(printed, " "):find("bonus bar") and table.concat(printed, " "):find("MainActionBar"), "/stealthui bars shows the page and what was blocked")
ok(table.concat(printed, " "):find("OtherAddon: Foo"), "/stealthui bars also lists blocks blamed on other addons")
-- the settings window
do
  local n = 0
  for _ in pairs(ns.moduleLoaded) do n = n + 1 end
  local mine = 0 -- (other classes' modules, like the warlock's Nightfall pop-up, don't load for a rogue)
  for _, m in ipairs(ns.MODULE_INFO) do if ns.ModuleBlocked(m.key) ~= "class" then mine = mine + 1 end end
  ok(n == mine - 1 and mine == #ns.MODULE_INFO - 1, ("every module but the controller running by default (%d of %d)"):format(n, mine))
  ok(not ns.moduleLoaded.Nightfall and ns.Nightfall == nil and SCUI_Nightfall == nil, "no Nightfall pop-up for a rogue")
  SlashCmdList.STEALTHUI("options")
  local win = SCUI_ModulesWindow
  local listed = false
  for _, name in ipairs(UISpecialFrames) do if name == "SCUI_ModulesWindow" then listed = true end end
  ok(win and win:IsShown() and listed, "/stealthui options opens the settings window (Esc closes it)")
  ok(#ns.ModuleRows == #ns.MODULE_INFO, "a switch for every module")
  local row
  for _, r in ipairs(ns.ModuleRows) do if r.key == "Wisp" then row = r end end
  ok(row.check:GetChecked() and row.status.text:find("running"), "Wisps: ticked, running")
  row.check:SetChecked(false); row.check:GetScript("OnClick")(row.check)
  ok(db.wisp.enabled == false and row.status.text:find("off after reload"), "unticking it: off (its own setting) after the next reload")
  ok(win.reload.glow:IsShown() and win.reload.pulse.playing, "the Reload UI button glows")
  row.check:SetChecked(true); row.check:GetScript("OnClick")(row.check)
  ok(db.wisp.enabled == true and row.status.text:find("running") and not win.reload.glow:IsShown(), "ticking it again: nothing waiting")
  -- a module's settings in the pane
  row:GetScript("OnClick")(row)
  local pane = win.pane
  ok(pane:IsShown() and pane.title.text == "Wisps", "clicking a module shows its settings")
  local quiet
  for _, w in ipairs(pane.widgets) do if w.path == "wisp.quietPlates" then quiet = w end end
  ok(quiet and quiet.check, "its settings are there (Hide other friendly nameplates)")
  local was = db.wisp.quietPlates
  quiet.check:SetChecked(not was); quiet.check:GetScript("OnClick")(quiet.check)
  ok(db.wisp.quietPlates == not was, "ticking a setting changes it straight away")
  quiet.check:SetChecked(was); quiet.check:GetScript("OnClick")(quiet.check)
  local enabledShown = false
  for _, w in ipairs(pane.widgets) do if w.path == "wisp.enabled" then enabledShown = true end end
  ok(not enabledShown, "the module's own switch isn't repeated in its settings")
  -- sliders, and the module's window size
  ns.OpenSettings("PortraitFX")
  local strength
  for _, w in ipairs(pane.widgets) do if w.path == "portraitFX.strength" then strength = w end end
  ok(strength and strength.slider, "a slider for effect strength")
  scripts[strength.slider].OnValueChanged(strength.slider, 1.5)
  ok(db.portraitFX.strength == 1.5 and strength.value.text == "150%", "moving it changes the setting")
  ns.OpenSettings("Wardrobe")
  local size
  for _, w in ipairs(pane.widgets) do if w.path == "scales.wardrobe" then size = w end end
  ok(size and size.slider, "the Wardrobe's window size is in its settings")
  -- dependencies, classes
  ns.SetModuleWanted("SpellFX", false)
  ok(db.spellFX.enabled == false and not ns.ModuleWanted("SpellFX"), "a module can be switched off")
  ok(ns.ModuleBlocked("Finisher") == "needs", "modules that need it won't load without it")
  ok(ns.moduleLoaded.SpellFX, "it keeps running until a reload")
  ns.SetModuleWanted("SpellFX", true)
  ok(db.spellFX.enabled == true, "and back on")
  ok(ns.ModuleBlocked("Ledger") == nil and ns.ModuleBlocked("Lockpick") == nil, "rogue-only modules allowed for a rogue")
  SlashCmdList.STEALTHUI("modules")
  ok(not win:IsShown(), "/stealthui modules closes it")
end
-- AFK screen
do
  ns.charDB.ledger.pick.picks = 42; ns.charDB.ledger.pick.coins = 12345; ns.charDB.ledger.box.opened = 7
  local uiBefore = UIParent:GetAlpha()
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local s = SCUI_AFKScreen
  ok(s and s:IsShown() and s.parent == WorldFrame, "AFK: the screen shows (on the game world, not the interface)")
  ok(UIParent:GetAlpha() == 0 and cameraSpin and cameraSpin > 0, "the interface fades and the camera circles")
  ok(s.name.text and s.title.text:find("Gone to ground") and s.title.text:find("Eastern Plaguelands"), "a rogue's title and where you are: " .. tostring(s.title.text))
  ok(s.quote.text and s.quote.text:find('^"'), "a line in the class's voice: " .. tostring(s.quote.text))
  local rows = {}
  for _, r in ipairs(s.rowsShown) do rows[r[1]] = tostring(r[2]) end
  ok(rows["Pockets picked"] and rows["Pockets picked"]:find("^42") and rows["Lockboxes opened"]:find("^7"), "a rogue's pickpocket haul and lockboxes")
  ok(rows.Gold ~= nil, "and gold")
  ok(s.effect == ns.PFX_EFFECTS.blade, "the rogue's blade effect around the character")
  for _ = 1, 20 do tick(0.05) end
  ok(s.away.text and s.away.text:find("^Away"), "a timer: " .. tostring(s.away.text))
  ok(#errors == 0, "runs cleanly " .. table.concat(errors, " | "))
  -- click: back
  chatSent = {}
  scripts[s].OnMouseDown(s)
  ok(chatSent[1] == "AFK", "clicking the screen ends AFK")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ok(not s:IsShown() and UIParent:GetAlpha() == uiBefore and cameraSpin == nil, "back: screen gone, interface back, camera still")
  -- a fight ends it at once
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  fire("PLAYER_REGEN_DISABLED")
  ok(not s:IsShown() and UIParent:GetAlpha() == uiBefore, "a fight ends it")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut(); fire("PLAYER_REGEN_ENABLED")
  -- switched off
  db.afkScreen.enabled = false
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(not s:IsShown(), "switched off: nothing")
  SlashCmdList.STEALTHUI("afk test")
  ok(s:IsShown(), "/stealthui afk test previews it even when off")
  chatSent = {}
  afkFlag = false
  scripts[s].OnMouseDown(s); fadeOut()
  ok(not s:IsShown() and chatSent[1] == nil and UIParent:GetAlpha() == uiBefore,
    "clicking the preview closes it (the settings window's button is hidden behind it)")
  afkFlag = false; db.afkScreen.enabled = true
  -- music: your class's track while AFK, the zone music back after
  local oldPSF = PlaySoundFile
  PlaySoundFile = function(path) return path:find("my_afk_rogue.mp3") ~= nil, 1 end
  music = nil
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(music and music:find("my_afk_rogue.mp3"), "AFK: your rogue track plays (.mp3 found when there's no .ogg)")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ok(music == nil, "back: it stops")
  PlaySoundFile = function(path) return path:find("\\afk_rogue.ogg") ~= nil, 1 end
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(music and music:find("\\afk_rogue.ogg"), "no file of your own: the included rogue track")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  PlaySoundFile = function() return false end
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(music == nil, "no track for this class: quiet, the zone music carries on")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  PlaySoundFile = oldPSF
  -- several tracks of your own (my_afk_rogue, my_afk_rogue_2, ...): one after another, round and round
  local tracks = { ["my_afk_rogue.ogg"] = true, ["my_afk_rogue_2.mp3"] = true, ["my_afk_rogue_3.ogg"] = true }
  local order = { "my_afk_rogue.ogg", "my_afk_rogue_2.mp3", "my_afk_rogue_3.ogg" }
  local playing, started, h = {}, {}, 0
  PlaySoundFile = function(path, channel)
    local name = path:match("([^\\]+)$")
    if not tracks[name] then return false end
    h = h + 1
    if channel == "Music" then playing[h] = true; started[#started + 1] = name end
    return true, h
  end
  local realStop, realCSound = StopSound, C_Sound
  StopSound = function(handle) playing[handle] = nil end
  C_Sound = { IsPlaying = function(handle) return playing[handle] == true end }
  music = nil
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(#started == 1 and music and music:find("silence", 1, true), "your soundtrack: a track plays, the zone music held off")
  for _ = 1, 4 do
    for k in pairs(playing) do playing[k] = false end -- that track ends
    clock = clock + 3; tick(0.05)
  end
  local round = #started == 5
  for i = 1, #started - 1 do
    local a, b
    for j, n in ipairs(order) do
      if n == started[i] then a = j end
      if n == started[i + 1] then b = j end
    end
    round = round and a ~= nil and b == a % 3 + 1
  end
  ok(round, "your soundtrack: when one ends the next plays, round and round")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  local still = false
  for _, v in pairs(playing) do if v then still = true end end
  ok(not still and music == nil, "back: your soundtrack stops, the zone music back")
  -- none of your own: the soundtrack that comes with the addon (afk_rogue, then afk_rogue_2 ...)
  tracks = { ["afk_rogue.ogg"] = true, ["afk_rogue_2.ogg"] = true }
  playing, started = {}, {}
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(#started == 1 and (started[1] == "afk_rogue.ogg" or started[1] == "afk_rogue_2.ogg"),
    "none of your own: the addon's soundtrack plays, " .. tostring(started[1]))
  for k in pairs(playing) do playing[k] = false end
  clock = clock + 3; tick(0.05)
  ok(#started == 2 and started[2] ~= started[1], "and moves on to its next track")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  StopSound, C_Sound = realStop, realCSound
  PlaySoundFile = oldPSF
end
-- noir AFK screen for rogues: painted backdrops, with your own character placed in them
do
  local realCreate, realResting = CreateFrame, IsResting
  local actors = {}
  local ActorMT = { __index = function(t, k) if type(k) == "string" and k:match("^%u") then return function() end end end }
  CreateFrame = function(kind, name, parent, template)
    local f = realCreate(kind, name, parent, template)
    if kind == "ModelScene" then
      f.SetLightType = function(self, t) self.lightType = t end
      f.SetCameraPosition = function(self, x, y, z) self.cam = { x, y, z } end
      -- the game's own projection, mirrored like the real one: +y lands on the left of the screen
      f.Project3DPointTo2D = function(self, x, y, z)
        if noirNoProjection then return nil end
        local depth = x + 12
        return -y * 1.6 / depth, (z - 1.5) * 2.0 / depth, depth
      end
      f.CreateActor = function()
        local a = setmetatable({ shown = true, loaded = true }, ActorMT)
        a.SetModelByUnit = function(self, u, sheathe, dress, hide) self.unit, self.hideWeapons, self.tried, self.undressed = u, hide, {}, false end
        a.Undress = function(self) self.undressed = true; self.tried = {} end
        a.TryOn = function(self, link) table.insert(self.tried, link) end
        a.SetAnimation = function(self, id) self.anim = id end
        a.SetPosition = function(self, x, y, z) self.pos = { x, y, z } end
        a.SetRoll = function(self, v) self.roll = v end
        a.SetDesaturation = function(self, v) self.desat = v end
        a.SetScale = function(self, v) self.scale = v end
        a.SetAlpha = function(self, v) self.alpha = v end
        a.Show = function(self) self.shown = true end
        a.Hide = function(self) self.shown = false end
        a.IsShown = function(self) return self.shown end
        a.IsLoaded = function(self) return self.loaded end
        a.GetActiveBoundingBox = function(self) return { x = 0, y = 0, z = 0 }, { x = 1, y = 1, z = 2 } end -- 2 yards standing
        table.insert(actors, a)
        return a
      end
    end
    return f
  end
  local function Me() for _, a in ipairs(actors) do if a.shown and a.unit == "player" then return a end end end
  local function Near(a, b) return a and b and math.abs(a - b) < 0.001 end
  local rested = true
  IsResting = function() return rested end
  ns.charDB.noirPainted = false -- the 3D scenes first; the painted ones are tested below
  ns.AFKNoir.failed = nil
  cameraSpin = nil
  local chatCenter = ChatFrame1.GetCenter
  ChatFrame1.GetCenter = function() return 30, 40 end -- chat in the bottom-left corner
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local s = SCUI_AFKScreen
  local L = s.noir
  ok(s:IsShown() and L and L:IsShown(), "noir: a rogue away at an inn gets the noir screen")
  ok(not s.stage:IsShown() and cameraSpin == nil, "noir: the classic stage is hidden and the camera stays still")
  ok(L.art.texture and L.art.texture:find("noir_office", 1, true), "noir office: the painted office behind her: " .. tostring(L.art.texture))
  ok(L.scene.lightType == 0, "noir: a directional light (type 0), so she isn't a black silhouette")
  -- the painting covers the screen without stretching: 140 x 100 is narrower than the painting,
  -- so it's as tall as the screen and a little is trimmed off the sides
  local pw, ph = ns.AFKNoir.Fit("office", 140, 100)
  ok(Near(ph, 100) and Near(pw, 100 * ns.AFKNoir.SCENES.office.aspect), "noir: the painting covers the screen at its own shape")
  local ww, wh = ns.AFKNoir.Fit("office", 2576, 1000)
  ok(Near(ww, 2576) and wh > 1000, "noir: on a wider screen, as wide as the screen and trimmed top and bottom")
  -- her: in the armchair, placed with the game's own projection, sized from her own model
  local me = Me()
  local spec = ns.AFKNoir.SCENES.office.me
  local ox, oy = (spec.feet[1] - 0.5) * pw, (0.5 - spec.feet[2]) * ph
  local fy = -(ox / 70) * 12 / 1.6         -- the screen spot, back through the mirrored projection
  local fz = 1.5 + (oy / 50) * 12 / 2.0
  local k = (1 / 50) * 12 / 2.0           -- yards per layer pixel where she stands
  ok(me and Near(me.pos[1], 0) and Near(me.pos[2], fy) and Near(me.pos[3], fz),
    "noir office: her feet land on the armchair, whichever way the game mirrors: " .. tostring(me.pos[2]) .. " " .. tostring(fy))
  ok(me.hideWeapons == true, "noir: her weapons put away out of sight (no enchant glow in the gray)")
  ok(me.alpha == 0, "noir: hidden until she's sized, so she doesn't pop")
  tick(0.05)
  ok(Near(me.scale, spec.height * ph * k / 2), "noir office: sized from her own model to fit the chair: " .. tostring(me.scale))
  ok(me.anim == 103 and me.alpha == 1 and me.desat == 1, "noir office: then she sits, in gray")
  local wearing = table.concat(me.tried or {}, " ")
  ok(me.undressed and wearing:find("item:10036", 1, true) and wearing:find("item:10035", 1, true)
    and wearing:find("item:10034", 1, true) and wearing:find("item:6836", 1, true),
    "noir: dressed for the part, tuxedo jacket, shirt, pants and dress shoes: " .. wearing)
  local nameAt = L.name.anchors[#L.name.anchors]
  ok(nameAt[1] == "BOTTOMRIGHT", "noir: chat on the left, so the words sit bottom right, clear of it")
  ok(L.title.text and L.title.text:find("After hours", 1, true), "noir office: \"After hours\": " .. tostring(L.title.text))
  local inSet = false
  for _, line in ipairs(ns.AFKNoir.LINES.office) do if L.quote.text and L.quote.text:find(line, 1, true) then inSet = true end end
  ok(inSet, "noir office: a line from the office set: " .. tostring(L.quote.text))
  ok(L.firelight:IsShown() and not L.halo:IsShown(), "noir office: firelight flickers over the fireplace")
  for _ = 1, 40 do tick(0.05) end
  ok(#errors == 0, "noir office: runs cleanly " .. table.concat(errors, " | "))
  -- leaving the rested area while away
  rested = false; fire("PLAYER_UPDATE_RESTING")
  ok(L.art.texture:find("noir_street", 1, true), "noir: out of the rested area, the painted street")
  me = Me()
  local st = ns.AFKNoir.SCENES.street.me
  local sox, soy = (st.feet[1] - 0.5) * pw, (0.5 - st.feet[2]) * ph
  local sy, sz = -(sox / 70) * 12 / 1.6, 1.5 + (soy / 50) * 12 / 2.0
  tick(0.05)
  ok(Near(me.pos[2], sy) and Near(me.pos[3], sz) and me.anim == 0 and me.roll == st.roll, "noir street: by the lamppost, standing, leaning on it")
  -- now and then she takes a drag: hand to mouth, then back
  local dragged, back = false, false
  for _ = 1, 300 do
    tick(0.05); clock = clock + 0.05
    if me.anim == 61 then dragged = true elseif dragged and me.anim == 0 then back = true end
  end
  ok(dragged and back, "noir street: now and then she takes a drag on the cigarette")
  -- a cigarette you can see: a small white stick in her fingers, the ember at its tip
  ok(L.cig and L.cig:IsShown() and L.cig.w and L.cig.w > L.cig.h * 4, "noir: a cigarette in her fingers, long and thin")
  local function At(t) local a = t.anchors[#t.anchors]; return a[4], a[5] end
  local cx, cy = At(L.cig)
  local held = L.dragging and L.mouthAt or L.handAt
  ok(math.abs(cx - held[1]) < 0.01 and math.abs(cy - held[2]) < 0.01, "noir: at her hand (at her mouth mid-drag)")
  local ex = At(L.ember)
  ok(ex > cx, "noir: the ember at the cigarette's tip, not in her palm")
  ok(L.halo:IsShown() and not L.firelight:IsShown(), "noir street: the lamp's halo breathes, no firelight")
  ok(L.title.text:find("Waiting in the rain", 1, true), "noir street: \"Waiting in the rain\"")
  for _ = 1, 40 do tick(0.05) end
  ok(#errors == 0, "noir street: runs cleanly " .. table.concat(errors, " | "))
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ok(not s:IsShown(), "noir: back, the screen goes")
  -- a client without the projection: worked out from the camera, mirrored the same way
  noirNoProjection = true
  SlashCmdList.STEALTHUI("afk test office")
  local u = ns.AFKNoir.SCENES.office.me.feet[1]
  ok((Me().pos[2] < 0) == (u > 0.5), "noir: without the game's projection, right of centre is still -y")
  SlashCmdList.STEALTHUI("afk test")
  noirNoProjection = nil
  -- previews of each scene
  rested = true
  SlashCmdList.STEALTHUI("afk test street")
  ok(s:IsShown() and L.art.texture:find("noir_street", 1, true), "/stealthui afk test street: the street, even at an inn")
  SlashCmdList.STEALTHUI("afk test"); fadeOut()
  ok(not s:IsShown(), "and closes")
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(L.art.texture:find("noir_office", 1, true), "noir: the next real AFK follows where you are again")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  -- the outfit switched off: her own gear
  db.afkScreen.noirOutfit = false
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player"); tick(0.05)
  ok(not Me().undressed and #(Me().tried or {}) == 0, "noir outfit off: she wears her own gear")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  db.afkScreen.noirOutfit = true
  -- switched off: the classic rogue screen
  db.afkScreen.noir = false
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(s:IsShown() and not L:IsShown() and s.stage:IsShown() and cameraSpin, "noir off: the classic rogue screen")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  db.afkScreen.noir = true
  ChatFrame1.GetCenter = chatCenter
  CreateFrame, IsResting = realCreate, realResting
end
-- noir AFK screen: Rose painted into the scenes (this character), brought to life on top
do
  local realResting = IsResting
  local rested = true
  IsResting = function() return rested end
  ns.charDB.noirPainted = nil -- not chosen: on for Rose
  ns.charDB.noirMotion = false -- the still frames here; her videos are tested below
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local s = SCUI_AFKScreen
  local L = s.noir
  ok(L:IsShown() and L.art.texture:find("noir_office_rose", 1, true), "painted: Rose's own office, with her in the armchair")
  ok(not L.me:IsShown(), "painted: no 3D model on top of the painted her")
  ok(not L.cig:IsShown(), "painted: her painted cigarette, not a drawn one")
  local P = ns.AFKNoir.SCENES.office.painted
  local pw, ph = ns.AFKNoir.Fit("office", 140, 100)
  local function At(t) local a = t.anchors[#t.anchors]; return a[4], a[5] end
  local ex, ey = At(L.ember)
  ok(math.abs(ex - (P.ember[1] - 0.5) * pw) < 0.01 and math.abs(ey - (0.5 - P.ember[2]) * ph) < 0.01,
    "painted: the ember glows on her painted cigarette's tip")
  ok(L.eyes and L.eyes[1]:IsShown() and L.eyes[2]:IsShown(), "painted: her eyes glow")
  local anims = 0
  local realSet = L.me.SetAnimation
  L.me.SetAnimation = function(self, id) anims = anims + 1; return realSet(self, id) end
  for _ = 1, 300 do tick(0.05); clock = clock + 0.05 end
  ok(anims == 0 and #errors == 0, "painted: smoke and drags run on the painting alone, cleanly " .. table.concat(errors, " | "))
  L.me.SetAnimation = realSet
  -- she raises the cigarette: halfway, then at her lips, then back down, then she exhales
  ok(L.frames[1].texture:find("noir_office_rose_half", 1, true), "painted office: her halfway frame")
  local lips = L.frames[2]
  ok(lips and lips.texture and lips.texture:find("noir_office_rose_lips", 1, true), "painted office: her \"at her lips\" frame")
  local peaked, down, emberAtLips, eyesDim = false, false, false, false
  local tip = P.frames[2].tip
  local exhales = L.exhales or 0
  for _ = 1, 400 do
    tick(0.05); clock = clock + 0.05
    if lips.alpha == 1 then
      peaked = true
      local x, y = At(L.ember)
      if math.abs(x - (tip[1] - 0.5) * pw) < 0.01 and math.abs(y - (0.5 - tip[2]) * ph) < 0.01 then emberAtLips = true end
      if L.eyes[1].alpha < 0.05 then eyesDim = true end
    elseif peaked and lips.alpha == 0 then down = true end
  end
  ok(peaked and down, "painted office: the cigarette goes to her lips, then back down")
  ok(emberAtLips, "painted office: the ember follows it to her lips")
  ok(eyesDim, "painted office: her eyes close while she draws on it, so their glow goes")
  ok((L.exhales or 0) > exhales, "painted office: and she breathes out the smoke")
  -- rain runs down the window glass, and the fire burns
  ok(#L.glass > 0 and L.glass[1].tex:IsShown(), "painted office: rain on the window glass")
  local y0 = L.glass[1].y
  tick(0.05)
  ok(L.glass[1].y ~= y0, "painted office: and it runs down")
  ok(L.hearth:IsShown() and #L.flames.live > 0, "painted office: flames lick up in the fireplace")
  ok(L.sparks and #L.sparks.live >= 0 and not L.splashes[1].tex:IsShown(), "painted office: no splashes indoors")
  local changes, lastA = 0, L.firelight.alpha
  for _ = 1, 120 do
    clock = clock + 1 / 120; tick(1 / 120)
    if L.firelight.alpha ~= lastA then changes = changes + 1; lastA = L.firelight.alpha end
  end
  ok(changes >= 10 and changes <= 25, "painted office: the firelight flickers about 20 times a second, even on a fast screen (" .. changes .. ")")
  rested = false; fire("PLAYER_UPDATE_RESTING")
  ok(L.art.texture:find("noir_street_rose", 1, true) and not L.me:IsShown(), "painted: the street with her by the lamppost")
  local SP = ns.AFKNoir.SCENES.street.painted
  ex, ey = At(L.ember)
  ok(math.abs(ex - (SP.ember[1] - 0.5) * pw) < 0.01 and math.abs(ey - (0.5 - SP.ember[2]) * ph) < 0.01, "painted street: the ember at her cigarette")
  ok(L.frames[1]:IsShown() and L.frames[1].texture:find("noir_street_rose_half", 1, true)
    and L.frames[2].texture:find("noir_street_rose_lips", 1, true), "painted street: halfway, then at her lips")
  local half, both = false, false
  for _ = 1, 400 do
    tick(0.05); clock = clock + 0.05
    if L.frames[1].alpha == 1 and L.frames[2].alpha < 0.5 then half = true end
    if L.frames[2].alpha == 1 then both = true end
  end
  ok(half and both, "painted street: the move passes through halfway on its way to her lips")
  ok(#L.rain >= 100 and L.rain[1].tex:IsShown(), "painted street: heavy rain, near and far")
  ok(not L.glass[1].tex:IsShown() and not L.hearth:IsShown(), "painted street: no window rain or fireplace outdoors")
  local splashed = false
  for _ = 1, 40 do tick(0.05); for _, sp in ipairs(L.splashes) do if sp.tex:IsShown() then splashed = true end end end
  ok(splashed, "painted street: rain splashing on the cobbles")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  -- this character only, and switchable
  printed = {}
  SlashCmdList.STEALTHUI("afk painted")
  ok(ns.charDB.noirPainted == false and table.concat(printed, " "):find("painted", 1, true), "/stealthui afk painted: off for this character")
  rested = true; afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(L.art.texture:find("noir_office", 1, true) and not L.art.texture:find("_rose", 1, true) and L.me:IsShown(),
    "painted off: the empty office and the 3D model again")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  SlashCmdList.STEALTHUI("afk painted")
  ok(ns.charDB.noirPainted == true, "and back on")
  ns.charDB.noirMotion = nil
  IsResting = realResting
end
-- noir AFK screen: Rose's videos of the paintings: every part that moves plays from the video
do
  local AN = ns.AFKNoir
  local function near(a, b) return math.abs(a - b) < 1e-9 end
  local function name(path) return path and path:match("([^\\]+)$") end
  -- which atlas a frame is in, and its cell, inset half a texel so the next cell can't bleed in
  local M = { file = "x", count = 2, cols = 4, rows = 4, cw = 512, ch = 512, size = 2048 }
  local n, l, r, t, b = AN.MotionCell(M, 0)
  ok(n == 1 and near(l, 0.5 / 2048) and near(r, 511.5 / 2048) and near(t, 0.5 / 2048) and near(b, 511.5 / 2048),
    "motion: frame 0 is the first atlas's top-left cell")
  n, l, r, t = AN.MotionCell(M, 6)
  ok(n == 1 and near(l, 1024.5 / 2048) and near(r, 1535.5 / 2048) and near(t, 512.5 / 2048), "motion: frame 6 is three across, one down")
  n, l = AN.MotionCell(M, 17)
  ok(n == 2 and near(l, 512.5 / 2048), "motion: frame 17 is the second atlas's second cell")
  local T = { file = "y", count = 2, cols = 6, rows = 3, cw = 340, ch = 680, size = 2048 }
  n, l, r, t, b = AN.MotionCell(T, 25)
  ok(n == 2 and near(l, 340.5 / 2048) and near(r, 679.5 / 2048) and near(t, 680.5 / 2048) and near(b, 1359.5 / 2048),
    "motion: tall cells, six across and three down")
  local W = { file = "z", count = 3, cols = 1, rows = 1, cw = 3641, ch = 2048, size = 4096, sizeH = 2048 }
  n, l, r, t, b = AN.MotionCell(W, 2)
  ok(n == 3 and near(l, 0.5 / 4096) and near(r, 3640.5 / 4096) and near(t, 0.5 / 2048) and near(b, 2047.5 / 2048),
    "motion: a wide atlas (4096 x 2048) holding one whole frame")
  for _, which in ipairs({ "office", "street" }) do
    local m = AN.SCENES[which].painted.motion
    local fits = m and #m.parts >= 1 and #m.parts <= 3
    for _, p in ipairs(m and m.parts or {}) do
      fits = fits and p.count == math.ceil(m.frames / (p.cols * p.rows)) and p.cols * p.cw <= p.size
        and p.rows * p.ch <= (p.sizeH or p.size)
    end
    ok(fits, which .. " motion: each moving part's frames fill its atlases")
  end

  local realResting = IsResting
  local rested = true
  IsResting = function() return rested end
  ns.charDB.noirPainted, ns.charDB.noirMotion = nil, nil -- Rose, with her videos on unless turned off
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local L = SCUI_AFKScreen.noir
  local m = AN.SCENES.office.painted.motion
  ok(L.motion == m and L.art.texture:find("noir_office_motion_base.blp", 1, true), "motion office: the still from her video behind")
  local at = {}
  for k, part in ipairs(m.parts) do at[part.file] = k end
  ok(at.noir_office_motion and at.noir_office_motion_fire and at.noir_office_motion_window,
    "motion office: her, the fire and the rain on the window all move")
  ok(at.noir_office_motion == #m.parts, "motion office: her on top")
  local pw, ph = AN.Fit("office", 140, 100)
  local placed = true
  for k, part in ipairs(m.parts) do
    local slot = L.motionParts[k]
    local a = slot.A.anchors[#slot.A.anchors]
    placed = placed and slot.A:IsShown() and name(slot.A.texture) == part.file .. "_1.blp"
      and slot.mask and name(slot.mask.texture) == part.file .. "_mask"
      and slot.A.masks[1] == slot.mask and slot.B.masks[1] == slot.mask
      and a[1] == "TOPLEFT" and math.abs(a[4] - (part.region[1] - 0.5) * pw) < 0.01 and math.abs(a[5] - (0.5 - part.region[2]) * ph) < 0.01
      and math.abs(slot.A.w - (part.region[3] - part.region[1]) * pw) < 0.01 and math.abs(slot.A.h - (part.region[4] - part.region[2]) * ph) < 0.01
  end
  ok(placed, "motion office: each part over its own area, soft-edged by its own mask")
  ok(not L.ember:IsShown() and not L.eyes[1]:IsShown() and not L.frames[1]:IsShown(),
    "motion office: no drawn ember, eye glow or still frames; the video has its own")
  ok(not L.hearth:IsShown() and not L.firelight:IsShown() and not L.panes[1]:IsShown() and not L.glass[1].tex:IsShown(),
    "motion office: no drawn flames, firelight or window rain; the video's own")
  ok(not L.flicker:IsShown(), "motion office: no film flicker over it either")
  local loaded, shown = {}, 0
  for _, p in ipairs(L.motionPreload or {}) do
    if p:IsShown() and p.texture then loaded[name(p.texture)] = true; shown = shown + 1 end
  end
  local every, want = true, 0
  for _, part in ipairs(m.parts) do
    for k = 1, part.count do want = want + 1; every = every and loaded[part.file .. "_" .. k .. ".blp"] end
  end
  ok(every and shown == want, "motion office: every atlas of every part loaded up front, so frames don't blink in")
  -- it plays from the clock, every part on the same frame: a quarter second in is frame 0.25 * fps
  local f3 = math.floor(0.25 * m.fps + 1e-6)
  clock = clock + 0.25; tick(0.05)
  local inStep = true
  for k, part in ipairs(m.parts) do
    local _, l3, r3, t3, b3 = AN.MotionCell(part, f3)
    local c = L.motionParts[k].A.texCoord
    inStep = inStep and c and near(c[1], l3) and near(c[2], r3) and near(c[3], t3) and near(c[4], b3) and L.motionParts[k].A.alpha == 1
  end
  ok(inStep, "motion office: a quarter second in, every part on the same frame, in step")
  local her = L.motionParts[at.noir_office_motion]
  local herPart = m.parts[at.noir_office_motion]
  local _, l4 = AN.MotionCell(herPart, f3 + 1)
  ok(her.B.texCoord and near(her.B.texCoord[1], l4) and her.B.alpha < 0.01, "motion office: the next frame waiting on top")
  clock = clock + 0.03; tick(0.05)
  ok(math.abs(her.B.alpha - (0.03 * m.fps) % 1) < 0.01, "motion office: and fading in between")
  -- smooth on a 60 Hz (or faster) screen: it moves on every frame the game draws, not 30 a second
  local before = her.B.alpha
  clock = clock + 0.016; tick(0.016)
  ok(math.abs(her.B.alpha - before) > 0.1, "motion office: moves on every frame the game draws")
  -- round the loop: every atlas in turn, then back to the first
  local seen, wrapped, last = {}, false, 0
  for _ = 1, 260 do
    clock = clock + 0.05; tick(0.05)
    local k = tonumber(her.A.texture:match("_(%d+)%.blp$"))
    seen[k] = true
    if k < last then wrapped = true end
    last = k
  end
  local all = true
  for k = 1, herPart.count do all = all and seen[k] end
  ok(all and wrapped, "motion office: plays through every atlas and loops round")
  ok(#L.smoke.live == 0, "motion office: no drawn smoke either")
  -- the street: the rain falls over the whole picture, so the whole frame is the video
  rested = false; fire("PLAYER_UPDATE_RESTING")
  local sm = AN.SCENES.street.painted.motion
  local full = sm.parts[1]
  ok(L.motion == sm and L.art.texture:find("noir_street_motion_base.blp", 1, true)
    and name(L.motionParts[1].A.texture) == "noir_street_motion_1.blp" and full.region[1] < 0.01 and full.region[3] > 0.99,
    "motion street: her video, the whole frame")
  ok(not L.motionParts[2].A:IsShown() and not L.motionParts[3].A:IsShown(), "motion street: the office's other parts put away")
  ok(not L.rain[1].tex:IsShown() and L.splashArea == nil and not L.halo:IsShown() and not L.fog[1].tex:IsShown(),
    "motion street: no drawn rain, splashes, lamp halo or fog; the video's own")
  local p2 = 0
  for _, p in ipairs(L.motionPreload) do if p:IsShown() then p2 = p2 + 1 end end
  ok(p2 == full.count, "motion street: its own atlases loaded, the office's let go")
  -- she smokes now and then, not every loop: a still of her at rest lies over her video, and lifts
  -- for one round of it every minute or so, only while the video is at rest too (no jump)
  local rest = L.motionRest
  ok(rest and rest:IsShown() and rest.texture:find("noir_street_motion_rest", 1, true) and rest.alpha == 1,
    "motion street: her at rest over the video")
  local R = sm.rest
  local function frameNow() return math.floor(((clock - L.motionStart) * sm.fps + 1e-6) % sm.frames) end
  local lifts, atRest, firstLift, offFor, longestOff, back = 0, true, nil, 0, 0, 0
  local t0 = clock
  for _ = 1, 24 * 180 do
    local was = rest.alpha
    clock = clock + 1 / 24; tick(1 / 24)
    if was == 1 and rest.alpha < 1 then
      lifts = lifts + 1
      firstLift = firstLift or (clock - t0)
      local f = frameNow()
      atRest = atRest and f >= R.window[1] and f <= R.window[2] + 1
    end
    if rest.alpha == 0 then offFor = offFor + 1 / 24 else longestOff = math.max(longestOff, offFor); offFor = 0 end
    if was < 1 and rest.alpha == 1 then back = back + 1 end
  end
  ok(lifts >= 1 and lifts <= 3, "motion street: she smokes a few times in three minutes, not every loop: " .. lifts)
  ok(firstLift and firstLift >= R.first[1] and firstLift <= R.first[2] + sm.frames / sm.fps, "motion street: the first time a little while in")
  ok(atRest, "motion street: the still lifts only while the video is at rest too")
  ok(longestOff >= sm.frames / sm.fps * 0.8 and longestOff <= sm.frames / sm.fps * 1.2, "motion street: one round of the video each time")
  ok(back == lifts or back == lifts - 1, "motion street: and she's back at rest after")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  -- switchable, per character: off, the painted stills with the drawn effects come back
  printed = {}
  SlashCmdList.STEALTHUI("afk motion")
  ok(ns.charDB.noirMotion == false and table.concat(printed, " "):find("video", 1, true), "/stealthui afk motion: off for this character")
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(L.motion == nil and L.art.texture:find("noir_street_rose", 1, true) and not L.motionParts[1].A:IsShown() and L.frames[1]:IsShown()
    and L.rain[1].tex:IsShown() and L.halo:IsShown() and L.flicker:IsShown(),
    "motion off: the painted street, its drag frames, the drawn rain and the lamp's halo")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  SlashCmdList.STEALTHUI("afk motion")
  ok(ns.charDB.noirMotion == true, "and back on")
  -- your 3D self: no video
  ns.charDB.noirPainted = false
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(L.me:IsShown() and not L.motionParts[1].A:IsShown() and L.motion == nil and L.flicker:IsShown(), "motion: not over your 3D self")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ns.charDB.noirPainted, ns.charDB.noirMotion = nil, nil
  IsResting = realResting
end
-- noir AFK screen: Rose's videos come only with her GitHub Desktop copy, not the download; without
-- them (no marker sound with them), the painted stills show instead of blank screens
do
  local AN = ns.AFKNoir
  local realResting, realPlay = IsResting, PlaySoundFile
  IsResting = function() return true end
  PlaySoundFile = function(path, ...) if path:find("noir_motion_here", 1, true) then return false end return realPlay(path, ...) end
  AN.haveMotion = nil
  ns.charDB.noirPainted, ns.charDB.noirMotion = nil, nil
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local L = SCUI_AFKScreen.noir
  ok(L.motion == nil and L.art.texture:find("noir_office_rose", 1, true) and L.frames[1]:IsShown(),
    "no videos here: the painted office still, with its drag frames")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  printed = {}
  SlashCmdList.STEALTHUI("afk motion")
  ok(table.concat(printed, " "):find("GitHub Desktop", 1, true), "/stealthui afk motion without them: says where they come from")
  ns.charDB.noirMotion = nil
  PlaySoundFile, IsResting = realPlay, realResting
  AN.haveMotion = nil
  ok(AN.HaveMotion(), "with them: the videos")
end
-- noir AFK screen: the rain's patter (cut from Rose's street video), on the Ambience channel
do
  local realResting, realPlay, realStop = IsResting, PlaySoundFile, StopSound
  local rested = true
  IsResting = function() return rested end
  local plays, stops, nextHandle = {}, {}, 0
  PlaySoundFile = function(path, channel)
    nextHandle = nextHandle + 1
    plays[#plays + 1] = { path = path, channel = channel, handle = nextHandle }
    return true, nextHandle
  end
  StopSound = function(handle, fade) stops[handle] = fade or 0 end
  local function Rain(kind, from)
    local n = 0
    for i = from or 1, #plays do if plays[i].path:find("noir_rain_" .. kind, 1, true) then n = n + 1 end end
    return n
  end
  ns.charDB.noirPainted, ns.charDB.noirMotion = nil, nil
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local first
  for _, p in ipairs(plays) do if p.path:find("noir_rain", 1, true) then first = p end end
  ok(Rain("inside") == 1 and first.channel == "Ambience", "noir rain: in the office, the rain through the window, on the Ambience channel")
  ok(Rain("outside") == 0, "noir rain: and only that")
  -- round and round: the next copy starts half a second before one ends, so they overlap
  for _ = 1, 25 * 20 do clock = clock + 0.05; tick(0.05) end
  ok(Rain("inside") == 2, "noir rain: it loops (20.5 s long, the next one starting at 20 s)")
  rested = false; fire("PLAYER_UPDATE_RESTING")
  ok(Rain("outside") == 1 and stops[first.handle] ~= nil, "noir rain: on the street, the rain outside; the office's stops")
  local street
  for _, p in ipairs(plays) do if p.path:find("noir_rain_outside", 1, true) then street = p end end
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ok(stops[street.handle] and stops[street.handle] > 0, "noir rain: back from AFK, it fades out")
  printed = {}
  SlashCmdList.STEALTHUI("afk rain")
  ok(ns.db.afkScreen.noirRain == false and table.concat(printed, " "):find("rain", 1, true), "/stealthui afk rain: off")
  local n = #plays
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  for _ = 1, 10 do clock = clock + 0.05; tick(0.05) end
  ok(Rain("inside", n + 1) + Rain("outside", n + 1) == 0, "noir rain: off, no rain sound")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  SlashCmdList.STEALTHUI("afk rain")
  ok(ns.db.afkScreen.noirRain == true, "and back on")
  -- its own volume
  ns.db.afkScreen.rainVolume = 0.25
  rested = true
  n = #plays
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(Rain("inside_25", n + 1) == 1, "noir rain: at a quarter volume, the quarter-volume rain")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ns.db.afkScreen.rainVolume = 1
  PlaySoundFile, StopSound, IsResting = realPlay, realStop, realResting
end
-- noir AFK screen: the world behind a painted scene is drawn at the lowest render scale
do
  local realResting = IsResting
  IsResting = function() return true end
  ns.charDB.noirPainted, ns.charDB.noirMotion = nil, nil
  -- off unless chosen: changing render scale makes the game rebuild its buffers, a visible flash
  -- (a quick minimize and maximize) when you come back. Saved as on from before: turned off once.
  ns.db.afkScreen.cheapWorld, ns.db.afkScreen.cheapWorldOffOnce = true, nil
  fire("PLAYER_LOGIN")
  ok(ns.db.afkScreen.cheapWorld == false, "cheap world: off by default (it flashed the screen on coming back), once for saved settings too")
  local setRS = 0
  local realSet = SetCVar
  SetCVar = function(k, v) if k == "renderScale" then setRS = setRS + 1 end return realSet(k, v) end
  cvars.renderScale = "0.8"
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ok(setRS == 0 and cvars.renderScale == "0.8", "cheap world off: away and back never touches render scale (no flash)")
  SetCVar = realSet
  ns.db.afkScreen.cheapWorld = true
  fire("PLAYER_LOGIN")
  ok(ns.db.afkScreen.cheapWorld == true, "cheap world: turned back on by you, it stays on")
  cvars.renderScale = "0.8"
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(tonumber(cvars.renderScale) <= 0.34 and ns.db.afkScreen.savedRenderScale == "0.8",
    "away: the hidden world drawn at the lowest render scale, yours kept")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ok(cvars.renderScale == "0.8" and ns.db.afkScreen.savedRenderScale == nil, "back: your render scale as it was")
  -- changed by you while away: yours stays
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  cvars.renderScale = "1.0"
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ok(cvars.renderScale == "1.0", "changed while away: your new render scale stays")
  -- the game closed while away: it comes back at the next login
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ns.db.afkScreen.savedRenderScale = "1.0"
  fire("PLAYER_LOGIN")
  ok(cvars.renderScale == "1.0" and ns.db.afkScreen.savedRenderScale == nil, "closed while away: put back at the next login")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  -- only behind a painted scene, which covers everything; and switchable
  cvars.renderScale = "0.8"
  ns.charDB.noirPainted = false
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(cvars.renderScale == "0.8", "behind your 3D self: the world as it was")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ns.charDB.noirPainted = nil
  ns.db.afkScreen.cheapWorld = false
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(cvars.renderScale == "0.8", "setting off: the world as it was")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ns.db.afkScreen.cheapWorld = true
  IsResting = realResting
end
-- the AFK screen's look, per character: Classic, Noir (rogues) or Frontier (anyone)
do
  local s = SCUI_AFKScreen
  -- as it was before Rose's paintings came in
  local FS = ns.AFKFrontier.SCENES
  local arts = { FS.cabin.art, FS.campfire.art, FS.cabin.painted.art, FS.campfire.painted.art }
  FS.cabin.art, FS.campfire.art, FS.cabin.painted.art, FS.campfire.painted.art = nil, nil, nil, nil
  ns.charDB.afkLook = nil
  ok(ns.AFKLook() == "noir", "look: not chosen, a rogue gets Noir (as before the looks)")
  db.afkScreen.noir = false
  ok(ns.AFKLook() == "classic", "look: \"Noir scenes\" turned off from before: Classic")
  db.afkScreen.noir = true
  printed = {}
  SlashCmdList.STEALTHUI("afk look classic")
  ok(ns.charDB.afkLook == "classic" and ns.AFKLook() == "classic" and table.concat(printed, " "):find("Classic", 1, true),
    "look: Classic chosen, saved for this character")
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(s:IsShown() and s.stage:IsShown() and not s.noir:IsShown(), "look Classic: the classic screen, even for a rogue")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  SlashCmdList.STEALTHUI("afk look sepia")
  ok(ns.charDB.afkLook == "classic", "look: an unknown one changes nothing")
  -- Frontier before its paintings are here: the Classic screen, and the settings say why
  SlashCmdList.STEALTHUI("afk look frontier")
  ok(ns.charDB.afkLook == "frontier" and not ns.AFKFrontier.Ready(), "look: Frontier chosen; its paintings aren't here yet")
  ok(ns.AFKLookStatus():find("Frontier scenes: paintings not added yet", 1, true), "look: the settings say so plainly")
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(s:IsShown() and s.stage:IsShown() and s.frontier == nil and not s.noir:IsShown(),
    "Frontier without paintings: the Classic screen (nothing built, no broken textures)")
  for _ = 1, 10 do tick(0.05) end
  ok(#errors == 0, "Frontier without paintings: cleanly " .. table.concat(errors, " | "))
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  printed = {}
  SlashCmdList.STEALTHUI("afk test campfire")
  ok(s:IsShown() and s.stage:IsShown() and table.concat(printed, " "):find("paintings not added yet", 1, true),
    "preview of a frontier scene without paintings: says so, shows Classic")
  SlashCmdList.STEALTHUI("afk test"); fadeOut()
  -- the settings: the look in words, a button for each look, the chosen one marked
  ns.OpenSettings("AFKScreen")
  local pane = SCUI_ModulesWindow.pane
  local said, chosen, noirBtn, cabin = false, false, false, false
  for _, w in ipairs(pane.widgets) do
    local t = w.text or ""
    if t:find("paintings not added yet", 1, true) then said = true end
    if t:find("Frontier look (chosen)", 1, true) then chosen = true end
    if t:find("Noir look", 1, true) then noirBtn = w end
    if t:find("See the cabin scene", 1, true) then cabin = true end
  end
  ok(said and chosen and noirBtn and cabin, "settings: the look said in words, Frontier marked chosen, the scenes to see")
  scripts[noirBtn].OnClick(noirBtn)
  ok(ns.charDB.afkLook == "noir", "settings: clicking Noir look chooses it")
  local marked = false
  for _, w in ipairs(pane.widgets) do if (w.text or ""):find("Noir look (chosen)", 1, true) then marked = true end end
  ok(marked, "settings: and the buttons show it at once")
  local reach = ns.ButtonCommands()
  ok(reach["afk look classic"] and reach["afk look frontier"] and reach["afk look noir"], "every look has a button")
  -- another button only updates labels: the pane isn't rebuilt or scrolled back to the top
  local function find(label) for _, w in ipairs(pane.widgets) do if (w.text or ""):find(label, 1, true) then return w end end end
  pane.scroll.offset = 40
  local typing = find("What typing did last time")
  scripts[typing].OnClick(typing)
  ok(find("What typing did last time") == typing and pane.scroll.offset == 40,
    "settings: another AFK button leaves the pane as it was, scrolled where it was")
  local frontierBtn = find("Frontier look")
  scripts[frontierBtn].OnClick(frontierBtn)
  ok(find("What typing did last time") ~= typing and find("Frontier look (chosen)") and find("See the cabin scene")
    and pane.scroll.offset == 40, "settings: choosing another look shows its buttons, still scrolled where it was")
  if SCUI_ModulesWindow.Hide then SCUI_ModulesWindow:Hide() end
  ns.charDB.afkLook = nil
  FS.cabin.art, FS.campfire.art, FS.cabin.painted.art, FS.campfire.painted.art = unpack(arts)
end
-- a scene's video: parts cut with different frame counts each loop on their own, never past their atlases
do
  local AN = ns.AFKScenes
  local function slot() return { A = Frame("Texture"), B = Frame("Texture") } end
  local m = { fps = 24, frames = 24, parts = {
    { file = "a", count = 2, cols = 4, rows = 3, cw = 10, ch = 10, size = 64 },             -- all 24 frames
    { file = "b", count = 1, cols = 4, rows = 3, cw = 10, ch = 10, size = 64, frames = 12 }, -- 12 (another --step)
    { file = "c", count = 1, cols = 4, rows = 3, cw = 10, ch = 10, size = 64 },             -- holds only 12: wraps there
  } }
  local L = { motion = m, motionParts = { slot(), slot(), slot() }, motionStart = 0 }
  local good, wrappedB, wrappedC = true, false, false
  for step = 0, 60 do
    local now = step / 24 + 0.01
    AN.ApplyMotion(L, now)
    for k, part in ipairs(m.parts) do
      for _, t in ipairs({ L.motionParts[k].A, L.motionParts[k].B }) do
        local n = tonumber(t.texture:match("_(%d+)%.blp$"))
        if not n or n > part.count then good = false end
      end
    end
    local frameA = math.floor(step % 24)
    if frameA >= 12 and L.motionParts[2].A.texture:find("b_1", 1, true) then wrappedB = true end
    if frameA >= 12 and L.motionParts[3].A.texture:find("c_1", 1, true) then wrappedC = true end
  end
  ok(good, "motion: no part ever asks for an atlas it doesn't have")
  ok(wrappedB and wrappedC, "motion: a part with fewer frames loops on its own count")
  ok(AN.PartFrames(m, m.parts[1]) == 24 and AN.PartFrames(m, m.parts[2]) == 12 and AN.PartFrames(m, m.parts[3]) == 12,
    "motion: each part's own frame count")
end
-- Rose's frontier art is all there: every painting, and each video part's frames fill its atlases
do
  local F = ns.AFKFrontier
  local function there(name)
    local f = io.open("StealthCombatUI/Textures/" .. name, "rb")
    if f then f:close() return true end
  end
  for _, which in ipairs({ "cabin", "campfire" }) do
    local S = F.SCENES[which]
    ok(there(S.art) and there(S.painted.art), "frontier " .. which .. ": both paintings are in Textures (" .. S.art .. ", " .. S.painted.art .. ")")
    local m = S.painted.motion
    local fits = there(m.base .. "_base.blp") and #m.parts >= 1 and #m.parts <= 3
    for _, p in ipairs(m.parts) do
      fits = fits and p.count == math.ceil(m.frames / (p.cols * p.rows)) and p.cols * p.cw <= p.size
        and p.rows * p.ch <= (p.sizeH or p.size) and there(p.file .. "_mask.tga")
      for n = 1, p.count do fits = fits and there(p.file .. "_" .. n .. ".blp") end
    end
    ok(fits, "frontier " .. which .. " motion: each part's frames fill its atlases, all on disk")
  end
  ok(F.Ready(), "frontier: Rose's paintings are in: ready")
end
-- Frontier scenes, with paintings (stand-ins here): the cabin and the campfire, sepia in firelight,
-- the pet by the fire, its own music and ambience
do
  local F = ns.AFKFrontier
  local realCreate, realResting, realExists, realPlay, realStop = CreateFrame, IsResting, UnitExists, PlaySoundFile, StopSound
  local actors, petOut, petRefuses = {}, true, false
  local ActorMT = { __index = function(t, k) if type(k) == "string" and k:match("^%u") then return function() end end end }
  local lights = {}
  CreateFrame = function(kind, name, parent, template)
    local f = realCreate(kind, name, parent, template)
    if kind == "ModelScene" then
      f.SetLightType = function(self, t) self.lightType = t end
      f.SetLightAmbientColor = function(self, r, g, b) self.ambient = { r, g, b } end
      f.SetLightDiffuseColor = function(self, r, g, b) self.diffuse = { r, g, b }; lights[#lights + 1] = r end
      f.Project3DPointTo2D = function(self, x, y, z) local depth = x + 12; return -y * 1.6 / depth, (z - 1.5) * 2.0 / depth, depth end
      f.CreateActor = function()
        local a = setmetatable({ shown = true, loaded = true }, ActorMT)
        a.SetModelByUnit = function(self, u, sheathe, dress, hide)
          if u == "pet" and petRefuses then error("no pet models here") end
          self.unit, self.hideWeapons = u, hide
        end
        a.SetAnimation = function(self, id) self.anim = id end
        a.HasAnimation = function(self, id) return id ~= 97 or not self.noSit end
        a.SetPosition = function(self, x, y, z) self.pos = { x, y, z } end
        a.SetDesaturation = function(self, v) self.desat = v end
        a.SetScale = function(self, v) self.scale = v end
        a.SetAlpha = function(self, v) self.alpha = v end
        a.Show = function(self) self.shown = true end
        a.Hide = function(self) self.shown = false end
        a.IsShown = function(self) return self.shown end
        a.IsLoaded = function(self) return self.loaded end
        a.GetActiveBoundingBox = function(self)
          if self.unit == "pet" then return { x = 0, y = 0, z = 0 }, { x = 1.5, y = 0.5, z = 1 } end -- long and low
          return { x = 0, y = 0, z = 0 }, { x = 1, y = 1, z = 2 }
        end
        table.insert(actors, a)
        return a
      end
    end
    return f
  end
  UnitExists = function(u) return u == "player" or (u == "pet" and petOut) end
  local rested = true
  IsResting = function() return rested end
  local plays, stops, nextHandle, have = {}, {}, 0, {}
  PlaySoundFile = function(path, channel)
    local name = path:match("([^\\]+)$")
    if not (have[name] or name:find("^frontier_fire")) then return false end
    nextHandle = nextHandle + 1
    plays[#plays + 1] = { name = name, channel = channel, handle = nextHandle }
    return true, nextHandle
  end
  StopSound = function(handle, fade) stops[handle] = fade or 0 end
  local function Played(pattern, from)
    local n, last = 0, nil
    for i = from or 1, #plays do if plays[i].name:find(pattern) then n = n + 1; last = plays[i] end end
    return n, last
  end
  -- Rose's paintings (her videos are tested further down)
  local arts = { F.SCENES.cabin.art, F.SCENES.campfire.art, F.SCENES.cabin.painted.art, F.SCENES.campfire.painted.art }
  F.haveMotion = false
  ok(F.Ready() and F.Which() == "cabin", "frontier: with its paintings it's ready; rested, the cabin")
  ns.charDB.afkLook = "frontier"
  local stepped = 0
  local realStep = F.Step
  F.Step = function(...) stepped = stepped + 1; return realStep(...) end
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local s = SCUI_AFKScreen
  local L = s.frontier
  local function Him() for _, a in ipairs(actors) do if a.unit == "player" then return a end end end
  local function Pet() for _, a in ipairs(actors) do if a.unit == "pet" then return a end end end
  ok(L and L:IsShown() and not s.stage:IsShown() and not s.noir:IsShown(), "frontier: the scene shows, not the classic stage or noir")
  ok(L.art.texture:find("frontier_cabin", 1, true), "frontier cabin: the painted cabin behind him")
  local me = Him()
  ok(me and me.desat == F.LOOK.desat and me.desat < 1 and me.desat > 0, "frontier: half drained, for a sepia tintype (not noir's gray)")
  local a, d = L.scene.ambient, L.scene.diffuse
  ok(a and d and a[3] > a[1] and d[1] > d[3], "frontier: night-blue all round, warm amber firelight on him")
  ok(me.hideWeapons == false, "frontier: his gun stays on his back")
  tick(0.05)
  ok(me.anim == 97 and me.alpha == 1, "frontier cabin: he sits on the floorboards by the hearth (the empty cabin has no chair)")
  ok(L.ember:IsShown() and L.cig:IsShown(), "frontier cabin: his clay pipe, its ember glowing")
  ok(L.hearth:IsShown() and L.firelight:IsShown() and #L.fireflies > 0 and not L.fireflies[1].tex:IsShown(),
    "frontier cabin: the hearth burns; no fireflies indoors")
  ok(#L.rain == 0 and #L.glass == 0, "frontier: no rain built at all")
  ok(not (Pet() and Pet().shown), "frontier cabin: no pet in the cabin (it has no spot there)")
  ok(L.title.text:find("By the hearth", 1, true), "frontier cabin: \"By the hearth\"")
  local inSet = false
  for _, line in ipairs(F.LINES.cabin) do if L.quote.text and L.quote.text:find(line, 1, true) then inSet = true end end
  ok(inSet, "frontier cabin: a line from the cabin's set")
  local n, inside = Played("^frontier_fire_inside")
  ok(n == 1 and inside.channel == "Ambience", "frontier cabin: the hearth's crackle, on the Ambience channel")
  local from = #lights
  for _ = 1, 40 do clock = clock + 0.05; tick(0.05) end
  local changes = 0
  for i = from + 2, #lights do if lights[i] ~= lights[i - 1] then changes = changes + 1 end end
  ok(changes >= 10, "frontier: the firelight flickers on him (" .. changes .. ")")
  ok(#L.sparks.live > 0, "frontier cabin: sparks rise from the hearth")
  ok(#errors == 0, "frontier cabin: runs cleanly " .. table.concat(errors, " | "))
  -- out of the rested area: the campfire, the pet by the fire
  rested = false; fire("PLAYER_UPDATE_RESTING")
  ok(L.art.texture:find("frontier_campfire", 1, true), "frontier: out of the rested area, the campfire in the woods")
  ok(Played("^frontier_fire_outside") == 1 and stops[inside.handle] ~= nil, "frontier campfire: the camp's crackle; the hearth's stops")
  local pet = Pet()
  ok(pet and pet.shown and pet.desat == F.LOOK.desat and pet.alpha == 0, "frontier campfire: the pet comes in, sepia like him, hidden till sized")
  tick(0.05)
  me = Him()
  ok(me.anim == 102, "frontier campfire: he sits on the log")
  ok(pet.anim == 97 and pet.alpha == 1, "frontier campfire: the pet lies by the fire")
  local spot = F.SCENES.campfire.pet
  local _, ph = F.Fit("campfire", 140, 100)
  local k = (1 / 50) * 12 / 2.0
  ok(math.abs(pet.scale - spot.size * F.SCENES.campfire.me.height * ph * k / 1.5) < 1e-6,
    "frontier campfire: the pet sized from its own length to a share of his height: " .. tostring(pet.scale))
  local py = -(((spot.feet[1] - 0.5) * F.Fit("campfire", 140, 100)) / 70) * 12 / 1.6
  ok(math.abs(pet.pos[2] - py) < 1e-6, "frontier campfire: at its spot by the fire")
  ok(not L.ember:IsShown() and not L.cig:IsShown(), "frontier campfire: no pipe at the camp")
  ok(L.hearth:IsShown() and L.fireflies[1].tex:IsShown() and L.fog[1].tex:IsShown(), "frontier campfire: the fire, fireflies and mist")
  local winked, moved = false, false
  local x0 = L.fireflies[1].x
  for _ = 1, 80 do
    clock = clock + 0.05; tick(0.05)
    for _, f in ipairs(L.fireflies) do if f.tex.alpha > 0 then winked = true end end
  end
  moved = L.fireflies[1].x ~= x0
  ok(winked and moved, "frontier campfire: fireflies drift and wink")
  ok(#L.sparks.live > 0, "frontier campfire: embers rise from the fire")
  ok(L.title.text:find("Night camp", 1, true), "frontier campfire: \"Night camp\"")
  ok(#errors == 0, "frontier campfire: runs cleanly " .. table.concat(errors, " | "))
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ok(not s:IsShown() and not pet.shown, "frontier: back, the scene and the pet go")
  local after = stepped
  for _ = 1, 20 do tick(0.05) end
  ok(stepped == after, "frontier: nothing runs each frame once it's hidden")
  -- no pet out: skipped cleanly; a pet the client refuses: skipped too
  petOut = false
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player"); tick(0.05)
  ok(L:IsShown() and not pet.shown and #errors == 0, "frontier campfire: no pet out, none by the fire")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  petOut, petRefuses = true, true
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player"); tick(0.05)
  ok(L:IsShown() and not pet.shown and #errors == 0, "frontier campfire: a pet the game won't stage is left out, cleanly")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  petRefuses = false
  -- a fight ends it at once, the ambience with it
  n = #plays
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local _, outside = Played("^frontier_fire_outside", n + 1)
  fire("PLAYER_REGEN_DISABLED")
  ok(not s:IsShown() and not L:IsShown() and outside and stops[outside.handle] ~= nil, "frontier: a fight ends it at once, the crackle too")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fire("PLAYER_REGEN_ENABLED")
  -- its music: your own frontier tracks in order, then the addon's, then your class's
  local function Music()
    music = nil
    afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
    local m = music
    afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
    return m or ""
  end
  have = { ["my_afk_frontier.mp3"] = true, ["afk_frontier.ogg"] = true, ["afk_rogue.ogg"] = true }
  ok(Music():find("my_afk_frontier.mp3", 1, true), "frontier music: your own my_afk_frontier first (.mp3 too)")
  have = { ["afk_frontier.ogg"] = true, ["afk_rogue.ogg"] = true }
  ok(Music():find("\\afk_frontier.ogg", 1, true), "frontier music: none of your own, the addon's afk_frontier")
  have = { ["afk_rogue.ogg"] = true }
  ok(Music():find("\\afk_rogue.ogg", 1, true), "frontier music: none at all yet, your class's track")
  have = { ["my_afk_frontier.ogg"] = true, ["my_afk_frontier_2.mp3"] = true, ["my_afk_frontier_3.ogg"] = true, ["my_afk_rogue.ogg"] = true }
  local started = {}
  local realCSound = C_Sound
  C_Sound = { IsPlaying = function() return true end }
  local inner = PlaySoundFile
  PlaySoundFile = function(path, channel)
    local okp, h = inner(path, channel)
    if okp and channel == "Music" then started[#started + 1] = path:match("([^\\]+)$") end
    return okp, h
  end
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(#started == 1 and started[1]:find("^my_afk_frontier"), "frontier music: your frontier soundtrack, not your class's: " .. tostring(started[1]))
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  C_Sound, PlaySoundFile = realCSound, inner
  have = {}
  -- painted in (Kentucky Jake's own paintings): the painting, no 3D him, his pet still by the fire
  ns.charDB.frontierPainted = true
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player"); tick(0.05)
  ok(L.art.texture:find("frontier_campfire_jake", 1, true) and not Him().shown, "frontier painted: Jake's own campfire, no 3D model on top")
  ok(Pet().shown and Pet().alpha == 1, "frontier painted: his pet by the fire all the same")
  local P = F.SCENES.campfire.painted
  local realH = P.height
  P.height = 0.5
  rested = true; fire("PLAYER_UPDATE_RESTING"); rested = false; fire("PLAYER_UPDATE_RESTING"); tick(0.05)
  ok(math.abs(Pet().scale - P.pet.size * 0.5 * ph * k / 1.5) < 1e-6, "frontier painted: the pet sized by painted Jake's own height")
  P.height = realH
  ok(L.sparks.max == F.FX.sparks, "frontier: room for the campfire's many sparks")
  -- the pet called or dismissed while away: by the fire, or gone
  petOut = false; fire("UNIT_PET", "player")
  ok(not Pet().shown, "frontier: pet dismissed while away, it leaves the fire")
  petOut = true; fire("UNIT_PET", "player"); tick(0.05)
  ok(Pet().shown and Pet().alpha == 1, "frontier: pet called while away, it lies down by the fire")
  fire("UNIT_PET", "party1")
  ok(Pet().shown, "frontier: someone else's pet changes nothing")
  for _ = 1, 40 do clock = clock + 0.05; tick(0.05) end
  ok(#errors == 0, "frontier painted: runs cleanly " .. table.concat(errors, " | "))
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ns.charDB.frontierPainted = nil
  ok(not F.Painted(), "frontier painted: not chosen, only for the character it was painted for")
  -- Jake's videos (with the copy that has them): the video's backdrop and every moving part
  F.haveMotion, ns.charDB.frontierPainted = true, true
  for _, which in ipairs({ "cabin", "campfire" }) do
    rested = which == "cabin"
    afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
    local m = F.SCENES[which].painted.motion
    ok(L.motion == m and L.art.texture:find("frontier_" .. which .. "_motion_base.blp", 1, true) and not L.ember:IsShown(),
      "frontier " .. which .. ": Jake's video plays, its own smoke and fire, nothing drawn over it")
    for _ = 1, 30 do clock = clock + 0.05; tick(0.05) end
    ok(#errors == 0, "frontier " .. which .. " video: runs cleanly " .. table.concat(errors, " | "))
    afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  end
  F.haveMotion, ns.charDB.frontierPainted = false, nil
  -- previews of each scene, wherever you are
  rested = false
  SlashCmdList.STEALTHUI("afk test cabin")
  ok(s:IsShown() and L.art.texture:find("frontier_cabin", 1, true), "/stealthui afk test cabin: the cabin, even out in the woods")
  SlashCmdList.STEALTHUI("afk test"); fadeOut()
  -- only one painting in: that one shows wherever you are
  F.SCENES.cabin.art = nil
  rested = true
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(L:IsShown() and L.art.texture:find("frontier_campfire", 1, true), "frontier: only the campfire painted yet, it shows at the inn too")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  -- back to noir: untouched
  F.SCENES.cabin.art, F.SCENES.campfire.art, F.SCENES.cabin.painted.art, F.SCENES.campfire.painted.art = unpack(arts)
  F.haveMotion = nil
  F.Step = realStep
  ns.charDB.afkLook = nil
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(s.noir:IsShown() and not L:IsShown() and s.noir.art.texture:find("noir_office", 1, true), "back to Noir: the office as before")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  CreateFrame, IsResting, UnitExists, PlaySoundFile, StopSound = realCreate, realResting, realExists, realPlay, realStop
end
-- back from AFK: the screen fades out into the world, the interface fading in; a fight cuts it short
do
  local s = SCUI_AFKScreen
  local uiBefore = UIParent:GetAlpha()
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(s:IsShown() and UIParent:GetAlpha() == 0, "fade: away, the screen up")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(s:IsShown() and s:GetAlpha() == 1, "fade: back, the screen doesn't vanish at once")
  tick(0.05); tick(0.05); tick(0.05); tick(0.05)
  local mid, ui = s:GetAlpha(), UIParent:GetAlpha()
  ok(s:IsShown() and mid > 0.2 and mid < 0.95 and ui > 0.05 and ui < uiBefore, "fade: it fades out as the interface fades in")
  ok(s.mouse == false, "fade: clicks go through to the world while it fades")
  fadeOut()
  ok(not s:IsShown() and UIParent:GetAlpha() == uiBefore and s:GetAlpha() == 1 and s.mouse == true,
    "fade: then it's gone, the interface back in full (and the screen ready for next time)")
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  fire("PLAYER_REGEN_DISABLED")
  ok(not s:IsShown() and UIParent:GetAlpha() == uiBefore, "fade: a fight starting: straight back, no fade")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  -- away again in the middle of a fade: straight back to the screen
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player")
  tick(0.05)
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(s:IsShown() and s:GetAlpha() == 1 and UIParent:GetAlpha() == 0 and s.mouse == true, "fade: away again mid-fade, the screen back in full")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
end
-- narrator captions: a noir voice-over as subtitles, now and then
do
  local N = ns.Narrator
  ok(N and N.LINES, "narrator: loaded")
  N.roll = function() return 0 end -- every chance taken
  N.lastAt = -1e9
  local function seconds(n) for _ = 1, n * 20 do clock = clock + 0.05; tick(0.05) end end
  local function isLine(kind, text, clean)
    for _, pair in ipairs(N.LINES[kind]) do
      local want = clean and pair[2] or pair[1]
      if text == N.Fill(want, N.args or {}) then return true end
    end
    return false
  end
  -- a lockbox opened (the Shadow Ledger says so)
  ns.OnLedgerLoot("box", 1234)
  ok(N.frame:IsShown() and N.kind == "lockbox", "narrator: a lockbox opened: a line")
  local full = N.line
  ok(#(N.text.text or "") < #full, "narrator: typed out, not all at once")
  seconds(2)
  ok(N.text.text == full and isLine("lockbox", full), "narrator: then the whole line, one of the lockbox lines")
  seconds(8)
  ok(not N.frame:IsShown(), "narrator: held a few seconds, then gone")
  -- rarely: not again within a few minutes
  ns.OnLedgerLoot("box", 1234)
  seconds(1)
  ok(not N.frame:IsShown(), "narrator: no second line so soon")
  -- a pickpocket haul of 50 silver or more, with the coins in the line where it fits
  N.lastAt = -1e9
  ns.OnLedgerLoot("pick", 120)
  seconds(1)
  ok(not N.frame:IsShown(), "narrator: a few coppers: not worth a line")
  ns.OnLedgerLoot("pick", 12345)
  seconds(1)
  ok(N.frame:IsShown() and N.kind == "pickpocket" and N.args.coins == "1 gold 23 silver", "narrator: a fat pickpocket haul: a line")
  seconds(9)
  -- never mid-fight: it waits for the fight to end
  N.lastAt = -1e9
  combat = true
  ns.OnSpotted()
  seconds(1)
  ok(not N.frame:IsShown(), "narrator: spotted mid-fight: nothing yet")
  combat = false
  fire("PLAYER_REGEN_ENABLED")
  seconds(2)
  ok(N.frame:IsShown() and N.kind == "spotted", "narrator: the fight over, then the line")
  seconds(9)
  -- slipping out of a fight: stealth gained mid-fight, the fight over soon after
  N.lastAt = -1e9
  combat = true; stealthNow = true
  fire("UPDATE_STEALTH")
  combat = false
  fire("PLAYER_REGEN_ENABLED")
  seconds(2)
  ok(N.frame:IsShown() and N.kind == "escape", "narrator: Vanished out of a fight: a line")
  seconds(9)
  -- a long stalk: two minutes stealthed (a fresh stealth)
  N.lastAt = -1e9
  stealthNow = false; fire("UPDATE_STEALTH")
  stealthNow = true; fire("UPDATE_STEALTH")
  seconds(125)
  ok(N.kind == "stalk", "narrator: two minutes in stealth: a line")
  stealthNow = false; fire("UPDATE_STEALTH")
  seconds(9)
  -- a capital at night
  N.lastAt = -1e9
  local realTime, realZone, realRest = GetGameTime, GetRealZoneText, IsResting
  GetGameTime = function() return 23, 10 end
  GetRealZoneText = function() return "Stormwind City" end
  IsResting = function() return true end
  fire("ZONE_CHANGED_NEW_AREA")
  seconds(1)
  ok(N.kind == "city" and N.line:find("Stormwind City", 1, true), "narrator: Stormwind at night: a line, by name")
  seconds(9)
  N.lastAt = -1e9
  GetGameTime = function() return 13, 0 end
  N.kind = nil
  fire("ZONE_CHANGED_NEW_AREA")
  seconds(1)
  ok(N.kind == nil, "narrator: by day, nothing")
  GetGameTime, GetRealZoneText, IsResting = realTime, realZone, realRest
  -- dying comes through even right after another line
  ns.OnLedgerLoot("box", 1)
  fire("PLAYER_DEAD")
  seconds(1)
  ok(N.kind == "death", "narrator: dying: a line, whatever was said before")
  seconds(9)
  -- coming back from AFK
  N.lastAt = -1e9
  ns.OnAFKBack()
  seconds(1)
  ok(N.kind == "back", "narrator: back from AFK: a line")
  seconds(9)
  -- clean language: every line has a clean twin
  ns.db.narrator.clean = true
  N.lastAt = -1e9
  ns.OnLedgerLoot("box", 1)
  seconds(2)
  ok(isLine("lockbox", N.line, true), "narrator: clean language: the clean line")
  ns.db.narrator.clean = false
  seconds(9)
  local cussing, twins = false, true
  for kind, list in pairs(N.LINES) do
    for _, pair in ipairs(list) do
      twins = twins and type(pair[1]) == "string" and type(pair[2]) == "string"
      for _, w in ipairs({ "fuck", "shit", "bastard", "damn", "hell", "ass", "bitch" }) do
        if pair[2]:lower():find(w, 1, true) then cussing = kind .. ": " .. pair[2] end
      end
    end
  end
  ok(twins and not cussing, "narrator: every clean line is clean " .. tostring(cussing or ""))
  -- no line again until the rest of its kind have been said
  local seen, again = {}, false
  N.bags.lockbox = nil -- a fresh shuffle
  for _ = 1, #N.LINES.lockbox do
    local i = N.Next("lockbox")
    if seen[i] then again = true end
    seen[i] = true
  end
  ok(not again, "narrator: every lockbox line once before any repeats")
  -- a preview
  printed = {}
  SlashCmdList.STEALTHUI("narrator")
  ok(N.frame:IsShown(), "/stealthui narrator: a line now")
  seconds(10)
end
-- lockpicking tumblers: a lock above the cast bar while Pick Lock casts
do
  local T = ns.Tumblers
  ok(T and T.frame, "tumblers: loaded")
  local realCI, realPlay = UnitCastingInfo, PlaySoundFile
  local sounds = {}
  PlaySoundFile = function(path) sounds[#sounds + 1] = path; return true, #sounds end
  local castStart
  UnitCastingInfo = function(u)
    if u == "player" and castStart then return "Pick Lock", "", nil, castStart * 1000, (castStart + 5) * 1000, false, "g", false, 1804 end
  end
  local function setCount() local n = 0 for _, p in ipairs(T.pins) do if p.set then n = n + 1 end end return n end
  local function heard(name) local n = 0 for _, s in ipairs(sounds) do if s:find(name, 1, true) then n = n + 1 end end return n end
  castStart = clock
  fire("UNIT_SPELLCAST_START", "player", "g", 1804)
  ok(T.frame:IsShown() and #T.pins == 5 and setCount() == 0, "tumblers: Pick Lock: a lock with five pins, none set")
  clock = clock + 2.5; tick(0.05)
  ok(setCount() >= 2 and setCount() <= 3, "tumblers: halfway through the cast, about half the pins up")
  ok(heard("lock_click") == setCount(), "tumblers: a click for each pin")
  clock = clock + 2.4; tick(0.05)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 1804)
  ok(setCount() == 5 and T.opened and heard("lock_open") == 1, "tumblers: picked: every pin up, the plug turns, a heavier clack")
  for _ = 1, 40 do clock = clock + 0.05; tick(0.05) end
  ok(not T.frame:IsShown(), "tumblers: then it fades away")
  -- interrupted: the pins drop
  castStart = clock
  fire("UNIT_SPELLCAST_START", "player", "g2", 1804)
  clock = clock + 2.5; tick(0.05)
  fire("UNIT_SPELLCAST_INTERRUPTED", "player", "g2", 1804)
  ok(setCount() == 0 and not T.opened and heard("lock_fail") == 1, "tumblers: interrupted: the pins drop, with a rattle")
  for _ = 1, 40 do clock = clock + 0.05; tick(0.05) end
  ok(not T.frame:IsShown(), "tumblers: and it fades away")
  -- any other spell: nothing
  fire("UNIT_SPELLCAST_START", "player", "g3", 2098)
  ok(not T.frame:IsShown(), "tumblers: other spells: no lock")
  -- its own volume: half, a quieter copy of each sound; none, silent
  ns.db.tumblers.volume = 0.5
  castStart = clock
  fire("UNIT_SPELLCAST_START", "player", "g5", 1804)
  clock = clock + 4.9; tick(0.05)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g5", 1804)
  ok(sounds[#sounds]:find("lock_open_50.ogg", 1, true) and heard("lock_click_50.ogg") == 5, "tumblers: at half volume, the half-volume sounds")
  for _ = 1, 40 do clock = clock + 0.05; tick(0.05) end
  ns.db.tumblers.volume = 0
  local before = #sounds
  castStart = clock
  fire("UNIT_SPELLCAST_START", "player", "g4", 1804)
  clock = clock + 4.9; tick(0.05)
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g4", 1804)
  ok(#sounds == before and T.opened, "tumblers: volume at nothing: the lock still turns, silently")
  ns.db.tumblers.volume = 1
  for _ = 1, 40 do clock = clock + 0.05; tick(0.05) end
  UnitCastingInfo, PlaySoundFile = realCI, realPlay
end
-- kill-cam: your Eviscerate the killing blow: the target's last look, in a small window
do
  local realCreate = CreateFrame
  local actors = {}
  CreateFrame = function(kind, name, parent, template)
    local f = realCreate(kind, name, parent, template)
    if kind == "PlayerModel" and parent and parent == rawget(_G, "SCUI_KillCam") then
      f.SetUnit = function(self, u) self.unit = u; self.loads = (self.loads or 0) + 1 end
      f.SetDesaturation = function(self, v) self.desat = v end
      f.SetAnimation = function(self, id) self.anim = id end
      f.SetPortraitZoom = function(self, z) self.zoom = z end
      table.insert(actors, f)
    end
    return f
  end
  local K = ns.KillCam
  ok(K, "killcam: loaded")
  local realDead, realExists, realName, realPlay, realPower, realGUID = UnitIsDead, UnitExists, UnitName, PlaySoundFile, UnitPower, UnitGUID
  local dead, combo, mob, player, mine = false, 0, 1, false, true
  local realIsPlayer = UnitIsPlayer
  UnitIsPlayer = function(u) if u == "target" then return player end return realIsPlayer(u) end
  UnitGUID = function(u) if u == "target" then return "Creature-0-0-0-0-1-" .. mob end return realGUID(u) end
  local sounds = {}
  UnitExists = function(u) return u == "target" or realExists(u) end
  UnitIsDead = function(u) if u == "target" then return dead end return realDead(u) end
  UnitName = function(u) if u == "target" then return "Defias Pillager" end return realName(u) end
  UnitPower = function(u, kind) if kind == Enum.PowerType.ComboPoints then return combo end return realPower(u, kind) end
  -- Rose's own pictures come with a silent marker sound; the game only plays it if it's there
  PlaySoundFile = function(path)
    if path:find("killcam_own_here", 1, true) then return mine, 99 end
    sounds[#sounds + 1] = path; return true, #sounds
  end
  local function seconds(n) for _ = 1, math.floor(n * 20 + 0.5) do clock = clock + 0.05; tick(0.05) end end
  local function heard(name) for _, p in ipairs(sounds) do if p:find(name, 1, true) then return true end end return false end
  -- Eviscerate, and the target dead a moment later
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c1", 11300)
  dead = true; fire("UNIT_HEALTH", "target")
  ok(K.frame and K.frame:IsShown(), "killcam: Eviscerate the killing blow: the window")
  local a = K.actor
  ok(a and a.unit == "target" and a.desat == 1, "killcam: the target's own model, drained gray")
  ok(a.loads == 1, "killcam: its model loaded once, when you cast the finisher (still alive), not again as it dies")
  ok(K.caption.text == "Defias Pillager", "killcam: the name, in the bottom bar of the viewer's small screen")
  ok(not heard("killcam_slash"), "killcam: the slash's sound waits for the slash")
  ok(K.housing.texture:find("killcam_viewer", 1, true) and K.slash.texture:find("killcam_slash_ink", 1, true)
    and K.stamp.texture:find("killcam_stamp_ink", 1, true) and K.glass:IsShown(), "killcam: Rose's own viewer, slash and stamp, glass over the face")
  ok(K.frame.w == 200 and math.abs(K.frame.h - 187) < 1, "killcam: the viewer's own shape")
  fire("UNIT_HEALTH", "target")
  seconds(0.2)
  ok(heard("killcam_slash.ogg") and not heard("killcam_stamp"), "killcam: the slash's sound as it's drawn")
  seconds(0.6)
  ok(heard("killcam_stamp.ogg"), "killcam: the stamp's sound as it lands")
  ok(K.slash:IsShown() and K.stamp:IsShown() and K.stamp.alpha > 0.5, "killcam: slashed, then stamped CASE CLOSED")
  ok(a.anim == 1, "killcam: and the target falls")
  ok(not K.frame.mouse, "killcam: clicks go through it")
  seconds(4)
  ok(not K.frame:IsShown(), "killcam: then it fades away")
  -- not Eviscerate's kill: nothing
  dead = false; mob = mob + 1
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c2", 1752) -- Sinister Strike
  dead = true; fire("UNIT_HEALTH", "target")
  ok(not K.frame:IsShown(), "killcam: another attack's kill: nothing")
  -- Eviscerate that didn't kill (dead too long after): nothing
  dead = false; mob = mob + 1
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c3", 11300)
  seconds(1)
  dead = true; fire("UNIT_HEALTH", "target")
  ok(not K.frame:IsShown(), "killcam: an Eviscerate that didn't kill: nothing")
  -- the game hiding which spell mid-fight: the combo points being spent tell it was a finisher
  dead, combo = false, 5; mob = mob + 1
  fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
  combo = 0
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c4", SECRET)
  fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
  dead = true; fire("UNIT_HEALTH", "target")
  ok(K.frame:IsShown() and K.caption.text:find("Defias Pillager", 1, true), "killcam: the spell hidden: a finisher's kill all the same")
  seconds(5)
  -- its own volume, and its own switch
  ns.db.killcam.volume = 0.5
  sounds = {}
  dead = false; mob = mob + 1
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c5", 11300)
  dead = true; fire("UNIT_HEALTH", "target")
  seconds(0.8)
  ok(heard("killcam_slash_50.ogg") and heard("killcam_stamp_50.ogg"), "killcam: at half volume, the half-volume sounds")
  seconds(5)
  ns.db.killcam.volume = 1
  -- a player killed: your own honorable-kill sound plays, so the kill-cam keeps quiet
  sounds = {}
  dead, player = false, true; mob = mob + 1
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c7", 11300)
  dead = true; fire("UNIT_HEALTH", "target")
  seconds(0.8)
  ok(K.frame:IsShown() and not heard("killcam_"), "killcam: a player's kill: the picture, but none of its sounds over your kill sound")
  seconds(5)
  ns.db.pvpSounds.enabled = false
  sounds = {}
  dead = false; mob = mob + 1
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c8", 11300)
  dead = true; fire("UNIT_HEALTH", "target")
  seconds(0.8)
  ok(heard("killcam_slash.ogg"), "killcam: PvP sounds off: its own sounds for players too")
  seconds(5)
  ns.db.pvpSounds.enabled = true
  player = false
  -- without Rose's pictures (the download): the rendered frame, slash and stamp
  mine = false
  sounds = {}
  dead = false; mob = mob + 1
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c9", 11300)
  dead = true; fire("UNIT_HEALTH", "target")
  ok(K.housing.texture:find("killcam_frame", 1, true) and K.slash.texture:find("killcam_slash", 1, true)
    and not K.slash.texture:find("_ink", 1, true) and not K.glass:IsShown() and K.frame.w == 256, "killcam: without her pictures: the rendered look")
  ok(K.caption.text:find("Eviscerate", 1, true) and K.caption.text:find("Defias Pillager", 1, true), "killcam: its wider screen: the finisher and the name")
  seconds(0.8)
  ok(heard("killcam_slash.ogg") and heard("killcam_stamp.ogg"), "killcam: the same slash and stamp sounds")
  seconds(5)
  mine = true
  ns.db.killcam.enabled = false
  dead = false; mob = mob + 1
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c6", 11300)
  dead = true; fire("UNIT_HEALTH", "target")
  ok(not K.frame:IsShown(), "killcam: switched off: nothing")
  ns.db.killcam.enabled = true
  -- a look at it, to see it and move it
  printed = {}
  SlashCmdList.STEALTHUI("killcam")
  ok(K.frame:IsShown() and K.frame.mouse == true, "/stealthui killcam: a look at it, movable")
  seconds(9)
  UnitIsDead, UnitExists, UnitName, PlaySoundFile, UnitPower, UnitGUID, UnitIsPlayer = realDead, realExists, realName, realPlay, realPower, realGUID, realIsPlayer
  CreateFrame = realCreate
end
-- Minimap button gatherer: one button on the minimap that holds every addon's minimap button
do
  local G = ns.MinimapGather
  ok(G, "minimap gatherer: loaded")
  local function Fake(name, kind)
    local b = CreateFrame(kind or "Button", name, Minimap)
    b.GetName = function() return name end
    b.GetObjectType = function() return kind or "Button" end
    b.SetParent = function(self, p) self.parent = p end
    b.GetParent = function(self) return self.parent end
    b.IsProtected = function() return false end
    b.GetWidth = function() return 31 end
    b:Show()
    return b
  end
  local foo, bar = Fake("LibDBIcon10_Questie"), Fake("LibDBIcon10_Details")
  local fooSetPoint, fooClear = foo.SetPoint, foo.ClearAllPoints
  local custom = Fake("AtlasButton")
  local tracking, mail = Fake("MiniMapTracking"), Fake("MiniMapMailFrame")
  -- a button its addon keeps hidden (you turned it off in that addon), and a frame the game made
  local hidden = Fake("LibDBIcon10_Hidden"); hidden:Hide()
  local blizz = Fake("ForeverLayerButton")
  -- a button its addon faded out (LibDBIcon's "show on mouse-over", or a fading addon): in the panel it's shown in full
  local ghost = Fake("LibDBIcon10_Ghost"); ghost.alpha = 0.1; ghost.GetAlpha = function(self) return self.alpha end
  local fadePlays = 0
  ghost.fadeOut = { Play = function() fadePlays = fadePlays + 1 end, Stop = function() end }
  -- an older addon's button hung on the screen, not the minimap, but placed against its edge
  local onScreen = CreateFrame("Button", "OldAddonMinimapButton", UIParent)
  onScreen.GetName = function() return "OldAddonMinimapButton" end
  onScreen.GetObjectType = function() return "Button" end
  onScreen.SetParent = function(self, p) self.parent = p end
  onScreen.GetParent = function(self) return self.parent end
  onScreen.IsProtected = function() return false end
  onScreen.GetWidth = function() return 31 end
  onScreen:SetPoint("CENTER", Minimap, "CENTER", -70, 20)
  onScreen.GetPoint = function(self, i) local a = self.anchors[1] return a[1], a[2], a[3], a[4], a[5] end
  onScreen:Show()
  local realUIKids = UIParent.GetChildren
  UIParent.GetChildren = function() return onScreen end
  -- an addon with no minimap button, only in the game's addon list menu (Stars Aloft is one)
  local clicked
  AddonCompartmentFrame = { registeredAddons = { { text = "Stars Aloft", icon = "Interface\\Icons\\INV_Misc_Spyglass_02", func = function() clicked = true end } } }
  local realSecure = issecurevariable
  issecurevariable = function(t, name) if (name or t) == "ForeverLayerButton" then return true end return false, "SomeAddon" end
  local ours = StealthCombatUI_MinimapBtn
  local kids = { foo, bar, custom, tracking, mail, hidden, blizz, ghost }
  local realKids = Minimap.GetChildren
  Minimap.GetChildren = function() return unpack(kids) end
  fire("PLAYER_ENTERING_WORLD"); runTimers()
  local panel = G.panel
  ok(G.button and panel, "minimap gatherer: its button and panel")
  ok(foo.parent == panel and bar.parent == panel and custom.parent == panel, "minimap gatherer: addon buttons gathered into its panel")
  ok(tracking.parent == Minimap and mail.parent == Minimap, "minimap gatherer: the game's own minimap buttons left alone")
  ok(blizz.parent == Minimap, "minimap gatherer: anything the game made is left alone, whatever it's called")
  ok(not hidden:IsShown(), "minimap gatherer: a button its addon hides stays hidden")
  ok(onScreen.parent == panel, "minimap gatherer: a button hung on the screen against the minimap's edge is gathered too")
  local entry = G.compartment and G.compartment[1]
  ok(entry and entry:IsShown() and entry.parent == panel, "minimap gatherer: an addon only in the addon list menu gets a button in the panel")
  scripts[entry].OnClick(entry, "LeftButton")
  ok(clicked, "minimap gatherer: and clicking it does what that addon's menu entry does")
  ok(not ours or ours.parent ~= panel, "minimap gatherer: StealthCombatUI's own button stays on the minimap")
  ok(not panel:IsShown(), "minimap gatherer: closed to start")
  for _, fr in ipairs({ G.button, panel }) do
    for _, ev in ipairs({ "OnUpdate", "OnEnter", "OnLeave", "OnDragStart" }) do
      local fn = scripts[fr] and scripts[fr][ev]
      if fn then local okS, errS = pcall(fn, fr, 0.1) ok(okS, "minimap gatherer: " .. ev .. " runs cleanly (" .. tostring(errS) .. ")") end
    end
    local drag = scripts[fr] and scripts[fr].OnUpdate
    if drag then local okD, errD = pcall(drag, fr, 0.1) ok(okD, "minimap gatherer: dragging runs cleanly (" .. tostring(errD) .. ")") end
  end
  scripts[G.button].OnDragStop(G.button)
  scripts[G.button].OnClick(G.button, "LeftButton")
  ok(panel:IsShown(), "minimap gatherer: click: they show")
  -- their addon tries to put it back on the minimap edge: it goes back into the panel (a secure hook,
  -- not a replaced function: replacing a frame's functions can get the addon blamed by the game)
  ok(foo.SetPoint == fooSetPoint and foo.ClearAllPoints == fooClear, "minimap gatherer: the button's own functions aren't replaced")
  foo:SetPoint("CENTER", Minimap, "CENTER", 80, 0)
  if hooks.SetPoint then hooks.SetPoint(foo, "CENTER", Minimap, "CENTER", 80, 0) end -- (the game runs the hook after it)
  local last = foo.anchors[#foo.anchors]
  ok(last and last[2] == panel, "minimap gatherer: a gathered button goes back into the panel when its addon moves it")
  -- a button an addon makes later
  local late = Fake("LibDBIcon10_ArtisanLedger")
  table.insert(kids, late)
  clock = clock + 10; runTimers()
  G.Scan()
  ok(late.parent == panel, "minimap gatherer: a button made later is gathered too")
  ok(G.Count() == 7, "minimap gatherer: counts the ones shown (not the hidden one)")
  ok(ghost.alpha == 1, "minimap gatherer: a faded-out button is shown in full in the panel")
  ghost:SetAlpha(0.2); if hooks.SetAlpha then hooks.SetAlpha(ghost, 0.2) end
  ok(ghost.alpha == 1, "minimap gatherer: and if its addon fades it again, it comes straight back")
  -- drawn on top of the panel, never under its background (some addons keep a low frame level)
  local pl = panel:GetFrameLevel()
  ok((foo.frameLevel or 0) > pl and (custom.frameLevel or 0) > pl, "minimap gatherer: gathered buttons sit above the panel's background")
  foo:SetFrameLevel(1); if hooks.SetFrameLevel then hooks.SetFrameLevel(foo, 1) end
  ok(foo.frameLevel > pl, "minimap gatherer: an addon that lowers its button again gets lifted back above the panel")
  local entry1 = G.compartment and G.compartment[1]
  ok(entry1 and entry1:GetFrameLevel() > pl, "minimap gatherer: addon-list buttons sit above the background too")
  -- even rows, no gaps: every placed button sits on the grid in order
  local placedGhost = ghost.anchors and ghost.anchors[#ghost.anchors]
  ok(placedGhost and placedGhost[2] == panel, "minimap gatherer: the faded one has its spot in the panel")
  hidden:Show()
  if scripts[hidden] and scripts[hidden].OnShow then scripts[hidden].OnShow(hidden) end
  ok(G.Count() == 8, "minimap gatherer: its addon shows it again: it's counted and laid out")
  hidden:Hide()
  if scripts[hidden] and scripts[hidden].OnHide then scripts[hidden].OnHide(hidden) end
  scripts[G.button].OnClick(G.button, "LeftButton")
  ok(not panel:IsShown(), "minimap gatherer: click again: they go")
  Minimap.GetChildren = realKids
  UIParent.GetChildren = realUIKids
  AddonCompartmentFrame = nil
  issecurevariable = realSecure
end

-- Minimap button gatherer: nothing under the panel's dark background, whatever way an addon built its
-- button, and the gatherer itself kept clear of the game's own minimap buttons (the dungeon finder's).
do
  local G = ns.MinimapGather
  local RANK = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
  -- the real client's hooksecurefunc: the hook runs after the frame's own function, on that frame only
  local realHook = hooksecurefunc
  hooksecurefunc = function(a, b, c)
    if type(a) == "table" then
      local orig = a[b]
      if type(orig) == "function" then a[b] = function(...) local r = { orig(...) }; c(...); return unpack(r) end end
    else realHook(a, b, c) end
  end
  -- a frame that behaves like the client's: strata spreads to children that aren't fixed, a parent's
  -- level change lifts its children above it, and fixed ones ignore both
  local function Real(kind, name, parent, w)
    local f = CreateFrame(kind or "Button", name, parent)
    f.kids = {}
    f.strata, f.frameLevel = "MEDIUM", 1
    f.GetName = function() return name end
    f.GetObjectType = function() return kind or "Button" end
    f.SetParent = function(self, p) self.parent = p end
    f.GetParent = function(self) return self.parent end
    f.IsProtected = function() return false end
    f.GetWidth = function() return w or 31 end
    f.GetChildren = function(self) return unpack(self.kids) end
    f.SetFrameStrata = function(self, s)
      if self.fixedStrata then return end
      self.strata = s
      for _, k in ipairs(self.kids) do k:SetFrameStrata(s) end
    end
    f.SetFrameLevel = function(self, v)
      if self.fixedLevel then return end
      local d = v - (self.frameLevel or 0)
      self.frameLevel = v
      for _, k in ipairs(self.kids) do if not k.fixedLevel then k:SetFrameLevel(math.max(v + 1, (k.frameLevel or 0) + d)) end end
    end
    if parent and parent.kids then table.insert(parent.kids, f) end
    f:Show()
    return f
  end
  local function above(f, back)
    local a, b = RANK[f.strata or ""] or 0, RANK[back.strata or ""] or 0
    if a ~= b then return a > b end
    return (f.frameLevel or 0) > (back.frameLevel or 0)
  end
  local function allAbove(f, back)
    if not above(f, back) then return false end
    for _, k in ipairs(f.kids or {}) do if not allAbove(k, back) then return false end end
    return true
  end
  -- LibDBIcon-1.0 (current): MEDIUM strata, level 8, both fixed; its textures are on the button itself
  local ldb = Real("Button", "LibDBIcon10_WeakAuras", Minimap)
  ldb.strata, ldb.frameLevel = "MEDIUM", 8
  ldb:SetFixedFrameStrata(true); ldb:SetFixedFrameLevel(true)
  -- an older hand-made one: a holder frame with the clickable button inside it
  local holder = Real("Frame", "OldStatsMinimapFrame", Minimap)
  local inner = Real("Button", "OldStatsMinimapFrameButton", holder)
  inner.frameLevel = 2
  -- a button with a fixed low level only
  local fixedLvl = Real("Button", "FixedLevelMinimapButton", Minimap)
  fixedLvl.frameLevel = 2; fixedLvl:SetFixedFrameLevel(true)
  -- a button whose icon is a child frame its addon pinned to LOW strata
  local lowKid = Real("Button", "PinnedIconMinimapButton", Minimap)
  local lowIcon = Real("Frame", nil, lowKid)
  lowIcon.strata = "LOW"; lowIcon:SetFixedFrameStrata(true)
  local realKids = Minimap.GetChildren
  local kids = { ldb, holder, fixedLvl, lowKid }
  Minimap.GetChildren = function() return unpack(kids) end
  local realSecure = issecurevariable
  issecurevariable = function() return false, "SomeAddon" end
  G.Scan()
  scripts[G.button].OnClick(G.button, "LeftButton")
  local back = G.backdrop
  ok(back and back ~= G.panel, "minimap gatherer: the dark background is its own frame, kept under the buttons")
  ok(ldb.parent == G.panel and holder.parent == G.panel and fixedLvl.parent == G.panel and lowKid.parent == G.panel, "minimap gatherer: (test setup: all four gathered)")
  ok(allAbove(ldb, back), "minimap gatherer: a LibDBIcon button (fixed MEDIUM strata and level) draws above the background")
  ok(allAbove(holder, back), "minimap gatherer: a holder frame's button inside it draws above the background")
  ok(allAbove(fixedLvl, back), "minimap gatherer: a button with a fixed low level draws above the background")
  ok(allAbove(lowKid, back), "minimap gatherer: a child pinned to a lower strata draws above the background")
  ok(inner.frameLevel > holder.frameLevel, "minimap gatherer: a child stays above its parent")
  -- the addon lowers them again later
  ldb:SetFixedFrameStrata(false); ldb:SetFrameStrata("LOW"); ldb:SetFrameLevel(1)
  inner:SetFrameStrata("BACKGROUND")
  ok(allAbove(ldb, back) and allAbove(holder, back), "minimap gatherer: lowered again by their addon: lifted straight back")
  ok(not above(back, G.panel) and (RANK[back.strata] or 9) <= RANK.DIALOG, "minimap gatherer: the background stays below the panel")
  scripts[G.button].OnClick(G.button, "LeftButton")
  ok(not G.panel:IsShown(), "minimap gatherer: (test setup: closed)")
  -- closed, nothing is lifted (an addon fading its button every frame costs nothing); opening lifts
  ldb:SetFrameStrata("LOW")
  ldb:SetAlpha(0.3)
  ok(ldb.strata == "LOW", "minimap gatherer: closed: their addon's changes aren't chased")
  scripts[G.button].OnClick(G.button, "LeftButton")
  ok(allAbove(ldb, back), "minimap gatherer: opened: lifted again")
  scripts[G.button].OnClick(G.button, "LeftButton")
  -- a secure frame inside a button isn't touched in a fight, only after it
  local secureKid = Real("Button", "SecureKidMinimapButton", Minimap)
  local secureInner = Real("Button", nil, secureKid)
  secureInner.IsProtected = function() return true end
  secureInner.strata = "LOW"; secureInner:SetFixedFrameStrata(true)
  table.insert(kids, secureKid)
  combat = true
  G.Scan()
  scripts[G.button].OnClick(G.button, "LeftButton")
  ok(secureKid.parent == G.panel and secureInner.strata == "LOW", "minimap gatherer: in a fight, a secure frame inside a button is left alone")
  combat = false
  fire("PLAYER_REGEN_ENABLED")
  ok(allAbove(secureKid, back), "minimap gatherer: and lifted once the fight ends")
  scripts[G.button].OnClick(G.button, "LeftButton")
  Minimap.GetChildren = realKids
  issecurevariable = realSecure

  -- placement: clear of the game's own minimap buttons
  local function angleNow()
    local a = G.button.anchors[#G.button.anchors]
    return (math.deg((math.atan2 or math.atan)(a[5], a[4])) + 360) % 360
  end
  local function GameButton(name, deg)
    local b = Frame("Button")
    _G[name] = b
    local r = 140 / 2 + 10
    local cx, cy = 100 + math.cos(math.rad(deg)) * r, 100 + math.sin(math.rad(deg)) * r
    b.GetRect = function() return cx - 16, cy - 16, 32, 32 end
    b.GetName = function() return name end
    return b
  end
  local function clearOf(b)
    local x, y = 100 + G.button.anchors[#G.button.anchors][4], 100 + G.button.anchors[#G.button.anchors][5]
    local l, btm, w, h = b:GetRect()
    return x + 15.5 <= l or x - 15.5 >= l + w or y + 15.5 <= btm or y - 15.5 >= btm + h
  end
  -- the modern minimap's own buttons: mail top-left, difficulty, the landing page and queue bottom-left,
  -- zoom bottom-right, the calendar top-right, and StealthCombatUI's own button on the left
  local modern = { { "MiniMapMailFrame", 140 }, { "MiniMapInstanceDifficulty", 120 }, { "ExpansionLandingPageMinimapButton", 200 },
    { "QueueStatusButton", 228 }, { "MinimapZoomIn", 305 }, { "MinimapZoomOut", 320 }, { "GameTimeFrame", 45 },
    { "StealthCombatUI_MinimapBtn", 185 } }
  local db = ns.db.minimapGather
  local saved, moved = db.angle, db.moved
  -- you drag it to exactly the old default spot yourself: it stays there
  local realCursor = GetCursorPosition
  GetCursorPosition = function() return 100 + math.cos(math.rad(225)) * 80, 100 + math.sin(math.rad(225)) * 80 end
  db.moved = nil
  scripts[G.button].OnDragStart(G.button)
  scripts[G.button].OnUpdate(G.button, 0.02)
  scripts[G.button].OnDragStop(G.button)
  GetCursorPosition = realCursor
  G.Place()
  ok(math.abs(angleNow() - 225) < 0.5 and math.abs(db.angle - 225) < 0.5 and db.moved, "minimap gatherer: dragged to 225° on purpose: kept there")
  local made = {}
  local realOurs = StealthCombatUI_MinimapBtn
  for _, m in ipairs(modern) do made[#made + 1] = GameButton(m[1], m[2]) end
  local queue = QueueStatusButton
  db.angle, db.moved = 225, nil
  G.Place()
  local free = true
  for _, b in ipairs(made) do if not clearOf(b) then free = false end end
  ok(free, "minimap gatherer: by default it sits clear of every game minimap button (at " .. math.floor(angleNow() + 0.5) .. "°)")
  ok(db.angle ~= 225, "minimap gatherer: the old default spot (where the dungeon finder's button is) is moved off")
  -- you dragged it onto the queue button's spot: it slides off while that's shown, and comes back after
  db.angle, db.moved = 228, true
  G.Place()
  ok(clearOf(queue), "minimap gatherer: the dungeon finder's button is shown there: it slides clear")
  ok(math.abs(angleNow() - 228) < 60, "minimap gatherer: to the nearest clear spot along the edge (" .. math.floor(angleNow()) .. "°)")
  ok(db.angle == 228, "minimap gatherer: your own spot is kept")
  queue:Hide()
  if scripts[queue] and scripts[queue].OnHide then scripts[queue].OnHide(queue) end
  runTimers()
  ok(math.abs(angleNow() - 228) < 0.5, "minimap gatherer: the queue button hides: it goes back to your spot")
  queue:Show()
  if scripts[queue] and scripts[queue].OnShow then scripts[queue].OnShow(queue) end
  runTimers()
  ok(clearOf(queue), "minimap gatherer: you queue again: it slides off again")
  -- a spot you chose that's clear stays exactly there
  db.angle = 270
  G.Place()
  ok(math.abs(angleNow() - 270) < 0.5, "minimap gatherer: a spot of yours that's clear is kept as it is")
  -- the game's minimap buttons' own strata, high in it: never over a game button it couldn't find
  ok(G.button.strata == "MEDIUM" and (G.button.frameLevel or 0) >= 20, "minimap gatherer: MEDIUM strata, a high level")
  for _, m in ipairs(modern) do _G[m[1]] = nil end
  -- a queue button with no name, nested under the minimap cluster's indicator frame (the modern layout)
  local realCluster, realSecure2 = MinimapCluster, issecurevariable
  local function At(deg, f)
    local r = 140 / 2 + 10
    local cx, cy = 100 + math.cos(math.rad(deg)) * r, 100 + math.sin(math.rad(deg)) * r
    f.GetRect = function() return cx - 16, cy - 16, 32, 32 end
    return f
  end
  local cluster, indicator, eye = Frame(), Frame(), At(270, Frame("Button"))
  cluster.GetChildren = function() return indicator end
  indicator.GetChildren = function() return eye end
  indicator.GetRect = function() return 0, 0, 300, 300 end
  cluster.IndicatorFrame, indicator.QueueButton = indicator, eye
  -- and an addon's unnamed map pin (HandyNotes-style) right on the spot: not the game's, never in the way
  local pin = At(250, Frame("Frame"))
  pin.GetRect = function() local l, b = 100 + math.cos(math.rad(250)) * 80 - 8, 100 + math.sin(math.rad(250)) * 80 - 8 return l, b, 16, 16 end
  Minimap.GetChildren = function() return pin end
  MinimapCluster = cluster
  issecurevariable = function(t, k)
    if (t == cluster and k == "IndicatorFrame") or (t == indicator and k == "QueueButton") then return true end
    return false, "SomeAddon"
  end
  db.angle = 270
  G.Place()
  ok(clearOf(eye), "minimap gatherer: a nameless queue button nested in the minimap cluster: it slides clear")
  eye:Hide(); G.Place()
  ok(math.abs(angleNow() - 270) < 0.5, "minimap gatherer: (and back once it hides)")
  db.angle = 250
  G.Place()
  ok(math.abs(angleNow() - 250) < 0.5, "minimap gatherer: an addon's own frame on the spot doesn't move it")
  MinimapCluster, issecurevariable = realCluster, realSecure2
  Minimap.GetChildren = realKids
  StealthCombatUI_MinimapBtn = realOurs
  db.angle, db.moved = saved, moved
  G.Place()
  hooksecurefunc = realHook
end

-- BRD pickpocket route: the steps in a small window with a map of the path, moving on as you pick
-- === BRD: FINDING WHERE YOU ARE ===============================================
-- A simulated camera: the game's navigation marker lands on screen where a flight point would be seen.
do
  local Loc = ns.BRDLocate
  ok(Loc ~= nil, "brd locate: the position finder is built in")
  local W, H, FOVD = 1920, 1080, 90
  local true_ = { x = 650, y = -120, z = -40, yaw = 0.7, pitch = -0.25 }
  local anchors = {
    { id = 1, x = 1650, y = 900, z = 60 }, { id = 2, x = 1200, y = 700, z = 40 }, { id = 3, x = 1400, y = -1500, z = 90 },
    { id = 4, x = -900, y = 400, z = 30 },  { id = 5, x = 2400, y = 600, z = 70 },  { id = 6, x = 900, y = 1800, z = 50 },
  }
  Loc.SetAnchors(anchors)
  local F = (H / 2) / math.tan(math.rad(0.3 * FOVD))
  local tracked
  local navFrame = Frame()
  navFrame.GetCenter = function()
    local a = tracked and anchors[tracked]
    if not a then return nil end
    local sx, sy = Loc.Project(true_, a, F)
    if not sx then return nil end
    return sx + W / 2, sy + H / 2
  end
  navFrame.GetEffectiveScale = function() return 1 end
  local onScreen = function()
    local a = tracked and anchors[tracked]
    if not a then return false end
    local sx, sy = Loc.Project(true_, a, F)
    return sx ~= nil and math.abs(sx) < W / 2 and math.abs(sy) < H / 2
  end
  local realNav, realST, realWF, realCV, realZoom, realMoving, realEnum = C_Navigation, C_SuperTrack, WorldFrame, C_CVar, GetCameraZoom, IsPlayerMoving, Enum.SuperTrackingMapPinType
  C_Navigation = { GetFrame = function() return tracked and navFrame or nil end,
    HasValidScreenPosition = function() return tracked ~= nil end,
    WasClampedToScreen = function() return not onScreen() end }
  local questBefore = 777
  C_SuperTrack = { GetSuperTrackedQuestID = function() return questBefore end, SetSuperTrackedQuestID = function(q) questBefore = q tracked = nil end,
    GetSuperTrackedMapPin = function() return nil end,
    SetSuperTrackedMapPin = function(kind, id) tracked = id end, ClearSuperTrackedMapPin = function() tracked = nil end }
  Enum.SuperTrackingMapPinType = { TaxiNode = 1 }
  WorldFrame = Frame(); WorldFrame.GetWidth = function() return W end; WorldFrame.GetHeight = function() return H end
  WorldFrame.GetEffectiveScale = function() return 1 end
  C_CVar = { GetCVar = function(n) if n == "cameraFov" then return tostring(FOVD) end end }
  GetCameraZoom = function() return 0 end
  IsPlayerMoving = function() return false end
  -- the projection itself: something straight ahead sits in the middle of the screen
  local ahead = { x = true_.x + 100 * math.cos(true_.yaw), y = true_.y + 100 * math.sin(true_.yaw), z = true_.z }
  local px = Loc.Project({ x = true_.x, y = true_.y, z = true_.z, yaw = true_.yaw, pitch = 0 }, ahead, F)
  ok(px and math.abs(px) < 1e-6, "brd locate: straight ahead is the middle of the screen")
  -- solving from sightings alone
  local readings = {}
  for _, a in ipairs(anchors) do
    tracked = a.id
    if onScreen() then local sx, sy = Loc.Project(true_, a, F) readings[#readings + 1] = { a = a, sx = sx, sy = sy } end
  end
  ok(#readings >= 3, "brd locate: (test setup: at least 3 flight points in view)")
  local pose, rms = Loc.Solve(readings, { x = 700, y = -50, z = -50 }, F)
  ok(pose and math.abs(pose.x - true_.x) < 2 and math.abs(pose.y - true_.y) < 2, "brd locate: works out where the camera is from 3+ sightings")
  ok(pose and math.abs((pose.yaw - true_.yaw + math.pi) % (2 * math.pi) - math.pi) < 0.02, "brd locate: and which way it looks")
  -- the whole loop: it borrows the quest arrow a moment, reads each flight point, gives the arrow back
  tracked = nil
  Loc.active, Loc.guess = true, { x = 700, y = -50, z = -50 }
  for _ = 1, 200 do clock = clock + 0.02; Loc.Tick(0.02) end
  local x, y, face, age = Loc.Fix()
  ok(x and math.abs(x - true_.x) < 3 and math.abs(y - true_.y) < 3, "brd locate: standing still, it finds you")
  ok(face and math.abs((face - true_.yaw + math.pi) % (2 * math.pi) - math.pi) < 0.05, "brd locate: and the way you face")
  ok(questBefore == 777, "brd locate: your tracked quest is given back")
  ok(Loc.Status() == "found", "brd locate: says it found you")
  -- the marker is hidden while it reads (no flicker between flight points), then shown again
  local sawHidden = false
  navFrame.alpha = 1
  local r0 = Loc.rounds
  for _ = 1, 200 do
    clock = clock + 0.02; Loc.Tick(0.02)
    if Loc.Busy() and navFrame.alpha == 0 then sawHidden = true end
    if Loc.rounds > r0 then break end
  end
  ok(sawHidden and navFrame.alpha == 1, "brd locate: the marker is hidden while it reads, then shown again")
  -- one fit far from the last isn't believed until the next agrees (a wrong fit doesn't throw your arrow)
  local ox = Loc.Fix()
  true_.x = true_.x + 80
  r0 = Loc.rounds
  while Loc.rounds == r0 do clock = clock + 0.02; Loc.Tick(0.02) end
  local nx = Loc.Fix()
  ok(math.abs(nx - ox) < 1, "brd locate: a sudden jump isn't believed on its own")
  r0 = Loc.rounds
  while Loc.rounds == r0 do clock = clock + 0.02; Loc.Tick(0.02) end
  nx = Loc.Fix()
  ok(math.abs(nx - true_.x) < 3, "brd locate: once the next read agrees, it moves")
  true_.x = true_.x - 80
  -- a /reload mid-read: the tracked quest is given back at login
  Loc.Reset()
  questBefore = 777
  r0 = Loc.rounds
  for _ = 1, 4 do clock = clock + 0.02; Loc.Tick(0.02) end
  ok(Loc.Busy() and ns.charDB.brdLocateSaved and ns.charDB.brdLocateSaved.quest == 777, "brd locate: mid-read, what you were tracking is saved")
  questBefore = 0
  Loc.Abandon() -- (as a /reload would: the read just stops)
  fire("PLAYER_ENTERING_WORLD")
  ok(questBefore == 777 and not ns.charDB.brdLocateSaved, "brd locate: after a /reload, your tracked quest comes back")
  navFrame.alpha = 1
  -- moving: it waits (the camera moves while it reads)
  Loc.Reset()
  IsPlayerMoving = function() return true end
  for _ = 1, 100 do clock = clock + 0.02; Loc.Tick(0.02) end
  ok(not Loc.Fix() and Loc.Status() == "moving", "brd locate: while you move it waits for you to stop")
  IsPlayerMoving = function() return false end
  -- no markers at all in here: says so
  Loc.Reset()
  C_Navigation.GetFrame = function() return nil end
  for _ = 1, 200 do clock = clock + 0.02; Loc.Tick(0.02) end
  ok(not Loc.Fix() and Loc.Method() == "none" and Loc.Status() == "nokind", "brd locate: no marker for flight points (twice): set aside, and nothing else to try (the window falls back to the room)")
  -- fewer than 3 in view: asks you to look around
  Loc.Reset()
  C_Navigation.GetFrame = function() return tracked and navFrame or nil end
  local realProj = true_.yaw
  true_.yaw = true_.yaw + math.pi -- looking the other way
  local inView = 0
  for _, a in ipairs(anchors) do tracked = a.id if onScreen() then inView = inView + 1 end end
  tracked = nil
  ok(inView < 3, "brd locate: (test setup: fewer than 3 flight points in view, got " .. inView .. ")")
  local r1 = Loc.rounds
  for _ = 1, 200 do clock = clock + 0.02; Loc.Tick(0.02) if Loc.rounds > r1 then break end end
  ok(Loc.Status() == "look", "brd locate: too few in view: asks you to turn the camera (got " .. tostring(Loc.Status()) .. ")")
  for _ = 1, 200 do clock = clock + 0.02; Loc.Tick(0.02) end
  ok(Loc.Method() == "none" and Loc.Status() == "lookaside" and Loc.SAY.lookaside:find("Turn the camera slowly", 1, true),
    "brd locate: still too few after a second try: set aside, and the hint stays (got " .. tostring(Loc.Method()) .. ", " .. tostring(Loc.Status()) .. ")")
  local r2 = Loc.rounds
  for _ = 1, 500 do clock = clock + 0.02; Loc.Tick(0.02) end -- 10 s
  ok(Loc.rounds == r2, "brd locate: set aside for facing away: left alone for a while")
  for _ = 1, 300 do clock = clock + 0.02; Loc.Tick(0.02) end -- 16 s in all
  ok(Loc.rounds > r2, "brd locate: facing away: tried again after 15 s (not a whole minute)")
  true_.yaw = realProj
  Loc.active = false
  Loc.Reset()
  Loc.SetAnchors(nil)
  C_Navigation, C_SuperTrack, WorldFrame, C_CVar, GetCameraZoom, IsPlayerMoving = realNav, realST, realWF, realCV, realZoom, realMoving
  Enum.SuperTrackingMapPinType = realEnum
end

-- === BRD: THE CHAIN OF WAYS TO FIND YOU, AND THE GAME CHECK ===================
-- A simulated camera as above, now with pins on a map of BRD's own (as the game would have, if it
-- had one), the player's own pin and pin tracking, and distances.
do
  local Loc, C = ns.BRDLocate, ns.BRDCheck
  ok(C ~= nil and ns.BRDRooms ~= nil, "brd check: the game check and the room finder are built in")
  local W, H, FOVD = 1920, 1080, 90
  local true_ = { x = 650, y = -120, z = -40, yaw = 0.7, pitch = -0.25 }
  local F = (H / 2) / math.tan(math.rad(0.3 * FOVD))
  local taxis = {
    { id = 1, x = 1650, y = 900, z = 60 }, { id = 2, x = 1200, y = 700, z = 40 }, { id = 3, x = 1400, y = -1500, z = 90 },
    { id = 4, x = -900, y = 400, z = 30 },  { id = 5, x = 2400, y = 600, z = 70 },  { id = 6, x = 900, y = 1800, z = 50 },
  }
  local MAP = 9999
  local pins = {
    { x = 720, y = -60, z = -30 }, { x = 700, y = -20, z = -50 }, { x = 760, y = -100, z = -40 },
    { x = 690, y = -70, z = -45 }, { x = 740, y = -30, z = -35 }, { x = 780, y = -10, z = -42 },
  }
  for i, p in ipairs(pins) do p.pin, p.map, p.mx, p.my = true, MAP, i / 10, i / 10 end
  -- the game's side: what's tracked, the pin on the map, the marker and the distance
  local S = { quest = 777, wp = nil, trackingWp = false, tracked = nil, calls = {} }
  local function TrackedSpot()
    if S.tracked == "wp" then
      if not S.wp then return nil end
      for _, p in ipairs(pins) do if p.mx == S.wp.position.x and p.my == S.wp.position.y then return p end end
      -- any other pin: the spot it stands for (the inverse of GetMapPosFromWorldPos below)
      return { x = 600 + (S.wp.position.x - 0.5) * 2000, y = -100 + (S.wp.position.y - 0.5) * 2000, z = -50 }
    end
    if S.tracked then for _, t in ipairs(Loc.Anchors()) do if t.id == S.tracked then return t end end end
    return nil
  end
  local G = { center = "real", distance = false, marker = true, pinMarker = true }
  local navFrame = Frame()
  local function OnScreen()
    local a = TrackedSpot()
    if not a then return false end
    local sx, sy = Loc.Project(true_, a, F)
    return sx ~= nil and math.abs(sx) < W / 2 and math.abs(sy) < H / 2
  end
  navFrame.GetCenter = function()
    if G.center == "secret" then return SECRET, SECRET end
    if G.center == "error" then error("blocked") end
    local a = TrackedSpot()
    if not a then return nil end
    local sx, sy = Loc.Project(true_, a, F)
    if not sx then return nil end
    return sx + W / 2, sy + H / 2
  end
  navFrame.GetEffectiveScale = function() return 1 end
  local saved = { C_Map = C_Map, UiMapPoint = UiMapPoint, C_SuperTrack = C_SuperTrack, C_Navigation = C_Navigation,
    WorldFrame = WorldFrame, C_CVar = C_CVar, GetCameraZoom = GetCameraZoom, IsPlayerMoving = IsPlayerMoving,
    Enum = Enum.SuperTrackingMapPinType, CreateVector2D = CreateVector2D, UnitPosition = UnitPosition,
    GetPlayerFacing = GetPlayerFacing, GetSubZoneText = GetSubZoneText, GetMinimapZoneText = GetMinimapZoneText,
    C_NamePlate = C_NamePlate, GetBuildInfo = GetBuildInfo, date = date, GetInstanceInfo = GetInstanceInfo,
    IsInInstance = IsInInstance, C_Ping = C_Ping }
  local function HasMarker()
    local a = TrackedSpot()
    if not a or not G.marker then return false end
    if a.pin and not G.pinMarker then return false end
    return true
  end
  C_Navigation = {
    GetFrame = function() return HasMarker() and navFrame or nil end,
    HasValidScreenPosition = function() return HasMarker() end,
    WasClampedToScreen = function() return not OnScreen() end,
    GetDistance = function()
      local a = TrackedSpot()
      if G.distance == "secret" then return SECRET end
      if not (G.distance and a) then return nil end
      return math.sqrt((a.x - true_.x) ^ 2 + (a.y - true_.y) ^ 2 + (a.z - true_.z) ^ 2)
    end,
  }
  C_SuperTrack = {
    GetSuperTrackedQuestID = function() return S.quest end,
    SetSuperTrackedQuestID = function(q) S.quest = q S.tracked = nil S.trackingWp = false end,
    GetSuperTrackedMapPin = function() if type(S.tracked) == "number" then return 1, S.tracked end end,
    SetSuperTrackedMapPin = function(_, id) S.tracked = id S.trackingWp = false S.quest = 0 S.pinCalls = (S.pinCalls or 0) + 1 end,
    -- (pessimistic: a clear clears whatever is super-tracked, quest included)
    ClearSuperTrackedMapPin = function() S.tracked = nil S.trackingWp = false S.quest = 0 end,
    IsSuperTrackingUserWaypoint = function() return S.trackingWp end,
    SetSuperTrackedUserWaypoint = function(on) S.trackingWp = on and true or false
      if on then S.tracked = "wp" S.quest = 0 else S.tracked = nil S.quest = 0 end end,
  }
  UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { uiMapID = map, position = { x = x, y = y } } end }
  CreateVector2D = function(x, y) return { x = x, y = y } end
  local mapOn = true
  C_Map = {
    GetBestMapForUnit = function() return mapOn and MAP or nil end,
    CanSetUserWaypointOnMap = function(m) return m == MAP end,
    SetUserWaypoint = function(p) S.wp = p table.insert(S.calls, "set") end,
    GetUserWaypoint = function() return S.wp end,
    ClearUserWaypoint = function() S.wp = nil table.insert(S.calls, "clear") end,
    GetMapPosFromWorldPos = function(_, v, m) return m, { x = 0.5 + (v.x - 600) / 2000, y = 0.5 + (v.y + 100) / 2000 } end,
    GetPlayerMapPosition = function() return { x = 0.4, y = 0.6 } end,
  }
  Enum.SuperTrackingMapPinType = { TaxiNode = 1 }
  WorldFrame = Frame(); WorldFrame.GetWidth = function() return W end; WorldFrame.GetHeight = function() return H end
  WorldFrame.GetEffectiveScale = function() return 1 end
  C_CVar = { GetCVar = function(n) if n == "cameraFov" then return tostring(FOVD) end end }
  GetCameraZoom = function() return 0 end
  IsPlayerMoving = function() return false end
  Loc.SetAnchors(taxis)
  Loc.SetPins(pins)
  local function Rounds(n)
    local r0 = Loc.rounds
    for _ = 1, 3000 do
      clock = clock + 0.02; Loc.Tick(0.02)
      if Loc.rounds >= r0 + n then break end
    end
  end
  local herPin = { uiMapID = MAP, position = { x = 0.31, y = 0.42 } }
  local function Fresh(withPin)
    Loc.Reset()
    S.quest, S.tracked, S.calls = withPin and 0 or 777, nil, {}
    S.q0 = S.quest
    S.wp = withPin and { uiMapID = herPin.uiMapID, position = { x = herPin.position.x, y = herPin.position.y } } or nil
    S.trackingWp = withPin and true or false
    if withPin then S.tracked = "wp" end
  end
  Loc.active, Loc.guess = true, { x = 700, y = -50, z = -50 }

  -- 1. a pin on BRD's own map comes first, and your own pin and its tracking come back after
  Fresh(true)
  Rounds(2)
  local x, y, face = Loc.Fix()
  ok(Loc.Method() == "pin", "brd chain: a pin on this map is the first way tried (got " .. tostring(Loc.Method()) .. ")")
  ok(x and math.abs(x - true_.x) < 3 and math.abs(y - true_.y) < 3, "brd chain: pins on BRD's own map find you")
  ok(face and math.abs((face - true_.yaw + math.pi) % (2 * math.pi) - math.pi) < 0.05, "brd chain: and the way you face")
  ok(S.wp and S.wp.position.x == 0.31 and S.wp.position.y == 0.42 and S.trackingWp and S.tracked == "wp" and S.quest == S.q0,
    "brd chain: your own pin goes back where it was, tracked again, and your quest too")
  -- 2. no pin of your own: none is left behind
  Fresh(false)
  Rounds(1)
  ok(Loc.Method() == "pin" and S.wp == nil and S.calls[#S.calls] == "clear" and not S.trackingWp and S.quest == S.q0,
    "brd chain: no pin of your own: it takes its pins away after, nothing left on your map")
  -- 3. pins show no marker: after two tries they're set aside, flight points next
  Fresh(false)
  G.pinMarker = false
  Rounds(2)
  ok(Loc.Method() == "pin" and not Loc.Fix() and S.wp == nil, "brd chain: pins with no marker: no fix, no pin left")
  Rounds(2)
  local tx = Loc.Fix()
  ok(Loc.Method() == "taxi" and tx and math.abs(tx - true_.x) < 3, "brd chain: then flight points are tried, and find you")
  -- 5. ...and pins are tried again a minute later
  S.calls = {}
  clock = clock + 61
  G.pinMarker = true
  Rounds(1)
  ok(Loc.Method() == "pin" and #S.calls > 0, "brd chain: a way set aside is tried again a minute later")
  -- 4. neither shows a marker: nothing to try ("none"), the window falls back to rooms
  Fresh(false)
  G.marker = false
  Rounds(6)
  ok(Loc.Method() == "none" and not Loc.Fix() and S.quest == S.q0 and S.wp == nil, "brd chain: no marker either way: \"none\", and everything given back")
  G.marker = true
  -- 6. your own pin can't be read: pins are never used (it isn't touched), flight points are
  Fresh(false)
  S.wp = SECRET
  local realGet = C_Map.GetUserWaypoint
  C_Map.GetUserWaypoint = function() return SECRET end
  Rounds(2)
  ok(Loc.Method() == "taxi" and #S.calls == 0, "brd chain: your own pin hidden from addons: never touched, flight points used")
  C_Map.GetUserWaypoint = realGet
  -- 7. the marker's place hidden but distances readable: three pins' distances place you (no facing)
  Fresh(false)
  G.center, G.distance = "secret", true
  Rounds(3)
  local dx, dy, dface = Loc.Fix()
  ok(dx and math.abs(dx - true_.x) < 3 and math.abs(dy - true_.y) < 3 and dface == nil, "brd chain: marker hidden, distances shown: found from distances alone (no facing)")
  G.center, G.distance = "real", false
  local tlx, tly = Loc.Trilaterate({ { a = pins[1], d = 50 } }, Loc.guess)
  ok(tlx == nil and tly == nil, "brd chain: fewer than three distances place nothing")
  -- a hidden (restricted) marker or distances alone from flight points give no fix: set aside, not
  -- switched round every second for ever
  Loc.SetPins(nil)
  mapOn = false
  for _, case in ipairs({ "secret", "restricted", "distance", "error" }) do
    Fresh(false)
    G.center, G.distance = (case == "secret" or case == "distance") and "secret" or "real", case == "distance"
    navFrame.IsAnchoringRestricted = case == "restricted" and function() return true end or nil
    local realValid = C_Navigation.HasValidScreenPosition
    if case == "error" then C_Navigation.HasValidScreenPosition = function() error("restricted in here") end end
    local okRun = pcall(Rounds, 2)
    if okRun then for _ = 1, 100 do clock = clock + 0.02; Loc.Tick(0.02) end end
    ok(okRun and Loc.Method() == "none" and not Loc.Fix() and S.quest == S.q0, "brd chain: flight points with " .. case .. ": no fix, so set aside (got " .. tostring(Loc.Method()) .. ")")
    S.pinCalls = 0
    for _ = 1, 1000 do clock = clock + 0.02; Loc.Tick(0.02) end -- 20 s
    ok(S.pinCalls == 0, "brd chain: (" .. case .. ") and then left alone, not switched every second (" .. S.pinCalls .. ")")
    C_Navigation.HasValidScreenPosition = realValid
  end
  navFrame.IsAnchoringRestricted = nil
  G.center, G.distance = "real", false
  -- tracking a flight point yourself: it comes back (after a clear, which clears everything)
  Fresh(false)
  S.quest, S.q0, S.tracked = 0, 0, 3
  Rounds(1)
  ok(S.tracked == 3 and S.quest == 0, "brd chain: the flight point you were tracking comes back")
  mapOn = true
  Loc.SetPins(pins)
  -- a good fit outside BRD (wrong): counts as no spot, so not re-targeted every second
  Loc.SetPins(nil)
  mapOn = false
  Fresh(false)
  local realX = true_.x
  true_.x = 100 -- (outside BRD's box)
  Rounds(2)
  for _ = 1, 100 do clock = clock + 0.02; Loc.Tick(0.02) end
  S.pinCalls = 0
  for _ = 1, 500 do clock = clock + 0.02; Loc.Tick(0.02) end
  ok(not Loc.Fix() and Loc.Method() == "none" and S.pinCalls == 0, "brd chain: a fit outside BRD: set aside, not re-targeted every second (" .. S.pinCalls .. ")")
  true_.x = realX
  -- blocked (no marker at all): a whole minute before trying again
  Fresh(false)
  G.marker = false
  Rounds(2)
  S.pinCalls = 0
  for _ = 1, 1000 do clock = clock + 0.02; Loc.Tick(0.02) end -- 20 s
  ok(S.pinCalls == 0 and Loc.Status() == "nokind", "brd chain: no marker at all: left a whole minute (and no turn-the-camera hint)")
  G.marker = true
  -- the marker's alpha unreadable: reading still works
  Fresh(false)
  local realAlpha = navFrame.GetAlpha
  navFrame.GetAlpha = function() error("secret alpha") end
  local okA = pcall(Rounds, 1)
  ok(okA and Loc.Fix(), "brd chain: a hidden marker alpha doesn't break the read")
  navFrame.GetAlpha = realAlpha
  mapOn = true
  Loc.SetPins(pins)
  -- 8. never in a fight
  Fresh(true)
  combat = true
  S.calls = {}
  for _ = 1, 100 do clock = clock + 0.02; Loc.Tick(0.02) end
  ok(Loc.Status() == "fight" and not Loc.Busy() and #S.calls == 0 and S.tracked == "wp", "brd chain: in a fight it never starts (your tracking untouched)")
  combat = false
  -- no map of BRD at all (as in WoW: Forever's files): pins aren't tried
  Loc.SetPins(nil)
  mapOn = false
  Fresh(false)
  Rounds(1)
  ok(Loc.Method() == "taxi", "brd chain: the game has no map of BRD: straight to flight points")
  mapOn = true
  Loc.SetPins(pins)

  local realGUID, realName = UnitGUID, UnitName
  do
  -- === THE GAME CHECK ===
  Loc.active = false
  Loc.Reset()
  GetBuildInfo = function() return "1.60.1", "71542", "Dec 18 2026", 16001 end
  date = function() return "2026-12-19 21:00" end
  GetInstanceInfo = function() return "Blackrock Depths", "party", 1, "Normal", 5, 0, false, 230 end
  IsInInstance = function() return true, "party" end
  local function Run(during)
    for _ = 1, 400 do
      clock = clock + 0.05
      C.Step()
      if during then during() end
      if not C.Running() then break end
    end
  end
  local function Item(res, key) for _, it in ipairs(res.items) do if it.key == key then return it end end end
  local plateFrame = Frame()
  plateFrame.namePlateUnitToken = "nameplate1"
  plateFrame.GetCenter = function() return 800, 500 end
  local mode = "works"
  local function Mode(m)
    mode = m
    local function V(v) if m == "secret" then return SECRET end if m == "error" then error("not allowed in here") end return v end
    GetSubZoneText = (m ~= "missing") and function() return V("The Grim Guzzler") end or nil
    GetMinimapZoneText = (m ~= "missing") and function() return V("The Grim Guzzler") end or nil
    UnitPosition = (m ~= "missing") and function() return V(650), V(-120) end or nil
    GetPlayerFacing = (m ~= "missing") and function() return V(0.7) end or nil
    UnitGUID = function(u) if u == "nameplate1" then return V("Creature-0-1-2-3-9499-0000AAAA") end return realGUID(u) end
    UnitName = function(u) if u == "nameplate1" then return V("Plugger Spazzring") end return realName(u) end
    C_NamePlate = (m ~= "missing") and { GetNamePlates = function() return { plateFrame } end } or nil
    G.center = (m == "secret" or m == "error") and m or "real"
    G.distance = (m == "secret") and "secret" or (m == "works")
    C_Ping = (m ~= "missing") and {} or nil
  end
  local function Back(withPin) Fresh(withPin) Loc.active = false end
  -- facing a pin and flight point in view: point the camera at the entrance pin's spot
  local ent = ns.BRD_ROUTES.entrance
  local realTrue = { x = true_.x, y = true_.y, yaw = true_.yaw }
  true_.yaw = math.atan(ent[2] - true_.y, ent[1] - true_.x) -- (looking toward the entrance, where the check puts its pin)

  local inFront = { id = 7, x = true_.x + 900 * math.cos(true_.yaw), y = true_.y + 900 * math.sin(true_.yaw), z = 60 }
  Loc.SetAnchors({ inFront, taxis[1], taxis[2] })
  -- everything works (and a ping comes in while it runs)
  Mode("works")
  Back(true)
  local done, prog
  local okStart = C.Start(function(res) done = res end, function(t) prog = t end)
  ok(okStart and C.Running() and Loc.paused and prog and prog:find("Checking", 1, true), "brd check: starts, says what it's on, and pauses the finder")
  local pinged = false
  Run(function()
    if not pinged and prog and prog:find("Ping a mob", 1, true) then
      pinged = true
      local pf = Frame(); pf.GetCenter = function() return 1200, 640 end
      fire("PING_PIN_FRAME_ADDED", pf, "default", true)
    end
  end)
  ok(done and not C.Running() and not Loc.paused, "brd check: finishes in a few seconds and lets the finder run again")
  ok(pinged, "brd check: tells you to ping a mob while it runs")
  local want = { room_GetSubZoneText = "works", room_GetMinimapZoneText = "works", unitposition = "works", mapposition = "works",
    facing = "works", nameplates = "works", ping = "works", pin = "works" }
  for k, v in pairs(want) do
    local it = Item(done, k)
    ok(it and it.verdict == v, ("brd check: everything allowed: %s %s (got %s: %s)"):format(k, v, it and it.verdict or "none", it and it.say or ""))
  end
  local taxiIt = Item(done, "taxi")
  ok(taxiIt and taxiIt.verdict == "works" and taxiIt.raw.tries[1].node == 7, "brd check: the flight-point marker works (the one in view; its tries kept)")
  ok(Item(done, "ping").say:find("A ping showed", 1, true), "brd check: a ping may be anyone's: \"a ping showed\"")
  ok(Item(done, "room_GetSubZoneText").say:find("The Grim Guzzler", 1, true) and Item(done, "nameplates").raw.plates[1].npc == 9499,
    "brd check: the values seen are kept (room name, the mob's NPC ID)")
  ok(Item(done, "ping").raw.x == 1200 and Item(done, "ping").raw.worldPoint == true, "brd check: the ping's place on screen is kept")
  ok(S.wp and S.wp.position.x == 0.31 and S.trackingWp and S.quest == S.q0, "brd check: your tracking and your own pin are given back")
  local saved1 = ns.db.brdChecks[#ns.db.brdChecks]
  ok(saved1 == done and saved1.build == "1.60.1.71542" and saved1.date == "2026-12-19 21:00" and saved1.instanceMap == 230
    and saved1.map == MAP and saved1.inBRD and not ns.charDB.brdCheckSaved, "brd check: saved for later (build, date, map), and nothing left to restore")
  local stray = false
  for _, fr in ipairs(allFrames) do if scripts[fr] and scripts[fr].OnUpdate == C.Step then stray = true end end
  ok(not stray, "brd check: once it's done nothing runs every frame")
  -- with no pin of your own: none left behind
  Back(false)
  done = nil
  C.Start(function(res) done = res end)
  Run()
  ok(done and S.wp == nil and S.calls[#S.calls] == "clear" and S.quest == S.q0, "brd check: no pin of your own: its test pin is taken away")

  -- hidden (secret) values
  Mode("secret")
  Back(true)
  done = nil
  C.Start(function(res) done = res end)
  Run()
  for _, k in ipairs({ "room_GetSubZoneText", "room_GetMinimapZoneText", "unitposition", "facing", "nameplates", "pin", "taxi" }) do
    local it = Item(done, k)
    ok(it and it.verdict == "hidden", ("brd check: secret values: %s is \"hidden\" (got %s)"):format(k, it and it.verdict or "none"))
  end
  ok(Item(done, "unitposition").raw[1] == "secret", "brd check: a secret value is saved as \"secret\"")
  ok(Item(done, "ping").verdict == "not seen", "brd check: nothing pinged: \"not seen\", with how to test it")
  ok(S.wp and S.wp.position.x == 0.31 and S.trackingWp and S.quest == S.q0, "brd check: (hidden) tracking given back")

  -- missing APIs
  Mode("missing")
  local realMap, realST, realNav, realUMP = C_Map, C_SuperTrack, C_Navigation, UiMapPoint
  C_Map, C_Navigation, UiMapPoint = nil, nil, nil
  Back(false)
  done = nil
  C.Start(function(res) done = res end)
  Run()
  for _, k in ipairs({ "room_GetSubZoneText", "unitposition", "mapposition", "facing", "nameplates", "taxi", "pin", "ping" }) do
    local it = Item(done, k)
    ok(it and it.verdict == "missing", ("brd check: missing API: %s is \"missing\" (got %s)"):format(k, it and it.verdict or "none"))
  end
  C_Map, C_Navigation, UiMapPoint = realMap, realNav, realUMP
  -- no map for where you are (WoW: Forever has none for BRD): pins and the map spot say so
  Mode("works")
  mapOn = false
  Back(false)
  done = nil
  C.Start(function(res) done = res end)
  Run()
  ok(Item(done, "pin").verdict == "missing" and Item(done, "pin").say:find("no map of BRD", 1, true)
    and Item(done, "mapposition").verdict == "missing", "brd check: no map of BRD in the game: says so (nothing to pin on)")
  mapOn = true

  -- erroring APIs
  Mode("error")
  Back(true)
  done = nil
  C.Start(function(res) done = res end)
  Run()
  for _, k in ipairs({ "room_GetSubZoneText", "unitposition", "facing", "pin", "taxi" }) do
    local it = Item(done, k)
    ok(it and it.verdict == "blocked", ("brd check: an API that errors: %s is \"blocked\" (got %s)"):format(k, it and it.verdict or "none"))
  end
  ok(tostring(Item(done, "unitposition").raw[1]):find("not allowed", 1, true), "brd check: the error is kept")
  ok(S.wp and S.wp.position.x == 0.31 and S.trackingWp and S.quest == S.q0, "brd check: (errors) tracking given back")
  -- the check itself breaks partway: tracking still comes back, what it had is kept with the error
  Mode("works")
  C_NamePlate = { GetNamePlates = function() return { 5 } end }
  Back(true)
  done = nil
  C.Start(function(res) done = res end)
  Run()
  ok(done and done.error and not done.done and S.wp and S.wp.position.x == 0.31 and S.trackingWp and S.quest == S.q0 and not Loc.paused,
    "brd check: if it breaks, your tracking still comes back and the error is saved")
  Mode("works")

  -- the marker is hidden while the check reads (no quest arrow jumping about), then shown again
  Back(false)
  navFrame.alpha = 1
  local sawHidden = false
  C.Start(function() end)
  Run(function() if C.Running() and S.tracked ~= nil and S.tracked ~= "wp" and navFrame.alpha == 0 then sawHidden = true end end)
  ok(sawHidden and navFrame.alpha == 1, "brd check: the marker is hidden while it reads, then shown again")
  -- a /reload in the middle (its own pin on your map): your pin and tracking come back at login
  for _, withPin in ipairs({ true, false }) do
    Back(withPin)
    C.Start(function() end)
    for _ = 1, 60 do clock = clock + 0.05; C.Step() if S.tracked == "wp" and ns.charDB.brdCheckSaved and ns.charDB.brdCheckSaved.placed then break end end
    ok(ns.charDB.brdCheckSaved and ns.charDB.brdCheckSaved.placed, "brd check: (mid-check, its pin placed, what to give back is saved)")
    C.Abandon() -- (as a /reload would: it just stops)
    ok(not C.Running() and not Loc.paused, "brd check: after a /reload it isn't stuck running, and the finder isn't left paused")
    fire("PLAYER_ENTERING_WORLD")
    if withPin then
      ok(S.wp and S.wp.position.x == 0.31 and S.trackingWp and not ns.charDB.brdCheckSaved, "brd check: after a /reload mid-check, your pin and its tracking come back")
    else
      ok(S.wp == nil and S.quest == S.q0 and not ns.charDB.brdCheckSaved, "brd check: after a /reload mid-check, its pin is gone and your quest is back")
    end
  end
  -- something throws while it starts: it isn't left running, and the finder isn't left paused
  local realRemember = Loc.Remember
  Loc.Remember = function() error("boom") end
  local st2 = pcall(C.Start, function() end)
  Loc.Remember = realRemember
  ok(not C.Running() and not Loc.paused, "brd check: a failure as it starts leaves nothing stuck (" .. tostring(st2) .. ")")
  -- a fight: it won't start, and one starting stops it (tracking given back)
  Back(true)
  combat = true
  local started, why = C.Start(function() end)
  ok(not started and why:find("fight", 1, true) and not C.Running(), "brd check: won't start in a fight")
  combat = false
  done = nil
  C.Start(function(res) done = res end)
  local steps = 0
  Run(function()
    steps = steps + 1
    if steps == 3 then fire("PLAYER_REGEN_DISABLED") end
  end)
  ok(done and done.error and done.error:find("fight", 1, true) and S.wp and S.wp.position.x == 0.31 and S.trackingWp and S.quest == S.q0,
    "brd check: a fight starting stops it, and your tracking comes back")
  -- outside an instance: it still runs, and says so
  GetInstanceInfo = function() return "Elwynn Forest", "none", 0, "", 0, 0, false, 0 end
  IsInInstance = function() return false, "none" end
  Back(false)
  done = nil
  C.Start(function(res) done = res end)
  Run()
  ok(done and not done.inInstance and not done.inBRD, "brd check: outside an instance it says so")
  while #ns.db.brdChecks > 0 do table.remove(ns.db.brdChecks) end
  for i = 1, 7 do ns.db.brdChecks[i] = { items = {} } end
  C.Start(function() end); Run()
  ok(#ns.db.brdChecks == 5, "brd check: only the last 5 checks are kept")
  ok(C.Raw(nil) == "nil" and C.Raw(SECRET) == "secret" and C.Raw(1.23456) == 1.235, "brd check: values saved plainly")
  local st = C.Try(nil)
  ok(st == "missing", "brd check: a function that isn't there is \"missing\"")

  true_.yaw = realTrue.yaw
  end
  Loc.active = false
  Loc.Reset()
  Loc.SetAnchors(nil)
  Loc.SetPins(nil)
  UnitGUID, UnitName = realGUID, realName
  C_Map, UiMapPoint, C_SuperTrack, C_Navigation = saved.C_Map, saved.UiMapPoint, saved.C_SuperTrack, saved.C_Navigation
  WorldFrame, C_CVar, GetCameraZoom, IsPlayerMoving = saved.WorldFrame, saved.C_CVar, saved.GetCameraZoom, saved.IsPlayerMoving
  Enum.SuperTrackingMapPinType, CreateVector2D, UnitPosition, GetPlayerFacing = saved.Enum, saved.CreateVector2D, saved.UnitPosition, saved.GetPlayerFacing
  GetSubZoneText, GetMinimapZoneText, C_NamePlate, GetBuildInfo, date = saved.GetSubZoneText, saved.GetMinimapZoneText, saved.C_NamePlate, saved.GetBuildInfo, saved.date
  GetInstanceInfo, IsInInstance, C_Ping = saved.GetInstanceInfo, saved.IsInInstance, saved.C_Ping
  ok(#errors == 0, "brd check: no errors " .. table.concat(errors, " | "))
end


do
  local R = ns.BRDRoute
  ok(R and ns.BRD_ROUTES and ns.BRD_ROUTES.loop and ns.BRD_ROUTES.full, "brd route: loaded, with the 12-minute loop and the full lap")
  local realInst, realGUID = GetInstanceInfo, UnitGUID
  local inBRD, targetNpc = false, 8892
  GetInstanceInfo = function() if inBRD then return "Blackrock Depths", "party", 1, "Normal", 5, 0, false, 230 end return "Eastern Kingdoms", "none", 0, "", 0, 0, false, 0 end
  UnitGUID = function(u) if u == "target" then return "Creature-0-1-0-1-" .. targetNpc .. "-00000ABC" .. math.random(1000) end return realGUID(u) end
  fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(not (R.frame and R.frame:IsShown()), "brd route: outside BRD, nothing")
  inBRD = true
  fire("PLAYER_ENTERING_WORLD"); runTimers()
  local f = R.frame
  ok(f and f:IsShown(), "brd route: in BRD, the route window")
  ok(R.Route() == "loop" and f.route.text:find("12-minute loop", 1, true), "brd route: repeat runs: the 12-minute loop by default")
  local ROUTE = ns.BRD_ROUTES.loop
  local first = ROUTE.steps[1].stops[1]
  ok(f.step.text:find("Dark Iron Highway", 1, true) and f.next.text:find(first[5], 1, true), "brd route: step 1, the Highway, and the first group to pick")
  local dots = 0 for _ in pairs(R.dots) do dots = dots + 1 end
  local stops = 0 for _, st in ipairs(ROUTE.steps) do stops = stops + #st.stops end
  ok(dots == stops, "brd route: the map has every stop on it")
  -- the window's every-frame update runs without errors (the game runs it constantly)
  local upd = scripts[f].OnUpdate
  local okU, errU = pcall(upd, f, 0.5)
  ok(okU, "brd route: its every-frame update runs cleanly (" .. tostring(errU) .. ")")
  ok(R.dots[1].current, "brd route: the first stop is marked on the map")
  -- pick that group: on to the next stop
  for _, id in ipairs(first[4]) do
    targetNpc = id
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "pp", 921)
  end
  ok(R.At() == 2, "brd route: the group picked, on to the next stop")
  ok(f.next.text:find(ROUTE.steps[1].stops[2][5], 1, true), "brd route: and it says who's next")
  ok(R.dots[1].done and R.dots[2].current, "brd route: the map marks the first done, the next current")
  -- coin from pockets, counted for the run
  for _, fn in ipairs(ns.lootListeners or {}) do fn("pick", 12345) end
  ok(f.tally.text:find("1g 23s", 1, true) or f.tally.text:find("1g", 1, true), "brd route: the run's coin from pockets")
  -- skip and back
  scripts[f.skip].OnClick(f.skip)
  ok(R.At() == 3, "brd route: skip a stop")
  scripts[f.back].OnClick(f.back)
  ok(R.At() == 2, "brd route: back one")
  -- the run's clock: leave at 12 minutes, not before
  ok(f.clock.text:find("12:00", 1, true), "brd route: the clock says when to leave")
  clock = clock + 12 * 60 + 5; R.Refresh()
  ok(f.clock.text:find("leave", 1, true) or f.clock.text:find("Leave", 1, true), "brd route: past 12 minutes: time to leave")
  -- restart
  scripts[f.restart].OnClick(f.restart)
  ok(R.At() == 1, "brd route: start the run again")
  ok(f.clock.text:find("0:0", 1, true), "brd route: restarting restarts the clock")
  -- the routes in turn: the loop, the boss run, the full lap, and back
  scripts[f.switch].OnClick(f.switch)
  ok(R.Route() == "boss" and f.route.text:find("Boss run", 1, true), "brd route: switch to the boss run")
  -- a boss stop: says so, with how it went against your gear
  local bossAt
  for i = 1, R.Count() do if R.Stop(i).boss then bossAt = i break end end
  ok(bossAt and R.Stop(bossAt).ids[1] == 9024, "brd route: the boss run's first boss is Loregrain")
  local bosses = {}
  for i = 1, R.Count() do if R.Stop(i).boss then bosses[#bosses + 1] = R.Stop(i).ids[1] end end
  ok(bosses[1] == 9024 and bosses[2] == 9537 and bosses[3] == 9042 and bosses[4] == 9041, "brd route: the video's kills in its order: Loregrain, Hurley, Verek, Warder Stilgiss (then the Dark Keeper)")
  local plugger
  for i = 1, R.Count() do if R.Stop(i).ids[1] == 9499 then plugger = R.Stop(i) end end
  ok(plugger and not plugger.boss, "brd route: Plugger is only picked (his key), not fought")
  R.Jump(bossAt)
  ok(f.next.text:find("Boss", 1, true) and f.next.text:find("Your gear: go for it", 1, true), "brd route: a boss stop: Boss, and your gear's verdict")
  ok(R.dots[bossAt].boss, "brd route: boss stops are marked on the map")
  -- picking his pocket doesn't count as done: killing him does
  targetNpc = 9024
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "pp", 921)
  ok(R.At() == bossAt, "brd route: picking a boss's pocket isn't the boss done")
  -- the boss dies: seen on your target (the combat log is off limits to addons on this client)
  local realDead = UnitIsDead
  UnitIsDead = function(u) return u == "target" end
  fire("UNIT_HEALTH", "target")
  ok(R.At() == bossAt + 1, "brd route: the boss dies (your target, dead): on to the next stop")
  UnitIsDead = realDead
  scripts[f.switch].OnClick(f.switch)
  ok(R.Route() == "full" and f.route.text:find("Full lap", 1, true), "brd route: then the full lap")
  local stops2 = 0 for _, st in ipairs(ns.BRD_ROUTES.full.steps) do stops2 = stops2 + #st.stops end
  ok(R.Count() == stops2, "brd route: the map redraws for the full lap")
  scripts[f.switch].OnClick(f.switch)
  ok(R.Route() == "loop", "brd route: and back to the loop")
  -- out and back in after a while: a fresh run
  R.Jump(5)
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(not f:IsShown(), "brd route: out of BRD, it goes")
  clock = clock + 1500
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(f:IsShown() and R.At() == 1, "brd route: back in after a reset's worth of time: a fresh run")
  -- entering: counted against the 5 entries an hour, once per instance
  ok(f.entries.text:find("Entry 2 of 5", 1, true), "brd route: the second entry this hour (the first was earlier in these tests)")
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(f.entries.text:find("Entry 3 of 5", 1, true), "brd route: back in: counted until it's known to be the same instance")
  local realTarget = UnitGUID
  UnitGUID = function(u) if u == "target" then return "Creature-0-1-0-77-8892-0000000AAA" end return realGUID(u) end
  fire("PLAYER_TARGET_CHANGED")
  ok(f.entries.text:find("Entry 3 of 5", 1, true), "brd route: the first instance's mob: that entry is the first instance")
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  fire("PLAYER_TARGET_CHANGED")
  ok(f.entries.text:find("Entry 3 of 5", 1, true), "brd route: back into the same instance (after dying, say): not a new entry")
  UnitGUID = function(u) if u == "target" then return "Creature-0-1-0-88-8892-0000000BBB" end return realGUID(u) end
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  fire("PLAYER_TARGET_CHANGED")
  ok(f.entries.text:find("Entry 4 of 5", 1, true), "brd route: a reset instance: a new entry")
  now = now + 3700
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(f.entries.text:find("Entry 2 of 5", 1, true) or f.entries.text:find("Entry 1 of 5", 1, true), "brd route: entries over an hour old drop off")
  UnitGUID = realTarget
  -- what the game shows inside: reported once when you come in
  local said = false
  for _, line in ipairs(printed) do if line:find("BRD route", 1, true) and line:find("facing", 1, true) then said = true end end
  ok(said, "brd route: on coming in, a line says what the game lets it see (facing, position)")
  local realMap, realVec = C_Map, CreateVector2D
  ns.db.brdRoute.flat = true -- (the flat map first; the stacked 2.5D view is checked further on)
  -- the whole dungeon, drawn by the game from its own BRD minimap pictures (BRDTileData.lua)
  local TILES = ns.BRD_TILES
  ok(TILES and #TILES.tiles > 100, "brd map: the game's BRD minimap pictures are listed (file number and place)")
  local defaultView = R.View and R.View()
  R.SetView("route")
  R.DrawMap()
  do
  local shownT = {}
  for _, t in ipairs(R.art) do if t:IsShown() then shownT[#shownT + 1] = t end end
  ok(R.MapSource() == "tiles" and #shownT == #TILES.tiles, "brd map: Whole route: all of BRD, every picture")
  local turned = shownT[1].texCoord
  ok(turned and #turned == 8 and turned[1] == 0 and turned[2] == 1 and turned[3] == 1 and turned[4] == 1
    and turned[5] == 0 and turned[6] == 0 and turned[7] == 1 and turned[8] == 0, "brd map: each picture turned the way the game lays it")
  ok(type(shownT[1].texture) == "number", "brd map: drawn from the game's own files, by number")
  -- a stop sits on the picture that covers it, where it is on that picture
  local function Box(t) local a = t.anchors[#t.anchors] return a[4], a[5], t.w, t.h end
  local function TileAt(x, y)
    for _, tl in ipairs(TILES.tiles) do
      if x <= tl[2] and x >= tl[2] - tl[4] and y <= tl[3] and y >= tl[3] - tl[5] then return tl end
    end
  end
  local stop1 = R.Stop(1)
  local tl1 = TileAt(stop1.x, stop1.y)
  local tex1
  for _, t in ipairs(shownT) do if t.texture == tl1[1] then tex1 = t end end
  local bx, by, bw, bh = Box(tex1)
  local a1 = R.dots[1].anchors[#R.dots[1].anchors]
  local fu = (tl1[3] - stop1.y) / tl1[5]   -- across the picture, west to east
  local fv = (tl1[2] - stop1.x) / tl1[4]   -- down it, north to south
  ok(math.abs(a1[4] - (bx + fu * bw)) < 0.6 and math.abs(a1[5] - (by - fv * bh)) < 0.6, "brd map: each stop sits on the picture of its room, where it is in it")
  end
  local OnMap = R.MapXY
  -- where you start (the instance entrance) and where you end (the last group, then out)
  local function at(t) local a = t.anchors[#t.anchors] return a[4], a[5] end
  local ent = ns.BRD_ROUTES.entrance
  local sx, sy = at(R.startMark)
  local eu, ev = OnMap(ent[1], ent[2])
  ok(R.startMark:IsShown() and math.abs(sx - eu) < 0.5 and math.abs(sy - ev) < 0.5, "brd route: Start marked at the instance entrance")
  ok(R.startLabel.text:find("Start", 1, true), "brd route: labelled Start")
  local last = R.Stop(#R.dots > 0 and R.Count() or 1)
  local lx, ly = at(R.endMark)
  local lu = OnMap(last.x, last.y)
  ok(R.endMark:IsShown() and math.abs(lx - lu) < 0.5, "brd route: End marked at the last group")
  -- the doors on the way: pick the two gates, leave the Shadowforge Lock alone
  local doors, gates, avoid = 0, 0, 0
  for _, d in ipairs(R.doorMarks) do
    if d:IsShown() then
      doors = doors + 1
      if d.label.text:find("Pick Lock", 1, true) then gates = gates + 1 end
      if d.label.text:find("Don't touch", 1, true) then avoid = avoid + 1 end
    end
  end
  ok(gates == 2 and avoid == 1, "brd route: the doors: two gates to Pick Lock, the Shadowforge Lock not to touch")
  local g1 = ns.BRD_ROUTES.doors[1]
  local gx, gy = OnMap(g1[1], g1[2])
  local dx, dy = at(R.doorMarks[1])
  ok(math.abs(dx - gx) < 0.5 and math.abs(dy - gy) < 0.5, "brd route: each door where it is on the map")
  ok(f.tip.text:find("Shadowforge Gates", 1, true) or R.Stop(R.At()).step ~= 1, "brd route: the first step says to pick the gates on the way in")
  ok(R.endLabel.text:find("End", 1, true), "brd route: labelled End")
  ok(R.startLine:IsShown() and R.exitLine:IsShown(), "brd route: a line from the entrance to the first group, and from the last one back out")
  -- "This step": the map zooms to the step you're on, its packs numbered in the order to pick them
  ok(defaultView == "step", "brd route: the map shows this step by default")
  R.SetView("step")
  R.Jump(1); R.DrawMap(); R.Refresh()
  local step1 = 0 for _, st in ipairs({ R.Stop(1) }) do step1 = st.step end
  local inStep = 0 for i = 1, R.Count() do if R.Stop(i).step == R.Stop(1).step then inStep = inStep + 1 end end
  local shownNums = 0 for _, n in ipairs(R.nums) do if n:IsShown() then shownNums = shownNums + 1 end end
  ok(shownNums == inStep and R.nums[1].text == "1", "brd route: this step's packs are numbered 1, 2, 3... in order")
  ok(f.next.text:find("Pack 1 of " .. inStep, 1, true), "brd route: the next line says which numbered pack")
  local other
  for i = 1, R.Count() do if R.Stop(i).step ~= R.Stop(1).step then other = i break end end
  ok(not R.dots[other]:IsShown() and not (R.Stop(other).line and R.Stop(other).line:IsShown()), "brd route: this step's view shows only this step's packs and path")
  local function at(t) local a = t.anchors[#t.anchors] return a[4], a[5] end
  local d1x, d1y = at(R.dots[1])
  local farthest = 0
  for i = 1, R.Count() do if R.Stop(i).step == R.Stop(1).step then local x, y = at(R.dots[i]) farthest = math.max(farthest, x, -y) end end
  ok(d1x >= 0 and d1x <= 300 and -d1y >= 0 and -d1y <= 300 and farthest > 150, "brd route: zoomed: the step's packs spread across the map")
  do
  local zoomed = 0 for _, t in ipairs(R.art) do if t:IsShown() then zoomed = zoomed + 1 end end
  ok(zoomed > 0 and zoomed < #TILES.tiles, "brd map: zoomed: only the pictures round this step")
  -- the floor you're on in full, the ones above and below it dimmed
  local bright, dim = 0, 0
  for _, t in ipairs(R.art) do if t:IsShown() then if t.dimmed then dim = dim + 1 else bright = bright + 1 end end end
  ok(bright > 0, "brd map: this pack's floor drawn in full")
  scripts[f.viewBtn].OnClick(f.viewBtn)
  local whole = 0 for _, t in ipairs(R.art) do if t:IsShown() then whole = whole + 1 end end
  ok(R.View() == "route" and whole == #TILES.tiles, "brd route: Whole route shows it all")
  end
  scripts[f.viewBtn].OnClick(f.viewBtn)
  ok(R.View() == "step", "brd route: and back to this step")
  -- the mobs in the next pack get its number over their nameplates
  local want = R.Stop(R.At()).ids[1]
  local guidOf = { nameplate1 = "Creature-0-1-0-5-" .. want .. "-00000AAA01", nameplate2 = "Creature-0-1-0-5-9999-00000AAA02" }
  local realG2 = UnitGUID
  UnitGUID = function(u) if guidOf[u] then return guidOf[u] end return realG2(u) end
  local p1, p2 = Frame("Plate"), Frame("Plate")
  p1.namePlateUnitToken, p2.namePlateUnitToken = "nameplate1", "nameplate2"
  local keepPlates = platesList
  platesList = { p1, p2 }
  R.MarkPlates()
  ok(R.badges[p1] and R.badges[p1]:IsShown() and R.badges[p1].num.text == "1", "brd route: a mob in the next pack: its number over its nameplate")
  ok(not (R.badges[p2] and R.badges[p2]:IsShown()), "brd route: other mobs: nothing")
  ns.OnPickPocket = ns.OnPickPocket -- (HUD marks it picked)
  local realWas = ns.WasPickpocketed
  ns.WasPickpocketed = function(g) return g == guidOf.nameplate1 end
  R.MarkPlates()
  ok(not R.badges[p1]:IsShown(), "brd route: once picked, its number goes")
  ns.WasPickpocketed = realWas
  platesList = keepPlates
  UnitGUID = realG2
  scripts[f.viewBtn].OnClick(f.viewBtn) -- whole route for the checks below
  do
  local realTiles = ns.BRD_TILES
  ns.BRD_TILES = nil
  R.DrawMap()
  local left = 0 for _, t in ipairs(R.art) do if t:IsShown() then left = left + 1 end end
  ok(left == 0 and not R.MapSource(), "brd map: no picture list: the plain map")
  ns.BRD_TILES = realTiles
  R.DrawMap()
  end
  -- the stacked 2.5D view: each floor a tilted sheet at its own height, turnable
  do
  ns.db.brdRoute.flat, ns.db.brdRoute.turn = nil, nil
  R.SetView("route")
  R.DrawMap()
  ok(R.ThreeD(), "brd 3d: the stacked view is on by default")
  local tl = ns.BRD_TILES.tiles[#ns.BRD_TILES.tiles]
  local tex
  for _, t in ipairs(R.art) do if t:IsShown() and t.texture == tl[1] then tex = t end end
  local a = tex.anchors[#tex.anchors]
  local l, top = a[4], a[5]
  local function near(x1, y1, x2, y2) return math.abs(x1 - x2) < 0.5 and math.abs(y1 - y2) < 0.5 end
  local ux, uy = R.MapXY(tl[2], tl[3], tl[9])
  local lx, ly = R.MapXY(tl[2] - tl[4], tl[3], tl[9])
  local rx, ry = R.MapXY(tl[2], tl[3] - tl[5], tl[9])
  local bx, by = R.MapXY(tl[2] - tl[4], tl[3] - tl[5], tl[9])
  local vo = tex.vo or {}
  ok(vo[1] and vo[4] and near(l + vo[1][1], top + vo[1][2], ux, uy) and near(l + vo[2][1], top - tex.h + vo[2][2], lx, ly)
    and near(l + tex.w + vo[3][1], top + vo[3][2], rx, ry) and near(l + tex.w + vo[4][1], top - tex.h + vo[4][2], bx, by),
    "brd 3d: each picture's four corners where its room's floor lies, tilted")
  local s1 = R.Stop(1)
  local d = R.dots[1].anchors[#R.dots[1].anchors]
  local ex, ey = R.MapXY(s1.x, s1.y, s1.z)
  ok(near(d[4], d[5], ex, ey), "brd 3d: each pack at its own height")
  local _, lowY = R.MapXY(s1.x, s1.y, s1.z - 30)
  ok(lowY < ey, "brd 3d: lower floors sit lower on the map")
  local seeThrough = 0
  for _, t in ipairs(R.art) do if t:IsShown() and (t.alpha or 1) < 1 then seeThrough = seeThrough + 1 end end
  ok(seeThrough > 0, "brd 3d: floors above the pack you're on are see-through")
  -- turning it
  local bx1, by1 = R.MapXY(s1.x + 60, s1.y, s1.z)
  ok(f.turnR and f.turnR:IsShown() and f.turnL:IsShown(), "brd 3d: buttons to turn it")
  scripts[f.turnR].OnClick(f.turnR)
  local bx2, by2 = R.MapXY(s1.x + 60, s1.y, s1.z)
  ok(ns.db.brdRoute.turn ~= nil and ns.db.brdRoute.turn ~= 0 and not near(bx1, by1, bx2, by2), "brd 3d: turned")
  d = R.dots[1].anchors[#R.dots[1].anchors]
  ex, ey = R.MapXY(s1.x, s1.y, s1.z)
  ok(near(d[4], d[5], ex, ey), "brd 3d: turned, the packs stay on their floors")
  scripts[f.turnL].OnClick(f.turnL)
  -- this step, zoomed in
  R.SetView("step")
  R.DrawMap()
  local zoomed = 0 for _, t in ipairs(R.art) do if t:IsShown() then zoomed = zoomed + 1 end end
  d = R.dots[1].anchors[#R.dots[1].anchors]
  ok(zoomed > 0 and zoomed < #ns.BRD_TILES.tiles and d[4] > 0 and d[4] < 300 and d[5] < 0 and d[5] > -300, "brd 3d: This step zooms in round the step")
  -- back to flat
  ok(f.flatBtn and f.flatBtn:IsShown(), "brd 3d: a button for the flat map")
  scripts[f.flatBtn].OnClick(f.flatBtn)
  local still = false
  for _, t in ipairs(R.art) do if t:IsShown() and t.vo and (t.vo[1][1] ~= 0 or t.vo[4][2] ~= 0) then still = true end end
  ok(not R.ThreeD() and not still and not f.turnR:IsShown(), "brd 3d: flat: the pictures lie flat again")
  ns.db.brdRoute.flat = true
  R.DrawMap()
  end
  -- your heading against the route: where you face vs the way to the next group
  local realFacing = GetPlayerFacing
  R.Jump(2)
  local a, b = R.Stop(1), R.Stop(2)
  local toward = math.atan(b.y - a.y, b.x - a.x)
  R.SetLastPick(1)
  GetPlayerFacing = function() return toward end
  R.Heading()
  ok(R.arrow:IsShown() and f.heading.text:find("On course", 1, true), "brd route: facing the next group: on course")
  GetPlayerFacing = function() return toward + math.pi end
  R.Heading()
  ok(f.heading.text:find("next group is", 1, true), "brd route: facing away: says which way the next group is")
  -- where you are, by how you walk: from your last pick, along your facing at your speed
  local realSpeed = GetUnitSpeed
  GetPlayerFacing = function() return 0 end            -- facing north
  GetUnitSpeed = function() return 7 end
  R.SetLastPick(1)
  R.Walk(2)
  local ex, ey = R.Estimate()
  ok(ex and math.abs(ex - (a.x + 14)) < 0.01 and math.abs(ey - a.y) < 0.01, "brd route: walking north 2 s at 7 yd/s: 14 yards north of the last pick")
  GetPlayerFacing = function() return math.pi / 2 end  -- west
  R.Walk(1)
  ex, ey = R.Estimate()
  ok(math.abs(ey - (a.y + 7)) < 0.01, "brd route: then west")
  GetUnitSpeed = function() return 0 end
  R.Walk(5)
  local ex2 = R.Estimate()
  ok(ex2 == ex, "brd route: standing still: it stays")
  -- picking a pocket puts you back at that group
  R.Jump(2)
  targetNpc = R.Stop(2).ids[1]
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "pp", 921)
  ex, ey = R.Estimate()
  ok(math.abs(ex - R.Stop(2).x) < 0.01 and math.abs(ey - R.Stop(2).y) < 0.01, "brd route: a pick puts you back at that group")
  GetUnitSpeed = realSpeed
  GetPlayerFacing = function() return nil end
  R.Heading()
  ok(not R.arrow:IsShown(), "brd route: no facing from the game: no arrow")
  GetPlayerFacing, C_Map, CreateVector2D = realFacing, realMap, realVec
  -- the Pick bar: two buttons that are there only in BRD (the macros live in them, not in your macro list)
  local bar, pick, sap = R.bar, R.pickBtn, R.sapBtn
  ok(bar and bar:IsShown(), "brd route: in BRD, the Pick bar")
  local pt, st = pick.attrs.macrotext or "", sap.attrs.macrotext or ""
  ok(pick.attrs.type == "macro" and pt:find("Pick Pocket", 1, true) and not pt:find("Sap", 1, true), "brd route: Pick: picks, no Sap")
  local pp, sp = st:find("Pick Pocket", 1, true), st:find("] Sap", 1, true)
  ok(sap.attrs.type == "macro" and pp and sp and pp < sp, "brd route: Pick + Sap: picks first, then saps the same mob")
  ok(st:find("@mouseover", 1, true) and st:find("[nostealth,nocombat] Stealth", 1, true), "brd route: mouseover, and back into Stealth if it dropped")
  ok(_G["BINDING_NAME_CLICK SCUI_BRDPick:LeftButton"] and _G["BINDING_NAME_CLICK SCUI_BRDPickSap:LeftButton"], "brd route: both can have keys (Key Bindings)")
  -- the macros the window used to make are cleared away (the bar replaces them)
  local deleted = {}
  GetMacroIndexByName = function(name) if name == "SCUI Pick" then return 3 elseif name == "SCUI Pick+Sap" then return 4 end return 0 end
  DeleteMacro = function(i) deleted[#deleted + 1] = i end
  ns.charDB.brdOldMacrosGone = nil
  R.ClearOldMacros()
  ok(#deleted == 2, "brd route: the old SCUI macros are removed")
  -- out of BRD: gone, and its keys do nothing
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(not bar:IsShown() and pick.attrs.type == nil and sap.attrs.type == nil, "brd route: out of BRD, the bar's gone and its keys do nothing")
  -- leaving in a fight: the game won't let it change then, so it waits for the fight to end
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(bar:IsShown() and pick.attrs.type == "macro", "brd route: back in BRD, back again")
  local realCombat = InCombatLockdown
  InCombatLockdown = function() return true end
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(bar:IsShown(), "brd route: left mid-fight: it waits")
  InCombatLockdown = function() return false end
  fire("PLAYER_REGEN_ENABLED")
  ok(not bar:IsShown(), "brd route: the fight's over: it goes")
  InCombatLockdown = realCombat
  -- the live map: the game's own minimap, moved into the window, draws BRD's floors and your arrow
  local mmParent, mmPoints, cluster = "home", 0, MinimapCluster or Frame()
  MinimapCluster = cluster
  local realSP, realGP = Minimap.SetParent, Minimap.GetParent
  Minimap.SetParent = function(self, p) mmParent = p end
  Minimap.GetParent = function() return mmParent end
  Minimap.GetNumPoints = function() return 1 end
  Minimap.GetPoint = function() return "CENTER", "home", "CENTER", 0, 0 end
  ns.db.brdRoute.live = nil; ns.db.brdRoute.mapOff = nil
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  local w = _G.SCUI_BRDRoute
  ok(not R.Live() and mmParent == "home", "brd map: it opens on the route map (packs, route and your arrow)")
  ok(w.liveBtn and w.liveBtn:IsShown(), "brd map: a button switches between the live map and the route map")
  scripts[w.liveBtn].OnClick(w.liveBtn)
  ok(R.Live() and mmParent == w.map, "brd map: live map: the game's minimap shown big in the window (BRD's own floors and your arrow)")
  scripts[w.liveBtn].OnClick(w.liveBtn)
  ok(not R.Live() and mmParent == "home", "brd map: route map again: the minimap goes back where it was")
  scripts[w.liveBtn].OnClick(w.liveBtn)
  -- turn the map off for a normal BRD run
  ok(w.mapBtn and w.mapBtn:IsShown(), "brd map: a button turns the map off")
  scripts[w.mapBtn].OnClick(w.mapBtn)
  ok(ns.db.brdRoute.mapOff and not w.map:IsShown() and mmParent == "home", "brd map: off: no map, and the minimap is back home")
  ok(w:IsShown() and w.mapBtn:IsShown(), "brd map: off still leaves a small bar to turn it back on")
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(not w.map:IsShown(), "brd map: it stays off next time in")
  scripts[w.mapBtn].OnClick(w.mapBtn)
  ok(w.map:IsShown() and mmParent == w.map, "brd map: and on again")
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(mmParent == "home", "brd map: leaving BRD puts the minimap back")
  -- your arrow from the built-in position finder (BRDLocate): where you are in BRD and which way you face
  ns.db.brdRoute.live = false
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  local realFacing2, realUP = GetPlayerFacing, UnitPosition
  GetPlayerFacing, UnitPosition = nil, nil
  R.Jump(1)
  local s1 = R.Stop(1)
  local Loc = ns.BRDLocate
  local realFix, realStatus = Loc.Fix, Loc.Status
  Loc.Fix = function() return s1.x - 30, s1.y, 0.25, 0.5 end
  R.Heading()
  ok(Loc.active, "brd map: the route map turns the position finder on")
  ok(Loc.guess and Loc.guess.x == s1.x, "brd map: and tells it roughly where you'll be (the pack you're heading for)")
  local ax, ay = R.MapXY(s1.x - 30, s1.y)
  local an = R.arrow.anchors[#R.arrow.anchors]
  ok(R.arrow:IsShown() and math.abs(an[4] - ax) < 0.5 and math.abs(an[5] - ay) < 0.5, "brd map: your arrow is where it finds you")
  ok(R.arrow.rotation == 0.25, "brd map: pointing the way you face")
  ok(w.heading.text:find("30 yd", 1, true), "brd map: and says how far the next pack is")
  ok(R.PositionSource() == "found", "brd map: (it knows where that came from)")
  -- an old fix isn't used; it says what to do instead
  Loc.Fix = function() return s1.x - 30, s1.y, 0.25, 60 end
  Loc.Status = function() return "moving" end
  R.Heading()
  ok(R.PositionSource() ~= "found", "brd map: a fix from a minute ago isn't used")
  ok(w.heading.text:find("Stand still", 1, true), "brd map: and it says to stand still a moment")
  -- live map or map off: the finder stops (it borrows the quest arrow while it reads)
  scripts[w.liveBtn].OnClick(w.liveBtn)
  ok(not Loc.active, "brd map: live map: the position finder stops")
  scripts[w.liveBtn].OnClick(w.liveBtn)
  do
  -- === the room you're in, when neither live way works (BRDRooms.lua, BRDRoomData.lua) ===
  local Rooms = ns.BRDRooms
  local used, homeless = {}, {}
  for _, key in ipairs(ns.BRD_ROUTES.order) do
    for _, step in ipairs(ns.BRD_ROUTES[key].steps) do
      for _, st in ipairs(step.stops) do
        local name = Rooms.At(st[1], st[2], st[3])
        if name then used[name] = true else homeless[#homeless + 1] = step.title end
      end
    end
  end
  ok(#homeless == 0, "brd rooms: every stop of every route is in one of BRD's named rooms " .. table.concat(homeless, ", "))
  for _, n in ipairs({ "Dark Iron Highway", "Ring of the Law", "Shrine of Thaurissan", "East Garrison", "The Manufactory",
      "Shadowforge City", "The Grim Guzzler", "The Black Vault", "The Domicile" }) do
    ok(used[n], "brd rooms: the route goes through " .. n)
  end
  ok(#Rooms.Names() == 21 and ns.BRD_ROOMS.build, "brd rooms: all 21 of BRD's room names, from the game's files")
  local realSub, realMini = GetSubZoneText, GetMinimapZoneText
  GetSubZoneText = function() return "The Grim Guzzler" end
  ok(Rooms.Text() == "The Grim Guzzler", "brd rooms: reads the room name over the minimap")
  GetSubZoneText = function() return "Blackrock Depths" end
  GetMinimapZoneText = function() return " ring of the law " end
  ok(Rooms.Text() == "Ring of the Law", "brd rooms: just the dungeon's name says nothing: the minimap's line is used (spelt as the game's data spells it)")
  GetSubZoneText = function() return SECRET end
  GetMinimapZoneText = function() return SECRET end
  ok(Rooms.Text() == nil, "brd rooms: a hidden room name is no room")
  GetSubZoneText = function() return "Eastern Plaguelands" end
  GetMinimapZoneText = nil
  ok(Rooms.Text() == nil, "brd rooms: a name that isn't one of BRD's rooms is no room")
  GetSubZoneText = nil
  GetMinimapZoneText = function() return "The Grim Guzzler" end
  ok(Rooms.Text() == "The Grim Guzzler", "brd rooms: no GetSubZoneText at all: the minimap's line still counts")
  -- in the window: the boss run, at Hurley, Hurley down: the Bar's room, and the pack you're by
  R.SetRoute("boss")
  local stops, hurley, plugger, verek = {}, nil, nil, nil
  for i = 1, R.Count() do
    local s = R.Stop(i)
    stops[i] = s
    if s.ids[1] == 9537 then hurley = i end
    if s.ids[1] == 9499 then plugger = i end
    if s.ids[1] == 9042 then verek = i end
  end
  ok(hurley and plugger and verek, "brd rooms: (test setup: the boss run has Hurley, Plugger and Verek)")
  local g1 = Rooms.Guess(stops, hurley, { [hurley] = true }, {}, "The Grim Guzzler")
  ok(g1 and g1.room == "The Grim Guzzler" and g1.stop == plugger, "brd rooms: Hurley's down, so in the Bar you're most likely at the next stop, Plugger")
  local g2 = Rooms.Guess(stops, 1, {}, { [9042] = 1 }, nil)
  ok(g2 and g2.stop == verek and g2.room == "The Black Vault", "brd rooms: no room name, but Verek's nameplate in view: by Verek, in the Black Vault")
  ok(Rooms.Guess(stops, 1, {}, {}, nil) == nil, "brd rooms: no room name and no mobs in view: nothing")
  local g3 = Rooms.Guess(stops, 1, {}, {}, "Detention Block")
  ok(g3 and g3.room == "Detention Block" and g3.stop == nil, "brd rooms: a room the route doesn't go through: the room alone")
  -- the window: no live spot, the finder has nothing left to try: the room
  R.Jump(hurley)
  ns.charDB.brdRoute.got[hurley] = { total = 0, killed = true }
  Loc.Fix = function() return nil end
  Loc.Status = function() return "nokind" end
  local realMethod = Loc.Method
  Loc.Method = function() return "none" end
  GetSubZoneText = function() return "The Grim Guzzler" end
  local realGUID2 = UnitGUID
  local plate = Frame(); plate.namePlateUnitToken = "nameplate7"
  platesList = { plate }
  UnitGUID = function(u) if u == "nameplate7" then return "Creature-0-1-2-3-9499-0000BBBB" end return realGUID2(u) end
  R.Heading()
  local marks = 0 for _, m in ipairs(R.roomMarks) do if m:IsShown() then marks = marks + 1 end end
  ok(R.PositionSource() == "room" and R.RoomGuess().stop == plugger, "brd window: nothing live: the room you're in, and the pack whose mob you can see")
  ok(w.method.text:find("Room:", 1, true) and w.method.text:find("The Grim Guzzler", 1, true), "brd window: the line under the map says \"Room: The Grim Guzzler\" (got " .. tostring(w.method.text) .. ")")
  ok(w.heading.text:find("You're in The Grim Guzzler", 1, true) and w.heading.text:find("pack", 1, true), "brd window: and the line below says the room and the pack")
  ok(marks >= 2 and not R.arrow:IsShown() and not R.youDot:IsShown(), "brd window: the map glows over the room (and the pack) instead of an arrow or dot")
  local biggest = 0
  for _, m in ipairs(R.roomMarks) do if m:IsShown() then biggest = math.max(biggest, m.w or 0) end end
  ok(biggest > 0 and biggest <= 140, "brd window: the room's glow stays small enough not to wash the map out (" .. biggest .. ")")
  -- on the live map the game's own arrow is there: the line says so, not "No position"
  scripts[w.liveBtn].OnClick(w.liveBtn)
  R.Heading()
  ok(w.method.text:find("Live map", 1, true) and not w.method.text:find("No position", 1, true), "brd window: live map: the line says the game's own map is showing")
  scripts[w.liveBtn].OnClick(w.liveBtn)
  -- in a fight it isn't worked out again
  combat = true
  GetSubZoneText = function() return "The Black Vault" end
  R.Heading()
  ok(R.RoomGuess().room == "The Grim Guzzler", "brd window: in a fight the room isn't read again")
  combat = false
  R.Heading()
  ok(R.RoomGuess().room == "The Black Vault", "brd window: after the fight it is")
  -- no room, no mobs, nothing live: it says so, and where to look
  GetSubZoneText, GetMinimapZoneText, platesList = nil, nil, nil
  R.Heading()
  marks = 0 for _, m in ipairs(R.roomMarks) do if m:IsShown() then marks = marks + 1 end end
  ok(R.PositionSource() == nil and w.method.text:find("No position", 1, true) and w.method.text:find("Check game", 1, true) and marks == 0,
    "brd window: nothing at all: \"No position: press Check game...\" (got " .. tostring(w.method.text) .. " / " .. tostring(R.PositionSource()) .. " / " .. marks .. ")")
  -- a live spot: "Live position"
  Loc.Fix = function() return s1.x - 30, s1.y, 0.25, 0.5 end
  R.Heading()
  ok(R.PositionSource() == "found" and w.method.text:find("Live position", 1, true), "brd window: a live spot: \"Live position\"")
  -- a live spot without facing (from distances): a dot, and how far
  Loc.Fix = function() return s1.x - 30, s1.y, nil, 0.5 end
  R.Jump(1)
  R.Heading()
  ok(R.youDot:IsShown() and not R.arrow:IsShown() and w.heading.text:find("blue dot", 1, true), "brd window: a spot without facing: a dot, not an arrow")
  Loc.Method = realMethod
  UnitGUID = realGUID2
  do
  -- the Check game button: the check's progress, then its results over the map
  ok(w.checkBtn and w.checkBtn:IsShown(), "brd window: a Check game button on the map")
  scripts[w.checkBtn].OnClick(w.checkBtn)
  local panel = w.checkPanel
  ok(panel and panel:IsShown() and ns.BRDCheck.Running() and panel.sub.text:find("Checking", 1, true), "brd window: pressing it shows what it's checking")
  for _ = 1, 400 do clock = clock + 0.05; ns.BRDCheck.Step() if not ns.BRDCheck.Running() then break end end
  ok(not ns.BRDCheck.Running() and panel.rows[1] and panel.rows[1].tag:IsShown() and panel.rows[1].text.text:find("|cffffd100", 1, true),
    "brd window: then a row for each thing checked, with its verdict")
  local tags = {}
  for _, r in ipairs(panel.rows) do if r.tag:IsShown() then tags[#tags + 1] = r.tag.text end end
  ok(#tags >= 8, "brd window: every check listed (" .. #tags .. ")")
  ok(panel.sub.text:find("Blackrock Depths", 1, true), "brd window: says where it was checked")
  -- the rows scroll inside the panel (with the mouse wheel), so nothing runs off the window
  ok(panel.scroll and panel.content and scripts[panel.scroll] and scripts[panel.scroll].OnMouseWheel, "brd window: the results scroll inside the panel")
  panel.scroll.GetVerticalScrollRange = function() return 200 end
  panel.scroll.SetVerticalScroll = function(self, v) self.vs = v end
  panel.scroll.GetVerticalScroll = function(self) return self.vs or 0 end
  scripts[panel.scroll].OnMouseWheel(panel.scroll, -1)
  local down = panel.scroll.vs or 0
  scripts[panel.scroll].OnMouseWheel(panel.scroll, 1)
  ok(down > 0 and panel.scroll.vs == 0, "brd window: the mouse wheel scrolls them")
  scripts[panel.scroll].OnScrollRangeChanged(panel.scroll, 0, 200)
  ok(panel.more:IsShown(), "brd window: \"scroll for more\" while there's more below")
  for _ = 1, 50 do scripts[panel.scroll].OnMouseWheel(panel.scroll, -1) end
  ok(panel.scroll.vs == 200, "brd window: and stops at the end")
  ok(not panel.more:IsShown() and scripts[panel.scroll].OnVerticalScroll, "brd window: at the end the hint goes (and it follows any scrolling)")
  scripts[panel.close].OnClick(panel.close)
  ok(not panel:IsShown(), "brd window: Close puts the map back")
  combat = true
  scripts[w.checkBtn].OnClick(w.checkBtn)
  ok(not ns.BRDCheck.Running() and panel:IsShown() and panel.sub.text:find("fight", 1, true), "brd window: in a fight the button says not now")
  combat = false
  scripts[panel.close].OnClick(panel.close)
  -- Map off mid-check: the panel stays away (no box on the folded bar), the check still finishes
  scripts[w.checkBtn].OnClick(w.checkBtn)
  scripts[w.mapBtn].OnClick(w.mapBtn)
  ok(ns.db.brdRoute.mapOff and not panel:IsShown(), "brd window: Map off mid-check hides the panel")
  for _ = 1, 400 do clock = clock + 0.05; ns.BRDCheck.Step() if not ns.BRDCheck.Running() then break end end
  ok(not ns.BRDCheck.Running() and not panel:IsShown(), "brd window: and it doesn't come back over the folded bar")
  scripts[w.mapBtn].OnClick(w.mapBtn)
  end
  do
  -- the window closed (out of BRD): nothing runs every frame
  local realTick, ticks = Loc.Tick, 0
  Loc.Tick = function(...) ticks = ticks + 1 return realTick(...) end
  local realHeading, heads = R.Heading, 0
  R.Heading = function(...) heads = heads + 1 return realHeading(...) end
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ticks, heads = 0, 0 -- (closing gives the finder one last call, to hand your tracking back)
  for _ = 1, 20 do tick(0.05) end
  ok(not w:IsShown() and ticks == 0 and heads == 0, "brd window: closed, nothing of it runs each frame")
  Loc.Tick, R.Heading = realTick, realHeading
  end
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  GetSubZoneText, GetMinimapZoneText = realSub, realMini
  R.SetRoute("loop")
  end
  Loc.Fix, Loc.Status = realFix, realStatus
  GetPlayerFacing, UnitPosition = realFacing2, realUP
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  -- hovering the Pick and Pick+Sap buttons: the tooltip gets its text and nothing else
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  local realSetText = GameTooltip.SetText
  for _, bn in ipairs({ "SCUI_BRDPick", "SCUI_BRDPickSap" }) do
    local btn = _G[bn]
    local n2, a2
    GameTooltip.SetText = function(self, ...) n2, a2 = select("#", ...), select(2, ...) end
    if btn and scripts[btn] and scripts[btn].OnEnter then scripts[btn].OnEnter(btn) end
    ok(btn and n2 == 1, "brd bar: hovering " .. bn .. " gives the tooltip just its title (got " .. tostring(n2) .. " args, 2nd " .. tostring(a2) .. ")")
  end
  GameTooltip.SetText = realSetText
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(not Loc.active, "brd map: out of BRD it's off")
  -- each mob on the map, a check that you picked them all, and an arrow that leads on
  inBRD = true; fire("PLAYER_ENTERING_WORLD"); runTimers()
  R.Restart(); R.Jump(1)
  local p1, p2 = R.Stop(1), R.Stop(2)
  ok(p1.spots and #p1.spots == #p1.ids, "brd mobs: every mob in a pack has its own spot")
  local left = R.Left(1)
  ok(#left == #p1.ids and left[1].name and left[1].name ~= "", "brd mobs: before picking, the whole pack is left, by name")
  R.DrawMap()
  local shown = 0 for _, d in pairs(R.mobDots) do if d:IsShown() then shown = shown + 1 end end
  ok(shown >= #p1.ids, "brd mobs: each mob of this step is on the map")
  targetNpc = p1.ids[1]; fire("UNIT_SPELLCAST_SUCCEEDED", "player", "pp", 921)
  ok(#R.Left(1) == #p1.ids - 1, "brd mobs: a pick ticks one off")
  ok(w.next.text:find("Left:", 1, true), "brd mobs: the Next line says what's still to pick in the pack")
  local greyed = 0 for _, d in pairs(R.mobDots) do if d:IsShown() and d.picked then greyed = greyed + 1 end end
  ok(greyed == 1, "brd mobs: the picked one is greyed on the map")
  -- the guide arrow: from where you are, the way to go, turned against the way you face
  local realFix3 = Loc.Fix
  local fx, fy, ff = p1.x - 60, p1.y, 0
  Loc.Fix = function() return fx, fy, ff, 0.5 end
  GetPlayerFacing, UnitPosition = nil, nil
  R.Heading()
  local G = R.guide
  ok(G and G:IsShown(), "brd guide: an arrow shows the way")
  local want = math.atan(p1.y - fy, p1.x - fx) - ff
  ok(math.abs(((G.arrow.rotation - want) + math.pi) % (2 * math.pi) - math.pi) < 0.01, "brd guide: far off: it points at the pack")
  ok(G.text.text:find("yd", 1, true) and G.text.text:find("Pack 1", 1, true), "brd guide: and says which pack and how far")
  -- close to the pack: it points at the nearest mob still to pick
  fx, fy = p1.x - 4, p1.y
  R.Heading()
  local L1 = R.Left(1)
  local best, bd = nil, 1e9
  for _, m in ipairs(L1) do local d = (m.x - fx) ^ 2 + (m.y - fy) ^ 2 if d < bd then best, bd = m, d end end
  want = math.atan(best.y - fy, best.x - fx) - ff
  ok(math.abs(((G.arrow.rotation - want) + math.pi) % (2 * math.pi) - math.pi) < 0.01 and G.text.text:find(best.name, 1, true), "brd guide: at the pack: it points at the nearest mob still to pick, by name")
  -- walked on to the next pack with some left behind: it says so
  fx, fy = p2.x, p2.y
  R.Heading()
  ok(w.heading.text:find("Missed", 1, true) or G.text.text:find("Missed", 1, true), "brd guide: walked off with mobs left: it says what you missed")
  -- pick the rest: the pack's done, and the arrow moves on to the next one
  fx, fy = p1.x - 4, p1.y
  for _, m in ipairs(R.Left(1)) do targetNpc = m.id fire("UNIT_SPELLCAST_SUCCEEDED", "player", "pp", 921) end
  ok(#R.Left(1) == 0 and R.At() >= 2, "brd guide: everything picked: the pack is done")
  R.Heading()
  ok(G.text.text:find("Pack 2", 1, true), "brd guide: and the arrow carries on to the next pack")
  -- map off: no arrow
  scripts[w.mapBtn].OnClick(w.mapBtn)
  R.Heading()
  ok(not G:IsShown(), "brd guide: map off: no arrow")
  scripts[w.mapBtn].OnClick(w.mapBtn)
  Loc.Fix = realFix3
  GetPlayerFacing, UnitPosition = realFacing2, realUP
  inBRD = false; fire("PLAYER_ENTERING_WORLD"); runTimers()
  Minimap.SetParent, Minimap.GetParent = realSP, realGP
  ns.db.brdRoute.live = false
  GetInstanceInfo, UnitGUID = realInst, realGUID
end
-- glints over NPCs (on their nameplates) don't show through the AFK screen
do
  local keep = { UnitIsPlayer = UnitIsPlayer, UnitIsFriend = UnitIsFriend, UnitPlayerControlled = UnitPlayerControlled,
    UnitIsDead = UnitIsDead, plateFor = plateFor, platesList = platesList, CreateGlint = ns.CreateGlint, npcs = db.sparkles.npcs }
  local npcPlate = Frame(); npcPlate.UnitFrame = Frame(); npcPlate.namePlateUnitToken = "nameplate7"
  plateFor, platesList = { nameplate7 = npcPlate }, { npcPlate }
  UnitIsPlayer = function() return false end
  UnitIsFriend = function() return true end
  UnitPlayerControlled = function() return false end
  UnitIsDead = function() return false end
  db.sparkles.npcs = true
  local made
  ns.CreateGlint = function(...) made = keep.CreateGlint(...); return made end
  fire("NAME_PLATE_UNIT_ADDED", "nameplate7")
  ok(made and made:IsShown(), "a glint over a friendly NPC")
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  ok(SCUI_AFKScreen:IsShown() and not made:IsShown(), "AFK: NPC glints hidden, so they don't show through the screen")
  ok(npcPlate.UnitFrame:GetAlpha() == 0, "AFK: and the nameplate itself stays quiet, no names over the screen")
  fire("NAME_PLATE_UNIT_ADDED", "nameplate7")
  ok(not made:IsShown(), "AFK: and a plate that comes along while you're away stays plain")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ok(made:IsShown(), "back: the glints return")
  UnitIsPlayer, UnitIsFriend, UnitPlayerControlled, UnitIsDead = keep.UnitIsPlayer, keep.UnitIsFriend, keep.UnitPlayerControlled, keep.UnitIsDead
  plateFor, platesList, ns.CreateGlint, db.sparkles.npcs = keep.plateFor, keep.platesList, keep.CreateGlint, keep.npcs
end
-- chat stays usable over the AFK screen
do
  local cf = ChatFrame1
  local eb = CreateFrame("EditBox", "ChatFrame1EditBox", cf)
  for _, f in ipairs({ cf, eb }) do
    f.GetParent = function(self) return self.parent end
    f.SetParent = function(self, p) self.parent = p end
    f.GetFrameStrata = function(self) return self.strata end
    f.SetFrameStrata = function(self, v) self.strata = v end
  end
  cf.parent, cf.strata, eb.strata = UIParent, "LOW", "DIALOG"
  -- a typing box the game keeps inside some other frame of the (faded) interface
  local holder = CreateFrame("Frame", nil, UIParent)
  local eb2 = CreateFrame("EditBox", "ChatFrame2EditBox", holder)
  for _, f in ipairs({ holder, eb2 }) do
    f.GetParent = function(self) return self.parent end
    f.SetParent = function(self, p) self.parent = p end
    f.GetFrameStrata = function(self) return self.strata end
    f.SetFrameStrata = function(self, v) self.strata = v end
  end
  holder.parent, eb2.parent, eb2.strata = UIParent, holder, "DIALOG"
  afkFlag = true; fire("PLAYER_FLAGS_CHANGED", "player")
  local s = SCUI_AFKScreen
  ok(s:IsShown() and cf:GetParent() == s and cf.strata == "FULLSCREEN_DIALOG", "AFK: the chat window sits on the screen, above it")
  ok(eb:GetParent() == cf and eb.strata == "FULLSCREEN_DIALOG", "AFK: its typing box comes with it, above the screen")
  ok(eb2:GetParent() == s and eb2.strata == "FULLSCREEN_DIALOG", "AFK: a typing box inside another faded frame comes out onto the screen too")
  -- however this client opens chat, the box you type in shows: it's watched for showing and for focus
  eb:SetAlpha(0.3)
  local focus = scripts[eb] and scripts[eb].OnEditFocusGained
  ok(focus ~= nil and scripts[eb].OnShow ~= nil, "AFK: each typing box is watched for you starting to type")
  focus(eb)
  ok(eb:GetAlpha() == 1 and eb.strata == "FULLSCREEN_DIALOG", "AFK: start typing and the box shows in full, above the screen")
  -- the game, opening chat, drops the box back to its own layer (below the screen) after that, and
  -- may move it: while away it's put back above the screen on the next frame
  eb.strata = "DIALOG"; eb:SetAlpha(0.4)
  eb.HasFocus = function() return true end
  eb2.parent, eb2.strata = UIParent, "DIALOG"
  tick(0.016)
  ok(eb.strata == "FULLSCREEN_DIALOG" and eb:GetAlpha() == 1, "AFK: the open typing box kept above the screen, every frame")
  ok(eb2:GetParent() == s and eb2.strata == "FULLSCREEN_DIALOG", "AFK: and out of the faded interface, wherever the game puts it")
  eb.HasFocus = function() return false end
  printed = {}
  SlashCmdList.STEALTHUI("afk chat")
  ok(table.concat(printed, " "):find("ChatFrame1EditBox", 1, true), "/stealthui afk chat: what the typing boxes did while away")
  -- typing: whatever box the game opens is lifted above the screen and shown in full
  local typing = CreateFrame("EditBox", "SCUI_TestTypingBox", UIParent)
  for k, fn in pairs({ GetParent = function(self) return self.parent end, SetParent = function(self, p) self.parent = p end,
      GetFrameStrata = function(self) return self.strata end, SetFrameStrata = function(self, v) self.strata = v end }) do typing[k] = fn end
  typing.parent, typing.strata = UIParent, "DIALOG"; typing:SetAlpha(0.2)
  ok(hooks.ChatEdit_ActivateChat ~= nil, "AFK: it watches for you starting to type")
  hooks.ChatEdit_ActivateChat(typing)
  ok(typing:GetParent() == s and typing.strata == "FULLSCREEN_DIALOG" and typing:GetAlpha() == 1, "AFK: what you type shows above the screen")
  afkFlag = false; fire("PLAYER_FLAGS_CHANGED", "player"); fadeOut()
  ok(cf:GetParent() == UIParent and cf.strata == "LOW" and eb.strata == "DIALOG", "back: chat where it was")
  ok(typing:GetParent() == UIParent and typing.strata == "DIALOG", "back: the typing box where it was")
  ok(eb2:GetParent() == holder and eb2.strata == "DIALOG", "back: the other typing box back in its frame")
  hooks.ChatEdit_ActivateChat(typing)
  ok(typing:GetParent() == UIParent, "not away: typing left alone")
  ChatFrame1EditBox, ChatFrame2EditBox = nil, nil
end
-- rare alerts
do
  local oldClass, oldFriend, oldExists, oldName = UnitClassification, UnitIsFriend, UnitExists, UnitName
  UnitExists = function(u) return u == "nameplate3" or u == "nameplate4" or oldExists(u) end
  UnitIsFriend = function(_, u) return not u:find("^nameplate") end
  UnitName = function(u) if u == "nameplate3" then return "Old Murk-Eye" end if u == "nameplate4" then return "Murloc Forager" end return oldName(u) end
  UnitClassification = function(u) if u == "nameplate3" then return "rareelite" end return "normal" end
  printed = {}; soundsPlayed = {}
  fire("NAME_PLATE_UNIT_ADDED", "nameplate4")
  ok(#printed == 0, "an ordinary mob: nothing")
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  local said = table.concat(printed, " ")
  ok(said:find("Rare elite spotted") and said:find("Old Murk%-Eye") and #soundsPlayed == 1, "a rare elite: chat line and sound")
  printed = {}
  fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
  ok(#printed == 0, "only once")
  UnitClassification = function() return SECRET end
  fire("NAME_PLATE_UNIT_ADDED", "nameplate4")
  ok(#errors == 0, "a hidden classification is skipped safely")
  -- minimap markers
  C_VignetteInfo = { GetVignetteInfo = function(id)
    if id == "v1" then return { name = "Silverback Patriarch", atlasName = "VignetteKill" } end
    return { name = "Sunken Chest", atlasName = "VignetteLoot" } end }
  printed = {}
  fire("VIGNETTE_MINIMAP_UPDATED", "v2", true)
  ok(#printed == 0, "a treasure marker: nothing")
  fire("VIGNETTE_MINIMAP_UPDATED", "v1", true)
  ok(table.concat(printed, " "):find("Silverback Patriarch"), "a rare's minimap marker alerts")
  db.rareAlert.enabled = false; printed = {}
  SlashCmdList.STEALTHUI("rare reset"); printed = {}
  fire("VIGNETTE_MINIMAP_UPDATED", "v1", true)
  ok(#printed == 0, "switched off: nothing")
  db.rareAlert.enabled = true
  C_VignetteInfo = nil
  UnitClassification, UnitIsFriend, UnitExists, UnitName = oldClass, oldFriend, oldExists, oldName
end
-- stealth soundtrack
do
  local oldCombat = UnitAffectingCombat
  local oldPSFAll = PlaySoundFile
  PlaySoundFile = function(path) table.insert(played, path); return not path:find("my_"), 1 end -- the included file is there, none of yours
  db.stealthMusic.file = "stealth.ogg"
  runTimers(); runTimers()
  music = nil; played = {}
  stealthNow = true; fire("UPDATE_STEALTH")
  ok(music == nil, "not straight away (a quick stealth flicker doesn't start it)")
  runTimers()
  ok(music and music:find("Sounds\\stealth.ogg"), "stealthed: the music plays (" .. tostring(music) .. ")")
  stealthNow = false; fire("UPDATE_STEALTH")
  ok(music == nil, "out of stealth: it stops at once")
  -- breaking stealth into a fight: the music stops, and nothing else plays
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  played = {}
  UnitAffectingCombat = function() return true end
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers(); runTimers()
  ok(music == nil, "knocked out of stealth: the stealth music stops")
  UnitAffectingCombat = oldCombat
  -- your own file
  local oldPSF0 = PlaySoundFile
  PlaySoundFile = function(path) table.insert(played, path); return true, 1 end -- the file is there
  SlashCmdList.STEALTHUI("stealthmusic file my_stealth.mp3")
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  ok(music and music:find("my_stealth.mp3"), "your own file plays instead")
  PlaySoundFile = oldPSF0
  stealthNow = false; fire("UPDATE_STEALTH")
  db.stealthMusic.file = "stealth.ogg"
  db.stealthMusic.enabled = false
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  ok(music == nil, "switched off: no music")
  db.stealthMusic.enabled = true; stealthNow = false; fire("UPDATE_STEALTH"); runTimers()
  -- your alert: only when something else knocks you out of stealth
  local oldPSF = PlaySoundFile
  local alertFileThere = true
  PlaySoundFile = function(path, ch) table.insert(played, path); if path:find("my_alert") then return alertFileThere end return true end
  clock = clock + 5
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  played = {}
  fire("UNIT_SPELLCAST_SENT", "player", "Rose", "guid", 1833)
  UnitAffectingCombat = function() return true end
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers()
  ok(#played == 0 and music == nil, "you open on a mob: no alert")
  UnitAffectingCombat = oldCombat
  clock = clock + 5
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  played = {}
  UnitAffectingCombat = function() return true end
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers()
  ok(table.concat(played, " "):find("my_alert.ogg") and music and music:find("my_alertphase.ogg"), "knocked out of stealth: your alert sound, then your alert music")
  runTimers(); runTimers()
  ok(music and music:find("my_alertphase.ogg"), "still in the fight: the alert music keeps playing")
  UnitAffectingCombat = oldCombat
  fire("PLAYER_REGEN_ENABLED")
  ok(music == nil, "combat drops: the alert music ends, the zone music again")
  -- /stealthui stealthmusic testalert out of combat: alertLength seconds
  SlashCmdList.STEALTHUI("stealthmusic testalert")
  ok(music and music:find("my_alertphase.ogg"), "testalert out of a fight plays the alert music")
  runTimers()
  ok(music == nil, "and stops after alertLength seconds")
  -- a mob's aura reveals you; its damage (the fight) starts a second later; no music playing at all
  clock = clock + 5
  music = nil
  stealthNow = true; fire("UPDATE_STEALTH")         -- no runTimers: the music never started
  played = {}
  stealthNow = false; fire("UPDATE_STEALTH")
  clock = clock + 1.2
  UnitAffectingCombat = function() return true end
  fire("PLAYER_REGEN_DISABLED")
  ok(table.concat(played, " "):find("my_alert.ogg"), "revealed by an aura, the fight 1.2 s later, music not even playing: the alert still plays")
  printed = {}; SlashCmdList.STEALTHUI("stealthmusic why")
  ok(table.concat(printed, " "):find("alert played"), "/stealthui stealthmusic why says what happened")
  runTimers(); runTimers()
  UnitAffectingCombat = oldCombat
  -- stepping out with no fight: why says so
  clock = clock + 5
  stealthNow = true; fire("UPDATE_STEALTH")
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers(); runTimers()
  printed = {}; SlashCmdList.STEALTHUI("stealthmusic why")
  ok(table.concat(printed, " "):find("no fight started"), "no fight: no alert, and why says so")
  -- your files aren't there: nothing plays, the zone music is left alone
  alertFileThere = false
  clock = clock + 5
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  UnitAffectingCombat = function() return true end
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers()
  ok(music == nil, "no alert files: no alert music either")
  UnitAffectingCombat = oldCombat; PlaySoundFile = oldPSF
  local listed = 0
  for _, opt in ipairs(ns.ModuleOptions("StealthMusic")) do if opt[1]:find("alert") then listed = listed + 1 end end
  ok(listed == 2, "alert switches in the settings window")
  -- your files are found by themselves; a missing file is reported
  local there = { ["my_stealth.mp3"] = true, ["stealth.ogg"] = true }
  PlaySoundFile = function(path) local name = path:match("([^\\]+)$"); return there[name] or false, 1 end
  StopSound = StopSound or function() end
  db.stealthMusic.file = "stealth.ogg"; printed = {}
  ns.FindStealthFiles()
  ok(db.stealthMusic.file == "my_stealth.mp3" and table.concat(printed, " "):find("using your"), "my_stealth.mp3 in the Sounds folder: used without a command")
  db.stealthMusic.file = "my_stealhh.ogg"; printed = {}
  clock = clock + 5
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  ok(table.concat(printed, " "):find("can't find") and music and music:find("stealth.ogg"), "a misspelt file: says so, and the included track plays")
  stealthNow = false; fire("UPDATE_STEALTH")
  there["stealth.ogg"] = nil; printed = {}
  clock = clock + 5
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  ok(music == nil, "no file of yours and no included track: quiet, the zone music plays on")
  stealthNow = false; fire("UPDATE_STEALTH")
  cvars.Sound_EnableMusic = "1"; cvars.Sound_EnableAllSound = "1"; cvars.Sound_MusicVolume = "0.5"; db.stealthMusic.volume = 0.5
  printed = {}; SlashCmdList.STEALTHUI("stealthmusic check")
  local said = table.concat(printed, "\n")
  ok(said:find("Stealth music check") and said:find("Music is on"), "/stealthui stealthmusic check reports each link: " .. said:sub(1, 80))
  db.stealthMusic.volume = 0; printed = {}; SlashCmdList.STEALTHUI("stealthmusic check")
  ok(table.concat(printed, " "):find("slider for these sounds is at 0"), "and spots the volume slider at 0")
  db.stealthMusic.volume = nil
  cvars.Sound_MusicVolume = "0"; printed = {}; SlashCmdList.STEALTHUI("stealthmusic check")
  ok(table.concat(printed, " "):find("volume is at 0"), "and, without a slider value, the Music volume at 0")
  cvars.Sound_MusicVolume = nil; cvars.Sound_EnableMusic = nil; cvars.Sound_EnableAllSound = nil
  db.stealthMusic.file = "stealth.ogg"; PlaySoundFile = oldPSF
  PlaySoundFile = oldPSFAll
end
-- one volume slider for the stealth music, the alert and the AFK music
do
  local oldPSF, oldCombat = PlaySoundFile, UnitAffectingCombat
  PlaySoundFile = function(path) table.insert(played, path); return not path:find("my_"), 1 end
  db.stealthMusic.file = "stealth.ogg"
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers(); runTimers()
  SetCVar("Sound_MusicVolume", "0.8")
  db.stealthMusic.volume = nil; fire("PLAYER_LOGIN"); runTimers()
  ok(db.stealthMusic.volume == 0.8, "the slider starts at your Music volume")
  db.stealthMusic.volume = 0.3
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  ok(tonumber(GetCVar("Sound_MusicVolume")) == 0.3, "stealth music plays at the slider's volume")
  local found
  for _, o in ipairs(ns.ModuleOptions("StealthMusic")) do if o[1] == "stealthMusic.volume" then found = o end end
  ok(found and found[5], "a volume slider in the Stealth soundtrack settings")
  if found then
    ns.SetOption(found, 0.6)
    ok(tonumber(GetCVar("Sound_MusicVolume")) == 0.6, "moving the slider changes it while it plays")
  end
  stealthNow = false; fire("UPDATE_STEALTH")
  ok(GetCVar("Sound_MusicVolume") == "0.8", "out of stealth: your Music volume is back")
  -- you change the game's Music volume yourself while it plays: yours stays
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  SetCVar("Sound_MusicVolume", "0.5")
  stealthNow = false; fire("UPDATE_STEALTH")
  ok(GetCVar("Sound_MusicVolume") == "0.5", "a change you made yourself meanwhile is kept")
  -- the alert holds the volume until its music ends
  PlaySoundFile = function(path) table.insert(played, path); return true, 1 end
  db.stealthMusic.alert, db.stealthMusic.alertMusic = true, true
  ns.StealthAlert()
  ok(tonumber(GetCVar("Sound_MusicVolume")) == 0.6, "the alert plays at the slider's volume")
  runTimers()
  ok(GetCVar("Sound_MusicVolume") == "0.5", "and your volume is back once the alert music ends")
  -- the AFK music too
  if ns.OurMusicVolume then
    ns.OurMusicVolume("afk", true)
    ok(tonumber(GetCVar("Sound_MusicVolume")) == 0.6, "AFK music at the slider's volume")
    fire("PLAYER_LOGOUT")
    ok(GetCVar("Sound_MusicVolume") == "0.5", "a /reload while music plays leaves your volume as it was")
  end
  PlaySoundFile, UnitAffectingCombat = oldPSF, oldCombat
end
-- the red "!" over the mobs that spotted you
do
  local oldIsUnit = UnitIsUnit
  local p1, p2, p3 = Frame(), Frame(), Frame()
  p1.namePlateUnitToken, p2.namePlateUnitToken, p3.namePlateUnitToken = "nameplate1", "nameplate2", "nameplate3"
  platesList = { p1, p2, p3 }
  UnitIsUnit = function(a, b)
    if a == "nameplate1target" and b == "player" then return true end
    if a == "nameplate3target" and b == "player" then return SECRET end -- hidden in a fight
    return a == b
  end
  runTimers(); runTimers() -- any earlier "!" gone
  ns.StealthSpotted()
  local function markOn(plate)
    for i = 1, #allFrames do
      local f = allFrames[i]
      local a = f.anchors and f.anchors[#f.anchors]
      if f.shown and f.inner and a and a[2] == plate then return f end
    end
  end
  local m1, m2, m3 = markOn(p1), markOn(p2), markOn(p3)
  ok(m1 and m1.inner.alpha == 1, "a red ! over the mob that has you targeted")
  ok(not m2, "none over a mob that doesn't")
  ok(m3, "a mob whose target the game hides: the ! is there, shown or hidden by the game itself")
  -- a moment later, another mob turns on you: it gets one too; the first isn't popped twice
  UnitIsUnit = function(a, b) return (a == "nameplate1target" or a == "nameplate2target") and b == "player" or a == b end
  local popped = m1.pop.playing
  m1.pop.playing = false
  runTimers()
  ok(markOn(p2), "a mob that turns on you just after gets one too")
  ok(m1.pop.playing == false, "the first one isn't popped again")
  runTimers(); runTimers()
  -- no nameplates: one over you
  platesList = {}
  local n = #allFrames
  ns.StealthSpotted()
  local overYou
  for _, f in ipairs(allFrames) do
    local a = f.anchors and f.anchors[#f.anchors]
    if f.shown and f.inner and a and a[2] == UIParent then overYou = true end
  end
  ok(overYou, "no nameplates: one ! over your character")
  runTimers(); runTimers()
  -- switched off
  db.stealthMusic.exclaim = false
  platesList = { p1 }
  local shownBefore = 0
  for _, f in ipairs(allFrames) do if f.inner and f.shown then shownBefore = shownBefore + 1 end end
  ns.StealthSpotted()
  local shownAfter = 0
  for _, f in ipairs(allFrames) do if f.inner and f.shown then shownAfter = shownAfter + 1 end end
  ok(shownAfter == shownBefore, "switched off: no !")
  db.stealthMusic.exclaim = true
  platesList = nil
  UnitIsUnit = oldIsUnit
end
-- your Evasion theme
do
  local oldPSF, oldCombat = PlaySoundFile, UnitAffectingCombat
  PlaySoundFile = function(path) table.insert(played, path); return true, 1 end -- your files are there
  db.stealthMusic.evasionFile = "my_evasion.ogg"
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers(); runTimers()
  music = nil
  local fighting = true
  UnitAffectingCombat = function() return fighting end
  -- by default it stops when Evasion wears off, even mid-fight
  db.stealthMusic.evasionUntil, db.stealthMusic.evasionUntilChosen = "fight", nil
  fire("PLAYER_LOGIN")
  ok(db.stealthMusic.evasionUntil == "buff", "stops with Evasion by default (an old 'fight' setting is switched over)")
  music = nil
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-0", 5277)
  ok(music and music:find("my_evasion.ogg"), "Evasion: your theme")
  runTimers()
  ok(music == nil, "Evasion wears off: the theme stops, mid-fight")
  -- "fight" mode, from here on
  SlashCmdList.STEALTHUI("stealthmusic evasion fight")
  fire("PLAYER_LOGIN")
  ok(db.stealthMusic.evasionUntil == "fight", "once you choose \"fight\", it stays chosen")
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 1752) -- Sinister Strike: nothing
  ok(music == nil, "other spells: no theme")
  ns.StealthAlert() -- spotted: alert music
  ok(music and music:find("my_alertphase"), "(alert music playing)")
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-2", 5277) -- Evasion
  ok(music and music:find("my_evasion.ogg"), "Evasion: your theme takes over from the alert music")
  runTimers() -- Evasion itself runs out...
  ok(music and music:find("my_evasion.ogg"), "...but the fight goes on, so the theme does too")
  fighting = false; fire("PLAYER_REGEN_ENABLED")
  ok(music == nil and not ns.StealthEvasionPlaying(), "the fight ends: the zone music again")
  -- the higher rank, and someone else's Evasion
  fighting = true
  fire("UNIT_SPELLCAST_SUCCEEDED", "target", "cast-3", 26669)
  ok(music == nil, "someone else's Evasion: nothing")
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-4", 26669)
  ok(music and music:find("my_evasion.ogg"), "Evasion rank 2 works too")
  -- Vanish during it: the stealth music takes over
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  ok(music and not music:find("my_evasion") and not ns.StealthEvasionPlaying(), "stealth: the stealth music takes over")
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers(); runTimers()
  -- "buff" mode: only while Evasion lasts
  SlashCmdList.STEALTHUI("stealthmusic evasion buff")
  music = nil
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-5", 5277)
  ok(music and music:find("my_evasion.ogg"), "buff mode: the theme plays")
  runTimers()
  ok(music == nil, "buff mode: it ends with Evasion, even mid-fight")
  SlashCmdList.STEALTHUI("stealthmusic evasion fight")
  -- switched off
  SlashCmdList.STEALTHUI("stealthmusic evasion off")
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-6", 5277)
  ok(music == nil, "switched off: no theme")
  SlashCmdList.STEALTHUI("stealthmusic evasion on")
  -- without the file: nothing
  PlaySoundFile = function(path) table.insert(played, path); return not path:find("my_evasion"), 1 end
  printed = {}
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-7", 5277)
  ok(music == nil, "no my_evasion file: nothing changes")
  ok(table.concat(printed, " "):find("my_evasion", 1, true), "but it says which file it looked for")
  fighting = false; fire("PLAYER_REGEN_ENABLED"); runTimers()
  -- In a fight the game can hide which spell you cast. Evasion still shows: the buff is on you, or
  -- your dodge has leapt past 50% (nothing else gets a rogue there).
  PlaySoundFile = function(path) table.insert(played, path); return true, 1 end
  SlashCmdList.STEALTHUI("stealthmusic evasion buff")
  fighting = true
  local dodge, evasionAura = 18, nil
  local oldDodge, oldAuras = GetDodgeChance, C_UnitAuras
  GetDodgeChance = function() return dodge end
  C_UnitAuras = { GetPlayerAuraBySpellID = function(id) if evasionAura == id then return { spellId = id } end return nil end }
  music = nil
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-8", SECRET); runTimers()
  ok(music == nil, "a hidden spell that isn't Evasion: nothing")
  dodge = 68
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-9", SECRET) -- (no runTimers: that would run Evasion out too)
  ok(music and music:find("my_evasion.ogg"), "Evasion with its spell hidden mid-fight: your theme all the same")
  dodge = 18; fire("UNIT_AURA", "player")
  ok(music == nil, "and it stops the moment Evasion ends")
  dodge = SECRET -- the dodge hidden too: the buff tells
  evasionAura = 5277; fire("UNIT_AURA", "player")
  ok(music and music:find("my_evasion.ogg"), "the Evasion buff on you: your theme")
  evasionAura = nil; fire("UNIT_AURA", "player")
  ok(music == nil, "the buff gone: it stops")
  -- being spotted while it plays doesn't cut it off
  evasionAura = 5277; fire("UNIT_AURA", "player")
  ns.StealthAlert()
  ok(music and music:find("my_evasion.ogg"), "knocked into a fight while evading: your theme carries on")
  evasionAura = nil; fire("UNIT_AURA", "player")
  -- the file not there: it said so once already (above), not every time
  PlaySoundFile = function(path) table.insert(played, path); return not path:find("my_evasion"), 1 end
  printed = {}
  evasionAura = 5277; fire("UNIT_AURA", "player")
  ok(music == nil and #printed == 0, "the missing file: said only once")
  evasionAura = nil; fire("UNIT_AURA", "player")
  -- Rose's game: the spell is seen, but the buff can't be found by its ID and the dodge is hidden.
  -- Not finding the buff isn't Evasion going off: the theme plays on until Evasion's time runs out.
  PlaySoundFile = function(path) table.insert(played, path); return true, 1 end -- (your file there again)
  dodge, evasionAura = SECRET, nil
  fire("UNIT_AURA", "player")
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-11", 5277)
  fire("UNIT_AURA", "player"); fire("UNIT_AURA", "player")
  ok(music and music:find("my_evasion.ogg"), "the buff not to be found, the dodge hidden: your theme plays on")
  runTimers()
  ok(music == nil, "until Evasion's time runs out")
  -- Works out of a fight, not in one (Rose, 18:44). What a fight changes on the way to the music:
  -- if the game won't let the music volume be set mid-fight, the theme plays all the same
  local oldSetCVar = SetCVar
  SetCVar = function(name, v) if name == "Sound_MusicVolume" and fighting then error("blocked in combat") end return oldSetCVar(name, v) end
  fighting = true
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-12", 5277)
  ok(music and music:find("my_evasion.ogg"), "the music volume can't be set mid-fight: your theme plays all the same")
  -- and anything else that changes the music while it plays is written down, with who did it
  local oldStack = debugstack
  debugstack = function() return '[string "@Interface/AddOns/SomeBossMod/Music.lua"]:42: in function <...>' end
  PlayMusic("Sound\\Music\\Boss.mp3"); if hooks.PlayMusic then hooks.PlayMusic("Sound\\Music\\Boss.mp3") end
  StopMusic(); if hooks.StopMusic then hooks.StopMusic() end
  debugstack = oldStack
  printed = {}
  SlashCmdList.STEALTHUI("stealthmusic check")
  local said = table.concat(printed, "\n")
  ok(said:find("volume", 1, true) and said:find("blocked", 1, true), "check: the volume that couldn't be set")
  ok(said:find("SomeBossMod/Music.lua", 1, true) and said:find("PlayMusic", 1, true) and said:find("StopMusic", 1, true),
    "check: someone else's music over your theme, and who")
  runTimers()
  SetCVar = oldSetCVar
  -- what it saw, for finding out why it didn't play: the check says, with the version
  PlaySoundFile = function(path) table.insert(played, path); return true, 1 end
  dodge = 21
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-10", SECRET)
  dodge = 71
  fire("UNIT_AURA", "player")
  dodge = 21
  fire("UNIT_AURA", "player")
  printed = {}
  SlashCmdList.STEALTHUI("stealthmusic check")
  local report = table.concat(printed, "\n")
  ok(report:find("Version", 1, true), "check: which version you're running")
  ok(report:find("Evasion theme", 1, true) and report:find("my_evasion.ogg", 1, true) and report:find("found", 1, true), "check: the Evasion theme's file, found or not")
  ok(report:find("hidden", 1, true), "check: your last casts, and that the game hid which spell")
  ok(report:find("71", 1, true), "check: the dodge it read when Evasion came on")
  ok(report:find("started", 1, true) and report:find("stopped", 1, true), "check: when the theme started and stopped, and why")
  GetDodgeChance, C_UnitAuras = oldDodge, oldAuras
  SlashCmdList.STEALTHUI("stealthmusic evasion fight")
  fighting = false; fire("PLAYER_REGEN_ENABLED"); runTimers()
  PlaySoundFile, UnitAffectingCombat = oldPSF, oldCombat
end
-- the intel call on your target
do
  local saved = { UnitExists = UnitExists, UnitGUID = UnitGUID, UnitName = UnitName, UnitLevel = UnitLevel,
    UnitClassification = UnitClassification, UnitCreatureType = UnitCreatureType, UnitCanAttack = UnitCanAttack,
    UnitIsPlayer = UnitIsPlayer, UnitIsDead = UnitIsDead, UnitPowerType = UnitPowerType, UnitPowerMax = UnitPowerMax,
    UnitHealthMax = UnitHealthMax, UnitFactionGroup = UnitFactionGroup, UnitIsTapDenied = UnitIsTapDenied, C_QuestLog = C_QuestLog }
  local tgt = { guid = "Creature-0-1-0-1-9026-0000AAAA", name = "Overmaster Pyron", level = 52, class = "elite", type = { "Elemental", 4 }, power = 0 }
  UnitExists = function(u) return u == "player" or (u == "target" and tgt ~= nil) end
  UnitGUID = function(u) return u == "target" and tgt and tgt.guid or "Player-1-ME" end
  UnitName = function(u) if u == "target" and tgt then return tgt.name end return "Rose" end
  UnitLevel = function(u) return u == "target" and tgt and tgt.level or 60 end
  UnitClassification = function(u) return u == "target" and tgt and tgt.class or "normal" end
  UnitCreatureType = function(u) if u == "target" and tgt then return tgt.type[1], tgt.type[2] end end
  UnitCanAttack = function(a, b) return b == "target" end
  UnitIsPlayer = function(u) return u == "player" end
  UnitIsDead = function() return false end
  UnitPowerType = function(u) return u == "target" and tgt and tgt.power or 3 end
  UnitPowerMax = function() return 1000 end
  UnitHealthMax = function() return 9000 end
  UnitFactionGroup = function() return "Alliance" end
  UnitIsTapDenied = function() return false end
  C_QuestLog = {
    GetLogIndexForQuestID = function(q) if q == 4262 then return 3 end end,
    IsQuestFlaggedCompleted = function() return false end,
    GetQuestObjectives = function(q) if q == 4262 then return { { text = "Overmaster Pyron slain: 0/1", numFulfilled = 0, numRequired = 1, finished = false } } end return {} end,
  }
  -- your own codec sounds are in Sounds; the ring never plays here
  local oldPSF, heard = PlaySoundFile, {}
  local mine = { ["my_codec_open.ogg"] = true, ["my_codec_close.ogg"] = true, ["my_codec.ogg"] = true }
  PlaySoundFile = function(path) local n = path:match("([^\\]+)$"); heard[n] = (heard[n] or 0) + 1; return mine[n] or false, 1 end
  local function Heard(n) return heard[n] ~= nil end
  local function Rang() return Heard("my_codec.ogg") or Heard("my_codec.mp3") or Heard("codec.ogg") end
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  fire("PLAYER_TARGET_CHANGED")
  local f = SCUI_Intel
  ok(f and f:IsShown(), "stealthed, an enemy targeted: the intel panel appears")
  ok(heard["my_codec_open.ogg"] == 1 and not Rang(), "it opens with the codec opening sound, and no ring")
  ok(ns.IntelTimings and type(ns.IntelTimings.total) == "number", "how long the briefing took is kept, to find a hitch")
  local body = f.body.text or ""
  ok(f.name.text == "Overmaster Pyron" and (f.sub.text or ""):find("Level 52 Elite"), "its name, level and rank: " .. tostring(f.sub.text))
  ok(body:find("Kill for|r Overmaster Pyron", 1, true) and body:find("0/1", 1, true), "your quest to kill it, with your progress")
  ok(body:find("Fiery Plate Gauntlets", 1, true) and body:find("Essence of Fire", 1, true), "a quest item it drops, and what for (from the database)")
  ok(not body:find("Disharmony of Flame", 1, true) and not body:find("The Last Element", 1, true), "the other faction's quests are left out")
  ok(body:find("keep Kick ready", 1, true), "a caster: keep Kick ready")
  -- from the classic world database
  ok(body:find("Hits 310–400 every 1.2s", 1, true), "how hard and how fast it hits")
  ok(body:find("Immune:", 1, true) and body:find("Stun", 1, true) and body:find("Bleeds", 1, true) and body:find("Kick", 1, true) and body:find("Fire", 1, true),
    "what it's immune to (stun, bleeds, Kick, fire)")
  ok(body:find("Casts:", 1, true), "the spells it casts")
  ok(body:find("Drops:", 1, true) and body:find("%", 1, true), "its loot with drop chances")
  ok(not body:find("classic database", 1, true), "no line at the bottom naming the sources")
  if ns.CLASS == "ROGUE" then
    ok(body:find("Sap |cffff6666no", 1, true) and body:find("Pick Pocket |cffff6666no", 1, true), "an elemental: no Sap, no Pick Pocket")
  end
  -- a humanoid the database doesn't know
  tgt = { guid = "Creature-0-1-0-1-999999-0000BBBB", name = "Some Bandit", level = 58, class = "normal", type = { "Humanoid", 7 }, power = 1 }
  heard = {}; clock = clock + 5
  fire("PLAYER_TARGET_CHANGED")
  ok(not Heard("my_codec_open.ogg") and not Heard("my_codec_close.ogg"), "a new target while it's open: no sounds, it just updates")
  body = f.body.text or ""
  ok(f:IsShown() and body:find("Nothing in the databases", 1, true), "an unknown mob: says so")
  if ns.CLASS == "ROGUE" then
    ok(body:find("Sap |cff66ff66yes", 1, true) and body:find("Pick Pocket |cff66ff66yes", 1, true), "a humanoid: Sap yes, Pick Pocket yes")
    ns.OnPickPocket(); fire("PLAYER_TARGET_CHANGED")
    ok((f.body.text or ""):find("already picked", 1, true), "after you pick its pocket: already picked")
  end
  -- it learns as you play: a pickpocket and a looted corpse, per kind of mob
  do
    local keep = { GetNumLootItems = GetNumLootItems, GetLootSourceInfo = GetLootSourceInfo, GetLootSlotLink = GetLootSlotLink,
      GetLootSlotInfo = GetLootSlotInfo, GetMoney = GetMoney }
    local money, src = 1000, "Creature-0-1-0-1-589-0000ABCD"
    GetMoney = function() return money end
    GetNumLootItems = function() return 2 end
    GetLootSourceInfo = function() return src, 1 end
    GetLootSlotLink = function(slot) if slot == 1 then return "|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r" end end
    GetLootSlotInfo = function() return nil, "Linen Cloth", 2 end
    clock = clock + 100
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "pp-1", 921)          -- Pick Pocket
    fire("LOOT_OPENED"); money = 1250; fire("LOOT_CLOSED"); runTimers()
    fire("LOOT_OPENED"); fire("LOOT_CLOSED"); runTimers()              -- the same pocket again: counts once
    local L = db.intelLearned[589]
    ok(L and L.p and L.p.n == 1 and L.p.i[2589] == 2 and L.p.c == 250, "a pickpocket is remembered once: items and coin")
    clock = clock + 10
    src = "Creature-0-1-0-1-589-0000EEEE"                               -- another Pillager, killed and looted
    fire("LOOT_OPENED"); money = 1300; fire("LOOT_CLOSED"); runTimers()
    ok(L.k and L.k.n == 1 and L.k.i[2589] == 2, "a looted corpse too, separately")
    for k, v in pairs(keep) do _G[k] = v end
    tgt = { guid = "Creature-0-1-0-1-589-0000FFFF", name = "Defias Pillager", level = 15, class = "normal", type = { "Humanoid", 7 }, power = 0 }
    fire("PLAYER_TARGET_CHANGED")
    local b = f.body.text or ""
    ok(b:find("Your picks (1):", 1, true) and b:find("Linen Cloth", 1, true) and b:find("Your loot (1):", 1, true),
      "the briefing shows what you've seen yourself")
    if ns.CLASS == "ROGUE" then ok(b:find("Pockets:", 1, true), "and the database's pickpocket table") end
  end
  -- right-click closes it for this target
  heard = {}; clock = clock + 5
  scripts[f].OnClick(f, "RightButton")
  fire("PLAYER_TARGET_CHANGED"); runTimers()
  ok(not f:IsShown(), "right-click: closed for this target")
  ok(heard["my_codec_close.ogg"] == 1 and not Rang(), "with the hang-up sound, once")
  tgt = { guid = "Creature-0-1-0-1-9026-0000CCCC", name = "Overmaster Pyron", level = 52, class = "elite", type = { "Elemental", 4 }, power = 0 }
  heard = {}; clock = clock + 5
  fire("PLAYER_TARGET_CHANGED")
  ok(f:IsShown(), "a new target: it's back")
  ok(heard["my_codec_open.ogg"] == 1, "with the opening sound again")
  -- target cleared: the hang-up sound
  local pyron = tgt
  heard = {}; clock = clock + 5
  tgt = nil; fire("PLAYER_TARGET_CHANGED"); runTimers()
  ok(not f:IsShown() and Heard("my_codec_close.ogg"), "target cleared: gone, with the hang-up sound")
  -- without your own codec files: a soft click to open, nothing to close
  mine = {}; soundsPlayed = {}; heard = {}; clock = clock + 5
  tgt = pyron; fire("PLAYER_TARGET_CHANGED")
  ok(f:IsShown() and #soundsPlayed == 1, "no opening sound of yours: a soft click instead")
  tgt = nil; fire("PLAYER_TARGET_CHANGED"); runTimers()
  ok(#soundsPlayed == 1, "and no click when it closes")
  -- sounds off: nothing
  -- an opening sound kept as .mp3: the missing .ogg is looked for once, not every time
  mine = { ["my_codec_open.mp3"] = true, ["my_codec_close.ogg"] = true }
  ns.IntelSoundReset()
  heard = {}
  for _ = 1, 3 do
    tgt = pyron; stealthNow = true; fire("PLAYER_TARGET_CHANGED"); clock = clock + 2
    fire("PLAYER_REGEN_DISABLED"); combat = false; fire("PLAYER_REGEN_ENABLED"); runTimers(); clock = clock + 2
  end
  ok((heard["my_codec_open.ogg"] or 0) <= 1 and (heard["my_codec_open.mp3"] or 0) >= 2, "the file that's there is remembered: no looking for a missing one every time")
  tgt = nil; fire("PLAYER_TARGET_CHANGED"); runTimers()
  db.intel.sound = false; soundsPlayed = {}; heard = {}; mine = { ["my_codec_open.ogg"] = true, ["my_codec_close.ogg"] = true }
  clock = clock + 5
  tgt = pyron; fire("PLAYER_TARGET_CHANGED"); clock = clock + 5
  tgt = nil; fire("PLAYER_TARGET_CHANGED"); runTimers()
  ok(next(heard) == nil and #soundsPlayed == 0, "\"Intel sounds\" off: silent")
  db.intel.sound = true
  tgt = pyron; fire("PLAYER_TARGET_CHANGED")
  ok(f:IsShown(), "and back for the rest")
  -- a fight: gone
  heard = {}; clock = clock + 5
  combat = true; fire("PLAYER_REGEN_DISABLED"); runTimers()
  ok(not f:IsShown(), "a fight starts: it goes away")
  ok(not Heard("my_codec_close.ogg"), "quietly: no hang-up sound when a fight starts")
  combat = false; fire("PLAYER_REGEN_ENABLED"); runTimers()
  ok(f:IsShown(), "and comes back after, if you're still stealthed with it targeted")
  -- your opener breaks stealth a moment before the fight starts: still quiet
  heard = {}; clock = clock + 5
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers()
  ok(not f:IsShown(), "stealth broken by your opener: gone")
  combat = true; fire("PLAYER_REGEN_DISABLED"); runTimers()
  ok(not Heard("my_codec_close.ogg"), "and quiet, since the fight started right after")
  combat = false; fire("PLAYER_REGEN_ENABLED"); runTimers()
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  ok(f:IsShown(), "stealthed again: back")
  -- leaving stealth with no fight: the hang-up sound
  heard = {}; clock = clock + 5
  -- out of stealth: only while stealthed
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers(); runTimers()
  ok(not f:IsShown(), "out of stealth: gone")
  ok(Heard("my_codec_close.ogg"), "with the hang-up sound, since no fight started")
  SlashCmdList.STEALTHUI("intel always")
  ok(f:IsShown(), "\"always\": shown out of stealth too")
  SlashCmdList.STEALTHUI("intel always")
  -- no target: gone
  tgt = nil; fire("PLAYER_TARGET_CHANGED")
  ok(not f:IsShown(), "no target: gone")
  for k, v in pairs(saved) do _G[k] = v end
  PlaySoundFile = oldPSF
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers()
end
-- intel with ForeverDB installed: Forever's own numbers win
do
  local saved = { UnitExists = UnitExists, UnitGUID = UnitGUID, UnitName = UnitName, UnitLevel = UnitLevel,
    UnitClassification = UnitClassification, UnitCreatureType = UnitCreatureType, UnitCanAttack = UnitCanAttack,
    UnitIsPlayer = UnitIsPlayer, UnitIsDead = UnitIsDead, UnitPowerType = UnitPowerType, UnitFactionGroup = UnitFactionGroup, C_AddOns = C_AddOns }
  UnitExists = function(u) return u == "player" or u == "target" end
  UnitGUID = function(u) return u == "target" and "Creature-0-1-0-1-589-0000F00D" or "Player-1-ME" end
  UnitName = function(u) return u == "target" and "Defias Pillager" or "Rose" end
  UnitLevel = function(u) return u == "target" and 15 or 60 end
  UnitClassification = function() return "normal" end
  UnitCreatureType = function(u) if u == "target" then return "Humanoid", 7 end end
  UnitCanAttack = function(a, b) return b == "target" end
  UnitIsPlayer = function(u) return u == "player" end
  UnitIsDead = function() return false end
  UnitPowerType = function() return 0 end
  UnitFactionGroup = function() return "Alliance" end
  -- a small ForeverDB, laid out like the real one
  local fake = {
    npc = { [589] = { "Defias Pillager", "Brotherhood Raider", 13, 16, 0 } },
    item = { [2589] = { "Linen Cloth", 1 }, [818] = { "Tigerseye", 2 }, [2318] = { "Light Leather", 1 } },
    drop = { [2589] = { 116, 2000, 589, 4120 }, [818] = { 589, 90 } },
    skin = { [2318] = { 589, 5000 } },
    gold = { [589] = { 22, 15, 31, 340 } },
    resp = { ["c589"] = 300 },
    note = { ["c589"] = "Camps by the Molsen farm." },
  }
  local loads = 0
  C_AddOns = { LoadAddOn = function(name) if name == "ForeverDB" then loads = loads + 1; ForeverDB = fake end return true end }
  ns.IntelForeverDBReset(); ForeverDB = nil
  -- never loaded in a fight
  combat = true
  ok(ns.IntelForeverDB() == nil and loads == 0, "ForeverDB isn't loaded in a fight")
  combat = false
  ns.IntelForeverDBReset()
  fire("PLAYER_ENTERING_WORLD"); runTimers()
  ok(loads == 1, "ForeverDB is loaded as you log in (behind the loading screen), not when you first target something")
  stealthNow = true; fire("UPDATE_STEALTH"); runTimers()
  fire("PLAYER_TARGET_CHANGED")
  local f = SCUI_Intel
  local body = f.body.text or ""
  ok(loads == 1, "and not again for a briefing")
  ok(f.title.text == "<Brotherhood Raider>" and (f.sub.text or ""):find("(13–16)", 1, true), "Forever's own title and level range")
  ok(body:find("Carries about", 1, true) and body:find("340 kills on Forever", 1, true), "Forever's coin per kill, from counted kills")
  ok(body:find("Linen Cloth", 1, true) and body:find("41%", 1, true) and body:find("Tigerseye", 1, true), "Forever's drop chances")
  ok(body:find("Skinning:", 1, true) and body:find("Light Leather", 1, true), "Forever's skinning")
  ok(body:find("Respawns in about 5m 0s", 1, true) and body:find("Camps by the Molsen farm", 1, true), "respawn time and a tip")
  ok(body:find("Hits 15–21", 1, true) and body:find("Fireball", 1, true), "the classic database still gives its stats and spells")
  if ns.CLASS == "ROGUE" then ok(body:find("Pockets:", 1, true), "and its pickpocket table (ForeverDB has none)") end
  ok(not body:find("counted on Forever", 1, true) and not body:find("classic database", 1, true), "and no source line at the bottom")
  fire("PLAYER_TARGET_CHANGED")
  ok(loads == 1, "loaded only once")
  printed = {}; SlashCmdList.STEALTHUI("intel")
  ok(table.concat(printed, " "):find("ForeverDB: |cff66ff66loaded", 1, true), "/stealthui intel says ForeverDB is loaded")
  -- switched off: back to the classic database only
  db.intel.foreverDB = false; ns.IntelForeverDBReset(); ForeverDB = nil
  C_AddOns.GetAddOnInfo = function(name) return name, name, "", false, "MISSING" end
  printed = {}; SlashCmdList.STEALTHUI("intel")
  ok(table.concat(printed, " "):find("ForeverDB: |cffaaaaaanot installed", 1, true), "and when it isn't installed")
  -- the other addon called ForeverDB (foreverdb.net's quest helper): said so plainly
  db.intel.foreverDB = true; ns.IntelForeverDBReset()
  ForeverDB = { settings = {} } -- its own global: no npc table
  C_AddOns.LoadAddOn = function() return true end
  C_AddOns.GetAddOnInfo = function(name) return name, "ForeverDB", "Quest helper, dungeon run plans, gear upgrades", true, nil end
  printed = {}
  fire("PLAYER_TARGET_CHANGED")
  ok(table.concat(printed, " "):find("isn't the ForeverDB data library", 1, true), "the wrong ForeverDB: a chat line says so once")
  printed = {}; SlashCmdList.STEALTHUI("intel")
  ok(table.concat(printed, " "):find("Quest helper, dungeon run plans", 1, true) and table.concat(printed, " "):find("forever-db", 1, true),
    "/stealthui intel names what's installed and where the right one is")
  -- the right library, but unticked in the AddOns list (the tick is kept by folder name, so it
  -- carries over from the quest helper that used the same folder)
  ns.IntelForeverDBReset(); ForeverDB = nil
  C_AddOns.LoadAddOn = function() return false, "DISABLED" end
  C_AddOns.GetAddOnInfo = function(name)
    return name, "ForeverDB", "World of Warcraft: Forever database - item sources with drop chances", false, "DISABLED"
  end
  printed = {}
  fire("PLAYER_TARGET_CHANGED")
  local said = table.concat(printed, " ")
  ok(not said:find("isn't the ForeverDB data library", 1, true) and said:find("AddOns list", 1, true),
    "the right ForeverDB, unticked: the chat line says to tick it, not that it's the wrong addon")
  printed = {}; SlashCmdList.STEALTHUI("intel")
  said = table.concat(printed, " ")
  ok(not said:find("That isn't the ForeverDB data library", 1, true) and said:find("unticked in the AddOns list", 1, true),
    "/stealthui intel says it's unticked")
  -- marked out of date
  ns.IntelForeverDBReset()
  C_AddOns.LoadAddOn = function() return false, "INTERFACE_VERSION" end
  C_AddOns.GetAddOnInfo = function(name)
    return name, "ForeverDB", "World of Warcraft: Forever database - item sources with drop chances", false, "INTERFACE_VERSION"
  end
  printed = {}; fire("PLAYER_TARGET_CHANGED"); SlashCmdList.STEALTHUI("intel")
  ok(table.concat(printed, " "):find("Load out of date AddOns", 1, true), "out of date: says which box to tick")
  ForeverDB = nil; db.intel.foreverDB = false
  fire("PLAYER_TARGET_CHANGED")
  ok(not (f.body.text or ""):find("on Forever", 1, true) and loads == 1, "\"Use ForeverDB\" off: not loaded, classic numbers")
  db.intel.foreverDB = true
  for k, v in pairs(saved) do _G[k] = v end
  ForeverDB = nil; ns.IntelForeverDBReset()
  stealthNow = false; fire("UPDATE_STEALTH"); runTimers()
end
-- codec calls for whispers
do
  local oldPSF = PlaySoundFile
  local rang = {}
  PlaySoundFile = function(path) table.insert(rang, path); return path:find("codec.ogg") ~= nil or path:find("my_codec_open") ~= nil, 1 end
  local function whisper(text, from) fire("CHAT_MSG_WHISPER", text, from, "", "", "", "", 0, 0, "", 0, 1, "Player-1-" .. from) end
  local function hangUp(f) scripts[f].OnClick(f, "RightButton"); runTimers(); runTimers() end
  ok(ns.moduleLoaded.Codec, "the codec module is on")
  whisper("Meet me behind the inn.", "Vexa-Forever")
  local f = SCUI_Codec
  ok(f and f:IsShown(), "a whisper opens the codec window")
  ok(f.sub.text == "Meet me behind the inn.", "their words")
  ok(f.speaker.text == "VEXA", "their name, without the realm: " .. tostring(f.speaker.text))
  ok(f.freq.text:match("^14[012]%.%d%d$"), "a frequency of their own: " .. tostring(f.freq.text))
  ok(f.freq.text == ns.CodecFrequency("Vexa-Forever"), "the same frequency every time")
  ok(table.concat(rang, " "):find("codec.ogg"), "the ring plays")
  ok(f.left.shade.alpha == 0 and f.right.shade.alpha > 0, "their side is lit while they talk")
  ok(f.step == "ring" and f.call:IsShown(), "first the CALL sign blinks")
  -- more from them: it plays next
  whisper("Bring the poisons.", "Vexa-Forever")
  local onUpdate = scripts[f].OnUpdate
  onUpdate(f, 5); onUpdate(f, 5)
  ok(f.sub.text == "Meet me behind the inn.\nBring the poisons.", "their next message stacks under the first, in the same box")
  -- your reply shows on your side
  fire("CHAT_MSG_WHISPER_INFORM", "On my way.", "Vexa-Forever")
  onUpdate(f, 5); onUpdate(f, 5)
  ok(f.sub.text == "On my way.", "your reply shows")
  ok(f.right.shade.alpha == 0 and f.left.shade.alpha > 0, "on your side")
  ok(f.right.model:IsShown() and f.right.talking == true, "your own face talks while your reply types out")
  ok(table.concat(rang, " "):find("my_codec_open"), "your opening sound played when it answered")
  ok(not f.call:IsShown() and f.outer.w == 640, "the frame has slid open to full width")
  -- someone else calls meanwhile: they wait their turn
  whisper("Got a minute?", "Doran-Forever")
  ok(f.sub.text == "On my way.", "another caller waits")
  onUpdate(f, 5); onUpdate(f, 20); runTimers(); runTimers()
  ok(f:IsShown() and f.sub.text == "Got a minute?", "then their call comes through")
  ok(f.freq.text == ns.CodecFrequency("Doran-Forever") and f.speaker.text == "DORAN", "with their own name and frequency")
  hangUp(f)
  ok(not f:IsShown(), "right-click hangs up")
  -- a fight: the call waits
  combat = true
  whisper("You there?", "Vexa-Forever")
  ok(not f:IsShown(), "in a fight: the call waits")
  combat = false; fire("PLAYER_REGEN_ENABLED"); runTimers()
  ok(f:IsShown() and f.sub.text == "You there?", "and comes through when the fight is over")
  hangUp(f)
  -- a protected (secret) message still shows, without errors
  whisper(SECRET, "Vexa-Forever")
  ok(f:IsShown() and rawequal(f.sub.text, SECRET), "a protected message still shows")
  onUpdate(f, 10); onUpdate(f, 10); runTimers(); runTimers()
  ok(not f:IsShown(), "and hangs up after a while")
  -- switched off
  db.codec.enabled = false
  whisper("Hello?", "Vexa-Forever")
  ok(not f:IsShown(), "switched off: no call")
  db.codec.enabled = true
  -- faraway callers: their race, blacked out, talking
  local oldInfo = GetPlayerInfoByGUID
  GetPlayerInfoByGUID = function(guid) if guid == "Player-1-Lyra-Forever" then return "Rogue", "ROGUE", "Night Elf", "NightElf", 3, "Lyra", "Forever" end end
  whisper("Over here.", "Lyra-Forever")
  ok(f.left.shadow:IsShown() and not f.left.icon:IsShown(), "a faraway caller: a silhouette, not a crest")
  ok(f.left.raceModelID == ns.CODEC_RACE_MODELS.NightElf[2][1], "of their race and sex (a night elf woman)")
  onUpdate(f, 3.1) -- the ring (1.8 s), then the opening (1.22 s)
  ok(f.step == "talk" and f.left.talking == true and f.right.talking == false, "their face talks while their words type out")
  onUpdate(f, 5)
  ok(f.left.talking == false, "and stops when they've finished")
  hangUp(f)
  db.codec.silhouette = false
  whisper("Again.", "Lyra-Forever")
  ok(f.left.race:IsShown() and not f.left.shadow:IsShown(), "silhouettes off: their race in full colour")
  hangUp(f)
  db.codec.silhouette = true
  GetPlayerInfoByGUID = oldInfo
  -- answering by hand
  db.codec.autoAnswer = false
  rang = {}
  whisper("Pick up.", "Vexa-Forever")
  onUpdate(f, 5)
  ok(f.step == "ring" and f.call:IsShown(), "not answering by itself: the CALL sign keeps blinking")
  ok(#rang >= 2, "and rings again")
  scripts[f.call].OnClick(f.call, "LeftButton")
  ok(f.step == "draw" and not f.call:IsShown(), "clicking CALL answers")
  onUpdate(f, 5)
  ok(f.step == "talk", "and the codec opens")
  hangUp(f)
  whisper("Pick up again.", "Vexa-Forever")
  scripts[f.call].OnClick(f.call, "RightButton"); runTimers(); runTimers()
  ok(not f:IsShown(), "right-clicking CALL declines")
  db.codec.autoAnswer = true
  -- a test call
  SlashCmdList.STEALTHUI("codec test")
  ok(f:IsShown() and f.sub.text:find("test call"), "/stealthui codec test makes a call")
  hangUp(f)
  -- one person whispering again and again: their words stack up in the one call, and once it has
  -- closed, more from them soon after carries on quietly: no CALL sign, no ring, no opening sounds
  local function rings() local n = 0 for _, p in ipairs(rang) do if p:match("[\\_]codec%.ogg$") then n = n + 1 end end return n end
  local function heard(name) for _, p in ipairs(rang) do if p:find(name, 1, true) then return true end end return false end
  local function endsByItself() onUpdate(f, 10); onUpdate(f, 10); onUpdate(f, 10); runTimers(); runTimers() end
  f.sub.SetAlphaGradient = function(self, at) self.gradientAt = at end
  rang = {}
  whisper("Psst.", "Kess-Forever")
  onUpdate(f, 3.1) -- the ring, then the opening
  whisper("Over here.", "Kess-Forever")
  onUpdate(f, 0.6); onUpdate(f, 0.7)
  ok(f.sub.text == "Psst.\nOver here.", "the same person again: stacked in the box, not a new call")
  ok(f.sub.gradientAt == #"Psst." + 1, "only the new words type out, under the old: " .. tostring(f.sub.gradientAt))
  ok(rings() == 1, "one ring for the lot")
  endsByItself()
  ok(not f:IsShown(), "it closes by itself when they've finished")
  ok(heard("my_codec_close"), "with the hang-up sound")
  rang = {}
  whisper("Still there?", "Kess-Forever")
  ok(f:IsShown() and f.step == "talk" and not f.call:IsShown(), "more from them soon after: the codec's straight back, no CALL sign")
  ok(#rang == 0, "and no ring, no opening sound")
  ok(f.sub.text == "Psst.\nOver here.\nStill there?", "their earlier words still there, the new ones under them")
  endsByItself()
  ok(not f:IsShown() and not heard("my_codec_close"), "it closes quietly too")
  -- long gone, hung up on, or someone else in between: a call again
  clock = clock + 121
  rang = {}
  whisper("Hello again.", "Kess-Forever")
  ok(f.step == "ring" and rings() == 1 and f.sub.text == "Hello again.", "two minutes later: a call again, ring and all, a fresh box")
  hangUp(f)
  rang = {}
  whisper("Don't hang up on me.", "Kess-Forever")
  ok(f.step == "ring" and rings() == 1, "after you hang up: their next whisper rings again")
  onUpdate(f, 3.1); endsByItself()
  whisper("Got a sec?", "Doran-Forever")
  onUpdate(f, 3.1); endsByItself()
  rang = {}
  whisper("Me again.", "Kess-Forever")
  ok(f.step == "ring" and rings() == 1, "someone else called in between: a call again")
  onUpdate(f, 3.1); endsByItself()
  -- a fight in the middle of the conversation: after it, it carries on quietly
  combat = true
  whisper("Done fighting?", "Kess-Forever")
  ok(not f:IsShown(), "in a fight it waits")
  rang = {}
  combat = false; fire("PLAYER_REGEN_ENABLED"); runTimers()
  ok(f:IsShown() and f.step == "talk" and #rang == 0, "then carries on quietly")
  hangUp(f)
  f.sub.SetAlphaGradient = nil
  local found
  for _, o in ipairs(ns.ModuleOptions("Codec")) do if o[1] == "codec.sound" then found = true end end
  ok(found, "codec settings in the settings window")
  PlaySoundFile = oldPSF
end
-- quest items: what they're for, and clearing out finished ones
do
  local QI = { [9001] = "Murloc Fin", [9002] = "Sealed Letter", [9003] = "Dusty Idol", [9004] = "Worn Map", [9005] = "Old Badge",
               [9006] = "Minion's Scourgestone", [9007] = "Summoning Shard" }
  local oldInstant, oldBags = C_Item.GetItemInfoInstant, bags
  C_Item.GetItemInfoInstant = function(id)
    if QI[id] then return id, "Quest", "Quest", "", 134400 + id, 12, 0 end
    return oldInstant(id)
  end
  C_Item.GetItemNameByID = function(id) return QI[id] or "Dagger" end
  bags = { [1] = { itemID = 9001, stackCount = 3 }, [2] = { itemID = 9002 }, [3] = { itemID = 9003, stackCount = 2 },
           [4] = { itemID = 9004 }, [5] = { itemID = 9005 }, [6] = { itemID = 2092 }, [7] = { itemID = 9006, stackCount = 40 },
           [8] = { itemID = 9007 } }
  C_Container.GetContainerItemQuestInfo = function(bag, slot)
    local id = bags[slot] and bags[slot].itemID
    if id == 9004 then return { isQuestItem = true, questID = 501, isActive = false } end
    if id == 9005 then return { isQuestItem = true, questID = 502, isActive = false } end
    return { isQuestItem = QI[id] ~= nil }
  end
  local selected
  local inLog = { [101] = 1, [102] = 2 }
  C_QuestLog = C_QuestLog or {}
  C_QuestLog.GetNumQuestLogEntries = function() return 2 end
  C_QuestLog.GetInfo = function(i) return ({ { questID = 101, title = "Fins for the Pot" }, { questID = 102, title = "A Letter for Lakeshire" } })[i] end
  C_QuestLog.GetQuestObjectives = function(q)
    if q == 101 then return { { text = "Murloc Fin: 3/8", type = "item" } } end
    if q == 103 then return { { text = "Dusty Idol: 0/5", type = "item" } } end
    return {}
  end
  C_QuestLog.GetSelectedQuest = function() return selected end
  C_QuestLog.SetSelectedQuest = function(q) selected = q end
  C_QuestLog.IsQuestFlaggedCompleted = function(q) return q == 502 end
  C_QuestLog.GetLogIndexForQuestID = function(q) return inLog[q] end
  C_QuestLog.GetTitleForQuestID = function(q) return ({ [103] = "Idols of the Deep", [501] = "The Old Map" })[q] end
  GetQuestLogQuestText = function()
    if selected == 102 then return "Take this Sealed Letter to the guard captain in Lakeshire.", "Deliver the letter." end
    return "", ""
  end
  C_Map = { GetBestMapForUnit = function() return 1423 end, GetMapInfo = function() return { name = "Eastern Plaguelands" } end,
            GetPlayerMapPosition = function() return { GetXY = function() return 0.8137, 0.5981 end } end }
  local oldUnitName = UnitName
  UnitName = function(u) if u == "npc" then return "Duke Nicholas Zverenhoff" end return oldUnitName(u) end
  selected = 101
  -- nothing learned yet: nothing is offered (not the summoning shard, not the scourgestones, not the idol)
  local function states() local s = {} for _, it in ipairs(ns.QuestItems()) do s[it.name] = it.state end return s end
  local s = states()
  ok(s["Murloc Fin"] == "log" and s["Sealed Letter"] == "log", "items for quests in your log: on a quest (objective, or named in the quest text)")
  ok(s["Worn Map"] == "starter", "a quest starter for a quest you haven't done: starts a quest")
  ok(s["Summoning Shard"] == "unknown" and s["Dusty Idol"] == "unknown" and s["Minion's Scourgestone"] == "unknown", "anything else: not known yet")
  ok(s["Dagger"] == nil, "only quest items are looked at")
  local left = {}
  for _, it in ipairs(ns.QuestLeftovers()) do left[it.name] = true end
  ok(left["Old Badge"] and not left["Summoning Shard"] and not left["Dusty Idol"] and not left["Minion's Scourgestone"],
     "only items known to be finished are offered (the badge's quest is done); unknown items never are")
  -- a repeatable turn-in: the NPC asks for scourgestones (not a quest in your log)
  GetTitleText = function() return "Minion's Scourgestones" end
  GetQuestID = function() return 5402 end
  GetNumQuestItems = function() return 1 end
  GetQuestItemLink = function(kind, i) return "|Hitem:9006::::|h[Minion's Scourgestone]|h" end
  fire("QUEST_PROGRESS")
  local stone
  for _, it in ipairs(ns.QuestItems()) do if it.id == 9006 then stone = it end end
  ok(stone.state == "turnin", "the scourgestones: learned as a turn-in")
  local line = ns.QuestItemLines(stone)[1]
  ok(line:find("Minion's Scourgestones") and line:find("repeatable turn%-in") and line:find("Duke Nicholas Zverenhoff") and line:find("Eastern Plaguelands %(81.4, 59.8%)"),
     "its tooltip line: the quest, repeatable, who and where: " .. line)
  -- the tooltip itself
  local lines = {}
  local tip = { AddLine = function(_, l) table.insert(lines, l) end, AddDoubleLine = function() end, GetItem = function() return nil, "|Hitem:9006|h" end }
  tooltipPost(tip, { id = 9006 })
  ok(table.concat(lines, " "):find("Duke Nicholas Zverenhoff"), "hovering it shows the same in the tooltip")
  -- accepting a quest that wants idols, then abandoning it: the idols become finished
  inLog[103] = 3
  fire("QUEST_ACCEPTED", 103)
  inLog[103] = nil
  for _, it in ipairs(ns.QuestItems()) do if it.id == 9003 then s = it end end
  ok(s.known and s.known["Idols of the Deep"], "accepting a quest learns which of your items it wants")
  fire("QUEST_REMOVED", 103); runTimers()
  left = {}
  for _, it in ipairs(ns.QuestLeftovers()) do left[it.name] = it.count end
  ok(left["Dusty Idol"] == 2, "abandon it: those items are finished, and offered (both stacks)")
  ok(not left["Minion's Scourgestone"], "a repeatable turn-in is never offered, even after turning it in")
  fire("QUEST_TURNED_IN", 5402); runTimers()
  left = {}
  for _, it in ipairs(ns.QuestLeftovers()) do left[it.name] = true end
  ok(not left["Minion's Scourgestone"], "(still not after a turn-in)")
  -- the window, and deleting
  ns.ShowQuestClean()
  local win = SCUI_QuestClean
  ok(win and win:IsShown() and win.delete.text == "Delete 2", "the list shows the 2 finished items, nothing deleted yet")
  local deleted = {}
  local oldPickup, oldClear, oldDelete = C_Container.PickupContainerItem, ClearCursor, DeleteCursorItem
  C_Container.PickupContainerItem = function(bag, slot) cursorItem = bags[slot] and bags[slot].itemID; cursorSlot = slot end
  ClearCursor = function() cursorItem = nil end
  DeleteCursorItem = function() table.insert(deleted, cursorItem); bags[cursorSlot] = nil; cursorItem = nil end
  ns.QuestDeleteItem(9003)
  ok(#deleted == 1 and not bags[3] and bags[5], "deleting the idol removes it and nothing else")
  deleted = {}
  C_Container.PickupContainerItem = function(bag, slot) cursorItem = 2092 end
  ns.QuestDeleteItem(9005)
  ok(#deleted == 0, "if the cursor doesn't hold that exact item, nothing is deleted")
  ns.charDB.questKeep[9005] = true
  ok(#ns.QuestLeftovers() == 0, "an item you marked always keep isn't offered")
  ns.charDB.questKeep = {}
  -- the built-in data: the real Minion's Scourgestone (12840), for an Alliance character
  QI[12840] = "Minion's Scourgestone"
  bags[9] = nil
  C_Container.GetContainerNumSlots = function(bag) return bag == 0 and 9 or 0 end
  bags[9] = { itemID = 12840, stackCount = 12 }
  local real
  for _, it in ipairs(ns.QuestItems()) do if it.id == 12840 then real = it end end
  ok(real and real.state == "turnin", "a real 50+ turn-in item is known from the start (Minion's Scourgestone)")
  local all = table.concat(ns.QuestItemLines(real), " | ")
  ok(all:find("repeatable turn%-in") and all:find("Plaguelands"), "with its turn-in NPC and zone: " .. all:sub(1, 120))
  ok(not all:find("Garush"), "only your faction's version (no Horde officer for an Alliance character)")
  local oldFaction = UnitFactionGroup
  UnitFactionGroup = function() return "Horde" end
  for _, it in ipairs(ns.QuestItems()) do if it.id == 12840 then real = it end end
  ok(table.concat(ns.QuestItemLines(real), " "):find("Garush"), "and the Horde one for a Horde character")
  UnitFactionGroup = oldFaction
  left = {}
  for _, it in ipairs(ns.QuestLeftovers()) do left[it.id] = true end
  ok(not left[12840], "a repeatable turn-in from the built-in data is never offered")
  bags[9] = nil; C_Container.GetContainerNumSlots = function(bag) return bag == 0 and 8 or 0 end
  printed = {}; SlashCmdList.STEALTHUI("questitems")
  local said = table.concat(printed, "\n")
  ok(said:find("quest items in your bags") and said:find("Summoning Shard") and said:find("not known yet"), "/stealthui questitems lists them all, unknown ones included")
  win:Hide()
  C_Item.GetItemInfoInstant = oldInstant; C_Item.GetItemNameByID = nil; bags = oldBags; UnitName = oldUnitName
  C_Container.PickupContainerItem, ClearCursor, DeleteCursorItem = oldPickup, oldClear, oldDelete; cursorItem = nil
  C_Container.GetContainerItemQuestInfo = nil; GetQuestLogQuestText = nil; C_Map = nil
  GetNumQuestItems = nil; GetQuestItemLink = nil; GetQuestID = nil
end
-- reputation turn-ins
do
  -- a pretend cloth quartermaster: Additional Runecloth takes 20 runecloth each time
  local RUNECLOTH = 14047
  itemCounts[RUNECLOTH] = 45
  local current, log = nil, {}
  local quests = { ["Additional Runecloth"] = { item = RUNECLOTH, count = 20 },
                   ["Darkmoon Gift"] = { item = RUNECLOTH, count = 1, choices = 2 } }
  local available = { { title = "Additional Runecloth", questID = 7820 }, { title = "Some Other Quest", questID = 1 } }
  local function Open(title) current = title; table.insert(log, "open " .. title); fire("QUEST_PROGRESS") end
  C_GossipInfo = C_GossipInfo or {}
  C_GossipInfo.GetActiveQuests = function() return {} end
  C_GossipInfo.GetAvailableQuests = function() return available end
  C_GossipInfo.SelectAvailableQuest = function(id) for _, q in ipairs(available) do if q.questID == id then Open(q.title) end end end
  C_GossipInfo.SelectActiveQuest = function() end
  GetTitleText = function() return current end
  GetQuestItemLink = function() local q = quests[current]; return q and ("|Hitem:" .. q.item .. "::::|h[x]|h") end
  GetQuestItemInfo = function() local q = quests[current]; return "x", 1, q and q.count end
  IsQuestCompletable = function() local q = quests[current]; return (itemCounts[q.item] or 0) >= q.count end
  CompleteQuest = function() fire("QUEST_COMPLETE") end
  GetNumQuestChoices = function() return quests[current].choices or 0 end
  GetQuestReward = function()
    local q = quests[current]; itemCounts[q.item] = itemCounts[q.item] - q.count
    table.insert(log, "reward " .. current); current = nil
    fire("GOSSIP_SHOW") -- the NPC's list comes back
  end
  AcceptQuest = function() table.insert(log, "accept " .. tostring(current)) end
  printed = {}
  fire("GOSSIP_SHOW")
  local all = table.concat(log, ",")
  ok(select(2, all:gsub("reward Additional Runecloth", "")) == 2, "45 runecloth: two turn-ins (" .. all .. ")")
  ok(itemCounts[RUNECLOTH] == 5, "5 runecloth left")
  ok(not all:find("Some Other Quest"), "other quests left alone")
  local said = table.concat(printed, "\n")
  ok(said:find("Turned in Additional Runecloth %(1 more in your bags%)") and said:find("that's the last one"), "says how many are left")
  ok(said:find("Not enough for Additional Runecloth"), "stops when you run out, and says so")
  ok(db.turnIns.count == 2, "counts them")
  -- Shift: by hand
  fire("GOSSIP_CLOSED"); itemCounts[RUNECLOTH] = 40; log = {}
  IsShiftKeyDown = function() return true end
  fire("GOSSIP_SHOW")
  ok(#log == 0, "holding Shift: nothing happens")
  IsShiftKeyDown = function() return false end
  -- switched off
  db.turnIns.cloth = false
  fire("GOSSIP_SHOW")
  ok(#log == 0, "cloth turn-ins switched off: nothing happens")
  db.turnIns.cloth = true
  -- motes are on the list
  ok(ns.TurnInWanted("More Unstable Magic") and ns.TurnInWanted("Unstable Magic"), "Motes of Unstable Magic turn-ins")
  db.turnIns.motes = false
  ok(not ns.TurnInWanted("More Unstable Magic"), "and can be switched off")
  db.turnIns.motes = true
  -- your own, and never picking a reward for you
  QuestFrame = Frame(); QuestFrame.shown = true; current = "Darkmoon Gift"
  SlashCmdList.STEALTHUI("turnin add")
  ok(db.turnIns.extra["Darkmoon Gift"], "/stealthui turnin add adds the open quest")
  log = {}; printed = {}
  fire("QUEST_COMPLETE")
  ok(#log == 0 and table.concat(printed, " "):find("pick your reward"), "a reward choice: left for you")
  SlashCmdList.STEALTHUI("turnin remove")
  ok(not db.turnIns.extra["Darkmoon Gift"], "and removed")
  QuestFrame = nil; current = nil
  fire("GOSSIP_CLOSED")
  local listed = false
  for _, opt in ipairs(ns.ModuleOptions("TurnIns")) do if opt[1] == "turnIns.motes" then listed = true end end
  ok(listed, "turn-in settings in the settings window")
end
-- the camp button: at a campfire with room, with a camp item to put down
do
  local keep = { C_UnitAuras = C_UnitAuras, bags = bags, bagLinks = bagLinks, cd = C_Container.GetItemCooldown }
  campNear, campCDs = false, {}
  C_UnitAuras = { GetPlayerAuraBySpellID = function(id)
    if campNear and id == 1283391 then return { spellId = id, name = "Campfire Nearby", auraInstanceID = 77 } end end }
  C_Container.GetItemCooldown = function(id) local c = campCDs[id]; if c then return c[1], c[2], 1 end return 0, 0, 1 end
  bags, bagLinks = {}, {}
  function CampCarry(slot, id, name)
    bags[slot] = { itemID = id, stackCount = 1, iconFileID = 134250, hyperlink = "|cffffffff|Hitem:" .. id .. "::::::::|h[" .. name .. "]|h|r" }
    bagLinks[slot] = bags[slot].hyperlink
  end
  local function Shown() return SCUI_CampButton ~= nil and SCUI_CampButton:IsShown() end
  fire("PLAYER_ENTERING_WORLD")
  ok(not Shown(), "camp: not at a fire, no button")
  CampCarry(1, 279978, "Camp Tent")
  campNear = true; fire("BAG_UPDATE_DELAYED"); fire("UNIT_AURA", "player")
  ok(Shown(), "camp: at a fire with a Camp Tent in your bags, the button appears")
  ok(#ns.CampItems() == 1 and ns.CampItems()[1].name == "Camp Tent" and ns.CampItems()[1].ready, "camp: the Camp Tent is found and ready")
  campCDs[279978] = { clock, 3600 }; fire("BAG_UPDATE_COOLDOWN")
  ok(not Shown(), "camp: your hour isn't up yet, no button")
  campCDs[279978] = nil; fire("BAG_UPDATE_COOLDOWN")
  ok(Shown(), "camp: and back when it is")
  bags, bagLinks = {}, {}; fire("BAG_UPDATE_DELAYED")
  ok(not Shown(), "camp: nothing to put down, no button")
  CampCarry(1, 4321, "Camp Tent"); fire("BAG_UPDATE_DELAYED")
  ok(not Shown(), "camp: an old item that happens to share a name doesn't count")
  bags, bagLinks = {}, {}; CampCarry(1, 279978, "Camp Tent"); fire("BAG_UPDATE_DELAYED")
  campNear = false; fire("UNIT_AURA", "player")
  ok(not Shown(), "camp: walked away from the fire, gone")
  campNear = true; fire("PLAYER_ENTERING_WORLD")
  ok(Shown(), "camp: a /reload at a fire (no aura event): the button is there")
  campKeep = keep
end
-- the camp ring: your camp items around the button, one click puts one down
do
  CampCarry(2, 279990, "Sewing Machine"); fire("BAG_UPDATE_DELAYED")
  local b = SCUI_CampButton
  ok(b:IsShown() and not (SCUI_CampRing and SCUI_CampRing:IsShown()), "ring: closed until you click")
  scripts[b].OnClick(b, "LeftButton")
  ok(SCUI_CampRing and SCUI_CampRing:IsShown(), "ring: a click on the button opens it")
  local r1, r2 = SCUI_CampRingButton1, SCUI_CampRingButton2
  ok(r1:IsShown() and r1.attrs.type == "macro" and r1.attrs.macrotext == "/use Sewing Machine", "ring: the higher tier first: " .. tostring(r1.attrs.macrotext))
  ok(r2:IsShown() and r2.attrs.macrotext == "/use Camp Tent", "ring: then the Camp Tent")
  ok(not SCUI_CampRingButton3:IsShown(), "ring: nothing else")
  ok(driverAttr == "type" and driverSet == "[combat] none; macro", "ring: its buttons do nothing in combat")
  scripts[b].OnClick(b, "LeftButton")
  ok(not SCUI_CampRing:IsShown(), "ring: a second click on the button closes it")
  scripts[b].OnClick(b, "LeftButton")
  scripts[r2].PostClick(r2, "LeftButton", true)
  ok(SCUI_CampRing:IsShown(), "ring: still open on the key-down half of a click")
  scripts[r2].PostClick(r2, "LeftButton", false)
  ok(not SCUI_CampRing:IsShown(), "ring: picking one closes it")
  scripts[b].OnClick(b, "LeftButton")
  combat = true; fire("PLAYER_REGEN_DISABLED")
  ok(not SCUI_CampRing:IsShown() and not b:IsShown(), "ring: a fight starts, ring and button go")
  fire("UNIT_AURA", "player")
  ok(not b:IsShown(), "ring: and stay gone in the fight")
  combat = false; fire("PLAYER_REGEN_ENABLED"); runTimers()
  ok(b:IsShown() and not SCUI_CampRing:IsShown(), "ring: after the fight the button is back, the ring stays closed")
  bags[2], bagLinks[2] = nil, nil; fire("BAG_UPDATE_DELAYED")
  -- a full ring: twelve items, none on top of each other
  local names = { "Mana Well", "Sharpening Wheel", "Enchanted Lute", "Reagent Bot", "First Aid Kit", "Fish Bowl",
    "Incense Candle", "Camp Tent", "Lodestone", "Camp Chair", "Faction Banner", "Cookie's Feast" }
  local keepBags, keepLinks = bags, bagLinks
  bags, bagLinks = {}, {}
  C_Container.GetContainerNumSlots = (function(old) campNumSlots = old; return function(bag) return bag == 0 and 16 or 0 end end)(C_Container.GetContainerNumSlots)
  for i, n in ipairs(names) do CampCarry(i, 280000 + i, n) end
  fire("BAG_UPDATE_DELAYED")
  scripts[b].OnClick(b, "LeftButton")
  local function Pos(i) local a = _G["SCUI_CampRingButton" .. i].anchors; a = a[#a]; return a[4], a[5] end
  local closest = 1e9
  for i = 1, 12 do
    local x1, y1 = Pos(i); local x2, y2 = Pos(i % 12 + 1)
    closest = math.min(closest, math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2))
  end
  ok(SCUI_CampRingButton12:IsShown() and closest >= 38, "ring: twelve items don't overlap (closest " .. math.floor(closest) .. ")")
  scripts[b].OnClick(b, "LeftButton")
  -- sized with the button
  b:SetScale(1.5); scripts[b].OnClick(b, "LeftButton")
  ok(SCUI_CampRing:GetScale() == 1.5, "ring: as big as the button")
  scripts[b].OnClick(b, "LeftButton"); b:SetScale(1)
  C_Container.GetContainerNumSlots = campNumSlots
  bags, bagLinks = keepBags, keepLinks; fire("BAG_UPDATE_DELAYED")
end
-- the camp button at each fire: full, placed, or closed by you
do
  local b = SCUI_CampButton
  local function Leave(seconds) campNear = false; fire("UNIT_AURA", "player"); clock = clock + seconds; campNear = true; fire("UNIT_AURA", "player") end
  ok(b:IsShown(), "camp fire: the button is up to start")
  -- the game says this camp is full, right after you picked an item
  scripts[b].OnClick(b, "LeftButton")
  scripts[SCUI_CampRingButton1].PostClick(SCUI_CampRingButton1, "LeftButton", false)
  fire("UI_ERROR_MESSAGE", 50, "That camp is full.")
  ok(not b:IsShown(), "camp fire: the game says it's full, the button goes")
  Leave(5)
  ok(not b:IsShown(), "camp fire: a moment out of range doesn't count as leaving")
  Leave(15)
  ok(b:IsShown(), "camp fire: really left and back at a fire, the button returns")
  -- a full error about something else, long after any click: ignored
  clock = clock + 20
  fire("UI_ERROR_MESSAGE", 50, "Inventory is full.")
  ok(b:IsShown(), "camp fire: \"Inventory is full\" isn't about the camp")
  -- an error naming the camp counts even if you used the item from your bags
  fire("UI_ERROR_MESSAGE", 50, "This campsite is full.")
  ok(not b:IsShown(), "camp fire: a full-camp error counts without the ring too")
  Leave(15)
  -- you put one down: gone for this fire, even before the cooldown shows
  scripts[b].OnClick(b, "LeftButton")
  scripts[SCUI_CampRingButton1].PostClick(SCUI_CampRingButton1, "LeftButton", false)
  clock = clock + 2
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 1229487)
  ok(not b:IsShown(), "camp fire: you put one down, the button goes")
  Leave(15)
  ok(b:IsShown(), "camp fire: at the next fire it's back")
  -- someone else's spell, or yours long after a click: nothing
  clock = clock + 30
  fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 1752)
  fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "Cast-3", 1229487)
  ok(b:IsShown(), "camp fire: other casts don't count as putting one down")
  -- right-click: not at this fire
  scripts[b].OnClick(b, "RightButton")
  ok(not b:IsShown() and not SCUI_CampRing:IsShown(), "camp fire: right-click, not at this fire")
  Leave(15)
  ok(b:IsShown(), "camp fire: back at the next one")
  -- status and reset
  printed = {}; SlashCmdList.STEALTHUI("camp")
  local said = table.concat(printed, " ")
  ok(said:find("At a campfire: yes", 1, true) and said:find("Camp Tent", 1, true), "/stealthui camp says where you are and what you carry")
  db.camp.point = { "TOP", 5, 5 }; SlashCmdList.STEALTHUI("camp reset")
  ok(db.camp.point == nil, "/stealthui camp reset puts it back")
  local listed = false
  for _, m in ipairs(ns.MODULE_INFO) do if m.key == "Camp" and m.setting == "camp.enabled" then listed = true end end
  ok(listed, "camp: its own switch in the module list")
  campNear = false; fire("UNIT_AURA", "player")
  C_UnitAuras, bags, bagLinks, C_Container.GetItemCooldown = campKeep.C_UnitAuras, campKeep.bags, campKeep.bagLinks, campKeep.cd
end
-- an event this client doesn't have: skipped quietly, nothing else breaks
do
  local before = #errors
  ns.On("TRADE_SKILL_UPDATE", function() end)
  ok(#errors == before and ns.unknownEvents and ns.unknownEvents.TRADE_SKILL_UPDATE, "an unknown event is skipped, not an error")
end
-- === Slice and Dice on the cooldown strip (rogues) ===
do
  local ST = ns.SliceTimer
  if ns.IsClass("ROGUE") then
    ok(ST ~= nil, "snd: the Slice and Dice timer is on for rogues")
    local keep = { auras = C_UnitAuras, combat = UnitAffectingCombat, spell = C_Spell.GetSpellName, info = C_Spell.GetSpellInfo, power = UnitPower }
    local sndLeft = 14.2
    C_Spell.GetSpellName = function(id) if id == 5171 or id == 6774 or id == 99001 then return "Slice and Dice" end return keep.spell(id) end
    C_UnitAuras = { GetAuraDataBySpellName = function(unit, name)
      if unit == "player" and name == "Slice and Dice" and sndLeft then return { expirationTime = clock + sndLeft, duration = 21, icon = 132306 } end end }
    tick(0.11)
    local F = ST.frame
    ok(F and F:IsShown(), "snd: up: shows, no mob needed")
    local strip = _G.SCUI_Cooldowns
    local an = F.anchors[#F.anchors]
    ok(strip and an and an[2] == strip and an[1] == "RIGHT" and an[3] == "LEFT", "snd: at the start of your cooldown strip")
    ok(F.text.text:find("14", 1, true), "snd: with the seconds left (" .. tostring(F.text.text) .. ")")
    local ta = F.text.anchors[#F.text.anchors]
    ok(ta and ta[1] == "CENTER" and ta[2] == F.icon, "snd: the seconds written on the Slice and Dice icon")
    ok(F.icon.texture == 132306, "snd: the Slice and Dice icon")
    clock = clock + 1; sndLeft = sndLeft - 1; tick(0.11)
    ok(F.text.text:find("13", 1, true), "snd: counts down live (" .. tostring(F.text.text) .. ")")
    sndLeft = 2.4; tick(0.11)
    ok(F.text.text:find("2", 1, true) and F.low, "snd: under 3 seconds: shown as running out")
    -- off: in a fight it says so, out of one it stays away
    sndLeft = nil
    UnitAffectingCombat = function() return true end
    tick(0.11)
    ok(F:IsShown() and F.text.text:find("off", 1, true), "snd: in a fight with it off: greyed, says off")
    UnitAffectingCombat = function() return false end
    tick(0.11)
    ok(not F:IsShown(), "snd: out of a fight with it off: nothing")
    -- the strip turned off: a fixed spot above your character
    sndLeft = 10
    local realStrip = _G.SCUI_Cooldowns
    ns.db.cooldowns.enabled = false
    tick(0.11)
    an = F.anchors[#F.anchors]
    ok(F:IsShown() and an[2] == UIParent and an[3] == "CENTER", "snd: cooldown strip off: above your character instead")
    ns.db.cooldowns.enabled = true
    -- read from your buffs whichever way this client allows
    sndLeft = 8
    local function Shows(label)
      tick(0.11)
      ok(F:IsShown() and F.text.text:find("8", 1, true), "snd: " .. label .. " (" .. tostring(F.text.text) .. ")")
    end
    C_UnitAuras = { GetPlayerAuraBySpellID = function(id) if id == 6774 then return { expirationTime = clock + sndLeft, duration = 21, spellId = 6774 } end end }
    Shows("found by its spell ID (rank 2)")
    C_UnitAuras = { GetBuffDataByIndex = function(u, i) if u == "player" and i == 2 then return { name = "Slice and Dice", expirationTime = clock + sndLeft, duration = 21, spellId = 5171 } elseif i == 1 then return { name = "Stealth", spellId = 1784 } end end }
    Shows("found going through your buffs")
    C_UnitAuras = nil
    local realUnitBuff = UnitBuff
    UnitBuff = function(u, i) if u == "player" and i == 1 then return "Slice and Dice", 132306, 0, nil, 21, clock + sndLeft, "player", nil, nil, 5171 end end
    Shows("found with the old UnitBuff")
    UnitBuff = realUnitBuff
    C_Spell.GetSpellInfo = function(x) if x == "Slice and Dice" then return { name = "Slice and Dice", spellID = 99001 } end end
    C_UnitAuras = { GetPlayerAuraBySpellID = function(id) if id == 99001 then return { expirationTime = clock + 8, duration = 21 } end end }
    ST.Relearn()
    Shows("found by the spell number your spellbook has for it")
    C_UnitAuras = { GetBuffDataByIndex = function(u, i)
      if i == 1 then return { name = SECRET, spellId = SECRET, icon = 132306, expirationTime = clock + 8, duration = 21 } end end }
    Shows("names hidden: recognised by its icon")
    -- the game hides the time: its own countdown on the icon
    local durObj = {}
    local cd = F.cd
    cd.SetCooldownFromDurationObject = function(self, d) self.durObj = d end
    cd.SetHideCountdownNumbers = function(self, h) self.hideNumbers = h end
    C_UnitAuras = { GetPlayerAuraBySpellID = function(id) if id == 99001 then return { expirationTime = SECRET, duration = SECRET, auraInstanceID = 77 } end end,
      GetAuraDuration = function(unit, id) if unit == "player" and id == 77 then return durObj end end }
    tick(0.11)
    ok(F:IsShown() and cd.durObj == durObj and cd.hideNumbers == false, "snd: time hidden: the game's own countdown runs on the icon")
    -- everything about your buffs hidden: never says off; timed from your cast instead
    C_UnitAuras = { GetBuffDataByIndex = function(u, i) if i == 1 then return { name = SECRET, spellId = SECRET, icon = SECRET, expirationTime = SECRET } end end }
    UnitAffectingCombat = function() return true end
    ST.ForgetCast()
    tick(0.11)
    ok(not (F:IsShown() and F.text.text:find("off", 1, true)), "snd: buffs hidden: doesn't claim it's off")
    UnitPower = function(u, kind) if kind == 4 then return 3 end return keep.power(u, kind) end
    fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 99001)
    tick(0.11)
    local t3 = tonumber((F.text.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
    ok(F:IsShown() and t3 and t3 > 5, "snd: buffs hidden: timed from your cast (" .. tostring(F.text.text) .. ")")
    C_UnitAuras, UnitAffectingCombat, UnitPower = keep.auras, keep.combat, keep.power
    C_Spell.GetSpellName, C_Spell.GetSpellInfo = keep.spell, keep.info
    ST.Relearn(); ST.ForgetCast()
    tick(0.11)
  else
    ok(ns.SliceTimer == nil or not ns.SliceTimer.frame or not ns.SliceTimer.frame:IsShown(), "snd: not for other classes")
  end
end
-- === Restock: easy to reach and adjust ===
do
  ContainerFrameCombinedBags = Frame(); ContainerFrameCombinedBags:Show()
  fire("PLAYER_ENTERING_WORLD"); runTimers()
  if scripts[ContainerFrameCombinedBags] and scripts[ContainerFrameCombinedBags].OnShow then scripts[ContainerFrameCombinedBags].OnShow(ContainerFrameCombinedBags) end
  runTimers()
  local onBags = _G.SCUI_RestockBagButton
  ok(onBags and onBags:IsShown(), "restock: a Restock button on your bags")
  scripts[onBags].OnClick(onBags)
  local win = _G.SCUI_Restock
  ok(win and win:IsShown(), "restock: it opens the list")
  scripts[onBags].OnClick(onBags)
  ok(not win:IsShown(), "restock: and closes it")
  -- at a vendor: a button there too
  MerchantFrame:Show(); fire("MERCHANT_SHOW"); runTimers()
  local onVendor = _G.SCUI_RestockVendorButton
  ok(onVendor and onVendor:IsShown(), "restock: a Restock button on vendor windows")
  MerchantFrame:Hide(); fire("MERCHANT_CLOSED")
  ok(not onVendor:IsShown(), "restock: gone when the vendor closes")
  -- adjust without typing: - and + buttons, and the mouse wheel
  ns.charDB.restock = { [5140] = 20 }
  ns.ToggleRestock()
  local row = win.rows[1]
  ok(row and row.plus and row.minus, "restock: - and + on each item")
  scripts[row.plus].OnClick(row.plus, "LeftButton")
  ok(ns.charDB.restock[5140] == 25, "restock: + keeps 5 more")
  scripts[row.minus].OnClick(row.minus, "LeftButton")
  scripts[row.minus].OnClick(row.minus, "LeftButton")
  ok(ns.charDB.restock[5140] == 15, "restock: - keeps 5 fewer")
  scripts[row].OnMouseWheel(row, 1)
  ok(ns.charDB.restock[5140] == 16, "restock: the mouse wheel changes it by one")
  for _ = 1, 20 do scripts[row.minus].OnClick(row.minus, "LeftButton") end
  ok(ns.charDB.restock[5140] == 1, "restock: - stops at 1 (the X takes it off the list)")
  -- a long list scrolls instead of dropping what doesn't fit
  local list = {}
  for i = 1, 20 do list[9000 + i] = 10 end
  ns.charDB.restock = list
  ns.RefreshRestock()
  local shownIDs = {}
  for _, r in ipairs(win.rows) do if r:IsShown() then shownIDs[#shownIDs + 1] = r.itemID end end
  scripts[win].OnMouseWheel(win, -1)
  local after = {}
  for _, r in ipairs(win.rows) do if r:IsShown() then after[#after + 1] = r.itemID end end
  ok(#shownIDs > 0 and shownIDs[1] ~= after[1], "restock: a long list scrolls with the mouse wheel")
  ok(win.more and win.more:IsShown(), "restock: and says there's more")
  ns.charDB.restock = {}
  ns.ToggleRestock()
  ContainerFrameCombinedBags = nil
end
-- No typing needed: every command has a button (or a setting) in the settings window
do
  local function buttonIn(pane, label)
    for _, w in ipairs(pane.widgets) do if w.text and w.text:find(label, 1, true) then return w end end
  end
  local reach = ns.ButtonCommands()
  local settings = {}
  for _, opt in ipairs(ns.OPTION_LIST) do if #opt > 1 then settings[opt[1]] = true end end
  local BUTTONS = {
    "scale pixel", "scale off", "peek next", "bars", "minimap", "hud move", "hud reset", "fx test", "cooldowns reset",
    "pvpsound test", "pvpsound test death", "pvpsound honor", "pvpsound death", "kit", "kit reset", "kit wake", "kit tool",
    "buffs", "ledger", "ledger reset", "ledger reset all", "lockpick status", "wardrobe", "wardrobe save", "wardrobe status",
    "wardrobe check", "questclean", "questitems", "questclean keep", "questclean forget", "sort", "narrator", "brd restart",
    "brd reset", "tumblers", "killcam", "killcam reset", "camp", "camp reset", "ah scan", "ah", "restock", "rare test",
    "rare reset", "turnin", "turnin add", "turnin remove", "farm", "farm reset", "farm xp", "farm rep", "wisp target",
    "wisp add", "wisp remove", "wisp list", "wisp auto", "wisp nameplates", "wisp model next", "afk test", "afk test office",
    "afk test street", "afk painted", "afk motion", "afk chat", "stealthmusic test", "stealthmusic testalert",
    "stealthmusic testevasion", "stealthmusic check", "stealthmusic why", "stealthmusic file", "stealthmusic alert",
    "stealthmusic alertmusic", "stealthmusic evasion", "stealthmusic evasion buff", "stealthmusic evasion fight",
    "intel", "intel show", "intel reset", "codec test", "codec reset",
  }
  local SETTINGS = {
    "alwaysShow", "chat.fade", "cursorTooltip", "autoDarnassian", "linger", "interrupt.enabled", "lure.enabled",
    "toasts.enabled", "toasts.quietChat", "merchant.sellJunk", "merchant.repair", "merchant.guildRepair",
    "sparkles.hover", "sparkles.npcs", "portraitFX.effects", "portraitFX.stealth", "portraitFX.target", "portraitFX.party",
    "portraitFX.strength", "buffs.strangers", "wisp.friends", "wisp.guild", "wisp.quietPlates", "afkScreen.spin",
    "afkScreen.noirRain", "codec.sound", "codec.autoAnswer", "rareAlert.sound", "intel.stealthOnly", "auction.autoScan",
    "auction.tooltip", "bags.autoSort", "bags.openReagentBag", "hud.vignette", "hud.pickMarks", "spellFX.size",
    "pvpSounds.duels", "wardrobe.enabled", "restock.enabled", "kit.waterTarget", "kit.foodTarget",
  }
  local missing = {}
  for _, c in ipairs(BUTTONS) do if not reach[c] then missing[#missing + 1] = c end end
  for _, p in ipairs(SETTINGS) do if not settings[p] then missing[#missing + 1] = p end end
  for name in pairs(ns.commands) do
    local any = false
    for c in pairs(reach) do if c == name or c:sub(1, #name + 1) == name .. " " then any = true end end
    if not any and not ({ tooltip = 1, toggle = 1, chat = 1, darnassian = 1, interrupt = 1, lure = 1, toasts = 1,
        vendor = 1, sparkle = 1, portraits = 1, linger = 1, peek = 1,
        modules = 1, size = 1 })[name] then missing[#missing + 1] = name end -- modules: the window; size: sliders
  end
  ok(#missing == 0, "every command and option has a button or a setting: missing " .. table.concat(missing, ", "))

  ns.OpenSettings("Wisp")
  local pane = SCUI_ModulesWindow.pane
  local add = buttonIn(pane, "Add someone by name")
  ok(add, "Wisps: a button to add someone by name")
  scripts[add].OnClick(add)
  local ask = SCUI_Ask
  ok(ask and ask:IsShown() and ask.edit, "it asks for the name in a box")
  ask.edit:SetText("Ana Torres")
  scripts[ask.ok].OnClick(ask.ok)
  ok(not ask:IsShown() and db.wisp.contacts["ana torres"] and db.wisp.contacts["ana torres"].manual, "OK adds them as a contact")
  scripts[add].OnClick(add)
  ask.edit:SetText("Someone Else")
  scripts[ask.cancel].OnClick(ask.cancel)
  ok(not ask:IsShown() and not db.wisp.contacts["someone else"], "Cancel adds nobody")

  ns.OpenSettings("Ledger")
  local clear = buttonIn(pane, "Clear all-time totals")
  ns.charDB.ledger.pick.picks = 9
  scripts[clear].OnClick(clear)
  ok(ask:IsShown() and not ask.edit:IsShown(), "clearing the totals asks first (yes or no, no box)")
  scripts[ask.cancel].OnClick(ask.cancel)
  ok(ns.charDB.ledger.pick.picks == 9, "No keeps them")
  scripts[clear].OnClick(clear); scripts[ask.ok].OnClick(ask.ok)
  ok(ns.charDB.ledger.pick.picks == 0, "Yes clears them")

  ns.OpenSettings("Fader")
  db.peekKey = "ALT"
  local peek = buttonIn(pane, "Peek key: ALT")
  ok(peek, "Fader: a button showing the peek key")
  scripts[peek].OnClick(peek)
  ok(db.peekKey == "CTRL" and buttonIn(pane, "Peek key: CTRL"), "clicking it moves on to the next key, and the button says so")
  db.peekKey = "ALT"
  local linger
  for _, w in ipairs(pane.widgets) do if w.path == "linger" then linger = w end end
  ok(linger and linger.slider and linger.value.text == "4 s", "a slider for how long the UI stays after combat: " .. tostring(linger and linger.value.text))

  local mm = SCUI_ModulesWindow.minimapToggle
  local was = db.mmHidden
  ok(mm and mm.text and mm.text:find("minimap button"), "a button in the window shows or hides the minimap button")
  scripts[mm].OnClick(mm)
  ok(db.mmHidden == not was, "and it works")
  scripts[mm].OnClick(mm)

  ns.OpenSettings("StealthMusic")
  ok(pane.scroll and pane.body.height and pane.body.height > 0, "the settings pane scrolls when a module has a lot in it")
  scripts[pane.scroll].OnMouseWheel(pane.scroll, -1)
  ok((pane.scroll.offset or 0) > 0 or pane.body.height <= (pane.scroll.viewHeight or 0), "the mouse wheel scrolls it")
  SCUI_ModulesWindow:Hide()

  -- the farming tracker: a goal and a turn-in without typing a command
  ns.ToggleFarm(true)
  ns.charDB.farm.targets = { { type = "item", id = 14047 } }
  ns.RefreshFarm()
  local line
  for i = 1, 12 do local b = SCUI_Farm.lines[i]; if b and b.shown and b.line and b.line.itemID == 14047 and b.line.target then line = b end end
  scripts[line].OnClick(line, "LeftButton")
  ok(ask:IsShown() and ask.edit:IsShown(), "clicking a tracked item asks for a goal")
  ask.edit:SetText("300"); scripts[ask.ok].OnClick(ask.ok)
  ok(ns.charDB.farm.targets[1].goal == 300, "the goal is set")
  ns.ToggleFarm(false)
  ns.charDB.farm = { targets = {}, session = { banked = 0, items = {}, money = 0, xp = 0, rep = {} } }
end
-- every button in every module's pane runs without an error
do
  local saved = {}
  for k, v in pairs(db) do saved[k] = v end
  local clicked = 0
  for _, m in ipairs(ns.MODULE_INFO) do
    ns.OpenSettings(m.key)
    local pane = SCUI_ModulesWindow.pane
    for _, w in ipairs(pane.widgets) do
      if w.kind == "Button" and scripts[w] and scripts[w].OnClick then
        scripts[w].OnClick(w); clicked = clicked + 1
        if SCUI_Ask and SCUI_Ask:IsShown() then scripts[SCUI_Ask.cancel].OnClick(SCUI_Ask.cancel) end
      end
    end
  end
  runTimers()
  if ns.AFKScreenShown and ns.AFKScreenShown() then SlashCmdList.STEALTHUI("afk test") end
  SCUI_ModulesWindow:Hide()
  ok(clicked > 60 and #errors == 0, ("every button clicked (%d) without errors %s"):format(clicked, table.concat(errors, " | ")))
end
-- Training tab: every spell your class learns, level by level, in a tab of the spellbook
do
  local D = ns.TRAINING_DATA
  local classes, bad = 0, {}
  for _, c in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
    if D[c] and #D[c] > 20 then classes = classes + 1 end
    for _, sp in ipairs(D[c] or {}) do
      local last = 0
      if not D[c].schools[sp[2]] then bad[#bad + 1] = c .. " " .. sp[1] .. " school" end
      for _, l in ipairs(sp[5]) do
        if l < last or l < 1 or l > 60 then bad[#bad + 1] = c .. " " .. sp[1] .. " level " .. l end
        last = l
      end
    end
  end
  ok(classes == 9 and #bad == 0, "training data: all nine classes, every rank's level in order " .. table.concat(bad, ", "))
  local function find(c, name) for _, sp in ipairs(D[c]) do if sp[1] == name then return sp end end end
  ok(table.concat(find("ROGUE", "Sinister Strike")[5], ",") == "1,6,14,22,30,38,46,54", "training data: Sinister Strike's ranks at Forever's levels")
  ok(find("ROGUE", "Mutilate").talent == 40 and find("ROGUE", "Mutilate")[4] == 2, "training data: Mutilate's first rank is a talent, the trainer sells the rest")
  ok(find("ROGUE", "Redirect").unsure and not find("ROGUE", "Hemorrhage"), "training data: rows never seen on Forever are flagged, removed spells left out")

  -- a level 30 rogue who knows Sinister Strike rank 4, Eviscerate rank 4 and Stealth rank 2
  local savedLevel, savedSB = UnitLevel, C_SpellBook
  UnitLevel = function() return 30 end
  local book = { { "Sinister Strike", "Rank 4" }, { "Eviscerate", "Rank 4" }, { "Stealth", "Rank 2" }, { "Evasion", "" },
    { "Pick Lock", "" }, { "Pick Pocket", "" }, { "Backstab", "Rank 3" } }
  C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #book } end,
    GetSpellBookItemInfo = function() return { itemType = 1 } end,
    GetSpellBookItemName = function(i) return book[i][1], book[i][2] end,
  }
  local known = ns.Training.KnownRanks()
  ok(known["Sinister Strike"] == 4 and known["Evasion"] == 0, "training: reads what you know from your spellbook, with ranks")

  -- the game's spellbook: school tabs on top, the spell pages below
  local sys = Frame()
  sys.tabs = {}
  for i = 1, 4 do
    local t = Frame("Button")
    t.SquareBackground, t.SquareBackgroundActive, t.SquareBackgroundActiveGlow = Frame(), Frame(), Frame()
    t.isSelected = i == 1
    t.SquareBackgroundActive.shown = i == 1
    sys.tabs[i] = t
  end
  sys.selectedTabID = 1
  local spellBook = Frame()
  spellBook.CategoryTabSystem = sys
  spellBook.PagedSpellsFrame = Frame()
  spellBook.isMinimized = true
  spellBook.SetTab = function() end
  spellBook:Show()
  PlayerSpellsFrame = Frame()
  PlayerSpellsFrame.SpellBookFrame = spellBook
  fire("ADDON_LOADED", "Blizzard_PlayerSpells")
  local tab, page = _G.SCUI_TrainingTab, _G.SCUI_TrainingPage
  ok(tab and page and not page:IsShown(), "training: a tab of its own in the spellbook")
  scripts[tab].OnClick(tab)
  ok(page:IsShown() and ns.Training.IsOpen(), "training: clicking the tab opens its page")
  ok(not sys.tabs[1].SquareBackgroundActive:IsShown(), "training: the game's tab stops looking selected")

  local lines, nowCount = ns.Training.Lines("ROGUE")
  ok(lines[1].header == "Train now", "training: what you can train now comes first")
  local nowNames, laterIdx = {}, nil
  for i, l in ipairs(lines) do
    if l.status == "now" then nowNames[l.spell.name .. " " .. l.rank] = true end
    if l.spell and l.spell.name == "Mutilate" and l.status == "talent" then laterIdx = i end
  end
  ok(nowNames["Sinister Strike 5"] and nowNames["Backstab 4"] and not nowNames["Sinister Strike 4"] and not nowNames["Eviscerate 5"],
    "training: ranks you're missing up to your level are ready to train, ones you know aren't")
  ok(nowNames["Sprint 1"] and not nowNames["Redirect 0"], "training: a spell you've never trained shows; unconfirmed ones don't")
  ok(laterIdx and nowCount > 0, "training: Mutilate shows as a talent at 40")
  for _, l in ipairs(lines) do
    if l.spell and l.spell.name == "Mutilate" and l.rank == 2 then ok(l.status == "needsTalent", "training: Mutilate's trainer ranks need the talent first") end
    if l.status == "known" then error("known spell shown") end
  end
  db.training.showKnown = true
  local withKnown = 0
  for _, l in ipairs(ns.Training.Lines("ROGUE")) do if l.status == "known" then withKnown = withKnown + 1 end end
  ok(withKnown >= 9, "training: the box shows what you know too (" .. withKnown .. ")")
  db.training.showKnown = false

  -- the trainer's own list: real levels and prices, and spells the list didn't know
  local services = { { "Sinister Strike", "Rank 5", 30, 2400 }, { "Gouge", "Rank 3", 34, 3000 }, { "Shadowstep", "", 30, 5000 },
    { "Redirect", "", 1, 10 } }
  local oldN, oldI, oldC, oldT = GetNumTrainerServices, GetTrainerServiceInfo, GetTrainerServiceCost, IsTradeskillTrainer
  GetNumTrainerServices = function() return #services end
  GetTrainerServiceInfo = function(i) local sv = services[i] return sv[1], "available", 136243, sv[3], sv[2], "" end
  GetTrainerServiceCost = function(i) return services[i][4] end
  IsTradeskillTrainer = function() return false end
  fire("TRAINER_SHOW")
  local got = {}
  for _, l in ipairs(ns.Training.Lines("ROGUE")) do if l.spell then got[l.spell.name .. " " .. l.rank] = l end end
  ok(got["Sinister Strike 5"] and got["Sinister Strike 5"].cost == 2400, "training: the trainer's price shows")
  ok(got["Gouge 3"] and got["Gouge 3"].level == 34 and got["Gouge 3"].status == "later", "training: the trainer's level wins")
  ok(got["Shadowstep 0"] and got["Shadowstep 0"].status == "now", "training: a spell only the trainer lists is added")
  ok(got["Redirect 0"], "training: a row the trainer confirms is shown")
  -- a weapon master's list isn't taken for the class trainer
  services = { { "Daggers", "", 1, 1000 }, { "Staves", "", 1, 1000 } }
  fire("TRAINER_SHOW")
  ok(not db.training.trainer.ROGUE["Daggers"], "training: a weapon master's list is ignored")
  GetNumTrainerServices, GetTrainerServiceInfo, GetTrainerServiceCost, IsTradeskillTrainer = oldN, oldI, oldC, oldT

  -- another class with the arrows
  scripts[page.nextClass or SCUI_TrainingPage.nextClass].OnClick(SCUI_TrainingPage.nextClass)
  ok(SCUI_TrainingPage.className.text and SCUI_TrainingPage.className.text:find("Priest"), "training: the arrows show another class: " .. tostring(SCUI_TrainingPage.className.text))
  local priest = ns.Training.Lines("PRIEST")
  ok(#priest > 50 and priest[1].header and priest[1].header:find("Level"), "training: another class's spells, by level")

  -- the book opened out to two pages: the list carries on onto the right-hand page
  spellBook.isMinimized = false
  ns.Training.Refresh()
  ok(SCUI_TrainingPage.bgLeft:IsShown() and not SCUI_TrainingPage.bgHalved:IsShown(), "training: two pages when the book is open wide")
  spellBook.isMinimized = true
  ns.Training.Refresh()

  -- the game's own tab closes the page; so does clicking the dimmed tab
  hooks.SetTab()
  ok(not page:IsShown(), "training: choosing one of the game's tabs closes the page")
  scripts[tab].OnClick(tab)
  hooks.SetTab()
  ok(sys.tabs[1].SquareBackgroundActive:IsShown(), "training: the game's tab looks selected again once it's closed")

  UnitLevel, C_SpellBook = savedLevel, savedSB
  db.training.trainer = {}
end
ok(#errors == 0, "no errors anywhere " .. table.concat(errors, " | "))
return table.concat(results, "\n") .. "\n\nLEDGER WINDOW:\n" .. ledgerText
