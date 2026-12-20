-- StealthCombatUI — Noir AFK scenes (rogues)
-- The rogue's AFK screen as a gray film-noir still: a painted backdrop (Rose's own art, in
-- Textures/noir_*.tga) with your own character placed into it, drained of colour.
--   · rested (an inn, a city): the office. She sits in the armchair by the fire, smoking.
--   · anywhere else: the street. She leans on the lamppost in the rain, by a chalk outline.
-- The game has no cigarette, so its ember and smoke are drawn on top, with the rain, the fog,
-- the firelight's flicker and the lamp's halo.
-- Painted in (Rose's own portraits), the scenes play from her videos of the paintings (MOTION
-- below), or show the still paintings with a few frames of her taking a drag.
--
-- Used by AFK.lua when a rogue's scene look is Noir (the AFK screen's settings; rogues start on
-- it). Without a ModelScene (an old client) it gives up and the classic rogue screen shows.
-- This file is the noir scenes' data; the engine that stages them is AFKScenes.lua.
--
-- Lining her up: everything in SCENES is measured on the painting, from its top-left corner
-- (0, 0) to its bottom-right (1, 1). me.feet is where her feet go; me.height is how tall she
-- stands, as a share of the painting's height (she's sized from her own model, so every race
-- fits). ember is her hand, in her own standing heights: across (+ is right) and up from her
-- feet.

local _, ns = ...
local Noir = { KEY = "noir", LABEL = "Noir", CLASSES = { ROGUE = true }, RESTED = "office", AWAY = "street",
    PAINTED_FOR = "Rose", OUTFIT_SETTING = "noirOutfit", FX = { rain = true, glass = true, splashes = true } }
ns.AFKNoir = Noir

local SIT_CHAIR, STAND = 103, 0

-- She stands this far in front of the camera; any distance works, as she's sized to the painting.
Noir.CAMERA = { distance = 12, z = 1.5, fov = 0.8 }

Noir.SCENES = {
    office = {
        art = "noir_office", aspect = 1376 / 768,
        me = { feet = { 0.478, 0.811 }, height = 0.80, yaw = math.pi + 0.25, anim = SIT_CHAIR },
        light = { dir = { 0.5, 0.6, -0.6 }, ambient = 0.42, diffuse = 0.9 },
        ember = { 0.367, 0.078 },           -- her hands, clasped over her knees
        fire = { 0.865, 0.63, 0.16 },       -- the fireplace's opening: across, down, size
        -- Rose painted into the scene (her own art): no 3D model; the ember and smoke on her
        -- painted cigarette and her eyes' glow, all measured on the painting
        painted = { art = "noir_office_rose", ember = { 0.5254, 0.3639 },
                    eyes = { { 0.6341, 0.3418 }, { 0.6584, 0.3424 } }, eyeSize = 0.035,
                    fire = { 0.872, 0.612, 0.16 },
                    -- taking a drag: these frames fade in over the area around her, one after
                    -- another, then back; tip is where the cigarette's end is in each
                    region = { 0.4491, 0.125, 0.7805, 0.7448 },
                    frames = { { file = "noir_office_rose_half", tip = { 0.6065, 0.3815 } },
                               { file = "noir_office_rose_lips", tip = { 0.6132, 0.3793 } } },
                    mouth = { 0.6483, 0.3854 },
                    -- rain running down the two window panes, and the fireplace's opening
                    -- (clip) with the line the flames rise from (bed: left, right, down)
                    glass = { { 0.1235, 0.1563, 0.2311, 0.5703 }, { 0.2456, 0.1563, 0.3532, 0.5625 } },
                    hearth = { clip = { 0.8081, 0.4427, 0.9448, 0.7135 }, bed = { 0.835, 0.93, 0.69 } },
                    -- her video of this painting (see MOTION below), from its 4K clip, every
                    -- frame (24 a second): the window's rain, the fire, and her with her smoke
                    -- (on top)
                    motion = { base = "noir_office_motion", frames = 223, fps = 24, parts = {
                        { file = "noir_office_motion_window", count = 12, cols = 5, rows = 4, cw = 731, ch = 922,
                          size = 4096, region = { 0.1124, 0.0208, 0.3643, 0.5903 } },
                        { file = "noir_office_motion_fire", count = 8, cols = 6, rows = 5, cw = 645, ch = 720,
                          size = 4096, region = { 0.7946, 0.4028, 0.9612, 0.7361 } },
                        { file = "noir_office_motion", count = 25, cols = 3, rows = 3, cw = 1365, ch = 1365,
                          size = 4096, region = { 0.3372, 0.0, 0.7713, 0.75 } } } } },
    },
    street = {
        art = "noir_street", aspect = 1376 / 768,
        me = { feet = { 0.30, 0.865 }, height = 0.47, yaw = math.pi - 0.35, roll = 0.12, anim = STAND, drags = true },
        light = { dir = { 0.3, 0.6, -0.75 }, ambient = 0.4, diffuse = 0.85 },
        ember = { 0.13, 0.47 },             -- her hand at her side
        mouth = { 0.02, 0.88 },             -- where the ember goes while she takes a drag
        lamp = { 0.235, 0.10, 0.20 },       -- the lantern
        rain = true, fog = true,
        painted = { art = "noir_street_rose", ember = { 0.3770, 0.2978 },
                    eyes = { { 0.3177, 0.2757 }, { 0.3317, 0.2777 } }, eyeSize = 0.03,
                    lamp = { 0.234, 0.098, 0.20 },
                    region = { 0.2166, 0.1667, 0.4128, 0.5833 },
                    frames = { { file = "noir_street_rose_half", tip = { 0.3575, 0.2987 } },
                               { file = "noir_street_rose_lips", tip = { 0.3601, 0.2947 } } },
                    mouth = { 0.3256, 0.3099 },
                    splash = { 0.0, 0.70, 1.0, 0.99 },  -- where the rain splashes on the cobbles
                    -- her video, of a new painting (no chalk outline, a taller lamp), from its 4K
                    -- clip, every frame (24 a second): the rain falls over the whole picture, so
                    -- the whole frame plays, one frame to each 4096 x 2048 atlas
                    motion = { base = "noir_street_motion", frames = 168, fps = 24, parts = {
                        { file = "noir_street_motion", count = 168, cols = 1, rows = 1, cw = 3641, ch = 2048,
                          size = 4096, sizeH = 2048, region = { 0.0039, 0.0, 0.9961, 1.0 } } },
                        -- the clip is one draw on the cigarette and one breath of smoke; looped, she
                        -- chain-smokes. She rests (tools/noir_rest.py) and smokes every minute or so.
                        rest = { file = "noir_street_motion_rest", region = { 0.2197, 0.0000, 0.5467, 0.8945 },
                                 coords = { 0, 0.58594, 0, 0.89453 }, window = { 0, 3 }, fade = 0.4,
                                 first = { 20, 40 }, every = { 50, 110 } } } },
    },
}

-- Dressed for the part ("Noir outfit" in the AFK settings): the classic Tuxedo Shirt, Tuxedo
-- Pants and Tuxedo Jacket, with Dress Shoes. Off, she wears her own gear.
Noir.OUTFIT = { 10034, 10035, 10036, 6836 }

Noir.TITLES = { office = "After hours", street = "Waiting in the rain" }
Noir.LINES = {
    office = {
        "Rain on the glass. Coin on the desk. Nobody asking where either came from.",
        "Every lockbox in this town has a story. Most of them end with me.",
        "The fire's dying down. So is the trail. Neither of us is in a hurry.",
        "I keep the lights low. People talk more when they can't see your face.",
        "Another night, another pocket lighter than its owner thinks.",
        "Somebody always knows something. I make sure it's me.",
    },
    street = {
        "This city never sleeps. It just closes one eye.",
        "The lamp keeps me honest. The shadows keep me employed.",
        "Rain washes the streets. It never washes the names.",
        "Somebody drew a line around the last fellow who leaned here. I don't plan on needing one.",
        "Every footstep out here has a price. I'm just here to collect.",
        "Somewhere a guard is counting coins that aren't there anymore.",
    },
}

-- The palette: everything drained to gray (her model too), black edges, white words, a white
-- cigarette.
Noir.LOOK = {
    desat = 1, hideWeapons = true,
    back = { 0.03, 0.03, 0.035 }, edges = { 0, 0, 0 },
    firelight = { 1, 0.5, 0.15, base = 0.08, range = 0.1 },
    fog = { 0.55, 0.55, 0.6, 0.08 },
    stick = { 0.93, 0.92, 0.88 },
    smoke = { 0.7, 0.7, 0.72 }, puff = { 0.88, 0.88, 0.9 }, breath = { 0.85, 0.85, 0.88 }, exhale = { 0.86, 0.86, 0.9 },
    words = { name = { 0.95, 0.95, 0.95, size = 34 }, sub = { 0.65, 0.65, 0.68, size = 14 },
              title = { 0.85, 0.85, 0.85, size = 17 }, quote = { 1, 1, 1, size = 15 } },
}

-- === THE RAIN'S PATTER ========================================================
-- Cut from Rose's street video (its quiet stretches, stitched): 20.5 s loops with half-second
-- fades at each end, on the Ambience channel. The next copy starts half a second before one
-- ends, so they overlap and the rain never breaks. Indoors it's muffled, through the window.
Noir.AMBIENCE = { office = "noir_rain_inside.ogg", street = "noir_rain_outside.ogg", length = 20.5, overlap = 0.5 }
Noir.RAIN = Noir.AMBIENCE

-- === MOTION ===================================================================
-- Rose's videos of her paintings (Google Veo, image to video), on by default for the painted
-- scenes (Videos: on/off in the AFK screen's settings, per character). Each scene's video is cut
-- down by tools/noir_motion.py to a still backdrop (<base>_base.blp, the whole picture) and
-- the parts of it that move (up to three: her, the fire, the window; or the whole frame where
-- rain falls everywhere). Each part is a loop of frames packed into atlases (<file>_1.blp
-- onwards, cols x rows cells of cw x ch pixels each) with a soft-edged mask (<file>_mask.tga),
-- played over its region (measured on the painting like everything else). All parts play the
-- same frame at fps, each fading into the next. Nothing is drawn on top while the video plays:
-- its rain, fire, smoke, ember and eyes are all its own.
-- The videos are Rose's alone: they come with a GitHub Desktop copy of the repository, not
-- the download (StealthCombatUI/.gitattributes keeps them out of the zip), with the silent
-- marker Sounds/noir_motion_here.ogg that says they're here.

ns.AFKScenes.New(Noir)
