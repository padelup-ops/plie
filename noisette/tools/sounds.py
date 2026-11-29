"""NOISETTE : fabrique les sons du jeu (aucun fichier externe, tout est synthétisé).

python3 noisette/tools/sounds.py  ->  noisette/Noisette/Sounds/*.wav
"""
import os
import wave

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Noisette", "Sounds")
rng = np.random.default_rng(7)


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


def lowpass(x, alpha):
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += alpha * (v - acc)
        y[i] = acc
    return y


def tap():
    x = t(0.09)
    return np.sin(2 * np.pi * 880 * x) * np.exp(-x * 60) + 0.3 * np.sin(2 * np.pi * 1760 * x) * np.exp(-x * 90)


def tock():
    """Le beurre cogne le rebord : un choc mat de métal épais."""
    x = t(0.16)
    body = np.sin(2 * np.pi * 190 * x) * np.exp(-x * 34) + 0.5 * np.sin(2 * np.pi * 432 * x) * np.exp(-x * 55)
    click = lowpass(rng.standard_normal(len(x)), 0.35) * np.exp(-x * 220)
    return body + 0.6 * click


def win():
    """Trois notes qui montent, comme un coup de cuillère sur un verre."""
    total = t(1.3)
    out = np.zeros(len(total))
    for k, freq in enumerate([783.99, 987.77, 1318.51]):
        start = int(RATE * 0.13 * k)
        x = t(1.3 - 0.13 * k)
        note = (np.sin(2 * np.pi * freq * x) + 0.35 * np.sin(2 * np.pi * freq * 2.01 * x) + 0.12 * np.sin(2 * np.pi * freq * 3.02 * x)) * np.exp(-x * 4.2)
        note *= np.minimum(1, x / 0.004)
        out[start:start + len(note)] += note
    return out


def loop(signal, fade=0.12):
    """Fond la fin dans le début : la boucle tourne sans couture."""
    n = int(RATE * fade)
    ramp = np.linspace(0, 1, n)
    signal[:n] = signal[:n] * ramp + signal[-n:] * (1 - ramp)
    return signal[:-n]


def sizzle():
    """Le beurre qui fond et grésille : un souffle aigu, des crépitements secs et de petites bulles qui éclatent."""
    n = int(RATE * 4.2)
    noise = rng.standard_normal(n)
    hiss = noise - lowpass(noise, 0.3)
    swell = 0.7 + 0.3 * np.sin(2 * np.pi * np.arange(n) / n * 5) * np.sin(2 * np.pi * np.arange(n) / n * 13)
    out = hiss * swell * 0.55
    for _ in range(520):
        at = int(rng.integers(0, n))
        length = int(rng.integers(30, 240))
        crack = rng.standard_normal(length) * np.exp(-np.arange(length) / (length / 5)) * rng.uniform(0.7, 2.6)
        out[(at + np.arange(length)) % n] += crack
    for _ in range(90):
        at = int(rng.integers(0, n))
        length = int(rng.integers(900, 2200))
        x = np.arange(length) / RATE
        start = rng.uniform(260, 520)
        blup = np.sin(2 * np.pi * (start * x + 0.5 * rng.uniform(9000, 22000) * x * x)) * np.sin(np.pi * np.arange(length) / length) ** 2
        out[(at + np.arange(length)) % n] += blup * rng.uniform(0.5, 1.1)
    return loop(out)


def fire():
    """Le feu du brûleur : un souffle grave et régulier, qui palpite un peu."""
    n = int(RATE * 5.0)
    noise = rng.standard_normal(n)
    low = lowpass(lowpass(noise, 0.035), 0.035)
    mid = lowpass(noise, 0.25) - lowpass(noise, 0.06)
    flutter = lowpass(rng.standard_normal(n), 0.0012)
    flutter = 1 + 0.35 * flutter / (np.max(np.abs(flutter)) + 1e-9)
    out = (low / np.max(np.abs(low)) * 1.0 + mid / np.max(np.abs(mid)) * 0.22) * flutter
    return loop(out, fade=0.3)


def crack():
    """Le chocolat qui fige : un petit craquement sec."""
    x = t(0.12)
    snap = (rng.standard_normal(len(x)) - lowpass(rng.standard_normal(len(x)), 0.4)) * np.exp(-x * 90)
    return snap + 0.5 * np.sin(2 * np.pi * 1900 * x) * np.exp(-x * 120)


def whoosh():
    """Contre-la-montre : la poêle suivante arrive."""
    x = t(0.45)
    noise = rng.standard_normal(len(x))
    sweep = lowpass(noise, 0.12) * np.sin(np.pi * x / 0.45) ** 2
    return sweep + 0.25 * np.sin(2 * np.pi * (300 * x + 900 * x * x)) * np.sin(np.pi * x / 0.45) ** 2


def tick():
    """Un quart de poêle nappé : une petite goutte."""
    x = t(0.11)
    return np.sin(2 * np.pi * (700 * x + 2600 * x * x)) * np.exp(-x * 38)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("tap", tap(), 0.5)
    save("tock", tock(), 0.85)
    save("win", win(), 0.8)
    save("sizzle", sizzle(), 0.85)
    save("fire", fire(), 0.8)
    save("crack", crack(), 0.8)
    save("whoosh", whoosh(), 0.6)
    save("tick", tick(), 0.5)
    for f in sorted(os.listdir(OUT)):
        print(f, os.path.getsize(os.path.join(OUT, f)), "octets")
