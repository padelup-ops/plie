#!/bin/bash
# Refait le film de bout en bout : image (Canvas, image par image), son, contrôle.
#   CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts  PYTHON=python  film/build.sh [fr|en]
# Il faut : Python avec NumPy, SciPy, OpenCV et Playwright (même version que le Chromium installé) et FFmpeg.
# Les polices (Fredoka, Nunito, licence OFL) sont dans film/fonts : rien à installer sur la machine.
# Les captures de film/shots viennent du flux « AyahDuo - captures » : écrans de l'appli sur le simulateur,
# avec la famille d'exemple.
set -euo pipefail
cd "$(dirname "$0")"
: "${CINETIC:?Indique le dossier scripts de Cinetic Studio dans CINETIC}"
PYTHON="${PYTHON:-python3}"
LANGUE="${1:-fr}"
NOM="ayahduo-film-$LANGUE"
mkdir -p out
rm -rf "out/picture-$LANGUE.mp4" "out/$NOM.mp4" "out/$NOM-720.mp4" "out/poster-$LANGUE.jpg" "out/review-$LANGUE"
# canvas_movie.py ouvre un fichier : la langue passe par une copie de la page.
sed "s#<html lang=\"fr\">#<html lang=\"$LANGUE\">#" index.html > "page-$LANGUE.html"
trap 'rm -f "page-$LANGUE.html"' EXIT
"$PYTHON" "$CINETIC/canvas_movie.py" "page-$LANGUE.html" --movie "out/picture-$LANGUE.mp4" --samples 3 --threads 3 | tail -1
"$PYTHON" sound.py "$CINETIC" "out/picture-$LANGUE.mp4" "out/$NOM.mp4"
"$PYTHON" "$CINETIC/review.py" "out/$NOM.mp4" --web --size 1920x1080 --fps 60 --seconds 28.5 --max-peak -1 --launch --edit edit.json --cues cues.json --out "out/review-$LANGUE" > "out/review-$LANGUE.txt" 2>&1 || echo "Contrôle : voir out/review-$LANGUE.txt"
# Une version légère pour un site, et son image d'attente.
ffmpeg -v error -y -i "out/$NOM.mp4" -vf "scale=1280:720:flags=lanczos,fps=30" -c:v libx264 -preset slow -crf 25 -pix_fmt yuv420p -c:a aac -b:a 128k -movflags +faststart "out/$NOM-720.mp4"
ffmpeg -v error -y -ss 27.5 -i "out/$NOM.mp4" -frames:v 1 -q:v 3 "out/poster-$LANGUE.jpg"
ls -la out/*.mp4 out/poster-*.jpg
