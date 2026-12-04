#!/usr/bin/env python3
"""Deskbread : bande-son de la vidéo promo (numpy seul).

    python3 sound.py cues.json sortie.wav [--voice [dossier]] [--music music6.wav]

cues.json vient de promo.html (window.FILM) : durée, chocs, « pop », début des phrases de la voix.
Sans le patin, chaque choc du téléphone contre la table fait « clac » ; avec le patin, les appuis sont muets.
La musique (non fournie ici : music6.wav, branche ci-foldboard-video-src) reste en retrait pendant le problème,
remonte à l'arrivée du produit et s'efface sous la voix (dossier voice/, fabriqué par voice.py).
"""
import json, sys, wave
import numpy as np

SR = 48000
rng = np.random.default_rng(7)


def read_wav(path):
    w = wave.open(path)
    x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768
    return x.reshape(-1, w.getnchannels()), w.getframerate()


def resample(x, sr):
    """Rééchantillonnage par transformée de Fourier (suffisant pour des phrases courtes)."""
    if sr == SR:
        return x
    n = int(round(len(x) * SR / sr))
    X = np.fft.rfft(x)
    Y = np.zeros(n // 2 + 1, dtype=complex)
    m = min(len(X), len(Y))
    Y[:m] = X[:m]
    return np.fft.irfft(Y, n) * n / len(x)


def band(x, lo, hi):
    """Passe-bande doux, dans le domaine des fréquences."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    c, w = np.sqrt(lo * hi), np.log(hi / lo) / 2
    X *= np.exp(-0.5 * (np.log(np.maximum(f, 1) / c) / w) ** 2)
    return np.fft.irfft(X, len(x))


def clack(force=1.0, pitch=1.0):
    """Un téléphone qui tape le bureau : claquement (bruit vers 2,2 kHz), « toc » qui descend de 700 à 350 Hz, coup sourd à 120 Hz."""
    n = int(0.22 * SR)
    t = np.arange(n) / SR
    click = band(rng.standard_normal(n), 1500 * pitch, 3300 * pitch) * np.exp(-t / 0.006) * (t < 0.03)
    f = 350 * pitch + 350 * pitch * np.exp(-t / 0.02)          # 700 -> 350 Hz en 60 ms environ
    tok = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.018)
    thump = np.sin(2 * np.pi * 120 * pitch * t) * np.exp(-t / 0.032) * (1 - np.exp(-t / 0.002))
    x = 0.55 * click / (np.abs(click).max() + 1e-9) + 0.6 * tok + 0.7 * thump
    # Quelques réflexions courtes, pour que le choc sonne dans une pièce et non dans le vide.
    y = np.concatenate([x, np.zeros(int(0.06 * SR))])
    for d, g in ((0.011, 0.22), (0.023, 0.13), (0.037, 0.07)):
        k = int(d * SR)
        y[k:k + n] += g * x
    return force * y / np.abs(y).max()


def pop(note):
    """Petit « pop » rond pour l'apparition d'un patin ; note monte le long d'une gamme pentatonique."""
    f0 = 392.0 * 2 ** ([0, 2, 4, 7, 9, 12, 14][note % 7] / 12)
    n = int(0.16 * SR)
    t = np.arange(n) / SR
    f = f0 * (1 + 0.5 * (1 - np.exp(-t / 0.012)))
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.035) * (1 - np.exp(-t / 0.0015))
    return 0.5 * x


def put(mix, x, at, gain=1.0, pan=0.0):
    """Pose un son mono dans le mixage stéréo (pan : -1 gauche, +1 droite)."""
    i = int(round(at * SR))
    x = x[: max(0, len(mix) - i)]
    a = np.pi / 4 * (pan + 1)
    mix[i:i + len(x), 0] += gain * np.cos(a) * x
    mix[i:i + len(x), 1] += gain * np.sin(a) * x


def ramp(n, points):
    """Enveloppe linéaire par morceaux : points = [(instant, valeur), ...]."""
    ts, vs = zip(*points)
    return np.interp(np.arange(n) / SR, ts, vs)


def main():
    args = sys.argv[1:]
    cues_path, out = args[0], args[1]
    with_voice = '--voice' in args
    voice_dir = args[args.index('--voice') + 1] if with_voice and len(args) > args.index('--voice') + 1 and not args[args.index('--voice') + 1].startswith('--') else 'voice'
    music_path = args[args.index('--music') + 1] if '--music' in args else 'music6.wav'
    film = json.load(open(cues_path))
    dur, cues = film['duration'], film['cues']
    n = int(round(dur * SR))
    mix = np.zeros((n, 2))

    # Voix : une phrase par scène, et une enveloppe qui fait baisser la musique dessous.
    duck = np.ones(n)
    if with_voice:
        for k, at in enumerate(cues['voice']):
            v, sr = read_wav(f'{voice_dir}/l{k + 1}.wav')
            v = resample(v[:, 0], sr)
            loud = np.sqrt((v[np.abs(v) > 0.02 * np.abs(v).max()] ** 2).mean())
            v *= min(0.11 / loud, 0.7 / np.abs(v).max())            # même niveau perçu d'une phrase à l'autre
            put(mix, v, at, 1.0)
            a, b = at, at + len(v) / SR
            duck = np.minimum(duck, ramp(n, [(0, 1), (a - 0.18, 1), (a, 0.2), (b, 0.2), (b + 0.4, 1), (dur, 1)]))

    # Chocs (côté droit, là où le coin tape) et « pop » des patins.
    for at, force, pitch in cues['hits']:
        put(mix, clack(force, pitch), at - 0.004, 0.8, 0.35)
    for at, note in cues['pops']:
        put(mix, pop(int(note)), at, 0.5 if with_voice else 0.6, -0.5 + note * 0.17 if note else 0)

    # Musique : discrète pendant le problème, pleine à partir du produit.
    m, sr = read_wav(music_path)
    assert sr == SR, 'la musique doit être en 48 kHz'
    m = m[:n] if len(m) >= n else np.pad(m, ((0, n - len(m)), (0, 0)))
    r = cues['reveal']
    level = ramp(n, [(0, 0), (0.3, 0.30), (r - 1.2, 0.30), (r + 0.3, 0.74), (dur - 1.6, 0.74), (dur, 0)])
    mix += m * np.minimum(level, duck)[:, None]

    peak = np.abs(mix).max()
    if peak > 0.97:
        mix *= 0.97 / peak
    w = wave.open(out, 'wb')
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((mix * 32767).astype(np.int16).tobytes())
    w.close()
    print(out, 'crête avant normalisation %.2f' % peak)


if __name__ == '__main__':
    main()
