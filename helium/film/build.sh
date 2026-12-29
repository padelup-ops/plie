#!/bin/bash
# Le film d'Hélium, du code de l'app au fichier vidéo : film/build.sh [sortie.mp4]
#   CINETIC : dossier scripts de Cinetic Studio · PY : python avec numpy, scipy, pillow, opencv, playwright
#   SCENE=1 rejoue la scène de l'app (il faut SWIFTC) · PIC=1 garde les images déjà rendues et ne refait que le son
set -euo pipefail
cd "$(dirname "$0")"
CINETIC="${CINETIC:?dossier scripts de Cinetic Studio}"; PY="${PY:-python3}"; OUT="${1:-out/helium-en-x-reddit.mp4}"
W=$(mktemp -d); mkdir -p out
if [ -n "${SCENE:-}" ]; then node prepare.mjs; bash sim/run.sh ../data/dots.json; fi
if [ -z "${PIC:-}" ]; then
  pids=()
  for r in "0 600" "600 920" "920 1530"; do
    set -- $r
    "$PY" "$CINETIC/canvas_movie.py" index.html --movie "$W/$(printf %04d "$1").mp4" --range "$1" "$2" --samples 1 --threads 1 & pids+=($!)
  done
  for p in "${pids[@]}"; do wait "$p"; done
  for f in "$W"/*.mp4; do echo "file '$f'"; done > "$W/list.txt"
  ffmpeg -v error -y -f concat -safe 0 -i "$W/list.txt" -c copy out/picture.mp4
fi
rm -f "$OUT"                                             # Cinetic Studio refuse d'écraser un film
"$PY" sound.py "$CINETIC" out/picture.mp4 "$OUT"
