"""La bande-son du film de SaveGIF, entièrement synthétisée ici : aucun enregistrement, aucune musique sous licence.

    python film/sound.py <dossier scripts de Cinetic Studio> <image.mp4> <film.mp4>

L'ouverture n'a pas de rythme : la pastille se pose, file, revient, et le nom sonne. Le clair qui se répand
amène une pulsation à 120 (un temps = 0,5 s) sur laquelle tombent tous les appuis. Quand le film accélère le
GIF, l'arpège passe en doubles croches. À la fin, le nom sonne une seconde fois, plus plein, puis le silence.
Les instants sont ceux de T dans film.js : si l'un bouge, l'autre doit suivre.
"""

import sys

import numpy as np
from scipy import signal

RATE = 48000
SECONDS = 24.5
N = int(SECONDS * RATE)
BEAT = 0.5
rng = np.random.default_rng(11)

# ——— Les instants du film (secondes), comme T dans film.js ———
POP, PASS, FALL, BACK, DOCK = 0.5, 1.5, 2.0, 2.45, 3.0
FLOOD, PHONE, GROOVE = 4.25, 4.6, 5.0
PASTE, DETAIL, KEEP = 5.5, 6.0, 7.5
SIZES = (9.5, 10.5)
EDIT, TRIM, SPEED = 11.5, (12.5, 13.1), 14.0
CHAT, TOUCH, FIELD, SEND = 15.5, 16.5, 17.0, 17.5
OUT, PILL, NIGHT, NAME, SIGN = 18.5, 20.0, 20.45, 21.0, 22.0

bus = np.zeros((N, 2), dtype=np.float64)


def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def place(sound, at, gain=1.0, pan=0.0):
    """Pose un son (mono ou stéréo) à l'instant `at` ; pan de -1 (gauche) à 1 (droite)."""
    start = int(round(at * RATE))
    if start >= N or start < 0:
        return
    if sound.ndim == 1:
        left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        sound = np.stack([sound * left, sound * right], axis=1) * np.sqrt(2)
    end = min(N, start + len(sound))
    bus[start:end] += gain * sound[: end - start]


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


# ——— Les notes : la majeur. ———
A2 = 110.0
note = lambda n: A2 * 2 ** (n / 12)                    # demi-tons au-dessus du la grave
CHORDS = {                                             # fondamentale, puis les notes de l'arpège
    "A": (0, (12, 16, 19, 24)),
    "F#m": (-3, (9, 12, 16, 21)),
    "D": (5, (9, 14, 17, 21)),
    "E": (-5, (11, 16, 19, 23)),
}
ORDER = ("A", "F#m", "D", "E")


# ——— Les instruments ———
def bloop(start=420.0, end=880.0, seconds=0.16):
    """La pastille : une goutte, dont la hauteur glisse."""
    t = t_axis(seconds)
    freq = start * (end / start) ** np.minimum(1, t / (seconds * 0.55))
    body = np.sin(2 * np.pi * np.cumsum(freq) / RATE)
    return fade_edges(body * np.exp(-t / (seconds * 0.45)), 0.002, 0.02)


def tick(freq=1700.0, seconds=0.06):
    """Un appui : bref, boisé."""
    t = t_axis(seconds)
    return fade_edges(np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.011) + 0.35 * np.sin(2 * np.pi * freq * 2.4 * t) * np.exp(-t / 0.005), 0.0003, 0.01)


def whoosh(seconds, rising=True, low=300, high=4200):
    """Un souffle qui enfle (une chose qui arrive) ou qui retombe (une chose qui part)."""
    n = int(seconds * RATE)
    k = np.linspace(0, 1, n)
    src = noise(seconds)
    lo, hi = band(src, low, low * 3), band(src, high / 2.5, high)
    sweep = k if rising else 1 - k
    env = (k ** 2.2 if rising else (1 - k) ** 1.5) * np.minimum(1, (1 - k) * 60 + 0.02 if rising else k * 40)
    return (lo * (1 - sweep) + hi * sweep) * env


def kick():
    t = t_axis(0.3)
    freq = 48 + 80 * np.exp(-t / 0.03)
    return fade_edges(np.sin(2 * np.pi * np.cumsum(freq) / RATE) * np.exp(-t / 0.1), 0.0005, 0.02)


def snap():
    """Un claquement de doigts : deux grains de bruit très rapprochés."""
    seconds = 0.14
    t = t_axis(seconds)
    env = np.exp(-t / 0.006) + np.where(t >= 0.012, np.exp(-(t - 0.012) / 0.02), 0)
    return band(noise(seconds), 1400, 4200) * env * 0.5


def hat(seconds=0.04):
    t = t_axis(seconds)
    return band(noise(seconds), low=7500) * np.exp(-t / 0.01) * 0.5


def pluck(freq, seconds=0.32):
    """L'arpège : une lame de marimba, ronde, qui s'éteint vite."""
    t = t_axis(seconds)
    body = np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.09)
    bar = 0.35 * np.sin(2 * np.pi * freq * 4 * t) * np.exp(-t / 0.018)
    knock = band(noise(0.01), 1500, 5000) * np.linspace(1, 0, int(0.01 * RATE)) ** 2
    out = body + bar
    out[: len(knock)] += 0.25 * knock
    return fade_edges(out, 0.001, 0.03)


def bass(freq, seconds=0.26):
    t = t_axis(seconds)
    saw = 2 * ((freq * t) % 1) - 1
    return fade_edges(band(saw, high=260) * np.exp(-t / 0.17) + 0.7 * np.sin(2 * np.pi * freq * t) * np.exp(-t / 0.2), 0.003, 0.04)


def chime(freqs, seconds=2.2, bright=1.0):
    """Le nom : quelques notes claires qui tintent ensemble et s'éteignent lentement."""
    t = t_axis(seconds)
    out = np.zeros((len(t), 2))
    for i, f in enumerate(freqs):
        for ch, d in ((0, -0.0015), (1, 0.0015)):
            tone = np.sin(2 * np.pi * f * (1 + d) * t) + 0.3 * bright * np.sin(2 * np.pi * f * 2 * (1 + d) * t) * np.exp(-t / 0.25)
            out[:, ch] += tone * np.exp(-t / (seconds * (0.3 - 0.03 * i)))
    out *= np.minimum(1, t / 0.004)[:, None]
    return out / len(freqs)


def pad(freqs, seconds):
    """La nappe du dernier tiers : des dents de scie douces, à peine désaccordées."""
    t = t_axis(seconds)
    out = np.zeros((len(t), 2))
    for f in freqs:
        for ch, d in ((0, -0.003), (1, 0.003)):
            out[:, ch] += band(2 * ((f * (1 + d) * t) % 1) - 1, high=900)
    env = np.minimum(1, t / 0.25) * np.minimum(1, (seconds - t) / 0.4)
    return out * env[:, None] / len(freqs)


def riser(seconds):
    """La montée avant la pulsation : un souffle et une note qui grimpe d'une octave."""
    t = t_axis(seconds)
    k = t / seconds
    tone = np.sin(2 * np.pi * np.cumsum(note(12) * 2 ** k) / RATE) * k ** 2 * 0.5
    return fade_edges(whoosh(seconds, True, 400, 6000) * 0.8 + tone, 0.01, 0.03)


# ——— L'ouverture : la pastille et le nom ———
place(whoosh(0.3, True, 300, 1800), 0.05, 0.12)                         # la phrase monte
place(bloop(520, 900), POP - 0.06, 0.55, 0.15)                           # la pastille se pose
place(bloop(700, 480, 0.12), PASS - 0.18, 0.25, 0.2)                     # elle prend son élan
place(whoosh(0.42, False, 500, 6500), PASS, 0.55, 0.5)                   # elle file vers la droite
place(bloop(900, 1500, 0.2), PASS + 0.02, 0.3, 0.6)
place(whoosh(0.3, False, 200, 1400), FALL, 0.2)                          # la phrase tombe
place(whoosh(DOCK - BACK, True, 400, 6000), BACK, 0.5, -0.5)                    # elle revient par la gauche
place(kick(), DOCK, 0.8)                                                 # et s'amarre : le nom
place(bloop(660, 990, 0.14), DOCK, 0.5)
place(chime([note(24), note(28), note(31)], 1.8), DOCK, 0.6)
place(riser(GROOVE - FLOOD), FLOOD, 0.42)                                # le clair se répand

# ——— La pulsation, de 5 s à 20 s : pleine jusqu'à ce que le GIF sorte du téléphone, puis réduite à l'os ———
beats = np.arange(GROOVE, PILL - 0.01, BEAT)
for n, at in enumerate(beats):
    bar, step = divmod(n, 4)
    root, tones = CHORDS[ORDER[bar % 4]]
    thin = at >= OUT                                    # le GIF joue seul : grosse caisse, basse, arpège discret
    full = 9.0 <= at < OUT                              # l'arpège et le claquement entrent avec la troisième phrase
    place(kick(), at, 0.8 if not thin else 0.6)
    if step % 2 == 1 and not thin:
        place(snap(), at, 0.5 if full else 0.3, 0.1)
    if not thin:
        place(hat(), at + 0.25, 0.2, 0.35)
    if full:
        place(hat(0.025), at + 0.125, 0.07, -0.35)
        place(hat(0.025), at + 0.375, 0.07, -0.35)
    # La basse : la fondamentale sur le temps, l'octave sur le contretemps.
    place(bass(note(root - 12)), at, 0.6)
    if step in (1, 3):
        place(bass(note(root), 0.18), at + 0.25, 0.4)
    # L'arpège : des croches, puis des doubles croches quand le GIF accélère (de 14 s à 15,5 s).
    fast = SPEED <= at < CHAT
    if at >= 7.0:
        count = 4 if fast else 2
        for i in range(count):
            tone = tones[(step * count + i) % 4] + (12 if fast and i % 2 else 0)
            place(pluck(note(tone)), at + i * BEAT / count, (0.3 if full else 0.2) * (0.8 if fast else 1), -0.25 + 0.5 * (i % 2))
# La nappe sous la conversation.
for k, name in enumerate(("F#m", "D")):
    root, tones = CHORDS[name]
    place(pad([note(x) for x in tones[:3]] + [note(root)], 2.0), CHAT + 2.0 * k - 0.0, 0.16)

# ——— Les appuis et ce qu'ils déclenchent ———
RIGHT = 0.45                                             # le téléphone est à droite de l'image
place(whoosh(0.4, True, 250, 2200), PHONE, 0.25, RIGHT)                  # le téléphone monte
place(tick(1500), PASTE, 0.5, RIGHT)
place(bloop(600, 420, 0.14), PASTE + 0.3, 0.4, RIGHT)                    # la pastille tombe dans le champ
place(whoosh(0.3, True, 500, 4000), DETAIL, 0.2, RIGHT)                  # l'écran du GIF pousse l'accueil
place(tick(1300), KEEP, 0.55, RIGHT)
place(chime([note(28), note(31)], 0.7), KEEP + 0.02, 0.28, RIGHT)        # enregistré
for i, at in enumerate(SIZES):
    place(tick(1500 * 2 ** (i * 2 / 12)), at, 0.5, RIGHT)
place(tick(1500), EDIT, 0.5, RIGHT)
place(whoosh(0.3, True, 500, 4000), EDIT + 0.1, 0.2, RIGHT)
for i in range(11):                                      # la poignée : un cran par dixième de seconde coupé
    u = i / 10
    place(tick(2100 - 600 * u, 0.03), TRIM[0] + (TRIM[1] - TRIM[0]) * (3 * u ** 2 - 2 * u ** 3), 0.16, RIGHT)
place(tick(1700), SPEED, 0.55, RIGHT)
place(whoosh(0.4, True, 300, 3000), CHAT, 0.25, RIGHT)                   # la conversation monte
place(tick(1400), TOUCH, 0.55, RIGHT)
place(tick(1600), FIELD, 0.45, RIGHT)
place(bloop(500, 760, 0.12), FIELD + 0.12, 0.35, RIGHT)                  # collé dans le champ
place(tick(1800), SEND, 0.5, RIGHT)
place(bloop(480, 1250, 0.3), SEND + 0.02, 0.5, RIGHT)                    # envoyé
place(bloop(880, 660, 0.1), SEND + 0.38, 0.3, RIGHT)

# ——— La fin : le GIF redevient la pastille, le nom sonne, puis le silence ———
place(whoosh(0.55, False, 300, 5000), OUT, 0.35, 0.3)                    # il sort du téléphone
place(pad([note(4), note(11), note(16), note(19)], PILL - OUT + 0.6), OUT, 0.18)
place(bloop(900, 520, 0.22), PILL + 0.05, 0.45)                          # il se replie en pastille
place(whoosh(NAME - NIGHT, True, 200, 3500), NIGHT, 0.4)                 # le sombre revient
place(kick(), NAME, 0.9)
place(bloop(660, 990, 0.14), NAME, 0.5)
place(chime([note(12), note(24), note(28), note(31), note(35)], 3.4, 0.8), NAME, 0.85)
place(bass(note(-12), 0.9), NAME, 0.7)
place(tick(1250), SIGN + 0.08, 0.2)

# Un écrêtage doux, puis le fondu final.
bus = np.tanh(bus * 1.3) / 1.3
tail = int(0.5 * RATE)
bus[-tail:] *= np.linspace(1, 0, tail)[:, None] ** 2

if __name__ == "__main__":
    scripts, picture, output = sys.argv[1:4]
    sys.path.insert(0, scripts)
    import stage

    result = stage.finish(picture, output, SECONDS, 60, bus.astype("f4"), fade=0.4, lufs=-14.5)
    print(result)
