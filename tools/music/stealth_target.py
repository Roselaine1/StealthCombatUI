# Original sneaking loop built to match measured style targets (not notes) of a reference:
# ~152 BPM with a half-time feel, G# minor area, energy mostly in the deep sub (<60 Hz) rather
# than the boomy mid-bass, sparse hits (~2-3 per second per range), a little crisp top, fairly
# narrow stereo, steady loudness. All parts written here; real drum samples via FluidSynth.
import numpy as np, mido, subprocess, sys, os, random
from scipy.io import wavfile
from scipy.signal import butter, lfilter, fftconvolve
W = sys.argv[1]; SR = 44100; SF = "/usr/share/sounds/sf2/FluidR3_GM.sf2"; random.seed(11)
rng = np.random.default_rng(11)
BPM = 152; BEAT = 60 / BPM; BAR = 4 * BEAT; BARS = 48
N = int(round(BARS * BAR * SR)); TAIL = SR * 4
def hz(n): return 440.0 * 2 ** ((n - 69) / 12)
def lp(v, fc, o=2): b, a = butter(o, min(fc, SR * 0.45) / (SR / 2)); return lfilter(b, a, v)
def hp(v, fc, o=2): b, a = butter(o, fc / (SR / 2), "high"); return lfilter(b, a, v)
def bp(v, lo, hi): b, a = butter(2, [lo / (SR / 2), hi / (SR / 2)], "band"); return lfilter(b, a, v)
def saw(f, n, ph=0.0): t = np.arange(n) / SR; return 2 * ((f * t + ph) % 1.0) - 1
GAIN = {k: float(v) for k, v in (a.split("=") for a in sys.argv[2:])}   # layer gains for tuning
def g(name, default): return GAIN.get(name, default)
layers = {}
def layer(name): return layers.setdefault(name, np.zeros((N + TAIL, 2)))
def add(name, sig, at, pan=0.0):
    buf = layer(name); s0 = int(round(at * SR)) % N; e = s0 + len(sig)
    l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    if e <= len(buf): buf[s0:e, 0] += sig * l; buf[s0:e, 1] += sig * r
    else:
        k = len(buf) - s0; buf[s0:, 0] += sig[:k] * l; buf[s0:, 1] += sig[:k] * r

# --- harmony: G# minor area; the sub moves rarely (every 8 bars), mostly on G# ---------------
SUBROOT = [44, 44, 40, 44, 42, 44]                 # G#2 G#2 E2 G#2 F#2 G#2 per 8 bars (sounded an octave down)

# 1. the deep sub: soft-attack sine hits that sustain, on a sparse half-time pattern
HITS = [(0, 1.6), (2.5, 1.2)]                       # beats within the bar, length in beats
for bar in range(BARS):
    r = SUBROOT[(bar // 8) % len(SUBROOT)] - 24     # G#0..: 26-52 Hz
    pattern = HITS + ([(3.5, 0.45)] if bar % 2 else [])
    for at, d in pattern:
        m = int(SR * d * BEAT); t = np.arange(m) / SR
        f = hz(r) * (1 + 0.5 * np.exp(-t * 40))     # a small pitch drop: punch without a click
        v = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.minimum(1, t / 0.006) * np.exp(-t * 1.2) * np.clip((m / SR - t) / 0.05, 0, 1)
        add("sub", v, bar * BAR + at * BEAT)

# 1b. upper bass: the same hits an octave up, filtered warm (the body above the sub)
for bar in range(BARS):
    r = SUBROOT[(bar // 8) % len(SUBROOT)]          # G#2 = 104 Hz: the body, above the sub
    pattern = HITS + ([(3.5, 0.45)] if bar % 2 else [])
    for at, d in pattern:
        m = int(SR * d * BEAT); t = np.arange(m) / SR
        v = saw(hz(r), m) * 0.6 + np.sin(2 * np.pi * hz(r) * t)
        v = lp(v, 260, 2) * np.minimum(1, t / 0.008) * np.exp(-t * 2.0) * np.clip((m / SR - t) / 0.05, 0, 1)
        add("bass", v, bar * BAR + at * BEAT)

# 2. drums (real samples): kick with the sub, side stick on 2 and 4, quarter-note hats with an
#    occasional extra, all soft; small humanisation
mid = mido.MidiFile(ticks_per_beat=480); tr = mido.MidiTrack(); mid.tracks.append(tr)
tr.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(BPM)))
for cc, v in ((7, 110), (91, 25)): tr.append(mido.Message("control_change", channel=9, control=cc, value=v, time=0))
ev = []
def hit(beat, note, vel): ev.append((max(0, int((beat + random.gauss(0, 0.006)) * 480)), note, max(1, min(127, vel + random.randint(-5, 5)))))
for bar in range(BARS):
    b0 = bar * 4
    hit(b0, 36, 84); hit(b0 + 2.5, 36, 64)
    hit(b0 + 1, 37, 70); hit(b0 + 3, 37, 70)
    for k in range(4): hit(b0 + k, 42, 60 if k % 2 == 0 else 54)
    if bar % 4 == 3: hit(b0 + 3.5, 42, 40)
    if bar % 8 == 7: hit(b0 + 3.5, 46, 50)
ev.sort(); now = 0
for tick, n, v in ev:
    tr.append(mido.Message("note_on", channel=9, note=n, velocity=v, time=tick - now)); now = tick
    tr.append(mido.Message("note_off", channel=9, note=n, velocity=0, time=0))
mid.save(os.path.join(W, "drums.mid"))
subprocess.run(["fluidsynth", "-ni", "-g", "0.8", "-r", str(SR), "-F", os.path.join(W, "drums.wav"), SF, os.path.join(W, "drums.mid")],
               check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
_, d = wavfile.read(os.path.join(W, "drums.wav")); d = d.astype(np.float64) / 32768
dr = layer("drums"); L2 = min(len(d), len(dr)); dr[:L2] += d[:L2]

# 3. a dark, quiet mid texture: a filtered pad on the sub's chord, swelling slowly (no melody)
CHORDS = {44: (56, 59, 63), 40: (56, 59, 64), 42: (54, 58, 61)}     # G#m, E/G#-ish colour, F#
for sec in range(BARS // 8):
    root = SUBROOT[sec % len(SUBROOT)]; ch = CHORDS[root]
    m = int(SR * 8 * BAR + SR); t = np.arange(m) / SR
    v = sum(saw(hz(n) * (1 + dd), m, rng.uniform()) for n in ch for dd in (-0.003, 0.003))
    sw = 0.5 - 0.5 * np.cos(2 * np.pi * t / (8 * BAR))
    out = np.zeros(m)
    for j in range(0, m, 2205): out[j:j + 2205] = lp(v[j:j + 2205], 250 + 600 * sw[j])
    add("pad", out * np.minimum(1, t / 1.5) * np.clip((m / SR - t) / 1.0, 0, 1), sec * 8 * BAR, pan=0.0)

# 4. a sparse muted pluck: one note (the root's fifth or root), a few times per bar, high-passed
for bar in range(4, BARS):
    root = SUBROOT[(bar // 8) % len(SUBROOT)]
    for at in ((1.5,) if bar % 2 else (3.25,)):
        n = root + 12 + (7 if at in (1.5, 3.25) else 0)
        m = int(SR * 0.25); t = np.arange(m) / SR
        v = (saw(hz(n), m) + saw(hz(n) * 1.003, m, 0.5)) * np.exp(-t * 22) * np.minimum(1, t / 0.002)
        add("pluck", hp(lp(v, 1500), 250), bar * BAR + at * BEAT, pan=-0.2)

# 5. air: a soft noise bed, and a high metallic tick every other bar
m = N; air = hp(rng.normal(0, 1, (m, 2)).T, 6000).T
air *= (0.6 + 0.4 * np.sin(2 * np.pi * np.arange(m) / SR / (8 * BAR)))[:, None]
layer("air")[:N] += air
for bar in range(1, BARS, 2):
    m = int(SR * 0.4); t = np.arange(m) / SR
    v = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * (9 + f / 900)) for f in (2311, 3557, 4789))
    add("metal", v, bar * BAR + 1.75 * BEAT, pan=0.5)

# mix (the levels used for the shipped track: sub=0.42 bass=0.45 pad=0.065 pluck=0.06 air=0.07 metal=0.1 drums=1.4)
G = {"bass": g("bass", 0.45), "sub": g("sub", 0.42), "drums": g("drums", 1.4), "pad": g("pad", 0.065), "pluck": g("pluck", 0.06), "air": g("air", 0.07), "metal": g("metal", 0.1)}
mix = sum(layers[k] * G[k] for k in layers)
irn = int(SR * 1.6); ti = np.arange(irn) / SR
wet = np.zeros_like(mix)
for c in range(2):
    ir = lp(rng.normal(0, 1, irn), 5000, 1) * np.exp(-ti * 3.2); ir /= np.sqrt(np.sum(ir ** 2))
    src = (layers["pad"] * G["pad"] + layers["pluck"] * G["pluck"] + layers["metal"] * G["metal"] + layers["drums"] * G["drums"] * 0.3)[:, c]
    wet[:, c] = fftconvolve(src, ir)[:len(mix)]
mix = mix + wet * 0.35
loop = mix[:N].copy(); loop[:TAIL] += mix[N:N + TAIL]
loop -= loop.mean(axis=0)
loop = np.tanh(loop / np.max(np.abs(loop)) * 1.2) / np.tanh(1.2) * 10 ** (-1.5 / 20)
(loop * 32767).astype(np.int16).tofile(os.path.join(W, "stealth.raw"))
subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", os.path.join(W, "stealth.raw"),
                "-c:a", "libvorbis", "-q:a", "5", os.path.join(W, "stealth.ogg")], check=True)
print("len %.1fs seam %.4f" % (N / SR, np.abs(loop[0] - loop[-1]).max()))
