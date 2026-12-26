#!/usr/bin/env python3
"""La musique du film Foldly : 12 mesures à 120 à la noire, en ré majeur, entièrement synthétisée (aucun
enregistrement tiers, donc aucun droit à créditer). Écrit un fichier WAV stéréo 48 kHz de 24 secondes.

Usage : python foldly_score.py out/score.wav
"""
import sys
import wave

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

SR = 48000
BEAT = 0.5
BAR = 4 * BEAT
TOTAL = 24.0
rng = np.random.default_rng(7)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def tt(d):
    return np.arange(int(d * SR)) / SR


def filt(x, kind, cut, order=2):
    return sosfilt(butter(order, cut, kind, fs=SR, output="sos"), x)


def kick():
    t = tt(0.42)
    f = 46 + 120 * np.exp(-t / 0.028)
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.15)
    y += 0.25 * filt(rng.standard_normal(len(t)), "low", 3000) * np.exp(-t / 0.004)
    return np.tanh(1.6 * y)


def hat(bright=1.0):
    t = tt(0.07)
    return filt(rng.standard_normal(len(t)), "high", 7500, 4) * np.exp(-t / (0.014 * bright))


def snap():
    t = tt(0.24)
    n = filt(rng.standard_normal(len(t)), "band", [1100, 5200])
    e = np.exp(-t / 0.055) + 0.6 * np.exp(-np.abs(t - 0.011) / 0.003) + 0.5 * np.exp(-np.abs(t - 0.021) / 0.003)
    return n * e * 0.5


def bass(m, d):
    t = tt(d)
    f = hz(m)
    y = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(4 * np.pi * f * t) + 0.12 * np.sin(6 * np.pi * f * t)
    e = np.minimum(t / 0.006, 1) * np.exp(-t / 0.28) * np.minimum((d - t) / 0.02, 1)
    return np.tanh(1.4 * y * e)


def pluck(m, d=0.6):
    t = tt(d)
    f = hz(m)
    y = np.sin(2 * np.pi * f * t) * np.exp(-t / 0.20)
    y += 0.42 * np.sin(2 * np.pi * 4 * f * t) * np.exp(-t / 0.05)
    y += 0.10 * np.sin(2 * np.pi * 9.2 * f * t) * np.exp(-t / 0.016)
    return y * np.minimum(t / 0.002, 1)


def kalimba(m, d=1.4):
    t = tt(d)
    f = hz(m)
    y = np.sin(2 * np.pi * f * t) * np.exp(-t / 0.42)
    y += 0.22 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t / 0.20)
    y += 0.20 * np.sin(2 * np.pi * 5.4 * f * t) * np.exp(-t / 0.06)
    return y * np.minimum(t / 0.003, 1)


def bell(m, d=3.6):
    t = tt(d)
    f = hz(m)
    y = sum(a * np.sin(2 * np.pi * f * r * t) * np.exp(-t / tau)
            for r, a, tau in ((1, 1, 1.5), (2.0, 0.4, 0.9), (2.76, 0.22, 0.5), (5.4, 0.12, 0.25)))
    return y * np.minimum(t / 0.004, 1)


def pad(notes, d, attack=0.3, release=0.5, cut=1500):
    t = tt(d + release)
    out = np.zeros((len(t), 2))
    for j, m in enumerate(notes):
        for det, pan in ((-0.06, 0.25), (0.07, 0.75)):
            f = hz(m + det)
            y = sum(np.sin(2 * np.pi * f * h * t + j) / h for h in range(1, 9))
            y = filt(y, "low", cut)
            out[:, 0] += y * np.cos(pan * np.pi / 2)
            out[:, 1] += y * np.sin(pan * np.pi / 2)
    e = np.minimum(t / attack, 1) * np.clip((d + release - t) / release, 0, 1)
    return out * e[:, None] / max(1, len(notes))


def riser(d, lo=400, hi=7000):
    t = tt(d)
    n = rng.standard_normal(len(t))
    out = np.zeros(len(t))
    steps = 24
    for s in range(steps):                      # un filtre qui s'ouvre, par tranches fondues
        a, b = int(s / steps * len(t)), int((s + 1) / steps * len(t))
        c = lo * (hi / lo) ** (s / (steps - 1))
        out[a:b] = filt(n, "band", [c * 0.7, min(c * 1.4, SR / 2 - 100)])[a:b]
    return out * (t / d) ** 2.2


class Mix:
    def __init__(self):
        self.dry = np.zeros((int(TOTAL * SR), 2))
        self.wet = np.zeros_like(self.dry)
        self.duck = np.zeros_like(self.dry)      # ce qui respire avec la grosse caisse
        self.kicks = []

    def add(self, y, at, gain=1.0, pan=0.5, send=0.0, bus="dry"):
        k = int(round(at * SR))
        if k >= len(self.dry):
            return
        if y.ndim == 1:
            y = np.stack([y * np.cos(pan * np.pi / 2), y * np.sin(pan * np.pi / 2)], 1) * 1.3
        y = y[: len(self.dry) - k] * gain
        getattr(self, bus)[k:k + len(y)] += y
        if send:
            self.wet[k:k + len(y)] += y * send


CH = {  # accords : basse, notes de l'arpège
    "D": (38, [62, 66, 69, 73, 76]),
    "Bm": (35, [59, 62, 66, 69, 74]),
    "G": (43, [55, 59, 62, 66, 71]),
    "A": (45, [57, 61, 64, 69, 73]),
    "F#m": (42, [54, 57, 61, 64, 69]),
}
BARS = [["D"], ["D"], ["Bm"], ["G", "A"], ["D"], ["F#m"], ["G"], ["A"], ["Bm"], ["G", "A"], ["D"], ["D"]]
ARP = [0, 2, 1, 3, 2, 4, 3, 2, 0, 2, 1, 3, 4, 3, 2, 1]
LEAD = {
    4: [(0, 78), (1, 81), (1.5, 78), (2.5, 76), (3, 74), (3.5, 76)],
    5: [(0, 73), (1, 76), (1.5, 73), (2.5, 69), (3, 73), (3.5, 76)],
    8: [(0, 78), (1, 83), (1.5, 81), (2.5, 78), (3, 74), (3.5, 78)],
    9: [(0, 79), (1, 83), (1.5, 79), (2, 81), (2.5, 85), (3, 88), (3.5, 85)],
}


def chord_at(bar, beat):
    names = BARS[bar]
    return CH[names[min(len(names) - 1, int(beat // (4 / len(names))))]]


def build():
    m = Mix()
    K, HT, SN = kick(), hat(), snap()

    # mesure 1 : une nappe qui s'ouvre, les plis font le rythme
    m.add(pad([50, 57, 62, 66, 69, 76], 3.7, attack=1.6, release=0.6, cut=1100), 0.0, 0.5, send=0.5, bus="duck")
    m.add(riser(1.95), 0.0, 0.10, send=0.4)
    # mesure 2 : le compteur s'emballe
    for b in range(4):
        m.add(K, BAR + b * BEAT, 0.55 + 0.1 * b)
        m.kicks.append(BAR + b * BEAT)
    m.add(riser(1.9, 600, 9000), BAR + 0.05, 0.16, send=0.4)
    for s in range(16):
        m.add(pluck(CH["D"][1][ARP[s]] + 12), BAR + s * BEAT / 4, 0.10 + 0.012 * s, 0.35 + 0.3 * (s % 2), send=0.5)
    m.add(bass(38, 1.9), BAR, 0.34, bus="duck")
    for s in range(6):                           # roulement vers la mesure 3
        m.add(SN, 2 * BAR - (6 - s) * BEAT / 6, 0.10 + 0.05 * s, send=0.3)

    groove = {2: 1.0, 3: 0.5, 4: 1.0, 5: 1.0, 7: 1.0, 8: 1.0, 9: 1.0}   # part de la mesure avec batterie
    for bar in range(2, 10):
        t0 = bar * BAR
        full = groove.get(bar, 0.0)
        soft = bar == 6
        for b in range(4):
            if full and b < 4 * full:
                m.add(K, t0 + b * BEAT, 0.72)
                m.kicks.append(t0 + b * BEAT)
                if b % 2 == 1:
                    m.add(SN, t0 + b * BEAT, 0.34, send=0.35)
            if not soft or b >= 2:
                m.add(HT, t0 + b * BEAT + BEAT / 2, 0.30, 0.6)
                m.add(hat(0.6), t0 + b * BEAT, 0.11, 0.4)
        for s in range(16):
            root, notes = chord_at(bar, s / 4)
            acc = 1.0 if s % 4 == 0 else 0.72
            m.add(pluck(notes[ARP[s]] + (24 if soft else 12)), t0 + s * BEAT / 4, (0.15 if soft else 0.19) * acc,
                  0.3 + 0.4 * ((s * 5) % 7) / 6, send=0.55)
        if not soft:
            for pos, ln in ((0, 0.34), (0.75, 0.2), (1.5, 0.34), (2.5, 0.2), (3, 0.3), (3.5, 0.2)):
                if pos < 4 * (full or 1):
                    m.add(bass(chord_at(bar, pos)[0], ln), t0 + pos * BEAT, 0.40, bus="duck")
        for h, name in enumerate(BARS[bar]):
            d = BAR / len(BARS[bar])
            m.add(pad(CH[name][1][:4], d - 0.05, attack=0.12, release=0.3, cut=1700 if not soft else 2300),
                  t0 + h * d, 0.30 if not soft else 0.36, send=0.4, bus="duck")
        for pos, note in LEAD.get(bar, []):
            m.add(kalimba(note), t0 + pos * BEAT, 0.30, 0.45, send=0.6)
    # relances
    for s in range(4):
        m.add(SN, 4 * BAR - (4 - s) * BEAT / 4, 0.16 + 0.06 * s, send=0.3)
    for s in range(8):
        m.add(SN, 8 * BAR - (8 - s) * BEAT / 4, 0.08 + 0.035 * s, send=0.3)
    m.add(riser(1.9, 700, 9000), 7 * BAR + 0.05, 0.13, send=0.4)
    for s in range(3):
        m.add(SN, 10 * BAR - (3 - s) * BEAT / 3, 0.2 + 0.07 * s, send=0.3)

    # mesure 11 : l'accord final, puis trois notes sur le nom, la phrase et le bouton
    t0 = 10 * BAR
    m.add(K, t0, 1.0)
    m.kicks.append(t0)
    m.add(bass(38, 1.6), t0, 0.5, bus="duck")
    m.add(pad([50, 57, 62, 66, 69, 73], 2.2, attack=0.02, release=1.4, cut=1900), t0, 0.5, send=0.6, bus="duck")
    for note, g in ((74, 0.30), (78, 0.22), (81, 0.2), (86, 0.16)):
        m.add(bell(note), t0, g, 0.5, send=0.7)
    for fr, note in ((1222, 86), (1240, 81), (1290, 90)):
        m.add(kalimba(note, 2.2), fr / 60, 0.30, 0.5, send=0.7)

    # la nappe et la basse respirent avec la grosse caisse
    env = np.ones(len(m.dry))
    t = np.arange(int(0.4 * SR)) / SR
    dip = 1 - 0.5 * np.exp(-t / 0.11)
    for k in m.kicks:
        a = int(k * SR)
        env[a:a + len(dip)] = np.minimum(env[a:a + len(dip)], dip[: len(env) - a])
    m.dry += m.duck * env[:, None]

    # une petite salle
    n = int(1.7 * SR)
    ir = rng.standard_normal((n, 2)) * np.exp(-np.arange(n) / SR / 0.34)[:, None]
    ir = np.stack([filt(ir[:, c], "low", 5200) for c in (0, 1)], 1)
    ir /= np.sqrt((ir ** 2).sum(0))
    wet = np.stack([fftconvolve(m.wet[:, c], ir[:, c])[: len(m.dry)] for c in (0, 1)], 1)
    out = m.dry + 0.45 * wet
    out = np.stack([filt(out[:, c], "high", 40) for c in (0, 1)], 1)
    out = np.tanh(out * 0.9)
    out[-int(0.25 * SR):] *= np.linspace(1, 0, int(0.25 * SR))[:, None]
    return out / np.abs(out).max() * 0.84


def main():
    out = build()
    with wave.open(sys.argv[1], "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((out * 32767).astype("<i2").tobytes())
    print("score", sys.argv[1], round(len(out) / SR, 2), "s")


if __name__ == "__main__":
    main()
