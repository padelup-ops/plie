#!/bin/bash
# La démonstration pour Reddit et X : out/rosace-reddit-en.mp4, 1080 × 1350, 40,2 s, en anglais.
#   CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts  PYTHON=python  film/reddit.sh <dossier des prises>
# Le dossier des prises est « aucun » de la branche ci-rosace-tour, avec films=demo-film dans rosace/ci.txt : les deux films
# de l'app et l'heure de ses gestes. Le téléphone est le modèle 3D acheté, dans la version allégée du site (site/demo/).
# Sans carte graphique, compter une vingtaine de minutes : l'image est faite en morceaux, en parallèle.
set -euo pipefail
cd "$(dirname "$0")"
: "${CINETIC:?Indique le dossier scripts de Cinetic Studio dans CINETIC}"
PYTHON="${PYTHON:-python3}"
FRAMES=2412 PARTS=6 AT_ONCE=3
mkdir -p out
"$PYTHON" reddit_prepare.py "$1"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
export CINETIC PYTHON WORK FRAMES PARTS
seq 0 $((PARTS - 1)) | xargs -P "$AT_ONCE" -I{} bash -c '
  "$PYTHON" "$CINETIC/canvas_movie.py" reddit.html --movie "$WORK/{}.mp4" --samples 3 --threads 1 \
    --range $(({} * FRAMES / PARTS)) $((({} + 1) * FRAMES / PARTS)) > "$WORK/{}.txt" 2>&1 || { cat "$WORK/{}.txt"; exit 255; }'
for i in $(seq 0 $((PARTS - 1))); do echo "file '$WORK/$i.mp4'"; done > "$WORK/list.txt"
ffmpeg -v error -f concat -safe 0 -i "$WORK/list.txt" -c copy "$WORK/picture.mp4"
rm -f out/rosace-reddit-en.mp4
"$PYTHON" reddit_sound.py "$CINETIC" "$WORK/picture.mp4" out/rosace-reddit-en.mp4
ls -la out/rosace-reddit-en.mp4
