#!/bin/bash
# Voix off de la vidéo explicative, sur un Mac : chaque phrase de script.json lue par une voix d'Apple (say), en WAV
# 44,1 kHz, avec sa durée. Sortie : DOSSIER/<langue>/<id>.wav et DOSSIER/durees.json. Usage : voix.sh DOSSIER
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:?dossier de sortie}
mkdir -p "$OUT"
say -v '?' | grep -E "fr_|en_US|en_GB" | tee "$OUT/voix-disponibles.txt"
pick() { # $1 langue (fr_FR, en_US), puis les voix préférées dans l'ordre
  local lang=$1; shift
  for v in "$@"; do grep -q "^$v " "$OUT/voix-disponibles.txt" && { echo "$v"; return; }; done
  grep " $lang" "$OUT/voix-disponibles.txt" | head -1 | awk '{print $1}'
}
FR=${VOIX_FR:-$(pick fr_FR Thomas Amélie Audrey)}
EN=${VOIX_EN:-$(pick en_US Samantha Alex Daniel)}
echo "voix : fr $FR, en $EN"
python3 - "$HERE/script.json" "$OUT" "$FR" "$EN" <<'PY'
import json, subprocess, sys, wave, os
script, out, fr, en = sys.argv[1:5]
data = json.load(open(script, encoding="utf-8"))
durees = {"voix": {"fr": fr, "en": en}}
for lang, voice in (("fr", fr), ("en", en)):
    os.makedirs(os.path.join(out, lang), exist_ok=True)
    durees[lang] = {}
    for seg in data[lang]:
        aiff = os.path.join(out, lang, seg["id"] + ".aiff")
        wav = os.path.join(out, lang, seg["id"] + ".wav")
        subprocess.run(["say", "-v", voice, "-r", "185", "-o", aiff, seg["texte"]], check=True)
        subprocess.run(["afconvert", "-f", "WAVE", "-d", "LEI16@44100", "-c", "1", aiff, wav], check=True)
        os.remove(aiff)
        with wave.open(wav) as w:
            durees[lang][seg["id"]] = round(w.getnframes() / w.getframerate(), 3)
        print(lang, seg["id"], durees[lang][seg["id"]], "s")
json.dump(durees, open(os.path.join(out, "durees.json"), "w"), indent=1)
PY
