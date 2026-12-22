"""Vidéo promo, étape 2 : la bande-son. Voix off, musique du jeu (elle s'efface sous la voix) et bruitages du jeu,
calés sur ce qui se passe à l'image (tirs, éliminations, arrivées dans le salon).

  python tools/promo/mix.py DOSSIER LANGUE SONS

DOSSIER : plan-<langue>.json (render.mjs … plan), voix/, clips/. SONS : les sons du jeu rendus par
« OUT=SONS node tests/audio.mjs ». Écrit DOSSIER/son-<langue>.wav (48 kHz, stéréo, -14 LUFS).
"""
import json
import os
import re
import subprocess
import sys

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfilt

out, lang, sounds = sys.argv[1:4]
SR = 48000
plan = json.load(open(f"{out}/plan-{lang}.json"))
scene = {s["id"]: s for s in plan["scenes"]}
N = int((plan["total"] + 0.05) * SR)


def load(path):
    a, sr = sf.read(path, dtype="float32", always_2d=True)
    if sr != SR:
        g = np.gcd(SR, sr)
        a = resample_poly(a, SR // g, sr // g, axis=0).astype(np.float32)
    return np.repeat(a, 2, axis=1) if a.shape[1] == 1 else a


def put(buf, a, at, gain=1.0):
    i = max(0, int(at * SR))
    n = min(len(a), len(buf) - i)
    if n > 0:
        buf[i:i + n] += a[:n] * gain


fx = {}


def sfx(name):
    if name not in fx:
        fx[name] = load(f"{sounds}/{name}.wav")
    return fx[name]


# la voix
voice = np.zeros((N, 2), np.float32)
for s in plan["scenes"]:
    put(voice, load(f"{out}/voix/{lang}/{s['id']}.wav"), s["start"] + s["voiceAt"])

# toutes les voix au même niveau (certaines sont plus denses que d'autres) : on mesure là où ça parle
active = np.abs(voice).max(axis=1) > 0.02
voice *= 0.14 / max(1e-6, float(np.sqrt((voice[active] ** 2).mean())))

# la musique : calme jusqu'au logo, complète ensuite (même tempo, même mesure : on passe de l'une à l'autre)
skip = int(0.05 * SR)                                     # le rendu commence 50 ms après le début du fichier
menu, game = load(f"{sounds}/musique-menu.wav")[skip:skip + N], load(f"{sounds}/musique-game.wav")[skip:skip + N]
t = np.arange(N) / SR
x = np.clip((t - scene["logo"]["start"]) / 0.06 + 0.5, 0, 1)[:, None]
music = menu * (1 - x) * 1.25 + game * x
music *= (np.clip(t / 0.12, 0, 1) * np.clip((plan["total"] - t) / 1.4, 0, 1))[:, None]
# elle s'efface sous la voix : enveloppe de la voix, montée rapide, retour lent
env = np.sqrt(np.convolve((voice ** 2).mean(axis=1), np.ones(1440) / 1440, mode="same"))
duck, level = np.zeros(N, np.float32), 0.0
ctl = np.clip(env / 0.04, 0, 1)
for i in range(0, N, 48):                                  # pas de 1 ms
    target = ctl[i]
    level += (target - level) * (0.06 if target > level else 0.006)
    duck[i:i + 48] = level
music *= (1.9 * (1 - 0.62 * duck))[:, None]

# les bruitages : ceux du jeu, là où l'image les montre
noise = np.zeros((N, 2), np.float32)
for clip, sid in (("solo", "solo"), ("wrist", "watch"), ("rush", "rush")):
    s, log = scene[sid], json.load(open(f"{out}/clips/{lang}/{clip}.json"))
    for i, ev in enumerate(log):
        k = 0.25 + i / plan["fps"]
        if k > s["dur"] - 0.05:
            break
        if ev["shot"]:
            put(noise, sfx("shot_" + ev["weapon"]), s["start"] + k, 0.5)
        if ev["kill"]:
            put(noise, sfx("kill"), s["start"] + k, 0.75)
        elif ev["hit"]:
            put(noise, sfx("hit"), s["start"] + k, 0.5)
        if ev["hurt"]:
            put(noise, sfx("hurt"), s["start"] + k, 0.6)
# le coup au poignet de la montre : deux battements sourds, quand une menace apparaît hors du champ de vision
# (même règle que l'app et que l'image : RadarState.dangerBehind, promo.html)
def danger(pk):
    return bool(pk) and any(abs(p[0]) > 60 and (p[3] == 1 or p[1] < 22) and p[2] != 5 for p in pk["b"])


tt = np.arange(int(0.085 * SR)) / SR
thud = (np.sin(2 * np.pi * 155 * tt) + 0.35 * np.sin(2 * np.pi * 310 * tt)) * np.exp(-tt * 38) * np.minimum(1, tt / 0.004)
buzz = np.zeros(int(0.3 * SR), np.float32)
for at in (0.0, 0.13):
    buzz[int(at * SR):int(at * SR) + len(thud)] += thud.astype(np.float32)
buzz = np.stack([buzz, buzz], axis=1) * 0.5
wl = [ev.get("w") for ev in json.load(open(f"{out}/clips/{lang}/wrist.json"))]
for i, pk in enumerate(wl):
    k = 0.25 + i / plan["fps"]
    if danger(pk) and not (i and danger(wl[i - 1])) and 0.9 < k < scene["watch"]["dur"] - 0.3:
        put(noise, buzz, scene["watch"]["start"] + k, 1.6)
put(noise, sfx("hit"), scene["hook"]["start"] + 0.2, 1.3)
for i in range(3):                                         # les trois « sans »
    put(noise, sfx("hit"), scene["no"]["start"] + scene["no"]["voiceAt"] + scene["no"]["voice"] * (i / 3) * 0.94, 0.9)
put(noise, sfx("wave"), scene["logo"]["start"], 0.8)
lob = scene["lobby"]
for n in range(2, 13):                                     # un joueur de plus : un clic
    put(noise, sfx("ui"), lob["start"] + 0.5 + (n - 1) / 11.99 * max(0.1, lob["dur"] - 1.3), 1.4)
for j in range(1, 8):                                      # un blaster de plus : un rechargement
    k = 0.1 + (j * 15 - 1) / plan["fps"]
    if k < scene["blasters"]["dur"] - 0.2:
        put(noise, sfx("reload"), scene["blasters"]["start"] + k, 0.45)
put(noise, sfx("win"), scene["end"]["start"] + 0.05, 0.7)
# un souffle à chaque coupe
rng = np.random.default_rng(7)
whoosh = sosfilt(butter(2, [500, 5000], btype="band", fs=SR, output="sos"), rng.standard_normal(int(0.34 * SR))).astype(np.float32)
whoosh *= np.hanning(len(whoosh)) ** 2
whoosh = np.stack([whoosh, np.roll(whoosh, 240)], axis=1) * 0.11
for s in plan["scenes"][1:]:
    put(noise, whoosh, s["start"] - 0.19)

mix = voice * 1.0 + music + noise * 0.42
mix = np.tanh(mix * 0.9) / 0.9                               # plafond doux
raw = f"{out}/son-{lang}-brut.wav"
sf.write(raw, mix, SR)

# niveau des réseaux sociaux : -14 LUFS, crêtes à -1,5 dB (deux passes : mesure, puis gain fixe)
aim = "I=-14:TP=-1.5:LRA=11"
m = subprocess.run(["ffmpeg", "-hide_banner", "-i", raw, "-af", f"loudnorm={aim}:print_format=json", "-f", "null", "-"], capture_output=True, text=True)
j = json.loads(re.search(r"\{[^{}]+\}\s*$", m.stderr).group(0))
af = f"loudnorm={aim}:measured_I={j['input_i']}:measured_TP={j['input_tp']}:measured_LRA={j['input_lra']}:measured_thresh={j['input_thresh']}:offset={j['target_offset']}:linear=true"
subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-af", af, "-ar", str(SR), f"{out}/son-{lang}.wav"], check=True)
os.remove(raw)
rms = lambda a: float(np.sqrt((a ** 2).mean()))
print(f"{lang} : {plan['total']:.1f} s | avant réglage {j['input_i']} LUFS, crête {j['input_tp']} dB | voix {rms(voice):.3f}, musique {rms(music):.3f}, bruitages {rms(noise * 0.42):.3f}")
