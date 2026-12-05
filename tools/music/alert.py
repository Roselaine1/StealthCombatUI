# Original "you've been spotted" sting: a bright, sharp synthetic stab that snaps up in pitch,
# a cracking hit and an orchestral cluster under it. About 1.4 s.
import numpy as np, sys
from scipy.signal import lfilter, butter, fftconvolve
sr = 44100; rng = np.random.default_rng(5)
def lp(x, fc): b, a = butter(2, fc / (sr / 2)); return lfilter(b, a, x)
def hp(x, fc): b, a = butter(2, fc / (sr / 2), "high"); return lfilter(b, a, x)
D = 1.4; m = int(sr * D); t = np.arange(m) / sr
x = np.zeros(m)
# the stab: two detuned square-ish tones a tritone apart, snapping up a fifth in 40 ms
for base, g in ((880.0, 1.0), (1244.5, 0.7)):
    f = base * (1 + 0.5 * np.minimum(1, t / 0.04))
    ph = np.cumsum(f) / sr
    sq = np.tanh(np.sin(2 * np.pi * ph) * 4) + 0.5 * np.tanh(np.sin(2 * np.pi * ph * 1.005) * 4)
    x += sq * np.exp(-t * 5.5) * np.minimum(1, t / 0.002) * g * 0.22
# crack
x += hp(rng.normal(0, 1, m), 2500) * np.exp(-t * 35) * 0.45
# orchestral cluster (low brass/strings), quick swell and fall
cl = np.zeros(m)
for n in (38, 44, 50, 51, 56):
    f = 440 * 2 ** ((n - 69) / 12)
    for d in (-0.08, 0.08): cl += 2 * ((f * (1 + d / 12) * t + rng.uniform()) % 1) - 1
cl = lp(cl, 1800) * np.minimum(1, t / 0.01) * np.exp(-t * 2.5)
x += cl * 0.07
# boom
x += np.sin(2 * np.pi * (42 * t + 70 * (1 - np.exp(-t * 25)) / 25)) * np.exp(-t * 4.5) * 0.7
x *= np.clip((D - t) / 0.2, 0, 1)
irn = int(sr * 1.3); ir = lp(rng.normal(0, 1, irn), 6000) * np.exp(-np.arange(irn) / sr * 3.5); ir /= np.sqrt(np.sum(ir ** 2))
st = np.stack([x * 0.85 + fftconvolve(x, ir)[:m] * 0.35, x * 0.85 + fftconvolve(x, np.roll(ir, 51))[:m] * 0.35], 1)
st *= 10 ** (-1 / 20) / np.max(np.abs(st))
(st * 32767).astype(np.int16).tofile(sys.argv[1])
