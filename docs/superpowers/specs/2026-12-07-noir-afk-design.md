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
- Rose plays on a 4K TV and wants the video itself wherever it can be, with none of the
  drawn effects (rain, splashes, fog, flames, sparks, firelight, halo, ember, smoke, eyes, film
  flicker) while it plays. She picked "every moving part, 4K": each scene is a backdrop plus
  up to three moving parts, played in step from one clock, each with its own atlases and mask.
  - Every frame of the clips (24 a second, as high as they go; she asked for the most).
  - Office (4K clip, loop 17..239, 223 frames): the window's rain (731x922 cells, 12 atlases),
    the fire (645x720, 8 atlases) and her with her smoke (1365x1365, 25 atlases), about 490 MB.
  - Street (4K clip, loop 16..183, 168 frames): its rain falls everywhere, so the whole frame,
    one frame to each 4096x2048 atlas (3641x2048, 0.95x of 4K), about 900 MB.
  - They're hers alone: StealthCombatUI/.gitattributes keeps them (and a silent marker sound,
    Sounds/noir_motion_here.ogg) out of the release zip, so they come only with a GitHub
    Desktop copy. The addon plays the marker to see whether they're there; without them the
    painted stills show.
  - Every atlas is set on a speck of a texture when the scene shows (that much video memory
    while the AFK screen is up, one scene at a time) and let go when it closes.
  - Every rebuild stays in git history, so settle a clip before committing its 4K textures.
- The noir scene steps on every frame the game draws (the AFK driver's 30-a-second limit gave a
  60 Hz screen about 20 uneven updates); the stills' random flickers stay at about 20 a second.
- The video's sound is never played (textures only), except its rain: the street clip's quiet
  stretches stitched into a 20.5 s loop on the Ambience channel (muffled indoors).
- While a painted scene covers the screen, the world behind it is drawn at render scale 0.33 (the
  game still draws it every frame, in the same frame as the scene); hers comes back on return,
  or at the next login if the game closed while away.
- Coming back, the screen fades out into the world over 0.8 s as the interface fades in (a
  fight, death or loading screen: straight back).
- Veo didn't add separate blinks; her eyes close while she draws on the cigarette, once a loop.
- Each clip is one draw on the cigarette and one breath of smoke, so looped she looked like a chain
  smoker (Rose, 2026-12-07). The street now rests: `tools/noir_rest.py` finds everything that moves
  when she smokes (her head, arm, dress and the smoke; not the rain or the ground's splashes) and
  cuts that area, soft-edged, out of a resting frame (`noir_street_motion_rest.tga`). It lies over
  the video, which keeps playing (the rain everywhere else stays live). Every 50-110 s (the first
  after 20-40 s) it fades out while the video is at its resting frames, the video plays one round
  (the draw, the smoke), and it fades back in at the resting frames again, so nothing jumps.
