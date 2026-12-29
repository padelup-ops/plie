"""CARRURE : dépose les captures d'écran de store/fr et store/en dans la fiche App Store.

Ne touche à rien d'autre : ni textes, ni prix, ni build, ni envoi en vérification. Pour chaque langue déjà
présente sur la fiche, deux jeux d'affiches sont envoyés dans l'ordre de leur nom :
  store/<langue>/*.png       1290 × 2796, iPhone 6,7 pouces ;
  store/<langue>/duo/*.png   2007 × 2853, iPhone Duo (ce sont elles qui valent à la fiche la mention « iPhone Duo »).
Une langue absente de la fiche n'est pas créée : le rapport le dit.

Les captures ne se modifient que sur une version encore modifiable. Si la seule version est déjà chez Apple
(en attente de vérification, en vérification, en vente), rien n'est touché et le rapport le dit : les affiches
partiront avec la prochaine version.

Peut être relancé sans risque : des captures déjà à jour sont laissées telles quelles. Quand une affiche change
ici, les anciennes affiches venues de store/ (reconnues à leur nom, « 01-today.png ») sont remplacées. Des captures
déposées à la main, sous un autre nom, sont gardées, sauf avec REPLACE=1.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY ; REPLACE=1 pour remplacer des captures venues d'ailleurs.
Le rapport est public : il ne contient ni nom, ni adresse.
"""
import glob
import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
HERE = os.path.dirname(os.path.abspath(__file__))
with open(os.path.join(HERE, "..", "capacitor.config.json"), encoding="utf-8") as f:
    BUNDLE = json.load(f)["appId"]
STORE = os.path.join(HERE, "..", "store")
# Les jeux de captures : (type côté Apple, sous-dossier de store/<langue>/, nom dans le rapport).
# 1290 × 2796 est le format 6,7 pouces, que l'App Store réutilise pour les autres tailles d'iPhone.
SETS = (("APP_IPHONE_67", "", "iPhone 6,7 pouces"), ("APP_IPHONE_DUO", "duo", "iPhone Duo"))
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
REPLACE = os.environ.get("REPLACE") == "1"
# Les captures iPhone Duo ne partent que si store/release.json dit "duo": true, c'est-à-dire avec un build qui
# contient l'adaptation au Duo : la fiche ne doit pas montrer des écrans que le build attaché n'a pas.
with open(os.path.join(STORE, "release.json"), encoding="utf-8") as f:
    PLAN = json.load(f)
DUO = bool(PLAN.get("duo"))
# La version que ces outils préparent. Une autre version, même modifiable, n'est pas touchée.
TARGET = str(PLAN.get("version") or "").strip()
# Le nom de nos affiches : deux chiffres, un tiret, le nom de l'écran.
OURS = re.compile(r"\d\d-[a-z0-9-]+\.png")

problems = []
_token = {"at": 0, "value": ""}


def bearer():
    if time.time() - _token["at"] > 600:
        now = int(time.time())
        _token["value"] = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200,
                                      "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                                     headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
        _token["at"] = time.time()
    return _token["value"]


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + bearer(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            detail = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in json.loads(text).get("errors", []))
        except Exception:
            detail = text[:400]
        return {"error": e.code, "detail": detail}


def fail(label, result=None):
    problems.append(label)
    print(f"ÉCHEC  {label}" + (f" -> HTTP {result['error']} {result['detail']}" if result else ""))


def files_for(locale, sub=""):
    """Les affiches de la langue : store/fr pour fr-FR, fr-CA… ; store/en pour en-US, en-GB…"""
    return sorted(glob.glob(os.path.join(STORE, locale[:2].lower(), sub, "*.png")))


def remove(ids):
    for i in ids:
        r = call("DELETE", f"/v1/appScreenshots/{i}")
        if "error" in r and r["error"] != 404:
            print(f"       une ancienne capture n'a pas été effacée (HTTP {r['error']}), nouvel essai plus loin")


def send(path, set_id):
    data = open(path, "rb").read()
    name = os.path.basename(path)
    r = call("POST", "/v1/appScreenshots", {"data": {
        "type": "appScreenshots", "attributes": {"fileName": name, "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})
    if "error" in r:
        fail(f"capture {name}", r)
        return False
    shot = r["data"]["id"]
    try:
        for op in r["data"]["attributes"].get("uploadOperations", []):
            req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                         headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
            urllib.request.urlopen(req).read()
    except urllib.error.URLError as e:
        fail(f"capture {name} (transfert interrompu : {getattr(e, 'code', '') or e.reason})")
        call("DELETE", f"/v1/appScreenshots/{shot}")
        return False
    r = call("PATCH", f"/v1/appScreenshots/{shot}", {"data": {"type": "appScreenshots", "id": shot, "attributes": {
        "uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
    if "error" in r:
        fail(f"capture {name}", r)
        return False
    return True


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")
if not apps.get("data"):
    fail(f"fiche introuvable pour {BUNDLE}", apps if "error" in apps else None)
    sys.exit(1)
app_id = apps["data"][0]["id"]
print("FICHE  ok", app_id, "| langue principale", apps["data"][0]["attributes"].get("primaryLocale"))

versions = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])
version = next((v for v in versions if v["attributes"].get("appStoreState") in EDITABLE), None)
if not version:
    if not versions:
        fail("aucune version sur la fiche")
        sys.exit(1)
    # Une version déjà chez Apple ne se modifie plus : ce n'est pas une erreur, il n'y a simplement rien à faire.
    print("VERSION", ", ".join(f"{v['attributes'].get('versionString')} {v['attributes'].get('appStoreState')}" for v in versions))
    print("RÉSULTAT captures inchangées : aucune version modifiable. Elles seront déposées avec la prochaine version.")
    sys.exit(0)
print("VERSION", version["attributes"].get("versionString"), version["attributes"].get("appStoreState"))
if TARGET and version["attributes"].get("versionString") != TARGET:
    print(f"RÉSULTAT captures inchangées : store/release.json vise la version {TARGET}, pas celle-ci.")
    sys.exit(0)

locs = call("GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=50").get("data", [])
print("LANGUES", ", ".join(sorted(l["attributes"]["locale"] for l in locs)) or "aucune")
for lang in sorted(d for d in os.listdir(STORE) if len(d) == 2 and glob.glob(os.path.join(STORE, d, "*.png"))):
    if not any(l["attributes"]["locale"][:2].lower() == lang for l in locs):
        print(f"       la fiche n'a pas de langue « {lang} » : les captures de store/{lang} ne sont pas envoyées")

touched = []
for l in sorted(locs, key=lambda x: x["attributes"]["locale"]):
    locale = l["attributes"]["locale"]
    if not files_for(locale):
        print(f"       pas de captures ici pour {locale}")
        continue
    sets = call("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get("data", [])
    for shot_type, sub, label in SETS:
        files = files_for(locale, sub)
        if not files:
            continue
        where = f"{locale} {label}"
        if sub == "duo" and not DUO:
            print(f"       {len(files)} capture(s) {where} prêtes, non déposées : store/release.json dit \"duo\": false")
            continue
        shot_set = next((x for x in sets if x["attributes"].get("screenshotDisplayType") == shot_type), None)
        if not shot_set:
            r = call("POST", "/v1/appScreenshotSets", {"data": {
                "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": shot_type},
                "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": l["id"]}}}}})
            if "error" in r:
                fail(f"jeu de captures {where}", r)
                continue
            shot_set = r["data"]
        existing = call("GET", f"/v1/appScreenshotSets/{shot_set['id']}/appScreenshots?limit=20").get("data", [])
        wanted = [hashlib.md5(open(f, "rb").read()).hexdigest() for f in files]
        have = [(x["attributes"].get("sourceFileChecksum") or "") for x in existing]
        if have == wanted:
            print(f"ok     {len(files)} capture(s) {where} déjà à jour")
            continue
        foreign = [x for x in existing if (x["attributes"].get("sourceFileChecksum") or "") not in wanted
                   and not OURS.fullmatch(x["attributes"].get("fileName") or "")]
        if foreign and not REPLACE:
            fail(f"{where} : {len(foreign)} capture(s) déjà sur la fiche ne viennent pas d'ici, elles sont gardées (REPLACE=1 pour les remplacer)")
            continue
        remove([old["id"] for old in existing])
        sent = sum(1 for f in files if send(f, shot_set["id"]))
        print(f"ok     {sent} capture(s) envoyée(s) pour {where}" + (f", {len(existing)} remplacée(s)" if existing else ""))
        touched.append((where, shot_set["id"], wanted, {old["id"] for old in existing}))

# Apple traite chaque image après l'envoi : on attend qu'elles soient acceptées (ou refusées, avec la raison).
for locale, set_id, wanted, old_ids in touched:
    states = []
    for _ in range(12):
        shots = call("GET", f"/v1/appScreenshotSets/{set_id}/appScreenshots?limit=20").get("data", [])
        # Une ancienne affiche qu'Apple n'aurait pas effacée du premier coup : on la retire encore.
        left = [x["id"] for x in shots if x["id"] in old_ids]
        remove(left)
        states = [((x["attributes"].get("assetDeliveryState") or {}).get("state") or "?", x) for x in shots if x["id"] not in left]
        if not left and all(s in ("COMPLETE", "FAILED") for s, _ in states):
            break
        time.sleep(10)
    print(f"       {locale} :", ", ".join(s for s, _ in states) or "aucune image")
    for s, x in states:
        if s != "COMPLETE":
            errors = (x["attributes"].get("assetDeliveryState") or {}).get("errors") or []
            fail(f"{locale} {x['attributes'].get('fileName')} : {s} " + "; ".join(str(e.get("description") or e.get("code")) for e in errors))
    # Sur la fiche, exactement nos affiches, dans l'ordre : ni une de trop, ni une de moins.
    if [(x["attributes"].get("sourceFileChecksum") or "") for _, x in states] != wanted:
        fail(f"{locale} : {len(states)} image(s) sur la fiche, {len(wanted)} attendue(s), ou pas dans l'ordre : à relancer")

print("RÉSULTAT", "à revoir : " + " | ".join(problems) if problems else "captures en place")
sys.exit(1 if problems else 0)
