"""SOMEWHO : fiche et envoi sur Google Play, avec le compte de service du secret PLAY_SERVICE_ACCOUNT_JSON.

  MODE   check (par défaut : vérifie l'accès et lit l'état, ne change rien)
         listing (remplit la fiche dans toutes les langues : textes, captures, icône, bannière)
         upload (remplit la fiche, puis envoie le fichier AAB sur la piste TRACK)
         promote (place sur la piste TRACK la dernière version déjà déposée sur la piste FROM_TRACK, sans la
                  renvoyer : c'est le fichier qui a été essayé qui part en production)

Les textes viennent de la fiche App Store (store/listing.json), sans ce qui n'existe pas sur Android
(notifications, Somewho Plus, conditions d'Apple) ; le titre et la description courte de store/play/listing.json ;
les captures de store/shots/android-<langue>-<1..6>.jpg ; l'icône et la bannière de store/play.
  TRACK  internal (test interne, par défaut) ou production
  AAB    chemin du fichier à envoyer (mode upload)
  FROM_TRACK      piste d'où vient la version à promouvoir (internal par défaut)
  RELEASE_STATUS  état demandé pour la version ; par défaut « completed » en mode promote, avec repli sur
                  « draft » si Google ne l'accepte pas encore, et « draft » en mode upload

Tant que l'app n'a jamais été publiée, Google n'accepte par l'API que des versions à l'état « brouillon » :
la mise en ligne se termine dans la console Play, une fois les déclarations remplies.

Le rapport est public (branche ci-somewho-android) : ni adresse du compte de service ni nom de personne n'y est écrit.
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

PACKAGE = "com.padelup.somewho"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PACKAGE}"
HERE = os.path.dirname(os.path.abspath(__file__))
STORE = os.path.join(HERE, "..", "store")
# Le numéro de version montré dans la console Play est celui de l'app (app.json).
APP_VERSION = json.load(open(os.path.join(HERE, "..", "app", "app.json"), encoding="utf8"))["expo"]["version"]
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

if MODE == "promote":
    source = os.environ.get("FROM_TRACK") or "internal"
    codes = sorted({int(c) for t in tracks if t.get("track") == source for rel in t.get("releases", []) for c in rel.get("versionCodes", [])})
    call("DELETE", f"{API}/edits/{eid}")
    if not codes or source == TRACK:
        print("ÉCHEC   aucune version à promouvoir depuis la piste", source, "vers", TRACK)
        print("\nBILAN   à revoir : promotion")
        sys.exit(1)
    code = codes[-1]
    # « completed » met la version en ligne (après l'examen de Google) ; une app jamais publiée n'accepte
    # que « draft », et la mise en ligne se termine alors dans la console.
    wanted = [os.environ["RELEASE_STATUS"]] if os.environ.get("RELEASE_STATUS") else ["completed", "draft"]
    for status in wanted:
        eid = call("POST", f"{API}/edits", {}).get("id")
        r = call("PUT", f"{API}/edits/{eid}/tracks/{TRACK}", {"track": TRACK, "releases": [{"name": f"{APP_VERSION} ({code})", "versionCodes": [str(code)], "status": status}]})
        sent = True
        if "error" not in r:
            r = call("POST", f"{API}/edits/{eid}:commit")
            if "error" in r and "changesNotSentForReview" in r["detail"]:
                # Google garde le changement mais veut que l'envoi à l'examen soit fait à la main dans la console.
                r = call("POST", f"{API}/edits/{eid}:commit?changesNotSentForReview=true")
                sent = False
        if "error" not in r:
            print("ok      version", code, "placée sur la piste", TRACK, "à l'état", status)
            if status == "draft":
                print("note    c'est un brouillon : la mise en ligne se termine dans la console Play (Production > la release > Examiner > Déployer)")
            elif not sent:
                print("note    Google demande d'envoyer la modification à l'examen à la main : console Play > Vue d'ensemble de la publication")
            print("\nBILAN   enregistré sur Google Play (piste " + TRACK + ", " + status + ")")
            sys.exit(0)
        print("refus  ", status, "->", r["error"], r["detail"])
        call("DELETE", f"{API}/edits/{eid}")
    print("\nBILAN   à revoir : promotion vers", TRACK)
    sys.exit(1)

if MODE not in ("upload", "listing"):
    call("DELETE", f"{API}/edits/{eid}")
    print("\nBILAN   accès vérifié, rien n'est changé")
    sys.exit(0)

# ---------------------------------------------------------------- fiche
problems = []
listing = json.load(open(os.path.join(STORE, "listing.json"), encoding="utf-8"))
play = json.load(open(os.path.join(STORE, "play", "listing.json"), encoding="utf-8"))
# Langue de l'app (nom des captures) pour chaque langue de la fiche.
SHOT_LANG = {"es-419": "es", "zh-CN": "zh"}


def description(text):
    """La description de l'App Store, sans le paragraphe des notifications (5e), sans celui de Somewho Plus
    (avant-dernier) et sans le lien vers les conditions d'Apple : rien de cela n'existe sur Android."""
    blocks = text.split("\n\n")
    if len(blocks) != 11:
        raise SystemExit("description inattendue : %d paragraphes au lieu de 11" % len(blocks))
    last = "\n".join(line for line in blocks[-1].split("\n") if "apple.com" not in line)
    return "\n\n".join(blocks[:4] + blocks[5:-2] + [last])[:4000]


def images(lang, kind, files):
    """Remplace les images d'un type par celles données."""
    call("DELETE", f"{API}/edits/{eid}/listings/{lang}/{kind}")
    for f in files:
        mime = "image/png" if f.endswith(".png") else "image/jpeg"
        r = call("POST", f"{UPLOAD}/edits/{eid}/listings/{lang}/{kind}?uploadType=media", raw=open(f, "rb").read(), content_type=mime)
        if "error" in r:
            problems.append(f"{kind} {lang}")
            print("ÉCHEC  ", kind, lang, os.path.basename(f), "->", r["error"], r["detail"])
            return
    print("ok     ", len(files), kind, lang)


def contact_email():
    """L'adresse de contact publique de l'app : celle de la page légale du serveur (ou CONTACT_EMAIL).
    Elle n'est jamais écrite dans le rapport."""
    if os.environ.get("CONTACT_EMAIL"):
        return os.environ["CONTACT_EMAIL"].strip()
    server = (os.environ.get("EXPO_PUBLIC_SERVER_URL") or "https://server-production-7c66f09c.up.railway.app").rstrip("/")
    try:
        with urllib.request.urlopen(server + "/legal?lang=en", timeout=30) as r:
            found = re.findall(r"mailto:([^\"'?<>\s]+@[^\"'?<>\s]+)", r.read().decode("utf-8", "replace"))
    except Exception:
        return ""
    return found[0] if len(set(found)) == 1 else ""


# Google refuse d'enregistrer une fiche sans adresse de contact.
details = {"defaultLanguage": play["defaultLanguage"]}
current = call("GET", f"{API}/edits/{eid}/details")
if not current.get("contactEmail"):
    email = contact_email()
    if email:
        details["contactEmail"] = email
        print("ok      adresse de contact : celle de la page légale")
    else:
        print("note    pas d'adresse de contact sur la fiche : à saisir dans la console Play (Paramètres de la fiche)")
r = call("PATCH", f"{API}/edits/{eid}/details", details)
if "error" in r:
    problems.append("coordonnées")
    print("ÉCHEC   coordonnées de la fiche ->", r["error"], r["detail"])
for locale, texts in listing["locales"].items():
    lang = LOCALES.get(locale)
    if not lang:
        continue
    # Titre : 30 caractères au plus ; description courte : 80 ; description : 4000.
    r = call("PUT", f"{API}/edits/{eid}/listings/{lang}", {
        "language": lang, "title": play["title"][:30], "shortDescription": play["shortDescription"][lang][:80], "fullDescription": description(texts["description"])})
    if "error" in r:
        problems.append(f"fiche {lang}")
        print("ÉCHEC   fiche", lang, "->", r["error"], r["detail"])
        continue
    print("ok      fiche", lang)
    code = SHOT_LANG.get(lang, lang.split("-")[0])
    shots = [os.path.join(STORE, "shots", f"android-{code}-{i}.jpg") for i in range(1, 7)]
    if all(os.path.exists(f) for f in shots):
        images(lang, "phoneScreenshots", shots)
    else:
        problems.append(f"captures {lang}")
        print("ÉCHEC   captures manquantes pour", lang)
    images(lang, "icon", [os.path.join(STORE, "play", "icon.png")])
    images(lang, "featureGraphic", [os.path.join(STORE, "play", "feature.png")])

# ---------------------------------------------------------------- fichier de l'app
if MODE == "listing":
    pass
elif not AAB or not os.path.exists(AAB):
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
        r = call("PUT", f"{API}/edits/{eid}/tracks/{TRACK}", {"track": TRACK, "releases": [{"name": f"{APP_VERSION} ({code})", "versionCodes": [str(code)], "status": status}]})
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
print("\nBILAN   enregistré sur Google Play", "(fiche)" if MODE == "listing" else "(fiche et piste " + TRACK + ")")
