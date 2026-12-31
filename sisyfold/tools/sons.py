#!/usr/bin/env python3
"""Fabrique les sons de Sisyfold : une lyre (cordes pincées calculées), le roulement et les chocs de la pierre,
   les grognements de Sisyphe. Rien n'est enregistré ni emprunté : tout est calculé ici, toujours à l'identique.
   python3 sisyfold/tools/sons.py  (demande numpy)"""
import math, pathlib, wave
import numpy as np

SR = 32000
out = pathlib.Path(__file__).resolve().parent.parent / "Sisyfold" / "Sounds"
out.mkdir(parents=True, exist_ok=True)

# Le mode dorien des Grecs (mi, fa, sol, la, si, do, ré), accordé sur le la à 440 Hz.
NOTE = {"D3": 146.83, "E3": 164.81, "A3": 220.0, "B3": 246.94, "C4": 261.63, "D4": 293.66, "E4": 329.63, "F4": 349.23, "G4": 392.0,
        "A4": 440.0, "B4": 493.88, "C5": 523.25, "D5": 587.33, "E5": 659.26, "G5": 783.99, "A5": 880.0, "B5": 987.77, "E6": 1318.51}


def save(name, x, peak=0.9):
    x = np.asarray(x, dtype=np.float64)
    top = np.max(np.abs(x))
    if top > 0:
        x = x / top * peak
    with wave.open(str(out / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((x * 32767).astype("<i2").tobytes())
    print(f"{name}.wav : {len(x) / SR:.2f} s")


def pluck(freq, seconds, seed, bright=0.5, damp=0.996):
    """Une corde pincée (Karplus-Strong), calculée période par période."""
    rng = np.random.default_rng(seed)
    n = max(2, int(round(SR / freq)))
    period = rng.uniform(-1, 1, n)
    # Une corde de boyau, pincée au doigt : on adoucit l'attaque.
    for _ in range(int(round((1 - bright) * 6))):
        period = 0.5 * (period + np.roll(period, 1))
    period -= period.mean()
    total = int(seconds * SR)
    y = np.empty(total + n)
    pos = 0
    while pos < total:
        y[pos:pos + n] = period
        period = damp * 0.5 * (period + np.roll(period, 1))
        pos += n
    y = y[:total]
    # Le corps de l'instrument : une attaque douce, une fin sans claquement.
    attack = min(total, int(0.004 * SR))
    y[:attack] *= np.linspace(0, 1, attack)
    tail = min(total, int(0.05 * SR))
    y[-tail:] *= np.linspace(1, 0, tail)
    return y


def lowpass(x, cutoff):
    a = math.exp(-2 * math.pi * cutoff / SR)
    y = np.empty(len(x))
    last = 0.0
    for i, v in enumerate(x):
        last = (1 - a) * v + a * last
        y[i] = last
    return y


def bandpass(x, center, q):
    w = 2 * math.pi * center / SR
    alpha = math.sin(w) / (2 * q)
    b0, b2 = alpha, -alpha
    a0, a1, a2 = 1 + alpha, -2 * math.cos(w), 1 - alpha
    y = np.zeros(len(x))
    x1 = x2 = y1 = y2 = 0.0
    for i, v in enumerate(x):
        o = (b0 * v + b2 * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1 = x1, v
        y2, y1 = y1, o
        y[i] = o
    return y


def env(n, attack, release):
    e = np.ones(n)
    a = max(1, min(n, int(attack * SR)))
    r = max(1, min(n, int(release * SR)))
    e[:a] = np.linspace(0, 1, a)
    e[-r:] *= np.linspace(1, 0, r) ** 1.5
    return e


def tune(notes, seed, bright=0.5, ring=1.6):
    """Une suite de (instant, note, force) jouée sur la lyre."""
    length = int((max(t for t, _, _ in notes) + ring + 0.1) * SR)
    y = np.zeros(length)
    for i, (t, name, force) in enumerate(notes):
        s = pluck(NOTE[name], ring, seed + i, bright) * force
        at = int(t * SR)
        y[at:at + len(s)] += s
    return y


# --- La musique : une mélodie lente sur la lyre, qui se boucle sans couture -------------------------------------------
beat = 0.56
melody = [
    "E4 - G4 A4", "B4 - A4 G4", "A4 - F4 E4", "E4 - - -",
    "B4 - C5 B4", "A4 - G4 A4", "F4 - G4 F4", "E4 - - -",
    "E5 - D5 C5", "B4 - A4 B4", "G4 A4 F4 -", "E4 - - -",
    "A4 - B4 C5", "B4 - G4 E4", "F4 - E4 D4", "E4 - - -",
]
bass = ["E3", "E3", "A3", "E3", "E3", "A3", "D3", "E3", "A3", "E3", "D3", "E3", "A3", "E3", "D3", "E3"]
loop = int(len(melody) * 4 * beat * SR)
music = np.zeros(loop)


def lay(sound, at):
    """Pose un son dans la boucle ; ce qui dépasse la fin revient au début."""
    idx = (int(at * SR) + np.arange(len(sound))) % loop
    np.add.at(music, idx, sound)


seed = 100
for bar, (line, low) in enumerate(zip(melody, bass)):
    start = bar * 4 * beat
    lay(pluck(NOTE[low], 3.6, seed, bright=0.25, damp=0.997) * 0.55, start)
    seed += 1
    # Une quinte au-dessus de la basse, à contretemps, très doucement.
    lay(pluck(NOTE[low] * 1.5, 2.4, seed, bright=0.2) * 0.2, start + 2 * beat)
    seed += 1
    for k, name in enumerate(line.split()):
        if name == "-":
            continue
        # Un rien de retard d'une note à l'autre, comme une main.
        human = 0.012 * math.sin(bar * 1.7 + k * 2.3)
        lay(pluck(NOTE[name], 2.8, seed, bright=0.45) * (0.8 if k == 0 else 0.62), start + k * beat + human)
        seed += 1
music = lowpass(music, 3800)
save("lyre", music, peak=0.6)

# --- Le rocher qui roule : un grondement sourd et des cailloux, en boucle --------------------------------------------
rng = np.random.default_rng(7)
n = 3 * SR
low = lowpass(lowpass(rng.uniform(-1, 1, n + SR), 90), 140)
grit = bandpass(rng.uniform(-1, 1, n + SR), 420, 1.2) * (0.5 + 0.5 * np.sin(np.arange(n + SR) / SR * 2 * math.pi * 7)) ** 2
rock = low / np.max(np.abs(low)) + 0.18 * grit / np.max(np.abs(grit))
# La fin se fond dans le début : la boucle ne s'entend pas.
fade = np.linspace(0, 1, SR)
rock = np.concatenate([rock[SR:n], rock[n:] * (1 - fade) + rock[:SR] * fade])
save("roule", rock, peak=0.85)

# --- Les bruits courts ----------------------------------------------------------------------------------------------
rng = np.random.default_rng(11)

# Un pas dans la poussière.
n = int(0.09 * SR)
save("pas", lowpass(rng.uniform(-1, 1, n), 900) * np.exp(-np.arange(n) / (0.018 * SR)), peak=0.5)

# Il lâche prise : un cri qui tombe, des pierres qui raclent.
n = int(0.55 * SR)
t = np.arange(n) / SR
pitch = 620 * np.exp(-t * 2.6) + 150
voice = np.sin(2 * math.pi * np.cumsum(pitch) / SR) + 0.35 * np.sin(4 * math.pi * np.cumsum(pitch) / SR)
scrape = bandpass(rng.uniform(-1, 1, n), 900, 0.8) * np.exp(-t * 7)
save("chute", (voice * 0.7 + scrape * 0.8) * env(n, 0.01, 0.25), peak=0.8)

# Le rocher cogne le bord : un coup sourd et un craquement.
n = int(0.6 * SR)
t = np.arange(n) / SR
thud = np.sin(2 * math.pi * np.cumsum(46 + 70 * np.exp(-t * 28)) / SR) * np.exp(-t * 9)
crack = lowpass(rng.uniform(-1, 1, n), 2400) * np.exp(-t * 55)
rubble = bandpass(rng.uniform(-1, 1, n), 600, 1.0) * np.exp(-t * 12) * (rng.uniform(0, 1, n) > 0.5)
save("choc", thud + 0.55 * crack + 0.25 * rubble, peak=0.95)

# Sonné : de petites étoiles qui tintent.
n = int(1.1 * SR)
stars = np.zeros(n)
for i, (at, f) in enumerate([(0.0, 1568), (0.13, 1976), (0.27, 1760), (0.4, 2349), (0.55, 1976), (0.7, 2637)]):
    m = n - int(at * SR)
    tt = np.arange(m) / SR
    stars[int(at * SR):] += (np.sin(2 * math.pi * f * tt) + 0.3 * np.sin(2 * math.pi * f * 2.76 * tt)) * np.exp(-tt * 9) * (0.9 - 0.08 * i)
save("etoiles", stars * env(n, 0.002, 0.3), peak=0.5)

# Des points : deux notes qui montent.
save("points", tune([(0.0, "B4", 0.8), (0.085, "E5", 1.0)], 300, bright=0.8, ring=0.7), peak=0.7)

# Un bonus : quatre notes égrenées vers l'aigu.
save("bonus", tune([(0.0, "E5", 0.8), (0.07, "G5", 0.85), (0.14, "B5", 0.9), (0.23, "E6", 1.0)], 320, bright=0.9, ring=1.0), peak=0.75)

# Le sommet : un accord égrené, puis plaqué.
save("sommet", tune([(0.0, "E4", 0.8), (0.09, "A4", 0.8), (0.18, "B4", 0.85), (0.27, "E5", 0.9), (0.52, "E4", 0.7), (0.52, "B4", 0.8), (0.53, "E5", 1.0),
                     (0.54, "A5", 0.7)], 340, bright=0.75, ring=2.0), peak=0.85)

# Un bouton : un petit coup de bois.
n = int(0.07 * SR)
t = np.arange(n) / SR
save("clic", (np.sin(2 * math.pi * 880 * t) + 0.5 * np.sin(2 * math.pi * 1320 * t)) * np.exp(-t * 90), peak=0.45)


def grunt(seconds, start, end, seed, rough=0.25):
    """Une voix grave sans paroles : une corde vocale (dents de scie) passée dans deux résonances de bouche."""
    r = np.random.default_rng(seed)
    n = int(seconds * SR)
    t = np.arange(n) / SR
    pitch = np.linspace(start, end, n) * (1 + 0.03 * np.sin(2 * math.pi * 23 * t)) * (1 + rough * 0.06 * lowpass(r.uniform(-1, 1, n), 60))
    phase = np.cumsum(pitch) / SR
    source = 2 * (phase % 1) - 1 + rough * 0.4 * r.uniform(-1, 1, n)
    return (bandpass(source, 520, 4) + 0.6 * bandpass(source, 980, 5) + 0.15 * lowpass(source, 300)) * env(n, 0.03, seconds * 0.5)


save("grogne", grunt(0.55, 118, 84, 31, rough=0.5), peak=0.7)
save("effort", grunt(0.3, 105, 135, 32, rough=0.3), peak=0.6)

# Il se relève : deux notes graves qui remontent.
save("debout", tune([(0.0, "E3", 0.9), (0.1, "B3", 1.0)], 360, bright=0.4, ring=0.8), peak=0.6)
