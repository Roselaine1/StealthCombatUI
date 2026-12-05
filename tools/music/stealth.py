# Original sneaking loop in the style of early-2000s stealth-game in-game music: a low, steady
# electronic groove (tight muted kick and rim, crisp 16th hats, a rounded syncopated synth bass,
# a gated pulsing synth), soft pads, and occasional metallic industrial hits. Tense, never loud.
# 112 BPM, 32 bars, A minor. The reverb tail wraps to the start, so it loops cleanly.
import numpy as np, sys
from scipy.signal import lfilter, fftconvolve, butter
sr = 44100
BPM = 112; BEAT = 60 / BPM; BAR = 4 * BEAT; BARS = 32; S16 = BEAT / 4
L = BARS * BAR; N = int(round(L * sr)); TAIL = int(sr * 5)
out = np.zeros((N + TAIL, 2)); rng = np.random.default_rng(33)
def hz(n): return 440.0 * 2 ** ((n - 69) / 12)
def saw(f, n, ph=0.0): t = np.arange(n) / sr; return 2 * ((f * t + ph) % 1.0) - 1
def sq(f, n, ph=0.0): t = np.arange(n) / sr; return np.sign(np.sin(2 * np.pi * (f * t + ph)))
def lp(x, fc, o=2): b, a = butter(o, min(fc, sr * 0.45) / (sr / 2)); return lfilter(b, a, x)
def hp(x, fc, o=2): b, a = butter(o, fc / (sr / 2), "high"); return lfilter(b, a, x)
def bp(x, lo, hi): b, a = butter(2, [lo / (sr / 2), hi / (sr / 2)], "band"); return lfilter(b, a, x)
def add(sig, at, pan=0.0, gain=1.0):
    s = int(round(at * sr)); e = min(len(out), s + len(sig))
    if e <= s: return
    l = np.cos((pan + 1) * np.pi / 4); r = np.sin((pan + 1) * np.pi / 4)
    out[s:e, 0] += sig[:e - s] * l * gain; out[s:e, 1] += sig[:e - s] * r * gain
# harmony: Am | Am | F | E (2 bars each... here 1 bar each, 4-bar cycle) with a dark bII colour
roots = [45, 45, 41, 40]          # A A F E
pad_ch = [(57, 60, 64, 71), (57, 60, 64, 69), (53, 57, 60, 64), (52, 56, 59, 62)]

# 1. Drums: tight, dry, steady
def kick():
    m = int(sr * 0.25); t = np.arange(m) / sr
    return np.tanh(np.sin(2 * np.pi * (52 * t + 80 * (1 - np.exp(-t * 50)) / 50)) * np.exp(-t * 16) * 1.5)
def rim(vel=1.0):
    # a played snare: stick transient, a resonant drum body (two modes, pitch settling), and
    # snare wires rattling with a natural decay; each hit slightly different
    m = int(sr * 0.35); t = np.arange(m) / sr
    body = (np.sin(2 * np.pi * 182 * t * (1 + 0.08 * np.exp(-t * 60))) * np.exp(-t * 22)
            + 0.55 * np.sin(2 * np.pi * 331 * t * (1 + 0.05 * np.exp(-t * 60))) * np.exp(-t * 30))
    wires = bp(rng.normal(0, 1, m), 2200, 7500) * (np.exp(-t * (13 + 4 * rng.uniform())) * 0.9 + np.exp(-t * 60) * 0.6)
    stick = hp(rng.normal(0, 1, m), 3000) * np.exp(-t * 400) * 0.8
    x = body * 0.55 + wires * (0.55 + 0.25 * vel) + stick * vel
    return lp(x, 6000 + 4000 * vel) * vel
def hat(open_=False):
    m = int(sr * (0.12 if open_ else 0.03)); t = np.arange(m) / sr
    return hp(rng.normal(0, 1, m), 8000) * np.exp(-t * (30 if open_ else 140))
def shaker():
    m = int(sr * 0.06); t = np.arange(m) / sr
    return bp(rng.normal(0, 1, m), 4000, 9000) * np.sin(np.pi * t / t[-1]) ** 2
K   = "x......x..x....."      # a syncopated, laid-back kick
R   = "....x.......x..."      # rim on 2 and 4
for bar in range(BARS):
    full = bar >= 4
    for i in range(16):
        at = bar * BAR + i * S16
        if full and K[i] == "x": add(kick(), at, gain=0.5)
        human = rng.normal(0, 0.004)                         # a drummer, not a grid
        if full and R[i] == "x": add(rim(rng.uniform(0.85, 1.0)), at + human, pan=-0.12, gain=0.2)
        if full and bar >= 8 and i in (7, 14) and rng.uniform() < 0.55:   # quiet ghost notes
            add(rim(rng.uniform(0.25, 0.4)), at + human, pan=-0.12, gain=0.2)
        hg = 0.09 if i % 4 == 2 else (0.05 if i % 2 == 0 else 0.035)
        add(hat(open_=(i == 10 and bar % 4 == 3)), at + (0.012 if i % 2 else 0) + rng.normal(0, 0.003), pan=0.3, gain=hg * rng.uniform(0.75, 1.1))
        if bar >= 8 and i % 2 == 1: add(shaker(), at, pan=-0.45, gain=0.04)

# 2. Bass: round, filtered square/saw, a syncopated figure that walks under the chords
fig = [(0, 0, 0.75), (1.5, 0, 0.25), (2, 12, 0.25), (2.75, 0, 0.5), (3.5, 7, 0.25)]
for bar in range(BARS):
    r = roots[bar % 4] - 12
    if bar < 2: continue
    for at, iv, d in fig:
        m = int(sr * d * BEAT); t = np.arange(m) / sr
        x = sq(hz(r + iv), m) * 0.5 + saw(hz(r + iv), m) * 0.5 + np.sin(2 * np.pi * hz(r + iv - 12) * t) * 0.6
        fe = np.exp(-t / 0.05)
        x = lp(x, 260) * (1 - fe) + lp(x, 900) * fe
        add(x * np.minimum(1, t / 0.003) * np.clip((m / sr - t) / 0.02, 0, 1), bar * BAR + at * BEAT, gain=0.28)

# 3. Gated pulse synth: 8ths, chord tones, filter breathing over 8 bars, from bar 9
for bar in range(8, BARS):
    ch = pad_ch[bar % 4]
    breathe = 0.5 - 0.5 * np.cos(2 * np.pi * ((bar - 8) % 8) / 8)
    for i in range(8):
        n = ch[(i * 3) % 4] + (12 if i in (3, 7) else 0)
        m = int(sr * BEAT / 2 * 0.55); t = np.arange(m) / sr
        x = saw(hz(n), m) + saw(hz(n) * 1.007, m, 0.5)
        x = lp(x, 700 + 1600 * breathe) * np.exp(-t * 10) * np.minimum(1, t / 0.003)
        add(x, bar * BAR + i * BEAT / 2, pan=(-0.35 if i % 2 else 0.35), gain=0.035)

# 4. Pads: soft, dark, under everything; a tense major-7 on the A chord
for bar in range(0, BARS):
    ch = pad_ch[bar % 4]; dur = BAR + 0.4; m = int(sr * dur); t = np.arange(m) / sr
    x = sum(saw(hz(n) * (1 + d / 12), m, rng.uniform()) for n in ch for d in (-0.07, 0.07))
    x = lp(x, 750) * np.minimum(1, t / 0.6) * np.clip((dur - t) / 0.5, 0, 1)
    add(x / 14, bar * BAR, pan=-0.2, gain=0.42); add(x / 14, bar * BAR + 0.011, pan=0.2, gain=0.42)

# 5. Industrial accents: a metallic clank (inharmonic) now and then, and a pipe-like tone swell
def clank():
    m = int(sr * 0.9); t = np.arange(m) / sr
    x = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * (6 + f / 600)) for f in (317, 643, 1129, 1777, 2531))
    return x * 0.25 + hp(rng.normal(0, 1, m), 3000) * np.exp(-t * 50) * 0.3
for bar, beat in ((3, 3.5), (11, 2.75), (15, 3.5), (19, 1.5), (23, 3.5), (27, 2.75), (31, 3.5)):
    add(clank(), bar * BAR + beat * BEAT, pan=rng.uniform(-0.6, 0.6), gain=0.12)
def swell(n, dur=3.0):
    m = int(sr * dur); t = np.arange(m) / sr
    x = np.sin(2 * np.pi * hz(n) * t) + 0.3 * np.sin(2 * np.pi * hz(n) * 3 * t)
    return x * np.sin(np.pi * t / dur) ** 2
for bar in (6, 14, 22, 30):
    add(swell(64 if bar % 16 == 6 else 65), bar * BAR + 2 * BEAT, pan=0.5, gain=0.05)

# 6. A sparse, muted lead: a few low notes, every 8 bars from bar 17 (original line)
line = [(0, 69), (1.5, 72), (2.5, 71), (4, 67), (6, 69)]
for bar in (16, 24):
    for at, n in line:
        m = int(sr * 1.2); t = np.arange(m) / sr
        x = (sq(hz(n), m) * 0.4 + np.sin(2 * np.pi * hz(n) * t)) 
        x = lp(x, 1400) * np.minimum(1, t / 0.01) * np.exp(-t * 2.5)
        add(x, bar * BAR + at * BEAT, pan=-0.1, gain=0.06)
        add(x * 0.35, bar * BAR + at * BEAT + 0.75 * BEAT, pan=0.5, gain=0.06)   # echo

# room, wrap, master
irn = int(sr * 1.6); ti = np.arange(irn) / sr
wet = np.zeros_like(out)
for c in range(2):
    ir = lp(rng.normal(0, 1, irn), 5000, 1) * np.exp(-ti * 3.8); ir /= np.sqrt(np.sum(ir ** 2))
    wet[:, c] = fftconvolve(out[:, c], ir)[:len(out)]
mix = out * 0.85 + wet * 0.3
loop = mix[:N].copy(); loop[:TAIL] += mix[N:N + TAIL]
loop -= loop.mean(axis=0)
loop = np.tanh(loop / np.max(np.abs(loop)) * 1.3) / np.tanh(1.3) * 10 ** (-3 / 20)
(loop * 32767).astype(np.int16).tofile(sys.argv[1])
d = np.abs(np.diff(loop, axis=0)).max(axis=1)
print("len %.1fs rms %.1f dBFS seam %.4f typical %.4f" % (L, 20*np.log10(np.sqrt(np.mean(loop**2))), np.abs(loop[0]-loop[-1]).max(), np.percentile(d, 99.9)))
