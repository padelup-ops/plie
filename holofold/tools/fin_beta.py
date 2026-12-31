"""Fold Holo : message de fin de bêta TestFlight, posé seulement quand la version est en ligne sur l'App Store.

Le message remplace les notes « À tester » (FR et EN) des builds que les testeurs ont encore : le plus récent
(testeurs internes) et ceux du groupe externe. TestFlight n'envoie pas de notification pour un changement de notes :
les testeurs le voient en ouvrant Fold Holo dans TestFlight. Rien n'est arrêté : le lien public et les builds restent.

MODE=probe : dit si l'app est en ligne et quels builds recevraient le message, sans rien écrire.
MODE=apply : pose le message, seulement si une version est en ligne (sinon : rien, et « PAS ENCORE EN LIGNE »).
Lancé par .github/workflows/holofold-fin-beta.yml."""
import json, os, sys, time, urllib.error, urllib.request
import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.holofold"
MODE = os.environ.get("MODE", "probe").strip() or "probe"
LIVE = ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body is not None else None, method=method,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:400]}


def read(path, tries=4):
    for k in range(tries):
        r = call("GET", path)
        if "error" not in r:
            return r
        print(f"lecture refusée ({r['error']}), nouvel essai :", path.split("?")[0])
        time.sleep(4 * (k + 1))
    sys.exit(f"lecture impossible : {path.split('?')[0]} -> HTTP {r['error']} {r['detail']}")


app = read(f"/v1/apps?filter[bundleId]={BUNDLE}").get("data", [])
if not app:
    sys.exit("app introuvable")
aid = app[0]["id"]
LINK = f"https://apps.apple.com/app/id{aid}"
MESSAGE = {
    "fr-FR": "La bêta est terminée : Fold Holo est maintenant sur l'App Store.\n"
             f"{LINK}\n"
             "Merci d'avoir testé et pour vos retours, ils ont fait l'app.\n"
             "Installez la version de l'App Store pour recevoir les mises à jour : cette version de test ne sera plus "
             "mise à jour, puis TestFlight la fera expirer.",
    "en-US": "The beta is over: Fold Holo is now on the App Store.\n"
             f"{LINK}\n"
             "Thank you for testing and for your feedback, it shaped the app.\n"
             "Install the App Store version to get updates: this test version will no longer be updated, and "
             "TestFlight will then expire it.",
}

states = [(v["attributes"].get("versionString"), v["attributes"].get("appStoreState"))
          for v in read(f"/v1/apps/{aid}/appStoreVersions?limit=5").get("data", [])]
for s in states:
    print("VERSION", *s)
live = any(st in LIVE for _, st in states)

# Lecture seule : l'achat intégré et le contenu de la dernière demande de vérification. Une erreur est affichée, sans
# arrêter la suite.
for x in call("GET", f"/v1/apps/{aid}/inAppPurchasesV2?limit=50").get("data", []):
    print("ACHAT", x["attributes"].get("productId"), x["attributes"].get("state"))
    vers = call("GET", f"/v2/inAppPurchases/{x['id']}/versions?limit=20")
    print("  versions", [(v["id"], v["attributes"].get("version"), v["attributes"].get("state")) for v in vers.get("data", [])]
          or vers.get("detail"))
subs = call("GET", f"/v1/reviewSubmissions?filter[app]={aid}&filter[platform]=IOS&limit=20").get("data", [])
for sub in [x for x in subs if x["attributes"].get("state") not in ("COMPLETE", "CANCELING")][:3]:
    print("DEMANDE", sub["id"], sub["attributes"].get("state"), sub["attributes"].get("submittedDate"))
    items = call("GET", f"/v1/reviewSubmissions/{sub['id']}/items?limit=50")
    for it in items.get("data", []):
        print("  élément", it["id"], it["attributes"].get("state"), sorted((it.get("relationships") or {}).keys()))
    if "error" in items:
        print("  éléments illisibles :", items["error"], items["detail"])

builds = [b for b in read(f"/v1/builds?filter[app]={aid}&sort=-uploadedDate&limit=50").get("data", [])
          if not b["attributes"].get("expired") and b["attributes"].get("processingState") == "VALID"]
targets = {}
if builds:
    targets[builds[0]["id"]] = builds[0]["attributes"]["version"]
valid = {b["id"]: b["attributes"]["version"] for b in builds}
for g in read(f"/v1/apps/{aid}/betaGroups?limit=50").get("data", []):
    if g["attributes"].get("isInternalGroup"):
        continue
    for b in read(f"/v1/betaGroups/{g['id']}/builds?limit=50").get("data", []):
        if b["id"] in valid:
            targets[b["id"]] = valid[b["id"]]
print("builds qui recevront le message :", ", ".join(sorted(targets.values(), key=int)) or "aucun")

if not live:
    print("PAS ENCORE EN LIGNE : aucun message posé")
    sys.exit(0)
if MODE != "apply":
    print("EN LIGNE (probe) : rien écrit")
    sys.exit(0)

failed = 0
for bid, num in targets.items():
    have = {l["attributes"]["locale"]: l for l in read(f"/v1/builds/{bid}/betaBuildLocalizations").get("data", [])}
    for loc in set(MESSAGE) | set(have):
        text = MESSAGE.get(loc) or MESSAGE["fr-FR" if loc.startswith("fr") else "en-US"]
        if loc in have:
            r = call("PATCH", f"/v1/betaBuildLocalizations/{have[loc]['id']}", {"data": {
                "type": "betaBuildLocalizations", "id": have[loc]["id"], "attributes": {"whatsNew": text}}})
        else:
            r = call("POST", "/v1/betaBuildLocalizations", {"data": {"type": "betaBuildLocalizations",
                     "attributes": {"locale": loc, "whatsNew": text},
                     "relationships": {"build": {"data": {"type": "builds", "id": bid}}}}})
        ok = "error" not in r
        failed += not ok
        print(f"{'ok    ' if ok else 'ÉCHEC '} build {num} {loc}" + ("" if ok else f" -> {r['error']} {r['detail'][:200]}"))
if failed:
    sys.exit(1)
print("MESSAGE DE FIN DE BÊTA POSÉ")
