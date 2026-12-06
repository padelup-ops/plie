"""REWIND MIRROR : le sous-titre de la fiche App Store, dans chaque langue déjà présente sur la fiche.

Le nom saisi à la création de la fiche n'est pas touché. Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
APP = "com.padelup.dejavu"
# 30 caractères au plus.
# Le nom de la fiche dit déjà « Time Wheel » : le sous-titre apporte le reste (miroir différé, replay immédiat).
SUBTITLES = {"fr": "Le miroir qui remonte le temps", "en": "Delayed mirror, instant replay"}
for text in SUBTITLES.values():
    assert len(text) <= 30, (text, len(text))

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


apps = call("GET", f"/v1/apps?filter[bundleId]={APP}").get("data", [])
if not apps:
    sys.exit("FICHE  introuvable pour " + APP)
app = apps[0]
print("fiche  ", app["attributes"]["name"], "· langue principale", app["attributes"].get("primaryLocale"))
infos = call("GET", f"/v1/apps/{app['id']}/appInfos").get("data", [])
# La fiche modifiable, pas celle qui serait déjà en vente.
info = next((i for i in infos if (i["attributes"].get("appStoreState") or i["attributes"].get("state"))
             not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")), None) or (infos[0] if infos else None)
if not info:
    sys.exit("ÉCHEC  aucune fiche modifiable")
failed = 0
for loc in call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations?limit=50").get("data", []):
    a = loc["attributes"]
    want = SUBTITLES["fr"] if a["locale"].startswith("fr") else SUBTITLES["en"]
    if a.get("subtitle") == want:
        print(f"ok     {a['locale']} | {a.get('name')} | {want} (déjà là)")
        continue
    r = call("PATCH", f"/v1/appInfoLocalizations/{loc['id']}",
             {"data": {"type": "appInfoLocalizations", "id": loc["id"], "attributes": {"subtitle": want}}})
    if "error" in r:
        failed += 1
        print(f"ÉCHEC  {a['locale']} : {r['error']} {r['detail']}")
    else:
        print(f"ok     {a['locale']} | {a.get('name')} | {want}")
sys.exit(1 if failed else 0)
