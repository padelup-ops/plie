"""Voix off de la vidéo promo : une phrase par scène, dans chaque langue, avec Kokoro (modèle libre, sur cette machine).

  python tools/promo/voix.py DOSSIER_DE_SORTIE [langues]

Écrit DOSSIER/<langue>/<scène>.wav et DOSSIER/<langue>/durees.json (secondes par scène).
"""
import json
import os
import sys

import numpy as np
import soundfile as sf
from kokoro import KPipeline

here = os.path.dirname(os.path.abspath(__file__))
texts = json.load(open(os.path.join(here, "textes.json"), encoding="utf8"))
out = sys.argv[1]
wanted = sys.argv[2].split(",") if len(sys.argv) > 2 else list(texts)
RATE = 24000

for lang in wanted:
    conf = texts[lang]
    pipes = {}

    def speak(code, text):
        # Une langue par moteur de prononciation ; la voix, elle, reste la même (le nom de l'app se dit à l'anglaise).
        if code not in pipes:
            pipes[code] = KPipeline(lang_code=code, repo_id="hexgrad/Kokoro-82M")
        parts = [np.asarray(audio) for _, _, audio in pipes[code](text, voice=conf["voice"], speed=1.0)]
        audio = np.concatenate(parts) if parts else np.zeros(1, dtype=np.float32)
        loud = np.nonzero(np.abs(audio) > 0.01)[0]           # silences de début et de fin retirés
        return audio[max(0, loud[0] - 400):min(len(audio), loud[-1] + 2400)] if len(loud) else audio

    os.makedirs(os.path.join(out, lang), exist_ok=True)
    lengths = {}
    for scene, line in conf["lines"].items():
        say = line["say"] if isinstance(line["say"], list) else [[conf["code"], line["say"]]]
        audio = np.concatenate([np.concatenate([speak(code, text), np.zeros(1800, dtype=np.float32)]) for code, text in say])
        audio = audio / max(1e-6, np.abs(audio).max()) * 0.9
        sf.write(os.path.join(out, lang, scene + ".wav"), audio, RATE)
        lengths[scene] = round(len(audio) / RATE, 3)
        print(lang, scene, lengths[scene], "s")
    json.dump(lengths, open(os.path.join(out, lang, "durees.json"), "w"), indent=1)
