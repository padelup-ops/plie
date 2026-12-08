"""FOLDLY : état des derniers builds sur App Store Connect (traitement, TestFlight, version 1.0)."""
import json, os, time, urllib.request, urllib.error
import jwt
API = "https://api.appstoreconnect.apple.com"
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
def call(path):
    req = urllib.request.Request(API + path, headers={"Authorization": "Bearer " + token})
    for attempt in range(4):
        try:
            return json.load(urllib.request.urlopen(req, timeout=60))
        except urllib.error.HTTPError as e:
            return {"error": e.code, "detail": e.read().decode()[:500]}
        except Exception as e:  # coupure réseau passagère : on réessaie
            if attempt == 3:
                return {"error": "réseau", "detail": str(e)[:200]}
            time.sleep(3 * (attempt + 1))
app = call("/v1/apps?filter[bundleId]=" + os.environ.get("APP_BUNDLE", "com.padelup.clapet"))["data"][0]
print("APP", app["id"], app["attributes"]["name"])
for b in call(f"/v1/builds?filter[app]={app['id']}&sort=-uploadedDate&limit=8&include=buildBetaDetail").get("data", []):
    a = b["attributes"]
    d = call(f"/v1/builds/{b['id']}/buildBetaDetail").get("data", {}).get("attributes", {})
    print(f"build {a.get('version')} | traitement {a.get('processingState')} | expiré {a.get('expired')} | "
          f"interne {d.get('internalBuildState')} | externe {d.get('externalBuildState')} | envoyé {a.get('uploadedDate', '')[:16]}")
for s in call(f"/v1/apps/{app['id']}/betaAppReviewSubmissions?limit=5").get("data", []) if False else []:
    pass
subs = call(f"/v1/betaAppReviewSubmissions?filter[build]=" + ",".join(b["id"] for b in call(f"/v1/builds?filter[app]={app['id']}&limit=8").get("data", [])))
for s in subs.get("data", []):
    print("vérification bêta", s["id"], s["attributes"].get("betaReviewState"), s["attributes"].get("submittedDate"))

# Les envois de builds (avec les erreurs d'Apple si un envoi a échoué)
ups = call(f"/v1/apps/{app['id']}/buildUploads?limit=6&sort=-uploadedDate")
if "error" in ups:
    ups = call(f"/v1/buildUploads?filter[app]={app['id']}&limit=6")
if "error" in ups:
    print("envois :", ups)
for u in ups.get("data", []):
    a = u["attributes"]
    print("envoi", a.get("cfBundleVersion"), a.get("cfBundleShortVersionString"), "|", (a.get("state") or {}) if not isinstance(a.get("state"), dict) else a["state"].get("state"),
          "|", json.dumps(a.get("state"))[:900] if isinstance(a.get("state"), dict) else json.dumps({k: v for k, v in a.items() if k not in ("cfBundleVersion",)})[:900])

# La version App Store
for v in call(f"/v1/apps/{app['id']}/appStoreVersions?limit=5").get("data", []):
    print("version App Store", v["attributes"].get("versionString"), "|", v["attributes"].get("appStoreState"))

# Captures et prix de la version en préparation
for v in call(f"/v1/apps/{app['id']}/appStoreVersions?limit=3").get("data", []):
    for l in call(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations").get("data", []):
        sets = call(f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get("data", [])
        desc = []
        for st in sets:
            n = len(call(f"/v1/appScreenshotSets/{st['id']}/appScreenshots").get("data", []))
            desc.append(f"{st['attributes'].get('screenshotDisplayType')}:{n}")
        print("captures", v["attributes"].get("versionString"), l["attributes"].get("locale"), desc)
    b = call(f"/v1/appStoreVersions/{v['id']}/build").get("data")
    print("build choisi", v["attributes"].get("versionString"), b["attributes"].get("version") if b else None)
sched = call(f"/v1/apps/{app['id']}/appPriceSchedule?include=manualPrices")
print("prix :", [x.get("relationships", {}).get("appPricePoint", {}).get("data", {}).get("id", "")[:40] for x in sched.get("included", [])] or sched.get("error"))
# Catégories de chaque fiche (la fiche en vente et celle en préparation), et Game Center
for i in call(f"/v1/apps/{app['id']}/appInfos").get("data", []):
    cats = {}
    for rel in ("primaryCategory", "secondaryCategory", "primarySubcategoryOne", "primarySubcategoryTwo"):
        d = call(f"/v1/appInfos/{i['id']}/{rel}").get("data")
        cats[rel] = d["id"] if d else None
    print("catégories", i["attributes"].get("state") or i["attributes"].get("appStoreState"), cats)
gc = call(f"/v1/apps/{app['id']}/gameCenterDetail")
print("Game Center :", "activé" if gc.get("data") else ("non" if gc.get("error") in (404, None) else gc.get("error")))
print("disponibilité :", "oui" if call(f"/v1/apps/{app['id']}/appAvailabilityV2").get("data") else "non")
iaps = call(f"/v1/apps/{app['id']}/inAppPurchasesV2?limit=10").get("data", [])
print("achats intégrés :", [(i["attributes"].get("productId"), i["attributes"].get("state")) for i in iaps])
for g in call(f"/v1/apps/{app['id']}/subscriptionGroups?limit=10").get("data", []):
    print("abonnements :", [(x["attributes"].get("productId"), x["attributes"].get("state"))
                            for x in call(f"/v1/subscriptionGroups/{g['id']}/subscriptions?limit=20").get("data", [])])
# Demandes de vérification (brouillons compris) et ce qu'elles contiennent.
for sub in call(f"/v1/reviewSubmissions?filter[app]={app['id']}&limit=5").get("data", []):
    items = call(f"/v1/reviewSubmissions/{sub['id']}/items?limit=20").get("data", [])
    kinds = [next((k for k, rel in (it.get("relationships") or {}).items() if k != "reviewSubmission" and (rel.get("data") if isinstance(rel, dict) else None)), "?") + ":" + str(it["attributes"].get("state")) for it in items]
    print("demande", sub["attributes"].get("state"), sub["attributes"].get("submittedDate"), "| éléments", len(items), kinds)

# Installations et sessions par build (statistiques TestFlight d'Apple).
for b in call(f"/v1/builds?filter[app]={app['id']}&sort=-uploadedDate&limit=4").get("data", []):
    m = call(f"/v1/builds/{b['id']}/metrics/betaBuildUsages")
    vals = {}
    for d in m.get("data", []):
        for pt in d.get("dataPoints", []):
            for k, v in (pt.get("values") or {}).items():
                vals[k] = vals.get(k, 0) + (v or 0)
    print(f"usage build {b['attributes'].get('version')} :", vals or m.get("error") or m.get("detail") or "rien")

# Testeurs TestFlight : par groupe, puis au total (sans doublons), avec leur état d'invitation.
from collections import Counter
everyone = {}
for g in call(f"/v1/betaGroups?filter[app]={app['id']}&limit=50").get("data", []):
    a = g["attributes"]
    testers, path = [], f"/v1/betaGroups/{g['id']}/betaTesters?limit=200"
    while path:
        page = call(path)
        testers += page.get("data", [])
        nxt = (page.get("links") or {}).get("next")
        path = nxt.replace(API, "") if nxt else None
    for t in testers:
        everyone[t["id"]] = t["attributes"]
    kinds = Counter(t["attributes"].get("inviteType") for t in testers)
    states = Counter(t["attributes"].get("state") for t in testers)
    print(f"testeurs groupe « {a.get('name')} » ({'interne' if a.get('isInternalGroup') else 'externe'}) : {len(testers)}"
          f" · invitation {dict(kinds)} · état {dict(states)}"
          + (f" · lien public {'actif' if a.get('publicLinkEnabled') else 'coupé'}, limite {a.get('publicLinkLimit')}" if a.get("publicLink") else ""))
print(f"testeurs au total : {len(everyone)} · état {dict(Counter(t.get('state') for t in everyone.values()))}"
      f" · invitation {dict(Counter(t.get('inviteType') for t in everyone.values()))}")

# Sonde : quel type de captures pour l'iPhone Duo ? (l'erreur d'Apple liste les valeurs acceptées)
if os.environ.get("PROBE") == "2":
    # Sonde : où se déclare « dispositif médical réglementé » ?
    infos = call(f"/v1/apps/{app['id']}/appInfos").get("data", [])
    for i in infos:
        print("APPINFO", i["id"], json.dumps(i.get("attributes"))[:1500])
        print("APPINFO REL", list((i.get("relationships") or {}).keys()))
    print("APP ATTR", json.dumps(app.get("attributes"))[:1500])
    print("APP REL", list((app.get("relationships") or {}).keys()))
    v = next((v for v in call(f"/v1/apps/{app['id']}/appStoreVersions?limit=3").get("data", [])), None)
    if v:
        print("VERSION ATTR", json.dumps(v.get("attributes"))[:1500])
        print("VERSION REL", list((v.get("relationships") or {}).keys()))
if os.environ.get("PROBE") == "1":
    def post(path, body):
        req = urllib.request.Request(API + path, method="POST", data=json.dumps(body).encode(),
                                     headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
        try:
            return json.load(urllib.request.urlopen(req))
        except urllib.error.HTTPError as e:
            return {"error": e.code, "detail": e.read().decode()[:3000]}
    v = next((v for v in call(f"/v1/apps/{app['id']}/appStoreVersions?limit=3").get("data", [])), None)
    loc = call(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations").get("data", [])[0]
    r = post("/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": "APP_IPHONE_DUO_PROBE"},
             "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})
    print("SONDE", json.dumps(r)[:3000])

# PROBE=demandes : le détail brut des demandes de vérification ouvertes (lecture seule).
if os.environ.get("PROBE") == "demandes":
    for sub in call(f"/v1/reviewSubmissions?filter[app]={app['id']}&limit=6").get("data", []):
        if sub["attributes"].get("state") in ("COMPLETE",):
            continue
        print("DEMANDE", sub["id"], json.dumps(sub["attributes"]))
        items = call(f"/v1/reviewSubmissions/{sub['id']}/items?limit=20&include=appStoreVersion")
        for it in items.get("data", []):
            rel = {k: (r.get("data") if isinstance(r, dict) else None) for k, r in (it.get("relationships") or {}).items()}
            print("   ELEMENT", it["id"], json.dumps(it["attributes"]), json.dumps({k: v for k, v in rel.items() if v})[:400],
                  [k for k in (it.get("relationships") or {})])
        for inc in items.get("included", []):
            print("   INCLUS", inc["type"], inc["id"], inc["attributes"].get("versionString"), inc["attributes"].get("appStoreState"))

# PROBE=element : qu'est-ce que l'élément inconnu d'une demande ouverte (lecture seule).
if os.environ.get("PROBE") == "element":
    for sub in call(f"/v1/reviewSubmissions?filter[app]={app['id']}&filter[state]=READY_FOR_REVIEW").get("data", []):
        for it in call(f"/v1/reviewSubmissions/{sub['id']}/items?limit=20").get("data", []):
            import base64
            raw = base64.b64decode(it["id"] + "=" * (-len(it["id"]) % 4)).decode(errors="replace")
            print("ELEMENT", raw)
            for rel in ("appStoreVersion", "appCustomProductPageVersion", "appStoreVersionExperiment", "appStoreVersionExperimentV2",
                        "appEvent", "backgroundAssetVersion", "gameCenterAchievementVersion", "gameCenterLeaderboardVersion",
                        "gameCenterLeaderboardSetVersion", "gameCenterActivityVersion", "gameCenterChallengeVersion"):
                r = call(f"/v1/reviewSubmissionItems/{it['id']}/{rel}")
                if "error" not in r and r.get("data"):
                    print("   ", rel, json.dumps(r["data"].get("attributes"))[:600])
                elif "error" in r and r["error"] != 404:
                    print("   ", rel, "erreur", r["error"], str(r.get("detail"))[:150])
            uid = raw.split("|")[-1]
            for path in (f"/v1/appEvents/{uid}", f"/v1/appCustomProductPageVersions/{uid}", f"/v1/appStoreVersionExperiments/{uid}",
                         f"/v2/appStoreVersionExperiments/{uid}", f"/v1/backgroundAssetVersions/{uid}", f"/v1/appCustomProductPages/{uid}"):
                r = call(path)
                if "error" not in r:
                    print("   TROUVÉ", path, json.dumps(r.get("data", {}).get("attributes"))[:600])
