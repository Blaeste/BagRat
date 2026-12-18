"""Fabrique BagRat/Sounds/RatDig.ogg : un rat qui gratte, fouille et couine. Son 100 % synthétique (aucun échantillon)."""
import os, subprocess, wave
import numpy as np
from scipy.signal import butter, sosfilt

SR, LEN = 44100, 1.5
rng = np.random.default_rng(7)
out = np.zeros(int(SR * LEN))
root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def noise(dur, lo, hi):
    return sosfilt(butter(3, [lo, hi], "band", fs=SR, output="sos"), rng.standard_normal(int(SR * dur)))


def add(t, x, gain):
    i = int(SR * t)
    x = x[:max(0, len(out) - i)]
    out[i:i + len(x)] += gain * x / (np.abs(x).max() + 1e-9)


def scratch(t, gain):                       # une griffe : frottement court, qui glisse vers l'aigu
    d = rng.uniform(0.035, 0.055)
    n = int(SR * d)
    c = rng.uniform(1800, 2600)
    x = noise(d, c, c * 2.6) * np.sin(np.linspace(0, np.pi, n)) ** 0.7
    x *= 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * rng.uniform(140, 200) * np.arange(n) / SR))   # grain des griffes
    add(t, x, gain)


def squeak(t, f0, f1, d, gain):
    n = int(SR * d)
    k = np.linspace(0, 1, n)
    f = f0 + (f1 - f0) * np.sin(np.pi * k) + 90 * np.sin(2 * np.pi * 38 * k * d)
    ph = 2 * np.pi * np.cumsum(f) / SR
    add(t, (np.sin(ph) + 0.25 * np.sin(2 * ph)) * np.sin(np.pi * k) ** 1.5, gain)


for start, count, step in ((0.02, 5, 0.062), (0.48, 6, 0.055), (0.98, 5, 0.060)):   # trois séries de coups de pattes
    for i in range(count):
        scratch(start + i * step + rng.uniform(-0.006, 0.006), rng.uniform(0.55, 0.85))
for t in (0.0, 0.33, 0.80, 1.15):                                                     # tissu et babioles remués
    d = 0.28
    add(t, noise(d, 350, 1500) * np.hanning(int(SR * d)), 0.35)
squeak(0.37, 2300, 3300, 0.07, 0.28)
squeak(0.86, 2500, 3600, 0.06, 0.26)
squeak(0.94, 2700, 3900, 0.05, 0.22)
fade = int(SR * 0.08)
out[-fade:] *= np.linspace(1, 0, fade)
out *= 0.5 / np.abs(out).max()
tmp = os.path.join(root, "tools", "sound", "_rat.wav")
with wave.open(tmp, "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((out * 32767).astype("<i2").tobytes())
dst = os.path.join(root, "BagRat", "Sounds", "RatDig.ogg")
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", "4", dst], check=True)
os.remove(tmp)
print(dst, os.path.getsize(dst), "octets")
