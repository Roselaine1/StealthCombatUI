-- Made by tools/questdata/make_brd_atlas.py. Don't edit by hand.
-- Atlas's map of Blackrock Depths (map: wowguru.com; Atlas by Dan Gilbert and the Atlas Team; GPL v2
-- or later, see CREDITS.md) and where a world spot lands on it, in its pixels:
-- px = m1*x + m2*y + m3, py = m4*x + m5*y + m6 (fitted to where its numbered bosses stand).
local _, ns = ...
ns.BRD_IMAGE_MAPS = ns.BRD_IMAGE_MAPS or {}
ns.BRD_IMAGE_MAPS.atlas = { file = "Interface\\AddOns\\StealthCombatUI\\Textures\\brd_atlas", w = 512, h = 512,
    m = { -0.026192, -0.393508, 166.530, -0.393508, 0.026192, 602.998 } }
