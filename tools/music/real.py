# The stealth soundtrack, the alert music and the alert sting, played with real sampled
# instruments (FluidR3 GM soundfont, MIT) and a real recorded blade (Kenney RPG Audio, CC0).
# Usage: python3 real.py <workdir>   (writes stealth.ogg, alertphase.ogg, alert.ogg there)
import mido, numpy as np, random, subprocess, sys, os
from scipy.io import wavfile
from scipy.signal import resample, butter, lfilter
W = sys.argv[1]; SF = "/usr/share/sounds/sf2/FluidR3_GM.sf2"; SR = 44100; TPB = 480
random.seed(7)

class Song:
    def __init__(self, bpm):
        self.bpm = bpm; self.mid = mido.MidiFile(ticks_per_beat=TPB); self.parts = {}
        t = mido.MidiTrack(); t.append(mido.MetaMessage("set_tempo", tempo=mido.bpm2tempo(bpm))); self.mid.tracks.append(t)
    def part(self, name, ch, program, vol=100, pan=64, reverb=40, chorus=0):
        self.parts[name] = {"ch": ch, "program": program, "cc": ((7, vol), (10, pan), (91, reverb), (93, chorus)), "notes": []}
    def note(self, name, beat, n, dur, vel, human=True):
        if human: beat += random.gauss(0, 0.004); vel += random.randint(-5, 5)
        self.parts[name]["notes"].append((max(0, beat), n, dur, max(1, min(127, int(vel)))))
    def render(self, out):
        for p in self.parts.values():
            tr = mido.MidiTrack(); self.mid.tracks.append(tr)
            if p["ch"] != 9 or p["program"]: tr.append(mido.Message("program_change", channel=p["ch"], program=p["program"], time=0))
            for cc, v in p["cc"]: tr.append(mido.Message("control_change", channel=p["ch"], control=cc, value=v, time=0))
            ev = []
            for b, n, d, v in p["notes"]:
                ev.append((int(b * TPB), 1, n, v)); ev.append((int((b + d) * TPB), 0, n, 0))
            ev.sort(key=lambda e: (e[0], e[1])); now = 0
            for tick, on, n, v in ev:
                tr.append(mido.Message("note_on" if on else "note_off", channel=p["ch"], note=n, velocity=v, time=tick - now)); now = tick
        path = os.path.join(W, out)
        self.mid.save(path + ".mid")
        subprocess.run(["fluidsynth", "-ni", "-g", "0.6", "-r", str(SR), "-F", path + ".wav", SF, path + ".mid"],
                       check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        sr, x = wavfile.read(path + ".wav")
        return x.astype(np.float64) / 32768.0

def save(x, out, peak_db=-2.0, q=5):
    x = x - x.mean(axis=0)
    x = np.tanh(x / np.max(np.abs(x)) * 1.2) / np.tanh(1.2) * 10 ** (peak_db / 20)
    raw = os.path.join(W, out + ".raw"); (x * 32767).astype(np.int16).tofile(raw)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "s16le", "-ar", str(SR), "-ac", "2", "-i", raw,
                    "-c:a", "libvorbis", "-q:a", str(q), os.path.join(W, out + ".ogg")], check=True)
    return x

# ============================================================================================
# 1. STEALTH: 96 BPM, 32 bars, E minor. Em | Cmaj7 | Am | B7, two bars each.
#    A soft walking upright bass, a palm-muted guitar picking a quiet pattern, brushes, slow
#    strings, tiptoeing pizzicato, a low cello line in the second half, and a few electronic
#    touches (a filtered synth pulse, sonar, a swell). Sneaking, semi-serious.
# ============================================================================================
BPM_S = 96
s = Song(BPM_S); BARS = 32
s.part("drums", 9, 40, vol=100, reverb=40)              # brush kit
s.part("bass", 0, 32, vol=80, pan=64, reverb=30)        # acoustic upright bass
s.part("gtr", 1, 28, vol=86, pan=40, reverb=45)         # palm-muted electric guitar
s.part("pad", 2, 49, vol=56, pan=84, reverb=80)         # slow strings
s.part("tip", 3, 45, vol=68, pan=88, reverb=65)         # pizzicato
s.part("cello", 4, 42, vol=80, pan=56, reverb=70)       # the melody, low
s.part("timp", 5, 47, vol=92, pan=64, reverb=60)
CH = [(52, 55, 59), (48, 52, 55, 59), (45, 48, 52), (47, 51, 54, 57)]          # Em, Cmaj7, Am, B7
WALK = [[40, 43, 45, 47], [48, 47, 45, 43], [45, 47, 48, 50], [47, 45, 43, 42]]  # quarter-note walks, in key
for bar in range(BARS):
    b0 = bar * 4; ci = (bar // 2) % 4; ch = CH[ci]
    second = bar % 2 == 1
    # brushes: kick on 1 and 3, side stick on 2 and 4, soft 8th hats (a steady pulse)
    if bar >= 2:
        for k in range(8): s.note("drums", b0 + k / 2, 42, 0.2, 40 if k % 2 == 0 else 30)
    if bar >= 8:
        s.note("drums", b0, 36, 0.3, 74); s.note("drums", b0 + 2, 36, 0.3, 62)
        s.note("drums", b0 + 1, 37, 0.2, 66); s.note("drums", b0 + 3, 37, 0.2, 66)
    if bar >= 16:
        for k in range(8):
            if k % 2: s.note("drums", b0 + k / 2, 70, 0.2, 30)                       # a whisper of shaker
    if bar % 8 == 7 and bar >= 8: s.note("drums", b0 + 3.5, 38, 0.3, 46)           # brush swish into the next section
    # the bass walks softly in quarters (from bar 2); the second bar of each chord turns toward the next
    if bar >= 2:
        notes = WALK[ci] if not second else list(reversed(WALK[ci]))
        for k, n in enumerate(notes): s.note("bass", b0 + k, n, 0.85, 80 if k == 0 else 68)
    # the muted guitar: a quiet picked pattern on the chord, 8ths, from the start
    pat = [0, 2, 1, 2, 0, 2, 1, 2] if len(ch) == 3 else [0, 2, 1, 3, 0, 2, 1, 3]
    for k, idx in enumerate(pat):
        n = ch[idx]
        s.note("gtr", b0 + k / 2, n, 0.25, (70 if k % 4 == 0 else 56) - (14 if bar < 2 else 0))
    # slow strings from bar 8
    if bar >= 8 and not second:
        for n in ch: s.note("pad", b0, n, 7.9, 50 + (10 if bar >= 24 else 0), human=False)
    # tiptoeing pizzicato: a short answer at the end of every second bar, from bar 8
    if bar >= 8 and second:
        top = [n + 12 for n in ch]
        for at, n in ((2.5, top[-1]), (3.0, top[1]), (3.5, top[0])): s.note("tip", b0 + at, n, 0.15, 62)
    # a soft low timpani at the top of each 8 bars
    if bar % 8 == 0 and bar > 0: s.note("timp", b0, 40, 1.5, 84, human=False)
# the cello: a low, slow line in the second half (bars 16-31), in E minor
CELLO = [(16, 0, 52, 3), (16, 3, 55, 1), (17, 0, 54, 4),      # E  G  F#
         (18, 0, 52, 2), (18, 2, 48, 2), (19, 0, 47, 4),      # E  C  B
         (20, 0, 45, 3), (20, 3, 48, 1), (21, 0, 52, 4),      # A  C  E
         (22, 0, 51, 2), (22, 2, 54, 2), (23, 0, 47, 4),      # D# F# B
         (24, 0, 55, 3), (24, 3, 57, 1), (25, 0, 59, 4),      # G  A  B
         (26, 0, 60, 2), (26, 2, 59, 2), (27, 0, 55, 4),      # C  B  G
         (28, 0, 57, 3), (28, 3, 55, 1), (29, 0, 52, 4),      # A  G  E
         (30, 0, 51, 2), (30, 2, 54, 2), (31, 0, 52, 4)]      # D# F# E
for bar, at, n, d in CELLO: s.note("cello", bar * 4 + at, n, d * 0.95, 76)
x = s.render("stealth_real")
N = int(round(BARS * 4 * 60 / BPM_S * SR))
# --- electronic touches ----------------------------------------------------------------------
rng = np.random.default_rng(9)
BEAT = 60 / BPM_S; BAR = 4 * BEAT
E = np.zeros((max(len(x), N + SR * 4), 2))
def lp(v, fc, o=2): b, a2 = butter(o, min(fc, SR * 0.45) / (SR / 2)); return lfilter(b, a2, v)
def hp(v, fc, o=2): b, a2 = butter(o, fc / (SR / 2), "high"); return lfilter(b, a2, v)
def hz(n): return 440.0 * 2 ** ((n - 69) / 12)
def saw(f, n, ph=0.0): tt = np.arange(n) / SR; return 2 * ((f * tt + ph) % 1.0) - 1
def eadd(sig, at, pan=0.0, g=1.0):
    s0 = int(round(at * SR)); e = min(len(E), s0 + len(sig))
    if e <= s0: return
    E[s0:e, 0] += sig[:e - s0] * g * np.cos((pan + 1) * np.pi / 4)
    E[s0:e, 1] += sig[:e - s0] * g * np.sin((pan + 1) * np.pi / 4)
def ping():
    m = int(SR * 0.6); tt = np.arange(m) / SR
    return np.sin(2 * np.pi * hz(88) * tt) * np.exp(-tt * 8) * np.minimum(1, tt / 0.003)   # an E, in key
for bar in range(0, BARS, 8):
    for k in range(4): eadd(ping(), bar * BAR + 2 * BEAT + k * 0.75 * BEAT, pan=(-0.5, 0.5)[k % 2], g=0.04 * 0.5 ** k)
# a filtered synth pulse in 16ths through the middle (bars 12-27), on the chord's root and fifth
for bar in range(12, 28):
    ch = CH[(bar // 2) % 4]
    fade = min(1, (bar - 11) / 4) * min(1, (28 - bar) / 3)
    breathe = 0.5 - 0.5 * np.cos(2 * np.pi * ((bar - 12) % 8) / 8)
    for k in range(16):
        n = ch[0] + (7 if k % 4 == 2 else 0)
        m = int(SR * BEAT / 4 * 0.55); tt = np.arange(m) / SR
        v = saw(hz(n), m) + saw(hz(n) * 1.004, m, 0.5)
        v = lp(v, 500 + 1300 * breathe) * np.exp(-tt * 18) * np.minimum(1, tt / 0.003)
        eadd(v, bar * BAR + k * BEAT / 4, pan=(-0.35 if k % 2 else 0.35), g=0.035 * fade * (1.3 if k % 4 == 0 else 1))
# a slow filtered swell into the last section
m = int(SR * 2 * BAR); tt = np.arange(m) / SR; k2 = tt / tt[-1]
v = sum(saw(hz(n), m, rng.uniform()) for n in (52, 59, 64))
sw = np.zeros(m)
for j2 in range(0, m, 2205): sw[j2:j2 + 2205] = lp(v[j2:j2 + 2205], 200 + 1600 * k2[j2] ** 2)
eadd(sw * k2 ** 2, 22 * BAR, g=0.03)
L = min(len(x), len(E)); x = x[:L] + E[:L]
if len(x) < N: x = np.pad(x, ((0, N - len(x)), (0, 0)))
loop = x[:N].copy(); tail = x[N:]
loop[:len(tail)] += tail[:N]                       # the reverb tail wraps to the start: a seamless loop
loop = save(loop, "stealth")
print("stealth: %.1fs seam %.4f" % (N / SR, np.abs(loop[0] - loop[-1]).max()))

# ============================================================================================
# 2. ALERT MUSIC: 160 BPM, 12 bars, D minor: breakbeat, timpani, brass, racing strings, final hit
# ============================================================================================
a = Song(160); AB = 12
a.part("drums", 9, 0, vol=110, reverb=35)
a.part("bass", 0, 38, vol=100, reverb=20)        # synth bass
a.part("strings", 1, 48, vol=92, pan=40, reverb=55)
a.part("brass", 2, 61, vol=105, pan=80, reverb=50)
a.part("bones", 3, 57, vol=95, pan=56, reverb=50)
a.part("timp", 4, 47, vol=110, pan=64, reverb=45)
a.part("horns", 5, 60, vol=88, pan=70, reverb=60)
aroots = [50, 50, 46, 48, 50, 50, 46, 45, 43, 45, 46, 45]
qual = ["m", "m", "M", "M", "m", "m", "M", "M", "m", "M", "M", "M"]
def tri(r, q): return (r, r + (3 if q == "m" else 4), r + 7)
AK, AS = "x.........x.x...", "....x..x.x..x..."
for b in range(AB):
    b0 = b * 4
    for i in range(16):
        at = b0 + i / 4
        if AK[i] == "x": a.note("drums", at, 36, 0.2, 112)
        if AS[i] == "x": a.note("drums", at, 38, 0.2, 110 if i in (4, 12) else 70)
        a.note("drums", at, 42, 0.1, 80 if i % 2 == 0 else 60)
    if b % 4 == 0: a.note("drums", b0, 49, 1.0, 105)
    if b in (3, 7, 11):
        for i in range(8): a.note("drums", b0 + 2 + i / 4, 38, 0.1, 60 + i * 7)
    if b % 2 == 0: a.note("timp", b0, aroots[b] - 24, 1.0, 115)
    a.note("timp", b0 + 2.5, aroots[b] - 24, 0.5, 90)
    for i in range(8): a.note("bass", b0 + i / 2, aroots[b] - 24 + (12 if i in (3, 6) else 0), 0.45, 105)
    t3 = tri(aroots[b] + 12, qual[b])
    run = [t3[0], t3[1], t3[2], t3[1]] * 2 + [t3[0] + 12, t3[2], t3[1], t3[2]] * 2
    if b >= 8: run = [n + (b - 8) * 2 for n in run]
    for i in range(16): a.note("strings", b0 + i / 4, run[i], 0.24, 88)
    brass = [n + 12 for n in tri(aroots[b], qual[b])]
    if b in (3, 7, 11):
        for n in brass: a.note("horns", b0, n, 3.5, 100)
        for n in brass: a.note("brass", b0, n, 3.5, 100)
    else:
        for at, d in ((0, 0.5), (0.75, 0.25), (1.5, 0.5), (3.0, 0.75)):
            for n in brass: a.note("brass", b0 + at, n, d, 112)
            a.note("bones", b0 + at, aroots[b] - 12, d, 105)
end = AB * 4
for n in (62, 65, 69, 74): a.note("brass", end, n, 2.0, 120, human=False)
for n in (50, 57): a.note("bones", end, n, 2.0, 118, human=False)
for n in (62, 65, 69, 74, 77): a.note("strings", end, n, 2.0, 110, human=False)
a.note("timp", end, 38, 2.0, 127, human=False); a.note("drums", end, 49, 2.0, 120, human=False); a.note("drums", end, 36, 0.5, 127, human=False)
x = a.render("alert_real")
D = 20.6; M = int(SR * D)
x = np.pad(x, ((0, max(0, M - len(x))), (0, 0)))[:M]
t = np.arange(M) / SR
x *= np.clip((D - t - 0.3) / 0.5, 0, 1)[:, None]          # silent for the last moment (it's stopped at 20.4 s)
save(x, "alertphase", -1.5)
print("alertphase: %.1fs" % D)

# ============================================================================================
# 3. THE STING: a real blade drawn (with a lower copy for a sword's weight), then an orchestra hit
# ============================================================================================
blade = np.fromfile(os.path.join(W, "knife_slice.raw"), dtype=np.float32).astype(np.float64)
heavy = resample(blade, int(len(blade) * 2 ** (4 / 12)))              # 4 semitones lower, a touch longer
st = Song(120)
st.part("brass", 0, 61, vol=110, pan=70, reverb=55); st.part("bones", 1, 57, vol=105, pan=56, reverb=55)
st.part("strings", 2, 48, vol=100, pan=44, reverb=60); st.part("timp", 3, 47, vol=120, reverb=50)
st.part("drums", 9, 0, vol=110, reverb=45)
for n in (62, 65, 69): st.note("brass", 0, n, 0.9, 118, human=False)
for n in (38, 50): st.note("bones", 0, n, 0.9, 115, human=False)
for n in (62, 65, 69, 74): st.note("strings", 0, n, 1.0, 110, human=False)
st.note("timp", 0, 38, 1.5, 127, human=False); st.note("drums", 0, 49, 1.5, 100, human=False)
hit = st.render("sting_hit")
D = 1.6; M = int(SR * D); out = np.zeros((M, 2))
pk = int(np.argmax(np.abs(blade)))                                     # line the hit up with the blade's ring
start = 0.05
def put(sig, at, g, pan=0.0):
    s0 = int(at * SR); e = min(M, s0 + len(sig))
    out[s0:e, 0] += sig[:e - s0] * g * np.cos((pan + 1) * np.pi / 4) * 1.41
    out[s0:e, 1] += sig[:e - s0] * g * np.sin((pan + 1) * np.pi / 4) * 1.41
put(blade, start, 1.0, -0.15)
put(heavy, start, 0.45, 0.15)
hit_at = start + pk / SR + 0.04
s0 = int(hit_at * SR); e = min(M, s0 + len(hit)); out[s0:e] += hit[:e - s0] * 1.6
out *= np.clip((D - np.arange(M) / SR) / 0.3, 0, 1)[:, None]
save(out, "alert", -1.0, 6)
print("sting: blade peak at %.2fs, hit at %.2fs" % (start + pk / SR, hit_at))
