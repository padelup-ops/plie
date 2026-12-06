"""Voix off anglaise réaliste de la vidéo explicative : chaque phrase de script.json lue par une voix neuronale Kokoro
(Apache 2.0), en WAV 44,1 kHz. Une voix par dossier : DOSSIER/<voix>/en/<id>.wav et DOSSIER/<voix>/durees.json,
le format que lit render.py. Usage : python3 voix_ia.py DOSSIER [voix…] ; SCRIPT=choc.json pour une autre vidéo
(le champ « dit » d'une phrase, s'il existe, est ce qui est lu à la place de la légende)."""
import json, os, subprocess, sys, wave
import numpy as np
import soundfile as sf
from kokoro import KPipeline

HERE = os.path.dirname(os.path.abspath(__file__))
out = sys.argv[1]
voices = sys.argv[2:] or ["am_michael", "am_puck", "af_heart"]
data = json.load(open(os.path.join(HERE, os.environ.get("SCRIPT", "script.json")), encoding="utf-8"))
script, speed = data["en"], data.get("rythme", {}).get("vitesse", 1.0)
pipe = KPipeline(lang_code="a")
for voice in voices:
    folder = os.path.join(out, voice, "en")
    os.makedirs(folder, exist_ok=True)
    durees = {"voix": {"en": voice}, "en": {}}
    for seg in script:
        audio = np.concatenate([a for _, _, a in pipe(seg.get("dit", seg["texte"]), voice=voice, speed=speed)])
        raw = os.path.join(folder, seg["id"] + "-24k.wav")
        wav = os.path.join(folder, seg["id"] + ".wav")
        sf.write(raw, audio, 24000)
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", raw, "-ar", "44100", "-ac", "1", "-sample_fmt", "s16", wav], check=True)
        os.remove(raw)
        with wave.open(wav) as w:
            durees["en"][seg["id"]] = round(w.getnframes() / w.getframerate(), 3)
        print(voice, seg["id"], durees["en"][seg["id"]], "s", flush=True)
    json.dump(durees, open(os.path.join(out, voice, "durees.json"), "w"), indent=1)
