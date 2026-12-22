"""Makes the quieter copies of StealthCombatUI's sound effects, for their volume sliders.

WoW can't set one sound's volume, so each effect comes in four copies in Sounds: name.ogg at
full, then name_75.ogg, name_50.ogg and name_25.ogg (three quarters, half and a quarter as
loud); ns.PlayEffect picks the one nearest the slider. Run this again after changing an effect:

  python3 tools/music/volume_copies.py   (needs ffmpeg)
"""
import os, subprocess

SOUNDS = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Sounds")
EFFECTS = ["lock_click", "lock_open", "lock_fail", "noir_rain_inside", "noir_rain_outside", "frontier_fire_inside", "frontier_fire_outside", "killcam_slash", "killcam_stamp", "nightfall_proc"]

for name in EFFECTS:
    src = os.path.join(SOUNDS, name + ".ogg")
    if not os.path.exists(src):
        print("missing", src)
        continue
    for pct in (75, 50, 25):
        dst = os.path.join(SOUNDS, "%s_%d.ogg" % (name, pct))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", src, "-fflags", "+bitexact", "-flags:a", "+bitexact", "-af", "volume=%.2f" % (pct / 100),
                        "-c:a", "libvorbis", "-q:a", "5", dst], check=True)
    print(name, "copies made")
