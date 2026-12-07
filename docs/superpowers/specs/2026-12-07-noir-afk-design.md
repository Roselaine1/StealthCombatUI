# Noir AFK screen (rogue): short design

## Why
Rose wants the rogue's away screen to match the noir feel of its music: gray, smoky, a
detective film still, built from the game's own graphics.

## What it does
- **Rogue only.** It's on by default, with a setting ("Noir scenes") to go back to the
  classic rogue screen. Other classes are unchanged.
- **Two scenes**, both gray. `IsResting()` picks one, and `PLAYER_UPDATE_RESTING` switches
  between them while away:
  - **Office (rested):**
    - her own model sits in a chair (`SitChairMed`, anim 103) behind a desk
      (`fancydesk01`, 198175)
    - an unlit lantern, a book and a mug on the desk
    - a fireplace to one side, trying Kul Tiras `8hu_kultiras_fireplace01` (1934825); if it
      isn't loaded after 2 s, the Stormwind brazier (198067) takes its place
    - light through window blinds falls in diagonal stripes, and the firelight flickers warm
  - **Street (not rested):**
    - she stands beside a Duskwood lamppost (198303), tilted slightly so her shoulder rests
      on it
    - a cone of lamplight, rain streaks and low fog
- **The gray look:**
  - everything is drained of colour (`SetDesaturation(1)`) except the fire
  - an opaque dark backdrop covers the world, the camera doesn't circle, and the edges are
    darkened, with a faint film flicker
- **The cigarette:** there's no model for it. A small orange ember glows brighter now and
  then, and a thin line of gray smoke rises from it (the addon's particles, `wisp`).
- **Text:** in the bottom-left corner, in plain white:
  - her name
  - her level and race
  - "After hours" or "Waiting in the rain" with the zone
  - lines in a detective's inner-monologue voice, a set for each scene
  
  The away timer stays at the top. The classic crest, the bands, the effect and the class
  rows are hidden.
- **Music:** unchanged.
- `/stealthui afk test office` or `test street` previews a scene, so Rose can take the
  screenshots used to line up the 3D pieces.

## Approaches
1. **A staged ModelScene (picked):** her model plus props. This is the only way to get a desk,
   a chair and a lamppost wherever she is.
2. A gray overlay on the real world with the circling camera. Dropped: she can't sit at a desk
   or lean on a pole that isn't there.

## Constraints and fallbacks
- If the client has no `ModelScene` or actors, the classic rogue screen shows (as in the
  tests' mocks).
- Positions, the camera and the ember's screen point live in one data table
  (`ns.AFKNoir.SCENES`), so tuning from screenshots means editing numbers only.
- Nothing is seen in game yet. The first version will be lined up from Rose's screenshots.

## Motion (her videos)
Rose asked for a fully animated scene where she blinks now and then. She made image-to-video
clips of the painted scenes with Google Veo (8–10 s, 1280x720, camera locked), the street from a
new painting (no chalk outline, a taller lamp).
- `tools/noir_motion.py` cuts each clip to a still backdrop (the median frame), the area around
  her as a loop at 12 fps packed into 2048x2048 atlases, and a feathered mask. Textures are BLP2,
  DXT1 with mipmaps (Pillow writes the DXT1 blocks; Pillow's BLP reader checks the result). The
  loop's last frames blend into the frames just before its start, where the two match best.
- In game each frame fades into the next (two textures, one mask), timed from the clock. Every
  atlas is set on a speck of a texture when the scene shows, so none loads mid-loop, and all
  are let go when the screen closes. The ember, smoke and eye glow are the video's own; the
  rain, splashes, window rain, fire and lamp halo are still drawn.
- On by default for the painted scenes, per character: `/stealthui afk motion` falls back to the
  still paintings with their drag frames (also the fallback if the BLPs don't load).
- Rose plays on a 4K TV. The office is built from a 4K upscale of its clip (Google Flow): frames
  of 1365 pixels, nine to a 4096x4096 atlas, 13 atlases (about 145 MB, the same in video memory
  while the screen shows), with a 4096x2048 backdrop; shown about 1.2x at 4K. The street is still
  the 720p clip (2048 atlases, about 3.3x at 4K) until its 4K version comes. Every rebuild stays
  in git history, so settle a clip at 720p before committing its 4K textures.
- Veo didn't add separate blinks; her eyes close while she draws on the cigarette, once a loop.
