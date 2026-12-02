# StealthCombatUI

An all-in-one interface addon for **World of Warcraft: Forever** (modern client, interface 16001). It began as a rogue UI and now adapts to whichever class you log in on.

## What it does

- **Hides the interface until you need it.** Bars, frames, chat, buffs and the tracker fade out and come back in combat, when you target an enemy, or while you hold Alt.
- **Cursor tooltip and world sparkles.** The tooltip follows your mouse, and sparkles appear on clickable objects such as chests and quest items.
- **HUD.** A slim health and power display under your character, with combo points for rogues and druids and darkened screen edges while stealthed.
- **Glowing spell presses.** Action buttons light up in the spell's element (fire, frost, arcane, shadow, holy, nature, lightning or physical).
- **Class tools bar.** One-click buttons that only appear when there's something to do:
  - Mage: conjuring, mana gem, scroll deciphering
  - Warlock: healthstones and soulstones
  - Rogue: poisons, with a menu on each weapon
  - Healers: resurrecting
  - Also pets, armors, auras, aspects and imbues
- **Buff helper.** Buffs whoever is missing your buff, at the highest rank their level allows.
- **Wardrobe.** Swaps gear sets automatically (skinning, herbalism, mining, fishing, swimming, pickpocket, travel) and protects set pieces from being sold.
- **Bags.** Sorts your bags, and B opens the reagent bag too.
- **Auction house.** Scans prices, shows them in tooltips, and sells junk and repairs at vendors. With [Artisan Ledger](https://github.com/Roselaine1/ArtisanLedger) installed, Artisan Ledger is the only scanner and StealthCombatUI uses its prices (no double scanning).
- **Restock.** A per-character list of anything to keep in your bags; vendors top it up when you open them, and whatever vendors don't sell goes on Artisan Ledger's shopping list (`/stealthui restock`).
- **Farming tracker.** Any items, reputations (with cloth turn-in maths), gold and XP: per hour, goals and time left, with loot valued at Artisan Ledger's best price (`/stealthui farm`).
- **Rogue extras.** The Shadow Ledger (pickpocket and lockbox gold tracking) and one-click lockpicking.
- **Small extras.** Custom PvP kill and death sounds, loot pop-ups, and a UI scale below the game's 64% minimum.
- **Window sizes.** Every window can be resized on its own: hold Ctrl and scroll over it, or use `/stealthui size`.

Type `/stealthui` in game for every command.

![Spell effects](docs/spell-effects.png)

## Install

Copy the `StealthCombatUI` folder into:

```
World of Warcraft\_forever_\Interface\AddOns\
```

## Automatic updates (Windows)

Instead of copying the folder, you can have the game load the addon straight from a clone of this repository, which updates itself:

1. Install [Git for Windows](https://git-scm.com/download/win).
2. Download `tools/windows/Setup-AutoUpdate.ps1` and run it:
   ```
   powershell -ExecutionPolicy Bypass -File Setup-AutoUpdate.ps1
   ```
   If your game isn't in `C:\Program Files (x86)\World of Warcraft\_forever_`, add `-WowPath "<your _forever_ folder>"`.
3. The first time, Git opens a browser window to sign in to GitHub (the repository is private).

After that, a scheduled task pulls the newest version when you log in to Windows and every hour. `tools/windows/Update-Now.bat` updates right away. Type `/reload` in game to load an update.

## Repository layout

| Path | What it is |
|---|---|
| `StealthCombatUI/` | The addon itself (what goes in AddOns) |
| `tests/` | Offline tests: the addon runs against mocked game APIs |
| `tools/make_textures.py` | Draws the spell-effect particle textures |
| `tools/preview_spell_fx.py` | Runs the real spell-effect code offline and renders a preview image |
| `tools/windows/` | Automatic-update setup for Windows |

## Running the tests

They need Python 3 with `lupa` (`pip install lupa`).

```
python3 tests/run.py StealthCombatUI          # rogue (the full suite)
python3 tests/run.py StealthCombatUI MAGE     # any class: MAGE, WARLOCK, PRIEST, PALADIN, SHAMAN, HUNTER, WARRIOR, DRUID
```

The tests check the addon's logic. They can't show how it behaves in the real game, so changes still need a try in game.
