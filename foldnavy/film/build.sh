#!/bin/bash
# Le film de FoldNavy, de la page du jeu au fichier vidéo : film/build.sh [sortie.mp4]
#   CINETIC : dossier scripts de Cinetic Studio · PY : python avec numpy, scipy, pillow, opencv, playwright
#   CUES=1 rejoue la partie pour relever ce qui sonne (si le jeu ou film.js a changé) · PIC=1 garde les images et ne refait que le son
set -euo pipefail
cd "$(dirname "$0")"
CINETIC="${CINETIC:?dossier scripts de Cinetic Studio}"; PY="${PY:-python3}"; OUT="${1:-out/foldnavy-en-x-reddit.mp4}"
W=$(mktemp -d); mkdir -p out data
[ -s ../Web/models/duo.glb ] || python3 ../tools/model.py        # le modèle 3D de l'iPhone Duo, pris dans sa branche
"$PY" page.py "$W/page"
if [ -n "${CUES:-}" ] || [ ! -s data/cues.json ]; then "$PY" cues.py "$W/page/index.html" data/cues.json; fi
if [ -z "${PIC:-}" ]; then
  pids=()
  for r in "0 550" "550 1100" "1100 1650"; do             # trois morceaux à la fois ; chacun rejoue la partie jusqu'à son début
    set -- $r
    "$PY" "$CINETIC/canvas_movie.py" "$W/page/index.html" --movie "$W/$(printf %04d "$1").mp4" --range "$1" "$2" --samples 1 --threads 1 & pids+=($!)
  done
  for p in "${pids[@]}"; do wait "$p"; done
  for f in "$W"/*.mp4; do echo "file '$f'"; done > "$W/list.txt"
  ffmpeg -v error -y -f concat -safe 0 -i "$W/list.txt" -c copy out/picture.mp4
fi
"$PY" sound.py "$CINETIC" out/picture.mp4 "$W/film.mp4"
# allégé pour X et Reddit : trois fois moins lourd, sans différence à l'œil
ffmpeg -v error -y -i "$W/film.mp4" -c:v libx264 -crf 21 -preset slow -pix_fmt yuv420p -profile:v high -c:a copy -movflags +faststart "$OUT"
