#!/bin/bash
# Le tour complet de l'appli (Gestes/ParcoursTests.swift) sur les simulateurs déjà créés par le flux « Rosace - captures ».
# Se lance depuis la racine du dépôt. TOUR : l'écran à parcourir (chaque machine du flux en prend un) ; sinon ceux de ci.txt.
# `parcours.sh publier <dossier>` range un dossier de résultats sur la branche ci-rosace-tour. Résultats dans shots/ : tour-<écran>.txt (réussites et échecs), tour-<écran>-journal.txt,
# et les images tour-*.jpg. Sort en erreur si un essai a échoué.
set -u
conf() { grep "^$1=" rosace/ci.txt 2>/dev/null | head -1 | cut -d= -f2-; }
POSES=${TOUR:-$(conf parcours)}
[ "$POSES" = aucun ] && POSES=""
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
      # L'essai n'attend plus cette image : elle montrerait la suite, pas ce qu'il voulait.
      if [ -f "$W" ]; then rm -f "$W"; else rm -f "$N"; fi
    done
    sleep 0.2
  done
}

# Range un dossier de résultats sur la branche ci-rosace-tour, dans un dossier au nom de l'écran. Plusieurs machines y écrivent
# à la fois : chacune ne remplace que le sien, et recommence si une autre est passée entre-temps. La branche n'a qu'un commit.
publish() {
  local FROM=$1 NAME=${TOUR:-tout} URL="https://x-access-token:${GH_PUSH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" BR=ci-rosace-tour
  local BOX="$RUNNER_TEMP/tour-envoi" OLD TREE NEW TRY
  for TRY in 1 2 3 4 5 6; do
    rm -rf "$BOX"
    if git clone -q --depth 1 --branch "$BR" "$URL" "$BOX" 2>/dev/null; then OLD=$(git -C "$BOX" rev-parse HEAD)
    else OLD=""; git init -q "$BOX"; fi
    git -C "$BOX" config user.name github-actions
    git -C "$BOX" config user.email github-actions@users.noreply.github.com
    rm -rf "${BOX:?}/$NAME"; mkdir -p "$BOX/$NAME"
    cp -R "$FROM"/. "$BOX/$NAME"/
    git -C "$BOX" add -A
    TREE=$(git -C "$BOX" write-tree)
    NEW=$(git -C "$BOX" commit-tree "$TREE" -m "Tour de Rosace")
    git -C "$BOX" push -q --force-with-lease="refs/heads/$BR:$OLD" "$URL" "$NEW:refs/heads/$BR" 2>/dev/null && return 0
    sleep $((RANDOM % 6 + 2))
  done
  return 1
}

# Pendant le tour : publie toutes les deux minutes ce qui est déjà fait, pour suivre de loin.
follow() {
  local POSE=$1 BOX="$RUNNER_TEMP/direct" F J
  rm -rf "$BOX"; mkdir -p "$BOX"
  while sleep 120; do
    { date -u; uptime; } > "$BOX/direct.txt"
    cp shots/tour-* shots/essai-calendrier-*.txt "$BOX"/ 2>/dev/null
    grep -E "^ +t =|^Test Case|^NOTE|error:" "$RUNNER_TEMP/tour-$POSE.log" 2>/dev/null | cut -c1-400 | tail -n 3000 > "$BOX/direct-$POSE.txt"
    for F in "$OUT"/*.png; do
      J="$BOX/$(basename "${F%.png}").jpg"
      [ -f "$F" ] && [ ! "$J" -nt "$F" ] && sips -s format jpeg -s formatOptions 60 -Z 1100 "$F" --out "$J" > /dev/null 2>&1
    done
    publish "$BOX" > /dev/null 2>&1 || true
  done
}

# Quand une question posée à l'appli reste sans réponse, relève ce que fait l'appli à cet instant (au plus quatre fois).
watch_stuck() {
  local POSE=$1 LOG="$RUNNER_TEMP/tour-$1.log" SEEN=0 NOW PID N=0
  while sleep 4; do
    NOW=$(grep -c "(retry [0-9]" "$LOG" 2>/dev/null); NOW=${NOW:-0}
    if [ "$NOW" -gt "$SEEN" ] && [ "$N" -lt 4 ]; then
      N=$((N+1))
      for PID in $(pgrep -f "Rosace.app/Rosace( |$)"); do
        { date -u; uptime; tail -n 3 "$LOG" | cut -c1-200; ps -o pid,%cpu,time,state -p "$PID"; } > "shots/tour-$POSE-fige-$N.txt" 2>&1
        sample "$PID" 3 -file "$RUNNER_TEMP/fige.txt" > /dev/null 2>&1
        head -c 90000 "$RUNNER_TEMP/fige.txt" >> "shots/tour-$POSE-fige-$N.txt" 2>/dev/null
      done
    fi
    SEEN=$NOW
  done
}
# Appelé par l'étape « Publier » : si le tour a été coupé (temps dépassé), on garde quand même ce qu'il a eu le temps de faire.
if [ "${1:-}" = publier ]; then publish "$2"; exit $?; fi
if [ "${1:-}" = recueillir ]; then
  mkdir -p shots
  for POSE in $POSES; do [ -s "shots/tour-$POSE.txt" ] || gather "$POSE"; done
  exit 0
fi
if [ -z "$POSES" ]; then echo "Pas de tour demandé dans ci.txt"; exit 0; fi
# `essais-<écran>` ne vaut que pour cet écran ; sinon `essais`, pour tous.
ONLY=$(conf "essais-$POSES")
[ -n "$ONLY" ] || ONLY=$(conf essais)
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
  # Le simulateur qui vient de démarrer déborde le Mac pendant plusieurs minutes, et l'outil d'Apple s'y bloque : on attend
  # que ça se calme, sept minutes au plus.
  for _ in $(seq 1 28); do
    CHARGE=$(sysctl -n vm.loadavg | awk '{print int($2)}')
    [ "${CHARGE:-0}" -lt 60 ] && break
    sleep 15
  done
  rm -rf "$OUT"; mkdir -p "$OUT"
  echo "=== $POSE $(date -u +%H:%M:%S) (charge $CHARGE)"
  photograph "$ID" "$D" "$O" & PHOTO=$!
  watch_stuck "$POSE" & STUCK=$!
  FOLLOW=""
  if [ -n "${GH_PUSH_TOKEN:-}" ]; then follow "$POSE" & FOLLOW=$!; fi
  # Un essai raté est refait une fois : sur un Mac surchargé, l'outil d'Apple qui lit l'écran se bloque parfois alors que l'appli
  # attend (relevé dans tour-*-fige-*.txt). Un vrai défaut échoue deux fois ; les deux résultats restent dans le compte rendu.
  xcodebuild test-without-building -xctestrun "$RUN" -destination "id=$ID" -parallel-testing-enabled NO \
    -retry-tests-on-failure -test-iterations 2 \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 900 -maximum-test-execution-time-allowance 900 \
    "${TESTS[@]}" > "$RUNNER_TEMP/tour-$POSE.log" 2>&1 || true
  [ -n "$FOLLOW" ] && kill "$FOLLOW" 2>/dev/null
  kill "$PHOTO" "$STUCK" 2>/dev/null
  gather "$POSE"
  # Si l'appli a planté pendant le tour, le rapport dit où.
  REPORT=$(find "$HOME/Library/Logs/DiagnosticReports" -name "Rosace-*.ips" -newer "$RUNNER_TEMP/tour-build.log" 2>/dev/null | head -1)
  [ -n "$REPORT" ] && head -c 40000 "$REPORT" > "shots/tour-$POSE-plantage.txt"
  cat "shots/tour-$POSE.txt"
  grep -q "TEST EXECUTE SUCCEEDED" "$RUNNER_TEMP/tour-$POSE.log" || FAILED=1
  xcrun simctl shutdown "$ID" 2>/dev/null || true
done
exit $FAILED
