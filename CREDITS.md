# Credits

## Blackrock Depths map (the BRD route)

The BRD map is drawn by the game from its own minimap pictures of the dungeon, which stay in your
client. `StealthCombatUI/BRDTileData.lua` only lists each picture's file number and where it lies,
worked out by `tools/questdata/make_brd_tiles.py` from WoW: Forever's own game data, read through
[wago.tools](https://wago.tools). (An earlier version used Atlas's classic BRD map; it's gone.)

## Data

- Mob, object and route positions: [cMaNGOS classic-db](https://github.com/cmangos/classic-db), GPLv3.
- Training tab spell list (each class spell and the level of each rank in WoW: Forever): [wowforevertalents.com](https://wowforevertalents.com/abilities/), read from the Forever client; built into `StealthCombatUI/TrainingData.lua` by `tools/training/make_training_data.py`. Your own class trainer's list corrects it in game.
- Quest items and mob intel: [QuestieDB](https://github.com/Questie/QuestieDB) / [Questie](https://github.com/Questie/Questie), GPLv3.

## Ideas

- Finding your position in BRD from where the game's navigation marker shows flight points on screen (`BRDLocate.lua`) follows an idea from DungeonNav (Dungeon Maps Navigation) by smitrovic. It's our own implementation; none of DungeonNav's code or data is in it.
- The BRD map (the whole dungeon from the game's own minimap pictures) and the live map (the game's own minimap shown big inside the window) follow ideas from DungeonNav (Dungeon Maps Navigation) by smitrovic. None of DungeonNav's code, data or art is included: its licence doesn't allow that. Both are written here from scratch, and the picture list is worked out from the game's own data.

## Art and music made for this addon

- The Nightfall pop-up's curling wisps (`Textures/nightfall_wisps.tga`): cut by `tools/art/nightfall_wisps.py` from a clip of smoke on black that Rose Laine made for this addon with Google Veo (the clip itself isn't in the repository). Its soft base mist (`Textures/nightfall_mist.tga`) is drawn in code by `tools/art/nightfall_art.py`.
- Kentucky Jake's frontier AFK scenes (`Textures/frontier_*`, `Sounds/frontier_*`, `Sounds/afk_frontier*`): made by Rose Laine for this addon. The paintings with Google Gemini, the videos of them with Google Veo, the soundtrack ("A Woodsman's Rest", "Last Light at the Creek", "Pine Needle Prayer", "After the Last Chore") with Google's Lyria in Gemini. The fire's crackle is cut from the videos' own sound. The videos and the soundtrack come only with a GitHub Desktop copy of the repository (`StealthCombatUI/.gitattributes` keeps them out of the download).

## Controller (HomePoint)

Button pictures adapted from Kenney's Input Prompts (kenney.nl, CC0). Fonts: modified Arimo and Liberation fonts under the SIL Open Font License, see `StealthCombatUI/HomePoint/Fonts/LICENSE.txt`.
