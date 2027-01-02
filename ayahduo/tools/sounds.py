"""AYAHDUO : les bruitages de l'appli, entièrement synthétisés ici : aucun enregistrement, aucun son sous licence.

    python3 tools/sounds.py            écrit AyahDuo/Content/sounds/*.wav
    python3 tools/sounds.py --check    n'écrit rien : vérifie que chaque bruitage de l'appli (Fx, Player.swift) a son fichier

Les instruments du film (film/sound.py) : un tambour sur cadre (« doum » grave, « tak » clair), des mains qui
claquent, un shaker, des souffles, des étincelles. Aucun instrument mélodique, aucune cloche, aucune voix : c'est
un choix, pour une appli qui porte sur le Coran et s'adresse à des familles qui n'ont pas toutes le même rapport
à la musique. Dans l'appli, aucun bruitage ne joue pendant une récitation, et le parent peut les couper.

Les sons sont courts et sans grave profond : ils doivent passer par le haut-parleur d'un téléphone.
Il faut numpy et scipy. Le tirage est fixé : relancer l'outil redonne exactement les mêmes fichiers.
"""
import pathlib
import re
import sys
import wave

HERE = pathlib.Path(__file__).resolve().parent
APP = HERE.parent / "AyahDuo"
OUT = APP / "Content" / "sounds"
RATE = 44100


def names():
    """Les bruitages que l'appli sait jouer : les cas de `Fx` dans Player.swift."""
    source = (APP / "Player.swift").read_text()
    return re.search(r"enum Fx: String, CaseIterable \{\s*case ([\w, ]+)\n", source).group(1).replace(" ", "").split(",")


def check():
    want, have = set(names()), {f.stem for f in OUT.glob("*.wav")}
    for n in sorted(want - have):
        print("ÉCHEC  ", n, ": pas de fichier")
    for n in sorted(have - want):
        print("ÉCHEC  ", n, ": ce fichier ne correspond à aucun bruitage de l'appli")
    print(f"BRUITAGES {len(want)} :", "tous là" if want == have else "à refaire (python3 tools/sounds.py)")
    sys.exit(0 if want == have else 1)


if "--check" in sys.argv:
    check()

import numpy as np  # noqa: E402
from scipy import signal  # noqa: E402

rng = np.random.default_rng(7)


def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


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
def doum():
    """Le coup grave du tambour sur cadre. Plus haut que dans le film : un téléphone ne rend pas le grave profond."""
    t = t_axis(0.38)
    freq = 118 + 70 * np.exp(-t / 0.03)
    skin = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.11)
    over = 0.5 * np.sin(2 * np.pi * np.cumsum(freq * 1.59) / RATE) * np.exp(-t / 0.07)
    ring = 0.28 * np.sin(2 * np.pi * np.cumsum(freq * 2.3) / RATE) * np.exp(-t / 0.045)
    slap = band(noise(0.38), 300, 1400) * np.exp(-t / 0.014) * 0.5
    return fade_edges(skin + over + ring + slap, 0.0006, 0.03)


def tak(bright=1.0):
    """Le coup clair : le bord de la peau."""
    t = t_axis(0.14)
    rim = band(noise(0.14), 1500, 5200) * np.exp(-t / 0.014) * 0.55 * bright
    skin = np.sin(2 * np.pi * 410 * t) * np.exp(-t / 0.022) * 0.5 + np.sin(2 * np.pi * 655 * t) * np.exp(-t / 0.012) * 0.3
    return fade_edges(rim + skin, 0.0004, 0.02)


def shaker(seconds=0.09):
    t = t_axis(seconds)
    env = np.minimum(1, t / 0.02) * np.exp(-t / (seconds * 0.4))
    return band(noise(seconds), low=5200) * env * 0.5


def clap():
    """Des mains : trois grains de bruit très rapprochés, puis la queue."""
    seconds = 0.2
    t = t_axis(seconds)
    env = np.zeros_like(t)
    for d in (0.0, 0.011, 0.023):
        env += np.where(t >= d, np.exp(-(t - d) / 0.006), 0)
    env += np.where(t >= 0.03, np.exp(-(t - 0.03) / 0.045), 0) * 0.7
    return fade_edges(band(noise(seconds), 850 + rng.uniform(-90, 90), 3600) * env * 0.42, 0.0004, 0.03)


# ——— Les bruitages ———
def tick(freq=1700.0, seconds=0.06):
    """Un petit coup bref, boisé."""
    t = t_axis(seconds)
    return fade_edges(np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.011) + 0.35 * np.sin(2 * np.pi * freq * 2.4 * t) * np.exp(-t / 0.005), 0.0003, 0.01)


def whoosh(seconds, low=400, high=5000):
    """Un souffle qui enfle : quelque chose arrive."""
    n = int(seconds * RATE)
    k = np.linspace(0, 1, n)
    src = noise(seconds)
    lo, hi = band(src, low, low * 3), band(src, high / 2.5, high)
    return (lo * (1 - k) + hi * k) * k ** 2.2 * np.minimum(1, (1 - k) * 60 + 0.02)


def pop(start=380.0, end=760.0, seconds=0.13):
    """Une bulle qui éclate vers le haut."""
    t = t_axis(seconds)
    freq = start * (end / start) ** np.minimum(1, t / (seconds * 0.5))
    return fade_edges(np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / (seconds * 0.42)), 0.002, 0.02)


def flare(seconds=0.55):
    """La flamme qui prend : un souffle sourd qui s'ouvre puis se calme."""
    t = t_axis(seconds)
    k = t / seconds
    body = band(noise(seconds), 260, 1600) * np.sin(np.pi * k ** 0.45) ** 2
    air = band(noise(seconds), low=3500) * k * (1 - k) * 1.6
    return fade_edges(body * 0.7 + air * 0.35, 0.01, 0.08)


def sparkle(seconds=0.7, grains=16, low=6000):
    """Des étincelles : de tout petits grains aigus, de plus en plus rares."""
    out = np.zeros(int(seconds * RATE))
    for i in range(grains):
        at = (i / grains) ** 1.6 * seconds * 0.8 + rng.uniform(0, 0.02)
        length = rng.uniform(0.012, 0.03)
        t = t_axis(length)
        grain = band(noise(length), low=low + rng.uniform(0, 3000)) * np.exp(-t / (length * 0.3)) * (1 - i / grains) ** 0.7
        start = int(at * RATE)
        end = min(len(out), start + len(grain))
        out[start:end] += grain[: end - start]
    return out


def mix(seconds, parts):
    """Pose chaque son à son instant : (son, instant, force)."""
    bus = np.zeros(int(seconds * RATE))
    for sound, at, gain in parts:
        start = int(round(at * RATE))
        end = min(len(bus), start + len(sound))
        bus[start:end] += gain * sound[: end - start]
    return bus


def applause(seconds, hands):
    """Quelques mains qui applaudissent, de moins en moins."""
    return mix(seconds, [(clap(), rng.uniform(0, seconds - 0.25) ** 1.0, rng.uniform(0.25, 0.6) * (1 - i / hands * 0.5)) for i in range(hands)])


# ——— Ce que l'appli fait entendre : (le son, sa crête en dB) ———
def sounds():
    return {
        # Un appui sur un grand bouton de l'enfant.
        "tap": (mix(0.11, [(pop(430, 690, 0.1), 0, 1)]), -15),
        # Une étape de la séance est franchie.
        "step": (mix(0.3, [(tak(0.9), 0, 0.6), (shaker(0.1), 0.02, 0.5), (pop(500, 820, 0.1), 0.075, 0.45)]), -11),
        # L'enregistrement est fini.
        "mic": (mix(0.26, [(tick(1250), 0, 1), (tick(1700), 0.1, 0.9)]), -14),
        # L'étoile : un souffle qui monte, tak tak doum, des mains, des étincelles.
        "star": (mix(1.55, [(whoosh(0.3), 0, 0.3), (tak(), 0.24, 0.5), (tak(1.15), 0.38, 0.6),
                            (doum(), 0.54, 0.9), (clap(), 0.54, 0.8), (pop(520, 1040, 0.14), 0.56, 0.45),
                            (sparkle(0.85, 18), 0.56, 0.55), (clap(), 0.76, 0.5), (clap(), 0.93, 0.38)]), -4),
        # La lanterne s'allume : la flamme prend, une bulle, des étincelles.
        "lantern": (mix(1.7, [(flare(0.55), 0, 0.6), (pop(380, 760), 0.32, 0.55), (doum(), 0.36, 0.55),
                              (sparkle(1.15, 22, 5500), 0.36, 0.6)]), -5),
        # « Encore une fois » : deux petites bulles égales, ni gaies ni tristes. Rien ne gronde l'enfant.
        "again": (mix(0.36, [(pop(360, 430, 0.12), 0, 1), (pop(360, 430, 0.12), 0.17, 0.85)]), -14),
        # Un encouragement : deux mains, une bulle.
        "cheer": (mix(0.7, [(clap(), 0, 0.7), (clap(), 0.14, 0.6), (pop(480, 900), 0.28, 0.5), (sparkle(0.36, 7), 0.3, 0.4)]), -8),
        # Un badge du Ramadan : un roulement, doum, des applaudissements.
        "badge": (mix(2.5, [(tak(), 0, 0.5), (tak(), 0.13, 0.55), (tak(), 0.26, 0.6), (tak(1.2), 0.35, 0.65),
                            (doum(), 0.47, 1.0), (clap(), 0.47, 0.8), (pop(520, 1040, 0.14), 0.49, 0.45),
                            (applause(1.5, 16), 0.6, 0.85), (sparkle(1.5, 30), 0.5, 0.55), (doum(), 0.97, 0.6)]), -4),
    }


def finished(x, peak_db):
    """Sans silence à la fin, la crête au niveau voulu, une sortie douce."""
    on = np.nonzero(np.abs(x) > np.abs(x).max() * 10 ** (-52 / 20))[0]
    x = fade_edges(x[: min(len(x), on[-1] + int(0.03 * RATE))], 0.0005, 0.03)
    return x / np.abs(x).max() * 10 ** (peak_db / 20)


def main():
    made = sounds()
    if sorted(made) != sorted(names()):
        sys.exit(f"ÉCHEC   les bruitages de l'outil ne sont pas ceux de l'appli : {sorted(made)} / {sorted(names())}")
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("*.wav"):
        old.unlink()
    for name, (x, peak_db) in made.items():
        x = finished(x, peak_db)
        with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(np.round(x * 32767).astype("<i2").tobytes())
        print(f"{name:8} {len(x) / RATE:.2f} s | crête {peak_db} dB | moyenne {20 * np.log10(np.sqrt(np.mean(x ** 2))):.0f} dB")
    print(f"BRUITAGES {len(made)} écrits dans {OUT.relative_to(HERE.parent)}")


if __name__ == "__main__":
    main()
