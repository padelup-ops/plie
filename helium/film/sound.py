"""La bande-son du film d'Hélium : de vrais enregistrements, posés sur ce que montre l'image.

    python film/sound.py <dossier scripts de Cinetic Studio> <image.mp4> <film.mp4>

Les chocs des pilules sont lus dans data/scene.json : chaque rebond de la physique fait un bruit, à son instant et à sa
force. La capsule qui cède, la prise notée et les billes sont les sons de l'app. La musique (piano droit, cordes, grosse
caisse) est jouée note par note avec les prises de rosace/film/sons. Tout est en CC0 : sons/SOURCES.md.

Tempo 120 (un temps = 0,5 s), ré majeur. Les questions montent sans se résoudre ; la musique s'arrête quand le doigt
appuie et repart quand la pilule cède ; à la fin, « I did. » donne enfin l'accord attendu.
Les instants sont ceux de T dans film.js : si l'un bouge, l'autre doit suivre.
"""

import functools
import json
import pathlib
import subprocess
import sys

import numpy as np
from scipy import ndimage, signal

RATE = 48000
SECONDS = 25.5
N = int(SECONDS * RATE)
BEAT = 0.5
HERE = pathlib.Path(__file__).resolve().parent
ROSACE = HERE.parents[1] / "rosace" / "film" / "sons"
rng = np.random.default_rng(11)

# ——— Les instants du film (secondes), comme T dans film.js ———
DOT, ROWS, DROP, PHONE = 0.42, (1.5, 1.75, 2, 2.25, 2.5, 2.75), 3.5, 5
HOLD, POP, LAND = (7, 9), (7.5, 9.5), (8.57, 10.57)
MENU, LATER, TAP, POUR, TAKE, POP3 = 10.75, 11.5, 13, 13.37, 15.75, 16.47
BURST, FULL, WEEK = (17.25, 17.5, 17.75), (17.53, 18.3, 18.55, 18.8), 19
AGAIN, SWAP, NAME, SIGN = 20.75, 21.75, 22.85, 23.5

music = np.zeros((N, 2))      # la musique
hands = np.zeros((N, 2))      # les gestes
room = np.zeros((N, 2))       # ce qui part dans l'écho


def find(name):
    for path in (HERE / "sons" / f"{name}.flac", ROSACE / f"{name}.flac", HERE.parent / "Helium" / "Sounds" / f"{name}.wav"):
        if path.exists():
            return path
    raise FileNotFoundError(name)


@functools.lru_cache(maxsize=None)
def take(name):
    """Une prise, ramenée au même volume perçu (ses 50 ms les plus fortes à -20 dBFS). Rend aussi son attaque et son pic."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(find(name)), "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-"],
                         capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "f4").reshape(-1, 2).astype(np.float64)
    power = signal.fftconvolve((x ** 2).mean(axis=1), np.ones(2400) / 2400)[: len(x)]
    x = x * (0.1 / np.sqrt(power.max()))
    level = np.abs(x).max(axis=1)
    fine = signal.fftconvolve(level, np.ones(240) / 240, mode="same")
    return x, int(np.argmax(level > level.max() * 0.1)), int(np.argmax(fine))


def lay(bus, x, at, db, pan=0.0, wet=0.0):
    """Pose un son à l'instant `at`, à `db` décibels ; pan de -1 (gauche) à 1 (droite) ; wet : part d'écho."""
    start = int(round(at * RATE))
    if start < 0:
        x, start = x[-start:], 0
    x = x[: max(0, N - start)] * 10 ** (db / 20)
    x = x * np.array([np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)]) * np.sqrt(2)
    bus[start:start + len(x)] += x
    if wet:
        room[start:start + len(x)] += wet * x


def soft(x, cutoff):
    return signal.sosfilt(signal.butter(1, cutoff, fs=RATE, output="sos"), x, axis=0)


def ends(x, attack, release):
    x = x.copy()
    a, r = min(len(x), int(attack * RATE)), min(len(x), int(release * RATE))
    if a:
        x[:a] *= np.sin(np.linspace(0, np.pi / 2, a))[:, None] ** 2
    if r:
        x[-r:] *= np.cos(np.linspace(0, np.pi / 2, r))[:, None] ** 2
    return x


def tuned(prefix, midi, suffix=""):
    """La prise la plus proche de la note voulue, accordée au besoin d'un ou deux demi-tons."""
    notes = sorted({int(p.stem.split("-")[1]) for p in ROSACE.glob(f"{prefix}-*{suffix}.flac")})
    near = min(notes, key=lambda n: abs(n - midi))
    assert abs(near - midi) <= 2, f"{prefix} : pas de prise assez proche de {midi}"
    x, onset, _ = take(f"{prefix}-{near}{suffix}")
    ratio = 2 ** ((midi - near) / 12)
    if ratio != 1:
        spots = np.arange(0, len(x) - 1, ratio)
        x = np.stack([np.interp(spots, np.arange(len(x)), x[:, c]) for c in (0, 1)], axis=1)
    return x, int(onset / ratio)


# ——— Les musiciens : jamais deux notes au même volume, jamais tout à fait sur la grille ———
def piano(midi, at, db, seconds=2.6, loose=0.006):
    x, onset = tuned("piano", midi)
    x = ends(x[: int(seconds * RATE)], 0, min(0.5, seconds * 0.5))
    # Sous la note, il n'y a que le choc de la touche et du plancher : dans l'aigu, il couvrirait la note.
    x = signal.sosfilt(signal.butter(3, 0.6 * 440 * 2 ** ((midi - 69) / 12), btype="high", fs=RATE, output="sos"), x, axis=0)
    db += rng.normal(0, 0.9)
    x = soft(x, np.clip(3600 * 2 ** ((db + 6) / 6), 1200, 9000))              # plus doux = plus sourd, comme un vrai toucher
    lay(music, x, at - onset / RATE + rng.normal(0, loose), db, np.clip((midi - 62) / 60, -0.4, 0.4), wet=0.35)


def bow(prefix, midi, at, seconds, db, attack=0.35, release=0.6, pan=0.0):
    """Une note tenue à l'archet ; les prises commencent un peu avant l'attaque."""
    x, _ = tuned(prefix, midi)
    lay(music, ends(x[: int((seconds + release) * RATE)], attack, release), at - 0.12, db, pan, wet=0.4)


turn = {}


def short(midi, at, db):
    """Un coup d'archet bref ; deux prises en alternance, pour ne pas entendre deux fois la même."""
    turn[midi] = turn.get(midi, 0) % 2 + 1
    x, onset = tuned("spiccato", midi, f"-{turn[midi]}")
    lay(music, soft(x, 3200), at - onset / RATE + rng.normal(0, 0.007), db + rng.normal(0, 1.1), -0.22, wet=0.35)


def drum(at, db, which=1):
    x, onset, _ = take(f"grosse-caisse-{which}")
    lay(music, ends(x[: int(1.4 * RATE)], 0, 0.8), at - onset / RATE, db, 0, wet=0.2)


def hand(name, at, db, pan=0.0, wet=0.12, on="attaque", part=None, cutoff=None, rate=1.0):
    """Un geste. on : ce qui tombe à l'instant `at`, l'attaque du son ou son pic. part : (début, fin) en secondes."""
    x, onset, peak = take(name)
    if part:
        x = ends(x[int(part[0] * RATE): int(part[1] * RATE)], 0.01, 0.05)
        onset, peak = 0, int(np.argmax(np.abs(x).max(axis=1)))
    if rate != 1:
        spots = np.arange(0, len(x) - 1, rate)
        x = np.stack([np.interp(spots, np.arange(len(x)), x[:, c]) for c in (0, 1)], axis=1)
        onset, peak = int(onset / rate), int(peak / rate)
    if cutoff:
        x = soft(x, cutoff)
    lay(hands, x, at - (onset if on == "attaque" else peak) / RATE, db, pan, wet)


# Les notes, en numéros MIDI (62 = ré 4).
A1, B1, D2, E2, FS2, G2, A2, B2, D3, E3, FS3, G3, A3, B3, CS4, D4, E4, FS4, G4, A4, B4, CS5, D5, E5, FS5, G5, A5, B5, D6 = (
    33, 35, 38, 40, 42, 43, 45, 47, 50, 52, 54, 55, 57, 59, 61, 62, 64, 66, 67, 69, 71, 73, 74, 76, 78, 79, 81, 83, 86)


def chord(notes, at, db, seconds=2.4, roll=0.018):
    for i, midi in enumerate(notes):
        piano(midi, at + i * roll, db - (1.5 if 0 < i < len(notes) - 1 else 0), seconds, loose=0.002)


def tick(at, db, pan=0.0, n=0):
    """Une petite pilule qui se pose."""
    hand(("chip-lay-1", "chips-collide-1", "chip-lay-2", "chips-collide-3", "chips-collide-2", "chips-collide-4")[n % 6], at, db, pan, wet=0.18, rate=1 + ((n * 5) % 7 - 3) * 0.02)


# ——— Les questions : une note par ligne, qui monte et ne se pose pas ———
hand("die-throw-1", DOT, -6, 0.3)                                              # la pilule tombe sous le « ? »
tick(DOT + 0.42, -15, 0.3, 1)
chord((D3, A3, E4), DOT, -7, 1.5)
for i, (at, midi) in enumerate(zip(ROWS, (A3, B3, D4, E4, FS4, A4))):
    piano(midi, at, -7 + i * 0.7, 1.1)
    piano(midi - 12, at, -13 + i * 0.7, 0.9)
    tick(at + 0.3, -13 + i * 0.5, 0.05 + i * 0.05, i)
    short((D3, D3, D3, E3, E3, E3)[i], at, -15 + i)
    short((D3, D3, D3, E3, E3, E3)[i], at + 0.125, -18 + i)
chord((A2, E3, B3, CS5), 3, -4, 1.0)
bow("violons", A4, 2.2, 1.35, -19, attack=1.2, release=0.35, pan=0.3)

# ——— La chute : les rebonds de la physique ———
hand("souffle-doux", 3.95, -9, 0.1, on="pic")
scene = json.loads((HERE / "data" / "scene.json").read_text())
paths, hits = {}, []
for n, frame in enumerate(scene["frames"][: int((HOLD[0] - scene["start"]) * 60)]):
    p = frame["p"]
    for i in range(0, len(p), 16):
        paths.setdefault(tuple(p[i + 8: i + 14]) + (p[i + 5], i if p[i + 5] == 3 else 0), []).append((n, p[i], p[i + 1]))
for path in paths.values():
    n, x, y = np.array(path, float).T
    v = np.diff(np.stack([x, y], 1), axis=0) * 60
    jump = np.linalg.norm(np.diff(v, axis=0), axis=1)
    last = -9
    for k in np.nonzero(jump > 170)[0]:                                        # avant 4,3 s, ce sont les départs, pas des chocs
        if n[k] - last > 6 and n[k] > 48:
            hits.append((scene["start"] + (n[k] + 1) / 60, jump[k], (x[k + 1] - 201) / 260))
            last = n[k]
for i, (at, force, side) in enumerate(sorted(hits)):
    level = -11 + 9 * min(1, np.log10(force / 170))
    tick(at, level, side, i)
    if force > 520:
        hand(f"die-throw-{1 + i % 4}", at, level - 5, side, wet=0.15)

# ——— La journée : la musique prend son pas quand le téléphone se referme ———
hand("livre-pose-2", PHONE, -7)
#        mélodie (temps, note)                                                    basse  arpège             violons
BARS = [([(0, FS4), (1, A4), (1.5, D5), (2.5, E5), (3, FS5)], D2, (A2, FS3, A3), None),
        ([(1, D5), (2, FS5), (2.5, E5), (3, D5)], B1, (FS2, D3, FS3), None),
        ([(1, D5), (2, B4), (2.5, D5), (3.5, G5)], G2, (D3, B3, D4), (G4, B4)),
        ([(0, FS5), (1, A5), (1.5, FS5), (2, E5), (3, CS5)], A2, (E3, CS4, E4), (E4, A4)),
        None,
        ([(1.5, B4), (2, D5), (3, FS5), (3.5, A5)], E2, (B2, G3, B3), (G4, B4)),
        ([(0, FS5), (0.5, A5), (1, B5), (1.5, D6), (2.5, A5), (3, FS5)], D2, (A2, FS3, A3), (FS4, A4)),
        ([(0, G5), (0.5, FS5), (1, D5), (1.5, E5), (2, B4)], G2, (D3, B3, D4), (G4, B4))]
for b, bar in enumerate(BARS):
    if not bar:
        continue
    melody, root, arp, upper = bar
    start, up = PHONE + b * 4 * BEAT, min(b, 6) * 0.45
    held = b in (1, 2)                                                         # le doigt appuie : un temps de silence
    for beat, midi in melody:
        piano(midi, start + beat * BEAT, -5 + up - (0 if beat == int(beat) else 1.4), 1.8)
    beats = 3 if b == 7 else 4
    for i in range(2 if held else 0, 2 * beats):
        k = (0, 1, 2, 3, 1, 2, 3, 2)[i]
        if i % 2 == 0 or b > 2:
            piano(root if k == 0 else arp[k - 1], start + i * BEAT / 2, -10 + up - (0 if i % 4 == 0 else 1.5), 1.2)
        low = root if root >= 36 else root + 12
        short(low + (12 if i in (3, 6) and low < 45 else 0), start + i * BEAT / 2, -15 + up + (2.5 if i % 4 == 0 else 0 if i % 2 == 0 else -2.5))
    first = start + BEAT if held else start
    drum(first, -8 + up, 1 + b % 2)
    if b != 7:
        drum(start + 2.5 * BEAT, -14 + up, 2 - b % 2)
    bow("violoncelles", root if root >= 36 else root + 12, first, beats * BEAT - (first - start), -15 + up, attack=0.2, release=0.4, pan=-0.25)
    if upper:
        for midi, pan in zip(upper, (0.2, 0.35)):
            bow("violons", midi, first, beats * BEAT - (first - start), -19 + up, release=0.4, pan=pan)

# Les billes : la musique s'écarte, des notes aiguës tombent avec elles
bow("violoncelles", G2, TAP, 2.2, -15, attack=0.3, release=0.8, pan=-0.25)
bow("violons", B4, TAP, 2.2, -21, attack=0.6, release=0.8, pan=0.3)
chord((G2, D3, A3), TAP, -9, 2.4)
for i, midi in enumerate((D6, B5, A5, FS5, D5, B5, A5, FS5, E5, B4, A5, FS5, D5, B4)):
    piano(midi, POUR + 0.13 + i * BEAT / 4, -11 + (1.5 if i % 4 == 0 else 0) - i * 0.12, 1.2)

# ——— Les gestes ———
for hold, pop, land in zip(HOLD, POP, LAND):
    hand("doigt-3", hold, -4)
    bow("violoncelles", A2, hold, 0.42, -13, attack=0.4, release=0.06)
    hand("pop", pop, -2, wet=0.2)
    hand("pop-1", pop, -7, wet=0.2)
    hand("souffle-doux", pop + 0.45, -16, -0.1, on="pic")
    hand("pose", land, -5, -0.3)
    hand("impactglass-light-001", land, -14, -0.3, wet=0.4)
hand("doigt-1", MENU, -4, 0.3)
hand("carte-glissee-5", MENU + 0.12, -14, 0.3, on="pic")
hand("doigt-2", LATER, -4, 0.1)
hand("carte-glissee-1", LATER + 0.2, -13, 0.1, on="pic")
hand("doigt-3", TAP, -4)
hand("pop-2", POUR - 0.02, -9)
hand("billes", POUR + 0.1, -7, wet=0.25)
hand("doigt-1", TAKE, -3)
hand("souffle-2", TAKE + 0.45, -17, on="pic", cutoff=4000)
hand("pop", POP3, -4, wet=0.2)
for i, at in enumerate(BURST):
    hand("pop", at, -3 + i * 0.5, (i - 1) * 0.2, wet=0.2, rate=1 + i * 0.06)
    hand("pop-1", at, -8, (i - 1) * 0.2, wet=0.2, rate=1 + i * 0.06)
for i, at in enumerate(FULL):
    hand("pose", at, -7 + i * 0.6, -0.3, rate=1 + i * 0.07)
    hand("impactglass-light-003", at, -15 + i, -0.3, wet=0.4, rate=1 + i * 0.09)

# ——— La semaine : sept anneaux, sept notes ———
hand("souffle-doux", WEEK + 0.25, -9, on="pic")
for i, midi in enumerate((D4, FS4, A4, B4, D5, FS5, A5)):
    tick(WEEK + 0.42 + i * 0.06, -15, -0.6 + i * 0.2, i)

# ——— La question revient, seule ; puis la réponse ———
chord((D3, A3, E4), AGAIN + 0.05, -8, 1.3)
bow("violons", A4, AGAIN, 1.0, -21, attack=0.5, release=0.3, pan=0.3)
hand("die-throw-1", AGAIN + 0.5, -7, 0.3)
piano(CS5, AGAIN + 0.5, -8, 1.0)
hand("souffle-2", SWAP + 0.2, -15, on="pic", cutoff=4500)
piano(A4, SWAP, -6, 1.0)
piano(B4, SWAP + 0.21, -5, 1.0)
chord((A2, E3, A3, CS5), SWAP + 0.42, -4, 1.1)
tick(SWAP + 0.42, -7, 0.35, 0)
hand("souffle-doux", NAME + 0.2, -14, on="pic")
HIT = NAME + 0.45                                                              # la pilule se pose sur le « i »
hand("die-throw-1", HIT, -7, 0.05)
hand("impactglass-light-001", HIT, -11, 0.05, wet=0.5)
drum(HIT, -6, 1)
chord((D2, A2, D3, FS3, A3, D4, FS4, D5), HIT, -4, 3.0, roll=0.02)
bow("violoncelles", D2, HIT, 1.6, -11, attack=0.1, release=0.9, pan=-0.25)
bow("violons", FS4, HIT, 1.6, -15, attack=0.2, release=0.9, pan=0.2)
bow("violons", A4, HIT, 1.6, -15, attack=0.2, release=0.9, pan=0.35)
for i, midi in enumerate((A4, D5, E5, FS5, A5)):                               # les cinq autres pilules se rangent
    at = SIGN + 0.35 + i * 0.125
    tick(at, -10, -0.4 + i * 0.2, i)
    piano(midi, at, -8 + i * 0.5, 2.0)

# ——— La pièce : un écho court, dont les aigus s'éteignent plus vite que les graves ———
tail_t = np.arange(int(1.6 * RATE)) / RATE
impulse = np.zeros((len(tail_t), 2))
for low, high, decay in ((120, 500, 3.6), (500, 2000, 4.4), (2000, 6000, 7.5)):
    grain = signal.sosfilt(signal.butter(2, [low, high], btype="band", fs=RATE, output="sos"), rng.standard_normal((len(tail_t), 2)), axis=0)
    impulse += grain * np.exp(-tail_t * decay)[:, None]
impulse[: int(0.014 * RATE)] = 0
impulse /= np.sqrt((impulse ** 2).sum(axis=0)).max()
echo = np.stack([signal.fftconvolve(room[:, c], impulse[:, c])[:N] for c in (0, 1)], axis=1) * 0.5


def hold(x, ceiling):
    """Retient les pointes au-dessus de `ceiling` : le volume baisse 4 ms avant et remonte sans qu'on l'entende."""
    peaks = ndimage.maximum_filter1d(np.abs(x).max(axis=1), int(0.008 * RATE))
    gain = np.minimum(1, ceiling / np.maximum(peaks, 1e-9))
    window = np.hanning(int(0.008 * RATE))
    return x * ndimage.convolve1d(gain, window / window.sum(), mode="nearest")[:, None]


bus = music + 1.15 * hold(hands, 0.34) + echo
bus = signal.sosfilt(signal.butter(2, 32, btype="high", fs=RATE, output="sos"), bus, axis=0)
bus = hold(bus, 0.3)
fade = int(0.5 * RATE)
bus[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade))[:, None] ** 2

if __name__ == "__main__":
    scripts, picture, output = sys.argv[1:4]
    sys.path.insert(0, scripts)
    import stage

    print(len(hits), "chocs :", ", ".join(f"{at:.2f}" for at, _, _ in sorted(hits)))
    print(stage.finish(picture, output, SECONDS, 60, bus.astype("f4"), fade=0.4, lufs=-15))
