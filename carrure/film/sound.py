"""La bande-son du film de Carrure, entièrement synthétisée ici : aucun enregistrement, aucune musique sous licence.

    python film/sound.py <dossier scripts de Cinetic Studio> <image.mp4> <film.mp4>

Le prologue n'a pas de musique : des étiquettes qui claquent et des notifications qui sonnent de plus en plus
vite, une tension qui monte, un silence, puis le zéro tombe. Ensuite, une pulsation à 120 (un temps = 0,5 s)
sur laquelle tombent les disques, les fonds, les athlètes, les répétitions et les appuis.
Les instants sont ceux de PRE, TICKETS et T dans film.js : si l'un bouge, l'autre doit suivre.
"""

import sys
from pathlib import Path

import numpy as np
from scipy import signal

RATE = 48000
PRE = 4.0                                              # le prologue, avant que le zéro tombe
SECONDS = PRE + 36.0
N = int(SECONDS * RATE)
rng = np.random.default_rng(7)

# ——— Les instants du film (secondes). Ceux de T sont décalés du prologue. ———
def after(*xs):
    return PRE + xs[0] if len(xs) == 1 else tuple(PRE + x for x in xs)


TICKETS = (0.25, 0.80, 1.25, 1.60, 1.88, 2.10, 2.28, 2.42, 2.54, 2.64, 2.72, 2.79)   # les étiquettes qui s'empilent
ASK = 2.95                                             # « Marre des abonnements ? »
EDGES = (3.35, 3.65, 3.90)                             # celles qui continuent sur les bords
DROP, BOUNCES = after(0.5), after(0.88, 1.10)
TAIL, TAIL2 = after(1.5), after(2.0)
SWAPS = after(3.0, 4.0, 5.0)
TURN = after(6.0)
LAND = after(7.0, 7.5, 8.0)
CLIP, LIFT = after(8.5), after(9.0)
FIELDS = after(10.0, 12.0, 17.0, 27.0, 30.5)
STEPS = after(12.5, 13.0, 13.5, 14.0)                  # un athlète par temps (le premier arrive avec le fond bleu)
WALL, FULL, ALL = after(14.5), after(15.6), after(16.0)   # le compteur tombe, les 153 aussi ; « tous animés »
MORE = after(17.45, 17.70)                             # deux crans de charge
GO, READY = after(18.0), after(18.5)                   # « C'est parti », puis la première répétition commence
REPS = after(19.0, 19.5, 20.0, 20.5, 21.0, 21.5)
RECORD = after(22.0)
PROGRESS = after(24.0)
COUNT = after(24.3, 25.0)
ZERO = after(25.5)
OPEN, CLOSE = after(27.5), after(29.0)
BAR, SIGN = after(31.0), after(31.5)
STORE = after(33.5)                                    # « Disponible sur l'App Store »

bus = np.zeros((N, 2), dtype=np.float64)


def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def place(sound, at, gain=1.0, pan=0.0):
    """Pose un son (mono ou stéréo) à l'instant `at` ; pan de -1 (gauche) à 1 (droite)."""
    start = int(round(at * RATE))
    if start >= N:
        return
    if sound.ndim == 1:
        left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        sound = np.stack([sound * left, sound * right], axis=1) * np.sqrt(2)
    end = min(N, start + len(sound))
    bus[start:end] += gain * sound[: end - start]


def band(noise, low=None, high=None, order=2):
    if low and high:
        sos = signal.butter(order, [low, high], btype="band", fs=RATE, output="sos")
    elif low:
        sos = signal.butter(order, low, btype="high", fs=RATE, output="sos")
    else:
        sos = signal.butter(order, high, btype="low", fs=RATE, output="sos")
    return signal.sosfilt(sos, noise)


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


# ——— Les instruments ———
def thud(weight=1.0, seconds=0.5):
    """Une masse qui touche le sol : un grave qui descend, plus un souffle court."""
    t = t_axis(seconds)
    freq = 46 + 70 * np.exp(-t / 0.035)
    body = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / (0.13 * weight))
    slap = band(noise(seconds), high=420) * np.exp(-t / 0.03) * 0.5
    return fade_edges(body + slap, 0.0005, 0.02)


def clank(base=520.0, seconds=1.1, bright=1.0):
    """De la fonte contre de la fonte : des partiels qui ne tombent pas juste, et un clic à l'attaque."""
    t = t_axis(seconds)
    out = np.zeros((len(t), 2))
    ratios = (1.0, 1.59, 2.14, 2.65, 3.16, 3.89, 4.62, 5.4)
    for i, ratio in enumerate(ratios):
        for ch in (0, 1):
            f = base * ratio * (1 + rng.uniform(-0.006, 0.006))
            tau = (0.34 / (1 + 0.55 * i)) * rng.uniform(0.85, 1.15)
            out[:, ch] += (bright ** i) * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / tau) / (1 + 0.35 * i)
    click = band(noise(0.012), low=2500) * np.linspace(1, 0, int(0.012 * RATE)) ** 2
    out[: len(click)] += click[:, None] * 1.4
    return out * 0.32


def tick(freq=1700.0, seconds=0.06):
    t = t_axis(seconds)
    return fade_edges(np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.012) + 0.4 * np.sin(2 * np.pi * freq * 2.01 * t) * np.exp(-t / 0.006), 0.0003, 0.01)


def whoosh(seconds, rising=True, low=300, high=4200):
    """Un souffle : celui d'une chose lourde qui tombe (il enfle jusqu'au contact) ou d'un panneau qui glisse."""
    n = int(seconds * RATE)
    k = np.linspace(0, 1, n)
    src = noise(seconds)
    # Deux bandes fondues l'une dans l'autre pour que le souffle « monte » ou « descende ».
    lo, hi = band(src, low, low * 3), band(src, high / 2.5, high)
    sweep = k if rising else 1 - k
    env = (k ** 2.2 if rising else (1 - k) ** 1.5) * np.minimum(1, (1 - k) * 60 + 0.02 if rising else k * 40)
    return (lo * (1 - sweep) + hi * sweep) * env


def kick():
    t = t_axis(0.32)
    freq = 44 + 95 * np.exp(-t / 0.028)
    return fade_edges(np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.11), 0.0005, 0.02)


def clap():
    seconds = 0.22
    t = t_axis(seconds)
    env = np.zeros_like(t)
    for delay in (0.0, 0.011, 0.023):
        env += np.where(t >= delay, np.exp(-(t - delay) / 0.008), 0)
    env += 0.5 * np.exp(-t / 0.06)
    return band(noise(seconds), 900, 3200) * env * 0.5


def hat(seconds=0.05):
    t = t_axis(seconds)
    return band(noise(seconds), low=7000) * np.exp(-t / 0.012) * 0.5


def saw(freq, seconds, cutoff, detune=0.0):
    t = t_axis(seconds)
    wave = np.zeros_like(t)
    for d in (-detune, 0, detune) if detune else (0,):
        wave += 2 * ((freq * (1 + d) * t) % 1) - 1
    return band(wave / (3 if detune else 1), high=cutoff, order=2)


def bass_note(freq, seconds=0.24):
    t = t_axis(seconds)
    return fade_edges(saw(freq, seconds, 320) * np.exp(-t / 0.16) + 0.6 * np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.2), 0.003, 0.03)


def stab(freqs, seconds=0.5, cutoff=1800):
    t = t_axis(seconds)
    chord = sum(saw(f, seconds, cutoff, 0.004) for f in freqs) / len(freqs)
    return fade_edges(chord * np.exp(-t / 0.14), 0.002, 0.05)


def pad(freqs, seconds):
    """L'accord tenu de la fin."""
    t = t_axis(seconds)
    out = np.zeros((len(t), 2))
    for f in freqs:
        for ch, d in ((0, -0.003), (1, 0.003)):
            out[:, ch] += saw(f * (1 + d), seconds, 1100, 0.0025)
    env = np.minimum(1, t / 0.03) * np.exp(-t / (seconds * 0.38))
    return out * env[:, None] / len(freqs)


E2 = 82.41
semitone = lambda n: E2 * 2 ** (n / 12)
EM7 = [semitone(n) for n in (12, 15, 19, 22)]          # mi sol si ré
CMAJ = [semitone(n) for n in (8, 12, 15, 19)]          # do mi sol si
BEAT = 0.5

# ——— Prologue : les abonnements s'empilent ———
def slap(seconds=0.1):
    """Une étiquette qu'on plaque : un claquement sec et un petit choc."""
    t = t_axis(seconds)
    return fade_edges(band(noise(seconds), 500, 5200) * np.exp(-t / 0.016) + 0.7 * thud(0.4, seconds), 0.0003, 0.01)


def ping(freq, seconds=0.2):
    """Une notification : deux notes brèves, la seconde plus haute."""
    t = t_axis(seconds)
    first = np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.035)
    second = np.where(t >= 0.06, np.sin(2 * np.pi * freq * 1.335 * (t - 0.06)) * np.exp(-(t - 0.06) / 0.05), 0)
    return fade_edges(first + second, 0.001, 0.02)


for i, at in enumerate(TICKETS + EDGES):
    side = (-0.5, 0.5, 0.35, -0.55, 0.0, 0.1, -0.6, 0.6, -0.65, 0.65, 0.7, -0.1, -0.7, 0.7, -0.75)[i]
    place(slap(), at, 0.42 + 0.03 * min(i, 11), side)
    # Les notifications montent d'un demi-ton à chaque fois : ça insiste.
    place(ping(1046.5 * 2 ** (i / 12)), at + 0.015, 0.2 + 0.012 * min(i, 11), -side)

# La question se pose comme un coup de tampon.
place(thud(1.2, 0.5), ASK, 0.8)
place(band(noise(0.07), 500, 3200) * np.exp(-t_axis(0.07) / 0.015), ASK, 0.6)

# La tension : un souffle et une note qui montent, un tremblement qui s'accélère, coupés net avant la chute.
CUT = DROP - 0.13
rise_t = t_axis(CUT - 1.2)
u = rise_t / rise_t[-1]
glide = 110 * 2 ** (2 * u ** 1.6)                    # de la2 à la4
tone = 2 * ((np.cumsum(glide) / RATE) % 1) - 1
tremolo = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(5 + 13 * u ** 2) / RATE)
riser = band(tone, high=1800) * 0.5 * tremolo + band(noise(len(rise_t) / RATE)[: len(rise_t)], 900, 6500) * 0.35 * u
riser *= u ** 1.7
riser[-int(0.012 * RATE):] *= np.linspace(1, 0, int(0.012 * RATE))
place(riser, 1.2, 0.5)

# ——— Acte 1 : le zéro tombe sur le tas, la phrase se pose ———
place(thud(1.8, 0.9), DROP, 0.62)                        # plus lourd qu'un simple rebond : il balaie tout
debris_t = t_axis(0.6)
debris = band(noise(0.6), 700, 7500) * np.exp(-debris_t / 0.13)
place(np.stack([debris, np.roll(debris, 331)], axis=1), DROP, 0.42)   # les étiquettes s'envolent
place(thud(1.3), DROP, 0.7)
place(clank(430, 1.4), DROP, 0.6)
place(thud(0.7, 0.3), BOUNCES[0], 0.45)
place(clank(430, 0.6, 0.8), BOUNCES[0], 0.25)
place(thud(0.5, 0.2), BOUNCES[1], 0.2)
place(tick(1250), TAIL + 0.08, 0.25, -0.2)
place(thud(0.8, 0.3), TAIL2, 0.7)                       # le coup de tampon
place(band(noise(0.05), 600, 3000) * np.exp(-t_axis(0.05) / 0.012), TAIL2, 0.5)

# Un grave tenu sous les deux premiers actes, pour que le silence ait un fond.
drone_len = TURN - PRE + 1
drone_t = t_axis(drone_len)
drone = np.sin(2 * np.pi * E2 / 2 * drone_t) * np.minimum(1, drone_t / 2.5) * np.minimum(1, (drone_len - drone_t) / 1.0)
place(drone, PRE, 0.16)

# ——— Acte 2 : le zéro roule d'un mot à l'autre ———
for i, at in enumerate(SWAPS):
    place(kick(), at, 0.8)
    place(tick(900 + 140 * i), at + 0.2, 0.3, 0.25)
    roll = band(noise(0.34), 60, 240) * np.sin(np.pi * np.linspace(0, 1, int(0.34 * RATE))) ** 2
    place(roll, at, 0.6, -0.3 + 0.3 * i)
    place(hat(), at + 0.5, 0.18, 0.3)

# ——— Acte 3 : le sol devient la barre, les disques se posent ———
place(whoosh(0.5, True, 200, 3000), TURN - 0.05, 0.35)
place(band(noise(0.6), 1500, 5200) * np.linspace(0, 1, int(0.6 * RATE)) ** 2 * 0.5, LAND[0] - 0.6, 0.3, -0.5)   # le zéro glisse sur le fût
for i, at in enumerate(LAND):
    place(clank(470 + 70 * i, 1.2), at, 0.9 - 0.08 * i)
    place(thud(0.9 - 0.15 * i, 0.3), at, 0.6)
    place(kick(), at, 0.5)
    if i:
        place(whoosh(0.28, True, 400, 5000), at - 0.3, 0.2)
place(tick(2100), CLIP - 0.03, 0.35, -0.6)
place(tick(2100), CLIP, 0.35, 0.6)
place(clank(610, 0.5, 0.7), LIFT, 0.3)                  # la barre décolle : un cliquetis
for k in range(4):                                      # la pulsation s'installe
    place(hat(), TURN + 0.25 + 0.5 * k, 0.12, 0.3)

# ——— Les fonds qui tombent ———
for i, at in enumerate(FIELDS):
    place(whoosh(0.42, True, 120, 2600), at - 0.42, 0.55)
    place(thud(1.5, 0.7), at, 1.0)
    place(band(noise(0.25), high=180) * np.exp(-t_axis(0.25) / 0.07), at, 0.8)

# ——— L'app : la pulsation complète, du premier fond au retour du papier ———
RIFF = (0, 0, None, 0, 3, None, 5, 3)
RIFF_B = (0, 0, None, 0, 7, None, 5, 7)
beat_times = np.arange(FIELDS[0], FIELDS[4] - 0.01, BEAT)
for n, at in enumerate(beat_times):
    # Elle retient son souffle deux fois : quand on se place sous la barre, et devant l'écran d'achat.
    quiet = FIELDS[3] <= at < CLOSE or GO <= at < REPS[0]
    place(kick(), at, 0.85 if not quiet else (0.6 if n % 2 == 0 else 0.0))
    if n % 2 == 1 and not quiet:
        place(clap(), at, 0.5)
    place(hat(), at + 0.25, 0.22 if not quiet else 0.1, 0.35)
    if not quiet:
        place(hat(0.03), at + 0.125, 0.07, -0.35)
        place(hat(0.03), at + 0.375, 0.07, -0.35)
    bar = int((at - FIELDS[0]) // 2)
    step = int(round(((at - FIELDS[0]) % 2) / 0.25))
    riff = RIFF_B if bar % 2 else RIFF
    for half in (0, 1):
        note = riff[(step + half) % 8]
        if note is not None and not (quiet and half):
            place(bass_note(semitone(note - 12)), at + 0.25 * half, 0.55)
    if step == 0 and not quiet:
        place(stab(CMAJ if bar % 4 == 3 else EM7), at, 0.3)
        place(stab(CMAJ if bar % 4 == 3 else EM7), at + 0.75, 0.2, 0.2)

# Les appuis et ce qu'ils déclenchent.
for i, at in enumerate(STEPS):                          # un athlète chasse l'autre : le disque tourne d'un cran
    place(clank(500 + 45 * i, 0.5, 0.8), at, 0.34, 0.3)
    place(whoosh(0.16, True, 500, 5200), at - 0.14, 0.2, 0.3)
# Le mur : la plaque tombe, puis 153 petites affiches se posent en pluie, de plus en plus haut.
place(whoosh(0.3, True, 200, 3000), WALL - 0.3, 0.4)
place(thud(1.3, 0.6), WALL, 0.95)
place(clank(430, 1.0), WALL, 0.45)
for i in range(153):
    u = i / 152
    t = t_axis(0.05)
    pat = band(noise(0.05), 700, 6500) * np.exp(-t / 0.007) + 0.5 * np.sin(2 * np.pi * (520 + 900 * u) * t) * np.exp(-t / 0.012)
    place(fade_edges(pat, 0.0003, 0.01), WALL + 0.14 + (FULL - WALL - 0.14) * u, 0.13 + 0.07 * rng.random(), rng.uniform(-0.8, 0.8))
place(thud(1.1, 0.5), ALL, 0.9)
place(clank(560, 1.0), ALL, 0.4)
# La série : deux crans, le départ, puis six répétitions qui montent d'une note à chaque fois, sur un souffle qui enfle.
for i, at in enumerate(MORE):
    place(tick(1200 + 260 * i), at, 0.5, 0.45)
    place(clank(620 + 60 * i, 0.35, 0.7), at + 0.02, 0.16, 0.45)
place(tick(1500), GO, 0.6, 0.45)
place(whoosh(0.5, True, 200, 2600), GO, 0.28, 0.2)
place(tick(900), GO + 0.25, 0.25)
SCALE = (0, 3, 5, 7, 10, 12)
for i, at in enumerate(REPS):
    place(thud(0.9 + 0.1 * i, 0.35), at, 0.55 + 0.05 * i)
    place(stab([semitone(12 + SCALE[i]), semitone(24 + SCALE[i])], 0.42, 2200 + 350 * i), at, 0.42 + 0.03 * i, -0.15)
    place(tick(1046 * 2 ** (SCALE[i] / 12), 0.1), at, 0.3, 0.4)
swell_t = t_axis(RECORD - REPS[2] - 0.06)
k = swell_t / swell_t[-1]
swell = band(noise(len(swell_t) / RATE + 0.01)[: len(swell_t)], 500, 5200) * k ** 2.4
swell[-int(0.01 * RATE):] *= np.linspace(1, 0, int(0.01 * RATE))
place(swell, REPS[2], 0.34)
# Le record : tout s'ouvre d'un coup.
place(thud(1.8, 0.9), RECORD, 1.0)
place(clank(470, 1.8), RECORD, 0.7)
place(clank(705, 1.6), RECORD + 0.02, 0.4)
place(pad([semitone(n) for n in (0, 12, 16, 19, 24)], 2.6), RECORD, 0.62)     # majeur, une seule fois dans le film
for i, n in enumerate((24, 28, 31, 36)):
    place(tick(semitone(n) * 2, 0.16), RECORD + 0.09 * i, 0.32, -0.4 + 0.27 * i)
place(whoosh(0.34, True, 400, 3600), PROGRESS - 0.2, 0.3, 0.3)
for k in range(12):                                     # le compteur qui monte à 32
    u = k / 11
    place(tick(1000 + 500 * u, 0.03), COUNT[0] + (COUNT[1] - COUNT[0]) * (1 - (1 - u) ** 2), 0.16, -0.5)
place(thud(1.2), ZERO, 0.9)
place(clank(430, 1.2), ZERO, 0.6, )
place(thud(0.6, 0.3), ZERO + 0.42, 0.3)
place(tick(1500), OPEN, 0.5, 0.4)
place(whoosh(0.36, True, 300, 2400), OPEN + 0.04, 0.3, 0.4)
place(tick(1900), CLOSE, 0.6, 0.5)
place(whoosh(0.34, False, 300, 2400), CLOSE + 0.04, 0.35, 0.4)
place(thud(0.6, 0.25), CLOSE + 0.38, 0.35, 0.4)

# ——— La fin : la barre se pose, un accord tenu, puis le silence ———
place(pad(EM7 + [semitone(-12)], 3.2), FIELDS[4], 0.55)
place(whoosh(0.36, True, 200, 3000), BAR - 0.36, 0.4)
place(clank(470, 1.8), BAR, 0.9)
place(clank(610, 1.4), BAR + 0.01, 0.6)
place(thud(1.4, 0.7), BAR, 1.0)
place(kick(), BAR, 0.7)
place(clank(540, 0.7, 0.8), BAR + 0.31, 0.3)
place(thud(0.6, 0.25), BAR + 0.31, 0.3)
place(tick(1250), SIGN + 0.1, 0.22)

# La plaque tombe : le même poids que la barre, une octave d'accord en plus, et on laisse sonner.
place(whoosh(0.36, True, 200, 3000), STORE - 0.36, 0.45)
place(thud(1.4, 0.7), STORE, 1.0)
place(kick(), STORE, 0.7)
place(clank(430, 1.6), STORE, 0.75)
place(clank(540, 0.6, 0.8), STORE + 0.27, 0.25)
place(thud(0.5, 0.22), STORE + 0.27, 0.28)
place(pad(EM7 + [semitone(-12), semitone(24)], 2.5), STORE, 0.6)

# Un écrêtage doux, puis le fondu final.
bus = np.tanh(bus * 1.35) / 1.35
tail = int(0.6 * RATE)
bus[-tail:] *= np.linspace(1, 0, tail)[:, None] ** 2

if __name__ == "__main__":
    scripts, picture, output = sys.argv[1:4]
    sys.path.insert(0, scripts)
    import stage

    result = stage.finish(picture, output, SECONDS, 60, bus.astype("f4"), fade=0.5, lufs=-14.5)
    print(result)
