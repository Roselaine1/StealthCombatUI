# Three original "spotted" stings to choose from, each about a second, punchy, not harsh.
#   A  orchestra hit: brass and strings on a tense chord, timpani, a crash, a glockenspiel ting
#   B  rogue blade:   a steel "shing" being drawn, then a low drum and a short string stab
#   C  dark impact:   a deep hit, a sharp low-brass stab and two quick alarm pulses
import numpy as np, sys
from scipy.signal import lfilter, butter, fftconvolve
sr = 44100; rng = np.random.default_rng(23)
def hz(n): return 440.0 * 2 ** ((n - 69) / 12)
def saw(f, n, ph=0.0): t = np.arange(n) / sr; return 2 * ((f * t + ph) % 1.0) - 1
def lp(x, fc, o=2): b, a = butter(o, min(fc, sr * 0.45) / (sr / 2)); return lfilter(b, a, x)
def hp(x, fc, o=2): b, a = butter(o, fc / (sr / 2), "high"); return lfilter(b, a, x)
def bp(x, lo, hi): b, a = butter(2, [lo / (sr / 2), hi / (sr / 2)], "band"); return lfilter(b, a, x)
def T(d): return np.arange(int(sr * d)) / sr
def place(buf, sig, at=0.0, g=1.0):
    s = int(at * sr); e = min(len(buf), s + len(sig)); buf[s:e] += sig[:e - s] * g
def brass(notes, d, bright=1.0):
    t = T(d); x = sum(saw(hz(n) * (1 + dd / 1200) * (1 - 0.01 * np.exp(-t * 40)), len(t), rng.uniform())
                      for n in notes for dd in (-7, 7))
    fe = np.exp(-t / 0.15)
    return lp(x, 900) * (1 - fe) + lp(x, 2800 * bright) * fe
def strings(notes, d):
    t = T(d); x = sum(saw(hz(n) * (1 + dd / 1200), len(t), rng.uniform()) for n in notes for dd in (-9, 0, 9))
    return lp(x, 4500) * np.minimum(1, t / 0.008)
def timp(n, d=1.2):
    t = T(d); return np.sin(2 * np.pi * hz(n) * t * (1 + 0.05 * np.exp(-t * 10))) * np.exp(-t * 3.2) + lp(rng.normal(0, 1, len(t)), 300) * np.exp(-t * 30) * 0.5
def crash(d=1.4):
    t = T(d); return hp(rng.normal(0, 1, len(t)), 4500) * np.exp(-t * 3) * np.minimum(1, t / 0.002)
def finish(x, name, room=1.2, damp=3.2):
    irn = int(sr * room); ti = np.arange(irn) / sr
    st = []
    for c in range(2):
        ir = lp(rng.normal(0, 1, irn), 6000, 1) * np.exp(-ti * damp); ir /= np.sqrt(np.sum(ir ** 2))
        st.append(x * 0.85 + fftconvolve(x, ir)[:len(x)] * 0.35)
    st = np.stack(st, 1)
    fade = np.clip((len(x) / sr - np.arange(len(x)) / sr) / 0.25, 0, 1)[:, None]
    st = np.tanh(st * fade / np.max(np.abs(st)) * 1.2) / np.tanh(1.2) * 10 ** (-1 / 20)
    (st * 32767).astype(np.int16).tofile(name)

D = 1.5
# A: orchestra hit on a tense chord (D minor with an added flat 9 up top)
x = np.zeros(int(sr * D)); t = T(D)
chord = [38, 50, 53, 57, 62, 63]
place(x, brass(chord, 0.9) * np.exp(-T(0.9) * 3.5) * np.minimum(1, T(0.9) / 0.006), 0, 0.09)
place(x, strings([62, 65, 69, 74, 75], 1.0) * np.exp(-T(1.0) * 3), 0, 0.05)
place(x, timp(26), 0, 0.7); place(x, crash(), 0, 0.25)
gl = T(1.2); place(x, (np.sin(2 * np.pi * hz(98) * gl) + 0.3 * np.sin(2 * np.pi * hz(98) * 2.76 * gl)) * np.exp(-gl * 4), 0.01, 0.22)
finish(x, "alert_A.raw")

# B: a blade drawn ("shing"), then a low drum and a short string stab
x = np.zeros(int(sr * D))
d = T(0.35); sweep = np.zeros(len(d))
noise = rng.normal(0, 1, len(d))
for k, (lo, hi) in enumerate(((3000, 6000), (4500, 9000), (6000, 12000))):
    seg = bp(noise, lo, min(hi, sr * 0.45)) * np.clip(1 - np.abs(d - (0.06 + 0.07 * k)) / 0.12, 0, 1)
    sweep += seg
ring = T(0.9); metal = sum(np.sin(2 * np.pi * f * ring) * np.exp(-ring * (5 + f / 3000)) for f in (2840, 4110, 5390, 7020)) * 0.12
place(x, sweep, 0, 0.55); place(x, metal, 0.14, 0.9)
place(x, timp(29, 1.0), 0.22, 0.75)
place(x, strings([50, 53, 57, 62], 0.55) * np.exp(-T(0.55) * 6), 0.22, 0.07)
place(x, brass([38, 45, 50], 0.6, 0.7) * np.exp(-T(0.6) * 5) * np.minimum(1, T(0.6) / 0.01), 0.22, 0.06)
finish(x, "alert_B.raw")

# C: a deep hit, a sharp low-brass stab, two quick alarm pulses
x = np.zeros(int(sr * D))
hit = T(1.2); place(x, np.tanh(np.sin(2 * np.pi * (38 * hit + 90 * (1 - np.exp(-hit * 22)) / 22)) * np.exp(-hit * 3) * 1.6), 0, 0.8)
place(x, brass([38, 44, 50, 51], 0.7, 0.8) * np.exp(-T(0.7) * 4) * np.minimum(1, T(0.7) / 0.005), 0, 0.1)
place(x, hp(rng.normal(0, 1, int(sr * 0.08)), 2500) * np.exp(-T(0.08) * 60), 0, 0.5)
for k in range(2):
    p = T(0.12); tone = np.tanh(np.sin(2 * np.pi * hz(86) * p) * 2.5) * np.sin(np.pi * p / p[-1])
    place(x, lp(tone, 4000), 0.32 + k * 0.17, 0.12)
finish(x, "alert_C.raw", room=1.0, damp=4)
