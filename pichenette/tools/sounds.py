"""PICHENETTE : fabrique les sons du jeu (aucun fichier externe, tout est synthétisé).

python3 pichenette/tools/sounds.py  ->  pichenette/Pichenette/Sounds/*.wav
"""
import os
import wave

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Pichenette", "Sounds")
rng = np.random.default_rng(5)


def save(name, signal, peak=0.9):
    signal = signal / (np.max(np.abs(signal)) + 1e-9) * peak
    data = (signal * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())


def t(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def noise(n):
    return rng.standard_normal(n)


def band(x, low, high):
    """Ne garde que les fréquences entre `low` et `high` (en Hz)."""
    spectrum = np.fft.rfft(x)
    freq = np.fft.rfftfreq(len(x), 1 / RATE)
    keep = np.exp(-0.5 * ((np.log(np.maximum(freq, 1)) - np.log(np.sqrt(low * high))) / (np.log(high / low) / 2.2)) ** 2)
    return np.fft.irfft(spectrum * keep, len(x))


def sweep(x, start, end, curve=1.0):
    """Une note qui glisse de `start` à `end` Hz."""
    freq = start + (end - start) * (x / x[-1]) ** curve
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE)


def note(freq, seconds, decay):
    x = t(seconds)
    tone = np.sin(2 * np.pi * freq * x) + 0.35 * np.sin(2 * np.pi * 2 * freq * x) + 0.12 * np.sin(2 * np.pi * 3 * freq * x)
    return tone * np.exp(-x * decay) * np.minimum(1, x * 400)


def tap():
    """Un bouton : un petit clic rond."""
    x = t(0.08)
    return np.sin(2 * np.pi * 820 * x) * np.exp(-x * 70) + 0.3 * np.sin(2 * np.pi * 1640 * x) * np.exp(-x * 100)


def thump():
    """Le coup sur le coussin : un grave qui tombe, avec un claquement au début."""
    x = t(0.38)
    low = sweep(x, 170, 48, 0.5) * np.exp(-x * 13)
    crack = band(noise(len(x)), 900, 5000) * np.exp(-x * 90) * 0.6
    return low + crack


def rise():
    """Le compteur monte : un sifflement qui grimpe, avec un peu de souffle."""
    x = t(1.9)
    env = np.minimum(1, x * 14) * np.exp(-x * 1.1)
    whistle = sweep(x, 260, 1900, 0.55) + 0.3 * sweep(x, 520, 3800, 0.55)
    air = band(noise(len(x)), 900, 5000) * 0.25
    return (whistle * 0.5 + air) * env


def tick():
    """Un rang franchi."""
    x = t(0.07)
    return np.sin(2 * np.pi * 1480 * x) * np.exp(-x * 75)


def ding():
    """Le compteur s'arrête : deux notes de carillon."""
    out = np.zeros(int(RATE * 1.3))
    for start, freq in ((0.0, 880.0), (0.13, 1318.5)):
        n = note(freq, 1.1, 5)
        i = int(start * RATE)
        out[i:i + len(n)] += n
    return out


def bell():
    """La cloche de la machine : un coup franc, des harmoniques qui ne tombent pas juste, une longue résonance."""
    x = t(2.2)
    out = np.zeros(len(x))
    for ratio, level, decay in ((1.0, 1.0, 2.2), (2.0, 0.6, 2.8), (2.76, 0.45, 3.4), (4.07, 0.3, 4.5), (5.4, 0.2, 6), (6.8, 0.12, 8)):
        out += level * np.sin(2 * np.pi * 620 * ratio * x) * np.exp(-x * decay)
    clang = band(noise(len(x)), 2500, 9000) * np.exp(-x * 60) * 0.5
    return (out + clang) * np.minimum(1, x * 900)


def record():
    """Record battu : un arpège qui monte et un accord qui reste."""
    out = np.zeros(int(RATE * 2.0))
    for start, freq, seconds in ((0.0, 523.25, 0.5), (0.11, 659.25, 0.5), (0.22, 783.99, 0.5), (0.33, 1046.5, 1.6),
                                 (0.33, 659.25, 1.6), (0.33, 783.99, 1.6)):
        n = note(freq, seconds, 3.2 if seconds > 1 else 7)
        i = int(start * RATE)
        out[i:i + len(n)] += n * (0.6 if start == 0.33 and freq < 1000 else 1)
    return out


def fizz():
    """Pétard mouillé : un pschitt qui retombe."""
    x = t(0.45)
    return band(noise(len(x)), 1500, 7000) * np.exp(-x * 9) * np.minimum(1, x * 60) + sweep(x, 420, 150) * np.exp(-x * 10) * 0.35


def drop():
    """Le bouton de la borne : le loquet claque, puis la poire tombe et se tend au bout de son bras."""
    x = t(0.62)
    out = (band(noise(len(x)), 1800, 7000) * np.exp(-x * 120) + 0.5 * np.sin(2 * np.pi * 1150 * x) * np.exp(-x * 60)) * 0.8
    y = t(0.32)
    thud = sweep(y, 120, 55, 0.5) * np.exp(-y * 16) + band(noise(len(y)), 300, 1500) * np.exp(-y * 50) * 0.4
    i = int(0.28 * RATE)
    out[i:i + len(thud)] += thud
    return out


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for name, make in (("tap", tap), ("thump", thump), ("rise", rise), ("tick", tick), ("ding", ding),
                       ("bell", bell), ("record", record), ("fizz", fizz), ("drop", drop)):
        save(name, make(), 0.6 if name == "tick" else 0.9)
        print("ok", name)
