"""Lit dans App Store Connect les prix, les chiffres et les fiches, pour les vidéos. Lecture seule : que des GET.

PARTIES choisit quoi lire : « prix analyses ventes » pour Foldly, « fiches » pour les apps qui ont un abonnement.

Le dépôt et ses journaux sont publics : ce script n'affiche aucun chiffre, seulement les codes de réponse. Les résultats
vont dans le dossier OUT, que le workflow chiffre (tiktok/outils/chiffres.crt) avant de le garder un jour.

Ventes : il faut le numéro de fournisseur dans le secret ASC_VENDOR. Sans lui, cette partie est sautée.
"""
import concurrent.futures
import datetime
import gzip
import json
import os
import re
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
OUT = os.environ["OUT"]
SINCE = datetime.date.fromisoformat(os.environ.get("SINCE") or "2026-11-04")
PAYS = "FRA,USA"
os.makedirs(OUT, exist_ok=True)
now = int(time.time())
JETON = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                   os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
codes = {}


def note(quoi, code):
    codes[(quoi, code)] = codes.get((quoi, code), 0) + 1


def lire(url, quoi, accept="application/json", jeton=True):
    h = {"Accept": accept}
    if jeton:
        h["Authorization"] = "Bearer " + JETON
    for essai in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=h), timeout=60) as r:
                note(quoi, r.status)
                return r.status, r.read()
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 503) and essai < 3:
                time.sleep(5 * (essai + 1))
                continue
            note(quoi, e.code)
            return e.code, e.read()
        except (urllib.error.URLError, TimeoutError):
            time.sleep(3)
    note(quoi, 0)
    return 0, b""


def tout(chemin, quoi):
    """Toutes les pages d'une liste, avec les objets inclus."""
    data, inclus, url = [], [], API + chemin
    while url:
        code, corps = lire(url, quoi)
        if code != 200:
            return {"data": data, "included": inclus, "erreur": code, "detail": corps.decode("utf-8", "replace")[:600]}
        r = json.loads(corps)
        d = r.get("data")
        data += d if isinstance(d, list) else [d]
        inclus += r.get("included") or []
        url = (r.get("links") or {}).get("next")
    return {"data": data, "included": inclus}


def ecrire(nom, objet):
    with open(os.path.join(OUT, nom), "w", encoding="utf-8") as f:
        json.dump(objet, f, ensure_ascii=False, indent=1)


def prix(app):
    r = {"achats": tout(f"/v1/apps/{app}/inAppPurchasesV2?limit=50", "achats"),
         "abonnements": tout(f"/v1/apps/{app}/subscriptionGroups?include=subscriptions&limit=20", "abonnements"), "prix": {}}
    for a in r["achats"]["data"]:
        i = a["id"]
        r["prix"][i] = {c: tout(f"/v1/inAppPurchasePriceSchedules/{i}/{c}?include=inAppPurchasePricePoint,territory"
                                f"&filter[territory]={PAYS}&limit=200", "prix " + c) for c in ("manualPrices", "automaticPrices")}
    for s in r["abonnements"]["included"]:
        i = s["id"]
        r["prix"][i] = {"prices": tout(f"/v1/subscriptions/{i}/prices?include=subscriptionPricePoint,territory"
                                       f"&filter[territory]={PAYS}&limit=200", "prix abonnement")}
    return r


def fiches():
    """Les apps avec un abonnement : nom, prix, et ce qui est écrit sur la fiche."""
    def un(a):
        i = a["id"]
        r = prix(i)
        if not r["abonnements"]["included"]:
            return {"app": a["attributes"]}
        r["app"] = a["attributes"]
        r["noms"] = [tout(f"/v1/appInfos/{x['id']}/appInfoLocalizations?limit=50", "noms")
                     for x in tout(f"/v1/apps/{i}/appInfos", "noms")["data"]]
        r["versions"] = tout(f"/v1/apps/{i}/appStoreVersions?include=appStoreVersionLocalizations,build&limit=5", "versions")
        return r
    with concurrent.futures.ThreadPoolExecutor(4) as ex:
        ecrire("fiches.json", list(ex.map(un, tout("/v1/apps?limit=200&fields[apps]=name,bundleId,primaryLocale", "apps")["data"])))


def analyses(app):
    """Rapports d'analyse déjà demandés un jour dans App Store Connect. On n'en demande pas de nouveau ici."""
    demandes = tout(f"/v1/apps/{app}/analyticsReportRequests", "analyses")
    ecrire("analyses.json", demandes)
    for d in demandes["data"]:
        rapports = tout(f"/v1/analyticsReportRequests/{d['id']}/reports?limit=200", "rapports")
        for rap in rapports["data"]:
            nom = rap["attributes"]["name"]
            if not re.search(r"Downloads Standard|Purchases Standard|Discovery and Engagement Standard", nom):
                continue
            for inst in tout(f"/v1/analyticsReports/{rap['id']}/instances?filter[granularity]=DAILY&limit=200", "instances")["data"]:
                for seg in tout(f"/v1/analyticsReportInstances/{inst['id']}/segments", "segments")["data"]:
                    code, corps = lire(seg["attributes"]["url"], "fichiers", "*/*", jeton=False)
                    if code == 200:
                        f = re.sub(r"\W+", "-", nom) + "_" + inst["attributes"]["processingDate"] + "_" + seg["id"][:8] + ".tsv"
                        open(os.path.join(OUT, f), "wb").write(gzip.decompress(corps) if corps[:2] == b"\x1f\x8b" else corps)


def ventes():
    v = (os.environ.get("VENDOR") or "").strip()
    if not v.isdigit():
        print("Ventes : le secret ASC_VENDOR n'existe pas, partie sautée.")
        return
    hier = datetime.date.today() - datetime.timedelta(days=1)
    jours = [(SINCE + datetime.timedelta(days=k)).isoformat() for k in range((hier - SINCE).days + 1)]

    def un(j):
        return j, *lire(f"{API}/v1/salesReports?filter[frequency]=DAILY&filter[reportType]=SALES&filter[reportSubType]=SUMMARY"
                        f"&filter[version]=1_1&filter[reportDate]={j}&filter[vendorNumber]={v}", "ventes", "application/a-gzip")
    with concurrent.futures.ThreadPoolExecutor(6) as ex:
        for j, code, corps in ex.map(un, jours):
            nom = f"ventes_{j}." + ("tsv" if code == 200 else "erreur")
            open(os.path.join(OUT, nom), "wb").write(gzip.decompress(corps) if code == 200 else corps)


def foldly():
    return tout("/v1/apps?filter[bundleId]=com.padelup.clapet", "app")["data"][0]["id"]


PARTIES = {"prix": lambda: ecrire("prix.json", prix(foldly())), "analyses": lambda: analyses(foldly()), "ventes": ventes, "fiches": fiches}
for nom in (os.environ.get("PARTIES") or "prix analyses ventes").split():
    partie = PARTIES[nom]
    try:
        partie()
    except Exception as e:  # une partie en panne n'empêche pas les autres ; le message reste hors du journal
        print(nom, ": arrêt,", type(e).__name__)
        open(os.path.join(OUT, nom + ".panne"), "w").write(repr(e))
for (quoi, code), n in sorted(codes.items()):
    print(f"{quoi} : réponse {code} × {n}")
