"""SAVEGIF : prépare App Store Connect avant un envoi sur TestFlight.

- crée les identifiants des trois extensions (clavier, partage, stickers) s'ils manquent ;
- dit si la fiche de l'app existe et dans quel état est l'achat SaveGIF Pro ;
- crée le groupe de testeurs internes et y met les mêmes testeurs internes que Foldboard.

Ce qui ne se fait pas ici (l'API d'Apple ne le permet pas) : créer la fiche, et créer le groupe d'app
group.com.padelup.savegif dans le portail développeur.
Peut être relancé sans risque : ce qui existe déjà est gardé. Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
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
        return {"error": e.code, "detail": e.read().decode()[:2000]}


def failed(r):
    return isinstance(r, dict) and "error" in r


APP = "com.padelup.savegif"
PRODUCT = APP + ".pro"
IDENTIFIERS = [(APP, "SaveGIF"), (APP + ".keyboard", "SaveGIF Keyboard"), (APP + ".share", "SaveGIF Share"),
               (APP + ".messages", "SaveGIF Messages")]

existing = {b["attributes"]["identifier"]: b["id"]
            for b in call("GET", "/v1/bundleIds?limit=200&filter[platform]=IOS").get("data", [])}
for ident, name in IDENTIFIERS:
    if ident in existing:
        print("ok     identifiant déjà là :", ident)
        continue
    r = call("POST", "/v1/bundleIds", {"data": {"type": "bundleIds",
                                                "attributes": {"identifier": ident, "name": name, "platform": "IOS"}}})
    print("ok     identifiant créé :" if "data" in r else "ÉCHEC  identifiant :", ident, "" if "data" in r else r)

# Les droits déjà cochés sur l'identifiant de l'app (le groupe d'app et iCloud se cochent dans le portail).
if APP in existing:
    caps = call("GET", f"/v1/bundleIds/{existing[APP]}/bundleIdCapabilities?limit=50").get("data", [])
    kinds = sorted(c["attributes"].get("capabilityType", "") for c in caps)
    print("       droits de l'app :", ", ".join(kinds) or "aucun")
    for wanted, label in (("APP_GROUPS", "App Groups"), ("ICLOUD", "iCloud")):
        if wanted not in kinds:
            print(f"       à savoir : « {label} » n'est pas coché sur {APP} ; la signature l'ajoute si elle le peut")

apps = call("GET", f"/v1/apps?filter[bundleId]={APP}&limit=5").get("data", [])
mine = [a for a in apps if a["attributes"]["bundleId"] == APP]
if not mine:
    print("FICHE  à créer sur App Store Connect (nom SaveGIF, identifiant " + APP + ")")
    sys.exit(0)
cid = mine[0]["id"]
print("FICHE  ok", cid, "|", mine[0]["attributes"].get("name"))

purchases = call("GET", f"/v1/apps/{cid}/inAppPurchasesV2?limit=20").get("data", [])
pro = [p for p in purchases if p["attributes"].get("productId") == PRODUCT]
if pro:
    print("ACHAT ", PRODUCT, "|", pro[0]["attributes"].get("state"), "|", pro[0]["attributes"].get("inAppPurchaseType"))
else:
    print("ACHAT  à créer sur App Store Connect : non consommable,", PRODUCT)


def internal_group(app_id):
    groups = call("GET", f"/v1/apps/{app_id}/betaGroups?limit=50").get("data", [])
    return next((g for g in groups if g["attributes"].get("isInternalGroup")), None)


group = internal_group(cid)
if group:
    print("ok     groupe interne déjà là :", group["attributes"]["name"])
else:
    r = call("POST", "/v1/betaGroups", {"data": {
        "type": "betaGroups",
        "attributes": {"name": "SaveGIF interne", "isInternalGroup": True, "hasAccessToAllBuilds": True},
        "relationships": {"app": {"data": {"type": "apps", "id": cid}}}}})
    print("ok     groupe interne créé" if "data" in r else "ÉCHEC  groupe interne " + json.dumps(r)[:400])
    group = internal_group(cid)

# Les testeurs internes : les mêmes personnes que pour Foldboard (les comptes du propriétaire). Personne d'autre.
if group:
    gid = group["id"]
    here = {t["id"] for t in call("GET", f"/v1/betaGroups/{gid}/betaTesters?limit=200").get("data", [])}
    model = call("GET", "/v1/apps?filter[bundleId]=com.padelup.foldboard&limit=5").get("data", [])
    source = internal_group(model[0]["id"]) if model else None
    wanted = [t["id"] for t in call("GET", f"/v1/betaGroups/{source['id']}/betaTesters?limit=200").get("data", [])] if source else []
    missing = [t for t in wanted if t not in here]
    if not wanted:
        print("       aucun testeur interne à reprendre : ajoute-toi dans TestFlight > Testeurs internes")
    elif not missing:
        print(f"ok     testeurs internes déjà là : {len(here)}")
    else:
        r = call("POST", f"/v1/betaGroups/{gid}/relationships/betaTesters",
                 {"data": [{"type": "betaTesters", "id": t} for t in missing]})
        print(f"ÉCHEC  testeurs internes {json.dumps(r)[:300]}" if failed(r) else f"ok     testeurs internes ajoutés : {len(missing)}")
