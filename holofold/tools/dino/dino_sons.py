"""Prépare les trois sons des dinosaures à partir de deux enregistrements du domaine public (CC0).

    python3 dino_sons.py <dossier des sources> <dossier de sortie>

Le dossier des sources contient, en WAV mono 16 bits à 44,1 kHz (par exemple `ffmpeg -i x.mp3 -ac 1 -ar 44100 x.wav`) :
  trex_calls.wav   « T-rex Calls », de CaveboyTup (OpenGameArt, CC0)
  stomp_01.wav     tiré de « 80 CC0 creature SFX #2 », de rubberduck (OpenGameArt, CC0)
Les fichiers de sortie sont des WAV ; l'app embarque leur version AAC :
    ffmpeg -i trex-roar.wav -c:a aac -b:a 96k -ar 44100 -ac 1 trex-roar.m4a
"""
import sys, wave
import numpy as np

RATE = 44100

def load(path):
    w = wave.open(path, "rb")
    assert w.getsampwidth() == 2 and w.getnchannels() == 1 and w.getframerate() == RATE, path
    return np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(float) / 32768

def save(path, x):
    w = wave.open(path, "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
    w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    w.close()
    print(path.split("/")[-1], "%.2f s" % (len(x) / RATE), "crête %.2f" % np.abs(x).max())

def shape(x, fade_in, fade_out, peak):
    x = x.copy()
    a, b = int(fade_in * RATE), int(fade_out * RATE)
    x[:a] *= np.linspace(0, 1, a) ** 2
    x[-b:] *= np.linspace(1, 0, b) ** 2
    return x / np.abs(x).max() * peak

def step(stomp):
    """Le choc d'un pas. Presque toute l'énergie de l'enregistrement est sous 300 Hz, qu'un haut-parleur de
    téléphone ne rend pas : il est lu 1,4 fois plus vite, légèrement saturé, et mêlé à un souffle très bref entre
    250 et 1800 Hz, qui est le choc lui-même."""
    stomp = stomp[:int(0.40 * RATE)]
    n = int(len(stomp) / 1.4)
    low = np.interp(np.arange(n) * 1.4, np.arange(len(stomp)), stomp)
    low = np.tanh(low * 3) / np.tanh(3)
    rng = np.random.default_rng(7)
    spec = np.fft.rfft(rng.standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / RATE)
    band = np.exp(-0.5 * ((np.log(np.maximum(f, 1)) - np.log(650)) / 0.55) ** 2)
    hit = np.fft.irfft(spec * band, n)
    t = np.arange(n) / RATE
    hit *= np.exp(-t / 0.045) * np.minimum(1, t / 0.002)
    hit /= np.abs(hit).max()
    mix = 0.5 * low / np.abs(low).max() + 0.8 * hit
    b = int(0.08 * RATE)
    mix[-b:] *= np.linspace(1, 0, b) ** 2
    return mix / np.abs(mix).max() * 0.75

if __name__ == "__main__":
    src, out = sys.argv[1], sys.argv[2]
    calls = load(src + "/trex_calls.wav")
    # Le cri court du début : il monte, culmine à mi-course et retombe en 1,3 s, comme l'animation d'attaque.
    save(out + "/trex-roar.wav", shape(calls[int(0.20 * RATE):int(1.52 * RATE)], 0.02, 0.10, 0.9))
    # Un long mugissement grave, coupé à 2,3 s avec une fin en fondu : la voix du sauropode.
    save(out + "/diplodocus-call.wav", shape(calls[int(4.12 * RATE):int(6.42 * RATE)], 0.05, 0.75, 0.7))
    save(out + "/dino-step.wav", step(load(src + "/stomp_01.wav")))
