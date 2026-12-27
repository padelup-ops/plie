"""CARRURE : remplit la fiche App Store et, seulement si on le demande, envoie la version à la vérification d'Apple.

Fait, dans l'ordre : catégories, prix (gratuit), classification par âge, droits sur le contenu, disponibilité,
textes de la fiche en français et en anglais (tools/listing.py), pages d'assistance et de confidentialité,
copyright, coordonnées et notes pour la vérification, choix du build, texte « À tester ».
Les captures d'écran sont déposées par tools/captures.py, l'achat intégré est complété par tools/iap.py :
ici, on vérifie seulement qu'ils sont là.
Puis, seulement si store/release.json dit "submit": true, envoie la version avec le Pass Carrure.

Peut être relancé sans risque : ce qui est déjà en place est gardé. Le rapport est public : il ne contient
ni nom de personne, ni adresse, ni téléphone.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY ; BUNDLE_ID (une autre app du compte, pour reprendre
le copyright et les coordonnées de vérification) ; RELEASE_BUILD, SUBMIT, WITHDRAW pour forcer store/release.json ;
STATUS=1 pour seulement lire où en sont la version, la vérification, les builds et l'achat (rien n'est modifié).
"""
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

import jwt

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from listing import AGE, BETA_NOTES, CATEGORIES, DUO, LOCALES, MARKETING, PRIVACY, REVIEW, SUPPORT, WHATS_NEW  # noqa: E402

API = "https://api.appstoreconnect.apple.com"
with open(os.path.join(HERE, "..", "capacitor.config.json"), encoding="utf-8") as f:
    BUNDLE = json.load(f)["appId"]
with open(os.path.join(HERE, "..", "store", "release.json"), encoding="utf-8") as f:
    PLAN = json.load(f)
BUILD = (os.environ.get("RELEASE_BUILD") or str(PLAN.get("build") or "")).strip()
SUBMIT = (os.environ.get("SUBMIT") or ("1" if PLAN.get("submit") else "0")) == "1"
WITHDRAW = (os.environ.get("WITHDRAW") or ("1" if PLAN.get("withdraw") else "0")) == "1"
STATUS = (os.environ.get("STATUS") or "0") == "1"
# La version que ces outils préparent : celle de store/release.json. Une autre version n'est jamais touchée.
TARGET = str(PLAN.get("version") or "").strip()
# "replaces" : le numéro d'une première version jamais mise en vente, que la version visée remplace. Retirée de la
# vérification (ou encore en préparation), elle prend le nouveau numéro : Apple ne permet pas d'ouvrir une
# deuxième version tant que la première n'a pas été en vente. Sans effet une fois le remplacement fait.
REPLACES = str(PLAN.get("replaces") or "").strip()
# ENSURE=1 : seulement s'assurer que cette version existe sur la fiche (la créer si c'est une mise à jour d'une
# app déjà en vente), puis s'arrêter. Le flux le fait avant de déposer les captures.
ENSURE = (os.environ.get("ENSURE") or "0") == "1"
# "manual" : la version approuvée attend que tu appuies sur « Publier ». "auto" : elle sort dès l'accord d'Apple.
RELEASE_TYPE = "AFTER_APPROVAL" if PLAN.get("release") == "auto" else "MANUAL"
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
LIVE = ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")
# Une version qui n'est plus nulle part : ni en préparation, ni chez Apple, ni en vente.
GONE = ("REPLACED_WITH_NEW_VERSION", "REMOVED_FROM_SALE", "DEVELOPER_REMOVED_FROM_SALE")
# D'autres apps du même compte, où le copyright et les coordonnées de vérification ont déjà été saisis.
SIBLINGS = (os.environ.get("BUNDLE_ID") or "", "com.padelup.lumenclash", "com.padelup.clapet")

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
                for _, items in ((x.get("meta") or {}).get("associatedErrors") or {}).items():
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


def purchases():
    return call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50").get("data", [])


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
    for x in purchases():
        print("ACHAT  ", x["attributes"].get("productId"), "|", x["attributes"].get("state"))
    sys.exit(0)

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

# ---------------------------------------------------------------- la version
def label(v):
    return f"{v['attributes'].get('versionString')} {v['attributes'].get('appStoreState')}"


def version_key(text):
    return tuple(int(x) for x in re.findall(r"\d+", text or ""))


all_versions = versions()
version = next((v for v in all_versions if v["attributes"].get("appStoreState") in EDITABLE), None)
if version and TARGET and version["attributes"].get("versionString") != TARGET:
    ours = version["attributes"].get("appStoreState") in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED")
    never_sold = not any(v["attributes"].get("appStoreState") in LIVE + GONE for v in all_versions)
    if (REPLACES and version["attributes"].get("versionString") == REPLACES and ours and never_sold
            and version_key(TARGET) > version_key(REPLACES)):
        r = step(f"version {REPLACES} renommée en {TARGET} (jamais mise en vente, remplacée avant sa vérification)",
                 call("PATCH", f"/v1/appStoreVersions/{version['id']}", {"data": {
                     "type": "appStoreVersions", "id": version["id"], "attributes": {"versionString": TARGET}}}))
        if "error" in r:
            sys.exit(1)
        version["attributes"]["versionString"] = TARGET
    else:
        # Par exemple une 1.0 refusée par Apple alors qu'on prépare la 1.1 : la reprendre se décide, ça ne se fait
        # pas d'office.
        print(f"       la version modifiable est la {label(version)} ; store/release.json vise la {TARGET} : rien n'est fait")
        sys.exit(0)
if not version:
    same = next((v for v in all_versions if v["attributes"].get("versionString") == TARGET), None)
    busy = [v for v in all_versions if v["attributes"].get("appStoreState") not in LIVE + GONE]
    live = [v for v in all_versions if v["attributes"].get("appStoreState") in LIVE]
    if same:
        print(f"       la version {label(same)} n'est plus modifiable : rien à préparer")
    elif busy:
        print(f"       la version {label(busy[0])} est encore chez Apple : la {TARGET or 'suivante'} sera créée quand elle sera en vente")
    elif live and TARGET and version_key(TARGET) > max(version_key(v["attributes"].get("versionString")) for v in all_versions):
        # Une mise à jour : Apple reprend les textes et les captures de la version en vente.
        r = step(f"version {TARGET} créée (mise à jour de la {live[0]['attributes'].get('versionString')} en vente)",
                 call("POST", "/v1/appStoreVersions", {"data": {
                     "type": "appStoreVersions",
                     "attributes": {"platform": "IOS", "versionString": TARGET, "releaseType": RELEASE_TYPE},
                     "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
        version = r.get("data")
    else:
        print("       aucune version modifiable :", [label(v) for v in all_versions])
    if not version:
        for sub in call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&limit=5").get("data", []):
            print("       demande de vérification :", sub["attributes"].get("state"))
        sys.exit(1 if problems else 0)
vid = version["id"]
print("VERSION", label(version))
if ENSURE:
    sys.exit(0)
# Une autre version existe : celle-ci est une mise à jour, Apple demande alors le texte « Nouveautés ».
UPDATE = any(v["id"] != vid for v in versions())
NEWS = WHATS_NEW.get(version["attributes"].get("versionString")) or {}
if UPDATE and not NEWS:
    problems.append("texte des nouveautés")
    print("ÉCHEC  pas de texte « Nouveautés » dans listing.py pour la version", version["attributes"].get("versionString"))

# ---------------------------------------------------------------- fiche de l'app
# Pour une mise à jour, tout ceci a été réglé et accepté avec la version en vente : on n'y retouche pas.
if UPDATE:
    print("ok     fiche de l'app déjà en place avec la version en vente : catégories, prix, âge, droits, pays,")
    print("       nom et sous-titre gardés tels quels")
else:
    infos = call("GET", f"/v1/apps/{app_id}/appInfos").get("data", [])
    info = next((i for i in infos if (i["attributes"].get("appStoreState") or i["attributes"].get("state"))
                 not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")), infos[0])
    info_id = info["id"]
    rel = {"primaryCategory": {"data": {"type": "appCategories", "id": CATEGORIES[0]}}}
    if len(CATEGORIES) > 1:
        rel["secondaryCategory"] = {"data": {"type": "appCategories", "id": CATEGORIES[1]}}
    step("catégories " + " / ".join(CATEGORIES), call("PATCH", f"/v1/appInfos/{info_id}",
         {"data": {"type": "appInfos", "id": info_id, "relationships": rel}}))

    # Prix : l'app est gratuite (base France). Un prix déjà choisi à la main n'est pas changé d'office.
    manual = call("GET", f"/v1/appPriceSchedules/{app_id}/manualPrices?include=appPricePoint&limit=50")
    paid = [x for x in manual.get("included", []) if x["type"] == "appPricePoints"
            and float(x["attributes"].get("customerPrice") or 0) > 0]
    if manual.get("data") and paid:
        problems.append("prix")
        print("ÉCHEC  la fiche porte déjà un prix payant : laissé tel quel, à régler à la main")
    elif manual.get("data"):
        print("ok     app gratuite (déjà en place)")
    else:
        point, url = None, f"/v1/apps/{app_id}/appPricePoints?filter[territory]=FRA&limit=200"
        while url and not point:
            page = call("GET", url)
            point = next((p for p in page.get("data", []) if float(p["attributes"].get("customerPrice") or -1) == 0.0), None)
            url = (page.get("links", {}).get("next") or "").replace(API, "") or None
        if not point:
            problems.append("prix")
            print("ÉCHEC  palier gratuit introuvable")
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
        rated = call("GET", f"/v1/appInfos/{info_id}").get("data", {}).get("attributes", {})
        print("       âge calculé par Apple :", rated.get("appStoreAgeRating") or "pas encore indiqué")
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

# ---------------------------------------------------------------- textes dans chaque langue
have_i = {} if UPDATE else {l["attributes"]["locale"]: l for l in get_all(f"/v1/appInfos/{info_id}/appInfoLocalizations?limit=50")}
have_v = {l["attributes"]["locale"]: l for l in get_all(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50")}
print("       langues déjà sur la fiche :", ", ".join(sorted(have_v if UPDATE else have_i)) or "aucune")
done = 0
for loc, m in LOCALES.items():
    before = len(problems)
    if not UPDATE:
        attrs_i = {"subtitle": m["subtitle"], "privacyPolicyUrl": PRIVACY}
        if loc in have_i:
            # Le nom saisi à la création de la fiche reste tel quel.
            print(f"       nom {loc} gardé : « {have_i[loc]['attributes'].get('name')} »")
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
    if UPDATE and NEWS.get(loc):
        attrs_v["whatsNew"] = NEWS[loc]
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
print(f"ok     textes en place : {done} langue(s) sur {len(LOCALES)}" + (" | avec les nouveautés" if UPDATE and NEWS else "")
      + (" | iPhone Duo annoncé" if DUO else ""))
for loc in sorted(set(have_v) - set(LOCALES)):
    print(f"       langue {loc} présente sur la fiche mais sans texte ici : laissée telle quelle")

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
    seen = set()
    for bundle in SIBLINGS:
        if bundle and bundle != BUNDLE and bundle not in seen:
            seen.add(bundle)
            found = call("GET", f"/v1/apps?filter[bundleId]={bundle}").get("data", [])
            if found:
                yield found[0]["id"]


owner = None
mine = (version["attributes"].get("copyright") or "").strip()
if mine:
    hidden.add(mine)
    print("ok     copyright déjà saisi, gardé")
else:
    for other in other_apps():
        for v in call("GET", f"/v1/apps/{other}/appStoreVersions?limit=5").get("data", []):
            c = v["attributes"].get("copyright")
            if c:
                owner = c.split(" ", 1)[1] if c[:4].isdigit() and " " in c else c
                hidden.add(owner)
                break
        if owner:
            break
attrs = {"releaseType": RELEASE_TYPE}
if not mine:
    attrs["copyright"] = f"{time.gmtime().tm_year} {owner or 'PadelUp'}"
step(("copyright" + (" (repris d'une autre app du compte)" if owner else " (par défaut)") + " et " if not mine else "")
     + "sortie " + ("dès l'accord d'Apple" if RELEASE_TYPE == "AFTER_APPROVAL" else "à la main après l'accord d'Apple"),
     call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid, "attributes": attrs}}))

detail = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
KEYS = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")
who = {k: (detail or {}).get("attributes", {}).get(k) for k in KEYS}
who = {k: v for k, v in who.items() if v}
source = "déjà sur la fiche"
if len(who) < 4:
    source = "reprises d'une autre app du compte"
    candidates = [f"/v1/apps/{app_id}/betaAppReviewDetail"] + [f"/v1/apps/{o}/betaAppReviewDetail" for o in other_apps()]
    for path in candidates:
        contact = call("GET", path).get("data", {}).get("attributes", {}) or {}
        found = {k: contact.get(k) for k in KEYS if contact.get(k)}
        if len(found) == 4:
            who = found
            break
hidden.update(who.values())
print("       coordonnées de vérification :", source if len(who) == 4 else f"incomplètes ({len(who)}/4), à saisir à la main")
if len(who) < 4:
    problems.append("coordonnées de vérification")
attrs = {**who, "notes": REVIEW, "demoAccountRequired": False}
if detail:
    step("coordonnées et notes pour la vérification", call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}",
         {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs}}))
else:
    step("coordonnées et notes pour la vérification", call("POST", "/v1/appStoreReviewDetails", {"data": {
        "type": "appStoreReviewDetails", "attributes": attrs,
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))

# ---------------------------------------------------------------- captures d'écran (déposées par captures.py)
def shots_state():
    """Par langue : le nombre de captures, combien Apple n'a pas fini de traiter, combien sont pour l'iPhone Duo."""
    out = {}
    for loc, l in have_v.items():
        total = pending = duo = 0
        for s_ in call("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get("data", []):
            for x in call("GET", f"/v1/appScreenshotSets/{s_['id']}/appScreenshots?limit=20").get("data", []):
                total += 1
                pending += ((x["attributes"].get("assetDeliveryState") or {}).get("state")) != "COMPLETE"
                duo += (s_.get("attributes") or {}).get("screenshotDisplayType") == "APP_IPHONE_DUO"
        out[loc] = (total, pending, duo)
    return out


for loc, (total, pending, duo) in sorted(shots_state().items()):
    print(f"       captures {loc} : {total}" + (f", dont {duo} pour l'iPhone Duo" if duo else "")
          + (f", dont {pending} encore en traitement" if pending else ""))
    if not total:
        problems.append(f"captures {loc}")
    elif DUO and loc in LOCALES and not duo:
        # La fiche annonce l'iPhone Duo : elle doit le montrer.
        problems.append(f"captures iPhone Duo {loc}")

# ---------------------------------------------------------------- le build
def find_build():
    path = f"/v1/builds?filter[app]={app_id}&sort=-uploadedDate&limit=10"
    if BUILD:
        path += f"&filter[version]={BUILD}"
    # seulement les builds compilés avec le numéro de CETTE version
    path += f"&filter[preReleaseVersion.version]={version['attributes'].get('versionString')}"
    return call("GET", path).get("data", [])


build = None
for attempt in range(50 if (BUILD or SUBMIT) else 1):
    builds = find_build()
    states = [(b["attributes"].get("version"), b["attributes"].get("processingState")) for b in builds]
    build = next((b for b in builds if b["attributes"].get("processingState") == "VALID" and not b["attributes"].get("expired")), None)
    if build or any(s == "FAILED" for _, s in states) or not (BUILD or SUBMIT):
        break
    print(f"       build {BUILD or '(le plus récent)'} pas encore prêt chez Apple ({states or 'pas encore reçu'}), nouvel essai")
    time.sleep(30)
if build:
    number = build["attributes"].get("version")
    step(f"build {number} choisi pour la version", call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build",
         {"data": {"type": "builds", "id": build["id"]}}))
    if build["attributes"].get("usesNonExemptEncryption") is None:
        # L'app n'ouvre aucune connexion : rien à déclarer (comme dans Info.plist).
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
    problems.append("build")

# ---------------------------------------------------------------- qui peut essayer le build (lecture seule)
groups = call("GET", f"/v1/apps/{app_id}/betaGroups?limit=50").get("data", [])
internal = [g for g in groups if g["attributes"].get("isInternalGroup")]
testers = 0
for g in internal:
    count = len(get_all(f"/v1/betaGroups/{g['id']}/betaTesters?limit=200&fields[betaTesters]=state"))
    testers += count
    print(f"       TestFlight : un groupe interne, {count} testeur(s)",
          "| reçoit tous les builds" if g["attributes"].get("hasAccessToAllBuilds") else "| builds à ajouter à la main")
if not testers:
    print("RESTE  TestFlight : aucun testeur interne. Pour essayer l'app sur un iPhone : App Store Connect, TestFlight,")
    print("       « Tests internes », créer un groupe et s'y ajouter.")

# ---------------------------------------------------------------- où en est l'achat intégré
# Vérifié avant toute demande de vérification : un achat incomplet ne doit pas laisser une demande à moitié faite.
IN_SUBMISSION = ("READY_FOR_REVIEW", "WAITING_FOR_REVIEW", "IN_REVIEW")
DONE = ("APPROVED", "ACCEPTED", "READY_FOR_SALE", "READY_FOR_DISTRIBUTION")
SENDABLE = ("READY_TO_SUBMIT", "DEVELOPER_ACTION_NEEDED", "REJECTED")
iaps = purchases()
for x in iaps:
    pid, state = x["attributes"].get("productId"), x["attributes"].get("state")
    print("ACHAT  ", pid, "|", state)
    if state not in IN_SUBMISSION + DONE + SENDABLE:
        problems.append(f"achat {pid} incomplet ({state})")
if not iaps:
    problems.append("achat intégré absent")

# ---------------------------------------------------------------- envoi à Apple
if not SUBMIT:
    print("\nPRÊT (pas d'envoi demandé)" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
    sys.exit(0 if not problems else 1)
if problems:
    print("\nPAS ENVOYÉ : il reste des points à régler :", ", ".join(problems))
    sys.exit(1)

# Les captures doivent avoir été traitées par Apple.
for attempt in range(30):
    pending = sum(state[1] for state in shots_state().values())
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
for x in iaps:
    pid, state = x["attributes"].get("productId"), x["attributes"].get("state")
    if state in IN_SUBMISSION or state in DONE:
        print(f"ok     achat {pid} déjà dans une demande ou accepté ({state})")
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
    print("À la main : page de la version > « Achats intégrés et abonnements » > cocher le Pass Carrure, puis « Ajouter pour vérification ».")
    sys.exit(1)

step("ENVOI À LA VÉRIFICATION D'APPLE", call("PATCH", f"/v1/reviewSubmissions/{sub_id}", {"data": {
    "type": "reviewSubmissions", "id": sub_id, "attributes": {"submitted": True}}}))
time.sleep(8)
for item in call("GET", f"/v1/reviewSubmissions/{sub_id}/items?limit=20").get("data", []):
    print("       dans la demande :", item["attributes"].get("state"))
for x in purchases():
    print("ACHAT  ", x["attributes"].get("productId"), "|", x["attributes"].get("state"))
print("ÉTAT   version :", call("GET", f"/v1/appStoreVersions/{vid}").get("data", {}).get("attributes", {}).get("appStoreState"))
print("\nENVOYÉ" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
sys.exit(1 if problems else 0)
