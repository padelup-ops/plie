"""FOLDPAD : ajoute un testeur interne déjà présent dans d'autres apps de l'équipe, une fois un build prêt.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY ; FIRST_NAME (le prénom cherché, « Brett » par défaut) ;
BUILD_NUMBER (le build à attendre, 11 par défaut) ; WAIT_MINUTES (combien de temps l'attendre, 60 par défaut).

Le testeur est retrouvé par son prénom parmi les testeurs de l'équipe qui sont dans un groupe interne d'une autre app.
Le dépôt est public : son adresse est masquée dans les journaux et n'y paraît jamais, seulement un aperçu (b…@g…).
Quand le build est traité par Apple, le testeur est ajouté au groupe interne de Foldpad (créé s'il n'existe pas),
et le build est donné à ce groupe s'il ne reçoit pas déjà tous les builds. TestFlight lui envoie alors l'invitation.
"""
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
FIRST = os.environ.get("FIRST_NAME", "").strip() or "Brett"
BUILD = os.environ.get("BUILD_NUMBER", "").strip() or "11"
# The SHA-256 of the address given by the owner (in lower case): the address itself never goes to GitHub (the repository
# is public). Given, the tester is the one with that address, whatever groups they are in.
WANT = os.environ.get("EMAIL_SHA256", "").strip().lower()
WAIT = int(os.environ.get("WAIT_MINUTES", "").strip() or "60")


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:1500]}


def hide(email):
    name, _, domain = email.partition("@")
    return f"{name[:1]}…@{domain[:1]}…"


def fail(text):
    print("::error::" + text)
    sys.exit(1)


apps = call("GET", "/v1/apps?filter[bundleId]=com.padelup.foldpad").get("data", [])
if not apps:
    fail("fiche Foldpad introuvable")
app_id = apps[0]["id"]

# 1. The tester, by first name, among the team's testers who are in an internal group of some app.
found = {}
for key in ("firstName", "lastName"):
    r = call("GET", f"/v1/betaTesters?filter[{key}]={urllib.parse.quote(FIRST)}&limit=50&include=betaGroups&limit[betaGroups]=50"
                    "&fields[betaTesters]=firstName,lastName,email,betaGroups&fields[betaGroups]=name,isInternalGroup")
    if "error" in r:
        fail("recherche des testeurs : " + json.dumps(r)[:500])
    groups = {g["id"]: g["attributes"] for g in r.get("included", []) if g["type"] == "betaGroups"}
    for t in r.get("data", []):
        email = (t["attributes"].get("email") or "").lower()
        if not email:
            continue
        print(f"::add-mask::{email}")
        ids = [g["id"] for g in ((t.get("relationships", {}).get("betaGroups", {}) or {}).get("data") or [])]
        internal = [groups[i]["name"] for i in ids if i in groups and groups[i].get("isInternalGroup")]
        if internal:
            found.setdefault(email, {"id": t["id"], "groups": set()})["groups"].update(internal)

def sha(email):
    return hashlib.sha256(email.strip().lower().encode()).hexdigest()


if WANT:
    hit = {e: t for e, t in found.items() if sha(e) == WANT}
    if not hit:  # not among the internal testers of that name: every tester of the team, page by page
        path = "/v1/betaTesters?limit=200&fields[betaTesters]=email,firstName"
        for _ in range(50):
            r = call("GET", path)
            for t in r.get("data", []):
                email = (t["attributes"].get("email") or "").lower()
                if email and sha(email) == WANT:
                    print(f"::add-mask::{email}")
                    hit[email] = {"id": t["id"], "groups": set()}
            nxt = (r.get("links") or {}).get("next")
            if hit or not nxt:
                break
            path = nxt.replace(API, "")
    if not hit:
        fail("aucun testeur de l'équipe n'a l'adresse donnée : il faut d'abord l'inviter dans App Store Connect (Utilisateurs et accès)")
    found = hit
    print("adresse donnée : retrouvée parmi les testeurs de l'équipe")
if not found:
    fail(f"aucun testeur interne prénommé {FIRST} dans les autres apps de l'équipe")
if len(found) > 1:
    fail(f"{len(found)} testeurs internes prénommés {FIRST} : " + " ; ".join(hide(e) for e in found) +
         ". Lancer à nouveau avec le prénom et le nom, ou l'adresse.")
email, tester = next(iter(found.items()))
print(f"testeur trouvé : {FIRST} ({hide(email)}), interne dans {len(tester['groups'])} groupe(s) : {', '.join(sorted(tester['groups']))}")

# Internal testers must be users of the App Store Connect team.
users = call("GET", f"/v1/users?filter[username]={urllib.parse.quote(email)}&limit=1&fields[users]=allAppsVisible").get("data", [])
print("utilisateur App Store Connect : " + ("oui" if users else "non trouvé par son adresse (il est pourtant testeur interne ailleurs)"))

# 2. Foldpad's internal group.
gr = call("GET", f"/v1/apps/{app_id}/betaGroups?limit=50&fields[betaGroups]=name,isInternalGroup,hasAccessToAllBuilds")
internal = [g for g in gr.get("data", []) if g["attributes"].get("isInternalGroup")]
if internal:
    group = internal[0]
else:
    made = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups",
        "attributes": {"name": "Équipe", "isInternalGroup": True, "hasAccessToAllBuilds": True},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})
    if "error" in made:
        fail("création du groupe interne : " + json.dumps(made)[:500])
    group = made["data"]
    print("groupe interne « Équipe » créé (il reçoit tous les builds)")
gid, gname, every = group["id"], group["attributes"]["name"], group["attributes"].get("hasAccessToAllBuilds")
print(f"groupe interne de Foldpad : « {gname} »" + (" (reçoit tous les builds)" if every else ""))

# 3. Wait for the build to be processed.
build = None
deadline = time.time() + WAIT * 60
while True:
    r = call("GET", f"/v1/builds?filter[app]={app_id}&filter[version]={BUILD}&limit=1&fields[builds]=version,processingState")
    data = r.get("data") or []
    state = data[0]["attributes"]["processingState"] if data else "pas encore reçu"
    if state == "VALID":
        build = data[0]
        break
    if state in ("FAILED", "INVALID"):
        fail(f"build {BUILD} : {state}")
    if time.time() > deadline:
        fail(f"build {BUILD} toujours « {state} » après {WAIT} min : rien n'a été changé, relancer plus tard")
    print(f"build {BUILD} : {state}, on attend…", flush=True)
    time.sleep(60)
print(f"build {BUILD} : traité (VALID)")

# 4. The tester in Foldpad's internal group, and the build for the group.
# An internal tester must see the app in App Store Connect: a user who does not see every app is given this one.
if users and not users[0]["attributes"].get("allAppsVisible"):
    r = call("POST", f"/v1/users/{users[0]['id']}/relationships/visibleApps", {"data": [{"type": "apps", "id": app_id}]})
    print("accès à Foldpad dans App Store Connect : " + ("donné" if "error" not in r else "refusé " + str(r["error"])))
r = call("POST", f"/v1/betaGroups/{gid}/relationships/betaTesters", {"data": [{"type": "betaTesters", "id": tester["id"]}]})
if "error" in r:
    print("ajout au groupe refusé (" + str(r["error"]) + ") : " + r.get("detail", "").replace(email, hide(email))[:400])
# Apple's answer is not enough: the group is read back.
members = call("GET", f"/v1/betaGroups/{gid}/betaTesters?limit=200&fields[betaTesters]=email").get("data", [])
if not any((t["attributes"].get("email") or "").lower() == email for t in members):
    fail(f"{FIRST} n'est pas dans le groupe interne « {gname} »")
print(f"{FIRST} est dans le groupe interne « {gname} » de Foldpad")
if not every:
    r = call("POST", f"/v1/betaGroups/{gid}/relationships/builds", {"data": [{"type": "builds", "id": build["id"]}]})
    if "error" in r and r["error"] != 409:
        fail("build donné au groupe : " + json.dumps(r)[:600])
    print(f"build {BUILD} donné au groupe « {gname} »")

detail = (call("GET", f"/v1/builds/{build['id']}/buildBetaDetail").get("data") or {}).get("attributes", {})
line = f"{FIRST} ({hide(email)}) peut tester Foldpad : build {BUILD}, TestFlight interne {detail.get('internalBuildState', '?')}"
print(line)
print("::notice::" + line)
