"""Bruitages du film, fabriqués pour lui (aucun enregistrement tiers) : audio/fx/*.wav, 48 kHz stéréo."""
import wave
from pathlib import Path

import numpy as np
from scipy import signal

RATE = 48000
OUT = Path(__file__).parent / "audio/fx"
OUT.mkdir(parents=True, exist_ok=True)


def save(name, mono, peak=.8):
    x = mono / max(1e-9, np.abs(mono).max()) * peak
    pcm = np.rint(np.repeat(x[:, None], 2, axis=1) * 32767).astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())


def t(seconds):
    return np.arange(int(seconds * RATE)) / RATE


rng = np.random.default_rng(11)

# Le doigt : un clic sec et mat.
x = t(.06)
tick = np.sin(2 * np.pi * 1500 * x) * np.exp(-x / .006) + .5 * np.sin(2 * np.pi * 620 * x) * np.exp(-x / .014)
tick[: int(.001 * RATE)] *= np.linspace(0, 1, int(.001 * RATE))
save("tick", tick, .6)

# Un ami tombe sur le terrain : une bulle qui descend, avec un petit corps grave.
x = t(.32)
freq = 300 + 420 * np.exp(-x / .028)
pop = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-x / .07)
pop += .35 * np.sin(2 * np.pi * 150 * x) * np.exp(-x / .05)
pop[: int(.004 * RATE)] *= np.linspace(0, 1, int(.004 * RATE))
save("pop", pop)

# Un écran en chasse un autre : un souffle filtré qui monte puis retombe (sommet à 170 ms).
x = t(.5)
noise = rng.normal(size=x.size)
env = np.where(x < .17, (x / .17) ** 2.2, np.exp(-(x - .17) / .09))
sos_lo = signal.butter(2, [500, 2600], "bandpass", fs=RATE, output="sos")
sos_hi = signal.butter(2, [1800, 7000], "bandpass", fs=RATE, output="sos")
mix = np.clip(x / .3, 0, 1)
whoosh = (signal.sosfilt(sos_lo, noise) * (1 - mix) + signal.sosfilt(sos_hi, noise) * mix) * env
save("whoosh", whoosh, .7)

# « Trouvé ! » : une note claire.
x = t(.7)
ping = (np.sin(2 * np.pi * 1318.5 * x) + .4 * np.sin(2 * np.pi * 2637 * x) + .15 * np.sin(2 * np.pi * 3955 * x)) * np.exp(-x / .16)
ping[: int(.003 * RATE)] *= np.linspace(0, 1, int(.003 * RATE))
save("ping", ping, .7)

# « Prochaine partie » : deux notes qui montent.
x = t(1.0)


def bell(f, start):
    y = np.zeros_like(x)
    n = int(start * RATE)
    z = x[: x.size - n]
    y[n:] = (np.sin(2 * np.pi * f * z) + .35 * np.sin(2 * np.pi * 2 * f * z)) * np.exp(-z / .22)
    y[n:n + 144] *= np.linspace(0, 1, 144)
    return y


save("chime", bell(987.8, 0) + bell(1480, .1), .7)
print(sorted(p.name for p in OUT.iterdir()))
