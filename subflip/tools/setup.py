"""SUBFLIP : prépare App Store Connect (identifiants de l'app et de son widget, fiche, groupe de testeurs),
puis dit quels builds Apple a reçus et où ils en sont.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID (celui d'Origamo, pour trouver le préfixe).
Écrit le rapport sur la sortie standard. N'invente rien : la fiche de l'app doit être créée à la main
sur App Store Connect (l'API d'Apple ne le permet pas).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:600]}


base = os.environ["BUNDLE_ID"].rsplit(".", 1)[0]
suffix = os.environ.get("APP_SUFFIX") or "subflip"
if not suffix.replace("-", "").isalnum():
    sys.exit("ÉCHEC  suffixe d'identifiant invalide")
app_id = base + "." + suffix
print("BUNDLE_APP", app_id)

# L'identifiant est aussi écrit dans le projet Xcode et le projet Android : s'ils ne disent pas la même chose,
# l'app compilée ne correspondrait pas à la fiche.
project = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "ios", "Runner.xcodeproj", "project.pbxproj")
if os.path.exists(project):
    settings = open(project, encoding="utf8").read()
    for ident in (app_id, app_id + ".widget", app_id + ".watchkitapp", app_id + ".watchkitapp.widget"):
        if f"PRODUCT_BUNDLE_IDENTIFIER = {ident};" not in settings:
            print("ÉCHEC  le projet Xcode n'utilise pas l'identifiant", ident)
            sys.exit(1)

# L'app et son widget d'écran d'accueil ont chacun leur identifiant. Ils partagent un groupe de trousseau, qui ne
# demande aucune capacité à déclarer ici.
label = os.environ.get("APP_NAME") or "Subflip"
existing = {b["attributes"]["identifier"]: b["id"] for b in call("GET", "/v1/bundleIds?limit=200&filter[platform]=IOS").get("data", [])}
for ident, name in [(app_id, label), (app_id + ".widget", label + " Widget"),
                    (app_id + ".watchkitapp", label + " Watch"), (app_id + ".watchkitapp.widget", label + " Watch Widget")]:
    if ident in existing:
        print("ok     identifiant déjà là :", ident)
        continue
    r = call("POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {"identifier": ident, "name": name, "platform": "IOS"}}})
    print("ok     identifiant créé :" if "data" in r else "ÉCHEC  identifiant :", ident, "" if "data" in r else r)
    if "data" in r:
        existing[ident] = r["data"]["id"]

apps = call("GET", "/v1/apps?limit=200").get("data", [])
for a in apps:
    print("APP", a["id"], "|", a["attributes"]["name"], "|", a["attributes"]["bundleId"], "| sku", a["attributes"].get("sku"))
mine = [a for a in apps if a["attributes"]["bundleId"] == app_id]
if not mine:
    print("FICHE  à créer sur App Store Connect")
    sys.exit(0)
cid = mine[0]["id"]
print("FICHE  ok", cid)

# Un groupe de testeurs internes qui reçoit tous les builds
groups = call("GET", f"/v1/apps/{cid}/betaGroups?limit=50").get("data", [])
for g in groups:
    print("GROUPE", g["attributes"]["name"], "| interne" if g["attributes"].get("isInternalGroup") else "| externe")
if not any(g["attributes"].get("isInternalGroup") for g in groups):
    r = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups", "attributes": {"name": "Subflip interne", "isInternalGroup": True,
                                                                                        "hasAccessToAllBuilds": True},
                                                 "relationships": {"app": {"data": {"type": "apps", "id": cid}}}}})
    print("ok     groupe interne créé" if "data" in r else "ÉCHEC  groupe interne " + json.dumps(r)[:400])
    if "data" in r:
        groups.append(r["data"])

# Combien de testeurs dans chaque groupe (leur nombre seulement : ce rapport est public).
for g in groups:
    r = call("GET", f"/v1/betaGroups/{g['id']}/betaTesters?limit=200&fields[betaTesters]=inviteType")
    if "data" in r:
        print("TESTEURS", g["attributes"]["name"], "|", len(r["data"]))
    else:
        print("TESTEURS", g["attributes"]["name"], "| illisible", r.get("error"))

# Les builds reçus par Apple, du plus récent au plus ancien : où en est leur traitement, et s'ils sont en test.
r = call("GET", f"/v1/builds?filter[app]={cid}&sort=-uploadedDate&limit=10&include=preReleaseVersion,buildBetaDetail"
                "&fields[builds]=version,processingState,uploadedDate,expired,minOsVersion,usesNonExemptEncryption,preReleaseVersion,buildBetaDetail"
                "&fields[preReleaseVersions]=version&fields[buildBetaDetails]=internalBuildState,externalBuildState")
if "data" not in r:
    print("BUILDS illisibles", r.get("error"), str(r.get("detail"))[:300])
else:
    extra = {(x["type"], x["id"]): x.get("attributes", {}) for x in r.get("included", [])}
    if not r["data"]:
        print("BUILDS aucun build reçu par Apple pour l'instant")
    for b in r["data"]:
        a, rel = b["attributes"], b.get("relationships", {})
        linked = lambda name: extra.get(((rel.get(name, {}).get("data") or {}).get("type"), (rel.get(name, {}).get("data") or {}).get("id")), {})
        print("BUILD ", linked("preReleaseVersion").get("version", "?"), f"({a.get('version')})", "|", a.get("processingState"),
              "| reçu le", (a.get("uploadedDate") or "?")[:16], "| expiré" if a.get("expired") else "| en cours de validité",
              "| test interne :", linked("buildBetaDetail").get("internalBuildState", "?"),
              "| chiffrement à déclarer :", {True: "oui", False: "non", None: "question en attente"}[a.get("usesNonExemptEncryption")])
