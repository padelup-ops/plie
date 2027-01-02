"""AYAHDUO : l'état de la fiche App Store (textes, captures, build, classification, prix, abonnements), et ce qui
manque avant de pouvoir la soumettre.

Ne change rien et ne soumet rien : ce fichier ne fait que lire. Le rapport ne contient ni clé ni coordonnée (pour le
contact de la vérification, il dit seulement si chaque champ est rempli).

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY. L'identifiant vient de ayahduo/project.yml (APP_BUNDLE_ID).
"""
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
project = (HERE.parent / "project.yml").read_text()
BUNDLE = re.search(r"^\s*APP_BUNDLE_ID:\s*(\S+)", project, re.M).group(1)
missing, problems = [], []


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(path):
    req = urllib.request.Request(path if path.startswith("http") else API + path,
                                 headers={"Authorization": "Bearer " + token()})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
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


def read(path, what):
    """Une lecture. Une erreur est notée et rend un résultat vide."""
    r = call(path)
    if "error" in r:
        print(f"ÉCHEC   lecture {what} -> {r['error']} {r['detail']}")
        problems.append(what)
        return {}
    return r


def pages(path, what):
    out, included, url = [], [], path
    while url:
        page = read(url, what)
        out += page.get("data", []) if isinstance(page.get("data"), list) else [page["data"]] if page.get("data") else []
        included += page.get("included", [])
        url = (page.get("links") or {}).get("next")
    return out, included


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


apps, _ = pages(f"/v1/apps?filter[bundleId]={BUNDLE}", "appli")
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
    cat1 = ((rel.get("primaryCategory") or {}).get("data") or {}).get("id")
    cat2 = ((rel.get("secondaryCategory") or {}).get("data") or {}).get("id")
    print(f"INFO    état {i.get('state') or i.get('appStoreState')} | âge {i.get('appStoreAgeRating') or i.get('ageRating')} | "
          f"tranche enfants {i.get('kidsAgeBand')} | catégories {cat1} / {cat2}")
    if not cat1:
        need("catégorie principale")
    age = by.get(("ageRatingDeclarations", ((rel.get("ageRatingDeclaration") or {}).get("data") or {}).get("id")))
    answers = {k: v for k, v in attrs(age).items() if v is not None}
    print(f"        classification d'âge : {len(answers)} réponse(s) données" + (f" | {json.dumps(answers, ensure_ascii=False)[:600]}" if answers else ""))
    if not answers:
        need("questionnaire de classification d'âge")
    locs = [by[("appInfoLocalizations", d["id"])] for d in ((rel.get("appInfoLocalizations") or {}).get("data") or [])
            if ("appInfoLocalizations", d["id"]) in by]
    for loc in locs:
        l = attrs(loc)
        print(f"        {l.get('locale')} : nom « {l.get('name')} » | sous-titre « {l.get('subtitle')} » | confidentialité {l.get('privacyPolicyUrl') or 'VIDE'}")
        if not l.get("privacyPolicyUrl"):
            need(f"adresse de la politique de confidentialité ({l.get('locale')})")
        if not l.get("subtitle"):
            need(f"sous-titre ({l.get('locale')})")
    if "fr-FR" not in [attrs(x).get("locale") for x in locs]:
        need("fiche française (nom et sous-titre)")

# --- La version : textes, captures, build, notes de vérification
print("\n=== Version ===")
versions, inc = pages(f"/v1/apps/{APP}/appStoreVersions?include=appStoreVersionLocalizations,build,appStoreReviewDetail&limit=5", "versions")
by = {(x["type"], x["id"]): x for x in inc}
if not versions:
    need("aucune version de l'appli")
for version in versions:
    v = attrs(version)
    rel = version.get("relationships") or {}
    print(f"VERSION {v.get('versionString')} | {v.get('platform')} | état {v.get('appVersionState') or v.get('appStoreState')} | "
          f"copyright {filled(v.get('copyright'))} | sortie {v.get('releaseType')}")
    if not v.get("copyright"):
        need("copyright")
    build = by.get(("builds", ((rel.get("build") or {}).get("data") or {}).get("id")))
    print(f"        build rattaché : {attrs(build).get('version') if build else 'AUCUN'}")
    if not build:
        need("build rattaché à la version")
    review = by.get(("appStoreReviewDetails", ((rel.get("appStoreReviewDetail") or {}).get("data") or {}).get("id")))
    r = attrs(review)
    print("        vérification : " + (" | ".join(
        [f"prénom {filled(r.get('contactFirstName'))}", f"nom {filled(r.get('contactLastName'))}", f"téléphone {filled(r.get('contactPhone'))}",
         f"courriel {filled(r.get('contactEmail'))}", f"notes {len(r.get('notes') or '')} caractères", f"compte de démo demandé : {r.get('demoAccountRequired')}"])
        if review else "AUCUNE INFORMATION"))
    if not review or not all(r.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")):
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
        for key, label in (("description", "description"), ("keywords", "mots-clés"), ("supportUrl", "adresse d'assistance")):
            if not l.get(key):
                need(f"{label} ({tongue})")
        sets, shots = pages(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets?include=appScreenshots&limit=50", f"captures {tongue}")
        states = {s["id"]: (attrs(s).get("assetDeliveryState") or {}).get("state") for s in shots}
        if not sets:
            need(f"captures d'écran ({tongue})")
            print(f"           captures : AUCUNE")
        for one in sets:
            ids = [d["id"] for d in (((one.get("relationships") or {}).get("appScreenshots") or {}).get("data") or [])]
            print(f"           captures {attrs(one).get('screenshotDisplayType')} : {len(ids)} | états {sorted(set(states.get(i) or '?' for i in ids))}")
    if "fr-FR" not in [attrs(x).get("locale") for x in locs]:
        need("textes français de la version")

# --- Les builds envoyés
print("\n=== Builds ===")
builds, _ = pages(f"/v1/builds?filter[app]={APP}&sort=-uploadedDate&limit=10", "builds")
for b in builds[:6]:
    x = attrs(b)
    print(f"BUILD   {x.get('version')} | {x.get('processingState')} | envoyé {str(x.get('uploadedDate'))[:16]} | expiré {x.get('expired')} | "
          f"chiffrement non exempté {x.get('usesNonExemptEncryption')}")
if not builds:
    need("aucun build reçu par Apple")

# --- Le prix et les pays
print("\n=== Prix et pays ===")
schedule = call(f"/v1/apps/{APP}/appPriceSchedule?include=baseTerritory,manualPrices")
if "error" in schedule:
    print("PRIX    non défini ->", schedule["error"], schedule["detail"][:160])
    need("prix de l'appli (gratuite, achats intégrés)")
else:
    base = (((schedule.get("data") or {}).get("relationships") or {}).get("baseTerritory") or {}).get("data") or {}
    print(f"PRIX    défini | pays de référence {base.get('id')} | {len([x for x in schedule.get('included', []) if x['type'] == 'appPrices'])} prix posé(s)")
avail = call(f"/v1/apps/{APP}/appAvailabilityV2?include=territoryAvailabilities&limit[territoryAvailabilities]=50")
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

print("\nBILAN  ", "rien ne manque côté fiche" if not missing and not problems else
      f"{len(missing)} manque(s)" + (f", {len(problems)} lecture(s) ratée(s)" if problems else ""))
for m in missing:
    print("   -", m)
