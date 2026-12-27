"""SUBFLIP : accès et envoi sur Google Play, avec le compte de service du secret PLAY_SERVICE_ACCOUNT_JSON.

  MODE   check (par défaut : vérifie l'accès et lit l'état, ne change rien)
         upload (envoie le fichier AAB sur la piste TRACK)
  TRACK  internal (test interne, par défaut) ou production
  AAB    chemin du fichier à envoyer (mode upload)
  RELEASE_STATUS  état demandé pour la version (« draft » par défaut)

Tant que l'app n'a jamais été publiée, Google n'accepte par l'API que des versions à l'état « brouillon » :
la mise en ligne se termine dans la console Play, une fois les déclarations remplies. Et le tout premier
fichier d'une app se dépose à la main dans la console : avant cela, l'API répond que l'app n'existe pas.

Le rapport est public (branche ci-subflip-android) : ni adresse du compte de service ni nom de personne n'y est écrit.
"""
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

PACKAGE = "com.padelup.subflip"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PACKAGE}"
HERE = os.path.dirname(os.path.abspath(__file__))
# Le numéro de version montré dans la console Play est celui de l'app (pubspec.yaml).
APP_VERSION = re.search(r"^version:\s*([0-9.]+)", open(os.path.join(HERE, "..", "pubspec.yaml"), encoding="utf8").read(), re.M).group(1)
MODE = os.environ.get("MODE") or "check"
TRACK = os.environ.get("TRACK") or "internal"
AAB = os.environ.get("AAB", "")


def token():
    try:
        account = json.loads(os.environ.get("PLAY_SERVICE_ACCOUNT_JSON") or "")
    except ValueError:
        print("ÉCHEC   le secret PLAY_SERVICE_ACCOUNT_JSON n'est pas le fichier JSON d'un compte de service")
        sys.exit(1)
    if account.get("type") != "service_account" or not account.get("private_key"):
        print("ÉCHEC   le secret PLAY_SERVICE_ACCOUNT_JSON n'est pas la clé d'un compte de service (type :", account.get("type"), ")")
        sys.exit(1)
    now = int(time.time())
    assertion = jwt.encode({"iss": account["client_email"], "scope": "https://www.googleapis.com/auth/androidpublisher",
                            "aud": "https://oauth2.googleapis.com/token", "iat": now, "exp": now + 3000}, account["private_key"], algorithm="RS256")
    body = urllib.parse.urlencode({"grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer", "assertion": assertion}).encode()
    try:
        with urllib.request.urlopen(urllib.request.Request("https://oauth2.googleapis.com/token", data=body), timeout=60) as r:
            return json.loads(r.read())["access_token"]
    except urllib.error.HTTPError as e:
        print("ÉCHEC   Google refuse la clé du compte de service ->", e.code, e.read().decode()[:200])
        sys.exit(1)


TOKEN = token()
print("ok      clé du compte de service acceptée par Google")


def call(method, url, body=None, raw=None, content_type="application/json"):
    data = raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
    req = urllib.request.Request(url, method=method, data=data, headers={"Authorization": "Bearer " + TOKEN, "Content-Type": content_type})
    try:
        with urllib.request.urlopen(req, timeout=600) as r:
            out = r.read()
            return json.loads(out) if out else {}
    except urllib.error.HTTPError as e:
        try:
            err = json.loads(e.read().decode()).get("error", {})
            detail = str(err.get("message", ""))[:400]
        except Exception:
            detail = ""
        return {"error": e.code, "detail": detail}
    except Exception as e:  # réseau
        return {"error": "réseau", "detail": str(e)[:200]}


print("MODE", MODE, "| piste", TRACK)
edit = call("POST", f"{API}/edits", {})
if "error" in edit:
    print("ÉCHEC   pas d'accès à", PACKAGE, "->", edit["error"], edit["detail"])
    if edit["error"] == 404:
        print("        l'app n'existe pas encore dans la console Play sous cet identifiant, ou aucun fichier n'y a jamais été déposé :")
        print("        Google demande que le tout premier fichier (AAB) soit déposé à la main dans la console.")
    if edit["error"] in (401, 403):
        print("        le compte de service n'est pas invité dans la console Play (Utilisateurs et autorisations), ou sans droit sur cette app.")
    print("\nBILAN   à revoir : accès Google Play")
    sys.exit(1)
eid = edit["id"]
print("ok      accès à l'app", PACKAGE)

tracks = call("GET", f"{API}/edits/{eid}/tracks").get("tracks", [])
for t in tracks:
    for rel in t.get("releases", []):
        print("PISTE  ", t.get("track"), "|", rel.get("status"), "| versions", ",".join(rel.get("versionCodes", [])) or "-", "|", rel.get("name", ""))
if not tracks:
    print("PISTE   aucune version déposée pour l'instant")
listings = call("GET", f"{API}/edits/{eid}/listings").get("listings", [])
print("FICHE  ", len(listings), "langue(s) :", ", ".join(sorted(x.get("language", "") for x in listings)) or "-")

if MODE != "upload":
    call("DELETE", f"{API}/edits/{eid}")
    print("\nBILAN   accès vérifié, rien n'est changé")
    sys.exit(0)

if not AAB or not os.path.exists(AAB):
    call("DELETE", f"{API}/edits/{eid}")
    print("ÉCHEC   fichier AAB introuvable :", AAB or "(AAB non donné : il faut la clé d'envoi pour le signer)")
    print("\nBILAN   à revoir : fichier AAB (rien n'a été enregistré)")
    sys.exit(1)

r = call("POST", f"{UPLOAD}/edits/{eid}/bundles?uploadType=media", raw=open(AAB, "rb").read(), content_type="application/octet-stream")
if "error" in r:
    call("DELETE", f"{API}/edits/{eid}")
    print("ÉCHEC   envoi du fichier ->", r["error"], r["detail"])
    print("\nBILAN   à revoir : envoi du fichier (rien n'a été enregistré)")
    sys.exit(1)
code = r["versionCode"]
print("ok      fichier envoyé, version", code)
# Une app jamais publiée n'accepte que des brouillons ; la mise en ligne se termine dans la console.
status = os.environ.get("RELEASE_STATUS") or "draft"
r = call("PUT", f"{API}/edits/{eid}/tracks/{TRACK}", {"track": TRACK, "releases": [{"name": f"{APP_VERSION} ({code})", "versionCodes": [str(code)], "status": status}]})
if "error" in r:
    call("DELETE", f"{API}/edits/{eid}")
    print("ÉCHEC   piste", TRACK, "->", r["error"], r["detail"])
    print("\nBILAN   à revoir : piste (rien n'a été enregistré)")
    sys.exit(1)
print("ok      version", code, "placée sur la piste", TRACK, "à l'état", status)
r = call("POST", f"{API}/edits/{eid}:commit")
if "error" in r:
    print("ÉCHEC   enregistrement refusé par Google ->", r["error"], r["detail"])
    print("\nBILAN   à revoir : enregistrement")
    sys.exit(1)
print("\nBILAN   enregistré sur Google Play (piste " + TRACK + ", " + status + ")")
