"""RÉSERVE : remplace la note pour la vérification d'Apple par store/reponse-apple.txt, puis la relit.

Ne change que la note : ni les coordonnées, ni la version, ni la demande en cours. S'arrête si la note actuelle n'est pas
celle attendue. Le journal est public : ni la note ni les coordonnées n'y sont écrites.
"""
import os
import sys

from asc import APPLE_ID, call

HERE = os.path.dirname(os.path.abspath(__file__))
OLD = "Aucun compte n'est nécessaire. L'écran d'abonnement s'ouvre après le premier encaissement, ou depuis Réglages."
CONTACT = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail", "demoAccountRequired")
with open(os.path.join(HERE, "..", "store", "reponse-apple.txt"), encoding="utf-8") as file:
    NEW = file.read().strip()


def ask(what, method, path, body=None):
    answer = call(method, path, body)
    if "error" in answer:
        sys.exit(f"ÉCHEC  {what} : {answer['error']} {answer['detail'][:600]}")
    return answer.get("data")


def plain(text):
    return " ".join((text or "").replace("\u2019", "'").replace("\u00a0", " ").split())


if len(NEW) > 4000:
    sys.exit(f"ÉCHEC  note trop longue : {len(NEW)} caractères")
version = next(v for v in ask("versions", "GET", f"/v1/apps/{APPLE_ID}/appStoreVersions?filter[platform]=IOS&limit=5")
               if v["attributes"]["versionString"] == "1.0")
print("VERSIONS 1.0", version["attributes"]["appStoreState"])
path = f"/v1/appStoreVersions/{version['id']}/appStoreReviewDetail"
before = ask("note actuelle", "GET", path)
current = plain(before["attributes"].get("notes"))
if current == plain(NEW):
    print("ok     la note est déjà la bonne")
    sys.exit(0)
if current != plain(OLD):
    sys.exit(f"PAS CHANGÉ : la note actuelle ({len(current)} caractères) n'est pas celle attendue")
ask("nouvelle note", "PATCH", f"/v1/appStoreReviewDetails/{before['id']}",
    {"data": {"type": "appStoreReviewDetails", "id": before["id"], "attributes": {"notes": NEW}}})

after = ask("relecture", "GET", path)["attributes"]
if plain(after.get("notes")) != plain(NEW):
    sys.exit("ÉCHEC  la note relue n'est pas celle envoyée")
if any(after.get(key) != before["attributes"].get(key) for key in CONTACT):
    sys.exit("ÉCHEC  les coordonnées ont changé")
print("ok     note remplacée et relue,", len(after["notes"]), "caractères, coordonnées inchangées")
state = ask("version", "GET", f"/v1/appStoreVersions/{version['id']}")["attributes"]["appStoreState"]
print("ok     version 1.0 :", state)
