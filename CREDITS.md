# Credits

## Blackrock Depths map (the BRD route)

`StealthCombatUI/Textures/brd_atlas.tga` is Atlas's classic map of Blackrock Depths (`CL_BlackrockDepths`),
from the **Atlas Classic WoW** module of [Atlas](https://www.curseforge.com/wow/addons/atlas):

- Map: wowguru.com
- Atlas: Dan Gilbert (2005–2010), Lothaer and the Atlas Team (2010), Arith Hsu and the Atlas Team (2011–2023)

Atlas is released under the GNU General Public License, version 2 or (at your option) any later version,
so it ships here under GPLv3 with StealthCombatUI. The picture is unchanged (converted from BLP to TGA by
`tools/questdata/make_brd_atlas.py`, which also fits it to the game's coordinates); its own credit line
stays on it.

Atlas's readme asks that anyone including its graphics in their own product email the team
(atlas.addon at gmail dot com) and credit the team members, as above.

## Data

- Mob, object and route positions: [cMaNGOS classic-db](https://github.com/cmangos/classic-db), GPLv3.
- Quest items and mob intel: [QuestieDB](https://github.com/Questie/QuestieDB) / [Questie](https://github.com/Questie/Questie), GPLv3.

## Ideas

- Finding your position in BRD from where the game's navigation marker shows flight points on screen (`BRDLocate.lua`) follows an idea from DungeonNav (Dungeon Maps Navigation) by smitrovic. It's our own implementation; none of DungeonNav's code or data is in it.
- The BRD live map (the game's own minimap shown big inside the window) follows an idea from DungeonNav (Dungeon Maps Navigation) by smitrovic. None of DungeonNav's code, data or art is included: its licence doesn't allow that, and the live map is written here from scratch.
