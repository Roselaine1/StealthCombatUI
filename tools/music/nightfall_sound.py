"""Makes the Nightfall pop-up's sound, from scratch for this addon (Nightfall.lua):

  Sounds/nightfall_proc.ogg  a shadowy whoosh: dark air rushing in and down, a low pulse under
                             it, and a faint, uneasy shimmer (two close tones beating) as it settles

Run:  python3 tools/music/nightfall_sound.py   (needs numpy, scipy and ffmpeg)
Then: python3 tools/music/volume_copies.py      (the quieter copies for its volume slider)
"""
import os, subprocess, tempfile
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 44100
DUR = 1.25
rng = np.random.default_rng(1794)
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Sounds")

n = int(DUR * SR)
t = np.arange(n) / SR

# the whoosh: noise through a band that sweeps down, swelling in then dying away
noise = rng.standard_normal(n)
out = np.zeros(n)
blocks = 64
edges = np.linspace(0, n, blocks + 1).astype(int)
state = None
for i in range(blocks):
    a, b = edges[i], edges[i + 1]
    k = i / blocks
    centre = 2600 * (1 - k) ** 1.6 + 260
    sos = butter(2, [centre * 0.6, centre * 1.5], "bandpass", fs=SR, output="sos")
    seg = sosfilt(sos, noise[max(0, a - 2048):b])[-(b - a):]
    out[a:b] = seg
env = np.clip(t / 0.16, 0, 1) ** 1.5 * np.exp(-np.clip(t - 0.16, 0, None) / 0.28)
whoosh = out * env

# a low pulse as it lands: a falling sine
f = 95 * (1 + 0.8 * np.exp(-np.clip(t - 0.12, 0, None) / 0.05))
thump = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-np.clip(t - 0.12, 0, None) / 0.18) * (t > 0.12)

# the shimmer: two close high tones beating, fading in late and out
sh_env = np.clip((t - 0.18) / 0.25, 0, 1) * np.exp(-np.clip(t - 0.43, 0, None) / 0.35)
shimmer = (np.sin(2 * np.pi * 880 * t) + np.sin(2 * np.pi * 932.3 * t) + 0.5 * np.sin(2 * np.pi * 1318.5 * t)) * sh_env

mix = whoosh / (np.abs(whoosh).max() + 1e-9) * 0.75 + thump * 0.55 + shimmer * 0.07
mix *= np.clip((DUR - t) / 0.08, 0, 1)
mix = mix / np.abs(mix).max() * 0.8

with tempfile.TemporaryDirectory() as tmp:
    wav = os.path.join(tmp, "nf.wav")
    wavfile.write(wav, SR, (np.repeat(mix[:, None], 2, axis=1) * 32767).astype(np.int16))
    dst = os.path.join(OUT, "nightfall_proc.ogg")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-fflags", "+bitexact", "-flags:a", "+bitexact",
                    "-c:a", "libvorbis", "-q:a", "5", dst], check=True)
    print("wrote", os.path.normpath(dst))
