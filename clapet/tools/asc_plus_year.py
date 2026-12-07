"""Foldly+ pour 1 an : crée l'abonnement (groupe « Foldly+ », 1 an, 3,99 €), ses textes, ses prix dans chaque pays, sa
disponibilité et la capture pour la vérification d'Apple. Adapté de vicefold/tools/iap.py.
Peut être relancé sans risque : ce qui existe déjà est conservé et complété. Ne soumet rien à Apple : l'abonnement part
avec la version de l'app (clapet/tools/asc_release.py).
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
BUNDLE = "com.padelup.clapet"
YEAR_EUR = os.environ.get("YEAR_PRICE", "3.99")
SCREENSHOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "review", "plus_year_review.png")
NOTE = ("Foldly+ for 1 year (auto-renewable). It unlocks exactly the same features as the one-time Foldly+ purchase "
        "(com.padelup.clapet.plus): every widget, limit alerts, the full history, themes, the hinge check-up, export. "
        "Open the purchase screen from the Plus button at the top of the main screen: it shows both options (For life, 1 year), "
        "the renewal terms, Terms of Use, Privacy Policy and Restore. Counting itself stays free.")
SUBS = [
    {"id": "com.padelup.clapet.plus.year", "name": "Foldly+ 1 year", "period": "ONE_YEAR", "price": YEAR_EUR, "level": 1,
     "locales": {"en-US": ("Foldly+, 1 year", "Every widget, limit alerts, full history"),
                 "fr-FR": ("Foldly+, 1 an", "Tous les widgets, alertes, tout l'historique")}},
]
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
problems = []


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            detail = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in json.loads(text).get("errors", []))
        except Exception:
            detail = text[:400]
        return {"error": e.code, "detail": detail}


def step(label, result):
    if isinstance(result, dict) and "error" in result:
        problems.append(label)
        print(f"ÉCHEC  {label} -> HTTP {result['error']} {result['detail']}")
    else:
        print(f"ok     {label}")
    return result


def get_all(path):
    out, url = [], path
    while url:
        page = call("GET", url)
        if "error" in page:
            print("lecture impossible", url, page)
            return out
        out += page.get("data", [])
        nxt = page.get("links", {}).get("next")
        url = nxt.replace(API, "") if nxt else None
    return out




apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}")
if not apps.get("data"):
    print("app introuvable", apps)
    sys.exit(1)
app_id = apps["data"][0]["id"]
print("APP_ID", app_id)
territories = [t["id"] for t in get_all("/v1/territories?limit=200")]


def upload_shot(kind_path, rel_type, rel_id, rel_key):
    if not os.path.exists(SCREENSHOT):
        print("       pas de capture pour la vérification :", SCREENSHOT)
        return
    data = open(SCREENSHOT, "rb").read()
    r = step("réservation de la capture", call("POST", "/v1/subscriptionAppStoreReviewScreenshots", {"data": {
        "type": "subscriptionAppStoreReviewScreenshots", "attributes": {"fileName": "plus_year_review.png", "fileSize": len(data)},
        "relationships": {"subscription": {"data": {"type": "subscriptions", "id": rel_id}}}}}))
    if "data" in r:
        sid = r["data"]["id"]
        for op in r["data"]["attributes"].get("uploadOperations", []):
            req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                         headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
            urllib.request.urlopen(req).read()
        step("capture envoyée", call("PATCH", f"/v1/subscriptionAppStoreReviewScreenshots/{sid}", {"data": {
            "type": "subscriptionAppStoreReviewScreenshots", "id": sid,
            "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}}))

groups = get_all(f"/v1/apps/{app_id}/subscriptionGroups?limit=50")
group = next((g for g in groups if g["attributes"].get("referenceName") == "Foldly+"), None)
if not group:
    r = step("groupe d'abonnements", call("POST", "/v1/subscriptionGroups", {"data": {"type": "subscriptionGroups",
        "attributes": {"referenceName": "Foldly+"}, "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
    group = r.get("data")
if group:
    gid = group["id"]
    glocs = {l["attributes"]["locale"]: l for l in get_all(f"/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations")}
    for locale, name in (("en-US", "Foldly+"), ("fr-FR", "Foldly+")):
        if locale not in glocs:
            step(f"nom du groupe {locale}", call("POST", "/v1/subscriptionGroupLocalizations", {"data": {"type": "subscriptionGroupLocalizations",
                 "attributes": {"locale": locale, "name": name}, "relationships": {"subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": gid}}}}}))
    existing_subs = get_all(f"/v1/subscriptionGroups/{gid}/subscriptions?limit=50")
    for sub in SUBS:
        print("\n==", sub["id"])
        cur = next((x for x in existing_subs if x["attributes"].get("productId") == sub["id"]), None)
        if not cur:
            r = step("abonnement " + sub["id"], call("POST", "/v1/subscriptions", {"data": {"type": "subscriptions",
                "attributes": {"name": sub["name"], "productId": sub["id"], "subscriptionPeriod": sub["period"], "familySharable": False,
                               "reviewNote": NOTE, "groupLevel": sub["level"]},
                "relationships": {"group": {"data": {"type": "subscriptionGroups", "id": gid}}}}}))
            cur = r.get("data")
        if not cur:
            continue
        sid = cur["id"]
        slocs = {l["attributes"]["locale"]: l for l in get_all(f"/v1/subscriptions/{sid}/subscriptionLocalizations")}
        for locale, (name, desc) in sub["locales"].items():
            assert len(desc) <= 55 and len(name) <= 30, (name, desc)
            if locale in slocs:
                step(f"textes {locale}", call("PATCH", f"/v1/subscriptionLocalizations/{slocs[locale]['id']}", {"data": {
                     "type": "subscriptionLocalizations", "id": slocs[locale]["id"], "attributes": {"name": name, "description": desc}}}))
            else:
                step(f"textes {locale}", call("POST", "/v1/subscriptionLocalizations", {"data": {"type": "subscriptionLocalizations",
                     "attributes": {"locale": locale, "name": name, "description": desc},
                     "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}}))
        have_prices = get_all(f"/v1/subscriptions/{sid}/prices?limit=200")
        if have_prices:
            print(f"ok     prix déjà posés ({len(have_prices)} pays)")
        else:
            pts = get_all(f"/v1/subscriptions/{sid}/pricePoints?filter[territory]=FRA&limit=200")
            base = next((p for p in pts if abs(float(p["attributes"].get("customerPrice") or 0) - float(sub["price"])) < 0.001), None)
            if not base:
                problems.append("prix " + sub["id"]); print("ÉCHEC  palier introuvable :", sub["price"])
            else:
                eq = [base] + get_all(f"/v1/subscriptionPricePoints/{base['id']}/equalizations?limit=200&include=territory")
                ok = 0
                first_err = None
                for p in eq:
                    terr = (p.get("relationships", {}).get("territory", {}).get("data") or {}).get("id")
                    if not terr:
                        # L'identifiant du palier contient le pays (base64 JSON avec « t »).
                        try:
                            import base64
                            raw = p["id"] + "=" * (-len(p["id"]) % 4)
                            terr = json.loads(base64.urlsafe_b64decode(raw)).get("t")
                        except Exception:
                            terr = None
                    terr = terr or "FRA"
                    r = call("POST", "/v1/subscriptionPrices", {"data": {"type": "subscriptionPrices",
                        "attributes": {"startDate": None, "preserveCurrentPrice": False},
                        "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}},
                                          "subscriptionPricePoint": {"data": {"type": "subscriptionPricePoints", "id": p["id"]}},
                                          "territory": {"data": {"type": "territories", "id": terr}}}}})
                    if "error" in r and first_err is None:
                        first_err = f"{terr}: {r.get('detail', '')[:300]}"
                    ok += 0 if "error" in r else 1
                print(f"ok     prix {sub['price']} € posé dans {ok} pays sur {len(eq)}" + (f" (1re erreur : {first_err})" if first_err else ""))
        step(f"disponibilité ({len(territories)} pays)", call("POST", "/v1/subscriptionAvailabilities", {"data": {
            "type": "subscriptionAvailabilities", "attributes": {"availableInNewTerritories": True},
            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}},
                              "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}}))
        shot = call("GET", f"/v1/subscriptions/{sid}/appStoreReviewScreenshot")
        if (shot.get("data") or {}).get("attributes", {}).get("assetDeliveryState", {}).get("state") in ("COMPLETE", "UPLOAD_COMPLETE"):
            print("ok     capture déjà envoyée")
        else:
            upload_shot(None, None, sid, None)
        a = call("GET", f"/v1/subscriptions/{sid}").get("data", {}).get("attributes", {})
        print("abonnement", a.get("productId"), "| état", a.get("state"))

print("\nABONNEMENT PRÊT" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
