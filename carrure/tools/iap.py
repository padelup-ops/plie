"""CARRURE : complète l'achat intégré « Pass Carrure » sur App Store Connect.

Le produit a été créé à la main. Ce script ajoute ce qui lui manque, sans toucher à ce qui est déjà là :
ses textes (français et anglais), son prix (0,99 EUR en France, équivalents ailleurs), sa disponibilité dans
tous les pays, la note et la capture d'écran demandées par l'équipe de vérification. Il ne soumet rien :
le produit part à la vérification avec la première version de l'app (tools/release.py).
Relançable sans risque : chaque étape regarde d'abord ce qui existe.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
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
PRICE_EUR = "0.99"
PRICE_WAS = ("4.99",)     # nos anciens prix : ceux-là sont remplacés ; un autre prix, choisi à la main, est gardé
HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "..", "capacitor.config.json"), encoding="utf-8") as f:
    BUNDLE = json.load(f)["appId"]
PRODUCT = BUNDLE + ".pass"
# L'écran du Pass tel qu'il s'affiche dans l'app, à une taille d'écran d'iPhone (1170 × 2532).
SCREENSHOT = os.path.join(HERE, "..", "store", "iap-review.png")
TEXTS = {  # nom : 30 caractères au plus ; description : 45 au plus
    "fr-FR": ("Pass Carrure", "Couleurs, équilibre, projection, accent"),
    "en-US": ("Carrure Pass", "Colours, balance, forecast, muscle focus"),
}
REVIEW_NOTE = ("Optional one-time unlock; everything needed to train is free. To reach the purchase sheet: on the Today "
               "screen tap the settings icon (top right), then \"Carrure Pass\". The Pass adds five comfort extras: the "
               "whole exercise catalogue animated, app colours, muscle balance over four weeks, record forecast and extra focus on one muscle. "
               "\"Restore purchases\" is on the same sheet.")

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:500]}


def step(label, r):
    """Affiche le résultat d'une écriture et dit si elle a réussi."""
    ok = "error" not in r
    print(("ok     " if ok else "ÉCHEC  ") + label, "" if ok else "%s %s" % (r.get("error"), r.get("detail")))
    return ok


def rel(kind, ident):
    return {"data": {"type": kind, "id": ident}}


for locale, (name, desc) in TEXTS.items():
    if len(name) > 30 or len(desc) > 45:
        sys.exit("ÉCHEC  texte trop long pour %s" % locale)
print("PRODUIT", PRODUCT)

apps = call("GET", "/v1/apps?filter[bundleId]=" + BUNDLE).get("data", [])
if not apps:
    print("FICHE  absente : crée d'abord la fiche de l'app sur App Store Connect, puis relance.")
    sys.exit(1)
app = apps[0]["id"]

# 1. le produit : créé à la main, on ne le crée pas ici
found = call("GET", "/v1/apps/%s/inAppPurchasesV2?filter[productId]=%s&limit=50" % (app, PRODUCT)).get("data", [])
if not found:
    print("ÉCHEC  achat absent : crée l'achat non consommable", PRODUCT, "sur App Store Connect, puis relance.")
    sys.exit(1)
iap = found[0]
pid = iap["id"]
print("ok     produit déjà là, état :", iap["attributes"].get("state"), "| type", iap["attributes"].get("inAppPurchaseType"))
if not (iap["attributes"].get("reviewNote") or "").strip():
    step("note pour la vérification", call("PATCH", "/v2/inAppPurchases/" + pid, {"data": {
        "type": "inAppPurchases", "id": pid, "attributes": {"reviewNote": REVIEW_NOTE}}}))

# 2. les textes
have = {loc["attributes"]["locale"] for loc in call("GET", "/v2/inAppPurchases/%s/inAppPurchaseLocalizations?limit=50" % pid).get("data", [])}
for locale, (name, desc) in TEXTS.items():
    if locale in have:
        continue
    step("texte " + locale, call("POST", "/v1/inAppPurchaseLocalizations", {"data": {
        "type": "inAppPurchaseLocalizations", "attributes": {"locale": locale, "name": name, "description": desc},
        "relationships": {"inAppPurchaseV2": rel("inAppPurchases", pid)}}}))
if have >= set(TEXTS):
    print("ok     textes déjà là :", ", ".join(sorted(have)))

# 3. le prix : on cherche le palier en France ; Apple calcule les autres pays
def prices(schedule, land):
    seen = []
    for kind in ("manualPrices", "automaticPrices"):
        r = call("GET", "/v1/inAppPurchasePriceSchedules/%s/%s?filter[territory]=%s&include=inAppPurchasePricePoint&limit=10" % (schedule, kind, land))
        seen += [x["attributes"].get("customerPrice") for x in r.get("included", []) if x["type"] == "inAppPurchasePricePoints"]
    return seen


def set_price():
    points = call("GET", "/v2/inAppPurchases/%s/pricePoints?filter[territory]=FRA&limit=200" % pid).get("data", [])
    point = next((p["id"] for p in points if float(p["attributes"].get("customerPrice") or 0) == float(PRICE_EUR)), None)
    if not point:
        print("ÉCHEC  palier de prix %s EUR introuvable (%d paliers lus)" % (PRICE_EUR, len(points)))
        return
    step("prix %s EUR (France), équivalents ailleurs" % PRICE_EUR, call("POST", "/v1/inAppPurchasePriceSchedules", {
        "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
            "inAppPurchase": rel("inAppPurchases", pid), "baseTerritory": rel("territories", "FRA"),
            "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${prix}"}]}}},
        "included": [{"type": "inAppPurchasePrices", "id": "${prix}", "attributes": {"startDate": None}, "relationships": {
            "inAppPurchaseV2": rel("inAppPurchases", pid), "inAppPurchasePricePoint": rel("inAppPurchasePricePoints", point)}}]}))


sched = call("GET", "/v2/inAppPurchases/%s/iapPriceSchedule?include=manualPrices" % pid)
if sched.get("included"):
    seen = [float(v or 0) for v in prices(sched["data"]["id"], "FRA")]
    print("       prix actuel en France :", ", ".join("%.2f" % v for v in seen) or "non lu")
    if float(PRICE_EUR) in seen:
        print("ok     prix déjà à", PRICE_EUR, "EUR")
    elif seen and all(v in [float(x) for x in PRICE_WAS] for v in seen):
        set_price()
    else:
        # Un prix choisi à la main sur App Store Connect : on ne le change pas, on le signale.
        print("ÉCART  le site, le film et la fiche annoncent %s EUR : prix ou textes à accorder" % PRICE_EUR)
else:
    set_price()
sched = call("GET", "/v2/inAppPurchases/%s/iapPriceSchedule" % pid)
if sched.get("data"):
    print("PRIX   ", " | ".join("%s %s" % (land, ", ".join(prices(sched["data"]["id"], land)) or "?") for land in ("FRA", "USA", "GBR", "CAN", "CHE", "BEL", "MAR")))

# 4. la disponibilité : tous les pays, et les nouveaux à venir
avail = call("GET", "/v2/inAppPurchases/%s/inAppPurchaseAvailability" % pid)
if "data" in avail and avail["data"]:
    print("ok     disponibilité déjà réglée")
else:
    lands = [t["id"] for t in call("GET", "/v1/territories?limit=200").get("data", [])]
    step("disponible dans %d pays" % len(lands), call("POST", "/v1/inAppPurchaseAvailabilities", {"data": {
        "type": "inAppPurchaseAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
            "inAppPurchase": rel("inAppPurchases", pid),
            "availableTerritories": {"data": [{"type": "territories", "id": t} for t in lands]}}}}))

# 5. la capture d'écran pour l'équipe de vérification : remplacée si Apple ne l'a pas acceptée ou si le fichier a changé.
#    Elle montre l'ancien prix (4,99 EUR) : inutile de rouvrir la vérification d'un produit déjà approuvé pour cela.
shot = call("GET", "/v2/inAppPurchases/%s/appStoreReviewScreenshot" % pid).get("data")
blob = open(SCREENSHOT, "rb").read() if os.path.exists(SCREENSHOT) else None
if shot:
    at = shot["attributes"]
    delivery = at.get("assetDeliveryState") or {}
    same = blob is not None and at.get("sourceFileChecksum") == hashlib.md5(blob).hexdigest()
    print("       capture de vérification chez Apple :", delivery.get("state"),
          "| identique au dépôt" if same else "| différente du dépôt",
          "| " + "; ".join("%s %s" % (e.get("code"), e.get("description")) for e in delivery.get("errors") or []) if delivery.get("errors") else "")
    if blob is not None and (not same or delivery.get("state") not in ("COMPLETE", "UPLOAD_COMPLETE")):
        step("ancienne capture de vérification retirée", call("DELETE", "/v1/inAppPurchaseAppStoreReviewScreenshots/" + shot["id"]))
        shot = None
    else:
        print("ok     capture de vérification gardée")
if not shot:
    if blob is None:
        print("ÉCHEC  capture absente du dépôt :", os.path.relpath(SCREENSHOT, os.path.join(HERE, "..")))
    else:
        r = call("POST", "/v1/inAppPurchaseAppStoreReviewScreenshots", {"data": {
            "type": "inAppPurchaseAppStoreReviewScreenshots", "attributes": {"fileName": os.path.basename(SCREENSHOT), "fileSize": len(blob)},
            "relationships": {"inAppPurchaseV2": rel("inAppPurchases", pid)}}})
        if step("capture de vérification réservée", r):
            sent = True
            for op in r["data"]["attributes"].get("uploadOperations") or []:
                part = blob[op["offset"]:op["offset"] + op["length"]]
                req = urllib.request.Request(op["url"], method=op["method"], data=part,
                                             headers={h["name"]: h["value"] for h in op.get("requestHeaders") or []})
                try:
                    urllib.request.urlopen(req).read()
                except urllib.error.HTTPError as e:
                    sent = False
                    print("ÉCHEC  envoi de la capture :", e.code)
            if sent:
                step("capture de vérification envoyée", call("PATCH", "/v1/inAppPurchaseAppStoreReviewScreenshots/" + r["data"]["id"], {"data": {
                    "type": "inAppPurchaseAppStoreReviewScreenshots", "id": r["data"]["id"],
                    "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(blob).hexdigest()}}}))
                d = {}
                for _ in range(12):
                    time.sleep(5)
                    d = (call("GET", "/v2/inAppPurchases/%s/appStoreReviewScreenshot" % pid).get("data") or {}).get("attributes", {}).get("assetDeliveryState") or {}
                    if d.get("state") in ("COMPLETE", "FAILED"):
                        break
                print("       capture de vérification, verdict d'Apple :", d.get("state"),
                      "; ".join("%s %s" % (e.get("code"), e.get("description")) for e in d.get("errors") or []))

state = call("GET", "/v2/inAppPurchases/" + pid).get("data", {}).get("attributes", {}).get("state")
print("ÉTAT   ", state)
print("RESTE  le produit part à la vérification avec la première version de l'app (tools/release.py).")
