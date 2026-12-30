#!/bin/bash
# Le tour complet de l'appli (Gestes/ParcoursTests.swift) sur les simulateurs déjà créés par le flux « Rosace - captures ».
# Se lance depuis la racine du dépôt. Résultats dans shots/ : tour-<écran>.txt (réussites et échecs), tour-<écran>-journal.txt,
# et les images tour-*.jpg. Sort en erreur si un essai a échoué.
set -u
conf() { grep "^$1=" rosace/ci.txt 2>/dev/null | head -1 | cut -d= -f2-; }
POSES=$(conf parcours)
OUT=/tmp/rosace-gestes

# Range ce qu'un tour a produit dans shots/ : le compte rendu, le journal et les images.
gather() {
  local POSE=$1 LOG="$RUNNER_TEMP/tour-$1.log"
  [ -f "$LOG" ] || return 0
  grep -E "error:|Test Case .*(passed|failed)|TEST EXECUTE (SUCCEEDED|FAILED)" "$LOG" | sed "s#$PWD/##" | cut -c1-600 > "shots/tour-$POSE.txt" || true
  grep -E "^ +t =|^Test Case|^NOTE|error:" "$LOG" | cut -c1-600 | head -6000 > "shots/tour-$POSE-journal.txt" || true
  tail -n 30 "$LOG" | cut -c1-400 > "shots/tour-$POSE-fin.txt"
  for F in "$OUT"/*.png; do
    [ -f "$F" ] && sips -s format jpeg -s formatOptions 72 -Z 1500 "$F" --out "shots/$(basename "${F%.png}").jpg" > /dev/null 2>&1
  done
}

# Prend les images que les essais demandent (un fichier .want par image). Le Duo a deux écrans : on photographie celui qui est allumé.
photograph() {
  local ID=$1 D=$2 O=$3 W N
  while :; do
    for W in "$OUT"/*.want; do
      [ -f "$W" ] || continue
      N="$OUT/$(basename "$W" .want).png"
      if [ -z "$D" ]; then xcrun simctl io "$ID" screenshot "$N" > /dev/null 2>&1
      else
        xcrun simctl io "$ID" screenshot --display="$D" --mask=black "$N" > /dev/null 2>&1
        if [ ! -f "$N" ] || [ "$(wc -c < "$N")" -lt 30000 ]; then xcrun simctl io "$ID" screenshot --display="$O" --mask=black "$N" > /dev/null 2>&1; fi
      fi
      rm -f "$W"
    done
    sleep 0.2
  done
}

# Pendant le tour : publie toutes les deux minutes ce qui est déjà fait (branche ci-rosace-shots), pour suivre de loin.
follow() {
  local POSE=$1 BOX="$RUNNER_TEMP/direct"
  while sleep 120; do
    rm -rf "$BOX"; mkdir -p "$BOX"
    date -u > "$BOX/direct.txt"
    cp shots/tour-* "$BOX"/ 2>/dev/null     # les écrans déjà terminés
    grep -E "^ +t =|^Test Case|^NOTE|error:" "$RUNNER_TEMP/tour-$POSE.log" 2>/dev/null | cut -c1-400 | tail -n 3000 > "$BOX/direct-$POSE.txt"
    for F in "$OUT"/*.png; do
      [ -f "$F" ] && sips -s format jpeg -s formatOptions 60 -Z 1100 "$F" --out "$BOX/$(basename "${F%.png}").jpg" > /dev/null 2>&1
    done
    (cd "$BOX" && git init -q -b ci-rosace-shots && git config user.name github-actions \
      && git config user.email github-actions@users.noreply.github.com && git add -A && git commit -qm "Tour en cours" \
      && git push -q -f "https://x-access-token:${GH_PUSH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" ci-rosace-shots) > /dev/null 2>&1 || true
  done
}
# Appelé par l'étape « Publier » : si le tour a été coupé (temps dépassé), on garde quand même ce qu'il a eu le temps de faire.
if [ "${1:-}" = recueillir ]; then
  mkdir -p shots
  for POSE in $POSES; do [ -s "shots/tour-$POSE.txt" ] || gather "$POSE"; done
  exit 0
fi
if [ -z "$POSES" ]; then echo "Pas de tour demandé dans ci.txt"; exit 0; fi
ONLY=$(conf essais)
mkdir -p shots

(cd rosace && xcodegen generate --spec gestes.yml > /dev/null) || exit 1
xcodebuild build-for-testing -project rosace/Rosace.xcodeproj -scheme Gestes -configuration Debug -derivedDataPath build \
  -destination "generic/platform=iOS Simulator" CODE_SIGNING_ALLOWED=NO > "$RUNNER_TEMP/tour-build.log" 2>&1
if ! grep -q "TEST BUILD SUCCEEDED" "$RUNNER_TEMP/tour-build.log"; then
  grep -E "error:" "$RUNNER_TEMP/tour-build.log" | sed "s#$PWD/##" | sort -u | cut -c1-400 | tee shots/tour-compilation.txt
  exit 1
fi
RUN=$(ls -t build/Build/Products/*.xctestrun | head -1)

TESTS=()
if [ -n "$ONLY" ]; then for T in $ONLY; do TESTS+=("-only-testing:RosaceGestes/ParcoursTests/$T"); done
else TESTS+=("-only-testing:RosaceGestes/ParcoursTests"); fi

FAILED=0
for POSE in $POSES; do
  case "$POSE" in duo-*) KIND=duo ;; *) KIND=$POSE ;; esac
  if [ ! -s "$RUNNER_TEMP/$KIND.id" ]; then echo "$POSE : pas de simulateur (devices dans ci.txt)" | tee "shots/tour-$POSE.txt"; FAILED=1; continue; fi
  ID=$(cat "$RUNNER_TEMP/$KIND.id")
  xcrun simctl boot "$ID" 2>/dev/null || true
  xcrun simctl bootstatus "$ID" -b > /dev/null || true
  D=""; O=""
  if [ "$KIND" = duo ]; then
    WANT=open; D=primary-1; O=primary
    [ "$POSE" = duo-ferme ] && { WANT=close; D=primary; O=primary-1; }
    DUO_HINGE_DEVICE=$ID "$RUNNER_TEMP/hinge/scripts/duo-hinge" "$WANT" 2>&1 | tail -3
    sleep 5
  fi
  rm -rf "$OUT"; mkdir -p "$OUT"
  echo "=== $POSE $(date -u +%H:%M:%S)"
  photograph "$ID" "$D" "$O" & PHOTO=$!
  FOLLOW=""
  if [ -n "${GH_PUSH_TOKEN:-}" ]; then follow "$POSE" & FOLLOW=$!; fi
  xcodebuild test-without-building -xctestrun "$RUN" -destination "id=$ID" -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 480 -maximum-test-execution-time-allowance 600 \
    "${TESTS[@]}" > "$RUNNER_TEMP/tour-$POSE.log" 2>&1 || true
  [ -n "$FOLLOW" ] && kill "$FOLLOW" 2>/dev/null
  kill "$PHOTO" 2>/dev/null
  gather "$POSE"
  # Si l'appli a planté pendant le tour, le rapport dit où.
  REPORT=$(find "$HOME/Library/Logs/DiagnosticReports" -name "Rosace-*.ips" -newer "$RUNNER_TEMP/tour-build.log" 2>/dev/null | head -1)
  [ -n "$REPORT" ] && head -c 40000 "$REPORT" > "shots/tour-$POSE-plantage.txt"
  cat "shots/tour-$POSE.txt"
  grep -q "TEST EXECUTE SUCCEEDED" "$RUNNER_TEMP/tour-$POSE.log" || FAILED=1
  xcrun simctl shutdown "$ID" 2>/dev/null || true
done
exit $FAILED
