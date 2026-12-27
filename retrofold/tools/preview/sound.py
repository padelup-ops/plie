"""The App Store preview's sound, all synthesised here (no outside recording): python sound.py OUT.wav

An original chiptune at 120 BPM cut to the picture of cut.py (18.5 s): a held chord for two seconds, seven bars
from 2 s, a climb, and a last chord at 16 s left to ring; over it, a click when a cartridge starts to turn and a
blip when it faces us, a crunch on each cut to a game, and the row's clicks when it is leafed through.
"""
import sys
import wave

import numpy as np
from scipy import signal

SR, TOTAL = 48000, 18.5
N = int(TOTAL * SR)
rng = np.random.default_rng(11)
bus = np.zeros((N, 2))


def tt(d):
    return np.arange(int(d * SR)) / SR


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def put(sig, at, gain=1.0, pan=0.0):
    i = int(at * SR)
    if i >= N:
        return
    sig = sig[:N - i]
    left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    bus[i:i + len(sig), 0] += sig * gain * left * 1.414
    bus[i:i + len(sig), 1] += sig * gain * right * 1.414


def lp(sig, fc):
    b, a = signal.butter(2, min(fc, SR * .45) / (SR / 2))
    return signal.lfilter(b, a, sig)


def hp(sig, fc):
    b, a = signal.butter(2, fc / (SR / 2), "high")
    return signal.lfilter(b, a, sig)


def env(d, a=0.004, r=0.05, decay=None):
    x = tt(d)
    e = np.minimum(1, x / a) * np.minimum(1, (d - x) / r)
    return e * np.exp(-x * decay) if decay else e


def pulse(f, d, duty=0.5):
    return lp(np.where((tt(d) * f) % 1 < duty, 1.0, -1.0), 7000)


def saw(f, d):
    return lp(2 * ((tt(d) * f) % 1) - 1, 6000)


def tri(f, d):
    return 2 * np.abs(2 * ((tt(d) * f) % 1) - 1) - 1


def noise(d):
    return rng.uniform(-1, 1, int(d * SR))


def kick():
    x = tt(0.22)
    return np.sin(2 * np.pi * (45 * x + (140 - 45) / 28 * (1 - np.exp(-28 * x)))) * np.exp(-x * 16)


def snare():
    x = tt(0.16)
    return (hp(noise(0.16), 1500) * 0.8 + np.sin(2 * np.pi * 190 * x) * 0.5) * np.exp(-x * 26)


def hat(open_=False):
    d = 0.16 if open_ else 0.04
    return hp(noise(d), 7000) * np.exp(-tt(d) * (18 if open_ else 90))


def sweep(d, f0, f1, power=2.0):
    x = tt(d)
    out, step, zi = np.zeros(len(x)), 480, np.zeros(2)
    src = noise(d)
    for i in range(0, len(x), step):
        fc = f0 + (f1 - f0) * (i / len(x)) ** power
        b, a = signal.butter(2, fc / (SR / 2))
        out[i:i + step], zi = signal.lfilter(b, a, src[i:i + step], zi=zi)
    return out


def pad(notes, d, bright=1500, a=0.02, r=0.25):
    s = sum(saw(hz(n) * det, d) for n in notes for det in (0.996, 1.004)) / (2 * len(notes))
    return lp(s, bright) * env(d, a, r)


def bass(m, d=0.22):
    return (tri(hz(m), d) * 0.8 + pulse(hz(m), d, 0.5) * 0.2) * env(d, 0.003, 0.04, 6)


def lead(m, d=0.21, duty=0.25):
    x = tt(d)
    f = hz(m) * (1 + 0.004 * np.sin(2 * np.pi * 6 * x))
    return lp(np.where((np.cumsum(f) / SR) % 1 < duty, 1.0, -1.0), 7000) * env(d, 0.003, 0.05, 5)


def arp(m, d=0.11):
    return pulse(hz(m), d, 0.125) * env(d, 0.002, 0.03, 16)


# ------------------------------------------------------------------ the music
CH = {"Am": (45, [57, 60, 64]), "F": (41, [57, 60, 65]), "C": (48, [55, 60, 64]), "G": (43, [55, 59, 62])}
BARS = {"a": ("Am", "F"), "b": ("C", "G"), "c": ("Am", "F"), "d": ("F", "G")}
LEAD = {"a": [69, 72, 76, None, 77, 76, 72, None], "b": [76, 79, None, 76, 74, None, 79, 83],
        "c": [81, None, 76, 72, 77, None, 72, 69], "d": [77, 81, 84, None, 79, 83, 86, None]}
ORDER = ["a", "b", "c", "b", "a", "b", "d"]        # one bar every two seconds from 2 s; the games start on bars 2, 4 and 6
music_gain = 0.8

x = tt(2.0)                                         # 0-2 s: the shelf at rest. A chord opens, a clock of hats.
put(pad([57, 64, 69, 72], 2.0, 1100, a=0.5, r=0.02) * (0.5 + 0.5 * x / 2.0), 0.0, 0.60 * music_gain)
for k in range(8):
    put(hat(), k * 0.25, (0.09 + 0.012 * k) * music_gain, pan=0.25 if k % 2 else -0.25)
put(sweep(0.9, 500, 7000, 2.4) * (tt(0.9) / 0.9) ** 2, 1.1, 0.10 * music_gain)

for slot, bar in enumerate(ORDER, start=1):
    t0 = slot * 2.0
    full = slot >= 2
    for half, name in enumerate(BARS[bar]):
        root, tones = CH[name]
        th = t0 + half
        put(pad(tones, 1.0, 1500 if full else 1100, a=0.01, r=0.12), th, 0.13 * music_gain)
        for e in range(4):                                  # bass in eighths, octave on the off-beat
            put(bass(root + (12 if e % 2 else 0)), th + e * 0.25, 0.42 * music_gain)
        if slot in (1, 7):                                  # the shelf: sixteenths on top
            for s in range(8):
                put(arp(tones[(s * 2) % 3] + 24 if s % 4 == 3 else tones[s % 3] + 12), th + s * 0.125,
                    0.085 * music_gain, pan=0.5 if s % 2 else -0.5)
    for b in range(4):
        tb = t0 + b * 0.5
        if full or b in (0, 2):
            put(kick(), tb, 0.62 * music_gain)
        if full and b in (1, 3):
            put(snare(), tb, 0.30 * music_gain)
        put(hat(), tb + 0.25, (0.10 if full else 0.07) * music_gain, pan=0.3)
        if full:
            put(hat(), tb + 0.125, 0.045 * music_gain, pan=-0.3)
            put(hat(), tb + 0.375, 0.045 * music_gain, pan=-0.3)
    for e, m in enumerate(LEAD[bar]):
        if m:
            put(lead(m), t0 + e * 0.25, 0.16 * music_gain, pan=-0.12)
            put(lead(m) * 0.35, t0 + e * 0.25 + 0.1875, 0.16 * music_gain, pan=0.45)     # a short echo
put(hat(True), 2.0, 0.16 * music_gain)

put(sweep(1.0, 400, 8000, 2.6) * (tt(1.0) / 1.0) ** 2.2, 15.0, 0.11 * music_gain)        # 15-16 s: the climb
for k in range(4):
    put(snare(), 15.5 + k * 0.125, (0.10 + 0.05 * k) * music_gain)

x = tt(2.5)                                         # 16 s: the last chord, C major, left to ring
final = sum(saw(hz(n) * det, 2.5) for n in (48, 55, 60, 64, 67, 72) for det in (0.996, 1.004)) / 6
put(lp(final, 2600) * np.exp(-x * 1.25) * env(2.5, 0.004, 0.5), 16.0, 0.42 * music_gain)
put(kick(), 16.0, 0.75 * music_gain)
put(tri(hz(36), 1.6) * np.exp(-tt(1.6) * 2.2), 16.0, 0.45 * music_gain)
put(hp(noise(1.8), 5200) * np.exp(-tt(1.8) * 3.0), 16.0, 0.16 * music_gain)
for k, m in enumerate([72, 76, 79, 84, 88, 91]):
    put(lead(m, 0.5) * np.exp(-tt(0.5) * 3), 16.0 + k * 0.125, (0.13 - 0.012 * k) * music_gain, pan=(-0.4, 0.4)[k % 2])

# ------------------------------------------------------------------ the effects, on the picture's moments
x = tt(0.07)                                        # a plastic button
click = (hp(noise(0.07), 2200) * np.exp(-x * 160) * 0.8 + np.sin(2 * np.pi * 1700 * x) * np.exp(-x * 110) * 0.5
         + np.sin(2 * np.pi * 190 * x) * np.exp(-x * 60) * 0.7)


def blip(k=1.0):                                    # two rising notes
    return np.concatenate([pulse(880 * k, 0.045, 0.25), pulse(1320 * k, 0.06, 0.25)]) * env(0.105, 0.002, 0.04)


x = tt(0.13)                                        # coarse noise, short: a cut
crunch = np.repeat(noise(0.13)[::12], 12)[:len(x)] * np.exp(-x * 30)
x = tt(0.26)                                        # a soft pluck: the row comes to rest
pick = sum(np.sin(2 * np.pi * hz(m) * x) for m in (72, 79, 84)) / 3 * np.exp(-x * 14)

for n, t in enumerate((1.0, 2.0, 3.0)):
    put(click, t + .03, 0.22, pan=-.15 + n * .1)
    put(blip(.9 + n * .12), t + .27, 0.09)
for t in (4.0, 8.0, 12.0):
    put(crunch, t, 0.10)
for k in range(6):
    put(click, 16.03 + k * .066, 0.11 + k * .012, pan=-.3 + k * .12)
put(pick, 16.45, 0.12, pan=.2)

fade = np.minimum(1, (TOTAL - np.arange(N) / SR) / 0.6)[:, None]       # out over the last 0.6 s
out = bus * fade
out *= 0.85 / np.max(np.abs(out))
with wave.open(sys.argv[1], "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((np.clip(out, -1, 1) * 32767).astype("<i2").tobytes())
print("sound", sys.argv[1], TOTAL, "s")
