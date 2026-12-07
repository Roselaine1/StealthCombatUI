Your sounds live in this folder. Included now:
  honor.ogg - "Back to the pit" (Darkest Dungeon)
  death.ogg - "Overconfidence..." (Darkest Dungeon)
  stealth.ogg    - sneaking music while you're stealthed (original, played with real sampled instruments)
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

Your own alert (when something knocks you out of stealth): my_alert.ogg (the sound) and my_alertphase.ogg
(alert music, played until the fight ends). /stealthui stealthmusic shows the settings; testalert plays it.

AFK music: afk_<class>.ogg plays while that class's AFK screen is up (every class but warlock included).
With afk_<class>_2, _3 ... alongside it (Rose's rogue has four more, in a GitHub Desktop copy only),
they play one after another as a soundtrack. Your own my_afk_<class>.ogg or .mp3 takes its place. Add my_afk_<class>_2, my_afk_<class>_3 ...
(up to _9, .ogg or .mp3) for a soundtrack: they play one after another, round and round,
starting from a random one.

Codec calls (whispers): codec.ogg is the ring. Your own my_codec.ogg or .mp3 takes its place.
my_codec_open.ogg plays as the codec slides open, my_codec_close.ogg when you hang up (only if you have them).
/stealthui codec test makes a test call.
