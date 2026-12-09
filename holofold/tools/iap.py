"""Crée l'achat de Fold Holo : « Fold Holo Pro », achat unique (non consommable) à 4,99 $, qui ouvre tous les objets et
l'importation de modèles 3D. Le prix de base est celui des États-Unis ; Apple en déduit celui des autres pays.
Peut être relancé sans risque : ce qui existe déjà est conservé et complété. Ne soumet rien à Apple.
"""
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.holofold"
PRICE_USD = os.environ.get("PRICE") or "4.99"
BASE = "USA"
SCREENSHOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "store", "iap-review.png")
NOTE = ("Fold Holo Pro is the only purchase in the app. The app is free: the welcome screens, the first object (the Earth "
        "with its Moon) and the Christmas tree are free. Fold Holo Pro is a one-time, non-consumable purchase that unlocks every other object (the "
        "hologram robot, the Moon, Saturn, Jupiter, Mars, two animated dinosaurs, the rocket, the lighthouse, the astrolabe, "
        "the crystals, the bonsai) and the import of the user's own 3D models (USDZ files). To reach the purchase card: fold "
        "the iPhone Duo at a right angle, tap the screen to bring up the Earth and the control bar, tap the round button in the "
        "middle of the bar, then any object marked with a padlock; or tap \"...\" in the bar, then \"Fold Holo Pro\". "
        "\"Restore purchases\" is on the same card.")
# Nom (30 signes au plus) et description (55 au plus), par langue de l'App Store.
TEXTS = {
    "fr-FR": ("Fold Holo Pro", "Tous les objets et l'import de vos modèles 3D"),
    "en-US": ("Fold Holo Pro", "Every object, plus import of your own 3D models"),
}
for same, source in (("fr-CA", "fr-FR"), ("en-GB", "en-US"), ("en-AU", "en-US"), ("en-CA", "en-US")):
    TEXTS[same] = TEXTS[source]
EXTRA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "iap-texts.json")
if os.path.exists(EXTRA):
    for locale, pair in json.load(open(EXTRA, encoding="utf-8")).items():
        TEXTS.setdefault(locale, tuple(pair))
PRODUCTS = [
    {"id": "com.padelup.holofold.pro", "name": "Fold Holo Pro", "price": PRICE_USD, "locales": TEXTS, "note": NOTE},
]
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
problems = []


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            detail = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in json.loads(text).get("errors", []))
        except Exception:
            detail = text[:400]
        return {"error": e.code, "detail": detail}


def step(label, result):
    if isinstance(result, dict) and "error" in result:
        problems.append(label)
        print(f"ÉCHEC  {label} -> HTTP {result['error']} {result['detail']}")
    else:
        print(f"ok     {label}")
    return result


def brief(shot):
    """Ce qu'Apple dit d'une capture, sans les adresses d'envoi."""
    attrs = dict((shot.get("data") or {}).get("attributes") or {})
    attrs.pop("uploadOperations", None)
    return json.dumps(attrs or shot, ensure_ascii=False)[:900]


def get_all(path):
    out, url = [], path
    while url:
        page = call("GET", url)
        if "error" in page:
            print("lecture impossible", url, page)
            return out
        out += page.get("data", [])
        nxt = page.get("links", {}).get("next")
        url = nxt.replace(API, "") if nxt else None
    return out


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")
if not apps.get("data"):
    print("app introuvable", apps)
    sys.exit(1)
app_id = apps["data"][0]["id"]
print("APP_ID", app_id)
territories = [t["id"] for t in get_all("/v1/territories?limit=200")]
all_iaps = get_all(f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50")

for prod in PRODUCTS:
    pid = prod["id"]
    print("\n==", pid)
    existing = [x for x in all_iaps if x["attributes"].get("productId") == pid]
    if existing:
        iap = existing[0]
        print("ok     achat déjà créé, état", iap["attributes"].get("state"))
        # Le nom de référence (interne à App Store Connect) et la note pour Apple suivent le nom de l'app.
        if iap["attributes"].get("name") != prod["name"] or iap["attributes"].get("reviewNote") != prod["note"]:
            step("nom de référence et note", call("PATCH", f"/v2/inAppPurchases/{iap['id']}", {"data": {
                "type": "inAppPurchases", "id": iap["id"], "attributes": {"name": prod["name"], "reviewNote": prod["note"]}}}))
    else:
        r = step("création de l'achat " + pid, call("POST", "/v2/inAppPurchases", {"data": {"type": "inAppPurchases",
            "attributes": {"name": prod["name"], "productId": pid, "inAppPurchaseType": "NON_CONSUMABLE",
                           "reviewNote": prod["note"], "familySharable": False},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
        if "error" in r:
            continue
        iap = r["data"]
    iap_id = iap["id"]

    locs = {l["attributes"]["locale"]: l for l in get_all(f"/v2/inAppPurchases/{iap_id}/inAppPurchaseLocalizations")}
    for locale, (name, desc) in prod["locales"].items():
        assert len(desc) <= 55 and len(name) <= 30, (name, desc)
        if locale in locs:
            step(f"textes {locale}", call("PATCH", f"/v1/inAppPurchaseLocalizations/{locs[locale]['id']}",
                 {"data": {"type": "inAppPurchaseLocalizations", "id": locs[locale]["id"], "attributes": {"name": name, "description": desc}}}))
        else:
            step(f"textes {locale}", call("POST", "/v1/inAppPurchaseLocalizations", {"data": {"type": "inAppPurchaseLocalizations",
                 "attributes": {"locale": locale, "name": name, "description": desc},
                 "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap_id}}}}}))

    points = get_all(f"/v2/inAppPurchases/{iap_id}/pricePoints?filter[territory]={BASE}&limit=200")
    point = next((p for p in points if abs(float(p["attributes"].get("customerPrice") or 0) - float(prod["price"])) < 0.001), None)
    if not point:
        problems.append("prix " + pid)
        print("ÉCHEC  palier introuvable :", prod["price"])
    else:
        step(f"prix {prod['price']} $ (base États-Unis)", call("POST", "/v1/inAppPurchasePriceSchedules", {
            "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
                "inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap_id}},
                "baseTerritory": {"data": {"type": "territories", "id": BASE}},
                "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p1}"}]}}},
            "included": [{"type": "inAppPurchasePrices", "id": "${p1}", "attributes": {"startDate": None, "endDate": None},
                          "relationships": {"inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": point["id"]}}}}]}))

    step(f"disponibilité ({len(territories)} pays)", call("POST", "/v1/inAppPurchaseAvailabilities", {"data": {
        "type": "inAppPurchaseAvailabilities", "attributes": {"availableInNewTerritories": True},
        "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap_id}},
                          "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}}))
    # Capture pour la vérification d'Apple (la carte Fold Holo Pro)
    if os.path.exists(SCREENSHOT):
        shot = call("GET", f"/v2/inAppPurchases/{iap_id}/appStoreReviewScreenshot")
        state = ((shot.get("data") or {}).get("attributes", {}).get("assetDeliveryState") or {}).get("state")
        print("       capture en place :", brief(shot))
        if state in ("COMPLETE", "UPLOAD_COMPLETE"):
            print("ok     capture déjà envoyée")
        else:
            if shot.get("data"):
                call("DELETE", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{shot['data']['id']}")
            data = open(SCREENSHOT, "rb").read()
            r = step("réservation de la capture", call("POST", "/v1/inAppPurchaseAppStoreReviewScreenshots", {"data": {
                "type": "inAppPurchaseAppStoreReviewScreenshots", "attributes": {"fileName": "iap-review.png", "fileSize": len(data)},
                "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap_id}}}}}))
            if "data" in r:
                sid = r["data"]["id"]
                for op in r["data"]["attributes"].get("uploadOperations", []):
                    req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                                 headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
                    urllib.request.urlopen(req).read()
                step("capture envoyée", call("PATCH", f"/v1/inAppPurchaseAppStoreReviewScreenshots/{sid}", {"data": {
                    "type": "inAppPurchaseAppStoreReviewScreenshots", "id": sid,
                    "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}}))
    else:
        print("       pas de capture pour la vérification :", SCREENSHOT)
    # Diagnostic : ce qu'Apple dit de la capture, des textes et de l'achat lui-même (rien n'est modifié ici).
    for _ in range(9):
        time.sleep(10)
        shot = call("GET", f"/v2/inAppPurchases/{iap_id}/appStoreReviewScreenshot")
        delivery = ((shot.get("data") or {}).get("attributes", {}).get("assetDeliveryState") or {})
        if delivery.get("state") in ("COMPLETE", "FAILED"):
            break
    print("       capture relue :", brief(shot))
    states = {}
    for loc in get_all(f"/v2/inAppPurchases/{iap_id}/inAppPurchaseLocalizations?limit=200"):
        states.setdefault(loc["attributes"].get("state"), []).append(loc["attributes"].get("locale"))
    print("       textes par état :", json.dumps(states, ensure_ascii=False))
    full = call("GET", f"/v2/inAppPurchases/{iap_id}").get("data", {})
    print("       achat relu :", json.dumps({k: v for k, v in (full.get("attributes") or {}).items() if k != "reviewNote"}, ensure_ascii=False)[:900])
    a = full.get("attributes", {})
    print("achat", a.get("productId"), "|", a.get("name"), "| état", a.get("state"))
    for territory in (BASE, "FRA"):
        read = call("GET", f"/v1/inAppPurchasePriceSchedules/{iap_id}/manualPrices?include=inAppPurchasePricePoint&filter[territory]={territory}")
        shown = [x["attributes"].get("customerPrice") for x in read.get("included", []) if x.get("type") == "inAppPurchasePricePoints"]
        if shown:
            print("prix relu", territory, shown)


if problems:
    print("\nPROBLÈMES :", ", ".join(problems))
    sys.exit(1)
print("\nTOUT EST OK")
