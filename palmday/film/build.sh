#!/bin/bash
# Refait le film de bout en bout : image (Canvas, image par image), son, contrôle.
#   CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts  PYTHON=python  film/build.sh [fr en ja]
# Sans argument, seul le film français est refait (out/palmday-film.mp4) ; « en » et « ja » donnent
# out/palmday-film-en.mp4 et out/palmday-film-ja.mp4, avec la même bande-son.
# Il faut : Python avec NumPy, SciPy, OpenCV et Playwright (même version que le Chromium installé), FFmpeg,
# et les polices Inter, Inter Display et Noto Sans JP installées sur la machine (licence OFL).
# Les captures de film/shots viennent du flux « Palmday - captures » (branche ci-palmday-shots), passées par
# film/prepare.py : écrans de l'app sur le simulateur de l'iPhone Duo, avec les données d'exemple.
set -euo pipefail
cd "$(dirname "$0")"
: "${CINETIC:?Indique le dossier scripts de Cinetic Studio dans CINETIC}"
PYTHON="${PYTHON:-python3}"
LANGS="${*:-fr}"
mkdir -p out
for LG in $LANGS; do
  if [ "$LG" = fr ]; then PAGE=index.html; NAME=palmday-film; else PAGE=index-$LG.html; NAME=palmday-film-$LG; fi
  rm -rf "out/picture-$LG.mp4" "out/$NAME.mp4"
  "$PYTHON" "$CINETIC/canvas_movie.py" "$PAGE" --movie "out/picture-$LG.mp4" --samples 3 --threads 3 | tail -1
  "$PYTHON" sound.py "$CINETIC" "out/picture-$LG.mp4" "out/$NAME.mp4"
  rm -f "out/picture-$LG.mp4"
done
# Contrôle, version légère et image d'attente : pour le film français, quand il vient d'être refait.
if [[ " $LANGS " == *" fr "* ]]; then
  rm -rf out/review out/palmday-film-720.mp4 out/poster.jpg
  "$PYTHON" "$CINETIC/review.py" out/palmday-film.mp4 --web --size 1920x1080 --fps 60 --seconds 24 --max-peak -1 --launch --edit edit.json --cues cues.json --out out/review > out/review.txt
  # Une version légère pour un site, et son image d'attente.
  ffmpeg -v error -y -i out/palmday-film.mp4 -vf "scale=1280:720:flags=lanczos,fps=30" -c:v libx264 -preset slow -crf 25 -pix_fmt yuv420p -c:a aac -b:a 128k -movflags +faststart out/palmday-film-720.mp4
  ffmpeg -v error -y -ss 22.8 -i out/palmday-film.mp4 -frames:v 1 -q:v 3 out/poster.jpg
fi
ls -la out/*.mp4 out/poster.jpg
