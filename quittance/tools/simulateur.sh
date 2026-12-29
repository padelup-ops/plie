# À charger avec « source ». simulateur <pro|se> : crée l'iPhone, l'allume et rend son identifiant.
simulateur() {
  local PICK U
  PICK=$(xcrun simctl list -j runtimes | python3 -c "
import json, re, sys
motif = {'pro': r'iPhone \d+ Pro', 'se': r'iPhone SE.*3rd.*'}[sys.argv[1]]
for r in reversed([r for r in json.load(sys.stdin)['runtimes'] if r.get('platform') == 'iOS' and r.get('isAvailable')]):
    found = [d for d in r.get('supportedDeviceTypes', []) if re.fullmatch(motif, d['name'])]
    if found:
        best = max(found, key=lambda d: int((re.search(r'\d+', d['name']) or [0])[0]))
        print(r['identifier'], best['identifier']); break" "$1")
  test -n "$PICK" || { echo "pas d'iPhone « $1 » sur ce Mac" >&2; return 1; }
  echo "$PICK" >&2
  U=$(xcrun simctl create "Quittance-$1" "${PICK#* }" "${PICK% *}")
  xcrun simctl boot "$U" >&2 && xcrun simctl bootstatus "$U" -b >&2
  xcrun simctl status_bar "$U" override --time 9:41 --batteryState charged --batteryLevel 100 >&2 || true
  echo "$U"
}
