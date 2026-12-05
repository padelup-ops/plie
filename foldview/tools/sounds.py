"""FOLDVIEW CLOCK : fabrique les sonneries et les sons pour dormir (fichiers WAV dans App/Resources/Sounds).

    python3 foldview/tools/sounds.py

Tout est calculé : aucun échantillon venu d'ailleurs. Les sonneries servent aussi de son aux notifications
(moins de 30 secondes, WAV). Les ambiances bouclent sans raccord audible.
"""
import os
import wave

import numpy as np

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "App", "Resources", "Sounds")
rng = np.random.default_rng(7)


def t(seconds, rate=RATE):
    return np.arange(int(seconds * rate)) / rate


def save(name, samples, rate=RATE, peak=0.8):
    samples = np.asarray(samples, dtype=np.float64)
    top = np.max(np.abs(samples)) or 1.0
    data = (samples / top * peak * 32767).astype("<i2")
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(rate)
        f.writeframes(data.tobytes())
    print(f"{name}.wav  {len(data) / rate:.1f} s  {len(data) * 2 // 1024} Ko")


def place(track, start, sound, rate=RATE):
    """Ajoute un son dans une piste ; ce qui dépasse la fin revient au début (la piste boucle)."""
    i = int(start * rate) % len(track)
    n = len(sound)
    first = min(n, len(track) - i)
    track[i:i + first] += sound[:first]
    if first < n:
        track[:n - first] += sound[first:]


def bell(freq, seconds, decay=4.0, bright=0.35):
    """Une note de carillon : une fondamentale et des partiels un peu faux qui s'éteignent plus vite."""
    x = t(seconds)
    tone = np.sin(2 * np.pi * freq * x) \
        + bright * np.sin(2 * np.pi * freq * 2.76 * x) * np.exp(-x * 7) \
        + bright * 0.5 * np.sin(2 * np.pi * freq * 5.4 * x) * np.exp(-x * 12)
    return tone * np.minimum(1, x / 0.003) * np.exp(-x * decay)


def pluck(freq, seconds, decay=6.0):
    """Une lame de piano à pouces : attaque franche, son rond."""
    x = t(seconds)
    tone = np.sin(2 * np.pi * freq * x) + 0.25 * np.sin(2 * np.pi * freq * 3 * x) * np.exp(-x * 18) \
        + 0.4 * np.sin(2 * np.pi * freq * 0.5 * x) * np.exp(-x * 3)
    return tone * np.minimum(1, x / 0.002) * np.exp(-x * decay)


def note(semitones, base=440.0):
    return base * 2 ** (semitones / 12)


def lowpass(x, cutoff, rate=RATE):
    """Un filtre passe-bas simple, dans le domaine des fréquences : le signal est traité comme une boucle."""
    spectrum = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1 / rate)
    return np.fft.irfft(spectrum / (1 + (freqs / cutoff) ** 2), len(x))


def highpass(x, cutoff, rate=RATE):
    spectrum = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(len(x), 1 / rate)
    return np.fft.irfft(spectrum * (freqs ** 2 / (freqs ** 2 + cutoff ** 2)), len(x))


# MARK: Les sonneries (elles bouclent : la fin laisse un silence avant de reprendre)

def chime():
    """Carillon : un arpège qui monte, doux."""
    track = np.zeros(int(6.0 * RATE))
    for i, n in enumerate([0, 4, 7, 12, 7, 16, 12, 19]):
        place(track, 0.15 + i * 0.42, bell(note(n, 523.25), 2.6) * (0.8 + 0.2 * (i % 2)))
    return track


def bells():
    """Deux cloches claires qui se répondent : un réveil franc."""
    track = np.zeros(int(4.0 * RATE))
    for i in range(6):
        place(track, 0.05 + i * 0.5, bell(note(12 if i % 2 == 0 else 7, 587.33), 1.4, decay=5, bright=0.55))
    return track


def kalimba():
    """Un motif pentatonique, comme un piano à pouces."""
    track = np.zeros(int(6.4 * RATE))
    for i, n in enumerate([0, 7, 4, 9, 7, 12, 9, 4, 0, 7, 12, 16]):
        place(track, 0.1 + i * 0.4, pluck(note(n, 392.0), 1.6))
    return track


def pulse():
    """Des bips doux par groupes de trois."""
    track = np.zeros(int(3.0 * RATE))
    x = t(0.11)
    beep = np.sin(2 * np.pi * 1318.5 * x) * np.sin(np.pi * x / 0.11) ** 0.6
    for group in range(2):
        for i in range(3):
            place(track, 0.1 + group * 1.3 + i * 0.17, beep)
    return track


def birds():
    """Un réveil d'oiseaux : des sifflements qui glissent, sur un fond d'air léger."""
    seconds = 12.0
    track = np.zeros(int(seconds * RATE))
    start = 0.3
    while start < seconds - 1:
        base = rng.uniform(2400, 4200)
        for k in range(rng.integers(2, 6)):
            length = rng.uniform(0.06, 0.16)
            x = t(length)
            sweep = base * (1 + rng.uniform(-0.25, 0.35) * x / length) + 180 * np.sin(2 * np.pi * rng.uniform(18, 34) * x)
            chirp = np.sin(2 * np.pi * np.cumsum(sweep) / RATE) * np.sin(np.pi * x / length) ** 1.5
            place(track, start + k * rng.uniform(0.12, 0.2), chirp * rng.uniform(0.4, 1.0))
        start += rng.uniform(0.8, 1.9)
    air = lowpass(rng.standard_normal(len(track)), 900) * 0.6
    return track + air / np.max(np.abs(air)) * 0.05


# MARK: Les ambiances pour dormir (boucles : tout est construit sur une piste circulaire)

def rain(seconds=24.0, rate=22050):
    n = int(seconds * rate)
    hiss = highpass(lowpass(rng.standard_normal(n), 5200, rate), 500, rate)
    hiss /= np.max(np.abs(hiss))
    # L'averse respire lentement (périodes entières sur la boucle).
    x = np.arange(n) / rate
    swell = 0.8 + 0.12 * np.sin(2 * np.pi * 2 * x / seconds) + 0.08 * np.sin(2 * np.pi * 5 * x / seconds + 1)
    track = hiss * swell * 0.55
    # Des gouttes proches.
    for _ in range(int(seconds * 14)):
        length = rng.uniform(0.004, 0.012)
        d = np.arange(int(length * rate)) / rate
        drop = np.sin(2 * np.pi * rng.uniform(1500, 4200) * d) * np.exp(-d / (length * 0.3))
        place(track, rng.uniform(0, seconds), drop * rng.uniform(0.05, 0.3), rate)
    rumble = lowpass(rng.standard_normal(n), 140, rate)
    return track + rumble / np.max(np.abs(rumble)) * 0.12


def waves(seconds=24.0, rate=22050):
    n = int(seconds * rate)
    x = np.arange(n) / rate
    surf = lowpass(rng.standard_normal(n), 1400, rate)
    surf /= np.max(np.abs(surf))
    foam = highpass(lowpass(rng.standard_normal(n), 6000, rate), 1800, rate)
    foam /= np.max(np.abs(foam))
    # Trois vagues par boucle : la houle monte lentement, casse, puis se retire en mousse.
    phase = (x * 3 / seconds) % 1
    swell = np.where(phase < 0.45, (phase / 0.45) ** 2.2, np.exp(-(phase - 0.45) * 5.5))
    wash = np.where(phase < 0.45, 0.0, np.exp(-(phase - 0.45) * 3.2) * (1 - np.exp(-(phase - 0.45) * 40)))
    deep = lowpass(rng.standard_normal(n), 220, rate)
    deep /= np.max(np.abs(deep))
    return surf * (0.12 + swell) * 0.8 + foam * wash * 0.35 + deep * 0.25


def noise(seconds=16.0, rate=22050):
    """Un bruit brun, sourd et régulier."""
    n = int(seconds * rate)
    brown = lowpass(rng.standard_normal(n), 420, rate)
    brown /= np.max(np.abs(brown))
    pink = lowpass(rng.standard_normal(n), 2600, rate)
    pink /= np.max(np.abs(pink))
    return brown + pink * 0.22


if __name__ == "__main__":
    save("chime", chime())
    save("bells", bells())
    save("kalimba", kalimba())
    save("pulse", pulse(), peak=0.6)
    save("birds", birds(), peak=0.7)
    save("rain", rain(), rate=22050, peak=0.7)
    save("waves", waves(), rate=22050, peak=0.75)
    save("noise", noise(), rate=22050, peak=0.6)
