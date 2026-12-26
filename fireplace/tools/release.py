"""FIREPLACE : remplit la fiche App Store et, si on le demande, envoie la version à la vérification d'Apple.

Fait, dans l'ordre : catégories, prix (gratuit), classification par âge, droits sur le contenu, disponibilité,
textes de la fiche dans chaque langue (tools/listing.py), pages d'assistance et de confidentialité, copyright,
coordonnées et notes pour la vérification, captures d'écran (store/shots), choix du build, texte « À tester ».
Puis, seulement si store/release.json dit "submit": true, envoie la version, avec l'achat intégré Fireplace+ (créé par tools/iap.py). L'app est gratuite.

Peut être relancé sans risque : ce qui est déjà en place est gardé. Le rapport est public : il ne contient
ni nom, ni adresse, ni téléphone.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY ; BUNDLE_ID (une autre app du compte, pour reprendre
le copyright et les coordonnées de vérification) ; RELEASE_BUILD, SUBMIT, WITHDRAW pour forcer store/release.json ;
STATUS=1 pour seulement lire où en sont la version, la vérification et les builds (rien n'est modifié) ;
REMOVE=1 (ou "remove": true dans store/release.json) pour retirer l'app et son achat intégré de l'App Store.
"""
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from listing import AGE, BETA_NOTES, CATEGORIES, LOCALES, MARKETING, PRIVACY, REVIEW, SUPPORT, WHATS_NEW  # noqa: E402

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.fireplace"
STORE = os.path.join(HERE, "..", "store")
SHOTS = os.path.join(STORE, "shots")
PLAN = json.load(open(os.path.join(STORE, "release.json"), encoding="utf-8"))
BUILD = (os.environ.get("RELEASE_BUILD") or str(PLAN.get("build") or "")).strip()
# Numéro de la version à préparer (« 1.0.1 »). Si aucune version n'est modifiable et que celle-ci n'existe pas
# encore, elle est créée : c'est ainsi qu'on ouvre une mise à jour une fois la version précédente en vente.
VERSION = str(PLAN.get("version") or "").strip()
SUBMIT = (os.environ.get("SUBMIT") or ("1" if PLAN.get("submit") else "0")) == "1"
WITHDRAW = (os.environ.get("WITHDRAW") or ("1" if PLAN.get("withdraw") else "0")) == "1"
STATUS = (os.environ.get("STATUS") or "0") == "1"
# "remove": true dans store/release.json (ou REMOVE=1) : l'app quitte l'App Store. La version en attente est retirée
# de la vérification, l'app n'est plus en vente dans aucun pays, l'achat intégré non plus. Rien d'autre n'est fait,
# et tant que ce réglage est là plus rien n'est préparé ni envoyé à Apple.
REMOVE = (os.environ.get("REMOVE") or ("1" if PLAN.get("remove") else "0")) == "1"
# "manual" : la version approuvée attend que tu appuies sur « Publier ». "auto" : elle sort dès l'accord d'Apple.
RELEASE_TYPE = "AFTER_APPROVAL" if PLAN.get("release") == "auto" else "MANUAL"
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
# Types de captures d'écran : fichiers <langue>-<n>.jpg (ou <n>.jpg, sans texte, pour toutes les langues) et
# ipad-<langue>-<n>.jpg (ou ipad-<n>.jpg) dans store/shots.
SHOT_SETS = (("APP_IPHONE_67", ""),)   # iPhone seulement : l'app n'existe pas sur iPad

problems = []
hidden = set()   # valeurs personnelles à ne jamais laisser passer dans un message d'erreur
_token = {"at": 0, "value": ""}


def bearer():
    """Un jeton frais : l'attente du build peut dépasser la durée de vie d'un jeton."""
    if time.time() - _token["at"] > 600:
        now = int(time.time())
        _token["value"] = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200,
                                      "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                                     headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
        _token["at"] = time.time()
    return _token["value"]


def clean(text):
    for value in hidden:
        if value:
            text = text.replace(value, "…")
    return text


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path if path.startswith("/") else path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + bearer(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            errs = json.loads(text).get("errors", [])
            detail = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in errs)
            for x in errs:
                for where, items in ((x.get("meta") or {}).get("associatedErrors") or {}).items():
                    for it in items:
                        detail += f"\n         -> {it.get('code')}: {it.get('detail') or it.get('title')}"
        except Exception:
            detail = text[:600]
        return {"error": e.code, "detail": clean(detail)}


def step(label, result, tolerate=()):
    if isinstance(result, dict) and "error" in result:
        if any(t in result["detail"] for t in tolerate):
            print(f"ok     {label} (déjà fait)")
        else:
            problems.append(label)
            print(f"ÉCHEC  {label} -> HTTP {result['error']} {result['detail']}")
    else:
        print(f"ok     {label}")
    return result


def get_all(path):
    out, url = [], path
    while url:
        page = call("GET", url)
        if "error" in page:
            print("       lecture impossible", url.split("?")[0], page["error"])
            return out
        out += page.get("data", [])
        nxt = page.get("links", {}).get("next")
        url = nxt.replace(API, "") if nxt else None
    return out


def versions():
    return call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")
if not apps.get("data"):
    print("ÉCHEC  fiche introuvable pour", BUNDLE, apps.get("detail", ""))
    sys.exit(1)
app_id = apps["data"][0]["id"]
print("FICHE  ", app_id, "| langue principale", apps["data"][0]["attributes"].get("primaryLocale"))

# ---------------------------------------------------------------- lecture seule : où en est-on ?
if STATUS:
    for v in versions():
        a = v["attributes"]
        print("VERSION", a.get("versionString"), a.get("appStoreState"), "| sortie", a.get("releaseType"))
        b = call("GET", f"/v1/appStoreVersions/{v['id']}/build").get("data") or {}
        print("        build choisi :", (b.get("attributes") or {}).get("version") or "aucun")
    for sub in call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&limit=10").get("data", []):
        print("VÉRIFICATION", sub["attributes"].get("state"), "| envoyée le", sub["attributes"].get("submittedDate"))
    for b in call("GET", f"/v1/builds?filter[app]={app_id}&sort=-uploadedDate&limit=6").get("data", []):
        a = b["attributes"]
        print("BUILD  ", a.get("version"), "|", a.get("processingState"), "| reçu le", a.get("uploadedDate"), "| expiré" if a.get("expired") else "")
    sys.exit(0)

# ---------------------------------------------------------------- l'app quitte l'App Store
if REMOVE and not STATUS:
    print("RETRAIT DE L'APP DE L'APP STORE")
    found = False
    for sub in call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&limit=20").get("data", []):
        state = sub["attributes"].get("state")
        print("       demande de vérification", state)
        if state in ("WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES", "READY_FOR_REVIEW"):
            found = True
            step("demande retirée de la vérification", call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {
                "type": "reviewSubmissions", "id": sub["id"], "attributes": {"canceled": True}}}))
    if not found:
        print("       aucune demande en cours à retirer")

    # L'app : plus en vente dans aucun pays.
    avail = call("GET", f"/v1/apps/{app_id}/appAvailabilityV2")
    avail_id = (avail.get("data") or {}).get("id")
    if not avail_id:
        print("       aucune disponibilité définie :", avail.get("detail", "l'app n'a jamais été mise en vente"))
    else:
        lands = get_all(f"/v2/appAvailabilities/{avail_id}/territoryAvailabilities?limit=50")
        on_sale = [t for t in lands if t["attributes"].get("available")]
        print(f"       en vente dans {len(on_sale)} pays sur {len(lands)}")
        failed = 0
        for t in on_sale:
            r = call("PATCH", "/v1/territoryAvailabilities/" + urllib.parse.quote(t["id"], safe=""), {"data": {
                "type": "territoryAvailabilities", "id": t["id"], "attributes": {"available": False}}})
            if "error" in r:
                failed += 1
                if failed <= 3:
                    print(f"ÉCHEC  retrait de la vente dans un pays -> HTTP {r['error']} {r['detail']}")
        if failed:
            problems.append("retrait de la vente")
        print(f"{'ÉCHEC ' if failed else 'ok    '} app retirée de la vente dans {len(on_sale) - failed} pays" + (f", {failed} refus" if failed else ""))
        after = get_all(f"/v2/appAvailabilities/{avail_id}/territoryAvailabilities?limit=50")
        left = [t for t in after if t["attributes"].get("available")]
        print(f"       encore en vente dans {len(left)} pays")
        # Ce qu'Apple dit de chaque pays : tant qu'il traite le retrait, la fiche ne peut pas être supprimée.
        counts = {}
        for t in after:
            key = ", ".join(t["attributes"].get("contentStatuses") or ["sans état"])
            counts[key] = counts.get(key, 0) + 1
        print("       état des pays chez Apple :", " ; ".join(f"{k} × {n}" for k, n in sorted(counts.items())))
        print("       nouveaux pays ajoutés d'office :", ((avail.get("data") or {}).get("attributes") or {}).get("availableInNewTerritories"))

    # Les achats intégrés : plus en vente non plus. Apple ne laisse pas supprimer un achat déjà approuvé.
    for iap in call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50").get("data", []):
        a = iap["attributes"]
        print("       achat intégré", a.get("productId"), "|", a.get("state"))
        if a.get("state") == "DEVELOPER_REMOVED_FROM_SALE":
            print(f"ok     achat intégré {a.get('productId')} déjà retiré de la vente")
            continue
        r = call("POST", "/v1/inAppPurchaseAvailabilities", {"data": {
            "type": "inAppPurchaseAvailabilities", "attributes": {"availableInNewTerritories": False},
            "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap["id"]}},
                              "availableTerritories": {"data": []}}}})
        if "error" in r:
            print(f"       retrait de la vente refusé -> HTTP {r['error']} {r['detail']}")
            step(f"achat intégré {a.get('productId')} supprimé", call("DELETE", f"/v2/inAppPurchases/{iap['id']}"))
        else:
            print(f"ok     achat intégré {a.get('productId')} retiré de la vente dans tous les pays")

    time.sleep(10)
    for v in versions():
        print("VERSION", v["attributes"].get("versionString"), v["attributes"].get("appStoreState"), "|", v["attributes"].get("appVersionState"))
    for sub in call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&limit=20").get("data", []):
        if sub["attributes"].get("state") != "COMPLETE":
            print("VÉRIFICATION encore ouverte :", sub["attributes"].get("state"))
    for iap in call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50").get("data", []):
        print("ACHAT  ", iap["attributes"].get("productId"), iap["attributes"].get("state"))
    print("ÉCHEC  le retrait n'est pas complet :" if problems else "RETIRÉ", ", ".join(problems))
    sys.exit(1 if problems else 0)

# ---------------------------------------------------------------- retrait de la vérification
if WITHDRAW:
    found = False
    for sub in call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&limit=20").get("data", []):
        state = sub["attributes"].get("state")
        print("       demande de vérification", state)
        if state in ("WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES", "READY_FOR_REVIEW"):
            found = True
            step("demande retirée de la vérification", call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {
                "type": "reviewSubmissions", "id": sub["id"], "attributes": {"canceled": True}}}))
    if not found:
        print("       aucune demande en cours à retirer")
    time.sleep(8)
    for v in versions():
        print("VERSION", v["attributes"].get("versionString"), v["attributes"].get("appStoreState"))
    sys.exit(1 if problems else 0)

# ---------------------------------------------------------------- mise à jour : ouvrir la nouvelle version
# Avant le reste : tant qu'aucune version n'est modifiable, la fiche d'une app en vente est figée elle aussi.
existing = versions()
if VERSION and not any(v["attributes"].get("appStoreState") in EDITABLE for v in existing) \
        and not any(v["attributes"].get("versionString") == VERSION for v in existing):
    r = step(f"version {VERSION} créée", call("POST", "/v1/appStoreVersions", {"data": {
        "type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": VERSION, "releaseType": RELEASE_TYPE},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
    if "error" in r:
        sys.exit(1)
    time.sleep(10)   # la fiche modifiable qui accompagne la nouvelle version met quelques secondes à apparaître

# ---------------------------------------------------------------- fiche de l'app
infos = call("GET", f"/v1/apps/{app_id}/appInfos").get("data", [])
info = next((i for i in infos if (i["attributes"].get("appStoreState") or i["attributes"].get("state"))
             not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")), infos[0])
info_id = info["id"]
rel = {"primaryCategory": {"data": {"type": "appCategories", "id": CATEGORIES[0]}}}
if len(CATEGORIES) > 1:
    rel["secondaryCategory"] = {"data": {"type": "appCategories", "id": CATEGORIES[1]}}
step("catégories " + " / ".join(CATEGORIES), call("PATCH", f"/v1/appInfos/{info_id}",
     {"data": {"type": "appInfos", "id": info_id, "relationships": rel}}))

# Prix : l'app est gratuite (base France).
current = call("GET", f"/v1/apps/{app_id}/appPriceSchedule?include=manualPrices")
have = [x for x in current.get("included", []) if x["type"] == "appPrices"]
point, url = None, f"/v1/apps/{app_id}/appPricePoints?filter[territory]=FRA&limit=200"
while url and not point:
    page = call("GET", url)
    point = next((p for p in page.get("data", []) if float(p["attributes"].get("customerPrice") or -1) == 0.0), None)
    url = (page.get("links", {}).get("next") or "").replace(API, "") or None
if not point:
    problems.append("prix")
    print("ÉCHEC  palier gratuit introuvable")
elif any(x.get("relationships", {}).get("appPricePoint", {}).get("data", {}).get("id") == point["id"] for x in have):
    print("ok     app gratuite (déjà en place)")
else:
    step("app gratuite", call("POST", "/v1/appPriceSchedules", {
        "data": {"type": "appPriceSchedules", "relationships": {
            "app": {"data": {"type": "apps", "id": app_id}},
            "baseTerritory": {"data": {"type": "territories", "id": "FRA"}},
            "manualPrices": {"data": [{"type": "appPrices", "id": "${prix}"}]}}},
        "included": [{"type": "appPrices", "id": "${prix}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": point["id"]}}}}]}))

# Classification par âge : tout à « non » ou « aucun », sauf ce que listing.AGE déclare.
age = call("GET", f"/v1/appInfos/{info_id}/ageRatingDeclaration").get("data")
if age:
    BOOLS = {"advertising", "gambling", "healthOrWellnessTopics", "lootBox", "messagingAndChat", "parentalControls",
             "ageAssurance", "unrestrictedWebAccess", "userGeneratedContent", "socialMedia", "socialMediaAgeRestricted",
             "seventeenPlus"}
    LEVELS = {"alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons",
              "medicalOrTreatmentInformation", "profanityOrCrudeHumor", "sexualContentGraphicAndNudity",
              "sexualContentOrNudity", "horrorOrFearThemes", "matureOrSuggestiveThemes", "violenceCartoonOrFantasy",
              "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic"}
    attrs = {}
    for k in age["attributes"]:
        if k in BOOLS:
            attrs[k] = False
        elif k in LEVELS:
            attrs[k] = "NONE"
    declared = []
    for k, v in AGE.items():
        if k in attrs:
            attrs[k] = v
            declared.append(f"{k}={v}")
        else:
            print("       question d'âge absente du formulaire d'Apple :", k)
    r = step("classification par âge (" + (", ".join(declared) or "aucun contenu sensible") + ")",
             call("PATCH", f"/v1/ageRatingDeclarations/{age['id']}",
                  {"data": {"type": "ageRatingDeclarations", "id": age["id"], "attributes": attrs}}))
    if "error" in r:
        print("       attributs envoyés :", json.dumps(attrs)[:800])
else:
    problems.append("classification par âge")
    print("ÉCHEC  formulaire de classification par âge introuvable")

step("droits sur le contenu (aucun contenu tiers)", call("PATCH", f"/v1/apps/{app_id}", {"data": {
    "type": "apps", "id": app_id, "attributes": {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}}}))

# ---------------------------------------------------------------- disponibilité
avail = call("GET", f"/v1/apps/{app_id}/appAvailabilityV2")
if avail.get("data"):
    print("ok     disponibilité déjà définie")
else:
    lands = [t["id"] for t in get_all("/v1/territories?limit=200")]
    step(f"disponibilité ({len(lands)} pays)", call("POST", "/v2/appAvailabilities", {
        "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
                 "relationships": {"app": {"data": {"type": "apps", "id": app_id}},
                                   "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": f"${{{t}}}"} for t in lands]}}},
        "included": [{"type": "territoryAvailabilities", "id": f"${{{t}}}", "attributes": {"available": True},
                      "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in lands]}))

# ---------------------------------------------------------------- la version
all_versions = versions()
version = next((v for v in all_versions if v["attributes"].get("appStoreState") in EDITABLE), None)
if not version:
    print("       aucune version modifiable :",
          [(v["attributes"].get("versionString"), v["attributes"].get("appStoreState")) for v in all_versions])
    for sub in call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&limit=5").get("data", []):
        print("       demande de vérification :", sub["attributes"].get("state"))
    sys.exit(0 if not problems else 1)
vid = version["id"]
print("VERSION", version["attributes"].get("versionString"), version["attributes"].get("appStoreState"))
# Une mise à jour (il existe déjà une autre version) doit dire ce qu'elle apporte ; la toute première ne le peut pas.
UPDATE = len(all_versions) > 1
if UPDATE:
    print("       mise à jour : le texte « Nouveautés » sera rempli dans chaque langue")

# ---------------------------------------------------------------- textes dans chaque langue
have_i = {l["attributes"]["locale"]: l for l in get_all(f"/v1/appInfos/{info_id}/appInfoLocalizations?limit=50")}
have_v = {l["attributes"]["locale"]: l for l in get_all(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50")}
print("       langues déjà sur la fiche :", ", ".join(sorted(have_i)) or "aucune")
done = 0
for loc, (m, _) in LOCALES.items():
    before = len(problems)
    attrs_i = {"subtitle": m["subtitle"], "privacyPolicyUrl": PRIVACY}
    if loc in have_i:
        # Le nom saisi à la création de la fiche reste tel quel.
        r = call("PATCH", f"/v1/appInfoLocalizations/{have_i[loc]['id']}", {"data": {
            "type": "appInfoLocalizations", "id": have_i[loc]["id"], "attributes": attrs_i}})
    else:
        r = call("POST", "/v1/appInfoLocalizations", {"data": {
            "type": "appInfoLocalizations", "attributes": {"locale": loc, "name": m["name"], **attrs_i},
            "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info_id}}}}})
    if "error" in r:
        step(f"nom et sous-titre {loc}", r)
    attrs_v = {"description": m["description"], "keywords": m["keywords"], "promotionalText": m["promo"],
               "supportUrl": SUPPORT, "marketingUrl": MARKETING}
    if UPDATE:
        attrs_v["whatsNew"] = WHATS_NEW[loc]
    if loc not in have_v:
        # Ajouter une langue à la fiche l'ajoute aussi à la version : on relit.
        have_v = {l["attributes"]["locale"]: l for l in get_all(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50")}
    if loc in have_v:
        r = call("PATCH", f"/v1/appStoreVersionLocalizations/{have_v[loc]['id']}", {"data": {
            "type": "appStoreVersionLocalizations", "id": have_v[loc]["id"], "attributes": attrs_v}})
    else:
        r = call("POST", "/v1/appStoreVersionLocalizations", {"data": {
            "type": "appStoreVersionLocalizations", "attributes": {"locale": loc, **attrs_v},
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        if "data" in r:
            have_v[loc] = r["data"]
    if "error" in r:
        step(f"description {loc}", r)
    done += len(problems) == before
print(f"ok     textes en place : {done} langue(s) sur {len(LOCALES)}")

for label, link in (("confidentialité", PRIVACY), ("assistance", SUPPORT.split("#")[0])):
    try:
        code = urllib.request.urlopen(link, timeout=20).getcode()
    except Exception as e:
        code = str(e)[:80]
    print(f"       page {label} -> {code}")
    if code != 200:
        problems.append("page " + label)

# ---------------------------------------------------------------- copyright, sortie, coordonnées
def other_apps():
    """D'autres apps du même compte, pour reprendre ce qui a déjà été saisi à la main (jamais affiché)."""
    for bundle in (os.environ.get("BUNDLE_ID") or "", "com.padelup.clapet"):
        if bundle and bundle != BUNDLE:
            found = call("GET", f"/v1/apps?filter[bundleId]={bundle}").get("data", [])
            if found:
                yield found[0]["id"]


owner = None
for other in other_apps():
    for v in call("GET", f"/v1/apps/{other}/appStoreVersions?limit=5").get("data", []):
        c = v["attributes"].get("copyright")
        if c:
            owner = c.split(" ", 1)[1] if c[:4].isdigit() and " " in c else c
            break
    if owner:
        break
step("copyright" + (" (repris d'une autre app du compte)" if owner else " (par défaut)") + " et sortie "
     + ("dès l'accord d'Apple" if RELEASE_TYPE == "AFTER_APPROVAL" else "à la main après l'accord d'Apple"),
     call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid, "attributes": {
         "copyright": f"2026 {owner or 'PadelUp'}", "releaseType": RELEASE_TYPE}}}))

contact = call("GET", f"/v1/apps/{app_id}/betaAppReviewDetail").get("data", {}).get("attributes", {}) or {}
if not contact.get("contactFirstName"):
    for other in other_apps():
        contact = call("GET", f"/v1/apps/{other}/betaAppReviewDetail").get("data", {}).get("attributes", {}) or {}
        if contact.get("contactFirstName"):
            break
who = {k: contact.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail") if contact.get(k)}
hidden.update(who.values())
print("       coordonnées de vérification reprises du compte :", "oui" if len(who) == 4 else f"incomplètes ({len(who)}/4)")
attrs = {**who, "notes": REVIEW, "demoAccountRequired": False}
detail = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
if detail:
    step("coordonnées et notes pour la vérification", call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}",
         {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs}}))
else:
    step("coordonnées et notes pour la vérification", call("POST", "/v1/appStoreReviewDetails", {"data": {
        "type": "appStoreReviewDetails", "attributes": attrs,
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))

# ---------------------------------------------------------------- captures d'écran
def shot_files(prefix, lang):
    out = []
    for i in range(1, 11):
        found = next((f for stem in (f"{prefix}{lang}-{i}", f"{prefix}{i}") for ext in ("jpg", "png")
                      if os.path.exists(f := os.path.join(SHOTS, f"{stem}.{ext}"))), None)
        if found:
            out.append(found)
    return out


sent_shots = 0
for loc, (_, lang) in LOCALES.items():
    l = have_v.get(loc)
    if not l:
        continue
    sets = call("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get("data", [])
    for shot_type, prefix in SHOT_SETS:
        files = shot_files(prefix, lang)
        if not files:
            continue
        s_ = next((x for x in sets if x["attributes"].get("screenshotDisplayType") == shot_type), None)
        if not s_:
            r = call("POST", "/v1/appScreenshotSets", {"data": {
                "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": shot_type},
                "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": l["id"]}}}}})
            if "error" in r:
                step(f"jeu de captures {shot_type} {loc}", r)
                continue
            s_ = r["data"]
        existing = call("GET", f"/v1/appScreenshotSets/{s_['id']}/appScreenshots").get("data", [])
        wanted = [hashlib.md5(open(f, "rb").read()).hexdigest() for f in files]
        if wanted == [(x["attributes"].get("sourceFileChecksum") or "") for x in existing]:
            print(f"ok     {len(files)} capture(s) {loc} ({shot_type}) déjà à jour")
            continue
        for old in existing:
            call("DELETE", f"/v1/appScreenshots/{old['id']}")
        ok_count = 0
        for f in files:
            data = open(f, "rb").read()
            r = call("POST", "/v1/appScreenshots", {"data": {
                "type": "appScreenshots", "attributes": {"fileName": os.path.basename(f), "fileSize": len(data)},
                "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": s_["id"]}}}}})
            if "error" in r:
                step(f"capture {os.path.basename(f)} {loc}", r)
                continue
            sid = r["data"]["id"]
            for op in r["data"]["attributes"].get("uploadOperations", []):
                req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                             headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
                urllib.request.urlopen(req).read()
            r = call("PATCH", f"/v1/appScreenshots/{sid}", {"data": {"type": "appScreenshots", "id": sid, "attributes": {
                "uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
            if "error" in r:
                step(f"capture {os.path.basename(f)} {loc}", r)
            else:
                ok_count += 1
        sent_shots += ok_count
        print(f"ok     {ok_count} capture(s) {loc} ({shot_type})")
if not os.path.isdir(SHOTS) or not os.listdir(SHOTS):
    problems.append("captures d'écran")
    print("ÉCHEC  aucune capture d'écran dans store/shots")

# ---------------------------------------------------------------- le build
def find_build():
    path = f"/v1/builds?filter[app]={app_id}&sort=-uploadedDate&limit=10"
    if BUILD:
        path += f"&filter[version]={BUILD}"
    # seulement les builds compilés avec le numéro de CETTE version (un build 1.0 ne va pas dans la 1.0.1)
    path += f"&filter[preReleaseVersion.version]={version['attributes'].get('versionString')}"
    return call("GET", path).get("data", [])


build = None
for attempt in range(50 if (BUILD or SUBMIT) else 1):
    builds = find_build()
    states = [(b["attributes"].get("version"), b["attributes"].get("processingState")) for b in builds]
    build = next((b for b in builds if b["attributes"].get("processingState") == "VALID"), None)
    if build or any(s == "FAILED" for _, s in states) or not (BUILD or SUBMIT):
        break
    print(f"       build {BUILD or '(le plus récent)'} pas encore prêt chez Apple ({states or 'pas encore reçu'}), nouvel essai")
    time.sleep(30)
if build:
    number = build["attributes"].get("version")
    step(f"build {number} choisi pour la version", call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build",
         {"data": {"type": "builds", "id": build["id"]}}))
    if build["attributes"].get("usesNonExemptEncryption") is None:
        # L'app ne parle à aucun serveur : rien à déclarer (comme dans Info.plist).
        step("build : pas de chiffrement soumis à déclaration", call("PATCH", f"/v1/builds/{build['id']}", {"data": {
            "type": "builds", "id": build["id"], "attributes": {"usesNonExemptEncryption": False}}}))
    notes = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/builds/{build['id']}/betaBuildLocalizations").get("data", [])}
    for loc, text in BETA_NOTES.items():
        if loc in notes:
            if notes[loc]["attributes"].get("whatsNew") != text:
                step(f"texte « À tester » {loc}", call("PATCH", f"/v1/betaBuildLocalizations/{notes[loc]['id']}", {"data": {
                    "type": "betaBuildLocalizations", "id": notes[loc]["id"], "attributes": {"whatsNew": text}}}))
        else:
            step(f"texte « À tester » {loc}", call("POST", "/v1/betaBuildLocalizations", {"data": {
                "type": "betaBuildLocalizations", "attributes": {"locale": loc, "whatsNew": text},
                "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}}}}),
                tolerate=("already exists", "ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE"))
else:
    print("       build :", "aucun build prêt chez Apple pour l'instant" if not BUILD else f"build {BUILD} pas prêt")
    if SUBMIT:
        problems.append("build")

# ---------------------------------------------------------------- où en est l'achat intégré
iaps = call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50").get("data", [])
for x in iaps:
    print("ACHAT  ", x["attributes"].get("productId"), "|", x["attributes"].get("state"))

# ---------------------------------------------------------------- envoi à Apple
if not SUBMIT:
    print("\nPRÊT (pas d'envoi demandé)" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
    sys.exit(0)
if problems:
    print("\nPAS ENVOYÉ : il reste des points à régler :", ", ".join(problems))
    sys.exit(1)

# Les captures doivent avoir été traitées par Apple.
for attempt in range(30):
    pending = 0
    for l in have_v.values():
        for s_ in call("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get("data", []):
            for x in call("GET", f"/v1/appScreenshotSets/{s_['id']}/appScreenshots").get("data", []):
                if ((x["attributes"].get("assetDeliveryState") or {}).get("state")) != "COMPLETE":
                    pending += 1
    if not pending:
        print("ok     captures traitées par Apple")
        break
    print(f"       {pending} capture(s) encore en traitement chez Apple")
    time.sleep(20)

open_subs = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW").get("data", [])
if open_subs:
    sub_id = open_subs[0]["id"]
else:
    r = step("demande de vérification créée", call("POST", "/v1/reviewSubmissions", {"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
    if "error" in r:
        sys.exit(1)
    sub_id = r["data"]["id"]
r = step("version ajoutée à la demande", call("POST", "/v1/reviewSubmissionItems", {"data": {
    "type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}), tolerate=("already",))
if "error" in r and "already" not in r.get("detail", ""):
    print("\nPAS ENVOYÉ : Apple refuse la version en l'état (voir ci-dessus ce qui manque)")
    sys.exit(1)

# Le premier achat intégré d'une app part dans la même demande que sa première version : sans lui, Apple
# testerait une app dont l'achat n'existe pas. La demande prend la « version » de l'achat, pas l'achat lui-même.
IN_SUBMISSION = ("READY_FOR_REVIEW", "WAITING_FOR_REVIEW", "IN_REVIEW")
DONE = ("APPROVED", "ACCEPTED", "READY_FOR_SALE", "READY_FOR_DISTRIBUTION")
for x in iaps:
    pid, state = x["attributes"].get("productId"), x["attributes"].get("state")
    if state in IN_SUBMISSION or state in DONE:
        print(f"ok     achat {pid} déjà dans une demande ou accepté ({state})")
        continue
    if state not in ("READY_TO_SUBMIT", "DEVELOPER_ACTION_NEEDED", "REJECTED"):
        problems.append(f"achat {pid} incomplet")
        print(f"ÉCHEC  achat {pid} : Apple le dit {state}")
        continue
    listed = call("GET", f"/v2/inAppPurchases/{x['id']}/versions?limit=20")
    found = sorted(listed.get("data", []), key=lambda v: v["attributes"].get("version") or 0)
    if found:
        v = found[-1]
        vstate = v["attributes"].get("state")
        if vstate in IN_SUBMISSION or vstate in DONE:
            print(f"ok     achat {pid} déjà dans une demande ou accepté ({vstate})")
            continue
        r = call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
            "inAppPurchaseVersion": {"data": {"type": "inAppPurchaseVersions", "id": v["id"]}}}}})
        if "error" not in r or "already" in r.get("detail", ""):
            print(f"ok     achat {pid} joint à la demande (version de l'achat : {vstate})")
            continue
        print(f"       achat {pid} : version de l'achat refusée dans la demande -> HTTP {r['error']} {clean(r['detail'])[:500]}")
    else:
        print(f"       achat {pid} : Apple ne liste aucune version de l'achat", listed.get("error", ""), clean(listed.get("detail", ""))[:300])
    # Ancienne voie : l'achat s'envoie seul, ce qu'Apple n'accepte que s'il n'est pas le premier de l'app.
    r = call("POST", "/v1/inAppPurchaseSubmissions", {"data": {"type": "inAppPurchaseSubmissions", "relationships": {
        "inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": x["id"]}}}}})
    if "error" not in r or "already" in r.get("detail", ""):
        print(f"ok     achat {pid} envoyé à la vérification")
    else:
        problems.append(f"achat {pid} à joindre à la version")
        print(f"ÉCHEC  achat {pid} : ne peut pas partir avec la version -> HTTP {r['error']} {clean(r['detail'])[:500]}")
if problems:
    print("\nPAS ENVOYÉ : " + ", ".join(problems))
    print("À la main : page de la version > « Achats intégrés et abonnements » > cocher Fireplace+, puis « Ajouter pour vérification ».")
    sys.exit(1)

step("ENVOI À LA VÉRIFICATION D'APPLE", call("PATCH", f"/v1/reviewSubmissions/{sub_id}", {"data": {
    "type": "reviewSubmissions", "id": sub_id, "attributes": {"submitted": True}}}))
time.sleep(8)
for item in call("GET", f"/v1/reviewSubmissions/{sub_id}/items?limit=20").get("data", []):
    print("       dans la demande :", item["attributes"].get("state"))
print("ÉTAT   version :", call("GET", f"/v1/appStoreVersions/{vid}").get("data", {}).get("attributes", {}).get("appStoreState"))
print("\nENVOYÉ" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
sys.exit(1 if problems else 0)
