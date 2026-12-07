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
