"""FIREPLACE : fabrique les sons (fichiers WAV dans Fireplace/Sounds).

    python3 fireplace/tools/sounds.py

Tout est calculé : aucun échantillon venu d'ailleurs.

- fire.wav     le feu, 32 secondes qui se rejouent sans couture (le début enchaîne exactement sur la fin)
- crackle1..3  une gerbe de craquements, quand on attise le feu
- purr.wav     le ronronnement, une respiration entière qui se rejoue sans couture
- musicbox.wav la boîte à musique de Fireplace+ : « Douce nuit » (Franz Gruber, 1818, domaine public), le début et
               la fin du couplet, jouées lame par lame, avec la fin qui ralentit comme un ressort qui se détend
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


def carve(samples):
    """Creuse un son entre 1,1 et 4 kHz, là où claque un doigt. L'app écoute les claquements de doigts (Ears.swift) :
    sans ce creux dans ses propres craquements, elle les prendrait pour eux et le feu s'éteindrait tout seul.
    Le filtre tourne en rond : une boucle reste une boucle."""
    freqs = np.fft.rfftfreq(len(samples), 1 / RATE)
    outside = 1 / (1 + (freqs / 1100) ** 12) + 1 - 1 / (1 + (freqs / 4000) ** 12)
    return np.fft.irfft(np.fft.rfft(samples) * (0.05 + 0.95 * np.clip(outside, 0, 1)), len(samples))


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
    return bed * 0.20 + carve(crackle)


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
    out = carve(out)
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


# ---------------------------------------------------------------- la boîte à musique

SEMITONES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def pitch(name):
    """« G5 » -> sa fréquence (la 4 = 440 Hz)."""
    return 440.0 * 2 ** ((SEMITONES[name[0]] + 12 * (int(name[1:]) - 4) - 9) / 12)


def tine(freq, loud, rng, seconds=3.2):
    """Une lame du peigne : un son presque pur, une pointe métallique très brève à l'attaque (la lame est une barre
    encastrée, son deuxième mode est à 6,27 fois le premier), et une résonance qui dure plus longtemps dans le grave."""
    n = int(seconds * RATE)
    x = np.arange(n) / RATE
    ring = 1.9 * (523.25 / freq) ** 0.45
    out = np.sin(2 * np.pi * (freq - 0.4) * x) * np.exp(-x / ring) * 0.5
    out += np.sin(2 * np.pi * (freq + 0.5) * x + 0.4) * np.exp(-x / (ring * 0.9)) * 0.5
    out += np.sin(2 * np.pi * 2 * freq * x) * np.exp(-x / (ring * 0.30)) * 0.16
    out += np.sin(2 * np.pi * 3 * freq * x) * np.exp(-x / (ring * 0.14)) * 0.05
    if 6.27 * freq < RATE * 0.45:
        out += np.sin(2 * np.pi * 6.27 * freq * x) * np.exp(-x / 0.045) * 0.11
    pluck = rng.standard_normal(n) * np.exp(-x / 0.0016) * 0.10
    out += pluck
    out[:48] *= np.linspace(0, 1, 48)
    out[-RATE // 8:] *= np.linspace(1, 0, RATE // 8)
    return out * loud


def room(samples, mix=0.22):
    """Un peu de bois autour : quatre échos qui se répètent en s'éteignant, comme dans une petite boîte."""
    wet = np.zeros(len(samples))
    for delay_ms, gain in ((29.7, 0.72), (37.1, 0.70), (41.1, 0.68), (43.7, 0.66)):
        d = int(RATE * delay_ms / 1000)
        echo = samples.copy()
        for start in range(d, len(echo), d):
            end = min(start + d, len(echo))
            echo[start:end] += gain * echo[start - d:start - d + (end - start)]
        wet += echo
    wet -= 4 * samples
    return samples + mix * wet / 4


def music_box(seed=11):
    """« Douce nuit » : « Douce nuit, sainte nuit » puis « dors en paix, dors en paix ». Durées en doubles croches."""
    rng = np.random.default_rng(seed)
    melody = [("G5", 3), ("A5", 1), ("G5", 2), ("E5", 6),
              ("G5", 3), ("A5", 1), ("G5", 2), ("E5", 6),
              ("D6", 4), ("D6", 2), ("F6", 3), ("D6", 1), ("B5", 2),
              ("C6", 6), ("E6", 6),
              ("C6", 3), ("G5", 1), ("E5", 2), ("G5", 3), ("F5", 1), ("D5", 2),
              ("C5", 12)]
    # La main gauche : la basse sur le temps, une note de l'accord entre deux.
    bass = [("C4", 6), ("G4", 6), ("C4", 6), ("G4", 6),
            ("G4", 6), ("B4", 6), ("C4", 6), ("G4", 6),
            ("C4", 6), ("G4", 6), ("C4", 4), ("E4", 4), ("G4", 4)]
    step = 0.172   # une double croche : un tempo de berceuse
    total = sum(d for _, d in melody)
    assert total == 72 and sum(d for _, d in bass) == 72, (total, sum(d for _, d in bass))

    def when(tick):
        """Le mécanisme ralentit sur la dernière mesure et demie."""
        slow_from = 54
        if tick <= slow_from:
            return tick * step
        k = tick - slow_from
        return slow_from * step + step * (k + 0.022 * k * k)

    out = np.zeros(int((when(total) + 4.0) * RATE))
    for voice, loud in ((melody, 1.0), (bass, 0.42)):
        tick = 0
        for name, length in voice:
            start = int((0.25 + when(tick) + rng.uniform(-0.006, 0.006)) * RATE)
            note = tine(pitch(name), loud * rng.uniform(0.86, 1.0), rng)
            out[start:start + len(note)] += note[: len(out) - start]
            tick += length
    out = room(out)
    out[-RATE:] *= np.linspace(1, 0, RATE)
    return out


def main():
    save("musicbox", music_box(), peak=0.8)
    save("fire", fire(), peak=0.92)
    for i in range(3):
        save("crackle%d" % (i + 1), crackle_burst(40 + i), peak=0.8)
    save("purr", purr(), peak=0.7)
    for name in sorted(os.listdir(OUT)):
        print(name, os.path.getsize(os.path.join(OUT, name)) // 1024, "ko")


if __name__ == "__main__":
    main()
