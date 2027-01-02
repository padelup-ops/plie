"""ROSACE : complète la fiche App Store et, seulement si on le demande, envoie la version à la vérification d'Apple.

La fiche se crée à la main (store/fiche.md, section 2) : l'API d'Apple ne le permet pas. Cet outil ne remplace rien
de ce qui est saisi : il ajoute les langues qui manquent (anglais, japonais), complète ce qui est resté vide
(catégories, sous-titre, mots-clés, texte promotionnel, description, droits sur le contenu, prix,
disponibilité, copyright, coordonnées et notes pour la vérification), choisit le build et règle la sortie.
La classification par âge n'est jamais modifiée : elle est seulement lue.
Les captures d'écran sont déposées par tools/captures.py, les adresses des pages par tools/links.py : ici, on
vérifie seulement qu'elles sont là.
Puis, seulement si store/release.json dit "submit": true (ou SUBMIT=1), envoie la version à Apple.
(Repris de savegif/tools/release.py, sans achat intégré ni extension de messagerie.)

Peut être relancé sans risque. Le rapport est public : il ne contient ni nom de personne, ni adresse, ni téléphone.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY ; BUNDLE_ID (une autre app du compte, pour reprendre
le copyright et les coordonnées de vérification) ; RELEASE_BUILD, SUBMIT, WITHDRAW pour forcer store/release.json ;
STATUS=1 pour seulement lire où en sont la version, la vérification et les builds (rien n'est modifié) ;
PRICE=1 pour poser le prix de store/release.json, même par-dessus un autre, et rien d'autre.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from listing import BETA_NOTES, CATEGORIES, LIMITS, LOCALES, REVIEW, news as news_text, our_news, outdated, with_pass  # noqa: E402

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.rosace"
with open(os.path.join(HERE, "..", "store", "release.json"), encoding="utf-8") as f:
    PLAN = json.load(f)
BUILD = (os.environ.get("RELEASE_BUILD") or str(PLAN.get("build") or "")).strip()
SUBMIT = (os.environ.get("SUBMIT") or ("1" if PLAN.get("submit") else "0")) == "1"
WITHDRAW = (os.environ.get("WITHDRAW") or ("1" if PLAN.get("withdraw") else "0")) == "1"
STATUS = (os.environ.get("STATUS") or "0") == "1"
PRICE_ONLY = (os.environ.get("PRICE") or "0") == "1"
# "manual" : la version approuvée attend que tu appuies sur « Publier ». "auto" : elle sort dès l'accord d'Apple.
RELEASE_TYPE = "AFTER_APPROVAL" if PLAN.get("release") == "auto" else "MANUAL"
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
# D'autres apps du même compte, où le copyright et les coordonnées de vérification ont déjà été saisis.
SIBLINGS = (os.environ.get("BUNDLE_ID") or "", "com.padelup.savegif", "com.padelup.carrure", "com.padelup.lumenclash",
            "com.padelup.clapet")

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


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")
if "error" in apps:
    print("ÉCHEC  lecture de la fiche impossible : HTTP", apps["error"], apps.get("detail", ""))
    sys.exit(1)
if not apps.get("data"):
    # Pas une erreur : tant que la fiche n'est pas créée à la main, il n'y a simplement rien à compléter.
    print("FICHE  à créer à la main pour", BUNDLE, ": voir rosace/store/fiche.md, section 2. Rien n'est fait.")
    sys.exit(0)
app_id = apps["data"][0]["id"]
app_attrs = apps["data"][0]["attributes"]
print("FICHE  ", app_id, "| langue principale", app_attrs.get("primaryLocale"))

# ---------------------------------------------------------------- lecture seule : où en est-on ?
if STATUS:
    for v in versions():
        a = v["attributes"]
        print("VERSION", a.get("versionString"), a.get("appStoreState"), "| sortie", a.get("releaseType"),
              "| copyright", "saisi" if (a.get("copyright") or "").strip() else "vide")
        b = call("GET", f"/v1/appStoreVersions/{v['id']}/build").get("data") or {}
        print("        build choisi :", (b.get("attributes") or {}).get("version") or "aucun")
        d = (call("GET", f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data") or {}).get("attributes") or {}
        print("        coordonnées de vérification :",
              sum(1 for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail") if d.get(k)), "sur 4",
              "| notes :", len(d.get("notes") or ""), "caractères")
        for l in get_all(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations?limit=50"):
            la = l["attributes"]
            shots = 0
            for s_ in call("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get("data", []):
                shots += len(call("GET", f"/v1/appScreenshotSets/{s_['id']}/appScreenshots?limit=20").get("data", []))
            print("        ", la.get("locale"), "| description", len(la.get("description") or ""), "| mots-clés", len(la.get("keywords") or ""),
                  "| promo", len(la.get("promotionalText") or ""), "| captures", shots,
                  "| nouveautés « %s »" % (la.get("whatsNew") or "").strip().split("\n")[0][:70])
    for i in call("GET", f"/v1/apps/{app_id}/appInfos?include=primaryCategory,secondaryCategory").get("data", []):
        r = i.get("relationships", {})
        print("INFOS  ", i["attributes"].get("appStoreState") or i["attributes"].get("state"),
              "| catégories", ((r.get("primaryCategory") or {}).get("data") or {}).get("id") or "aucune", "/",
              ((r.get("secondaryCategory") or {}).get("data") or {}).get("id") or "aucune",
              "| âge", i["attributes"].get("appStoreAgeRating") or "non calculé")
        for l in get_all(f"/v1/appInfos/{i['id']}/appInfoLocalizations?limit=50"):
            print("        ", l["attributes"].get("locale"), "| nom « %s »" % l["attributes"].get("name"),
                  "| sous-titre « %s »" % (l["attributes"].get("subtitle") or ""))
    print("DROITS SUR LE CONTENU", app_attrs.get("contentRightsDeclaration") or "pas encore déclarés")
    print("DISPONIBILITÉ", "définie" if call("GET", f"/v1/apps/{app_id}/appAvailabilityV2").get("data") else "pas encore définie")
    for sub in call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&limit=10").get("data", []):
        print("VÉRIFICATION", sub["attributes"].get("state"), "| envoyée le", sub["attributes"].get("submittedDate"))
    for b in call("GET", f"/v1/builds?filter[app]={app_id}&sort=-uploadedDate&limit=6").get("data", []):
        a = b["attributes"]
        print("BUILD  ", a.get("version"), "|", a.get("processingState"), "| reçu le", a.get("uploadedDate"), "| expiré" if a.get("expired") else "")
    for x in call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50").get("data", []):
        print("ACHAT  ", x["attributes"].get("productId"), "|", x["attributes"].get("state"))
    sys.exit(0)

# Prix du téléchargement, en euros pour la France, dans store/release.json (« 0 » : gratuit) ; Apple calcule les autres pays.
# Tant qu'il est vide, rien ne part en vérification. Un prix payant déjà posé n'est remplacé que par le mode PRICE=1.
def listed_prices():
    manual = call("GET", f"/v1/appPriceSchedules/{app_id}/manualPrices?include=appPricePoint&limit=50")
    if "error" in manual:
        print("       prix illisible : HTTP", manual["error"])
    return [float(x["attributes"].get("customerPrice") or 0) for x in manual.get("included", []) if x["type"] == "appPricePoints"]


def set_price(wanted, replace=False):
    known = listed_prices()
    now = max(known, default=0.0)
    if not wanted:
        problems.append("prix à choisir")
        print(f"       prix à choisir : la fiche porte {now:.2f} EUR")
        return
    goal = float(wanted.replace(",", "."))
    if known and abs(now - goal) < 0.001:
        print(f"ok     prix déjà en place : {now:.2f} EUR (France)")
        return
    if now > 0 and not replace:
        problems.append("prix")
        print(f"ÉCHEC  la fiche porte déjà un autre prix payant ({now:.2f} EUR, demandé {goal:.2f}) : laissé tel quel")
        return
    point, url = None, f"/v1/apps/{app_id}/appPricePoints?filter[territory]=FRA&limit=200"
    while url and not point:
        page = call("GET", url)
        point = next((x for x in page.get("data", []) if abs(float(x["attributes"].get("customerPrice") or -1) - goal) < 0.001), None)
        url = (page.get("links", {}).get("next") or "").replace(API, "") or None
    if not point:
        problems.append("prix")
        print(f"ÉCHEC  aucun palier d'Apple à {goal:.2f} EUR")
        return
    step(f"prix : {goal:.2f} EUR (France), équivalents ailleurs", call("POST", "/v1/appPriceSchedules", {
        "data": {"type": "appPriceSchedules", "relationships": {
            "app": {"data": {"type": "apps", "id": app_id}},
            "baseTerritory": {"data": {"type": "territories", "id": "FRA"}},
            "manualPrices": {"data": [{"type": "appPrices", "id": "${prix}"}]}}},
        "included": [{"type": "appPrices", "id": "${prix}", "attributes": {"startDate": None},
                      "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": point["id"]}}}}]}))


if PRICE_ONLY:
    print("PRIX   avant :", ", ".join(f"{x:.2f} EUR" for x in listed_prices()) or "aucun")
    set_price(str(PLAN.get("price") or "").strip(), replace=True)
    for _ in range(6):
        time.sleep(4)
        after = listed_prices()
        if after == [float(PLAN["price"])]:
            break
    print("PRIX   après :", ", ".join(f"{x:.2f} EUR" for x in after) or "aucun")
    sys.exit(1 if problems or after != [float(PLAN["price"])] else 0)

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
all_versions = versions()
version = next((v for v in all_versions if v["attributes"].get("appStoreState") in EDITABLE), None)
NEXT = str(PLAN.get("version") or "").strip()
if not version and NEXT and all(v["attributes"].get("versionString") != NEXT for v in all_versions) \
        and all(v["attributes"].get("appStoreState") in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_VERSION") for v in all_versions):
    # La version précédente est en vente : on ouvre la suivante. Apple y recopie les textes et les captures.
    r = step(f"version {NEXT} ouverte sur la fiche", call("POST", "/v1/appStoreVersions", {"data": {
        "type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": NEXT, "releaseType": RELEASE_TYPE},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
    if "error" in r:
        sys.exit(1)
    time.sleep(10)
    version = r["data"]
elif version and NEXT and version["attributes"].get("versionString") != NEXT \
        and all(v["attributes"].get("versionString") != NEXT for v in all_versions):
    # Une version retirée de la vérification, jamais mise en vente : la suivante prend sa place sur la fiche.
    r = step(f"version {version['attributes'].get('versionString')} remplacée par la {NEXT}", call("PATCH", f"/v1/appStoreVersions/{version['id']}", {
        "data": {"type": "appStoreVersions", "id": version["id"], "attributes": {"versionString": NEXT}}}))
    if "error" in r:
        sys.exit(1)
    time.sleep(6)
    version = r["data"]
# Une mise à jour porte des « nouveautés » ; une toute première version, non.
UPDATE = any(v["attributes"].get("appStoreState") in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION") for v in all_versions)
if not version:
    print("       aucune version modifiable :",
          [(v["attributes"].get("versionString"), v["attributes"].get("appStoreState")) for v in all_versions])
    for sub in call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&limit=5").get("data", []):
        print("       demande de vérification :", sub["attributes"].get("state"))
    sys.exit(0)
vid = version["id"]
print("VERSION", version["attributes"].get("versionString"), version["attributes"].get("appStoreState"))

# ---------------------------------------------------------------- fiche de l'app
infos = call("GET", f"/v1/apps/{app_id}/appInfos?include=primaryCategory,secondaryCategory").get("data", [])
info = next((i for i in infos if (i["attributes"].get("appStoreState") or i["attributes"].get("state"))
             not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")), infos[0])
info_id = info["id"]
chosen = ((info.get("relationships", {}).get("primaryCategory") or {}).get("data") or {}).get("id")
if chosen:
    print("ok     catégorie déjà choisie, gardée :", chosen)
else:
    rel = {"primaryCategory": {"data": {"type": "appCategories", "id": CATEGORIES[0]}}}
    if len(CATEGORIES) > 1:
        rel["secondaryCategory"] = {"data": {"type": "appCategories", "id": CATEGORIES[1]}}
    step("catégories " + " / ".join(CATEGORIES), call("PATCH", f"/v1/appInfos/{info_id}",
         {"data": {"type": "appInfos", "id": info_id, "relationships": rel}}))

set_price(str(PLAN.get("price") or "").strip())

# Classification par âge : remplie à la main, jamais modifiée ici.
rated = info["attributes"].get("appStoreAgeRating")
print("ok     classification par âge déjà remplie, gardée :" if rated else "       classification par âge :", rated or "pas encore calculée par Apple")
if not rated:
    problems.append("classification par âge à remplir à la main")

# Droits sur le contenu : l'app n'affiche que ce que la personne y a saisi. C'est la réponse de store/fiche.md.
rights = app_attrs.get("contentRightsDeclaration")
if rights:
    print("ok     droits sur le contenu déjà déclarés, gardés :", rights)
else:
    step("droits sur le contenu : pas de contenu de tiers", call("PATCH", f"/v1/apps/{app_id}", {"data": {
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

# ---------------------------------------------------------------- textes dans chaque langue : seulement les champs vides
have_i = {l["attributes"]["locale"]: l for l in get_all(f"/v1/appInfos/{info_id}/appInfoLocalizations?limit=50")}
have_v = {l["attributes"]["locale"]: l for l in get_all(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50")}
print("       langues de la fiche :", ", ".join(sorted(have_v)) or "aucune")
# Les langues d'ici que la fiche n'a pas encore sont ajoutées, avec leurs textes. Une langue voisine déjà présente
# (fr-CA pour fr-FR, en-GB pour en-US) compte : on n'en crée pas une seconde.
for loc, m in LOCALES.items():
    if any(x[:2] == loc[:2] for x in have_v):
        continue
    r = step(f"langue {loc} ajoutée à la version", call("POST", "/v1/appStoreVersionLocalizations", {"data": {
        "type": "appStoreVersionLocalizations",
        "attributes": {"locale": loc, "description": m["description"], "keywords": m["keywords"],
                       "promotionalText": m["promo"]},
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))
    if "error" not in r and not any(x[:2] == loc[:2] for x in have_i):
        step(f"langue {loc} ajoutée aux informations de l'app", call("POST", "/v1/appInfoLocalizations", {"data": {
            "type": "appInfoLocalizations", "attributes": {"locale": loc, "name": m["name"], "subtitle": m["subtitle"]},
            "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info_id}}}}}),
            tolerate=("already exists", "DUPLICATE"))
have_i = {l["attributes"]["locale"]: l for l in get_all(f"/v1/appInfos/{info_id}/appInfoLocalizations?limit=50")}
have_v = {l["attributes"]["locale"]: l for l in get_all(f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50")}
sold = next((v for v in all_versions if v["attributes"].get("appStoreState") in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")), None)
SOLD_NEWS = {l["attributes"]["locale"]: (l["attributes"].get("whatsNew") or "").strip() for l in
             get_all(f"/v1/appStoreVersions/{sold['id']}/appStoreVersionLocalizations?limit=50")} if sold else {}
SOLD_VERSION = sold["attributes"].get("versionString") if sold else None
main_loc = app_attrs.get("primaryLocale") or "fr-FR"
FIELDS_V = (("description", "description", "description"), ("keywords", "keywords", "mots-clés"),
            ("promotionalText", "promo", "texte promotionnel"))
for loc in sorted(set(have_i) | set(have_v)):
    m = LOCALES.get(loc) or next((v for k, v in LOCALES.items() if k[:2] == loc[:2]), None)
    if not m:
        print(f"       langue {loc} : pas de texte ici, laissée telle quelle")
        continue
    kept, added = [], []
    if loc in have_i:
        # En ajoutant une langue, Apple y recopie le nom et le sous-titre de la langue principale : ces copies sont
        # remplacées par les textes de la langue. Un texte différent a été saisi à la main, on le garde.
        source = next((l["attributes"] for k, l in have_i.items() if k == main_loc), {})
        copies = {key: m[key] for key in ("name", "subtitle") if loc[:2] != main_loc[:2] and m[key] != have_i[loc]["attributes"].get(key)
                  and (have_i[loc]["attributes"].get(key) or "") and have_i[loc]["attributes"].get(key) == source.get(key)}
        if copies:
            step(f"{loc} : " + " et ".join({"name": "nom", "subtitle": "sous-titre"}[k] for k in copies) + " traduits (c'était une copie de la langue principale)",
                 call("PATCH", f"/v1/appInfoLocalizations/{have_i[loc]['id']}", {"data": {
                     "type": "appInfoLocalizations", "id": have_i[loc]["id"], "attributes": copies}}))
        if (have_i[loc]["attributes"].get("subtitle") or "").strip():
            kept.append("sous-titre")
        else:
            r = call("PATCH", f"/v1/appInfoLocalizations/{have_i[loc]['id']}", {"data": {
                "type": "appInfoLocalizations", "id": have_i[loc]["id"], "attributes": {"subtitle": m["subtitle"]}}})
            added.append("sous-titre") if "error" not in r else step(f"sous-titre {loc}", r)
        if not (have_i[loc]["attributes"].get("privacyPolicyUrl") or "").strip():
            problems.append(f"adresse de confidentialité {loc}")
            print(f"ÉCHEC  {loc} : adresse de la page de confidentialité absente (tools/links.py)")
    if loc in have_v:
        attrs_v = {}
        for key, mine, label in FIELDS_V:
            current = (have_v[loc]["attributes"].get(key) or "").strip()
            if current and not outdated(current, m[mine]):
                kept.append(label)
                code = next(k for k, v in LOCALES.items() if v is m)
                more = with_pass(current.replace("\r\n", "\n"), code) if key == "description" and current != m[mine] else None
                if more and len(more) <= LIMITS["description"]:
                    attrs_v[key] = more
            else:
                attrs_v[key] = m[mine]
        news = (have_v[loc]["attributes"].get("whatsNew") or "").strip()
        # En ouvrant une version, Apple recopie aussi les « nouveautés » de la précédente : celles-là sont à remplacer.
        # Un texte d'ici, même écrit pour une version retirée, suit la version.
        home = next(k for k, v in LOCALES.items() if v is m)
        fresh = news_text(home, SOLD_VERSION)
        if UPDATE and news != fresh and (not news or news == SOLD_NEWS.get(loc) or our_news(news, home)):
            attrs_v["whatsNew"] = fresh
        elif UPDATE:
            kept.append("nouveautés")
        if attrs_v:
            r = call("PATCH", f"/v1/appStoreVersionLocalizations/{have_v[loc]['id']}", {"data": {
                "type": "appStoreVersionLocalizations", "id": have_v[loc]["id"], "attributes": attrs_v}})
            if "error" in r:
                step(f"textes {loc}", r)
            else:
                added += [label + " : paragraphe du Pass à la fin" if label in kept else label for key, _, label in FIELDS_V if key in attrs_v] + (["nouveautés"] if "whatsNew" in attrs_v else [])
        if not (have_v[loc]["attributes"].get("supportUrl") or "").strip():
            problems.append(f"adresse d'assistance {loc}")
            print(f"ÉCHEC  {loc} : adresse de la page d'assistance absente (tools/links.py)")
    print(f"ok     {loc} : gardé ({', '.join(kept) or 'rien'}) | complété ({', '.join(added) or 'rien'})")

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
    if not owner:
        problems.append("copyright à saisir à la main")
        print("ÉCHEC  copyright : aucune autre app du compte n'en porte un à reprendre")
attrs = {"releaseType": RELEASE_TYPE}
if not mine and owner:
    attrs["copyright"] = f"{time.gmtime().tm_year} {owner}"
step(("copyright (repris d'une autre app du compte) et " if "copyright" in attrs else "")
     + "sortie " + ("dès l'accord d'Apple" if RELEASE_TYPE == "AFTER_APPROVAL" else "à la main après l'accord d'Apple"),
     call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid, "attributes": attrs}}))

detail = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
KEYS = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")
before = (detail or {}).get("attributes", {})
who = {k: before.get(k) for k in KEYS if before.get(k)}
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
attrs = dict(who)
if (before.get("notes") or "").strip() and not outdated(before["notes"], REVIEW):
    print("ok     notes pour la vérification déjà saisies, gardées")
else:
    attrs["notes"] = REVIEW
if before.get("demoAccountRequired") is None:
    attrs["demoAccountRequired"] = False   # pas de compte dans l'app
label = "coordonnées" + (" et notes" if "notes" in attrs else "") + " pour la vérification"
if not attrs:
    print("ok     rien à compléter pour la vérification")
elif detail:
    step(label, call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}",
         {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs}}))
else:
    step(label, call("POST", "/v1/appStoreReviewDetails", {"data": {
        "type": "appStoreReviewDetails", "attributes": attrs,
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))

# ---------------------------------------------------------------- captures d'écran (déposées par captures.py)
def shots_state():
    """Par langue : le nombre de captures, et combien Apple n'a pas fini de traiter."""
    out = {}
    for loc, l in have_v.items():
        total = pending = 0
        for s_ in call("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get("data", []):
            for x in call("GET", f"/v1/appScreenshotSets/{s_['id']}/appScreenshots?limit=20").get("data", []):
                total += 1
                pending += ((x["attributes"].get("assetDeliveryState") or {}).get("state")) != "COMPLETE"
        out[loc] = (total, pending)
    return out


for loc, (total, pending) in sorted(shots_state().items()):
    print(f"       captures {loc} : {total}" + (f", dont {pending} encore en traitement" if pending else ""))
    if not total:
        problems.append(f"captures {loc}")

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
    beta = call("GET", f"/v1/builds/{build['id']}/buildBetaDetail").get("data") or {}
    print("TESTFLIGHT build", number, "| testeurs internes :", (beta.get("attributes") or {}).get("internalBuildState") or "illisible")
    if build["attributes"].get("usesNonExemptEncryption") is None:
        # Comme dans Info.plist : l'app n'utilise aucun chiffrement soumis à déclaration.
        step("build : pas de chiffrement soumis à déclaration", call("PATCH", f"/v1/builds/{build['id']}", {"data": {
            "type": "builds", "id": build["id"], "attributes": {"usesNonExemptEncryption": False}}}))
    notes = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/builds/{build['id']}/betaBuildLocalizations").get("data", [])}
    for loc, text in BETA_NOTES.items():
        if loc in notes:
            if not (notes[loc]["attributes"].get("whatsNew") or "").strip():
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

# ---------------------------------------------------------------- l'achat intégré (créé par iap.py)
IN_SUBMISSION = ("READY_FOR_REVIEW", "WAITING_FOR_REVIEW", "IN_REVIEW")
DONE = ("APPROVED", "ACCEPTED", "READY_FOR_SALE", "READY_FOR_DISTRIBUTION")
SENDABLE = ("READY_TO_SUBMIT", "DEVELOPER_ACTION_NEEDED", "REJECTED")
iaps = call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50").get("data", [])
for x in iaps:
    pid, state = x["attributes"].get("productId"), x["attributes"].get("state")
    print("ACHAT  ", pid, "|", state)
    if state not in IN_SUBMISSION + DONE + SENDABLE:
        problems.append(f"achat {pid} incomplet ({state})")
if not iaps:
    problems.append("achat intégré absent (flux « Rosace - fiche », achat=1)")

# Les refus d'Apple qui ne se lèvent que sur le site App Store Connect (rien de tout cela n'est ouvert à la clé d'API).
MANUAL = {
    "APP_DATA_USAGES_REQUIRED": "Confidentialité de l'app : répondre (aucune donnée collectée), puis Publier.",
    "SECURITYASF": "page « Conformité de l'app » (App Compliance), déclaration Security Assessment pour la Chine continentale.",
    "AIGENERATE": "page « Conformité de l'app » (App Compliance), déclaration AI-Generated Content pour la Chine continentale.",
}

# ---------------------------------------------------------------- envoi à Apple
if not SUBMIT:
    print("\nPRÊT (pas d'envoi demandé)" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
    sys.exit(0 if not problems else 1)
if problems:
    print("\nPAS ENVOYÉ : il reste des points à régler :", ", ".join(problems))
    sys.exit(1)

# Les captures doivent avoir été traitées par Apple.
for attempt in range(30):
    pending = sum(p for _, p in shots_state().values())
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
    # Ce que la clé d'API ne peut pas faire : ces réponses se donnent sur le site App Store Connect.
    for code, todo in MANUAL.items():
        if code in r.get("detail", ""):
            print("À FAIRE sur le site App Store Connect :", todo)
    sys.exit(1)

# Le premier achat intégré d'une app part dans la même demande que la version : sans lui, Apple testerait une app dont
# l'achat n'existe pas. La demande prend la « version » de l'achat, pas l'achat lui-même. (Repris de carrure.)
for x in iaps:
    pid, state = x["attributes"].get("productId"), x["attributes"].get("state")
    if state in IN_SUBMISSION + DONE:
        print(f"ok     achat {pid} déjà dans une demande ou accepté ({state})")
        continue
    found = sorted(call("GET", f"/v2/inAppPurchases/{x['id']}/versions?limit=20").get("data", []), key=lambda v: v["attributes"].get("version") or 0)
    if found and found[-1]["attributes"].get("state") in IN_SUBMISSION + DONE:
        print(f"ok     achat {pid} déjà dans une demande ou accepté")
        continue
    if not found:
        problems.append(f"achat {pid} à joindre à la version")
        print(f"ÉCHEC  achat {pid} : Apple n'en liste aucune version")
        continue
    step(f"achat {pid} joint à la demande", call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
        "inAppPurchaseVersion": {"data": {"type": "inAppPurchaseVersions", "id": found[-1]["id"]}}}}}), tolerate=("already",))
if problems:
    print("\nPAS ENVOYÉ : " + ", ".join(problems))
    sys.exit(1)

step("ENVOI À LA VÉRIFICATION D'APPLE", call("PATCH", f"/v1/reviewSubmissions/{sub_id}", {"data": {
    "type": "reviewSubmissions", "id": sub_id, "attributes": {"submitted": True}}}))
time.sleep(8)
for item in call("GET", f"/v1/reviewSubmissions/{sub_id}/items?limit=20").get("data", []):
    print("       dans la demande :", item["attributes"].get("state"))
print("ÉTAT   version :", call("GET", f"/v1/appStoreVersions/{vid}").get("data", {}).get("attributes", {}).get("appStoreState"))
print("\nENVOYÉ" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
sys.exit(1 if problems else 0)
