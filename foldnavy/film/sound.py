"""La bande-son du film de FoldNavy : tout est fabriqué ici, posé sur ce que le jeu fait vraiment.

    python film/sound.py <dossier scripts de Cinetic Studio> <image.mp4> <film.mp4>

data/cues.json (relevé par cues.py) donne chaque bruit que l'app aurait fait, et son instant : tir, explosion, plouf,
radar… Les sons reprennent ceux de l'app (Snd, dans la page du jeu), en plus ample. S'y ajoutent le téléphone qui se
couche et s'ouvre, une nappe en ré mineur, un battement grave pendant la bataille, une montée avant que le navire
coulé n'explose, et l'accord de ré majeur de la fin. Aucun enregistrement : rien à créditer.
Les instants du téléphone et de la fin sont ceux de T dans film.js : si l'un bouge, l'autre doit suivre.
"""

import json
import pathlib
import sys

import numpy as np
from scipy import ndimage, signal

RATE = 48000
SECONDS = 27.5
N = int(SECONDS * RATE)
HERE = pathlib.Path(__file__).resolve().parent
CUES = json.loads((HERE / "data" / "cues.json").read_text())
LIE, OPEN, LIT, END = 1.0, (1.9, 3.3), 2.5, 24.5          # comme dans film.js
rng = np.random.default_rng(6)

music = np.zeros((N, 2))      # la nappe et le battement
fx = np.zeros((N, 2))         # les bruits du jeu et du téléphone
room = np.zeros((N, 2))       # ce qui part dans l'écho


def clock(dur):
    return np.arange(int(dur * RATE)) / RATE


def low(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, btype="low", fs=RATE, output="sos"), x)


def high(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, btype="high", fs=RATE, output="sos"), x)


def glide(f0, f1, dur, wave="sine"):
    """Une note qui glisse de f0 à f1."""
    t = clock(dur)
    phase = 2 * np.pi * np.cumsum(f0 * (f1 / f0) ** (t / dur)) / RATE
    if wave == "tri":
        return 2 / np.pi * np.arcsin(np.sin(phase))
    if wave == "saw":
        return low(2 * ((phase / (2 * np.pi)) % 1) - 1, 2400)
    return np.sin(phase)


def hiss(dur, f0, f1, width):
    """Un souffle dont la hauteur glisse de f0 à f1 : du bruit grave porté par une note qui glisse."""
    body = low(rng.standard_normal(int(dur * RATE)), width)
    return body / np.abs(body).max() * glide(f0, f1, dur)


def swell(n, attack, release):
    """Monte en `attack` secondes, retombe sur les `release` dernières."""
    e = np.ones(n)
    a, r = min(n, int(attack * RATE)), min(n, int(release * RATE))
    e[:a] = np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    e[n - r:] *= np.cos(np.linspace(0, np.pi / 2, r)) ** 2
    return e


def put(bus, at, x, gain=1.0, pan=0.0, send=0.0):
    """Pose un son à `at` secondes ; pan de -1 (gauche) à 1 (droite) ; send : la part qui part dans l'écho."""
    i = int(at * RATE)
    if i >= N:
        return
    x = x[: N - i] * gain
    stereo = np.stack([x * np.cos((pan + 1) * np.pi / 4), x * np.sin((pan + 1) * np.pi / 4)], axis=1) * np.sqrt(2)
    bus[i:i + len(x)] += stereo
    if send:
        room[i:i + len(x)] += stereo * send


# ——— Les bruits du jeu ———
def blip():
    x = glide(880, 1320, 0.09, "tri")
    return x * swell(len(x), 0.004, 0.05)


def rise():                   # un hologramme monte
    x = glide(240, 920, 0.6) * 0.5 + hiss(0.6, 900, 3200, 500) * 0.3
    return x * swell(len(x), 0.06, 0.3)


def place():                  # un navire se pose sur l'eau
    t = clock(0.4)
    x = np.zeros(len(t))
    thump = glide(220, 70, 0.24) * np.exp(-clock(0.24) * 14)
    x[: len(thump)] += thump
    return x + hiss(0.4, 2500, 900, 900) * np.exp(-t * 10) * 0.3


def plop():
    t = clock(0.4)
    x = hiss(0.4, 1600, 400, 300) * np.exp(-t * 9) * 0.5
    drop = glide(160, 60, 0.2) * np.exp(-clock(0.2) * 16) * 0.6
    x[: len(drop)] += drop
    return x


def ping(pitch=1320):         # le sonar
    t = clock(1.6)
    return np.sin(2 * np.pi * pitch * t * (1 - 0.006 * t)) * np.exp(-t * 4.2) * swell(len(t), 0.003, 0.3)


def launch():                 # un missile part
    t = clock(1.35)
    x = hiss(1.35, 500, 2600, 350) * swell(len(t), 0.08, 0.9) + hiss(1.35, 3500, 6500, 1200) * swell(len(t), 0.2, 1.0) * 0.25
    kick = glide(180, 90, 0.3, "saw") * np.exp(-clock(0.3) * 9) * 0.35
    x[: len(kick)] += kick
    return x


def boom(size=1.0):           # une explosion : le claquement, le souffle, le grave
    dur = 1.3 * size
    t = clock(dur)
    noise = rng.standard_normal(len(t))
    x = low(noise, 2600) * np.exp(-t * 10) * 0.55 + low(noise, 700) * np.exp(-t * 5 / size) * 0.8 + low(noise, 170, 4) * np.exp(-t * 2.6 / size) * 1.6
    sub = glide(96, 36, 0.7 * size) * np.exp(-clock(0.7 * size) * 4.5 / size) * 1.1
    x[: len(sub)] += sub
    crack = high(rng.standard_normal(int(0.014 * RATE)), 1800) * np.linspace(1, 0, int(0.014 * RATE)) ** 2 * 0.7
    x[: len(crack)] += crack
    return x * swell(len(t), 0.002, 0.25)


def sunk():                   # le navire coulé explose, puis s'enfonce
    x = np.zeros(int(2.0 * RATE))
    b = boom(1.5)
    x[: len(b)] += b
    fall = glide(260, 45, 1.3, "saw") * swell(int(1.3 * RATE), 0.02, 0.8) * 0.16
    x[int(0.15 * RATE): int(0.15 * RATE) + len(fall)] += fall
    return x


def splash():                 # un tir dans l'eau
    t = clock(0.85)
    x = hiss(0.85, 2400, 500, 700) * np.exp(-t * 4.5) * swell(len(t), 0.01, 0.2)
    drop = glide(140, 50, 0.25) * np.exp(-clock(0.25) * 12) * 0.55
    x[: len(drop)] += drop
    return x


MISSILES = 0
for at, name in CUES:
    if at < LIT and name == "rise":
        continue              # l'écran n'est pas encore allumé
    if name == "blip":
        put(fx, at, blip(), 0.1)
    elif name == "rise":
        put(fx, at, rise(), 0.2, send=0.5)
    elif name == "place":
        put(fx, at, place(), 0.34, pan=-0.15, send=0.2)
    elif name == "plop":
        put(fx, at, plop(), 0.22, pan=0.2, send=0.2)
    elif name == "radar":
        for k in range(3):
            put(fx, at + 0.28 * k, ping(), 0.12, send=0.9)
    elif name == "launch":    # les tirs du joueur partent de la droite, ceux de l'ennemi d'en face
        MISSILES += 1
        put(fx, at, launch(), 0.22, pan=0.35 if MISSILES <= 3 else -0.25, send=0.25)
    elif name == "boom":
        put(fx, at, boom(), 0.5, send=0.35)
    elif name == "crack":     # la coque qui saute, d'un bout à l'autre du navire coulé
        put(fx, at, boom(0.55), 0.24, pan=0.2, send=0.35)
    elif name == "sunk":
        put(fx, at, sunk(), 0.6, send=0.4)
    elif name == "splash":
        put(fx, at, splash(), 0.3, send=0.3)

# ——— Le téléphone : il se couche, s'ouvre, s'allume ———
put(fx, 0.25, ping(990), 0.07, send=1.0)
breath = hiss(1.3, 180, 620, 220)
put(fx, LIE - 0.1, breath * np.hanning(len(breath)), 0.16, send=0.3)
hinge = glide(62, 128, OPEN[1] - OPEN[0])
put(fx, OPEN[0], hinge * np.hanning(len(hinge)), 0.1)
click = high(rng.standard_normal(int(0.02 * RATE)), 1500) * np.exp(-clock(0.02) * 300)
put(fx, OPEN[1], click, 0.14, send=0.4)
t = clock(3.0)
shimmer = sum(np.sin(2 * np.pi * f * t + k) for k, f in enumerate((587.33, 880.0, 1174.66))) * swell(len(t), 0.6, 2.2)
put(fx, LIT, shimmer, 0.022, send=1.0)

# ——— La montée avant l'explosion du navire coulé ———
SUNK = next((at for at, name in CUES if name == "sunk"), None)
if SUNK:
    lift = hiss(1.4, 260, 2300, 180) * np.linspace(0, 1, int(1.4 * RATE)) ** 2.2
    put(fx, SUNK - 1.4, lift, 0.2, send=0.2)

# ——— La musique : une nappe en ré mineur, un battement grave dans la bataille, ré majeur pour finir ———
t = np.arange(N) / RATE


def pad(notes):
    x = np.zeros((N, 2))
    for k, f in enumerate(notes):
        for side, detune in ((0, 0.9965), (1, 1.0035)):
            x[:, side] += signal.sawtooth(2 * np.pi * f * detune * t + k) * (0.8 + 0.2 * np.sin(2 * np.pi * (0.07 + 0.013 * k) * t + k))
    return signal.sosfilt(signal.butter(4, 520, btype="low", fs=RATE, output="sos"), x, axis=0) / len(notes)


turn = np.clip((t - (END - 0.4)) / 1.2, 0, 1)           # le passage du mineur au majeur
turn = turn * turn * (3 - 2 * turn)
music += pad((73.42, 110.0, 146.83, 174.61, 220.0)) * (np.clip(t / 2.5, 0, 1) * (1 - turn) * 0.16)[:, None]
music += pad((73.42, 110.0, 146.83, 185.0, 220.0, 293.66, 369.99)) * (turn * 0.24)[:, None]
BATTLE = next((at for at, name in CUES if name == "radar"), 8.1)
beat = glide(82, 58, 0.22) * np.exp(-clock(0.22) * 11)
tick = high(rng.standard_normal(int(0.03 * RATE)), 6000) * np.exp(-clock(0.03) * 160)
for k in range(int((END - BATTLE) / 0.25)):
    at = BATTLE + 0.25 * k
    if k % 2 == 0:
        put(music, at, beat, 0.2 if k % 4 == 0 else 0.11)
    else:
        put(music, at, tick, 0.016, pan=0.3 if k % 4 == 1 else -0.3)
put(fx, END + 0.25, ping(1174.66), 0.1, send=1.0)

# ——— L'écho : une grande pièce ———
tail = clock(2.2)
impulse = np.zeros((len(tail), 2))
for lo, hi, decay in ((120, 500, 2.4), (500, 2000, 3.0), (2000, 6000, 5.5)):
    grain = signal.sosfilt(signal.butter(2, [lo, hi], btype="band", fs=RATE, output="sos"), rng.standard_normal((len(tail), 2)), axis=0)
    impulse += grain * np.exp(-tail * decay)[:, None]
impulse[: int(0.012 * RATE)] = 0
impulse /= np.sqrt((impulse ** 2).sum(axis=0)).max()
echo = np.stack([signal.fftconvolve(room[:, c], impulse[:, c])[:N] for c in (0, 1)], axis=1) * 0.45


def hold(x, ceiling):
    """Retient les pointes au-dessus de `ceiling` : le volume baisse juste avant et remonte sans qu'on l'entende."""
    peaks = ndimage.maximum_filter1d(np.abs(x).max(axis=1), int(0.008 * RATE))
    gain = np.minimum(1, ceiling / np.maximum(peaks, 1e-9))
    window = np.hanning(int(0.008 * RATE))
    return x * ndimage.convolve1d(gain, window / window.sum(), mode="nearest")[:, None]


# la musique s'efface sous les explosions
loud = ndimage.uniform_filter1d(np.abs(fx).max(axis=1), int(0.25 * RATE))
music *= (1 / (1 + 5 * loud))[:, None]
bus = music + hold(fx, 0.5) + echo
bus = signal.sosfilt(signal.butter(2, 30, btype="high", fs=RATE, output="sos"), bus, axis=0)
bus = hold(bus, 0.45)

if __name__ == "__main__":
    scripts, picture, output = sys.argv[1:4]
    sys.path.insert(0, scripts)
    import stage

    print(len(CUES), "sons du jeu :", ", ".join(f"{at:.2f} {name}" for at, name in CUES))
    print(stage.finish(picture, output, SECONDS, 60, bus.astype("f4"), fade=0.5, lufs=-15))
