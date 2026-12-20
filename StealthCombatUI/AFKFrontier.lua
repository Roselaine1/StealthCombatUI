-- StealthCombatUI — Frontier AFK scenes (any class; made for Kentucky Jake)
-- The AFK screen as an old tintype of the Kentucky frontier: a painted backdrop (Rose's own art,
-- in Textures/frontier_*) with your own character placed into it, warmed to sepia in the
-- firelight against the deep blue of the night.
--   · rested (an inn, a city): the cabin. He sits by the stone hearth smoking a clay pipe, his
--     long rifle propped by the fireplace.
--   · anywhere else: the campfire, in the night woods. He sits on a log by the fire, his flintlock
--     long rifle across his knees; a hunter's pet, when one is out, lies by the fire.
-- Drawn on top: the fire's glow flickering on the scene and on him, sparks and embers rising from
-- the fire, the pipe's ember and its smoke, drifting woodsmoke and mist, and fireflies at the camp.
-- Painted in (Rose's own paintings of Kentucky Jake), the scenes play from her videos of the
-- paintings, like the noir ones.
--
-- Chosen per character in the AFK screen's settings ("Frontier look"). The engine that stages
-- the scenes is AFKScenes.lua; this file is only their data. Measuring works as in AFKNoir.lua:
-- everything is on the painting, from its top-left corner (0, 0) to its bottom-right (1, 1).
--
-- THE PAINTINGS AREN'T HERE YET. A scene without `art` is skipped, and with neither scene ready the
-- Classic screen shows (the settings say so). When Rose's paintings come in, set each scene's
-- `art` (and `painted.art`), then measure every spot marked MEASURE on them; each video's
-- `motion` comes from tools/noir_motion.py, which prints its Lua.

local _, ns = ...
local Frontier = { KEY = "frontier", LABEL = "Frontier", RESTED = "cabin", AWAY = "campfire",
    PAINTED_FOR = "Kentucky Jake", PET = true, FX = { fireflies = true, sparks = 40 } }
ns.AFKFrontier = Frontier

-- SitChairMed (the chair by the hearth), SitChairLow (a log by the fire)
local SIT_CHAIR, SIT_LOG = 103, 102

Frontier.CAMERA = { distance = 12, z = 1.5, fov = 0.8 }

-- Night blue all round (ambient), warm amber firelight (diffuse) from the fire, flickering.
local NIGHT, FIRE = { 0.45, 0.55, 0.95 }, { 1, 0.68, 0.38 }

Frontier.SCENES = {
    cabin = {
        art = nil, -- MEASURE: "frontier_cabin" once Textures/frontier_cabin.tga is in (the cabin without him)
        aspect = 1376 / 768,
        -- MEASURE: his feet at the chair, and how tall he'd stand there (share of the painting's height)
        me = { feet = { 0.45, 0.82 }, height = 0.78, yaw = math.pi - 0.35, anim = SIT_CHAIR },
        -- the hearth on the right: the light comes from there, low
        light = { dir = { 0.4, 0.75, -0.25 }, ambient = 0.38, ambientColor = NIGHT, diffuse = 1.0,
                  diffuseColor = FIRE, flicker = 0.22 },
        ember = { 0.06, 0.6 },              -- MEASURE: the pipe's bowl, in his standing heights from his feet
        fire = { 0.82, 0.66, 0.3 },         -- MEASURE: the fireplace's opening: across, down, glow size
        hearth = { clip = { 0.74, 0.5, 0.92, 0.78 }, bed = { 0.77, 0.89, 0.75 } }, -- MEASURE
        painted = {
            art = nil, -- MEASURE: "frontier_cabin_jake" (the cabin with him painted in)
            ember = { 0.52, 0.42 },          -- MEASURE: his pipe's bowl
            fire = { 0.82, 0.66, 0.3 },      -- MEASURE
            hearth = { clip = { 0.74, 0.5, 0.92, 0.78 }, bed = { 0.77, 0.89, 0.75 } }, -- MEASURE
            motion = nil,                    -- his video, from tools/noir_motion.py (see the report)
        },
    },
    campfire = {
        art = nil, -- MEASURE: "frontier_campfire" (the camp without him)
        aspect = 1376 / 768,
        -- MEASURE: his feet at the log, and how tall he'd stand there
        me = { feet = { 0.62, 0.86 }, height = 0.62, yaw = math.pi + 0.45, anim = SIT_LOG },
        -- the fire on his left, low on the ground: the light comes from there, from below
        light = { dir = { 0.3, -0.8, 0.15 }, ambient = 0.32, ambientColor = NIGHT, diffuse = 1.05,
                  diffuseColor = FIRE, flicker = 0.3 },
        fire = { 0.42, 0.78, 0.45 },         -- MEASURE: the fire: across, down, glow size
        -- the fire's flames and its sparks: a tall area above the logs, so the embers rise high
        hearth = { clip = { 0.33, 0.35, 0.52, 0.86 }, bed = { 0.37, 0.47, 0.84 }, sparks = 3 }, -- MEASURE
        fireflies = { 0.0, 0.25, 1.0, 0.7 }, -- MEASURE: where they wink: the dark woods, clear of the fire
        fog = { y = 0.22 },                  -- mist low among the trees (a share of the screen's height)
        -- a hunter's pet, lying by the fire: its feet, its size as a share of his standing
        -- height (from the larger of its height and length), facing, and the poses to try in turn
        pet = { feet = { 0.27, 0.88 }, size = 0.42, yaw = math.pi - 0.9, anim = { 97, 100, 0 } }, -- MEASURE
        painted = {
            art = nil, -- MEASURE: "frontier_campfire_jake" (the camp with him painted in)
            height = 0.62,                   -- MEASURE: how tall painted Jake would stand (sizes the pet)
            fire = { 0.42, 0.78, 0.45 },     -- MEASURE
            hearth = { clip = { 0.33, 0.35, 0.52, 0.86 }, bed = { 0.37, 0.47, 0.84 }, sparks = 3 }, -- MEASURE
            fireflies = { 0.0, 0.25, 1.0, 0.7 }, -- MEASURE
            pet = { feet = { 0.27, 0.88 }, size = 0.42, yaw = math.pi - 0.9, anim = { 97, 100, 0 } }, -- MEASURE
            motion = nil,                    -- his video, from tools/noir_motion.py (see the report)
        },
    },
}

Frontier.TITLES = { cabin = "By the hearth", campfire = "Night camp" }
Frontier.LINES = {
    cabin = {
        "Fire's banked, powder's dry, and the latch string's pulled in.",
        "A pipe, a chair, and the long rifle where I can reach it. That's riches enough.",
        "Snow on the ridge by morning, I'd wager. Let it come.",
        "Some men count coin. I count the winters I've come through.",
        "The chinking's tight and the chimney draws. A man can ask no more of a cabin.",
        "Tomorrow there's wood to split. Tonight there's only the fire.",
    },
    campfire = {
        "Whippoorwill's calling. Means nothing's moving out there that shouldn't be.",
        "Hickory burns slow and honest. So do I.",
        "A hundred miles of hardwoods between me and the nearest fence. Suits me fine.",
        "Keep your powder dry and your fire small.",
        "Same stars that led folks through the Gap. They'll lead me home.",
        "Whatever's out there in the dark, my partner'll hear it first.",
    },
}

-- The palette: an old tintype. His model half drained, then warmed by the firelight; deep night
-- blue at the edges; words in parchment and amber; a white clay pipe; woodsmoke, not fog.
local SERIF = "Fonts\\MORPHEUS.TTF"
Frontier.LOOK = {
    desat = 0.55, hideWeapons = false, -- his gun stays on his back
    back = { 0.02, 0.025, 0.05 }, edges = { 0.01, 0.02, 0.06 },
    firelight = { 1, 0.58, 0.22, base = 0.1, range = 0.14 },
    fog = { 0.62, 0.56, 0.48, 0.06, speed = 0.5 },
    stick = { 0.86, 0.8, 0.7, length = 0.022, width = 0.0034 },
    smoke = { 0.66, 0.62, 0.56 }, puff = { 0.8, 0.76, 0.68 }, breath = { 0.82, 0.78, 0.7 }, exhale = { 0.82, 0.78, 0.7 },
    words = { name = { 0.93, 0.84, 0.66, size = 38, font = SERIF }, sub = { 0.72, 0.62, 0.48, size = 14 },
              title = { 0.96, 0.68, 0.32, size = 19, font = SERIF }, quote = { 0.94, 0.89, 0.78, size = 15 } },
}

-- The fire's crackle, from the sound of Rose's videos (indoors, the hearth; outside, the camp
-- with its crickets and night birds): loops on the Ambience channel, like the noir rain, with the
-- same "Scene ambience" setting and volume. Not here yet: until they are, nothing plays.
Frontier.AMBIENCE = { cabin = "frontier_fire_inside.ogg", campfire = "frontier_fire_outside.ogg", length = 20.5, overlap = 0.5 }

-- Its music: Sounds\my_afk_frontier.ogg (or .mp3), my_afk_frontier_2 ... _9 (Rose's own), else
-- the addon's afk_frontier*.ogg (none yet), else your class's track (AFK.lua).

ns.AFKScenes.New(Frontier)
