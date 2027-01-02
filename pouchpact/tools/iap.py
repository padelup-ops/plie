"""POUCHPACT : met en place sur App Store Connect les deux abonnements de PouchPact Premium (à l'année, au mois) :
leur groupe, leurs textes, leur prix aux États-Unis et son équivalent partout ailleurs, les pays de vente, l'essai
gratuit, et la capture demandée par la vérification d'Apple.

Peut être relancé sans risque : ce qui existe déjà (créé à la main ou par l'outil) est gardé et complété.
Ne soumet rien à Apple.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY. L'identifiant vient de pouchpact/project.yml (APP_BUNDLE_ID) :
les produits s'appellent <identifiant>.premium.yearly et <identifiant>.premium.monthly, comme dans Shop.swift.
  MODE         check (par défaut : lit et dit ce qui manque, ne change rien) ou apply (crée ce qui manque)
  TRIAL        durée de l'essai gratuit : THREE_DAYS par défaut (ONE_WEEK, TWO_WEEKS, ONE_MONTH… ; NONE pour aucun)
  TRIAL_ON     les formules qui portent l'essai : yearly (par défaut, l'année seulement) ou both
  REPLACE_TRIAL  yes : un essai déjà en place d'une autre durée est remplacé (sinon il est laissé et signalé)
  DROP_EMPTY_GROUP  le nom d'un groupe d'abonnements vide à supprimer (un groupe créé en trop), rien par défaut
  YEAR_PRICE   prix de l'année en dollars (39.99)
  MONTH_PRICE  prix du mois en dollars (9.99)
Un prix déjà posé n'est jamais remplacé, un essai seulement sur demande : le rapport dit ce qui diffère.
"""
import base64
import hashlib
import json
import os
import pathlib
import re
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
HERE = pathlib.Path(__file__).resolve().parent
APPLY = os.environ.get("MODE", "check").strip() == "apply"
TRIAL = (os.environ.get("TRIAL") or "THREE_DAYS").strip()
TRIAL_ON = (os.environ.get("TRIAL_ON") or "yearly").strip()
REPLACE_TRIAL = (os.environ.get("REPLACE_TRIAL") or "").strip().lower() in ("yes", "true", "1")
DROP = (os.environ.get("DROP_EMPTY_GROUP") or "").strip()
YEAR = (os.environ.get("YEAR_PRICE") or "39.99").strip()
MONTH = (os.environ.get("MONTH_PRICE") or "9.99").strip()
WHERE = "USA"
SCREENSHOT = HERE.parent / "store" / "iap-review.png"

project = (HERE.parent / "project.yml").read_text()
BUNDLE = re.search(r"^\s*APP_BUNDLE_ID:\s*(\S+)", project, re.M).group(1)
NAME = re.search(r"^\s*APP_DISPLAY_NAME:\s*(.+?)\s*$", project, re.M).group(1).strip('"')
GROUP = NAME + " Premium"
NOTE = (f"{GROUP} unlocks: inviting a partner to a duo pact (joining stays free), a custom taper plan, starting a new "
        "savings goal after a finished one, full stats with the last 4 weeks, and the Lock Screen and wide Home Screen "
        f"widgets. Open the app, finish the short setup, tap \"My pact\" at the bottom left, then \"{GROUP}\": the sheet "
        "shows both plans, the free trial, the renewal terms, Restore purchases, Terms of Use and Privacy. "
        "No account is needed.")
SUBS = [
    {"id": BUNDLE + ".premium.yearly", "name": GROUP + " Yearly", "period": "ONE_YEAR", "price": YEAR, "level": 1, "trial": True,
     "locales": {"en-US": (GROUP + " Yearly", "Duo invites, custom plan, full stats, more widgets")}},
    {"id": BUNDLE + ".premium.monthly", "name": GROUP + " Monthly", "period": "ONE_MONTH", "price": MONTH, "level": 2,
     "trial": TRIAL_ON == "both",
     "locales": {"en-US": (GROUP + " Monthly", "Duo invites, custom plan, full stats, more widgets")}},
]
problems, todo = [], []


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(path if path.startswith("http") else API + path, method=method,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            detail = " | ".join(f"{x.get('code')}: {x.get('detail')}" for x in json.loads(text).get("errors", []))[:500]
        except Exception:
            detail = text[:400]
        return {"error": e.code, "detail": detail}
    except Exception as e:  # réseau
        return {"error": "réseau", "detail": str(e)[:200]}


def pages(url):
    """Toutes les pages d'une liste."""
    out = []
    while url:
        page = call("GET", url)
        if "error" in page:
            print("ÉCHEC   lecture", url.split("?")[0], "->", page["error"], page["detail"])
            problems.append("lecture " + url.split("?")[0])
            break
        out += page.get("data", [])
        url = page.get("links", {}).get("next")
    return out


def change(label, method, path, body):
    """Une écriture : faite en mode apply, seulement annoncée en mode check."""
    if not APPLY:
        print("à faire", label)
        todo.append(label)
        return {}
    r = call(method, path, body)
    if "error" in r:
        problems.append(label)
        print("ÉCHEC  ", label, "->", r["error"], r["detail"])
    else:
        print("ok     ", label)
    return r


def territory_of(point):
    t = ((point.get("relationships") or {}).get("territory") or {}).get("data")
    if t:
        return t["id"]
    try:  # l'identifiant d'un palier de prix contient son pays
        raw = point["id"] + "=" * (-len(point["id"]) % 4)
        return json.loads(base64.urlsafe_b64decode(raw)).get("t")
    except Exception:
        return None


def price_points(sid, price):
    """Le palier de prix d'Apple qui vaut ce prix aux États-Unis, et son équivalent dans chaque autre pays."""
    base = next((p for p in pages(f"/v1/subscriptions/{sid}/pricePoints?filter[territory]={WHERE}&limit=200")
                 if abs(float(p["attributes"].get("customerPrice") or -1) - float(price)) < 0.001), None)
    if not base:
        return {}
    points = {WHERE: base["id"]}
    for q in pages(f"/v1/subscriptionPricePoints/{base['id']}/equalizations?include=territory&limit=200"):
        if territory_of(q) and territory_of(q) not in points:
            points[territory_of(q)] = q["id"]
    return points


def upload_shot(sid):
    data = SCREENSHOT.read_bytes()
    r = call("POST", "/v1/subscriptionAppStoreReviewScreenshots", {"data": {
        "type": "subscriptionAppStoreReviewScreenshots", "attributes": {"fileName": SCREENSHOT.name, "fileSize": len(data)},
        "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}})
    if "error" in r:
        return r
    shot = r["data"]["id"]
    for op in r["data"]["attributes"].get("uploadOperations", []):
        req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                     headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
        urllib.request.urlopen(req, timeout=120).read()
    return call("PATCH", f"/v1/subscriptionAppStoreReviewScreenshots/{shot}", {"data": {
        "type": "subscriptionAppStoreReviewScreenshots", "id": shot,
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})


print("MODE", "apply" if APPLY else "check", "| essai", TRIAL, "sur", "les deux formules" if TRIAL_ON == "both" else "l'année",
      "(remplace un essai différent)" if REPLACE_TRIAL else "", "| année", YEAR, "$ | mois", MONTH, "$")
# Le filtre d'Apple rend aussi les fiches dont l'identifiant commence pareil : seule la fiche exacte est la bonne.
apps = [a for a in call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}&limit=200").get("data", []) if a["attributes"].get("bundleId") == BUNDLE]
if not apps:
    print("ÉCHEC   fiche introuvable pour", BUNDLE)
    sys.exit(1)
app_id = apps[0]["id"]
print("APP    ", app_id, "|", apps[0]["attributes"].get("name"))
territories = [t["id"] for t in pages("/v1/territories?limit=200")]

# ---------------------------------------------------------------- le groupe
groups = pages(f"/v1/apps/{app_id}/subscriptionGroups?limit=50")
inside = {g["id"]: pages(f"/v1/subscriptionGroups/{g['id']}/subscriptions?limit=50") for g in groups}
for g in groups:
    print("GROUPE ", g["attributes"].get("referenceName"), "|",
          ", ".join(f"{x['attributes'].get('productId')} ({x['attributes'].get('state')})" for x in inside[g["id"]]) or "vide")
# Les identifiants sont peut-être déjà pris par un achat intégré d'une autre sorte : le dire plutôt que buter dessus.
for x in pages(f"/v1/apps/{app_id}/inAppPurchasesV2?limit=200"):
    print("ACHAT  ", x["attributes"].get("productId"), "|", x["attributes"].get("inAppPurchaseType"), "|", x["attributes"].get("state"))
    if x["attributes"].get("productId") in {w["id"] for w in SUBS}:
        problems.append(x["attributes"]["productId"] + " existe déjà comme achat intégré qui n'est pas un abonnement")
# Le groupe est celui qui porte déjà nos produits, quel que soit son nom ; sinon celui du dépôt.
group = next((g for g in groups if {w["id"] for w in SUBS} & {x["attributes"].get("productId") for x in inside[g["id"]]}), None) \
    or next((g for g in groups if g["attributes"].get("referenceName") == GROUP), None)
# Un groupe créé en trop, nommé à la main : supprimé seulement s'il est vide et que ce n'est pas celui des produits.
for g in groups:
    if DROP and g["attributes"].get("referenceName") == DROP:
        if inside[g["id"]] or (group and g["id"] == group["id"]):
            print(f"laissé  groupe « {DROP} » : il n'est pas vide")
        else:
            change(f"groupe vide « {DROP} » supprimé", "DELETE", f"/v1/subscriptionGroups/{g['id']}", None)
if group:
    print("ok      groupe d'abonnements", group["attributes"].get("referenceName"))
else:
    group = change(f"groupe d'abonnements « {GROUP} » créé", "POST", "/v1/subscriptionGroups", {"data": {
        "type": "subscriptionGroups", "attributes": {"referenceName": GROUP},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}).get("data")
subs = []
if group:
    gid = group["id"]
    if any(l["attributes"].get("locale") == "en-US" for l in pages(f"/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations?limit=200")):
        print("ok      nom du groupe en-US")
    else:
        change("nom du groupe en-US", "POST", "/v1/subscriptionGroupLocalizations", {"data": {
            "type": "subscriptionGroupLocalizations", "attributes": {"locale": "en-US", "name": GROUP},
            "relationships": {"subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": gid}}}}})
    subs = inside.get(gid) or pages(f"/v1/subscriptionGroups/{gid}/subscriptions?limit=50")

# ---------------------------------------------------------------- les deux abonnements
for wanted in SUBS:
    print("\n==", wanted["id"])
    sub = next((x for x in subs if x["attributes"].get("productId") == wanted["id"]), None)
    if sub:
        at = sub["attributes"]
        print("ok      abonnement déjà là |", at.get("state"), "|", at.get("subscriptionPeriod"), "| rang", at.get("groupLevel"), "|", at.get("name"))
        if at.get("subscriptionPeriod") != wanted["period"]:
            problems.append(f"durée de {wanted['id']} : {at.get('subscriptionPeriod')} au lieu de {wanted['period']}")
    elif group:
        sub = change("abonnement créé", "POST", "/v1/subscriptions", {"data": {"type": "subscriptions", "attributes": {
            "name": wanted["name"], "productId": wanted["id"], "subscriptionPeriod": wanted["period"],
            "groupLevel": wanted["level"], "familySharable": False, "reviewNote": NOTE},
            "relationships": {"group": {"data": {"type": "subscriptionGroups", "id": group["id"]}}}}}).get("data")
    else:
        print("à faire abonnement (après le groupe)")
    if not sub:
        continue
    sid = sub["id"]

    # Les textes montrés sur l'App Store et dans la feuille d'achat.
    have = {l["attributes"]["locale"]: l for l in pages(f"/v1/subscriptions/{sid}/subscriptionLocalizations?limit=200")}
    for locale, (title, description) in wanted["locales"].items():
        assert len(title) <= 30 and len(description) <= 55, (title, description)
        if locale not in have:
            change(f"textes {locale}", "POST", "/v1/subscriptionLocalizations", {"data": {"type": "subscriptionLocalizations",
                   "attributes": {"locale": locale, "name": title, "description": description},
                   "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}}}}})
        elif (have[locale]["attributes"].get("name"), have[locale]["attributes"].get("description")) != (title, description):
            print(f"laissé  textes {locale} : déjà saisis, différents du dépôt")
        else:
            print(f"ok      textes {locale}")

    # Les pays de vente : tous, et les nouveaux quand Apple en ajoute.
    if call("GET", f"/v1/subscriptions/{sid}/subscriptionAvailability").get("data"):
        print("ok      pays de vente déjà choisis")
    else:
        change(f"vendu dans {len(territories)} pays, nouveaux pays inclus", "POST", "/v1/subscriptionAvailabilities", {"data": {
            "type": "subscriptionAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
                "subscription": {"data": {"type": "subscriptions", "id": sid}},
                "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories]}}}})

    # Le prix : celui des États-Unis, converti par Apple dans la monnaie de chaque pays.
    prices = call("GET", f"/v1/subscriptions/{sid}/prices?filter[territory]={WHERE}&include=subscriptionPricePoint&limit=10")
    now_usd = [i["attributes"].get("customerPrice") for i in prices.get("included", []) if i["type"] == "subscriptionPricePoints"]
    if prices.get("data"):
        same = any(abs(float(p or -1) - float(wanted["price"])) < 0.001 for p in now_usd)
        print("ok      prix déjà posé :" if same else "laissé  prix déjà posé, différent du dépôt :", ", ".join(map(str, now_usd)) or "?", "$",
              "" if same else f"(voulu {wanted['price']} $)")
        if not same:
            problems.append(f"prix de {wanted['id']} différent")
    else:
        points = price_points(sid, wanted["price"])
        if not points:
            problems.append("prix " + wanted["id"])
            print("ÉCHEC   aucun palier de prix à", wanted["price"], "$ aux États-Unis")
        elif not APPLY:
            print(f"à faire prix {wanted['price']} $ et son équivalent dans {len(points) - 1} autres pays")
            todo.append("prix " + wanted["id"])
        else:
            failed = []
            for t, point in points.items():
                r = call("POST", "/v1/subscriptionPrices", {"data": {"type": "subscriptionPrices",
                    "attributes": {"startDate": None, "preserveCurrentPrice": False},
                    "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}},
                                      "subscriptionPricePoint": {"data": {"type": "subscriptionPricePoints", "id": point}},
                                      "territory": {"data": {"type": "territories", "id": t}}}}})
                if "error" in r:
                    failed.append(t)
                    if len(failed) <= 2:
                        print("ÉCHEC   prix", t, "->", r["error"], r["detail"][:200])
            print(f"ok      prix {wanted['price']} $ posé dans {len(points) - len(failed)} pays sur {len(points)}")
            if WHERE in failed or len(failed) > len(points) // 2:
                problems.append("prix " + wanted["id"])

    # L'essai gratuit, pays par pays.
    offers = pages(f"/v1/subscriptions/{sid}/introductoryOffers?include=territory&limit=200")
    other = [o for o in offers if (o["attributes"].get("offerMode"), o["attributes"].get("duration")) != ("FREE_TRIAL", TRIAL)]
    kinds = ", ".join(sorted({f"{o['attributes'].get('offerMode')} {o['attributes'].get('duration')}" for o in other}))
    if other and REPLACE_TRIAL and wanted["trial"] and TRIAL != "NONE":
        # L'ancienne offre est retirée pays par pays, puis la nouvelle est posée plus bas.
        if not APPLY:
            print(f"à faire essai {kinds} retiré dans {len(other)} pays, remplacé par FREE_TRIAL {TRIAL}")
            todo.append("essai remplacé " + wanted["id"])
        else:
            kept = [o for o in other if "error" in call("DELETE", f"/v1/subscriptionIntroductoryOffers/{o['id']}")]
            print(f"ok      essai {kinds} retiré dans {len(other) - len(kept)} pays sur {len(other)}")
            offers = [o for o in offers if o not in other or o in kept]
            other = kept
    if TRIAL == "NONE" or not wanted["trial"]:
        print("ok      pas d'essai gratuit voulu sur cette formule" + (f" ({len(offers)} offre(s) déjà en place, laissées)" if offers else ""))
    elif other and not (REPLACE_TRIAL and not APPLY):
        print("laissé  une autre offre de lancement est déjà en place :", kinds, f"(voulu FREE_TRIAL {TRIAL})")
        problems.append(f"essai de {wanted['id']} différent")
    elif other:
        pass  # mode check avec remplacement demandé : déjà annoncé plus haut
    else:
        covered = {territory_of(o) for o in offers}
        missing = [t for t in territories if t not in covered]
        if not missing:
            print(f"ok      essai gratuit {TRIAL} déjà en place dans {len(offers)} pays")
        elif not APPLY:
            print(f"à faire essai gratuit {TRIAL} dans {len(missing)} pays")
            todo.append("essai " + wanted["id"])
        else:
            failed = []
            for t in missing:
                r = call("POST", "/v1/subscriptionIntroductoryOffers", {"data": {"type": "subscriptionIntroductoryOffers",
                    "attributes": {"duration": TRIAL, "offerMode": "FREE_TRIAL", "numberOfPeriods": 1, "startDate": None, "endDate": None},
                    "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sid}},
                                      "territory": {"data": {"type": "territories", "id": t}}}}})
                if "error" in r:
                    failed.append(t)
                    if len(failed) <= 2:
                        print("ÉCHEC   essai", t, "->", r["error"], r["detail"][:200])
            print(f"ok      essai gratuit {TRIAL} posé dans {len(missing) - len(failed)} pays sur {len(missing)}")
            if WHERE in failed or len(failed) > len(missing) // 2:
                problems.append("essai " + wanted["id"])

    # La capture que la vérification d'Apple demande pour chaque achat (l'écran de l'abonnement).
    shot = call("GET", f"/v1/subscriptions/{sid}/appStoreReviewScreenshot")
    sent = (shot.get("data") or {}).get("attributes", {})
    # La même image que celle du dépôt ? Sinon l'écran a changé depuis : elle est renvoyée.
    same = not SCREENSHOT.exists() or sent.get("sourceFileChecksum") in (None, hashlib.md5(SCREENSHOT.read_bytes()).hexdigest())
    if (sent.get("assetDeliveryState") or {}).get("state") in ("COMPLETE", "UPLOAD_COMPLETE") and same:
        print("ok      capture pour la vérification déjà envoyée")
    elif not SCREENSHOT.exists():
        print("manque  capture pour la vérification :", SCREENSHOT.relative_to(HERE.parent))
        todo.append("capture " + wanted["id"])
    elif not APPLY:
        print("à faire capture pour la vérification")
        todo.append("capture " + wanted["id"])
    else:
        if shot.get("data"):
            call("DELETE", f"/v1/subscriptionAppStoreReviewScreenshots/{shot['data']['id']}")
        r = upload_shot(sid)
        print("ÉCHEC   capture ->" if "error" in r else "ok      capture pour la vérification envoyée", r.get("error", ""), r.get("detail", ""))
        if "error" in r:
            problems.append("capture " + wanted["id"])

    time.sleep(2)
    a = call("GET", f"/v1/subscriptions/{sid}").get("data", {}).get("attributes", {})
    print("ÉTAT   ", a.get("productId"), "|", a.get("state"))

print()
if problems:
    print("BILAN   à revoir :", " ; ".join(problems))
    sys.exit(1)
print("BILAN   tout est en place" if not todo else "BILAN   reste à faire (" + ("relancer en mode apply" if not APPLY else "voir plus haut") + ") : " + " ; ".join(todo))
