"""PadelUp+ en pause (app de production com.padelup.padelup-new) : l'app est gratuite, plus personne ne doit pouvoir
s'abonner ni être prélevé.

1. Désactive le code d'offre des testeurs (code personnalisé et son offre) : le lien d'échange ne marche plus.
2. Retire de la vente les abonnements du groupe PadelUp+ (plus aucun pays) : plus de nouvel abonné, et Apple ne
   renouvelle plus les abonnements en cours.

Rien n'est supprimé : pour remettre PadelUp+, il suffit de remettre les pays de vente (et de créer un nouveau code).
Réglages dans prod_plus_pause.txt. Sans « action = pause », le script ne fait que lire l'état.
"""
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = "com.padelup.padelup-new"
PRODUCTS = ("padelup.plus.mensuel", "padelup.plus.annuel")
CONF = os.path.join(os.path.dirname(os.path.abspath(__file__)), "prod_plus_pause.txt")

conf = {}
for line in open(CONF, encoding="utf-8"):
    if "=" in line and not line.lstrip().startswith("#"):
        k, v = line.split("=", 1)
        conf[k.strip()] = v.strip()
PAUSE = conf.get("action", "").lower() == "pause"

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
                detail = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in json.loads(text).get("errors", [])) or text[:600]
            except Exception:
                detail = text[:600]
            return {"error": e.code, "detail": detail}


def step(label, result):
    if isinstance(result, dict) and "error" in result:
        problems.append(label)
        print(f"ÉCHEC  {label} -> HTTP {result['error']} {result['detail'][:1200]}")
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


def attrs(x):
    return (x or {}).get("attributes") or {}


def territories(sub_id):
    """Pays où l'abonnement est en vente (None si la lecture échoue)."""
    av = call("GET", f"/v1/subscriptions/{sub_id}/subscriptionAvailability")
    if "error" in av:
        return None if av["error"] != 404 else []
    return [t["id"] for t in get_all(f"/v1/subscriptionAvailabilities/{av['data']['id']}/availableTerritories?limit=200")]


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}").get("data", [])
if not apps:
    print("app introuvable")
    sys.exit(1)
app_id = apps[0]["id"]
print("APP", app_id, attrs(apps[0]).get("name"), "| mode :", "PAUSE" if PAUSE else "lecture seule")

subs = []
for g in get_all(f"/v1/apps/{app_id}/subscriptionGroups?limit=50"):
    for s in get_all(f"/v1/subscriptionGroups/{g['id']}/subscriptions?limit=50"):
        if attrs(s).get("productId") in PRODUCTS:
            subs.append(s)
if len(subs) != len(PRODUCTS):
    print("abonnements trouvés :", [attrs(s).get("productId") for s in subs], "- attendu :", PRODUCTS)
    sys.exit(1)

print("\n— Codes d'offre —")
for s in subs:
    for offer in get_all(f"/v1/subscriptions/{s['id']}/offerCodes?limit=50"):
        oa = attrs(offer)
        print("offre", repr(oa.get("name")), "| active", oa.get("active"), "|", attrs(s).get("productId"))
        for c in get_all(f"/v1/subscriptionOfferCodes/{offer['id']}/customCodes?limit=50"):
            ca = attrs(c)
            print("  code", ca.get("customCode"), "| utilisations", ca.get("numberOfCodes"), "| expire", ca.get("expirationDate"),
                  "| actif", ca.get("active"))
            if PAUSE and ca.get("active"):
                step(f"code {ca.get('customCode')} désactivé", call("PATCH", f"/v1/subscriptionOfferCodeCustomCodes/{c['id']}", {
                    "data": {"type": "subscriptionOfferCodeCustomCodes", "id": c["id"], "attributes": {"active": False}}}))
        if PAUSE and oa.get("active"):
            step(f"offre {oa.get('name')!r} désactivée", call("PATCH", f"/v1/subscriptionOfferCodes/{offer['id']}", {
                "data": {"type": "subscriptionOfferCodes", "id": offer["id"], "attributes": {"active": False}}}))

print("\n— Vente des abonnements —")
for s in subs:
    pid = attrs(s).get("productId")
    before = territories(s["id"])
    print(pid, "| état", attrs(s).get("state"), "| pays de vente :", "?" if before is None else len(before))
    if PAUSE and before != []:
        step(f"{pid} retiré de la vente", call("POST", "/v1/subscriptionAvailabilities", {"data": {
            "type": "subscriptionAvailabilities",
            "attributes": {"availableInNewTerritories": False},
            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": s["id"]}},
                              "availableTerritories": {"data": []}}}}))

if PAUSE:
    time.sleep(5)
    print("\n— État après —")
    for s in subs:
        now = territories(s["id"])
        state = attrs(call("GET", f"/v1/subscriptions/{s['id']}").get("data")).get("state")
        print(attrs(s).get("productId"), "| état", state, "| pays de vente :", "?" if now is None else len(now))
        if now:
            problems.append(f"{attrs(s).get('productId')} encore en vente")
        for offer in get_all(f"/v1/subscriptions/{s['id']}/offerCodes?limit=50"):
            for c in get_all(f"/v1/subscriptionOfferCodes/{offer['id']}/customCodes?limit=50"):
                print("  code", attrs(c).get("customCode"), "| actif", attrs(c).get("active"))
                if attrs(c).get("active"):
                    problems.append(f"code {attrs(c).get('customCode')} encore actif")

if problems:
    print("\nÀ REVOIR :", ", ".join(problems))
    sys.exit(1)
print("\nPADELUP+ EN PAUSE" if PAUSE else "\nLECTURE TERMINÉE")
