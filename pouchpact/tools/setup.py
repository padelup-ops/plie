"""POUCHPACT : prépare App Store Connect (identifiants de l'appli et de son widget, capacités iCloud et
notifications pour le duo, fiche, groupe de testeurs).

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY. L'identifiant et le nom viennent de pouchpact/project.yml
(APP_BUNDLE_ID, APP_DISPLAY_NAME) : c'est le seul endroit où les changer.
Écrit le rapport sur la sortie standard. N'invente rien : la fiche de l'appli doit être créée à la main
sur App Store Connect (l'API d'Apple ne le permet pas).
"""
import json
import os
import pathlib
import re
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


project = (pathlib.Path(__file__).resolve().parent.parent / "project.yml").read_text()
app_id = re.search(r"^\s*APP_BUNDLE_ID:\s*(\S+)", project, re.M).group(1)
name = re.search(r"^\s*APP_DISPLAY_NAME:\s*(.+?)\s*$", project, re.M).group(1).strip('"')
print("BUNDLE_APP", app_id)

existing = {b["attributes"]["identifier"]: b["id"] for b in call("GET", "/v1/bundleIds?limit=200&filter[platform]=IOS").get("data", [])}
for ident, label in [(app_id, name), (app_id + ".widget", name + " Widget")]:
    if ident in existing:
        print("ok     identifiant déjà là :", ident)
        continue
    r = call("POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {"identifier": ident, "name": label, "platform": "IOS"}}})
    print("ok     identifiant créé :" if "data" in r else "ÉCHEC  identifiant :", ident, "" if "data" in r else r)

# Le duo passe par iCloud (CloudKit) et par les notifications silencieuses : les deux capacités doivent être sur
# l'identifiant de l'appli, sinon le profil de signature ne les contient pas. Le conteneur iCloud lui-même
# (iCloud.<identifiant>) ne se crée et ne se rattache qu'à la main, dans le portail développeur : l'API ne le permet pas.
existing = {b["attributes"]["identifier"]: b["id"] for b in call("GET", "/v1/bundleIds?limit=200&filter[platform]=IOS").get("data", [])}
bid = existing.get(app_id)
if bid:
    have = {c["attributes"].get("capabilityType") for c in call("GET", f"/v1/bundleIds/{bid}/bundleIdCapabilities").get("data", [])}
    wanted = (("ICLOUD", [{"key": "ICLOUD_VERSION", "options": [{"key": "XCODE_6", "enabled": True}]}]), ("PUSH_NOTIFICATIONS", None))
    for cap, settings in wanted:
        if cap in have:
            print("ok     capacité déjà là :", cap)
            continue
        attrs = {"capabilityType": cap}
        if settings:
            attrs["settings"] = settings
        r = call("POST", "/v1/bundleIdCapabilities", {"data": {"type": "bundleIdCapabilities", "attributes": attrs,
                 "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}}}}})
        print("ok     capacité ajoutée :" if "data" in r else "ÉCHEC  capacité :", cap, "" if "data" in r else json.dumps(r)[:500])

apps = call("GET", f"/v1/apps?filter[bundleId]={app_id}&limit=5").get("data", [])
mine = [a for a in apps if a["attributes"]["bundleId"] == app_id]
if not mine:
    print("FICHE  à créer sur App Store Connect (nom « " + name + " », identifiant " + app_id + ")")
    sys.exit(0)
cid = mine[0]["id"]
print("FICHE  ok", cid)

# Un groupe de testeurs internes qui reçoit tous les builds
groups = call("GET", f"/v1/apps/{cid}/betaGroups?limit=50").get("data", [])
for g in groups:
    seen = call("GET", f"/v1/betaGroups/{g['id']}/betaTesters?limit=200").get("data")      # un nombre, jamais les noms
    print("GROUPE", g["attributes"]["name"], "| interne" if g["attributes"].get("isInternalGroup") else "| externe",
          "| reçoit tous les builds" if g["attributes"].get("hasAccessToAllBuilds") else "| builds à ajouter un par un",
          "| testeurs :", "illisible" if seen is None else len(seen))
if not any(g["attributes"].get("isInternalGroup") for g in groups):
    r = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups", "attributes": {"name": name + " interne", "isInternalGroup": True,
                                                                                        "hasAccessToAllBuilds": True},
                                                 "relationships": {"app": {"data": {"type": "apps", "id": cid}}}}})
    print("ok     groupe interne créé" if "data" in r else "ÉCHEC  groupe interne " + json.dumps(r)[:400])
