#!/bin/bash
# Photographie les écrans de Quittance sur un simulateur : captures.sh <clair|sombre|film|duo> [dossier de l'app compilée]
# S'utilise sur un Mac. Les images vont dans « captures/ ».
set -eo pipefail
SERIE=$1; BID=com.padelup.quittance
APP=$(find "${2:-build}" -name Quittance.app -path "*iphonesimulator*" | head -1)
mkdir -p captures
source "$(dirname "$0")/simulateur.sh"
trap "xcrun simctl shutdown all 2>/dev/null || true" EXIT  # Plusieurs séries se suivent sur le même Mac.

shoot() {  # simulateur, préfixe, écrans
  local U=$1 P=$2 S; shift 2
  for S in "$@"; do
    ouvrir "$U" "$S"
    xcrun simctl io "$U" screenshot "captures/$P-$S.png" >/dev/null 2>&1
    echo "$P-$S"
  done
}
# Ouvre un écran et attend que l'app dise qu'il est en place (Shot.report).
ouvrir() {
  local PRET; PRET="$(xcrun simctl get_app_container "$1" $BID data)/Documents/pret"
  xcrun simctl terminate "$1" $BID 2>/dev/null || true
  rm -f "$PRET"
  xcrun simctl launch "$1" $BID -AppleLanguages "(fr)" -AppleLocale fr_FR -shot "$2" >/dev/null
  local FIN=$((SECONDS + ${3:-240}))
  until [ -e "$PRET" ]; do
    [ $SECONDS -lt $FIN ] || { echo "« $2 » ne s'est jamais ouvert."; return 1; }
    sleep 1
  done
}
# La première ouverture est lente : on la laisse passer avant de photographier.
prepare() { xcrun simctl install "$1" "$APP"; ouvrir "$1" accueil; }

case $SERIE in
  clair)
    U=$(simulateur pro); prepare "$U"
    shoot "$U" clair accueil paye recu aide versement document reglages bail revision paywall bienvenue logement loyer signature
    # Une seconde fois pour la fiche App Store : les notifications d'accueil d'iOS, vues une seule fois, sont passées.
    shoot "$U" fiche accueil paye document versement revision paywall ;;
  sombre)
    U=$(simulateur pro); prepare "$U"
    xcrun simctl ui "$U" appearance dark
    shoot "$U" sombre accueil paye recu paywall revision reglages
    xcrun simctl ui "$U" appearance light
    xcrun simctl ui "$U" content_size accessibility-extra-large
    shoot "$U" grand accueil paye versement loyer revision paywall reglages ;;
  film)
    U=$(simulateur pro); prepare "$U"
    # La démonstration se joue 60 fois plus lentement, et l'app se photographie elle-même (Shot.film).
    ouvrir "$U" demo 900
    cp -R "$(xcrun simctl get_app_container "$U" $BID data)/Documents/film" captures/film
    xcrun simctl shutdown "$U"
    U=$(simulateur se); prepare "$U"
    shoot "$U" petit accueil paye versement loyer paywall ;;
  duo)
    # L'iPhone Duo : iOS donne à l'app tout l'écran intérieur, dans n'importe quel sens. 0 est l'écran intérieur, 1 l'extérieur.
    U=$(simulateur duo); prepare "$U"
    for S in accueil paye versement document revision paywall reglages loyer signature; do
      ouvrir "$U" "$S"
      for E in 0 1; do xcrun simctl io "$U" screenshot --display=$E "captures/duo-$S-$E.png" >/dev/null 2>&1 || echo "écran $E muet"; done
      echo "duo-$S"
    done ;;
  *) echo "série inconnue : $SERIE"; exit 2 ;;
esac

R=$(ls "$HOME"/Library/Logs/DiagnosticReports/Quittance*.ips 2>/dev/null | head -1 || true)
if [ -n "$R" ]; then head -c 20000 "$R" > captures/plantage-$SERIE.txt; echo "L'app a planté."; exit 1; fi
