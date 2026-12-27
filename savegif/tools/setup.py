"""SAVEGIF : prépare App Store Connect avant un envoi sur TestFlight.

- crée les identifiants des trois extensions (clavier, partage, stickers) s'ils manquent, et coche sur chacun
  le droit « App Groups » ;
- dit si la fiche de l'app existe et dans quel état est l'achat SaveGIF Pro ;
- crée le groupe de testeurs internes et y met les mêmes testeurs internes que Foldboard.

Ce qui ne se fait pas ici (l'API d'Apple ne le permet pas) : créer la fiche, créer le groupe d'app
group.com.padelup.savegif dans le portail développeur, et le rattacher à chaque identifiant.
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

# Les droits de chaque identifiant. L'app a les siens (groupe d'app, iCloud) : on les lit sans y toucher.
# Les trois extensions lisent la bibliothèque par le groupe d'app : sans le droit « App Groups » sur leur
# identifiant, la signature automatique ne leur fait pas de profil (« Authentication failed », puis
# « No profiles for … were found »). On le coche ici ; le groupe lui-même, la signature le rattache.
existing = {b["attributes"]["identifier"]: b["id"]
            for b in call("GET", "/v1/bundleIds?limit=200&filter[platform]=IOS").get("data", [])}
for ident, _ in IDENTIFIERS:
    if ident not in existing:
        continue
    r = call("GET", f"/v1/bundleIds/{existing[ident]}/bundleIdCapabilities")
    if failed(r):
        print("       droits non lus :", ident, r.get("error"))
        continue
    kinds = sorted(c["attributes"].get("capabilityType", "") for c in r.get("data", []))
    print("       droits de", ident, ":", ", ".join(kinds) or "aucun")
    if ident != APP and "APP_GROUPS" not in kinds:
        r = call("POST", "/v1/bundleIdCapabilities", {"data": {
            "type": "bundleIdCapabilities", "attributes": {"capabilityType": "APP_GROUPS"},
            "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": existing[ident]}}}}})
        print("ÉCHEC  droit « App Groups » : %s %s" % (ident, r.get("error")) if failed(r)
              else "ok     droit « App Groups » coché : " + ident)

# Rattacher le groupe d'app à un identifiant ne se fait qu'à la main : la clé API n'a pas accès aux groupes d'app
# (la demande de Xcode sur « appGroups » reçoit 401), donc ni cet outil ni la signature automatique ne le peuvent.
# Un identifiant qui a déjà son profil de signature est prêt ; pour les autres, on rappelle quoi faire.
for ident, _ in IDENTIFIERS[1:]:
    if ident in existing and not call("GET", f"/v1/bundleIds/{existing[ident]}/profiles?limit=5").get("data"):
        print("À FAIRE à la main, dans le portail développeur : Identifiers ›", ident,
              "› App Groups › Configure › cocher group.com.padelup.savegif › Save")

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
    elif here:
        # Un groupe fait à la main, avec ses testeurs : on le laisse comme il est.
        print(f"ok     groupe interne gardé tel quel : {len(here)} testeur(s)")
    else:
        r = call("POST", f"/v1/betaGroups/{gid}/relationships/betaTesters",
                 {"data": [{"type": "betaTesters", "id": t} for t in missing]})
        # Le détail de l'erreur peut nommer un testeur : on n'affiche que son code (ce journal est public).
        code = ""
        if failed(r):
            try:
                code = json.loads(r.get("detail") or "{}")["errors"][0].get("code", "")
            except (ValueError, KeyError, IndexError):
                pass
        print(f"ÉCHEC  testeurs internes non ajoutés : {r.get('error')} {code} ; ajoute-toi dans TestFlight > Testeurs internes"
              if failed(r) else f"ok     testeurs internes ajoutés : {len(missing)}")
