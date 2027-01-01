"""FOLDNAVY : Game Center sur App Store Connect.

Active Game Center pour l'app, puis crée le classement des parties classées avec ses textes français et anglais.
Le score d'un joueur est son classement (des points, 1 000 au départ) : c'est le dernier envoyé qui compte, pas le
meilleur, puisqu'une défaite le fait baisser. Peut être relancé sans risque : ce qui existe déjà est conservé.
VERSION=1.0 lie en plus Game Center à cette version de l'app (à faire avant de la soumettre).

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID (celui d'Origamo, pour trouver le préfixe).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = os.environ["BUNDLE_ID"].rsplit(".", 1)[0] + ".duonavy"      # l'identifiant de la fiche, créée avant que le jeu ne prenne son nom
BOARD = "foldnavy.rating"                                            # le même que dans FoldNavy/Online.swift
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
problems = []


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:600]}


def ok(label, r):
    if "error" in r:
        problems.append(label)
        print(f"ÉCHEC  {label} -> {r['error']} {r['detail'][:400]}")
    else:
        print("ok     " + label)
    return r


apps = [a for a in call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}").get("data", []) if a["attributes"]["bundleId"] == BUNDLE]
if not apps:
    print("app introuvable : la fiche doit exister sur App Store Connect")
    sys.exit(1)
app_id = apps[0]["id"]

# 1. Game Center pour l'app (la capacité sur l'identifiant est activée par setup.py, avant la signature)
detail = call("GET", f"/v1/apps/{app_id}/gameCenterDetail").get("data")
if detail:
    print("ok     Game Center déjà activé")
else:
    detail = ok("Game Center activé", call("POST", "/v1/gameCenterDetails", {"data": {"type": "gameCenterDetails",
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})).get("data")
if not detail:
    sys.exit(1)

# 2. Le classement : des points, le plus grand en tête, le dernier score envoyé remplace le précédent.
TEXTS = {"en-US": ("Ranked battles", " points", " point"), "fr-FR": ("Batailles classées", " points", " point")}
have = {b["attributes"]["vendorIdentifier"]: b
        for b in call("GET", f"/v1/gameCenterDetails/{detail['id']}/gameCenterLeaderboards?limit=50").get("data", [])}
lb = have.get(BOARD)
if lb:
    print("ok     classement " + BOARD + " (déjà créé)")
else:
    lb = ok("classement " + BOARD, call("POST", "/v1/gameCenterLeaderboards", {"data": {"type": "gameCenterLeaderboards",
        "attributes": {"referenceName": "Ranked battles (rating)", "vendorIdentifier": BOARD, "defaultFormatter": "INTEGER",
                       "submissionType": "MOST_RECENT_SCORE", "scoreSortType": "DESC", "scoreRangeStart": "100", "scoreRangeEnd": "4000"},
        "relationships": {"gameCenterDetail": {"data": {"type": "gameCenterDetails", "id": detail["id"]}}}}})).get("data")
if lb:
    locs = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/gameCenterLeaderboards/{lb['id']}/localizations").get("data", [])}
    for locale, (name, suffix, single) in TEXTS.items():
        attrs = {"name": name, "formatterSuffix": suffix, "formatterSuffixSingular": single}
        if locale in locs:
            ok(f"  texte {locale}", call("PATCH", f"/v1/gameCenterLeaderboardLocalizations/{locs[locale]['id']}", {"data": {
                "type": "gameCenterLeaderboardLocalizations", "id": locs[locale]["id"], "attributes": attrs}}))
        else:
            ok(f"  texte {locale}", call("POST", "/v1/gameCenterLeaderboardLocalizations", {"data": {"type": "gameCenterLeaderboardLocalizations",
                "attributes": {"locale": locale, **attrs},
                "relationships": {"gameCenterLeaderboard": {"data": {"type": "gameCenterLeaderboards", "id": lb["id"]}}}}}))

# 3. Le lien avec une version de l'app (demandé par Apple avant la soumission)
VERSION = os.environ.get("VERSION", "").strip()
if VERSION:
    found = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&filter[versionString]={VERSION}").get("data", [])
    if not found:
        print("version", VERSION, "pas encore créée")
    else:
        ok(f"Game Center lié à la version {VERSION}", call("POST", "/v1/gameCenterAppVersions", {"data": {"type": "gameCenterAppVersions",
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": found[0]["id"]}}}}}))

print("\nGAME CENTER PRÊT" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
