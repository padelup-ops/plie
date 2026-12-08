"""PADELUP (FR), app de production (com.padelup.padelup-new) : l'abonnement PadelUp+ sur App Store Connect.

Peut être relancé sans risque : ce qui existe est gardé et complété. Ne soumet rien à Apple (tools/asc_send.py le fait).
- groupe « PadelUp+ » et deux abonnements renouvelables : padelup.plus.mensuel (1 mois, 4,99 €) et
  padelup.plus.annuel (1 an, 39,99 €), prix de la France repris dans tous les pays (équivalents d'Apple) ;
- textes fr-FR et en-US, disponibilité dans tous les pays, note et capture pour la vérification d'Apple ;
- notifications serveur v2 (production et sandbox) vers le serveur PadelUp ;
- STEP=soumettre : prépare aussi la version VERSION (sortie automatique après accord) avec les détails pour la
  vérification (contact, compte de démo, note) repris de la version en vente.
"""
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.padelup-new"
STEP = os.environ.get("STEP", "abonnements").strip()
VERSION = os.environ.get("VERSION", "1.0.8").strip()
NOTIFY_URL = "https://api.padel-up.io/api/store/apple/notifications/"
SCREENSHOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "store", "plus-review.png")
GROUP = {"reference": "PadelUp+", "locales": {"fr-FR": "PadelUp+", "en-US": "PadelUp+"}}
REVIEW_NOTE = ("PadelUp+ unlocks unlimited auto-booking (the app watches the player's clubs for free courts and prepares "
               "the booking up to payment). Every account gets 3 free auto-bookings; everything else stays free. "
               "Sign in with the demo account, then Profile > PadelUp+. Purchases are verified by our server with "
               "Apple's App Store Server Library.")
SUBSCRIPTIONS = [
    {"id": "padelup.plus.annuel", "name": "PadelUp+ annuel", "period": "ONE_YEAR", "price": "39.99",
     "locales": {"fr-FR": ("PadelUp+ à l'année", "La réservation auto sans limite, toute l'année"),
                 "en-US": ("PadelUp+ Yearly", "Unlimited auto-booking, billed yearly")}},
    {"id": "padelup.plus.mensuel", "name": "PadelUp+ mensuel", "period": "ONE_MONTH", "price": "4.99",
     "locales": {"fr-FR": ("PadelUp+ au mois", "La réservation auto sans limite, chaque mois"),
                 "en-US": ("PadelUp+ Monthly", "Unlimited auto-booking, billed monthly")}},
]

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
problems = []


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req) as r:
                raw = r.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:
            text = e.read().decode(errors="replace")
            if e.code == 429 and attempt < 3:
                time.sleep(20)
                continue
            try:
                parts = []
                for x in json.loads(text).get("errors", []):
                    parts.append(f"{x.get('code')}: {x.get('detail')}")
                    for where, subs in ((x.get("meta") or {}).get("associatedErrors") or {}).items():
                        for one in subs:
                            parts.append(f"[{where}] {one.get('code')}: {one.get('detail')}")
                detail = "; ".join(parts) or text[:600]
            except Exception:
                detail = text[:600]
            return {"error": e.code, "detail": detail}


def step(label, result, tolerate=()):
    if isinstance(result, dict) and "error" in result:
        if any(t in result["detail"] for t in tolerate):
            print(f"ok     {label} (déjà fait)")
            return result
        problems.append(label)
        print(f"ÉCHEC  {label} -> HTTP {result['error']} {result['detail'][:1500]}")
    else:
        print(f"ok     {label}")
    return result


def get_all(path):
    out, url = [], path
    while url:
        page = call("GET", url)
        if "error" in page:
            print("lecture impossible", url.split("?")[0], page.get("detail", "")[:300])
            return out
        out += page.get("data", [])
        nxt = (page.get("links") or {}).get("next")
        url = nxt.replace(API, "") if nxt else None
    return out


def get_all_with_included(path):
    data, included, url = [], [], path
    while url:
        page = call("GET", url)
        if "error" in page:
            print("lecture impossible", url.split("?")[0], page.get("detail", "")[:300])
            break
        data += page.get("data", [])
        included += page.get("included", [])
        nxt = (page.get("links") or {}).get("next")
        url = nxt.replace(API, "") if nxt else None
    return data, included


def attrs(x):
    return (x or {}).get("attributes") or {}


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}").get("data", [])
if not apps:
    print("app introuvable")
    sys.exit(1)
app_id = apps[0]["id"]
print("APP", app_id, attrs(apps[0]).get("name"), "| étape", STEP)

# 1. Notifications serveur d'Apple (renouvellement, expiration, remboursement) vers le serveur PadelUp.
a = attrs(apps[0])
if a.get("subscriptionStatusUrl") == NOTIFY_URL and a.get("subscriptionStatusUrlForSandbox") == NOTIFY_URL \
        and a.get("subscriptionStatusUrlVersion") == "V2" and a.get("subscriptionStatusUrlVersionForSandbox") == "V2":
    print("ok     notifications serveur déjà réglées")
else:
    step("notifications serveur v2 (production et sandbox)", call("PATCH", f"/v1/apps/{app_id}", {"data": {
        "type": "apps", "id": app_id, "attributes": {
            "subscriptionStatusUrl": NOTIFY_URL, "subscriptionStatusUrlVersion": "V2",
            "subscriptionStatusUrlForSandbox": NOTIFY_URL, "subscriptionStatusUrlVersionForSandbox": "V2"}}}))

# 2. Groupe d'abonnements.
groups = get_all(f"/v1/apps/{app_id}/subscriptionGroups?limit=50")
group = next((g for g in groups if attrs(g).get("referenceName") == GROUP["reference"]), None)
if group:
    print("ok     groupe déjà créé")
else:
    r = step("groupe PadelUp+", call("POST", "/v1/subscriptionGroups", {"data": {
        "type": "subscriptionGroups", "attributes": {"referenceName": GROUP["reference"]},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
    if "error" in r:
        sys.exit(1)
    group = r["data"]
gid = group["id"]
glocs = {attrs(l).get("locale"): l for l in get_all(f"/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations?limit=50")}
for locale, name in GROUP["locales"].items():
    if locale in glocs:
        print(f"ok     nom du groupe {locale} déjà là ({attrs(glocs[locale]).get('state')})")
    else:
        step(f"nom du groupe {locale}", call("POST", "/v1/subscriptionGroupLocalizations", {"data": {
            "type": "subscriptionGroupLocalizations", "attributes": {"locale": locale, "name": name},
            "relationships": {"subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": gid}}}}}))

territories = [t["id"] for t in get_all("/v1/territories?limit=200")]
existing_subs = get_all(f"/v1/subscriptionGroups/{gid}/subscriptions?limit=50")
shot_bytes = open(SCREENSHOT, "rb").read() if os.path.exists(SCREENSHOT) else None

for prod in SUBSCRIPTIONS:
    pid = prod["id"]
    print("\n==", pid)
    sub = next((s for s in existing_subs if attrs(s).get("productId") == pid), None)
    if sub:
        print("ok     abonnement déjà créé, état", attrs(sub).get("state"))
    else:
        r = step("création de l'abonnement", call("POST", "/v1/subscriptions", {"data": {
            "type": "subscriptions",
            "attributes": {"name": prod["name"], "productId": pid, "subscriptionPeriod": prod["period"],
                           "familySharable": False, "reviewNote": REVIEW_NOTE},
            "relationships": {"group": {"data": {"type": "subscriptionGroups", "id": gid}}}}}))
        if "error" in r:
            continue
        sub = r["data"]
    sid = sub["id"]
    if (attrs(sub).get("reviewNote") or "") != REVIEW_NOTE and sub in existing_subs:
        step("note pour la vérification", call("PATCH", f"/v1/subscriptions/{sid}", {"data": {
            "type": "subscriptions", "id": sid, "attributes": {"reviewNote": REVIEW_NOTE}}}))

    # Textes
    locs = {attrs(l).get("locale"): l for l in get_all(f"/v1/subscriptions/{sid}/subscriptionLocalizations?limit=50")}
    for locale, (name, desc) in prod["locales"].items():
        assert len(name) <= 30 and len(desc) <= 55, (name, desc)
        if locale in locs:
            l = locs[locale]
            if attrs(l).get("name") == name and attrs(l).get("description") == desc:
                print(f"ok     textes {locale} déjà là")
            else:
                step(f"textes {locale}", call("PATCH", f"/v1/subscriptionLocalizations/{l['id']}", {"data": {
                    "type": "subscriptionLocalizations", "id": l["id"], "attributes": {"name": name, "description": desc}}}))
        else:
            step(f"textes {locale}", call("POST", "/v1/subscriptionLocalizations", {"data": {
                "type": "subscriptionLocalizations", "attributes": {"locale": locale, "name": name, "description": desc},
                "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}}))

    # Disponibilité
    avail = call("GET", f"/v1/subscriptions/{sid}/subscriptionAvailability")
    if isinstance(avail, dict) and avail.get("data"):
        print("ok     disponibilité déjà réglée")
    else:
        step(f"disponibilité ({len(territories)} pays)", call("POST", "/v1/subscriptionAvailabilities", {"data": {
            "type": "subscriptionAvailabilities", "attributes": {"availableInNewTerritories": True},
            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}},
                              "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}}))

    # Prix : la France d'abord, puis les équivalents d'Apple pour les autres pays.
    prices, inc = get_all_with_included(f"/v1/subscriptions/{sid}/prices?include=territory&limit=200")
    priced = {((p.get("relationships") or {}).get("territory") or {}).get("data", {}).get("id") for p in prices}
    priced.discard(None)
    points = get_all(f"/v1/subscriptions/{sid}/pricePoints?filter[territory]=FRA&limit=200")
    point = next((p for p in points if abs(float(attrs(p).get("customerPrice") or 0) - float(prod["price"])) < 0.001), None)
    if not point:
        problems.append("prix " + pid)
        print("ÉCHEC  palier introuvable en France :", prod["price"])
        continue
    todo = [("FRA", point["id"])]
    eq, eq_inc = get_all_with_included(f"/v1/subscriptionPricePoints/{point['id']}/equalizations?include=territory&limit=200")
    for p in eq:
        terr = ((p.get("relationships") or {}).get("territory") or {}).get("data", {}).get("id")
        if terr:
            todo.append((terr, p["id"]))
    missing = [(t, ppid) for t, ppid in todo if t not in priced]
    print(f"       prix : {len(priced)} pays déjà réglés, {len(missing)} à régler (base France {prod['price']} €)")
    failed = []
    for terr, ppid in missing:
        r = call("POST", "/v1/subscriptionPrices", {"data": {
            "type": "subscriptionPrices", "attributes": {"startDate": None, "preserveCurrentPrice": False},
            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}},
                              "subscriptionPricePoint": {"data": {"type": "subscriptionPricePoints", "id": ppid}},
                              "territory": {"data": {"type": "territories", "id": terr}}}}})
        if isinstance(r, dict) and "error" in r:
            failed.append((terr, r["detail"][:200]))
    if failed:
        print(f"       {len(failed)} pays refusés, par exemple :", failed[:3])
        if any(t == "FRA" for t, _ in failed):
            problems.append("prix France " + pid)
    else:
        print(f"ok     prix {prod['price']} € (France) et équivalents ({len(missing)} pays ajoutés)")

    # Capture pour la vérification d'Apple (écran PadelUp+)
    if shot_bytes:
        shot = call("GET", f"/v1/subscriptions/{sid}/appStoreReviewScreenshot")
        state = (attrs(shot.get("data")).get("assetDeliveryState") or {}).get("state") if isinstance(shot, dict) else None
        if state in ("COMPLETE", "UPLOAD_COMPLETE"):
            print("ok     capture déjà envoyée")
        else:
            if isinstance(shot, dict) and shot.get("data"):
                call("DELETE", f"/v1/subscriptionAppStoreReviewScreenshots/{shot['data']['id']}")
            r = step("réservation de la capture", call("POST", "/v1/subscriptionAppStoreReviewScreenshots", {"data": {
                "type": "subscriptionAppStoreReviewScreenshots",
                "attributes": {"fileName": "padelup-plus.png", "fileSize": len(shot_bytes)},
                "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}}))
            if "data" in r:
                shot_id = r["data"]["id"]
                for op in attrs(r["data"]).get("uploadOperations", []):
                    req = urllib.request.Request(op["url"], data=shot_bytes[op["offset"]:op["offset"] + op["length"]],
                                                 method=op["method"],
                                                 headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
                    urllib.request.urlopen(req).read()
                step("capture envoyée", call("PATCH", f"/v1/subscriptionAppStoreReviewScreenshots/{shot_id}", {"data": {
                    "type": "subscriptionAppStoreReviewScreenshots", "id": shot_id,
                    "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(shot_bytes).hexdigest()}}}))
    else:
        print("       pas encore de capture pour la vérification :", os.path.basename(SCREENSHOT))

time.sleep(3)
print()
for s in get_all(f"/v1/subscriptionGroups/{gid}/subscriptions?limit=50"):
    print("ABONNEMENT", attrs(s).get("productId"), "|", attrs(s).get("subscriptionPeriod"), "| état", attrs(s).get("state"))

# 3. STEP=soumettre : la version à envoyer, avec les détails pour la vérification repris de la version en vente.
if STEP == "soumettre":
    print(f"\n== version {VERSION}")
    allv = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])
    version = next((v for v in allv if attrs(v).get("versionString") == VERSION), None)
    if version:
        print("ok     version déjà là", attrs(version).get("appStoreState"))
    else:
        r = step(f"version {VERSION} créée (sortie automatique après accord)", call("POST", "/v1/appStoreVersions", {"data": {
            "type": "appStoreVersions",
            "attributes": {"platform": "IOS", "versionString": VERSION, "releaseType": "AFTER_APPROVAL"},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
        if "error" in r:
            sys.exit(1)
        version = r["data"]
    vid = version["id"]
    det = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
    live = next((v for v in allv if attrs(v).get("appStoreState") == "READY_FOR_SALE"), None)
    src = call("GET", f"/v1/appStoreVersions/{live['id']}/appStoreReviewDetail").get("data") if live else None
    keys = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail", "demoAccountName",
            "demoAccountPassword", "demoAccountRequired", "notes")
    if det and attrs(det).get("contactEmail") and attrs(det).get("demoAccountName"):
        print("ok     détails pour la vérification déjà là")
    elif src:
        copy = {k: attrs(src).get(k) for k in keys if attrs(src).get(k) is not None}
        if det:
            step("détails pour la vérification repris de la version en vente", call("PATCH", f"/v1/appStoreReviewDetails/{det['id']}", {"data": {
                "type": "appStoreReviewDetails", "id": det["id"], "attributes": copy}}))
        else:
            step("détails pour la vérification repris de la version en vente", call("POST", "/v1/appStoreReviewDetails", {"data": {
                "type": "appStoreReviewDetails", "attributes": copy,
                "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))
    else:
        problems.append("détails pour la vérification")
        print("ÉCHEC  pas de détails à reprendre")

if problems:
    print("\nÀ REVOIR :", ", ".join(problems))
    sys.exit(1)
print("\nABONNEMENTS PRÊTS" + (f" ET VERSION {VERSION} PRÉPARÉE" if STEP == "soumettre" else ""))
