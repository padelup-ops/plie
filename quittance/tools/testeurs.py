"""QUITTANCE : le groupe de testeurs internes sur TestFlight, qui reçoit chaque version envoyée.

Reprend le testeur interne de Foldboard s'il est seul (le propriétaire). S'ils sont plusieurs, n'ajoute personne et le dit.
Un groupe interne déjà fait est gardé tel quel. Le journal est public : aucun nom ni adresse n'y est écrit.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        # Le détail peut nommer un testeur : on ne garde que le code.
        sys.exit(f"ÉCHEC  {method} {path.split('?')[0]} -> HTTP {e.code}")


def internal(bundle):
    apps = [a for a in call("GET", "/v1/apps?filter[bundleId]=" + bundle)["data"] if a["attributes"]["bundleId"] == bundle]
    if not apps:
        return None, None
    groups = call("GET", f"/v1/apps/{apps[0]['id']}/betaGroups?limit=50")["data"]
    return apps[0]["id"], next((g["id"] for g in groups if g["attributes"].get("isInternalGroup")), None)


def testers(group):
    return [t["id"] for t in call("GET", f"/v1/betaGroups/{group}/betaTesters?limit=200")["data"]] if group else []


app, group = internal("com.padelup.quittance")
if not app:
    sys.exit("FICHE  absente")
if not group:
    group = call("POST", "/v1/betaGroups", {"data": {
        "type": "betaGroups", "attributes": {"name": "Quittance interne", "isInternalGroup": True, "hasAccessToAllBuilds": True},
        "relationships": {"app": {"data": {"type": "apps", "id": app}}}}})["data"]["id"]
    print("ok     groupe interne créé")
here = testers(group)
owner = testers(internal("com.padelup.foldboard")[1])
if here:
    print(f"gardé  groupe interne : {len(here)} testeur(s)")
elif len(owner) == 1:
    call("POST", f"/v1/betaGroups/{group}/relationships/betaTesters", {"data": [{"type": "betaTesters", "id": owner[0]}]})
    print("ok     testeur interne ajouté : 1")
else:
    print(f"       {len(owner)} testeurs internes sur Foldboard : personne n'est ajouté ici")
