"""SOMEWHO : fiche et envoi sur Google Play, avec le compte de service du secret PLAY_SERVICE_ACCOUNT_JSON.

  MODE   check (par défaut : vérifie l'accès et lit l'état, ne change rien)
         upload (envoie le fichier AAB sur la piste TRACK et remplit la fiche dans toutes les langues)
  TRACK  internal (test interne, par défaut) ou production
  AAB    chemin du fichier à envoyer (mode upload)

Tant que l'app n'a jamais été publiée, Google n'accepte par l'API que des versions à l'état « brouillon » :
la mise en ligne se termine dans la console Play, une fois les déclarations remplies.

Le rapport est public (branche ci-somewho-android) : ni adresse du compte de service ni nom de personne n'y est écrit.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt

PACKAGE = "com.padelup.somewho"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PACKAGE}"
HERE = os.path.dirname(os.path.abspath(__file__))
STORE = os.path.join(HERE, "..", "store")
MODE = os.environ.get("MODE") or "check"
TRACK = os.environ.get("TRACK") or "internal"
AAB = os.environ.get("AAB", "")
# Langue de la fiche App Store -> langue de la fiche Google Play.
LOCALES = {
    "en-US": "en-US", "fr-FR": "fr-FR", "es-ES": "es-ES", "es-MX": "es-419", "pt-BR": "pt-BR", "de-DE": "de-DE", "it": "it-IT",
    "ru": "ru-RU", "ar-SA": "ar", "hi": "hi-IN", "zh-Hans": "zh-CN", "ja": "ja-JP", "ko": "ko-KR", "id": "id", "tr": "tr-TR",
}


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

# ---------------------------------------------------------------- fiche
problems = []
listing = json.load(open(os.path.join(STORE, "listing.json"), encoding="utf-8"))
for locale, texts in listing["locales"].items():
    lang = LOCALES.get(locale)
    if not lang:
        continue
    # Titre : 30 caractères au plus ; description courte : 80 ; description : 4000.
    title = (texts.get("name") or listing.get("name") or "Somewho")[:30]
    short = (texts.get("playShort") or texts.get("subtitle") or "")[:80]
    r = call("PUT", f"{API}/edits/{eid}/listings/{lang}", {"language": lang, "title": title, "shortDescription": short, "fullDescription": texts["description"][:4000]})
    if "error" in r:
        problems.append(f"fiche {lang}")
        print("ÉCHEC   fiche", lang, "->", r["error"], r["detail"])
    else:
        print("ok      fiche", lang)

# ---------------------------------------------------------------- fichier de l'app
if not AAB or not os.path.exists(AAB):
    print("ÉCHEC   fichier AAB introuvable :", AAB or "(AAB non donné)")
    problems.append("fichier AAB")
else:
    r = call("POST", f"{UPLOAD}/edits/{eid}/bundles?uploadType=media", raw=open(AAB, "rb").read(), content_type="application/octet-stream")
    if "error" in r:
        problems.append("envoi du fichier")
        print("ÉCHEC   envoi du fichier ->", r["error"], r["detail"])
    else:
        code = r["versionCode"]
        print("ok      fichier envoyé, version", code)
        # Une app jamais publiée n'accepte que des brouillons ; la mise en ligne se termine dans la console.
        status = os.environ.get("RELEASE_STATUS") or "draft"
        r = call("PUT", f"{API}/edits/{eid}/tracks/{TRACK}", {"track": TRACK, "releases": [{"name": f"1.0.0 ({code})", "versionCodes": [str(code)], "status": status}]})
        if "error" in r:
            problems.append("piste")
            print("ÉCHEC   piste", TRACK, "->", r["error"], r["detail"])
        else:
            print("ok      version", code, "placée sur la piste", TRACK, "à l'état", status)

if problems:
    call("DELETE", f"{API}/edits/{eid}")
    print("\nBILAN   à revoir :", ", ".join(problems), "(rien n'a été enregistré)")
    sys.exit(1)
r = call("POST", f"{API}/edits/{eid}:commit")
if "error" in r:
    print("ÉCHEC   enregistrement refusé par Google ->", r["error"], r["detail"])
    print("\nBILAN   à revoir : enregistrement")
    sys.exit(1)
print("\nBILAN   enregistré sur Google Play (piste", TRACK + ")")
