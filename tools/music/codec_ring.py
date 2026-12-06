"""Makes Sounds/codec.ogg: the codec window's incoming-call ring, made from scratch for this addon.

A short burst of radio static, then two quick electronic chirps (each a fast trill between two
tones). Run:  python3 tools/music/codec_ring.py   (needs numpy, scipy and ffmpeg)
"""
import os, subprocess, tempfile
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 44100
rng = np.random.default_rng(7)

def env(n, attack=0.004, release=0.03):
    e = np.ones(n)
    a, r = int(attack * SR), int(release * SR)
    e[:a] = np.linspace(0, 1, a)
    e[-r:] = np.linspace(1, 0, r)
    return e

def static(dur):
    n = int(dur * SR)
    x = rng.standard_normal(n)
    x = sosfilt(butter(4, [900, 6000], "bandpass", fs=SR, output="sos"), x)
    crackle = (rng.random(n) < 0.004) * rng.standard_normal(n) * 4
    return (x + crackle) * env(n, 0.002, 0.06) * np.linspace(1, 0.3, n)

def chirp(dur, f1, f2, rate=34):
    n = int(dur * SR)
    t = np.arange(n) / SR
    which = (np.floor(t * rate) % 2).astype(bool)   # trill between the two tones
    f = np.where(which, f2, f1)
    phase = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sign(np.sin(phase)) * 0.5 + np.sin(phase) * 0.5   # soft square
    tone = sosfilt(butter(2, 5000, "lowpass", fs=SR, output="sos"), tone)
    return tone * env(n, 0.003, 0.025)

parts = [static(0.16) * 0.35, np.zeros(int(0.03 * SR)),
         chirp(0.17, 1245, 1661), np.zeros(int(0.07 * SR)),
         chirp(0.17, 1245, 1661), np.zeros(int(0.12 * SR))]
x = np.concatenate(parts)
x = x / np.max(np.abs(x)) * 0.6

out = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Sounds", "codec.ogg")
with tempfile.TemporaryDirectory() as d:
    wav = os.path.join(d, "codec.wav")
    wavfile.write(wav, SR, (x * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "6", out], check=True)
print("wrote", os.path.abspath(out))
