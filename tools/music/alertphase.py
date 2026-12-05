# Original 20-second alert cue in the style of early-2000s stealth-action alert music:
# a fast hard breakbeat, heavy brass chords, racing strings, timpani, crashes, distorted bass,
# then a final hit. 160 BPM, D minor. Plays once after the sting.
import numpy as np, sys
from scipy.signal import lfilter, butter, fftconvolve
sr = 44100; rng = np.random.default_rng(17)
BPM = 160; BEAT = 60 / BPM; BAR = 4 * BEAT; S16 = BEAT / 4; BARS = 12
D = BARS * BAR + 2.2 + 0.4; M = int(sr * D)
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
# harmony per bar: Dm Dm Bb C | Dm Dm Bb A | Gm A Bb A(climb)
roots = [50, 50, 46, 48, 50, 50, 46, 45, 43, 45, 46, 45]
qual  = ["m", "m", "M", "M", "m", "m", "M", "M", "m", "M", "M", "M"]
def triad(r, q): return (r, r + (3 if q == "m" else 4), r + 7)

# drums: a hard breakbeat
def kick():
    m = int(sr * 0.28); t = np.arange(m) / sr
    return np.tanh(np.sin(2 * np.pi * (48 * t + 120 * (1 - np.exp(-t * 55)) / 55)) * np.exp(-t * 12) * 2)
def snare():
    m = int(sr * 0.22); t = np.arange(m) / sr
    return np.tanh((np.sin(2 * np.pi * 185 * t) * np.exp(-t * 28) * 0.7 + bp(rng.normal(0, 1, m), 1200, 9000) * np.exp(-t * 22)) * 1.6)
def hat(o=False):
    m = int(sr * (0.14 if o else 0.03)); t = np.arange(m) / sr
    return hp(rng.normal(0, 1, m), 8000) * np.exp(-t * (24 if o else 130))
def crash():
    m = int(sr * 2.0); t = np.arange(m) / sr
    return hp(rng.normal(0, 1, m), 4000) * np.exp(-t * 2.2) * np.minimum(1, t / 0.003)
K  = "x.........x.x..."
SN = "....x..x.x..x..."
for b in range(BARS):
    for i in range(16):
        at = b * BAR + i * S16
        if K[i] == "x": add(kick(), at, gain=0.55)
        if SN[i] == "x": add(snare(), at, pan=0.05, gain=0.4 if i in (4, 12) else 0.18)
        add(hat(o=(i == 14)), at, pan=0.35, gain=0.13 if i % 2 == 0 else 0.08)
    if b % 4 == 0: add(crash(), b * BAR, pan=-0.3, gain=0.22)
    if b in (3, 7, 11):   # snare roll into the next phrase
        for i in range(8): add(snare(), b * BAR + 2 * BEAT + i * S16, gain=0.12 + 0.04 * i)

# timpani on phrase hits
def timp(n):
    m = int(sr * 1.4); t = np.arange(m) / sr
    return (np.sin(2 * np.pi * hz(n) * t * (1 + 0.04 * np.exp(-t * 8))) * np.exp(-t * 3)
            + lp(rng.normal(0, 1, m), 300) * np.exp(-t * 25) * 0.4)
for b in range(0, BARS, 2): add(timp(roots[b] - 24), b * BAR, gain=0.45)

# distorted bass: driving 8ths
for b in range(BARS):
    for i in range(8):
        n = roots[b] - 24 + (12 if i in (3, 6) else 0); m = int(sr * BEAT / 2 * 0.9); t = np.arange(m) / sr
        x = saw(hz(n), m) + saw(hz(n) * 1.008, m, 0.3)
        x = np.tanh(lp(x, 1100) * 3) * np.exp(-t * 5)
        add(x, b * BAR + i * BEAT / 2, gain=0.15)

# racing strings: 16th runs on chord tones, climbing in the last phrase
for b in range(BARS):
    r, q = roots[b] + 12, qual[b]
    tri = triad(r, q)
    run = [tri[0], tri[1], tri[2], tri[1]] * 2 + [tri[0] + 12, tri[2], tri[1], tri[2]] * 2
    if b >= 8: run = [n + (b - 8) * 2 for n in run]
    for i in range(16):
        n = run[i]; m = int(sr * S16 * 0.8); t = np.arange(m) / sr
        x = sum(saw(hz(n) * (1 + d / 12), m, rng.uniform()) for d in (-0.07, 0, 0.07))
        x = lp(x, 3000) * np.minimum(1, t / 0.004) * np.exp(-t * 18)
        add(x, b * BAR + i * S16, pan=(-0.45 if i % 2 else 0.45), gain=0.045)

# heavy brass: chord stabs in a driving rhythm (original), long chords on phrase ends
def brass(notes, dur, bright=1.0):
    m = int(sr * dur); t = np.arange(m) / sr
    x = sum(saw(hz(n) * (1 + d / 12), m, rng.uniform()) for n in notes for d in (-0.06, 0.06))
    fe = np.exp(-t / 0.12)
    y = lp(x, 900) * (1 - fe) + lp(x, 2500 + 2000 * bright) * fe
    return np.tanh(y * 0.5) * np.minimum(1, t / 0.01) * np.clip((dur - t) / 0.05, 0, 1)
STAB = [(0, 0.5), (0.75, 0.25), (1.5, 0.5), (3.0, 0.75)]
for b in range(BARS):
    notes = [n + 12 for n in triad(roots[b], qual[b])] + [roots[b]]
    if b in (3, 7, 11):
        add(brass(notes, 3.5 * BEAT, 1.2), b * BAR, gain=0.07)
    else:
        for at, d in STAB: add(brass(notes, d * BEAT), b * BAR + at * BEAT, gain=0.065)

# final hit and its ring
end = BARS * BAR; m = int(sr * 2.2); t = np.arange(m) / sr
hit = np.tanh(np.sin(2 * np.pi * (40 * t + 80 * (1 - np.exp(-t * 18)) / 18)) * np.exp(-t * 2.5) * 1.5)
hit += brass([62, 65, 69, 50, 38], 2.2, 1.5) * 0.18
cr = crash(); hit[:len(cr)] += cr[:m] * 0.3
add(hit, end, gain=0.9)

irn = int(sr * 1.6); ti = np.arange(irn) / sr
for c in range(2):
    ir = lp(rng.normal(0, 1, irn), 5500, 1) * np.exp(-ti * 3.5); ir /= np.sqrt(np.sum(ir ** 2))
    out[:, c] = out[:, c] * 0.85 + fftconvolve(out[:, c], ir)[:M] * 0.3
out *= np.clip((D - np.arange(M) / sr - 0.3) / 0.5, 0, 1)[:, None]
out = np.tanh(out / np.max(np.abs(out)) * 1.5) / np.tanh(1.5) * 10 ** (-1.5 / 20)
(out * 32767).astype(np.int16).tofile(sys.argv[1])
print("length %.1f s" % D)
