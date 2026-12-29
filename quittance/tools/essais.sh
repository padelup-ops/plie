#!/bin/bash
# Lance les essais de l'app compilée par compiler.sh : essais.sh <achats|doigt>. À lancer depuis la racine du dépôt.
# « achats » : la boutique de test et les rappels. « doigt » : l'app essayée au doigt, du premier lancement à la quittance.
set -eo pipefail
NOM=$1
case $NOM in
  achats) CIBLE=QuittanceTests SECONDES=180 ;;
  doigt) CIBLE=QuittanceUITests SECONDES=1500 ;;
  *) echo "essai inconnu : $NOM" >&2; exit 2 ;;
esac
source "$(dirname "$0")/simulateur.sh"
APP=$(find build -name Quittance.app -path "*iphonesimulator*" | head -1)
mkdir -p "captures/$NOM"
if [ "$NOM" = achats ]; then
  U=$(simulateur pro achats)
  # Un achat qui ne finit pas attend souvent une fenêtre : ces images la montrent.
  (for N in $(seq -w 1 40); do sleep 15; xcrun simctl io "$U" screenshot "captures/$NOM/pendant-$N.png" >/dev/null 2>&1 || true; done) &
  trap "kill $! 2>/dev/null || true" EXIT
else
  # Le premier démarrage est lent : on ouvre l'app une fois, puis on l'enlève pour partir d'un vrai premier lancement.
  U=$(simulateur pro)
  xcrun simctl install "$U" "$APP" && xcrun simctl launch "$U" com.padelup.quittance >/dev/null && sleep 90
  xcrun simctl uninstall "$U" com.padelup.quittance
fi
essayer() {
  rm -rf "essai-$NOM.xcresult"
  xcodebuild test-without-building -xctestrun "$(ls build/Build/Products/*.xctestrun | head -1)" -destination "id=$U" \
    -only-testing:$CIBLE -resultBundlePath "essai-$NOM.xcresult" -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -default-test-execution-time-allowance $SECONDES -maximum-test-execution-time-allowance $SECONDES 2>&1 \
    | tee "captures/$NOM/essai.log" | grep --line-buffered -E "error:|Test Case|Executed|TEST "
}
BON=0
# Un simulateur qui ne s'ouvre pas à temps n'est pas un essai raté : on recommence, une fois.
essayer || { grep -q "failed to initialize for UI testing" "captures/$NOM/essai.log" && essayer; } || BON=1
xcrun xcresulttool export attachments --path "essai-$NOM.xcresult" --output-path "captures/$NOM/images" || true
xcrun simctl shutdown "$U" || true
exit $BON
