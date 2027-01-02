"""ROSACE : renseigne dans la fiche App Store les adresses des pages de confidentialité et d'assistance.

N'écrit que là où le champ est vide : une adresse déjà saisie à la main est gardée telle quelle.
La confidentialité se règle dans les informations de l'app, l'assistance dans la version en préparation,
chacune par langue (français : pages /fr/, allemand : pages /de/, japonais : pages /ja/, autres langues : pages /en/).
Les pages sont celles de rosace/site, publiées sur Netlify (projet rosace-app). Rien n'est soumis.
Tant que la fiche n'existe pas, il n'y a rien à faire : l'outil le dit et s'arrête sans erreur.
(Repris de savegif/tools/links.py.)

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.rosace"
BASE = "https://rosace-app.netlify.app"
# Les états dans lesquels Apple laisse modifier la fiche.
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900,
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
        return {"error": e.code, "detail": e.read().decode()[:500]}


def pages(locale):
    """Les deux pages d'une langue : (confidentialité, assistance)."""
    lang = locale.lower()[:2] if locale.lower()[:2] in ("fr", "de", "ja") else "en"
    return "%s/%s/privacy.html" % (BASE, lang), "%s/%s/" % (BASE, lang)


def online(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "rosace-links"}), timeout=20) as r:
            return r.status == 200 and b"Rosace" in r.read()
    except (urllib.error.URLError, OSError):
        return False


failed = False


def fill(kind, ident, locale, field, current, url):
    """Écrit l'adresse si le champ est vide et si la page répond."""
    global failed
    label = "%s %s" % ("confidentialité" if field == "privacyPolicyUrl" else "assistance", locale)
    # En ajoutant une langue, Apple y recopie l'adresse de la langue principale : une page de notre site, mais dans
    # une autre langue. Celle-là est corrigée ; toute autre adresse a été saisie à la main, on la garde.
    if (current or "").strip() and (current == url or not current.startswith(BASE + "/")):
        print("ok     %s déjà renseignée, gardée : %s" % (label, current))
        return
    if not online(url):
        failed = True
        print("ÉCHEC  %s : la page ne répond pas, rien n'est écrit : %s" % (label, url))
        return
    r = call("PATCH", "/v1/%s/%s" % (kind, ident), {"data": {"type": kind, "id": ident, "attributes": {field: url}}})
    if "error" in r:
        failed = True
        print("ÉCHEC  %s : %s %s" % (label, r.get("error"), r.get("detail")))
    else:
        print("ok     %s écrite : %s" % (label, url))


apps = call("GET", "/v1/apps?filter[bundleId]=" + BUNDLE).get("data", [])
if not apps:
    print("FICHE  à créer à la main pour", BUNDLE, ": voir rosace/store/fiche.md, section 2. Rien n'est fait.")
    sys.exit(0)
app = apps[0]["id"]

infos = [i for i in call("GET", "/v1/apps/%s/appInfos?limit=10" % app).get("data", [])
         if (i["attributes"].get("state") or i["attributes"].get("appStoreState")) in EDITABLE]
if not infos:
    print("       informations de l'app : aucune n'est modifiable en ce moment")
for info in infos:
    for loc in call("GET", "/v1/appInfos/%s/appInfoLocalizations?limit=50" % info["id"]).get("data", []):
        a = loc["attributes"]
        fill("appInfoLocalizations", loc["id"], a.get("locale"), "privacyPolicyUrl", a.get("privacyPolicyUrl"), pages(a.get("locale"))[0])

versions = [v for v in call("GET", "/v1/apps/%s/appStoreVersions?filter[platform]=IOS&limit=10" % app).get("data", [])
            if v["attributes"].get("appStoreState") in EDITABLE]
if not versions:
    print("       version : aucune n'est modifiable en ce moment")
for v in versions:
    print("VERSION", v["attributes"].get("versionString"), v["attributes"].get("appStoreState"))
    for loc in call("GET", "/v1/appStoreVersions/%s/appStoreVersionLocalizations?limit=50" % v["id"]).get("data", []):
        a = loc["attributes"]
        fill("appStoreVersionLocalizations", loc["id"], a.get("locale"), "supportUrl", a.get("supportUrl"), pages(a.get("locale"))[1])

sys.exit(1 if failed else 0)
