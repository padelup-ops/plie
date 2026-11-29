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


def sizzle():
    """Le grésillement : un souffle aigu et des crépitements, en boucle sans couture."""
    seconds = 3.0
    n = int(RATE * seconds)
    noise = rng.standard_normal(n)
    hiss = noise - lowpass(noise, 0.25)
    wobble = 0.75 + 0.25 * np.sin(2 * np.pi * 3 * np.arange(n) / n * 4) * np.sin(2 * np.pi * np.arange(n) / n * 7)
    out = hiss * wobble * 0.5
    for _ in range(260):
        at = rng.integers(0, n)
        length = int(rng.integers(40, 260))
        crack = rng.standard_normal(length) * np.exp(-np.arange(length) / (length / 5)) * rng.uniform(0.6, 2.2)
        idx = (at + np.arange(length)) % n
        out[idx] += crack
    # Fondu croisé entre la fin et le début pour boucler proprement
    fade = int(RATE * 0.08)
    ramp = np.linspace(0, 1, fade)
    out[:fade] = out[:fade] * ramp + out[-fade:] * (1 - ramp)
    return out[:-fade]


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("tap", tap(), 0.5)
    save("tock", tock(), 0.8)
    save("win", win(), 0.8)
    save("sizzle", sizzle(), 0.6)
    for f in sorted(os.listdir(OUT)):
        print(f, os.path.getsize(os.path.join(OUT, f)), "octets")
