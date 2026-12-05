# Original cinematic sneaking loop, in the style of early-2000s stealth-action scores:
# spiccato low-string ostinato, a filtered programmed breakbeat, deep sub bass, dark synth and
# choir pads, metallic swells and glitches. 96 BPM, 32 bars, D minor. Loops seamlessly.
import numpy as np, sys
from scipy.signal import lfilter, fftconvolve, butter
sr = 44100
BPM = 96; BEAT = 60 / BPM; BAR = 4 * BEAT; BARS = 32; S16 = BEAT / 4
L = BARS * BAR; N = int(round(L * sr)); TAIL = int(sr * 6)
out = np.zeros((N + TAIL, 2)); rng = np.random.default_rng(21)
def hz(n): return 440.0 * 2 ** ((n - 69) / 12)
def saw(f, n, ph=0.0):
    t = np.arange(n) / sr; return 2 * ((f * t + ph) % 1.0) - 1
def lp(x, fc, o=2): b, a = butter(o, min(fc, sr * 0.45) / (sr / 2)); return lfilter(b, a, x)
def hp(x, fc, o=2): b, a = butter(o, fc / (sr / 2), "high"); return lfilter(b, a, x)
def bp(x, lo, hi): b, a = butter(2, [lo / (sr / 2), hi / (sr / 2)], "band"); return lfilter(b, a, x)
def add(sig, at, pan=0.0, gain=1.0):
    s = int(round(at * sr)) % N; e = s + len(sig)
    l = np.cos((pan + 1) * np.pi / 4); r = np.sin((pan + 1) * np.pi / 4)
    if e <= len(out):
        out[s:e, 0] += sig * l * gain; out[s:e, 1] += sig * r * gain
    else:
        k = len(out) - s
        out[s:, 0] += sig[:k] * l * gain; out[s:, 1] += sig[:k] * r * gain
def section(bar):  # how full the arrangement is: 0 sparse .. 3 full
    return (0, 1, 2, 3)[min(3, bar // 8)]

# 1. Sub bass: long notes following the harmony (Dm | Bb | Gm | A), 2 bars each
roots = [38, 34, 31, 33]
for bar in range(0, BARS, 2):
    n = roots[(bar // 2) % 4]; dur = 2 * BAR; m = int(sr * dur); t = np.arange(m) / sr
    x = np.sin(2 * np.pi * hz(n) * t) + 0.25 * np.sin(2 * np.pi * hz(n) * 2 * t)
    add(x * np.minimum(1, t / 0.05) * np.clip((dur - t) / 0.08, 0, 1), bar * BAR, gain=0.32)

# 2. Pads: dark detuned synth + a "choir" (formant-filtered saws), slow swells
chords = [(50, 53, 57, 62), (46, 50, 53, 57), (43, 50, 55, 58), (45, 49, 52, 57)]
for bar in range(0, BARS, 2):
    ch = chords[(bar // 2) % 4]; dur = 2 * BAR + 1.0; m = int(sr * dur); t = np.arange(m) / sr
    x = np.zeros(m)
    for n in ch:
        for d in (-0.1, 0.0, 0.11): x += saw(hz(n) * (1 + d / 12), m, rng.uniform())
    swell = np.minimum(1, t / 2.0) * np.clip((dur - t) / 1.2, 0, 1)
    pad = lp(x, 650) * swell / 14
    choir = (bp(x, 500, 900) * 0.7 + bp(x, 1000, 1400) * 0.4) * swell / 16  # an "ah" vowel
    add(pad, bar * BAR, pan=-0.25, gain=0.55); add(pad, bar * BAR + 0.013, pan=0.25, gain=0.55)
    if section(bar) >= 2: add(choir, bar * BAR, gain=0.35)

# 3. Spiccato low strings: 16ths, accents in 3+3+2, from bar 9
def spicc(n, accent):
    m = int(sr * S16 * 0.85); t = np.arange(m) / sr; x = np.zeros(m)
    for d in (-0.08, 0.0, 0.08): x += saw(hz(n) * (1 + d / 12), m, rng.uniform())
    x += hp(rng.normal(0, 1, m), 2000) * 0.15 * np.exp(-t * 80)             # bow noise
    x = lp(x, 1500 + 1500 * accent) * np.minimum(1, t / 0.006) * np.exp(-t * 14)
    return x
figs = [[50, 50, 57, 50, 50, 57, 53, 55], [46, 46, 53, 46, 46, 53, 50, 52],
        [43, 43, 50, 43, 43, 50, 46, 48], [45, 45, 52, 45, 45, 52, 49, 52]]
acc = [1, 0, 0, 1, 0, 0, 1, 0]
for bar in range(8, BARS):
    fig = figs[(bar // 2) % 4]
    for i in range(16):
        n = fig[i % 8]
        add(spicc(n, acc[i % 8]), bar * BAR + i * S16, pan=-0.35, gain=0.065 * (1.4 if acc[i % 8] else 1))
        add(spicc(n - 12, acc[i % 8]), bar * BAR + i * S16, pan=0.35, gain=0.05 * (1.4 if acc[i % 8] else 1))

# 4. Breakbeat, programmed and low-passed (sits under everything), from bar 17
def kick():
    m = int(sr * 0.35); t = np.arange(m) / sr
    return np.sin(2 * np.pi * (46 * t + 90 * (1 - np.exp(-t * 40)) / 40)) * np.exp(-t * 10)
def snare(ghost=False):
    m = int(sr * 0.22); t = np.arange(m) / sr
    x = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30) * 0.6 + bp(rng.normal(0, 1, m), 1500, 7000) * np.exp(-t * (28 if not ghost else 45))
    return x * (0.35 if ghost else 1)
def hat(o=False):
    m = int(sr * (0.15 if o else 0.035)); t = np.arange(m) / sr
    return hp(rng.normal(0, 1, m), 7500) * np.exp(-t * (25 if o else 110))
#        1 e + a 2 e + a 3 e + a 4 e + a
K = "x.........x....."
SN = "....g...x..g..g."
for bar in range(16, BARS):
    drums = np.zeros(int(sr * BAR) + sr)
    def put(sig, at, g):
        s = int(at * sr); drums[s:s + len(sig)] += sig[:len(drums) - s] * g
    for i in range(16):
        if K[i] == "x" or (bar % 4 == 3 and i == 7): put(kick(), i * S16, 1.0)
        if SN[i] == "x": put(snare(), i * S16, 0.8)
        if SN[i] == "g": put(snare(True), i * S16, 0.8)
        put(hat(o=(i == 14 and bar % 2)), i * S16 + (S16 * 0.12 if i % 2 else 0), 0.25 if i % 4 == 2 else 0.13)
    fc = 2500 if section(bar) < 3 or bar % 8 < 4 else 6000                    # the filter opens in the last section
    add(lp(drums, fc), bar * BAR, gain=0.42)

# 5. Metallic swells (reversed cymbal) into every 8th bar, and glitchy sonar blips
def swell(d=2.0):
    m = int(sr * d); t = np.arange(m) / sr
    x = hp(rng.normal(0, 1, m), 5000) * (t / d) ** 3
    for f in (2350, 3410, 4720): x += np.sin(2 * np.pi * f * t) * (t / d) ** 4 * 0.2
    return x
for bar in range(8, BARS + 1, 8):
    add(swell(), bar * BAR - 2.0, gain=0.12)
def blip(f):
    m = int(sr * 0.06); t = np.arange(m) / sr
    return np.sign(np.sin(2 * np.pi * f * t)) * np.exp(-t * 60) * 0.5
for bar in range(BARS):
    if bar % 2 == 1:
        for j in range(3): add(blip(1800 + 600 * j), bar * BAR + 3.25 * BEAT + j * 0.07, pan=0.6 - 0.6 * j, gain=0.05)

# 6. A low "taiko" hit at the top of each section
def taiko():
    m = int(sr * 1.2); t = np.arange(m) / sr
    return (np.sin(2 * np.pi * (55 * t + 40 * (1 - np.exp(-t * 15)) / 15)) * np.exp(-t * 4)
            + lp(rng.normal(0, 1, m), 400) * np.exp(-t * 18) * 0.5)
for bar in (8, 16, 24):
    add(taiko(), bar * BAR, gain=0.5)

# 7. An eerie bell motif, sparse, high, from bar 9 (every 4 bars)
def bell(n):
    m = int(sr * 2.5); t = np.arange(m) / sr; f = hz(n)
    return (np.sin(2 * np.pi * f * t) + 0.5 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 3)) * np.exp(-t * 1.6) * np.minimum(1, t / 0.003)
motif = [(0, 74), (1.5, 77), (2.5, 76), (4.0, 69)]
for bar in range(8, BARS, 4):
    for at, n in motif:
        for e in range(3): add(bell(n), bar * BAR + 2 * BEAT + at * BEAT + e * 0.75 * BEAT, pan=(-0.5, 0.5, 0)[e], gain=0.05 * 0.45 ** e)

# Reverb, loop wrap, glue
irn = int(sr * 2.4); ti = np.arange(irn) / sr
wet = np.zeros_like(out)
for c in range(2):
    ir = lp(rng.normal(0, 1, irn), 4500, 1) * np.exp(-ti * 2.8); ir /= np.sqrt(np.sum(ir ** 2))
    wet[:, c] = fftconvolve(out[:, c], ir)[:len(out)]
mix = out * 0.8 + wet * 0.4
loop = mix[:N].copy(); loop[:TAIL] += mix[N:N + TAIL]
loop -= loop.mean(axis=0)
loop = np.tanh(loop / np.max(np.abs(loop)) * 1.4) / np.tanh(1.4) * 10 ** (-2 / 20)
(loop * 32767).astype(np.int16).tofile(sys.argv[1])
d = np.abs(np.diff(loop, axis=0)).max(axis=1)
print("len %.1fs rms %.1f dBFS seam %.4f typical %.4f" % (L, 20*np.log10(np.sqrt(np.mean(loop**2))), np.abs(loop[0]-loop[-1]).max(), np.percentile(d, 99.9)))
