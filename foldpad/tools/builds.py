"""FOLDPAD : où en sont les derniers builds chez Apple. Lecture seule.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
Pour chaque build : son traitement (PROCESSING, VALID, INVALID…) et son état dans TestFlight.
Puis les versions App Store, le build choisi pour chacune, et les demandes de vérification d'Apple avec leur contenu.
"""
import json
import os
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def get(path):
    req = urllib.request.Request(API + path, headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(req) as r:
            return json.loads(r.read())
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:2000]}


apps = get("/v1/apps?filter[bundleId]=com.padelup.foldpad").get("data", [])
if not apps:
    print("::warning::Fiche Foldpad introuvable")
    raise SystemExit(0)
cid = apps[0]["id"]
r = get(f"/v1/builds?filter[app]={cid}&sort=-uploadedDate&limit=6"
        "&fields[builds]=version,uploadedDate,processingState,expired,buildBetaDetail"
        "&include=buildBetaDetail&fields[buildBetaDetails]=internalBuildState,externalBuildState")
if "error" in r:
    print("::warning::" + json.dumps(r)[:600])
    raise SystemExit(0)
beta = {d["id"]: d["attributes"] for d in r.get("included", []) if d["type"] == "buildBetaDetails"}
for b in r.get("data", []):
    a = b["attributes"]
    rel = (b.get("relationships", {}).get("buildBetaDetail", {}) or {}).get("data") or {}
    d = beta.get(rel.get("id"))
    if d is None:  # not among the included ones: asked for this build alone
        d = (get(f"/v1/builds/{b['id']}/buildBetaDetail").get("data") or {}).get("attributes", {})
    line = (f"build {a['version']} : traitement {a['processingState']} · TestFlight interne {d.get('internalBuildState', '?')}"
            f" · externe {d.get('externalBuildState', '?')} · envoyé {a['uploadedDate']}")
    print(line)
    print("::notice::" + line)


# Versions App Store : leur état et le build qui part avec chacune.
for v in get(f"/v1/apps/{cid}/appStoreVersions?limit=5&include=build&fields[builds]=version").get("data", []):
    b = (get(f"/v1/appStoreVersions/{v['id']}/build").get("data") or {}).get("attributes", {})
    line = f"version {v['attributes']['versionString']} : {v['attributes']['appStoreState']} · build {b.get('version', 'aucun')}"
    print(line)
    print("::notice::" + line)

# Demandes de vérification : leur état et ce qu'elles contiennent.
for sub in get(f"/v1/reviewSubmissions?filter[app]={cid}&limit=10").get("data", []):
    sa = sub["attributes"]
    items = get(f"/v1/reviewSubmissions/{sub['id']}/items?limit=50"
                "&include=appStoreVersion,appStoreVersionExperiment,appCustomProductPageVersion,appEvent,appAssetLibraryVideo")
    what = []
    for it in items.get("data", []):
        rels = [k for k, x in (it.get("relationships") or {}).items() if k != "reviewSubmission" and (x or {}).get("data")]
        what.append(f"{'+'.join(rels) or 'élément'} {it['attributes'].get('state')}")
    line = f"demande {sa.get('state')} · envoyée {sa.get('submittedDate') or '-'} · " + (", ".join(what) or "vide")
    print(line)
    print("::notice::" + line)

# Vérification TestFlight (testeurs externes), si un build y est.
for s_ in get(f"/v1/betaAppReviewSubmissions?filter[build]=" + ",".join(b["id"] for b in r.get("data", []))).get("data", []):
    print("vérification TestFlight externe :", s_["attributes"].get("betaReviewState"), s_["attributes"].get("submittedDate"))

# La fiche de l'app et la version en préparation : ce qu'Apple peut réclamer avant d'accepter l'envoi.
app_a = get(f"/v1/apps/{cid}?fields[apps]=name,contentRightsDeclaration,primaryLocale").get("data", {}).get("attributes", {})
print("app :", json.dumps(app_a, ensure_ascii=False))
for info in get(f"/v1/apps/{cid}/appInfos").get("data", []):
    print("fiche (appInfo) :", info["attributes"].get("appStoreState") or info["attributes"].get("state"), info["attributes"].get("appStoreAgeRating"))
for v in get(f"/v1/apps/{cid}/appStoreVersions?limit=5").get("data", []):
    if v["attributes"]["appStoreState"] not in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"):
        continue
    va = v["attributes"]
    print("version en préparation :", va["versionString"], va.get("releaseType"), "copyright", va.get("copyright"))
    b = get(f"/v1/appStoreVersions/{v['id']}/build").get("data") or {}
    print("  build :", json.dumps({k: b.get("attributes", {}).get(k) for k in ("version", "processingState", "minOsVersion", "usesNonExemptEncryption", "expired")}))
    rd = get(f"/v1/appStoreVersions/{v['id']}/appStoreReviewDetail").get("data") or {}
    print("  coordonnées pour la vérification :", "oui" if rd else "aucune", {k: bool(x) for k, x in (rd.get("attributes") or {}).items()})
    for loc in get(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations?limit=50").get("data", []):
        la = loc["attributes"]
        sets = get(f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets?include=appScreenshots&limit=20")
        shots = {d["id"]: d["attributes"] for d in sets.get("included", []) if d["type"] == "appScreenshots"}
        kinds = []
        for s_ in sets.get("data", []):
            ids = [x["id"] for x in s_["relationships"]["appScreenshots"].get("data", [])]
            bad = [shots[i].get("assetDeliveryState", {}).get("state") for i in ids if shots.get(i, {}).get("assetDeliveryState", {}).get("state") != "COMPLETE"]
            kinds.append(f"{s_['attributes']['screenshotDisplayType']}={len(ids)}" + (f" (pas prêtes : {bad})" if bad else ""))
        print(f"  {la['locale']} : nouveautés {len(la.get('whatsNew') or '')} · description {len(la.get('description') or '')} · mots-clés {len(la.get('keywords') or '')} · captures {', '.join(kinds)}")
