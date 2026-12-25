"""Prix temporaire d'un achat intégré (ex. Foldly+ à 0,99 € pendant 48 h), puis retour automatique au prix habituel.

MODE=probe : montre le calendrier de prix actuel.
MODE=apply : garde le prix habituel et ajoute PROMO_PRICE (euros, France ; les autres pays suivent)
             du START au END (dates AAAA-MM-JJ ; START=now pour commencer tout de suite).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = os.environ["BUNDLE_ID"]
PRODUCT_ID = os.environ["PRODUCT_ID"]
MODE = os.environ.get("MODE", "probe")
PROMO = os.environ.get("PROMO_PRICE", "0.99")
START = os.environ.get("START", "")
END = os.environ.get("END", "")

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            b = r.read()
            return json.loads(b) if b else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:2000]}


def show(label, x):
    print(f"--- {label}\n{json.dumps(x, ensure_ascii=False)[:3000]}\n")


app = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")["data"][0]
iaps = [x for x in call("GET", f"/v1/apps/{app['id']}/inAppPurchasesV2?limit=50").get("data", [])
        if x["attributes"].get("productId") == PRODUCT_ID]
if not iaps:
    sys.exit("achat introuvable : " + PRODUCT_ID)
iap_id = iaps[0]["id"]
print("achat", PRODUCT_ID, iap_id)

prices = call("GET", f"/v1/inAppPurchasePriceSchedules/{iap_id}/manualPrices?include=inAppPurchasePricePoint,territory&filter[territory]=FRA&limit=50")
show("prix manuels (France)", prices)
points = {x["id"]: x for x in prices.get("included", []) if x["type"] == "inAppPurchasePricePoints"}
current = None
for p in prices.get("data", []):
    a = p["attributes"]
    pp = p["relationships"]["inAppPurchasePricePoint"]["data"]["id"]
    cp = points.get(pp, {}).get("attributes", {}).get("customerPrice")
    print("  prix", cp, "€ du", a.get("startDate"), "au", a.get("endDate"))
    if not a.get("startDate") and not a.get("endDate"):
        current = (pp, cp)
    elif current is None and not a.get("endDate"):
        current = (pp, cp)
print("prix habituel :", current)

if MODE == "probe":
    # Les prix calculés par Apple dans quelques autres pays (lecture seule).
    auto = call("GET", f"/v1/inAppPurchasePriceSchedules/{iap_id}/automaticPrices?include=inAppPurchasePricePoint,territory"
                       "&filter[territory]=USA,GBR,CAN,AUS,DEU,JPN&limit=50")
    pts = {x["id"]: x["attributes"].get("customerPrice") for x in auto.get("included", []) if x["type"] == "inAppPurchasePricePoints"}
    for p in auto.get("data", []):
        rel = p["relationships"]
        print("  pays", rel["territory"]["data"]["id"], "prix", pts.get(rel["inAppPurchasePricePoint"]["data"]["id"]),
              "du", p["attributes"].get("startDate"), "au", p["attributes"].get("endDate"))
    if "error" in auto:
        print("  prix des autres pays illisibles", auto)
    sys.exit(0)
if not current:
    sys.exit("ÉCHEC : prix habituel introuvable")
if not START or not END:
    sys.exit("ÉCHEC : START et END requis")
# START=now : la promo commence tout de suite. Apple refuse un intervalle qui finit à la date du jour (« end date in the
# past »), donc pas de tranche « prix habituel jusqu'à aujourd'hui » : le calendrier commence par la promo, sans date de début.
NOW = START == "now"
if NOW:
    START = "0000-00-00"

# Le point de prix à 0,99 € en France
promo_pp = None
url = f"/v2/inAppPurchases/{iap_id}/pricePoints?filter[territory]=FRA&limit=200"
while url and not promo_pp:
    page = call("GET", url)
    for pp in page.get("data", []):
        if abs(float(pp["attributes"].get("customerPrice", "0")) - float(PROMO)) < 0.001:
            promo_pp = pp["id"]
            break
    nxt = page.get("links", {}).get("next")
    url = nxt.replace(API, "") if nxt else None
if not promo_pp:
    sys.exit(f"ÉCHEC : point de prix {PROMO} € introuvable")

# Le calendrier actuel, gardé tel quel en dehors de la promo (ex. un prix de lancement qui se termine avant).
segs = []
for p in prices.get("data", []):
    a = p["attributes"]
    segs.append((a.get("startDate"), a.get("endDate"), p["relationships"]["inAppPurchasePricePoint"]["data"]["id"]))
LO, HI = "0000-00-00", "9999-99-99"
out = []
for st, en, pp in segs:
    s0, e0 = st or LO, en or HI
    if e0 <= START or s0 >= END:
        out.append((st, en, pp))
        continue
    if s0 < START:
        out.append((st, START, pp))
    if e0 > END:
        out.append((END, en, pp))
out.append((None if NOW else START, END, promo_pp))
out.sort(key=lambda x: x[0] or LO)
print("nouveau calendrier :")
for st, en, pp in out:
    print("  ", st, "→", en, "promo" if pp == promo_pp else pp[-12:])
manual, inc = [], []
for i, (st, en, pp) in enumerate(out):
    rid = "${p%d}" % i
    manual.append({"type": "inAppPurchasePrices", "id": rid})
    attrs = {"startDate": st}
    if en:
        attrs["endDate"] = en
    inc.append({"type": "inAppPurchasePrices", "id": rid, "attributes": attrs,
                "relationships": {"inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": pp}}}})
body = {
    "data": {"type": "inAppPurchasePriceSchedules",
             "relationships": {
                 "inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap_id}},
                 "baseTerritory": {"data": {"type": "territories", "id": "FRA"}},
                 "manualPrices": {"data": manual}}},
    "included": inc,
}
r = call("POST", "/v1/inAppPurchasePriceSchedules", body)
show("nouveau calendrier", r)
if "error" in r:
    sys.exit("ÉCHEC calendrier de prix")
print(f"\nPROMO OK : {PROMO} € du {'maintenant' if NOW else START} au {END}, puis retour à {current[1]} €")
