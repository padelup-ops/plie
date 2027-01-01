"""Les instruments des films de Rosace : de vraies prises de studio (sons/, licence CC0), posées à l'instant voulu.

    import instruments as band
    band.start(28.8, seed=11)            # la durée du film
    band.piano(62, 0.5, -5)              # ré 4, à 0,5 s, à -5 dB
    bus = band.finish()                  # musique, gestes et écho de la pièce

Servi par sound.py (le film de lancement) et reddit_sound.py (la démonstration).
"""

import functools
import pathlib
import subprocess

import numpy as np
from scipy import ndimage, signal

RATE = 48000
SONS = pathlib.Path(__file__).resolve().parent / "sons"
N = 0
rng = None
music = hands = room = None


def start(seconds, seed):
    """Trois pistes vides : la musique, les gestes, et ce qui part dans l'écho."""
    global N, rng, music, hands, room
    N = int(seconds * RATE)
    rng = np.random.default_rng(seed)
    music, hands, room = np.zeros((N, 2)), np.zeros((N, 2)), np.zeros((N, 2))
    turn.clear()


@functools.lru_cache(maxsize=None)
def take(name):
    """Une prise, ramenée au même volume perçu (ses 50 ms les plus fortes à -20 dBFS). Rend aussi son attaque et son pic."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(SONS / f"{name}.flac"), "-f", "f32le", "-ac", "2", "-ar", str(RATE), "-"],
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
    notes = sorted({int(p.stem.split("-")[1]) for p in SONS.glob(f"{prefix}-*{suffix}.flac")})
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
D2, A2, D3, FS3, A3, D4, E4, FS4, G4, A4, B4, CS5, D5, E5, FS5, G5, A5, B5, D6 = 38, 45, 50, 54, 57, 62, 64, 66, 67, 69, 71, 73, 74, 76, 78, 79, 81, 83, 86


def hold(x, ceiling):
    """Retient les pointes au-dessus de `ceiling` : le volume baisse 4 ms avant et remonte sans qu'on l'entende."""
    peaks = ndimage.maximum_filter1d(np.abs(x).max(axis=1), int(0.008 * RATE))
    gain = np.minimum(1, ceiling / np.maximum(peaks, 1e-9))
    window = np.hanning(int(0.008 * RATE))
    return x * ndimage.convolve1d(gain, window / window.sum(), mode="nearest")[:, None]


def finish():
    """Ajoute la pièce, retient les pointes, et rend le son du film."""
    # ——— La pièce : un écho court, dont les aigus s'éteignent plus vite que les graves ———
    tail_t = np.arange(int(1.6 * RATE)) / RATE
    impulse = np.zeros((len(tail_t), 2))
    for low, high, decay in ((120, 500, 3.6), (500, 2000, 4.4), (2000, 6000, 7.5)):
        grain = signal.sosfilt(signal.butter(2, [low, high], btype="band", fs=RATE, output="sos"), rng.standard_normal((len(tail_t), 2)), axis=0)
        impulse += grain * np.exp(-tail_t * decay)[:, None]
    impulse[: int(0.014 * RATE)] = 0
    impulse /= np.sqrt((impulse ** 2).sum(axis=0)).max()
    echo = np.stack([signal.fftconvolve(room[:, c], impulse[:, c])[:N] for c in (0, 1)], axis=1) * 0.5

    bus = music + hold(hands, 0.34) + echo
    bus = signal.sosfilt(signal.butter(2, 32, btype="high", fs=RATE, output="sos"), bus, axis=0)
    bus = hold(bus, 0.3)
    fade = int(0.7 * RATE)
    bus[-fade:] *= np.cos(np.linspace(0, np.pi / 2, fade))[:, None] ** 2
    return bus
