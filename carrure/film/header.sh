#!/bin/bash
# L'en-tête de la fiche App Store : une image par langue (3840 × 1646), et la même affiche animée (12 s, en boucle).
#   CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts  PYTHON=python  film/header.sh [image|video]
# L'image va dans store/<langue>/header/ ; tools/captures.py la dépose. La vidéo reste dans film/out/.
set -euo pipefail
cd "$(dirname "$0")"
: "${CINETIC:?Indique le dossier scripts de Cinetic Studio dans CINETIC}"
PYTHON="${PYTHON:-python3}"; what="${1:-image}"
mkdir -p assets/anim out
cp ../public/fonts/big-shoulders-display-latin-wght-normal.woff2 ../public/js/move-file.js assets/
for m in $(grep -o "id: '[a-z_]*'" header.js | cut -d"'" -f2); do cp "../public/anim/$m.bin" assets/anim/; done
one() {  # page, langue
  if [ "$what" = image ]; then
    mkdir -p "../store/$2/header"; rm -f "out/header-$2.png"
    "$PYTHON" "$CINETIC/canvas_movie.py" "$1" --still "out/header-$2.png" --frame 0 > /dev/null
    # Apple refuse la transparence : on enregistre sans couche alpha.
    ffmpeg -v error -y -i "out/header-$2.png" -pix_fmt rgb24 -frames:v 1 "../store/$2/header/header.png"
  else
    rm -f "out/header-$2.mp4"
    "$PYTHON" "$CINETIC/canvas_movie.py" "$1" --movie "out/header-$2.mp4" --samples 1 --threads 2 | tail -1
  fi
}
one header.html fr & a=$!
one header-en.html en & b=$!
wait $a; wait $b
