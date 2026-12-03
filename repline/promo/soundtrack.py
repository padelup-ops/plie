"""Repline's promo music, made from nothing but numpy: no sample, no loop, no third-party recording.
A pulse at 120 beats a minute that restarts on every cut of promo.html, a pad, a bass, a plucked
line, and a hit with its riser on each cut. Writes a 16-bit stereo WAV.

    python3 soundtrack.py out/music.wav
"""
import sys
import wave
import numpy as np

SR = 44100
DUR = 30.0
CUTS = [3.2, 6.7, 10.0, 13.2, 15.7, 18.2, 21.0, 23.4, 26.4]     # the same as promo.html
N = int(SR * DUR)
rng = np.random.default_rng(7)
L = np.zeros(N)
R = np.zeros(N)


def add(sig, at, gain=1.0, pan=0.0):
    i = int(at * SR)
    if i >= N or i < 0:
        return
    sig = sig[: N - i] * gain
    L[i:i + len(sig)] += sig * (1 - max(0, pan))
    R[i:i + len(sig)] += sig * (1 + min(0, pan))


def tt(d):
    return np.arange(int(d * SR)) / SR


def lowpass(x, hz, order=2):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) / (1 + (f / hz) ** (2 * order)), len(x))


def highpass(x, hz, order=2):
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = (f / hz) ** (2 * order)
    return np.fft.irfft(np.fft.rfft(x) * g / (1 + g), len(x))


def hz(note):                       # MIDI note to frequency
    return 440.0 * 2 ** ((note - 69) / 12)


def kick(g=1.0):
    t = tt(0.32)
    f = 46 + 110 * np.exp(-t * 38)
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 11)
    return (s + 0.25 * np.exp(-t * 400) * rng.standard_normal(len(t))) * g


def clap():
    t = tt(0.22)
    n = highpass(lowpass(rng.standard_normal(len(t)), 5200), 900)
    env = sum(np.exp(-np.maximum(0, t - d) * 60) * (t >= d) for d in (0, 0.011, 0.023)) / 3 + 0.35 * np.exp(-t * 22)
    return n * env


def hat(open_=False):
    t = tt(0.16 if open_ else 0.05)
    return highpass(rng.standard_normal(len(t)), 7500) * np.exp(-t * (26 if open_ else 95))


def pluck(note, d=0.28):
    t = tt(d)
    f = hz(note)
    s = sum(np.sin(2 * np.pi * f * k * t) / k ** 1.4 * np.exp(-t * (7 + 5 * k)) for k in range(1, 7))
    return s * np.minimum(1, t * 400)


def pad(notes, d):
    t = tt(d)
    s = np.zeros(len(t))
    for n in notes:
        for det in (-0.06, 0.0, 0.07):
            f = hz(n + det)
            s += sum(np.sin(2 * np.pi * f * k * t + rng.uniform(0, 6.28)) / k ** 2 for k in (1, 2, 3, 4))
    env = np.minimum(1, t / 0.5) * np.minimum(1, (d - t) / 0.35)
    return lowpass(s, 1400) * env / len(notes)


def bass(note, d):
    t = tt(d)
    f = hz(note)
    s = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t) + 0.12 * np.sin(2 * np.pi * 3 * f * t)
    return s * np.minimum(1, t * 120) * np.exp(-t * 5.5)


def riser(d=0.5):
    t = tt(d)
    n = rng.standard_normal(len(t))
    out = np.zeros(len(t))
    # a noise band that climbs: eight slices, each brighter than the last
    k = len(t) // 8
    for i in range(8):
        seg = slice(i * k, len(t) if i == 7 else (i + 1) * k)
        out[seg] = highpass(lowpass(n, 900 + 1300 * i), 300 + 500 * i)[seg]
    return out * (t / d) ** 2.2


def impact():
    t = tt(1.1)
    boom = np.sin(2 * np.pi * np.cumsum(38 + 60 * np.exp(-t * 14)) / SR) * np.exp(-t * 4.2)
    air = lowpass(rng.standard_normal(len(t)), 3000) * np.exp(-t * 9) * 0.5
    return boom + air


def ping(note, d=1.2):
    t = tt(d)
    f = hz(note)
    return (np.sin(2 * np.pi * f * t) + 0.4 * np.sin(2 * np.pi * 2.01 * f * t) + 0.2 * np.sin(2 * np.pi * 3.02 * f * t)) * np.exp(-t * 4) * np.minimum(1, t * 600)


# ---- harmony: A minor, F, C, G — one chord per section
CHORDS = [
    (45, [57, 60, 64, 67]),      # Am7
    (41, [57, 60, 65, 69]),      # F
    (48, [55, 60, 64, 67]),      # C
    (43, [55, 59, 62, 67]),      # G
]
sections = [0.0] + CUTS + [DUR]
BEAT = 0.5

# intro (0 - 3.2 s): the pad opens, a tone climbs with the line, a bell where the dot lands
add(pad(CHORDS[0][1], 3.6), 0.0, 0.16)
t = tt(1.15)
climb = np.sin(2 * np.pi * np.cumsum(220 * 2 ** (t / 1.15 * 1.585)) / SR) * (t / 1.15) ** 1.5 * np.minimum(1, (1.15 - t) * 30)
add(lowpass(climb, 2500), 0.15, 0.10)
add(ping(81), 1.15, 0.22, -0.2)
add(ping(88, 0.9), 1.3, 0.10, 0.3)
for a, n in ((0.5, 57), (0.95, 60), (1.3, 64)):
    add(pluck(n + 12, 0.5), a, 0.16)

for si in range(1, len(sections) - 1):
    a, b = sections[si], sections[si + 1]
    d = b - a
    root, notes = CHORDS[(si - 1) % 4]
    quiet = abs(a - 23.4) < 0.01                 # "no subscription": the drums step back
    last = abs(a - 26.4) < 0.01
    level = min(1.0, 0.55 + 0.08 * si)
    add(pad(notes, d + 0.3), a, 0.15 if not quiet else 0.2)
    add(impact(), a, 0.5 if not last else 0.62)
    if a > 3.3:
        add(riser(0.5), a - 0.5, 0.11)
    if quiet:
        add(riser(0.4), 24.2, 0.10)                              # the line that strikes the subscription out
        add(impact(), 24.6, 0.6); add(kick(), 24.6, 0.7)         # "Pay once."
        add(ping(76), 24.6, 0.2); add(ping(83, 1.0), 25.1, 0.12, 0.3)
        for k in range(int(d / BEAT)):
            add(bass(root, 0.45), a + k * BEAT, 0.20)
        continue
    nb = int(np.floor((d - 0.12) / (BEAT / 2)))                 # eighth notes that fit before the riser
    for k in range(nb):
        tk = a + k * BEAT / 2
        if k % 2 == 0:
            add(kick(), tk, 0.62 * level)
            add(bass(root, 0.24), tk + 0.02, 0.22)
        else:
            add(bass(root + (12 if k % 4 == 3 else 0), 0.22), tk, 0.26)
            add(hat(open_=(k % 8 == 7)), tk, 0.10 * level, 0.25)
        if si >= 2 and k % 4 == 2:
            add(clap(), tk, 0.30 * level, -0.1)
    if si >= 2:
        for k in range(int(np.floor((d - 0.1) / (BEAT / 4)))):   # sixteenth hats
            add(hat(), a + k * BEAT / 4, 0.035 * level, 0.3 if k % 2 else -0.3)
    seq = [0, 1, 2, 3, 2, 1, 3, 2]
    for k in range(int(np.floor((d - 0.1) / (BEAT / 2)))):
        n = notes[seq[k % 8]] + 12
        add(pluck(n), a + k * BEAT / 2, 0.11 * level, 0.35 if k % 2 else -0.35)
        add(pluck(n, 0.2), a + k * BEAT / 2 + BEAT * 0.75, 0.035 * level, -0.35 if k % 2 else 0.35)   # an echo
    if last:
        add(impact(), 27.5, 0.6); add(ping(81), 27.5, 0.24); add(ping(88, 1.4), 27.5, 0.12, 0.3)      # the price lands

mix = np.stack([L, R])
mix = highpass(mix[0], 28), highpass(mix[1], 28)
mix = np.stack(mix)
mix = np.tanh(mix * 1.5) / np.tanh(1.5)                          # a soft ceiling instead of clipping
t = np.arange(N) / SR
mix *= np.minimum(1, t / 0.05) * np.minimum(1, np.maximum(0, (DUR - t) / 1.6))
mix *= 0.89 / np.max(np.abs(mix))
with wave.open(sys.argv[1], 'wb') as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((mix.T * 32767).astype('<i2').tobytes())
print('wrote', sys.argv[1], 'peak', float(np.max(np.abs(mix))), 'rms', float(np.sqrt(np.mean(mix ** 2))))
