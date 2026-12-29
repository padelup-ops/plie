"""CARRURE : dépose l'en-tête de la fiche App Store (le grand visuel en haut de la page, depuis iOS 27).

store/<langue>/header/header.png (3840 × 1646, sans transparence ; fabriqué par film/header.sh) est envoyé dans la
bibliothèque de visuels de l'app, puis placé sur la version que store/release.json prépare, langue par langue.
Il est vérifié et mis en ligne avec cette version. Rien d'autre n'est touché.

Comme pour les captures : une version déjà chez Apple n'est pas modifiée, et un en-tête posé à la main (dont le nom
de fichier ne vient pas d'ici) est gardé, sauf avec REPLACE=1. Relançable sans risque : un visuel déjà en place n'est
pas renvoyé. Les emplacements et leurs limites sont lus chez Apple à chaque fois, comme sa documentation le demande.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY ; REPLACE=1. Le rapport ne contient ni nom, ni adresse.
"""
import hashlib
import json
import os
import re
import struct
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
KIND = "PRODUCT_PAGE_HEADER_ASSET"
SIZE = (3840, 1646)
HERE = os.path.dirname(os.path.abspath(__file__))
STORE = os.path.join(HERE, "..", "store")
with open(os.path.join(HERE, "..", "capacitor.config.json"), encoding="utf-8") as f:
    BUNDLE = json.load(f)["appId"]
with open(os.path.join(STORE, "release.json"), encoding="utf-8") as f:
    TARGET = str(json.load(f).get("version") or "").strip()
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
REPLACE = os.environ.get("REPLACE") == "1"
OURS = re.compile(r"carrure-header-[a-z]{2}-[0-9a-f]{8}\.png")   # la fin du nom est l'empreinte du fichier
DEAD = ("FAILED", "ARCHIVED", "REJECTED", "AWAITING_UPLOAD")
problems = []


def bearer():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + bearer(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            text = "; ".join("%s: %s" % (x.get("code"), x.get("detail")) for x in json.loads(text).get("errors", []))
        except ValueError:
            pass
        return {"error": e.code, "detail": text[:400]}


def fail(label, r=None):
    problems.append(label)
    print("ÉCHEC  " + label + (" -> HTTP %s %s" % (r["error"], r["detail"]) if r and "error" in r else ""))


def end(text):
    print("RÉSULTAT", text)
    sys.exit(1 if problems else 0)


def upload(library, name, data):
    """Réserve, envoie, valide, puis attend le traitement d'Apple. Rend l'identifiant du visuel, ou None."""
    r = call("POST", "/v1/appAssetLibraryImages", {"data": {
        "type": "appAssetLibraryImages",
        "attributes": {"fileName": name, "fileSize": len(data), "category": "CREATIVE_ASSETS", "referenceName": name[:-4]},
        "relationships": {"assetLibrary": {"data": {"type": "appAssetLibraries", "id": library}}}}})
    if "error" in r:
        return fail("réservation de " + name, r)
    ident = r["data"]["id"]
    try:
        for op in r["data"]["attributes"].get("uploadOperations") or []:
            urllib.request.urlopen(urllib.request.Request(
                op["url"], method=op["method"], data=data[op["offset"]:op["offset"] + op["length"]],
                headers={h["name"]: h["value"] for h in op.get("requestHeaders") or []})).read()
    except urllib.error.URLError as e:
        return fail("envoi de %s (%s)" % (name, getattr(e, "code", "") or e.reason))
    r = call("PATCH", "/v1/appAssetLibraryImages/" + ident, {"data": {
        "type": "appAssetLibraryImages", "id": ident, "attributes": {"uploaded": True}}})
    if "error" in r:
        return fail("validation de " + name, r)
    state = {}
    for _ in range(24):
        state = call("GET", "/v1/appAssetLibraryImages/" + ident).get("data", {}).get("attributes", {})
        if state.get("state") not in ("AWAITING_UPLOAD", "UPLOAD_COMPLETE", None):
            break
        time.sleep(5)
    if state.get("state") in DEAD + ("UPLOAD_COMPLETE", None):
        return fail("%s : %s %s" % (name, state.get("state"), json.dumps(state.get("stateDetails"), ensure_ascii=False)))
    print("ok     visuel accepté :", name, state.get("state"))
    return ident


apps = call("GET", "/v1/apps?filter[bundleId]=" + BUNDLE)
if not apps.get("data"):
    fail("fiche introuvable", apps)
    end("à revoir")
app = apps["data"][0]["id"]
versions = call("GET", "/v1/apps/%s/appStoreVersions?filter[platform]=IOS&limit=10" % app).get("data", [])
version = next((v for v in versions if v["attributes"].get("appStoreState") in EDITABLE and v["attributes"].get("versionString") == TARGET), None)
if not version:
    end("en-tête inchangé : la version %s n'est pas modifiable en ce moment." % TARGET)
print("VERSION", TARGET, version["attributes"].get("appStoreState"))

# Les emplacements d'en-tête que cette version accepte, et pour chacun les formats d'image.
ref = call("GET", "/v1/appAssetLibraryRefData")
if "error" in ref or not ref.get("data"):
    fail("liste des emplacements", ref)
    end("à revoir")
ref = ref["data"][0]["attributes"]
allowed = {g for ft in ref["features"] if ft["featureId"] == "APP_STORE_VERSIONS"
           for p in ft["placementPolicies"] if p["placementType"] == KIND for lim in p["groupLimits"] for g in lim["groupIds"]}
fits = {s["specId"] for s in ref["imageSpecs"] if KIND in s.get("compatiblePlacementTypes", [])
        and s["dimensions"]["minWidth"] <= SIZE[0] <= s["dimensions"]["maxWidth"]
        and s["dimensions"]["minHeight"] <= SIZE[1] <= s["dimensions"]["maxHeight"]}
groups = sorted({m["placementGroupId"] for t in ref["placementTypes"] if t["placementTypeId"] == KIND
                 for m in t["specMappings"] if m["placementGroupId"] in allowed and fits & set(m["specs"])})
print("EMPLACEMENTS", ", ".join(groups) or "aucun")
if not groups:
    fail("aucun emplacement d'en-tête pour une image de %d x %d (Apple propose : %s)" % (*SIZE, ", ".join(sorted(allowed)) or "rien"))
    end("à revoir")

library = call("GET", "/v1/apps/%s/assetLibrary" % app)
if "error" in library:
    fail("bibliothèque de visuels", library)
    end("à revoir")
library = library["data"]["id"]
stock = {x["attributes"].get("fileName"): x["id"] for x in call("GET", "/v1/appAssetLibraries/%s/images?limit=200&filter[category]=CREATIVE_ASSETS" % library).get("data", [])
         if x["attributes"].get("state") not in DEAD}

for loc in sorted(call("GET", "/v1/appStoreVersions/%s/appStoreVersionLocalizations?limit=50" % version["id"]).get("data", []),
                  key=lambda x: x["attributes"]["locale"]):
    locale = loc["attributes"]["locale"]
    lang = "fr" if locale[:2].lower() == "fr" else "en"
    path = os.path.join(STORE, lang, "header", "header.png")
    if not os.path.exists(path):
        print("       pas d'en-tête ici pour", locale)
        continue
    with open(path, "rb") as f:
        data = f.read()
    if struct.unpack(">II", data[16:24]) != SIZE or data[25] != 2:     # 2 : couleurs sans transparence
        fail("%s : l'image doit faire %d x %d, sans transparence" % (locale, *SIZE))
        continue
    name = "carrure-header-%s-%s.png" % (lang, hashlib.md5(data).hexdigest()[:8])
    now = call("GET", "/v1/appStoreVersionLocalizations/%s/placements?filter[placementType]=%s&include=image,video&limit=50" % (loc["id"], KIND))
    if "error" in now:
        fail(locale + " : en-tête actuel", now)
        continue
    files = {x["id"]: x["attributes"].get("fileName") or "" for x in now.get("included", [])}
    placed = {}
    for p in now.get("data", []):
        rel = p.get("relationships", {})
        ident = ((rel.get("image") or {}).get("data") or (rel.get("video") or {}).get("data") or {}).get("id")
        placed[p["attributes"].get("placementGroup")] = (p["id"], files.get(ident, ""))
    todo = [g for g in groups if placed.get(g, ("", ""))[1] != name]
    if not todo:
        print("ok     en-tête %s déjà en place" % locale)
        continue
    if any(g in placed and not OURS.fullmatch(placed[g][1]) for g in todo) and not REPLACE:
        fail("%s : un en-tête posé à la main est gardé (REPLACE=1 pour le remplacer)" % locale)
        continue
    ident = stock.get(name) or upload(library, name, data)
    if not ident:
        continue
    stock[name] = ident
    for g in todo:
        if g in placed:
            call("DELETE", "/v1/appAssetLibraryPlacements/" + placed[g][0])
        r = call("POST", "/v1/appAssetLibraryPlacements", {"data": {
            "type": "appAssetLibraryPlacements", "attributes": {"placementType": KIND, "placementGroup": g},
            "relationships": {"image": {"data": {"type": "appAssetLibraryImages", "id": ident}},
                              "appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})
        if "error" in r:
            fail("%s : en-tête sur %s" % (locale, g), r)
        else:
            print("ok     en-tête %s placé sur %s (%s)" % (locale, g, r["data"]["attributes"].get("state")))

end("à revoir : " + " | ".join(problems) if problems else "en-tête en place")
