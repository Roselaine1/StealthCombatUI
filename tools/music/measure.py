import numpy as np, librosa, subprocess, sys
from scipy.signal import butter, sosfilt
sr = 22050
p = sys.argv[1]
raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", p, "-ac", "1", "-ar", str(sr), "-f", "f32le", "-"], capture_output=True).stdout
x = np.frombuffer(raw, dtype=np.float32)[: sr * int(sys.argv[2])]
S = np.abs(librosa.stft(x, n_fft=4096)) ** 2; f = librosa.fft_frequencies(sr=sr, n_fft=4096); tot = S.sum()
band = lambda lo, hi: 100 * S[(f >= lo) & (f < hi)].sum() / tot
out = {"sub<60": band(20, 60), "bass": band(60, 250), "mids": band(250, 2000), "highs": band(2000, 11025),
       "centroid": librosa.feature.spectral_centroid(y=x, sr=sr).mean()}
secs = len(x) / sr
for lo, hi, nm in ((20, 150, "low/s"), (150, 2000, "mid/s"), (5000, 11000, "high/s")):
    sos = butter(4, [max(lo, 21) / (sr / 2), min(hi, sr / 2 - 1) / (sr / 2)], 'band', output='sos')
    env = librosa.onset.onset_strength(y=sosfilt(sos, x), sr=sr)
    out[nm] = len(librosa.onset.onset_detect(onset_envelope=env, sr=sr)) / secs
env = librosa.onset.onset_strength(y=x, sr=sr)
out["tempo"] = float(np.median(librosa.feature.tempo(onset_envelope=env, sr=sr, aggregate=None)))
print(" ".join(f"{k}={v:.1f}" for k, v in out.items()))
