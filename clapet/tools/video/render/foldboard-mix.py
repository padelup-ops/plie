# Le son de la vidéo Foldboard : la musique de la vidéo presse de Foldly (sans voix), la voix de chaque scène,
# le « toc » des coups sur le bord, la touche sur la place vide et le petit souffle du clavier qui change de côté.
# python3 mix.py <lang> <sortie.wav>
import os, subprocess, sys, wave
import numpy as np

HERE = os.environ.get("FOLDBOARD_VIDEO", ".")  # music.wav (branche ci-foldly-music-stem) et voice/ (branche ci-foldboard-voice)
SR = 44100
lang, out = sys.argv[1], sys.argv[2]


def read_wav(path, rate=SR):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "s16le", "-ac", "1", "-ar", str(rate), "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768


def trim(y, thr=0.01):
    idx = np.where(np.abs(y) > thr)[0]
    if len(idx) == 0:
        return y
    a, b = max(0, idx[0] - int(0.02 * SR)), min(len(y), idx[-1] + int(0.08 * SR))
    return y[a:b]


def tempo(y, f):
    if abs(f - 1) < 1e-3:
        return y
    raw = subprocess.run(["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                          "-filter:a", f"atempo={f}", "-f", "f32le", "-"], input=y.astype(np.float32).tobytes(),
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32)


raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{HERE}/music.wav", "-f", "s16le", "-ac", "2", "-ar", str(SR), "-"],
                     capture_output=True, check=True).stdout
music = np.frombuffer(raw, dtype=np.int16).astype(np.float32).reshape(-1, 2) / 32768
N = int(36.1 * SR)
music = np.pad(music, ((0, max(0, N - len(music))), (0, 0)))[:N]

# La voix : une phrase par scène, posée juste après la coupe. Elle ne doit pas déborder sur la scène suivante.
cuts = [0, 3.8, 8.0, 12.5, 17.6, 20.3, 24.4, 28.0, 32.8]
starts = [0.35, 3.95, 8.2, 12.75, 17.75, 20.5, 24.45, 28.3]
voice = np.zeros(N, dtype=np.float32)
duck = np.zeros(N, dtype=np.float32)
for i, t0 in enumerate(starts):
    y = trim(read_wav(f"{HERE}/voice/{lang}-{i + 1:02d}.wav"))
    room = cuts[i + 1] - t0 - 0.1
    if len(y) / SR > room:
        y = tempo(y, min(1.25, len(y) / SR / room))
    speech = y[np.abs(y) > 0.02]
    y = y * (0.12 / max(1e-6, np.sqrt(np.mean(speech ** 2))))
    a = int(t0 * SR)
    b = min(N, a + len(y))
    voice[a:b] += y[: b - a]
    duck[a:b] = 1
    print(f"{lang}-{i + 1:02d} {t0:5.2f} → {t0 + len(y) / SR:5.2f} s (scène jusqu'à {cuts[i + 1]})")

# La musique baisse un peu sous la voix (montée et descente douces).
k = int(0.18 * SR)
env = np.convolve(duck, np.ones(k) / k, mode="same")
mono = voice.copy()

rng = np.random.default_rng(7)


def place(sig, t, gain):
    a = int(t * SR)
    b = min(N, a + len(sig))
    mono[a:b] += gain * sig[: b - a]


def knock_sound():
    # Un « toc » de bout de doigt sur le cadre : un claquement bref et un petit coup sourd.
    n = int(0.16 * SR)
    t = np.arange(n) / SR
    body = np.sin(2 * np.pi * (950 - 2200 * t) * t) * np.exp(-t / 0.018)
    thump = np.sin(2 * np.pi * 150 * t) * np.exp(-t / 0.045)
    click = rng.standard_normal(n) * np.exp(-t / 0.002)
    return 0.55 * body + 0.6 * thump + 0.25 * click


def tap_sound():
    n = int(0.08 * SR)
    t = np.arange(n) / SR
    return np.sin(2 * np.pi * 1900 * t) * np.exp(-t / 0.008) * 0.5 + rng.standard_normal(n) * np.exp(-t / 0.0015) * 0.25


def whoosh():
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    # un bruit adouci (passe-bas simple) qui monte puis retombe
    for _ in range(3):
        noise = np.convolve(noise, np.ones(6) / 6, mode="same")
    return noise * np.sin(np.pi * t / t[-1]) ** 2


K1, K2, P1, P2 = 4.75, 6.55, 9.0, 10.95
for tk in (K1, K2):
    place(knock_sound(), tk, 0.42)
    place(whoosh(), tk + 0.08, 0.10)
for tp in (P1, P2):
    place(tap_sound(), tp, 0.30)
    place(whoosh(), tp + 0.1, 0.09)

stereo = music * 0.95 * (1 - 0.3 * env)[:, None] + mono[:, None]
# Fin : la musique s'éteint sur la dernière demi-seconde.
fade = int(0.5 * SR)
stereo[-fade:] *= np.linspace(1, 0, fade)[:, None]
# Au niveau de la vidéo de Foldly (moyenne ≈ 0,125), les crêtes adoucies au-dessus de 0,9.
stereo *= 0.125 / np.sqrt(np.mean(stereo ** 2))
over = np.abs(stereo) > 0.9
stereo[over] = np.sign(stereo[over]) * (0.9 + 0.08 * np.tanh((np.abs(stereo[over]) - 0.9) / 0.08))
print(f"crête {np.max(np.abs(stereo)):.2f}, niveau moyen {np.sqrt(np.mean(stereo ** 2)):.3f}")
with wave.open(out, "wb") as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((np.clip(stereo, -1, 1) * 32767).astype(np.int16).tobytes())
