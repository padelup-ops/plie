"""FOLDVIEW CLOCK : la bande-son des vidéos, fabriquée ici (aucun son emprunté).

    python3 son.py sortie.wav [durée] [carton] [coupe,coupe,...]

Une nappe calme, le tic-tac de l'horloge (un par seconde, jusqu'au carton de fin), un souffle avant chaque coupe et une
note de cloche quand le carton arrive. 48 kHz, stéréo, 16 bits.
"""
import sys, wave
import numpy as np

out = sys.argv[1]
total = float(sys.argv[2]) if len(sys.argv) > 2 else 15.0
card = float(sys.argv[3]) if len(sys.argv) > 3 else 13.0
cuts = [float(x) for x in sys.argv[4].split(",")] if len(sys.argv) > 4 and sys.argv[4] else [2.5, 4.6, 6.9, 9.2, 11.7]

SR = 48000
n = int(total * SR)
t = np.arange(n) / SR
rng = np.random.default_rng(7)
left, right = np.zeros(n), np.zeros(n)


def smooth(a, b, x):
    k = np.clip((x - a) / (b - a), 0, 1)
    return k * k * (3 - 2 * k)


def lowpass(noise, cutoff):
    spectrum = np.fft.rfft(noise)
    freqs = np.fft.rfftfreq(len(noise), 1 / SR)
    return np.fft.irfft(spectrum / (1 + (freqs / cutoff) ** 2), len(noise))


# La nappe : la majeur avec sa neuvième, chaque note doublée et à peine désaccordée entre les deux oreilles.
swell = smooth(0, 2.2, t) * (1 - 0.35 * smooth(card - 0.6, card, t)) * (1 - smooth(total - 1.3, total, t))
for k, (freq, level) in enumerate([(110.0, 0.085), (164.81, 0.06), (220.0, 0.05), (277.18, 0.036), (329.63, 0.028), (493.88, 0.014)]):
    breath = 0.8 + 0.2 * np.sin(2 * np.pi * t / (5.5 + 1.3 * k) + k)
    left += level * breath * swell * np.sin(2 * np.pi * freq * 0.9992 * t + k)
    right += level * breath * swell * np.sin(2 * np.pi * freq * 1.0008 * t + 1.7 * k)

# Le tic-tac : un petit choc sec et sa résonance, une fois par seconde, un coup plus grave sur deux.
for second in range(int(card) + 1):
    at = second + 0.02
    if at >= card:
        break
    i = int(at * SR)
    length = int(0.09 * SR)
    if i + length > n:
        break
    local = np.arange(length) / SR
    tone = 1750.0 if second % 2 == 0 else 1380.0
    click = rng.standard_normal(length) * np.exp(-local / 0.0025) * 0.5 + np.sin(2 * np.pi * tone * local) * np.exp(-local / 0.018)
    level = 0.2 * (0.55 + 0.45 * smooth(0, 1.5, at))
    pan = 0.12 if second % 2 == 0 else -0.12
    left[i:i + length] += click * level * (1 - pan)
    right[i:i + length] += click * level * (1 + pan)

# Un souffle qui monte jusqu'à chaque coupe.
air = lowpass(rng.standard_normal(n), 1400.0)
air /= np.max(np.abs(air))
for cut in cuts:
    envelope = smooth(cut - 0.42, cut, t) ** 2 * (1 - smooth(cut, cut + 0.1, t))
    left += air * envelope * 0.16
    right += np.roll(air, 331) * envelope * 0.16

# Le carton : une note de cloche et un coup sourd.
bell = np.clip(t - card, 0, None)
on = (t >= card).astype(float)
for ratio, level, decay in [(1.0, 0.15, 1.5), (2.0, 0.055, 1.0), (3.01, 0.028, 0.7), (4.24, 0.012, 0.4)]:
    ring = on * level * np.exp(-bell / decay) * np.sin(2 * np.pi * 440.0 * ratio * bell)
    left += ring
    right += ring
thump = on * 0.3 * np.exp(-bell / 0.16) * np.sin(2 * np.pi * (55 + 40 * np.exp(-bell / 0.05)) * bell)
left += thump
right += thump

mix = np.stack([left, right], axis=1)
mix = np.tanh(mix * 1.6) / 1.6
mix *= 0.7 / np.max(np.abs(mix))
mix *= (1 - smooth(total - 0.35, total, t))[:, None]
with wave.open(out, "wb") as f:
    f.setnchannels(2)
    f.setsampwidth(2)
    f.setframerate(SR)
    f.writeframes((mix * 32767).astype("<i2").tobytes())
print("son :", out, f"{total:.1f} s")
