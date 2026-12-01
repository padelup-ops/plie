"""LUCARNE : où en sont les builds sur TestFlight (lecture seule).

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID (celui d'Origamo, pour trouver le préfixe).
Écrit sur la sortie standard l'état de chaque build récent (traitement chez Apple, disponibilité pour les testeurs)
et le nombre de testeurs de chaque groupe. N'affiche aucune adresse e-mail.
"""
import json
import os
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(path):
    req = urllib.request.Request(API + path, headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:500]}


app_id = os.environ["BUNDLE_ID"].rsplit(".", 1)[0] + ".lucarne"
apps = call(f"/v1/apps?filter[bundleId]={app_id}").get("data", [])
if not apps:
    raise SystemExit("FICHE introuvable pour " + app_id)
app = apps[0]
print("FICHE", app["id"], "|", app["attributes"]["name"])

# Sans ce filtre, Apple ne montre que les builds valides : ceux qui sont encore en traitement ou refusés restent cachés.
builds = call(f"/v1/builds?filter[app]={app['id']}&filter[processingState]=PROCESSING,FAILED,INVALID,VALID"
              "&sort=-uploadedDate&limit=8&include=buildBetaDetail,preReleaseVersion")
extra = {(i["type"], i["id"]): i["attributes"] for i in builds.get("included", [])}
if "error" in builds:
    print("ERREUR builds", builds)
for b in builds.get("data", []):
    a = b["attributes"]
    rel = b.get("relationships", {})
    beta = extra.get(("buildBetaDetails", (rel.get("buildBetaDetail", {}).get("data") or {}).get("id")), {})
    version = extra.get(("preReleaseVersions", (rel.get("preReleaseVersion", {}).get("data") or {}).get("id")), {})
    print("BUILD", version.get("version"), f"({a.get('version')})", "| envoyé", a.get("uploadedDate"), "| traitement", a.get("processingState"),
          "| expiré" if a.get("expired") else "| valide", "| chiffrement", a.get("usesNonExemptEncryption"),
          "| testeurs internes", beta.get("internalBuildState"), "| externes", beta.get("externalBuildState"))

groups = call(f"/v1/apps/{app['id']}/betaGroups?limit=20").get("data", [])
for g in groups:
    a = g["attributes"]
    testers = call(f"/v1/betaGroups/{g['id']}/betaTesters?limit=200")
    count = len(testers.get("data", [])) if "error" not in testers else testers
    seen = call(f"/v1/betaGroups/{g['id']}/builds?limit=20")
    numbers = sorted(x["attributes"].get("version") for x in seen.get("data", [])) if "error" not in seen else seen
    print("GROUPE", a.get("name"), "| interne" if a.get("isInternalGroup") else "| externe", "| tous les builds" if a.get("hasAccessToAllBuilds") else "| builds choisis",
          "| testeurs :", count, "| builds visibles :", numbers)

# Les versions de l'App Store et, pour chacune, les adresses du site montrées sur la fiche (c'est sur le site
# « du développeur » qu'une régie publicitaire va chercher le fichier app-ads.txt).
versions = call(f"/v1/apps/{app['id']}/appStoreVersions?limit=5")
for v in versions.get("data", []):
    a = v["attributes"]
    print("VERSION", a.get("versionString"), "|", a.get("appStoreState"), "| sortie", a.get("releaseType"))
    locs = call(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations?limit=50")
    for l in locs.get("data", []):
        la = l["attributes"]
        print("  ", la.get("locale"), "| site :", la.get("marketingUrl"), "| assistance :", la.get("supportUrl"))
infos = call(f"/v1/apps/{app['id']}/appInfos?limit=5")
for i in infos.get("data", []):
    locs = call(f"/v1/appInfos/{i['id']}/appInfoLocalizations?limit=50")
    for l in locs.get("data", []):
        la = l["attributes"]
        print("FICHE", i["attributes"].get("appStoreState") or i["attributes"].get("state"), "|", la.get("locale"), "| nom :", la.get("name"),
              "| confidentialité :", la.get("privacyPolicyUrl"))
