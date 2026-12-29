#!/bin/bash
# Le film en portrait 4:5 (1080 × 1350, 30 images par seconde) pour les fils X et Reddit, en français et en anglais.
#   CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts  PYTHON=python  film/social.sh
# Même montage et même son que out/carrure-film.mp4, à faire avant avec film/build.sh.
set -euo pipefail
cd "$(dirname "$0")"
: "${CINETIC:?Indique le dossier scripts de Cinetic Studio dans CINETIC}"
PYTHON="${PYTHON:-python3}"
[ -f shots-en/meta.json ] || LOCALE=en-US CLOCK=2026-12-26T10:00 OUT=film/shots-en node capture.mjs
one() {  # page, nom du fichier
  rm -f "out/$2-image.mp4" "out/$2.mp4"
  # Deux moitiés en même temps. À 30 images par seconde, il faut huit prises par image pour un flou de mouvement continu.
  rm -f "out/$2-a.mp4" "out/$2-b.mp4"
  "$PYTHON" "$CINETIC/canvas_movie.py" "$1" --movie "out/$2-a.mp4" --range 0 600 --samples 8 --threads 1 > "out/$2-a.log" 2>&1 & local a=$!
  "$PYTHON" "$CINETIC/canvas_movie.py" "$1" --movie "out/$2-b.mp4" --range 600 1200 --samples 8 --threads 1 > "out/$2-b.log" 2>&1 & local b=$!
  wait $a; wait $b
  printf "file '%s'\n" "$2-a.mp4" "$2-b.mp4" > "out/$2.txt"
  ffmpeg -v error -y -f concat -i "out/$2.txt" -c copy "out/$2-image.mp4"
  rm -f "out/$2-a.mp4" "out/$2-b.mp4" "out/$2.txt"
  ffmpeg -v error -y -i "out/$2-image.mp4" -i out/carrure-film.mp4 -map 0:v -map 1:a -c copy -movflags +faststart "out/$2.mp4"
  rm -f "out/$2-image.mp4"
  "$PYTHON" "$CINETIC/review.py" "out/$2.mp4" --web --size 1080x1350 --fps 30 --seconds 40 --max-peak -1 --out "out/review-$2" > "out/review-$2.txt"
}
one portrait.html carrure-portrait-fr & fr=$!
one portrait-en.html carrure-portrait-en & en=$!
wait $fr; wait $en
ls -la out/carrure-portrait-*.mp4
