"""Original sounds, synthesised from noise and sine waves. Loops are cross-faded so they join without a click."""
import numpy as np, wave
from pathlib import Path
R = 22050; OUT = Path(__file__).resolve().parents[2] / "game/assets/sound"; OUT.mkdir(parents=True, exist_ok=True); g = np.random.default_rng(11)
def band(n, lo, hi, slope=0.0):
    f = np.fft.rfftfreq(n, 1 / R); s = np.fft.rfft(g.standard_normal(n)); m = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4) * np.maximum(f, 20) ** -slope; x = np.fft.irfft(s * m, n); return x / np.abs(x).max()
def save(name, x, peak=.8, loop=False):
    if loop: k = R; w = np.sqrt(np.linspace(0, 1, k)); y = x[:-k].copy(); y[:k] = x[:k] * w + x[-k:] * w[::-1]; x = y
    x = x / np.abs(x).max() * peak; f = wave.open(str(OUT / f"{name}.wav"), "wb"); f.setnchannels(1); f.setsampwidth(2); f.setframerate(R); f.writeframes((x * 32767).astype("<i2").tobytes()); f.close()
def pops(n, count, lo, hi, amp):
    x = np.zeros(n)
    for _ in range(count): d = g.integers(40, 260); a = g.integers(0, n - d); x[a:a + d] += np.sin(2 * np.pi * g.uniform(lo, hi) * np.arange(d) / R) * np.exp(-np.arange(d) / d * 6) * g.uniform(.2, 1) * amp
    return x
def note(fr, dur, dec, parts=((1, 1), (2, .3), (3.01, .12))): t = np.arange(int(R * dur)) / R; return sum(a * np.sin(2 * np.pi * fr * k * t) * np.exp(-t * dec * k) for k, a in parts) * np.minimum(1, t * 200)
def mix(*p):
    n = max(int(a * R) + len(x) for a, x in p); o = np.zeros(n)
    for a, x in p: i = int(a * R); o[i:i + len(x)] += x
    return o
n = R * 13                                                             # three loops, all off until the owner turns them on
save("rain", band(n, 300, 2600, .55), .5, True)
t = np.arange(n) / R; save("room", band(n, 40, 240, .8), .4, True)
cr = np.zeros(n)
for s in np.arange(.4, 12, .9):
    for k in range(4): i = int((s + g.uniform(0, .1) + k * .045) * R); d = 700; cr[i:i + d] += np.sin(2 * np.pi * 4300 * np.arange(d) / R) * np.hanning(d) * .5
save("night", cr * .4 + band(n, 200, 1400, .6) * .18, .35, True)
def bell(fr, dur, dec): t = np.arange(int(R * dur)) / R; return (np.sin(2 * np.pi * fr * t) + .18 * np.sin(4 * np.pi * fr * t) * np.exp(-t * dec)) * np.exp(-t * dec) * np.minimum(1, t * 60)      # soft start, no click
save("start", mix((0, bell(293.7, 1.1, 4)), (.09, bell(440, 1.1, 4))), .38)
save("listen", mix((0, bell(523.3, .5, 9)), (.08, bell(784, .6, 8))), .34); save("heard", mix((0, bell(784, .4, 10)), (.08, bell(523.3, .6, 8))), .30)
save("ask", mix((0, bell(587.3, .8, 5)), (.18, bell(587.3, .9, 5))), .42)
save("done", mix((0, bell(392, 1.2, 3.4)), (.12, bell(587.3, 1.3, 3.2)), (.25, bell(784, 1.6, 2.6))), .42)
print("SOUND", sorted((p.name, p.stat().st_size) for p in OUT.glob("*.wav")))
