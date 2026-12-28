"""SUBFLIP : prépare la mise en vente de l'app sur l'App Store, puis la soumet à Apple.

Quatre façons de le lancer (variable RELEASE_MODE) :
- check (par défaut) : lit la fiche chez Apple et dit ce qui manque. Ne change rien.
- prepare : remplit ce que l'outil sait remplir — textes en anglais et en français, adresses, catégories,
  classification par âge, prix (gratuit), pays, captures d'écran, build, note pour l'examen — et dit ce qui
  reste à faire à la main. Ne soumet rien.
- submit : fait comme prepare, puis soumet la version à l'examen d'Apple, avec l'achat intégré, seulement s'il
  ne manque rien de ce que l'outil peut voir. La première version d'une app doit partir avec son premier achat :
  si l'outil ne peut pas joindre l'achat, il ne soumet rien.
- withdraw : retire de l'examen d'Apple la soumission en attente (pour changer de build, par exemple). La fiche
  et ses réglages restent ; la version redevient modifiable et se resoumet avec submit.
Une mise à jour : quand la version de la fiche est en vente et qu'Apple a validé un build d'un numéro plus grand,
prepare et submit ouvrent la version suivante et y mettent les « Nouveautés » (store/listing/<langue>/whatsnew.txt).
Tant qu'une version est chez Apple, rien n'est ouvert.
Relançable sans risque : chaque étape regarde d'abord ce qui existe.

Ce que l'outil ne remplit jamais, parce que cela engage la personne qui publie l'app ou donne ses coordonnées :
la mention de copyright, la déclaration sur les contenus de tiers, le contact pour l'examen. Ce qu'il ne voit
pas, parce qu'Apple ne l'ouvre pas à son API : les réponses « Confidentialité de l'app », les contrats.

Le rapport est public : il ne montre aucune coordonnée ni aucun nom, seulement « renseigné » ou « à saisir ».

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, BUNDLE_ID (celui d'Origamo, pour trouver le préfixe).
RELEASE_BUILD (facultatif) : le numéro du build à mettre en vente ; absent, le dernier validé par Apple.
"""
import hashlib
import json
import os
import struct
import sys
import time
import urllib.error
import urllib.request

import jwt

API = "https://api.appstoreconnect.apple.com"
HERE = os.path.dirname(os.path.abspath(__file__))
STORE = os.path.join(HERE, "..", "store")
MODE = (os.environ.get("RELEASE_MODE") or "check").strip().lower()
if MODE not in ("check", "prepare", "submit", "withdraw"):
    sys.exit("ÉCHEC  mode inconnu : %r (check, prepare, submit ou withdraw)" % MODE)
WRITE = MODE != "check"
ASKED_BUILD = (os.environ.get("RELEASE_BUILD") or "").strip()

SITE = "https://subflip.netlify.app"
LOCALES = {"en-US": "en", "fr-FR": "fr"}   # la langue chez Apple -> le dossier des captures et des textes
LIMITS = {"subtitle": 30, "promo": 170, "keywords": 100, "description": 4000, "whatsnew": 4000}
# Les captures : l'emplacement chez Apple, le dossier dans store/screenshots/<langue>/, la taille, le nom du rapport.
SETS = (("APP_IPHONE_67", "", (1290, 2796), "iPhone"), ("APP_IPAD_PRO_3GEN_129", "ipad", (2064, 2752), "iPad"),
        ("APP_IPHONE_DUO", "duo", (2007, 2853), "iPhone Duo"), ("APP_WATCH_SERIES_10", "watch", (416, 496), "Apple Watch"))
CATEGORIES = ("FINANCE", "PRODUCTIVITY")
PRODUCT = "Subflip Pro"
# Ce que l'équipe de vérification doit savoir pour essayer l'app. Écrit si le champ est vide, ou s'il garde une ancienne
# note de cet outil (reconnue à son début). Une autre note est gardée.
NOTES = ("Subflip is a subscription tracker: people add their subscriptions and see them on a calendar, each one as a "
         "coin on the day it is billed. There is no account and no sign-in, and the app makes no network request of "
         "its own: everything is stored on the device.\n\n"
         "To add a subscription, tap + at the bottom right. \"Finding subscriptions\" in Settings reads the lines of a "
         "bank statement that the person pastes, on the device, and keeps nothing of it. The app never connects to "
         "a bank.\n\n"
         "Subflip Pro is a one-time purchase (non-consumable), not a subscription. The free version holds "
         "5 subscriptions; Subflip Pro removes that limit and unlocks the Home Screen widgets and the Apple Watch complications. To reach the "
         "purchase screen: tap the gear at the top right to open Settings, then Unlock on the Subflip Pro row. It "
         "also opens when you add one more with 5 subscriptions already there. Restore my purchase is on the same "
         "screen.\n\n"
         "Payment reminders are local notifications scheduled on the device. The app asks for the notification "
         "permission only when reminders are turned on: gear, then Payment reminders.\n\n"
         "On iPad and on an open iPhone Duo, the calendar stays on the left and everything else opens on the right. "
         "The Apple Watch app is free: it shows what is left to pay this month, the month and the next payments. The "
         "iPhone sends it that list directly over Watch Connectivity; it goes through no server. Open the iPhone app "
         "once after installing the watch app.")
OUR_NOTE = "Subflip is a subscription tracker"

# Les questions de classification par âge. Subflip n'a rien de tout cela : la réponse est partout « aucun » ou « non ».
AGE_LEVELS = {"alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons",
              "horrorOrFearThemes", "matureOrSuggestiveThemes", "medicalOrTreatmentInformation",
              "profanityOrCrudeHumor", "sexualContentGraphicAndNudity", "sexualContentOrNudity",
              "violenceCartoonOrFantasy", "violenceRealistic", "violenceRealisticProlongedGraphicOrSadistic"}
AGE_YES_NO = {"advertising", "ageAssurance", "datingAndRelationships", "gambling", "healthOrWellnessTopics", "lootBox",
              "messagingAndChat", "parentalControls", "sharedLocation", "socialMedia", "socialMediaAgeRestricted",
              "unrestrictedWebAccess", "userGeneratedContent"}
# Des réglages facultatifs, pas des questions : laissés tels quels.
AGE_FREE = {"ageRatingOverride", "ageRatingOverrideV2", "developerAgeRatingInfoUrl", "gracRatingClassificationNumber",
            "kidsAgeBand", "koreaAgeRatingOverride", "seventeenPlus"}

# Les états d'une version : celles qu'on peut encore remplir, celles qui sont chez Apple, celles qui sont sorties.
EDITABLE = ("PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED",
            "INVALID_BINARY")
AT_APPLE = ("WAITING_FOR_REVIEW", "IN_REVIEW", "WAITING_FOR_EXPORT_COMPLIANCE", "PENDING_DEVELOPER_RELEASE",
            "PENDING_APPLE_RELEASE", "ACCEPTED", "PROCESSING_FOR_APP_STORE", "PROCESSING_FOR_DISTRIBUTION")
ON_SALE = ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")

problems = []   # ce qui a échoué
todo = []       # ce que l'outil ferait en mode prepare
by_hand = []    # ce qui reste à faire à la main, vu par l'outil


def listing(locale, name):
    with open(os.path.join(STORE, "listing", locale, name + ".txt"), encoding="utf8") as f:
        return f.read().strip()


def png(blob):
    """(largeur, hauteur, couche de transparence ?) d'un PNG, ou None si ce n'en est pas un."""
    if blob[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    width, height = struct.unpack(">II", blob[16:24])
    alpha, at = blob[25] in (4, 6), 8
    while at + 8 <= len(blob):
        size, kind = struct.unpack(">I4s", blob[at:at + 8])
        if kind == b"tRNS":
            alpha = True
        if kind == b"IDAT":
            break
        at += 12 + size
    return width, height, alpha


# Ce que le dépôt apporte : les textes et les captures. Vérifiés avant de parler à Apple.
TEXTS = {locale: {name: listing(locale, name) for name in LIMITS} for locale in LOCALES}
SHOTS = {}
for locale, folder in LOCALES.items():
    for name, limit in LIMITS.items():
        if not TEXTS[locale][name] or len(TEXTS[locale][name]) > limit:
            sys.exit("ÉCHEC  texte %s (%s) : %d caractères, %d au plus et pas vide"
                     % (name, locale, len(TEXTS[locale][name]), limit))
    for display, sub, size, device in SETS:
        where = os.path.join(STORE, "screenshots", folder, sub)
        files = sorted(f for f in os.listdir(where) if f.endswith(".png")) if os.path.isdir(where) else []
        if not files and not WRITE:   # en regardant seulement, une absence est dite sans tout arrêter
            print("manque captures %s %s" % (device, locale))
            continue
        if not 1 <= len(files) <= 10:
            sys.exit("ÉCHEC  captures %s %s : %d image(s), il en faut de 1 à 10" % (locale, device, len(files)))
        SHOTS[locale, display] = []
        for name in files:
            with open(os.path.join(where, name), "rb") as f:
                blob = f.read()
            info = png(blob)
            if info is None or info[:2] != size or info[2]:
                sys.exit("ÉCHEC  capture %s/%s/%s : il faut un PNG de %d × %d sans couche de transparence"
                         % (folder, sub, name, size[0], size[1]))
            SHOTS[locale, display].append((name, blob, hashlib.md5(blob).hexdigest()))

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None):
    if not WRITE and method != "GET":
        raise RuntimeError("écriture en mode vérification : " + method + " " + path)
    req = urllib.request.Request(path if path.startswith("https://") else API + path, method=method,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode(errors="replace")
        try:
            errors = json.loads(text).get("errors", [])
        except ValueError:
            return {"error": e.code, "detail": text[:400]}
        lines = []
        for x in errors:
            lines.append("%s: %s" % (x.get("code"), x.get("detail")))
            # Quand une soumission est refusée, Apple range ici la liste de ce qui manque.
            for more in ((x.get("meta") or {}).get("associatedErrors") or {}).values():
                lines += ["%s: %s" % (y.get("code"), y.get("detail")) for y in more]
        return {"error": e.code, "detail": "; ".join(lines)}
    except (urllib.error.URLError, OSError) as e:
        return {"error": 0, "detail": "pas de réponse (%s)" % e}


def read(label, path):
    """Une lecture chez Apple. Rend la réponse ; {} si la chose n'existe pas ; None si la lecture a échoué."""
    r = call("GET", path)
    if "error" not in r:
        return r
    if r["error"] == 404:
        return {}
    problems.append("lecture : " + label)
    print("ÉCHEC  lecture : %s -> HTTP %s %s" % (label, r["error"], r["detail"]))
    return None


def step(label, r):
    """Affiche le résultat d'une écriture et dit si elle a réussi."""
    ok = "error" not in r
    if not ok:
        problems.append(label)
    print(("ok     " if ok else "ÉCHEC  ") + label, "" if ok else "-> HTTP %s %s" % (r.get("error"), r.get("detail")))
    return ok


def write(label, method, path, body=None):
    """Une écriture chez Apple : faite en mode prepare ou submit, seulement annoncée en mode check."""
    if not WRITE:
        todo.append(label)
        print("à faire  " + label)
        return None
    r = call(method, path, body)
    return r if step(label, r) else None


def hand(label):
    by_hand.append(label)
    print("À LA MAIN  " + label)


def pages(path):
    """Toutes les lignes d'une liste d'Apple, page après page."""
    rows = []
    while path and len(rows) < 5000:
        r = call("GET", path)
        rows += r.get("data") or []
        path = (r.get("links") or {}).get("next")
    return rows


def rel(kind, ident):
    return {"data": {"type": kind, "id": ident}}


def state_of(row):
    at = row.get("attributes") or {}
    return at.get("appVersionState") or at.get("state") or at.get("appStoreState")


def number(text):
    """« 1.10.0 » en nombres, pour comparer deux versions."""
    return tuple(int(x) if x.isdigit() else 0 for x in (text or "0").split("."))


def finish(text, code=0):
    print("BILAN  " + text)
    sys.exit(code)


print("mode :", MODE)
base = os.environ["BUNDLE_ID"].rsplit(".", 1)[0]
bundle = base + "." + (os.environ.get("APP_SUFFIX") or "subflip")
r = call("GET", "/v1/apps?filter[bundleId]=" + bundle)
if "error" in r:
    finish("App Store Connect ne répond pas : HTTP %s %s" % (r["error"], r["detail"]), 1)
apps = [a for a in r.get("data", []) if a["attributes"].get("bundleId") == bundle]
if not apps:
    finish("la fiche de l'app n'existe pas sur App Store Connect : la créer d'abord (store/README.md).")
app = apps[0]
app_id = app["id"]
print("FICHE  ok", app_id, "|", app["attributes"].get("name"))

# 1. La version à remplir
versions = call("GET", "/v1/apps/%s/appStoreVersions?filter[platform]=IOS&limit=20" % app_id)
if "error" in versions:
    finish("les versions ne se lisent pas : HTTP %s %s" % (versions["error"], versions["detail"]), 1)
versions = versions.get("data", [])
for v in versions:
    print("VERSION", v["attributes"].get("versionString"), "|", state_of(v))


def purchase_line():
    """L'état de l'achat intégré, en une ligne."""
    r = call("GET", "/v1/apps/%s/inAppPurchasesV2?limit=50" % app_id)
    now = next(((p.get("attributes") or {}).get("state") for p in r.get("data") or []
                if (p.get("attributes") or {}).get("productId") == bundle + ".pro"), None)
    print("ACHAT ", PRODUCT, "|", now or "introuvable")


if MODE == "withdraw":
    r = call("GET", "/v1/reviewSubmissions?filter[app]=%s&filter[platform]=IOS&limit=20" % app_id)
    if "error" in r:
        finish("les soumissions ne se lisent pas : HTTP %s %s" % (r["error"], r["detail"]), 1)
    waiting = [x for x in r.get("data") or [] if state_of(x) in ("WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES")]
    if not waiting:
        purchase_line()
        finish("aucune soumission n'attend chez Apple : rien à retirer.")
    for x in waiting:
        print("EXAMEN ", state_of(x))
        if not step("soumission retirée de l'examen", call("PATCH", "/v1/reviewSubmissions/" + x["id"], {"data": {
                "type": "reviewSubmissions", "id": x["id"], "attributes": {"canceled": True}}})):
            finish("Apple a refusé le retrait (ligne ÉCHEC ci-dessus).", 1)
    for _ in range(12):   # Apple met quelques secondes à rendre la version
        time.sleep(5)
        again = call("GET", "/v1/apps/%s/appStoreVersions?filter[platform]=IOS&limit=20" % app_id).get("data") or []
        if again and not any(state_of(v) in AT_APPLE for v in again):
            break
    for v in again:
        print("VERSION", v["attributes"].get("versionString"), "|", state_of(v))
    purchase_line()
    if any(state_of(v) in AT_APPLE for v in again):
        finish("retrait demandé, mais la version est encore chez Apple : relancer une vérification dans un moment.", 1)
    finish("la version est retirée de l'examen : elle se modifie de nouveau, et se resoumet avec submit.")

def next_version(live):
    """La mise à jour à ouvrir : le numéro du dernier build validé, s'il dépasse la version en vente."""
    r = call("GET", "/v1/builds?filter[app]=%s&sort=-uploadedDate&limit=20&include=preReleaseVersion" % app_id)
    if "error" in r:
        finish("les builds ne se lisent pas : HTTP %s %s" % (r["error"], r["detail"]), 1)
    trains = {x["id"]: (x.get("attributes") or {}).get("version") for x in r.get("included") or []}
    for b in r.get("data") or []:
        at = b["attributes"]
        if at.get("processingState") != "VALID" or at.get("expired") or ASKED_BUILD not in ("", at.get("version")):
            continue
        train = trains.get((((b.get("relationships") or {}).get("preReleaseVersion") or {}).get("data") or {}).get("id"))
        return train if number(train) > number(live) else None
    return None


version = next((v for v in versions if state_of(v) in EDITABLE), None)
on_sale = max((v["attributes"].get("versionString") for v in versions if state_of(v) in ON_SALE), key=number, default=None)
if version is None and on_sale and not any(state_of(v) in AT_APPLE for v in versions):
    coming = next_version(on_sale)
    if coming:
        made = write("version %s ouverte (la %s est en vente)" % (coming, on_sale), "POST", "/v1/appStoreVersions", {"data": {
            "type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": coming,
                                                       "releaseType": "AFTER_APPROVAL"},
            "relationships": {"app": rel("apps", app_id)}}})
        if made is None:
            purchase_line()
            finish("la version %s est en vente ; la mise à jour %s n'est pas ouverte." % (on_sale, coming), 1 if problems else 0)
        version = made["data"]
if version is None:
    busy = next((v for v in versions if state_of(v) in AT_APPLE), None)
    live = next((v for v in versions if state_of(v) in ON_SALE), None)
    if busy:
        purchase_line()
        finish("la version %s est chez Apple (%s) : rien à remplir." % (busy["attributes"].get("versionString"), state_of(busy)))
    if live:
        finish("la version %s est en vente : rien à remplir." % live["attributes"].get("versionString"))
    finish("aucune version à remplir sur la fiche.", 1)
vid = version["id"]

# 2. Le build : le dernier que Apple a fini de traiter, ou celui qu'on a demandé
build = None
r = read("builds", "/v1/builds?filter[app]=%s&sort=-uploadedDate&limit=20&include=preReleaseVersion" % app_id)
if r is not None:
    trains = {x["id"]: (x.get("attributes") or {}).get("version")
              for x in r.get("included", []) if x.get("type") == "preReleaseVersions"}
    rows = r.get("data") or []
    for n, b in enumerate(rows):
        at = b["attributes"]
        b["train"] = trains.get((((b.get("relationships") or {}).get("preReleaseVersion") or {}).get("data") or {}).get("id"))
        if n < 5:
            print("BUILD  %s (%s) | %s%s" % (b["train"] or "?", at.get("version"), at.get("processingState"),
                                            " | expiré" if at.get("expired") else ""))
    usable = [b for b in rows if b["attributes"].get("processingState") == "VALID" and not b["attributes"].get("expired")]
    if ASKED_BUILD:
        usable = [b for b in usable if b["attributes"].get("version") == ASKED_BUILD]
    build = usable[0] if usable else None
    if not rows:
        print("BUILDS aucun build reçu par Apple pour l'instant")
if build is None:
    by_hand.append("un build validé par Apple")
    if r is not None:
        print("MANQUE  un build validé par Apple%s : envoyer un build sur TestFlight, attendre la fin de son traitement, "
              "puis relancer." % (" avec le numéro " + ASKED_BUILD if ASKED_BUILD else ""))
elif build["train"] and version["attributes"].get("versionString") != build["train"]:
    # La version de la fiche prend le numéro que porte le build.
    write("numéro de version : %s au lieu de %s (celui du build)" % (build["train"], version["attributes"].get("versionString")),
          "PATCH", "/v1/appStoreVersions/" + vid,
          {"data": {"type": "appStoreVersions", "id": vid, "attributes": {"versionString": build["train"]}}})

# 3. Les textes de la version, dans chaque langue
texts = {}   # la langue -> sa fiche chez Apple
r = read("textes de la version", "/v1/appStoreVersions/%s/appStoreVersionLocalizations?limit=50" % vid)
if r is not None:
    texts = {x["attributes"]["locale"]: x for x in r.get("data") or []}
    for locale in LOCALES:
        t = TEXTS[locale]
        want = {"description": t["description"], "keywords": t["keywords"], "promotionalText": t["promo"],
                "supportUrl": SITE + "/support.html", "marketingUrl": SITE}
        if on_sale:   # Apple ne prend pas de « Nouveautés » pour la première version d'une app
            want["whatsNew"] = t["whatsnew"]
        old = texts.get(locale)
        if old is None:
            made = write("textes %s : description, mots-clés, texte promotionnel, adresses" % locale, "POST",
                         "/v1/appStoreVersionLocalizations", {"data": {
                             "type": "appStoreVersionLocalizations", "attributes": dict(want, locale=locale),
                             "relationships": {"appStoreVersion": rel("appStoreVersions", vid)}}})
            if made:
                texts[locale] = made["data"]
            continue
        change = {k: v for k, v in want.items() if (old["attributes"].get(k) or "") != v}
        if change:
            write("textes %s mis à jour : %s" % (locale, ", ".join(sorted(change))), "PATCH",
                  "/v1/appStoreVersionLocalizations/" + old["id"],
                  {"data": {"type": "appStoreVersionLocalizations", "id": old["id"], "attributes": change}})
        else:
            print("ok     textes %s déjà là" % locale)
    others = sorted(set(texts) - set(LOCALES))
    if others:
        print("       autres langues de la fiche, laissées telles quelles :", ", ".join(others))

# 4. Les informations de l'app : catégories, sous-titre, politique de confidentialité, classification par âge
r = read("informations de l'app", "/v1/apps/%s/appInfos?limit=10" % app_id)
infos = (r or {}).get("data") or []
info = next((i for i in infos if state_of(i) not in ON_SALE), infos[0] if infos else None)
if info is None:
    if r is not None:
        problems.append("informations de l'app")
        print("ÉCHEC  la fiche n'a pas d'informations d'app à remplir")
else:
    iid = info["id"]
    r = read("catégories", "/v1/appInfos/%s?include=primaryCategory,secondaryCategory" % iid)
    if r is not None:
        rels = (r.get("data") or {}).get("relationships") or {}
        now = tuple(((rels.get(k) or {}).get("data") or {}).get("id") for k in ("primaryCategory", "secondaryCategory"))
        if now == CATEGORIES:
            print("ok     catégories déjà réglées : Finance, puis Productivité")
        else:
            write("catégories : Finance, puis Productivité (aujourd'hui : %s, %s)" % (now[0] or "aucune", now[1] or "aucune"),
                  "PATCH", "/v1/appInfos/" + iid, {"data": {"type": "appInfos", "id": iid, "relationships": {
                      "primaryCategory": rel("appCategories", CATEGORIES[0]),
                      "secondaryCategory": rel("appCategories", CATEGORIES[1])}}})

    r = read("nom et sous-titre", "/v1/appInfos/%s/appInfoLocalizations?limit=50" % iid)
    if r is not None:
        have = {x["attributes"]["locale"]: x for x in r.get("data") or []}
        name = ((have.get("en-US") or {}).get("attributes") or {}).get("name") or app["attributes"].get("name") or "Subflip"
        for locale in LOCALES:
            want = {"subtitle": TEXTS[locale]["subtitle"], "privacyPolicyUrl": SITE + "/privacy.html"}
            old = have.get(locale)
            if old is None:
                write("nom, sous-titre et politique de confidentialité %s" % locale, "POST", "/v1/appInfoLocalizations",
                      {"data": {"type": "appInfoLocalizations", "attributes": dict(want, locale=locale, name=name),
                                "relationships": {"appInfo": rel("appInfos", iid)}}})
                continue
            change = {k: v for k, v in want.items() if (old["attributes"].get(k) or "") != v}
            if not old["attributes"].get("name"):
                change["name"] = name
            if change:
                write("%s mis à jour : %s" % (locale, ", ".join(sorted(change))), "PATCH",
                      "/v1/appInfoLocalizations/" + old["id"],
                      {"data": {"type": "appInfoLocalizations", "id": old["id"], "attributes": change}})
            else:
                print("ok     sous-titre et politique de confidentialité %s déjà là" % locale)

    r = read("classification par âge", "/v1/appInfos/%s/ageRatingDeclaration" % iid)
    declaration = (r or {}).get("data")
    if declaration:
        answers, unknown, other = {}, [], []
        for key, value in sorted((declaration.get("attributes") or {}).items()):
            if key in AGE_FREE:
                continue
            if key not in AGE_LEVELS and key not in AGE_YES_NO:
                if value is None:
                    unknown.append(key)
                continue
            no = "NONE" if key in AGE_LEVELS else False
            if value is None:
                answers[key] = no
            elif value != no:
                other.append("%s = %s" % (key, value))
        if answers:
            write("classification par âge : %d réponses « aucun » ou « non » (4 ans et plus)" % len(answers), "PATCH",
                  "/v1/ageRatingDeclarations/" + declaration["id"],
                  {"data": {"type": "ageRatingDeclarations", "id": declaration["id"], "attributes": answers}})
        else:
            print("ok     classification par âge déjà remplie")
        if other:
            print("       réponses déjà données autrement, laissées telles quelles :", ", ".join(other))
        if unknown:
            # Peut-être une nouvelle question d'Apple, peut-être un réglage facultatif : Apple le dira à la soumission.
            print("À VÉRIFIER  classification par âge : réglages sans réponse, que l'outil ne connaît pas (%s)" % ", ".join(unknown))
    elif r is not None:
        hand("classification par âge : le questionnaire ne se lit pas par l'outil")
    fresh = read("informations de l'app", "/v1/appInfos/" + iid)
    print("ÂGE   ", (((fresh or {}).get("data") or {}).get("attributes") or {}).get("appStoreAgeRating") or "pas encore calculé")

# 5. Le prix : gratuit (Subflip Pro est un achat dans l'app)
r = read("prix", "/v1/apps/%s/appPriceSchedule" % app_id)
if r is not None:
    prices = read("prix", "/v1/appPriceSchedules/%s/manualPrices?include=appPricePoint&limit=50" % app_id) if r.get("data") else {}
    if prices is not None:
        if prices.get("data"):
            amounts = [(x.get("attributes") or {}).get("customerPrice") for x in prices.get("included") or []
                       if x.get("type") == "appPricePoints"]
            if not amounts:
                print("ok     prix déjà fixé (montant non lu)")
            elif all(float(a or 0) == 0 for a in amounts):
                print("ok     prix déjà fixé : gratuit")
            else:
                print("ok     prix déjà fixé : payant (%s), laissé tel quel" % ", ".join(str(a) for a in amounts))
        else:
            point, path = None, "/v1/apps/%s/appPricePoints?filter[territory]=USA&limit=200" % app_id
            while path and point is None:
                chunk = call("GET", path)
                point = next((p["id"] for p in chunk.get("data") or []
                              if float((p.get("attributes") or {}).get("customerPrice") or -1) == 0), None)
                path = (chunk.get("links") or {}).get("next")
            if point is None:
                problems.append("prix")
                print("ÉCHEC  le palier « gratuit » est introuvable chez Apple")
            else:
                write("prix : gratuit", "POST", "/v1/appPriceSchedules", {
                    "data": {"type": "appPriceSchedules", "relationships": {
                        "app": rel("apps", app_id), "baseTerritory": rel("territories", "USA"),
                        "manualPrices": {"data": [{"type": "appPrices", "id": "${prix}"}]}}},
                    "included": [{"type": "appPrices", "id": "${prix}", "attributes": {"startDate": None},
                                  "relationships": {"appPricePoint": rel("appPricePoints", point)}}]})

# 6. Les pays : tous, et ceux qu'Apple ajoutera
r = read("pays", "/v1/apps/%s/appAvailabilityV2" % app_id)
if r is not None:
    rows = pages("/v2/appAvailabilities/%s/territoryAvailabilities?limit=200" % r["data"]["id"]) if r.get("data") else []
    on = sum(1 for x in rows if (x.get("attributes") or {}).get("available"))
    if on:
        print("ok     pays déjà réglés : en vente dans %d pays sur %d" % (on, len(rows)))
    else:
        lands = [t["id"] for t in pages("/v1/territories?limit=200")]
        if not lands:
            problems.append("pays")
            print("ÉCHEC  la liste des pays ne se lit pas")
        else:
            write("en vente dans les %d pays, et dans ceux qu'Apple ajoutera" % len(lands), "POST", "/v2/appAvailabilities", {
                "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True}, "relationships": {
                    "app": rel("apps", app_id),
                    "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": "${%s}" % t} for t in lands]}}},
                "included": [{"type": "territoryAvailabilities", "id": "${%s}" % t, "attributes": {"available": True},
                              "relationships": {"territory": rel("territories", t)}} for t in lands]})


# 7. Les captures d'écran, dans chaque langue
def delivered(shot):
    return ((shot.get("attributes") or {}).get("assetDeliveryState") or {}).get("state")


def send(set_id, name, blob, checksum):
    """Envoie une capture. Rend son identifiant chez Apple, ou None."""
    made = call("POST", "/v1/appScreenshots", {"data": {
        "type": "appScreenshots", "attributes": {"fileName": name, "fileSize": len(blob)},
        "relationships": {"appScreenshotSet": rel("appScreenshotSets", set_id)}}})
    if "error" in made:
        step("capture " + name, made)
        return None
    shot = made["data"]
    for op in shot["attributes"].get("uploadOperations") or []:
        req = urllib.request.Request(op["url"], method=op["method"], data=blob[op["offset"]:op["offset"] + op["length"]],
                                     headers={h["name"]: h["value"] for h in op.get("requestHeaders") or []})
        try:
            urllib.request.urlopen(req, timeout=300).read()
        except (urllib.error.URLError, OSError) as e:
            problems.append("envoi de la capture " + name)
            print("ÉCHEC  envoi de la capture %s : %s" % (name, getattr(e, "code", e)))
            return None
    done = call("PATCH", "/v1/appScreenshots/" + shot["id"], {"data": {
        "type": "appScreenshots", "id": shot["id"], "attributes": {"uploaded": True, "sourceFileChecksum": checksum}}})
    return shot["id"] if step("capture %s envoyée" % name, done) else None


shots_ready = set()   # les captures en place : (langue, emplacement)
for locale, (DISPLAY, _, _, device) in [(x, y) for x in LOCALES for y in SETS if (x, y[0]) in SHOTS]:
    files = SHOTS[locale, DISPLAY]
    what = "%s %s" % (device, locale)
    page = texts.get(locale)
    current, target = [], None
    if page is not None:
        r = read("captures " + what, "/v1/appStoreVersionLocalizations/%s/appScreenshotSets?limit=50" % page["id"])
        if r is None:
            continue
        target = next((s for s in r.get("data") or [] if s["attributes"].get("screenshotDisplayType") == DISPLAY), None)
        if target:
            current = pages("/v1/appScreenshotSets/%s/appScreenshots?limit=50" % target["id"])
    same = [(c.get("attributes") or {}).get("sourceFileChecksum") for c in current] == [f[2] for f in files]
    if same and all(delivered(c) == "COMPLETE" for c in current):
        shots_ready.add((locale, DISPLAY))
        print("ok     captures %s déjà là : %d images" % (what, len(current)))
        continue
    label = "captures %s : %d images à envoyer" % (what, len(files)) + (
        " (à la place des %d d'aujourd'hui)" % len(current) if current else "")
    if not WRITE:
        todo.append(label)
        print("à faire  " + label)
        continue
    if target is None:
        made = write("emplacement des captures %s" % what, "POST", "/v1/appScreenshotSets", {"data": {
            "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": DISPLAY},
            "relationships": {"appStoreVersionLocalization": rel("appStoreVersionLocalizations", page["id"])}}}) if page else None
        if made is None:
            if page is None:
                problems.append("captures " + what)
                print("ÉCHEC  captures %s : les textes de cette langue n'existent pas chez Apple" % what)
            continue
        target = made["data"]
    removed = [step("ancienne capture retirée (%s)" % what, call("DELETE", "/v1/appScreenshots/" + c["id"])) for c in current]
    if not all(removed):
        continue
    ids = [send(target["id"], name, blob, checksum) for name, blob, checksum in files]
    if None in ids:
        continue
    # L'ordre des images est celui des fichiers.
    step("ordre des captures %s" % what, call("PATCH", "/v1/appScreenshotSets/%s/relationships/appScreenshots" % target["id"],
                                               {"data": [{"type": "appScreenshots", "id": i} for i in ids]}))
    verdict = []
    for _ in range(36):   # Apple met quelques secondes à accepter chaque image
        time.sleep(5)
        verdict = pages("/v1/appScreenshotSets/%s/appScreenshots?limit=50" % target["id"])
        if all(delivered(c) in ("COMPLETE", "FAILED") for c in verdict) and len(verdict) == len(ids):
            break
    refused = ["%s : %s" % ((c.get("attributes") or {}).get("fileName"), "; ".join(
        "%s %s" % (e.get("code"), e.get("description")) for e in ((c["attributes"].get("assetDeliveryState") or {}).get("errors") or [])))
        for c in verdict if delivered(c) != "COMPLETE"]
    if refused or len(verdict) != len(ids):
        problems.append("captures " + what)
        print("ÉCHEC  captures %s, verdict d'Apple : %s" % (what, " | ".join(refused) or "%d images sur %d" % (len(verdict), len(ids))))
    else:
        shots_ready.add((locale, DISPLAY))
        print("ok     captures %s acceptées par Apple : %d images" % (what, len(verdict)))

# 8. Le build rattaché à la version
attached = None
r = read("build de la version", "/v1/appStoreVersions/%s/build" % vid)
if r is not None:
    attached = (r.get("data") or {}).get("id")
    if build is None:
        print("       build rattaché à la version :", "un build (gardé)" if attached else "aucun")
    elif attached == build["id"]:
        print("ok     build déjà rattaché : %s (%s)" % (build["train"], build["attributes"].get("version")))
    else:
        if write("build %s (%s) rattaché à la version" % (build["train"], build["attributes"].get("version")), "PATCH",
                 "/v1/appStoreVersions/%s/relationships/build" % vid, {"data": {"type": "builds", "id": build["id"]}}) is not None:
            attached = build["id"]

# 9. Pour l'examen : la note, écrite si le champ est vide ou si elle décrit l'ancienne app ; le contact, jamais par l'outil
r = read("informations pour l'examen", "/v1/appStoreVersions/%s/appStoreReviewDetail" % vid)
if r is not None:
    detail = r.get("data")
    if detail is None:
        made = write("note pour l'équipe de vérification", "POST", "/v1/appStoreReviewDetails", {"data": {
            "type": "appStoreReviewDetails", "attributes": {"demoAccountRequired": False, "notes": NOTES},
            "relationships": {"appStoreVersion": rel("appStoreVersions", vid)}}})
        detail = (made or {}).get("data")
    elif not (detail["attributes"].get("notes") or "").strip() or (
            detail["attributes"]["notes"].startswith(OUR_NOTE) and detail["attributes"]["notes"].strip() != NOTES):
        write("note pour l'équipe de vérification", "PATCH", "/v1/appStoreReviewDetails/" + detail["id"], {"data": {
            "type": "appStoreReviewDetails", "id": detail["id"], "attributes": {"demoAccountRequired": False, "notes": NOTES}}})
    else:
        print("ok     note pour l'équipe de vérification déjà écrite (gardée)")
    lacking = [label for key, label in (("contactFirstName", "prénom"), ("contactLastName", "nom"),
                                        ("contactPhone", "téléphone"), ("contactEmail", "e-mail"))
               if not ((detail or {}).get("attributes") or {}).get(key)]
    if lacking:
        hand("contact pour l'examen, à saisir dans la page de la version : " + ", ".join(lacking))
    else:
        print("ok     contact pour l'examen : renseigné")

# 10. Ce qui engage la personne qui publie : lu, jamais rempli
fresh = read("version", "/v1/appStoreVersions/" + vid)
if fresh is not None:
    version = fresh.get("data") or version
if (version["attributes"].get("copyright") or "").strip():
    print("ok     mention de copyright : renseignée")
else:
    hand("mention de copyright, dans la page de la version (l'année, puis le nom du titulaire des droits)")
fresh = read("fiche", "/v1/apps/" + app_id)
rights = (((fresh or {}).get("data") or app).get("attributes") or {}).get("contentRightsDeclaration")
if rights:
    print("ok     déclaration sur les contenus de tiers : faite")
else:
    hand("déclaration sur les contenus de tiers (l'app montre les logos de services connus), dans Informations sur l'app")
print("SORTIE après validation :", version["attributes"].get("releaseType") or "non précisée")

# 11. L'achat intégré : il doit partir à l'examen avec la première version de l'app
PENDING = ("PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "DEVELOPER_REJECTED", "REJECTED")
purchase, purchase_version = None, None
r = read("achat intégré", "/v1/apps/%s/inAppPurchasesV2?limit=50" % app_id)
for p in (r or {}).get("data") or []:
    if (p.get("attributes") or {}).get("productId") == bundle + ".pro":
        purchase = p
purchase_state = ((purchase or {}).get("attributes") or {}).get("state")
print("ACHAT ", PRODUCT, "|", purchase_state or "introuvable")
if purchase:
    # La version de l'achat est ce qui se joint à une soumission. Un compte qui n'en a pas : l'achat se coche à la main.
    r = call("GET", "/v2/inAppPurchases/%s/versions?limit=20" % purchase["id"])
    if "error" in r:
        print("       versions de l'achat : Apple n'en donne pas (HTTP %s %s)" % (r["error"], r["detail"]))
    for v in r.get("data") or []:
        print("       version %s de l'achat : %s" % ((v.get("attributes") or {}).get("version"), state_of(v)))
        if purchase_version is None and state_of(v) in PENDING:
            purchase_version = v
alone = purchase_state == "READY_TO_SUBMIT" and purchase_version is None   # l'outil ne sait pas emmener l'achat

BLIND = ["Confidentialité de l'app : répondre « Données non collectées », puis publier les réponses",
         "Contrats : celui des apps payantes doit être signé pour vendre %s" % PRODUCT]
if alone:
    BLIND.insert(1, "Achat intégré : cocher « %s » dans la page de la version (section Achats intégrés et abonnements), "
                    "puis soumettre depuis App Store Connect" % PRODUCT)
print("À VÉRIFIER À LA MAIN (Apple ne le montre pas à l'outil) :")
for line in BLIND:
    print("  - " + line)

# 12. L'examen : où en est la fiche, et la soumission si elle est demandée
r = read("soumissions", "/v1/reviewSubmissions?filter[app]=%s&filter[platform]=IOS&limit=20" % app_id)
submissions = (r or {}).get("data") or []
draft = next((s for s in submissions if state_of(s) == "READY_FOR_REVIEW"), None)
sent = next((s for s in submissions if state_of(s) in ("WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES")), None)
if sent:
    print("EXAMEN ", state_of(sent))
elif draft:
    print("EXAMEN  une soumission est en brouillon, pas encore envoyée")
else:
    print("EXAMEN  rien n'est soumis")

lacks = []
if build is None or attached != build["id"]:
    lacks.append("le build")
lacks += ["les captures %s %s" % (d, x) for x in LOCALES for t, _, _, d in SETS if (x, t) not in shots_ready]
ready = not problems and not todo and not by_hand and not lacks

if MODE == "submit":
    if sent:
        finish("une soumission est déjà chez Apple (%s) : rien n'a été envoyé de plus." % state_of(sent), 1 if problems else 0)
    if not ready:
        finish("pas de soumission : " + " ; ".join(
            ["erreurs : " + ", ".join(problems)] * bool(problems) + ["manque : " + ", ".join(lacks)] * bool(lacks)
            + ["à la main : %d point(s) ci-dessus" % len(by_hand)] * bool(by_hand)), 1)
    if alone:
        # Une app examinée sans son achat serait refusée : son bouton « Débloquer » ne répondrait pas.
        finish("pas de soumission par l'outil : il ne sait pas joindre %s à la version. Cocher l'achat dans la page "
               "de la version, puis soumettre depuis App Store Connect." % PRODUCT, 1)
    if draft is not None:
        inside = read("contenu de la soumission", "/v1/reviewSubmissions/%s/items?limit=50" % draft["id"])
        if inside is None or inside.get("data"):
            finish("pas de soumission par l'outil : un brouillon de soumission existe déjà dans App Store Connect, "
                   "avec du contenu. Le terminer ou le vider là-bas, puis relancer.", 1)
    else:
        made = write("soumission ouverte", "POST", "/v1/reviewSubmissions", {"data": {
            "type": "reviewSubmissions", "attributes": {"platform": "IOS"}, "relationships": {"app": rel("apps", app_id)}}})
        if made is None:
            finish("pas de soumission : Apple a refusé de l'ouvrir (voir plus haut).", 1)
        draft = made["data"]
    added = []


    def add(label, relation, kind, ident):
        """Joint quelque chose à la soumission. C'est ici qu'Apple dit ce qui manque, s'il manque quelque chose."""
        made = write(label, "POST", "/v1/reviewSubmissionItems", {"data": {
            "type": "reviewSubmissionItems", "relationships": {
                "reviewSubmission": rel("reviewSubmissions", draft["id"]), relation: rel(kind, ident)}}})
        if made is not None:
            added.append(made["data"]["id"])
        return made is not None


    def undo():
        """Vide la soumission : la version redevient un brouillon, comme avant."""
        for item in reversed(added):
            step("retiré de la soumission", call("DELETE", "/v1/reviewSubmissionItems/" + item))


    if not add("version jointe à la soumission", "appStoreVersion", "appStoreVersions", vid):
        finish("pas de soumission : Apple refuse la version telle quelle (ce qui manque est dans la ligne ÉCHEC "
               "ci-dessus).", 1)
    if purchase_version is not None and not add("%s joint à la soumission" % PRODUCT, "inAppPurchaseVersion",
                                                "inAppPurchaseVersions", purchase_version["id"]):
        undo()
        finish("pas de soumission : Apple refuse d'y joindre %s (ligne ÉCHEC ci-dessus). Rien n'est parti. Cocher "
               "l'achat dans la page de la version, puis soumettre depuis App Store Connect." % PRODUCT, 1)
    if write("soumission envoyée à l'examen d'Apple", "PATCH", "/v1/reviewSubmissions/" + draft["id"], {"data": {
            "type": "reviewSubmissions", "id": draft["id"], "attributes": {"submitted": True}}}) is None:
        undo()
        finish("pas de soumission : Apple a refusé l'envoi (ligne ÉCHEC ci-dessus). Rien n'est parti.", 1)
    after = call("GET", "/v1/appStoreVersions/" + vid).get("data") or version
    print("VERSION", after["attributes"].get("versionString"), "|", state_of(after))
    r = call("GET", "/v1/apps/%s/inAppPurchasesV2?limit=50" % app_id)
    now = next(((p.get("attributes") or {}).get("state") for p in r.get("data") or []
                if (p.get("attributes") or {}).get("productId") == bundle + ".pro"), None)
    print("ACHAT ", PRODUCT, "|", now or "introuvable")
    if now == "READY_TO_SUBMIT":
        print("ATTENTION  %s n'est pas parti avec la version : le vérifier dans App Store Connect, sinon Apple "
              "examinera une app dont l'achat ne répond pas." % PRODUCT)
    finish("version soumise à l'examen d'Apple.")

if problems:
    finish("à revoir : " + ", ".join(problems), 1)
tail = (" Reste à la main : %d point(s) marqués À LA MAIN, plus les %d à vérifier." % (len(by_hand), len(BLIND))
        if by_hand else " Reste à vérifier à la main les %d points qu'Apple ne montre pas." % len(BLIND))
if lacks:
    tail = " Il manque : " + ", ".join(lacks) + "." + tail
if not WRITE:
    finish("vérification seulement : rien n'a été changé."
           + (" L'outil remplirait %d chose(s) en mode prepare." % len(todo) if todo else " L'outil n'a plus rien à remplir.") + tail)
finish("fiche remplie, rien n'est soumis." + tail)
