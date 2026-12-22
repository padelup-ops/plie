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


wanted = [(len(w.strip()), digest(w.strip().lower())) for w in (os.environ.get("LUMEN_TESTERS") or "").split(",") if w.strip()]
wanted += [(int(w.split(":")[0]), w.split(":")[1]) for w in (os.environ.get("LUMEN_TESTERS_SHA") or "").split(",") if ":" in w]
internal = next((g for g in groups if g["attributes"].get("isInternalGroup")), None)
if wanted and internal:
    people = {}  # adresse -> (prénom, nom, id de testeur s'il existe déjà)
    users = call("GET", "/v1/users?limit=200")
    for u in users.get("data", []):
        at = u["attributes"]
        people[(at.get("username") or "").lower()] = [at.get("firstName"), at.get("lastName"), None]
    testers = call("GET", "/v1/betaTesters?limit=200")
    for t in testers.get("data", []):
        at = t["attributes"]
        if at.get("email"):
            people.setdefault(at["email"].lower(), [at.get("firstName"), at.get("lastName"), None])[2] = t["id"]
    members = {t["id"] for t in call("GET", f"/v1/betaGroups/{internal['id']}/betaTesters?limit=200").get("data", [])}
    print("ÉQUIPE", len(users.get("data", [])) if "error" not in users else "illisible (%s)" % users["error"], "membres |",
          len(testers.get("data", [])), "testeurs connus |", len(members), "déjà dans le groupe interne")

    def tokens(mail, first, last):
        return [w for w in re.split(r"[^a-z0-9à-ÿ]+", " ".join([first or "", last or "", mail.split("@")[0]]).lower()) if w]

    for n, (size, sha) in enumerate(wanted, 1):
        hits = [(mail, v) for mail, v in people.items() if mail and any(digest(w[:size]) == sha for w in tokens(mail, v[0], v[1]))]
        if len(hits) != 1:
            print(f"ÉCHEC  testeur {n} :", "introuvable dans l'équipe App Store Connect" if not hits else f"{len(hits)} personnes correspondent, précise")
            continue
        mail, (first, last, tid) = hits[0]
        hide = lambda r: ("%s %s" % (r.get("error"), r.get("detail") or ""))[:400].replace(mail, "…")  # noqa: E731
        if tid in members:
            print(f"ok     testeur {n} déjà dans le groupe interne")
        elif tid:
            r = call("POST", f"/v1/betaGroups/{internal['id']}/relationships/betaTesters", {"data": [{"type": "betaTesters", "id": tid}]})
            print(f"ok     testeur {n} ajouté au groupe interne" if "error" not in r else f"ÉCHEC  testeur {n} : " + hide(r))
        else:
            r = call("POST", "/v1/betaTesters", {"data": {"type": "betaTesters", "attributes": {"email": mail, "firstName": first, "lastName": last},
                                                    "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": internal["id"]}]}}}})
            print(f"ok     testeur {n} créé et ajouté au groupe interne" if "data" in r else f"ÉCHEC  testeur {n} : " + hide(r))
