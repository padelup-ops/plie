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
essayer() {  # ce qu'on essaie
  rm -rf "essai-$NOM.xcresult"
  xcodebuild test-without-building -xctestrun "$(ls build/Build/Products/*.xctestrun | head -1)" -destination "id=$U" \
    -only-testing:$1 -resultBundlePath "essai-$NOM.xcresult" -parallel-testing-enabled NO \
    -test-timeouts-enabled YES -default-test-execution-time-allowance $SECONDES -maximum-test-execution-time-allowance $SECONDES 2>&1 \
    | tee "captures/$NOM/essai.log" | grep --line-buffered -E "error:|Test Case|Executed|TEST "
}
if [ "$NOM" = achats ]; then
  # Au tout premier lancement, la boutique de test n'est pas encore branchée : iOS réclame un compte Apple, et l'achat attend
  # sans fin. Un premier essai, qui n'achète rien, la branche.
  essayer $CIBLE/ProStoreTests/testTheCounterSurvivesARelaunch
  mv captures/achats/essai.log captures/achats/branchement.log
fi
BON=0
# Un simulateur qui ne s'ouvre pas à temps n'est pas un essai raté : on recommence, une fois.
essayer $CIBLE || { grep -q "failed to initialize for UI testing" "captures/$NOM/essai.log" && essayer $CIBLE; } || BON=1
if [ $BON = 1 ] && [ "$NOM" = doigt ]; then
  # Un rappel qui n'arrive pas : ce qu'iOS en a fait, puis une notification envoyée du dehors, pour savoir si elles s'affichent.
  xcrun simctl spawn "$U" log show --last 12m --style compact --info --predicate \
    'eventMessage CONTAINS "com.padelup.quittance" AND (process == "SpringBoard" OR process == "usernotificationsd" OR process == "Quittance")' \
    2>/dev/null | grep -iE "notif|trigger|schedul|banner|alert|deliver" | cut -c1-500 | tail -400 > captures/doigt/notifications.log || true
  echo '{"aps":{"alert":{"title":"Essai","body":"Envoyée du dehors"}}}' > essai.apns
  xcrun simctl push "$U" com.padelup.quittance essai.apns || true
  for N in 1 2 3; do sleep 2; xcrun simctl io "$U" screenshot "captures/doigt/dehors-$N.png" >/dev/null 2>&1 || true; done
  # Le même essai sur un iPhone neuf, où l'app n'a jamais été installée : le défaut vient-il de l'app, ou de sa réinstallation ?
  if grep -q "ReminderTests.*failed" captures/doigt/essai.log; then
    mv captures/doigt/essai.log captures/doigt/essai-1.log; mv essai-doigt.xcresult essai-1.xcresult
    xcrun simctl shutdown "$U" || true
    U=$(simulateur pro)
    essayer $CIBLE/ReminderTests && echo "::warning::Le rappel arrive sur un iPhone neuf, pas après une réinstallation." || true
    mv captures/doigt/essai.log captures/doigt/essai-neuf.log; rm -rf essai-doigt.xcresult; mv essai-1.xcresult essai-doigt.xcresult
    mv captures/doigt/essai-1.log captures/doigt/essai.log
  fi
fi
xcrun xcresulttool export attachments --path "essai-$NOM.xcresult" --output-path "captures/$NOM/images" || true
xcrun simctl shutdown "$U" || true
exit $BON
