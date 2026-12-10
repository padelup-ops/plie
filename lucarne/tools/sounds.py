"""LUCARNE : fabrique les sons du jeu (aucun fichier externe, tout est synthétisé).

python3 lucarne/tools/sounds.py  ->  lucarne/Lucarne/Sounds/*.wav
"""
import os
import wave

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Lucarne", "Sounds")
rng = np.random.default_rng(11)


def save(name, signal, peak=0.9):
    signal = signal / (np.max(np.abs(signal)) + 1e-9) * peak
    data = (signal * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())


def t(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def noise(n):
    return rng.standard_normal(n)


def band(x, low, high):
    """Ne garde que les fréquences entre `low` et `high` (en Hz)."""
    spectrum = np.fft.rfft(x)
    freq = np.fft.rfftfreq(len(x), 1 / RATE)
    keep = np.exp(-0.5 * ((np.log(np.maximum(freq, 1)) - np.log(np.sqrt(low * high))) / (np.log(high / low) / 2.2)) ** 2)
    return np.fft.irfft(spectrum * keep, len(x))


def tap():
    x = t(0.09)
    return np.sin(2 * np.pi * 760 * x) * np.exp(-x * 60) + 0.3 * np.sin(2 * np.pi * 1520 * x) * np.exp(-x * 90)


def swoosh():
    """Le ballon part : un souffle court qui monte."""
    x = t(0.22)
    env = np.sin(np.pi * x / 0.22) ** 2
    return (band(noise(len(x)), 500, 2600) * 0.7 + band(noise(len(x)), 1800, 6000) * (x / 0.22) * 0.5) * env


def jump():
    """Le ballon décolle : une petite note qui grimpe."""
    x = t(0.2)
    freq = 300 + 520 * (x / 0.2) ** 0.7
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-x * 9) * np.minimum(1, x * 200)


def bounce():
    """Le ballon retombe : un « poc » de cuir gonflé."""
    x = t(0.18)
    freq = 210 - 90 * (x / 0.18)
    body = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-x * 26)
    return body + 0.25 * band(noise(len(x)), 800, 3000) * np.exp(-x * 120)


def kick():
    """Un pied frappe le ballon : sec et sourd."""
    x = t(0.26)
    freq = 150 - 85 * np.minimum(1, x / 0.1)
    body = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-x * 17)
    slap = band(noise(len(x)), 900, 5000) * np.exp(-x * 90)
    return body + 0.55 * slap


def slide():
    """Un tacle glissé : l'herbe qui frotte."""
    x = t(0.5)
    env = np.minimum(1, x * 30) * np.exp(-x * 5.5)
    return band(noise(len(x)), 1200, 7000) * env * (0.8 + 0.2 * np.sin(2 * np.pi * 23 * x))


def dodge():
    """Une esquive de justesse : deux notes vives qui montent."""
    x = t(0.3)
    first = np.sin(2 * np.pi * 880 * x) * np.exp(-x * 22)
    second = np.sin(2 * np.pi * 1318 * x) * np.exp(-np.maximum(0, x - 0.09) * 18) * (x > 0.09)
    return first + second


def post():
    """Le poteau : du métal creux qui sonne."""
    x = t(0.7)
    out = np.zeros(len(x))
    for freq, amp, decay in ((412, 1.0, 7), (1037, 0.6, 9), (1730, 0.35, 12), (2590, 0.2, 16)):
        out += amp * np.sin(2 * np.pi * freq * x) * np.exp(-x * decay)
    return out + 0.4 * band(noise(len(x)), 1500, 6000) * np.exp(-x * 140)


def whistle():
    """Le sifflet de l'arbitre, avec sa bille qui roule."""
    x = t(0.62)
    trill = 1 + 0.5 * np.sin(2 * np.pi * 38 * x)
    tone = np.sin(2 * np.pi * 2250 * x + 2.2 * np.sin(2 * np.pi * 38 * x)) + 0.5 * np.sin(2 * np.pi * 2310 * x)
    env = np.minimum(1, x * 60) * np.minimum(1, (0.62 - x) * 25)
    return (tone * trill + 0.25 * band(noise(len(x)), 2000, 6000)) * env


def roar(seconds, swell):
    """Le public : des milliers de voix, c'est un bruit rond qui enfle."""
    x = t(seconds)
    n = len(x)
    low = band(noise(n), 250, 1100)
    high = band(noise(n), 900, 3400)
    wobble = 0.75 + 0.25 * np.sin(2 * np.pi * 0.7 * x + 1.0) * np.sin(2 * np.pi * 2.3 * x)
    return (low + 0.6 * high) * wobble * swell(x)


def cheer():
    """But ! Le stade explose, puis retombe."""
    return roar(2.6, lambda x: np.minimum(1, x * 9) * np.exp(-np.maximum(0, x - 0.5) * 1.5))


def groan():
    """Le ballon est sorti : un « ooh » déçu, grave, qui descend."""
    x = t(1.3)
    n = len(x)
    freq = 330 - 110 * (x / 1.3)
    voices = sum(np.sin(2 * np.pi * np.cumsum(freq * k) / RATE + p) / k for k, p in ((1, 0.0), (2, 1.3), (3, 2.1)))
    crowd = band(noise(n), 200, 800)
    env = np.minimum(1, x * 8) * np.exp(-np.maximum(0, x - 0.3) * 2.6)
    return (0.5 * voices * band(noise(n), 2, 20) * 3 + crowd) * env


def crowd():
    """Le murmure du stade, en boucle : le début et la fin se fondent l'un dans l'autre."""
    seconds, lap = 7.0, 1.0
    whole = roar(seconds + lap, lambda x: 0.8 + 0.2 * np.sin(2 * np.pi * x / seconds))
    n, k = int(RATE * seconds), int(RATE * lap)
    out = whole[:n].copy()
    ramp = np.linspace(0, 1, k)
    out[:k] = out[:k] * ramp + whole[n:n + k] * (1 - ramp)
    return out


def fire():
    """Le ballon en feu : un grondement de flammes qui surgit, ronfle et crépite le temps du vol."""
    x = t(1.9)
    n = len(x)
    rumble = band(noise(n), 60, 420)
    hiss = band(noise(n), 700, 3200)
    # Le crépitement : de brèves étincelles, au hasard.
    sparks = np.zeros(n)
    for start in rng.integers(0, n - 900, 150):
        length = int(rng.integers(120, 700))
        sparks[start:start + length] += noise(length) * np.exp(-np.arange(length) / (length / 4)) * rng.uniform(0.3, 1.0)
    crackle = band(sparks, 1800, 7000)
    flutter = 0.7 + 0.3 * np.sin(2 * np.pi * 11 * x) * np.sin(2 * np.pi * 3.1 * x + 0.5)
    env = np.minimum(1, x * 30) * np.exp(-np.maximum(0, x - 1.1) * 3.2)
    return (rumble * 1.3 * flutter + hiss * 0.55 + crackle * 0.8) * env


def boom():
    """La frappe de feu s'écrase dans les filets : un coup sourd, un souffle, et des braises qui retombent."""
    x = t(1.3)
    n = len(x)
    drop = 95 * np.exp(-x * 5) + 38
    thud = np.sin(2 * np.pi * np.cumsum(drop) / RATE) * np.exp(-x * 4.5)
    blast = band(noise(n), 120, 1800) * np.exp(-x * 7)
    embers = band(noise(n), 2000, 8000) * np.exp(-x * 3) * (0.6 + 0.4 * np.sin(2 * np.pi * 17 * x))
    return thud * 1.6 + blast * 1.1 + embers * 0.35


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, maker, peak in (("tap", tap, 0.7), ("swoosh", swoosh, 0.7), ("jump", jump, 0.7), ("bounce", bounce, 0.85),
                              ("kick", kick, 0.95), ("slide", slide, 0.7), ("dodge", dodge, 0.7), ("post", post, 0.9),
                              ("whistle", whistle, 0.8), ("cheer", cheer, 0.95), ("groan", groan, 0.85),
                              ("crowd", crowd, 0.6), ("fire", fire, 0.95), ("boom", boom, 0.98)):
        save(name, maker(), peak)
        print("écrit", name)


if __name__ == "__main__":
    main()
