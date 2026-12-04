"""Le son de la vidéo de Repline : la musique des vidéos de Foldly et de Foldboard (sans voix) et, quand elle
existe, la voix de chaque scène, posée juste après la coupe.

    python3 mix.py <langue> <sortie.wav>

REPLINE_VIDEO (par défaut « out ») : le dossier où se trouvent music.wav (branche ci-foldly-music-stem) et,
si on veut la voix, voice/<langue>-01.wav … -08.wav (branche ci-repline-voice, workflow « Repline - voix de la vidéo »).
"""
import os
import subprocess
import sys
import wave

import numpy as np

HERE = os.environ.get("REPLINE_VIDEO", "out")
SR = 44100
DUR = 36.1
lang, out = sys.argv[1], sys.argv[2]


def read(path, channels):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "s16le", "-ac", str(channels), "-ar", str(SR), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768


def trim(y, thr=0.01):
    idx = np.where(np.abs(y) > thr)[0]
    if len(idx) == 0:
        return y
    return y[max(0, idx[0] - int(0.02 * SR)):min(len(y), idx[-1] + int(0.08 * SR))]


def tempo(y, f):
    if abs(f - 1) < 1e-3:
        return y
    raw = subprocess.run(["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                          "-filter:a", f"atempo={f}", "-f", "f32le", "-"], input=y.astype(np.float32).tobytes(),
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32)


N = int(DUR * SR)
music = read(f"{HERE}/music.wav", 2).reshape(-1, 2)
music = np.pad(music, ((0, max(0, N - len(music))), (0, 0)))[:N]

# Les mêmes coupes que promo.html ; une phrase par scène, qui ne déborde pas sur la suivante.
cuts = [0, 3.8, 8.0, 12.5, 17.6, 20.3, 24.4, 28.0, 32.8]
starts = [0.35, 3.95, 8.2, 12.75, 17.7, 20.5, 24.55, 28.3]
voice = np.zeros(N, dtype=np.float32)
duck = np.zeros(N, dtype=np.float32)
spoken = 0
for i, t0 in enumerate(starts):
    path = f"{HERE}/voice/{lang}-{i + 1:02d}.wav"
    if not os.path.exists(path):
        continue
    y = trim(read(path, 1))
    room = cuts[i + 1] - t0 - 0.1
    if len(y) / SR > room:
        y = tempo(y, min(1.25, len(y) / SR / room))
    speech = y[np.abs(y) > 0.02]
    y = y * (0.12 / max(1e-6, np.sqrt(np.mean(speech ** 2))))
    a = int(t0 * SR)
    b = min(N, a + len(y))
    voice[a:b] += y[: b - a]
    duck[a:b] = 1
    spoken += 1
    print(f"{lang}-{i + 1:02d} {t0:5.2f} → {t0 + len(y) / SR:5.2f} s (scène jusqu'à {cuts[i + 1]})")
print("voix :", f"{spoken} phrases" if spoken else "aucune (musique seule)")

# La musique baisse un peu sous la voix (montée et descente douces).
k = int(0.18 * SR)
env = np.convolve(duck, np.ones(k) / k, mode="same")
stereo = music * 0.95 * (1 - 0.3 * env)[:, None] + voice[:, None]
fade = int(0.5 * SR)
stereo[-fade:] *= np.linspace(1, 0, fade)[:, None]
# Au niveau des vidéos de Foldly et de Foldboard (moyenne ≈ 0,125), les crêtes adoucies au-dessus de 0,9.
stereo *= 0.125 / np.sqrt(np.mean(stereo ** 2))
over = np.abs(stereo) > 0.9
stereo[over] = np.sign(stereo[over]) * (0.9 + 0.08 * np.tanh((np.abs(stereo[over]) - 0.9) / 0.08))
print(f"crête {np.max(np.abs(stereo)):.2f}, niveau moyen {np.sqrt(np.mean(stereo ** 2)):.3f}")
with wave.open(out, "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((np.clip(stereo, -1, 1) * 32767).astype(np.int16).tobytes())
