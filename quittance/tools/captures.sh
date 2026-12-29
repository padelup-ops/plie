#!/bin/bash
# Photographie les écrans de Quittance sur un simulateur : captures.sh <clair|sombre|film> [dossier de l'app compilée]
# S'utilise sur un Mac. Les images vont dans « captures/ ».
set -eo pipefail
SERIE=$1; BID=com.padelup.quittance
APP=$(find "${2:-build}" -name Quittance.app -path "*iphonesimulator*" | head -1)
mkdir -p captures
source "$(dirname "$0")/simulateur.sh"

shoot() {  # simulateur, préfixe, écrans
  local U=$1 P=$2 S ESSAI; shift 2
  for S in "$@"; do
    xcrun simctl terminate "$U" $BID 2>/dev/null || true
    xcrun simctl launch "$U" $BID -AppleLanguages "(fr)" -AppleLocale fr_FR -shot "$S" >/dev/null
    # Une image presque vide pèse très peu : l'app n'a pas fini de s'ouvrir.
    for ESSAI in 1 2 3 4; do
      sleep 9
      xcrun simctl io "$U" screenshot "captures/$P-$S.png" >/dev/null 2>&1
      [ "$(stat -f %z "captures/$P-$S.png")" -gt "$LEGER" ] && break
    done
    echo "$P-$S"
  done
}
# La première ouverture est lente : on la laisse passer avant de photographier.
prepare() { xcrun simctl install "$1" "$APP"; xcrun simctl launch "$1" $BID -AppleLanguages "(fr)" -shot accueil >/dev/null; sleep 60; }

LEGER=100000
case $SERIE in
  clair)
    U=$(simulateur pro); prepare "$U"
    shoot "$U" clair accueil paye recu aide versement document reglages bail revision paywall bienvenue logement loyer signature ;;
  sombre)
    U=$(simulateur pro); prepare "$U"
    xcrun simctl ui "$U" appearance dark
    shoot "$U" sombre accueil paye recu paywall revision
    xcrun simctl ui "$U" appearance light
    xcrun simctl ui "$U" content_size accessibility-extra-large
    shoot "$U" grand accueil paye versement loyer revision paywall ;;
  film)
    U=$(simulateur pro); prepare "$U"
    # La démonstration se joue 12 fois plus lentement, on la photographie en rafale. Le nom porte l'heure de la photo.
    mkdir -p captures/film
    xcrun simctl terminate "$U" $BID 2>/dev/null || true
    xcrun simctl launch "$U" $BID -AppleLanguages "(fr)" -AppleLocale fr_FR -shot demo >/dev/null
    FIN=$((SECONDS + 80))
    while [ $SECONDS -lt $FIN ]; do
      xcrun simctl io "$U" screenshot --type=jpeg "captures/film/$(perl -MTime::HiRes=time -e 'printf "%d", time*1000').jpg" >/dev/null 2>&1 || true
    done
    xcrun simctl shutdown "$U"
    LEGER=60000
    U=$(simulateur se); prepare "$U"
    shoot "$U" petit accueil paye versement loyer paywall ;;
  *) echo "série inconnue : $SERIE"; exit 2 ;;
esac

R=$(ls "$HOME"/Library/Logs/DiagnosticReports/Quittance*.ips 2>/dev/null | head -1 || true)
if [ -n "$R" ]; then head -c 20000 "$R" > captures/plantage-$SERIE.txt; echo "L'app a planté."; exit 1; fi
