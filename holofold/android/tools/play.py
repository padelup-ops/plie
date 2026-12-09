"""Envoi de Fold Holo sur Google Play par l'API publique Google Play Developer (androidpublisher v3).

  python3 play.py check            vérifie que le compte de service voit l'app (ouvre puis supprime une modification)
  python3 play.py upload app.aab   envoie le paquet et prépare une version de production en brouillon

La clé du compte de service est lue dans la variable PLAY_SERVICE_ACCOUNT_JSON ; elle n'est jamais affichée.
Tant que l'app n'a jamais été publiée, Google n'accepte que des versions en brouillon (« draft ») : on la lance
ensuite depuis la Play Console, une fois les formulaires de la fiche remplis.
"""
import json
import os
import sys

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

PACKAGE = "com.padelup.foldholo"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"
UPLOAD = f"https://androidpublisher.googleapis.com/upload/androidpublisher/v3/applications/{PACKAGE}"


def session():
    info = json.loads(os.environ["PLAY_SERVICE_ACCOUNT_JSON"])
    print("Compte de service :", info.get("client_email"))
    creds = service_account.Credentials.from_service_account_info(
        info, scopes=["https://www.googleapis.com/auth/androidpublisher"])
    return AuthorizedSession(creds)


def call(response, what):
    if response.status_code >= 300:
        print(f"{what} refusé ({response.status_code}) :", response.text[:2000])
        sys.exit(1)
    return response.json() if response.content else {}


def check():
    s = session()
    edit = call(s.post(f"{API}/edits"), "Ouverture d'une modification")
    print("Accès à", PACKAGE, ": oui (modification", edit["id"] + ")")
    tracks = call(s.get(f"{API}/edits/{edit['id']}/tracks"), "Lecture des canaux")
    for t in tracks.get("tracks", []):
        print("Canal", t["track"], ":", [(r.get("status"), r.get("versionCodes")) for r in t.get("releases", [])])
    s.delete(f"{API}/edits/{edit['id']}")


def upload(path, notes):
    s = session()
    edit = call(s.post(f"{API}/edits"), "Ouverture d'une modification")["id"]
    with open(path, "rb") as f:
        bundle = call(s.post(f"{UPLOAD}/edits/{edit}/bundles", params={"uploadType": "media"}, data=f,
                             headers={"Content-Type": "application/octet-stream"}, timeout=600), "Envoi du paquet")
    code = bundle["versionCode"]
    print("Paquet reçu, numéro", code, "empreinte", bundle.get("sha256"))
    release = {"status": "draft", "versionCodes": [str(code)], "name": f"1.0 ({code})",
               "releaseNotes": [{"language": "fr-FR", "text": notes["fr"]}, {"language": "en-US", "text": notes["en"]}]}
    call(s.put(f"{API}/edits/{edit}/tracks/production", json={"track": "production", "releases": [release]}),
         "Préparation de la version de production")
    call(s.post(f"{API}/edits/{edit}:commit"), "Validation de la modification")
    print("Version de production", code, "en brouillon dans la Play Console.")


if __name__ == "__main__":
    if sys.argv[1] == "check":
        check()
    else:
        upload(sys.argv[2], {
            "fr": "Première version : des hologrammes dans le coin de ton pliable, posé à moitié plié.",
            "en": "First release: holograms in the corner of your half-folded foldable.",
        })
