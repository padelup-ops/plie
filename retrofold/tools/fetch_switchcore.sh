#!/bin/bash
# Le moteur Switch sans JIT (voir retrofold/switch-core/README.md), compilé par le travail « switch-core » de
# « RetroFold - cœurs de la Game Pak » et rangé dans la branche ci-retrofold-switchcore : ses frameworks (le moteur,
# MoltenVK, FFmpeg) dans retrofold/Cores, pour l'iPhone ou, avec « sim », pour le simulateur.
set -euo pipefail
SLICE=${1:-device}
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
TMP=$(mktemp -d)
git -C "$ROOT" fetch -q --depth 1 origin ci-retrofold-switchcore
git -C "$ROOT" archive FETCH_HEAD | tar -x -C "$TMP"
mkdir -p "$ROOT/retrofold/Cores"
for name in RFSwitchCore MoltenVK libavutil libavcodec libswresample; do
  xc="$TMP/$name.xcframework"
  if [ "$SLICE" = sim ]; then dir=$(ls -d "$xc"/*simulator* | head -1); else dir="$xc/ios-arm64"; fi
  rm -rf "$ROOT/retrofold/Cores/$name.framework"
  cp -R "$dir/$name.framework" "$ROOT/retrofold/Cores/"
  [ -f "$xc/LICENSE" ] && cp "$xc/LICENSE" "$ROOT/retrofold/Cores/$name.framework/LICENSE" || true
done
cat "$TMP/BUILD" 2>/dev/null || true
ls "$ROOT/retrofold/Cores"
rm -rf "$TMP"
