"""SOMEWHO : remplit le brouillon de la fiche App Store (textes, catégories, âge, captures, build).

N'envoie la version à la vérification d'Apple qu'en mode submit, demandé à la main (jamais sur un simple push).

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
  MODE   check (par défaut : lit et rapporte, ne change rien), apply (remplit le brouillon)
         ou submit (remplit le brouillon, ouvre la vente dans tous les pays sauf la Chine continentale si aucun
         pays n'est choisi, puis envoie la version à la vérification d'Apple ; BUILD est alors obligatoire)
  FORCE  1 = remplace aussi les textes déjà saisis à la main (sinon ils sont laissés tels quels)
  BUILD  numéro du build à rattacher à la version (vide = le plus récent déjà traité par Apple)

Le rapport est public (branche ci-somewho-store) : aucune coordonnée ni nom de personne n'y est écrit.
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
STORE = os.path.join(HERE, "..", "store")
BUNDLE = "com.padelup.somewho"
SUBMIT = os.environ.get("MODE", "check") == "submit"
APPLY = SUBMIT or os.environ.get("MODE", "check") == "apply"
FORCE = os.environ.get("FORCE") == "1"
BUILD = os.environ.get("BUILD", "").strip()
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
# Type de jeu de captures chez Apple -> préfixe des fichiers dans store/shots (ex. iphone-fr-1.jpg)
SHOT_SETS = [("APP_IPHONE_67", "iphone"), ("APP_IPAD_PRO_3GEN_129", "ipad")]

listing = json.load(open(os.path.join(STORE, "listing.json"), encoding="utf8"))
todo = []      # ce qui reste à faire à la main
problems = []  # ce qui a échoué


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(path if path.startswith("http") else API + path, method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        try:
            errors = json.loads(e.read().decode()).get("errors", [])
            detail = " | ".join(f"{x.get('code')}: {x.get('detail')}" for x in errors)[:500]
        except Exception:
            errors, detail = [], ""
        return {"error": e.code, "detail": detail, "errors": errors}
    except Exception as e:  # réseau
        return {"error": "réseau", "detail": str(e)[:200]}


def change(label, method, path, body):
    """Une écriture : faite en mode apply, seulement annoncée en mode check."""
    if not APPLY:
        print("à faire", label)
        return {}
    r = call(method, path, body)
    if "error" in r:
        problems.append(label)
        print("ÉCHEC  ", label, "->", r["error"], r["detail"])
    else:
        print("ok     ", label)
    return r


def ours(key, have, value):
    """Vrai si la valeur en place vient de ce script ou figure dans les valeurs à remplacer du dépôt
    (listing.json, "replace") : elle peut alors être mise à jour sans FORCE."""
    if have in listing.get("replace", {}).get(key, []):
        return True
    if key.endswith("Url"):
        return have.split("/")[:3] == value.split("/")[:3]
    return False


def fill(kind, rid, current, wanted, label):
    """Remplit les champs vides ; un champ saisi à la main et différent n'est remplacé qu'avec FORCE=1."""
    attrs = {}
    for key, value in wanted.items():
        have = current.get(key) or ""
        if not value or have == value:
            continue
        if have and not FORCE and not ours(key, have, value):
            print("laissé ", f"{label} · {key} : déjà saisi à la main, différent du dépôt")
            continue
        attrs[key] = value
    if not attrs:
        print("ok     ", label, "(déjà à jour)")
        return
    change(f"{label} : {', '.join(attrs)}", "PATCH", f"/v1/{kind}/{rid}", {"data": {"type": kind, "id": rid, "attributes": attrs}})


print("MODE", "submit" if SUBMIT else "apply" if APPLY else "check", "| FORCE" if FORCE else "")
if SUBMIT and not BUILD:
    print("ÉCHEC   le mode submit demande le numéro du build à envoyer (BUILD)")
    sys.exit(1)
apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}").get("data", [])
if not apps:
    print("ÉCHEC   fiche introuvable pour", BUNDLE)
    sys.exit(1)
app = apps[0]
app_id = app["id"]
print("APP    ", app_id, "|", app["attributes"]["name"], "| langue principale", app["attributes"].get("primaryLocale"))

# ---------------------------------------------------------------- version
versions = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])
for v in versions:
    print("VERSION", v["attributes"].get("versionString"), v["attributes"].get("appStoreState"))
version = next((v for v in versions if v["attributes"].get("appStoreState") in EDITABLE), None)
if not version:
    if versions:
        print("aucune version modifiable : rien n'est changé")
        sys.exit(0)
    r = change("version 1.0.0 créée", "POST", "/v1/appStoreVersions", {"data": {
        "type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": "1.0.0", "releaseType": "MANUAL"},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})
    version = r.get("data")
    if not version:
        print("pas de version : la suite ne peut pas être préparée")
        sys.exit(1 if APPLY else 0)
vid = version["id"]

# Le numéro de version de la fiche doit être celui du build (1.0.0), sinon le build ne peut pas y être rattaché.
app_version = json.load(open(os.path.join(HERE, "..", "app", "app.json"), encoding="utf8"))["expo"]["version"]
va = version["attributes"]
attrs = {}
if va.get("versionString") != app_version:
    attrs["versionString"] = app_version
# Sortie à la main : après l'accord d'Apple, l'app n'est publiée que lorsque quelqu'un appuie sur le bouton.
if va.get("releaseType") != "MANUAL":
    attrs["releaseType"] = "MANUAL"
if not va.get("copyright"):
    # Le titulaire des droits : repris d'une autre app du compte, jamais écrit dans ce dépôt public.
    owner = None
    for other in call("GET", "/v1/apps?limit=200").get("data", []):
        if other["id"] == app_id:
            continue
        for ov in call("GET", f"/v1/apps/{other['id']}/appStoreVersions?limit=3").get("data", []):
            c = ov["attributes"].get("copyright")
            if c:
                owner = c.split(" ", 1)[1] if c[:4].isdigit() and " " in c else c
                break
        if owner:
            break
    if owner:
        attrs["copyright"] = f"{time.gmtime().tm_year} {owner}"
    else:
        todo.append("copyright (titulaire des droits) à saisir sur la fiche")
if attrs:
    change("version : " + ", ".join(k if k != "copyright" else "copyright repris d'une autre app du compte" for k in attrs),
           "PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid, "attributes": attrs}})
else:
    print("ok      version (numéro, sortie manuelle, copyright)")

# ---------------------------------------------------------------- textes par langue
locs = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50").get("data", [])}
for locale, text in listing["locales"].items():
    wanted = {k: text.get(k) for k in ("description", "keywords", "promotionalText", "supportUrl", "marketingUrl")}
    if locale not in locs:
        r = change(f"textes {locale} (langue ajoutée)", "POST", "/v1/appStoreVersionLocalizations", {"data": {
            "type": "appStoreVersionLocalizations", "attributes": {"locale": locale, **{k: v for k, v in wanted.items() if v}},
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        if r.get("data"):
            locs[locale] = r["data"]
    else:
        fill("appStoreVersionLocalizations", locs[locale]["id"], locs[locale]["attributes"], wanted, f"textes {locale}")
for locale in locs:
    if locale not in listing["locales"]:
        print("info   ", f"langue {locale} présente sur la fiche mais pas dans le dépôt : laissée telle quelle")

# ---------------------------------------------------------------- nom, sous-titre, confidentialité, catégories
infos = call("GET", f"/v1/apps/{app_id}/appInfos").get("data", [])
info = next((i for i in infos if i["attributes"].get("appStoreState") not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")), infos[0] if infos else None)
if info:
    info_id = info["id"]
    ilocs = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/appInfos/{info_id}/appInfoLocalizations?limit=50").get("data", [])}
    for locale, text in listing["locales"].items():
        wanted = {k: text.get(k) for k in ("name", "subtitle", "privacyPolicyUrl")}
        if locale in ilocs:
            fill("appInfoLocalizations", ilocs[locale]["id"], ilocs[locale]["attributes"], wanted, f"nom et sous-titre {locale}")
        else:
            change(f"nom et sous-titre {locale} (langue ajoutée)", "POST", "/v1/appInfoLocalizations", {"data": {
                "type": "appInfoLocalizations", "attributes": {"locale": locale, **{k: v for k, v in wanted.items() if v}},
                "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info_id}}}}})

    cats = call("GET", f"/v1/appInfos/{info_id}?include=primaryCategory,secondaryCategory").get("data", {}).get("relationships", {})
    have = [(cats.get(k, {}).get("data") or {}).get("id") for k in ("primaryCategory", "secondaryCategory")]
    want = [listing["primaryCategory"], listing.get("secondaryCategory")]
    if have == want:
        print("ok      catégories", " / ".join(filter(None, want)))
    elif have[0] and not FORCE:
        print("laissé  catégories : déjà choisies à la main", have)
    else:
        rel = {"primaryCategory": {"data": {"type": "appCategories", "id": want[0]}}}
        if want[1]:
            rel["secondaryCategory"] = {"data": {"type": "appCategories", "id": want[1]}}
        change("catégories " + " / ".join(filter(None, want)), "PATCH", f"/v1/appInfos/{info_id}",
               {"data": {"type": "appInfos", "id": info_id, "relationships": rel}})

    # ------------------------------------------------------------ classification par âge
    # Discussions entre inconnus, non filtrées à 100 % : 18 ans et plus, et les contenus que des inconnus peuvent écrire.
    age = call("GET", f"/v1/appInfos/{info_id}/ageRatingDeclaration").get("data")
    if age:
        # sharedLocation : le pays de chaque personne (déduit de son adresse IP) est montré aux autres.
        yes = {"messagingAndChat", "userGeneratedContent", "sharedLocation"}
        no = {"advertising", "gambling", "healthOrWellnessTopics", "lootBox", "parentalControls", "ageAssurance",
              "unrestrictedWebAccess", "socialMedia", "socialMediaAgeRestricted", "seventeenPlus", "datingAndRelationships"}
        mild = {"profanityOrCrudeHumor", "matureOrSuggestiveThemes", "sexualContentOrNudity"}
        none = {"alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons",
                "medicalOrTreatmentInformation", "sexualContentGraphicAndNudity", "horrorOrFearThemes", "violenceCartoonOrFantasy",
                "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic"}
        want = {}
        for k in age["attributes"]:
            if k in yes:
                want[k] = True
            elif k in no:
                want[k] = False
            elif k in mild:
                want[k] = "INFREQUENT_OR_MILD"
            elif k in none:
                want[k] = "NONE"
            elif k == "ageRatingOverrideV2":
                want[k] = "EIGHTEEN_PLUS"
            elif k == "ageRatingOverride" and "ageRatingOverrideV2" not in age["attributes"]:
                want[k] = "SEVENTEEN_PLUS"
        diff = {k: v for k, v in want.items() if age["attributes"].get(k) != v}
        if diff:
            r = change("classification par âge : 18 ans et plus, messagerie entre inconnus", "PATCH", f"/v1/ageRatingDeclarations/{age['id']}",
                       {"data": {"type": "ageRatingDeclarations", "id": age["id"], "attributes": want}})
            if "error" in r and "sharedLocation" in want:
                # Question récente : si Apple refuse notre réponse, le reste passe quand même.
                rest = {k: v for k, v in want.items() if k != "sharedLocation"}
                r = change("classification par âge, sans la question sur la position", "PATCH", f"/v1/ageRatingDeclarations/{age['id']}",
                           {"data": {"type": "ageRatingDeclarations", "id": age["id"], "attributes": rest}})
                todo.append("classification par âge : répondre à la main à la question sur le partage de position (oui : le pays est montré aux autres)")
                if "error" not in r and problems and problems[-1].startswith("classification par âge : 18"):
                    problems.pop()
                want = rest
            if "error" in r:
                # L'âge minimum imposé change de nom d'une version de l'API à l'autre : on envoie au moins le reste.
                rest = {k: v for k, v in want.items() if not k.startswith("ageRatingOverride")}
                r = change("classification par âge, sans l'âge minimum imposé", "PATCH", f"/v1/ageRatingDeclarations/{age['id']}",
                           {"data": {"type": "ageRatingDeclarations", "id": age["id"], "attributes": rest}})
                todo.append("classification par âge : choisir « 18+ » à la main (Informations sur l'app > Classification par âge)")
                if "error" not in r and problems and problems[-1].startswith("classification par âge"):
                    problems.pop()  # le reste est passé : il ne manque que l'âge minimum, noté dans ce qui reste à faire
        else:
            print("ok      classification par âge (18 ans et plus)")
        unknown = [k for k in age["attributes"] if k not in want and age["attributes"][k] is None and k not in ("kidsAgeBand", "ageRatingOverride", "koreaAgeRatingOverride", "developerAgeRatingInfoUrl", "gracRatingClassificationNumber")]
        if unknown:
            todo.append("questions de classification par âge sans réponse : " + ", ".join(unknown))

# ---------------------------------------------------------------- droits, prix
if app["attributes"].get("contentRightsDeclaration") != "DOES_NOT_USE_THIRD_PARTY_CONTENT":
    change("droits sur le contenu : aucun contenu de tiers", "PATCH", f"/v1/apps/{app_id}",
           {"data": {"type": "apps", "id": app_id, "attributes": {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}}})
else:
    print("ok      droits sur le contenu")

schedule = call("GET", f"/v1/apps/{app_id}/appPriceSchedule?include=manualPrices")
if [x for x in schedule.get("included", []) if x["type"] == "appPrices"]:
    print("ok      prix déjà défini")
else:
    point, url = None, f"/v1/apps/{app_id}/appPricePoints?filter[territory]=FRA&limit=200"
    while url and not point:
        page = call("GET", url)
        point = next((p for p in page.get("data", []) if float(p["attributes"].get("customerPrice") or -1) == float(listing["price"])), None)
        url = page.get("links", {}).get("next")
    if point:
        change("prix : gratuit", "POST", "/v1/appPriceSchedules", {
            "data": {"type": "appPriceSchedules", "relationships": {
                "app": {"data": {"type": "apps", "id": app_id}},
                "baseTerritory": {"data": {"type": "territories", "id": "FRA"}},
                "manualPrices": {"data": [{"type": "appPrices", "id": "${prix}"}]}}},
            "included": [{"type": "appPrices", "id": "${prix}", "attributes": {"startDate": None},
                          "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": point["id"]}}}}]})
    else:
        todo.append("prix à choisir sur la fiche")

# Les pays de vente sont une décision du propriétaire : ce script ne les choisit qu'en mode submit, et seulement
# si rien n'est choisi. Tous les pays sauf la Chine continentale, où une app doit d'abord être déclarée aux autorités.
if call("GET", f"/v1/apps/{app_id}/appAvailabilityV2").get("data"):
    print("ok      pays de vente déjà choisis")
elif SUBMIT:
    territories, url = [], "/v1/territories?limit=200"
    while url:
        page = call("GET", url)
        territories += [t["id"] for t in page.get("data", [])]
        url = page.get("links", {}).get("next")
    # Apple veut la liste complète : la Chine continentale y figure, marquée indisponible.
    change(f"pays de vente : {len(territories) - 1} pays (tous sauf la Chine continentale), nouveaux pays inclus", "POST", "/v2/appAvailabilities", {
        "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
            "app": {"data": {"type": "apps", "id": app_id}},
            "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": "${" + t + "}"} for t in territories]}}},
        "included": [{"type": "territoryAvailabilities", "id": "${" + t + "}", "attributes": {"available": t != "CHN"},
                      "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in territories]})
else:
    todo.append("pays de vente à choisir (Tarifs et disponibilité)")

# ---------------------------------------------------------------- notes et coordonnées pour la vérification
detail = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
have = (detail or {}).get("attributes", {})
attrs = {}
# Des notes qui commencent comme celles du dépôt ont été écrites par ce script : elles suivent le dépôt.
written_here = (have.get("notes") or "")[:80] == listing["reviewNotes"][:80]
if have.get("notes") != listing["reviewNotes"] and (FORCE or written_here or not have.get("notes")):
    attrs["notes"] = listing["reviewNotes"]
if have.get("demoAccountRequired") is not False:
    attrs["demoAccountRequired"] = False
if not have.get("contactEmail"):
    # Coordonnées déjà données à Apple pour cette app ou une autre du compte : reprises sans être affichées.
    contact = call("GET", f"/v1/apps/{app_id}/betaAppReviewDetail").get("data", {}).get("attributes", {})
    if not contact.get("contactEmail"):
        for other in call("GET", "/v1/apps?limit=200").get("data", []):
            contact = call("GET", f"/v1/apps/{other['id']}/betaAppReviewDetail").get("data", {}).get("attributes", {})
            if contact.get("contactEmail"):
                break
    found = {k: contact.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail") if contact.get(k)}
    if len(found) == 4:
        attrs.update(found)
    else:
        todo.append("coordonnées de la personne à joindre pendant la vérification (prénom, nom, téléphone, e-mail)")
if attrs:
    label = "vérification : " + ", ".join("coordonnées reprises du compte" if k == "contactEmail" else k for k in attrs if not k.startswith("contact") or k == "contactEmail")
    if detail:
        change(label, "PATCH", f"/v1/appStoreReviewDetails/{detail['id']}",
               {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs}})
    else:
        change(label, "POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
               "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
else:
    print("ok      notes et coordonnées pour la vérification")

# ---------------------------------------------------------------- captures d'écran
shots_dir = os.path.join(STORE, "shots")
for locale, loc in locs.items():
    if locale not in listing["locales"] or not loc.get("id"):
        continue
    lang = locale[:2]
    sets = call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets").get("data", [])
    for shot_type, prefix in SHOT_SETS:
        files = [os.path.join(shots_dir, f"{prefix}-{lang}-{i}.jpg") for i in range(1, 11)]
        files = [f for f in files if os.path.exists(f)]
        if not files:
            todo.append(f"captures {prefix} {lang} absentes du dépôt")
            continue
        s = next((x for x in sets if x["attributes"].get("screenshotDisplayType") == shot_type), None)
        shots = call("GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots").get("data", []) if s else []
        wanted = sorted(hashlib.md5(open(f, "rb").read()).hexdigest() for f in files)
        if wanted == sorted((x["attributes"].get("sourceFileChecksum") or "") for x in shots):
            # Apple traite chaque image après l'envoi : on dit où elle en est.
            states = [(x["attributes"].get("assetDeliveryState") or {}).get("state") for x in shots]
            refused = states.count("FAILED")
            waiting = len([x for x in states if x not in ("COMPLETE", "FAILED")])
            if refused:
                problems.append(f"captures {prefix} {locale} refusées par Apple")
            print("ÉCHEC  " if refused else "ok     ", f"{len(files)} captures {prefix} {locale} (déjà envoyées"
                  + (f", {refused} refusées par Apple" if refused else "") + (f", {waiting} encore en traitement" if waiting else "") + ")")
            continue
        if shots and not FORCE and not all((x["attributes"].get("fileName") or "").startswith(prefix + "-") for x in shots):
            print("laissé ", f"captures {prefix} {locale} : d'autres images ont été déposées à la main")
            continue
        if not APPLY:
            print("à faire", f"{len(files)} captures {prefix} {locale}")
            continue
        if not s:
            r = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": shot_type},
                     "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})
            if "error" in r:
                problems.append(f"captures {prefix} {locale}")
                print("ÉCHEC  ", f"jeu de captures {shot_type} {locale} ->", r["error"], r["detail"])
                continue
            s = r["data"]
        for old in shots:
            call("DELETE", f"/v1/appScreenshots/{old['id']}")
        sent = 0
        for f in files:
            data = open(f, "rb").read()
            r = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots",
                     "attributes": {"fileName": os.path.basename(f), "fileSize": len(data)},
                     "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": s["id"]}}}}})
            if "error" in r:
                print("ÉCHEC  ", os.path.basename(f), "->", r["error"], r["detail"])
                continue
            sid = r["data"]["id"]
            try:
                for op in r["data"]["attributes"].get("uploadOperations", []):
                    req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                                 headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
                    urllib.request.urlopen(req, timeout=120).read()
            except Exception as e:
                print("ÉCHEC  ", os.path.basename(f), "-> envoi du fichier :", str(e)[:120])
                continue
            r = call("PATCH", f"/v1/appScreenshots/{sid}", {"data": {"type": "appScreenshots", "id": sid,
                     "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
            if "error" in r:
                print("ÉCHEC  ", os.path.basename(f), "->", r["error"], r["detail"])
            else:
                sent += 1
        print("ok     " if sent == len(files) else "ÉCHEC  ", f"{sent}/{len(files)} captures {prefix} {locale}")
        if sent != len(files):
            problems.append(f"captures {prefix} {locale}")

# ---------------------------------------------------------------- build
current = call("GET", f"/v1/appStoreVersions/{vid}/build").get("data")
query = f"/v1/builds?filter[app]={app_id}&filter[processingState]=VALID&sort=-uploadedDate&limit=5"
if BUILD:
    query += f"&filter[version]={BUILD}"
builds = [b for b in call("GET", query).get("data", []) if not b["attributes"].get("expired")]
if not builds:
    todo.append(f"build {BUILD or ''} pas encore disponible : relancer quand TestFlight l'affiche".replace("  ", " "))
elif current and current["id"] == builds[0]["id"]:
    print("ok      build", builds[0]["attributes"].get("version"), "déjà rattaché")
else:
    change(f"build {builds[0]['attributes'].get('version')} rattaché à la version", "PATCH", f"/v1/appStoreVersions/{vid}/relationships/build",
           {"data": {"type": "builds", "id": builds[0]["id"]}})

# ---------------------------------------------------------------- envoi à la vérification (mode submit seulement)
def explain(r):
    """Ce qu'Apple reproche à un envoi, ligne par ligne : ses messages nomment les champs manquants."""
    for e in r.get("errors", []):
        print("        ", e.get("code"), "-", e.get("detail"))
        for group in ((e.get("meta") or {}).get("associatedErrors") or {}).values():
            for x in group:
                print("           ·", x.get("code"), "-", x.get("detail"))


sent = False
if SUBMIT and problems:
    print("ÉCHEC   envoi à la vérification annulé : le brouillon n'a pas pu être rempli en entier")
elif SUBMIT and not builds:
    problems.append("envoi à la vérification")
    print(f"ÉCHEC   envoi à la vérification annulé : le build {BUILD} n'est pas encore disponible chez Apple")
elif SUBMIT:
    if builds[0]["attributes"].get("usesNonExemptEncryption") is None:
        # Seulement HTTPS et WebSocket chiffré : aucun chiffrement soumis à déclaration (comme dans app.json).
        change("build : pas de chiffrement soumis à déclaration", "PATCH", f"/v1/builds/{builds[0]['id']}",
               {"data": {"type": "builds", "id": builds[0]["id"], "attributes": {"usesNonExemptEncryption": False}}})
    # Un envoi resté ouvert d'un essai précédent est repris plutôt que doublé.
    opened = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW").get("data", [])
    sub = opened[0] if opened else call("POST", "/v1/reviewSubmissions", {"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}).get("data")
    if not sub:
        problems.append("envoi à la vérification")
        print("ÉCHEC   envoi à la vérification : la demande n'a pas pu être ouverte")
    else:
        items = call("GET", f"/v1/reviewSubmissions/{sub['id']}/items").get("data", [])
        r = {} if items else call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
            "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        if "error" not in r:
            r = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {
                "type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
        if "error" in r:
            problems.append("envoi à la vérification")
            print("ÉCHEC   envoi à la vérification refusé par Apple ->", r["error"])
            explain(r)
        else:
            sent = True
            print("ok      version", app_version, "build", builds[0]["attributes"].get("version"), "envoyée à la vérification d'Apple :",
                  r.get("data", {}).get("attributes", {}).get("state"))

# ---------------------------------------------------------------- ce que l'API d'Apple ne permet pas
if sent:
    todo.append("après l'accord d'Apple : appuyer sur « Publier cette version » (la sortie est réglée sur manuelle)")
else:
    todo.append("questionnaire « Confidentialité de l'app » à remplir sur App Store Connect (réponses dans somewho/store/README.md)")
    todo.append("envoi à la vérification : relancer ce script en mode submit, ou le faire à la main")

print("\nRESTE À FAIRE À LA MAIN")
for t in todo:
    print(" -", t)
print("\nBILAN  ", "à revoir : " + ", ".join(problems) if problems else ("envoyée à la vérification" if sent else "brouillon rempli" if APPLY else "lecture seule, rien n'a été changé"))
sys.exit(1 if problems else 0)
