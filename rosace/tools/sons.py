"""Les bruitages de l'appli, tirés des mêmes prises que ceux des films (film/sons, licence CC0) : cartes, papier, feutre, doigt.

    python3 tools/sons.py      # écrit Rosace/Sons/*.wav (numpy, scipy, ffmpeg)

Ils sont courts, mats et discrets : on les entend à peine dix fois par jour, jamais deux fois de suite sans qu'on l'ait voulu.
Chaque son est une liste de couches : (prise, instant en secondes, volume, coupe-aigus, extrait autour du pic ou None, vitesse).
Le volume final est celui des 50 ms les plus fortes, en dBFS : l'appli ne peut pas le régler, c'est ici que cela se décide.
"""
import pathlib
import sys
import wave

import numpy as np

HERE = pathlib.Path(__file__).resolve().parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE.parent / "film"))
import instruments as band  # noqa: E402

OUT = HERE.parent / "Rosace" / "Sons"
RATE = band.RATE

SOUNDS = {
    # La rosace : un éventail de cartes qui s'ouvre, un paquet que l'on referme, une carte que l'on frôle, une carte posée.
    "rosace-ouvre": (0.46, -25, [("doigt-1", 0, -17, 6000, None, 1), ("cartes-eventail", 0.0, 0, 7000, "décroît", 1.5)]),
    "rosace-ferme": (0.30, -29, [("cartes-poussees", 0, 0, 5000, (0.10, 0.18), 1.1)]),
    "secteur-1": (0.13, -33, [("carte-glissee-1", 0, 0, 6000, (0.03, 0.09), 1.1)]),
    "secteur-2": (0.13, -33, [("carte-glissee-2", 0, 0, 6000, (0.03, 0.09), 1.2)]),
    "secteur-3": (0.13, -33, [("carte-glissee-5", 0, 0, 6000, (0.03, 0.09), 1.15)]),
    "secteur-choisi": (0.30, -24, [("doigt-4", 0, 0, 6000, None, 1), ("cartes-poussees", 0.02, -7, 5000, (0.08, 0.18), 1.1)]),
    # Le pavé : il se pose, il clique comme une souris, il se range.
    "pave-ouvre": (0.30, -25, [("doigt-3", 0, -2, 6000, None, 1), ("carte-posee-2", 0.0, -3, 5000, (0.07, 0.16), 1)]),
    "pave-ferme": (0.22, -28, [("doigt-2", 0, 0, 5000, None, 0.9), ("carte-glissee-6", 0.01, -7, 5000, (0.05, 0.12), 1)]),
    "pave-clic": (0.16, -28, [("doigt-2", 0, 0, 5000, None, 1.1), ("souris-appui", 0, -4, 4500, None, 1), ("souris-relache", 0.06, -7, 4500, None, 1)]),
    # Le carnet : un trait de feutre quand c'est fait, une carte posée quand c'est noté, une page que l'on tourne.
    "fait": (0.40, -26, [("doigt-3", 0, -6, 6000, None, 1), ("feutre", 0.05, 0, 5200, "début", 1)]),
    "note": (0.32, -25, [("doigt-4", 0, -7, 6000, None, 1), ("carte-posee-2", 0.0, 0, 6000, (0.07, 0.2), 1)]),
    "pose": (0.34, -27, [("livre-pose-1", 0, 0, 5000, None, 1)]),            # le téléphone à plat, dans la présentation
    "page": (0.26, -32, [("carte-glissee-6", 0, 0, 5000, (0.08, 0.16), 1)]),
}


def layer(name, cutoff, cut, rate):
    x, onset, peak = band.take(name)
    if cut == "début":
        x = x[:int(0.34 * RATE)]
    elif cut == "décroît":                      # l'éventail s'emballe en fin de prise ; ici les premières cartes comptent autant
        x = x[max(0, onset - int(0.002 * RATE)):]
        x = x * 10 ** (np.linspace(0, -13, len(x)) / 20)[:, None]
    elif cut:
        x = x[max(0, peak - int(cut[0] * RATE)): peak + int(cut[1] * RATE)]
    else:
        x = x[max(0, onset - int(0.002 * RATE)):]
    if rate != 1:
        spots = np.arange(0, len(x) - 1, rate)
        x = np.stack([np.interp(spots, np.arange(len(x)), x[:, c]) for c in (0, 1)], axis=1)
    x = band.soft(band.soft(x, cutoff), cutoff)
    return band.ends(x, 0.012 if isinstance(cut, tuple) else 0.001, 0.05 if cut else 0.03)


def build(seconds, loud, layers):
    n = int(seconds * RATE)
    mix = np.zeros((n, 2))
    for name, at, db, cutoff, cut, rate in layers:
        x = layer(name, cutoff, cut, rate) * 10 ** (db / 20)
        start = int(at * RATE)
        x = x[: n - start]
        mix[start:start + len(x)] += x
    mono = mix.mean(axis=1)[:, None]
    mono = band.signal.sosfilt(band.signal.butter(2, 260, btype="high", fs=RATE, output="sos"), mono, axis=0)   # ce qu'un haut-parleur de téléphone ne rend pas
    mono = band.ends(mono, 0.001, min(0.08, seconds * 0.4))[:, 0]
    power = np.convolve(mono ** 2, np.ones(2400) / 2400)
    mono = mono * 10 ** (loud / 20) / np.sqrt(power.max())
    return band.hold(mono[:, None], 10 ** ((loud + 13) / 20))[:, 0]          # pas de pointe qui claque


def main():
    OUT.mkdir(exist_ok=True)
    made = {}
    for name, (seconds, loud, layers) in SOUNDS.items():
        x = made[name] = build(seconds, loud, layers)
        top = np.abs(x).max()
        assert top < 0.7, (name, top)
        with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes((x * 32767).round().astype("<i2").tobytes())
        begin = int(np.argmax(np.abs(x) > top * 0.1)) / RATE * 1000
        spectrum = np.abs(np.fft.rfft(x)) ** 2
        center = (np.fft.rfftfreq(len(x), 1 / RATE) * spectrum).sum() / spectrum.sum()
        print(f"{name:15} {seconds * 1000:4.0f} ms | crête {20 * np.log10(top):6.1f} dBFS | 50 ms fortes {loud} | attaque à {begin:4.1f} ms | centre {center:5.0f} Hz | fin {20 * np.log10(np.abs(x[-48:]).max() + 1e-9):5.0f} dB")


main()
