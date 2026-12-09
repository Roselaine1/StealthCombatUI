# StealthCombatUI

An all-in-one interface addon for **World of Warcraft: Forever** (modern client, interface 16001). It began as a rogue UI and now adapts to whichever class you log in on.

## What it does

- **Hides the interface until you need it.** Bars, frames, chat, buffs and the tracker fade out and come back in combat, when you target an enemy, or while you hold Alt.
- **Cursor tooltip and world sparkles.** The tooltip follows your mouse, and sparkles appear on clickable objects such as chests and quest items.
- **Portrait effects.** Living effects around the portraits on Blizzard's own player and target frames: your class's effect (a glint of steel and poison, an arcane rune, a demonic sigil with fel fire, holy rays, radiance, leaves, lightning, wilds, embers), smoke ribbons and a half see-through frame in stealth, a red glow in combat, light spiralling in while you cast, a heartbeat at low health. Your combo points show as sparks around the target's portrait, with a red ring at five. Party portraits get a quiet ring in each member's class colour, brighter while they fight, with a slow red heartbeat under a third of their health. Blizzard's frames themselves are never changed (`/stealthui portraits`).
- **HUD.** A slim health and power display under your character, with combo points for rogues and druids and darkened screen edges while stealthed.
- **Glowing spell presses.** Action buttons light up in the spell's element (fire, frost, arcane, shadow, holy, nature, lightning or physical).
- **Class tools bar.** One-click buttons that only appear when there's something to do:
  - Mage: conjuring, mana gem, scroll deciphering
  - Warlock: healthstones and soulstones
  - Rogue: poisons: one click puts your chosen poison on that weapon; Shift-click to choose another
  - Healers: resurrecting
  - Also pets, armors, auras, aspects and imbues
- **Buff helper.** Buffs whoever is missing your buff, at the highest rank their level allows.
- **AFK screen.** Go AFK and the interface fades: the camera circles your character, and a screen in your class's style takes over: your class's effect, a line in its voice, how long you've been away, and what your class keeps track of (a rogue's pickpocket haul and lockboxes, a warlock's shards, a hunter's pet and ammo...). Move or click to return and it fades out into the world; chat stays on top and usable. `/stealthui afk test`. Rogues get a gray film-noir scene instead: your own character, drained of colour, placed into a painted backdrop. In a rested area she sits smoking in the armchair of a rainy-night office by the fire; anywhere else she leans on a lamppost in the rain, by a chalk outline, in a tuxedo ("Noir outfit", or her own gear), taking a drag now and then. For the character it was painted for, the scenes are her own portrait (painted in, in a black evening dress), played from her own videos of the paintings: she smokes, draws on the cigarette with her eyes closed and breathes the smoke out, in a loop, in 4K at 24 frames a second: everything that moves (her, the smoke, the fire, the rain on the window, the street's rain) plays from the video itself, with nothing drawn on top, and only the rain's patter from their sound (on the Ambience channel; `/stealthui afk rain`) (`/stealthui afk painted` switches per character; `/stealthui afk motion` shows the still paintings instead, where she raises the cigarette now and then). (`/stealthui afk test office` or `street`; "Noir scenes" in the AFK settings turns it off). The videos are Rose's own and come only with a GitHub Desktop copy of this repository, not the download (without them the painted stills show); `tools/noir_motion.py` turns a new video into a scene's textures. While a painted scene covers the screen, the world behind it is drawn at the lowest render scale so the scene plays smoothly ("Draw the world cheaply behind the scene"); yours comes back when you return. Music too: each class's AFK screen plays its own track (every class but warlock included); put `my_afk_<class>.ogg` (or `.mp3`) in the Sounds folder to use your own, and `my_afk_<class>_2`, `_3` ... up to `_9` for a soundtrack that plays one after another, round and round. Chat's typing box not showing over it? `/stealthui afk chat` says what it did.
- **Stealth soundtrack.** Music while you're stealthed, in place of the zone music. It loops while you stay stealthed and stops the moment you leave stealth. Use your own: put it in the Sounds folder as `my_stealth.ogg` or `my_stealth.mp3` (files starting with `my_` are never uploaded) and it is picked up by itself; `/stealthui stealthmusic check` says what is wrong if you hear nothing. Your own alert too: put `my_alert.ogg` (a short sound) and `my_alertphase.ogg` (alert music) in the Sounds folder and, when something knocks you out of stealth into a fight, the sound plays, then the alert music until the fight ends; a red **!** pops over each mob that has you targeted. Opening on a mob yourself plays nothing. One volume slider covers the stealth, alert and AFK music.
- **Evasion theme.** Use Evasion and your own track (`my_evasion.ogg`) plays, looping, while Evasion lasts (`/stealthui stealthmusic evasion fight` for until the fight ends).
- **Intel call.** Target an enemy while stealthed and a codec-style briefing appears: Sap and Pick Pocket, what it's immune to (stun, Sap, Gouge, bleeds, Kick, poisons...), the spells it casts, how hard it hits, its coin, pickpocket, loot and skinning tables with drop chances, where it lives, every quest it's part of with your progress, and what you've picked and looted from its kind yourself. With [ForeverDB](#optional-foreverdb) installed, Forever's own coin, drop chances, respawn times and tips. It opens and closes with the codec's opening and hang-up sounds (never the ring, and no hang-up when a fight starts). `/stealthui intel`.
- **Codec calls.** Whispers arrive as a codec call: a blinking CALL sign and ring, then the codec opens with the caller's face (or a silhouette of their race, if they're far away) and yours, a frequency of their own, and their words typed out. Someone whispering again and again doesn't ring again and again: their messages stack up in the same box, and if they whisper again within two minutes of it closing, the codec comes straight back quietly, with no ring or sounds (unless you hung up on them, or someone else called in between). Left-click to reply, right-click to hang up. Calls wait while you fight. Your own `my_codec.ogg`, `my_codec_open.ogg` and `my_codec_close.ogg` sounds. `/stealthui codec test`.
- **Camp button.** For WoW: Forever's camping: at a campfire, a round button appears when you're carrying a camp item (Camp Tent, Camp Chair, First Aid Kit...) and your hour is up. Click it for a ring of your camp items and pick one to put it down. Once the game says the camp is full, or you've put yours down, it stays away until the next fire; right-click it to skip a fire. `/stealthui camp`.
- **Rare alerts.** A pop-up, chat line and sound when a rare or rare elite shows up on your nameplates, target, mouseover or minimap. Each rare alerts once. `/stealthui rare test`.
- **Quest items.** Every quest item's tooltip says which quest it's for, who takes it and where (zone and coordinates), and whether it's a repeatable turn-in. Items for level 50+ quests are known from the start (from QuestieDB's Forever data); more is learned as you play: when a quest giver asks for it, or when you accept a quest that needs it. `/stealthui questitems` lists them all. `/stealthui questclean` clears out items whose quests are finished, after you check the list; repeatable turn-ins, summoning items and anything not yet known are never offered.
- **Turn-ins.** Hands in reputation turn-ins for you, one after another while you have the items: wool to runecloth donations at each capital's cloth quartermaster (including the repeatable Additional Runecloth), and Motes of Unstable Magic for Archmage Celindra in Dalaran. Add any other quest with `/stealthui turnin add` while it's open. Hold Shift to do it by hand; it never picks a quest reward for you.
- **Wardrobe.** A Final Fantasy XI-style equip screen (blue windows, a pointing hand on the set you choose, your character wearing it with its slots around it; original art rendered by `tools/art/ffxi_wardrobe.py`). Swaps gear sets automatically (skinning, herbalism, mining, fishing, swimming, pickpocket, stealth, running, travel, Argent Dawn, and for rogues Assassination and Combat talents) and protects set pieces from being sold. The **Equipped** set is your battle gear: wherever no other set needs a slot, it keeps checking that its piece is on, and it learns the upgrades you put on yourself. Rogues also get an **Assassination** and a **Combat** set, checked against your talents (the tree with the most points in the talents you're using): switch talents and that set goes on. Fill each with "Use what I'm wearing" while wearing that gear.
- **Bags.** Sorts your bags, and B opens the reagent bag too.
- **Auction house.** Scans prices, shows them in tooltips, and sells junk and repairs at vendors. With [Artisan Ledger](https://github.com/Roselaine1/ArtisanLedger) installed, Artisan Ledger is the only scanner and StealthCombatUI uses its prices (no double scanning).
- **Restock.** A per-character list of anything to keep in your bags; vendors top it up when you open them, and whatever vendors don't sell goes on Artisan Ledger's shopping list (`/stealthui restock`). Poisons and powders you make yourself work too: keep 20 Instant Poison VI and a poison vendor sells you exactly the materials for the missing ones, then tells you how many to make. It learns the recipes from your Poisons window, so open that once.
- **Farming tracker.** Any items, reputations (with cloth turn-in maths), gold and XP: per hour, goals and time left, with loot valued at Artisan Ledger's best price (`/stealthui farm`).
- **Interrupt cue.** Your interrupt (Kick, Pummel, Counterspell...) glows blue on your bars while the target casts something you can stop (`/stealthui interrupt`).
- **Cooldown strip.** Your big cooldowns in a row under your character, with a dark sweep while they recharge and a flash when they're ready (`/stealthui cooldowns`).
- **Minimap button gatherer.** One button on the minimap's edge (a black bag with a count) holds every other addon's minimap button: Questie, Details, Atlas, Artisan Ledger, anything made with LibDBIcon or parked on the minimap. Click it and they open in a small panel beside it; click again and they tuck away. Buttons an addon makes later are gathered too, and their addons can't drag them back out. The game's own minimap buttons (tracking, mail, clock, zoom) and StealthCombatUI's own button stay where they are. Drag the bag around the minimap's edge to move it. The same idea as MinimapButtonButton by syndenbock, written for this UI; turn it off under "Minimap button gatherer" in the modules.
- **BRD pickpocket route.** In Blackrock Depths, a window guides your pickpocket run with a map traced from the entrance to the end: the group you're heading for glows, the stops you've done fade. It moves on by itself as you pick each group, says who's next and what to watch for, and counts the run's picks and coin. Two routes (routes from conquestcapped.com's Forever farming guide): the **12-minute loop** for repeat runs, the default (the Dark Iron Highway, the Ring of Law's middle floor, Loregrain's room, the hallway skip to the Manufactory and the Bar, Plugger Spazzring, the window, then the Highway and the Ring again), timed so 5 runs fill Forever's 5 entries an hour; and the **full lap** (16 to 20 minutes, adding the upper path past the Bar and the lower path), for a run that never hits the limit. On the loop a clock says when 12 minutes are up: leaving sooner wastes an entry. The map is the game's own map of Blackrock Depths, read from your client's files (Forever doesn't show dungeon maps, but its files may still have BRD's; nothing is copied into the addon), with the route drawn over it; without it, a plain dark map. Where the game shows which way you're facing, an arrow on the map shows where you are and which way you look, and a line says whether you're heading for the next group or which way it is. The game hides your position inside dungeons, so the arrow follows how you walk (your facing and speed) from the group you last picked, and each pick puts it back on that group so it never drifts far (the same fallback Forever Dungeon Routes uses). The window counts your entries against the 5 an hour (once per instance: back into the same one after dying doesn't count) and says when the next frees up. Coming in, one line in chat says what the game lets the addon see in there. Two macro icons in the window (click or drag one onto a bar): **Pick**, to mash through mobs that can't see you, and **Pick + Sap**, which picks and then saps the same mob in one press, so a resisted pick can't turn it on you (for the one facing you, a patrol, or a pack you'll walk through). Both work on the mob under your mouse or your target, and put you back in Stealth if it dropped. Back, Skip and Restart move along the route by hand, and a run you come back to 20 minutes later starts over. Where each group stands comes from the cMaNGOS classic-db (`tools/questdata/make_brd_route.py`).
- **Narrator captions.** Now and then, a line in a noir detective's voice types out at the bottom of the screen after something worth one: a lockbox cracked, a fat pickpocket haul, slipping out of a fight, a rare dead, a capital at night, dying, a long stalk in stealth, being spotted, a Sap, coming back from AFK. Rarely (at most one every few minutes) and never mid-fight. Salty by default; "Clean language" in the settings for clean lines. `/stealthui narrator` for a line now.
- **Rogue extras.** The Shadow Ledger (pickpocket and lockbox gold tracking) and one-click lockpicking. While Pick Lock casts, a lock's tumblers click up one by one above the cast bar, then the plug turns (or the pins drop if it fails); `/stealthui tumblers` for a look. The lock is rendered brass and steel, not flat drawings, and its clicks have their own volume slider.
- **Kill-cam.** When your Eviscerate is the killing blow, the target's last look plays in a small window: its own face as the game's 3D model, drained gray between letterbox bars, a flash, a red slash, it falls, and a CASE CLOSED stamp lands. Then it fades. A blade's slash and a stamp's thud play as each lands. Rose's copy plays it on her own 1940s film viewer with her own slash and stamp; the download has a rendered gunmetal frame instead. Its sounds have their own volume slider and stay quiet on player kills while your PvP kill sound is on. It never catches your clicks; `/stealthui killcam` shows it so you can drag it where you want it and Ctrl-scroll to size it (`/stealthui killcam reset` puts it back).
- **Small extras.** Custom PvP kill and death sounds, loot pop-ups, and a UI scale below the game's 64% minimum.
- **Window sizes.** Every window can be resized on its own: hold Ctrl and scroll over it, or use `/stealthui size`.

- **Settings window.** Everything in one place, Leatrix-style: categories on the left, each module with its on/off switch in the middle, and the selected module's settings (checkboxes, sliders, its window size) on the right. `/stealthui options`, right-click the minimap button, or from Blizzard's settings. A module that's off doesn't load at all, so it's also how to track a problem down.

Type `/stealthui` in game for every command.


![Spell effects](docs/spell-effects.png)

## Install and update (GitHub Desktop)

The addon is the `StealthCombatUI` folder inside this repository, so the clone lives outside the game and a link points the game at it:

1. In GitHub Desktop: **File > Clone repository**, pick `Roselaine1/StealthCombatUI`, and set **Local path** to `%LOCALAPPDATA%\StealthCombatUI` (type that; Windows fills it in). Not Documents: OneDrive can leave files "online only", where the game can't read them.
2. Close WoW. In the clone, run `tools\windows\Link-Addon.ps1` once (right-click > *Run with PowerShell*, or `powershell -ExecutionPolicy Bypass -File Link-Addon.ps1`). It moves your old `AddOns\StealthCombatUI` aside and links that name to the clone. Add `-WowPath "D:\...\_forever_"` if your game isn't in the default place, or `-Undo` to go back to a plain folder.
3. **To update:** GitHub Desktop > **Fetch origin** > **Pull origin**, then `/reload` in game.

Your settings live in the `WTF` folder, so none of this touches them. Nothing runs on a schedule: you update when you choose to.

Without GitHub Desktop: download `StealthCombatUI-v….zip` from the [latest release](https://github.com/Roselaine1/StealthCombatUI/releases/latest) and unzip it so the `StealthCombatUI` folder lands in `World of Warcraft\_forever_\Interface\AddOns\`.

### Optional: ForeverDB

The intel call can use [ForeverDB](https://github.com/foreverfraddons/forever-db), a free data addon for WoW: Forever (also on CurseForge as *forever-db*). It isn't needed; without it the intel uses the classic database built into StealthCombatUI. With it, briefings show Forever's own numbers: coin per kill and drop and skinning chances counted on Forever, respawn times, rare sightings and hand-checked tips. Only its `ForeverDB` folder is needed. It's loaded the first time a briefing needs it (never in a fight), so it costs nothing until then; "Use ForeverDB if installed" in the Intel settings turns it off.

- **Simple:** download the latest zip from its CurseForge page (Files) and copy the `ForeverDB` folder into `_forever_\Interface\AddOns`.
- **GitHub Desktop:** clone `foreverfraddons/forever-db` to `%LOCALAPPDATA%\forever-db`, then once, from a Command Prompt (adjust the game path if needed):
  `mklink /J "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\ForeverDB" "%LOCALAPPDATA%\forever-db\ForeverDB"`
  After that, Fetch origin and Pull origin keep it current.

`/stealthui intel` says whether it's found and loaded.

### For the developer: releasing

Just push to `main`. Any push that changes the addon publishes a new release by itself and bumps the last number of `## Version:` (for example 2.3.0 to 2.3.1); change the version yourself for bigger jumps. Pushes that only touch the README, tests or tools release nothing, and `[skip release]` in a commit message holds that push back. GitHub Desktop users get it on their next Pull.

## Repository layout

| Path | What it is |
|---|---|
| `StealthCombatUI/` | The addon itself (what goes in AddOns) |
| `tests/` | Offline tests: the addon runs against mocked game APIs |
| `.github/workflows/tests.yml` | Runs all the tests on GitHub after every push: a red X next to a commit means don't pull it yet |
| `tests/modules_smoke.py` | Loads the addon with each module off in turn (and all off) and checks for errors |
| `tools/make_textures.py` | Draws the spell-effect particle textures |
| `tools/preview_spell_fx.py` | Runs the real spell-effect code offline and renders a preview image |
| `tools/windows/Link-Addon.ps1` | Links `AddOns\StealthCombatUI` to your GitHub Desktop clone (run once) |
| `.github/workflows/release.yml` | Publishes a release when `## Version` changes |

## Running the tests

They need Python 3 with `lupa` (`pip install lupa`).

```
python3 tests/run.py StealthCombatUI          # rogue (the full suite)
python3 tests/run.py StealthCombatUI MAGE     # any class: MAGE, WARLOCK, PRIEST, PALADIN, SHAMAN, HUNTER, WARRIOR, DRUID
```

The tests check the addon's logic. They can't show how it behaves in the real game, so changes still need a try in game.

## Licence

StealthCombatUI is licensed under the GNU General Public License v3 (see `LICENSE.md`). Its quest item and mob intel data (`QuestItemData.lua` and `MobIntelData.lua`, made by `tools/questdata/make_quest_items.py` and `make_mob_intel.py`) comes from [QuestieDB](https://github.com/Questie/QuestieDB), built from [Questie](https://github.com/Questie/Questie), used under the GPLv3 terms their licence offers. Its mob stats and loot (`MobStatsData.lua`, made by `tools/questdata/make_mob_stats.py`) come from [cMaNGOS classic-db](https://github.com/cmangos/classic-db), GPLv3. [ForeverDB](https://github.com/foreverfraddons/forever-db) (GPL-3.0; drop tables CC BY-SA 4.0) is a separate, optional addon: nothing of it is included here; the intel call reads it in game when it's installed.
