"""RÉSERVE : dépose les affiches de store/fr dans la fiche App Store, dans l'ordre de leur nom.

Ne touche à rien d'autre : ni textes, ni prix, ni version envoyée, ni validation. Se relance sans risque : des
affiches déjà à jour sont laissées. Des captures déposées à la main, sous un autre nom, arrêtent tout.
"""
import glob
import hashlib
import os
import re
import sys
import time
import urllib.error
import urllib.request

from asc import APPLE_ID, call

FILES = sorted(glob.glob(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "store", "fr", "*.png")))
SIZE = "APP_IPHONE_67"      # 1290 × 2796 : Apple range là les grands iPhone et s'en sert pour les autres tailles
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
OURS = re.compile(r"\d\d-[a-z-]+\.png")


def ask(what, method, path, body=None):
    answer = call(method, path, body)
    if "error" in answer:
        sys.exit(f"ÉCHEC  {what} : {answer['error']} {answer['detail'][:300]}")
    return answer.get("data")


def checksum(path):
    with open(path, "rb") as file:
        return hashlib.md5(file.read()).hexdigest()


def shots(set_id):
    return ask("lecture des captures", "GET", f"/v1/appScreenshotSets/{set_id}/appScreenshots?limit=20")


def send(path, set_id):
    name = os.path.basename(path)
    with open(path, "rb") as file:
        data = file.read()
    shot = ask(name, "POST", "/v1/appScreenshots", {"data": {
        "type": "appScreenshots", "attributes": {"fileName": name, "fileSize": len(data)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})
    try:
        for part in shot["attributes"]["uploadOperations"]:
            chunk = data[part["offset"]:part["offset"] + part["length"]]
            headers = {h["name"]: h["value"] for h in part["requestHeaders"]}
            urllib.request.urlopen(urllib.request.Request(part["url"], data=chunk, method=part["method"], headers=headers), timeout=60).read()
    except (urllib.error.URLError, TimeoutError) as error:
        call("DELETE", f"/v1/appScreenshots/{shot['id']}")
        sys.exit(f"ÉCHEC  transfert de {name} : {getattr(error, 'code', 'réseau')}")
    ask(name, "PATCH", f"/v1/appScreenshots/{shot['id']}", {"data": {
        "type": "appScreenshots", "id": shot["id"], "attributes": {"uploaded": True, "sourceFileChecksum": checksum(path)}}})
    print("ok     déposée :", name)


assert 1 <= len(FILES) <= 10 and all(OURS.fullmatch(os.path.basename(f)) for f in FILES), FILES
versions = ask("lecture des versions", "GET", f"/v1/apps/{APPLE_ID}/appStoreVersions?filter[platform]=IOS&limit=5")
version = next((v for v in versions if v["attributes"].get("appStoreState") in EDITABLE), None)
if not version:
    sys.exit("RESTE  aucune version modifiable : rien n'a été touché")
texts = ask("lecture des langues", "GET", f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations?limit=50")
french = next((t for t in texts if t["attributes"]["locale"] == "fr-FR"), None)
if not french:
    sys.exit("RESTE  la fiche n'a pas de français")
sets = ask("lecture des formats", "GET", f"/v1/appStoreVersionLocalizations/{french['id']}/appScreenshotSets?limit=50")
shot_set = next((s for s in sets if s["attributes"].get("screenshotDisplayType") == SIZE), None) or ask(
    "format iPhone", "POST", "/v1/appScreenshotSets", {"data": {
        "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": SIZE},
        "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": french["id"]}}}}})

there = shots(shot_set["id"])
if [s["attributes"].get("sourceFileChecksum") for s in there] != [checksum(f) for f in FILES]:
    if any(not OURS.fullmatch(s["attributes"].get("fileName") or "") for s in there):
        sys.exit("RESTE  des captures déposées à la main sont déjà là : rien n'a été touché")
    for old in there:
        ask("ancienne affiche", "DELETE", f"/v1/appScreenshots/{old['id']}")
    for path in FILES:
        send(path, shot_set["id"])

# Apple relit chaque image après le dépôt.
for _ in range(20):
    there = shots(shot_set["id"])
    states = [(s["attributes"].get("assetDeliveryState") or {}).get("state") for s in there]
    if all(state in ("COMPLETE", "FAILED") for state in states):
        break
    time.sleep(8)
for shot, state in zip(there, states):
    print("      ", shot["attributes"].get("fileName"), ":", state)
if len(there) != len(FILES) or set(states) != {"COMPLETE"}:
    sys.exit("ÉCHEC  toutes les affiches ne sont pas acceptées")
print("ok    ", len(there), "affiches en place sur la version", version["attributes"].get("versionString"))
