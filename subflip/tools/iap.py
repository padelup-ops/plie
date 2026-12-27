"""SUBFLIP : prépare l'achat intégré « Subflip Pro » sur App Store Connect.

Deux façons de le lancer (variable IAP_MODE) :
- check (par défaut) : regarde ce qui existe chez Apple et dit ce qu'il resterait à faire. Ne crée et ne
  change rien.
- create : crée ce qui manque — le produit (achat unique, non consommable), ses textes en anglais et en
  français, son prix (4,99 EUR en France par défaut, Apple calcule les équivalents ailleurs), sa disponibilité
  dans tous les pays et la capture d'écran demandée par l'équipe de vérification. Ne soumet rien : le produit
  reste en brouillon et part à la vérification avec la première version de l'app.
Relançable sans risque : chaque étape regarde d'abord ce qui existe.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID (celui d'Origamo, pour trouver le préfixe).
PRO_PRICE (facultatif) : le prix en euros. Donné, il remplace un prix déjà fixé ; absent, un prix déjà fixé
est laissé tel quel.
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
WRITE = (os.environ.get("IAP_MODE") or "check").strip().lower() == "create"
ASKED_PRICE = (os.environ.get("PRO_PRICE") or "").strip().replace(",", ".")
PRICE_EUR = ASKED_PRICE or "4.99"
NAME = "Subflip Pro"
# La feuille de Subflip Pro telle que l'app l'affiche sur un iPhone (1242 × 2688), faite par test/shots_test.dart.
SCREENSHOT = os.path.join(HERE, "..", "store", "iap-review.png")
TEXTS = {  # nom : 30 caractères au plus ; description : 45 au plus
    "en-US": (NAME, "Unlimited subscriptions and widgets."),
    "fr-FR": (NAME, "Abonnements illimités et widgets."),
}
for _same, _as in (("en-GB", "en-US"), ("en-AU", "en-US"), ("en-CA", "en-US"), ("fr-CA", "fr-FR")):
    TEXTS[_same] = TEXTS[_as]
REVIEW_NOTE = ("One-time purchase, not a subscription. The free version of Subflip holds 5 subscriptions; "
               "Subflip Pro removes that limit and unlocks the Home Screen widgets (without it, the widget shows "
               "an Unlock message that opens the purchase screen). Payment reminders and everything else are free. "
               "To reach the purchase screen: tap the (i) button at the top right, then Unlock on the Subflip Pro "
               "row. It also opens when you tap + with 5 subscriptions already added. "
               "The screen shows the Unlock button with the price, and Restore my purchase.")

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
problems = []
todo = []


def call(method, path, body=None):
    if not WRITE and method != "GET":
        raise RuntimeError("écriture en mode vérification : " + method + " " + path)
    req = urllib.request.Request(path if path.startswith("https://") else API + path, method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            detail = "; ".join("%s: %s" % (x.get("code"), x.get("detail")) for x in json.loads(text).get("errors", []))
        except ValueError:
            detail = text[:400]
        return {"error": e.code, "detail": detail}


def step(label, r):
    """Affiche le résultat d'une écriture et dit si elle a réussi."""
    ok = "error" not in r
    if not ok:
        problems.append(label)
    print(("ok     " if ok else "ÉCHEC  ") + label, "" if ok else "-> HTTP %s %s" % (r.get("error"), r.get("detail")))
    return ok


def write(label, method, path, body=None):
    """Une écriture chez Apple : faite en mode create, seulement annoncée en mode check. Rend la réponse, ou None."""
    if not WRITE:
        todo.append(label)
        print("à faire  " + label)
        return None
    r = call(method, path, body)
    return r if step(label, r) else None


def pages(path):
    """Toutes les lignes d'une liste d'Apple, page après page."""
    rows = []
    while path and len(rows) < 5000:
        r = call("GET", path)
        rows += r.get("data", [])
        path = (r.get("links") or {}).get("next")
    return rows


def rel(kind, ident):
    return {"data": {"type": kind, "id": ident}}


def same_price(a, b):
    try:
        return abs(float(a) - float(b)) < 0.001
    except (TypeError, ValueError):
        return False


for locale, (name, desc) in TEXTS.items():
    if len(name) > 30 or len(desc) > 45:
        sys.exit("ÉCHEC  texte trop long pour %s" % locale)
try:
    float(PRICE_EUR)
except ValueError:
    sys.exit("ÉCHEC  prix illisible : %r" % PRICE_EUR)

# La capture du dépôt. Apple refuse une image qui garde une couche de transparence, même entièrement opaque.
blob = open(SCREENSHOT, "rb").read() if os.path.exists(SCREENSHOT) else None
shot_flaw = None
if blob is None:
    shot_flaw = "absente du dépôt : " + os.path.relpath(SCREENSHOT, os.path.join(HERE, ".."))
elif blob[:8] == b"\x89PNG\r\n\x1a\n" and (blob[25] in (4, 6) or b"tRNS" in blob):
    shot_flaw = "à aplatir : elle garde une couche de transparence, qu'Apple refuse (voir store/README.md)"
    blob = None

base = os.environ["BUNDLE_ID"].rsplit(".", 1)[0]
app_bundle = base + "." + (os.environ.get("APP_SUFFIX") or "subflip")
product_id = app_bundle + ".pro"
print("PRODUIT", product_id)

# L'app demande ce produit par son identifiant : s'ils ne disent pas la même chose, l'achat ne s'afficherait jamais.
source = os.path.join(HERE, "..", "lib", "pro.dart")
if os.path.exists(source) and ("'%s'" % product_id) not in open(source, encoding="utf8").read():
    print("ÉCHEC  l'app (lib/pro.dart) ne demande pas le produit", product_id)
    sys.exit(1)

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
    # La note pour l'équipe de vérification suit ce que Subflip Pro apporte.
    if (iap["attributes"].get("reviewNote") or "") != REVIEW_NOTE:
        write("note de vérification mise à jour", "PATCH", "/v2/inAppPurchases/" + iap["id"], {"data": {
            "type": "inAppPurchases", "id": iap["id"], "attributes": {"reviewNote": REVIEW_NOTE}}})
else:
    r = write("produit créé (achat unique, non consommable, en brouillon)", "POST", "/v2/inAppPurchases", {"data": {
        "type": "inAppPurchases", "attributes": {
            "name": NAME, "productId": product_id, "inAppPurchaseType": "NON_CONSUMABLE",
            "familySharable": False, "reviewNote": REVIEW_NOTE}, "relationships": {"app": rel("apps", app)}}})
    if r is None and WRITE:
        print("À REVOIR : le produit n'a pas pu être créé.")
        sys.exit(1)
    if r is None:
        # Rien n'existe encore : on dit ce qui serait créé, sans rien créer.
        for label in ("textes : " + ", ".join(sorted(TEXTS)) + " (« %s » ; « %s »)" % (TEXTS["en-US"][1], TEXTS["fr-FR"][1]),
                      "prix %s EUR (France), équivalents ailleurs" % PRICE_EUR,
                      "disponible dans tous les pays",
                      "capture de vérification (présente dans le dépôt)"):
            if label.startswith("capture") and shot_flaw:
                print("ÉCHEC  capture de vérification " + shot_flaw)
                continue
            todo.append(label)
            print("à faire  " + label)
        print("BILAN  vérification seulement : rien n'a été créé. Le produit n'existe pas encore chez Apple."
              + (" À revoir : la capture." if shot_flaw else ""))
        sys.exit(0)
    iap = r["data"]
pid = iap["id"]

# 2. les textes : créés s'ils manquent, corrigés s'ils diffèrent
have = {loc["attributes"]["locale"]: loc
        for loc in call("GET", "/v2/inAppPurchases/%s/inAppPurchaseLocalizations?limit=50" % pid).get("data", [])}
untouched = 0
for locale, (name, desc) in TEXTS.items():
    old = have.get(locale)
    if old is None:
        write("texte " + locale, "POST", "/v1/inAppPurchaseLocalizations", {"data": {
            "type": "inAppPurchaseLocalizations", "attributes": {"locale": locale, "name": name, "description": desc},
            "relationships": {"inAppPurchaseV2": rel("inAppPurchases", pid)}}})
    elif (old["attributes"].get("name"), old["attributes"].get("description")) != (name, desc):
        write("texte %s corrigé" % locale, "PATCH", "/v1/inAppPurchaseLocalizations/" + old["id"], {"data": {
            "type": "inAppPurchaseLocalizations", "id": old["id"], "attributes": {"name": name, "description": desc}}})
    else:
        untouched += 1
if untouched:
    print("ok     textes déjà là :", untouched, "langues")

# 3. le prix : on cherche le palier demandé en France ; Apple calcule les autres pays
def current_price():
    """Le prix en France déjà fixé chez Apple, ou None s'il n'y en a pas (ou s'il ne se lit pas)."""
    r = call("GET", "/v1/inAppPurchasePriceSchedules/%s/manualPrices?include=inAppPurchasePricePoint&limit=50" % pid)
    points = [x for x in r.get("included", []) if x.get("type") == "inAppPurchasePricePoints"]
    return points[0]["attributes"].get("customerPrice") if points else None


sched = call("GET", "/v2/inAppPurchases/%s/iapPriceSchedule?include=manualPrices" % pid)
has_price = bool(sched.get("included"))
now = current_price() if has_price else None
if has_price and (not ASKED_PRICE or same_price(now, PRICE_EUR)):
    print("ok     prix déjà fixé :", (now + " EUR en France") if now else "(montant non lu)")
else:
    points = pages("/v2/inAppPurchases/%s/pricePoints?filter[territory]=FRA&limit=200" % pid)
    point = next((p["id"] for p in points if same_price(p["attributes"].get("customerPrice"), PRICE_EUR)), None)
    if not point:
        problems.append("prix")
        print("ÉCHEC  palier de prix %s EUR introuvable (%d paliers lus)" % (PRICE_EUR, len(points)))
    else:
        label = "prix %s EUR (France), équivalents ailleurs" % PRICE_EUR
        if has_price:
            label = "prix changé : %s EUR (France) au lieu de %s" % (PRICE_EUR, now or "l'ancien")
        write(label, "POST", "/v1/inAppPurchasePriceSchedules", {
            "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
                "inAppPurchase": rel("inAppPurchases", pid), "baseTerritory": rel("territories", "FRA"),
                "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${prix}"}]}}},
            "included": [{"type": "inAppPurchasePrices", "id": "${prix}", "attributes": {"startDate": None}, "relationships": {
                "inAppPurchaseV2": rel("inAppPurchases", pid), "inAppPurchasePricePoint": rel("inAppPurchasePricePoints", point)}}]})

# 4. la disponibilité : tous les pays, et les nouveaux à venir
avail = call("GET", "/v2/inAppPurchases/%s/inAppPurchaseAvailability" % pid)
if avail.get("data"):
    print("ok     disponibilité déjà réglée")
else:
    lands = [t["id"] for t in pages("/v1/territories?limit=200")]
    write("disponible dans %d pays" % len(lands), "POST", "/v1/inAppPurchaseAvailabilities", {"data": {
        "type": "inAppPurchaseAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
            "inAppPurchase": rel("inAppPurchases", pid),
            "availableTerritories": {"data": [{"type": "territories", "id": t} for t in lands]}}}})

# 5. la capture pour l'équipe de vérification : remplacée si Apple ne l'a pas acceptée ou si le fichier a changé
shot = call("GET", "/v2/inAppPurchases/%s/appStoreReviewScreenshot" % pid).get("data")
if shot_flaw:
    problems.append("capture")
    print("ÉCHEC  capture de vérification " + shot_flaw)
if shot:
    at = shot["attributes"]
    delivery = at.get("assetDeliveryState") or {}
    same = blob is not None and at.get("sourceFileChecksum") == hashlib.md5(blob).hexdigest()
    print("       capture de vérification chez Apple :", delivery.get("state"),
          "| identique au dépôt" if same else "| différente du dépôt")
    if blob is not None and (not same or delivery.get("state") not in ("COMPLETE", "UPLOAD_COMPLETE")):
        write("ancienne capture de vérification retirée", "DELETE",
              "/v1/inAppPurchaseAppStoreReviewScreenshots/" + shot["id"])
        shot = None
    else:
        print("ok     capture de vérification gardée")
if not shot and blob is not None:
    r = write("capture de vérification envoyée (%d octets)" % len(blob), "POST",
              "/v1/inAppPurchaseAppStoreReviewScreenshots", {"data": {
                  "type": "inAppPurchaseAppStoreReviewScreenshots",
                  "attributes": {"fileName": os.path.basename(SCREENSHOT), "fileSize": len(blob)},
                  "relationships": {"inAppPurchaseV2": rel("inAppPurchases", pid)}}})
    if r is not None:
        sent = True
        for op in r["data"]["attributes"].get("uploadOperations") or []:
            part = blob[op["offset"]:op["offset"] + op["length"]]
            req = urllib.request.Request(op["url"], method=op["method"], data=part,
                                         headers={h["name"]: h["value"] for h in op.get("requestHeaders") or []})
            try:
                urllib.request.urlopen(req).read()
            except urllib.error.HTTPError as e:
                sent = False
                problems.append("envoi de la capture")
                print("ÉCHEC  envoi de la capture :", e.code)
        if sent:
            step("capture de vérification confirmée",
                 call("PATCH", "/v1/inAppPurchaseAppStoreReviewScreenshots/" + r["data"]["id"], {"data": {
                     "type": "inAppPurchaseAppStoreReviewScreenshots", "id": r["data"]["id"],
                     "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(blob).hexdigest()}}}))
            d = {}
            for _ in range(12):
                time.sleep(5)
                d = (call("GET", "/v2/inAppPurchases/%s/appStoreReviewScreenshot" % pid).get("data") or {}).get(
                    "attributes", {}).get("assetDeliveryState") or {}
                if d.get("state") in ("COMPLETE", "FAILED"):
                    break
            print("       capture de vérification, verdict d'Apple :", d.get("state"),
                  "; ".join("%s %s" % (e.get("code"), e.get("description")) for e in d.get("errors") or []))
            if d.get("state") == "FAILED":
                problems.append("capture refusée par Apple")

state = call("GET", "/v2/inAppPurchases/" + pid).get("data", {}).get("attributes", {}).get("state")
print("ÉTAT   ", state)
print("RESTE  le produit part à la vérification d'Apple avec la première version de l'app.")
if problems:
    print("BILAN  à revoir : " + ", ".join(problems))
elif not WRITE:
    print("BILAN  vérification seulement : rien n'a été changé." + (" Reste à faire : %d étape(s)." % len(todo) if todo else " Tout est en place."))
else:
    print("BILAN  ok")
