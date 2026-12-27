"""Sonde : quelles tailles d'aperçu vidéo Apple accepte pour l'iPhone Duo (l'API refuse sans dire la taille attendue).

Dépose, dans le jeu IPHONE_DUO de la fiche en-US de la version en préparation, l'aperçu du dépôt remis à chaque
taille candidate (trois à la fois : un jeu n'en tient pas plus), note ce qu'Apple en dit, puis les retire tous.
Ne touche à rien d'autre. FFMPEG : le binaire à utiliser.
"""
import hashlib
import json
import os
import subprocess as sp
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE, VERSION = "com.padelup.retrofold", os.environ.get("RELEASE_VERSION", "1.0.18")
SRC = os.path.join(os.path.dirname(__file__), "..", "..", "store", "apercu-duo.mp4")
FF = os.environ.get("FFMPEG", "ffmpeg")
SIZES = [s.split("x") for s in os.environ.get("SIZES", "").split()] or [
    ("1350", "1920"), ("1920", "1352"), ("1352", "1920"),
    ("1920", "1080"), ("1080", "1920"), ("2852", "2006"),
    ("2006", "2852"), ("1920", "1348"), ("1348", "1920"),
    ("1920", "1344"), ("1344", "1920"), ("1600", "1200"),
    ("1200", "1600"), ("886", "1920"), ("1920", "886"),
    ("2048", "1440"), ("1440", "2048"), ("1706", "1200"),
    ("1200", "1706"), ("1426", "1004"), ("1004", "1426"),
]
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1150, "aud": "appstoreconnect-v1"},
                   os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body is not None else None, method=method,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:600]}


app = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}&limit=1")["data"][0]
ver = call("GET", f"/v1/apps/{app['id']}/appStoreVersions?filter[platform]=IOS&filter[versionString]={VERSION}&limit=1")["data"][0]
print("version", VERSION, ver["attributes"].get("appStoreState"))
loc = next(l for l in call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations?limit=50")["data"]
           if l["attributes"]["locale"] == "en-US")
sets = call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appPreviewSets?limit=50").get("data", [])
duo = next((x for x in sets if x["attributes"].get("previewType") == "IPHONE_DUO"), None)
if not duo:
    print("pas de jeu IPHONE_DUO en-US")
    raise SystemExit(1)


def clear():
    for old in call("GET", f"/v1/appPreviewSets/{duo['id']}/appPreviews?limit=50").get("data", []):
        call("DELETE", f"/v1/appPreviews/{old['id']}")


clear()
for at in range(0, len(SIZES), 3):
    batch = []
    for w, h in SIZES[at:at + 3]:
        f = f"/tmp/duo-{w}x{h}.mp4"
        sp.run([FF, "-v", "error", "-y", "-i", SRC, "-vf", f"scale={w}:{h},setsar=1", "-c:v", "libx264", "-profile:v", "high", "-preset", "veryfast",
                "-crf", "30", "-pix_fmt", "yuv420p", "-c:a", "copy", f], check=True)
        data = open(f, "rb").read()
        made = call("POST", "/v1/appPreviews", {"data": {"type": "appPreviews", "attributes": {
            "fileName": os.path.basename(f), "fileSize": len(data), "mimeType": "video/mp4"},
            "relationships": {"appPreviewSet": {"data": {"type": "appPreviewSets", "id": duo["id"]}}}}})
        if "error" in made:
            print(f"TAILLE {w}x{h} : dépôt refusé", made["detail"][:300])
            continue
        pid = made["data"]["id"]
        for op in made["data"]["attributes"].get("uploadOperations", []):
            req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                         headers={h_["name"]: h_["value"] for h_ in op.get("requestHeaders", [])})
            urllib.request.urlopen(req).read()
        call("PATCH", f"/v1/appPreviews/{pid}", {"data": {"type": "appPreviews", "id": pid, "attributes": {
            "uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
        batch.append((pid, f"{w}x{h}"))
    seen = {}
    for attempt in range(30):                      # jusqu'à 2 min 30 : refusé, ou reçu et en traitement
        for pid, label in batch:
            a = call("GET", f"/v1/appPreviews/{pid}").get("data", {}).get("attributes", {})
            seen[label] = ((a.get("assetDeliveryState") or {}).get("state"), (a.get("videoDeliveryState") or {}).get("state"),
                           (a.get("videoDeliveryState") or a.get("assetDeliveryState") or {}).get("errors"))
        if all(s[0] in ("COMPLETE", "FAILED") for s in seen.values()) and len(seen) == len(batch):
            break
        time.sleep(5)
    for label, s in seen.items():
        print(f"TAILLE {label} : fichier {s[0]}, vidéo {s[1]}, erreurs {s[2]}")
    clear()
print("FIN, jeu vidé")
