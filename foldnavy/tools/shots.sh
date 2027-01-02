#!/bin/bash
# FoldNavy : les captures sur simulateur, une phase par appel. Lancé par .github/workflows/foldnavy-shots.yml, sur le
# Mac de la CI, depuis la racine du dépôt :
#
#   shots.sh watch              publie l'état toutes les deux minutes et demie, en arrière-plan (la « boîte noire »)
#   shots.sh start  <appareil>  crée le simulateur, le démarre, installe l'app          (duo, iphone ou ipad)
#   shots.sh folded             Duo : le téléphone posé à demi plié, une capture par position
#   shots.sh checks             Duo : la vérification de la pliure
#   shots.sh outer              Duo : l'accueil, sur l'écran de dedans puis, téléphone fermé, sur l'écran extérieur
#   shots.sh flat   <appareil>  l'écran à plat, une capture par position (et l'accueil, hors Duo)
#   shots.sh stop   <appareil>  éteint le simulateur et le supprime
#   shots.sh publish            arrête la boîte noire et publie une dernière fois
#
# Pourquoi ce découpage : trois séries de suite ont été perdues, l'étape unique restant bloquée jusqu'à la coupure du
# Mac, sans journal. Ici chaque commande du simulateur a un délai, chaque phase est une étape du workflow avec le sien,
# chaque capture est notée avec son heure, et l'état est publié pendant le travail : on voit toujours où ça s'arrête.

set -u
BID=com.padelup.duonavy
OUT=shots
STATE="${RUNNER_TEMP:-/tmp}/foldnavy-shots"
DEVICES="${IN_DEVICES:-duo iphone ipad}"
# Sans demande précise, la série est courte : ce Mac n'a pas de carte graphique, et chaque capture y prend une minute ou
# plus. Les positions du jeu sont les mêmes dans un navigateur ; ici, on vérifie surtout que l'app les montre bien.
FOLDED="${IN_ROUTES:-pose menu duel}"
FLAT="${IN_ROUTES:-combat pass}"
LIMIT=${SHOTS_LIMIT:-2100}   # secondes depuis le premier appel : au-delà, plus de nouvelle capture
mkdir -p "$OUT" "$STATE"
[ -f "$STATE/t0" ] || date +%s > "$STATE/t0"

elapsed() { echo $(( $(date +%s) - $(cat "$STATE/t0") )); }
late() { [ "$(elapsed)" -gt "$LIMIT" ]; }
load() { sysctl -n vm.loadavg 2>/dev/null | awk '{print int($2)}'; }   # la charge du Mac sur la dernière minute
note() { echo "$(date -u +%H:%M:%S) $(elapsed) s, charge $(load) : $*" | tee -a "$OUT/simulateur.txt"; }
# Une commande avec un délai (macOS n'a pas « timeout ») : passé ce délai, elle est arrêtée et rend 142.
lim() { local s=$1; shift; perl -e 'alarm shift; exec @ARGV or exit 127' "$s" "$@"; }
wanted() { case " $DEVICES " in *" $1 "*) return 0 ;; esac; return 1; }
udid() { cat "$STATE/$1.udid" 2>/dev/null; }
count() {  # le numéro de la capture suivante, pour cet appareil
  local n=$(( $(cat "$STATE/$1.n" 2>/dev/null || echo 0) + 1 ))
  echo "$n" > "$STATE/$1.n"; printf %02d "$n"
}

# --- la boîte noire -------------------------------------------------------------------------------------------------

machine() {  # l'état du Mac : si tout ralentit ou se fige, on veut savoir pourquoi
  {
    echo "--- $(date -u +%H:%M:%S) $(elapsed) s"
    uptime
    vm_stat 2>/dev/null | sed -n '2,5p;/Swapouts/p' | tr -s ' '
    df -h / 2>/dev/null | tail -1
    ps -Ao %cpu,%mem,etime,comm -r 2>/dev/null | head -11 | awk '{ n = split($4, a, "/"); print $1, $2, $3, a[n] }'
    echo "processus : $(ps -A 2>/dev/null | wc -l | tr -d ' ')"
  } >> "$OUT/machine.txt" 2>&1
}

push() {  # publie le dossier des captures sur la branche ci-foldnavy-shots
  [ -n "${GH_PUSH_TOKEN:-}" ] || { echo "pas de jeton : rien de publié"; return 1; }
  # Le jeton voyage dans un en-tête, jamais dans l'adresse : aucun message de git ne peut le recopier.
  local work="$STATE/pub" url="https://github.com/${GITHUB_REPOSITORY}.git"
  local auth="http.extraheader=AUTHORIZATION: basic $(printf 'x-access-token:%s' "$GH_PUSH_TOKEN" | base64 | tr -d '\n')"
  export GIT_TERMINAL_PROMPT=0
  if [ ! -d "$work/.git" ]; then
    rm -rf "$work"
    # Une série lancée à la main (d'autres appareils, pour le même commit) s'ajoute à ce qui est déjà publié.
    if [ "${GITHUB_EVENT_NAME:-}" = workflow_dispatch ] \
        && lim 240 git -c credential.helper= -c "$auth" clone -q --depth 1 -b ci-foldnavy-shots "$url" "$work" 2>/dev/null \
        && grep -q "$GITHUB_SHA" "$work/commit.txt" 2>/dev/null; then
      rm -rf "$work/.git"
    else
      rm -rf "$work"; mkdir -p "$work"
    fi
    git -C "$work" init -q -b ci-foldnavy-shots
    git -C "$work" config user.name "github-actions"
    git -C "$work" config user.email "github-actions@users.noreply.github.com"
  fi
  machine
  cp -R "$OUT/." "$work/" && rm -f "$work/build.log"
  echo "commit $GITHUB_SHA - $(date -u) - $1" > "$work/commit.txt"
  git -C "$work" add -A
  git -C "$work" commit -qm "Captures FoldNavy ($1)" || return 0   # rien de neuf
  # Les publications suivantes n'envoient que les nouvelles images : le dépôt de travail est gardé d'une fois à l'autre.
  lim 300 git -C "$work" -c credential.helper= -c "$auth" push -q -f "$url" HEAD:ci-foldnavy-shots
}

watch() {
  ( while true; do
      sleep 150
      [ -f "$STATE/stop" ] && exit 0
      if mkdir "$STATE/lock" 2>/dev/null; then push "en cours"; rmdir "$STATE/lock"; fi
    done ) < /dev/null > "$STATE/watch.log" 2>&1 &
  echo $! > "$STATE/watch.pid"
  disown
  note "boîte noire lancée ; appareils=$DEVICES ; plié=$FOLDED ; à plat=$FLAT"
}

publish() {
  touch "$STATE/stop"
  local i=0 last
  while ! mkdir "$STATE/lock" 2>/dev/null; do   # une publication de la boîte noire est en cours : on la laisse finir
    i=$((i+1)); [ $i -gt 170 ] && break; sleep 2
  done
  [ -f "$STATE/watch.pid" ] && kill "$(cat "$STATE/watch.pid")" 2>/dev/null
  # Si l'app a planté dans le simulateur, le Mac en garde un rapport : son nom, et le début du dernier.
  ls -t "$HOME/Library/Logs/DiagnosticReports" 2>/dev/null | grep -i foldnavy | head -20 > "$OUT/plantages.txt" || true
  last=$(head -1 "$OUT/plantages.txt")
  [ -n "$last" ] && head -c 9000 "$HOME/Library/Logs/DiagnosticReports/$last" > "$OUT/plantage-dernier.txt" 2>/dev/null
  cut -c1-300 "$STATE/watch.log" 2>/dev/null | tail -40 > "$OUT/publication.txt" || true
  note "publication finale"
  push "terminé"; local r=$?
  rmdir "$STATE/lock" 2>/dev/null
  return $r
}

# --- le simulateur --------------------------------------------------------------------------------------------------

start() {
  local kind=$1 app pick runtime dt id
  wanted "$kind" || { note "$kind : pas demandé"; return 0; }
  late && { note "$kind : temps imparti dépassé, pas de captures"; return 0; }
  app=$(find build -name "FoldNavy.app" -path "*iphonesimulator*" | head -1)
  [ -n "$app" ] || { note "$kind : app introuvable dans build/"; return 1; }
  lim 90 xcrun simctl list -j runtimes devicetypes > "$STATE/list.json" || { note "$kind : simctl list ne répond pas"; return 1; }
  pick=$(KIND=$kind python3 - "$STATE/list.json" <<'PY'
import json, os, re, sys
data = json.load(open(sys.argv[1]))
kind = os.environ['KIND']
def fits(d):
    name = d.get('name', '')
    if kind == 'duo': return 'Duo' in name
    if kind == 'ipad': return name.startswith('iPad Pro') and ('13' in name or '12.9' in name)
    return name.startswith('iPhone') and 'Duo' not in name and name.endswith(' Pro Max')
def rank(d):  # le modèle le plus récent
    name = d.get('name', '')
    return ('13-inch' in name, max([int(n) for n in re.findall(r'\d+', name.replace('12.9', '').replace('13-inch', ''))] or [0]))
runtimes = [r for r in data['runtimes'] if r.get('platform') == 'iOS' and r.get('isAvailable')]
for runtime in reversed(runtimes):
    found = sorted([d for d in runtime.get('supportedDeviceTypes', []) if fits(d)], key=rank)
    if found:
        print(runtime['identifier'], found[-1]['identifier'])
        break
PY
  ) || pick=""
  [ -n "$pick" ] || { note "$kind : aucun simulateur"; return 1; }
  runtime=${pick% *}; dt=${pick#* }
  note "$kind : runtime=$runtime device=$dt"
  id=$(lim 120 xcrun simctl create "FoldNavy $kind" "$dt" "$runtime") || { note "$kind : création impossible"; return 1; }
  lim 120 xcrun simctl boot "$id" || note "$kind : boot rend $?"
  lim 360 xcrun simctl bootstatus "$id" -b > "$STATE/boot.txt" 2>&1 || note "$kind : démarrage non confirmé ($?)"
  note "$kind : démarré ($(grep -c . "$STATE/boot.txt") lignes, dernière : $(grep . "$STATE/boot.txt" | tail -1 | cut -c1-80))"
  lim 30 xcrun simctl status_bar "$id" override --time 9:41 --batteryState charged --batteryLevel 100 || true
  lim 180 xcrun simctl install "$id" "$app" || { note "$kind : installation impossible ($?)"; return 1; }
  lim 30 xcrun simctl privacy "$id" grant camera "$BID" 2>/dev/null || true
  echo "$id" > "$STATE/$kind.udid"; echo 0 > "$STATE/$kind.n"
  # Le dossier de l'app dans le simulateur : elle y pose un fichier témoin quand son image est prête (voir show).
  lim 60 xcrun simctl get_app_container "$id" "$BID" data > "$STATE/$kind.box" 2>/dev/null || true
  note "$kind : app installée"
  if [ "$kind" = duo ]; then hinge open; fi
  settle
}

settle() {  # juste après son démarrage, le simulateur sature le Mac et tout prend des minutes : on le laisse souffler
  local i=0
  while [ "$(load)" -ge 30 ] && [ $i -lt 24 ]; do i=$((i+1)); sleep 10; done
  note "le Mac a soufflé $((i*10)) s"
}

hinge() {  # open ou close : la charnière du simulateur (outil libre duo-hinge, récupéré au moment du job, jamais copié ici)
  [ -d "$STATE/hinge" ] || GIT_TERMINAL_PROMPT=0 lim 90 git clone -q --depth 1 https://github.com/BugenZhao/duo-hinge-skill "$STATE/hinge" \
    || note "duo-hinge : introuvable"
  note "charnière $1 : $(DUO_HINGE_DEVICE=$(udid duo) lim 60 "$STATE/hinge/scripts/duo-hinge" "$1" 2>&1 | tail -1 | cut -c1-80)"
  sleep 3
}

show() {  # appareil, secondes d'attente au plus, puis les arguments de lancement : relance l'app et attend son image
  local kind=$1 id box mark t=0; id=$(udid "$1"); local wait=$2; shift 2
  box=$(cat "$STATE/$kind.box" 2>/dev/null); mark="$box/Library/Caches/foldnavy-still.txt"
  lim 40 xcrun simctl terminate "$id" "$BID" > /dev/null 2>&1 || true
  [ -n "$box" ] && rm -f "$mark"
  # -still : après 7 secondes la page garde son image et ne dessine plus, et l'app pose le fichier témoin. Sans carte
  # graphique, un jeu qui tourne sans arrêt occupe tout le Mac, et la capture elle-même n'aboutit plus.
  lim 90 xcrun simctl launch "$id" "$BID" -still 7 "$@" > /dev/null 2>&1 || note "  lancement : rend $?"
  if [ -n "$box" ]; then
    while [ ! -f "$mark" ] && [ $t -lt "$wait" ]; do sleep 3; t=$((t+3)); done
    [ -f "$mark" ] && note "  image prête après $t s" || note "  pas de signal de l'app après $t s"
    sleep 2
  else
    sleep 14
  fi
}

shoot() {  # appareil, écran (dedans ou dehors), nom du fichier sans extension, « tourne » pour redresser l'image
  local id; id=$(udid "$1"); local tmp="$STATE/capture.png" try
  note "  $3"
  for try in 1 2 3; do
    rm -f "$tmp"
    if [ "$1" != duo ]; then
      lim 60 xcrun simctl io "$id" screenshot "$tmp" > /dev/null 2>> "$OUT/erreurs-captures.txt" || true
    elif [ "$2" = dehors ]; then
      # Le Duo a deux écrans : « primary » est l'écran extérieur, « primary-1 » celui de dedans.
      lim 60 xcrun simctl io "$id" screenshot --display=primary --mask=black "$tmp" > /dev/null 2>> "$OUT/erreurs-captures.txt" || true
    else
      lim 60 xcrun simctl io "$id" screenshot --display=primary-1 --mask=black "$tmp" > /dev/null 2>> "$OUT/erreurs-captures.txt" \
        || lim 60 xcrun simctl io "$id" screenshot --display=primary --mask=black "$tmp" > /dev/null 2>> "$OUT/erreurs-captures.txt" || true
    fi
    # Une image presque unie : l'app n'avait pas fini de s'ouvrir. On attend un peu et on recommence.
    if [ -f "$tmp" ] && [ "$(wc -c < "$tmp")" -gt 120000 ]; then break; fi
    sleep 6
  done
  [ -f "$tmp" ] || { note "  $3 : pas d'image"; return 0; }
  # Sur un Mac saturé, redresser l'image peut prendre plus d'une minute : si ça échoue, l'image part couchée, et c'est dit.
  if [ "${4:-}" = tourne ]; then lim 200 sips -r 270 "$tmp" > /dev/null 2>&1 || note "  $3 : image non redressée (à tourner d'un quart de tour)"; fi
  mv "$tmp" "$OUT/$3.png"   # d'un coup : la boîte noire ne publie jamais une image à moitié écrite
}

ready() {  # l'appareil est-il demandé, démarré, et reste-t-il du temps ?
  wanted "$1" || return 1
  [ -n "$(udid "$1")" ] || { note "$1 : pas de simulateur, phase « $2 » sautée"; return 1; }
  late && { note "$1 : temps imparti dépassé, phase « $2 » sautée"; return 1; }
  return 0
}

# --- les phases -----------------------------------------------------------------------------------------------------

folded() {
  # Le téléphone posé à demi plié : c'est le jeu tel qu'il se joue. Le simulateur reste couché, pliure verticale, et ne
  # se plie pas à moitié : l'app se dessine tournée d'un quart de tour (-orient tourne) avec un angle imposé (-fold),
  # puis la capture est redressée ici.
  ready duo "plié" || return 0
  local r
  for r in $FOLDED; do
    late && break
    show duo 150 -AppleLanguages "(fr)" -orient tourne -fold 105 -shot "$r"
    shoot duo dedans "duo-$(count duo)-$r-plie" tourne
  done
}

checks() {
  # La vérification de la pliure. D'abord telle que l'app la vit : aucun angle imposé, c'est la charnière du simulateur
  # (déplié, à plat) qui est lue ; l'écran doit demander de relever la moitié du haut. Puis avec un angle imposé
  # (-check) : 105 degrés, le bon ; à la demande, trop ouvert (150) ou pas assez (60).
  ready duo "pliure" || return 0
  local c
  for c in ${IN_CHECKS:-reelle 105}; do
    late && break
    if [ "$c" = reelle ]; then
      show duo 150 -AppleLanguages "(fr)" -orient tourne
    else
      show duo 150 -AppleLanguages "(fr)" -orient tourne -check "$c"
    fi
    shoot duo dedans "duo-$(count duo)-pliure-$c" tourne
  done
}

outer() {
  ready duo "accueil" || return 0
  local p
  # L'accueil de l'écran extérieur, montré d'abord sur l'écran de dedans : le modèle 3D doit s'y charger.
  show duo 150 -AppleLanguages "(fr)" -intro 3
  shoot duo dedans "duo-$(count duo)-accueil"
  # Puis le téléphone fermé : l'app doit montrer d'elle-même l'accueil sur l'écran extérieur.
  hinge close
  late || { show duo 150 -AppleLanguages "(fr)"; shoot duo dehors "ferme-00-sans-argument"; }
  for p in ${IN_INTROS:-0 3 4}; do
    late && break
    show duo 150 -AppleLanguages "(fr)" -intro "$p"
    shoot duo dehors "ferme-0$((p+1))-accueil-$p"
  done
  late || { show duo 150 -AppleLanguages "(en)" -intro 3; shoot duo dehors "ferme-07-accueil-3-en"; }
  hinge open
}

flat() {
  # L'écran à plat (le Duo déplié, un iPhone, un iPad) : le téléphone plié posé sur une table.
  local kind=$1 r
  ready "$kind" "à plat" || return 0
  if [ "$kind" = duo ]; then
    hinge open   # au cas où la phase d'avant se serait arrêtée téléphone fermé
  else
    show "$kind" 150 -AppleLanguages "(fr)" -intro 3
    shoot "$kind" dedans "$kind-$(count "$kind")-accueil"
  fi
  for r in $FLAT; do
    late && { note "$kind : temps imparti dépassé, captures incomplètes"; break; }
    show "$kind" 150 -AppleLanguages "(fr)" -shot "$r"
    shoot "$kind" dedans "$kind-$(count "$kind")-$r"
  done
}

stop() {
  local id; id=$(udid "$1")
  [ -n "$id" ] || return 0
  lim 90 xcrun simctl shutdown "$id" > /dev/null 2>&1 || true
  lim 90 xcrun simctl delete "$id" > /dev/null 2>&1 || true
  rm -f "$STATE/$1.udid"
  note "$1 : simulateur éteint et supprimé"
}

case "${1:-}" in
  watch) watch ;;
  start) start "$2" ;;
  folded) folded ;;
  checks) checks ;;
  outer) outer ;;
  flat) flat "$2" ;;
  stop) stop "$2" ;;
  publish) publish ;;
  *) echo "usage : shots.sh watch | start <appareil> | folded | checks | outer | flat <appareil> | stop <appareil> | publish"; exit 2 ;;
esac
