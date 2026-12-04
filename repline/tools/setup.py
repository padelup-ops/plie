"""REPLINE : prépare App Store Connect (identifiants de l'app, de ses widgets et de l'app Apple Watch, capacités,
groupe de test interne).

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
La fiche de l'app doit être créée à la main sur App Store Connect (l'API d'Apple ne le permet pas) :
nom « Repline », identifiant com.padelup.repline. Tant qu'elle n'existe pas, le build est signé mais pas envoyé.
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


APP = "com.padelup.repline"
# Le groupe d'apps (group.com.padelup.repline) ne se gère pas par l'API : avec une clé API, Xcode se voit refuser la
# requête « appGroups » (vu dans son journal détaillé, build 5), et l'export échoue avec « Authentication failed » puis
# « No profiles for … were found ». Deux gestes à la main, une fois, sur developer.apple.com > Certificates,
# Identifiers & Profiles > Identifiers :
#   1. menu « App Groups » > + : créer group.com.padelup.repline ;
#   2. menu « App IDs » : ouvrir chacun des 4 identifiants ci-dessous, ligne « App Groups » > Configure (ou Edit),
#      cocher group.com.padelup.repline, Continue, Save.
GROUP = "group.com.padelup.repline"
# Chaque identifiant et les capacités que son profil doit porter (les mêmes que dans les droits signés par le CI).
BUNDLES = [
    (APP, "Repline", ["HEALTHKIT", "APP_GROUPS", "IN_APP_PURCHASE"]),
    (APP + ".widgets", "Repline Widgets", ["APP_GROUPS"]),
    (APP + ".watchkitapp", "Repline Watch", ["HEALTHKIT", "APP_GROUPS"]),
    (APP + ".watchkitapp.widgets", "Repline Watch Widgets", ["APP_GROUPS"]),
]
existing = {b["attributes"]["identifier"]: b["id"] for b in call("GET", "/v1/bundleIds?limit=200").get("data", [])}
for ident, name, caps in BUNDLES:
    if ident in existing:
        print("ok     identifiant déjà là :", ident)
        bid = existing[ident]
    else:
        r = call("POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {"identifier": ident, "name": name, "platform": "IOS"}}})
        print("ok     identifiant créé :" if "data" in r else "ÉCHEC  identifiant :", ident, "" if "data" in r else r)
        if "data" not in r:
            continue
        bid = r["data"]["id"]
    have = {c["attributes"].get("capabilityType") for c in call("GET", f"/v1/bundleIds/{bid}/bundleIdCapabilities").get("data", [])}
    for cap in caps:
        if cap in have:
            continue
        r = call("POST", "/v1/bundleIdCapabilities", {"data": {"type": "bundleIdCapabilities", "attributes": {"capabilityType": cap},
                 "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}}}}})
        print("ok     capacité" if "data" in r else "       capacité non ajoutée (Xcode la demandera à la signature)", cap, "→", ident)
    print("       capacités de", ident, ":", ", ".join(sorted(c["attributes"].get("capabilityType") or "?" for c in
          call("GET", f"/v1/bundleIds/{bid}/bundleIdCapabilities").get("data", []))) or "aucune")
    profiles = call("GET", f"/v1/bundleIds/{bid}/profiles?limit=20").get("data", [])
    print("       profils de", ident, ":", ", ".join(f"{q['attributes'].get('profileType')} {q['attributes'].get('profileState')}" for q in profiles) or "aucun")

# Le groupe d'apps est-il coché dans chaque identifiant ? L'API ne le dit pas : on crée un profil App Store jetable par
# identifiant, on y lit les droits que le profil accorde, puis on le supprime. (Rien de personnel n'est affiché.)
import base64
import plistlib
certs = call("GET", "/v1/certificates?limit=200").get("data", [])
kinds = sorted({c["attributes"].get("certificateType") or "?" for c in certs})
print("       certificats du compte (types) :", ", ".join(kinds) or "aucun")
dist = [c for c in certs if c["attributes"].get("certificateType") in ("DISTRIBUTION", "IOS_DISTRIBUTION")]
existing = {b["attributes"]["identifier"]: b["id"] for b in call("GET", "/v1/bundleIds?limit=200").get("data", [])}
linked = 0
# Témoin : Foldboard, dont le groupe est rattaché et fonctionne. S'il ne ressort pas ici, c'est la lecture qui est fausse.
for ident, _, caps in BUNDLES + [("com.padelup.foldboard", "témoin", [])]:
    if not dist or ident not in existing:
        continue
    r = call("POST", "/v1/profiles", {"data": {"type": "profiles", "attributes": {"name": "Repline verification " + ident.split("repline")[-1].strip(".") or "app",
             "profileType": "IOS_APP_STORE"}, "relationships": {
                 "bundleId": {"data": {"type": "bundleIds", "id": existing[ident]}},
                 "certificates": {"data": [{"type": "certificates", "id": dist[0]["id"]}]}}}})
    if "data" not in r:
        print("       profil d'essai refusé pour", ident, ":", str(r.get("detail", ""))[:300])
        continue
    raw = base64.b64decode(r["data"]["attributes"].get("profileContent") or "")
    start, end = raw.find(b"<?xml"), raw.find(b"</plist>")
    groups = plistlib.loads(raw[start:end + 8]).get("Entitlements", {}).get("com.apple.security.application-groups", []) if start >= 0 else []
    call("DELETE", f"/v1/profiles/{r['data']['id']}")
    if ident == "com.padelup.foldboard":
        print("       témoin", ident, "→", ", ".join(groups) or "aucun groupe")
        continue
    ok = GROUP in groups
    linked += ok
    print("ok     groupe coché :" if ok else "MANQUE groupe d'apps pas coché dans l'identifiant :", ident, "→", ", ".join(groups) or "aucun groupe")
if dist:
    print(f"GROUPE coché dans {linked} identifiant(s) sur {len(BUNDLES)}")
else:
    print("       pas de certificat de distribution classique : impossible de lire les droits par un profil d'essai")

apps = call("GET", "/v1/apps?limit=200").get("data", [])
mine = [a for a in apps if a["attributes"]["bundleId"] == APP]
if not mine:
    print("FICHE  à créer sur App Store Connect (nom Repline, identifiant " + APP + ")")
    sys.exit(0)
cid = mine[0]["id"]
print("FICHE  ok", cid)
print("GROUPE d'apps à créer à la main, puis à cocher dans les 4 identifiants (App Groups > Configure) :", GROUP)

groups = call("GET", f"/v1/apps/{cid}/betaGroups?limit=50").get("data", [])
for g in groups:
    print("GROUPE", g["attributes"]["name"], "| interne" if g["attributes"].get("isInternalGroup") else "| externe")
if not any(g["attributes"].get("isInternalGroup") for g in groups):
    r = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups", "attributes": {"name": "Repline interne", "isInternalGroup": True,
                                                                                        "hasAccessToAllBuilds": True},
                                                 "relationships": {"app": {"data": {"type": "apps", "id": cid}}}}})
    print("ok     groupe interne créé" if "data" in r else "ÉCHEC  groupe interne " + json.dumps(r)[:400])

# Testeurs internes : les personnes déjà testeuses internes de Foldly (ou la liste REPLINE_TESTERS, séparée par des
# virgules). On n'invite pas toute l'équipe App Store Connect : Apple refuse d'ailleurs ceux qui n'ont pas accès à l'app
# (« Tester(s) cannot be assigned »). Aucune adresse n'est écrite dans ce dépôt ni dans ce journal.
wanted = {e.strip().lower() for e in os.environ.get("REPLINE_TESTERS", "").split(",") if e.strip()}
internal = [g for g in call("GET", f"/v1/apps/{cid}/betaGroups?limit=50").get("data", []) if g["attributes"].get("isInternalGroup")]
model = {}
for other in [a for a in apps if a["attributes"]["bundleId"] == "com.padelup.clapet"]:
    for g in call("GET", f"/v1/apps/{other['id']}/betaGroups?limit=50").get("data", []):
        if g["attributes"].get("isInternalGroup"):
            for t in call("GET", f"/v1/betaGroups/{g['id']}/betaTesters?limit=200").get("data", []):
                if not wanted or (t["attributes"].get("email") or "").lower() in wanted:
                    model[t["id"]] = t
print(f"{len(model)} testeur(s) interne(s) repris de Foldly")
if internal and model:
    gid = internal[0]["id"]
    have = {t["id"] for t in call("GET", f"/v1/betaGroups/{gid}/betaTesters?limit=200").get("data", [])}
    missing = [tid for tid in model if tid not in have]
    if missing:
        r = call("POST", f"/v1/betaGroups/{gid}/relationships/betaTesters", {"data": [{"type": "betaTesters", "id": tid} for tid in missing]})
        if isinstance(r, dict) and "error" in r:
            # Refusés d'un bloc : on les invite un par un, par leur adresse (jamais affichée).
            for tid in missing:
                at = model[tid]["attributes"]
                r1 = call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters",
                          "attributes": {k: at.get(k) for k in ("email", "firstName", "lastName") if at.get(k)},
                          "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": gid}]}}}})
                why = ""
                if "error" in r1:
                    try:
                        why = " : " + "; ".join((e.get("code") or "") + " " + (e.get("detail") or "") for e in json.loads(r1["detail"]).get("errors", []))
                    except ValueError:
                        why = " : " + str(r1["error"])
                    why = why.replace(at.get("email") or "\0", "<adresse>")[:300]
                print("ÉCHEC  testeur interne" + why if "error" in r1 else "ok     testeur interne invité")
    count = len(call("GET", f"/v1/betaGroups/{gid}/betaTesters?limit=200").get("data", []))
    print(f"GROUPE interne : {count} testeur(s)")
