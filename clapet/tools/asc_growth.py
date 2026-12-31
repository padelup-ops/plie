"""Prépare, en brouillon, le test de captures et l'événement App Store de Foldly.

  asc_growth.py test    variante « citation de BGR » sur la première capture (store/ab), 50 % des visiteurs
  asc_growth.py aso     mots-clés, sous-titre anglais et citation en tête de description, sur la version modifiable (nom inchangé)
  asc_growth.py event   le concours du mois (images dans store/event)

  asc_growth.py send    envoie le test et l'événement en vérification (seulement après accord)

Les autres modes n'envoient rien en vérification. Relançable : ce qui existe déjà est gardé.
"""
import concurrent.futures as cf
import glob
import hashlib
import json
import os
import sys
import time
import urllib.error
import urllib.request

import jwt

HERE = os.path.dirname(os.path.abspath(__file__))
STORE = os.path.join(HERE, "store")
API = "https://api.appstoreconnect.apple.com"
APP = "6827349081"
LANGS = {"en-US": "en", "fr-FR": "fr", "de-DE": "de", "es-ES": "es", "ja": "ja", "ko": "ko", "zh-Hans": "zh-Hans"}
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1100, "aud": "appstoreconnect-v1"},
                   os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
failed = []


def call(method, path, body=None):
    req = urllib.request.Request(API + path, data=json.dumps(body).encode() if body else None, method=method,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        return {"error": e.code, "detail": e.read().decode()[:700]}


def ok(label, r):
    if "error" in r:
        failed.append(label)
        print(f"ÉCHEC  {label} -> {r['error']} {r['detail']}", flush=True)
        return None
    print("ok     " + label, flush=True)
    return r.get("data", {})


def make(kind, attrs, rel, label, version="v1"):
    body = {"data": {"type": kind, "attributes": attrs, "relationships": {k: {"data": {"type": t, "id": i}} for k, (t, i) in rel.items()}}}
    return ok(label, call("POST", f"/{version}/{kind}", body))


def upload(kind, attrs, rel, path, checksum=True):
    data = open(path, "rb").read()
    name = os.path.relpath(path, STORE)
    d = make(kind, {"fileName": os.path.basename(path), "fileSize": len(data), **attrs}, rel, f"réservation {name}")
    if not d:
        return
    for op in d["attributes"].get("uploadOperations") or []:
        req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                     headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
        urllib.request.urlopen(req, timeout=120).read()
    done = {"uploaded": True, **({"sourceFileChecksum": hashlib.md5(data).hexdigest()} if checksum else {})}
    ok(f"image {name}", call("PATCH", f"/v1/{kind}/{d['id']}", {"data": {"type": kind, "id": d["id"], "attributes": done}}))


def test():
    name, tname = "Citation BGR sur la capture 1", "Citation BGR"
    exp = next((x for x in call("GET", f"/v1/apps/{APP}/appStoreVersionExperimentsV2?limit=50").get("data", []) if x["attributes"]["name"] == name), None)
    exp = exp or make("appStoreVersionExperiments", {"name": name, "platform": "IOS", "trafficProportion": 50}, {"app": ("apps", APP)}, "test créé", "v2")
    if not exp:
        return
    tr = next(iter(call("GET", f"/v2/appStoreVersionExperiments/{exp['id']}/appStoreVersionExperimentTreatments").get("data", [])), None)
    tr = tr or make("appStoreVersionExperimentTreatments", {"name": tname}, {"appStoreVersionExperimentV2": ("appStoreVersionExperiments", exp["id"])}, "variante créée")
    if not tr:
        return
    kind = "appStoreVersionExperimentTreatmentLocalizations"
    locs = {x["attributes"]["locale"]: x for x in call("GET", f"/v1/appStoreVersionExperimentTreatments/{tr['id']}/{kind}?limit=50").get("data", [])}
    jobs = []
    for loc, s in LANGS.items():
        lo = locs.get(loc) or make(kind, {"locale": loc}, {"appStoreVersionExperimentTreatment": ("appStoreVersionExperimentTreatments", tr["id"])}, "langue " + loc)
        if not lo:
            continue
        sets = {x["attributes"]["screenshotDisplayType"]: x for x in call("GET", f"/v1/{kind}/{lo['id']}/appScreenshotSets").get("data", [])}
        for typ, pre in (("APP_IPHONE_67", ""), ("APP_IPHONE_DUO", "duo-")):
            st = sets.get(typ) or make("appScreenshotSets", {"screenshotDisplayType": typ}, {"appStoreVersionExperimentTreatmentLocalization": (kind, lo["id"])}, f"jeu {typ} {loc}")
            if st:
                files = [os.path.join(STORE, "ab", f"{pre}{s}-1-bgr.png")] + [f for f in sorted(glob.glob(os.path.join(STORE, f"{pre}{s}-[2-9].png")))]
                jobs.append((st["id"], files))

    def fill(job):
        # Apple préremplit la variante avec les captures actuelles : on ne remplace que la première.
        sid, files = job
        shots = call("GET", f"/v1/appScreenshotSets/{sid}/appScreenshots").get("data", [])
        first = files[0]
        if any(x["attributes"].get("fileName") == os.path.basename(first) for x in shots):
            print("ok     déjà en place " + os.path.basename(first), flush=True)
            return
        if not shots:
            for f in files:
                upload("appScreenshots", {}, {"appScreenshotSet": ("appScreenshotSets", sid)}, f)
            return
        if ok(f"ancienne image 1 retirée ({os.path.basename(first)})", call("DELETE", f"/v1/appScreenshots/{shots[0]['id']}")) is None:
            return
        upload("appScreenshots", {}, {"appScreenshotSet": ("appScreenshotSets", sid)}, first)
        now = call("GET", f"/v1/appScreenshotSets/{sid}/appScreenshots").get("data", [])
        now.sort(key=lambda x: x["attributes"].get("fileName") != os.path.basename(first))
        ok(f"ordre {os.path.basename(first)} ({len(now)} images)", call("PATCH", f"/v1/appScreenshotSets/{sid}/relationships/appScreenshots",
           {"data": [{"type": "appScreenshots", "id": x["id"]} for x in now]}))
    with cf.ThreadPoolExecutor(7) as ex:
        list(ex.map(fill, jobs))
    print("état   " + str(call("GET", f"/v2/appStoreVersionExperiments/{exp['id']}").get("data", {}).get("attributes")))


# Le concours suit les classements Game Center « foldly.contest.* » : 30 jours, à partir du 09/11/2026 à 23 h UTC.
EVENT = ("Concours janvier 2027", "2026-12-28T23:00:00Z", "2027-01-08T23:00:00Z", "2027-02-07T23:00:00Z")
TEXTS = {
    "en-US": ("The Fold Contest", "30 days. Who folds the most? Who's the calmest?", "Three ways to win: most folds, most time unfolded, or the calmest days. Free to join with Game Center."),
    "fr-FR": ("Le concours de plis", "30 jours. Qui plie le plus ? Qui est zen ?", "Trois façons de gagner : le plus de plis, le plus de temps déplié ou les jours les plus zen. Gratuit, avec Game Center."),
    "de-DE": ("Der Falt-Wettbewerb", "30 Tage: Wer faltet am meisten, wer am wenigsten?", "Drei Wege zum Sieg: meiste Faltungen, längste Zeit offen oder die ruhigsten Tage. Kostenlos mit Game Center."),
    "es-ES": ("El concurso de pliegues", "30 días. ¿Quién pliega más? ¿Quién menos?", "Tres formas de ganar: más pliegues, más tiempo abierto o los días más tranquilos. Gratis, con Game Center."),
    "ja": ("折りたたみコンテスト", "30日間。いちばん折るのは誰？いちばん穏やかなのは？", "勝ち方は3つ：折りたたみ回数、開いていた時間、いちばん穏やかな日々。Game Centerで無料参加。"),
    "ko": ("접기 콘테스트", "30일 동안 누가 가장 많이, 누가 가장 적게 접을까요?", "이기는 방법은 세 가지: 가장 많이 접기, 가장 오래 펼치기, 가장 차분한 하루. Game Center로 무료 참여."),
    "zh-Hans": ("折叠大赛", "30 天：谁折叠最多？谁最从容？", "三种获胜方式：折叠最多、展开最久，或最从容。通过 Game Center 免费参加。"),
}


def event():
    ref, pub, start, end = EVENT
    for n, s, l in TEXTS.values():
        assert len(n) <= 30 and len(s) <= 50 and len(l) <= 120, (n, len(n), len(s), len(l))
    pub = max(pub, time.strftime("%Y-%m-%dT%H:00:00Z", time.gmtime(time.time() + 7200)))
    ev = next((x for x in call("GET", f"/v1/apps/{APP}/appEvents?limit=50").get("data", []) if x["attributes"]["referenceName"] == ref), None)
    if not ev:
        terr = [x["id"] for x in call("GET", "/v1/territories?limit=200").get("data", [])]
        ev = make("appEvents", {"referenceName": ref, "badge": "COMPETITION", "deepLink": "clapet://boards", "purchaseRequirement": "NO_COST_ASSOCIATED",
                                "primaryLocale": "en-US", "priority": "NORMAL", "purpose": "APPROPRIATE_FOR_ALL_USERS",
                                "territorySchedules": [{"territories": terr, "publishStart": pub, "eventStart": start, "eventEnd": end}]}, {"app": ("apps", APP)}, "événement créé")
    if not ev:
        return
    locs = {x["attributes"]["locale"]: x for x in call("GET", f"/v1/appEvents/{ev['id']}/localizations").get("data", [])}
    for loc, (n, s, l) in TEXTS.items():
        attrs = {"name": n, "shortDescription": s, "longDescription": l}
        if loc in locs:
            lo = ok("textes " + loc, call("PATCH", f"/v1/appEventLocalizations/{locs[loc]['id']}", {"data": {"type": "appEventLocalizations", "id": locs[loc]["id"], "attributes": attrs}}))
        else:
            lo = make("appEventLocalizations", {"locale": loc, **attrs}, {"appEvent": ("appEvents", ev["id"])}, "textes " + loc)
        if not lo:
            continue
        have = [x["attributes"].get("appEventAssetType") for x in call("GET", f"/v1/appEventLocalizations/{lo['id']}/appEventScreenshots").get("data", [])]
        for typ, f in (("EVENT_CARD", "card"), ("EVENT_DETAILS_PAGE", "detail")):
            if typ not in have:
                upload("appEventScreenshots", {"appEventAssetType": typ}, {"appEventLocalization": ("appEventLocalizations", lo["id"])},
                       os.path.join(STORE, "event", f"{f}-{LANGS[loc]}.png"), checksum=False)
    a = call("GET", f"/v1/appEvents/{ev['id']}").get("data", {}).get("attributes", {})
    a.pop("territorySchedules", None)
    print("état   " + str(a))


def aso():
    sys.path.insert(0, HERE)
    from listing import KEYWORDS, PROMO, SUBTITLE
    kw = {**KEYWORDS, **{x: KEYWORDS["en-US"] for x in ("en-GB", "en-AU", "en-CA")}}
    sub = {x: SUBTITLE["en-US"] for x in ("en-US", "en-GB", "en-AU", "en-CA")}
    ver = next(iter(call("GET", f"/v1/apps/{APP}/appStoreVersions?filter[appStoreState]=PREPARE_FOR_SUBMISSION&limit=1").get("data", [])), None)
    info = next((x for x in call("GET", f"/v1/apps/{APP}/appInfos").get("data", []) if x["attributes"].get("state") == "PREPARE_FOR_SUBMISSION"), None)
    if not ver or not info:
        failed.append("pas de version modifiable")
        return
    print("version " + ver["attributes"]["versionString"])
    for x in call("GET", f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations?limit=50").get("data", []):
        loc, cur = x["attributes"]["locale"], x["attributes"]
        if loc not in kw:
            continue
        attrs = {"keywords": kw[loc]}
        q = PROMO.get(loc)
        if q and q not in (cur.get("description") or "") and len(q) + 2 + len(cur["description"]) <= 4000:
            attrs["description"] = q + "\n\n" + cur["description"]
        ok(f"{loc} : {', '.join(attrs)}", call("PATCH", f"/v1/appStoreVersionLocalizations/{x['id']}", {"data": {"type": "appStoreVersionLocalizations", "id": x["id"], "attributes": attrs}}))
    for x in call("GET", f"/v1/appInfos/{info['id']}/appInfoLocalizations?limit=50").get("data", []):
        loc = x["attributes"]["locale"]
        if loc in sub:
            ok(f"{loc} : sous-titre", call("PATCH", f"/v1/appInfoLocalizations/{x['id']}", {"data": {"type": "appInfoLocalizations", "id": x["id"], "attributes": {"subtitle": sub[loc]}}}))


def send():
    """Envoie le test et l'événement en vérification, dans une demande à part (sans la version)."""
    exp = next((x for x in call("GET", f"/v1/apps/{APP}/appStoreVersionExperimentsV2?limit=50").get("data", []) if x["attributes"]["state"] == "PREPARE_FOR_SUBMISSION"), None)
    ev = next((x for x in call("GET", f"/v1/apps/{APP}/appEvents?limit=50").get("data", []) if x["attributes"]["eventState"] in ("DRAFT", "READY_FOR_REVIEW")), None)
    subs = call("GET", f"/v1/reviewSubmissions?filter[app]={APP}&limit=20").get("data", [])
    print("demandes " + str([x["attributes"].get("state") for x in subs]))
    if any(x["attributes"].get("state") == "READY_FOR_REVIEW" for x in subs):
        failed.append("une demande est déjà ouverte, à regarder d'abord")
        return
    sub = make("reviewSubmissions", {"platform": "IOS"}, {"app": ("apps", APP)}, "demande créée")
    n = 0
    for rel, kind, x in (("appStoreVersionExperimentV2", "appStoreVersionExperiments", exp), ("appEvent", "appEvents", ev)):
        if sub and x:
            n += make("reviewSubmissionItems", {}, {"reviewSubmission": ("reviewSubmissions", sub["id"]), rel: (kind, x["id"])}, "ajouté : " + rel) is not None
    if n:
        ok(f"ENVOYÉ ({n} élément(s))", call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {"type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}}))


def auto():
    """La version en attente sort toute seule dès l'accord d'Apple."""
    for v in call("GET", f"/v1/apps/{APP}/appStoreVersions?limit=2").get("data", []):
        if v["attributes"]["appStoreState"] != "READY_FOR_SALE":
            d = ok("sortie automatique " + v["attributes"]["versionString"], call("PATCH", f"/v1/appStoreVersions/{v['id']}", {"data": {
                "type": "appStoreVersions", "id": v["id"], "attributes": {"releaseType": "AFTER_APPROVAL"}}}))
            print("état   " + str(d and (d["attributes"].get("appStoreState"), d["attributes"].get("releaseType"))))


def start():
    """Démarre le test de captures une fois approuvé par Apple."""
    for x in call("GET", f"/v1/apps/{APP}/appStoreVersionExperimentsV2?limit=50").get("data", []):
        print("test   " + x["attributes"]["name"] + " " + x["attributes"]["state"])
        if x["attributes"]["state"] in ("ACCEPTED", "APPROVED"):
            ok("test démarré", call("PATCH", f"/v2/appStoreVersionExperiments/{x['id']}", {"data": {"type": "appStoreVersionExperiments", "id": x["id"], "attributes": {"started": True}}}))


{"test": test, "event": event, "aso": aso, "send": send, "auto": auto, "start": start}[sys.argv[1]]()
print("échecs :", failed or "aucun")
sys.exit(1 if failed else 0)
