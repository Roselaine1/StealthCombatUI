# Narrator captions and lockpicking tumblers — design

Rose's picks from the new-ideas list (2026-12-07): the noir narrator, with cussing welcome, and
the lockpicking tumblers ("i love the lockpicking tumblers").

## Narrator captions (Narrator.lua, module "Narrator", all classes)

A detective's voice-over as subtitles, now and then, after something worth a line.

- **Look:** one line of white subtitle text, bottom-centre above the action bars, typed out
  letter by letter (like the codec), held about five seconds, then faded.
- **When:** a lockbox opened (the Shadow Ledger tells it), a pickpocket haul of 50 silver or
  more (the ledger), Vanishing or melding out of a fight (stealth gained mid-fight, and the
  fight over soon after), killing a rare, walking into a capital at night (game clock 20:00 to
  05:00), dying, a long stalk (two minutes stealthed), being spotted (the stealth music's red
  "!"), a Sap landing, coming back from AFK.
- **How often:** rarely. Each kind of moment has a chance; at most one line every three minutes
  (death and a rare kill come through anyway); never mid-fight: a line earned in a fight waits
  for it to end (the latest one wins); no line repeats until the rest of its kind have been said.
- **Language:** salty by default (Rose asked for cussing); "Clean language" swaps every line for
  a clean version.
- **Not:** voice (text only); anything the game keeps secret in a fight is simply skipped.

## Lockpicking tumblers (Tumblers.lua, module "Tumblers", rogues)

While Pick Lock casts (from the lockpicking window, a door or a chest), a lock appears above the
cast bar: five pin stacks clicking up to the shear line one by one, spread over the cast; on
success the plug turns with a heavier clack and it fades; interrupted or failed, the pins drop
with a rattle and it fades. Purely for show: the spell does the work.

- Sounds are original, made by tools/music/lock_sounds.py: a pin click, the plug turning, the
  pins dropping (Sounds/lock_click.ogg, lock_open.ogg, lock_fail.ogg).
- "Tumbler sounds" turns the sounds off.

## Approaches

1. **Their own modules (picked):** both switch on and off in the settings like everything else,
   and each sits in its own file.
2. Inside the Ledger and Lockpick modules: dropped, because the tumblers should show for any
   Pick Lock (doors and chests too), and the narrator listens to far more than the ledger.

## Kill-cam (added the same day)

Rose liked the kill-cam mock-up and asked for it small in her UI, with high-quality art. She chose
"the target's last look" and art rendered in code.

- **When:** your Eviscerate going off (any rank), and the target dead within 0.6 s. If the game keeps
  the spell hidden mid-fight, combo points spent (not lost to a dying target) right after the hidden
  cast mark it as a finisher instead. Each target only once.
- **What:** a 256x168 window (drag it while `/stealthui killcam` shows it, Ctrl-scroll to size, `reset`).
  Inside the bezel: the target's own 3D model (ModelScene, `SetModelByUnit("target")`), desaturated,
  the camera on its face and pushing in slightly; letterbox bars; a white flash; a red slash drawn left
  to right; the death animation at 0.3 s; the caption ("Eviscerate · name") in the bottom bar; a CASE
  CLOSED stamp slamming down at 0.55 s; out over 0.5 s after 2.6 s. Never takes clicks in a real kill.
- **Art:** `Textures/killcam_frame`, `killcam_slash`, `killcam_stamp`, rendered by
  `tools/art/render_assets.py` at two texture pixels per UI unit (sharp on her 4K screen).
- **Rose's own look:** she asked to build the screen from her own assets, "like an actual screen", and chose
  a detective's film viewer. She made the viewer (chroma-key green), the slash and the stamp (on white) with
  her image tool; `tools/art/own_assets.py` keys and cuts them into `killcam_viewer`, `killcam_glass` (the
  glass's edge darkening and lamp glare, made from the screen's shape), `killcam_slash_ink` and
  `killcam_stamp_ink`. The window takes the viewer's shape (200 x 187), the face plays behind its glass, and
  the caption is just the name. These, a silent marker (`Sounds/killcam_own_here.ogg`) and her sounds are
  export-ignored; without the marker the rendered look shows.
- **Sound:** the synthesized brass sting was taken out (Rose didn't like it), and making her own sounds
  didn't work out, so `tools/music/killcam_sounds.py` makes a slash (swish, metal ring, crisp cut; she
  liked it first time) and a stamp (made harder, then deeper "like it's hitting wood" at her ask: a thick desk's
  low wooden modes, a thud of weight behind them, a dark knock; then a slight reverb). The slash plays as it's drawn and the stamp as it lands, in both looks, at "Kill-cam volume"
  (copies from tools/music/volume_copies.py). On a player's kill, while her PvP kill sound is on, they
  don't play, so they never talk over it.
