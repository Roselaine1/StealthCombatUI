Your sounds live in this folder. Included now:
  honor.ogg - "Back to the pit" (Darkest Dungeon)
  death.ogg - "Overconfidence..." (Darkest Dungeon)
  stealth.ogg    - sneaking music while you're stealthed (original, played with real sampled instruments)
  alert.ogg      - the sting when you're knocked out of stealth: a real blade drawn, then an orchestra hit
  alert_blade.ogg / alert_orchestra.ogg / alert_impact.ogg - the three sting choices;
                   pick one with /stealthui stealthmusic alert alert_orchestra.ogg
  alertphase.ogg - about 20 seconds of alert music after the sting (original)
Replace any file with your own anytime (same name), then restart the game.


  honor.ogg  - plays on an honorable kill
  death.ogg  - plays when you die in PvP

Duels use the same two files: winning plays honor.ogg, losing plays death.ogg.

.ogg and .mp3 both work. To use other file names, type in game:
  /stealthui pvpsound honor myfile.mp3
  /stealthui pvpsound death myotherfile.ogg

Fully restart the game after adding new files (/reload is not enough).
Test with: /stealthui pvpsound test honor   or   /stealthui pvpsound test death

Stealth soundtrack: /stealthui stealthmusic shows its settings; /stealthui stealthmusic test plays it.

Credits for the stealth soundtrack: see CREDITS.txt.

Your own music for stealth: name the file starting with my_ (for example my_stealth.mp3).
Files starting with my_ stay on your computer: GitHub Desktop never uploads them.
Then type /stealthui stealthmusic file my_stealth.mp3 and fully restart the game.
