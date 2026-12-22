"""LUMEN CLASH : prépare l'achat intégré « Pass Arène » sur App Store Connect.

Crée, s'ils manquent : le produit (non consommable, partage familial), ses textes dans chaque langue de la fiche,
son prix (4,99 EUR en France, équivalents ailleurs), sa disponibilité dans tous les pays et la capture
d'écran demandée par l'équipe de vérification. Ne soumet rien : le produit reste en brouillon.
Relançable sans risque : chaque étape regarde d'abord ce qui existe.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID (celui d'Origamo, pour trouver le préfixe).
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
PRICE_EUR = "4.99"
HERE = os.path.dirname(os.path.abspath(__file__))
# La feuille du Pass Arène telle qu'elle s'affiche dans l'app, à une taille d'écran d'iPhone (1242 × 2688).
SCREENSHOT = os.path.join(HERE, "..", "store", "iap-review.png")
TEXTS = {  # nom : 30 caractères au plus ; description : 45 au plus
    "fr-FR": ("Pass Arène", "8 blasters, 12 joueurs, tous les modes."),
    "en-US": ("Arena Pass", "8 blasters, 12 players, every mode."),
    "es-ES": ("Pase Arena", "8 blásteres, 12 jugadores, todos los modos."),
    "de-DE": ("Arena-Pass", "8 Blaster, 12 Spieler, alle Modi."),
    "ru": ("Пропуск Арены", "8 бластеров, 12 игроков, все режимы."),
    "ar-SA": ("تذكرة الساحة", "8 بلاسترات، 12 لاعبًا، كل الأطوار."),
    "ja": ("アリーナパス", "ブラスター8種、最大12人、全モード解放。"),
    "zh-Hans": ("竞技场通行证", "8 把爆能枪、12 人对局、全部模式。"),
    "zh-Hant": ("競技場通行證", "8 把爆能槍、12 人對局、全部模式。"),
    "ko": ("아레나 패스", "블래스터 8종, 12인 경기, 모든 모드."),
}
for _same, _as in (("fr-CA", "fr-FR"), ("en-GB", "en-US"), ("en-AU", "en-US"), ("en-CA", "en-US"), ("es-MX", "es-ES")):
    TEXTS[_same] = TEXTS[_as]
REVIEW_NOTE = ("One-time unlock. Free tier: solo, 2-player duels, blasters Pulse and Scatter. "
               "To reach the paywall: on the home screen tap a blaster tagged PASS, then the yellow Unlock bar. "
               "The Pass unlocks all 8 blasters, 3-12 player matches and the Teams, Co-op and Sentinel modes. "
               "If the host of a match owns the Pass, guests play with everything for free.")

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

base = os.environ["BUNDLE_ID"].rsplit(".", 1)[0]
app_bundle = base + "." + (os.environ.get("APP_SUFFIX") or "lumenclash")
product_id = app_bundle + ".pass"
print("PRODUIT", product_id)

apps = call("GET", "/v1/apps?filter[bundleId]=" + app_bundle).get("data", [])
if not apps:
    print("FICHE  absente : crée d'abord la fiche de l'app sur App Store Connect, puis relance.")
    sys.exit(0)
app = apps[0]["id"]

# 1. le produit
found = call("GET", "/v1/apps/%s/inAppPurchasesV2?filter[productId]=%s&limit=50" % (app, product_id)).get("data", [])
if found:
    iap = found[0]
    print("ok     produit déjà là, état :", iap["attributes"].get("state"))
else:
    r = call("POST", "/v2/inAppPurchases", {"data": {"type": "inAppPurchases", "attributes": {
        "name": "Pass Arène", "productId": product_id, "inAppPurchaseType": "NON_CONSUMABLE",
        "familySharable": True, "reviewNote": REVIEW_NOTE}, "relationships": {"app": rel("apps", app)}}})
    if not step("produit créé (non consommable, partage familial)", r):
        sys.exit(0)
    iap = r["data"]
pid = iap["id"]

# 2. les textes
have = {loc["attributes"]["locale"] for loc in call("GET", "/v2/inAppPurchases/%s/inAppPurchaseLocalizations?limit=50" % pid).get("data", [])}
for locale, (name, desc) in TEXTS.items():
    if locale in have:
        continue
    step("texte " + locale, call("POST", "/v1/inAppPurchaseLocalizations", {"data": {
        "type": "inAppPurchaseLocalizations", "attributes": {"locale": locale, "name": name, "description": desc},
        "relationships": {"inAppPurchaseV2": rel("inAppPurchases", pid)}}}))
if have >= set(TEXTS):
    print("ok     textes déjà là :", len(have), "langues")

# 3. le prix : on cherche le palier à 4,99 EUR en France ; Apple calcule les autres pays
sched = call("GET", "/v2/inAppPurchases/%s/iapPriceSchedule?include=manualPrices" % pid)
if sched.get("included"):
    print("ok     prix déjà fixé")
else:
    points = call("GET", "/v2/inAppPurchases/%s/pricePoints?filter[territory]=FRA&limit=200" % pid).get("data", [])
    point = next((p["id"] for p in points if p["attributes"].get("customerPrice") in (PRICE_EUR, PRICE_EUR + "0")), None)
    if not point:
        print("ÉCHEC  palier de prix %s EUR introuvable (%d paliers lus)" % (PRICE_EUR, len(points)))
    else:
        step("prix %s EUR (France), équivalents ailleurs" % PRICE_EUR, call("POST", "/v1/inAppPurchasePriceSchedules", {
            "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
                "inAppPurchase": rel("inAppPurchases", pid), "baseTerritory": rel("territories", "FRA"),
                "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${prix}"}]}}},
            "included": [{"type": "inAppPurchasePrices", "id": "${prix}", "attributes": {"startDate": None}, "relationships": {
                "inAppPurchaseV2": rel("inAppPurchases", pid), "inAppPurchasePricePoint": rel("inAppPurchasePricePoints", point)}}]}))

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

# 5. la capture d'écran pour l'équipe de vérification : remplacée si Apple ne l'a pas acceptée ou si le fichier a changé
shot = call("GET", "/v2/inAppPurchases/%s/appStoreReviewScreenshot" % pid).get("data")
blob = open(SCREENSHOT, "rb").read() if os.path.exists(SCREENSHOT) else None
if shot:
    at = shot["attributes"]
    delivery = at.get("assetDeliveryState") or {}
    same = blob is not None and at.get("sourceFileChecksum") == hashlib.md5(blob).hexdigest()
    print("       capture de vérification chez Apple :", delivery.get("state"), "| %s × %s" % (at.get("imageAsset", {}).get("width"), at.get("imageAsset", {}).get("height")),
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
