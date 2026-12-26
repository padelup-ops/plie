#!/bin/sh
# FIREPLACE, le film : rend l'image par tranches de cinq secondes, trois à la fois, puis les met bout à bout.
#
#   sh render.sh <plans> <dossier de travail> [tranches à refaire, par exemple "0 5"]
#
# Sans troisième argument, toutes les tranches sont rendues. Le résultat est <dossier de travail>/picture.mp4.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
PLATES=$1
WORK=$2
PARTS=${3:-"0 5 10 15 20 25 30"}
PY=${PYTHON:-python3}
mkdir -p "$WORK/parts"
running=0
for a in $PARTS; do
  b=$((a + 5))
  "$PY" "$HERE/film.py" picture "$PLATES" "$WORK/parts/$(printf %02d "$a").mp4" --from "$a" --to "$b" > "$WORK/parts/$a.log" 2>&1 &
  running=$((running + 1))
  if [ "$running" -ge 3 ]; then wait; running=0; fi
done
wait
: > "$WORK/parts/list.txt"
for a in 0 5 10 15 20 25 30; do echo "file '$(printf %02d "$a").mp4'" >> "$WORK/parts/list.txt"; done
rm -f "$WORK/picture.mp4"
ffmpeg -v error -f concat -safe 0 -i "$WORK/parts/list.txt" -c copy -movflags +faststart "$WORK/picture.mp4"
echo "image : $WORK/picture.mp4"
