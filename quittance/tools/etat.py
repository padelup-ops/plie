"""QUITTANCE : lit la fiche App Store et dit ce qui manque avant la vérification d'Apple. Ne modifie rien.

Le journal du flux est public : les coordonnées pour la vérification sont dites « renseignées » ou « vides », jamais écrites.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.quittance"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
missing = []


def get(path):
    try:
        with urllib.request.urlopen(urllib.request.Request(API + path, headers={"Authorization": "Bearer " + token})) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        return {"erreur": e.code, "data": [], "detail": e.read().decode()[:200]}


def rows(path):
    r = get(path)
    if "erreur" in r and r["erreur"] != 404:
        print("  lecture impossible", r["erreur"], path.split("?")[0], r["detail"][:160])
    return r.get("data") or []


def field(label, value, need=True, show=True):
    if value in (None, "", []):
        print("  %-28s VIDE" % label)
        if need:
            missing.append(label)
    else:
        print("  %-28s %s" % (label, value if show else "renseigné"))


apps = rows("/v1/apps?filter[bundleId]=" + BUNDLE)
if not apps:
    sys.exit("FICHE absente")
app, a = apps[0]["id"], apps[0]["attributes"]
print("APP", app, "|", a.get("name"), "|", a.get("sku"), "|", a.get("primaryLocale"))
field("droits sur le contenu", a.get("contentRightsDeclaration"))

for info in rows("/v1/apps/%s/appInfos?limit=10" % app):
    print("INFORMATIONS", info["attributes"].get("state") or info["attributes"].get("appStoreState"), "| âge", info["attributes"].get("appStoreAgeRating"))
    for kind in ("primaryCategory", "secondaryCategory"):
        category = get("/v1/appInfos/%s/%s" % (info["id"], kind)).get("data")
        field("catégorie " + kind[:-8], category and category["id"], need=kind == "primaryCategory")
    rating = (get("/v1/appInfos/%s/ageRatingDeclaration" % info["id"]).get("data") or {}).get("attributes") or {}
    empty = sorted(k for k, v in rating.items() if v is None)
    print("  questionnaire d'âge          %d réponses, sans réponse : %s" % (len(rating) - len(empty), ", ".join(empty) or "aucune"))
    for loc in rows("/v1/appInfos/%s/appInfoLocalizations?limit=50" % info["id"]):
        l = loc["attributes"]
        print(" LANGUE", l.get("locale"))
        field("nom", l.get("name"))
        field("sous-titre", l.get("subtitle"), need=False)
        field("confidentialité", l.get("privacyPolicyUrl"))

for v in rows("/v1/apps/%s/appStoreVersions?limit=5" % app):
    at = v["attributes"]
    print("VERSION", at.get("versionString"), at.get("appStoreState"), "| sortie", at.get("releaseType"))
    field("copyright", at.get("copyright"), show=False)
    build = get("/v1/appStoreVersions/%s/build" % v["id"]).get("data")
    field("build choisi", build and build["attributes"].get("version"))
    review = (get("/v1/appStoreVersions/%s/appStoreReviewDetail" % v["id"]).get("data") or {}).get("attributes") or {}
    for key, label in (("contactFirstName", "prénom"), ("contactLastName", "nom"), ("contactPhone", "téléphone"), ("contactEmail", "e-mail")):
        field("vérification, " + label, review.get(key), show=False)
    field("vérification, notes", review.get("notes"), need=False)
    print("  compte de démonstration     ", review.get("demoAccountRequired"))
    for loc in rows("/v1/appStoreVersions/%s/appStoreVersionLocalizations?limit=50" % v["id"]):
        l = loc["attributes"]
        print(" LANGUE", l.get("locale"))
        field("mots-clés", l.get("keywords"))
        field("texte promotionnel", l.get("promotionalText"), need=False)
        field("assistance", l.get("supportUrl"))
        field("site", l.get("marketingUrl"), need=False)
        field("description", l.get("description"))
        sets = rows("/v1/appStoreVersionLocalizations/%s/appScreenshotSets?limit=50" % loc["id"])
        for s in sets:
            shots = rows("/v1/appScreenshotSets/%s/appScreenshots?limit=20" % s["id"])
            print("  captures %-20s %d : %s" % (s["attributes"]["screenshotDisplayType"], len(shots), ", ".join(x["attributes"]["fileName"] for x in shots)))
        if not sets:
            field("captures d'écran", None)

for group in rows("/v1/apps/%s/subscriptionGroups?limit=10" % app):
    names = ["%s : %s" % (l["attributes"]["locale"], l["attributes"]["name"]) for l in rows("/v1/subscriptionGroups/%s/subscriptionGroupLocalizations" % group["id"])]
    print("ABONNEMENTS", group["attributes"].get("referenceName"), "|", "; ".join(names) or "nom du groupe VIDE")
    for s in rows("/v1/subscriptionGroups/%s/subscriptions?limit=20" % group["id"]):
        sa = s["attributes"]
        print(" ", sa.get("productId"), "|", sa.get("state"), "|", sa.get("subscriptionPeriod"), "| niveau", sa.get("groupLevel"))
        for l in rows("/v1/subscriptions/%s/subscriptionLocalizations" % s["id"]):
            print("    texte", l["attributes"]["locale"], "|", l["attributes"].get("name"), "|", l["attributes"].get("description"))
        prices = get("/v1/subscriptions/%s/prices?filter[territory]=FRA&include=subscriptionPricePoint&limit=5" % s["id"])
        print("    prix en France", [p["attributes"].get("customerPrice") for p in prices.get("included", [])])
        offers = rows("/v1/subscriptions/%s/introductoryOffers?limit=200" % s["id"])
        print("    offres de découverte", len(offers), sorted({(o["attributes"].get("offerMode"), o["attributes"].get("duration")) for o in offers}))
        where = get("/v1/subscriptions/%s/subscriptionAvailability?include=availableTerritories&limit[availableTerritories]=50" % s["id"])
        listed = get("/v1/subscriptions/%s/prices?limit=1" % s["id"]).get("meta", {}).get("paging", {}).get("total")
        lands = ((where.get("data") or {}).get("relationships", {}).get("availableTerritories", {}).get("meta") or {}).get("paging", {}).get("total")
        print("    pays", lands if where.get("data") else "VIDE", "| prix réglés", listed)
        if not where.get("data"):
            missing.append("pays de " + sa.get("productId", ""))
        shot = get("/v1/subscriptions/%s/appStoreReviewScreenshot" % s["id"]).get("data")
        print("    capture pour la vérification", ((shot["attributes"].get("assetDeliveryState") or {}).get("state") or "là") if shot else "VIDE")
        if not shot:
            missing.append("capture de " + sa.get("productId", ""))

free = get("/v1/apps/%s/appPriceSchedule?include=manualPrices,baseTerritory" % app)
print("PRIX DE L'APP", "réglé" if free.get("data") else "VIDE")
if not free.get("data"):
    missing.append("prix de l'app")
where = get("/v2/appAvailabilities/%s/territoryAvailabilities?limit=200" % app)
print("PAYS", sum(1 for t in where.get("data", []) if t["attributes"].get("available")))
builds = rows("/v1/builds?filter[app]=%s&sort=-uploadedDate&limit=5" % app)
print("BUILDS", ", ".join("%s (%s)" % (b["attributes"]["version"], b["attributes"]["processingState"]) for b in builds) or "aucun")
print("\nIL MANQUE :", ", ".join(missing) or "rien de ce que cet outil sait lire")
