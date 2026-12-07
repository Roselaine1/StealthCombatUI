"""Makes the kill-cam's two sounds, from scratch for this addon (KillCam.lua):

  killcam_slash.ogg  a dagger slash: a fast swish of air that rises in pitch, a thin metallic
                     shing as the edge passes, and a crisp, short cut at the end
  killcam_stamp.ogg  a rubber stamp slammed onto papers on a wooden desk: a hard, deep thud,
                     a small wooden knock and a papery slap under it, in a small, quiet room

Run:  python3 tools/music/killcam_sounds.py [OUT_DIR]   (needs numpy, scipy and ffmpeg)
      OUT_DIR defaults to StealthCombatUI/Sounds. Then tools/music/volume_copies.py for the
      quieter copies the volume slider uses.
"""
import os, sys, subprocess, tempfile
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, fftconvolve

SR = 44100
rng = np.random.default_rng(6770)
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Sounds")


def t_of(dur):
    return np.arange(int(dur * SR)) / SR


def band(x, lo, hi, order=2):
    return sosfilt(butter(order, (lo, hi), "bandpass", fs=SR, output="sos"), x)


def low(x, f, order=2):
    return sosfilt(butter(order, f, "lowpass", fs=SR, output="sos"), x)


def high(x, f, order=2):
    return sosfilt(butter(order, f, "highpass", fs=SR, output="sos"), x)


def sweep_noise(dur, f0, f1, width=0.6, curve=1.0):
    """Noise whose band slides from f0 to f1: air moving past something fast."""
    n = int(dur * SR)
    noise = rng.standard_normal(n + 4096)
    out = np.zeros(n)
    step = 256
    for i in range(0, n, step):
        k = (i / n) ** curve
        fc = f0 * (f1 / f0) ** k
        lo, hi = fc * (1 - width / 2), min(SR / 2 - 200, fc * (1 + width / 2))
        y = band(noise[i:i + step + 4096], lo, hi)[4096:4096 + step]
        out[i:i + step] = y[: len(out[i:i + step])]
    return out


def place(track, sound, at):
    """Add a sound in at a time, its last 15 ms faded so nothing ends with a click."""
    sound = sound.copy()
    k = min(len(sound), int(0.015 * SR))
    sound[-k:] *= np.linspace(1, 0, k)
    i = int(at * SR)
    end = min(len(track), i + len(sound))
    track[i:end] += sound[:end - i]


def room(x, size=0.25, mix=0.18, dark=4000):
    n = int(size * 3 * SR)
    t = np.arange(n) / SR
    ir = low(rng.standard_normal(n), dark) * np.exp(-t / size)
    ir[: int(0.004 * SR)] = 0  # the first reflection a few milliseconds later
    wet = fftconvolve(x, ir)[: len(x)]
    wet /= np.abs(wet).max() + 1e-9
    return x / (np.abs(x).max() + 1e-9) + wet * mix


def write(name, x, peak=0.85):
    x = x / (np.abs(x).max() + 1e-9) * peak
    fade = int(0.02 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    with tempfile.TemporaryDirectory() as d:
        wav = os.path.join(d, name + ".wav")
        wavfile.write(wav, SR, (x * 32767).astype(np.int16))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "6",
                        os.path.join(OUT, name + ".ogg")], check=True)


# === THE SLASH ================================================================
# starts right away (the slash is drawn the moment it plays) and is over in half a second

slash = np.zeros(int(0.7 * SR))
# the swish: rising, swelling, then cut off as the blade passes
dur = 0.16
t = t_of(dur)
swish = sweep_noise(dur, 900, 6500, width=0.9, curve=0.8)
swish *= np.clip(t / 0.11, 0, 1) ** 1.6 * np.exp(-np.maximum(0, t - 0.11) / 0.02)
place(slash, swish * 0.9, 0.0)
# the shing: a thin metal ring with a few out-of-tune partials, falling a touch in pitch
t = t_of(0.5)
ring = np.zeros_like(t)
for f, a, dec in ((3320, 1.0, 0.16), (4870, 0.7, 0.11), (6930, 0.45, 0.08), (9150, 0.3, 0.05)):
    ph = 2 * np.pi * np.cumsum(f * (1 - 0.012 * (1 - np.exp(-t / 0.05)))) / SR
    ring += a * np.sin(ph + rng.uniform(0, 6)) * np.exp(-t / dec)
ring *= np.clip(t / 0.003, 0, 1)
scrape = high(rng.standard_normal(len(t)), 5000) * np.exp(-t / 0.035) * 0.5
place(slash, (ring * 0.45 + scrape) * 0.8, 0.10)
# the cut: a short, crisp tear and a small low thump
t = t_of(0.12)
tear = band(rng.standard_normal(len(t)), 900, 3500) * np.exp(-t / 0.018)
thump = np.sin(2 * np.pi * np.cumsum(190 * (1 + 0.5 * np.exp(-t / 0.01))) / SR) * np.exp(-t / 0.03)
place(slash, tear * 0.7 + thump * 0.55, 0.125)
slash = room(slash, size=0.12, mix=0.12, dark=6000)
write("killcam_slash", slash)

# === THE STAMP ================================================================
# lands on the first sample (it plays as the stamp hits): a hard, heavy thud first, the rest under it

stamp = np.zeros(int(0.6 * SR))
t = t_of(0.45)
# the thud: the stamp's weight driven into the desk, a deep knock that drops in pitch fast
thud = np.sin(2 * np.pi * np.cumsum(55 * (1 + 1.8 * np.exp(-t / 0.007))) / SR) * np.exp(-t / 0.055)
body = np.sin(2 * np.pi * np.cumsum(115 * (1 + 0.8 * np.exp(-t / 0.006))) / SR) * np.exp(-t / 0.03)
# the hit's edge: a short, dark click so it lands hard instead of swelling in
edge = low(rng.standard_normal(len(t)) * np.exp(-t / 0.0015), 2500, order=4) * 3
# the desk's wood: a resonant, hollow knock
wood = band(rng.standard_normal(len(t)) * np.exp(-t / 0.004), 420, 900, order=4) * 6
wood += np.sin(2 * np.pi * 240 * t) * np.exp(-t / 0.045) * 0.5
# the paper: a quick, bright slap
paper = high(rng.standard_normal(len(t)), 1800) * np.exp(-t / 0.012)
hit = thud * 1.6 + body * 0.8 + edge * 0.5 + wood * 0.4 + paper * 0.3
hit = np.tanh(hit * 1.5) / np.tanh(1.5)      # driven a little: denser, harder
place(stamp, hit, 0.0)
# a tiny rattle of the stamp settling
t = t_of(0.05)
settle = band(rng.standard_normal(len(t)), 1500, 5000) * np.exp(-t / 0.006) * 0.15
place(stamp, settle, 0.07)
stamp = room(stamp, size=0.16, mix=0.12, dark=3000)
write("killcam_stamp", stamp, peak=0.9)

print("killcam_slash.ogg, killcam_stamp.ogg written to", OUT)
