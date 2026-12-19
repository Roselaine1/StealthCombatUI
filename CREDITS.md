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
