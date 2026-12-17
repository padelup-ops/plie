"""Envoi de Fold Holo sur Google Play par l'API publique Google Play Developer (androidpublisher v3).

  python3 play.py check            vérifie que le compte de service voit l'app (ouvre puis supprime une modification)
  python3 play.py upload app.aab   envoie le paquet en version de production (PLAY_STATUS : completed par défaut, draft possible)
  python3 play.py listing dossier  envoie la fiche : <langue>/texte.json, icon.png, featureGraphic.png, phoneScreenshots/*.png

La clé du compte de service est lue dans la variable PLAY_SERVICE_ACCOUNT_JSON ; elle n'est jamais affichée.
Avant la première publication, Google n'acceptait que des brouillons (« draft »). L'app est en ligne depuis le
16 décembre 2026 : une version « completed » part à l'examen de Google puis est déployée (ou attend le bouton
« Publier » si la publication gérée est activée dans la Play Console).
"""
import json
import os
import sys

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

PACKAGE = "com.padelup.foldholo"
API = f"https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}"
VERSION_NAME = "1.1"   # comme versionName dans app/build.gradle.kts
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
    for l in call(s.get(f"{API}/edits/{edit['id']}/listings"), "Lecture de la fiche").get("listings", []):
        print("Fiche", l["language"], ":", json.dumps({k: l.get(k) for k in ("title", "shortDescription", "fullDescription")},
                                                      ensure_ascii=False))
        for kind in ("icon", "featureGraphic", "phoneScreenshots", "sevenInchScreenshots", "tenInchScreenshots"):
            imgs = s.get(f"{API}/edits/{edit['id']}/listings/{l['language']}/{kind}").json().get("images", [])
            print("  ", kind, len(imgs), [i.get("sha256", "")[:12] for i in imgs])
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
    status = os.environ.get("PLAY_STATUS", "completed")
    release = {"status": status, "versionCodes": [str(code)], "name": f"{VERSION_NAME} ({code})",
               "releaseNotes": [{"language": "fr-FR", "text": notes["fr"]}, {"language": "en-US", "text": notes["en"]}]}
    call(s.put(f"{API}/edits/{edit}/tracks/production", json={"track": "production", "releases": [release]}),
         "Préparation de la version de production")
    call(s.post(f"{API}/edits/{edit}:commit"), "Validation de la modification")
    print("Version de production", VERSION_NAME, code, "envoyée, état :", status)


CONTACT = {"contactEmail": "hfreecsapple@gmail.com", "contactWebsite": "https://fold-holo.netlify.app/"}


def listing(folder):
    s = session()
    edit = call(s.post(f"{API}/edits"), "Ouverture d'une modification")["id"]
    details = call(s.get(f"{API}/edits/{edit}/details"), "Lecture des coordonnées")
    print("Langue par défaut :", details.get("defaultLanguage"))
    missing = {k: v for k, v in CONTACT.items() if not details.get(k)}
    if missing:
        call(s.patch(f"{API}/edits/{edit}/details", json=missing), "Coordonnées")
        print("Coordonnées ajoutées :", ", ".join(missing))
    for lang in sorted(os.listdir(folder)):
        base = os.path.join(folder, lang)
        text = json.load(open(os.path.join(base, "texte.json")))
        call(s.put(f"{API}/edits/{edit}/listings/{lang}", json={"language": lang, **text}), f"Textes {lang}")
        print(lang, ": textes envoyés")
        for kind in ("icon", "featureGraphic", "phoneScreenshots"):
            files = sorted(os.path.join(base, kind, f) for f in os.listdir(os.path.join(base, kind))) \
                if kind == "phoneScreenshots" else [os.path.join(base, kind + ".png")]
            call(s.delete(f"{API}/edits/{edit}/listings/{lang}/{kind}"), f"Effacement {kind} {lang}")
            for f in files:
                with open(f, "rb") as data:
                    call(s.post(f"{UPLOAD}/edits/{edit}/listings/{lang}/{kind}", params={"uploadType": "media"},
                                data=data, headers={"Content-Type": "image/png"}, timeout=300), f"{kind} {lang}")
            print(lang, ":", kind, len(files), "image(s)")
    call(s.post(f"{API}/edits/{edit}:commit"), "Validation de la modification")
    print("Fiche enregistrée dans la Play Console.")


if __name__ == "__main__":
    if sys.argv[1] == "check":
        check()
    elif sys.argv[1] == "listing":
        listing(sys.argv[2])
    else:
        upload(sys.argv[2], {
            "fr": "Fold Holo est désormais réservé aux pliables équipés d'un capteur de charnière, pour mesurer le pli au lieu de le supposer.",
            "en": "Fold Holo is now limited to foldables with a hinge angle sensor, so the fold is measured instead of assumed.",
        })
