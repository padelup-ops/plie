"""La bande-son du film d'AyahDuo, entièrement synthétisée ici : aucun enregistrement, aucune musique sous licence.

    python film/sound.py <dossier scripts de Cinetic Studio> <image.mp4> <film.mp4>

Des percussions à la main et des bruitages, rien d'autre : un tambour sur cadre (« doum » grave, « tak » clair),
un shaker, des claquements de mains, les appuis, les souffles. Aucun instrument mélodique, aucune voix, aucune
récitation : c'est un choix, pour une appli qui porte sur le Coran et s'adresse à des familles qui n'ont pas
toutes le même rapport à la musique. Pour y mettre une mélodie, c'est ici qu'on l'ajoute.

L'ouverture n'a pas de rythme : la petite lanterne arrive, la grande saute, la lumière se fait. Le nom amène
la pulsation à 120 (un temps = 0,5 s) sur laquelle tombent tous les appuis. La nuit du Ramadan la ralentit de
moitié. À la fin, un dernier doum sur le nom, puis le silence.
Les instants sont ceux de T dans film.js : si l'un bouge, l'autre doit suivre.
"""

import sys

import numpy as np
from scipy import signal

RATE = 48000
SECONDS = 28.5
N = int(SECONDS * RATE)
BEAT = 0.5
rng = np.random.default_rng(7)

# ——— Les instants du film (secondes), comme T dans film.js ———
LINE, BIG, LIT, NAME, PHONE = 0.1, 1.5, 2.0, 3.5, 5.0
START, LISTEN, WORDS, NEXT, MIC, REC = 7.5, 8.0, 10.0, 11.5, 12.0, 12.5
PARENT, STAR, BRAVO, FLY = 14.0, 15.5, 16.0, 17.5
NIGHT, RAMADAN, DAY, LIGHT, LANTERN = 18.5, 19.0, 20.5, 22.0, 22.5
OUT, END, SIGN = 24.0, 24.5, 25.0

bus = np.zeros((N, 2), dtype=np.float64)


def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def place(sound, at, gain=1.0, pan=0.0):
    """Pose un son (mono ou stéréo) à l'instant `at` ; pan de -1 (gauche) à 1 (droite)."""
    start = int(round(at * RATE))
    if start >= N or start < 0:
        return
    if sound.ndim == 1:
        left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        sound = np.stack([sound * left, sound * right], axis=1) * np.sqrt(2)
    end = min(N, start + len(sound))
    bus[start:end] += gain * sound[: end - start]


def band(x, low=None, high=None, order=2):
    if low and high:
        sos = signal.butter(order, [low, high], btype="band", fs=RATE, output="sos")
    elif low:
        sos = signal.butter(order, low, btype="high", fs=RATE, output="sos")
    else:
        sos = signal.butter(order, high, btype="low", fs=RATE, output="sos")
    return signal.sosfilt(sos, x)


def noise(seconds):
    return rng.standard_normal(int(seconds * RATE))


def fade_edges(x, attack=0.002, release=0.01):
    a, r = int(attack * RATE), int(release * RATE)
    x = x.copy()
    if a:
        x[:a] *= np.linspace(0, 1, a)
    if r:
        x[-r:] *= np.linspace(1, 0, r)
    return x


# ——— Les percussions ———
def doum(deep=1.0):
    """Le coup grave du tambour sur cadre : la peau frappée au centre."""
    t = t_axis(0.42)
    freq = 62 * deep + 58 * np.exp(-t / 0.028)
    skin = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.13)
    over = 0.25 * np.sin(2 * np.pi * np.cumsum(freq * 1.59) / RATE) * np.exp(-t / 0.05)
    slap = band(noise(0.42), 250, 1100) * np.exp(-t / 0.012) * 0.35
    return fade_edges(skin + over + slap, 0.0006, 0.03)


def tak(bright=1.0):
    """Le coup clair : le bord de la peau."""
    t = t_axis(0.14)
    rim = band(noise(0.14), 1500, 5200) * np.exp(-t / 0.014) * 0.55 * bright
    skin = np.sin(2 * np.pi * 410 * t) * np.exp(-t / 0.022) * 0.5 + np.sin(2 * np.pi * 655 * t) * np.exp(-t / 0.012) * 0.3
    return fade_edges(rim + skin, 0.0004, 0.02)


def shaker(seconds=0.07, soft=False):
    t = t_axis(seconds)
    env = np.minimum(1, t / (0.02 if soft else 0.006)) * np.exp(-t / (seconds * 0.4))
    return band(noise(seconds), low=5200) * env * 0.5


def clap():
    """Des mains : trois grains de bruit très rapprochés, puis la queue."""
    seconds = 0.2
    t = t_axis(seconds)
    env = np.zeros_like(t)
    for d in (0.0, 0.011, 0.023):
        env += np.where(t >= d, np.exp(-(t - d) / 0.006), 0)
    env += np.where(t >= 0.03, np.exp(-(t - 0.03) / 0.045), 0) * 0.7
    return fade_edges(band(noise(seconds), 850, 3600) * env * 0.42, 0.0004, 0.03)


# ——— Les bruitages ———
def tick(freq=1700.0, seconds=0.06):
    """Un appui : bref, boisé."""
    t = t_axis(seconds)
    return fade_edges(np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.011) + 0.35 * np.sin(2 * np.pi * freq * 2.4 * t) * np.exp(-t / 0.005), 0.0003, 0.01)


def whoosh(seconds, rising=True, low=300, high=4200):
    """Un souffle qui enfle (une chose qui arrive) ou qui retombe (une chose qui part)."""
    n = int(seconds * RATE)
    k = np.linspace(0, 1, n)
    src = noise(seconds)
    lo, hi = band(src, low, low * 3), band(src, high / 2.5, high)
    sweep = k if rising else 1 - k
    env = (k ** 2.2 if rising else (1 - k) ** 1.5) * np.minimum(1, (1 - k) * 60 + 0.02 if rising else k * 40)
    return (lo * (1 - sweep) + hi * sweep) * env


def pop(start=380.0, end=760.0, seconds=0.13):
    """Une lanterne s'allume : une bulle qui éclate vers le haut."""
    t = t_axis(seconds)
    freq = start * (end / start) ** np.minimum(1, t / (seconds * 0.5))
    return fade_edges(np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / (seconds * 0.42)), 0.002, 0.02)


def flare(seconds=0.5):
    """La flamme qui prend : un souffle sourd qui s'ouvre puis se calme."""
    t = t_axis(seconds)
    k = t / seconds
    body = band(noise(seconds), 180, 1400) * np.sin(np.pi * k ** 0.45) ** 2
    air = band(noise(seconds), low=3500) * k * (1 - k) * 1.6
    return fade_edges(body * 0.7 + air * 0.35, 0.01, 0.08)


def sparkle(seconds=0.7, grains=16, low=6000):
    """Des étincelles : de tout petits grains aigus, de plus en plus rares."""
    out = np.zeros((int(seconds * RATE), 2))
    for i in range(grains):
        at = (i / grains) ** 1.6 * seconds * 0.8 + rng.uniform(0, 0.02)
        length = rng.uniform(0.012, 0.03)
        t = t_axis(length)
        grain = band(noise(length), low=low + rng.uniform(0, 3000)) * np.exp(-t / (length * 0.3)) * (1 - i / grains) ** 0.7
        pan = rng.uniform(-0.8, 0.8)
        start = int(at * RATE)
        end = min(len(out), start + len(grain))
        out[start:end, 0] += grain[: end - start] * np.cos((pan + 1) * np.pi / 4)
        out[start:end, 1] += grain[: end - start] * np.sin((pan + 1) * np.pi / 4)
    return out


def thud():
    """Une lanterne se pose."""
    t = t_axis(0.16)
    return fade_edges(np.sin(2 * np.pi * np.cumsum(90 + 60 * np.exp(-t / 0.02)) / RATE) * np.exp(-t / 0.045), 0.001, 0.03)


def air(seconds):
    """L'air de la nuit : un fond de bruit très sourd, presque rien."""
    n = int(seconds * RATE)
    k = np.linspace(0, 1, n)
    left, right = band(noise(seconds), 120, 700), band(noise(seconds), 120, 700)
    env = np.minimum(1, k * seconds / 0.9) * np.minimum(1, (1 - k) * seconds / 0.9)
    return np.stack([left, right], axis=1) * env[:, None]


# ——— L'ouverture, sans rythme : la petite lanterne, la grande, la lumière ———
place(whoosh(0.32, True, 300, 1800), LINE, 0.12)                        # la phrase monte
place(whoosh(0.45, True, 200, 1500), LINE + 0.25, 0.1, -0.05)           # la petite lanterne arrive, éteinte
place(thud(), LINE + 0.72, 0.28, -0.05)
place(whoosh(LIT - BIG, False, 400, 5200), BIG, 0.42, 0.55)             # la grande saute depuis la droite
place(doum(), LIT, 0.8, 0.08)                                           # elle se pose
place(flare(0.45), LIT + 0.02, 0.5)                                     # la petite s'allume : « à deux. »
place(pop(), LIT + 0.06, 0.5, -0.08)
place(sparkle(0.8, 14), LIT + 0.1, 0.45)
place(thud(), LIT + 0.36, 0.22, -0.08)                                  # elle retombe de son petit saut

# ——— Le nom : les lettres tombent une à une, la pulsation s'installe ———
place(whoosh(0.3, False, 300, 2400), NAME - 0.3, 0.18)                  # l'accroche s'en va
place(doum(), NAME, 0.7)
for i in range(7):
    place(tick(1250 + 90 * i, 0.045), NAME + 0.13 + i * 0.045, 0.22, -0.1 + i * 0.07)
place(tak(), NAME + 0.5, 0.45, 0.2)
place(doum(), NAME + 1.0, 0.6)
place(tak(), NAME + 1.25, 0.35, -0.2)
place(whoosh(0.5, True, 250, 2600), PHONE - 0.5, 0.3, 0.45)             # le téléphone monte

# ——— La pulsation du jour, de 5 s à 17,5 s : doum tak · tak doum · tak · (un temps = 0,5 s, une mesure = 2 s) ———
PATTERN = ((0.0, "D", 0.78), (0.25, "T", 0.42), (0.75, "T", 0.5), (1.0, "D", 0.68), (1.5, "T", 0.5), (1.75, "t", 0.26))
for bar, at in enumerate(np.arange(PHONE, FLY + 0.4, 2.0)):
    for step, kind, gain in PATTERN:
        when = at + step
        if when >= FLY + 0.05:
            break
        if kind == "D":
            place(doum(), when, gain)
        else:
            place(tak(1.0 if kind == "T" else 0.7), when, gain, 0.22 if kind == "T" else -0.25)
    for i in range(8):
        when = at + i * 0.25
        if when >= FLY:
            break
        full = when >= WORDS                             # les mains et le shaker entrent avec « Répète »
        place(shaker(0.06), when, (0.16 if i % 2 else 0.1) * (1.0 if full else 0.55), -0.4 if i % 2 else 0.4)
    for step in (0.5, 1.5):
        if WORDS <= at + step < FLY:
            place(clap(), at + step, 0.34, 0.12)

# Les appuis et les écrans qui se suivent (le téléphone est à droite de l'image).
RIGHT = 0.5
place(tick(1500), START, 0.5, RIGHT)
for at in (LISTEN, WORDS, MIC, PARENT):
    place(whoosh(0.3, True, 500, 4000), at - 0.02, 0.17, RIGHT)          # l'écran suivant pousse
place(tick(1400), NEXT, 0.5, RIGHT)
place(tick(1300), REC, 0.5, RIGHT)
for i in range(3):                                                      # le micro écoute : trois souffles
    place(shaker(0.32, soft=True), REC + 0.25 + i * 0.5, 0.1, RIGHT)
place(tick(1600), STAR, 0.55, RIGHT)
place(pop(520, 1040, 0.12), STAR + 0.04, 0.32, RIGHT)

# « Bravo » : les mains, les confettis, la lanterne en fête.
place(doum(), BRAVO, 0.85)
place(clap(), BRAVO, 0.55, -0.2)
place(clap(), BRAVO + 0.03, 0.45, 0.35)
place(sparkle(1.3, 26, 5000), BRAVO + 0.02, 0.55)
place(flare(0.5), BRAVO, 0.35, RIGHT)
for i in range(6):                                                      # les confettis retombent
    place(shaker(0.09, soft=True), BRAVO + 0.55 + i * 0.16, 0.09 * (1 - i / 7), -0.5 + i * 0.2)

# ——— L'étoile sort du téléphone, la nuit part d'elle ———
place(whoosh(0.8, True, 500, 7000), FLY, 0.32, 0.3)
place(sparkle(0.9, 18), FLY + 0.1, 0.4)
place(doum(0.85), NIGHT, 0.85, -0.25)
place(whoosh(0.95, False, 120, 1500), NIGHT, 0.55, -0.25)               # la nuit se répand
place(air(OUT - NIGHT + 1.2), NIGHT + 0.2, 0.05)

# ——— La pulsation de la nuit, de 19 s à 24 s : moitié moins vite, plus grave ———
for at in np.arange(RAMADAN, OUT - 0.01, 1.0):
    place(doum(0.85), at, 0.62)
    place(tak(0.7), at + 0.5, 0.26, 0.25)
    place(tak(0.6), at + 0.75, 0.16, -0.25)
    for i in range(4):
        place(shaker(0.08, soft=True), at + i * 0.25, 0.07, 0.45 if i % 2 else -0.45)
place(whoosh(0.3, True, 300, 2500), RAMADAN - 0.02, 0.16, RIGHT)
place(tick(1350), DAY, 0.5, RIGHT)
place(whoosh(0.28, True, 300, 2200), DAY + 0.1, 0.15, RIGHT)            # la feuille du jour
place(tick(1500), LIGHT, 0.55, RIGHT)
place(flare(0.6), LANTERN - 0.02, 0.6, RIGHT)                           # la lanterne du jour s'allume
place(pop(330, 660, 0.16), LANTERN + 0.03, 0.5, RIGHT)
place(sparkle(1.2, 24, 5200), LANTERN + 0.08, 0.5)
place(clap(), LANTERN + 0.5, 0.3, 0.1)

# ——— La fin : le téléphone s'en va, les deux lanternes au centre, le nom, puis le silence ———
place(whoosh(0.5, False, 250, 3000), OUT - 0.05, 0.3, 0.4)
place(thud(), OUT + 0.62, 0.3)
place(thud(), NAME + 0.1 + 0.42, 0.2)                                   # le petit saut de joie sous le nom
place(doum(0.8), END, 0.95)
place(clap(), END, 0.4)
place(flare(0.7), END, 0.4)
place(sparkle(1.6, 28, 4800), END + 0.05, 0.5)
place(tak(0.8), SIGN, 0.3, 0.1)
place(tick(1200), SIGN + 0.5, 0.14)

# Un écrêtage doux, puis le fondu final.
bus = np.tanh(bus * 1.3) / 1.3
tail = int(0.5 * RATE)
bus[-tail:] *= np.linspace(1, 0, tail)[:, None] ** 2

if __name__ == "__main__":
    scripts, picture, output = sys.argv[1:4]
    sys.path.insert(0, scripts)
    import stage

    result = stage.finish(picture, output, SECONDS, 60, bus.astype("f4"), fade=0.4, lufs=-15.0)
    print(result)
