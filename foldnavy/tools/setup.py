"""FOLDNAVY : prépare App Store Connect (identifiant de l'app et sa capacité Game Center, fiche, groupe de testeurs).

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID (celui d'Origamo, pour trouver le préfixe).
Écrit le rapport sur la sortie standard. N'invente rien : la fiche de l'app doit être créée à la main
sur App Store Connect (l'API d'Apple ne le permet pas).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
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
app_id = base + ".duonavy"      # l'identifiant de la fiche, créée avant que le jeu ne prenne son nom
print("BUNDLE_APP", app_id)

existing = {b["attributes"]["identifier"]: b["id"] for b in call("GET", "/v1/bundleIds?limit=200&filter[platform]=IOS").get("data", [])}
for ident, name in [(app_id, "FoldNavy")]:
    if ident in existing:
        print("ok     identifiant déjà là :", ident)
        continue
    r = call("POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {"identifier": ident, "name": name, "platform": "IOS"}}})
    print("ok     identifiant créé :" if "data" in r else "ÉCHEC  identifiant :", ident, "" if "data" in r else r)

# La capacité Game Center sur l'identifiant (le jeu à deux, le classement) : sans elle, la signature du build échoue.
bundle = next((b for b in call("GET", f"/v1/bundleIds?filter[identifier]={app_id}").get("data", []) if b["attributes"]["identifier"] == app_id), None)
if bundle:
    caps = call("GET", f"/v1/bundleIds/{bundle['id']}/bundleIdCapabilities").get("data", [])
    if any(c["attributes"].get("capabilityType") == "GAME_CENTER" for c in caps):
        print("ok     capacité Game Center déjà active")
    else:
        r = call("POST", "/v1/bundleIdCapabilities", {"data": {"type": "bundleIdCapabilities", "attributes": {"capabilityType": "GAME_CENTER"},
                                                              "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}}}}})
        print("ok     capacité Game Center activée" if "data" in r else "ÉCHEC  capacité Game Center " + json.dumps(r)[:400])
else:
    print("ÉCHEC  identifiant introuvable, capacité Game Center non vérifiée")

apps = call("GET", f"/v1/apps?filter[bundleId]={app_id}&limit=5").get("data", [])
mine = [a for a in apps if a["attributes"]["bundleId"] == app_id]
if not mine:
    print("FICHE  à créer sur App Store Connect (nom FoldNavy: 3D Battleship, identifiant " + app_id + ")")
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
    r = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups", "attributes": {"name": "FoldNavy interne", "isInternalGroup": True,
                                                                                        "hasAccessToAllBuilds": True},
                                                 "relationships": {"app": {"data": {"type": "apps", "id": cid}}}}})
    print("ok     groupe interne créé" if "data" in r else "ÉCHEC  groupe interne " + json.dumps(r)[:400])
    groups = call("GET", f"/v1/apps/{cid}/betaGroups?limit=50").get("data", [])

# Le titulaire du compte reçoit le build. Personne d'autre n'est ajouté ici, et aucune adresse n'est écrite : ce journal est public.
internal = next((g for g in groups if g["attributes"].get("isInternalGroup")), None)
owner = next((u for u in call("GET", "/v1/users?limit=200").get("data", []) if "ACCOUNT_HOLDER" in (u["attributes"].get("roles") or [])), None)
if internal and owner:
    mail, link = owner["attributes"].get("username") or "", f"/v1/betaGroups/{internal['id']}/relationships/betaTesters"
    there = {(t["attributes"].get("email") or "").lower() for t in call("GET", f"/v1/betaGroups/{internal['id']}/betaTesters?limit=200").get("data", [])}
    if mail.lower() in there:
        print("ok     le titulaire du compte est déjà testeur")
    else:
        found = call("GET", "/v1/betaTesters?limit=5&filter[email]=" + urllib.parse.quote(mail)).get("data", [])
        r = call("POST", link, {"data": [{"type": "betaTesters", "id": found[0]["id"]}]}) if found else {"error": 404}
        if "error" in r:
            r = call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters", "attributes": {
                "email": mail, "firstName": owner["attributes"].get("firstName"), "lastName": owner["attributes"].get("lastName")},
                "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": internal["id"]}]}}}})
        print("ok     le titulaire du compte est testeur" if "error" not in r else f"ÉCHEC  testeur, erreur {r['error']}")
else:
    print("ÉCHEC  groupe interne ou titulaire du compte introuvable")
