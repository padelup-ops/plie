"""TACOT : attend qu'Apple ait traité le dernier build, puis dit s'il est installable dans TestFlight.

Lecture seule. Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID, MINUTES (attente maximale).
Le journal est public : des nombres et des états, jamais un nom ni une adresse.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt


def get(path):
    token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"},
                       os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    try:
        with urllib.request.urlopen(urllib.request.Request("https://api.appstoreconnect.apple.com" + path, headers={"Authorization": "Bearer " + token})) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        return {"error": e.code}


wanted = os.environ["BUNDLE_ID"].rsplit(".", 1)[0] + ".tacot"
app = next((a["id"] for a in get(f"/v1/apps?filter[bundleId]={wanted}&limit=5").get("data", []) if a["attributes"]["bundleId"] == wanted), None)
if not app:
    sys.exit("FICHE  introuvable")
least, end, last = int(os.environ.get("BUILD") or 0), time.time() + 60 * int(os.environ.get("MINUTES") or 40), None
while True:
    found = [b for b in get(f"/v1/builds?filter[app]={app}&sort=-uploadedDate&limit=5").get("data", []) if int(b["attributes"]["version"]) >= least]
    state = "pas encore visible"
    if found:
        b = found[0]
        beta = get(f"/v1/builds/{b['id']}/buildBetaDetail").get("data", {}).get("attributes", {})
        state = f"build {b['attributes']['version']} | traitement {b['attributes']['processingState']} | interne {beta.get('internalBuildState')}"
    if state != last:
        print(time.strftime("%H:%M"), state, flush=True)
        last = state
    if found and (b["attributes"]["processingState"] in ("FAILED", "INVALID") or beta.get("internalBuildState") in ("IN_BETA_TESTING", "READY_FOR_BETA_TESTING", "MISSING_EXPORT_COMPLIANCE", "PROCESSING_EXCEPTION")):
        break
    if time.time() > end:
        print("FIN    toujours en attente")
        break
    time.sleep(45)
for g in get(f"/v1/apps/{app}/betaGroups?limit=50").get("data", []):
    seen = get(f"/v1/betaGroups/{g['id']}/betaTesters?limit=200").get("data")
    print("GROUPE", "interne" if g["attributes"].get("isInternalGroup") else "externe", "| tous les builds :", g["attributes"].get("hasAccessToAllBuilds"), "| testeurs :", "illisible" if seen is None else len(seen))
