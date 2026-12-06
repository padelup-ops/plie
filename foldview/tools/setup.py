"""FOLDVIEW CLOCK : prépare App Store Connect (identifiant de l'app, capacités, fiche, groupe de testeurs).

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
app_id = base + ".foldview"
print("BUNDLE_APP", app_id)

existing = {b["attributes"]["identifier"]: b["id"] for b in call("GET", "/v1/bundleIds?limit=200&filter[platform]=IOS").get("data", [])}
if app_id in existing:
    print("ok     identifiant déjà là :", app_id)
    bundle = existing[app_id]
else:
    r = call("POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {"identifier": app_id, "name": "FoldView Clock", "platform": "IOS"}}})
    print("ok     identifiant créé :" if "data" in r else "ÉCHEC  identifiant :", app_id, "" if "data" in r else r)
    bundle = r.get("data", {}).get("id")

# Les capacités de l'identifiant. WeatherKit ne se règle pas par cette API (elle ne connaît pas ce type) : on dit
# seulement ce qui est là. Elle s'active sur developer.apple.com (Identifiers > l'app > Capabilities et App Services),
# ou d'elle-même à la signature automatique quand l'app la demande.
if bundle:
    have = sorted(c["attributes"]["capabilityType"] for c in call("GET", f"/v1/bundleIds/{bundle}/bundleIdCapabilities").get("data", []))
    print("CAPACITÉS", ", ".join(have) or "aucune")

apps = call("GET", "/v1/apps?limit=200").get("data", [])
mine = [a for a in apps if a["attributes"]["bundleId"] == app_id]
if not mine:
    print("FICHE  à créer sur App Store Connect")
    sys.exit(0)
cid = mine[0]["id"]
print("FICHE  ok", cid, "|", mine[0]["attributes"]["name"])

# Un groupe de testeurs internes qui reçoit tous les builds
groups = call("GET", f"/v1/apps/{cid}/betaGroups?limit=50").get("data", [])
for g in groups:
    print("GROUPE", g["attributes"]["name"], "| interne" if g["attributes"].get("isInternalGroup") else "| externe")
if not any(g["attributes"].get("isInternalGroup") for g in groups):
    r = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups", "attributes": {"name": "FoldView interne", "isInternalGroup": True,
                                                                                        "hasAccessToAllBuilds": True},
                                                 "relationships": {"app": {"data": {"type": "apps", "id": cid}}}}})
    print("ok     groupe interne créé" if "data" in r else "ÉCHEC  groupe interne " + json.dumps(r)[:400])

# Les membres du compte App Store Connect testent en interne : on les met dans le groupe interne (comme pour les
# autres apps du dépôt).
internal = [g for g in call("GET", f"/v1/apps/{cid}/betaGroups?limit=50").get("data", []) if g["attributes"].get("isInternalGroup")]
if internal:
    gid = internal[0]["id"]
    have = {t["attributes"].get("email") for t in call("GET", f"/v1/betaGroups/{gid}/betaTesters?limit=200").get("data", [])}
    for u in call("GET", "/v1/users?limit=50").get("data", []):
        ua = u["attributes"]
        email = ua.get("username") or ua.get("email")
        if not email or email in have:
            continue
        r = call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters",
                 "attributes": {"email": email, "firstName": ua.get("firstName") or "", "lastName": ua.get("lastName") or ""},
                 "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": gid}]}}}})
        print("ok     membre du compte ajouté comme testeur interne" if "data" in r else "       testeur interne : " + r.get("detail", "")[:300])
    # Des testeurs demandés par leur prénom. Un membre du compte qui ne voit que certaines apps ne peut pas tester
    # celle-ci tant qu'elle n'est pas dans sa liste : on l'y ajoute, puis on le met dans le groupe.
    WANTED = ["matthew", "brett"]
    first = lambda u: (u["attributes"].get("firstName") or "").strip().lower()
    users = call("GET", "/v1/users?limit=200").get("data", [])
    invited = call("GET", "/v1/userInvitations?limit=200").get("data", [])
    have = {(t["attributes"].get("email") or "").lower() for t in call("GET", f"/v1/betaGroups/{gid}/betaTesters?limit=200").get("data", [])}
    for name in WANTED:
        found = [u for u in users if first(u) == name]
        if not found:
            waiting = any(first(u) == name for u in invited)
            print(f"TESTEUR {name.capitalize()} :", "invité sur le compte, mais il n'a pas encore accepté l'e-mail d'Apple" if waiting
                  else "pas trouvé parmi les membres du compte App Store Connect")
            continue
        for u in found:
            ua = u["attributes"]
            email = ua.get("username") or ua.get("email") or ""
            who = f"TESTEUR {ua.get('firstName')} {(ua.get('lastName') or ' ')[:1]}. ({','.join(ua.get('roles') or [])}) :"
            if email.lower() in have:
                print(who, "déjà dans le groupe interne")
                continue
            if not ua.get("allAppsVisible"):
                visible = {x["id"] for x in call("GET", f"/v1/users/{u['id']}/visibleApps?limit=200").get("data", [])}
                if cid not in visible:
                    r = call("POST", f"/v1/users/{u['id']}/relationships/visibleApps", {"data": [{"type": "apps", "id": cid}]})
                    print(who, "accès à l'app ajouté" if "error" not in r else "ÉCHEC accès à l'app " + str(r.get("detail", ""))[:200].replace(email, "…"))
            r = call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters",
                     "attributes": {"email": email, "firstName": ua.get("firstName") or "", "lastName": ua.get("lastName") or ""},
                     "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": gid}]}}}})
            print(who, "ajouté au groupe interne" if "data" in r else "ÉCHEC " + str(r.get("detail", ""))[:300].replace(email, "…"))
    count = len(call("GET", f"/v1/betaGroups/{gid}/betaTesters?limit=200").get("data", []))
    print("TESTEURS internes :", count)

# Les derniers builds reçus, pour savoir où en est le traitement
builds = call("GET", f"/v1/builds?filter[app]={cid}&sort=-uploadedDate&limit=5").get("data", [])
for b in builds:
    print("BUILD", b["attributes"]["version"], "|", b["attributes"]["processingState"], "|", b["attributes"]["uploadedDate"])
