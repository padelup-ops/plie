#!/bin/bash
# Refait le film de bout en bout : image (Canvas, image par image), son, contrôle.
#   CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts  PYTHON=python  film/build.sh
# Il faut : Python avec NumPy, SciPy, OpenCV et Playwright (même version que le Chromium installé), FFmpeg,
# et la police Inter installée sur la machine (Inter et Inter Display, licence OFL).
# Les captures de film/shots viennent du flux « SaveGIF - captures » lancé avec store=1 : écrans de l'app sur
# le simulateur, avec les seuls GIFs de démonstration.
set -euo pipefail
cd "$(dirname "$0")"
: "${CINETIC:?Indique le dossier scripts de Cinetic Studio dans CINETIC}"
PYTHON="${PYTHON:-python3}"
mkdir -p out
rm -rf out/picture.mp4 out/savegif-film.mp4 out/savegif-film-720.mp4 out/poster.jpg out/review
"$PYTHON" "$CINETIC/canvas_movie.py" index.html --movie out/picture.mp4 --samples 3 --threads 3 | tail -1
"$PYTHON" sound.py "$CINETIC" out/picture.mp4 out/savegif-film.mp4
"$PYTHON" "$CINETIC/review.py" out/savegif-film.mp4 --web --size 1920x1080 --fps 60 --seconds 24.5 --max-peak -1 --launch --edit edit.json --cues cues.json --out out/review > out/review.txt
# Une version légère pour un site, et son image d'attente.
ffmpeg -v error -y -i out/savegif-film.mp4 -vf "scale=1280:720:flags=lanczos,fps=30" -c:v libx264 -preset slow -crf 25 -pix_fmt yuv420p -c:a aac -b:a 128k -movflags +faststart out/savegif-film-720.mp4
ffmpeg -v error -y -ss 23.5 -i out/savegif-film.mp4 -frames:v 1 -q:v 3 out/poster.jpg
ls -la out/*.mp4 out/poster.jpg
