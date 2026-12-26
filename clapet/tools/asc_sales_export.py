"""Export des rapports de ventes et d'abonnements d'App Store Connect, jour par jour, pour une analyse hors ligne.

Le dépôt et ses journaux sont publics : ce script n'affiche ni chiffre, ni numéro de fournisseur. Les lignes brutes vont
dans le dossier OUT, que le workflow chiffre (clapet/tools/sales-report.crt) avant de le publier.

Numéro de fournisseur : secret ASC_VENDOR s'il existe, sinon l'entrée « vendor » du lancement, lue dans le fichier de
l'évènement (jamais recopiée dans une commande, donc absente du journal) et masquée.
SINCE = premier jour (AAAA-MM-JJ). Les rapports quotidiens restent disponibles un an.
"""
import datetime
import gzip
import io
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
OUT = os.environ.get("OUT", "sales-out")
# (fichier, type, sous-type, versions à essayer dans l'ordre)
REPORTS = [
    ("sales", "SALES", "SUMMARY", ["1_1", "1_0"]),
    ("subscription", "SUBSCRIPTION", "SUMMARY", ["1_4", "1_3"]),
    ("subscription_event", "SUBSCRIPTION_EVENT", "SUMMARY", ["1_4", "1_3"]),
    ("subscriber", "SUBSCRIBER", "DETAILED", ["1_4", "1_3"]),
    ("offer_code", "SUBSCRIPTION_OFFER_CODE_REDEMPTION", "SUMMARY", ["1_0"]),
]


def vendor_number():
    v = (os.environ.get("VENDOR_SECRET") or "").strip()
    if not v:
        try:
            with open(os.environ["GITHUB_EVENT_PATH"]) as f:
                v = str((json.load(f).get("inputs") or {}).get("vendor") or "").strip()
        except (KeyError, OSError, ValueError):
            v = ""
    if v:
        print(f"::add-mask::{v}", flush=True)
    return v


def new_token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                      headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def fetch(token, vendor, kind, sub, version, day):
    q = (f"filter[frequency]=DAILY&filter[reportType]={kind}&filter[reportSubType]={sub}"
         f"&filter[version]={version}&filter[reportDate]={day}&filter[vendorNumber]={vendor}")
    req = urllib.request.Request(f"{API}/v1/salesReports?{q}",
                                 headers={"Authorization": "Bearer " + token, "Accept": "application/a-gzip"})
    try:
        raw = urllib.request.urlopen(req, timeout=60).read()
    except urllib.error.HTTPError as e:
        try:
            err = (json.loads(e.read().decode()).get("errors") or [{}])[0]
        except ValueError:
            err = {}
        title = str(err.get("title") or "")
        if e.code == 404 and err.get("detail"):      # « pas encore publié » ou « aucune vente » : Apple le dit ici
            title += " : " + str(err.get("detail"))
        return e.code, str(err.get("code") or ""), title
    except (urllib.error.URLError, TimeoutError) as e:
        return 0, "RESEAU", type(e).__name__
    return 200, gzip.GzipFile(fileobj=io.BytesIO(raw)).read().decode("utf-8", "replace").splitlines(), ""


def main():
    vendor = vendor_number()
    if not vendor.isdigit():
        print("Numéro de fournisseur absent ou mal formé : rien n'est lu.")
        return 1
    since = datetime.date.fromisoformat(os.environ.get("SINCE") or "2026-10-01")
    last = datetime.date.today() - datetime.timedelta(days=1)
    os.makedirs(OUT, exist_ok=True)
    token, born = new_token(), time.time()
    seen, files, with_data, missing = {}, 0, False, []
    for name, kind, sub, versions in REPORTS:
        good, header, out = None, None, None
        day = since
        while day <= last:
            if time.time() - born > 600:
                token, born = new_token(), time.time()
            d = day.isoformat()
            status, body, title = 0, "", ""
            for v in ([good] if good else versions):
                status, body, title = fetch(token, vendor, kind, sub, v, d)
                if status == 200:
                    good = v
                    break
                if status == 404:      # aucun mouvement ce jour-là : la version est la bonne
                    good = good or v
                    break
                if status == 429:
                    time.sleep(30)
            if status == 200:
                if out is None:
                    out = open(os.path.join(OUT, name + ".tsv"), "w", encoding="utf-8")
                    files += 1
                if body and body[0] != header:
                    header = body[0]
                    out.write("report_date\t" + header + "\n")
                for line in body[1:]:
                    if line.strip():
                        out.write(d + "\t" + line + "\n")
                        with_data = True
            elif status != 404:
                key = (name, status, body, title)
                seen[key] = seen.get(key, 0) + 1
            elif name == "sales" and (last - day).days < 3:
                # un des trois derniers jours sans rapport de ventes : on garde la raison donnée par Apple
                missing.append(f"sales {d} : réponse 404 {body} ({title})")
            day += datetime.timedelta(days=1)
        if out:
            out.close()
    for (name, status, code, title), n in sorted(seen.items()):
        print(f"{name} : réponse {status} {code} ({title}) × {n}")
    with open(os.path.join(OUT, "LISEZ-MOI.txt"), "w", encoding="utf-8") as f:
        f.write(f"Rapports quotidiens du {since} au {last}, exportés le {datetime.date.today()}.\n")
        for (name, status, code, title), n in sorted(seen.items()):
            f.write(f"{name} : réponse {status} {code} ({title}) x {n}\n")
        for line in missing:
            f.write(line + "\n")
    print(f"Export terminé : {files} fichier(s), données {'présentes' if with_data else 'absentes'}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
