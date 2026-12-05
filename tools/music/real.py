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
        if human: beat += random.gauss(0, 0.008); vel += random.randint(-6, 6)
        self.parts[name]["notes"].append((max(0, beat), n, dur, max(1, min(127, int(vel)))))
    def render(self, out):
        for p in self.parts.values():
            tr = mido.MidiTrack(); self.mid.tracks.append(tr)
            if p["ch"] != 9: tr.append(mido.Message("program_change", channel=p["ch"], program=p["program"], time=0))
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
# 1. STEALTH: 112 BPM, 32 bars, A minor (A A F E), the groove, the bass figure and the flute hook
# ============================================================================================
s = Song(112); BARS = 32
s.part("drums", 9, 0, vol=100, reverb=30)
s.part("bass", 0, 33, vol=112, pan=64, reverb=15)        # fingered electric bass
s.part("low", 1, 43, vol=70, pan=64, reverb=50)          # contrabass, a held low note: tension
s.part("pizz", 2, 45, vol=78, pan=44, reverb=55)         # pizzicato strings pulse
s.part("pad", 3, 49, vol=58, pan=80, reverb=70)          # slow strings, dark and quiet
s.part("flute", 4, 73, vol=78, pan=74, reverb=95)        # the hook, set back behind the groove
s.part("clar", 5, 71, vol=62, pan=54, reverb=90)         # clarinet: harmony under the hook
s.part("glock", 6, 9, vol=45, pan=90, reverb=95)         # a soft glint on top in the big statement
roots = [45, 45, 41, 40]
chords = [(57, 60, 64), (57, 60, 64), (53, 57, 60), (52, 56, 59)]
padch = [(57, 60, 64, 71), (57, 60, 64, 69), (53, 57, 60, 64), (52, 56, 59, 62)]
K = "x......x..x....."
for bar in range(BARS):
    b0 = bar * 4
    for i in range(16):
        at = b0 + i / 4
        s.note("drums", at + (0.02 if i % 2 else 0), 42, 0.2, (62 if i % 4 == 2 else 48) + (6 if bar >= 8 else 0))   # hats
        if bar >= 4 and i % 2 == 1: s.note("drums", at, 70, 0.2, 40 if i % 4 == 3 else 30)                          # maracas
        if bar >= 16 and i % 4 == 2: s.note("drums", at, 54, 0.2, 50)                                               # tambourine
        if bar >= 4 and K[i] == "x": s.note("drums", at, 36, 0.3, 100)                                               # kick
        if bar >= 4 and i in (4, 12): s.note("drums", at, 38, 0.3, 92)                                               # snare
        if bar >= 8 and i in (7, 14) and random.random() < 0.55: s.note("drums", at, 38, 0.2, 32)                    # ghosts
    if bar % 4 == 3 and bar >= 4: s.note("drums", b0 + 2.5, 46, 0.4, 60)                                            # open hat lift
    if bar >= 8:
        s.note("drums", b0 + 2.25, 36, 0.2, 60)                                                                      # ghost kick
        if bar % 2: s.note("drums", b0 + 3.5, 36, 0.2, 75)
    if bar % 8 == 7 and bar >= 8:                                                                                    # pickup into the next section
        for k, at in enumerate((3.0, 3.25, 3.5, 3.75)): s.note("drums", b0 + at, 38, 0.2, 55 + 12 * k)
    if bar in range(16, 20) or bar >= 24:                                                                            # toms lean in under the hook
        for at, n in ((1.75, 47), (2.25, 45), (3.25, 43), (3.5, 41)):
            if bar % 2 == 1 or at > 3: s.note("drums", b0 + at, n, 0.3, 70)
        s.note("drums", b0 + 3.75, 36, 0.2, 70)
    r = roots[bar % 4] - 12
    if bar >= 2:
        for at, iv, d in ((0, 0, 0.75), (1.5, 0, 0.25), (2, 12, 0.25), (2.75, 0, 0.5), (3.5, 7, 0.25)):
            s.note("bass", b0 + at, r + iv, d * 0.95, 100 if at == 0 else 85)
    s.note("low", b0, roots[bar % 4] - 24, 3.9, 60, human=False)
    for n in padch[bar % 4]: s.note("pad", b0, n - 12, 4.0, 52, human=False)
    if bar >= 8:
        ch = chords[bar % 4]
        for i in range(8): s.note("pizz", b0 + i / 2, ch[(i * 2) % 3] + (12 if i in (3, 7) else 0), 0.3, 72 if i % 2 == 0 else 58)
CALL = [(0, 69, 1.2), (1.5, 72, 0.9), (2.5, 71, 1.4), (4, 67, 1.8), (6, 69, 1.8)]
ANSWER = [(0, 72, 0.9), (1, 74, 0.45), (1.5, 72, 0.9), (2.5, 71, 1.4), (4, 69, 1.4), (5.5, 64, 0.45), (6, 64, 1.8)]
FALL = [(0, 76, 1.4), (1.5, 74, 0.45), (2, 72, 0.9), (3, 71, 1.4), (4.5, 69, 1.4), (6, 67, 1.8)]
CLIMB = [(0, 69, 0.9), (1, 72, 0.45), (1.5, 74, 0.9), (2.5, 76, 1.4), (4, 74, 0.9), (5, 72, 0.45), (5.5, 71, 0.45), (6, 69, 1.8)]
def phrase(bar, notes, vel=92, harmony=False, glock=False):
    for at, n, d in notes:
        b = bar * 4 + at
        if n in (72, 74) and at in (1, 1.5): s.note("flute", b - 0.08, n + 2, 0.08, vel - 15)   # grace note
        s.note("flute", b, n, d, vel)
        if harmony: s.note("clar", b, n - (4 if n in (69, 64, 76) else 3), d, vel - 18)
        if glock: s.note("glock", b, n + 12, 0.5, 60)
phrase(8, CALL, 62); phrase(12, CALL, 72)
phrase(16, CALL); phrase(18, ANSWER)
phrase(20, FALL, 80)
phrase(24, CALL, 98, True, True); phrase(26, ANSWER, 98, True, True)
phrase(28, CLIMB, 92, True); phrase(30, CALL, 78)
x = s.render("stealth_real")
N = int(round(BARS * 4 * 60 / 112 * SR))
# --- electronic layers, mixed in with the real instruments -------------------------------
rng = np.random.default_rng(5)
BEAT = 60 / 112; BAR = 4 * BEAT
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
# a ticking electronic pulse in the intro, fading out as the band comes in
for bar in range(0, 8):
    for i in range(16):
        m = int(SR * 0.02); tt = np.arange(m) / SR
        tick = hp(rng.normal(0, 1, m), 6000) * np.exp(-tt * 250)
        fade = 1.0 if bar < 4 else (8 - bar) / 4
        eadd(tick, bar * BAR + i * BEAT / 4, pan=0.6 if i % 2 else -0.6, g=(0.05 if i % 4 == 0 else 0.025) * fade)
# a sonar ping every 8 bars, with a long echo
def ping():
    m = int(SR * 0.6); tt = np.arange(m) / SR
    return np.sin(2 * np.pi * 1760 * tt) * np.exp(-tt * 8) * np.minimum(1, tt / 0.003)
for bar in range(0, BARS, 8):
    for k in range(4): eadd(ping(), bar * BAR + 2 * BEAT + k * 0.75 * BEAT, pan=(-0.5, 0.5)[k % 2], g=0.05 * 0.5 ** k)
# a gated analog synth pulse doubling the pizzicato in the second half, its filter breathing
for bar in range(16, BARS):
    ch = chords[bar % 4]; breathe = 0.5 - 0.5 * np.cos(2 * np.pi * ((bar - 16) % 8) / 8)
    for i in range(8):
        n = ch[(i * 2) % 3] + (12 if i in (3, 7) else 0)
        m = int(SR * BEAT / 2 * 0.5); tt = np.arange(m) / SR
        v = saw(hz(n), m) + saw(hz(n) * 1.006, m, 0.5)
        v = lp(v, 600 + 1800 * breathe) * np.exp(-tt * 12) * np.minimum(1, tt / 0.003)
        eadd(v, bar * BAR + i * BEAT / 2, pan=(-0.4 if i % 2 else 0.4), g=0.05)
# a deep sub under the real bass (from bar 4)
for bar in range(4, BARS):
    r = roots[bar % 4] - 24; m = int(SR * BAR); tt = np.arange(m) / SR
    v = np.sin(2 * np.pi * hz(r) * tt) * np.minimum(1, tt / 0.03) * np.clip((BAR - tt) / 0.05, 0, 1)
    eadd(v, bar * BAR, g=0.12)
# filtered synth risers into each new section
for bar in (8, 16, 24):
    m = int(SR * 2 * BAR); tt = np.arange(m) / SR; k = tt / tt[-1]
    v = sum(saw(hz(n), m, rng.uniform()) for n in (57, 64, 69))
    v = sum(lp(v[j:j + 4410], 300 + 3500 * k[j] ** 2, 2) for j in [0]) if False else v
    out_r = np.zeros(m); blk = 2205
    for j in range(0, m, blk):                                       # a sweeping filter, block by block
        out_r[j:j + blk] = lp(v[j:j + blk], 250 + 3800 * k[j] ** 2)
    eadd(out_r * k ** 2, (bar - 2) * BAR, g=0.04)
    noise = hp(rng.normal(0, 1, m), 5000) * k ** 3
    eadd(noise, (bar - 2) * BAR, pan=0.3, g=0.03)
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
