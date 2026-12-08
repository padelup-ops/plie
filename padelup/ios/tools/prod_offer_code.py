"""PadelUp+ (app de production com.padelup.padelup-new) : code d'offre « essai gratuit » pour les testeurs.

Crée (ou retrouve) une offre « gratuit pendant 2 semaines » sur l'abonnement mensuel, puis un code personnalisé
utilisable par plusieurs personnes. Rien n'est soumis ni modifié d'autre. Réglages dans prod_offer_code.txt :
code, nombre d'utilisations, durée de validité du code (jours).

Le testeur saisit le code dans l'App Store (ou ouvre le lien d'échange) : PadelUp+ est gratuit 2 semaines, puis
l'abonnement mensuel démarre au prix normal s'il ne l'a pas résilié. Apple ne propose pas 15 jours : les durées
possibles sont 3 jours, 1 semaine, 2 semaines, 1 mois…
"""
import datetime
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.padelup-new"
PRODUCT = "padelup.plus.mensuel"
OFFER_NAME = "Testeurs PadelUp - 2 semaines offertes"
CONF = os.path.join(os.path.dirname(os.path.abspath(__file__)), "prod_offer_code.txt")

conf = {}
for line in open(CONF, encoding="utf-8"):
    if "=" in line and not line.lstrip().startswith("#"):
        k, v = line.split("=", 1)
        conf[k.strip()] = v.strip()
CODE = conf.get("code", "PADELUPTEST").upper()
USES = int(conf.get("utilisations", "100"))
DAYS = int(conf.get("validite_jours", "90"))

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



def show_codes(oc_id):
    for c in get_all(f"/v1/subscriptionOfferCodes/{oc_id}/customCodes?limit=50"):
        a = attrs(c)
        print("CODE", a.get("customCode"), "| utilisations", a.get("numberOfCodes"), "| expire", a.get("expirationDate"),
              "| actif", a.get("active"))


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}").get("data", [])
if not apps:
    print("app introuvable")
    sys.exit(1)
app_id = apps[0]["id"]
print("APP", app_id, attrs(apps[0]).get("name"))

sub = None
for g in get_all(f"/v1/apps/{app_id}/subscriptionGroups?limit=50"):
    for s in get_all(f"/v1/subscriptionGroups/{g['id']}/subscriptions?limit=50"):
        if attrs(s).get("productId") == PRODUCT:
            sub = s
if not sub:
    print("abonnement introuvable :", PRODUCT)
    sys.exit(1)
sub_id = sub["id"]
print("ABONNEMENT", PRODUCT, sub_id, "| état", attrs(sub).get("state"))

# 1. L'offre (gratuit 2 semaines), créée une seule fois.
offer = next((o for o in get_all(f"/v1/subscriptions/{sub_id}/offerCodes?limit=50")
              if attrs(o).get("name") == OFFER_NAME), None)
if offer:
    print("ok     offre déjà là", offer["id"], attrs(offer))
else:
    # Pays où l'abonnement est vendu (avec son prix) : l'offre y est valable.
    prices, included = get_all_with_included(
        f"/v1/subscriptions/{sub_id}/prices?include=territory,subscriptionPricePoint&limit=200")
    territories = sorted({(p.get("relationships") or {}).get("territory", {}).get("data", {}).get("id") for p in prices} - {None})
    points = {}
    for p in prices:
        rel = p.get("relationships") or {}
        t = (rel.get("territory") or {}).get("data", {}).get("id")
        pp = (rel.get("subscriptionPricePoint") or {}).get("data", {}).get("id")
        if t and pp:
            points.setdefault(t, pp)
    print("pays de vente :", len(territories))
    if not territories:
        territories, points = ["FRA"], {}

    def body(with_points):
        inc, refs = [], []
        for i, t in enumerate(territories):
            local = f"${{p{i}}}"
            rel = {"territory": {"data": {"type": "territories", "id": t}}}
            if with_points and t in points:
                rel["subscriptionPricePoint"] = {"data": {"type": "subscriptionPricePoints", "id": points[t]}}
            inc.append({"type": "subscriptionOfferCodePrices", "id": local, "relationships": rel})
            refs.append({"type": "subscriptionOfferCodePrices", "id": local})
        return {"data": {
            "type": "subscriptionOfferCodes",
            "attributes": {"name": OFFER_NAME, "customerEligibilities": ["NEW", "EXPIRED"],
                           "offerEligibility": "REPLACE_INTRO_OFFERS", "offerMode": "FREE_TRIAL",
                           "duration": "TWO_WEEKS", "numberOfPeriods": 1},
            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub_id}},
                              "prices": {"data": refs}}},
            "included": inc}

    r = call("POST", "/v1/subscriptionOfferCodes", body(False))
    if "error" in r:
        print("essai sans prix refusé :", r["detail"][:800])
        r = call("POST", "/v1/subscriptionOfferCodes", body(True))
    offer = step("offre « 2 semaines offertes » créée", r)
    if "error" in offer:
        sys.exit(1)
    offer = offer["data"]

# 2. Le code personnalisé, partagé par les testeurs.
existing = [attrs(c).get("customCode") for c in get_all(f"/v1/subscriptionOfferCodes/{offer['id']}/customCodes?limit=50")]
if CODE in existing:
    print("ok     code déjà là", CODE)
else:
    expires = (datetime.date.today() + datetime.timedelta(days=DAYS)).isoformat()
    step(f"code {CODE} ({USES} utilisations, jusqu'au {expires})", call("POST", "/v1/subscriptionOfferCodeCustomCodes", {"data": {
        "type": "subscriptionOfferCodeCustomCodes",
        "attributes": {"customCode": CODE, "numberOfCodes": USES, "expirationDate": expires},
        "relationships": {"offerCode": {"data": {"type": "subscriptionOfferCodes", "id": offer["id"]}}}}}))

time.sleep(3)
print()
show_codes(offer["id"])
print("LIEN", f"https://apps.apple.com/redeem?ctx=offercodes&id={app_id}&code={CODE}")
if problems:
    print("\nÀ REVOIR :", ", ".join(problems))
    sys.exit(1)
print("\nCODE PRÊT")
