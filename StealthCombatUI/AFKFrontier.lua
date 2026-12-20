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
-- The art is Rose's (Gemini paintings, Veo videos, Lyria music): her 2688x1512 paintings fitted to
-- the 1376x768 scene shape by tools/scene_still.py (as BLPs), her videos cut by tools/noir_motion.py
-- (every frame, the same loop for every part of a scene). A scene without `art` would be skipped,
-- and with neither scene ready the Classic screen shows (the settings say so).

local _, ns = ...
local Frontier = { KEY = "frontier", LABEL = "Frontier", RESTED = "cabin", AWAY = "campfire",
    PAINTED_FOR = "Kentucky Jake", PET = true, FX = { fireflies = true, sparks = 40 } }
ns.AFKFrontier = Frontier

-- SitGround (on the cabin's floorboards: the empty cabin has no chair), SitChairLow (a log by the fire)
local SIT_FLOOR, SIT_LOG = 97, 102

Frontier.CAMERA = { distance = 12, z = 1.5, fov = 0.8 }

-- Night blue all round (ambient), warm amber firelight (diffuse) from the fire, flickering.
local NIGHT, FIRE = { 0.45, 0.55, 0.95 }, { 1, 0.68, 0.38 }

Frontier.SCENES = {
    cabin = {
        -- Rose's cabin without him (and without the chair): a 3D character sits on the floorboards
        -- by the hearth, facing the fire
        art = "frontier_cabin.blp", aspect = 1376 / 768,
        me = { feet = { 0.47, 0.90 }, height = 0.86, yaw = math.pi + 0.6, anim = SIT_FLOOR },
        -- the hearth on his right, low: the light comes from there
        light = { dir = { 0.3, 0.85, 0.05 }, ambient = 0.38, ambientColor = NIGHT, diffuse = 1.0,
                  diffuseColor = FIRE, flicker = 0.22 },
        ember = { 0.07, 0.44 },              -- his pipe, at his mouth sitting on the floor (standing heights)
        fire = { 0.745, 0.66, 0.42 },        -- the fireplace: across, down, glow size
        hearth = { clip = { 0.655, 0.45, 0.835, 0.79 }, bed = { 0.69, 0.80, 0.765 } },
        painted = {
            -- Jake in his ladder-back chair, pipe at his lips; his long rifle leans on the hearth
            art = "frontier_cabin_jake.blp",
            ember = { 0.460, 0.405 },        -- the clay pipe's bowl
            fire = { 0.745, 0.66, 0.42 },
            hearth = { clip = { 0.655, 0.45, 0.835, 0.79 }, bed = { 0.69, 0.80, 0.765 } },
            -- his video (cabin_video_a: Veo, 720p, 24 fps), every frame: him and his pipe smoke
            -- (with the fire beneath), then the fire in full over it
            motion = { base = "frontier_cabin_motion", frames = 211, fps = 24, parts = {
                { file = "frontier_cabin_motion", count = 9, cols = 6, rows = 4, cw = 682, ch = 507, size = 4096, sizeH = 2048,
                  region = { 0.2597, 0.0000, 0.8605, 0.8000 } },
                { file = "frontier_cabin_motion_fire", count = 4, cols = 8, rows = 7, cw = 252, ch = 288, size = 2048,
                  region = { 0.6349, 0.3597, 0.8302, 0.7597 } } } },
        },
    },
    campfire = {
        -- Rose's camp without him: a 3D character sits on the log, the fire on his right
        art = "frontier_campfire.blp", aspect = 1376 / 768,
        -- (a low seat raises the hips about a quarter of his height above where he stands: that point,
        -- below the log's top where Jake sits, puts him on the log)
        me = { feet = { 0.33, 0.86 }, height = 0.90, yaw = math.pi + 0.6, anim = SIT_LOG },
        -- the fire on his right, low on the ground: the light comes from there, from below
        light = { dir = { 0.25, 0.85, 0.2 }, ambient = 0.32, ambientColor = NIGHT, diffuse = 1.05,
                  diffuseColor = FIRE, flicker = 0.3 },
        fire = { 0.555, 0.72, 0.5 },         -- the fire: across, down, glow size
        -- the fire's flames and its sparks: a tall area above the logs, so the embers rise high
        hearth = { clip = { 0.48, 0.20, 0.64, 0.84 }, bed = { 0.525, 0.59, 0.79 }, sparks = 3 },
        fireflies = { 0.62, 0.10, 0.99, 0.66 }, -- where they wink: the dark woods right of the fire
        fog = { y = 0.5 },                   -- mist among the trees (a share of the screen's height)
        -- a hunter's pet on the open ground right of the fire, facing it: its feet, its size as a
        -- share of his standing height (from the larger of its height and length), and the poses
        -- to try in turn
        pet = { feet = { 0.74, 0.86 }, size = 0.38, yaw = math.pi - 0.6, anim = { 97, 100, 0 } },
        painted = {
            -- Jake on the log, his long rifle across his knees, his clay pipe in his hand
            art = "frontier_campfire_jake.blp",
            height = 0.90,                   -- how tall he'd stand (sizes the pet)
            ember = { 0.396, 0.508 },        -- the pipe's bowl
            fire = { 0.555, 0.72, 0.5 },
            hearth = { clip = { 0.48, 0.20, 0.64, 0.84 }, bed = { 0.525, 0.59, 0.79 }, sparks = 3 },
            fireflies = { 0.62, 0.10, 0.99, 0.66 },
            pet = { feet = { 0.74, 0.86 }, size = 0.38, yaw = math.pi - 0.6, anim = { 97, 100, 0 } },
            -- his video (Veo, 720p, 24 fps), every frame: him and his pipe smoke, the fire and its
            -- sparks, the mist drifting through the trees
            motion = { base = "frontier_campfire_motion", frames = 231, fps = 24, parts = {
                { file = "frontier_campfire_motion", count = 6, cols = 10, rows = 4, cw = 390, ch = 430, size = 4096, sizeH = 2048,
                  region = { 0.1202, 0.0000, 0.5000, 0.7500 } },
                { file = "frontier_campfire_motion_fire", count = 6, cols = 10, rows = 4, cw = 204, ch = 512, size = 2048,
                  region = { 0.4798, 0.1194, 0.6403, 0.8597 } },
                { file = "frontier_campfire_motion_mist", count = 2, cols = 8, rows = 20, cw = 245, ch = 101, size = 2048,
                  region = { 0.6202, 0.3000, 0.9961, 0.5806 } } } },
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
-- same "Scene ambience" setting and volume: 20.5 s loops stitched from each video's own sound.
Frontier.AMBIENCE = { cabin = "frontier_fire_inside.ogg", campfire = "frontier_fire_outside.ogg", length = 20.5, overlap = 0.5 }

-- Its music: Sounds\my_afk_frontier.ogg (or .mp3), my_afk_frontier_2 ... _9 (Rose's own), else
-- the addon's afk_frontier*.ogg (Jake's soundtrack, Rose's Lyria tracks, in her GitHub Desktop copy
-- only), else your class's track (AFK.lua).

ns.AFKScenes.New(Frontier)
