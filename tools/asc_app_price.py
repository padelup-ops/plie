"""Prix d'une app sur l'App Store (BUNDLE). Sans PRICE : lecture seule. Avec PRICE (« 2.99 », ou « 0 » pour gratuit) :
ce prix devient le prix de base, dans le territoire de base actuel de l'app ; Apple calcule les autres pays.
Un changement de prix ne passe pas par la vérification d'Apple et peut être défait de la même façon.
"""
import json, os, sys, time, urllib.error, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = os.environ.get("BUNDLE", "").strip()
PRICE = os.environ.get("PRICE", "").strip()
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:1500]}


def pages(path):
    out, inc, url = [], [], path
    while url:
        p = call("GET", url)
        if "error" in p:
            print("lecture impossible", url, p); break
        out += p.get("data", []); inc += p.get("included", [])
        nxt = p.get("links", {}).get("next")
        url = nxt.replace(API, "") if nxt else None
    return out, inc


def show(app_id):
    base = call("GET", f"/v1/appPriceSchedules/{app_id}/baseTerritory")
    base_id = (base.get("data") or {}).get("id")
    print("territoire de base :", base_id or base)
    for kind, wanted in (("manualPrices", ""), ("automaticPrices", "&filter[territory]=USA,GBR,DEU,FRA,JPN,CAN")):
        data, inc = pages(f"/v1/appPriceSchedules/{app_id}/{kind}?include=appPricePoint,territory&limit=50{wanted}")
        pts = {i["id"]: i["attributes"].get("customerPrice") for i in inc if i["type"] == "appPricePoints"}
        for p in data:
            rel = p["relationships"]
            print(f"  {kind:15}", (rel.get("territory", {}).get("data") or {}).get("id"), "prix",
                  pts.get((rel.get("appPricePoint", {}).get("data") or {}).get("id")), "du", p["attributes"].get("startDate"),
                  "au", p["attributes"].get("endDate"), "(manuel)" if p["attributes"].get("manual") else "")
    return base_id


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")
if not apps.get("data"):
    print("app introuvable", apps); sys.exit(1)
app = apps["data"][0]; app_id = app["id"]
print("APP", app["attributes"].get("name"), app_id)
for v in call("GET", f"/v1/apps/{app_id}/appStoreVersions?limit=3").get("data", []):
    print("version", v["attributes"].get("versionString"), v["attributes"].get("appStoreState"))
for x in call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=20").get("data", []):
    a = x["attributes"]
    r = call("GET", f"/v1/inAppPurchasePriceSchedules/{x['id']}/manualPrices?include=inAppPurchasePricePoint,territory&limit=20")
    pts = {i["id"]: i["attributes"].get("customerPrice") for i in r.get("included", []) if i["type"] == "inAppPurchasePricePoints"}
    prices = [(p["relationships"]["territory"]["data"]["id"], pts.get(p["relationships"]["inAppPurchasePricePoint"]["data"]["id"]),
               p["attributes"].get("startDate"), p["attributes"].get("endDate")) for p in r.get("data", [])]
    print("achat intégré", a.get("productId"), a.get("state"), a.get("inAppPurchaseType"), prices)
print("PRIX ACTUEL")
base_id = show(app_id)
if not PRICE:
    print("RÉSULTAT lecture seule"); sys.exit(0)
if not base_id:
    print("RÉSULTAT ÉCHEC : territoire de base illisible, rien n'a été changé"); sys.exit(1)
points, _ = pages(f"/v1/apps/{app_id}/appPricePoints?filter[territory]={base_id}&limit=200")
point = next((p for p in points if abs(float(p["attributes"].get("customerPrice") or 0) - float(PRICE)) < 0.001), None)
if not point:
    print("RÉSULTAT ÉCHEC : palier", PRICE, "introuvable en", base_id, "- rien n'a été changé"); sys.exit(1)
print("palier choisi :", point["attributes"].get("customerPrice"), "en", base_id, "· part développeur", point["attributes"].get("proceeds"))
r = call("POST", "/v1/appPriceSchedules", {
    "data": {"type": "appPriceSchedules", "relationships": {
        "app": {"data": {"type": "apps", "id": app_id}},
        "baseTerritory": {"data": {"type": "territories", "id": base_id}},
        "manualPrices": {"data": [{"type": "appPrices", "id": "${prix}"}]}}},
    "included": [{"type": "appPrices", "id": "${prix}", "attributes": {"startDate": None},
                  "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": point["id"]}}}}]})
if "error" in r:
    print("RÉSULTAT ÉCHEC :", r); sys.exit(1)
print("PRIX APRÈS LE CHANGEMENT")
show(app_id)
print("RÉSULTAT prix de base fixé à", PRICE, "en", base_id)
