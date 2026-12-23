"""FIREPLACE : fabrique les sons (fichiers WAV dans Fireplace/Sounds).

    python3 fireplace/tools/sounds.py

Tout est calculé : aucun échantillon venu d'ailleurs.

- fire.wav     le feu, 32 secondes qui se rejouent sans couture (le début enchaîne exactement sur la fin)
- crackle1..3  une gerbe de craquements, quand on attise le feu
- purr.wav     le ronronnement, une respiration entière qui se rejoue sans couture
"""
import os
import wave

import numpy as np

RATE = 32000
OUT = os.path.join(os.path.dirname(__file__), "..", "Fireplace", "Sounds")


def save(name, samples, peak=0.9):
    samples = np.asarray(samples, dtype=np.float64)
    top = np.max(np.abs(samples)) or 1.0
    data = (samples / top * peak * 32767).astype("<i2")
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())


def shaped_noise(n, rng, gain):
    """Du bruit dont on choisit le timbre fréquence par fréquence. Fabriqué par transformée de Fourier,
    il est périodique : rejoué en boucle, on n'entend pas la couture."""
    spectrum = np.fft.rfft(rng.standard_normal(n))
    freqs = np.fft.rfftfreq(n, 1 / RATE)
    spectrum *= gain(np.maximum(freqs, 1.0))
    return np.fft.irfft(spectrum, n)


def band(freqs, low, high, slope=4):
    """1 entre `low` et `high`, retombe en douceur de chaque côté."""
    return 1 / np.sqrt(1 + (low / freqs) ** (2 * slope)) / np.sqrt(1 + (freqs / high) ** (2 * slope))


def slow(n, rng, period, depth):
    """Une courbe lente et périodique autour de 1, pour faire vivre un niveau sonore."""
    k = max(2, int(round(n / RATE / period)))
    curve = np.zeros(n)
    x = np.arange(n) / n * 2 * np.pi
    for harmonic in range(1, k * 3):
        curve += rng.standard_normal() / harmonic ** 0.6 * np.sin(harmonic * x + rng.uniform(0, 6.28))
    curve /= np.max(np.abs(curve))
    return 1 + depth * curve


def add_wrapped(buffer, start, piece):
    """Pose `piece` dans `buffer` à partir de `start` ; ce qui dépasse la fin revient au début."""
    n = len(buffer)
    index = (start + np.arange(len(piece))) % n
    np.add.at(buffer, index, piece)


def snap(rng, loud):
    """Un craquement : un claquement très bref, plus ou moins aigu, suivi d'une courte résonance du bois."""
    length = int(RATE * rng.uniform(0.004, 0.022))
    x = np.arange(length) / RATE
    tone = rng.uniform(900, 6500)
    click = rng.standard_normal(length) * np.exp(-x / rng.uniform(0.0006, 0.0035))
    ring = np.sin(2 * np.pi * tone * x + rng.uniform(0, 6.28)) * np.exp(-x / rng.uniform(0.001, 0.004))
    piece = click * 0.7 + ring * 0.6
    piece[: min(6, length)] *= np.linspace(0, 1, min(6, length))
    return piece * loud


def pop(rng, loud):
    """Une bûche qui éclate : un coup plus sourd, puis quelques craquements qui suivent."""
    length = int(RATE * rng.uniform(0.05, 0.11))
    x = np.arange(length) / RATE
    low = rng.uniform(140, 420)
    thump = np.sin(2 * np.pi * low * x * (1 - 0.3 * x / x[-1])) * np.exp(-x / rng.uniform(0.012, 0.03))
    crack = rng.standard_normal(length) * np.exp(-x / 0.004)
    piece = thump * 0.8 + crack * 0.9
    piece[:8] *= np.linspace(0, 1, 8)
    return piece * loud


def fire(seconds=32, seed=7):
    rng = np.random.default_rng(seed)
    n = int(seconds * RATE)
    # Le souffle du feu : grave, large, qui enfle et retombe.
    rumble = shaped_noise(n, rng, lambda f: band(f, 45, 260, 2) / f ** 0.5)
    rumble /= np.std(rumble)
    rumble *= slow(n, rng, 2.5, 0.45)
    # Le sifflement de la sève et de l'air : aigu, très discret, qui frémit.
    hiss = shaped_noise(n, rng, lambda f: band(f, 1800, 7000, 2))
    hiss /= np.std(hiss)
    hiss *= slow(n, rng, 0.7, 0.6) ** 2
    # Le corps du feu, entre les deux.
    body = shaped_noise(n, rng, lambda f: band(f, 300, 1500, 1) / f ** 0.3)
    body /= np.std(body)
    body *= slow(n, rng, 1.3, 0.4)
    bed = rumble * 0.50 + body * 0.20 + hiss * 0.055

    # Les craquements : ils arrivent par grappes, jamais régulièrement.
    crackle = np.zeros(n)
    clock = 0.0
    while clock < seconds:
        clock += rng.exponential(0.42)
        cluster = int(rng.geometric(0.42))
        at = clock
        for _ in range(cluster):
            loud = min(rng.pareto(2.2) * 0.22 + 0.05, 1.0)
            add_wrapped(crackle, int(at * RATE) % n, snap(rng, loud))
            at += rng.exponential(0.035)
    # De temps en temps une bûche éclate.
    clock = 0.0
    while clock < seconds:
        clock += rng.uniform(2.5, 6.5)
        add_wrapped(crackle, int(clock * RATE) % n, pop(rng, rng.uniform(0.55, 1.0)))
        for _ in range(int(rng.integers(2, 6))):
            add_wrapped(crackle, int((clock + rng.uniform(0.02, 0.25)) * RATE) % n, snap(rng, rng.uniform(0.15, 0.5)))
    return bed * 0.20 + crackle


def crackle_burst(seed):
    """Quand on attise le feu : une gerbe serrée de craquements qui s'espace en une seconde."""
    rng = np.random.default_rng(seed)
    n = int(1.5 * RATE)
    out = np.zeros(n + RATE // 4)
    first = pop(rng, 0.9)
    out[: len(first)] += first
    at = 0.02
    gap = 0.012
    while at < 1.3:
        piece = snap(rng, rng.uniform(0.2, 0.8) * np.exp(-at * 1.6))
        start = int(at * RATE)
        out[start:start + len(piece)] += piece
        at += rng.exponential(gap)
        gap *= 1.16
    whoosh = shaped_noise(len(out), rng, lambda f: band(f, 250, 2200, 1))
    x = np.arange(len(out)) / RATE
    whoosh *= np.minimum(1, x / 0.05) * np.exp(-x / 0.35)
    out += whoosh / np.max(np.abs(whoosh)) * 0.16
    out[-RATE // 10:] *= np.linspace(1, 0, RATE // 10)
    return out


def purr(seed=3):
    """Le ronronnement : de courtes bouffées graves, 26 par seconde quand le chat inspire, 22 quand il expire."""
    rng = np.random.default_rng(seed)
    breath_in, breath_out = 1.15, 1.45
    n = int((breath_in + breath_out) * RATE)
    x = np.arange(n) / RATE
    inhale = x < breath_in
    rate = np.where(inhale, 26.0, 22.0)
    phase = np.cumsum(rate) / RATE
    # Chaque bouffée : une attaque nette et une retombée, comme un petit moteur.
    beat = phase % 1.0
    pulse = np.exp(-beat * 5.5) * np.minimum(1, beat / 0.04)
    # Un grave qu'un haut-parleur de téléphone sait rendre, et un peu de souffle par-dessus.
    grain = shaped_noise(n, rng, lambda f: band(f, 110, 520, 2) / f ** 0.4)
    grain /= np.std(grain)
    tone = np.sin(2 * np.pi * np.cumsum(rate * 6) / RATE) * 0.9 + np.sin(2 * np.pi * np.cumsum(rate * 9) / RATE) * 0.5
    air = shaped_noise(n, rng, lambda f: band(f, 700, 2600, 1))
    air /= np.std(air)
    # Plus fort à l'inspiration, un creux entre les deux temps de la respiration.
    swell = np.where(inhale, 0.85 + 0.15 * np.sin(np.pi * x / breath_in), 0.62 + 0.14 * np.sin(np.pi * (x - breath_in) / breath_out))
    edge = np.minimum(1, np.minimum(np.abs(x - breath_in), np.minimum(x, x[-1] - x)) / 0.05)
    swell = swell * (0.55 + 0.45 * edge)
    return (grain * 0.55 + tone * 0.30 + air * 0.05) * pulse * swell


def main():
    save("fire", fire(), peak=0.92)
    for i in range(3):
        save("crackle%d" % (i + 1), crackle_burst(40 + i), peak=0.8)
    save("purr", purr(), peak=0.7)
    for name in sorted(os.listdir(OUT)):
        print(name, os.path.getsize(os.path.join(OUT, name)) // 1024, "ko")


if __name__ == "__main__":
    main()
