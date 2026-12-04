"""Sonde : les attributs que l'API donne pour une app (fiche, infos, classification), pour trouver où se règle une
déclaration qu'Apple réclame à la soumission. Lecture seule. Variable : BUNDLE."""
import json
import os
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(path):
    req = urllib.request.Request(API + path, headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:600]}


def show(label, res):
    d = res.get("data")
    if isinstance(d, list):
        d = d[0] if d else None
    if not d:
        print(f"== {label}: {json.dumps(res)[:500]}")
        return None
    print(f"== {label} ({d.get('type')} {d.get('id')})")
    for k, v in sorted((d.get("attributes") or {}).items()):
        print(f"   {k} = {json.dumps(v, ensure_ascii=False)[:160]}")
    print("   relations :", ", ".join(sorted((d.get("relationships") or {}).keys())))
    return d


app = show("app", call(f"/v1/apps?filter[bundleId]={os.environ['BUNDLE']}"))
if app:
    info = show("appInfo", call(f"/v1/apps/{app['id']}/appInfos"))
    if info:
        show("ageRatingDeclaration", call(f"/v1/appInfos/{info['id']}/ageRatingDeclaration"))
    v = show("appStoreVersion", call(f"/v1/apps/{app['id']}/appStoreVersions?limit=1"))
    for rel in ("accessibilityDeclarations", "appTags", "regulatedMedicalDeviceDeclaration", "medicalDeviceDeclaration"):
        print(f"== essai /v1/apps/{{id}}/{rel} :", json.dumps(call(f"/v1/apps/{app['id']}/{rel}"))[:400])
    if info:
        for rel in ("regulatedMedicalDeviceDeclaration", "medicalDeviceDeclaration"):
            print(f"== essai /v1/appInfos/{{id}}/{rel} :", json.dumps(call(f"/v1/appInfos/{info['id']}/{rel}"))[:400])
