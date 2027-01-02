"""FOLDNAVY : complète l'achat intégré « Pass FoldNavy » sur App Store Connect.

L'achat a été créé à la main, avec ses textes et son prix : ils sont lus, jamais modifiés. Ce script ajoute ce
qui manque encore, sans toucher à ce qui est déjà là :
  - la disponibilité : tous les pays, et les nouveaux à venir ;
  - la note pour l'équipe de vérification (tools/listing.py), si le champ est vide ;
  - la capture demandée par l'équipe de vérification (foldnavy/store/iap-review.png), remplacée si Apple ne l'a
    pas acceptée ou si le fichier du dépôt a changé.
Il ne soumet rien : l'achat part à la vérification avec la première version de l'app (tools/release.py).
Relançable sans risque. (Repris de savegif/tools/iap.py.)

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
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from listing import IAP_REVIEW_NOTE  # noqa: E402

BUNDLE = "com.padelup.duonavy"      # l'identifiant de la fiche, créée avant que le jeu ne prenne son nom
# Le même identifiant que dans l'app (FoldNavy/Shop.swift).
PRODUCT = BUNDLE + ".pass"
# L'écran du Pass tel qu'il s'affiche dans l'app, à une taille d'écran d'iPhone (1290 × 2796).
SCREENSHOT = os.path.join(HERE, "..", "store", "iap-review.png")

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


def delivery_text(d):
    return "; ".join("%s %s" % (e.get("code"), e.get("description")) for e in d.get("errors") or [])


print("PRODUIT", PRODUCT)
apps = call("GET", "/v1/apps?filter[bundleId]=" + BUNDLE).get("data", [])
if not apps:
    print("FICHE  absente : crée d'abord la fiche de l'app sur App Store Connect, puis relance.")
    sys.exit(1)
app = apps[0]["id"]

found = call("GET", "/v1/apps/%s/inAppPurchasesV2?filter[productId]=%s&limit=50" % (app, PRODUCT)).get("data", [])
if not found:
    print("ÉCHEC  achat absent : crée l'achat non consommable", PRODUCT, "sur App Store Connect, puis relance.")
    sys.exit(1)
iap = found[0]
pid = iap["id"]
print("       état avant :", iap["attributes"].get("state"), "| type", iap["attributes"].get("inAppPurchaseType"))

# Ce qui a été saisi à la main : lu, jamais modifié.
locales = sorted(loc["attributes"]["locale"]
                 for loc in call("GET", "/v2/inAppPurchases/%s/inAppPurchaseLocalizations?limit=50" % pid).get("data", []))
print("       textes :", ", ".join(locales) or "aucun")
sched = call("GET", "/v2/inAppPurchases/%s/iapPriceSchedule?include=manualPrices" % pid)
print("       prix :", "fixé" if sched.get("included") else "pas encore fixé")
failed = False

# La disponibilité : tous les pays, et les nouveaux à venir. Une disponibilité déjà réglée à la main est gardée.
avail = call("GET", "/v2/inAppPurchases/%s/inAppPurchaseAvailability" % pid)
if avail.get("data"):
    print("ok     disponibilité par pays déjà réglée, gardée")
else:
    lands, url = [], "/v1/territories?limit=200"
    while url:
        page = call("GET", url)
        lands += [t["id"] for t in page.get("data", [])]
        url = (page.get("links", {}).get("next") or "").replace(API, "") or None
    if not lands:
        failed = True
        print("ÉCHEC  liste des pays illisible")
    else:
        failed = not step("disponible dans %d pays, et dans les nouveaux à venir" % len(lands), call(
            "POST", "/v1/inAppPurchaseAvailabilities", {"data": {
                "type": "inAppPurchaseAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
                    "inAppPurchase": {"data": {"type": "inAppPurchases", "id": pid}},
                    "availableTerritories": {"data": [{"type": "territories", "id": t} for t in lands]}}}}))

# La note pour l'équipe de vérification : écrite seulement si le champ est vide.
if (iap["attributes"].get("reviewNote") or "").strip():
    print("ok     note pour la vérification déjà saisie, gardée")
else:
    failed = not step("note pour la vérification", call("PATCH", "/v2/inAppPurchases/" + pid, {"data": {
        "type": "inAppPurchases", "id": pid, "attributes": {"reviewNote": IAP_REVIEW_NOTE}}})) or failed

# La capture d'écran pour l'équipe de vérification.
if not os.path.exists(SCREENSHOT):
    print("ÉCHEC  capture absente du dépôt :", os.path.relpath(SCREENSHOT, os.path.join(HERE, "..")))
    sys.exit(1)
blob = open(SCREENSHOT, "rb").read()
checksum = hashlib.md5(blob).hexdigest()
upload_failed = False
shot = call("GET", "/v2/inAppPurchases/%s/appStoreReviewScreenshot" % pid).get("data")
if shot:
    at = shot["attributes"]
    delivery = at.get("assetDeliveryState") or {}
    same = at.get("sourceFileChecksum") == checksum
    print("       capture déjà chez Apple :", delivery.get("state"),
          "| identique au dépôt" if same else "| différente du dépôt", "|", delivery_text(delivery))
    if same and delivery.get("state") in ("COMPLETE", "UPLOAD_COMPLETE"):
        print("ok     capture de vérification gardée")
    elif step("ancienne capture de vérification retirée", call("DELETE", "/v1/inAppPurchaseAppStoreReviewScreenshots/" + shot["id"])):
        shot = None
    else:
        upload_failed = True
if not shot and not upload_failed:
    r = call("POST", "/v1/inAppPurchaseAppStoreReviewScreenshots", {"data": {
        "type": "inAppPurchaseAppStoreReviewScreenshots",
        "attributes": {"fileName": os.path.basename(SCREENSHOT), "fileSize": len(blob)},
        "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": pid}}}}})
    upload_failed = not step("capture de vérification réservée (%d octets)" % len(blob), r)
    if not upload_failed:
        for op in r["data"]["attributes"].get("uploadOperations") or []:
            part = blob[op["offset"]:op["offset"] + op["length"]]
            req = urllib.request.Request(op["url"], method=op["method"], data=part,
                                         headers={h["name"]: h["value"] for h in op.get("requestHeaders") or []})
            try:
                urllib.request.urlopen(req).read()
            except urllib.error.HTTPError as e:
                upload_failed = True
                print("ÉCHEC  envoi de la capture :", e.code)
    if not upload_failed:
        upload_failed = not step("capture de vérification envoyée", call(
            "PATCH", "/v1/inAppPurchaseAppStoreReviewScreenshots/" + r["data"]["id"], {"data": {
                "type": "inAppPurchaseAppStoreReviewScreenshots", "id": r["data"]["id"],
                "attributes": {"uploaded": True, "sourceFileChecksum": checksum}}}))
    if not upload_failed:
        d = {}
        for _ in range(12):
            time.sleep(5)
            d = ((call("GET", "/v2/inAppPurchases/%s/appStoreReviewScreenshot" % pid).get("data") or {})
                 .get("attributes", {}).get("assetDeliveryState") or {})
            if d.get("state") in ("COMPLETE", "FAILED"):
                break
        print("       verdict d'Apple sur la capture :", d.get("state"), delivery_text(d))
        upload_failed = d.get("state") == "FAILED"

state = call("GET", "/v2/inAppPurchases/" + pid).get("data", {}).get("attributes", {}).get("state")
print("ÉTAT   ", state)
print("RESTE  l'achat part à la vérification avec la première version de l'app.")
sys.exit(1 if failed or upload_failed else 0)
