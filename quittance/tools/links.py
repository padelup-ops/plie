"""QUITTANCE : renseigne l'adresse de la politique de confidentialité dans la fiche App Store.

N'écrit que là où le champ est vide : une adresse déjà saisie à la main est gardée telle quelle. Ne touche à rien d'autre
et ne soumet rien. La page est celle de quittance/site, publiée sur Netlify (projet quittance-app).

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
BUNDLE = "com.padelup.quittance"
PAGE = "https://quittance-app.netlify.app/fr/privacy.html"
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


def online(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "quittance-links"}), timeout=20) as r:
            return r.status == 200 and b"Quittance" in r.read()
    except (urllib.error.URLError, OSError):
        return False


apps = call("GET", "/v1/apps?filter[bundleId]=" + BUNDLE)
if "error" in apps:
    sys.exit("ÉCHEC  lecture impossible : %s %s" % (apps["error"], apps["detail"]))
if not apps["data"]:
    sys.exit("FICHE  absente sur App Store Connect pour " + BUNDLE)
app = apps["data"][0]["id"]
print("FICHE ", apps["data"][0]["attributes"].get("name"))

failed = False
infos = call("GET", "/v1/apps/%s/appInfos?limit=10" % app).get("data", [])
for info in infos:
    state = info["attributes"].get("state") or info["attributes"].get("appStoreState")
    for loc in call("GET", "/v1/appInfos/%s/appInfoLocalizations?limit=50" % info["id"]).get("data", []):
        locale, current = loc["attributes"].get("locale"), (loc["attributes"].get("privacyPolicyUrl") or "").strip()
        if current:
            print("ok     confidentialité %s déjà renseignée, gardée : %s" % (locale, current))
        elif state not in EDITABLE:
            print("       confidentialité %s vide, mais la fiche n'est pas modifiable (%s)" % (locale, state))
        elif not online(PAGE):
            failed = True
            print("ÉCHEC  la page ne répond pas, rien n'est écrit : " + PAGE)
        else:
            r = call("PATCH", "/v1/appInfoLocalizations/" + loc["id"],
                     {"data": {"type": "appInfoLocalizations", "id": loc["id"], "attributes": {"privacyPolicyUrl": PAGE}}})
            failed = failed or "error" in r
            print("ÉCHEC  confidentialité %s : %s" % (locale, r["detail"]) if "error" in r else "ok     confidentialité %s écrite : %s" % (locale, PAGE))
sys.exit(1 if failed or not infos else 0)
