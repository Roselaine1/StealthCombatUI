# Original "spotted" sting: a sword drawn sharply from its scabbard, then a low drum and a short
# brass-and-strings stab. The sword is modelled like real metal: friction noise exciting resonant
# blade modes while the scrape rises in pitch, a crack as the tip clears, and a long bright ring
# from detuned mode pairs (the shimmer of a vibrating blade).
import numpy as np, sys
from scipy.signal import lfilter, butter, fftconvolve
sr = 44100; rng = np.random.default_rng(41)
def hz(n): return 440.0 * 2 ** ((n - 69) / 12)
def saw(f, n, ph=0.0): t = np.arange(n) / sr; return 2 * ((f * t + ph) % 1.0) - 1
def lp(x, fc, o=2): b, a = butter(o, min(fc, sr * 0.45) / (sr / 2)); return lfilter(b, a, x)
def hp(x, fc, o=2): b, a = butter(o, fc / (sr / 2), "high"); return lfilter(b, a, x)
def T(d): return np.arange(int(sr * d)) / sr
def reson(x, f, q):                      # a two-pole resonator: one ringing mode of the metal
    r = np.exp(-np.pi * f / q / sr); w = 2 * np.pi * f / sr
    return lfilter([1 - r], [1, -2 * r * np.cos(w), r * r], x)
D = 1.6; x = np.zeros(int(sr * D))
def place(sig, at=0.0, g=1.0):
    s = int(at * sr); e = min(len(x), s + len(sig)); x[s:e] += sig[:e - s] * g

# 1. the scrape: friction along the scabbard, 0.22 s, getting faster and brighter
sd = 0.22; t = T(sd); n = len(t)
rough = rng.normal(0, 1, n) * (1 + 0.6 * np.sign(np.sin(2 * np.pi * np.cumsum(180 + 900 * t / sd) / sr)))  # grain of the scrape
env = (t / sd) ** 1.6 * (1 - 0.15 * np.cos(2 * np.pi * 37 * t))
excite = hp(rough * env, 1500)
# a sweeping comb (the blade's edge singing as it slides): delay shrinks, pitch rises ~2.2k -> 5.5k
y = np.zeros(n); f0, f1 = 2200, 5500
for i in range(n):
    d = sr / (f0 + (f1 - f0) * (i / n) ** 1.3)
    k = int(d); fr = d - k
    back = (y[i - k] * (1 - fr) + y[i - k - 1] * fr) if i - k - 1 >= 0 else 0.0
    y[i] = excite[i] + 0.82 * back
scrape = sum(reson(y, f, 60) * g for f, g in ((3900, 1), (5300, 0.8), (7400, 0.6), (9800, 0.4)))
scrape = scrape / np.max(np.abs(scrape)) * env
place(scrape, 0.0, 1.1)
place(hp(rng.normal(0, 1, n) * env, 6000), 0.0, 0.12)                     # air in the friction

# 2. the clear: a sharp crack as the tip leaves the scabbard
clr = T(0.03); crack = hp(rng.normal(0, 1, len(clr)), 3000) * np.exp(-clr * 300)
place(crack, sd, 0.9)

# 3. the ring: blade modes in detuned pairs (they beat against each other: the shimmer)
ring_d = 1.35; rt = T(ring_d)
ring = np.zeros(len(rt))
for f, g, dec in ((2970, 0.6, 3.0), (4410, 1.0, 3.4), (6230, 0.8, 4.0), (8460, 0.55, 5.0), (11080, 0.35, 6.5)):
    for det in (-0.0022, 0.0022):
        ring += np.sin(2 * np.pi * f * (1 + det) * rt + rng.uniform(0, 6.28)) * g * np.exp(-rt * dec)
ring *= np.minimum(1, rt / 0.002)
place(ring / np.max(np.abs(ring)), sd, 0.65)

# 4. then the low drum and a short brass-and-strings stab (as before, a touch later and lower)
def timp(nn, d=1.1):
    t = T(d); return np.sin(2 * np.pi * hz(nn) * t * (1 + 0.05 * np.exp(-t * 10))) * np.exp(-t * 3.2) + lp(rng.normal(0, 1, len(t)), 300) * np.exp(-t * 30) * 0.5
def section(notes, d, cutoff, det):
    t = T(d); s = sum(saw(hz(nn) * (1 + dd / 1200), len(t), rng.uniform()) for nn in notes for dd in det)
    fe = np.exp(-t / 0.12); return (lp(s, 800) * (1 - fe) + lp(s, cutoff) * fe) * np.minimum(1, t / 0.008)
hitat = sd + 0.06
place(timp(29), hitat, 0.6)
place(section([50, 53, 57, 62], 0.55, 4500, (-9, 0, 9)) * np.exp(-T(0.55) * 6), hitat, 0.06)
place(section([38, 45, 50], 0.6, 2400, (-7, 7)) * np.exp(-T(0.6) * 5), hitat, 0.06)

# room, master
irn = int(sr * 1.1); ti = np.arange(irn) / sr
st = []
for c in range(2):
    ir = lp(rng.normal(0, 1, irn), 7000, 1) * np.exp(-ti * 3.4); ir /= np.sqrt(np.sum(ir ** 2))
    st.append(x * 0.85 + fftconvolve(x, ir)[:len(x)] * 0.3)
st = np.stack(st, 1)
st[:, 0] *= 1.0; st[:, 1] = np.roll(st[:, 1], 9)                          # a little width
fade = np.clip((D - np.arange(len(x)) / sr) / 0.25, 0, 1)[:, None]
st = np.tanh(st * fade / np.max(np.abs(st)) * 1.15) / np.tanh(1.15) * 10 ** (-1 / 20)
(st * 32767).astype(np.int16).tofile(sys.argv[1])
