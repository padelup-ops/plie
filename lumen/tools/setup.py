"""LUMEN CLASH : prépare App Store Connect (identifiant de l'app, fiche, groupe de testeurs).

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID (celui d'Origamo, pour trouver le préfixe).
LUMEN_TESTERS (facultatif, en clair) ou LUMEN_TESTERS_SHA (empreintes « longueur:sha256 ») : débuts de prénom,
de nom ou d'adresse de membres de l'équipe App Store Connect à inscrire comme testeurs internes.
Écrit le rapport sur la sortie standard. N'invente rien : la fiche de l'app doit être créée à la main
sur App Store Connect (l'API d'Apple ne le permet pas).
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
suffix = os.environ.get("APP_SUFFIX") or "lumenclash"
if not suffix.replace("-", "").isalnum():
    sys.exit("ÉCHEC  suffixe d'identifiant invalide")
app_id = base + "." + suffix
print("BUNDLE_APP", app_id)

existing = {b["attributes"]["identifier"]: b["id"] for b in call("GET", "/v1/bundleIds?limit=200&filter[platform]=IOS").get("data", [])}
for ident, name in [(app_id, os.environ.get("APP_NAME") or "Lumen Clash")]:
    if ident in existing:
        print("ok     identifiant déjà là :", ident)
        continue
    r = call("POST", "/v1/bundleIds", {"data": {"type": "bundleIds", "attributes": {"identifier": ident, "name": name, "platform": "IOS"}}})
    print("ok     identifiant créé :" if "data" in r else "ÉCHEC  identifiant :", ident, "" if "data" in r else r)
    if "data" in r:
        existing[ident] = r["data"]["id"]

# seule la fiche de Lumen Clash est lue : les autres apps du compte n'ont rien à faire dans un journal public
mine = call("GET", "/v1/apps?limit=5&filter[bundleId]=" + app_id).get("data", [])
mine = [a for a in mine if a["attributes"]["bundleId"] == app_id]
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
    r = call("POST", "/v1/betaGroups", {"data": {"type": "betaGroups", "attributes": {"name": "Lumen Clash interne", "isInternalGroup": True,
                                                                                        "hasAccessToAllBuilds": True},
                                                 "relationships": {"app": {"data": {"type": "apps", "id": cid}}}}})
    print("ok     groupe interne créé" if "data" in r else "ÉCHEC  groupe interne " + json.dumps(r)[:400])
    groups = groups + [r["data"]] if "data" in r else groups

# Testeurs internes : des membres de l'équipe, retrouvés par le début de leur prénom, de leur nom ou de leur adresse.
# Le dépôt et le rapport sont publics : on n'y écrit ni nom ni adresse. Les débuts cherchés arrivent sous forme
# d'empreintes (« longueur:sha256 »), et le rapport dit « testeur 1 ».
def digest(text):
    return hashlib.sha256(text.encode()).hexdigest()[:16]


def pages(path):
    """Toutes les pages d'une liste."""
    while path:
        r = call("GET", path)
        if "error" in r:
            print("       lecture impossible", path.split("?")[0], r["error"])
            return
        yield from r.get("data", [])
        nxt = r.get("links", {}).get("next")
        path = nxt[len(API):] if nxt else None


def matches(size, sha, *texts):
    """Vrai si un morceau de `size` lettres d'un des textes a l'empreinte cherchée."""
    for text in texts:
        low = (text or "").lower()
        if any(digest(low[i:i + size]) == sha for i in range(max(0, len(low) - size + 1))):
            return True
    return False


def why(r):
    try:
        return " | ".join(f"{x.get('code')}: {x.get('detail')}" for x in json.loads(r["detail"]).get("errors", []))
    except Exception:
        return (r.get("detail") or "")[:300]


wanted = [(len(w.strip()), digest(w.strip().lower())) for w in (os.environ.get("LUMEN_TESTERS") or "").split(",") if w.strip()]
wanted += [(int(w.split(":")[0]), w.split(":")[1]) for w in (os.environ.get("LUMEN_TESTERS_SHA") or "").split(",") if ":" in w]
internal = next((g for g in groups if g["attributes"].get("isInternalGroup")), None)
if wanted and internal:
    # Un testeur interne est forcément un membre de l'équipe App Store Connect.
    users = list(pages("/v1/users?limit=200"))
    in_group = {(t["attributes"].get("email") or "").lower() for t in pages(f"/v1/betaGroups/{internal['id']}/betaTesters?limit=200")}
    print("ÉQUIPE", len(users), "membres |", len(in_group), "déjà dans le groupe interne")
    invitations = testers = None
    for n, (size, sha) in enumerate(wanted, 1):
        def fits(at, mail):
            return matches(size, sha, f"{at.get('firstName') or ''} {at.get('lastName') or ''}", (mail or "").split("@")[0])
        hits = [u for u in users if fits(u["attributes"], u["attributes"].get("username"))]
        if len(hits) > 1:
            print(f"ÉCHEC  testeur {n} : {len(hits)} membres de l'équipe correspondent, précise")
            continue
        if not hits:
            # Pas dans l'équipe : on dit seulement où cette personne est connue, sans l'inviter d'office.
            invitations = list(pages("/v1/userInvitations?limit=200")) if invitations is None else invitations
            if testers is None:
                testers = {}
                for t in pages("/v1/betaTesters?limit=200"):
                    testers[(t["attributes"].get("email") or "").lower()] = t["attributes"]
            pending = sum(1 for i in invitations if fits(i["attributes"], i["attributes"].get("email")))
            known = sum(1 for mail, at in testers.items() if fits(at, mail))
            print(f"ÉCHEC  testeur {n} : pas membre de l'équipe App Store Connect |",
                  f"{pending} invitation(s) en attente | {known} testeur(s) externe(s) connu(s) sur {len(testers)}")
            continue
        user, at = hits[0], hits[0]["attributes"]
        mail = at.get("username") or ""
        if mail.lower() in in_group:
            print(f"ok     testeur {n} déjà dans le groupe interne")
            continue
        print(f"       testeur {n} : membre de l'équipe | rôles {at.get('roles')} | voit toutes les apps : {at.get('allAppsVisible')}")
        if not at.get("allAppsVisible"):
            r = call("POST", f"/v1/users/{user['id']}/relationships/visibleApps", {"data": [{"type": "apps", "id": cid}]})
            print(f"ok     testeur {n} : accès à l'app donné" if "error" not in r else f"ÉCHEC  testeur {n}, accès à l'app : " + why(r).replace(mail, "…"))
        r = call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters", "attributes": {
            "email": mail, "firstName": at.get("firstName"), "lastName": at.get("lastName")},
            "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": internal["id"]}]}}}})
        if "error" in r:
            old = call("GET", f"/v1/betaTesters?limit=5&filter[email]={urllib.parse.quote(mail)}").get("data", [])
            if old:
                r = call("POST", f"/v1/betaGroups/{internal['id']}/relationships/betaTesters", {"data": [{"type": "betaTesters", "id": old[0]["id"]}]})
        print(f"ok     testeur {n} ajouté au groupe interne" if "error" not in r else f"ÉCHEC  testeur {n}, groupe interne : " + why(r).replace(mail, "…"))
