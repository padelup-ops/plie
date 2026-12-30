#!/usr/bin/env python3
"""Les petits sons d'Hélium, calculés : le film qui craque et cède, la pilule qui se brise, la prise notée, les billes.
   python3 helium/tools/sons.py"""
import math, pathlib, random, struct, wave

RATE = 44_100
out = pathlib.Path(__file__).resolve().parent.parent / "Helium/Sounds"
out.mkdir(exist_ok=True)
random.seed(7)


def save(name, samples):
    top = max(abs(s) for s in samples) or 1
    with wave.open(str(out / f"{name}.wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(s / top * 0.85 * 32_767)) for s in samples))


def blank(seconds): return [0.0] * int(RATE * seconds)


def add(buf, at, seconds, f):
    i0 = int(at * RATE)
    for n in range(int(seconds * RATE)):
        if i0 + n < len(buf): buf[i0 + n] += f(n / RATE)


def crackle(buf, at, length, level):
    """Un froissement de plastique : du bruit bref, plutôt aigu."""
    last = 0.0
    i0 = int(at * RATE)
    for n in range(int(length * RATE)):
        x = random.uniform(-1, 1)
        high = x - last
        last = x
        if i0 + n < len(buf): buf[i0 + n] += high * level * math.exp(-n / RATE / (length * 0.22))


pop = blank(0.30)
crackle(pop, 0.0, 0.018, 0.5)
crackle(pop, 0.016, 0.05, 0.9)
add(pop, 0.016, 0.16, lambda t: 1.5 * math.sin(2 * math.pi * (210 * t + 26 * (1 - math.exp(-t * 60)))) * math.exp(-t * 34))
for k in range(7): crackle(pop, 0.05 + random.random() * 0.13, 0.006, 0.28)
save("pop", pop)

pose = blank(0.42)
for f, a, d in ((740, 1.0, 16), (1480, 0.35, 24), (2230, 0.16, 34)):
    add(pose, 0.0, 0.4, lambda t, f=f, a=a, d=d: a * math.sin(2 * math.pi * f * t) * math.exp(-t * d) * min(1, t * 900))
add(pose, 0.0, 0.05, lambda t: 0.7 * math.sin(2 * math.pi * 190 * t) * math.exp(-t * 70))
save("pose", pose)

beads = blank(1.7)
for k in range(150):
    at = 0.18 + 1.3 * (k / 150) ** 0.9 + random.uniform(-0.03, 0.03)
    f, a = random.uniform(2_300, 4_900), random.uniform(0.15, 1.0) * (1 - 0.55 * k / 150)
    add(beads, max(0, at), 0.03, lambda t, f=f, a=a: a * math.sin(2 * math.pi * f * t) * math.exp(-t * 210))
save("billes", beads)
# Le film se tend : trois petits craquements différents.
for v in range(3):
    c = blank(0.16)
    at = 0.0
    for k in range(5 + v):
        crackle(c, at, 0.005 + random.random() * 0.010, random.uniform(0.35, 1.0))
        f = random.uniform(1_500, 2_900)
        add(c, at, 0.02, lambda t, f=f: 0.35 * math.sin(2 * math.pi * f * t) * math.exp(-t * 320))
        at += random.uniform(0.008, 0.030)
    save(f"craque{v + 1}", c)

# La pilule se brise : un choc sec, puis les miettes qui retombent.
casse = blank(0.42)
crackle(casse, 0.0, 0.030, 1.0)
crackle(casse, 0.012, 0.055, 0.7)
add(casse, 0.0, 0.09, lambda t: 1.1 * math.sin(2 * math.pi * 330 * t) * math.exp(-t * 75))
add(casse, 0.004, 0.06, lambda t: 0.6 * math.sin(2 * math.pi * 1_120 * t) * math.exp(-t * 130))
for k in range(22):
    at, f, a = 0.03 + 0.30 * random.random() ** 1.6, random.uniform(2_400, 5_600), random.uniform(0.08, 0.34)
    add(casse, at, 0.02, lambda t, f=f, a=a: a * math.sin(2 * math.pi * f * t) * math.exp(-t * 300))
save("casse", casse)
print("sons :", ", ".join(p.name for p in sorted(out.glob("*.wav"))))
