# An earlier stealth soundtrack draft, played with real sampled instruments (FluidR3 GM soundfont, MIT).
# Usage: python3 real.py <workdir>   (writes stealth.ogg there)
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
# 1. STEALTH: an atmosphere, not a song. 100 BPM, 32 bars, one dark E minor sound throughout:
#    a held low drone (real strings + a synth), a hypnotic one-note muted pulse whose tone slowly
#    opens and closes, a constant quiet beat with small dropouts, and now and then an event
#    (a tense string swell, a metallic hit, a sonar ping, a low rumble). No melody, no chord changes.
# ============================================================================================
BPM_S = 100
s = Song(BPM_S); BARS = 32
s.part("drums", 9, 0, vol=96, reverb=35)
s.part("low", 0, 43, vol=72, pan=64, reverb=70)          # contrabass: the E underneath
s.part("cellos", 1, 49, vol=60, pan=50, reverb=85)        # slow strings: E and B, held
s.part("trem", 2, 44, vol=66, pan=80, reverb=85)          # tremolo strings: the occasional tense swell
s.part("pulse", 3, 28, vol=74, pan=36, reverb=40)         # palm-muted guitar: one note, over and over
s.part("timp", 4, 47, vol=80, pan=64, reverb=70)
for bar in range(BARS):
    b0 = bar * 4
    # the drone: re-struck every 4 bars so it never fades
    if bar % 4 == 0:
        s.note("low", b0, 28, 15.9, 62, human=False)
        for n in (40, 47): s.note("cellos", b0, n, 15.9, 50, human=False)
    # the beat: the same quiet pattern throughout; a few bars drop the kick or the rim
    drop_kick = bar % 8 in (6,) or bar < 2
    drop_rim = bar % 8 == 7 or bar < 4
    for k in range(16):
        s.note("drums", b0 + k / 4, 42, 0.1, (38 if k % 4 == 0 else 26 if k % 2 == 0 else 20))
    if not drop_kick: s.note("drums", b0, 36, 0.3, 76); s.note("drums", b0 + 2.75, 36, 0.2, 52)
    if not drop_rim: s.note("drums", b0 + 3, 37, 0.2, 58)
    # the pulse: one note, E, in 8ths, with the 4th of every 8 a ghost
    if bar >= 2:
        for k in range(8): s.note("pulse", b0 + k / 2, 52, 0.2, 64 if k % 4 == 0 else (34 if k == 3 else 50))
    # events, a few per 8 bars
    if bar % 8 == 4:                                                          # a tense swell: E and F together
        for n in (64, 65): s.note("trem", b0, n, 7.5, 54, human=False)
    if bar % 8 == 0 and bar > 0: s.note("timp", b0, 40, 2.0, 70, human=False) # a low rumble
    if bar % 16 == 12: s.note("trem", b0 + 2, 59, 5.5, 48, human=False)       # a high B, thin and far
x = s.render("stealth_real")
N = int(round(BARS * 4 * 60 / BPM_S * SR))
# --- electronic layers ----------------------------------------------------------------------
rng = np.random.default_rng(13)
BEAT = 60 / BPM_S; BAR = 4 * BEAT
E = np.zeros((max(len(x), N + SR * 4), 2))
def lp(v, fc, o=2): b, a2 = butter(o, min(fc, SR * 0.45) / (SR / 2)); return lfilter(b, a2, v)
def hp(v, fc, o=2): b, a2 = butter(o, fc / (SR / 2), "high"); return lfilter(b, a2, v)
def hz(n): return 440.0 * 2 ** ((n - 69) / 12)
def saw(f, n, ph=0.0): tt = np.arange(n) / SR; return 2 * ((f * tt + ph) % 1.0) - 1
def eadd(sig, at, pan=0.0, g=1.0):
    s0 = int(round(at * SR)) % N; e = s0 + len(sig)
    l, r = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    if e <= len(E): E[s0:e, 0] += sig * g * l; E[s0:e, 1] += sig * g * r
    else:
        k = len(E) - s0; E[s0:, 0] += sig[:k] * g * l; E[s0:, 1] += sig[:k] * g * r
# a dark synth drone on E, its filter moving very slowly over the whole loop (whole cycles, so it loops)
tt = np.arange(N) / SR
d = sum(saw(round(hz(n) * N / SR) * SR / N * (1 + dd), N, rng.uniform()) for n in (28, 40, 47) for dd in (-0.002, 0.002))
mov = 0.5 - 0.5 * np.cos(2 * np.pi * tt * 2 / (N / SR))
dr = np.zeros(N)
for j2 in range(0, N, 4410): dr[j2:j2 + 4410] = lp(d[j2:j2 + 4410], 180 + 500 * mov[j2])
E[:N, 0] += dr * 0.05; E[:N, 1] += dr * 0.05
# a synth pulse doubling the guitar's E, its filter opening and closing every 8 bars
for bar in range(4, BARS):
    breathe = 0.5 - 0.5 * np.cos(2 * np.pi * (bar % 8) / 8)
    for k in range(8):
        m = int(SR * BEAT / 2 * 0.45); t2 = np.arange(m) / SR
        v = saw(hz(40), m) + saw(hz(40) * 1.005, m, 0.4)
        v = lp(v, 300 + 1400 * breathe) * np.exp(-t2 * 14) * np.minimum(1, t2 / 0.003)
        eadd(v, bar * BAR + k * BEAT / 2, pan=0.25, g=0.06 * (1.2 if k % 4 == 0 else 1))
# metallic hits now and then (inharmonic, distant)
def clank():
    m = int(SR * 1.2); t2 = np.arange(m) / SR
    v = sum(np.sin(2 * np.pi * f * t2) * np.exp(-t2 * (4 + f / 700)) for f in (311, 647, 1131, 1789, 2557))
    return v * 0.25 + hp(rng.normal(0, 1, m), 3000) * np.exp(-t2 * 60) * 0.3
for bar, beat in ((5, 3.5), (13, 1.5), (21, 3.5), (29, 2.5)): eadd(clank(), bar * BAR + beat * BEAT, pan=rng.uniform(-0.7, 0.7), g=0.06)
# a sonar ping every 8 bars, on E
def ping():
    m = int(SR * 0.7); t2 = np.arange(m) / SR
    return np.sin(2 * np.pi * hz(88) * t2) * np.exp(-t2 * 7) * np.minimum(1, t2 / 0.003)
for bar in range(2, BARS, 8):
    for k in range(4): eadd(ping(), bar * BAR + k * 0.75 * BEAT, pan=(-0.5, 0.5)[k % 2], g=0.04 * 0.5 ** k)
L = min(len(x), len(E)); x = x[:L] + E[:L]
if len(x) < N: x = np.pad(x, ((0, N - len(x)), (0, 0)))
loop = x[:N].copy(); tail = x[N:]
loop[:len(tail)] += tail[:N]                       # the reverb tail wraps to the start: a seamless loop
loop = save(loop, "stealth")
print("stealth: %.1fs seam %.4f" % (N / SR, np.abs(loop[0] - loop[-1]).max()))
