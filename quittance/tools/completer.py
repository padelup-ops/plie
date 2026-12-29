"""QUITTANCE : complète la fiche App Store, uniquement là où elle est vide. Ne soumet rien à Apple.

Un champ déjà rempli à la main est gardé tel quel, y compris les captures. Une seule exception, demandée par le propriétaire :
le lien vers les conditions d'utilisation, ajouté à la fin de la description s'il n'y est pas. Remplit, si c'est vide :
l'adresse d'assistance, les notes pour la vérification, les captures d'écran (quittance/store/fr), le nom public du groupe
d'abonnements, les pays où chacun est vendu (ceux de l'app), la capture de vérification de chaque abonnement (quittance/store/abonnement.png), la version de l'app à vérifier
(la dernière reçue par Apple).
Le journal du flux est public : aucune coordonnée n'y est écrite.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
"""
import glob
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.quittance"
LOCALE = "fr-FR"
HELP = "https://quittance-app.netlify.app/fr/assistance.html"
TERMS = "Conditions d'utilisation : https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
STORE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "store")
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
# Pour l'équipe d'Apple, en anglais : comment voir l'app et l'abonnement sans rien deviner.
NOTES = """No account or sign-in is needed. The app works offline and collects no data.

To create a rent receipt: complete the short setup with any names and amounts (landlord, home, tenant, rent, signature), then slide "Glisser : loyer reçu". The PDF receipt appears and can be shared.

The Quittance Pro offer appears after the first receipt. It is also in Settings (gear icon) > Abonnement, with Restore Purchases, the terms and the privacy policy. The free version allows 3 receipts for one home. Receipts for partial payments are free and unlimited.

Notifications are optional: they are off until the user turns on the monthly reminder in Settings (Pro)."""

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1100,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
problems = []


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            text = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in json.loads(text).get("errors", []))
        except ValueError:
            text = text[:300]
        return {"error": e.code, "detail": text}


def rows(path):
    """La liste demandée. Une lecture ratée arrête tout : on ne prend jamais une panne pour un champ vide."""
    r = call("GET", path)
    if "error" in r:
        sys.exit(f"ÉCHEC  lecture de {path.split('?')[0]} -> {r['error']} {r['detail']}")
    return r["data"]


def one(path):
    r = call("GET", path)
    if r.get("error") == 404:
        return None
    if "error" in r:
        sys.exit(f"ÉCHEC  lecture de {path} -> {r['error']} {r['detail']}")
    return r.get("data")


def done(label, r):
    if "error" in r:
        problems.append(label)
        print(f"ÉCHEC  {label} -> {r['error']} {r['detail']}")
        return False
    print("ok    ", label)
    return True


def upload(kind, path, relation):
    """Réserve l'image chez Apple, l'envoie par morceaux, puis confirme avec son empreinte."""
    data = open(path, "rb").read()
    r = call("POST", f"/v1/{kind}", {"data": {"type": kind, "relationships": relation,
                                              "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)}}})
    if "error" in r:
        return r
    ident = r["data"]["id"]
    try:
        for op in r["data"]["attributes"]["uploadOperations"]:
            urllib.request.urlopen(urllib.request.Request(
                op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                headers={h["name"]: h["value"] for h in op["requestHeaders"]}), timeout=120).read()
    except (urllib.error.URLError, OSError) as e:
        call("DELETE", f"/v1/{kind}/{ident}")  # seulement l'image réservée à l'instant
        return {"error": "transfert", "detail": str(e)[:120]}
    return call("PATCH", f"/v1/{kind}/{ident}", {"data": {"type": kind, "id": ident, "attributes": {
        "uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})


def online(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "quittance"}), timeout=20) as r:
            return r.status == 200 and b"Quittance" in r.read()
    except (urllib.error.URLError, OSError):
        return False


app = rows("/v1/apps?filter[bundleId]=" + BUNDLE)[0]["id"]
version = next((v for v in rows(f"/v1/apps/{app}/appStoreVersions?limit=10") if v["attributes"].get("appStoreState") in EDITABLE), None)
if not version:
    sys.exit("Aucune version modifiable : rien n'est changé.")
vid = version["id"]
print("VERSION", version["attributes"]["versionString"], version["attributes"]["appStoreState"])

# L'adresse d'assistance.
text = next(l for l in rows(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50") if l["attributes"]["locale"] == LOCALE)
if text["attributes"].get("supportUrl"):
    print("gardé  assistance :", text["attributes"]["supportUrl"])
elif not online(HELP):
    done("assistance", {"error": "page", "detail": "ne répond pas : " + HELP})
else:
    done("assistance écrite : " + HELP, call("PATCH", "/v1/appStoreVersionLocalizations/" + text["id"], {"data": {
        "type": "appStoreVersionLocalizations", "id": text["id"], "attributes": {"supportUrl": HELP}}}))

# Les conditions d'utilisation, qu'Apple exige dans la description d'une app à abonnement. Le reste du texte ne change pas.
before = text["attributes"].get("description") or ""
if not before or "/stdeula" in before:
    print("gardé  description")
elif len(before) + len(TERMS) + 2 > 4000:
    done("conditions d'utilisation", {"error": "longueur", "detail": "la description dépasserait 4000 caractères"})
else:
    after = before.rstrip() + "\n\n" + TERMS
    r = call("PATCH", "/v1/appStoreVersionLocalizations/" + text["id"], {"data": {
        "type": "appStoreVersionLocalizations", "id": text["id"], "attributes": {"description": after}}})
    if "error" not in r and one("/v1/appStoreVersionLocalizations/" + text["id"])["attributes"]["description"] != after:
        r = {"error": "relecture", "detail": "la description relue n'est pas celle attendue"}
    done("conditions d'utilisation ajoutées à la fin de la description", r)

# Les notes pour la vérification.
review = one(f"/v1/appStoreVersions/{vid}/appStoreReviewDetail")
if not review:
    print("       coordonnées pour la vérification absentes : à saisir à la main")
elif review["attributes"].get("notes"):
    print("gardé  notes pour la vérification")
else:
    done("notes pour la vérification", call("PATCH", "/v1/appStoreReviewDetails/" + review["id"], {"data": {
        "type": "appStoreReviewDetails", "id": review["id"], "attributes": {"notes": NOTES}}}))

# Les captures d'écran : seulement si la fiche n'en a aucune, dans aucun format.
sets = rows(f"/v1/appStoreVersionLocalizations/{text['id']}/appScreenshotSets?limit=50")
if any(rows(f"/v1/appScreenshotSets/{s['id']}/appScreenshots?limit=20") for s in sets):
    print("gardé  captures d'écran")
else:
    shots = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == "APP_IPHONE_67"), None)
    if not shots:
        r = call("POST", "/v1/appScreenshotSets", {"data": {
            "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": "APP_IPHONE_67"},
            "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": text["id"]}}}}})
        shots = r.get("data")
        if not shots:
            done("jeu de captures", r)
    for path in sorted(glob.glob(os.path.join(STORE, "fr", "*.png"))) if shots else []:
        done("capture " + os.path.basename(path), upload("appScreenshots", path, {
            "appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": shots["id"]}}}))
    # Apple vérifie chaque image après l'envoi.
    for _ in range(12 if shots else 0):
        states = [(x["attributes"]["fileName"], (x["attributes"].get("assetDeliveryState") or {})) for x in
                  rows(f"/v1/appScreenshotSets/{shots['id']}/appScreenshots?limit=20")]
        if all(s.get("state") in ("COMPLETE", "FAILED") for _, s in states):
            break
        time.sleep(8)
    for name, s in states if shots else []:
        if s.get("state") != "COMPLETE":
            done("capture " + name, {"error": s.get("state"), "detail": str(s.get("errors"))[:200]})

# Les abonnements : le nom public du groupe, les pays et la capture que l'équipe d'Apple regarde.
sold = call("GET", f"/v1/apps/{app}/appAvailabilityV2")
new_lands = (sold.get("data") or {}).get("attributes", {}).get("availableInNewTerritories", False)
lands = [x["relationships"]["territory"]["data"]["id"] for x in
         rows(f"/v2/appAvailabilities/{sold['data']['id']}/territoryAvailabilities?include=territory&limit=200")
         if x["attributes"].get("available")] if sold.get("data") else []
for group in rows(f"/v1/apps/{app}/subscriptionGroups?limit=10"):
    if rows(f"/v1/subscriptionGroups/{group['id']}/subscriptionGroupLocalizations"):
        print("gardé  nom du groupe d'abonnements")
    else:
        done("nom du groupe d'abonnements : Quittance Pro", call("POST", "/v1/subscriptionGroupLocalizations", {"data": {
            "type": "subscriptionGroupLocalizations", "attributes": {"locale": LOCALE, "name": "Quittance Pro"},
            "relationships": {"subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": group["id"]}}}}}))
    for s in rows(f"/v1/subscriptionGroups/{group['id']}/subscriptions?limit=20"):
        if one(f"/v1/subscriptions/{s['id']}/subscriptionAvailability"):
            print("gardé  pays de " + s["attributes"]["productId"])
        elif not lands:
            done("pays de " + s["attributes"]["productId"], {"error": "lecture", "detail": "les pays de l'app sont introuvables"})
        else:
            done(f"pays de {s['attributes']['productId']} : les {len(lands)} de l'app", call("POST", "/v1/subscriptionAvailabilities", {"data": {
                "type": "subscriptionAvailabilities", "attributes": {"availableInNewTerritories": new_lands}, "relationships": {
                    "subscription": {"data": {"type": "subscriptions", "id": s["id"]}},
                    "availableTerritories": {"data": [{"type": "territories", "id": x} for x in lands]}}}}))
        label = "capture de " + s["attributes"]["productId"]
        if one(f"/v1/subscriptions/{s['id']}/appStoreReviewScreenshot"):
            print("gardé ", label)
        elif not os.path.exists(os.path.join(STORE, "abonnement.png")):
            print("      ", label, ": l'image n'est pas encore dans le dépôt")
        else:
            done(label, upload("subscriptionAppStoreReviewScreenshots", os.path.join(STORE, "abonnement.png"), {
                "subscription": {"data": {"type": "subscriptions", "id": s["id"]}}}))

# La version à vérifier : la dernière qu'Apple a fini de traiter. Elles viennent toutes du flux TestFlight, la nouvelle remplace l'ancienne.
chosen = one(f"/v1/appStoreVersions/{vid}/build")
builds = rows(f"/v1/builds?filter[app]={app}&filter[preReleaseVersion.version]={version['attributes']['versionString']}"
              "&filter[processingState]=VALID&filter[expired]=false&sort=-uploadedDate&limit=1")
if not builds:
    print("       aucune version prête chez Apple pour l'instant")
elif chosen and chosen["id"] == builds[0]["id"]:
    print("gardé  version de l'app : build " + builds[0]["attributes"]["version"])
else:
    done("version choisie : build " + builds[0]["attributes"]["version"],
         call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": builds[0]["id"]}}))

print("\nÀ REVOIR :" if problems else "\nComplété.", ", ".join(problems))
sys.exit(1 if problems else 0)
