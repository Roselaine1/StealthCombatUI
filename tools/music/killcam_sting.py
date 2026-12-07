"""Makes the kill-cam's sting, from scratch for this addon (KillCam.lua):

  Sounds/killcam_sting.ogg  a blade's quick "shing", then a dark brass-and-bass stab on a
                            minor chord with a tritone in it, a soft low drum under it, and a
                            dim room tail, about two and a half seconds

Run:  python3 tools/music/killcam_sting.py   (needs numpy, scipy and ffmpeg)
Then: python3 tools/music/volume_copies.py   (its quieter copies, for the volume slider)
"""
import os, subprocess, tempfile
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, fftconvolve

SR = 44100
rng = np.random.default_rng(23)
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "StealthCombatUI", "Sounds")
DUR = 2.6


def env(n, attack, decay):
    t = np.arange(n) / SR
    a = np.clip(t / attack, 0, 1)
    return a * np.exp(-np.maximum(0, t - attack) / decay)


def shing():
    """A blade drawn fast: high noise whose band sweeps up, with a thin metallic ring."""
    n = int(0.45 * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    out = np.zeros(n)
    # sweep the band up in short slices
    step = int(0.01 * SR)
    for i in range(0, n, step):
        k = i / n
        lo = 2500 + 5000 * min(1, k * 3)
        hi = min(SR / 2 - 100, lo * 2.2)
        sl = noise[max(0, i - 2048):i + step]
        f = sosfilt(butter(4, (lo, hi), "bandpass", fs=SR, output="sos"), sl)
        out[i:i + step] = f[-step:][: len(out[i:i + step])]
    out *= env(n, 0.012, 0.07)
    ring = sum(np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * w for f, w in ((5274, 0.5), (7040, 0.3), (8890, 0.2)))
    out += ring * env(n, 0.005, 0.16) * 0.35
    return out


def brass(freq, n, gain):
    """A muted brass voice: a bright saw softened by a low-pass that opens and closes."""
    t = np.arange(n) / SR
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.25) / 0.4, 0, 1)
    ph = np.cumsum(freq * vib) / SR
    saw = 2 * (ph % 1) - 1
    saw += 0.4 * (2 * ((ph * 1.003) % 1) - 1)          # a second, slightly off voice: a section, not one horn
    # the low-pass sweeps down as the note dies, done in blocks
    out = np.zeros(n)
    block = 1024
    zi = None
    for i in range(0, n, block):
        k = (i / SR)
        cut = 300 + 2600 * np.exp(-k / 0.35)
        sos = butter(2, cut, "lowpass", fs=SR, output="sos")
        if zi is None:
            zi = np.zeros((sos.shape[0], 2))
        y, zi = sosfilt(sos, saw[i:i + block], zi=zi)
        out[i:i + block] = y
    return out * env(n, 0.018, 0.9) * gain


def bass(freq, n, gain):
    """An upright bass pluck: a sine with a little second harmonic and a thump at the start."""
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * freq * t) + 0.35 * np.sin(4 * np.pi * freq * t)
    x *= env(n, 0.004, 0.55)
    thump = np.sin(2 * np.pi * 55 * t) * np.exp(-t / 0.06)
    return (x + thump * 0.6) * gain


def drum(n, gain):
    """A soft, low drum under the stab: a falling sine and a puff of low noise."""
    t = np.arange(n) / SR
    f = 62 * (1 + 0.8 * np.exp(-t / 0.03))
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.22)
    puff = sosfilt(butter(2, 300, "lowpass", fs=SR, output="sos"), rng.standard_normal(n)) * np.exp(-t / 0.05)
    return (body + puff * 0.8) * gain


def room(x):
    """A dim room: convolve with a short burst of decaying, darkened noise."""
    n = int(1.4 * SR)
    t = np.arange(n) / SR
    ir = rng.standard_normal(n) * np.exp(-t / 0.35)
    ir = sosfilt(butter(2, 3200, "lowpass", fs=SR, output="sos"), ir)
    ir[0] = 0
    wet = fftconvolve(x, ir)[: len(x)]
    wet /= np.abs(wet).max() + 1e-9
    return x / (np.abs(x).max() + 1e-9) + wet * 0.35


def place(track, sound, at):
    i = int(at * SR)
    end = min(len(track), i + len(sound))
    track[i:end] += sound[:end - i]


track = np.zeros(int(DUR * SR))
place(track, shing() * 0.8, 0.0)
hit = 0.16
n = int((DUR - hit) * SR)
# C minor with the tritone: C3, Eb3, Gb3, Bb3, and C2 under it in the bass
for f, g in ((130.81, 0.5), (155.56, 0.42), (185.00, 0.38), (233.08, 0.3)):
    place(track, brass(f, n, g), hit)
place(track, bass(65.41, n, 0.9), hit)
place(track, drum(int(0.8 * SR), 0.8), hit)
track = room(track)
# soft fade at the end
fade = int(0.35 * SR)
track[-fade:] *= np.linspace(1, 0, fade) ** 2
track = track / (np.abs(track).max() + 1e-9) * 0.7

with tempfile.TemporaryDirectory() as d:
    wav = os.path.join(d, "killcam_sting.wav")
    wavfile.write(wav, SR, (track * 32767).astype(np.int16))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "6",
                    os.path.join(OUT, "killcam_sting.ogg")], check=True)
print("killcam_sting.ogg written")
