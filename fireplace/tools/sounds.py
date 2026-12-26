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


BREATH = 0.042          # le niveau du souffle du feu dans son fichier (pleine échelle = 1)


def save(name, samples, peak=0.9):
    """`peak` : la crête du fichier ; None garde le niveau tel qu'il est (le son est déjà à sa place)."""
    samples = np.asarray(samples, dtype=np.float64)
    top = np.max(np.abs(samples)) or 1.0
    if peak is None:
        assert top <= 0.98, "%s sature : crête %.2f" % (name, top)
        top, peak = 1.0, 1.0
    data = (samples / top * peak * 32767).astype("<i2")
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())


# Quand on écoute les claquements de doigts, le feu sort du haut-parleur à deux doigts du micro et couvre tout. Le
# feu de ces moments-là laisse donc libre une bande étroite, là où un doigt claque le plus fort : l'app y écoute
# (Ears.swift, la bande de garde autour de 1,8 kHz) et n'y entend plus que le doigt, même le son à fond.
GUARD = (1450.0, 2150.0)


def guarded(samples, edge=40.0):
    """Le même son, sans la bande de garde (le fichier tourne en boucle : on la retire d'un bloc, par son spectre)."""
    spectrum = np.fft.rfft(samples)
    freqs = np.fft.rfftfreq(len(samples), 1.0 / RATE)
    low, high = GUARD
    keep = np.ones(len(freqs))
    keep[(freqs >= low) & (freqs <= high)] = 0.0
    rise = (freqs > low - edge) & (freqs < low)
    keep[rise] = 0.5 * (1 + np.cos(np.pi * (freqs[rise] - (low - edge)) / edge))
    fall = (freqs > high) & (freqs < high + edge)
    keep[fall] = 0.5 * (1 - np.cos(np.pi * (freqs[fall] - high) / edge))
    return np.fft.irfft(spectrum * keep, len(samples))


# Sans la bande de garde, deux craquements du feu (graine 7) ne sont plus assez couverts par leur escorte : leur
# retombée ressemblerait d'un peu trop près à celle d'un doigt (snap.py --sons, seuils desserrés). On leur en rend une.
MENDED = (2.76, 9.49)


def mended(samples):
    """Le son, avec un petit frère 30 ms après chacun des craquements de MENDED."""
    out = np.array(samples, dtype=np.float64)
    length = int(0.020 * RATE)
    ramp = int(0.002 * RATE)
    window = np.ones(length)
    window[:ramp] = 0.5 * (1 - np.cos(np.pi * np.arange(ramp) / ramp))
    window[-ramp:] = window[:ramp][::-1]
    for time in MENDED:
        start = int((time - 0.006) * RATE)
        later = start + int(0.030 * RATE)
        out[later:later + length] += 0.72 * samples[start:start + length] * window
    return out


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


def coloured(n, rng, low, high, slope=2):
    """Un bruit très court, dans une bande de fréquences : le bois qui craque n'a pas de note, c'est du bruit."""
    spectrum = np.fft.rfft(rng.standard_normal(n))
    freqs = np.maximum(np.fft.rfftfreq(n, 1 / RATE), 1.0)
    noise = np.fft.irfft(spectrum * band(freqs, low, high, slope), n)
    return noise / (np.max(np.abs(noise)) or 1.0)


def tick(rng, loud):
    """Un craquement : une fibre de bois qui cède. Quelques millisecondes d'un bruit sec et large, du « toc » mat
    au « tic » aigu, sans aucune note."""
    length = int(RATE * rng.uniform(0.008, 0.024))
    x = np.arange(length) / RATE
    centre = 10 ** rng.uniform(np.log10(1400), np.log10(6500))
    piece = coloured(length, rng, centre / 2.0, min(centre * 2.4, 14000)) * np.exp(-x / rng.uniform(0.0005, 0.0030))
    piece[:4] *= np.linspace(0, 1, 4)
    return piece * loud


def pop(rng, loud):
    """Une bûche qui éclate : un coup sec, avec un peu de corps. Le corps est un bruit sourd de quelques
    millisecondes, pas une note : un grave qui tient et qui descend sonne comme un tambour, pas comme du bois."""
    length = int(RATE * rng.uniform(0.035, 0.070))
    x = np.arange(length) / RATE
    body = coloured(length, rng, 280, 1500, 1) * np.exp(-x / rng.uniform(0.004, 0.009))
    crack = coloured(length, rng, 1500, 9000, 1) * np.exp(-x / rng.uniform(0.0015, 0.0040))
    piece = body * 0.55 + crack
    piece[:6] *= np.linspace(0, 1, 6)
    return piece * loud


def escorted(piece, rng):
    """Un craquement n'arrive jamais seul : un plus petit, fait du même bruit, le précède ou le suit de trois
    centièmes de seconde, comme dans un vrai feu où le bois cède par petites grappes.

    C'est aussi ce qui empêche l'app de prendre ses propres craquements pour un claquement de doigts (Ears.swift,
    tools/snap.py) : un doigt qui claque arrive d'un coup et retombe aussitôt, sans rien d'autre entre 22 et 44 ms
    avant ni après. Avec son compagnon, aucun craquement n'a ces deux silences, quel que soit le haut-parleur.
    Rend le son et le nombre d'échantillons dont son craquement principal est retardé."""
    gap = int(RATE * rng.uniform(0.027, 0.037))
    out = np.zeros(gap + len(piece))
    if rng.random() < 0.5:
        out[:len(piece)] += piece * rng.uniform(0.42, 0.60)     # le petit d'abord
        out[gap:] += piece
        return out, gap
    out[:len(piece)] += piece
    # Plus fort que celui d'avant : le détecteur tolère après un doigt (1/3,5 du sommet) bien plus qu'avant (1/8).
    out[gap:] += piece * rng.uniform(0.62, 0.80)                # le petit ensuite
    return out, 0


def fire(seconds=32, seed=7, crack=2.0):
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
            piece, late = escorted(tick(rng, loud), rng)
            add_wrapped(crackle, (int(at * RATE) - late) % n, piece)
            # Jamais deux au même instant : ils s'ajouteraient en un seul craquement plus fort que son compagnon.
            at += 0.012 + rng.exponential(0.028)
    # De temps en temps une bûche éclate.
    clock = 0.0
    while clock < seconds:
        clock += rng.uniform(2.5, 6.5)
        piece, late = escorted(pop(rng, rng.uniform(0.55, 1.0)), rng)
        add_wrapped(crackle, (int(clock * RATE) - late) % n, piece)
        for _ in range(int(rng.integers(2, 6))):
            piece, late = escorted(tick(rng, rng.uniform(0.15, 0.5)), rng)
            add_wrapped(crackle, (int((clock + rng.uniform(0.02, 0.25)) * RATE) - late) % n, piece)
    mix = bed * 0.20 + crackle * crack
    # Le niveau se règle sur le souffle, pas sur la crête : c'est lui qu'on entend en continu, et c'est sur lui que
    # l'app guette les claquements de doigts. Il reste celui de la version 1.0, quels que soient les craquements.
    frame = RATE // 50
    breath = np.median(np.sqrt((mix[: n // frame * frame].reshape(-1, frame) ** 2).mean(axis=1)))
    return mix * (BREATH / breath)


def crackle_burst(seed):
    """Quand on attise le feu : une gerbe serrée de craquements qui s'espace en une seconde."""
    rng = np.random.default_rng(seed)
    n = int(1.5 * RATE)
    out = np.zeros(n + RATE // 4)
    first, _ = escorted(pop(rng, 0.9), rng)
    out[: len(first)] += first
    at = 0.05
    gap = 0.012
    while at < 1.3:
        piece, _ = escorted(tick(rng, rng.uniform(0.2, 0.8) * np.exp(-at * 1.6)), rng)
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
    burning = fire()
    save("fire", burning, peak=None)
    # Le feu qu'on joue quand les claquements de doigts sont écoutés.
    save("fire-snap", guarded(mended(guarded(burning))), peak=None)
    for i in range(3):
        save("crackle%d" % (i + 1), crackle_burst(40 + i), peak=0.8)
    save("purr", purr(), peak=0.7)
    for name in sorted(os.listdir(OUT)):
        print(name, os.path.getsize(os.path.join(OUT, name)) // 1024, "ko")


if __name__ == "__main__":
    main()
