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
# FILM_LANG=en rend le film en anglais : mêmes plans et même bande-son, phrases anglaises, captures de shots/en.
case "${FILM_LANG:-fr}" in
  fr) PAGE=index.html; NAME=savegif-film; EDIT=edit.json; REVIEW=out/review ;;
  en) PAGE=en.html; NAME=savegif-film-en; EDIT=edit.en.json; REVIEW=out/review-en
      sed 's/<html lang="fr">/<html lang="en">/' index.html > en.html ;;
  *) echo "FILM_LANG : fr ou en"; exit 1 ;;
esac
mkdir -p out
rm -rf out/picture.mp4 "out/$NAME.mp4" "out/$NAME-720.mp4" "out/$NAME-poster.jpg" "$REVIEW"
"$PYTHON" "$CINETIC/canvas_movie.py" "$PAGE" --movie out/picture.mp4 --samples 3 --threads 3 | tail -1
"$PYTHON" sound.py "$CINETIC" out/picture.mp4 "out/$NAME.mp4"
"$PYTHON" "$CINETIC/review.py" "out/$NAME.mp4" --web --size 1920x1080 --fps 60 --seconds 24.5 --max-peak -1 --launch --edit "$EDIT" --cues cues.json --out "$REVIEW" > "$REVIEW.txt"
# Une version légère pour un site, et son image d'attente.
ffmpeg -v error -y -i "out/$NAME.mp4" -vf "scale=1280:720:flags=lanczos,fps=30" -c:v libx264 -preset slow -crf 25 -pix_fmt yuv420p -c:a aac -b:a 128k -movflags +faststart "out/$NAME-720.mp4"
ffmpeg -v error -y -ss 23.5 -i "out/$NAME.mp4" -frames:v 1 -q:v 3 "out/$NAME-poster.jpg"
ls -la out/*.mp4 "out/$NAME-poster.jpg"
