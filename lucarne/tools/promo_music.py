"""LUCARNE : la musique de la vidéo de présentation (TikTok, Reddit, X), composée ici note par note et synthétisée.

Un hymne de stade original, à 120 battements par minute (une mesure = 2 secondes), calé sur le montage :
 - 0 à 2 s   l'ouverture : grosse caisse, coup de sifflet, appel de cuivres ;
 - 2 à 9 s   le couplet : batterie de stade, basse, riff de cuivres (glisse, saute) ;
 - 9 à 12 s  le temps s'arrête dans la surface : battement de cœur, montée, roulement de caisse claire ;
 - 12 s      BUT : tout le stade, le refrain (cuivres, chœur « oh » de la foule) ; buts à 16 s et frappe de feu à 20 s ;
 - 28 à 32 s la fin : accord final, la foule, le coup de sifflet final.
Les bruits de la foule, le sifflet, les frappes et les buts sont les sons du jeu (lucarne/Lucarne/Sounds).

python3 promo_music.py <sortie.wav> [bruitages.json]
bruitages.json : [{"t": 3.42, "sound": "swoosh", "gain": 0.3}, ...] (sons du jeu posés sur l'image)
"""
import json
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 48000
BEAT = 0.5
BAR = 2.0
LENGTH = 33.6
HERE = os.path.dirname(os.path.abspath(__file__))
SOUNDS = os.path.join(HERE, "..", "Lucarne", "Sounds")
rng = np.random.default_rng(7)

NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def hz(n):
    """« F#4 » -> fréquence"""
    name, octave = n[:-1], int(n[-1])
    v = NOTE[name[0]] + (1 if "#" in name else 0) - (1 if len(name) > 1 and name[1] == "b" else 0)
    return 440.0 * 2 ** ((12 * (octave + 1) + v - 69) / 12)


def load(name):
    with wave.open(os.path.join(SOUNDS, name + ".wav")) as w:
        sr, ch, n = w.getframerate(), w.getnchannels(), w.getnframes()
        x = np.frombuffer(w.readframes(n), dtype=np.int16).astype(np.float64) / 32768
    if ch == 2:
        x = x.reshape(-1, 2).mean(axis=1)
    if sr != SR:
        x = signal.resample_poly(x, SR, sr)
    return x


class Track:
    """Une piste stéréo."""

    def __init__(self):
        self.x = np.zeros((int(LENGTH * SR) + SR, 2))

    def add(self, t, mono, gain=1.0, pan=0.0):
        i = int(round(t * SR))
        if i >= len(self.x) or len(mono) == 0:
            return
        j = min(len(self.x), i + len(mono))
        s = mono[: j - i] * gain
        left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
        self.x[i:j, 0] += s * left * 1.414
        self.x[i:j, 1] += s * right * 1.414


def tt(d):
    return np.arange(int(d * SR)) / SR


def hp(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, "highpass", fs=SR, output="sos"), x)


def lp(x, f, order=2):
    return signal.sosfilt(signal.butter(order, f, "lowpass", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, hi], "bandpass", fs=SR, output="sos"), x)


def noise(d):
    return rng.standard_normal(int(d * SR))


# ------------------------------------------------------------------ la batterie
def kick(vel=1.0, low=46):
    t = tt(0.5)
    f = low + 95 * np.exp(-t * 30)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 6.5)
    click = hp(noise(0.006), 1500) * np.exp(-tt(0.006) * 600) * 0.4
    x[: len(click)] += click
    return np.tanh(x * 1.6) * 0.9 * vel


def big_drum(vel=1.0):
    """La grosse caisse de tribune : grave, longue."""
    t = tt(1.2)
    f = 38 + 60 * np.exp(-t * 14)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 3.2)
    x += lp(noise(1.2), 300) * np.exp(-t * 9) * 0.35
    return np.tanh(x * 1.4) * vel


def snare(vel=1.0):
    t = tt(0.35)
    x = bp(noise(0.35), 1200, 7500) * np.exp(-t * 17) * 0.55
    x += np.sin(2 * np.pi * 190 * t) * np.exp(-t * 28) * 0.5
    return x * vel


def clap(vel=1.0):
    t = tt(0.45)
    x = np.zeros(len(t))
    n = bp(noise(0.45), 900, 3200, 3)
    for k, off in enumerate((0.0, 0.009, 0.019, 0.03)):
        i = int(off * SR)
        e = np.exp(-(t[: len(t) - i]) * (140 if k < 3 else 16))
        x[i:] += n[i:] * e * (0.8 if k < 3 else 1.0)
    return x * 0.6 * vel


def hat(vel=1.0, open_=False):
    t = tt(0.4 if open_ else 0.08)
    return hp(noise(len(t) / SR), 7000, 3) * np.exp(-t * (11 if open_ else 70)) * 0.35 * vel


def tom(f0, vel=1.0):
    t = tt(0.6)
    f = f0 * (1 + 0.45 * np.exp(-t * 22))
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 5.5)
    x += lp(noise(0.6), 900) * np.exp(-t * 30) * 0.3
    return np.tanh(x * 1.3) * 0.8 * vel


def crash(vel=1.0):
    t = tt(2.6)
    x = hp(noise(2.6), 3500, 2) * np.exp(-t * 1.6) * 0.4
    ring = sum(np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) for f in (3120, 4370, 5230, 6810)) * np.exp(-t * 2.2) * 0.03
    return (x + ring) * vel


def riser(d, vel=1.0):
    """Le souffle qui monte jusqu'au but (des bandes de bruit de plus en plus aiguës, fondues l'une dans l'autre)."""
    t = tt(d)
    k = t / d
    x = noise(d)
    out = np.zeros(len(x))
    centers = [400, 700, 1200, 2000, 3300, 5200, 8000]
    pos = k ** 1.3 * (len(centers) - 1)
    for j, c in enumerate(centers):
        w = np.clip(1 - np.abs(pos - j), 0, 1)
        out += bp(x, c * 0.7, min(c * 1.45, 20000), 2) * w
    tone = np.sin(2 * np.pi * np.cumsum(200 + 900 * k ** 2) / SR) * 0.12
    return (out * 0.5 + tone) * k ** 1.6 * vel


def sub_drop(vel=1.0):
    t = tt(1.4)
    f = 70 * np.exp(-t * 1.1) + 28
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 2.0) * vel


# ------------------------------------------------------------------ les cuivres (synthèse additive : plus fort, plus brillant)
def brass(freq, dur, vel=1.0, bright=1.0):
    n = int((dur + 0.32) * SR)
    t = np.arange(n) / SR
    f = freq * (1 - 0.028 * np.exp(-t * 32))
    f = f * (1 + 0.0035 * np.sin(2 * np.pi * 5.3 * t) * np.clip((t - 0.2) / 0.3, 0, 1))
    ph = 2 * np.pi * np.cumsum(f) / SR
    a = np.minimum(t / 0.022, 1) * (0.72 + 0.28 * np.exp(-t * 7))
    a *= np.clip(1 - (t - dur) / 0.14, 0, 1) ** 2
    p = (1.25 + 1.5 * np.exp(-t * 20) + 0.3 * (1 - np.exp(-t * 2.5))) / bright
    out = np.zeros(n)
    for k in range(1, int(min(30, 15000 // freq)) + 1):
        out += np.sin(k * ph + 0.37 * k) * k ** (-p)
    return out * a * vel * 0.32


def section(track, t, notes, dur, vel=1.0, bright=1.0, spread=True):
    """Un pupitre : chaque note jouée par trois cuivres, un peu décalés, à gauche, au centre et à droite."""
    for n in notes:
        f = hz(n)
        for pan, cents, delay in ((-0.55, -5, 0.004), (0.0, 0, 0.0), (0.55, 6, 0.009)) if spread else ((0.0, 0, 0.0),):
            track.add(t + delay, brass(f * 2 ** (cents / 1200), dur, vel, bright), 0.42, pan)


# ------------------------------------------------------------------ la basse
def bass(freq, dur, vel=1.0):
    n = int((dur + 0.08) * SR)
    t = np.arange(n) / SR
    ph = 2 * np.pi * freq * t
    x = np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.12 * np.sin(3 * ph)
    a = np.minimum(t / 0.006, 1) * np.exp(-t * 1.6) * np.clip(1 - (t - dur) / 0.05, 0, 1)
    return np.tanh(x * 1.3) * a * 0.5 * vel


# ------------------------------------------------------------------ le chœur de la foule : « ooooh »
def choir(freqs, dur, vel=1.0):
    n = int((dur + 0.5) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f0 in freqs:
        for v in range(5):
            f = f0 * 2 ** (rng.uniform(-18, 18) / 1200)
            vib = 1 + 0.006 * np.sin(2 * np.pi * rng.uniform(4.5, 6.0) * t + rng.uniform(0, 6))
            ph = 2 * np.pi * np.cumsum(f * vib) / SR
            src = signal.sawtooth(ph + rng.uniform(0, 6)) * 0.5
            delay = int(rng.uniform(0, 0.07) * SR)
            src = np.concatenate([np.zeros(delay), src[: n - delay]])
            out += src
    # « o » : les formants de la voix
    x = bp(out, 380, 560, 2) * 1.0 + bp(out, 700, 950, 2) * 0.55 + bp(out, 2500, 3100, 2) * 0.08
    a = np.minimum(t / 0.18, 1) * np.clip(1 - (t - dur) / 0.45, 0, 1)
    return x * a * vel * 0.05


# ------------------------------------------------------------------ la réverbération du stade
def reverb(x, seconds=2.4, wet=1.0):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    ir = np.zeros((n, 2))
    for c in range(2):
        e = rng.standard_normal(n) * np.exp(-t * 6.9 / seconds)
        e = lp(e, 6000) + 0.0
        for d in (0.019, 0.031, 0.047, 0.061):
            i = int((d + c * 0.004) * SR)
            e[i] += 0.5
        ir[:, c] = e / np.sqrt(np.sum(e ** 2))
    out = np.zeros((len(x) + n - 1, 2))
    for c in range(2):
        out[:, c] = signal.fftconvolve(x[:, c], ir[:, c])
    return out[: len(x)] * wet


# ================================================================== la partition
CHORDS = {
    "D": (["D4", "F#4", "A4"], "D2"), "G": (["D4", "G4", "B4"], "G2"), "A": (["C#4", "E4", "A4"], "A2"),
    "Bm": (["D4", "F#4", "B4"], "B1"), "Em": (["E4", "G4", "B4"], "E2"),
}


def at(bar, step=0):
    """Le temps d'une mesure et d'une double croche (16 par mesure)."""
    return bar * BAR + step * BAR / 16


def compose(sfx=()):
    drums, brs, bas, crowd, fx, pad = Track(), Track(), Track(), Track(), Track(), Track()

    # ---------- la foule, tout le long (les sons du jeu), plus fort aux buts
    amb = load("crowd")
    fade = int(0.4 * SR)
    pos = 0.0
    while pos < LENGTH:
        seg = amb.copy()
        seg[:fade] *= np.linspace(0, 1, fade)
        seg[-fade:] *= np.linspace(1, 0, fade)
        crowd.add(pos, seg, 0.5, rng.uniform(-0.3, 0.3))
        pos += len(amb) / SR - 0.4
    cheer = load("cheer")
    for t, g in ((0.0, 0.7), (12.02, 1.0), (16.02, 0.85), (20.02, 1.0), (28.02, 1.0)):
        crowd.add(t, cheer, g, -0.25)
        crowd.add(t + 0.11, cheer, g * 0.8, 0.3)
    whistle = load("whistle")

    # ---------- l'ouverture (mesure 0)
    drums.add(0.0, big_drum(1.0), 1.0)
    drums.add(0.0, crash(0.9), 0.8)
    fx.add(0.0, sub_drop(0.9), 0.8)
    fx.add(0.06, whistle, 0.85, 0.1)
    section(brs, 0.0, ["D4", "A4", "D5", "F#5"], 0.18, 1.0, 1.1)
    section(brs, at(0, 3), ["D4", "A4", "D5", "F#5"], 0.12, 0.9, 1.1)
    section(brs, at(0, 6), ["D4", "G4", "B4", "D5"], 0.18, 0.95, 1.1)
    section(brs, at(0, 10), ["C#4", "E4", "A4", "E5"], 0.5, 1.0, 1.05)
    for k, s in enumerate(range(10, 16)):
        drums.add(at(0, s), tom([150, 150, 120, 120, 95, 80][k], 0.55 + 0.08 * k), 1.0, [-0.4, 0.4][k % 2])

    # ---------- le groove de stade
    def groove(bar, full=True, hats=True):
        for b in range(4):
            drums.add(at(bar, 4 * b), kick(1.0), 0.95)
            if b in (1, 3):
                drums.add(at(bar, 4 * b), clap(1.0), 0.85, -0.05)
                drums.add(at(bar, 4 * b), snare(0.6), 0.5, 0.05)
            if hats:
                for s in (0, 2):
                    drums.add(at(bar, 4 * b + s), hat(0.5 if s == 0 else 0.8), 0.7, 0.35)
                if full:
                    drums.add(at(bar, 4 * b + 3), hat(0.35), 0.6, 0.35)
        # Les toms de tribune sur la fin de mesure
        for s, f, v in ((13, 140, 0.6), (14, 115, 0.7), (15, 95, 0.8)):
            drums.add(at(bar, s), tom(f, v), 0.9, 0.3 if s % 2 else -0.3)

    def bassline(bar, chord, pattern="8"):
        root = hz(CHORDS[chord][1])
        for s in range(0, 16, 2):
            f = root * (2 if s in (6, 14) else 1)
            bas.add(at(bar, s), bass(f, BAR / 8 * 0.85, 1.0 if s % 4 == 0 else 0.8), 0.9)

    def riff(bar, notes):
        """notes : (pas, note, durée en pas) ; harmonisé à la tierce en dessous et doublé à l'octave."""
        for step, n, d in notes:
            f = hz(n)
            dur = d * BAR / 16 * 0.92
            for pan, mul, g in ((0.0, 1.0, 1.0), (-0.5, 2 ** (-4 / 12) if n[0] in "DGA" else 2 ** (-3 / 12), 0.6), (0.45, 0.5, 0.55)):
                brs.add(at(bar, step), brass(f * mul, dur, 1.0, 1.0), 0.5 * g, pan)
                brs.add(at(bar, step) + 0.007, brass(f * mul * 1.003, dur, 1.0, 1.0), 0.3 * g, -pan)

    RIFF = {
        "D": [(0, "D5", 2), (3, "D5", 1), (6, "D5", 2), (8, "F#5", 2), (10, "E5", 2), (12, "D5", 3)],
        "G": [(0, "D5", 2), (3, "D5", 1), (6, "B4", 2), (8, "D5", 2), (10, "E5", 2), (12, "G5", 3)],
        "A": [(0, "E5", 2), (3, "E5", 1), (6, "C#5", 2), (8, "E5", 2), (10, "F#5", 2), (12, "A5", 4)],
    }
    # Couplet : mesures 1 à 3 (2 à 8 s), puis la mesure 4 commence encore en jeu (8 à 9 s)
    for bar, ch in ((1, "D"), (2, "G"), (3, "A")):
        groove(bar)
        bassline(bar, ch)
        riff(bar, RIFF[ch])
    drums.add(at(1), crash(0.6), 0.55)
    # Mesure 4 (8 à 10 s) : premier temps encore en jeu, puis le temps s'arrête (9 s)
    for b in range(2):
        drums.add(at(4, 4 * b), kick(1.0), 0.95)
    drums.add(at(4, 4), clap(1.0), 0.8)
    bas.add(at(4), bass(hz("D2"), 0.9, 1.0), 0.9)
    section(brs, at(4), ["D4", "F#4", "A4", "D5"], 0.3, 0.9)
    # Le temps s'arrête : battement de cœur, une nappe grave, la montée
    for k, t in enumerate((9.0, 10.0, 11.0)):
        drums.add(t, kick(0.9, 40), 0.9)
        drums.add(t + 0.22, kick(0.6, 40), 0.7)
    section(pad, 9.0, ["D3", "A3", "D4"], 2.9, 0.45, 0.55)
    section(pad, 9.0, ["F#4"], 1.0, 0.35, 0.6)
    section(pad, 10.0, ["G4"], 0.9, 0.35, 0.6)
    section(pad, 11.0, ["A4"], 0.95, 0.4, 0.6)
    fx.add(10.0, riser(2.0, 0.9), 0.75)
    # Roulement de caisse claire qui accélère (11 à 12 s)
    roll = [11.0 + 1.0 * (1 - (1 - k / 24) ** 1.6) for k in range(24)]
    for k, t in enumerate(roll):
        drums.add(t, snare(0.25 + 0.75 * k / 24), 0.75, 0.1 if k % 2 else -0.1)

    # ---------- BUT (12 s) : le refrain
    CHORUS = [
        ("D", [(0, "A4", 2), (2, "D5", 2), (4, "F#5", 4), (8, "E5", 2), (10, "D5", 2), (12, "E5", 4)]),
        ("G", [(0, "D5", 2), (2, "G5", 2), (4, "F#5", 2), (6, "E5", 2), (8, "D5", 4), (12, "B4", 4)]),
        ("Bm", [(0, "B4", 2), (2, "D5", 2), (4, "F#5", 4), (8, "A5", 4), (12, "F#5", 4)]),
        ("A", [(0, "E5", 4), (4, "C#5", 2), (6, "E5", 2), (8, "A5", 8)]),
    ]

    def chorus(bar0, fire_bar=None):
        for k, (ch, mel) in enumerate(CHORUS):
            bar = bar0 + k
            if bar == fire_bar:
                # La frappe de feu se prépare : la batterie se tait, la montée, puis BOUM au temps suivant
                for b in range(2):
                    drums.add(at(bar, 4 * b), kick(1.0), 0.95)
                drums.add(at(bar, 4), clap(1.0), 0.8)
                fx.add(at(bar, 4), riser(1.0, 1.0), 0.8)
                for j, t in enumerate([at(bar, 8) + 1.0 * (1 - (1 - j / 16) ** 1.5) for j in range(16)]):
                    drums.add(t, snare(0.3 + 0.7 * j / 16), 0.7)
                bassline(bar, ch)
                riff(bar, [(0, "E5", 4), (4, "C#5", 2), (6, "E5", 2)])
                section(pad, at(bar), [hz_ for hz_ in CHORDS[ch][0]], 1.9, 0.4, 0.7)
                continue
            groove(bar)
            bassline(bar, ch)
            riff(bar, mel)
            section(pad, at(bar), CHORDS[ch][0], 1.9, 0.3, 0.7)
            pad.add(at(bar), choir([hz(n) / 2 for n in CHORDS[ch][0]] + [hz(n) for n in CHORDS[ch][0][1:]], 1.85, 1.0), 1.0)

    drums.add(12.0, big_drum(1.0), 1.0)
    drums.add(12.0, crash(1.0), 0.9)
    fx.add(12.0, sub_drop(0.8), 0.7)
    chorus(6, fire_bar=9)
    drums.add(16.0, crash(0.8), 0.75)
    # La frappe de feu (20 s)
    fx.add(20.0, load("boom"), 1.0)
    drums.add(20.0, big_drum(1.0), 1.0)
    drums.add(20.0, crash(1.0), 0.9)
    fx.add(20.0, sub_drop(1.0), 0.8)
    chorus(10)
    drums.add(24.0, crash(0.7), 0.7)

    # ---------- la fin (28 s) : l'accord final, la foule, le sifflet final
    drums.add(28.0, big_drum(1.0), 1.0)
    drums.add(28.0, crash(1.0), 0.95)
    fx.add(28.0, sub_drop(0.9), 0.7)
    section(brs, 28.0, ["D4", "A4", "D5", "F#5", "A5"], 2.6, 1.0, 1.0)
    bas.add(28.0, bass(hz("D2"), 2.4, 1.0), 1.0)
    pad.add(28.0, choir([hz("D3"), hz("F#3"), hz("A3"), hz("D4"), hz("F#4")], 3.2, 1.1), 1.0)
    for t in (29.5, 30.0):
        drums.add(t, tom(110, 0.8), 0.9)
    drums.add(30.5, big_drum(0.9), 0.9)
    fx.add(30.9, whistle, 0.7, 0.1)
    fx.add(31.45, whistle, 0.7, 0.1)

    # ---------- les bruitages posés sur l'image
    cache, last = {}, {}
    for s in sorted(sfx, key=lambda x: x["t"]):
        # Un même son ne se répète pas à moins d'un quart de seconde (les balayages s'enchaînent vite)
        if s["t"] - last.get(s["sound"], -9) < 0.25:
            continue
        last[s["sound"]] = s["t"]
        if s["sound"] not in cache:
            cache[s["sound"]] = load(s["sound"])
        fx.add(s["t"], cache[s["sound"]], s.get("gain", 0.5), s.get("pan", 0.0))

    # ---------- le mélange
    music = drums.x * 0.9 + brs.x * 0.55 + bas.x * 0.75 + pad.x * 0.7
    # La basse et les cuivres s'effacent un peu sous chaque grosse caisse (pompage)
    env = np.ones(len(music))
    for bar in list(range(1, 4)) + list(range(6, 14)):
        for b in range(4):
            i = int(at(bar, 4 * b) * SR)
            n = int(0.18 * SR)
            if i + n < len(env):
                env[i:i + n] = np.minimum(env[i:i + n], 0.55 + 0.45 * np.linspace(0, 1, n) ** 0.7)
    music = drums.x * 0.9 + (brs.x * 0.55 + bas.x * 0.75 + pad.x * 0.7) * env[:, None]
    wet = reverb(brs.x * 0.55 + pad.x * 0.7 + drums.x * 0.18, 2.6, 0.32)
    mix = music + wet + crowd.x * 0.45 + fx.x * 0.8
    for c in range(2):
        mix[:, c] = hp(mix[:, c], 32)
    # Compression douce puis limiteur
    level = np.sqrt(signal.lfilter([1 - 0.9995], [1, -0.9995], np.mean(mix ** 2, axis=1)) + 1e-9)
    gain = np.minimum(1.0, 0.25 / level) ** 0.35
    mix *= gain[:, None]
    mix /= np.max(np.abs(mix)) + 1e-9
    mix = np.tanh(mix * 1.4) / np.tanh(1.4)
    mix *= 0.89
    # Fondu de fin
    n = len(mix)
    end = int(LENGTH * SR)
    mix = mix[:end]
    k = int(1.2 * SR)
    mix[-k:] *= np.linspace(1, 0, k)[:, None] ** 1.5
    return mix


def save(path, x):
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())


if __name__ == "__main__":
    sfx = json.load(open(sys.argv[2])) if len(sys.argv) > 2 else []
    out = sys.argv[1] if len(sys.argv) > 1 else "lucarne-promo-music.wav"
    save(out, compose(sfx))
    print("écrit", out)
