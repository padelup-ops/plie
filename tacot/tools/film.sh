#!/bin/bash
# Fabrique le film de présentation dans le dossier donné : film.mp4. SWIFTC peut désigner un autre compilateur.
set -e
cd "$(dirname "$0")/.."; T=$PWD; O=$(mkdir -p "$1" && cd "$1" && pwd); mkdir -p "$O/src" "$O/decor" "$O/an"
cp film/{film.html,rendu.cjs,son.py,*.png,*.woff2} store/police/barlow-condensed-latin-800-normal.woff2 "$O/"; cp Tacot/Assets.xcassets/AppIcon.appiconset/icon.png "$O/"; cp film/decor.swift "$O/src/main.swift"
ffmpeg -v error -y -i film/analyse.mp4 -q:v 2 "$O/an/%04d.jpg"
"${SWIFTC:-swiftc}" -o "$O/decor-gen" Tacot/{Lang,Land,Words,Scan,Model,Catalog,Reader,Documents,Reliability,Rules,Law,LegalTexts,Proofs,Compare,Company,Samples,Payment,Follow,Archive,Dossier,Brush,Road}.swift "$O/src/main.swift"
cd "$O"; for r in "720 1060" "1060 1400" "1400 1740" "1740 2100"; do ./decor-gen decor $r & done; wait
python3 son.py; node rendu.cjs images 0 2100 1 4
ffmpeg -v error -y -framerate 60 -i images/%05d.jpg -i son.wav -c:v libx264 -preset medium -crf 19 -pix_fmt yuv420p -colorspace bt709 -color_primaries bt709 -color_trc bt709 -vf "scale=out_color_matrix=bt709:out_range=tv" -c:a aac -b:a 256k -movflags +faststart -shortest film.mp4
