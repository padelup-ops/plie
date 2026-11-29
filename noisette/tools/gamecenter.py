"""BUTTERPANIC (dossier noisette) : Game Center sur App Store Connect.

Active Game Center pour l'app, puis crée les classements avec leurs textes français et anglais : les deux contre-la-montre
(temps au centième, le plus petit gagne) et le bonus des crêpes sautées (points, le plus grand gagne). Peut être relancé sans risque : ce qui existe déjà est conservé.
VERSION=1.0 lie en plus Game Center à cette version de l'app (à faire avant de la soumettre).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.noisette"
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


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}").get("data", [])
if not apps:
    print("app introuvable : la fiche doit exister sur App Store Connect")
    sys.exit(1)
app_id = apps[0]["id"]

# 1. La capacité Game Center sur l'identifiant de l'app (sans elle, la signature du build échoue)
bundles = call("GET", f"/v1/bundleIds?filter[identifier]={BUNDLE}").get("data", [])
bundle = next((b for b in bundles if b["attributes"]["identifier"] == BUNDLE), None)
if bundle:
    caps = call("GET", f"/v1/bundleIds/{bundle['id']}/bundleIdCapabilities").get("data", [])
    if any(c["attributes"].get("capabilityType") == "GAME_CENTER" for c in caps):
        print("ok     capacité Game Center (déjà active)")
    else:
        ok("capacité Game Center", call("POST", "/v1/bundleIdCapabilities", {"data": {"type": "bundleIdCapabilities",
           "attributes": {"capabilityType": "GAME_CENTER"},
           "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}}}}}))

# 2. Game Center pour l'app
detail = call("GET", f"/v1/apps/{app_id}/gameCenterDetail").get("data")
if not detail:
    detail = ok("Game Center activé", call("POST", "/v1/gameCenterDetails", {"data": {"type": "gameCenterDetails",
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})).get("data")
if not detail:
    sys.exit(1)

# 3. Les classements. Contre-la-montre : le score est un temps en centièmes de seconde, le plus petit est le meilleur.
#    Crêpes sautées : un nombre de points, le plus grand est le meilleur.
BOARDS = [
    {"id": "butterpanic.sprint", "ref": "Time attack: the rush (4 pans)",
     "en-US": "The rush (4 pans)", "fr-FR": "Le coup de feu (4 poêles)",
     "ja": "ラッシュアワー（4枚）", "zh-Hans": "高峰时刻（4 口锅）", "zh-Hant": "尖峰時刻（4 口鍋）"},
    {"id": "butterpanic.marathon", "ref": "Time attack: the full service (12 pans)",
     "en-US": "The full service (12 pans)", "fr-FR": "Le grand service (12 poêles)",
     "ja": "フルコース（12枚）", "zh-Hans": "全套出餐（12 口锅）", "zh-Hant": "全套出餐（12 口鍋）"},
    {"id": "butterpanic.crepes", "ref": "Bonus: crepe flip (points)", "points": True,
     "en-US": "Crêpe flip", "fr-FR": "Crêpes sautées", "ja": "クレープ返し", "zh-Hans": "抛可丽饼", "zh-Hant": "拋可麗餅",
     "suffix": {"en-US": (" points", " point"), "fr-FR": (" points", " point"), "ja": ("ポイント", "ポイント"),
                "zh-Hans": (" 分", " 分"), "zh-Hant": (" 分", " 分")}},
]
have = {b["attributes"]["vendorIdentifier"]: b
        for b in call("GET", f"/v1/gameCenterDetails/{detail['id']}/gameCenterLeaderboards?limit=50").get("data", [])}
for board in BOARDS:
    lb = have.get(board["id"])
    if lb:
        print("ok     classement " + board["id"] + " (déjà créé)")
    else:
        lb = ok("classement " + board["id"], call("POST", "/v1/gameCenterLeaderboards", {"data": {"type": "gameCenterLeaderboards",
            "attributes": {"referenceName": board["ref"], "vendorIdentifier": board["id"],
                           "defaultFormatter": "INTEGER" if board.get("points") else "ELAPSED_TIME_CENTISECOND",
                           "submissionType": "BEST_SCORE", "scoreSortType": "DESC" if board.get("points") else "ASC",
                           "scoreRangeStart": "1" if board.get("points") else "100",
                           "scoreRangeEnd": "100000" if board.get("points") else "360000"},
            "relationships": {"gameCenterDetail": {"data": {"type": "gameCenterDetails", "id": detail["id"]}}}}})).get("data")
    if not lb:
        continue
    locs = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/gameCenterLeaderboards/{lb['id']}/localizations").get("data", [])}
    for locale in ("en-US", "fr-FR", "ja", "zh-Hans", "zh-Hant"):
        name = board[locale]
        assert len(name) <= 30, name
        attrs = {"name": name}
        if board.get("suffix"):
            attrs["formatterSuffix"], attrs["formatterSuffixSingular"] = board["suffix"][locale]
        if locale in locs:
            ok(f"  texte {locale}", call("PATCH", f"/v1/gameCenterLeaderboardLocalizations/{locs[locale]['id']}", {"data": {
                "type": "gameCenterLeaderboardLocalizations", "id": locs[locale]["id"], "attributes": attrs}}))
        else:
            ok(f"  texte {locale}", call("POST", "/v1/gameCenterLeaderboardLocalizations", {"data": {"type": "gameCenterLeaderboardLocalizations",
                "attributes": {"locale": locale, **attrs},
                "relationships": {"gameCenterLeaderboard": {"data": {"type": "gameCenterLeaderboards", "id": lb["id"]}}}}}))

# 4. Le lien avec une version de l'app (demandé par Apple avant la soumission)
VERSION = os.environ.get("VERSION", "").strip()
if VERSION:
    found = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&filter[versionString]={VERSION}").get("data", [])
    if not found:
        print("version", VERSION, "pas encore créée")
    else:
        ok(f"Game Center lié à la version {VERSION}", call("POST", "/v1/gameCenterAppVersions", {"data": {"type": "gameCenterAppVersions",
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": found[0]["id"]}}}}}))

print("\nGAME CENTER PRÊT" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
