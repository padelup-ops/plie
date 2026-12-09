"""Fabrique les sons de l'anneau : l'objet qui apparaît (holo-rise), celui qui repart (holo-fall), et le carillon
de la surprise des fêtes (holo-fete).

    python3 holo_sons.py <dossier de sortie>

Tout est calculé ici, sans aucun enregistrement : il n'y a pas de droits à demander. Les fichiers de sortie sont des
WAV mono 16 bits à 44,1 kHz ; l'app embarque leur version AAC :
    ffmpeg -i holo-rise.wav -c:a aac -b:a 96k -ar 44100 -ac 1 holo-rise.m4a

L'apparition dure 1,25 s dans l'app (SceneManager.riseTime) : les faisceaux montent pendant le premier cinquième, puis
l'objet se dessine de bas en haut. Le son suit ce déroulé : une mise sous tension brève, un souffle qui monte, et une
note claire quand l'objet est entier. Le haut-parleur d'un téléphone ne rend presque rien sous 300 Hz : l'énergie est
placée au-dessus.
"""
import sys, wave
import numpy as np

RATE = 44100


def save(path, x):
    w = wave.open(path, "wb")
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
    w.writeframes((np.clip(x, -1, 1) * 32767).astype("<i2").tobytes())
    w.close()
    print(path.split("/")[-1], "%.2f s" % (len(x) / RATE), "crête %.2f" % np.abs(x).max())


def loud(x, peak):
    """Ramène le son à `peak` en arrondissant ses crêtes : plus de niveau pour la même pointe."""
    x = x / np.abs(x).max()
    return np.tanh(1.7 * x) / np.tanh(1.7) * peak


def clock(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def smooth(u):
    u = np.clip(u, 0, 1)
    return u * u * (3 - 2 * u)


def tone(freq):
    """Un son dont la hauteur suit `freq` (en Hz, un nombre par échantillon), avec deux harmoniques."""
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    return np.sin(phase) + 0.32 * np.sin(2 * phase) + 0.12 * np.sin(3 * phase)


def breath(n, low, high, seed):
    """Un souffle : du bruit gardé entre `low` et `high` Hz."""
    spec = np.fft.rfft(np.random.default_rng(seed).standard_normal(n))
    f = np.fft.rfftfreq(n, 1 / RATE)
    spec *= smooth((f - low * 0.7) / (low * 0.3)) * (1 - smooth((f - high) / (high * 0.4)))
    x = np.fft.irfft(spec, n)
    return x / np.abs(x).max()


def comb(x, delay):
    """Ajoute au son sa copie retardée de `delay` secondes (un nombre par échantillon) : le retard qui glisse donne
    le balayage d'un « jet », celui qu'on associe à un hologramme qui s'allume."""
    at = np.arange(len(x)) - delay * RATE
    return x + 0.75 * np.interp(at, np.arange(len(x)), x, left=0)


def bell(t, start, notes, decay):
    """Une note claire qui s'éteint : quelques partiels, chacun avec sa durée."""
    u = t - start
    on = u >= 0
    out = np.zeros_like(t)
    for freq, level, life in notes:
        out[on] += level * np.sin(2 * np.pi * freq * u[on]) * np.exp(-u[on] / (decay * life))
    out[on] *= np.minimum(1, u[on] / 0.004)
    return out


def rise():
    t = clock(1.75)
    n = len(t)
    # Mise sous tension : une montée très brève, pendant que les faisceaux sortent de l'anneau.
    u = t / 0.24
    spark = tone(320 * (2100 / 320) ** np.clip(u, 0, 1) ** 1.3)
    spark *= smooth(u * 4) * (1 - smooth((u - 0.75) / 0.25)) * 0.5
    # Le balayage : la hauteur monte pendant que l'objet se dessine, et frémit de plus en plus vite.
    v = np.clip((t - 0.12) / 1.08, 0, 1)
    glide = tone(260 * (1320 / 260) ** (v ** 0.85) * (1 + 0.012 * np.sin(2 * np.pi * (9 + 22 * v) * t)))
    glide *= smooth(v * 5) ** 1.5 * (0.35 + 0.65 * v) * (1 - smooth((t - 1.16) / 0.10))
    glide *= 1 - 0.28 * (0.5 + 0.5 * np.sin(2 * np.pi * (14 + 30 * v) * t))
    # Le souffle, passé dans un retard qui se resserre : le « jouf ».
    air = breath(n, 500, 6500, 11) * smooth(v * 3) * (0.25 + 0.75 * v ** 1.4) * (1 - smooth((t - 1.14) / 0.14))
    air = comb(air, 0.0052 * (1 - v) ** 1.6 + 0.00025)
    air /= np.abs(air).max()
    # L'objet est entier : un accord clair (sol, ré, sol), qui s'éteint.
    chime = bell(t, 1.17, [(1568.0, 1.0, 1.0), (2349.3, 0.55, 0.8), (3136.0, 0.4, 0.6), (4698.6, 0.12, 0.4)], 0.17)
    chime *= 1 + 0.18 * np.sin(2 * np.pi * 11 * t)
    mix = 0.55 * spark + 0.42 * glide + 0.55 * air + 0.5 * chime
    fade = int(0.06 * RATE)
    mix[-fade:] *= np.linspace(1, 0, fade) ** 2
    return loud(mix, 0.85)


def fall():
    t = clock(0.72)
    n = len(t)
    v = np.clip(t / 0.56, 0, 1)
    glide = tone(1250 * (230 / 1250) ** (v ** 0.8) * (1 + 0.01 * np.sin(2 * np.pi * 26 * t)))
    glide *= smooth(v * 12) * (1 - v) ** 1.2
    air = breath(n, 450, 6000, 23) * smooth(v * 10) * (1 - v) ** 1.5
    air = comb(air, 0.0004 + 0.005 * v ** 1.5)
    air /= np.abs(air).max()
    mix = 0.5 * glide + 0.6 * air
    fade = int(0.1 * RATE)
    mix[-fade:] *= np.linspace(1, 0, fade) ** 2
    return loud(mix, 0.62)


def fete():
    """Le carillon des fêtes : des grelots qui arrivent, puis quelques notes de clochettes qui montent et un accord
    qui reste. La mélodie est d'ici (un arpège de sol majeur) : aucun air connu n'est repris. Il est joué en même
    temps que l'apparition : les clochettes commencent quand le sapin est presque entier."""
    t = clock(4.6)
    n = len(t)
    # Les grelots : un souffle très aigu, secoué sept fois par seconde, qui enfle puis s'éloigne.
    shake = np.zeros(n)
    k = 0
    while 0.25 + k / 7 < 3.4:
        u = t - (0.25 + k / 7 + 0.012 * np.sin(k * 2.1))
        on = u >= 0
        shake[on] += (0.6 + 0.4 * (k % 2)) * np.exp(-u[on] / 0.045) * np.minimum(1, u[on] / 0.002)
        k += 1
    sleigh = breath(n, 4200, 10500, 31) * shake
    sleigh += 0.25 * shake * (np.sin(2 * np.pi * 6270 * t) + 0.7 * np.sin(2 * np.pi * 7900 * t))
    sleigh *= smooth(t / 0.9) * (1 - smooth((t - 2.3) / 1.2))
    sleigh /= np.abs(sleigh).max()
    # Les clochettes : sol, si, ré, sol, si, ré, puis l'accord. Chaque note a les partiels d'une petite cloche.
    def chime(start, freq, level, decay):
        return bell(t, start, [(freq, level, 1.0), (freq * 2.0, level * 0.35, 0.6), (freq * 2.76, level * 0.3, 0.45),
                               (freq * 5.4, level * 0.12, 0.25)], decay)
    notes = [(1.15, 783.99), (1.31, 987.77), (1.47, 1174.66), (1.63, 1567.98), (1.79, 1975.53), (1.95, 2349.32)]
    tune = np.zeros(n)
    for i, (start, freq) in enumerate(notes):
        tune += chime(start, freq, 0.6 + 0.07 * i, 0.5)
    for freq, level in [(1567.98, 1.0), (1975.53, 0.8), (2349.32, 0.8), (3135.96, 0.5)]:
        tune += chime(2.2, freq, level, 0.9)
    tune /= np.abs(tune).max()
    mix = 0.32 * sleigh + 0.75 * tune
    fade = int(0.3 * RATE)
    mix[-fade:] *= np.linspace(1, 0, fade) ** 2
    return loud(mix, 0.7)


if __name__ == "__main__":
    out = sys.argv[1]
    save(out + "/holo-rise.wav", rise())
    save(out + "/holo-fall.wav", fall())
    save(out + "/holo-fete.wav", fete())
