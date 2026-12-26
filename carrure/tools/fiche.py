"""CARRURE : regarde où en est App Store Connect (identifiant de l'app, fiche, achat intégré).

Ne crée rien et ne modifie rien : ce script ne fait que lire. La fiche de l'app se crée à la main
sur App Store Connect (l'API d'Apple ne le permet pas), l'achat intégré aussi.
Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
Écrit le rapport sur la sortie standard. « FICHE  ok » veut dire que la fiche existe : le build peut être envoyé.
"""
import json
import os
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
HERE = os.path.dirname(os.path.abspath(__file__))
# L'identifiant de l'app est celui du projet Xcode ; celui de l'achat est écrit dans public/js/core/offer.js.
with open(os.path.join(HERE, "..", "capacitor.config.json"), encoding="utf-8") as f:
    APP_ID = json.load(f)["appId"]
PRODUCT_ID = APP_ID + ".pass"

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def read(path):
    """Une lecture (GET). En cas de refus, la réponse porte « error » au lieu de « data »."""
    req = urllib.request.Request(API + path, method="GET", headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code}
    except urllib.error.URLError as e:
        return {"error": str(e.reason)}


print("BUNDLE_APP", APP_ID)

# L'identifiant : sans lui, la fiche ne peut pas être créée (c'est lui qu'on choisit dans « Nouvelle app »).
r = read("/v1/bundleIds?limit=50&filter[identifier]=" + APP_ID)
if "error" in r:
    print("       identifiant : lecture impossible", r["error"])
elif any(b["attributes"]["identifier"] == APP_ID for b in r.get("data", [])):
    print("ok     identifiant enregistré :", APP_ID)
else:
    print("RESTE  identifiant à enregistrer :", APP_ID, "(developer.apple.com, Identifiers ; la signature automatique peut aussi le faire)")

# Seule la fiche de Carrure est lue : les autres apps du compte n'ont rien à faire dans un journal public.
r = read("/v1/apps?limit=5&filter[bundleId]=" + APP_ID)
mine = [a for a in r.get("data", []) if a["attributes"]["bundleId"] == APP_ID]
if "error" in r:
    print("       fiche : lecture impossible", r["error"])
elif not mine:
    print("FICHE  à créer sur App Store Connect")
else:
    cid = mine[0]["id"]
    print("FICHE  ok", cid)
    # L'achat unique : tant qu'il n'existe pas, l'écran du Pass dit que l'App Store ne répond pas.
    r = read("/v1/apps/%s/inAppPurchasesV2?limit=50&filter[productId]=%s" % (cid, PRODUCT_ID))
    found = [p for p in r.get("data", []) if p["attributes"].get("productId") == PRODUCT_ID]
    if "error" in r:
        print("       achat : lecture impossible", r["error"])
    elif found:
        at = found[0]["attributes"]
        print("ok     achat déjà là :", PRODUCT_ID, "|", at.get("inAppPurchaseType"), "| état", at.get("state"))
    else:
        print("RESTE  achat à créer :", PRODUCT_ID, "(non consommable)")
