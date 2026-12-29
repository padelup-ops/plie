#!/bin/bash
# Refait le film de bout en bout : captures de l'app, image (Canvas, image par image), son, contrôle.
#   CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts  PYTHON=python  film/build.sh
# Il faut : Node avec Playwright, Python avec NumPy, SciPy, OpenCV et Playwright, FFmpeg.
set -euo pipefail
cd "$(dirname "$0")"
: "${CINETIC:?Indique le dossier scripts de Cinetic Studio dans CINETIC}"
PYTHON="${PYTHON:-python3}"
mkdir -p assets out
cp ../public/fonts/big-shoulders-display-latin-wght-normal.woff2 ../public/fonts/OFL.txt ../public/js/move-file.js assets/
mkdir -p assets/anim && cp ../public/anim/*.bin assets/anim/
"$PYTHON" -c "import json, pathlib; json.dump(sorted(p.stem for p in pathlib.Path('../public/anim').glob('*.bin')), open('assets/anim/index.json', 'w'))"
# Un samedi : les 32 séances de l'historique sont faites.
[ "${SKIP_CAPTURE:-}" = 1 ] || CLOCK=2026-12-26T10:00 node capture.mjs
rm -f out/picture.mp4 out/carrure-film.mp4 out/carrure-film-720.mp4 out/poster.jpg
# Trois tiers en même temps, puis bout à bout. Un dossier neuf à chaque passage : l'outil n'écrit jamais sur un fichier existant.
run=$(mktemp -d out/run-XXXXXX)
parts=()
for i in 0 1 2; do
  "$PYTHON" "$CINETIC/canvas_movie.py" index.html --movie "$run/picture-$i.mp4" --range $((i * 800)) $((i * 800 + 800)) --samples 3 --threads 1 > "$run/picture-$i.log" 2>&1 & parts+=($!)
done
for p in "${parts[@]}"; do wait "$p"; done
printf "file 'picture-%s.mp4'\n" 0 1 2 > "$run/picture.txt"
ffmpeg -v error -y -f concat -i "$run/picture.txt" -c copy out/picture.mp4
"$PYTHON" sound.py "$CINETIC" out/picture.mp4 out/carrure-film.mp4
"$PYTHON" "$CINETIC/review.py" out/carrure-film.mp4 --web --size 1920x1080 --fps 60 --seconds 40 --max-peak -1 --launch --edit edit.json --cues cues.json --out out/review > out/review.txt
# Une version légère pour le site, et son image d'attente.
ffmpeg -v error -y -i out/carrure-film.mp4 -vf "scale=1280:720:flags=lanczos,fps=30" -c:v libx264 -preset slow -crf 25 -pix_fmt yuv420p -c:a aac -b:a 128k -movflags +faststart out/carrure-film-720.mp4
ffmpeg -v error -y -ss 39 -i out/carrure-film.mp4 -frames:v 1 -q:v 3 out/poster.jpg
# Le site a sa propre copie.
cp out/carrure-film-720.mp4 ../site/media/carrure-film.mp4
cp out/poster.jpg ../site/media/poster.jpg
ls -la out/*.mp4 out/poster.jpg
