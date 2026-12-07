"""Makes the lockpicking tumblers' sounds, from scratch for this addon (Tumblers.lua):

  Sounds/lock_click.ogg  a pin setting: a small, bright metal tick
  Sounds/lock_open.ogg   the plug turning: a softer tick, then a solid clack with a low thunk
  Sounds/lock_fail.ogg   the pins dropping: a quick scatter of ticks and a dull knock

Run:  python3 tools/music/lock_sounds.py   (needs numpy, scipy and ffmpeg)
"""
import os, subprocess, tempfile
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 44100
rng = np.random.default_rng(11)
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Sounds")


def silence(dur):
    return np.zeros(int(dur * SR))


def tick(gain=1.0, ring=3200, decay=0.018, band=(2500, 9000)):
    """A tiny metal-on-metal tick: a filtered noise burst with a short ring."""
    n = int(0.06 * SR)
    t = np.arange(n) / SR
    burst = rng.standard_normal(n) * np.exp(-t / 0.002)
    burst = sosfilt(butter(4, band, "bandpass", fs=SR, output="sos"), burst)
    tone = np.sin(2 * np.pi * ring * t) * np.exp(-t / decay) * 0.5
    return (burst + tone) * gain


def thunk(freq=110, dur=0.18, gain=1.0):
    """A low, dull knock: a falling sine with a fast decay."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    f = freq * (1 + 0.6 * np.exp(-t / 0.02))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.045) * gain


def place(track, sound, at):
    i = int(at * SR)
    end = min(len(track), i + len(sound))
    track[i:end] += sound[:end - i]


def finish(x):
    x = x / (np.abs(x).max() + 1e-9) * 0.85
    fade = int(0.01 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    return x


def write(name, x):
    with tempfile.TemporaryDirectory() as d:
        wav = os.path.join(d, name + ".wav")
        wavfile.write(wav, SR, (finish(x) * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "6",
                        os.path.join(OUT, name + ".ogg")], check=True)


# a pin setting
click = silence(0.09)
place(click, tick(1.0, ring=3400), 0)
place(click, tick(0.25, ring=2600, decay=0.01), 0.012)   # the pin's little bounce
write("lock_click", click * 0.7)

# the plug turning
opened = silence(0.42)
place(opened, tick(0.5, ring=3000), 0)
place(opened, tick(1.0, ring=1900, decay=0.03, band=(1200, 6000)), 0.09)
place(opened, thunk(95, 0.25, 0.9), 0.09)
place(opened, tick(0.3, ring=2400, decay=0.012), 0.2)
write("lock_open", opened)

# the pins dropping
failed = silence(0.4)
for k in range(6):
    place(failed, tick(rng.uniform(0.35, 0.8), ring=rng.uniform(2600, 4200), decay=0.01), 0.01 + k * 0.025 + rng.uniform(0, 0.012))
place(failed, thunk(140, 0.2, 0.6), 0.03)
write("lock_fail", failed)
print("lock_click.ogg, lock_open.ogg, lock_fail.ogg written")
