"""La bande-son du film de Palmday, entièrement synthétisée ici : aucun enregistrement, aucune musique sous licence.

    python film/sound.py <dossier scripts de Cinetic Studio> <image.mp4> <film.mp4>

L'ouverture n'a pas de rythme : le bouton arrive, les mots tintent un à un, il les attire sur une gamme qui
monte, et la rosace sonne. Quand il se pose dans le coin du téléphone, une pulsation à 100 démarre (un temps =
0,6 s, en ré majeur) : chaque appui du film tombe sur un temps. Elle s'arrête quand l'appareil s'efface ;
le nom sonne seul, puis le silence.
Les instants sont ceux de T dans film.js : si l'un bouge, l'autre doit suivre.
"""

import sys

import numpy as np
from scipy import signal

RATE = 48000
SECONDS = 24.0
N = int(SECONDS * RATE)
BEAT = 0.6
rng = np.random.default_rng(27)

# ——— Les instants du film (secondes), comme T dans film.js ———
POP, WORDS, GATHER, ONE = 0.1, 0.3, 2.4, 3
PHONE, LAND = 4.8, 5.4
CAM = (6.6, 7.2)
WHEEL, HOVER, PAD = 9, (9.6, 10.2), 10.8
DRAG, CLICK = (11.4, 12.5), 12.6
LIST, MARKS, TICKET = 13.2, (13.8, 14.4), 15
FOLD, OPEN, ROW = 16.2, 16.8, 18
END, NAME, SIGN = 19.8, 20.4, 21

bus = np.zeros((N, 2), dtype=np.float64)      # le son direct
room = np.zeros((N, 2), dtype=np.float64)     # ce qui part dans la réverbération


def axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def place(sound, at, gain=1.0, pan=0.0, wet=0.0):
    """Pose un son (mono ou stéréo) à l'instant `at` ; pan de -1 (gauche) à 1 (droite) ; wet : part réverbérée."""
    start = int(round(at * RATE))
    if start >= N or start < 0:
        return
    if sound.ndim == 1:
        left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        sound = np.stack([sound * left, sound * right], axis=1) * np.sqrt(2)
    end = min(N, start + len(sound))
    bus[start:end] += gain * sound[: end - start]
    if wet:
        room[start:end] += gain * wet * sound[: end - start]


def band(x, low=None, high=None, order=2):
    if low and high:
        sos = signal.butter(order, [low, high], btype="band", fs=RATE, output="sos")
    elif low:
        sos = signal.butter(order, low, btype="high", fs=RATE, output="sos")
    else:
        sos = signal.butter(order, high, btype="low", fs=RATE, output="sos")
    return signal.sosfilt(sos, x, axis=0)


def note(semitones):
    """Une hauteur, en demi-tons autour du ré 4."""
    return 293.66 * 2 ** (semitones / 12)


def shape(n, attack, release):
    """Une enveloppe : montée, tenue, descente (en secondes)."""
    e = np.ones(n)
    a, r = min(n, int(attack * RATE)), min(n, int(release * RATE))
    if a:
        e[:a] = np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    if r:
        e[-r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
    return e


def mallet(freq, seconds=0.9):
    """Une lame frappée, douce : la note, son octave double qui s'éteint vite, le choc."""
    t = axis(seconds)
    body = np.sin(2 * np.pi * freq * t) * np.exp(-t * 7.5)
    ring = 0.28 * np.sin(2 * np.pi * freq * 4 * t) * np.exp(-t * 26)
    knock = 0.2 * band(rng.standard_normal(len(t)), 1500, 6000) * np.exp(-t * 180)
    return (body + ring + knock) * shape(len(t), 0.002, 0.05)


def bell(freqs, seconds=2.6, spread=0.04):
    """Un accord de cloches claires, égrené ; stéréo."""
    out = np.zeros((int(seconds * RATE), 2))
    for i, f in enumerate(freqs):
        t = axis(seconds - i * spread)
        one = sum(g * np.sin(2 * np.pi * f * k * t) * np.exp(-t * d) for k, g, d in ((1, 1, 2.2), (2.01, 0.32, 3.4), (3.02, 0.12, 5), (5.4, 0.05, 9)))
        one *= shape(len(t), 0.004, 0.3)
        pan = (i / max(1, len(freqs) - 1) - 0.5) * 0.9
        start = int(i * spread * RATE)
        out[start:start + len(t), 0] += one * np.cos((pan + 1) * np.pi / 4)
        out[start:start + len(t), 1] += one * np.sin((pan + 1) * np.pi / 4)
    return out / max(1, len(freqs)) ** 0.5


def pad(freqs, seconds, attack=0.5, release=0.9):
    """Une nappe chaude : chaque note deux fois, à peine désaccordée entre la gauche et la droite."""
    t = axis(seconds)
    out = np.zeros((len(t), 2))
    for f in freqs:
        for side, cents in ((0, -4), (1, 4)):
            w = 2 * np.pi * f * 2 ** (cents / 1200) * t
            out[:, side] += np.sin(w) + 0.32 * np.sin(2 * w) + 0.12 * np.sin(3 * w)
    out = band(out, None, 2200)
    slow = 1 + 0.06 * np.sin(2 * np.pi * 0.31 * t)
    return out * (shape(len(t), attack, release) * slow)[:, None] / len(freqs)


def bass(freq, seconds):
    t = axis(seconds)
    w = 2 * np.pi * freq * t
    return (np.sin(w) + 0.25 * np.sin(2 * w)) * shape(len(t), 0.012, min(0.25, seconds / 2))


def kick():
    t = axis(0.32)
    sweep = 46 + 78 * np.exp(-t * 34)
    return np.sin(2 * np.pi * np.cumsum(sweep) / RATE) * np.exp(-t * 13) * shape(len(t), 0.002, 0.05)


def hat(seconds=0.05):
    t = axis(seconds)
    return band(rng.standard_normal(len(t)), 7000) * np.exp(-t * 95)


def tick(freq=1500):
    """Un appui : un clic bref et net."""
    t = axis(0.05)
    return (np.sin(2 * np.pi * freq * t) * np.exp(-t * 130) + 0.5 * band(rng.standard_normal(len(t)), 2500, 9000) * np.exp(-t * 260))


def bloop(f0, f1, seconds=0.16):
    """Une note qui glisse de f0 à f1 : quelque chose répond."""
    t = axis(seconds)
    f = f0 * (f1 / f0) ** (t / seconds)
    return np.sin(2 * np.pi * np.cumsum(f) / RATE) * shape(len(t), 0.004, seconds * 0.7)


def whoosh(seconds, rising=True, low=300, high=4000):
    """Un souffle dont la couleur monte ou descend."""
    n = int(seconds * RATE)
    raw = rng.standard_normal(n)
    dark, bright = band(raw, low, low * 3), band(raw, high / 2.5, high)
    k = np.linspace(0, 1, n) if rising else np.linspace(1, 0, n)
    swell = np.sin(np.linspace(0, np.pi, n)) ** 1.5
    return (dark * (1 - k) + bright * k * 0.8) * swell


# ——— L'ouverture : le bouton, les mots, la gamme qui monte, la rosace ———
PENTA = [0, 2, 4, 7, 9]
WORD_PAN = [-0.5, 0.5, 0.6, -0.6, 0.05]
place(pad([note(-12), note(-5), note(2), note(4)], 5.6, attack=1.8, release=1.2), 0.0, 0.2, wet=0.5)
place(bloop(330, 620, 0.2), POP, 0.5, wet=0.3)
place(kick(), POP + 0.02, 0.35)
for i in range(5):
    place(mallet(note(PENTA[(i * 2) % 5] + 12), 0.5), WORDS + i * 0.17, 0.2, WORD_PAN[i], wet=0.5)
    # Attiré par le bouton : un souffle court, puis la note de la gamme quand il y entre.
    place(whoosh(0.4, True, 500, 5000), GATHER + i * 0.1 + 0.08, 0.1, WORD_PAN[i] * (1 - i / 6))
    place(mallet(note(PENTA[i] + 12), 0.7), GATHER + i * 0.1 + 0.45, 0.34, WORD_PAN[i] * 0.3, wet=0.5)
place(bell([note(0), note(7), note(12), note(16), note(21)], 2.8), ONE + 0.5, 0.5, wet=0.6)
place(bass(note(-24), 1.6), ONE + 0.5, 0.3)

# ——— Le téléphone monte, le bouton s'y pose : la pulsation démarre ———
place(whoosh(0.7, True, 250, 3500), PHONE, 0.28, 0.35)
place(bloop(520, 880, 0.14), LAND, 0.45, 0.4, wet=0.3)
place(whoosh(0.8, True, 600, 7000), LAND + 0.02, 0.16, 0.4)               # l'écran s'allume

# Six mesures de quatre temps : ré, si mineur, sol, la, si mineur, sol puis la.
BARS = [
    ([-12, 0, 4, 7, 14], -24),            # ré
    ([-15, -3, 0, 4, 9], -27),            # si mineur 7
    ([-19, -7, -3, 0, 4], -31),           # sol majeur 7
    ([-17, -5, -1, 2, 7], -29),           # la
    ([-15, -3, 0, 4, 9], -27),            # si mineur 7
    ([-19, -7, -3, 0, 4], -31)            # sol, puis la sur les deux derniers temps
]
ARPS = [[12, 16, 19, 16, 24, 19, 16, 19], [9, 12, 16, 12, 21, 16, 12, 16], [7, 11, 14, 11, 19, 14, 11, 14],
        [9, 13, 16, 13, 21, 16, 13, 16], [9, 12, 16, 21, 24, 21, 16, 12], [7, 11, 14, 19, 9, 13, 16, 21]]
for b, (chord, root) in enumerate(BARS):
    start = LAND + b * 4 * BEAT
    last = b == len(BARS) - 1
    if last:
        place(pad([note(n) for n in chord], 2 * BEAT + 0.5, 0.25, 0.5), start, 0.17, wet=0.4)
        place(pad([note(n) for n in (-17, -5, -1, 2, 7)], 2 * BEAT + 0.3, 0.25, 0.35), start + 2 * BEAT, 0.17, wet=0.4)
    else:
        place(pad([note(n) for n in chord], 4 * BEAT + 0.6, 0.3, 0.7), start, 0.17, wet=0.4)
    for beat in range(4):
        at = start + beat * BEAT
        low = -29 if last and beat >= 2 else root
        if beat in (0, 2):
            place(kick(), at, 0.5)
            place(bass(note(low), BEAT * 0.9), at, 0.34)
        elif beat == 3:
            place(bass(note(low + 12), BEAT * 0.45), at + BEAT / 2, 0.2)
        place(hat(), at + BEAT / 2, 0.11 if b else 0.07, 0.25)
        if b >= 2:
            place(hat(0.03), at + BEAT * 0.75, 0.05, -0.3)
    # L'arpège entre à la deuxième mesure, en croches.
    if b >= 1:
        for i, n in enumerate(ARPS[b]):
            place(mallet(note(n), 0.6), start + i * BEAT / 2, 0.17 + 0.03 * (i % 2 == 0), (-0.45, 0.45)[i % 2], wet=0.45)

# ——— Les gestes, à droite comme le téléphone ———
RIGHT = 0.42
for i, at in enumerate(CAM):                                             # deux ondes autour de l'appareil photo
    place(bell([note(19 + 5 * i)], 1.4), at, 0.3, RIGHT + 0.2, wet=0.6)
place(tick(1500), WHEEL, 0.5, RIGHT)
for i, n in enumerate((12, 16, 19, 24, 28, 31)):                         # la rosace s'ouvre en éventail
    place(mallet(note(n), 0.5), WHEEL + 0.03 + i * 0.045, 0.2, RIGHT - 0.1 + i * 0.04, wet=0.5)
for i, at in enumerate(HOVER):                                           # deux secteurs survolés
    place(bloop(700 + 180 * i, 760 + 180 * i, 0.07), at - 0.02, 0.26, RIGHT)
place(tick(1500), PAD, 0.5, RIGHT)
place(bloop(880, 440, 0.16), PAD + 0.02, 0.3, RIGHT, wet=0.3)            # la rosace se referme
place(bloop(330, 495, 0.18), PAD + 0.2, 0.34, RIGHT, wet=0.3)            # le pavé monte
slide = whoosh(DRAG[1] - DRAG[0], True, 900, 5200)                       # le doigt glisse, le pointeur monte
place(slide, DRAG[0], 0.12, RIGHT)
place(tick(1900), CLICK, 0.55, RIGHT)
place(bloop(620, 930, 0.12), CLICK + 0.03, 0.4, RIGHT, wet=0.3)          # « Liste »
place(whoosh(0.4, False, 300, 2500), CLICK + 0.4, 0.14, RIGHT)           # le pavé redescend
for i, at in enumerate(MARKS):                                           # Itinéraire, Lien
    place(bell([note(16 + 3 * i)], 1.1), at, 0.3, RIGHT, wet=0.55)
place(tick(1700), TICKET, 0.5, RIGHT)
place(whoosh(0.42, True, 500, 6000), TICKET + 0.02, 0.2, RIGHT)          # le billet s'ouvre
place(bell([note(21), note(28)], 1.6), TICKET + 0.34, 0.3, RIGHT, wet=0.6)
place(whoosh(0.45, False, 250, 3200), FOLD, 0.3, RIGHT)                  # l'appareil se retourne
place(whoosh(0.7, True, 250, 4800), FOLD + 0.42, 0.3, 0.25)              # et se déplie
place(kick(), FOLD + 0.42 + 0.3, 0.3)
place(bloop(392, 587, 0.2), OPEN + 0.25, 0.3, 0.25, wet=0.4)
place(tick(1500), ROW, 0.5, 0.1)
place(bloop(587, 880, 0.14), ROW + 0.04, 0.4, RIGHT, wet=0.3)            # le détail, à droite

# ——— La fin : l'appareil s'efface, le bouton rejoint le nom, qui sonne seul ———
place(whoosh(NAME - END, True, 250, 5000), END, 0.34, 0.2)
place(kick(), NAME, 0.85)
place(bloop(587, 880, 0.14), NAME, 0.4, wet=0.3)
place(bell([note(0), note(7), note(12), note(16), note(19), note(26)], 3.4, 0.05), NAME, 0.85, wet=0.7)
place(pad([note(-12), note(-5), note(0), note(4), note(14)], 3.2, 0.05, 2.4), NAME, 0.2, wet=0.5)
place(bass(note(-24), 1.3), NAME, 0.6)
place(mallet(note(24), 0.7), SIGN, 0.16, wet=0.6)
place(mallet(note(31), 0.9), SIGN + 0.15, 0.14, 0.2, wet=0.6)

# ——— La pièce : une réverbération courte et claire, faite d'un bruit qui s'éteint ———
tail_t = axis(1.5)
impulse = np.stack([rng.standard_normal(len(tail_t)), rng.standard_normal(len(tail_t))], axis=1) * np.exp(-tail_t * 3.6)[:, None]
impulse[: int(0.012 * RATE)] = 0
impulse = band(impulse, 350, 6500)
impulse /= np.sqrt((impulse ** 2).sum(axis=0)).max()
for side in (0, 1):
    bus[:, side] += 0.42 * signal.fftconvolve(room[:, side], impulse[:, side])[:N]

# Un écrêtage doux, puis le fondu final.
bus = np.tanh(bus * 1.25) / 1.25
tail = int(0.6 * RATE)
bus[-tail:] *= np.linspace(1, 0, tail)[:, None] ** 2

if __name__ == "__main__":
    scripts, picture, output = sys.argv[1:4]
    sys.path.insert(0, scripts)
    import stage

    result = stage.finish(picture, output, SECONDS, 60, bus.astype("f4"), fade=0.4, lufs=-14.5)
    print(result)
