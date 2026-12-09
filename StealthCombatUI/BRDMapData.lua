-- Made by tools/questdata/make_brd_map.py (from the cMaNGOS classic-db, GPLv3). Don't edit by hand.
-- Our own drawn map of the route's part of Blackrock Depths, and where a world spot lands on it
-- (in its pixels: px = m1*x + m2*y + m3, py = m4*x + m5*y + m6). The fallback under the route.
local _, ns = ...
ns.BRD_IMAGE_MAPS = ns.BRD_IMAGE_MAPS or {}
ns.BRD_IMAGE_MAPS.drawn = { file = "Interface\\AddOns\\StealthCombatUI\\Textures\\brd_map", w = 1024, h = 1024,
    m = { 0.000000, -1.632653, 393.306, -1.632653, 0.000000, 1728.490 } }
