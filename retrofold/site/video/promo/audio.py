"""La bande-son de la promo : python audio.py PARAMS.json DOSSIER_VOIX SORTIE.wav
Une musique chiptune originale à 120 BPM (synthétisée ici, aucune source extérieure), calée sur les coupes,
des bruitages d'interface, et la voix par-dessus : la musique s'efface quand la voix parle."""
import json, sys, wave
import numpy as np
from scipy import signal

SR = 44100
P = json.load(open(sys.argv[1])); VOIX, OUT = sys.argv[2], sys.argv[3]
C, V, TOTAL = P["cuts"], P["vo"], P["total"]
N = int(TOTAL * SR)
rng = np.random.default_rng(7)
BEAT, G0 = 0.5, 0.5                       # la grille commence à 0,5 s : la coupe de 4,5 s tombe sur une mesure
music = np.zeros((N, 2)); fx = np.zeros((N, 2)); voice = np.zeros(N)


def tt(d): return np.arange(int(d * SR)) / SR
def hz(m): return 440 * 2 ** ((m - 69) / 12)
def put(bus, sig, at, gain=1.0, pan=0.0):
    i = int(at * SR)
    if i >= N or i < 0: return
    j = min(N, i + len(sig)); s = sig[: j - i] * gain
    bus[i:j, 0] += s * np.sqrt((1 - pan) / 2) * 1.414; bus[i:j, 1] += s * np.sqrt((1 + pan) / 2) * 1.414
def pulse(f, d, duty=0.5):
    """Onde carrée à largeur réglable, limitée en bande (somme d'harmoniques)."""
    x = tt(d); out = np.zeros(len(x))
    for k in range(1, int(min(48, 15000 / f)) + 1):
        out += (2 / (k * np.pi)) * np.sin(np.pi * k * duty) * np.cos(2 * np.pi * k * f * x)
    return out * 2
def saw(f, d):
    x = tt(d); out = np.zeros(len(x))
    for k in range(1, int(min(40, 9000 / f)) + 1): out += np.sin(2 * np.pi * k * f * x) / k
    return out * 0.6
def env(d, a=0.004, r=0.05, decay=None):
    x = tt(d); e = np.minimum(1, x / a) * np.minimum(1, (d - x) / r)
    return e * np.exp(-x * decay) if decay else e
def lp(sig, fc): b, a = signal.butter(2, fc / (SR / 2)); return signal.lfilter(b, a, sig)
def hp(sig, fc): b, a = signal.butter(2, fc / (SR / 2), "high"); return signal.lfilter(b, a, sig)

def kick():
    x = tt(0.32); return np.sin(2 * np.pi * (48 * x + (150 - 48) / 28 * (1 - np.exp(-x * 28)))) * np.exp(-x * 11) + 0.25 * hp(rng.standard_normal(len(x)), 2500) * np.exp(-x * 220)
def snare():
    x = tt(0.2); return 0.75 * hp(rng.standard_normal(len(x)), 1400) * np.exp(-x * 26) + 0.5 * np.sin(2 * np.pi * 190 * x) * np.exp(-x * 40)
def hat(open_=False):
    x = tt(0.22 if open_ else 0.05); return hp(rng.standard_normal(len(x)), 7000) * np.exp(-x * (18 if open_ else 110))
def whoosh(d=0.55):
    x = tt(d); n = rng.standard_normal(len(x)); out = np.zeros(len(x)); step = 256
    for i in range(0, len(x), step):                      # filtre qui s'ouvre
        fc = 400 + 6000 * (i / len(x)) ** 2; b, a = signal.butter(1, fc / (SR / 2)); out[i:i + step] = signal.lfilter(b, a, n[max(0, i - 600):i + step])[-len(n[i:i + step]):]
    return out * (x / d) ** 2.2
def boom():
    x = tt(1.1); return np.sin(2 * np.pi * (38 * x + 90 / 9 * (1 - np.exp(-x * 9)))) * np.exp(-x * 4) + 0.3 * lp(rng.standard_normal(len(x)), 900) * np.exp(-x * 16)
def blip(m, d=0.09, duty=0.25): return pulse(hz(m), d, duty) * env(d, 0.002, 0.03, 18)
def crash():
    x = tt(1.6); return hp(rng.standard_normal(len(x)), 5000) * np.exp(-x * 3.2)

# ---------- la musique ----------
CH = [(45, [57, 60, 64]), (41, [57, 60, 65]), (48, [55, 60, 64]), (43, [55, 59, 62])]     # la mineur, fa, do, sol
MEL = [[76, None, 74, 72], [72, None, 69, None], [67, None, 72, 76], [74, None, 71, None]]
drop, pause0, pause1, last = C["B"], C["D"], C["D"] + 1.5, C["I"]
stop = last + 3.0                                        # la batterie s'arrête, l'accord résonne
bars = int((TOTAL - G0) / 2) + 1
for b in range(bars):
    t0 = G0 + b * 2; root, tones = CH[b % 4]
    full = drop <= t0 < stop; intro = t0 < drop
    for s in range(16):                                   # doubles croches : l'arpège
        at = t0 + s * 0.125
        if at >= stop + 1: break
        if pause0 <= at < pause1 and s % 2: continue
        note = (tones + [tones[0] + 12, tones[1] + 12, tones[2] + 12])[[0, 2, 4, 1, 3, 5, 4, 2][s % 8]] + (0 if intro else 12)
        g = 0.055 if intro else 0.075
        if at >= last: g *= max(0, 1 - (at - last) / 4.2)
        sig = pulse(hz(note), 0.11, 0.25 if s % 4 else 0.5) * env(0.11, 0.003, 0.04, 9)
        if intro: sig = lp(sig, 1400 + 2600 * (at / drop) ** 2)
        put(music, sig, at, g, -0.45 if s % 2 else 0.45)
        put(music, sig, at + 0.1875, g * 0.35, 0.45 if s % 2 else -0.45)        # écho de l'autre côté
    for e in range(8):                                    # croches : la basse
        at = t0 + e * 0.25
        if not (drop <= at < stop) or (pause0 <= at < pause1 and e % 4): continue
        f = hz(root - 12 + (12 if e % 2 else 0))
        put(music, lp(saw(f, 0.22) + 0.5 * pulse(f, 0.22), 900) * env(0.22, 0.004, 0.05, 5) * (0.55 if e % 2 == 0 else 1), at, 0.2)
    if not intro and t0 >= C["E"] and t0 < last:          # la mélodie, à partir des 12 jeux
        for q, m in enumerate(MEL[b % 4]):
            if m: x = tt(0.46); put(music, pulse(hz(m), 0.46, 0.125) * (1 + 0.004 * np.sin(2 * np.pi * 6 * x)) * env(0.46, 0.006, 0.1, 2.5), t0 + q * 0.5, 0.06, 0.1)
    pad = sum(np.sin(2 * np.pi * hz(m - 12) * tt(2.1)) + 0.4 * np.sin(2 * np.pi * hz(m) * tt(2.1)) for m in tones)
    put(music, pad * env(2.1, 0.5, 0.6), t0, 0.022 if not intro else 0.035)
    for q in range(4):                                    # la batterie
        at = t0 + q * 0.5
        if not (drop <= at < stop) or pause0 <= at < pause1: continue
        put(music, kick(), at, 0.5)
        if q % 2: put(music, snare(), at, 0.2)
        put(music, hat(), at + 0.25, 0.07, 0.3); put(music, hat(), at + 0.125, 0.03, -0.3); put(music, hat(), at + 0.375, 0.03, -0.3)
        if q == 3 and b % 2: put(music, hat(True), at + 0.25, 0.06, 0.3)
# la montée avant la première coupe, le silence de « Unfold », la reprise, la fin
put(music, whoosh(1.5), drop - 1.5, 0.3); put(music, crash(), drop, 0.16); put(music, boom(), drop, 0.5)
put(music, kick(), pause0, 0.5); put(music, boom(), pause0, 0.4)
put(music, whoosh(0.9), pause1 - 0.9, 0.3); put(music, crash(), pause1, 0.14); put(music, boom(), pause1, 0.45)
for k in range(4): put(music, snare(), pause1 - 0.5 + k * 0.125, 0.1 + 0.04 * k)          # roulement
put(music, crash(), last, 0.2); put(music, boom(), last, 0.5)
x = tt(4.5); final = sum(pulse(hz(m), 4.5, 0.5) for m in (45, 57, 64, 69, 72)) * np.exp(-x * 1.1)
put(music, lp(final, 2600) * env(4.5, 0.004, 1.5), stop, 0.045)

# ---------- les bruitages ----------
for k in "CDEFGHI":
    put(fx, whoosh(0.4), C[k] - 0.4, 0.16)
a = C["A"]
for i in range(3): put(fx, blip(72 + i * 2, 0.05), V["hook"]["t"] + i * V["hook"]["d"] * 0.3, 0.05)
put(fx, blip(84, 0.12), V["hook"]["t"] + V["hook"]["d"] + 0.15, 0.09, -0.4)
put(fx, np.concatenate([blip(76, 0.07), blip(83, 0.14)]), V["hook2"]["t"] + V["hook2"]["d"] * 0.55, 0.1)
put(fx, blip(88, 0.1), V["pick"]["t"] + V["pick"]["d"] * 0.45 + 0.02, 0.1, 0.2)              # l'appui sur la cartouche
e = V["jeux"]["t"]
for i in range(12): put(fx, blip(72 + [0, 4, 7, 12][i % 4] + (i // 4) * 2, 0.045), e + 0.12 + i * 0.075, 0.045, -0.5 + i / 11)
put(fx, np.concatenate([blip(81, 0.08), blip(88, 0.2)]), e + V["jeux"]["d"] * 0.58, 0.11, 0.4)   # la notification
f = V["opts"]
for i, fr in enumerate((0, 0.46, 0.7)): put(fx, np.concatenate([blip(69 + i * 5, 0.06), blip(76 + i * 5, 0.1)]), f["t"] + f["d"] * fr, 0.1, -0.5 + i * 0.5)
for k in range(1, int((C["H"] - C["G"]) / 0.5)): put(fx, np.concatenate([blip(64 + k * 3, 0.04, 0.5), blip(76 + k * 3, 0.07)]), C["G"] + k * 0.5, 0.1)
h = V["prix"]
for i in range(3): put(fx, blip(79 + i * 2, 0.06), h["t"] + h["d"] * 0.8 + i * 0.12, 0.06, -0.4 + i * 0.4)
i_ = V["fin"]
put(fx, np.concatenate([blip(76, 0.07), blip(81, 0.07), blip(88, 0.25)]), i_["t"] + i_["d"] * 0.45, 0.11)

# ---------- la voix ----------
for sid, v in V.items():
    with wave.open(f"{VOIX}/{sid}.wav") as w: s = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768
    s = hp(s, 85); s = s / (np.sqrt(np.mean(s ** 2)) + 1e-9) * 0.12        # même niveau pour chaque phrase
    i = int(v["t"] * SR); voice[i:i + len(s)] += s[: N - i]
voice = np.tanh(voice * 2.2) / 2.2 * 1.9                                    # compression douce
presence = signal.lfilter(*signal.butter(1, 6 / (SR / 2)), np.abs(voice) > 0.01)   # la musique s'efface sous la voix
duck = 1 - 0.55 * np.clip(presence * 1.6, 0, 1)
mix = music * duck[:, None] * 1.15 + fx * (0.75 + 0.25 * duck[:, None]) + voice[:, None]
fade = int(1.2 * SR); mix[-fade:] *= np.linspace(1, 0, fade)[:, None]
mix = np.tanh(mix * 1.1); mix = mix / np.max(np.abs(mix)) * 0.92
with wave.open(OUT, "wb") as w:
    w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((mix * 32767).astype("<i2").tobytes())
rms = lambda a: 20 * np.log10(np.sqrt(np.mean(a ** 2)) + 1e-9)
print("voix", round(rms(voice[np.abs(voice) > 0.01]), 1), "dB ; musique sous la voix", round(rms((music * duck[:, None])[presence > 0.5]), 1), "dB ; musique seule", round(rms(music[presence < 0.1]), 1), "dB")
