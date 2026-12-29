"""RÉSERVE : relit la fiche App Store Connect avant un envoi, puis attend que TestFlight ait traité le build.

Ne crée rien et ne modifie rien : ce script ne fait que lire (GET), et seulement ce qui concerne Réserve, car le
journal est public.

    fiche.py              la fiche et les abonnements ; échoue si la fiche n'est pas celle attendue
    fiche.py attendre 12  attend que le build 12 soit prêt dans TestFlight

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
BUNDLE_ID = "com.padelup.reserve"
APPLE_ID = "6853281349"
PLANS = {BUNDLE_ID + ".pro.monthly": "ONE_MONTH", BUNDLE_ID + ".pro.yearly": "ONE_YEAR"}


def read(path):
    """Une lecture. En cas de refus, la réponse porte « error » au lieu de « data »."""
    token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600,
                        "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                       headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    request = urllib.request.Request(API + path, method="GET", headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(request, timeout=30) as answer:
            return json.load(answer)
    except urllib.error.HTTPError as error:
        return {"error": error.code}
    except (urllib.error.URLError, TimeoutError) as error:
        return {"error": str(error)}


def rows(path):
    answer = read(path)
    if "error" in answer:
        print("       lecture impossible :", path.split("?")[0].split("/")[-1], answer["error"])
    return answer.get("data", [])


def check():
    found = [a for a in rows(f"/v1/apps?limit=5&filter[bundleId]={BUNDLE_ID}") if a["attributes"]["bundleId"] == BUNDLE_ID]
    if not found:
        sys.exit(f"RESTE  aucune fiche avec l'identifiant {BUNDLE_ID}")
    if found[0]["id"] != APPLE_ID:
        sys.exit(f"RESTE  la fiche {BUNDLE_ID} porte l'Apple ID {found[0]['id']}, pas {APPLE_ID}")
    print("ok     fiche", BUNDLE_ID, APPLE_ID, "|", found[0]["attributes"].get("name"), "|", found[0]["attributes"].get("primaryLocale"))

    seen = set()
    for group in rows(f"/v1/apps/{APPLE_ID}/subscriptionGroups?limit=20"):
        for plan in rows(f"/v1/subscriptionGroups/{group['id']}/subscriptions?limit=20"):
            a = plan["attributes"]
            product = a.get("productId")
            seen.add(product)
            good = PLANS.get(product) == a.get("subscriptionPeriod")
            print("ok    " if good else "RESTE ", "abonnement", product, "|", a.get("subscriptionPeriod"), "| état", a.get("state"),
                  "| groupe", group["attributes"].get("referenceName"))
            for offer in rows(f"/v1/subscriptions/{plan['id']}/introductoryOffers?limit=1"):
                o = offer["attributes"]
                print("         essai :", o.get("offerMode"), o.get("duration"), "x", o.get("numberOfPeriods"))
    for product in PLANS.keys() - seen:
        print("RESTE  abonnement à créer :", product)

    groups = rows(f"/v1/apps/{APPLE_ID}/betaGroups?limit=20")
    print("       groupes TestFlight :", ", ".join(
        f"{g['attributes'].get('name')} ({'interne' if g['attributes'].get('isInternalGroup') else 'externe'})" for g in groups) or "aucun")


def wait(number, minutes=30):
    limit = time.time() + minutes * 60
    state = None
    while time.time() < limit:
        found = rows(f"/v1/builds?filter[app]={APPLE_ID}&filter[version]={number}&limit=1")
        now = found[0]["attributes"].get("processingState") if found else "pas encore reçu"
        if now != state:
            print(time.strftime("%H:%M"), "build", number, ":", now, flush=True)
            state = now
        if state == "VALID":
            return
        if state in ("INVALID", "FAILED"):
            sys.exit("Apple a refusé ce build : le détail est dans App Store Connect, TestFlight.")
        time.sleep(30)
    sys.exit(f"Toujours en traitement après {minutes} minutes : regarder App Store Connect, TestFlight.")


if len(sys.argv) == 3 and sys.argv[1] == "attendre":
    wait(sys.argv[2])
else:
    check()
