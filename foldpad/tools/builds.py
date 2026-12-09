"""FOLDPAD : où en sont les derniers builds chez Apple. Lecture seule.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
Pour chaque build : son traitement (PROCESSING, VALID, INVALID…) et son état dans TestFlight pour les testeurs internes.
"""
import json
import os
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def get(path):
    req = urllib.request.Request(API + path, headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:2000]}


apps = get("/v1/apps?filter[bundleId]=com.padelup.foldpad").get("data", [])
if not apps:
    print("::warning::Fiche Foldpad introuvable")
    raise SystemExit(0)
cid = apps[0]["id"]
r = get(f"/v1/builds?filter[app]={cid}&sort=-uploadedDate&limit=6"
        "&fields[builds]=version,uploadedDate,processingState,expired,buildBetaDetail"
        "&include=buildBetaDetail&fields[buildBetaDetails]=internalBuildState,externalBuildState")
if "error" in r:
    print("::warning::" + json.dumps(r)[:600])
    raise SystemExit(0)
beta = {d["id"]: d["attributes"] for d in r.get("included", []) if d["type"] == "buildBetaDetails"}
for b in r.get("data", []):
    a = b["attributes"]
    rel = (b.get("relationships", {}).get("buildBetaDetail", {}) or {}).get("data") or {}
    d = beta.get(rel.get("id"))
    if d is None:  # not among the included ones: asked for this build alone
        d = (get(f"/v1/builds/{b['id']}/buildBetaDetail").get("data") or {}).get("attributes", {})
    line = f"build {a['version']} : traitement {a['processingState']} · TestFlight interne {d.get('internalBuildState', '?')} · envoyé {a['uploadedDate']}"
    print(line)
    print("::notice::" + line)

# Qui peut être testeur interne : les utilisateurs de l'équipe App Store Connect (noms seulement, sauf un nom cherché).
wanted = os.environ.get("FOLDPAD_FIND_USER", "brett").lower()
users = get("/v1/users?limit=100").get("data", [])
print(f"utilisateurs App Store Connect : {len(users)}")
for u in users:
    a = u["attributes"]
    name = f"{a.get('firstName') or ''} {a.get('lastName') or ''}".strip()
    hit = wanted and (wanted in name.lower() or wanted in (a.get("username") or "").lower())
    print(f"  {name} · {', '.join(a.get('roles') or [])}" + (f" · {a.get('username')}" if hit else ""))
invites = get("/v1/userInvitations?limit=100").get("data", [])
for i in invites:
    a = i["attributes"]
    name = f"{a.get('firstName') or ''} {a.get('lastName') or ''}".strip()
    if wanted and (wanted in name.lower() or wanted in (a.get("email") or "").lower()):
        print(f"  invitation en attente : {name} · {a.get('email')}")
