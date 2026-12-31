"""Statistiques App Store de Foldly (impressions, vues de la fiche, sources, utilisation), par l'API « Analytics Reports ».

« analytics request » : demande à Apple l'historique (ONE_TIME_SNAPSHOT) et le suivi quotidien (ONGOING), sans rien créer deux fois.
« analytics export »  : télécharge les rapports prêts dans OUT. Le workflow les chiffre avant de les publier.

Le dépôt et ses journaux sont publics : ce script n'affiche que des noms de rapports et des nombres de fichiers, aucun chiffre."""
import gzip
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
APP = "6827349081"
OUT = os.environ.get("OUT", "analytics-out")


def call(method, path, body=None):
    now = int(time.time())
    token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
                       os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    url = path if path.startswith("http") else API + path
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:500]}


def pages(path):
    while path:
        r = call("GET", path)
        if "error" in r:
            print("lecture impossible", path.split("?")[0], r["error"], r["detail"][:300])
            return
        yield from r.get("data", [])
        path = r.get("links", {}).get("next")


mode = sys.argv[1]
requests = list(pages(f"/v1/apps/{APP}/analyticsReportRequests?limit=50"))
if mode == "request":
    have = {r["attributes"]["accessType"] for r in requests if not r["attributes"].get("stoppedDueToInactivity")}
    for kind in ("ONE_TIME_SNAPSHOT", "ONGOING"):
        if kind in have:
            print("DEMANDE", kind, "déjà faite")
            continue
        r = call("POST", "/v1/analyticsReportRequests", {"data": {"type": "analyticsReportRequests", "attributes": {"accessType": kind},
                 "relationships": {"app": {"data": {"type": "apps", "id": APP}}}}})
        print("DEMANDE", kind, f"ÉCHEC {r['error']} {r['detail']}" if "error" in r else "faite " + r["data"]["id"])
else:
    os.makedirs(OUT, exist_ok=True)
    files = 0
    for q in requests:
        kind = q["attributes"]["accessType"]
        reports = list(pages(f"/v1/analyticsReportRequests/{q['id']}/reports?limit=200"))
        print("RAPPORTS", kind, len(reports))
        for rep in reports:
            name, cat = rep["attributes"]["name"], rep["attributes"]["category"]
            if cat not in ("APP_STORE_ENGAGEMENT", "COMMERCE", "APP_USAGE") or "Detailed" in name:
                continue
            n = 0
            for inst in pages(f"/v1/analyticsReports/{rep['id']}/instances?filter[granularity]=DAILY&limit=200"):
                for seg in pages(f"/v1/analyticsReportInstances/{inst['id']}/segments?limit=200"):
                    raw = urllib.request.urlopen(seg["attributes"]["url"], timeout=120).read()     # adresse signée : sans jeton
                    base = re.sub(r"[^A-Za-z0-9]+", "-", f"{kind}_{name}_{inst['attributes']['processingDate']}_{n}")
                    with open(os.path.join(OUT, base + ".tsv"), "wb") as f:
                        f.write(gzip.decompress(raw) if raw[:2] == b"\x1f\x8b" else raw)
                    n += 1
            files += n
            print("  ", cat, "|", name, "|", n, "fichier(s)")
    print("EXPORT", files, "fichier(s)")
