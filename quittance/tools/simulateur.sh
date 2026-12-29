# À charger avec « source ». simulateur <pro|se|duo> [achats] : crée l'iPhone, l'allume et rend son identifiant.
# « achats » écarte iOS 26.3 à 26.5, où la boutique de test ne répond pas en ligne de commande (bug d'Apple FB22237318).
simulateur() {
  local PICK U
  PICK=$(xcrun simctl list -j runtimes | python3 -c "
import json, re, sys
motif = {'pro': r'iPhone \d+ Pro', 'se': r'iPhone SE.*3rd.*', 'duo': r'iPhone Duo.*'}[sys.argv[1]]
for r in reversed([r for r in json.load(sys.stdin)['runtimes'] if r.get('platform') == 'iOS' and r.get('isAvailable')]):
    if len(sys.argv) > 2 and re.match(r'26\.[345]', r.get('version', '')): continue
    found = [d for d in r.get('supportedDeviceTypes', []) if re.fullmatch(motif, d['name'])]
    if found:
        best = max(found, key=lambda d: int((re.search(r'\d+', d['name']) or [0])[0]))
        print(r['identifier'], best['identifier']); break" "$@")
  xcrun simctl list runtimes >&2
  test -n "$PICK" || { echo "pas d'iPhone « $1 » sur ce Mac" >&2; return 1; }
  echo "$PICK" >&2
  U=$(xcrun simctl create "Quittance-$1" "${PICK#* }" "${PICK% *}")
  xcrun simctl boot "$U" >&2 && xcrun simctl bootstatus "$U" -b >&2
  xcrun simctl status_bar "$U" override --time 9:41 --batteryState charged --batteryLevel 100 >&2 || true
  echo "$U"
}
