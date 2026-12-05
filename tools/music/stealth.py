# Original sneaking loop in the style of early-2000s stealth-game in-game music: a low, steady
# electronic groove (tight muted kick and rim, crisp 16th hats, a rounded syncopated synth bass,
# a gated pulsing synth), soft pads, and occasional metallic industrial hits. Tense, never loud.
# 112 BPM, 32 bars, A minor. The reverb tail wraps to the start, so it loops cleanly.
import numpy as np, sys
from scipy.signal import lfilter, fftconvolve, butter
sr = 44100
BPM = 112; BEAT = 60 / BPM; BAR = 4 * BEAT; BARS = 32; S16 = BEAT / 4
L = BARS * BAR; N = int(round(L * sr)); TAIL = int(sr * 7)
out = np.zeros((N + TAIL, 2)); lush = np.zeros((N + TAIL, 2)); rng = np.random.default_rng(33)
def hz(n): return 440.0 * 2 ** ((n - 69) / 12)
def saw(f, n, ph=0.0): t = np.arange(n) / sr; return 2 * ((f * t + ph) % 1.0) - 1
def sq(f, n, ph=0.0): t = np.arange(n) / sr; return np.sign(np.sin(2 * np.pi * (f * t + ph)))
def lp(x, fc, o=2): b, a = butter(o, min(fc, sr * 0.45) / (sr / 2)); return lfilter(b, a, x)
def hp(x, fc, o=2): b, a = butter(o, fc / (sr / 2), "high"); return lfilter(b, a, x)
def bp(x, lo, hi): b, a = butter(2, [lo / (sr / 2), hi / (sr / 2)], "band"); return lfilter(b, a, x)
def add(sig, at, pan=0.0, gain=1.0, bus=None):
    bus = out if bus is None else bus
    s = int(round(at * sr)) % N; e = s + len(sig)
    l = np.cos((pan + 1) * np.pi / 4); r = np.sin((pan + 1) * np.pi / 4)
    if e <= len(bus):
        bus[s:e, 0] += sig * l * gain; bus[s:e, 1] += sig * r * gain
    else:
        k = len(bus) - s
        bus[s:, 0] += sig[:k] * l * gain; bus[s:, 1] += sig[:k] * r * gain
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

# 6. The hook: the muted lead figure, grown into a 4-bar call and answer that returns and builds.
#    bars 12-15 a filtered hint; 16-19 call + answer; 20-23 rest; 24-27 call + answer with a
#    harmony and a soft bell on top; 28-31 a climbing variation that settles back on A for the loop.
CALL   = [(0, 69), (1.5, 72), (2.5, 71), (4, 67), (6, 69)]
ANSWER = [(0, 72), (1, 74), (1.5, 72), (2.5, 71), (4, 69), (5.5, 64), (6, 64)]
CLIMB  = [(0, 69), (1, 72), (1.5, 74), (2.5, 76), (4, 74), (5, 72), (5.5, 71), (6, 69)]
def lead(n, dur=1.3, bright=1400, grace=None):
    # a breathy flute: soft harmonics, a "chiff" of breath at the start, a small scoop up into
    # the note, and vibrato that eases in; an optional grace note just before it
    m = int(sr * dur); t = np.arange(m) / sr; f = hz(n)
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.2 * t) * np.clip((t - 0.18) / 0.3, 0, 1)
    scoop = 1 - 0.012 * np.exp(-t * 30)
    ph = 2 * np.pi * np.cumsum(f * vib * scoop) / sr
    tone = np.sin(ph) + 0.22 * np.sin(2 * ph) + 0.08 * np.sin(3 * ph)
    breath = bp(rng.normal(0, 1, m), f * 0.9, min(f * 3.5, sr * 0.45)) * (0.35 * np.exp(-t * 18) + 0.06)
    x = lp(tone + breath, bright + 1200) * np.minimum(1, t / 0.04) * np.exp(-t * 1.6) * np.clip((dur - t) / 0.12, 0, 1)
    if grace:
        g = lead(grace, dur=0.09, bright=bright)
        x[:len(g)] += g * 0.7
    return x
def bell(n):
    m = int(sr * 1.8); t = np.arange(m) / sr; f = hz(n)
    return (np.sin(2 * np.pi * f * t) + 0.4 * np.sin(2 * np.pi * f * 3.01 * t) * np.exp(-t * 4)) * np.exp(-t * 2.2) * np.minimum(1, t / 0.002)
def phrase(notes, bar, gain=0.075, bright=1400, harmony=False, bells=False):
    for at, n in notes:
        when = bar * BAR + at * BEAT
        x = lead(n, bright=bright, grace=(n + 2 if (n in (72, 74) and at in (1, 1.5)) else None))
        add(x, when, pan=-0.1, gain=gain)
        add(x * 0.35, when + 0.75 * BEAT, pan=0.5, gain=gain)            # dotted echo
        add(x * 0.15, when + 1.5 * BEAT, pan=-0.5, gain=gain)
        if harmony: add(lead(n - 4 if n in (69, 64, 76) else n - 3, bright=bright * 0.8), when, pan=0.25, gain=gain * 0.5)
        if bells: add(bell(n + 12), when, pan=0.4, gain=gain * 0.35)
phrase(CALL, 8, gain=0.03, bright=600)                                    # a hint, far away
phrase(CALL, 12, gain=0.04, bright=800)
phrase(CALL, 16); phrase(ANSWER, 18)
phrase(CALL, 24, harmony=True, bells=True); phrase(ANSWER, 26, harmony=True, bells=True)
phrase([(0, 76), (1.5, 74), (2, 72), (3, 71), (4.5, 69), (6, 67)], 20, gain=0.05)   # a falling variation in the quiet bars
phrase(CLIMB, 28, gain=0.055, harmony=True); phrase(CALL, 30, gain=0.045, bright=1000)

# the groove leans in under the hook: a low tom figure and an extra kick push
def tom(f=110, vel=1.0):
    m = int(sr * 0.4); t = np.arange(m) / sr
    return (np.sin(2 * np.pi * f * t * (1 + 0.15 * np.exp(-t * 25))) * np.exp(-t * 9)
            + bp(rng.normal(0, 1, m), 300, 1200) * np.exp(-t * 40) * 0.3) * vel
TOMS = [(1.75, 98), (2.25, 110), (3.25, 98), (3.5, 82)]
for bar in list(range(16, 20)) + list(range(24, 32)):
    for at, f in TOMS:
        if bar % 2 == 1 or at > 3:
            add(tom(f, rng.uniform(0.7, 0.95)), bar * BAR + at * BEAT + rng.normal(0, 0.004), pan=0.2 if f > 100 else -0.2, gain=0.12)
    add(kick(), bar * BAR + 3.75 * BEAT, gain=0.32)                         # the push into the next bar


# === MORE BEAT ================================================================
# a steady 16th shaker, a tambourine on the off-beats, ghost kicks, and a little break at the
# end of each 8 bars; everything nudged by a few milliseconds, like a player
def tamb(vel=1.0):
    m = int(sr * 0.12); t = np.arange(m) / sr
    jingle = sum(np.sin(2 * np.pi * f * t) for f in (5200, 6900, 8300)) * 0.15
    return (bp(rng.normal(0, 1, m), 6000, 12000) + jingle) * np.exp(-t * 35) * vel
for bar in range(4, BARS):
    for i in range(16):
        at = bar * BAR + i * S16 + rng.normal(0, 0.003)
        add(shaker(), at, pan=-0.45, gain=(0.05 if i % 4 == 2 else 0.028) * rng.uniform(0.8, 1.1))
        if bar >= 16 and i % 4 == 2: add(tamb(rng.uniform(0.7, 1.0)), at, pan=0.5, gain=0.05)
    if bar >= 8:
        add(kick(), bar * BAR + 2.25 * BEAT, gain=0.22)                     # a ghost kick
        if bar % 2: add(kick(), bar * BAR + 3.5 * BEAT, gain=0.3)
    if bar % 8 == 7 and bar >= 8:                                          # a short break into the next section
        for k, at in enumerate((3.0, 3.25, 3.5, 3.75)):
            add(rim(0.5 + 0.12 * k), bar * BAR + at * BEAT, pan=-0.12, gain=0.2)

# === UNDERWATER ===============================================================
# lush glassy pads (two-operator FM, slowly breathing), a shimmering bell arpeggio drifting
# across the stereo field, a warm gliding bass under the groove, and bubbles; all sent to a
# long, soft reverb
def fm(f, n, index=1.2, ratio=2.0, decay=0.0):
    t = np.arange(n) / sr
    env_i = index * (np.exp(-t * decay) if decay else 1)
    return np.sin(2 * np.pi * f * t + env_i * np.sin(2 * np.pi * f * ratio * t))
lush_ch = [(57, 60, 64, 67, 71), (57, 60, 64, 69, 71), (53, 57, 60, 64, 67), (52, 56, 59, 62, 66)]
for bar in range(0, BARS):
    ch = lush_ch[bar % 4]; dur = BAR + 1.2; m = int(sr * dur); t = np.arange(m) / sr
    breathe = 0.75 + 0.25 * np.sin(2 * np.pi * t / dur)
    x = sum(fm(hz(n) * (1 + d / 1200), m, 0.6 + 0.3 * np.sin(bar)) for n in ch for d in (-6, 6))
    x = lp(x, 2500) * np.minimum(1, t / 0.9) * np.clip((dur - t) / 0.9, 0, 1) * breathe
    add(x / 10, bar * BAR, pan=-0.4, gain=0.5, bus=lush); add(x / 10, bar * BAR + 0.017, pan=0.4, gain=0.5, bus=lush)
def glass(n, dur=0.9):
    m = int(sr * dur); t = np.arange(m) / sr
    return fm(hz(n), m, 1.6, 3.5, decay=6) * np.exp(-t * 3.5) * np.minimum(1, t / 0.002)
ARP = [0, 2, 4, 3, 1, 3, 4, 2]
for bar in range(8, BARS):
    ch = lush_ch[bar % 4]
    for i in range(16):
        if bar < 16 and i % 2: continue                                     # 8ths first, 16ths later
        n = ch[ARP[i % 8]] + 12
        sweep = np.sin(2 * np.pi * (bar * 16 + i) / 64)
        add(glass(n), bar * BAR + i * S16, pan=0.7 * sweep, gain=0.028, bus=lush)
for bar in range(2, BARS):                                                 # warm gliding bass under the groove
    r = roots[bar % 4] - 12; dur = BAR; m = int(sr * dur); t = np.arange(m) / sr
    prev = roots[(bar - 1) % 4] - 12
    f = hz(r) * (1 + (hz(prev) / hz(r) - 1) * np.exp(-t * 14))            # slides in from the last root
    x = np.sin(2 * np.pi * np.cumsum(f) / sr) + 0.15 * np.sin(4 * np.pi * np.cumsum(f) / sr)
    add(x * np.minimum(1, t / 0.02) * np.clip((dur - t) / 0.05, 0, 1) * 0.6, bar * BAR, gain=0.16)
def bubble():
    m = int(sr * rng.uniform(0.05, 0.12)); t = np.arange(m) / sr
    f = rng.uniform(500, 1100) * (1 + 1.8 * t / t[-1])
    return np.sin(2 * np.pi * np.cumsum(f) / sr) * np.sin(np.pi * t / t[-1]) ** 2
for _ in range(70):
    at = rng.uniform(0, L)
    for k in range(rng.integers(1, 4)):
        add(bubble(), at + k * rng.uniform(0.05, 0.12), pan=rng.uniform(-0.8, 0.8), gain=0.03, bus=lush)

# room, wrap, master
irn = int(sr * 1.6); ti = np.arange(irn) / sr
wet = np.zeros_like(out)
for c in range(2):
    ir = lp(rng.normal(0, 1, irn), 5000, 1) * np.exp(-ti * 3.8); ir /= np.sqrt(np.sum(ir ** 2))
    wet[:, c] = fftconvolve(out[:, c], ir)[:len(out)]
lirn = int(sr * 4.5); lti = np.arange(lirn) / sr
lwet = np.zeros_like(lush)
for c in range(2):
    ir = lp(rng.normal(0, 1, lirn), 3500, 1) * np.exp(-lti * 1.4); ir /= np.sqrt(np.sum(ir ** 2))
    lwet[:, c] = fftconvolve(lush[:, c], ir)[:len(lush)]
mix = out * 0.85 + wet * 0.3 + lush * 0.6 + lwet * 0.55
loop = mix[:N].copy(); loop[:TAIL] += mix[N:N + TAIL]
loop -= loop.mean(axis=0)
loop = np.tanh(loop / np.max(np.abs(loop)) * 1.3) / np.tanh(1.3) * 10 ** (-3 / 20)
(loop * 32767).astype(np.int16).tofile(sys.argv[1])
d = np.abs(np.diff(loop, axis=0)).max(axis=1)
print("len %.1fs rms %.1f dBFS seam %.4f typical %.4f" % (L, 20*np.log10(np.sqrt(np.mean(loop**2))), np.abs(loop[0]-loop[-1]).max(), np.percentile(d, 99.9)))
