"""FOLDPAD : envoie la version 1.0 à la vérification d'Apple AVEC le premier achat intégré (Foldpad Pro), par l'API.

Apple refuse d'envoyer seul le premier achat non consommable d'une app (FIRST_NON_CONSUMABLE_MUST_BE_SUBMITTED_ON_VERSION)
et l'ancienne relation inAppPurchaseV2 n'existe pas sur reviewSubmissionItems. Le site App Store Connect, lui, met dans
la demande de vérification la « version » de l'achat (inAppPurchaseVersions, relation inAppPurchaseVersion). On essaie
la même chose avec la clé de l'API publique.

Sûr : la demande n'est envoyée à Apple que si la version ET l'achat y sont. Sinon rien n'est envoyé, et la demande
préparée ici est annulée (la version reste « rejetée par le développeur », comme avant).
Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY ; SUBMIT=1 pour envoyer quand tout y est (sinon : essai seul).
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
PRODUCT = "com.padelup.foldpad.pro"
SUBMIT = os.environ.get("SUBMIT", "1").strip() == "1"


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1200, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(API + path, method=method, data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:2500]}


def why(r):
    try:
        errs = json.loads(r["detail"]).get("errors", [])
        return " | ".join(f"{e.get('code')}: {e.get('detail')}" for e in errs) or r["detail"][:400]
    except (ValueError, KeyError, TypeError):
        return str(r.get("detail", ""))[:400]


def show(label, r):
    print(f"{'ok    ' if 'error' not in r else 'refus '} {label}" + ("" if "error" not in r else f" -> {r['error']} {why(r)}"), flush=True)
    return r


app = call("GET", "/v1/apps?filter[bundleId]=com.padelup.foldpad")["data"][0]
app_id = app["id"]
versions = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=5").get("data", [])
version = next((v for v in versions if v["attributes"]["appStoreState"] in
                ("DEVELOPER_REJECTED", "PREPARE_FOR_SUBMISSION", "REJECTED", "METADATA_REJECTED")), None)
if not version:
    sys.exit("pas de version modifiable : " + ", ".join(f"{v['attributes']['versionString']} {v['attributes']['appStoreState']}" for v in versions))
print(f"version {version['attributes']['versionString']} : {version['attributes']['appStoreState']}")
iap = next(x for x in call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50")["data"] if x["attributes"]["productId"] == PRODUCT)
print(f"achat {PRODUCT} : {iap['attributes']['state']}")

# 1. The purchase's "version", if the public API shows it.
full = call("GET", f"/v2/inAppPurchases/{iap['id']}")
print("relations de l'achat :", ", ".join(sorted((full.get("data") or {}).get("relationships", {}).keys())) or why(full))
iap_versions = []
for path in (f"/v2/inAppPurchases/{iap['id']}/versions?limit=50", f"/v1/inAppPurchases/{iap['id']}/versions?limit=50",
             f"/v2/inAppPurchases/{iap['id']}/inAppPurchaseVersions?limit=50"):
    r = call("GET", path)
    if "error" in r:
        print(f"refus  {path.split('?')[0]} -> {r['error']}")
        continue
    iap_versions = r.get("data", [])
    print(f"ok     {path.split('?')[0]} : " + ", ".join(f"{v['type']} {v['attributes'].get('state')}" for v in iap_versions))
    break
editable = [v for v in iap_versions if v["attributes"].get("state") in
            ("PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "READY_TO_SUBMIT", "REJECTED", "DEVELOPER_REJECTED", None)]

# 2. A review draft holding the app version.
drafts = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[state]=READY_FOR_REVIEW&filter[platform]=IOS").get("data", [])
made_here = False
if drafts:
    sub_id = drafts[0]["id"]
    print("demande en préparation reprise")
else:
    r = show("demande de vérification créée", call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions",
             "attributes": {"platform": "IOS"}, "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
    if "error" in r:
        sys.exit(1)
    sub_id, made_here = r["data"]["id"], True
show("version dans la demande", call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems",
     "relationships": {"reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                       "appStoreVersion": {"data": {"type": "appStoreVersions", "id": version["id"]}}}}}))

# The header and search videos placed on this version go with it (as in the release workflow).
for v_ in call("GET", f"/v1/appAssetLibraries/{app_id}/videos?limit=50").get("data", []):
    st = str(v_["attributes"].get("state") or "")
    if "APPROVED" in st or "REVIEW" in st or "REJECTED" in st:
        continue
    show(f"vidéo {v_['attributes'].get('referenceName')} dans la demande", call("POST", "/v1/reviewSubmissionItems", {"data": {
         "type": "reviewSubmissionItems", "relationships": {"reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                                                            "appAssetLibraryVideo": {"data": {"type": "appAssetLibraryVideos", "id": v_["id"]}}}}}))


def count():
    return len([it for it in call("GET", f"/v1/reviewSubmissions/{sub_id}/items?limit=50").get("data", [])
                if it["attributes"].get("state") != "REMOVED"])


before = count()
print(f"éléments dans la demande avant l'achat : {before}")

# 3. The purchase in the same draft: as the website does it (its version), then the other shapes Apple might take.
tries = [("inAppPurchaseVersion", "inAppPurchaseVersions", v["id"]) for v in editable]
tries += [("inAppPurchaseVersion", "inAppPurchaseVersions", iap["id"]), ("inAppPurchase", "inAppPurchases", iap["id"]),
          ("inAppPurchaseV2", "inAppPurchases", iap["id"])]
attached = False
for rel, kind, rid in tries:
    r = show(f"achat dans la demande ({rel} → {kind})", call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems",
             "relationships": {"reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                               rel: {"data": {"type": kind, "id": rid}}}}}))
    if "error" not in r:
        attached = count() > before   # Apple's answer is not enough: the draft is read back
        print(f"       éléments dans la demande après : {count()}")
        if attached:
            break

items = call("GET", f"/v1/reviewSubmissions/{sub_id}/items?limit=50").get("data", [])
kinds = [k for it in items for k, v in (it.get("relationships") or {}).items() if k != "reviewSubmission" and (v or {}).get("data")]
print("dans la demande :", ", ".join(f"{it['attributes'].get('state')}" for it in items), "|", ", ".join(kinds) or "(relations non renvoyées)")

if not attached:
    print("\nPAS ENVOYÉ : l'API publique ne prend pas le premier achat dans la demande.")
    if made_here:
        show("demande préparée ici annulée", call("PATCH", f"/v1/reviewSubmissions/{sub_id}", {"data": {
             "type": "reviewSubmissions", "id": sub_id, "attributes": {"canceled": True}}}))
    sys.exit(1)
if not SUBMIT:
    print("\nEssai seul (SUBMIT=0) : la demande contient la version et l'achat, elle n'est pas envoyée.")
    sys.exit(0)

show("ENVOI À LA VÉRIFICATION D'APPLE (version + Foldpad Pro)", call("PATCH", f"/v1/reviewSubmissions/{sub_id}", {"data": {
     "type": "reviewSubmissions", "id": sub_id, "attributes": {"submitted": True}}}))
time.sleep(10)
v = call("GET", f"/v1/appStoreVersions/{version['id']}")["data"]["attributes"]["appStoreState"]
i = call("GET", f"/v2/inAppPurchases/{iap['id']}")["data"]["attributes"]["state"]
line = f"version 1.0 : {v} · Foldpad Pro : {i}"
print(line)
print("::notice::" + line)
