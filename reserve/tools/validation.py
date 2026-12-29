"""RÉSERVE : envoie une version à la validation d'Apple, avec ses deux abonnements.

Lit store/validation.json : {"build": "2", "envoyer": false}
    "envoyer": false   relit seulement tout ce qu'Apple demandera ; rien n'est modifié
    "envoyer": true    refait ce contrôle puis, s'il ne manque rien, joint le build et envoie la demande

Ne change ni textes, ni prix, ni captures. Le journal est public : coordonnées et note pour Apple n'y sont pas écrites.
"""
import json
import os
import sys
import time

from asc import APPLE_ID, call

HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "..", "store", "validation.json"), encoding="utf-8") as file:
    PLAN = json.load(file)
PRODUCTS = {"com.padelup.reserve.pro.monthly": "3.99", "com.padelup.reserve.pro.yearly": "24.99"}
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
EULA = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
missing = []


def read(path, optional=False):
    answer = call("GET", path)
    if "error" in answer:
        if optional:
            return None
        sys.exit(f"ÉCHEC  lecture de {path.split('?')[0]} : {answer['error']} {answer['detail'][:300]}")
    return answer.get("data")


def check(good, what, more=""):
    print("ok    " if good else "RESTE ", what, more)
    if not good:
        missing.append(what)


def ask(what, method, path, body):
    answer = call(method, path, body)
    if "error" in answer:
        sys.exit(f"ÉCHEC  {what} : {answer['error']} {answer['detail'][:1500]}\nPAS ENVOYÉ")
    print("ok    ", what)
    return answer.get("data")


def item(submission, relation, kind, identifier, what):
    ask(what, "POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": submission}},
        relation: {"data": {"type": kind, "id": identifier}}}}})


# ---------------------------------------------------------------- contrôle
versions = read(f"/v1/apps/{APPLE_ID}/appStoreVersions?filter[platform]=IOS&limit=5")
print("VERSIONS", [(v["attributes"]["versionString"], v["attributes"]["appStoreState"]) for v in versions])
version = next((v for v in versions if v["attributes"]["appStoreState"] in EDITABLE), None)
if not version:
    sys.exit("RESTE  aucune version modifiable : rien à envoyer, ou déjà chez Apple")
a = version["attributes"]
print("       sortie :", a.get("releaseType"))
check(a.get("copyright"), "copyright")

builds = read(f"/v1/builds?filter[app]={APPLE_ID}&filter[version]={PLAN['build']}&limit=2")
build = next((b for b in builds if b["attributes"].get("processingState") == "VALID" and not b["attributes"].get("expired")), None)
check(build, f"build {PLAN['build']} prêt")
if build:
    print("       chiffrement à déclarer :", build["attributes"].get("usesNonExemptEncryption"))
joined = read(f"/v1/appStoreVersions/{version['id']}/build", optional=True)
print("       build joint à la version :", joined["attributes"]["version"] if joined else "aucun")

app = read(f"/v1/apps/{APPLE_ID}")
check(app["attributes"].get("contentRightsDeclaration"), "droits sur le contenu", app["attributes"].get("contentRightsDeclaration"))
info = next(i for i in read(f"/v1/apps/{APPLE_ID}/appInfos?limit=5") if i["attributes"].get("state") != "READY_FOR_DISTRIBUTION")
category = read(f"/v1/appInfos/{info['id']}/primaryCategory", optional=True)
check(category, "catégorie", category and category["id"])
check(info["attributes"].get("appStoreAgeRating"), "âge", info["attributes"].get("appStoreAgeRating"))
for text in read(f"/v1/appInfos/{info['id']}/appInfoLocalizations?limit=20"):
    t = text["attributes"]
    check(t.get("privacyPolicyUrl"), f"{t['locale']} : confidentialité")
    print("       sous-titre :", t.get("subtitle") or "aucun")
for text in read(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=20"):
    t = text["attributes"]
    description = t.get("description") or ""
    check(description, f"{t['locale']} : description", f"{len(description)} caractères")
    check(EULA in description, f"{t['locale']} : lien du contrat de licence")
    check(t.get("supportUrl"), f"{t['locale']} : assistance")
    check(t.get("keywords"), f"{t['locale']} : mots-clés")
    sets = read(f"/v1/appStoreVersionLocalizations/{text['id']}/appScreenshotSets?limit=20")
    count = sum(len(read(f"/v1/appScreenshotSets/{s['id']}/appScreenshots?limit=20")) for s in sets)
    check(count, f"{t['locale']} : captures", count)
    print("       ---- description\n" + "\n".join("       " + line for line in description.splitlines()) + "\n       ----")

detail = (read(f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail", optional=True) or {}).get("attributes", {})
for key, name in (("contactFirstName", "prénom"), ("contactLastName", "nom"), ("contactPhone", "téléphone"), ("contactEmail", "e-mail")):
    check(detail.get(key), f"contact pour la vérification : {name}")
check(detail.get("notes"), "note pour la vérification", f"{len(detail.get('notes') or '')} caractères")
check(not detail.get("demoAccountRequired"), "aucun compte de démonstration demandé")

availability = read(f"/v1/apps/{APPLE_ID}/appAvailabilityV2", optional=True)
places = []
if availability:
    answer = call("GET", f"/v2/appAvailabilities/{availability['id']}/territoryAvailabilities?limit=200&include=territory")
    places = [p["relationships"]["territory"]["data"]["id"] for p in answer.get("data", []) if p["attributes"].get("available")]
check("FRA" in places, "vendue en France", f"({len(places)} pays)")

to_join = []
groups = read(f"/v1/apps/{APPLE_ID}/subscriptionGroups?limit=10")
check(len(groups) == 1, "un seul groupe d'abonnements")
for group in groups:
    names = [t["attributes"]["name"] for t in read(f"/v1/subscriptionGroups/{group['id']}/subscriptionGroupLocalizations?limit=20")]
    check(names, "nom du groupe", names)
    plans = {p["attributes"]["productId"]: p for p in read(f"/v1/subscriptionGroups/{group['id']}/subscriptions?limit=20")}
    check(set(plans) == set(PRODUCTS), "les deux abonnements", sorted(plans))
    for product, plan in sorted(plans.items()):
        check(plan["attributes"]["state"] in ("READY_TO_SUBMIT", "WAITING_FOR_REVIEW", "APPROVED"), product, plan["attributes"]["state"])
        answer = call("GET", f"/v1/subscriptions/{plan['id']}/prices?filter[territory]=FRA&include=subscriptionPricePoint&limit=10")
        prices = [i["attributes"]["customerPrice"] for i in answer.get("included", []) if i["type"] == "subscriptionPricePoints"]
        check(PRODUCTS.get(product) in prices, f"{product} : prix en France", prices)
        found = read(f"/v1/subscriptions/{plan['id']}/versions?limit=20")
        newest = max(found, key=lambda v: v["attributes"].get("version") or 0, default=None)
        check(newest, f"{product} : version à envoyer", newest and newest["attributes"].get("state"))
        if newest:
            to_join.append(("subscriptionVersion", "subscriptionVersions", newest, product))
    found = read(f"/v1/subscriptionGroups/{group['id']}/versions?limit=20")
    newest = max(found, key=lambda v: v["attributes"].get("version") or 0, default=None)
    check(newest, "groupe : version à envoyer", newest and newest["attributes"].get("state"))
    if newest:
        to_join.append(("subscriptionGroupVersion", "subscriptionGroupVersions", newest, "groupe"))

open_ones = read(f"/v1/reviewSubmissions?filter[app]={APPLE_ID}&filter[state]=READY_FOR_REVIEW,WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES&limit=10")
print("       demandes ouvertes :", [s["attributes"]["state"] for s in open_ones] or "aucune")

if missing:
    sys.exit("\nPAS ENVOYÉ, il manque : " + " | ".join(missing))
if PLAN.get("envoyer") is not True:
    print("\nCONTRÔLE terminé, rien n'a été modifié")
    sys.exit(0)

# ---------------------------------------------------------------- envoi
if any(s["attributes"]["state"] != "READY_FOR_REVIEW" for s in open_ones):
    sys.exit("PAS ENVOYÉ : une demande est déjà chez Apple")
if not joined or joined["id"] != build["id"]:
    ask(f"build {PLAN['build']} joint à la version", "PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build",
        {"data": {"type": "builds", "id": build["id"]}})
submission = open_ones[0] if open_ones else ask("demande créée", "POST", "/v1/reviewSubmissions", {"data": {
    "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
    "relationships": {"app": {"data": {"type": "apps", "id": APPLE_ID}}}}})
item(submission["id"], "appStoreVersion", "appStoreVersions", version["id"], "version " + a["versionString"] + " dans la demande")
for relation, kind, newest, name in to_join:
    if newest["attributes"].get("state") == "READY_FOR_REVIEW":
        print("ok     déjà dans la demande :", name)
    else:
        item(submission["id"], relation, kind, newest["id"], name + " dans la demande")
inside = read(f"/v1/reviewSubmissions/{submission['id']}/items?limit=20")
if len(inside) != 1 + len(to_join):
    sys.exit(f"PAS ENVOYÉ : {len(inside)} éléments dans la demande au lieu de {1 + len(to_join)}")
ask("ENVOI À LA VALIDATION", "PATCH", f"/v1/reviewSubmissions/{submission['id']}", {"data": {
    "type": "reviewSubmissions", "id": submission["id"], "attributes": {"submitted": True}}})

time.sleep(8)
state = read(f"/v1/reviewSubmissions/{submission['id']}")["attributes"]["state"]
print("       demande :", state, "|", len(inside), "éléments")
print("       version :", read(f"/v1/appStoreVersions/{version['id']}")["attributes"]["appStoreState"])
for product, plan in sorted(plans.items()):
    print("      ", product, ":", read(f"/v1/subscriptions/{plan['id']}")["attributes"]["state"])
if state not in ("WAITING_FOR_REVIEW", "IN_REVIEW"):
    sys.exit("À REVOIR : la demande n'est pas en attente chez Apple")
print("ENVOYÉ")
