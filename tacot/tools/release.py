"""TACOT : remplit la fiche App Store et, seulement si store/release.json dit "submit": true, envoie la version à Apple.

Fait, dans l'ordre : catégories, prix (gratuit), âge, droits sur le contenu, pays, textes et adresses dans les quatre langues
(store/fiche.md), droits d'auteur et coordonnées repris d'une autre app du compte, captures (store/affiches), build, notes.
Puis demande à Apple ce qui manque encore (la version entre dans une demande, puis en ressort), et n'envoie que si on le veut.
MODE=lecture : ne fait que lire. Peut être relancé sans risque. Le rapport est public : ni nom de personne, ni adresse, ni téléphone.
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

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from listing import BETA, CATEGORIES, COUNTRIES, LOCALES, REVIEW  # noqa: E402

API, BUNDLE = "https://api.appstoreconnect.apple.com", "com.padelup.tacot"
PLAN = json.load(open(os.path.join(HERE, "..", "store", "release.json"), encoding="utf-8"))
SUBMIT, READ = PLAN.get("submit") is True, os.environ.get("MODE") == "lecture"
SHOTS = os.path.join(HERE, "..", "store", "affiches")
SETS = (("APP_IPHONE_67", "iphone"), ("APP_IPHONE_DUO", "duo"))
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
SIBLINGS = [os.environ.get("BUNDLE_ID") or "", "com.padelup.clapet"]
CONTACT = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")
problems, hidden, token = [], set(), {"at": 0, "value": ""}


def bearer():
    if time.time() - token["at"] > 600:
        now = int(time.time())
        token.update(at=now, value=jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
                                              os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"}))
    return token["value"]


def clean(text):
    for value in sorted((v for v in hidden if v), key=len, reverse=True):
        text = text.replace(value, "…")
    return text


def call(method, path, body=None):
    req = urllib.request.Request(API + path.replace(API, ""), data=json.dumps(body).encode() if body is not None else None, method=method,
                                 headers={"Authorization": "Bearer " + bearer(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            lines = []
            for x in json.loads(text).get("errors", []):
                lines.append(f"{x.get('code')}: {x.get('detail')}")
                for items in ((x.get("meta") or {}).get("associatedErrors") or {}).values():
                    lines += [f"   -> {i.get('code')}: {i.get('detail') or i.get('title')}" for i in items]
            text = "\n         ".join(lines)
        except ValueError:
            text = text[:500]
        return {"error": e.code, "detail": clean(text)}


def step(label, r):
    if "error" in r:
        problems.append(label)
        print(f"ÉCHEC  {label} -> HTTP {r['error']} {r['detail']}")
    else:
        print("ok    ", label)
    return r


def pages(path):
    out = []
    while path:
        r = call("GET", path)
        if "error" in r:
            print("       lecture impossible :", path.split("?")[0].replace(API, ""), r["error"])
        out += r.get("data", [])
        path = r.get("links", {}).get("next")
    return out


def one(kind, ident=None, attributes=None, **relations):
    """Le corps d'une requête : un objet, ses valeurs, et ce à quoi il se rattache."""
    d = {"type": kind}
    if ident:
        d["id"] = ident
    if attributes is not None:
        d["attributes"] = attributes
    if relations:
        d["relationships"] = {k: {"data": {"type": t, "id": i}} for k, (t, i) in relations.items()}
    return {"data": d}


app = (call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}").get("data") or [None])[0]
if not app:
    sys.exit("ÉCHEC  fiche introuvable")
app_id = app["id"]
print("FICHE  ", app_id, "| langue principale", app["attributes"].get("primaryLocale"), "| droits sur le contenu", app["attributes"].get("contentRightsDeclaration"))
versions = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])
for v in versions:
    print("VERSION", v["attributes"].get("versionString"), v["attributes"].get("appStoreState"), "| sortie", v["attributes"].get("releaseType"))
version = next((v for v in versions if v["attributes"].get("appStoreState") in EDITABLE), None)
info = next((i for i in call("GET", f"/v1/apps/{app_id}/appInfos").get("data", []) if (i["attributes"].get("appStoreState") or i["attributes"].get("state")) not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")), None)
availability = call("GET", f"/v1/apps/{app_id}/appAvailabilityV2").get("data")
lands = {}
if availability:
    for t in pages(f"/v2/appAvailabilities/{availability['id']}/territoryAvailabilities?limit=200&include=territory"):
        lands[t["relationships"]["territory"]["data"]["id"]] = (t["id"], t["attributes"].get("available"))
print("PAYS   ", ", ".join(sorted(k for k, v in lands.items() if v[1])) or "aucun")


def state():
    """Ce qui est sur la fiche, langue par langue, sans rien modifier."""
    for l in pages(f"/v1/appInfos/{info['id']}/appInfoLocalizations?limit=50"):
        a = l["attributes"]
        print("       ", a["locale"], "|", a.get("name"), "|", a.get("subtitle"), "| confidentialité", a.get("privacyPolicyUrl"))
    for l in pages(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=50"):
        a, n = l["attributes"], {}
        for s in call("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get("data", []):
            shots = call("GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots?limit=20").get("data", [])
            n[s["attributes"]["screenshotDisplayType"]] = f"{sum((x['attributes'].get('assetDeliveryState') or {}).get('state') == 'COMPLETE' for x in shots)}/{len(shots)}"
        print("       ", a["locale"], "| description", len(a.get("description") or ""), "| mots-clés", len(a.get("keywords") or ""), "| assistance", a.get("supportUrl"), "| captures", n or "aucune")
    for x in call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50").get("data", []):
        print("ACHAT  ", x["attributes"].get("productId"), "|", x["attributes"].get("state"))
    for s in call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&limit=5").get("data", []):
        print("DEMANDE", s["attributes"].get("state"), s["attributes"].get("submittedDate") or "")


if READ or not version or not info:
    if info and versions:
        version = version or versions[0]
        state()
    sys.exit(0)
vid, name = version["id"], version["attributes"]["versionString"]

# ---------------------------------------------------------------- réglages de l'app
step("catégories " + " / ".join(CATEGORIES), call("PATCH", f"/v1/appInfos/{info['id']}", one("appInfos", info["id"], primaryCategory=("appCategories", CATEGORIES[0]), secondaryCategory=("appCategories", CATEGORIES[1]))))
step("droits : données publiques de tiers, citées dans l'appli", call("PATCH", f"/v1/apps/{app_id}", one("apps", app_id, {"contentRightsDeclaration": "USES_THIRD_PARTY_CONTENT"})))
prices = call("GET", f"/v1/appPriceSchedules/{app_id}/manualPrices?include=appPricePoint&limit=50")
amounts = [float(x["attributes"].get("customerPrice") or 0) for x in prices.get("included", []) if x["type"] == "appPricePoints"]
if not amounts or any(amounts):
    problems.append("prix de l'app")
print("       prix de l'app :", "gratuite" if amounts and not any(amounts) else f"à revoir {amounts}")
age = call("GET", f"/v1/appInfos/{info['id']}/ageRatingDeclaration").get("data") or {"attributes": {}}
BOOLS = ("advertising", "gambling", "healthOrWellnessTopics", "lootBox", "messagingAndChat", "parentalControls", "ageAssurance", "unrestrictedWebAccess",
         "userGeneratedContent", "socialMedia", "socialMediaAgeRestricted")
LEVELS = ("alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons", "medicalOrTreatmentInformation", "profanityOrCrudeHumor",
          "sexualContentGraphicAndNudity", "sexualContentOrNudity", "horrorOrFearThemes", "matureOrSuggestiveThemes", "violenceCartoonOrFantasy",
          "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic")
# Rien de sensible dans l'appli. On ne remplit que les cases restées vides, et on signale celles qui disent autre chose.
blank = {k: (False if k in BOOLS else "NONE") for k, v in age["attributes"].items() if v is None and k in BOOLS + LEVELS}
other = {k: v for k, v in age["attributes"].items() if k in BOOLS + LEVELS and v not in (None, False, "NONE")}
if blank:
    step(f"âge : {len(blank)} réponses complétées à « non »", call("PATCH", f"/v1/ageRatingDeclarations/{age['id']}", one("ageRatingDeclarations", age["id"], blank)))
print("       âge :", "tout à « non »" if not other else other, "|", call("GET", f"/v1/appInfos/{info['id']}").get("data", {}).get("attributes", {}).get("appStoreAgeRating"))
for c in COUNTRIES:
    if c in lands and not lands[c][1]:
        step("pays ajouté " + c, call("PATCH", f"/v1/territoryAvailabilities/{lands[c][0]}", one("territoryAvailabilities", lands[c][0], {"available": True})))
    elif c not in lands:
        problems.append("pays " + c)

# ---------------------------------------------------------------- textes
def put(kind, parent, parent_type, parent_id, have, loc, attrs):
    if loc in have:
        return call("PATCH", f"/v1/{kind}/{have[loc]}", one(kind, have[loc], attrs))
    return call("POST", f"/v1/{kind}", one(kind, None, {"locale": loc, **attrs}, **{parent: (parent_type, parent_id)}))


texts = lambda: {l["attributes"]["locale"]: l["id"] for l in pages(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50")}
names = {l["attributes"]["locale"]: l["id"] for l in pages(f"/v1/appInfos/{info['id']}/appInfoLocalizations?limit=50")}
for loc, m in LOCALES.items():
    step(f"nom, sous-titre et confidentialité {loc}", put("appInfoLocalizations", "appInfo", "appInfos", info["id"], names, loc, {"name": m["name"], "subtitle": m["subtitle"], "privacyPolicyUrl": m["privacy"]}))
have = texts()
for loc, m in LOCALES.items():
    step(f"description {loc}", put("appStoreVersionLocalizations", "appStoreVersion", "appStoreVersions", vid, have, loc, {
        "description": m["description"], "keywords": m["keywords"], "promotionalText": m["promo"], "supportUrl": m["support"], "marketingUrl": m["support"]}))
have = texts()
if set(have) != set(LOCALES):
    problems.append("langues de la fiche : " + ", ".join(sorted(have)))
    print("ÉCHEC  langues de la fiche", sorted(have))
for loc, m in LOCALES.items():
    for kind in ("support", "privacy"):
        try:
            code = urllib.request.urlopen(urllib.request.Request(m[kind], headers={"User-Agent": "Mozilla/5.0"}), timeout=20).getcode()
        except Exception as e:
            code = str(e)[:80]
        if code != 200:
            problems.append(f"page {m[kind]}")
            print("ÉCHEC ", m[kind], code)

# ---------------------------------------------------------------- droits d'auteur, sortie, coordonnées (repris du compte, jamais affichés)
siblings = [a["id"] for b in SIBLINGS if b for a in call("GET", f"/v1/apps?filter[bundleId]={b}").get("data", [])]
owner = version["attributes"].get("copyright") or next((v["attributes"]["copyright"] for a in siblings for v in call("GET", f"/v1/apps/{a}/appStoreVersions?limit=5").get("data", []) if v["attributes"].get("copyright")), None)
if owner:
    hidden.add(owner)
    owner = f"{time.gmtime().tm_year} " + (owner.split(" ", 1)[1] if owner[:4].isdigit() and " " in owner else owner)
    step("droits d'auteur, sortie " + ("dès l'accord d'Apple" if PLAN.get("release") == "auto" else "à la main"), call("PATCH", f"/v1/appStoreVersions/{vid}", one("appStoreVersions", vid, {
        "copyright": owner, "releaseType": "AFTER_APPROVAL" if PLAN.get("release") == "auto" else "MANUAL"})))
else:
    problems.append("droits d'auteur")
detail = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
who = {k: v for k, v in ((detail or {}).get("attributes") or {}).items() if k in CONTACT and v}
for path in [f"/v1/apps/{a}/betaAppReviewDetail" for a in siblings]:
    if len(who) == 4:
        break
    who = {k: v for k, v in (call("GET", path).get("data") or {}).get("attributes", {}).items() if k in CONTACT and v}
hidden.update(who.values())
if len(who) < 4:
    problems.append("coordonnées pour la vérification")
attrs = {**who, "notes": REVIEW, "demoAccountRequired": False}
step(f"coordonnées ({len(who)} sur 4) et notes pour la vérification", call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}", one("appStoreReviewDetails", detail["id"], attrs)) if detail
     else call("POST", "/v1/appStoreReviewDetails", one("appStoreReviewDetails", None, attrs, appStoreVersion=("appStoreVersions", vid))))

# ---------------------------------------------------------------- captures : store/affiches/<langue>/<appareil>/*.png
def send(path, set_id):
    data = open(path, "rb").read()
    r = call("POST", "/v1/appScreenshots", one("appScreenshots", None, {"fileName": os.path.basename(path), "fileSize": len(data)}, appScreenshotSet=("appScreenshotSets", set_id)))
    if "error" in r:
        return step("capture " + os.path.basename(path), r)
    for op in r["data"]["attributes"].get("uploadOperations", []):
        urllib.request.urlopen(urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"], headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})).read()
    r = call("PATCH", f"/v1/appScreenshots/{r['data']['id']}", one("appScreenshots", r["data"]["id"], {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}))
    return step("capture " + os.path.basename(path), r) if "error" in r else r


waiting = []
for loc in LOCALES:
    sets = {s["attributes"]["screenshotDisplayType"]: s["id"] for s in call("GET", f"/v1/appStoreVersionLocalizations/{have[loc]}/appScreenshotSets").get("data", [])} if loc in have else {}
    for kind, folder in SETS:
        files = sorted(glob.glob(os.path.join(SHOTS, loc[:2], folder, "*.png")))
        if not files or loc not in have:
            problems.append(f"captures {loc} {folder}")
            continue
        if kind not in sets:
            r = call("POST", "/v1/appScreenshotSets", one("appScreenshotSets", None, {"screenshotDisplayType": kind}, appStoreVersionLocalization=("appStoreVersionLocalizations", have[loc])))
            if "error" in r:
                step(f"jeu de captures {loc} {folder}", r)
                continue
            sets[kind] = r["data"]["id"]
        old = call("GET", f"/v1/appScreenshotSets/{sets[kind]}/appScreenshots?limit=20").get("data", [])
        wanted = [hashlib.md5(open(f, "rb").read()).hexdigest() for f in files]
        if [x["attributes"].get("sourceFileChecksum") for x in old] != wanted:
            for x in old:
                call("DELETE", f"/v1/appScreenshots/{x['id']}")
            for f in files:
                send(f, sets[kind])
        waiting.append((f"{loc} {folder}", sets[kind], wanted))
for label, sid, wanted in waiting:
    for _ in range(20):
        shots = call("GET", f"/v1/appScreenshotSets/{sid}/appScreenshots?limit=20").get("data", [])
        states = [(x["attributes"].get("assetDeliveryState") or {}).get("state") for x in shots]
        if len(shots) == len(wanted) and all(s in ("COMPLETE", "FAILED") for s in states):
            break
        time.sleep(6)
    good = all(s == "COMPLETE" for s in states) and [x["attributes"].get("sourceFileChecksum") for x in shots] == wanted
    print("ok    " if good else "ÉCHEC ", f"captures {label} :", len(shots), "" if good else states)
    if not good:
        problems.append("captures " + label)

# ---------------------------------------------------------------- build
number = str(PLAN.get("build") or "")
builds = call("GET", f"/v1/builds?filter[app]={app_id}&filter[preReleaseVersion.version]={name}&sort=-uploadedDate&limit=10" + (f"&filter[version]={number}" if number else "")).get("data", [])
build = next((b for b in builds if b["attributes"].get("processingState") == "VALID" and not b["attributes"].get("expired")), None)
if build:
    step(f"build {build['attributes']['version']} choisi", call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build", {"data": {"type": "builds", "id": build["id"]}}))
    notes = {l["attributes"]["locale"]: l["id"] for l in call("GET", f"/v1/builds/{build['id']}/betaBuildLocalizations").get("data", [])}
    for loc, text in BETA.items():
        r = put("betaBuildLocalizations", "build", "builds", build["id"], notes, loc, {"whatsNew": text})
        if "error" in r:
            print("       note de test", loc, "non posée :", r["detail"][:200])
else:
    problems.append(f"build {number} pas prêt")
    print("ÉCHEC  build", number or "(le plus récent)", "pas prêt", [(b["attributes"]["version"], b["attributes"]["processingState"]) for b in builds])

# ---------------------------------------------------------------- achat
iaps = call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50").get("data", [])
for x in iaps:
    print("ACHAT  ", x["attributes"].get("productId"), "|", x["attributes"].get("state"))
if not iaps or any(x["attributes"].get("state") in ("MISSING_METADATA", "WAITING_FOR_UPLOAD", "PROCESSING_CONTENT") for x in iaps):
    problems.append("achat incomplet")

# ---------------------------------------------------------------- la demande de vérification
open_ = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW").get("data", [])
sub = open_[0]["id"] if open_ else (step("demande préparée", call("POST", "/v1/reviewSubmissions", one("reviewSubmissions", None, {"platform": "IOS"}, app=("apps", app_id)))).get("data") or {}).get("id")
items = []
if sub:
    for it in call("GET", f"/v1/reviewSubmissions/{sub}/items?limit=20").get("data", []):  # restes d'un passage précédent
        call("DELETE", f"/v1/reviewSubmissionItems/{it['id']}")
    r = step("Apple accepte la version dans la demande", call("POST", "/v1/reviewSubmissionItems", one("reviewSubmissionItems", None, None, reviewSubmission=("reviewSubmissions", sub), appStoreVersion=("appStoreVersions", vid))))
    items += [r["data"]["id"]] if "data" in r else []
    for x in iaps:
        found = sorted(call("GET", f"/v2/inAppPurchases/{x['id']}/versions?limit=20").get("data", []), key=lambda v: v["attributes"].get("version") or 0)
        if not found:
            problems.append("achat sans version")
            continue
        r = step("Apple accepte l'achat dans la demande", call("POST", "/v1/reviewSubmissionItems", one("reviewSubmissionItems", None, None, reviewSubmission=("reviewSubmissions", sub), inAppPurchaseVersion=("inAppPurchaseVersions", found[-1]["id"]))))
        items += [r["data"]["id"]] if "data" in r else []

if SUBMIT and not problems and sub:
    step("ENVOI À LA VÉRIFICATION D'APPLE", call("PATCH", f"/v1/reviewSubmissions/{sub}", one("reviewSubmissions", sub, {"submitted": True})))
    time.sleep(8)
    print("ÉTAT   ", call("GET", f"/v1/appStoreVersions/{vid}").get("data", {}).get("attributes", {}).get("appStoreState"))
else:
    for i in items:  # rien n'est envoyé : tout ressort, la fiche reste modifiable
        call("DELETE", f"/v1/reviewSubmissionItems/{i}")
    print("ÉTAT   ", call("GET", f"/v1/appStoreVersions/{vid}").get("data", {}).get("attributes", {}).get("appStoreState"), "| rien n'est envoyé à Apple")
print("\nRESTE   " + " | ".join(problems) if problems else "\nTOUT EST PRÊT")
sys.exit(1 if problems else 0)
