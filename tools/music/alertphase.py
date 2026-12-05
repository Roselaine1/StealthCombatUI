# Original 20-second alert-phase cue: urgent, driving, then it breaks off.
# 150 BPM, 12 bars of D minor, a final hit, and a short tail. Plays once after the sting.
import numpy as np, sys
from scipy.signal import lfilter, butter, fftconvolve
sr = 44100; rng = np.random.default_rng(9)
BPM = 150; BEAT = 60 / BPM; BAR = 4 * BEAT; S16 = BEAT / 4; BARS = 12
D = BARS * BAR + 1.6 + 0.6; M = int(sr * D)       # bars, the final hit's ring, a little silence
out = np.zeros((M, 2))
def hz(n): return 440.0 * 2 ** ((n - 69) / 12)
def saw(f, n, ph=0.0): t = np.arange(n) / sr; return 2 * ((f * t + ph) % 1.0) - 1
def lp(x, fc, o=2): b, a = butter(o, min(fc, sr * 0.45) / (sr / 2)); return lfilter(b, a, x)
def hp(x, fc, o=2): b, a = butter(o, fc / (sr / 2), "high"); return lfilter(b, a, x)
def bp(x, lo, hi): b, a = butter(2, [lo / (sr / 2), hi / (sr / 2)], "band"); return lfilter(b, a, x)
def add(sig, at, pan=0.0, gain=1.0):
    s = int(round(at * sr)); e = min(M, s + len(sig))
    if e <= s: return
    l = np.cos((pan + 1) * np.pi / 4); r = np.sin((pan + 1) * np.pi / 4)
    out[s:e, 0] += sig[:e - s] * l * gain; out[s:e, 1] += sig[:e - s] * r * gain
prog = [38, 38, 34, 36, 38, 38, 34, 33, 38, 41, 39, 37]   # roots, one per bar, climbing tension at the end
# driving bass: 8ths, overdriven
for b in range(BARS):
    for i in range(8):
        n = prog[b]; m = int(sr * BEAT / 2 * 0.9); t = np.arange(m) / sr
        x = saw(hz(n), m) + saw(hz(n) * 1.006, m, 0.4) + np.sin(2 * np.pi * hz(n - 12) * t)
        x = np.tanh(lp(x, 900 if i % 2 == 0 else 600) * 2.2) * np.exp(-t * 6)
        add(x, b * BAR + i * BEAT / 2, gain=0.22)
# racing string ostinato, 16ths, root-fifth-octave
for b in range(BARS):
    r = prog[b] + 12
    fig = [r, r + 7, r + 12, r + 7, r, r + 8, r + 12, r + 8] if b < 8 else [r, r + 3, r + 7, r + 12, r + 7, r + 3, r, r + 6]
    for i in range(16):
        n = fig[i % 8]; m = int(sr * S16 * 0.8); t = np.arange(m) / sr
        x = sum(saw(hz(n) * (1 + d / 12), m, rng.uniform()) for d in (-0.08, 0, 0.08))
        x = lp(x, 2400) * np.minimum(1, t / 0.004) * np.exp(-t * 16)
        add(x, b * BAR + i * S16, pan=(-0.4 if i % 2 else 0.4), gain=0.05)
# drums: a busy, urgent beat
def kick():
    m = int(sr * 0.3); t = np.arange(m) / sr
    return np.sin(2 * np.pi * (50 * t + 110 * (1 - np.exp(-t * 45)) / 45)) * np.exp(-t * 11)
def snare():
    m = int(sr * 0.2); t = np.arange(m) / sr
    return np.sin(2 * np.pi * 200 * t) * np.exp(-t * 30) * 0.5 + bp(rng.normal(0, 1, m), 1500, 8000) * np.exp(-t * 26)
def hat():
    m = int(sr * 0.03); t = np.arange(m) / sr
    return hp(rng.normal(0, 1, m), 8000) * np.exp(-t * 120)
K, SN = "x..x..x...x..x..", "....x.......x..x"
for b in range(BARS):
    for i in range(16):
        at = b * BAR + i * S16
        if K[i] == "x": add(kick(), at, gain=0.6)
        if SN[i] == "x": add(snare(), at, gain=0.42)
        add(hat(), at, pan=0.3, gain=0.12 if i % 2 else 0.2)
    if b in (3, 7, 11):  # snare fill into the next phrase
        for i in range(8): add(snare(), b * BAR + 2 * BEAT + i * S16 * (1 if i < 4 else 0.5) + (0 if i < 4 else 2 * S16), gain=0.18 + 0.03 * i)
# alarm synth: a pulsing two-tone figure, original (a minor third, on the beat)
for b in range(BARS):
    for k in range(4):
        f = hz(81 if k % 2 == 0 else 84); m = int(sr * BEAT * 0.45); t = np.arange(m) / sr
        x = np.tanh(np.sin(2 * np.pi * f * t) * 3) * np.minimum(1, t / 0.005) * np.exp(-t * 7)
        add(x, b * BAR + k * BEAT, pan=0.15, gain=0.05)
# brass hits on the downbeats of each 2-bar phrase
for b in range(0, BARS, 2):
    m = int(sr * 0.5); t = np.arange(m) / sr; x = np.zeros(m)
    for n in (prog[b] + 24, prog[b] + 27, prog[b] + 31):
        for d in (-0.06, 0.06): x += saw(hz(n) * (1 + d / 12), m)
    fe = np.exp(-t / 0.08)
    x = (lp(x, 3500) * fe + lp(x, 700) * (1 - fe)) * np.minimum(1, t / 0.008) * np.exp(-t * 5)
    add(x, b * BAR, gain=0.06)
# rising noise into the final hit, then the hit and its ring
m = int(sr * 2 * BAR); t = np.arange(m) / sr
add(hp(rng.normal(0, 1, m), 3000) * (t / t[-1]) ** 3, (BARS - 2) * BAR, gain=0.12)
end = BARS * BAR; m = int(sr * 1.6); t = np.arange(m) / sr
hit = np.sin(2 * np.pi * (40 * t + 70 * (1 - np.exp(-t * 20)) / 20)) * np.exp(-t * 3) * 0.9
cl = sum(saw(hz(n) * (1 + d / 12), m, rng.uniform()) for n in (38, 45, 50, 53, 57) for d in (-0.07, 0.07))
hit += lp(cl, 2000) * np.exp(-t * 2.4) * 0.08 + hp(rng.normal(0, 1, m), 2500) * np.exp(-t * 20) * 0.4
add(hit, end, gain=1.0)
# room, master
irn = int(sr * 1.6); ti = np.arange(irn) / sr
for c in range(2):
    ir = lp(rng.normal(0, 1, irn), 5000, 1) * np.exp(-ti * 3.6); ir /= np.sqrt(np.sum(ir ** 2))
    out[:, c] = out[:, c] * 0.85 + fftconvolve(out[:, c], ir)[:M] * 0.3
out *= np.clip((D - np.arange(M) / sr - 0.4) / 0.5, 0, 1)[:, None]    # silent for the last moment
out = np.tanh(out / np.max(np.abs(out)) * 1.4) / np.tanh(1.4) * 10 ** (-2 / 20)
(out * 32767).astype(np.int16).tofile(sys.argv[1])
print("length %.1f s" % D)
