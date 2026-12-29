#!/bin/bash
# Compile la scène de l'app (Stage.swift, sans SwiftUI) et la joue : sim/run.sh <dépôt des pilules.json> → data/scene.json
set -euo pipefail
cd "$(dirname "$0")"
SWIFTC="${SWIFTC:-swiftc}"
B=$(mktemp -d); A=../../Helium
# Seuls SwiftUI, l'observation et la file principale sont retirés ; tout le reste est le code de l'app.
sed -e '/^import SwiftUI/d;/^import Observation/s/.*/import Foundation/;/^@Observable/d;s/@ObservationIgnored //;s/DispatchQueue\.main\.async/Soon.run/' \
    -e 's/let W = size.width, H = size.height/let W = Double(size.width), H = Double(size.height)/;s/check = CGPoint(x: pouch.minX + 41/check = CGPoint(x: Double(pouch.minX) + 41/;s/side = CGPoint(x: pouch.maxX - 41/side = CGPoint(x: Double(pouch.maxX) - 41/' $A/Stage.swift > "$B/Stage.swift"
"$SWIFTC" -O -swift-version 5 -o "$B/film" $A/{Model,Dates,Planner,Nutrients,Store,Samples,Physics,Strings}.swift "$B/Stage.swift" shim.swift main.swift 2>&1 | grep -E "error" || true
[ -n "${KEEP:-}" ] && cp "$B/film" "$KEEP"
"$B/film" "$1" ../data/scene.json
