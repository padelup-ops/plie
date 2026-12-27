"""Envoie Foldboard (RELEASE_VERSION, build RELEASE_BUILD) à la vérification, sortie automatique après accord.

Ne change que les nouveautés, le type de sortie, le chiffrement (comme les versions
précédentes : pas de chiffrement exempté) et le build joint. Pas le prix, pas les
captures, pas les catégories. Ne touche pas aux autres apps.

PREVIEWS (dossier) : y ajoute les aperçus vidéo « apercu-duo.mp4 », « apercu-ipad.mp4 » (une langue : « apercu-duo-fr.mp4 »).
SHOTS (dossier) : y ajoute les captures iPad « ipad-<langue>-N.png » ou « .jpg » (jeu APP_IPAD_PRO_3GEN_129), pour une app
qui s'ouvre à l'iPad. Les autres jeux de captures ne bougent pas.
"""
import hashlib
import json
import os
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
BUNDLE = os.environ.get("BUNDLE", "com.padelup.foldboard").strip() or "com.padelup.foldboard"
VERSION = os.environ.get("RELEASE_VERSION", "1.0.23").strip()
BUILD = os.environ.get("RELEASE_BUILD", "149").strip()

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
META = os.path.join(ROOT, os.environ.get("META", "tools/meta/foldboard.json"))
with open(META, encoding="utf-8") as f:
    LOCALES = json.load(f)["locales"]
NOTES = {loc: entry["whatsNew"] for loc, entry in LOCALES.items() if entry.get("whatsNew")}
# Nouveautés à part (fichier JSON {locale: texte}), pour les apps dont la fiche est générée.
if os.environ.get("WHATS_NEW"):
    with open(os.path.join(ROOT, os.environ["WHATS_NEW"]), encoding="utf-8") as f:
        NOTES = json.load(f)
# Aussi la description, les mots-clés et le texte promotionnel de la fiche (SET_LISTING=1), et la note pour Apple.
SET_LISTING = os.environ.get("SET_LISTING") == "1"
REVIEW_NOTES = None
if os.environ.get("REVIEW_NOTES"):
    with open(os.path.join(ROOT, os.environ["REVIEW_NOTES"]), encoding="utf-8") as f:
        REVIEW_NOTES = json.load(f)["reviewNotes"]

token, token_made = None, 0


def bearer():
    """Le jeton d'accès, refait toutes les dix minutes (Apple n'en accepte pas de plus de vingt) : l'attente du
    traitement des aperçus vidéo peut durer plus longtemps."""
    global token, token_made
    if token is None or time.time() - token_made > 600:
        token_made = int(time.time())
        token = jwt.encode(
            {"iss": os.environ["ASC_ISSUER_ID"], "iat": token_made, "exp": token_made + 1200, "aud": "appstoreconnect-v1"},
            os.environ["ASC_PRIVATE_KEY"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    return token


problems = []


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path if path.startswith("/") else path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + bearer(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            errs = json.loads(text).get("errors", [])
            detail = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in errs) or text[:800]
        except Exception:
            detail = text[:800]
        return {"error": e.code, "detail": detail}


def step(label, result, tolerate=()):
    if isinstance(result, dict) and "error" in result:
        if any(t in result["detail"] for t in tolerate):
            print(f"ok     {label} (déjà fait)")
            return result
        problems.append(label)
        print(f"ÉCHEC  {label} -> HTTP {result['error']} {result['detail'][:500]}")
    else:
        print(f"ok     {label}")
    return result


def note_for(locale):
    if locale in NOTES:
        return NOTES[locale]
    lang = locale.split("-")[0]
    for key, text in NOTES.items():
        if key == lang or key.startswith(lang + "-"):
            return text
    return NOTES.get("en-US")


apps = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}&limit=5").get("data", [])
if not apps:
    print("app introuvable")
    raise SystemExit(1)
app_id = apps[0]["id"]
print("APP", app_id, apps[0]["attributes"].get("name"))

# CANCEL_PENDING=1 : retire d'abord la demande de vérification en attente (pour remplacer le build).
# CANCEL_PENDING=only : la retire et s'arrête là, sans rien renvoyer.
CANCEL = os.environ.get("CANCEL_PENDING", "").strip()
if CANCEL in ("1", "only"):
    waiting = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[state]=WAITING_FOR_REVIEW,IN_REVIEW,READY_FOR_REVIEW&limit=10").get("data", [])
    for sub in waiting:
        step(f"demande {sub['id']} retirée", call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {
            "type": "reviewSubmissions", "id": sub["id"], "attributes": {"canceled": True}}}))
    for attempt in range(30):
        left = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[state]=WAITING_FOR_REVIEW,IN_REVIEW,CANCELING&limit=10").get("data", [])
        if not left:
            break
        print("retrait en cours", [x["attributes"].get("state") for x in left])
        time.sleep(10)
    if CANCEL == "only":
        vs = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=5").get("data", [])
        print("versions", [(v["attributes"].get("versionString"), v["attributes"].get("appStoreState")) for v in vs])
        print("RETIRÉE, rien renvoyé" if not problems else "RETRAIT INCOMPLET")
        raise SystemExit(1 if problems else 0)

existing = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&filter[versionString]={VERSION}&limit=5").get("data", [])
if existing:
    version = existing[0]
    print("version déjà là", version["attributes"].get("appStoreState"), version["attributes"].get("releaseType"))
else:
    all_v = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])
    print("versions", [(v["attributes"].get("versionString"), v["attributes"].get("appStoreState")) for v in all_v])
    editable = [v for v in all_v if v["attributes"].get("appStoreState") in
                ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY")]
    if editable and editable[0]["attributes"].get("versionString") != VERSION:
        ev = editable[0]
        renamed = step(f"version {ev['attributes'].get('versionString')} renommée en {VERSION}",
                       call("PATCH", f"/v1/appStoreVersions/{ev['id']}", {"data": {
                           "type": "appStoreVersions", "id": ev["id"],
                           "attributes": {"versionString": VERSION, "releaseType": "AFTER_APPROVAL"}}}))
        version = ev if "error" not in renamed else None
    else:
        created = step(f"version {VERSION} créée", call("POST", "/v1/appStoreVersions", {"data": {
            "type": "appStoreVersions",
            "attributes": {"platform": "IOS", "versionString": VERSION, "releaseType": "AFTER_APPROVAL"},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
        version = created.get("data")
if not version:
    raise SystemExit(1)
vid = version["id"]
step("sortie automatique après accord", call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {
    "type": "appStoreVersions", "id": vid, "attributes": {"releaseType": "AFTER_APPROVAL"}}}))

for loc in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50").get("data", []):
    locale = loc["attributes"]["locale"]
    text = note_for(locale)
    if not text:
        problems.append(f"nouveautés {locale}")
        print(f"ÉCHEC  nouveautés {locale} : pas de texte")
        continue
    attrs = {"whatsNew": text}
    if SET_LISTING:
        meta = LOCALES.get(locale) or next((v for k, v in LOCALES.items() if k.split("-")[0] == locale.split("-")[0]), None)
        if meta:
            for src, dst in (("description", "description"), ("keywords", "keywords"), ("promo", "promotionalText")):
                if meta.get(src):
                    attrs[dst] = meta[src]
    step(f"fiche {locale}", call("PATCH", f"/v1/appStoreVersionLocalizations/{loc['id']}", {"data": {
        "type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": attrs}}))

# Captures iPad (SHOTS=dossier) : un jeu par langue, remplacé seulement si les fichiers ont changé.
SHOTS = os.environ.get("SHOTS", "").strip()
if SHOTS:
    shots_dir = os.path.join(ROOT, SHOTS)
    waiting_ids = []
    for loc in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50").get("data", []):
        locale = loc["attributes"]["locale"]
        def shot(code, i):
            return next((f for f in (os.path.join(shots_dir, f"ipad-{code}-{i}.{ext}") for ext in ("png", "jpg")) if os.path.exists(f)), None)
        lang = next((c for c in (locale, locale.split("-")[0]) if shot(c, 1)), "en")
        files = [f for f in (shot(lang, i) for i in range(1, 11)) if f]
        if not files:
            problems.append(f"captures iPad {locale}")
            print(f"ÉCHEC  captures iPad {locale} : pas de fichier")
            continue
        sets = call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets?limit=50").get("data", [])
        shot_set = next((x for x in sets if x["attributes"].get("screenshotDisplayType") == "APP_IPAD_PRO_3GEN_129"), None)
        if not shot_set:
            made = step(f"jeu de captures iPad {locale}", call("POST", "/v1/appScreenshotSets", {"data": {
                "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": "APP_IPAD_PRO_3GEN_129"},
                "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}}))
            if "error" in made:
                continue
            shot_set = made["data"]
        have = call("GET", f"/v1/appScreenshotSets/{shot_set['id']}/appScreenshots?limit=50").get("data", [])
        wanted = sorted(hashlib.md5(open(f, "rb").read()).hexdigest() for f in files)
        if wanted == sorted((x["attributes"].get("sourceFileChecksum") or "") for x in have):
            print(f"ok     {len(files)} capture(s) iPad {locale} déjà à jour")
            continue
        for old in have:
            call("DELETE", f"/v1/appScreenshots/{old['id']}")
        sent = 0
        for f in files:
            data = open(f, "rb").read()
            made = call("POST", "/v1/appScreenshots", {"data": {
                "type": "appScreenshots", "attributes": {"fileName": os.path.basename(f), "fileSize": len(data)},
                "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": shot_set["id"]}}}}})
            if "error" in made:
                step(f"capture {os.path.basename(f)} ({locale})", made)
                continue
            sid = made["data"]["id"]
            for op in made["data"]["attributes"].get("uploadOperations", []):
                req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                             headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
                urllib.request.urlopen(req).read()
            done = call("PATCH", f"/v1/appScreenshots/{sid}", {"data": {"type": "appScreenshots", "id": sid, "attributes": {
                "uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
            if "error" in done:
                step(f"capture {os.path.basename(f)} ({locale})", done)
            else:
                sent += 1
                waiting_ids.append((sid, f"{os.path.basename(f)} {locale}"))
        print(f"ok     {sent} capture(s) iPad {locale}" if sent == len(files) else f"ÉCHEC  captures iPad {locale} : {sent}/{len(files)}")
        if sent != len(files):
            problems.append(f"captures iPad {locale}")
    # Apple traite chaque image : on attend qu'elles soient prêtes avant d'envoyer la version.
    for attempt in range(30):
        states = {}
        for sid, label in waiting_ids:
            st = ((call("GET", f"/v1/appScreenshots/{sid}").get("data", {}).get("attributes", {}).get("assetDeliveryState")) or {}).get("state")
            states[label] = st
        pending = [k for k, v in states.items() if v not in ("COMPLETE", "FAILED")]
        failed = [k for k, v in states.items() if v == "FAILED"]
        if failed:
            problems.append("captures iPad refusées")
            print("ÉCHEC  captures iPad refusées", failed)
            break
        if not pending:
            if waiting_ids:
                print(f"ok     {len(waiting_ids)} captures iPad traitées")
            break
        print("captures iPad en traitement", len(pending))
        time.sleep(10)
    if problems:
        # Sans captures iPad, Apple refuse la version : on n'envoie rien.
        print("À REVOIR", ", ".join(problems))
        raise SystemExit(1)

# Aperçus vidéo (PREVIEWS=dossier) : « apercu-duo.mp4 » et « apercu-ipad.mp4 » (ou « apercu-duo-<langue>.mp4 »), un par
# type d'écran et par langue, remplacés seulement si le fichier a changé. Si Apple en refuse un, rien n'est envoyé.
PREVIEWS = os.environ.get("PREVIEWS", "").strip()
PREVIEW_TYPES = {"duo": "IPHONE_DUO", "ipad": "IPAD_PRO_3GEN_129", "iphone": "IPHONE_67"}
POSTER = os.environ.get("PREVIEW_POSTER", "").strip()   # l'image d'affiche, « 00:00:03:00 »
if PREVIEWS:
    films_dir = os.path.join(ROOT, PREVIEWS)
    waiting_ids = []
    for loc in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50").get("data", []):
        locale = loc["attributes"]["locale"]
        sets = call("GET", f"/v1/appStoreVersionLocalizations/{loc['id']}/appPreviewSets?limit=50").get("data", [])
        for device, kind in PREVIEW_TYPES.items():
            f = next((x for x in (os.path.join(films_dir, f"apercu-{device}{tail}.mp4") for tail in (f"-{locale}", f"-{locale.split('-')[0]}", ""))
                      if os.path.exists(x)), None)
            if not f:
                continue
            data = open(f, "rb").read()
            digest = hashlib.md5(data).hexdigest()
            film_set = next((x for x in sets if x["attributes"].get("previewType") == kind), None)
            if not film_set:
                made = step(f"jeu d'aperçus {kind} {locale}", call("POST", "/v1/appPreviewSets", {"data": {
                    "type": "appPreviewSets", "attributes": {"previewType": kind},
                    "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}}))
                if "error" in made:
                    continue
                film_set = made["data"]
            have = call("GET", f"/v1/appPreviewSets/{film_set['id']}/appPreviews?limit=50").get("data", [])
            if [x["attributes"].get("sourceFileChecksum") for x in have] == [digest]:
                print(f"ok     aperçu {kind} {locale} déjà à jour")
                waiting_ids.append((have[0]["id"], f"{kind} {locale}"))
                continue
            for old in have:
                call("DELETE", f"/v1/appPreviews/{old['id']}")
            attrs = {"fileName": os.path.basename(f), "fileSize": len(data), "mimeType": "video/mp4"}
            if POSTER:
                attrs["previewFrameTimeCode"] = POSTER
            made = call("POST", "/v1/appPreviews", {"data": {"type": "appPreviews", "attributes": attrs,
                        "relationships": {"appPreviewSet": {"data": {"type": "appPreviewSets", "id": film_set["id"]}}}}})
            if "error" in made:
                step(f"aperçu {kind} {locale}", made)
                continue
            pid = made["data"]["id"]
            for op in made["data"]["attributes"].get("uploadOperations", []):
                req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                             headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
                urllib.request.urlopen(req).read()
            done = step(f"aperçu {kind} {locale} déposé ({len(data) // 1000} ko)", call("PATCH", f"/v1/appPreviews/{pid}", {"data": {
                "type": "appPreviews", "id": pid, "attributes": {"uploaded": True, "sourceFileChecksum": digest}}}))
            if "error" not in done:
                waiting_ids.append((pid, f"{kind} {locale}"))
    # Apple traite chaque film (quelques minutes) : la version ne part qu'une fois tous prêts.
    pending = []
    for attempt in range(270):
        states, errors = {}, {}
        for pid, label in waiting_ids:
            a = call("GET", f"/v1/appPreviews/{pid}").get("data", {}).get("attributes", {})
            d = a.get("videoDeliveryState") or a.get("assetDeliveryState") or {}
            states[label] = d.get("state")
            if d.get("errors"):
                errors[label] = d["errors"]
        pending = [k for k, v in states.items() if v not in ("COMPLETE", "FAILED")]
        failed = [k for k, v in states.items() if v == "FAILED"]
        if failed:
            problems.append("aperçus refusés")
            print("ÉCHEC  aperçus refusés", json.dumps({k: errors.get(k) for k in failed}, ensure_ascii=False)[:3000])
            break
        if not pending:
            print(f"ok     {len(waiting_ids)} aperçus traités" if waiting_ids else "ÉCHEC  aucun aperçu déposé")
            if not waiting_ids:
                problems.append("aucun aperçu")
            # L'image d'affiche se règle une fois le film traité (Apple remet la sienne à 5 s) ; sans gravité si refusé.
            for pid, label in waiting_ids if POSTER else []:
                r = call("PATCH", f"/v1/appPreviews/{pid}", {"data": {"type": "appPreviews", "id": pid, "attributes": {"previewFrameTimeCode": POSTER}}})
                got = r.get("data", {}).get("attributes", {}).get("previewFrameTimeCode") if "error" not in r else f"refusée ({r['detail'][:120]})"
                print(f"affiche {label} : {got}")
            break
        if attempt % 6 == 0:
            print("aperçus en traitement", len(pending), sorted(set(states.values()), key=str))
        time.sleep(10)
    else:
        problems.append("aperçus encore en traitement")
        print("ÉCHEC  aperçus encore en traitement", pending)
    if problems:
        print("À REVOIR", ", ".join(problems))
        raise SystemExit(1)

if REVIEW_NOTES:
    det = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
    if det:
        step("note pour Apple", call("PATCH", f"/v1/appStoreReviewDetails/{det['id']}", {"data": {
            "type": "appStoreReviewDetails", "id": det["id"], "attributes": {"notes": REVIEW_NOTES}}}))
    else:
        problems.append("note pour Apple")
        print("ÉCHEC  note pour Apple : pas de fiche de vérification")

build = None
states = []
for attempt in range(40):
    builds = call("GET", f"/v1/builds?filter[app]={app_id}&filter[version]={BUILD}&limit=5").get("data", [])
    states = [b["attributes"].get("processingState") for b in builds]
    build = next((b for b in builds if b["attributes"].get("processingState") == "VALID"), None)
    print(f"build {BUILD}", states or "introuvable", f"essai {attempt + 1}")
    if build or any(s in ("FAILED", "INVALID") for s in states):
        break
    time.sleep(30)
if not build:
    print("ÉCHEC build pas prêt")
    raise SystemExit(1)
bid = build["id"]
enc = build["attributes"].get("usesNonExemptEncryption")
print("chiffrement", enc)
if enc is None:
    step("chiffrement : aucun, comme les versions précédentes", call("PATCH", f"/v1/builds/{bid}", {"data": {
        "type": "builds", "id": bid, "attributes": {"usesNonExemptEncryption": False}}}))
elif enc is False:
    print("ok     chiffrement déjà à non")
else:
    problems.append("chiffrement")
    print("ÉCHEC  chiffrement inattendu", enc)

step(f"build {BUILD} joint", call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build",
     {"data": {"type": "builds", "id": bid}}))

subs = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[state]=READY_FOR_REVIEW,UNRESOLVED_ISSUES,WAITING_FOR_REVIEW&limit=10").get("data", [])
open_sub = next((s for s in subs if s["attributes"].get("state") in ("READY_FOR_REVIEW", "UNRESOLVED_ISSUES")), None)
if open_sub:
    sub_id = open_sub["id"]
    print("demande ouverte", sub_id, open_sub["attributes"].get("state"))
else:
    made = step("demande de vérification créée", call("POST", "/v1/reviewSubmissions", {"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
    if "error" in made:
        raise SystemExit(1)
    sub_id = made["data"]["id"]
step("version ajoutée à la demande", call("POST", "/v1/reviewSubmissionItems", {"data": {
    "type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
        "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}),
     tolerate=("already", "ENTITY_ERROR"))
step("ENVOI À LA VÉRIFICATION", call("PATCH", f"/v1/reviewSubmissions/{sub_id}", {"data": {
    "type": "reviewSubmissions", "id": sub_id, "attributes": {"submitted": True}}}))

time.sleep(5)
final = call("GET", f"/v1/appStoreVersions/{vid}").get("data", {}).get("attributes", {})
attached = call("GET", f"/v1/appStoreVersions/{vid}/build").get("data") or {}
batts = attached.get("attributes") or {}
sub_now = call("GET", f"/v1/reviewSubmissions/{sub_id}").get("data", {}).get("attributes", {})
locs = call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations?limit=50").get("data", [])
print("READBACK versionState", final.get("appStoreState"))
print("READBACK releaseType", final.get("releaseType"))
print("READBACK version", final.get("versionString"))
print("READBACK build", batts.get("version"), batts.get("processingState"), "encryption", batts.get("usesNonExemptEncryption"))
print("READBACK submissionId", sub_id)
print("READBACK submissionState", sub_now.get("state"))
for loc in locs:
    text = (loc["attributes"].get("whatsNew") or "").replace("\n", " ")
    print("READBACK whatsNew", loc["attributes"].get("locale"), text[:90])
if problems:
    print("À REVOIR", ", ".join(problems))
    raise SystemExit(1)
print("SOUMIS")
