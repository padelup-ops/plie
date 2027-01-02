"""AYAHDUO : l'état de la fiche App Store (textes, captures, build, classification, prix, abonnements), ce qui manque
avant de pouvoir la soumettre, et de quoi compléter ce qui peut l'être sans rien décider à la place de l'éditeur.

  MODE=check (par défaut) : lit et dit ce qui manque, ne change rien.
  MODE=apply : complète ce qui manque. Un champ déjà rempli n'est jamais remplacé.
     - les adresses d'assistance et de confidentialité (le site de l'appli, ayahduo/site) ;
     - les captures d'écran, faites par tools/screens.py (dossier IMAGES) ;
     - le copyright et le contact pour la vérification, repris des autres applis du même compte ;
     - le build : le plus récent qu'Apple a validé (BUILD=latest : remplace aussi un build déjà rattaché par le
       plus récent, après un nouvel envoi) ;
     - le titulaire du compte dans le groupe de test interne, pour qu'il puisse installer le build.

Ne soumet JAMAIS rien à la vérification d'Apple : cela reste un geste à part.

Le rapport ne contient ni clé ni coordonnée : pour le contact et le copyright, il dit seulement « rempli » ou « vide ».
Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY. L'identifiant vient de ayahduo/project.yml (APP_BUNDLE_ID).
"""
import collections
import hashlib
import json
import os
import pathlib
import re
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
HERE = pathlib.Path(__file__).resolve().parent
APPLY = os.environ.get("MODE", "check").strip() == "apply"
IMAGES = pathlib.Path(os.environ["IMAGES"]) if os.environ.get("IMAGES") else None
NEWEST = os.environ.get("BUILD", "").strip() == "latest"
project = (HERE.parent / "project.yml").read_text()
BUNDLE = re.search(r"^\s*APP_BUNDLE_ID:\s*(\S+)", project, re.M).group(1)
SITE = "https://ayahduo.netlify.app"
SUPPORT = {"en-US": SITE + "/en/", "fr-FR": SITE + "/fr/"}
PRIVACY = {"en-US": SITE + "/en/privacy.html", "fr-FR": SITE + "/fr/privacy.html"}
# L'emplacement d'App Store Connect pour chaque jeu d'images de tools/screens.py.
DISPLAYS = {"iphone": "APP_IPHONE_67", "ipad": "APP_IPAD_PRO_3GEN_129"}
missing, problems, todo, done = [], [], [], []


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(path if path.startswith("http") else API + path, method=method,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=90) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            detail = " | ".join(f"{x.get('code')}: {x.get('detail')}" for x in json.loads(text).get("errors", []))[:400]
        except Exception:
            detail = text[:300]
        return {"error": e.code, "detail": detail}
    except Exception as e:  # réseau
        return {"error": "réseau", "detail": str(e)[:200]}


def read(path, what, quiet=False):
    """Une lecture. Une erreur est notée et rend un résultat vide."""
    r = call("GET", path)
    if "error" in r:
        if not quiet:
            print(f"ÉCHEC   lecture {what} -> {r['error']} {r['detail']}")
            problems.append(what)
        return {}
    return r


def pages(path, what, quiet=False):
    out, included, url = [], [], path
    while url:
        page = read(url, what, quiet)
        data = page.get("data")
        out += data if isinstance(data, list) else [data] if data else []
        included += page.get("included", [])
        url = (page.get("links") or {}).get("next")
    return out, included


def change(label, method, path, body):
    """Une écriture : faite en mode apply, seulement annoncée en mode check. Rend None si elle n'a pas eu lieu."""
    if not APPLY:
        print("à faire", label)
        todo.append(label)
        return None
    r = call(method, path, body)
    if "error" in r:
        problems.append(label)
        print("ÉCHEC  ", label, "->", r["error"], r["detail"])
        return None
    print("fait   ", label)
    done.append(label)
    return r


def attrs(item):
    return (item or {}).get("attributes") or {}


def filled(value):
    return "rempli" if value not in (None, "", []) else "VIDE"


def need(label):
    missing.append(label)
    print("MANQUE ", label)


def short(text, n=70):
    text = (text or "").replace("\n", " ⏎ ")
    return text if len(text) <= n else text[:n] + "…"


def ref(item, name):
    return (((item.get("relationships") or {}).get(name) or {}).get("data") or {})


# --- Ce que les autres applis du compte disent déjà : le titulaire du copyright et le contact de la vérification
def house():
    """Le copyright et le contact les plus fréquents parmi les autres applis du compte. Rien n'en est affiché."""
    holders, contacts = collections.Counter(), collections.Counter()
    others, _ = pages("/v1/apps?limit=200", "autres applis", quiet=True)
    for other in [o for o in others if o["id"] != APP][:40]:
        versions, inc = pages(f"/v1/apps/{other['id']}/appStoreVersions?limit=3&include=appStoreReviewDetail", "autre appli", quiet=True)
        for v in versions[:3]:
            text = re.sub(r"^\s*(©|\(c\)|copyright)?\s*\d{4}(\s*[-–]\s*\d{4})?\s*", "", attrs(v).get("copyright") or "", flags=re.I).strip()
            if text:
                holders[text] += 1
        for d in [x for x in inc if x["type"] == "appStoreReviewDetails"]:
            c = tuple((attrs(d).get(k) or "").strip() for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail"))
            if all(c):
                contacts[c] += 1
    return (holders.most_common(1)[0] if holders else (None, 0)), (contacts.most_common(1)[0] if contacts else (None, 0))


def upload(set_id, path, name):
    data = path.read_bytes()
    r = call("POST", "/v1/appScreenshots", {"data": {
        "type": "appScreenshots", "attributes": {"fileName": name, "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})
    if "error" in r:
        return r
    shot = r["data"]["id"]
    try:
        for op in r["data"]["attributes"].get("uploadOperations", []):
            req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                         headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
            urllib.request.urlopen(req, timeout=180).read()
    except Exception as e:
        return {"error": "envoi", "detail": str(e)[:200]}
    return call("PATCH", f"/v1/appScreenshots/{shot}", {"data": {
        "type": "appScreenshots", "id": shot, "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})


def screenshots(loc_id, tongue):
    """Les captures de cette langue : un jeu par appareil, rempli s'il est vide ou incomplet."""
    sets, shots = pages(f"/v1/appStoreVersionLocalizations/{loc_id}/appScreenshotSets?include=appScreenshots&limit=50", f"captures {tongue}")
    states = {s["id"]: (attrs(s).get("assetDeliveryState") or {}).get("state") for s in shots}
    have = {}
    for one in sets:
        ids = [d["id"] for d in (((one.get("relationships") or {}).get("appScreenshots") or {}).get("data") or [])]
        have[attrs(one).get("screenshotDisplayType")] = (one["id"], ids)
        print(f"           captures {attrs(one).get('screenshotDisplayType')} : {len(ids)} | états {sorted(set(states.get(i) or '?' for i in ids))}")
    for device, display in DISPLAYS.items():
        files = sorted((IMAGES / tongue / device).glob("*.png")) if IMAGES else []
        set_id, ids = have.get(display, (None, []))
        good = [i for i in ids if states.get(i) == "COMPLETE"]
        if ids and len(good) == len(ids) and (not files or len(ids) >= len(files)):
            continue
        if not files:
            need(f"captures d'écran {device} ({tongue})")
            continue
        label = f"captures {device} ({tongue}) : {len(files)} images"
        if not APPLY:
            need(f"captures d'écran {device} ({tongue})")
            print("à faire", label)
            todo.append(label)
            continue
        for old in ids:  # un jeu à moitié envoyé : on repart de zéro
            call("DELETE", f"/v1/appScreenshots/{old}")
        if not set_id:
            r = call("POST", "/v1/appScreenshotSets", {"data": {
                "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display},
                "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc_id}}}}})
            if "error" in r:
                problems.append(label)
                print("ÉCHEC  ", label, "-> jeu :", r["error"], r["detail"])
                continue
            set_id = r["data"]["id"]
        sent = 0
        for f in files:
            r = upload(set_id, f, f"{tongue}-{device}-{f.name}")
            if "error" in r:
                problems.append(f"{label} : {f.name}")
                print("ÉCHEC  ", f"capture {device} ({tongue}) {f.name}", "->", r["error"], r["detail"])
                break
            sent += 1
        if sent == len(files):
            print("fait   ", label)
            done.append(label)


print("MODE   ", "apply" if APPLY else "check", "| images :", "oui" if IMAGES else "non")
apps = [x for x in pages(f"/v1/apps?filter[bundleId]={BUNDLE}&limit=200", "appli")[0] if attrs(x).get("bundleId") == BUNDLE]
if not apps:
    print("ÉCHEC   aucune appli pour", BUNDLE)
    raise SystemExit(1)
app = apps[0]
APP = app["id"]
a = attrs(app)
print(f"APPLI   {APP} | {a.get('name')} | langue principale {a.get('primaryLocale')} | identifiant {a.get('bundleId')}")
print(f"        droits sur le contenu tiers : {a.get('contentRightsDeclaration') or 'NON DÉCLARÉ'}")
if not a.get("contentRightsDeclaration"):
    need("déclaration des droits sur le contenu tiers (l'appli affiche des traductions et des récitations d'autrui)")

# --- Les informations de l'appli : nom, sous-titre, catégories, classification d'âge, politique de confidentialité
print("\n=== Informations de l'appli ===")
infos, inc = pages(f"/v1/apps/{APP}/appInfos?include=appInfoLocalizations,primaryCategory,secondaryCategory,ageRatingDeclaration&limit=10", "informations")
by = {(x["type"], x["id"]): x for x in inc}
for info in infos:
    i = attrs(info)
    rel = info.get("relationships") or {}
    cat1, cat2 = ref(info, "primaryCategory").get("id"), ref(info, "secondaryCategory").get("id")
    print(f"INFO    état {i.get('state') or i.get('appStoreState')} | âge {i.get('appStoreAgeRating') or i.get('ageRating')} | "
          f"tranche enfants {i.get('kidsAgeBand')} | catégories {cat1} / {cat2}")
    if not cat1:
        need("catégorie principale")
    answers = {k: v for k, v in attrs(by.get(("ageRatingDeclarations", ref(info, "ageRatingDeclaration").get("id")))).items() if v is not None}
    print(f"        classification d'âge : {len(answers)} réponse(s) données")
    if not answers:
        need("questionnaire de classification d'âge")
    locs = [by[("appInfoLocalizations", d["id"])] for d in ((rel.get("appInfoLocalizations") or {}).get("data") or [])
            if ("appInfoLocalizations", d["id"]) in by]
    for loc in locs:
        l = attrs(loc)
        tongue = l.get("locale")
        print(f"        {tongue} : nom « {l.get('name')} » | sous-titre « {l.get('subtitle')} » | confidentialité {l.get('privacyPolicyUrl') or 'VIDE'}")
        if not l.get("privacyPolicyUrl"):
            if tongue in PRIVACY:
                if change(f"adresse de confidentialité ({tongue}) : {PRIVACY[tongue]}", "PATCH", f"/v1/appInfoLocalizations/{loc['id']}", {"data": {
                        "type": "appInfoLocalizations", "id": loc["id"], "attributes": {"privacyPolicyUrl": PRIVACY[tongue]}}}) is None:
                    need(f"adresse de la politique de confidentialité ({tongue})")
            else:
                need(f"adresse de la politique de confidentialité ({tongue})")
        elif tongue in PRIVACY and l.get("privacyPolicyUrl") != PRIVACY[tongue]:
            print(f"        note : l'adresse de confidentialité ({tongue}) n'est pas celle du site, laissée telle quelle")
        if not l.get("subtitle"):
            need(f"sous-titre ({tongue})")
    if "fr-FR" not in [attrs(x).get("locale") for x in locs]:
        need("fiche française (nom et sous-titre)")

# --- La version : textes, captures, build, notes de vérification
print("\n=== Version ===")
versions, inc = pages(f"/v1/apps/{APP}/appStoreVersions?include=appStoreVersionLocalizations,build,appStoreReviewDetail&limit=5", "versions")
by = {(x["type"], x["id"]): x for x in inc}
builds, _ = pages(f"/v1/builds?filter[app]={APP}&sort=-uploadedDate&limit=10", "builds")
valid = [b for b in builds if attrs(b).get("processingState") == "VALID" and not attrs(b).get("expired")]
holder = contact = None
if not versions:
    need("aucune version de l'appli")
for version in versions:
    v = attrs(version)
    rel = version.get("relationships") or {}
    state = v.get("appVersionState") or v.get("appStoreState")
    print(f"VERSION {v.get('versionString')} | {v.get('platform')} | état {state} | copyright {filled(v.get('copyright'))} | sortie {v.get('releaseType')}")
    editable = state in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
    if not editable:
        print("        cette version n'est plus modifiable : rien n'y est touché")
        continue
    review = by.get(("appStoreReviewDetails", ref(version, "appStoreReviewDetail").get("id")))
    r = attrs(review)
    has_contact = bool(review) and all(r.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail"))
    if not v.get("copyright") or not has_contact:
        (holder, holder_n), (contact, contact_n) = house()

    if not v.get("copyright"):
        if holder and change(f"copyright, sur le modèle de {holder_n} autre(s) version(s) du compte", "PATCH", f"/v1/appStoreVersions/{version['id']}", {"data": {
                "type": "appStoreVersions", "id": version["id"], "attributes": {"copyright": f"{time.gmtime().tm_year} {holder}"}}}) is not None:
            pass
        else:
            need("copyright")

    build = by.get(("builds", ref(version, "build").get("id")))
    print(f"        build rattaché : {attrs(build).get('version') if build else 'AUCUN'}")
    if not build:
        if valid and change(f"build {attrs(valid[0]).get('version')} rattaché à la version", "PATCH", f"/v1/appStoreVersions/{version['id']}/relationships/build",
                            {"data": {"type": "builds", "id": valid[0]["id"]}}) is not None:
            pass
        else:
            need("build rattaché à la version")
    elif valid and build["id"] != valid[0]["id"]:
        if NEWEST:
            change(f"build {attrs(valid[0]).get('version')} rattaché à la version, à la place du build {attrs(build).get('version')}", "PATCH",
                   f"/v1/appStoreVersions/{version['id']}/relationships/build", {"data": {"type": "builds", "id": valid[0]["id"]}})
        else:
            print(f"        note : un build plus récent existe ({attrs(valid[0]).get('version')}), le build rattaché est laissé tel quel (BUILD=latest pour le remplacer)")

    print("        vérification : " + (" | ".join(
        [f"prénom {filled(r.get('contactFirstName'))}", f"nom {filled(r.get('contactLastName'))}", f"téléphone {filled(r.get('contactPhone'))}",
         f"courriel {filled(r.get('contactEmail'))}", f"notes {len(r.get('notes') or '')} caractères", f"compte de démo demandé : {r.get('demoAccountRequired')}"])
        if review else "AUCUNE INFORMATION"))
    if not has_contact:
        fields = dict(zip(("contactFirstName", "contactLastName", "contactPhone", "contactEmail"), contact)) if contact else None
        label = f"contact de la vérification, repris de {contact_n} autre(s) fiche(s) du compte"
        if fields and review:
            ok = change(label, "PATCH", f"/v1/appStoreReviewDetails/{review['id']}", {"data": {
                "type": "appStoreReviewDetails", "id": review["id"], "attributes": fields}})
        elif fields:
            ok = change(label, "POST", "/v1/appStoreReviewDetails", {"data": {
                "type": "appStoreReviewDetails", "attributes": fields,
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}})
        else:
            ok = None
        if ok is None:
            need("contact pour la vérification d'Apple (prénom, nom, téléphone, courriel)")
    if not (r.get("notes") or "").strip():
        need("notes pour la vérification")

    locs = [by[("appStoreVersionLocalizations", d["id"])] for d in ((rel.get("appStoreVersionLocalizations") or {}).get("data") or [])
            if ("appStoreVersionLocalizations", d["id"]) in by]
    for loc in locs:
        l = attrs(loc)
        tongue = l.get("locale")
        print(f"        {tongue} : description {len(l.get('description') or '')} caractères | mots-clés « {short(l.get('keywords'), 110)} » | "
              f"texte promotionnel {len(l.get('promotionalText') or '')} | assistance {l.get('supportUrl') or 'VIDE'} | site {l.get('marketingUrl') or 'vide'}")
        for key, label in (("description", "description"), ("keywords", "mots-clés")):
            if not l.get(key):
                need(f"{label} ({tongue})")
        if not l.get("supportUrl"):
            if tongue not in SUPPORT or change(f"adresse d'assistance ({tongue}) : {SUPPORT[tongue]}", "PATCH", f"/v1/appStoreVersionLocalizations/{loc['id']}", {"data": {
                    "type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": {"supportUrl": SUPPORT[tongue]}}}) is None:
                need(f"adresse d'assistance ({tongue})")
        screenshots(loc["id"], tongue)
    if "fr-FR" not in [attrs(x).get("locale") for x in locs]:
        need("textes français de la version")

# --- Les builds envoyés
print("\n=== Builds ===")
for b in builds[:6]:
    x = attrs(b)
    print(f"BUILD   {x.get('version')} | {x.get('processingState')} | envoyé {str(x.get('uploadedDate'))[:16]} | expiré {x.get('expired')} | "
          f"chiffrement non exempté {x.get('usesNonExemptEncryption')}")
if not builds:
    need("aucun build reçu par Apple")

# --- Le groupe de test interne : le titulaire du compte doit pouvoir installer le build
print("\n=== TestFlight ===")
groups, _ = pages(f"/v1/apps/{APP}/betaGroups?limit=50", "groupes de test")
for g in [x for x in groups if attrs(x).get("isInternalGroup")]:
    testers, _ = pages(f"/v1/betaGroups/{g['id']}/betaTesters?limit=200", "testeurs")
    print(f"GROUPE  {attrs(g).get('name')} | interne | testeurs : {len(testers)}")      # un nombre, jamais les noms
    if testers:
        continue
    owners, _ = pages("/v1/users?filter[roles]=ACCOUNT_HOLDER&limit=5", "titulaire du compte", quiet=True)
    if not owners:
        print("        le titulaire du compte n'est pas lisible avec cette clé : à ajouter à la main (TestFlight › Groupe interne)")
        continue
    o = attrs(owners[0])
    change("titulaire du compte ajouté au groupe de test interne", "POST", "/v1/betaTesters", {"data": {
        "type": "betaTesters", "attributes": {"email": o.get("username"), "firstName": o.get("firstName"), "lastName": o.get("lastName")},
        "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": g["id"]}]}}}})

# --- Le prix et les pays
print("\n=== Prix et pays ===")
schedule = call("GET", f"/v1/apps/{APP}/appPriceSchedule?include=baseTerritory,manualPrices")
if "error" in schedule:
    print("PRIX    non défini ->", schedule["error"], schedule["detail"][:160])
    need("prix de l'appli (gratuite, achats intégrés)")
else:
    base = ref(schedule.get("data") or {}, "baseTerritory")
    print(f"PRIX    défini | pays de référence {base.get('id')} | {len([x for x in schedule.get('included', []) if x['type'] == 'appPrices'])} prix posé(s)")
avail = call("GET", f"/v1/apps/{APP}/appAvailabilityV2?include=territoryAvailabilities&limit[territoryAvailabilities]=50")
if "error" in avail:
    print("PAYS    non définis ->", avail["error"], avail["detail"][:160])
    need("pays de vente")
else:
    on = [x for x in avail.get("included", []) if attrs(x).get("available")]
    print(f"PAYS    nouveaux pays inclus d'office : {attrs(avail.get('data')).get('availableInNewTerritories')} | {len(on)} pays ouverts sur les 50 premiers lus")

# --- Les abonnements
print("\n=== Abonnements ===")
groups, inc = pages(f"/v1/apps/{APP}/subscriptionGroups?include=subscriptions&limit=20", "abonnements")
for s in [x for x in inc if x["type"] == "subscriptions"]:
    x = attrs(s)
    print(f"ABO     {x.get('productId')} | {x.get('state')} | partage familial {x.get('familySharable')}")
    if x.get("state") == "MISSING_METADATA":
        need(f"abonnement incomplet : {x.get('productId')}")

print("\n=== Ce que l'API ne montre pas ===")
print("- l'étiquette de confidentialité (« Données non collectées ») : à vérifier dans App Store Connect ;")
print("- la case « Conçu pour les enfants » : voir « tranche enfants » plus haut (None = non cochée).")

print("\nBILAN  ", f"{len(done)} chose(s) faite(s), " if APPLY else f"{len(todo)} chose(s) que le mode apply ferait, ",
      "rien ne manque" if not missing else f"{len(missing)} manque(s)", f", {len(problems)} échec(s)" if problems else "", sep="")
for m in missing:
    print("   -", m)
print("Rien n'a été soumis à Apple.")
