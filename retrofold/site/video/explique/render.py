"""Vidéo explicative du guide : python3 render.py VOIX SORTIE.mp4 LANGUE [vertical|carre] [instants…]
VOIX : le dossier sorti de voix.sh (branche ci-retrofold-voix). Le minutage vient de la durée de chaque phrase lue :
chaque mot de la légende apparaît à sa place estimée dans la phrase. Images : render.js. Son : la voix, un fond
musical doux et un souffle à chaque plan."""
import json, os, re, subprocess, sys, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
FPS, SR = 30, 44100
# VIDEO=choc : la page choc.html et le texte choc.json (sinon explique.html et script.json)
VIDEO = os.environ.get("VIDEO", "explique")
SCRIPT = "script.json" if VIDEO == "explique" else VIDEO + ".json"
RYTHME = json.load(open(os.path.join(HERE, SCRIPT), encoding="utf-8")).get("rythme", {})
LEAD, GAP, TAIL = RYTHME.get("lead", 0.8), RYTHME.get("gap", 0.5), RYTHME.get("tail", 4.2)


def timeline(voix, lang):
    script = json.load(open(os.path.join(HERE, SCRIPT), encoding="utf-8"))[lang]
    durees = json.load(open(os.path.join(voix, "durees.json")))[lang]
    t, segs = LEAD, []
    for s in script:
        dur = durees[s["id"]]
        words = s["texte"].split()
        weights = [len(re.sub(r"\W", "", w)) + 2 + (3 if re.search(r"[.,:;…]$", w) else 0) for w in words]
        tot, acc, out = sum(weights), 0, []
        for w, k in zip(words, weights):
            out.append({"w": w, "t": round(t + dur * 0.92 * acc / tot, 3), "strong": w in s["fort"]})
            acc += k
        segs.append({"id": s["id"], "start": round(t, 3), "dur": dur, "words": out})
        t += dur + GAP
    return segs, round(t - GAP + TAIL, 2)


def beat(put, tt, segs, total):
    """Un rythme sec à 120 BPM (grosse caisse, charleston, basse) et un impact à chaque plan, discret sous la voix."""
    rng = np.random.default_rng(9)
    spb = 0.5
    kick_x = tt(0.35)
    kick = np.sin(2 * np.pi * (45 + 90 * np.exp(-kick_x * 30)) * kick_x) * np.exp(-kick_x * 9)
    hat_x = tt(0.06)
    hat = np.diff(rng.standard_normal(len(hat_x) + 1)) * np.exp(-hat_x * 70)
    bass_notes = [33, 33, 36, 31]
    end = total - 2.0
    for k, at in enumerate(np.arange(0, end, spb)):
        put(kick, at, 0.34)
        put(hat, at + spb / 2, 0.05)
        if k % 2 == 0:
            f = 440 * 2 ** ((bass_notes[(k // 8) % 4] - 69) / 12)
            x = tt(spb * 0.9)
            put(np.tanh(2.5 * np.sin(2 * np.pi * f * x)) * np.exp(-x * 3), at, 0.09)
    for s in segs:
        x = tt(1.2)
        boom = np.sin(2 * np.pi * (40 + 120 * np.exp(-x * 12)) * x) * np.exp(-x * 3.5)
        noise = rng.standard_normal(len(x)) * np.exp(-x * 14)
        put(boom * 0.5 + noise * 0.18, s["start"] - 0.06, 0.45)
    x = tt(2.4)
    put(np.sin(2 * np.pi * 220 * x) * np.exp(-x * 1.5) + 0.5 * np.sin(2 * np.pi * 330 * x) * np.exp(-x * 1.5), segs[-1]["start"], 0.12)


def soundtrack(voix, lang, segs, total, path):
    n = int(total * SR)
    mix = np.zeros(n)
    tt = lambda d: np.arange(int(d * SR)) / SR

    def put(sig, at, gain):
        i = int(at * SR)
        if i >= n:
            return
        j = min(n, i + len(sig))
        mix[i:j] += sig[: j - i] * gain

    if RYTHME.get("musique") == "beat":
        beat(put, tt, segs, total)
    # fond : une nappe grave qui pulse lentement, deux accords
    for k, at in enumerate(np.arange(0, total, 4.0) if RYTHME.get("musique") != "beat" else []):
        notes = (45, 52, 57) if k % 2 == 0 else (43, 50, 55)
        x = tt(4.3)
        pad = sum(np.sin(2 * np.pi * 440 * 2 ** ((m - 69) / 12) * x) for m in notes)
        env = np.minimum(1, x / 1.2) * np.minimum(1, (4.3 - x) / 1.2)
        put(pad * env, at, 0.03)
    rng = np.random.default_rng(5)
    for s in segs:  # souffle à chaque plan
        x = tt(0.6)
        noise = rng.standard_normal(len(x))
        whoosh = np.convolve(noise, np.ones(40) / 40, mode="same") * np.sin(np.pi * x / 0.6) ** 2
        put(whoosh, s["start"] - 0.35, 0.25)
    for s in segs:  # la voix
        with wave.open(os.path.join(voix, lang, s["id"] + ".wav")) as w:
            v = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(float) / 32768
        put(v, s["start"], 1.0)
    mix[-int(1.5 * SR):] *= np.linspace(1, 0, int(1.5 * SR))
    peak = np.max(np.abs(mix)) or 1
    mix = mix / peak * 0.9
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((mix * 32767).astype("<i2").tobytes())


def main():
    voix, out, lang = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2]), sys.argv[3]
    fmt = sys.argv[4] if len(sys.argv) > 4 else "vertical"
    work = os.path.join(os.path.dirname(out), f"{VIDEO}-travail-{lang}-{fmt}")
    os.makedirs(work, exist_ok=True)
    segs, total = timeline(voix, lang)
    params = os.path.join(work, "params.json")
    model = "console.glb" if os.path.exists(os.path.join(HERE, "console.glb")) else None
    json.dump({"lang": lang, "square": fmt == "carre", "total": total, "segs": segs, "consoleModel": model, "page": VIDEO + ".html"}, open(params, "w"), ensure_ascii=False)
    node = ["node", os.path.join(HERE, "render.js")]
    if len(sys.argv) > 5:
        subprocess.run(node + [os.path.join(work, "essais"), params] + sys.argv[5:], check=True)
        return
    subprocess.run(node + [os.path.join(work, "images"), params, "tout"], check=True)
    soundtrack(voix, lang, segs, total, os.path.join(work, "son.wav"))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(FPS), "-i", os.path.join(work, "images", "f%05d.jpg"),
                    "-i", os.path.join(work, "son.wav"), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "22", "-preset", "slow",
                    "-c:a", "aac", "-b:a", "160k", "-movflags", "+faststart", "-shortest", out], check=True)
    print(out, os.path.getsize(out) // 1024, "Ko,", total, "s")


if __name__ == "__main__":
    main()
