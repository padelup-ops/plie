"""SOMEWHO : remplit le brouillon de la fiche App Store (textes, catégories, âge, captures, build)
et crée les achats intégrés de Somewho Plus (abonnement mensuel et pass de 24 h, décrits dans store/purchases.json).

N'envoie la version à la vérification d'Apple qu'en mode submit, demandé à la main (jamais sur un simple push).

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY.
  MODE   check (par défaut : lit et rapporte, ne change rien), apply (remplit le brouillon),
         withdraw (retire de la vérification d'Apple la version en attente, pour pouvoir en envoyer une autre),
         release (publie sur l'App Store la version qu'Apple a acceptée et qui attend la sortie manuelle ; ne fait rien sinon),
         price (change le prix de l'abonnement déjà créé pour celui de store/purchases.json ; ne touche à rien d'autre)
         ou submit (remplit le brouillon, ouvre la vente dans tous les pays sauf la Chine continentale si aucun
         pays n'est choisi, puis envoie la version et les deux achats à la vérification d'Apple ; BUILD est alors obligatoire)
  FORCE  1 = remplace aussi les textes déjà saisis à la main (sinon ils sont laissés tels quels)
  BUILD  numéro du build à rattacher à la version (vide = le plus récent déjà traité par Apple)

Le rapport est public (branche ci-somewho-store) : aucune coordonnée ni nom de personne n'y est écrit.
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
HERE = os.path.dirname(os.path.abspath(__file__))
STORE = os.path.join(HERE, "..", "store")
# BUNDLE : identifiant de lot de la fiche visée (variable du même nom ; par défaut la première fiche).
BUNDLE = os.environ.get("BUNDLE", "").strip() or "com.padelup.somewho"
SUBMIT = os.environ.get("MODE", "check") == "submit"
APPLY = SUBMIT or os.environ.get("MODE", "check") == "apply"
WITHDRAW = os.environ.get("MODE", "check") == "withdraw"
RELEASE = os.environ.get("MODE", "check") == "release"
PRICE = os.environ.get("MODE", "check") == "price"
FORCE = os.environ.get("FORCE") == "1"
BUILD = os.environ.get("BUILD", "").strip()
EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")
# Type de jeu de captures chez Apple -> préfixe des fichiers dans store/shots (ex. iphone-fr-1.jpg)
SHOT_SETS = [("APP_IPHONE_67", "iphone"), ("APP_IPAD_PRO_3GEN_129", "ipad")]

def pages(url):
    """Toutes les pages d'une liste."""
    out = []
    while url:
        page = call("GET", url)
        if "error" in page:
            print("ÉCHEC  ", url.split("?")[0], "->", page["error"], page["detail"])
            break
        out += page.get("data", [])
        url = page.get("links", {}).get("next")
    return out


def price_point(url, price):
    """Le palier de prix d'Apple qui vaut exactement ce prix dans le pays de référence."""
    for p in pages(url):
        if abs(float(p["attributes"].get("customerPrice") or -1) - float(price)) < 0.001:
            return p
    return None


def territory_of(point):
    t = ((point.get("relationships") or {}).get("territory") or {}).get("data")
    if t:
        return t["id"]
    try:  # l'identifiant d'un palier contient son pays
        import base64
        raw = point["id"] + "=" * (-len(point["id"]) % 4)
        return json.loads(base64.urlsafe_b64decode(raw)).get("t")
    except Exception:
        return None


def subscription_points(sid, price, where):
    """Le palier de prix d'Apple qui vaut ce prix dans le pays `where`, et son équivalent dans chaque autre pays.
    Rend ({pays: identifiant du palier}, {pays: prix affiché}) ; vides si aucun palier ne vaut ce prix."""
    point = price_point(f"/v1/subscriptions/{sid}/pricePoints?filter[territory]={where}&limit=200", price)
    if not point:
        return {}, {}
    points, shown = {where: point["id"]}, {where: point["attributes"].get("customerPrice")}
    for q in pages(f"/v1/subscriptionPricePoints/{point['id']}/equalizations?include=territory&limit=200"):
        if territory_of(q) and territory_of(q) not in points:
            points[territory_of(q)] = q["id"]
            shown[territory_of(q)] = q["attributes"].get("customerPrice")
    return points, shown


def send_per_country(sid, relation, kind, path, points, attributes):
    """Pose sur l'abonnement un élément par pays (un prix, une offre de lancement), d'un seul envoi ; si Apple le
    refuse, pays par pays. Rend la liste des pays refusés."""
    def item(t, rid=None):
        return {"type": kind, **({"id": rid} if rid else {}), "attributes": attributes, "relationships": {
            "subscription": {"data": {"type": "subscriptions", "id": sid}},
            "territory": {"data": {"type": "territories", "id": t}},
            "subscriptionPricePoint": {"data": {"type": "subscriptionPricePoints", "id": points[t]}}}}

    r = call("PATCH", f"/v1/subscriptions/{sid}", {
        "data": {"type": "subscriptions", "id": sid, "relationships": {relation: {"data": [
            {"type": kind, "id": "${" + t + "}"} for t in points]}}},
        "included": [item(t, "${" + t + "}") for t in points]})
    failed = []
    if "error" in r:
        print("info    abonnement : envoi groupé refusé (", r["error"], r["detail"][:160], ") : envoi pays par pays")
        for t in points:
            one = call("POST", path, {"data": item(t)})
            if "error" in one:
                failed.append(t)
                if len(failed) <= 3:
                    print("ÉCHEC  ", t, "->", one["error"], one["detail"][:200])
    return failed


def send_subscription_prices(sid, points, start=None):
    """Un prix par pays sur l'abonnement. Rend la liste des pays refusés."""
    return send_per_country(sid, "prices", "subscriptionPrices", "/v1/subscriptionPrices", points, {"startDate": start})


def send_intro_offers(sid, points, offer, start=None):
    """Une offre de lancement par pays (par exemple le premier mois à prix réduit). Rend la liste des pays refusés."""
    return send_per_country(sid, "introductoryOffers", "subscriptionIntroductoryOffers", "/v1/subscriptionIntroductoryOffers", points, {
        "duration": offer["duration"], "offerMode": offer["mode"], "numberOfPeriods": offer["periods"], "startDate": start, "endDate": None})


listing = json.load(open(os.path.join(STORE, "listing.json"), encoding="utf8"))
todo = []      # ce qui reste à faire à la main
problems = []  # ce qui a échoué


def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    req = urllib.request.Request(path if path.startswith("http") else API + path, method=method,
                                 data=json.dumps(body).encode() if body else None,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        try:
            errors = json.loads(e.read().decode()).get("errors", [])
            detail = " | ".join(f"{x.get('code')}: {x.get('detail')}" for x in errors)[:500]
        except Exception:
            errors, detail = [], ""
        return {"error": e.code, "detail": detail, "errors": errors}
    except Exception as e:  # réseau
        return {"error": "réseau", "detail": str(e)[:200]}


def change(label, method, path, body):
    """Une écriture : faite en mode apply, seulement annoncée en mode check."""
    if not APPLY:
        print("à faire", label)
        return {}
    r = call(method, path, body)
    if "error" in r:
        problems.append(label)
        print("ÉCHEC  ", label, "->", r["error"], r["detail"])
    else:
        print("ok     ", label)
    return r


def ours(key, have, value):
    """Vrai si la valeur en place vient de ce script ou figure dans les valeurs à remplacer du dépôt
    (listing.json, "replace") : elle peut alors être mise à jour sans FORCE."""
    if have in listing.get("replace", {}).get(key, []):
        return True
    if key.endswith("Url"):
        return have.split("/")[:3] == value.split("/")[:3]
    return False


def fill(kind, rid, current, wanted, label):
    """Remplit les champs vides ; un champ saisi à la main et différent n'est remplacé qu'avec FORCE=1."""
    attrs = {}
    for key, value in wanted.items():
        have = current.get(key) or ""
        if not value or have == value:
            continue
        if have and not FORCE and not ours(key, have, value):
            print("laissé ", f"{label} · {key} : déjà saisi à la main, différent du dépôt")
            continue
        attrs[key] = value
    if not attrs:
        print("ok     ", label, "(déjà à jour)")
        return
    change(f"{label} : {', '.join(attrs)}", "PATCH", f"/v1/{kind}/{rid}", {"data": {"type": kind, "id": rid, "attributes": attrs}})


print("MODE", "price" if PRICE else "release" if RELEASE else "withdraw" if WITHDRAW else "submit" if SUBMIT else "apply" if APPLY else "check", "| FORCE" if FORCE else "")
if SUBMIT and not BUILD:
    print("ÉCHEC   le mode submit demande le numéro du build à envoyer (BUILD)")
    sys.exit(1)
# Le filtre d'Apple rend aussi les fiches dont l'identifiant commence pareil (com.padelup.somewhoapp pour
# com.padelup.somewho) : seule la fiche qui porte exactement cet identifiant est la bonne.
apps = [a for a in call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}&limit=200").get("data", []) if a["attributes"].get("bundleId") == BUNDLE]
if not apps:
    print("ÉCHEC   fiche introuvable pour", BUNDLE)
    sys.exit(1)
app = apps[0]
app_id = app["id"]
print("APP    ", app_id, "|", app["attributes"]["name"], "| langue principale", app["attributes"].get("primaryLocale"))

# ---------------------------------------------------------------- version
versions = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])
for v in versions:
    print("VERSION", v["attributes"].get("versionString"), v["attributes"].get("appStoreState"))
# ---------------------------------------------------------------- sortie sur l'App Store (mode release seulement)
if RELEASE:
    # Seule une version acceptée par Apple et en attente de sortie manuelle peut être publiée.
    accepted = next((v for v in versions if v["attributes"].get("appStoreState") == "PENDING_DEVELOPER_RELEASE"), None)
    if not accepted:
        print("rien à publier : aucune version acceptée par Apple n'attend sa sortie")
        print("\nBILAN   rien n'est changé")
        sys.exit(0)
    r = call("POST", "/v1/appStoreVersionReleaseRequests", {"data": {
        "type": "appStoreVersionReleaseRequests",
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": accepted["id"]}}}}})
    if "error" in r:
        print("ÉCHEC   publication refusée par Apple ->", r["error"], r["detail"])
        print("\nBILAN   à revoir : publication")
        sys.exit(1)
    time.sleep(20)
    after = call("GET", f"/v1/appStoreVersions/{accepted['id']}").get("data", {}).get("attributes", {}).get("appStoreState")
    print("ok      version", accepted["attributes"].get("versionString"), "publiée sur l'App Store :", after)
    print("\nBILAN   publiée (l'app met jusqu'à quelques heures à apparaître dans tous les pays)")
    sys.exit(0)

# ---------------------------------------------------------------- prix de l'abonnement (mode price seulement)
if PRICE:
    shop = json.load(open(os.path.join(STORE, "purchases.json"), encoding="utf8"))
    wanted = shop["subscription"]
    where = wanted.get("priceTerritory") or shop["baseTerritory"]
    watch = list(dict.fromkeys([where, shop["baseTerritory"], "USA", "FRA", "GBR", "CAN"]))
    sub = None
    for g in pages(f"/v1/apps/{app_id}/subscriptionGroups?limit=50"):
        sub = sub or next((x for x in pages(f"/v1/subscriptionGroups/{g['id']}/subscriptions?limit=50")
                           if x["attributes"].get("productId") == wanted["productId"]), None)
    if not sub:
        print("ÉCHEC   abonnement introuvable :", wanted["productId"])
        sys.exit(1)
    sid = sub["id"]
    print("ok      abonnement", wanted["productId"], "|", sub["attributes"].get("state"))

    def current(tag):
        """Les prix posés sur l'abonnement dans quelques pays, avec leur date d'effet."""
        r = call("GET", f"/v1/subscriptions/{sid}/prices?filter[territory]={','.join(watch)}&include=subscriptionPricePoint,territory&limit=200")
        cost = {i["id"]: i["attributes"].get("customerPrice") for i in r.get("included", []) if i["type"] == "subscriptionPricePoints"}
        found = {}
        for x in r.get("data", []):
            rel = x.get("relationships", {})
            t = (rel.get("territory", {}).get("data") or {}).get("id")
            pt = (rel.get("subscriptionPricePoint", {}).get("data") or {}).get("id")
            found.setdefault(t, []).append((x["attributes"].get("startDate") or "dès maintenant", cost.get(pt)))
        for t in watch:
            print(tag, t, "|", " ; ".join(f"{c} ({d})" for d, c in sorted(found.get(t, []), key=lambda e: e[0] if e[0][:1].isdigit() else "0")) or "aucun prix")
        return found

    def retry_tomorrow(what, failed, send):
        """Apple peut refuser un effet immédiat : les pays refusés repartent à la date du lendemain."""
        if not failed:
            return failed
        tomorrow = time.strftime("%Y-%m-%d", time.gmtime(time.time() + 86400))
        print("info   ", what, ": effet immédiat refusé dans", len(failed), "pays, nouvel essai avec effet le", tomorrow)
        return send(failed, tomorrow)

    before = current("AVANT  ")
    points, shown = subscription_points(sid, wanted["price"], where)
    if not points:
        print("ÉCHEC   aucun palier de prix à", wanted["price"], "pour", where)
        sys.exit(1)
    print("VOULU  ", " ; ".join(f"{t} {shown.get(t)}" for t in watch if t in shown), f"| {len(points)} pays")
    # Le dernier prix posé (celui qui a la date d'effet la plus tardive) est celui qui compte.
    last = {t: sorted(v, key=lambda e: e[0] if e[0][:1].isdigit() else "0")[-1][1] for t, v in before.items() if v}
    failed = []
    if all(str(last.get(t)) == str(shown.get(t)) for t in watch if t in shown):
        print("ok      l'abonnement est déjà à ce prix (ou le sera à la date indiquée) : prix inchangé")
    else:
        failed = send_subscription_prices(sid, points)
        failed = retry_tomorrow("prix", failed, lambda ts, day: send_subscription_prices(sid, {t: points[t] for t in ts}, day))
        current("APRÈS  ")

    # -------- offre de lancement (purchases.json, "intro") : un premier paiement à prix réduit pour les nouveaux abonnés
    offer, offer_failed = wanted.get("intro"), []
    if offer:
        def offers(tag):
            r = call("GET", f"/v1/subscriptions/{sid}/introductoryOffers?filter[territory]={','.join(watch)}&include=subscriptionPricePoint,territory&limit=200")
            if "error" in r:
                print(tag, "lecture refusée ->", r["error"], r["detail"][:200])
                return {}
            cost = {i["id"]: i["attributes"].get("customerPrice") for i in r.get("included", []) if i["type"] == "subscriptionPricePoints"}
            found = {}
            for x in r.get("data", []):
                rel, at = x.get("relationships", {}), x["attributes"]
                t = (rel.get("territory", {}).get("data") or {}).get("id")
                pt = (rel.get("subscriptionPricePoint", {}).get("data") or {}).get("id")
                found.setdefault(t, []).append((cost.get(pt), at.get("offerMode"), at.get("duration"), at.get("numberOfPeriods"), at.get("startDate"), at.get("endDate")))
            for t in watch:
                print(tag, t, "|", " ; ".join(f"{c} {m} {d} x{n} (du {a or 'début'} au {z or 'sans fin'})" for c, m, d, n, a, z in found.get(t, [])) or "aucune offre")
            return found

        had = offers("OFFRE AVANT")
        ipoints, ishown = subscription_points(sid, offer["price"], where)
        same = lambda t: any(str(c) == str(ishown.get(t)) and m == offer["mode"] and d == offer["duration"] and n == offer["periods"]
                             for c, m, d, n, _, _ in had.get(t, []))
        if not ipoints:
            offer_failed = [where]
            print("ÉCHEC   offre de lancement : aucun palier de prix à", offer["price"], "pour", where)
        elif all(same(t) for t in watch if t in ishown):
            print("ok      offre de lancement déjà en place : rien n'est changé")
        else:
            print("VOULU   offre", offer["mode"], offer["duration"], f"x{offer['periods']} :", " ; ".join(f"{t} {ishown.get(t)}" for t in watch if t in ishown), f"| {len(ipoints)} pays")
            offer_failed = send_intro_offers(sid, ipoints, offer)
            offer_failed = retry_tomorrow("offre de lancement", offer_failed, lambda ts, day: send_intro_offers(sid, {t: ipoints[t] for t in ts}, offer, day))
            offers("OFFRE APRÈS")

    bad = [f"prix refusé dans {len(failed)} pays"] * bool(failed) + [f"offre de lancement refusée dans {len(offer_failed)} pays"] * bool(offer_failed)
    print("\nBILAN  ", "à revoir : " + ", ".join(bad) if bad else f"abonnement : {wanted['price']} ({where}) et son équivalent ailleurs"
          + (f" ; offre de lancement {offer['price']} ({where})" if offer else ""))
    sys.exit(1 if bad else 0)

# ---------------------------------------------------------------- retrait de la vérification (mode withdraw seulement)
if WITHDRAW:
    # Un envoi en attente ou en cours d'examen est annulé : la version et ses achats redeviennent modifiables.
    waiting = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS&filter[state]=WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES").get("data", [])
    if not waiting:
        print("rien à retirer : aucune version n'est en attente chez Apple")
        sys.exit(0)
    failed = False
    for sub in waiting:
        r = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {
            "type": "reviewSubmissions", "id": sub["id"], "attributes": {"canceled": True}}})
        if "error" in r:
            failed = True
            print("ÉCHEC   retrait de la vérification refusé par Apple ->", r["error"], r["detail"])
        else:
            print("ok      envoi retiré de la vérification :", sub["attributes"].get("state"), "->", r.get("data", {}).get("attributes", {}).get("state"))
    # Apple met quelques instants à rendre la version modifiable.
    for _ in range(18):
        if failed:
            break
        states = [v["attributes"].get("appStoreState") for v in call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])]
        if any(x in EDITABLE for x in states):
            break
        time.sleep(10)
    print("VERSION après retrait :", ", ".join(str(x) for x in states) if not failed else "inchangée")
    print("\nBILAN  ", "à revoir : retrait de la vérification" if failed else "retirée de la vérification ; relancer en mode submit avec le nouveau build")
    sys.exit(1 if failed else 0)

# Le numéro de version de la fiche doit être celui du build (app.json), sinon le build ne peut pas y être rattaché.
app_version = json.load(open(os.path.join(HERE, "..", "app", "app.json"), encoding="utf8"))["expo"]["version"]
# Une app déjà publiée : la version suivante est une mise à jour (elle porte un texte « Nouveautés »).
LIVE = ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_VERSION", "REMOVED_FROM_SALE", "DEVELOPER_REMOVED_FROM_SALE")
update = any(v["attributes"].get("appStoreState") in LIVE for v in versions)
# READY_FOR_REVIEW : la version est déjà dans un envoi ouvert, pas encore validé ; le mode submit le termine.
version = next((v for v in versions if v["attributes"].get("appStoreState") in EDITABLE + (("READY_FOR_REVIEW",) if SUBMIT else ())), None)
if not version:
    if any(v["attributes"].get("appStoreState") not in LIVE for v in versions):
        print("aucune version modifiable : rien n'est changé")
        sys.exit(0)
    if any(v["attributes"].get("versionString") == app_version for v in versions):
        print(f"la version {app_version} est déjà en ligne : rien à préparer (une mise à jour demande un nouveau numéro dans app.json)")
        sys.exit(0)
    r = change(f"version {app_version} créée" + (" (mise à jour de l'app en ligne)" if update else ""), "POST", "/v1/appStoreVersions", {"data": {
        "type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": app_version, "releaseType": "MANUAL"},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})
    version = r.get("data")
    if not version:
        print("pas de version : la suite ne peut pas être préparée")
        sys.exit(1 if APPLY else 0)
vid = version["id"]

va = version["attributes"]
attrs = {}
if va.get("versionString") != app_version:
    attrs["versionString"] = app_version
# Sortie à la main : après l'accord d'Apple, l'app n'est publiée que lorsque quelqu'un appuie sur le bouton.
if va.get("releaseType") != "MANUAL":
    attrs["releaseType"] = "MANUAL"
if not va.get("copyright"):
    # Le titulaire des droits : repris d'une autre app du compte, jamais écrit dans ce dépôt public.
    owner = None
    for other in call("GET", "/v1/apps?limit=200").get("data", []):
        if other["id"] == app_id:
            continue
        for ov in call("GET", f"/v1/apps/{other['id']}/appStoreVersions?limit=3").get("data", []):
            c = ov["attributes"].get("copyright")
            if c:
                owner = c.split(" ", 1)[1] if c[:4].isdigit() and " " in c else c
                break
        if owner:
            break
    if owner:
        attrs["copyright"] = f"{time.gmtime().tm_year} {owner}"
    else:
        todo.append("copyright (titulaire des droits) à saisir sur la fiche")
if attrs:
    change("version : " + ", ".join(k if k != "copyright" else "copyright repris d'une autre app du compte" for k in attrs),
           "PATCH", f"/v1/appStoreVersions/{vid}", {"data": {"type": "appStoreVersions", "id": vid, "attributes": attrs}})
else:
    print("ok      version (numéro, sortie manuelle, copyright)")

# ---------------------------------------------------------------- textes par langue
locs = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50").get("data", [])}
for locale, text in listing["locales"].items():
    wanted = {k: text.get(k) for k in ("description", "keywords", "promotionalText", "supportUrl", "marketingUrl")}
    if update:
        # « Nouveautés de cette version » : demandé par Apple pour une mise à jour, refusé pour une première version.
        wanted["whatsNew"] = listing.get("whatsNew", {}).get(locale)
    if locale not in locs:
        r = change(f"textes {locale} (langue ajoutée)", "POST", "/v1/appStoreVersionLocalizations", {"data": {
            "type": "appStoreVersionLocalizations", "attributes": {"locale": locale, **{k: v for k, v in wanted.items() if v}},
            "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        if r.get("data"):
            locs[locale] = r["data"]
    else:
        fill("appStoreVersionLocalizations", locs[locale]["id"], locs[locale]["attributes"], wanted, f"textes {locale}")
for locale in locs:
    if locale not in listing["locales"]:
        print("info   ", f"langue {locale} présente sur la fiche mais pas dans le dépôt : laissée telle quelle")

# ---------------------------------------------------------------- nom, sous-titre, confidentialité, catégories
infos = call("GET", f"/v1/apps/{app_id}/appInfos").get("data", [])
info = next((i for i in infos if i["attributes"].get("appStoreState") not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")), infos[0] if infos else None)
if info:
    info_id = info["id"]
    ilocs = {l["attributes"]["locale"]: l for l in call("GET", f"/v1/appInfos/{info_id}/appInfoLocalizations?limit=50").get("data", [])}
    for locale, text in listing["locales"].items():
        wanted = {k: text.get(k) for k in ("name", "subtitle", "privacyPolicyUrl")}
        # Deux fiches ne peuvent pas porter le même nom : celle-ci a le sien (listing.json, "names").
        wanted["name"] = listing.get("names", {}).get(BUNDLE) or wanted["name"]
        if locale in ilocs:
            fill("appInfoLocalizations", ilocs[locale]["id"], ilocs[locale]["attributes"], wanted, f"nom et sous-titre {locale}")
        else:
            change(f"nom et sous-titre {locale} (langue ajoutée)", "POST", "/v1/appInfoLocalizations", {"data": {
                "type": "appInfoLocalizations", "attributes": {"locale": locale, **{k: v for k, v in wanted.items() if v}},
                "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info_id}}}}})

    cats = call("GET", f"/v1/appInfos/{info_id}?include=primaryCategory,secondaryCategory").get("data", {}).get("relationships", {})
    have = [(cats.get(k, {}).get("data") or {}).get("id") for k in ("primaryCategory", "secondaryCategory")]
    want = [listing["primaryCategory"], listing.get("secondaryCategory")]
    if have == want:
        print("ok      catégories", " / ".join(filter(None, want)))
    elif have[0] and not FORCE:
        print("laissé  catégories : déjà choisies à la main", have)
    else:
        rel = {"primaryCategory": {"data": {"type": "appCategories", "id": want[0]}}}
        if want[1]:
            rel["secondaryCategory"] = {"data": {"type": "appCategories", "id": want[1]}}
        change("catégories " + " / ".join(filter(None, want)), "PATCH", f"/v1/appInfos/{info_id}",
               {"data": {"type": "appInfos", "id": info_id, "relationships": rel}})

    # ------------------------------------------------------------ classification par âge
    # Discussions entre inconnus, non filtrées à 100 % : 18 ans et plus, et les contenus que des inconnus peuvent écrire.
    age = call("GET", f"/v1/appInfos/{info_id}/ageRatingDeclaration").get("data")
    if age:
        # sharedLocation : le pays de chaque personne (déduit de son adresse IP) est montré aux autres.
        yes = {"messagingAndChat", "userGeneratedContent", "sharedLocation"}
        no = {"advertising", "gambling", "healthOrWellnessTopics", "lootBox", "parentalControls", "ageAssurance",
              "unrestrictedWebAccess", "socialMedia", "socialMediaAgeRestricted", "seventeenPlus", "datingAndRelationships"}
        mild = {"profanityOrCrudeHumor", "matureOrSuggestiveThemes", "sexualContentOrNudity"}
        none = {"alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons",
                "medicalOrTreatmentInformation", "sexualContentGraphicAndNudity", "horrorOrFearThemes", "violenceCartoonOrFantasy",
                "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic"}
        want = {}
        for k in age["attributes"]:
            if k in yes:
                want[k] = True
            elif k in no:
                want[k] = False
            elif k in mild:
                want[k] = "INFREQUENT_OR_MILD"
            elif k in none:
                want[k] = "NONE"
            elif k == "ageRatingOverrideV2":
                want[k] = "EIGHTEEN_PLUS"
            elif k == "ageRatingOverride" and "ageRatingOverrideV2" not in age["attributes"]:
                want[k] = "SEVENTEEN_PLUS"
        diff = {k: v for k, v in want.items() if age["attributes"].get(k) != v}
        if diff:
            r = change("classification par âge : 18 ans et plus, messagerie entre inconnus", "PATCH", f"/v1/ageRatingDeclarations/{age['id']}",
                       {"data": {"type": "ageRatingDeclarations", "id": age["id"], "attributes": want}})
            if "error" in r and "sharedLocation" in want:
                # Question récente : si Apple refuse notre réponse, le reste passe quand même.
                rest = {k: v for k, v in want.items() if k != "sharedLocation"}
                r = change("classification par âge, sans la question sur la position", "PATCH", f"/v1/ageRatingDeclarations/{age['id']}",
                           {"data": {"type": "ageRatingDeclarations", "id": age["id"], "attributes": rest}})
                todo.append("classification par âge : répondre à la main à la question sur le partage de position (oui : le pays est montré aux autres)")
                if "error" not in r and problems and problems[-1].startswith("classification par âge : 18"):
                    problems.pop()
                want = rest
            if "error" in r:
                # L'âge minimum imposé change de nom d'une version de l'API à l'autre : on envoie au moins le reste.
                rest = {k: v for k, v in want.items() if not k.startswith("ageRatingOverride")}
                r = change("classification par âge, sans l'âge minimum imposé", "PATCH", f"/v1/ageRatingDeclarations/{age['id']}",
                           {"data": {"type": "ageRatingDeclarations", "id": age["id"], "attributes": rest}})
                todo.append("classification par âge : choisir « 18+ » à la main (Informations sur l'app > Classification par âge)")
                if "error" not in r and problems and problems[-1].startswith("classification par âge"):
                    problems.pop()  # le reste est passé : il ne manque que l'âge minimum, noté dans ce qui reste à faire
        else:
            print("ok      classification par âge (18 ans et plus)")
        # Ce qu'Apple affiche vraiment : l'âge calculé à partir des réponses, et l'âge minimum imposé s'il y en a un.
        shown = {k: v for k, v in info["attributes"].items() if "ageRating" in k or "AgeRating" in k}
        forced = {k: v for k, v in age["attributes"].items() if "verride" in k}
        print("ÂGE    ", "affiché :", shown or "inconnu", "| imposé :", forced or "aucun champ")
        # Le détail des réponses et l'état de chaque fiche d'informations : c'est d'eux que sort l'âge affiché.
        print("ÂGE     réponses :", {k: v for k, v in sorted(age["attributes"].items()) if "verride" not in k})
        for i in infos:
            a = i["attributes"]
            print("ÂGE     fiche d'informations", i["id"][-6:], "| état", a.get("state") or a.get("appStoreState"), "| âge", a.get("appStoreAgeRating"),
                  "| celle-ci" if i["id"] == info_id else "")
        # L'âge affiché pays par pays (nouvelle échelle d'Apple : 4+, 9+, 13+, 16+, 18+).
        per, url = {}, f"/v1/appInfos/{info_id}/territoryAgeRatings?include=territory&limit=200"
        while url:
            page = call("GET", url)
            if "error" in page:
                print("ÂGE     par pays : illisible ->", page["error"], page["detail"][:200])
                break
            for row in page.get("data", []):
                land = ((row.get("relationships", {}).get("territory", {}).get("data") or {}).get("id")) or "?"
                per.setdefault(row["attributes"].get("appStoreAgeRating"), []).append(land)
            url = page.get("links", {}).get("next")
        for rating, lands in sorted(per.items(), key=lambda kv: -len(kv[1])):
            print("ÂGE     par pays :", rating, "|", len(lands), "pays |", " ".join(sorted(lands)[:12]), "…" if len(lands) > 12 else "",
                  "| dont USA" if "USA" in lands else "", "| dont FRA" if "FRA" in lands else "")
        unknown = [k for k in age["attributes"] if k not in want and age["attributes"][k] is None and k not in ("kidsAgeBand", "ageRatingOverride", "koreaAgeRatingOverride", "developerAgeRatingInfoUrl", "gracRatingClassificationNumber")]
        if unknown:
            todo.append("questions de classification par âge sans réponse : " + ", ".join(unknown))

# ---------------------------------------------------------------- droits, prix
if app["attributes"].get("contentRightsDeclaration") != "DOES_NOT_USE_THIRD_PARTY_CONTENT":
    change("droits sur le contenu : aucun contenu de tiers", "PATCH", f"/v1/apps/{app_id}",
           {"data": {"type": "apps", "id": app_id, "attributes": {"contentRightsDeclaration": "DOES_NOT_USE_THIRD_PARTY_CONTENT"}}})
else:
    print("ok      droits sur le contenu")

schedule = call("GET", f"/v1/apps/{app_id}/appPriceSchedule?include=manualPrices")
if [x for x in schedule.get("included", []) if x["type"] == "appPrices"]:
    print("ok      prix déjà défini")
else:
    point, url = None, f"/v1/apps/{app_id}/appPricePoints?filter[territory]=FRA&limit=200"
    while url and not point:
        page = call("GET", url)
        point = next((p for p in page.get("data", []) if float(p["attributes"].get("customerPrice") or -1) == float(listing["price"])), None)
        url = page.get("links", {}).get("next")
    if point:
        change("prix : gratuit", "POST", "/v1/appPriceSchedules", {
            "data": {"type": "appPriceSchedules", "relationships": {
                "app": {"data": {"type": "apps", "id": app_id}},
                "baseTerritory": {"data": {"type": "territories", "id": "FRA"}},
                "manualPrices": {"data": [{"type": "appPrices", "id": "${prix}"}]}}},
            "included": [{"type": "appPrices", "id": "${prix}", "attributes": {"startDate": None},
                          "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": point["id"]}}}}]})
    else:
        todo.append("prix à choisir sur la fiche")

# Les pays de vente sont une décision du propriétaire : ce script ne les choisit qu'en mode submit, et seulement
# si rien n'est choisi. Tous les pays sauf la Chine continentale, où une app doit d'abord être déclarée aux autorités.
if call("GET", f"/v1/apps/{app_id}/appAvailabilityV2").get("data"):
    print("ok      pays de vente déjà choisis")
elif SUBMIT:
    territories, url = [], "/v1/territories?limit=200"
    while url:
        page = call("GET", url)
        territories += [t["id"] for t in page.get("data", [])]
        url = page.get("links", {}).get("next")
    # Apple veut la liste complète : la Chine continentale y figure, marquée indisponible.
    change(f"pays de vente : {len(territories) - 1} pays (tous sauf la Chine continentale), nouveaux pays inclus", "POST", "/v2/appAvailabilities", {
        "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
            "app": {"data": {"type": "apps", "id": app_id}},
            "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": "${" + t + "}"} for t in territories]}}},
        "included": [{"type": "territoryAvailabilities", "id": "${" + t + "}", "attributes": {"available": t != "CHN"},
                      "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in territories]})
else:
    todo.append("pays de vente à choisir (Tarifs et disponibilité)")

# ---------------------------------------------------------------- notes et coordonnées pour la vérification
detail = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
have = (detail or {}).get("attributes", {})
attrs = {}
# Des notes qui commencent comme celles du dépôt ont été écrites par ce script : elles suivent le dépôt.
# Notes written by this script are recognised by how they begin: like the notes of the repository, or like
# an earlier version of them listed in "replace" (its first 80 characters).
written_here = (have.get("notes") or "")[:80] in [listing["reviewNotes"][:80], *listing.get("replace", {}).get("reviewNotes", [])]
if have.get("notes") != listing["reviewNotes"] and (FORCE or written_here or not have.get("notes")):
    attrs["notes"] = listing["reviewNotes"]
if have.get("demoAccountRequired") is not False:
    attrs["demoAccountRequired"] = False
if not have.get("contactEmail"):
    # Coordonnées déjà données à Apple pour cette app ou une autre du compte : reprises sans être affichées.
    contact = call("GET", f"/v1/apps/{app_id}/betaAppReviewDetail").get("data", {}).get("attributes", {})
    if not contact.get("contactEmail"):
        for other in call("GET", "/v1/apps?limit=200").get("data", []):
            contact = call("GET", f"/v1/apps/{other['id']}/betaAppReviewDetail").get("data", {}).get("attributes", {})
            if contact.get("contactEmail"):
                break
    found = {k: contact.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail") if contact.get(k)}
    if len(found) == 4:
        attrs.update(found)
    else:
        todo.append("coordonnées de la personne à joindre pendant la vérification (prénom, nom, téléphone, e-mail)")
if attrs:
    label = "vérification : " + ", ".join("coordonnées reprises du compte" if k == "contactEmail" else k for k in attrs if not k.startswith("contact") or k == "contactEmail")
    if detail:
        change(label, "PATCH", f"/v1/appStoreReviewDetails/{detail['id']}",
               {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs}})
    else:
        change(label, "POST", "/v1/appStoreReviewDetails", {"data": {"type": "appStoreReviewDetails", "attributes": attrs,
               "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
else:
    print("ok      notes et coordonnées pour la vérification")

# ---------------------------------------------------------------- captures d'écran
shots_dir = os.path.join(STORE, "shots")
for locale, loc in locs.items():
    if locale not in listing["locales"] or not loc.get("id"):
        continue
    lang = locale[:2]
    sets = call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets").get("data", [])
    for shot_type, prefix in SHOT_SETS:
        files = [os.path.join(shots_dir, f"{prefix}-{lang}-{i}.jpg") for i in range(1, 11)]
        files = [f for f in files if os.path.exists(f)]
        if not files:
            todo.append(f"captures {prefix} {lang} absentes du dépôt")
            continue
        s = next((x for x in sets if x["attributes"].get("screenshotDisplayType") == shot_type), None)
        shots = call("GET", f"/v1/appScreenshotSets/{s['id']}/appScreenshots").get("data", []) if s else []
        wanted = sorted(hashlib.md5(open(f, "rb").read()).hexdigest() for f in files)
        if wanted == sorted((x["attributes"].get("sourceFileChecksum") or "") for x in shots):
            # Apple traite chaque image après l'envoi : on dit où elle en est.
            states = [(x["attributes"].get("assetDeliveryState") or {}).get("state") for x in shots]
            refused = states.count("FAILED")
            waiting = len([x for x in states if x not in ("COMPLETE", "FAILED")])
            if refused:
                problems.append(f"captures {prefix} {locale} refusées par Apple")
            print("ÉCHEC  " if refused else "ok     ", f"{len(files)} captures {prefix} {locale} (déjà envoyées"
                  + (f", {refused} refusées par Apple" if refused else "") + (f", {waiting} encore en traitement" if waiting else "") + ")")
            continue
        if shots and not FORCE and not all((x["attributes"].get("fileName") or "").startswith(prefix + "-") for x in shots):
            print("laissé ", f"captures {prefix} {locale} : d'autres images ont été déposées à la main")
            continue
        if not APPLY:
            print("à faire", f"{len(files)} captures {prefix} {locale}")
            continue
        if not s:
            r = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": shot_type},
                     "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})
            if "error" in r:
                problems.append(f"captures {prefix} {locale}")
                print("ÉCHEC  ", f"jeu de captures {shot_type} {locale} ->", r["error"], r["detail"])
                continue
            s = r["data"]
        for old in shots:
            call("DELETE", f"/v1/appScreenshots/{old['id']}")
        sent = 0
        for f in files:
            data = open(f, "rb").read()
            r = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots",
                     "attributes": {"fileName": os.path.basename(f), "fileSize": len(data)},
                     "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": s["id"]}}}}})
            if "error" in r:
                print("ÉCHEC  ", os.path.basename(f), "->", r["error"], r["detail"])
                continue
            sid = r["data"]["id"]
            try:
                for op in r["data"]["attributes"].get("uploadOperations", []):
                    req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                                 headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
                    urllib.request.urlopen(req, timeout=120).read()
            except Exception as e:
                print("ÉCHEC  ", os.path.basename(f), "-> envoi du fichier :", str(e)[:120])
                continue
            r = call("PATCH", f"/v1/appScreenshots/{sid}", {"data": {"type": "appScreenshots", "id": sid,
                     "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
            if "error" in r:
                print("ÉCHEC  ", os.path.basename(f), "->", r["error"], r["detail"])
            else:
                sent += 1
        print("ok     " if sent == len(files) else "ÉCHEC  ", f"{sent}/{len(files)} captures {prefix} {locale}")
        if sent != len(files):
            problems.append(f"captures {prefix} {locale}")

# ---------------------------------------------------------------- build
current = call("GET", f"/v1/appStoreVersions/{vid}/build").get("data")
query = f"/v1/builds?filter[app]={app_id}&filter[processingState]=VALID&sort=-uploadedDate&limit=5"
if BUILD:
    query += f"&filter[version]={BUILD}"
builds = [b for b in call("GET", query).get("data", []) if not b["attributes"].get("expired")]
if not builds:
    todo.append(f"build {BUILD or ''} pas encore disponible : relancer quand TestFlight l'affiche".replace("  ", " "))
elif current and current["id"] == builds[0]["id"]:
    print("ok      build", builds[0]["attributes"].get("version"), "déjà rattaché")
else:
    change(f"build {builds[0]['attributes'].get('version')} rattaché à la version", "PATCH", f"/v1/appStoreVersions/{vid}/relationships/build",
           {"data": {"type": "builds", "id": builds[0]["id"]}})

# ---------------------------------------------------------------- achats intégrés (Somewho Plus)
# Décrits dans store/purchases.json : un abonnement mensuel et un pass de 24 h. Chaque passage ne crée que ce qui manque.
# Les textes montrés à l'acheteur vivent dans une « version » de l'achat, celle qu'Apple vérifie.
DRAFT = ("PREPARE_FOR_SUBMISSION", "REJECTED", "DEVELOPER_REJECTED")
purchase_versions = []  # (libellé, type de la version, identifiant, état) : à joindre à l'envoi en vérification
purchases_ready = True
_territories = []


def all_territories():
    if not _territories:
        url = "/v1/territories?limit=200"
        while url:
            page = call("GET", url)
            _territories.extend(t["id"] for t in page.get("data", []))
            url = page.get("links", {}).get("next")
    return _territories


def not_ready(label):
    global purchases_ready
    purchases_ready = False
    problems.append(label)


def texts(label, parent, parent_id, versions_path, vtype, vrel, ltype, legacy_list, legacy_rel, wanted):
    """Noms et descriptions par langue, dans la version brouillon de l'achat (créée si besoin).
    Si Apple ne propose pas de version pour cet achat, les textes sont posés sur l'achat lui-même (ancienne façon)."""
    listed = call("GET", versions_path)
    found = listed.get("data", []) if "error" not in listed else []
    version = next((v for v in found if v["attributes"].get("state") in DRAFT), None)
    if not version and found:
        v = found[0]
        print("ok     ", f"{label} : textes déjà chez Apple ({v['attributes'].get('state')}), laissés tels quels")
        purchase_versions.append((label, vtype, v["id"], v["attributes"].get("state")))
        return
    by_version = "error" not in listed
    if by_version and not version:
        r = change(f"{label} : version des textes créée", "POST", f"/v1/{vtype}", {"data": {"type": vtype, "relationships": {
            vrel: {"data": {"type": parent, "id": parent_id}}}}})
        version = r.get("data")
        if APPLY and not version:
            problems.pop()
            by_version = False
            print("info   ", f"{label} : pas de version possible, textes posés directement sur l'achat")
    if by_version and version:
        purchase_versions.append((label, vtype, version["id"], version["attributes"].get("state")))
        have = pages(f"/v1/{vtype}/{version['id']}/localizations?limit=200")
        api, rel = "/v2", {"version": {"data": {"type": vtype, "id": version["id"]}}}
    elif by_version:
        have, api, rel = [], "/v2", None  # mode check : la version n'existe pas encore
    else:
        have = pages(legacy_list)
        api, rel = "/v1", {legacy_rel: {"data": {"type": parent, "id": parent_id}}}
    have = {l["attributes"]["locale"]: l for l in have}
    same, written, refused = 0, [], []
    for locale, text in wanted.items():
        if locale not in have:
            method, path, body = "POST", f"{api}/{ltype}", {"data": {"type": ltype, "attributes": {"locale": locale, **text}, "relationships": rel}}
        elif any((have[locale]["attributes"].get(k) or "") != v for k, v in text.items()):
            method, path, body = "PATCH", f"{api}/{ltype}/{have[locale]['id']}", {"data": {"type": ltype, "id": have[locale]["id"], "attributes": text}}
        else:
            same += 1
            continue
        r = call(method, path, body) if APPLY else {}
        if "error" in r:
            refused.append(locale)
            if len(refused) <= 2:
                print("ÉCHEC  ", f"{label} : textes {locale} ->", r["error"], r["detail"])
        else:
            written.append(locale)
    if refused:
        not_ready(f"{label} : textes ({', '.join(refused)})")
    if written:
        print("ok     " if APPLY else "à faire", f"{label} : textes dans {len(written)} langues")
    elif not refused:
        print("ok     ", f"{label} : textes dans {same} langues (déjà à jour)")


def review_shot(label, read_path, kind, rel, file):
    """La capture que l'équipe d'Apple regarde pour comprendre l'achat (jamais montrée au public)."""
    path = os.path.join(STORE, file)
    if not os.path.exists(path):
        todo.append(f"{label} : capture pour la vérification absente du dépôt ({file})")
        return
    data = open(path, "rb").read()
    have = call("GET", read_path).get("data")
    if have and have["attributes"].get("sourceFileChecksum") == hashlib.md5(data).hexdigest():
        print("ok     ", f"{label} : capture pour la vérification (déjà envoyée)")
        return
    if not APPLY:
        print("à faire", f"{label} : capture pour la vérification")
        return
    if have:
        call("DELETE", f"/v1/{kind}/{have['id']}")
    r = call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {"fileName": os.path.basename(path), "fileSize": len(data)},
                                              "relationships": rel}})
    if "error" not in r:
        sid = r["data"]["id"]
        try:
            for op in r["data"]["attributes"].get("uploadOperations", []):
                req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                             headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
                urllib.request.urlopen(req, timeout=120).read()
            r = call("PATCH", f"/v1/{kind}/{sid}", {"data": {"type": kind, "id": sid,
                     "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
        except Exception as e:
            r = {"error": "envoi du fichier", "detail": str(e)[:120]}
    if "error" in r:
        not_ready(f"{label} : capture pour la vérification")
        print("ÉCHEC  ", f"{label} : capture pour la vérification ->", r["error"], r["detail"])
    else:
        print("ok     ", f"{label} : capture pour la vérification envoyée")


purchases_file = os.path.join(STORE, "purchases.json")
if os.path.exists(purchases_file):
    shop = json.load(open(purchases_file, encoding="utf8"))
    base = shop["baseTerritory"]

    # ------------------------------------------------------------ abonnement
    wanted_group, wanted_sub = shop["group"], shop["subscription"]
    groups = pages(f"/v1/apps/{app_id}/subscriptionGroups?limit=50")
    group = next((g for g in groups if g["attributes"].get("referenceName") == wanted_group["referenceName"]), None)
    if not group:
        group = change(f"groupe d'abonnements « {wanted_group['referenceName']} » créé", "POST", "/v1/subscriptionGroups", {"data": {
            "type": "subscriptionGroups", "attributes": {"referenceName": wanted_group["referenceName"]},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}).get("data")
    else:
        print("ok      groupe d'abonnements", wanted_group["referenceName"])
    sub = None
    if group:
        gid = group["id"]
        texts("groupe d'abonnements", "subscriptionGroups", gid, f"/v1/subscriptionGroups/{gid}/versions?limit=20",
              "subscriptionGroupVersions", "subscriptionGroup", "subscriptionGroupLocalizations",
              f"/v1/subscriptionGroups/{gid}/subscriptionGroupLocalizations?limit=200", "subscriptionGroup", wanted_group["localizations"])
        subs = pages(f"/v1/subscriptionGroups/{gid}/subscriptions?limit=50")
        sub = next((x for x in subs if x["attributes"].get("productId") == wanted_sub["productId"]), None)
        if not sub:
            sub = change(f"abonnement {wanted_sub['productId']} créé", "POST", "/v1/subscriptions", {"data": {
                "type": "subscriptions", "attributes": {
                    "name": wanted_sub["name"], "productId": wanted_sub["productId"], "subscriptionPeriod": wanted_sub["period"],
                    "groupLevel": 1, "familySharable": False, "reviewNote": wanted_sub["reviewNote"]},
                "relationships": {"group": {"data": {"type": "subscriptionGroups", "id": gid}}}}}).get("data")
        else:
            print("ok      abonnement", wanted_sub["productId"], "|", sub["attributes"].get("state"))
    if sub:
        sid = sub["id"]
        label = "abonnement"
        texts(label, "subscriptions", sid, f"/v1/subscriptions/{sid}/versions?limit=20", "subscriptionVersions", "subscription",
              "subscriptionLocalizations", f"/v1/subscriptions/{sid}/subscriptionLocalizations?limit=200", "subscription",
              wanted_sub["localizations"])
        if call("GET", f"/v1/subscriptions/{sid}/subscriptionAvailability").get("data"):
            print("ok      abonnement : pays déjà choisis")
        else:
            r = change(f"abonnement : vendu dans les {len(all_territories())} pays, nouveaux pays inclus", "POST", "/v1/subscriptionAvailabilities", {"data": {
                "type": "subscriptionAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
                    "subscription": {"data": {"type": "subscriptions", "id": sid}},
                    "availableTerritories": {"data": [{"type": "territories", "id": t} for t in all_territories()]}}}})
            if "error" in r:
                not_ready(problems.pop())
        if pages(f"/v1/subscriptions/{sid}/prices?limit=200"):
            print("ok      abonnement : prix déjà défini")
        else:
            where = wanted_sub.get("priceTerritory") or base
            points, _ = subscription_points(sid, wanted_sub["price"], where)
            if not points:
                not_ready("abonnement : prix")
                print("ÉCHEC   abonnement : aucun palier de prix à", wanted_sub["price"], "pour", where)
            else:
                # Le même prix converti par Apple dans la monnaie de chaque pays.
                title = f"abonnement : prix {wanted_sub['price']} ({where}) et son équivalent dans {len(points) - 1} autres pays"
                if not APPLY:
                    print("à faire", title)
                elif send_subscription_prices(sid, points):
                    not_ready("abonnement : prix")
                    print("ÉCHEC  ", title)
                else:
                    print("ok     ", title)
        review_shot(label, f"/v1/subscriptions/{sid}/appStoreReviewScreenshot", "subscriptionAppStoreReviewScreenshots",
                    {"subscription": {"data": {"type": "subscriptions", "id": sid}}}, wanted_sub["screenshot"])

    # ------------------------------------------------------------ pass de 24 h (achat à l'unité)
    wanted_pass = shop["pass"]
    iaps = pages(f"/v1/apps/{app_id}/inAppPurchasesV2?limit=200")
    iap = next((x for x in iaps if x["attributes"].get("productId") == wanted_pass["productId"]), None)
    if not iap:
        iap = change(f"achat à l'unité {wanted_pass['productId']} créé", "POST", "/v2/inAppPurchases", {"data": {
            "type": "inAppPurchases", "attributes": {"name": wanted_pass["name"], "productId": wanted_pass["productId"],
                                                     "inAppPurchaseType": wanted_pass["type"], "reviewNote": wanted_pass["reviewNote"]},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}).get("data")
    else:
        print("ok      achat à l'unité", wanted_pass["productId"], "|", iap["attributes"].get("state"))
    if iap:
        pid = iap["id"]
        label = "pass 24 h"
        me = {"data": {"type": "inAppPurchases", "id": pid}}
        texts(label, "inAppPurchases", pid, f"/v2/inAppPurchases/{pid}/versions?limit=20", "inAppPurchaseVersions", "inAppPurchase",
              "inAppPurchaseLocalizations", f"/v2/inAppPurchases/{pid}/inAppPurchaseLocalizations?limit=200", "inAppPurchaseV2",
              wanted_pass["localizations"])
        if call("GET", f"/v2/inAppPurchases/{pid}/inAppPurchaseAvailability").get("data"):
            print("ok      pass 24 h : pays déjà choisis")
        else:
            r = change(f"pass 24 h : vendu dans les {len(all_territories())} pays, nouveaux pays inclus", "POST", "/v1/inAppPurchaseAvailabilities", {"data": {
                "type": "inAppPurchaseAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
                    "inAppPurchase": me,
                    "availableTerritories": {"data": [{"type": "territories", "id": t} for t in all_territories()]}}}})
            if "error" in r:
                not_ready(problems.pop())
        prices = call("GET", f"/v2/inAppPurchases/{pid}/iapPriceSchedule?include=manualPrices")
        if [x for x in prices.get("included", []) if x["type"] == "inAppPurchasePrices"]:
            print("ok      pass 24 h : prix déjà défini")
        else:
            point = price_point(f"/v2/inAppPurchases/{pid}/pricePoints?filter[territory]={base}&limit=200", wanted_pass["price"])
            if not point:
                not_ready("pass 24 h : prix")
                print("ÉCHEC   pass 24 h : aucun palier de prix à", wanted_pass["price"], "pour", base)
            else:
                # Apple convertit lui-même ce prix dans la monnaie des autres pays.
                r = change(f"pass 24 h : prix {wanted_pass['price']} ({base}), converti par Apple ailleurs", "POST", "/v1/inAppPurchasePriceSchedules", {
                    "data": {"type": "inAppPurchasePriceSchedules", "relationships": {
                        "inAppPurchase": me, "baseTerritory": {"data": {"type": "territories", "id": base}},
                        "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${prix}"}]}}},
                    "included": [{"type": "inAppPurchasePrices", "id": "${prix}", "attributes": {"startDate": None}, "relationships": {
                        "inAppPurchaseV2": me,
                        "inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": point["id"]}}}}]})
                if "error" in r:
                    not_ready(problems.pop())
        review_shot(label, f"/v2/inAppPurchases/{pid}/appStoreReviewScreenshot", "inAppPurchaseAppStoreReviewScreenshots",
                    {"inAppPurchaseV2": me}, wanted_pass["screenshot"])

    # ------------------------------------------------------------ où en sont les deux achats
    if APPLY:
        for what, path in (("abonnement", f"/v1/subscriptions/{sub['id']}" if sub else None), ("pass 24 h", f"/v2/inAppPurchases/{iap['id']}" if iap else None)):
            state = call("GET", path).get("data", {}).get("attributes", {}).get("state") if path else None
            print("ÉTAT   ", what, ":", state or "absent")
            if state == "MISSING_METADATA":
                todo.append(f"{what} : Apple le dit encore incomplet (voir sa page dans « Abonnements » ou « Achats intégrés »)")

# ---------------------------------------------------------------- envoi à la vérification (mode submit seulement)
def explain(r):
    """Ce qu'Apple reproche à un envoi, ligne par ligne : ses messages nomment les champs manquants."""
    for e in r.get("errors", []):
        print("        ", e.get("code"), "-", e.get("detail"))
        for group in ((e.get("meta") or {}).get("associatedErrors") or {}).values():
            for x in group:
                print("           ·", x.get("code"), "-", x.get("detail"))


sent = False
if SUBMIT and os.path.exists(purchases_file) and not (purchases_ready and len(purchase_versions) >= 3):
    problems.append("achats intégrés incomplets")
if SUBMIT and problems:
    print("ÉCHEC   envoi à la vérification annulé : le brouillon n'a pas pu être rempli en entier")
elif SUBMIT and not builds:
    problems.append("envoi à la vérification")
    print(f"ÉCHEC   envoi à la vérification annulé : le build {BUILD} n'est pas encore disponible chez Apple")
elif SUBMIT:
    if builds[0]["attributes"].get("usesNonExemptEncryption") is None:
        # Seulement HTTPS et WebSocket chiffré : aucun chiffrement soumis à déclaration (comme dans app.json).
        change("build : pas de chiffrement soumis à déclaration", "PATCH", f"/v1/builds/{builds[0]['id']}",
               {"data": {"type": "builds", "id": builds[0]["id"], "attributes": {"usesNonExemptEncryption": False}}})
    # Un envoi resté ouvert d'un essai précédent est repris plutôt que doublé.
    opened = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW").get("data", [])
    # Après un refus, la version reste dans l'envoi refusé : c'est lui qu'on renvoie (le fil de discussion avec
    # Apple est gardé), avec le nouveau build déjà rattaché à la version. Un nouvel envoi serait refusé.
    refused = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS&filter[state]=UNRESOLVED_ISSUES").get("data", [])
    if refused:
        again = refused[0]
        for stray in opened:
            # Un envoi vide ouvert par un essai précédent ne sert plus.
            if not call("GET", f"/v1/reviewSubmissions/{stray['id']}/items").get("data", []):
                gone = call("PATCH", f"/v1/reviewSubmissions/{stray['id']}", {"data": {
                    "type": "reviewSubmissions", "id": stray["id"], "attributes": {"canceled": True}}})
                print("ok      envoi vide d'un essai précédent annulé" if "error" not in gone else f"laissé  envoi vide d'un essai précédent ({gone['error']})")
        items = call("GET", f"/v1/reviewSubmissions/{again['id']}/items?limit=50").get("data", [])
        print("RENVOI  envoi refusé", again["id"][:8], "|", len(items), "élément(s) :", ", ".join(str(i["attributes"].get("state")) for i in items))
        r = call("PATCH", f"/v1/reviewSubmissions/{again['id']}", {"data": {
            "type": "reviewSubmissions", "id": again["id"], "attributes": {"submitted": True}}})
        if "error" in r:
            print("        premier essai refusé ->", r["error"], r["detail"][:300])
            explain(r)
            # Apple peut demander que chaque élément refusé soit d'abord déclaré corrigé.
            for i in items:
                if i["attributes"].get("state") in ("REJECTED", "UNRESOLVED_ISSUES"):
                    one = call("PATCH", f"/v1/reviewSubmissionItems/{i['id']}", {"data": {
                        "type": "reviewSubmissionItems", "id": i["id"], "attributes": {"resolved": True}}})
                    print("        élément", i["id"][:8], "déclaré corrigé" if "error" not in one else f"non modifié ({one['error']} {one['detail'][:160]})")
            r = call("PATCH", f"/v1/reviewSubmissions/{again['id']}", {"data": {
                "type": "reviewSubmissions", "id": again["id"], "attributes": {"submitted": True}}})
        if "error" in r:
            problems.append("renvoi à la vérification")
            print("ÉCHEC   renvoi à la vérification refusé par Apple ->", r["error"], r["detail"][:300])
            explain(r)
            todo.append("renvoyer à la main : App Store Connect > la version > « Renvoyer à l'App Review », ou mode withdraw puis submit")
        else:
            sent = True
            print("ok      version", app_version, "build", builds[0]["attributes"].get("version"), "renvoyée à la vérification d'Apple :",
                  r.get("data", {}).get("attributes", {}).get("state"))
    sub = None if refused else opened[0] if opened else call("POST", "/v1/reviewSubmissions", {"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}).get("data")
    if refused:
        pass
    elif not sub:
        problems.append("envoi à la vérification")
        print("ÉCHEC   envoi à la vérification : la demande n'a pas pu être ouverte")
    else:
        items = call("GET", f"/v1/reviewSubmissions/{sub['id']}/items").get("data", [])
        r = {} if items else call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
            "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}})
        # Les achats partent dans le même envoi que la version : sans eux, Apple testerait une app dont les achats n'existent pas.
        for label, vtype, version_id, state in purchase_versions if "error" not in r else []:
            if state in ("READY_FOR_REVIEW", "WAITING_FOR_REVIEW", "IN_REVIEW", "ACCEPTED", "APPROVED"):
                continue  # déjà dans un envoi, ou déjà accepté
            one = call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
                vtype[:-1]: {"data": {"type": vtype, "id": version_id}}}}})
            if "error" in one:
                print("ÉCHEC  ", label, ": pas pu être joint à l'envoi ->", one["error"])
                explain(one)
                todo.append("joindre l'abonnement et le pass à la version : page de la version > « Achats intégrés et abonnements » > les cocher, puis « Ajouter pour vérification »")
                r = one
                break
            print("ok     ", label, "joint à l'envoi")
        if "error" not in r:
            r = call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {
                "type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
        if "error" in r:
            problems.append("envoi à la vérification")
            print("ÉCHEC   envoi à la vérification refusé par Apple ->", r["error"])
            explain(r)
        else:
            sent = True
            print("ok      version", app_version, "build", builds[0]["attributes"].get("version"), "envoyée à la vérification d'Apple :",
                  r.get("data", {}).get("attributes", {}).get("state"))

# ---------------------------------------------------------------- ce que l'API d'Apple ne permet pas
if sent:
    todo.append("après l'accord d'Apple : appuyer sur « Publier cette version » (la sortie est réglée sur manuelle)")
else:
    todo.append("questionnaire « Confidentialité de l'app » à remplir sur App Store Connect (réponses dans somewho/store/README.md)")
    if os.path.exists(purchases_file):
        todo.append("contrat « Apps payantes », coordonnées bancaires et formulaires fiscaux actifs (Accords, informations fiscales et bancaires) : sans eux les achats ne s'affichent pas dans l'app")
    todo.append("envoi à la vérification : relancer ce script en mode submit, ou le faire à la main")

print("\nRESTE À FAIRE À LA MAIN")
for t in todo:
    print(" -", t)
print("\nBILAN  ", "à revoir : " + ", ".join(problems) if problems else ("envoyée à la vérification" if sent else "brouillon rempli" if APPLY else "lecture seule, rien n'a été changé"))
sys.exit(1 if problems else 0)
