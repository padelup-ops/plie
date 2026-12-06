"""Vidéo mème du guide : python3 render.py SORTIE.mp4 LANGUE [vertical|carre] [instants…]
Carré : pour le fil de X, qui coupe souvent les vidéos verticales.
Images par render.js (Playwright), son écrit ici (rythme à 128 battements par minute et « boum » sur chaque chute)."""
import os, subprocess, sys, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
FPS, DURATION, SR = 30, 19, 44100
BOOMS = [1.1, 5.2, 8.0, 9.5, 11.0, 12.5, 14.8]   # les chutes de meme.html


def soundtrack(path):
    n = DURATION * SR
    mix = np.zeros(n)
    t = lambda d: np.arange(int(d * SR)) / SR

    def put(sig, at, gain):
        i = int(at * SR)
        if i >= n:
            return
        j = min(n, i + len(sig))
        mix[i:j] += sig[: j - i] * gain

    def boom():
        x = t(0.9)
        return np.sin(2 * np.pi * (38 * x + 90 * (1 - np.exp(-x * 9)) / 9)) * np.exp(-x * 4.5)

    beat = 60 / 128
    rng = np.random.default_rng(3)
    bass = [45, 45, 48, 43]  # la, la, do, sol (MIDI)
    k = 0
    at = 4.0
    while at < DURATION - 0.5:
        level = 0.45 if at < 8 else 1.0
        x = t(0.25)
        put(np.sin(2 * np.pi * (45 * x + 70 * (1 - np.exp(-x * 30)) / 30)) * np.exp(-x * 14), at, 0.55 * level)  # grosse caisse
        hat = rng.standard_normal(int(0.04 * SR)) * np.exp(-t(0.04) * 90)
        put(hat, at + beat / 2, 0.07 * level)
        f = 440 * 2 ** ((bass[(k // 4) % 4] - 69) / 12)
        y = t(beat * 0.9)
        put(np.sign(np.sin(2 * np.pi * f * y)) * 0.5 * np.exp(-y * 3), at, 0.08 * level)  # basse carrée, façon chiptune
        at += beat
        k += 1
    for b in BOOMS:
        put(boom(), b, 0.9)
    final = sum(np.sin(2 * np.pi * 440 * 2 ** ((m - 69) / 12) * t(3.5)) for m in (57, 64, 69, 72))
    put(final * np.exp(-t(3.5) * 1.2), 15.0, 0.06)
    mix[-int(1.5 * SR):] *= np.linspace(1, 0, int(1.5 * SR))
    mix = np.tanh(mix * 1.4) * 0.85
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((mix * 32767).astype("<i2").tobytes())


def main():
    out, lang = os.path.abspath(sys.argv[1]), sys.argv[2]
    fmt = sys.argv[3] if len(sys.argv) > 3 else "vertical"
    work = os.path.join(os.path.dirname(out), f"meme-travail-{lang}-{fmt}")
    if len(sys.argv) > 4:
        subprocess.run(["node", os.path.join(HERE, "render.js"), os.path.join(work, "essais"), lang, fmt] + sys.argv[4:], check=True)
        return
    subprocess.run(["node", os.path.join(HERE, "render.js"), os.path.join(work, "images"), lang, fmt, "tout"], check=True)
    soundtrack(os.path.join(work, "son.wav"))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", os.path.join(work, "images", "f%05d.jpg"),
                    "-i", os.path.join(work, "son.wav"), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "24", "-preset", "slow",
                    "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", "-shortest", out], check=True)
    print(out, os.path.getsize(out) // 1024, "Ko")


if __name__ == "__main__":
    main()
