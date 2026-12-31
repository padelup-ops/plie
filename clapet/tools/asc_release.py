"""DUO FOLDS : prépare la version 1.0 pour l'App Store, et l'envoie à la vérification d'Apple si SUBMIT=1.

Variables : ASC_KEY_ID, ASC_ISSUER_ID, ASC_PRIVATE_KEY, ORIGAMO_BUNDLE_ID (pour reprendre les coordonnées),
RELEASE_BUILD (numéro du build), SITE_URL (pages d'assistance et de confidentialité), SUBMIT (1 = envoyer).
Fait : catégories, classification par âge, droits sur le contenu, copyright, sortie automatique après accord,
disponibilité dans tous les pays, coordonnées et notes pour la vérification, URL, captures, build.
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
BUNDLE = os.environ.get("APP_BUNDLE") or "com.padelup.clapet"
HERE = os.path.dirname(os.path.abspath(__file__))
BUILD = os.environ.get("RELEASE_BUILD", "").strip()
SITE = os.environ.get("SITE_URL", "").strip().rstrip("/")
SUBMIT = os.environ.get("SUBMIT") == "1"
SHOT_TYPE = os.environ.get("SHOT_TYPE", "APP_IPHONE_67")
SHOTS_DIR = os.environ.get("SHOTS_DIR") or os.path.join(HERE, "store")
CATEGORIES = (os.environ.get("CATEGORIES") or "HEALTH_AND_FITNESS,UTILITIES").split(",")
PRICE_EUR = os.environ.get("APP_PRICE", "").strip()
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from listing import SHOT_LANG, WHATS_NEW_103  # noqa: E402
LOCALES = SHOT_LANG
REVIEW_NOTES = (
    "Foldly counts how many times a foldable iPhone (iPhone Duo) is closed and opened, so people can keep that habit under control.\n\n"
    "On an iPhone Duo: keep Foldly on screen and fold the device. The app reads the hinge (SwiftUI onHingeChange) and "
    "the count goes up; the ring turns orange near the daily limit and red above it.\n"
    "On a device without a hinge (like an iPad): tap the hinge drawing on the main screen to add a fold.\n\n"
    "Optional automatic counting: the app's Shortcuts action \"Count a fold\" can be added to the personal automation "
    "\"When iPhone is Closed\" (Shortcuts > Automation). The app shows these steps under \"Count even when the app is closed\".\n\n"
    "Following Guideline 5.2.5, the app was renamed from DUO FOLDS to Foldly: the Apple product name is no longer used "
    "in the app name, the name shown on the device or the metadata.\n\n"
    "Free app with one optional in-app purchase, Foldly+ (non-consumable, com.padelup.clapet.plus). Open it from the \"Plus\" "
    "button at the top of the main screen, or tap a locked widget or the full history. It unlocks the medium, large and Lock Screen "
    "widgets, limit alerts, the full history and records, widget colors and CSV export. Restore Purchases is on the same screen "
    "and in Settings. Foldly+ also adds \"Why you open it\": right after the Duo is unfolded, a card asks why in one tap (it can be dismissed and goes away by itself), and the answers are summed up at the top of History. People who bought the paid version 1.0 keep everything without paying again. No account, no ads, no data collection. "
    "Numbers stay on the device (shared with the widgets through the keychain).")

# Dès la 1.0.34 : Foldly+ existe aussi pour 1 an (abonnement).
if os.environ.get("NEW_VERSION", "") not in ("", "1.0.33"):
    REVIEW_NOTES += ("\n\nNew in 1.0.34: Foldly+ is also offered as a 1-year auto-renewable subscription "
                     "(com.padelup.clapet.plus.year, subscription group Foldly+). It unlocks exactly the same features as the "
                     "one-time purchase. The purchase screen (Plus button at the top of the main screen) shows both options, "
                     "the price and length of the subscription, the renewal terms, and links to the Terms of Use (Apple's standard EULA) "
                     "and the Privacy Policy. Restore Purchases is on the same screen.")
if os.environ.get("LISTING_JSON"):
    REVIEW_NOTES = json.load(open(os.environ["LISTING_JSON"], encoding="utf-8"))["reviewNotes"]

token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 1200,
                    "aud": "appstoreconnect-v1"}, os.environ["ASC_PRIVATE_KEY"], algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
problems = []


def call(method, path, body=None):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(API + path if path.startswith("/") else path, data=data, method=method,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        text = e.read().decode()
        try:
            errs = json.loads(text).get("errors", [])
            detail = "; ".join(f"{x.get('code')}: {x.get('detail')}" for x in errs)
            for x in errs:
                assoc = (x.get("meta") or {}).get("associatedErrors") or {}
                for where, items in assoc.items():
                    for it in items:
                        detail += f"\n         -> {it.get('code')}: {it.get('detail') or it.get('title')}"
        except Exception:
            detail = text[:600]
        return {"error": e.code, "detail": detail}


def step(label, result, tolerate=()):
    if isinstance(result, dict) and "error" in result:
        if any(t in result["detail"] for t in tolerate):
            print(f"ok     {label} (déjà fait)")
            return result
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
            return out
        out += page.get("data", [])
        url = page.get("links", {}).get("next")
    return out


app = call("GET", f"/v1/apps?filter[bundleId]={BUNDLE}").get("data", [])
if not app:
    print("app introuvable")
    sys.exit(1)
app_id = app[0]["id"]
print("APP", app_id, app[0]["attributes"]["name"])

# ---------------------------------------------------------------- retrait de la vérification (WITHDRAW=1)
if os.environ.get("WITHDRAW") == "1":
    subs = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&limit=20").get("data", [])
    open_states = ("WAITING_FOR_REVIEW", "IN_REVIEW", "UNRESOLVED_ISSUES", "READY_FOR_REVIEW")
    found = False
    for sub in subs:
        state = sub["attributes"].get("state")
        print("demande de vérification", sub["id"], state)
        if state in open_states:
            found = True
            step(f"demande {sub['id']} retirée de la vérification",
                 call("PATCH", f"/v1/reviewSubmissions/{sub['id']}",
                      {"data": {"type": "reviewSubmissions", "id": sub["id"], "attributes": {"canceled": True}}}))
    if not found:
        print("aucune demande en cours à retirer")
    time.sleep(8)
    for v in call("GET", f"/v1/apps/{app_id}/appStoreVersions?limit=5").get("data", []):
        print("VERSION", v["attributes"].get("versionString"), v["attributes"].get("appStoreState"))
    sys.exit(1 if problems else 0)

# ---------------------------------------------------------------- fiche de l'app
infos = call("GET", f"/v1/apps/{app_id}/appInfos").get("data", [])
info = next((i for i in infos if i["attributes"].get("appStoreState") not in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION")), infos[0])
info_id = info["id"]
if CATEGORIES[0] == "GAMES":
    rel = {"primaryCategory": {"data": {"type": "appCategories", "id": "GAMES"}}}
    for key, cid in zip(("primarySubcategoryOne", "primarySubcategoryTwo"), CATEGORIES[1:3]):
        rel[key] = {"data": {"type": "appCategories", "id": cid}}
else:
    rel = {"primaryCategory": {"data": {"type": "appCategories", "id": CATEGORIES[0]}}}
    if len(CATEGORIES) > 1:
        rel["secondaryCategory"] = {"data": {"type": "appCategories", "id": CATEGORIES[1]}}
step("catégories " + " / ".join(CATEGORIES), call("PATCH", f"/v1/appInfos/{info_id}", {"data": {"type": "appInfos", "id": info_id, "relationships": rel}}))

# Prix de l'app (base France)
if PRICE_EUR:
    current = call("GET", f"/v1/apps/{app_id}/appPriceSchedule?include=manualPrices")
    have = [x for x in current.get("included", []) if x["type"] == "appPrices"]
    point, url = None, f"/v1/apps/{app_id}/appPricePoints?filter[territory]=FRA&limit=200"
    while url and not point:
        page = call("GET", url)
        point = next((p for p in page.get("data", []) if float(p["attributes"].get("customerPrice") or -1) == float(PRICE_EUR)), None)
        url = page.get("links", {}).get("next")
    if not point:
        problems.append("prix")
        print("ÉCHEC  aucun palier à", PRICE_EUR, "€")
    elif any(x.get("relationships", {}).get("appPricePoint", {}).get("data", {}).get("id") == point["id"] for x in have):
        print(f"ok     prix {PRICE_EUR} € (déjà en place)")
    else:
        step(f"prix {PRICE_EUR} € (base France)", call("POST", "/v1/appPriceSchedules", {
            "data": {"type": "appPriceSchedules", "relationships": {
                "app": {"data": {"type": "apps", "id": app_id}},
                "baseTerritory": {"data": {"type": "territories", "id": "FRA"}},
                "manualPrices": {"data": [{"type": "appPrices", "id": "${prix}"}]}}},
            "included": [{"type": "appPrices", "id": "${prix}", "attributes": {"startDate": None},
                          "relationships": {"appPricePoint": {"data": {"type": "appPricePoints", "id": point["id"]}}}}]}))

age = call("GET", f"/v1/appInfos/{info_id}/ageRatingDeclaration").get("data")
if age:
    BOOLS = {"advertising", "gambling", "healthOrWellnessTopics", "lootBox", "messagingAndChat", "parentalControls",
             "ageAssurance", "unrestrictedWebAccess", "userGeneratedContent", "socialMedia", "socialMediaAgeRestricted", "seventeenPlus"}
    LEVELS = {"alcoholTobaccoOrDrugUseOrReferences", "contests", "gamblingSimulated", "gunsOrOtherWeapons",
              "medicalOrTreatmentInformation", "profanityOrCrudeHumor", "sexualContentGraphicAndNudity", "sexualContentOrNudity",
              "horrorOrFearThemes", "matureOrSuggestiveThemes", "violenceCartoonOrFantasy",
              "violenceRealisticProlongedGraphicOrSadistic", "violenceRealistic"}
    attrs = {}
    for k in age["attributes"]:
        if k in BOOLS:
            attrs[k] = False
        elif k in LEVELS:
            attrs[k] = "NONE"
    # Réglages propres à une app, ex. AGE_EXTRA="violenceCartoonOrFantasy=INFREQUENT_OR_MILD"
    for kv in filter(None, os.environ.get("AGE_EXTRA", "").split(",")):
        k, _, v = kv.partition("=")
        if k in attrs:
            attrs[k] = {"true": True, "false": False}.get(v.lower(), v)
    r = step("classification par âge (aucun contenu sensible)", call("PATCH", f"/v1/ageRatingDeclarations/{age['id']}",
             {"data": {"type": "ageRatingDeclarations", "id": age["id"], "attributes": attrs}}))
    if "error" in r:
        print("       attributs envoyés :", json.dumps(attrs)[:800])

RIGHTS = os.environ.get("CONTENT_RIGHTS") or "DOES_NOT_USE_THIRD_PARTY_CONTENT"
step(f"droits sur le contenu ({RIGHTS})", call("PATCH", f"/v1/apps/{app_id}", {"data": {"type": "apps", "id": app_id,
     "attributes": {"contentRightsDeclaration": RIGHTS}}}))

# ---------------------------------------------------------------- disponibilité
avail = call("GET", f"/v1/apps/{app_id}/appAvailabilityV2")
if avail.get("data"):
    print("ok     disponibilité déjà définie")
else:
    territories = [t["id"] for t in get_all("/v1/territories?limit=200")]
    step(f"disponibilité ({len(territories)} pays)", call("POST", "/v2/appAvailabilities", {
        "data": {"type": "appAvailabilities", "attributes": {"availableInNewTerritories": True},
                 "relationships": {"app": {"data": {"type": "apps", "id": app_id}},
                                   "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": f"${{{t}}}"} for t in territories]}}},
        "included": [{"type": "territoryAvailabilities", "id": f"${{{t}}}", "attributes": {"available": True},
                      "relationships": {"territory": {"data": {"type": "territories", "id": t}}}} for t in territories]}))

# ---------------------------------------------------------------- nouvelle version (NEW_VERSION=1.0.1…)
# Les nouveautés affichées sur l'App Store, par version.
APP_NOTES = {
    "com.padelup.foldboard": {
        "1.0.34": {
            "en-US": "• A cleaner suggestion bar: no more names, abbreviations, foreign words or odd hyphenated words from the dictionary, and no more random last names after a first name. Words you type often are still suggested.\n• iPhone, iPad and other brands keep their spelling, even at the start of a sentence and with autocorrect off.\n• Names to capitalize: also for exact spellings like eBay or AFK, kept as written even as the first word. Names you add show up capitalized in suggestions too.\n• Fixed: the keyboard could open split in two, without the layout switcher, on the unfolded Duo in landscape.\n• Much better battery life: the app no longer stays awake in the background after dictation, and the keyboard turns off its sensors as soon as it's hidden.\n• Faster emoji keyboard and a fix for a crash when starting dictation.\n• Fixed: AirPods and other Bluetooth headphones could stop playing sound after using dictation (sound stayed on the iPhone speaker).\n• Fixed: switching keyboards with the globe key could make Notes or Messages quit, and the Turn on dictation button did nothing.",
            "fr-FR": "• Une barre de suggestions plus propre : plus de noms, de sigles, de mots d'autres langues ni de mots à tirets venus du dictionnaire, et plus de nom de famille au hasard après un prénom. Les mots que tu tapes souvent restent proposés.\n• iPhone, iPad et les autres marques gardent leur orthographe, même en début de phrase et sans correction automatique.\n• Noms à mettre en majuscule : aussi pour les orthographes exactes comme eBay ou AFK, gardées telles quelles même en premier mot. Les noms ajoutés sont proposés avec leur majuscule.\n• Corrigé : le clavier pouvait s'ouvrir coupé en deux, sans le raccourci des dispositions, sur le Duo déplié en paysage.\n• Bien meilleure autonomie : l'app ne reste plus éveillée en arrière-plan après la dictée, et le clavier coupe ses capteurs dès qu'il est caché.\n• Clavier d'emojis plus rapide, et un plantage au lancement de la dictée corrigé.\n• Corrigé : après la dictée, les AirPods et autres écouteurs Bluetooth pouvaient ne plus avoir de son (il restait sur le haut-parleur de l'iPhone).\n• Corrigé : changer de clavier avec le globe pouvait fermer Notes ou Messages, et le bouton Activer la dictée ne faisait rien.",
        },
        "1.0.33": {
            "en-US": "• Keys that stop responding where you tap: when iOS sends taps to the wrong place (delete typing k, a swipe line out of nowhere), Foldboard now spots it, ignores those taps and fixes the keyboard by itself.\n• New option: Use iOS system vibration (Vibrations), if your keyboard sometimes stops vibrating.\n• Symbols like ( ) are now properly centered on their keys.",
            "fr-FR": "• Quand iOS envoie les appuis au mauvais endroit (effacer qui écrit k, un trait de glissé qui apparaît tout seul), Foldboard le repère maintenant, ignore ces appuis et remet le clavier d'aplomb tout seul.\n• Nouvelle option : Utiliser la vibration système d'iOS (Vibrations), si ton clavier arrête parfois de vibrer.\n• Les signes comme ( ) sont maintenant bien centrés sur leur touche.",
        },
        "1.0.32": {
            "en-US": "• Names get their capital letter: brett becomes Brett, paris becomes Paris, while everyday words stay as they are.\n• Press and hold a word in the suggestion bar to stop it from being suggested. Find and restore removed words in the app (Typing › Removed suggestions).\n• New: Forget learned words, to start suggestions fresh.\n• The colored dictation key is now off by default (Keys › Dictation key in color).",
            "fr-FR": "• Les noms prennent leur majuscule : brett devient Brett, paris devient Paris, et les mots courants restent tels quels.\n• Un appui long sur un mot de la barre de suggestions pour qu'il ne soit plus proposé. Retrouve et rétablis les mots retirés dans l'app (Frappe › Suggestions retirées).\n• Nouveau : Oublier les mots appris, pour repartir de zéro.\n• La touche de dictée en couleur est maintenant éteinte par défaut (Touches › Touche de dictée en couleur).",
        },
        "1.0.31": {
            "en-US": "• All the emojis: 1,914 instead of about 630, in Apple's categories (now with travel and flags). Press and hold a people emoji to pick its skin tone: Foldboard remembers it.\n• The number row and the dictation key in their own color, so you don't hit them by accident (can be turned off in Keys).\n• Split the keyboard by spreading two fingers on it, bring it back by pinching. The keys slide into place.\n• Your own key height for the split keyboard, and your own space bar row height when the Duo is open.\n• Clipboard: a Clear all button.\n• Empty suggestion bar when nothing is typed, and the layout switcher always matches the screen.",
            "fr-FR": "• Tous les emojis : 1 914 au lieu d'environ 630, dans les catégories d'Apple (avec les voyages et les drapeaux). Un appui long sur un emoji de personne pour choisir le ton de peau : Foldboard le retient.\n• La rangée des chiffres et la touche de dictée de leur propre couleur, pour ne plus les toucher par mégarde (désactivable dans Touches).\n• Coupe le clavier en écartant deux doigts dessus, rassemble-le en les rapprochant. Les touches glissent à leur place.\n• Une hauteur de touches pour le clavier coupé, et une hauteur de barre d'espace pour le Duo ouvert.\n• Presse-papier : un bouton Tout effacer.\n• Barre de suggestions vide quand rien n'est tapé, et le raccourci des dispositions suit toujours l'écran.",
        },
        "1.0.30": {
            "en-US": "• Now on every iPhone and iPad: the keyboard spans the full width, like Apple's, on devices other than the iPhone Duo.\n• Word suggestions are sharp again on iOS 26 and later.\n• iPhone Duo unfolded: the layout switcher shows on every screen, and in one-hand mode it sits in the free space next to the keys.\n• With “Show the globe as a smiley”, the one-hand smiley opens Apple's emoji keyboard (stickers, Genmoji).\n• Back up or share all your settings in one file.\n• Fixed: delete could type a letter, and a quick tap could type an accent.\nThanks to our testers!",
            "fr-FR": "• Sur tous les iPhone et iPad : le clavier prend toute la largeur, comme celui d'Apple, sur les appareils autres que l'iPhone Duo.\n• Les suggestions de mots sont de nouveau nettes sous iOS 26 et suivants.\n• iPhone Duo déplié : le raccourci des dispositions s'affiche sur chaque écran, et à une main il se place dans l'espace libre à côté des touches.\n• Avec « Afficher le globe en smiley », le smiley du clavier à une main ouvre les emojis d'Apple (autocollants, Genmoji).\n• Sauvegarde ou partage tous tes réglages dans un seul fichier.\n• Corrigé : effacer pouvait écrire une lettre, et un appui bref pouvait écrire un accent.\nMerci à nos testeurs !",
        },
        "1.0.26": {
            "en-US": "• More emoji suggestions in English and French, from yum, ugh, meow and woof to miam, beurk and miaou.\n• Fixed: an empty blue square could appear in the suggestion bar while typing some words.\nThanks to the tester who sent all these words!",
            "fr-FR": "• Plus de suggestions d'emoji en anglais et en français, de yum, ugh, meow et woof à miam, beurk et miaou.\n• Corrigé : un carré bleu vide pouvait apparaître dans la barre de suggestions en tapant certains mots.\nMerci au testeur qui a envoyé tous ces mots !",
        },
        "1.0.25": {
            "en-US": "A big update, shaped by our testers. Thank you!\n• Knock the side of your iPhone: the one-hand keyboard jumps to that side. Choose how it changes side (tilt, thumbs, knock, tapping the empty side) and set the knock sensitivity, with a screen to try it.\n• Brand-new dictation, right in the keyboard: it keeps everything you say, even after a pause. Optional: translate as you speak.\n• Fix: rewrite or fix your text in one tap (Apple Intelligence, on your iPhone).\n• Smarter autocorrect: about 100,000 French and 80,000 English words, fewer wrong guesses.\n• A tidy top bar: buttons on the right, left or both sides, never overlapping, the rest behind ⋯.\n• The mic where you want it, and \"Hold the mic to dictate\" so it never starts by accident.\n• My words: an on/off switch, words only added after you undo the same correction twice, delete several at once.\n• New: round all four corners (Spotlight), paste without the prompt, \"Forget my hands\" to start the learning over.",
            "fr-FR": "Une grosse mise à jour, façonnée avec nos testeurs. Merci !\n• Tape le bord de ton iPhone : le clavier à une main passe de ce côté. Choisis comment il change de côté (inclinaison, pouces, coup sur le bord, toucher le côté vide) et règle la sensibilité, avec un écran pour essayer.\n• Une toute nouvelle dictée, directement dans le clavier : elle garde tout ce que tu dis, même après une pause. En option : traduire pendant que tu parles.\n• Corriger : réécris ou corrige ton texte d'un geste (Apple Intelligence, sur ton iPhone).\n• Correction plus fine : environ 100 000 mots français et 80 000 anglais, moins de fausses corrections.\n• Une barre du haut bien rangée : boutons à droite, à gauche ou des deux côtés, jamais l'un sur l'autre, le reste derrière ⋯.\n• Le micro où tu veux, et « Maintenir le micro pour dicter » pour qu'il ne parte jamais par erreur.\n• Mes mots : un interrupteur, un mot n'entre qu'à la deuxième correction annulée, et plusieurs mots supprimés d'un coup.\n• Nouveau : arrondir les quatre coins (Spotlight), coller sans la demande d'iOS, « Oublier mes mains » pour reprendre l'apprentissage.",
        },
        "1.0.4": {
            "en-US": "The biggest update yet!\n• Trackpad: hold the space bar, the letters fade and you move the cursor anywhere, up and down too, like on Apple's keyboard.\n• Keyboard in the middle: a new button puts the keyboard in the middle for two hands, and Foldboard learns when you like it there.\n• Duo open in portrait: a bigger full keyboard, with large keys like Apple's.\n• New Swedish layout (å, ö, ä).\n• Shows what it learns: \"Noted\" when you correct it, milestones of learned habits, and a \"Your keyboard is learning\" card in the app.\n• Reminders before your free trial ends.\n• Glass theme: see-through keys.\n• New icon, and better key detection near the edges.",
            "fr-FR": "La plus grosse mise à jour !\n• Pavé tactile : garde le doigt sur la barre d'espace, les lettres s'effacent et tu déplaces le curseur partout, en haut et en bas aussi, comme sur le clavier d'Apple.\n• Clavier au milieu : un nouveau bouton le met au milieu pour écrire à deux mains, et Foldboard apprend quand tu le préfères là.\n• Duo ouvert en portrait : un clavier entier plus grand, avec de grandes touches comme celui d'Apple.\n• Nouvelle disposition suédoise (å, ö, ä).\n• Il montre ce qu'il apprend : « Noté » quand tu le corriges, des paliers d'habitudes apprises et une carte « Ton clavier apprend » dans l'app.\n• Des rappels avant la fin de l'essai gratuit.\n• Thème Verre : des touches translucides.\n• Nouvelle icône, et touches mieux reconnues près des bords.",
        },
        "1.0.5": {
            "en-US": "The biggest update yet!\n• New guide: every keyboard button explained, and how to teach it where you want it.\n• Trackpad: hold the space bar, the letters fade and you move the cursor anywhere, up and down too, like on Apple's keyboard.\n• Keyboard in the middle: a new button puts the keyboard in the middle for two hands, and Foldboard learns when you like it there.\n• Duo open in portrait: a bigger full keyboard, with large keys like Apple's.\n• New Swedish layout (å, ö, ä).\n• Shows what it learns: \"Noted\" when you correct it, milestones of learned habits, and a \"Your keyboard is learning\" card in the app.\n• Reminders before your free trial ends.\n• Glass theme: see-through keys.\n• New icon, and better key detection near the edges.",
            "fr-FR": "La plus grosse mise à jour !\n• Nouveau guide : chaque bouton du clavier expliqué, et comment lui apprendre où tu le veux.\n• Pavé tactile : garde le doigt sur la barre d'espace, les lettres s'effacent et tu déplaces le curseur partout, en haut et en bas aussi, comme sur le clavier d'Apple.\n• Clavier au milieu : un nouveau bouton le met au milieu pour écrire à deux mains, et Foldboard apprend quand tu le préfères là.\n• Duo ouvert en portrait : un clavier entier plus grand, avec de grandes touches comme celui d'Apple.\n• Nouvelle disposition suédoise (å, ö, ä).\n• Il montre ce qu'il apprend : « Noté » quand tu le corriges, des paliers d'habitudes apprises et une carte « Ton clavier apprend » dans l'app.\n• Des rappels avant la fin de l'essai gratuit.\n• Thème Verre : des touches translucides.\n• Nouvelle icône, et touches mieux reconnues près des bords.",
        },
        "1.0.18": {
            "en-US": "• New: choose the keyboard position for each screen (Duo closed, open in portrait, open in landscape) in Settings › Position and size. A position picked from the keyboard now applies to that screen only.\n• New: at setup, choose a keyboard that follows your hand or one that stays in place.\n• Autocorrect: a missed space bar is fixed (\"auncourant\" → \"au courant\"), and short wrong words in context too (\"il faut sue\" → \"que\"); better a → à.\n• Faster, smoother space-bar trackpad.\n• Fixed: Foldboard could be replaced by the iOS keyboard while typing. Corrections on the space bar are now instant.\n• Better next-word suggestions in everyday messages: the language model now also learns from everyday sentences, not just the news.\n• Slide to type is a little more accurate again.\n• More accurate slide to type: misspellings hidden in the dictionary no longer win over the word you meant.\n• Better autocorrect when your thumb lands next to several keys in the same word (\"encprz\" → \"encore\").\n• Your week of typing: words, speed, typos fixed and words slid, counted on your iPhone only, with a card to share.\n• Optional number row above the letters (Position and size).\n• New setting: turn off the learning messages (Position and size › Top bar). Foldboard keeps learning your grip in the background.\n• Fixed: after using the emoji keyboard, iOS could close Foldboard and show its own English keyboard instead. The emoji keyboard now uses far less memory.\n• Clipboard as cards: what you copied now shows in a grid of cards, with more text visible, and it scrolls smoothly.\n• Cleaner top bar: you can now hide the position, settings and hide buttons (Position and size › Top bar), for more room for suggestions.\n• Key height for each screen: adjust it while the Duo is open and only the inner screen changes. In the app, turn on \"Different key height when open\" for a second slider.",
            "fr-FR": "• Nouveau : choisis la position du clavier pour chaque écran (Duo fermé, ouvert en portrait, ouvert en paysage) dans Réglages › Position et taille. Une position choisie depuis le clavier ne vaut plus que pour cet écran.\n• Nouveau : à la première ouverture, choisis un clavier qui suit ta main ou qui reste en place.\n• Correction : l'espace ratée est corrigée (« auncourant » → « au courant »), les petits mots faux selon la phrase aussi (« il faut sue » → « que ») ; meilleur a → à.\n• Trackpad de la barre d'espace plus rapide et plus fluide.\n• Corrigé : Foldboard pouvait être remplacé par le clavier d'iOS pendant la frappe. La correction à l'espace est maintenant instantanée.\n• Meilleures suggestions du mot suivant dans les messages de tous les jours : le modèle de langue apprend aussi des phrases de la vie courante, plus seulement de l'actualité.\n• Le glisser est encore un peu plus précis.\n• Écriture en glissant plus précise : les coquilles cachées dans le dictionnaire ne passent plus devant le mot voulu.\n• Meilleure correction quand le pouce tombe à côté de plusieurs touches dans le même mot (« encprz » → « encore »).\n• Ta semaine de frappe : mots, vitesse, fautes corrigées et mots glissés, comptés sur ton iPhone uniquement, avec une carte à partager.\n• Rangée de chiffres en option au-dessus des lettres (Position et taille).\n• Nouveau réglage : coupe les messages d'apprentissage (Position et taille › Barre du haut). Foldboard continue d'apprendre ta prise en main en silence.\n• Corrigé : après les emojis, iOS pouvait fermer Foldboard et afficher son clavier anglais à la place. Le clavier emoji utilise maintenant bien moins de mémoire.\n• Presse-papier en cartes : ce que tu as copié s'affiche en grille de cartes, avec plus de texte visible, et défile sans accroc.\n• Barre du haut plus épurée : tu peux maintenant cacher les boutons position, réglages et masquer (Position et taille › Barre du haut), pour plus de place pour les suggestions.\n• Une hauteur de touches par écran : règle-la Duo ouvert et seul l'écran intérieur change. Dans l'app, active « Hauteur différente une fois ouvert » pour un deuxième curseur."
        },
        "1.0.20": {
            "en-US": "• New: dictation. Tap the mic above the keys and talk: it is transcribed on your iPhone, nothing is sent. The first time, Foldboard opens for a moment to turn on the microphone.\n• New: Where you tap. Foldboard learns where your thumbs really land and moves the keys toward it, like a keyboard made for you (Typing › Where you tap).\n• Smarter autocorrect: two typos in the same word (\"vrizment\" → \"vraiment\"), the bottom row of keys is now measured exactly, two words typed without a space (\"jaiete\" → \"j’ai été\"), a forgotten apostrophe (\"sactiver\" → \"s’activer\").\n• Writing English on the French keyboard: an English sentence is now corrected in English.\n• Type a country and its flag shows up in the suggestion bar.\n• Space-bar trackpad: smoother, and it now goes all the way up a long note.\n• Open Duo: the … button always offers the three layouts (follows your hand, full width, split).\n• Closed Duo in landscape: the split keyboard now works.\n• Position messages stay on screen for less time.\n• Space bar row height: make the bottom row taller or shorter (Position and size › Keys).\n• More reliable vibrations.\n• Better battery: motion sensors only run where the keyboard follows your hand.\n• New: My words. Words Foldboard never corrects (slang, names, brands), in Typing › My words. When you undo a correction, the word is added on its own.\n• TYPING IN CAPITALS: corrections and suggestions stay in capitals (IM → I’M).\n• Paste in the suggestion bar goes away once you have pasted, and after a minute.\n• Fixed: the keyboard could be closed by iOS (it kept old copies of itself in memory after switching apps or keyboards). It now stays light, and uses less battery.\n• Full width: the space bar is now centered under both thumbs.\n• Laptop mode (Duo half open): the keys now fill the whole bottom screen.\n• Dictation, redone: the keys make way for a big panel where you see your voice and your words as you speak. Tap the check mark to write them, or the cross to cancel. Foldboard opens once to turn on the microphone, then listens as soon as you're back, and the microphone is only on while you dictate.\n• Names get their capital letter (brett → Brett), and i becomes I.",
            "fr-FR": "• Nouveau : la dictée. Touche le micro au-dessus des touches et parle : c’est transcrit sur ton iPhone, rien n’est envoyé. La première fois, Foldboard s’ouvre un instant pour allumer le micro.\n• Nouveau : Où tu tapes. Foldboard apprend où tes pouces se posent vraiment et y décale les touches, un clavier fait pour toi (Écriture › Où tu tapes).\n• Correction plus fine : deux fautes dans un même mot (« vrizment » → « vraiment »), la rangée du bas mesurée exactement, deux mots tapés sans espace (« jaiete » → « j’ai été »), l’apostrophe oubliée (« sactiver » → « s’activer »).\n• De l’anglais sur le clavier français : une phrase en anglais est maintenant corrigée en anglais.\n• Tape un pays : son drapeau apparaît dans la barre de suggestions.\n• Trackpad de la barre d’espace : plus fluide, et il remonte maintenant jusqu’en haut d’une longue note.\n• Duo ouvert : le bouton … propose toujours les trois dispositions (suit ta main, pleine largeur, scindé).\n• Duo fermé en paysage : le clavier scindé fonctionne.\n• Les messages de position restent moins longtemps à l’écran.\n• Hauteur de la rangée de la barre d’espace : rends la rangée du bas plus haute ou plus basse (Position et taille › Touches).\n• Vibrations plus fiables.\n• Moins de batterie : les capteurs de mouvement ne tournent que là où le clavier suit ta main.\n• Nouveau : Mes mots. Les mots que Foldboard ne corrige jamais (argot, noms, marques), dans Écriture › Mes mots. Quand tu annules une correction, le mot s’y ajoute tout seul.\n• EN MAJUSCULES : corrections et suggestions restent en majuscules.\n• « Coller » dans la barre disparaît une fois collé, et au bout d’une minute.\n• Corrigé : iOS pouvait fermer le clavier (il gardait en mémoire d’anciennes copies de lui-même après un changement d’app ou de clavier). Il reste léger, et consomme moins de batterie.\n• Pleine largeur : la barre d’espace est maintenant centrée sous les deux pouces.\n• Mode portable (Duo à moitié ouvert) : les touches remplissent tout l’écran du bas.\n• Dictée repensée : les touches laissent la place à un grand panneau où tu vois ta voix et tes mots pendant que tu parles. La coche les écrit, la croix annule. Foldboard s’ouvre une fois pour allumer le micro, puis écoute dès ton retour, et le micro n’est allumé que pendant que tu dictes.\n• Les prénoms prennent leur majuscule (brett → Brett), et i devient I en anglais.",
        },
        "1.0.19": {
            "en-US": "• Fixed: a word written by sliding now keeps its capital letter (shift or start of sentence).\n• Fixed: resizing the keyboard could make iOS replace it with its own keyboard. Adjusting is now smooth and light.\n• Same layout as Apple's keyboard, in French and English: shift and delete keys, the 123 page and the bottom row (123, globe, emoji, space, return).\n• Split keyboard like Apple's: the halves sit at the edges of the screen, nothing in between, and a … button switches between full and split.\n• Many more emoji suggestions, in English and French (\"pizza\", \"pomme\", \"tree\"…).\n• Autocorrect fixes more typos, even on the first letter (\"gompris\" → \"compris\").\n• New home: settings in clear cards, one search for any setting or question, and a Questions and answers page.\n• When a new version is out, Foldboard tells you (the keyboard itself never goes online).\n• Fixed: Foldboard could be replaced by Apple's keyboard when opening the Duo. It now uses much less memory (dictionaries loaded once, emoji images freed when hidden).\n• Less jumpy autocorrect: only the wrong letters are replaced.\n• In apps that make the keyboard taller (Reddit), the keys stay at the bottom, under your thumbs.\n• Simpler size settings (Keys / Keyboard width, with explanations) and a Reset size button.\n• Two hands: the keyboard stays in the middle. Typing a few letters on one side (\"you\", \"oui\") no longer sends it to that side, and on screens where you chose full width or split, it never moves on its own.\n• Autocorrect fixes more typos: a forgotten or mistyped apostrophe (\"cedt\" → \"c’est\", \"jzi\" → \"j’ai\", \"qua\" → \"qu’à\"), two neighbouring keys missed in a long word (\"chzngrr\" → \"changer\"), less common words (\"lzrgeur\" → \"largeur\"), a missed space with a typo (\"lenremplaczment\" → \"le remplacement\"), and a → à after a verb (\"aller a la piscine\").\n• Emoji suggestions: type \"sad\", \"love\" or \"merci\" and an emoji shows up in the bar, like on Apple's keyboard (Typing › Emoji).\n• The 123 page matches Apple's keyboard: the apostrophe, ! and ? are back in their usual place.\n• Wider keys in full width, split halves closer to the edges, and the split keyboard no longer changes size between ABC and 123.\n• No more \"Allow Paste\" prompt each time you copy: Foldboard reads the clipboard only when you tap Paste or open it (Typing › Clipboard).\n• Trackpad: move up or down many lines in one gesture, all the way to the top.\n• Slide to type starts sooner on the big keys of the open Duo.\n• Suggestions appear instantly, without the fade.\n• New options: keep the hide-keyboard button while hiding the others, and turn off contact names in suggestions.",
            "fr-FR": "• Corrigé : un mot écrit en glissant garde sa majuscule (maj ou début de phrase).\n• Corrigé : régler la taille du clavier pouvait faire apparaître le clavier d'iOS à sa place. Le réglage est maintenant fluide et léger.\n• La même disposition que le clavier d'Apple, en français et en anglais : touches maj et effacer, page 123 et rangée du bas (123, globe, emoji, espace, retour).\n• Clavier scindé comme chez Apple : les moitiés au bord de l'écran, rien entre les deux, et un bouton … pour passer d'entier à scindé.\n• Bien plus d'emojis suggérés, en français et en anglais (« pomme », « pizza », « arbre »…).\n• La correction rattrape plus de fautes, même sur la première lettre (« gompris » → « compris »).\n• Nouvel accueil : les réglages en cartes claires, une seule recherche pour tout réglage ou question, et une page Questions fréquentes.\n• Quand une nouvelle version sort, Foldboard te le dit (le clavier lui-même ne va jamais sur internet).\n• Corrigé : Foldboard pouvait être remplacé par le clavier d'Apple à l'ouverture du Duo. Il utilise maintenant bien moins de mémoire (dictionnaires chargés une seule fois, images des emojis libérées quand elles sont cachées).\n• Correction plus douce : seules les lettres fausses sont remplacées.\n• Dans les apps qui agrandissent le clavier (Reddit), les touches restent en bas, sous les pouces.\n• Réglages de taille plus simples (Touches / Largeur du clavier, avec des explications) et un bouton pour rétablir la taille d'origine.\n• À deux mains, le clavier reste au milieu : quelques lettres d'un seul côté (« oui », « pour ») ne l'y envoient plus, et sur les écrans où tu as choisi entier ou en deux moitiés, il ne bouge plus jamais tout seul.\n• La correction rattrape plus de fautes : l'apostrophe oubliée ou ratée (« cedt » → « c’est », « jzi » → « j’ai », « qua » → « qu’à »), deux touches voisines ratées dans un mot long (« chzngrr » → « changer »), les mots moins courants (« lzrgeur » → « largeur »), l'espace ratée avec une faute (« lenremplaczment » → « le remplacement »), et a → à après un verbe (« aller a la piscine »).\n• Emojis suggérés : tape « triste », « amour » ou « merci » et un emoji apparaît dans la barre, comme sur le clavier d'Apple (Saisie › Emoji).\n• La page 123 est celle du clavier d'Apple : l'apostrophe, le ! et le ? retrouvent leur place habituelle.\n• Touches plus larges en pleine largeur, moitiés plus près des bords, et le clavier en deux ne change plus de taille entre ABC et 123.\n• Fini la demande « Autoriser à coller » à chaque copie : Foldboard ne lit le presse-papier que quand tu touches Coller ou l'ouvres (Saisie › Presse-papier).\n• Trackpad : monte ou descends de plusieurs lignes d'un seul geste, jusqu'en haut du texte.\n• Le glisser démarre plus vite sur les grandes touches du Duo ouvert.\n• Les suggestions s'affichent tout de suite, sans fondu.\n• Nouvelles options : garder le bouton masquer le clavier en cachant les autres, et couper les noms des contacts dans les suggestions."
        },
        "1.0.17": {
            "en-US": "• More accurate slide to type: misspellings hidden in the dictionary no longer win over the word you meant.\n• Better autocorrect when your thumb lands next to several keys in the same word (\"encprz\" → \"encore\").\n• Your week of typing: words, speed, typos fixed and words slid, counted on your iPhone only, with a card to share.\n• Optional number row above the letters (Position and size).\n• New setting: turn off the learning messages (Position and size › Top bar). Foldboard keeps learning your grip in the background.\n• Fixed: after using the emoji keyboard, iOS could close Foldboard and show its own English keyboard instead. The emoji keyboard now uses far less memory.\n• Clipboard as cards: what you copied now shows in a grid of cards, with more text visible, and it scrolls smoothly.\n• Cleaner top bar: you can now hide the position, settings and hide buttons (Position and size › Top bar), for more room for suggestions.\n• Key height for each screen: adjust it while the Duo is open and only the inner screen changes. In the app, turn on \"Different key height when open\" for a second slider.",
            "fr-FR": "• Écriture en glissant plus précise : les coquilles cachées dans le dictionnaire ne passent plus devant le mot voulu.\n• Meilleure correction quand le pouce tombe à côté de plusieurs touches dans le même mot (« encprz » → « encore »).\n• Ta semaine de frappe : mots, vitesse, fautes corrigées et mots glissés, comptés sur ton iPhone uniquement, avec une carte à partager.\n• Rangée de chiffres en option au-dessus des lettres (Position et taille).\n• Nouveau réglage : coupe les messages d'apprentissage (Position et taille › Barre du haut). Foldboard continue d'apprendre ta prise en main en silence.\n• Corrigé : après les emojis, iOS pouvait fermer Foldboard et afficher son clavier anglais à la place. Le clavier emoji utilise maintenant bien moins de mémoire.\n• Presse-papier en cartes : ce que tu as copié s'affiche en grille de cartes, avec plus de texte visible, et défile sans accroc.\n• Barre du haut plus épurée : tu peux maintenant cacher les boutons position, réglages et masquer (Position et taille › Barre du haut), pour plus de place pour les suggestions.\n• Une hauteur de touches par écran : règle-la Duo ouvert et seul l'écran intérieur change. Dans l'app, active « Hauteur différente une fois ouvert » pour un deuxième curseur."
        },
        "1.0.16": {
            "en-US": "• Fixed: after using the emoji keyboard, iOS could close Foldboard and show its own English keyboard instead. The emoji keyboard now uses far less memory.\n• Clipboard as cards: what you copied now shows in a grid of cards, with more text visible, and it scrolls smoothly.\n• Cleaner top bar: you can now hide the position, settings and hide buttons (Position and size › Top bar), for more room for suggestions.\n• Key height for each screen: adjust it while the Duo is open and only the inner screen changes. In the app, turn on \"Different key height when open\" for a second slider.",
            "fr-FR": "• Corrigé : après les emojis, iOS pouvait fermer Foldboard et afficher son clavier anglais à la place. Le clavier emoji utilise maintenant bien moins de mémoire.\n• Presse-papier en cartes : ce que tu as copié s'affiche en grille de cartes, avec plus de texte visible, et défile sans accroc.\n• Barre du haut plus épurée : tu peux maintenant cacher les boutons position, réglages et masquer (Position et taille › Barre du haut), pour plus de place pour les suggestions.\n• Une hauteur de touches par écran : règle-la Duo ouvert et seul l'écran intérieur change. Dans l'app, active « Hauteur différente une fois ouvert » pour un deuxième curseur."
        },
        "1.0.15": {
            "en-US": "• Cleaner top bar: you can now hide the position, settings and hide buttons (Position and size › Top bar), for more room for suggestions.\n• Key height for each screen: adjust it while the Duo is open and only the inner screen changes. In the app, turn on \"Different key height when open\" for a second slider.",
            "fr-FR": "• Barre du haut plus épurée : tu peux maintenant cacher les boutons position, réglages et masquer (Position et taille › Barre du haut), pour plus de place pour les suggestions.\n• Une hauteur de touches par écran : règle-la Duo ouvert et seul l'écran intérieur change. Dans l'app, active « Hauteur différente une fois ouvert » pour un deuxième curseur."
        },
        "1.0.14": {
            "en-US": "• New: emoji search. Tap the magnifying glass in the emoji bar and type a word (heart, laugh, party…).\n• Hold 123, slide to a number or symbol and let go: it's typed and the letters come back, like on Apple's keyboard.\n• You can hide the emoji key and show the globe as a smiley, to use Apple's emoji keyboard with stickers and Genmoji.\n• The money key follows your region ($, €, £…).\n• Corrections keep the capital letter at the start of a sentence.\n• French: estce becomes est-ce, peutetre peut-être, and many more hyphenated words.\n• Fixed: with the Automatic theme, several keyboards could appear on top of each other after folding or unfolding the Duo.\n• Foldboard now speaks 11 languages: German, Spanish, Italian, Dutch, Portuguese, Japanese, Korean, Chinese and Russian join English and French.\n• New: clipboard. What you copy in any app is kept on your iPhone (never sent anywhere): open it with the clipboard button at the top of the keyboard, pin what you want to keep, and paste with one tap. Something you just copied also shows up in the suggestion bar.\n• Space-bar trackpad: much more precise. Move slowly to go letter by letter, faster to jump further, and lines only change when you really move up or down.\n• Double space only adds a period when you tap space twice quickly.\n• Teach your thumbs in 30 seconds: type a sentence with each thumb and the keyboard follows your hand right away. Available anytime from the app.\n• Better hand detection: the size of each touch is now one more clue.\n• Your iPhone text replacements always work, even short ones, and your contacts' names are suggested and capitalized.\n• Accents in the order of your language (ä ö ü ß, á é í ó ú ñ, å ä ö), plus ž ł ğ ř and ° on 0.\n• French keyboard: type e then ’ for é, a then ’ for à (and ’ then e still works).\n• The space before a period or comma is removed automatically.\n• One-handed: the globe, emoji, settings and hide buttons next to the keyboard no longer move it to the other side. The period now sits on your thumb's side of the space bar.\n• Smarter autocorrect for every word: swapped letters (mainteannt → maintenant), a key next to the right one (courznt → courant), an extra or a missing letter (pourqoi → pourquoi), and short words (fe → de). its becomes it’s when it should (its great → it’s great, on its own stays).\n• More accurate slide to type: the keyboard now checks every turn of your path and its length, so long words like bonjour are no longer mistaken for shorter ones.",
            "fr-FR": "• Nouveau : recherche d'emojis. Touche la loupe dans la barre des emojis et tape un mot (cœur, rire, fête…).\n• Garde le doigt sur 123, glisse jusqu'à un chiffre ou un signe et lâche : il s'écrit et les lettres reviennent, comme sur le clavier d'Apple.\n• Tu peux cacher la touche emoji et afficher le globe en smiley, pour utiliser le clavier emoji d'Apple avec les autocollants et les Genmoji.\n• La touche monnaie suit ta région ($, €, £…).\n• Les corrections gardent la majuscule du début de phrase.\n• Les traits d'union : estce devient est-ce, peutetre peut-être, et bien d'autres.\n• Corrigé : avec le thème Automatique, plusieurs claviers pouvaient s'afficher les uns sur les autres après avoir plié ou déplié le Duo.\n• Foldboard parle maintenant 11 langues : allemand, espagnol, italien, néerlandais, portugais, japonais, coréen, chinois et russe rejoignent l'anglais et le français.\n• Nouveau : presse-papier. Ce que tu copies dans n'importe quelle app est gardé sur ton iPhone (jamais envoyé) : ouvre-le avec le bouton presse-papier en haut du clavier, épingle ce que tu veux garder et colle d'un appui. Ce que tu viens de copier apparaît aussi dans la barre de suggestions.\n• Pavé tactile de la barre d'espace bien plus précis : lentement, lettre par lettre ; plus vite, ça va plus loin. On ne change de ligne qu'en montant ou descendant franchement.\n• Le double espace n'ajoute un point que si tu tapes deux espaces coup sur coup.\n• Apprends-lui tes pouces en 30 secondes : tape une phrase avec chaque pouce et le clavier suit ta main tout de suite. Disponible à tout moment dans l'app.\n• Meilleure détection de la main : la taille de chaque appui devient un indice de plus.\n• Tes remplacements de texte de l'iPhone marchent toujours, même courts, et les prénoms de tes contacts sont proposés avec leur majuscule.\n• Les accents dans l'ordre de ta langue (ä ö ü ß, á é í ó ú ñ, å ä ö), plus ž ł ğ ř et ° sur le 0.\n• Clavier français : e puis ’ donne é, a puis ’ donne à (et ’ puis e marche toujours).\n• L'espace avant un point ou une virgule disparaît toute seule.\n• À une main : les boutons globe, emoji, réglages et masquer à côté du clavier ne le font plus changer de côté. Le point passe du côté de ton pouce, à côté de l'espace.\n• Une correction automatique plus intelligente, sur tous les mots : lettres inversées (mainteannt → maintenant), touche voisine (courznt → courant), lettre en trop ou oubliée (pourqoi → pourquoi), et mots courts (fe → de). En anglais, its devient it’s quand il le faut.\n• Écrire en glissant plus précis : le clavier vérifie chaque virage de ton tracé et sa longueur, un mot long comme bonjour n'est plus pris pour un mot plus court."
        },
        "1.0.13": {
            "en-US": "• Fixed: with the Automatic theme, several keyboards could appear on top of each other after folding or unfolding the Duo.\n• Foldboard now speaks 11 languages: German, Spanish, Italian, Dutch, Portuguese, Japanese, Korean, Chinese and Russian join English and French.\n• New: clipboard. What you copy in any app is kept on your iPhone (never sent anywhere): open it with the clipboard button at the top of the keyboard, pin what you want to keep, and paste with one tap. Something you just copied also shows up in the suggestion bar.\n• Space-bar trackpad: much more precise. Move slowly to go letter by letter, faster to jump further, and lines only change when you really move up or down.\n• Double space only adds a period when you tap space twice quickly.\n• Teach your thumbs in 30 seconds: type a sentence with each thumb and the keyboard follows your hand right away. Available anytime from the app.\n• Better hand detection: the size of each touch is now one more clue.\n• Your iPhone text replacements always work, even short ones, and your contacts' names are suggested and capitalized.\n• Accents in the order of your language (ä ö ü ß, á é í ó ú ñ, å ä ö), plus ž ł ğ ř and ° on 0.\n• French keyboard: type e then ’ for é, a then ’ for à (and ’ then e still works).\n• The space before a period or comma is removed automatically.\n• One-handed: the globe, emoji, settings and hide buttons next to the keyboard no longer move it to the other side. The period now sits on your thumb's side of the space bar.\n• Smarter autocorrect for every word: swapped letters (mainteannt → maintenant), a key next to the right one (courznt → courant), an extra or a missing letter (pourqoi → pourquoi), and short words (fe → de). its becomes it’s when it should (its great → it’s great, on its own stays).\n• More accurate slide to type: the keyboard now checks every turn of your path and its length, so long words like bonjour are no longer mistaken for shorter ones.",
            "fr-FR": "• Corrigé : avec le thème Automatique, plusieurs claviers pouvaient s'afficher les uns sur les autres après avoir plié ou déplié le Duo.\n• Foldboard parle maintenant 11 langues : allemand, espagnol, italien, néerlandais, portugais, japonais, coréen, chinois et russe rejoignent l'anglais et le français.\n• Nouveau : presse-papier. Ce que tu copies dans n'importe quelle app est gardé sur ton iPhone (jamais envoyé) : ouvre-le avec le bouton presse-papier en haut du clavier, épingle ce que tu veux garder et colle d'un appui. Ce que tu viens de copier apparaît aussi dans la barre de suggestions.\n• Pavé tactile de la barre d'espace bien plus précis : lentement, lettre par lettre ; plus vite, ça va plus loin. On ne change de ligne qu'en montant ou descendant franchement.\n• Le double espace n'ajoute un point que si tu tapes deux espaces coup sur coup.\n• Apprends-lui tes pouces en 30 secondes : tape une phrase avec chaque pouce et le clavier suit ta main tout de suite. Disponible à tout moment dans l'app.\n• Meilleure détection de la main : la taille de chaque appui devient un indice de plus.\n• Tes remplacements de texte de l'iPhone marchent toujours, même courts, et les prénoms de tes contacts sont proposés avec leur majuscule.\n• Les accents dans l'ordre de ta langue (ä ö ü ß, á é í ó ú ñ, å ä ö), plus ž ł ğ ř et ° sur le 0.\n• Clavier français : e puis ’ donne é, a puis ’ donne à (et ’ puis e marche toujours).\n• L'espace avant un point ou une virgule disparaît toute seule.\n• À une main : les boutons globe, emoji, réglages et masquer à côté du clavier ne le font plus changer de côté. Le point passe du côté de ton pouce, à côté de l'espace.\n• Une correction automatique plus intelligente, sur tous les mots : lettres inversées (mainteannt → maintenant), touche voisine (courznt → courant), lettre en trop ou oubliée (pourqoi → pourquoi), et mots courts (fe → de). En anglais, its devient it’s quand il le faut.\n• Écrire en glissant plus précis : le clavier vérifie chaque virage de ton tracé et sa longueur, un mot long comme bonjour n'est plus pris pour un mot plus court."
        },
        "1.0.12": {
            "en-US": "• Foldboard now speaks 11 languages: German, Spanish, Italian, Dutch, Portuguese, Japanese, Korean, Chinese and Russian join English and French.\n• New: clipboard. What you copy in any app is kept on your iPhone (never sent anywhere): open it with the clipboard button at the top of the keyboard, pin what you want to keep, and paste with one tap. Something you just copied also shows up in the suggestion bar.\n• Space-bar trackpad: much more precise. Move slowly to go letter by letter, faster to jump further, and lines only change when you really move up or down.\n• Double space only adds a period when you tap space twice quickly.\n• Teach your thumbs in 30 seconds: type a sentence with each thumb and the keyboard follows your hand right away. Available anytime from the app.\n• Better hand detection: the size of each touch is now one more clue.\n• Your iPhone text replacements always work, even short ones, and your contacts' names are suggested and capitalized.\n• Accents in the order of your language (ä ö ü ß, á é í ó ú ñ, å ä ö), plus ž ł ğ ř and ° on 0.\n• French keyboard: type e then ’ for é, a then ’ for à (and ’ then e still works).\n• The space before a period or comma is removed automatically.\n• One-handed: the globe, emoji, settings and hide buttons next to the keyboard no longer move it to the other side. The period now sits on your thumb's side of the space bar.\n• Smarter autocorrect for every word: swapped letters (mainteannt → maintenant), a key next to the right one (courznt → courant), an extra or a missing letter (pourqoi → pourquoi), and short words (fe → de). its becomes it’s when it should (its great → it’s great, on its own stays).\n• More accurate slide to type: the keyboard now checks every turn of your path and its length, so long words like bonjour are no longer mistaken for shorter ones.",
            "fr-FR": "• Foldboard parle maintenant 11 langues : allemand, espagnol, italien, néerlandais, portugais, japonais, coréen, chinois et russe rejoignent l'anglais et le français.\n• Nouveau : presse-papier. Ce que tu copies dans n'importe quelle app est gardé sur ton iPhone (jamais envoyé) : ouvre-le avec le bouton presse-papier en haut du clavier, épingle ce que tu veux garder et colle d'un appui. Ce que tu viens de copier apparaît aussi dans la barre de suggestions.\n• Pavé tactile de la barre d'espace bien plus précis : lentement, lettre par lettre ; plus vite, ça va plus loin. On ne change de ligne qu'en montant ou descendant franchement.\n• Le double espace n'ajoute un point que si tu tapes deux espaces coup sur coup.\n• Apprends-lui tes pouces en 30 secondes : tape une phrase avec chaque pouce et le clavier suit ta main tout de suite. Disponible à tout moment dans l'app.\n• Meilleure détection de la main : la taille de chaque appui devient un indice de plus.\n• Tes remplacements de texte de l'iPhone marchent toujours, même courts, et les prénoms de tes contacts sont proposés avec leur majuscule.\n• Les accents dans l'ordre de ta langue (ä ö ü ß, á é í ó ú ñ, å ä ö), plus ž ł ğ ř et ° sur le 0.\n• Clavier français : e puis ’ donne é, a puis ’ donne à (et ’ puis e marche toujours).\n• L'espace avant un point ou une virgule disparaît toute seule.\n• À une main : les boutons globe, emoji, réglages et masquer à côté du clavier ne le font plus changer de côté. Le point passe du côté de ton pouce, à côté de l'espace.\n• Une correction automatique plus intelligente, sur tous les mots : lettres inversées (mainteannt → maintenant), touche voisine (courznt → courant), lettre en trop ou oubliée (pourqoi → pourquoi), et mots courts (fe → de). En anglais, its devient it’s quand il le faut.\n• Écrire en glissant plus précis : le clavier vérifie chaque virage de ton tracé et sa longueur, un mot long comme bonjour n'est plus pris pour un mot plus court."
        },
        "1.0.11": {
            "en-US": "• Teach your thumbs in 30 seconds: type a sentence with each thumb and the keyboard follows your hand right away. Available anytime from the app.\n• Better hand detection: the size of each touch is now one more clue.\n• Your iPhone text replacements always work, even short ones, and your contacts' names are suggested and capitalized.\n• Accents in the order of your language (ä ö ü ß, á é í ó ú ñ, å ä ö), plus ž ł ğ ř and ° on 0.\n• French keyboard: type e then ’ for é, a then ’ for à (and ’ then e still works).\n• The space before a period or comma is removed automatically.\n• One-handed: the globe, emoji, settings and hide buttons next to the keyboard no longer move it to the other side. The period now sits on your thumb's side of the space bar.\n• Smarter autocorrect for every word: swapped letters (mainteannt → maintenant), a key next to the right one (courznt → courant), an extra or a missing letter (pourqoi → pourquoi), and short words (fe → de). its becomes it’s when it should (its great → it’s great, on its own stays).\n• More accurate slide to type: the keyboard now checks every turn of your path and its length, so long words like bonjour are no longer mistaken for shorter ones.",
            "fr-FR": "• Apprends-lui tes pouces en 30 secondes : tape une phrase avec chaque pouce et le clavier suit ta main tout de suite. Disponible à tout moment dans l'app.\n• Meilleure détection de la main : la taille de chaque appui devient un indice de plus.\n• Tes remplacements de texte de l'iPhone marchent toujours, même courts, et les prénoms de tes contacts sont proposés avec leur majuscule.\n• Les accents dans l'ordre de ta langue (ä ö ü ß, á é í ó ú ñ, å ä ö), plus ž ł ğ ř et ° sur le 0.\n• Clavier français : e puis ’ donne é, a puis ’ donne à (et ’ puis e marche toujours).\n• L'espace avant un point ou une virgule disparaît toute seule.\n• À une main : les boutons globe, emoji, réglages et masquer à côté du clavier ne le font plus changer de côté. Le point passe du côté de ton pouce, à côté de l'espace.\n• Une correction automatique plus intelligente, sur tous les mots : lettres inversées (mainteannt → maintenant), touche voisine (courznt → courant), lettre en trop ou oubliée (pourqoi → pourquoi), et mots courts (fe → de). En anglais, its devient it’s quand il le faut.\n• Écrire en glissant plus précis : le clavier vérifie chaque virage de ton tracé et sa longueur, un mot long comme bonjour n'est plus pris pour un mot plus court."
        },
        "1.0.10": {
            "en-US": "The biggest update yet:\n• Smarter hand detection: the keyboard now combines how you hold the phone, where your thumb lands and how the phone moves when you tap, and shows how often it picks the right side.\n• Slide to type: glide your finger from letter to letter, like Apple's keyboard, with precise word matching.\n• Space-bar trackpad: the cursor now follows your finger in every direction, like on Apple's keyboard.\n• One-handed on the open Duo: the suggestion bar stays above the keyboard, within reach of your thumb.\n• Long-press the period for the apostrophe and the comma.\n• New language model: corrections and suggestions that follow your sentence, and the next word after a space.\n• Corrections use where your finger landed, and only fix real typos. It learns your words.\n• Forgotten apostrophes and accents (dont → don't), missing spaces, English and French mixed.\n• Follow-your-hand starts again on its own after you use the arrows.\n• Option to follow your hand on the open Duo in landscape. Split keyboard: V on both halves.",
            "fr-FR": "La plus grosse mise à jour :\n• Détection de la main plus intelligente : le clavier combine la façon dont tu tiens le téléphone, où ton pouce tombe sur les touches et comment le téléphone bouge quand tu tapes, et t'affiche à quel point il choisit le bon côté.\n• Écrire en glissant : fais glisser ton doigt de lettre en lettre, comme sur le clavier d'Apple, avec une reconnaissance précise des mots.\n• Pavé tactile de la barre d'espace : le curseur suit ton doigt dans tous les sens, comme sur le clavier d'Apple.\n• Duo ouvert à une main : la barre de suggestions reste au-dessus du clavier, à portée du pouce.\n• Appui long sur le point pour l'apostrophe et la virgule.\n• Nouveau modèle de langue : des corrections et suggestions qui suivent ta phrase, et le mot suivant après une espace.\n• La correction tient compte de l'endroit où ton doigt s'est posé et apprend tes mots.\n• Accents et apostrophes oubliés (ca → ça, jai → j'ai), espaces oubliées, français et anglais mélangés, touche ’ pour les accents.\n• Suivre ta main reprend tout seul après les flèches.\n• Option pour suivre ta main sur le Duo ouvert en paysage. Clavier coupé : le V des deux côtés."
        },
        "1.0.9": {
            "en-US": "The biggest update yet:\n• Slide to type: glide your finger from letter to letter, like Apple's keyboard, with precise word matching.\n• Space-bar trackpad: the cursor now follows your finger in every direction, like on Apple's keyboard.\n• One-handed on the open Duo: the suggestion bar stays above the keyboard, within reach of your thumb.\n• Long-press the period for the apostrophe and the comma.\n• New language model: corrections and suggestions that follow your sentence, and the next word after a space.\n• Corrections use where your finger landed, and only fix real typos. It learns your words.\n• Forgotten apostrophes and accents (dont → don't), missing spaces, English and French mixed.\n• Follow-your-hand starts again on its own after you use the arrows.\n• Option to follow your hand on the open Duo in landscape. Split keyboard: V on both halves.",
            "fr-FR": "La plus grosse mise à jour :\n• Écrire en glissant : fais glisser ton doigt de lettre en lettre, comme sur le clavier d'Apple, avec une reconnaissance précise des mots.\n• Pavé tactile de la barre d'espace : le curseur suit ton doigt dans tous les sens, comme sur le clavier d'Apple.\n• Duo ouvert à une main : la barre de suggestions reste au-dessus du clavier, à portée du pouce.\n• Appui long sur le point pour l'apostrophe et la virgule.\n• Nouveau modèle de langue : des corrections et suggestions qui suivent ta phrase, et le mot suivant après une espace.\n• La correction tient compte de l'endroit où ton doigt s'est posé et apprend tes mots.\n• Accents et apostrophes oubliés (ca → ça, jai → j'ai), espaces oubliées, français et anglais mélangés, touche ’ pour les accents.\n• Suivre ta main reprend tout seul après les flèches.\n• Option pour suivre ta main sur le Duo ouvert en paysage. Clavier coupé : le V des deux côtés."
        },
        "1.0.8": {
            "en-US": "The biggest update yet:\n• Slide to type: glide your finger from letter to letter, like Apple's keyboard.\n• One-handed on the open Duo: the suggestion bar stays above the keyboard, within reach of your thumb.\n• Long-press the period for the apostrophe and the comma.\n• New language model: corrections and suggestions that follow your sentence, and the next word after a space.\n• Corrections use where your finger landed, and only fix real typos. It learns your words.\n• Forgotten apostrophes and accents (dont → don't), missing spaces, English and French mixed.\n• Follow-your-hand starts again on its own after you use the arrows.\n• Option to follow your hand on the open Duo in landscape. Split keyboard: V on both halves.",
            "fr-FR": "La plus grosse mise à jour :\n• Écrire en glissant : fais glisser ton doigt de lettre en lettre, comme sur le clavier d'Apple.\n• Duo ouvert à une main : la barre de suggestions reste au-dessus du clavier, à portée du pouce.\n• Appui long sur le point pour l'apostrophe et la virgule.\n• Nouveau modèle de langue : des corrections et suggestions qui suivent ta phrase, et le mot suivant après une espace.\n• La correction tient compte de l'endroit où ton doigt s'est posé et apprend tes mots.\n• Accents et apostrophes oubliés (ca → ça, jai → j'ai), espaces oubliées, français et anglais mélangés, touche ’ pour les accents.\n• Suivre ta main reprend tout seul après les flèches.\n• Option pour suivre ta main sur le Duo ouvert en paysage. Clavier coupé : le V des deux côtés."
        },
        "1.0.7": {
            "en-US": "Smarter typing, like Apple's keyboard:\n• New language model: much better corrections and suggestions that follow your sentence, and the next word in the bar after a space.\n• Corrections use where your finger actually landed, and only fix real typos.\n• Learns your own words and the way you write.\n• Forgotten apostrophes and accents: dont → don't, im → I'm, ca → ça.\n• Missing space: \"helloworld\" → \"hello world\".\n• French and English mixed: English words are no longer \"corrected\" on a French keyboard.\n• Double space adds a period after quotes and emojis too.\n• Follow-your-hand: after you move it with the arrows, it starts following your hand again on its own.\n• Option to follow your hand on the open Duo in landscape.\n• Split keyboard: the V key on both halves, like Apple's.",
            "fr-FR": "Une frappe bien plus intelligente, comme le clavier d'Apple :\n• Nouveau modèle de langue : des corrections et des suggestions qui suivent ta phrase, et le mot suivant dans la barre après une espace.\n• La correction tient compte de l'endroit où ton doigt s'est posé, et ne corrige que les vraies fautes de frappe.\n• Il apprend tes mots et ta façon d'écrire.\n• Accents et apostrophes oubliés : ca → ça, apres → après, jai → j'ai, et « je vais a » → « je vais à ».\n• La touche ’ à droite du N sert d'accent : ’ puis e → é.\n• Espace oubliée : « bonjourtoi » → « bonjour toi ».\n• Français et anglais mélangés : les mots anglais ne sont plus « corrigés » en français.\n• Le double espace met un point aussi après un guillemet ou un emoji.\n• Suivre ta main : après un déplacement avec les flèches, le clavier se remet à suivre ta main tout seul.\n• Option pour suivre ta main sur le Duo ouvert en paysage.\n• Clavier coupé en deux : le V des deux côtés, comme chez Apple."
        },
        "1.0.6": {
            "en-US": "The biggest update yet!\n• New guide: every keyboard button explained, and how to teach it where you want it.\n• Trackpad: hold the space bar, the letters fade and you move the cursor anywhere, up and down too, like on Apple's keyboard.\n• Keyboard in the middle: a new button puts the keyboard in the middle for two hands, and Foldboard learns when you like it there.\n• Duo open in portrait: a bigger full keyboard, with large keys like Apple's.\n• Left-hand keyboard: the period moves to the other side of the space bar, so typing is mirrored.\n• New Swedish layout (å, ö, ä).\n• Shows what it learns: \"Noted\" when you correct it, milestones of learned habits, and a \"Your keyboard is learning\" card in the app.\n• Reminders before your free trial ends.\n• Glass theme: see-through keys.\n• New icon, and better key detection near the edges.",
            "fr-FR": "La plus grosse mise à jour !\n• Nouveau guide : chaque bouton du clavier expliqué, et comment lui apprendre où tu le veux.\n• Pavé tactile : garde le doigt sur la barre d'espace, les lettres s'effacent et tu déplaces le curseur partout, en haut et en bas aussi, comme sur le clavier d'Apple.\n• Clavier au milieu : un nouveau bouton le met au milieu pour écrire à deux mains, et Foldboard apprend quand tu le préfères là.\n• Duo ouvert en portrait : un clavier entier plus grand, avec de grandes touches comme celui d'Apple.\n• Clavier à gauche : le point passe de l'autre côté de l'espace, la frappe est en miroir.\n• Nouvelle disposition suédoise (å, ö, ä).\n• Il montre ce qu'il apprend : « Noté » quand tu le corriges, des paliers d'habitudes apprises et une carte « Ton clavier apprend » dans l'app.\n• Des rappels avant la fin de l'essai gratuit.\n• Thème Verre : des touches translucides.\n• Nouvelle icône, et touches mieux reconnues près des bords.",
        },
    },
}

# Peekaclaw : ses nouveautés sont écrites avec sa fiche (pince/tools/listing.py -> tools/meta/peekaclaw.json).
try:
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools", "meta", "peekaclaw.json"), encoding="utf-8") as _f:
        _peekaclaw = json.load(_f)
    APP_NOTES["com.padelup.pince"] = {_peekaclaw.get("version", ""): {loc: m["whatsNew"] for loc, m in _peekaclaw["locales"].items()
                                                                        if m.get("whatsNew")}}
except (OSError, ValueError, KeyError):
    pass

# Lucarne : ses nouveautés sont écrites avec sa fiche (lucarne/tools/listing.py -> tools/meta/lucarne.json).
try:
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "tools", "meta", "lucarne.json"), encoding="utf-8") as _f:
        _lucarne = json.load(_f)
    APP_NOTES["com.padelup.lucarne"] = {_lucarne.get("version", ""): {loc: m["whatsNew"] for loc, m in _lucarne["locales"].items()
                                                                      if m.get("whatsNew")}}
except (OSError, ValueError, KeyError):
    pass

RELEASE_NOTES = {
    "1.0.3": WHATS_NEW_103,
    "1.0.43": {
        "en-US": "• Easier automatic counting: if Foldly isn't counting while the app is closed, it now tells you clearly and takes you to the setup.\n• Back from Shortcuts, the test starts by itself and shows you whether it works.",
        "fr-FR": "• Comptage automatique plus simple : si Foldly ne compte pas quand l'app est fermée, il te le dit clairement et t'emmène aux réglages.\n• Au retour de Raccourcis, le test démarre tout seul et te montre si ça marche.",
        "de-DE": "• Automatisches Zählen ist einfacher: Wenn Foldly bei geschlossener App nicht zählt, sagt es dir das jetzt deutlich und bringt dich zur Einrichtung.\n• Zurück aus Kurzbefehle startet der Test von selbst und zeigt dir, ob es funktioniert.",
        "es-ES": "• Recuento automático más fácil: si Foldly no cuenta con la app cerrada, ahora te lo dice claramente y te lleva a la configuración.\n• Al volver de Atajos, la prueba empieza sola y te muestra si funciona.",
        "it": "• Conteggio automatico più semplice: se Foldly non conta quando l'app è chiusa, ora te lo dice chiaramente e ti porta alla configurazione.\n• Tornando da Comandi rapidi, il test parte da solo e ti mostra se funziona.",
        "pt-BR": "• Contagem automática mais fácil: se o Foldly não estiver contando com o app fechado, agora ele avisa claramente e leva você à configuração.\n• Ao voltar do Atalhos, o teste começa sozinho e mostra se está funcionando.",
        "nl-NL": "• Automatisch tellen is makkelijker: telt Foldly niet als de app gesloten is, dan zegt het dat nu duidelijk en brengt het je naar de instellingen.\n• Terug uit Opdrachten start de test vanzelf en zie je of het werkt.",
        "ja": "• 自動カウントがより簡単に：アプリを閉じている間にカウントできていない場合、はっきりお知らせし、設定画面へご案内します。\n• ショートカットから戻ると、テストが自動で始まり、動作を確認できます。",
        "ko": "• 더 쉬워진 자동 카운트: 앱이 닫혀 있을 때 세지 못하고 있으면 이제 분명하게 알려 주고 설정으로 안내합니다.\n• 단축어에서 돌아오면 테스트가 자동으로 시작되어 작동 여부를 보여 줍니다.",
        "zh-Hans": "• 自动计数更简单：如果 App 关闭时 Foldly 没有计数，现在会明确提示并带你前往设置。\n• 从“快捷指令”返回后，测试会自动开始，告诉你是否正常工作。",
        "zh-Hant": "• 自動計數更簡單：如果 App 關閉時 Foldly 沒有計數，現在會明確提示並帶你前往設定。\n• 從「捷徑」返回後，測試會自動開始，告訴你是否正常運作。",
        "ru": "• Автоматический подсчёт стал проще: если Foldly не считает, когда приложение закрыто, он ясно сообщит об этом и откроет настройку.\n• После возврата из «Команд» проверка запускается сама и показывает, всё ли работает.",
    },
    "1.0.42": {
        "en-US": "• Fixed: when your Duo stayed open for more than 16 hours in a row, its open time was lost. It is now counted across days, up to 3 days in a row.\n• The thank-you price for Foldly+ has ended, so its message is gone from the app. Thank you to everyone who took part!\n• Also in the latest update: a fold is no longer counted at night while your Duo is open, locked and charging.",
        "fr-FR": "• Corrigé : quand ton Duo restait ouvert plus de 16 heures d'affilée, son temps ouvert était perdu. Il est maintenant compté d'un jour à l'autre, jusqu'à 3 jours d'affilée.\n• Le prix de remerciement de Foldly+ est terminé : son message disparaît de l'app. Merci à tous ceux qui en ont profité !\n• Aussi dans la dernière mise à jour : plus de pli compté la nuit quand ton Duo est ouvert, verrouillé et en charge.",
        "de-DE": "• Behoben: Wenn dein Duo länger als 16 Stunden am Stück offen war, ging die offene Zeit verloren. Sie wird jetzt über mehrere Tage gezählt, bis zu 3 Tage am Stück.\n• Der Dankeschön-Preis für Foldly+ ist beendet, der Hinweis ist aus der App verschwunden. Danke an alle, die mitgemacht haben!\n• Ebenfalls im letzten Update: Nachts wird keine Faltung mehr gezählt, wenn dein Duo offen, gesperrt und am Ladegerät ist.",
        "es-ES": "• Corregido: si el Duo pasaba más de 16 horas seguidas abierto, se perdía ese tiempo. Ahora se cuenta de un día a otro, hasta 3 días seguidos.\n• El precio de agradecimiento de Foldly+ ha terminado y su mensaje ya no aparece en la app. ¡Gracias a quienes lo aprovecharon!\n• También en la última actualización: ya no se cuenta un pliegue por la noche con el Duo abierto, bloqueado y cargando.",
        "it": "• Corretto: se il Duo restava aperto per più di 16 ore di fila, quel tempo andava perso. Ora viene contato da un giorno all'altro, fino a 3 giorni di fila.\n• Il prezzo di ringraziamento di Foldly+ è terminato e il messaggio non appare più nell'app. Grazie a chi ne ha approfittato!\n• Anche nell'ultimo aggiornamento: di notte non viene più contata una chiusura con il Duo aperto, bloccato e in carica.",
        "pt-BR": "• Corrigido: quando o Duo ficava aberto por mais de 16 horas seguidas, esse tempo se perdia. Agora ele é contado de um dia para o outro, por até 3 dias seguidos.\n• O preço de agradecimento do Foldly+ terminou, e o aviso saiu do app. Obrigado a quem aproveitou!\n• Também na última atualização: nenhuma dobra é contada à noite com o Duo aberto, bloqueado e carregando.",
        "nl-NL": "• Opgelost: als je Duo langer dan 16 uur achter elkaar open bleef, ging die tijd verloren. Die telt nu door over meerdere dagen, tot 3 dagen achter elkaar.\n• De bedankprijs voor Foldly+ is voorbij, dus de melding is uit de app verdwenen. Bedankt aan iedereen die meedeed!\n• Ook in de laatste update: 's nachts wordt geen vouw meer geteld terwijl je Duo open, vergrendeld en aan de lader is.",
        "ja": "• 修正：Duoを16時間以上続けて開いていると、開いていた時間が記録されない問題を直しました。日をまたいでも、最長3日間続けて数えます。\n• Foldly+の感謝価格は終了したため、アプリ内のお知らせを削除しました。ご利用いただいた皆さま、ありがとうございました！\n• 前回のアップデート：夜間、Duoを開いたままロックして充電しているときに、折りたたみが数えられることはなくなりました。",
        "ko": "• 수정: Duo를 16시간 넘게 계속 펼쳐 두면 펼친 시간이 사라지던 문제를 해결했습니다. 이제 날짜가 바뀌어도 최대 3일까지 이어서 계산합니다.\n• Foldly+ 감사 가격이 종료되어 앱에서 안내를 없앴습니다. 함께해 주신 모든 분께 감사드립니다!\n• 지난 업데이트: 밤에 Duo를 펼친 채 잠그고 충전하는 동안 더 이상 접은 횟수가 늘어나지 않습니다.",
        "zh-Hans": "• 修复：Duo 连续展开超过 16 小时后，展开时间会丢失。现在可跨天计算，最长连续 3 天。\n• Foldly+ 感谢价已结束，应用内的相关提示已移除。感谢每一位参与的朋友！\n• 上次更新还包括：夜间 Duo 展开、锁定并充电时，不再误计折叠。",
        "zh-Hant": "• 修正：Duo 連續展開超過 16 小時後，展開時間會遺失。現在可跨日計算，最長連續 3 天。\n• Foldly+ 感謝價已結束，App 內的相關提示已移除。感謝每一位參與的朋友！\n• 上次更新還包括：夜間 Duo 展開、鎖定並充電時，不再誤計摺疊。",
        "ru": "• Исправлено: если Duo оставался открытым более 16 часов подряд, это время терялось. Теперь оно считается и при смене дня, до 3 дней подряд.\n• Специальная цена на Foldly+ больше не действует, и сообщение о ней убрано из приложения. Спасибо всем, кто воспользовался!\n• Также в последнем обновлении: ночью складывание больше не засчитывается, если Duo открыт, заблокирован и заряжается.",
    },
    "1.0.41": {
        "en-US": "• The thank-you price for Foldly+ has ended, so its message is gone from the app. Thank you to everyone who took part!\n• Also in the latest update: a fold is no longer counted at night while your Duo is open, locked and charging.",
        "fr-FR": "• Le prix de remerciement de Foldly+ est terminé : son message disparaît de l'app. Merci à tous ceux qui en ont profité !\n• Aussi dans la dernière mise à jour : plus de pli compté la nuit quand ton Duo est ouvert, verrouillé et en charge.",
        "de-DE": "• Der Dankeschön-Preis für Foldly+ ist beendet, der Hinweis ist aus der App verschwunden. Danke an alle, die mitgemacht haben!\n• Ebenfalls im letzten Update: Nachts wird keine Faltung mehr gezählt, wenn dein Duo offen, gesperrt und am Ladegerät ist.",
        "es-ES": "• El precio de agradecimiento de Foldly+ ha terminado y su mensaje ya no aparece en la app. ¡Gracias a quienes lo aprovecharon!\n• También en la última actualización: ya no se cuenta un pliegue por la noche con el Duo abierto, bloqueado y cargando.",
        "it": "• Il prezzo di ringraziamento di Foldly+ è terminato e il messaggio non appare più nell'app. Grazie a chi ne ha approfittato!\n• Anche nell'ultimo aggiornamento: di notte non viene più contata una chiusura con il Duo aperto, bloccato e in carica.",
        "pt-BR": "• O preço de agradecimento do Foldly+ terminou, e o aviso saiu do app. Obrigado a quem aproveitou!\n• Também na última atualização: nenhuma dobra é contada à noite com o Duo aberto, bloqueado e carregando.",
        "nl-NL": "• De bedankprijs voor Foldly+ is voorbij, dus de melding is uit de app verdwenen. Bedankt aan iedereen die meedeed!\n• Ook in de laatste update: 's nachts wordt geen vouw meer geteld terwijl je Duo open, vergrendeld en aan de lader is.",
        "ja": "• Foldly+の感謝価格は終了したため、アプリ内のお知らせを削除しました。ご利用いただいた皆さま、ありがとうございました！\n• 前回のアップデート：夜間、Duoを開いたままロックして充電しているときに、折りたたみが数えられることはなくなりました。",
        "ko": "• Foldly+ 감사 가격이 종료되어 앱에서 안내를 없앴습니다. 함께해 주신 모든 분께 감사드립니다!\n• 지난 업데이트: 밤에 Duo를 펼친 채 잠그고 충전하는 동안 더 이상 접은 횟수가 늘어나지 않습니다.",
        "zh-Hans": "• Foldly+ 感谢价已结束，应用内的相关提示已移除。感谢每一位参与的朋友！\n• 上次更新还包括：夜间 Duo 展开、锁定并充电时，不再误计折叠。",
        "zh-Hant": "• Foldly+ 感謝價已結束，App 內的相關提示已移除。感謝每一位參與的朋友！\n• 上次更新還包括：夜間 Duo 展開、鎖定並充電時，不再誤計摺疊。",
        "ru": "• Специальная цена на Foldly+ больше не действует, и сообщение о ней убрано из приложения. Спасибо всем, кто воспользовался!\n• Также в последнем обновлении: ночью складывание больше не засчитывается, если Duo открыт, заблокирован и заряжается.",
    },
    "1.0.40": {
        "en-US": "• Fixed: a fold could be counted at night while your Duo was open, locked and charging, even though nobody touched it. Thank you to everyone who reported it!",
        "fr-FR": "• Corrigé : un pli pouvait être compté la nuit alors que ton Duo était ouvert, verrouillé et en charge, sans que personne n'y touche. Merci à ceux qui l'ont signalé !",
        "de-DE": "• Behoben: Nachts konnte eine Faltung gezählt werden, obwohl dein Duo offen, gesperrt und am Ladegerät war und niemand es berührt hat. Danke an alle, die es gemeldet haben!",
        "es-ES": "• Corregido: por la noche podía contarse un pliegue con el Duo abierto, bloqueado y cargando, sin que nadie lo tocara. ¡Gracias a quienes lo avisaron!",
        "it": "• Corretto: di notte poteva essere contata una chiusura con il Duo aperto, bloccato e in carica, senza che nessuno lo toccasse. Grazie a chi l'ha segnalato!",
        "pt-BR": "• Corrigido: à noite, uma dobra podia ser contada com o Duo aberto, bloqueado e carregando, sem ninguém tocar nele. Obrigado a quem avisou!",
        "nl-NL": "• Opgelost: 's nachts kon een vouw worden geteld terwijl je Duo open, vergrendeld en aan de lader was, zonder dat iemand hem aanraakte. Bedankt aan iedereen die het meldde!",
        "ja": "• 修正：夜間、Duoを開いたままロックして充電しているとき、触っていないのに折りたたみが1回数えられることがある問題を直しました。ご報告ありがとうございました！",
        "ko": "• 수정: 밤에 Duo를 펼친 채 잠그고 충전하는 동안, 아무도 만지지 않았는데 접은 횟수가 늘어날 수 있던 문제를 해결했습니다. 알려 주신 분들께 감사드립니다!",
        "zh-Hans": "• 修复：夜间 Duo 展开、锁定并充电时，即使没人碰它，也可能多计一次折叠。感谢各位的反馈！",
        "zh-Hant": "• 修正：夜間 Duo 展開、鎖定並充電時，即使沒人碰它，也可能多計一次摺疊。感謝各位的回報！",
        "ru": "• Исправлено: ночью могло засчитаться складывание, хотя Duo был открыт, заблокирован и заряжался, и никто его не трогал. Спасибо всем, кто сообщил!",
    },
    "1.0.39": {
        "en-US": "• Thank you for 10,000 downloads! To say thank you, Foldly+ for life is at a special price until December 31. You will find it on the home screen.\n• Happy New Year from Foldly!",
        "fr-FR": "• Merci pour les 10 000 téléchargements ! Pour te remercier, Foldly+ à vie est à prix réduit jusqu'au 31 décembre. Tu le trouveras sur l'accueil.\n• Bonne année de la part de Foldly !",
        "de-DE": "• Danke für 10.000 Downloads! Als Dankeschön gibt es Foldly+ auf Lebenszeit bis zum 31. Dezember zum Sonderpreis. Du findest es auf dem Startbildschirm.\n• Foldly wünscht ein frohes neues Jahr!",
        "es-ES": "• ¡Gracias por las 10 000 descargas! Para darte las gracias, Foldly+ de por vida tiene un precio especial hasta el 31 de diciembre. Lo encontrarás en la pantalla de inicio.\n• ¡Feliz año nuevo de parte de Foldly!",
        "it": "• Grazie per i 10.000 download! Per ringraziarti, Foldly+ a vita è a un prezzo speciale fino al 31 dicembre. Lo trovi nella schermata principale.\n• Buon anno da Foldly!",
        "pt-BR": "• Obrigado pelos 10.000 downloads! Para agradecer, o Foldly+ vitalício está com preço especial até 31 de dezembro. Você encontra na tela inicial.\n• Feliz ano novo do Foldly!",
        "nl-NL": "• Bedankt voor 10.000 downloads! Als bedankje heeft Foldly+ voor altijd een speciale prijs tot en met 31 december. Je vindt het op het beginscherm.\n• Gelukkig nieuwjaar van Foldly!",
        "ja": "• 10,000ダウンロード、ありがとうございます！ 感謝を込めて、Foldly+（買い切り）を12月31日まで特別価格でご提供します。ホーム画面からどうぞ。\n• よいお年をお迎えください！",
        "ko": "• 10,000 다운로드, 감사합니다! 감사의 마음으로 Foldly+ 평생 이용권을 12월 31일까지 특별가로 드립니다. 홈 화면에서 확인하세요.\n• 새해 복 많이 받으세요!",
        "zh-Hans": "• 下载量突破 10,000，谢谢大家！为表谢意，Foldly+ 终身版在 12 月 31 日前享特别优惠价，可在主屏幕查看。\n• Foldly 祝你新年快乐！",
        "zh-Hant": "• 下載量突破 10,000，謝謝大家！為表謝意，Foldly+ 終身版在 12 月 31 日前享特別優惠價，可在主畫面查看。\n• Foldly 祝你新年快樂！",
        "ru": "• Спасибо за 10 000 загрузок! В знак благодарности Foldly+ навсегда доступен по специальной цене до 31 декабря. Предложение — на главном экране.\n• С наступающим Новым годом от Foldly!",
    },
    # Sans émoji : Apple refuse « 🎉 » dans les nouveautés (INVALID_CHARACTERS, 20 décembre).
    "1.0.38": {
        "en-US": "• New: the Duo logbook. A bump in the crease, a crack, a new screen protector, a repair? Note it in Settings › Duo logbook: Foldly keeps the date and your fold count at that moment, and marks it on your History chart. An idea from the community: thank you!\n• Thank you for 10,000 downloads! A thank-you card on the home screen, with a word about what comes next.\n• Foldly is now on X: follow @foldly_app for news, and to reach me faster.",
        "fr-FR": "• Nouveau : le Carnet du Duo. Une bosse dans le pli, une fissure, un nouveau film d'écran, une réparation ? Note-le dans Réglages › Carnet du Duo : Foldly garde la date et ton nombre de plis à ce moment-là, et le marque sur le graphique de l'Historique. Une idée de la communauté : merci !\n• Merci pour les 10 000 téléchargements ! Une carte de remerciement sur l'accueil, avec un mot sur la suite.\n• Foldly est maintenant sur X : suis @foldly_app pour les nouveautés, et pour me joindre plus vite.",
        "de-DE": "• Neu: das Duo-Logbuch. Eine Delle in der Falz, ein Riss, eine neue Schutzfolie, eine Reparatur? Notiere es unter Einstellungen › Duo-Logbuch: Foldly merkt sich das Datum und deine Faltungen zu diesem Zeitpunkt und markiert es im Verlaufsdiagramm. Eine Idee aus der Community: danke!\n• Danke für 10.000 Downloads! Eine Dankeskarte auf dem Startbildschirm, mit ein paar Worten dazu, wie es weitergeht.\n• Foldly ist jetzt auf X: Folge @foldly_app für Neuigkeiten und um mich schneller zu erreichen.",
        "es-ES": "• Nuevo: el Diario del Duo. ¿Un bulto en el pliegue, una grieta, un protector nuevo, una reparación? Anótalo en Ajustes › Diario del Duo: Foldly guarda la fecha y tus pliegues en ese momento, y lo marca en la gráfica del Historial. Una idea de la comunidad: ¡gracias!\n• ¡Gracias por las 10 000 descargas! Una tarjeta de agradecimiento en la pantalla de inicio, con unas palabras sobre lo que viene.\n• Foldly ya está en X: sigue a @foldly_app para las novedades y para contactarme más rápido.",
        "it": "• Novità: il Diario del Duo. Un rigonfiamento nella piega, una crepa, una nuova pellicola, una riparazione? Annotalo in Impostazioni › Diario del Duo: Foldly conserva la data e il numero di chiusure in quel momento, e lo segna nel grafico della Cronologia. Un'idea della community: grazie!\n• Grazie per i 10.000 download! Una scheda di ringraziamento nella schermata principale, con due parole su ciò che arriva.\n• Foldly ora è su X: segui @foldly_app per le novità e per contattarmi più in fretta.",
        "pt-BR": "• Novo: o Diário do Duo. Um calombo na dobra, uma rachadura, uma película nova, um conserto? Anote em Ajustes › Diário do Duo: o Foldly guarda a data e o seu número de dobras naquele momento, e marca no gráfico do Histórico. Uma ideia da comunidade: obrigado!\n• Obrigado pelos 10.000 downloads! Um cartão de agradecimento na tela inicial, com algumas palavras sobre o que vem a seguir.\n• O Foldly agora está no X: siga @foldly_app para as novidades e para falar comigo mais rápido.",
        "nl-NL": "• Nieuw: het Duo-logboek. Een bobbel in de vouw, een barst, een nieuwe screenprotector, een reparatie? Noteer het in Instellingen › Duo-logboek: Foldly bewaart de datum en je aantal vouwen op dat moment, en markeert het in de grafiek van je Geschiedenis. Een idee uit de community: bedankt!\n• Bedankt voor 10.000 downloads! Een bedankkaart op het beginscherm, met een woord over wat er nog komt.\n• Foldly zit nu op X: volg @foldly_app voor nieuws en om mij sneller te bereiken.",
        "ja": "• 新機能：Duoの記録帳。折り目のふくらみ、ひび、新しい保護フィルム、修理などを「設定 › Duoの記録帳」に記録できます。Foldlyがその日付と折りたたみ回数を保存し、履歴のグラフにも印を付けます。コミュニティからのアイデアです。ありがとうございます！\n• 10,000ダウンロード、ありがとうございます！ ホーム画面にお礼のカードと、これからについてのひとことを追加しました。\n• FoldlyがXを始めました：@foldly_app をフォローすると最新情報が届き、開発者にもすぐ連絡できます。",
        "ko": "• 새 기능: Duo 기록장. 주름 부분의 볼록함, 균열, 새 보호 필름, 수리 등을 설정 › Duo 기록장에 기록하세요. Foldly가 날짜와 그때의 접은 횟수를 보관하고 기록 차트에도 표시합니다. 커뮤니티의 아이디어입니다. 감사합니다!\n• 10,000 다운로드, 감사합니다! 홈 화면에 감사 카드와 앞으로의 이야기를 담았습니다.\n• Foldly가 X에 생겼습니다: @foldly_app 을 팔로우하면 새 소식을 받고 개발자에게 더 빨리 연락할 수 있습니다.",
        "zh-Hans": "• 新功能：Duo 记事本。折痕处鼓包、裂纹、换了新贴膜、送修？在“设置 › Duo 记事本”里记下来：Foldly 会保存日期和当时的折叠次数，并在历史图表上标出。来自社区的点子，谢谢！\n• 感谢 10,000 次下载！ 主屏幕上新增一张感谢卡片，还有关于接下来计划的几句话。\n• Foldly 现已入驻 X：关注 @foldly_app 获取最新消息，也能更快联系到我。",
        "zh-Hant": "• 新功能：Duo 記事本。摺痕處鼓起、裂痕、換了新保護貼、送修？在「設定 › Duo 記事本」裡記下來：Foldly 會保存日期和當時的摺疊次數，並在歷史圖表上標出。來自社群的點子，謝謝！\n• 感謝 10,000 次下載！ 主畫面上新增一張感謝卡片，還有關於接下來計畫的幾句話。\n• Foldly 現已進駐 X：追蹤 @foldly_app 取得最新消息，也能更快聯絡到我。",
        "ru": "• Новое: Журнал Duo. Бугорок на сгибе, трещина, новая защитная плёнка, ремонт? Запишите это в Настройках › Журнал Duo: Foldly сохранит дату и число складываний на этот момент и отметит его на графике в Истории. Идея сообщества: спасибо!\n• Спасибо за 10 000 загрузок! Карточка с благодарностью на главном экране и пара слов о том, что будет дальше.\n• Foldly теперь в X: подпишитесь на @foldly_app, чтобы узнавать новости и быстрее связаться со мной.",
    },
    "1.0.37": {
        "en-US": "• Closed time: a phone left closed for more than a day no longer loses that time (yesterday showed 0 min and today only started again at the next fold).\n• The “Foldly may have stopped counting” notification now waits two days, so a phone resting closed for a day no longer triggers it.",
        "fr-FR": "• Temps fermé : un téléphone laissé fermé plus d'un jour ne perd plus ce temps (hier affichait 0 min et aujourd'hui ne repartait qu'au pli suivant).\n• La notification « Foldly ne compte peut-être plus » attend maintenant deux jours : un téléphone resté fermé une journée ne la déclenche plus.",
        "de-DE": "• Geschlossen-Zeit: Bleibt das iPhone länger als einen Tag geschlossen, geht diese Zeit nicht mehr verloren (gestern zeigte 0 Min. und heute lief erst nach der nächsten Faltung wieder).\n• Die Mitteilung, dass Foldly vielleicht nicht mehr zählt, wartet jetzt zwei Tage: Ein iPhone, das einen Tag geschlossen liegt, löst sie nicht mehr aus.",
        "es-ES": "• Tiempo cerrado: un teléfono que pasa más de un día cerrado ya no pierde ese tiempo (ayer marcaba 0 min y hoy solo volvía a contar tras el siguiente pliegue).\n• La notificación de que Foldly quizá dejó de contar ahora espera dos días: un teléfono cerrado durante un día ya no la activa.",
        "it": "• Tempo chiuso: un telefono lasciato chiuso per più di un giorno non perde più quel tempo (ieri segnava 0 min e oggi ripartiva solo alla chiusura successiva).\n• La notifica che avvisa che Foldly forse non conta più ora aspetta due giorni: un telefono rimasto chiuso per un giorno non la fa più partire.",
        "pt-BR": "• Tempo fechado: um telefone que fica fechado por mais de um dia não perde mais esse tempo (ontem mostrava 0 min e hoje só voltava a contar na dobra seguinte).\n• A notificação de que o Foldly talvez tenha parado de contar agora espera dois dias: um telefone fechado por um dia não a dispara mais.",
        "nl-NL": "• Gesloten tijd: een telefoon die langer dan een dag dicht blijft, verliest die tijd niet meer (gisteren stond op 0 min en vandaag begon pas weer bij de volgende keer dichtklappen).\n• De melding dat Foldly misschien niet meer telt wacht nu twee dagen: een telefoon die een dag dicht ligt, activeert hem niet meer.",
        "ja": "• 閉じている時間：1日以上閉じたままでも、その時間が失われなくなりました（昨日が0分と表示され、今日は次に閉じるまで計測が始まりませんでした）。\n• 「Foldlyがカウントを停止した可能性があります」の通知は2日待つようになりました。1日閉じたままにしても通知されません。",
        "ko": "• 닫힌 시간: 하루 넘게 닫아 둔 휴대폰도 그 시간을 잃지 않습니다(어제는 0분으로 표시되고 오늘은 다음 접기 후에야 다시 시작됐습니다).\n• Foldly가 세기를 멈췄을 수 있다는 알림은 이제 이틀을 기다립니다. 하루 동안 닫아 둔 휴대폰에는 더 이상 울리지 않습니다.",
        "zh-Hans": "• 合上时长：手机连续合上超过一天时，这段时间不再丢失（之前“昨天”显示 0 分钟，“今天”要到下一次折叠才重新开始计时）。\n• “Foldly 可能已停止计数”的通知现在会等两天再发出：手机合上放一天不会再触发它。",
        "zh-Hant": "• 合上時長：手機連續合上超過一天時，這段時間不再遺失（之前「昨天」顯示 0 分鐘，「今天」要到下一次摺疊才重新開始計時）。\n• 「Foldly 可能已停止計數」的通知現在會等兩天再發出：手機合上放一天不會再觸發它。",
        "ru": "• Время в закрытом виде: если телефон оставался закрытым больше суток, это время больше не теряется (вчера показывало 0 мин, а сегодня отсчёт начинался только после следующего складывания).\n• Уведомление о том, что Foldly, возможно, перестал считать, теперь ждёт два дня: телефон, пролежавший закрытым сутки, его больше не вызывает.",
    },
    "1.0.36": {
        "en-US": "• If your “iPhone is Closed” automation stops running, Foldly now tells you by notification the next day, so no folds go uncounted for days.\n• The “Why did you open it?” question is now off unless you turn it on in Settings.",
        "fr-FR": "• Si ton automatisation « iPhone fermé » ne tourne plus, Foldly te prévient par notification le lendemain : plus de plis oubliés pendant des jours.\n• La question « Pourquoi tu l'ouvres ? » est désormais désactivée, sauf si tu l'actives dans les Réglages.",
        "de-DE": "• Läuft deine Automation „Wenn iPhone geschlossen wird“ nicht mehr, sagt dir Foldly am nächsten Tag per Mitteilung Bescheid: keine tagelang ungezählten Faltungen mehr.\n• Die Frage „Warum hast du es geöffnet?“ ist jetzt aus, außer du schaltest sie in den Einstellungen ein.",
        "es-ES": "• Si tu automatización «Cuando el iPhone se cierra» deja de funcionar, Foldly te avisa con una notificación al día siguiente: no más pliegues sin contar durante días.\n• La pregunta «¿Por qué lo abriste?» ahora está desactivada, salvo que la actives en Ajustes.",
        "it": "• Se l'automazione “Quando l'iPhone viene chiuso” smette di funzionare, Foldly te lo dice con una notifica il giorno dopo: niente più chiusure non contate per giorni.\n• La domanda “Perché l'hai aperto?” ora è disattivata, a meno che tu non la attivi in Impostazioni.",
        "pt-BR": "• Se a sua automação “Quando o iPhone é fechado” parar de funcionar, o Foldly avisa por notificação no dia seguinte: nada de dobras sem contar por dias.\n• A pergunta “Por que você abriu?” agora vem desativada, a menos que você a ative em Ajustes.",
        "nl-NL": "• Als je automatisering “Als iPhone wordt gesloten” niet meer werkt, meldt Foldly dat de volgende dag met een melding: geen dagen meer zonder telling.\n• De vraag “Waarom open je hem?” staat nu uit, tenzij je hem aanzet in Instellingen.",
        "ja": "• オートメーション「iPhoneを閉じたとき」が動かなくなったら、翌日Foldlyが通知でお知らせします。何日もカウント漏れが続くことはもうありません。\n• 「なぜ開いたの？」の質問は、設定でオンにしない限り表示されなくなりました。",
        "ko": "• 'iPhone을 닫을 때' 자동화가 멈추면 다음 날 Foldly가 알림으로 알려 줍니다. 며칠씩 세지 못하는 일이 없어집니다.\n• '왜 열었나요?' 질문은 이제 설정에서 켜지 않으면 나타나지 않습니다.",
        "zh-Hans": "• 如果你的“iPhone 合上时”自动化停止运行，Foldly 会在第二天通过通知提醒你，不再有好几天漏计的折叠。\n• “为什么打开它？”的提问现在默认关闭，可在设置中开启。",
        "zh-Hant": "• 如果你的“iPhone 合上時”自動化停止執行，Foldly 會在隔天以通知提醒你，不再有好幾天漏計的摺疊。\n• “為什麼打開它？”的提問現在預設關閉，可在設定中開啟。",
        "ru": "• Если автоматизация «Когда iPhone закрыт» перестанет срабатывать, Foldly сообщит об этом уведомлением на следующий день: больше никаких дней без подсчёта.\n• Вопрос «Зачем вы его открыли?» теперь выключен, пока вы не включите его в Настройках.",
    },
    "1.0.35": {
        "en-US": "• New: the fold certificate. Selling your Duo? Share an image or a PDF with the folds of its hinge, since when, the average per day and your last hinge check-up, to add to your listing (Foldly+, in Settings › My iPhone Duo).",
        "fr-FR": "• Nouveau : le certificat de pliage. Tu vends ton Duo ? Partage une image ou un PDF avec les plis de sa charnière, depuis quand, la moyenne par jour et ton dernier bilan de la charnière, à joindre à ton annonce (Foldly+, dans Réglages › Mon iPhone Duo).",
        "de-DE": "• Neu: das Faltzertifikat. Du verkaufst dein Duo? Teile ein Bild oder PDF mit den Faltungen seines Scharniers, seit wann, dem Tagesdurchschnitt und deinem letzten Scharnier-Check für deine Anzeige (Foldly+, unter Einstellungen › Mein iPhone Duo).",
        "es-ES": "• Nuevo: el certificado de plegado. ¿Vendes tu Duo? Comparte una imagen o un PDF con los pliegues de su bisagra, desde cuándo, la media diaria y tu última revisión de la bisagra para tu anuncio (Foldly+, en Ajustes › Mi iPhone Duo).",
        "it": "• Novità: il certificato di piegatura. Vendi il tuo Duo? Condividi un'immagine o un PDF con le piegature della cerniera, da quando, la media al giorno e l'ultimo controllo della cerniera per il tuo annuncio (Foldly+, in Impostazioni › Il mio iPhone Duo).",
        "pt-BR": "• Novo: o certificado de dobras. Vai vender seu Duo? Compartilhe uma imagem ou um PDF com as dobras da dobradiça, desde quando, a média por dia e a última verificação da dobradiça para o seu anúncio (Foldly+, em Ajustes › Meu iPhone Duo).",
        "nl-NL": "• Nieuw: het vouwcertificaat. Verkoop je je Duo? Deel een afbeelding of pdf met de vouwen van het scharnier, sinds wanneer, het gemiddelde per dag en je laatste scharniercontrole voor je advertentie (Foldly+, in Instellingen › Mijn iPhone Duo).",
        "ja": "• 新機能：折りたたみ証明書。Duoを売るときに、ヒンジの折りたたみ回数、計測開始日、1日の平均、最後のヒンジチェックを画像やPDFで共有して出品に添えられます（Foldly+、設定 › 私のiPhone Duo）。",
        "ko": "• 새 기능: 접기 인증서. Duo를 판매하나요? 힌지의 접은 횟수, 집계 시작일, 하루 평균, 마지막 힌지 점검을 이미지나 PDF로 공유해 판매 글에 첨부하세요 (Foldly+, 설정 › 내 iPhone Duo).",
        "zh-Hans": "• 新功能：折叠证书。要卖掉你的 Duo？以图片或 PDF 分享铰链的折叠次数、起始日期、日均次数和上次铰链检查，附在商品信息里（Foldly+，在设置 › 我的 iPhone Duo）。",
        "zh-Hant": "• 新功能：摺疊證書。要賣掉你的 Duo？以圖片或 PDF 分享鉸鏈的摺疊次數、起始日期、日均次數和上次鉸鏈檢查，附在商品資訊裡（Foldly+，在設定 › 我的 iPhone Duo）。",
        "ru": "• Новое: сертификат складываний. Продаёте Duo? Поделитесь изображением или PDF со складываниями шарнира, датой начала, средним в день и последней проверкой шарнира для объявления (Foldly+, в Настройках › Мой iPhone Duo).",
    },
    "1.0.34": {
        "en-US": "• Foldly+ now comes in two options: for life, or a 1-year plan. Both unlock exactly the same features.\n• Already have Foldly+? Nothing changes: you keep everything, for good.\n• The widget preview on the Foldly+ screen is readable again in light appearance.\n• New: All-time total first now also works on the home screen (Settings › Appearance): your lifetime folds big, today's count underneath.\n• Automatic counting now tells you when a Shortcuts automation is set to \"Opened or Closed\" and sends both at once, and how to fix it.",
        "fr-FR": "• Foldly+ existe maintenant en deux offres : à vie, ou pour 1 an. Les deux débloquent exactement les mêmes fonctions.\n• Tu as déjà Foldly+ ? Rien ne change : tu gardes tout, pour de bon.\n• L'aperçu du widget sur l'écran Foldly+ est de nouveau lisible en apparence claire.\n• Nouveau : Total depuis toujours en premier vaut aussi pour l'accueil (Réglages › Apparence) : tes plis depuis le début en grand, ceux du jour en dessous.\n• Le comptage automatique te prévient quand une automatisation Raccourcis est réglée sur « Ouvert ou fermé » et envoie les deux à la fois, et te dit comment la corriger.",
        "de-DE": "• Foldly+ gibt es jetzt in zwei Varianten: für immer oder als 1-Jahres-Abo. Beide schalten genau dieselben Funktionen frei.\n• Du hast Foldly+ schon? Nichts ändert sich: Du behältst alles, für immer.\n• Die Widget-Vorschau im Foldly+-Bildschirm ist im hellen Erscheinungsbild wieder lesbar.\n• Neu: „Gesamtzahl zuerst“ gilt jetzt auch für den Startbildschirm (Einstellungen › Darstellung): alle Faltungen groß, die von heute darunter.\n• Das automatische Zählen sagt dir jetzt, wenn eine Kurzbefehle-Automation auf „Geöffnet oder geschlossen“ steht und beides gleichzeitig sendet, und wie du das behebst.",
        "es-ES": "• Foldly+ ahora tiene dos opciones: para siempre o un plan de 1 año. Las dos desbloquean exactamente las mismas funciones.\n• ¿Ya tienes Foldly+? No cambia nada: lo conservas todo, para siempre.\n• La vista previa del widget en la pantalla de Foldly+ vuelve a leerse bien con el aspecto claro.\n• Nuevo: Total de siempre primero ahora también en la pantalla principal (Ajustes › Apariencia): todos tus pliegues en grande y los de hoy debajo.\n• El recuento automático te avisa cuando una automatización de Atajos está en «Se abre o se cierra» y envía las dos cosas a la vez, y te dice cómo corregirla.",
        "it": "• Foldly+ ora ha due opzioni: per sempre, oppure un piano di 1 anno. Entrambe sbloccano esattamente le stesse funzioni.\n• Hai già Foldly+? Non cambia nulla: tieni tutto, per sempre.\n• L'anteprima del widget nella schermata Foldly+ è di nuovo leggibile con l'aspetto chiaro.\n• Novità: Totale di sempre in primo piano ora vale anche per la schermata principale (Impostazioni › Aspetto): tutte le tue chiusure in grande, quelle di oggi sotto.\n• Il conteggio automatico ti avvisa quando un'automazione di Comandi è impostata su «Aperto o chiuso» e invia entrambi insieme, e ti dice come correggerla.",
        "pt-BR": "• O Foldly+ agora tem duas opções: para sempre ou um plano de 1 ano. As duas liberam exatamente os mesmos recursos.\n• Já tem o Foldly+? Nada muda: você mantém tudo, para sempre.\n• A prévia do widget na tela do Foldly+ voltou a ficar legível na aparência clara.\n• Novo: Total de sempre primeiro agora vale também para a tela inicial (Ajustes › Aparência): todos os seus fechamentos em destaque e os de hoje embaixo.\n• A contagem automática avisa quando uma automação do Atalhos está em “Aberto ou fechado” e envia os dois ao mesmo tempo, e mostra como corrigir.",
        "nl-NL": "• Foldly+ is er nu in twee opties: voor altijd, of een jaarabonnement. Beide ontgrendelen precies dezelfde functies.\n• Heb je Foldly+ al? Er verandert niets: je houdt alles, voor altijd.\n• De widgetvoorvertoning op het Foldly+-scherm is weer leesbaar in de lichte weergave.\n• Nieuw: Totaal aller tijden eerst geldt nu ook voor het beginscherm (Instellingen › Weergave): al je keren dicht groot, die van vandaag eronder.\n• Automatisch tellen waarschuwt je nu als een automatisering in Opdrachten op ‘Geopend of gesloten’ staat en beide tegelijk stuurt, en zegt hoe je dat oplost.",
        "ja": "• Foldly+ に 2 つのプランができました：買い切り、または 1 年プラン。どちらも使える機能はまったく同じです。\n• すでに Foldly+ をお持ちの方は何も変わりません。これからもずっとすべて使えます。\n• Foldly+ 画面のウィジェットのプレビューが、ライト表示でも読みやすくなりました。\n• 新機能：「累計を先に表示」がホーム画面にも使えるようになりました（設定 › 外観）。累計を大きく、今日の回数をその下に表示します。\n• ショートカットのオートメーションが「開いた/閉じた」の両方に設定されていて同時に送られるとき、自動カウントがお知らせし、直し方を案内します。",
        "ko": "• Foldly+에 두 가지 옵션이 생겼어요: 평생 또는 1년 플랜. 둘 다 똑같은 기능을 열어 줘요.\n• 이미 Foldly+가 있나요? 달라지는 것은 없어요. 모든 기능을 계속 쓸 수 있어요.\n• Foldly+ 화면의 위젯 미리보기가 라이트 모드에서도 다시 잘 보여요.\n• 새 기능: 전체 합계 먼저 설정이 이제 홈 화면에도 적용돼요(설정 › 모양). 전체 횟수는 크게, 오늘 횟수는 아래에 보여요.\n• 단축어 자동화가 '열림 또는 닫힘'으로 설정되어 둘을 동시에 보내면 자동 세기가 알려 주고 고치는 방법을 안내해요.",
        "zh-Hans": "• Foldly+ 现在有两种方案：终身，或 1 年方案。两者解锁的功能完全相同。\n• 已经拥有 Foldly+？什么都不会变：你将永久保留全部功能。\n• Foldly+ 页面上的小组件预览在浅色外观下重新清晰可读。\n• 新功能：“先显示累计总数”现在也适用于主屏幕（设置 › 外观）：累计次数大字显示，今天的次数在下方。\n• 当快捷指令自动化设为“打开或合上”并同时发送两者时，自动计数会提醒你并告诉你如何修正。",
        "zh-Hant": "• Foldly+ 現在有兩種方案：終身，或 1 年方案。兩者解鎖的功能完全相同。\n• 已經擁有 Foldly+？什麼都不會變：你將永久保留全部功能。\n• Foldly+ 頁面上的小工具預覽在淺色外觀下重新清晰可讀。\n• 新功能：「先顯示累計總數」現在也適用於主畫面（設定 › 外觀）：累計次數大字顯示，今天的次數在下方。\n• 當捷徑自動化設為「打開或闔上」並同時送出兩者時，自動計數會提醒你並告訴你如何修正。",
        "ru": "• У Foldly+ теперь два варианта: навсегда или план на 1 год. Оба открывают одни и те же функции.\n• У вас уже есть Foldly+? Ничего не меняется: всё остаётся вашим навсегда.\n• Предпросмотр виджета на экране Foldly+ снова хорошо читается в светлом оформлении.\n• Новое: «Сначала общий итог» теперь работает и на главном экране (Настройки › Оформление): все закрытия крупно, сегодняшние ниже.\n• Автоматический подсчёт теперь сообщает, если автоматизация в Быстрых командах настроена на «Открыт или закрыт» и отправляет оба сигнала сразу, и подсказывает, как это исправить.",
    },
    "1.0.33": {
        "en-US": "• New: test your automatic counting. On the Automatic counting screen, tap Test now, close your phone and open it again: Foldly tells you which Shortcuts automation answered, and what to check if one didn't.\n• Simpler setup, in 3 steps: one automation is enough to count every fold. The second one (time open and closed) is optional.\n• If automatic counting stops answering, Foldly now tells you on the home screen instead of missing folds silently.",
        "fr-FR": "• Nouveau : teste ton comptage automatique. Sur l'écran Comptage automatique, touche Tester maintenant, ferme ton téléphone et rouvre-le : Foldly te dit quelle automatisation Raccourcis a répondu, et quoi vérifier si l'une manque.\n• Installation plus simple, en 3 étapes : une seule automatisation suffit pour compter chaque pli. La seconde (temps ouvert et fermé) est facultative.\n• Si le comptage automatique ne répond plus, Foldly te le dit sur l'accueil au lieu de rater des plis en silence.",
        "de-DE": "• Neu: Teste dein automatisches Zählen. Tippe im Bildschirm „Automatisches Zählen“ auf „Jetzt testen“, klapp dein Handy zu und wieder auf: Foldly zeigt dir, welche Kurzbefehle-Automation geantwortet hat und was du prüfen solltest, wenn eine fehlt.\n• Einfachere Einrichtung in 3 Schritten: Eine Automation genügt, um jede Faltung zu zählen. Die zweite (Zeit offen und zugeklappt) ist optional.\n• Wenn das automatische Zählen nicht mehr antwortet, sagt Foldly es dir jetzt auf dem Startbildschirm, statt Faltungen still zu verpassen.",
        "es-ES": "• Nuevo: prueba tu recuento automático. En la pantalla Recuento automático, toca Probar ahora, cierra tu teléfono y vuelve a abrirlo: Foldly te dice qué automatización de Atajos ha respondido y qué revisar si falta alguna.\n• Configuración más sencilla, en 3 pasos: basta una automatización para contar cada pliegue. La segunda (tiempo abierto y cerrado) es opcional.\n• Si el recuento automático deja de responder, Foldly te avisa en la pantalla de inicio en lugar de perder pliegues en silencio.",
        "it": "• Novità: prova il conteggio automatico. Nella schermata Conteggio automatico tocca Prova ora, chiudi il telefono e riaprilo: Foldly ti dice quale automazione di Comandi Rapidi ha risposto e cosa controllare se ne manca una.\n• Configurazione più semplice, in 3 passi: basta un'automazione per contare ogni chiusura. La seconda (tempo aperto e chiuso) è facoltativa.\n• Se il conteggio automatico smette di rispondere, Foldly te lo dice nella schermata principale invece di perdere chiusure in silenzio.",
        "pt-BR": "• Novo: teste a contagem automática. Na tela Contagem automática, toque em Testar agora, feche o celular e abra de novo: o Foldly mostra qual automação do Atalhos respondeu e o que conferir se faltar alguma.\n• Configuração mais simples, em 3 passos: uma automação basta para contar cada fechamento. A segunda (tempo aberto e fechado) é opcional.\n• Se a contagem automática parar de responder, o Foldly avisa na tela inicial em vez de perder fechamentos em silêncio.",
        "nl-NL": "• Nieuw: test je automatische telling. Tik in het scherm Automatisch tellen op Nu testen, klap je telefoon dicht en weer open: Foldly vertelt welke Opdrachten-automatisering heeft gereageerd en wat je moet controleren als er een ontbreekt.\n• Eenvoudiger instellen, in 3 stappen: één automatisering is genoeg om elke keer dichtklappen te tellen. De tweede (tijd open en dicht) is optioneel.\n• Als automatisch tellen niet meer reageert, meldt Foldly dat nu op het beginscherm in plaats van stilletjes te missen.",
        "ja": "• 新機能：自動カウントをテストできます。「自動カウント」画面で「今すぐテスト」をタップし、スマホを閉じてもう一度開くと、どのショートカットのオートメーションが応答したか、応答がない場合は何を確認すればよいかを Foldly がお知らせします。\n• 設定が 3 ステップでより簡単に：すべての折りたたみをカウントするにはオートメーション 1 つで十分です。2 つ目（開いていた時間と閉じていた時間）は任意です。\n• 自動カウントが応答しなくなった場合、折りたたみを黙って取りこぼす代わりに、ホーム画面でお知らせします。",
        "ko": "• 새 기능: 자동 카운트를 테스트하세요. ‘자동 카운트’ 화면에서 ‘지금 테스트’를 탭하고 휴대폰을 닫았다가 다시 열면, 어떤 단축어 자동화가 응답했는지와 빠진 것이 있을 때 확인할 점을 Foldly가 알려 줘요.\n• 3단계로 더 간단해진 설정: 자동화 하나만으로 모든 접기를 셀 수 있어요. 두 번째(열린 시간과 닫힌 시간)는 선택 사항이에요.\n• 자동 카운트가 응답하지 않으면, 접기를 조용히 놓치는 대신 홈 화면에서 알려 줘요.",
        "zh-Hans": "• 新功能：测试自动计数。在“自动计数”页面轻点“立即测试”，合上手机再重新打开：Foldly 会告诉你哪个“快捷指令”自动化有响应，以及缺少响应时该检查什么。\n• 设置更简单，只需 3 步：一个自动化就足以记录每次折叠。第二个（打开和合上时长）是可选的。\n• 如果自动计数不再响应，Foldly 会在主屏幕上提醒你，而不是悄悄漏记折叠。",
        "zh-Hant": "• 新功能：測試自動計數。在「自動計數」頁面點一下「立即測試」，合上手機再重新打開：Foldly 會告訴你哪個「捷徑」自動化有回應，以及缺少回應時該檢查什麼。\n• 設定更簡單，只需 3 步：一個自動化就足以記錄每次折疊。第二個（打開和合上時長）是選用的。\n• 如果自動計數不再回應，Foldly 會在主畫面上提醒你，而不是悄悄漏記折疊。",
        "ru": "• Новое: проверьте автоматический счёт. На экране «Автоматический счёт» нажмите «Проверить сейчас», закройте телефон и откройте его снова: Foldly покажет, какая автоматизация «Команд» ответила и что проверить, если одна не сработала.\n• Настройка стала проще, в 3 шага: чтобы считать каждое закрытие, достаточно одной автоматизации. Вторая (время в открытом и закрытом виде) необязательна.\n• Если автоматический счёт перестал отвечать, Foldly сообщит об этом на главном экране, а не будет молча пропускать закрытия.",
    },
    "1.0.32": {
        "en-US": "• Christmas is here: a string of lights and a little snow on the home screen until January 6 (you can turn them off in Settings › Appearance).\n• Meet Deskbread, the little foot that stops your Duo from rocking on its camera bump. Pre-orders are open.\n• RetroFold, our 90s pocket console for the Duo, is now in Settings › Also for your Duo.\n• New: the hinge check-up (Foldly+, 2 free check-ups). Once a month, 30 seconds to see if your hinge still closes, opens flat and holds its position like on day one.\n• Thank you for 5,000 downloads! The BGR and Gadget Review articles are in What's new.\n• Adjust the count or import your history now in Settings, whatever your theme.",
        "fr-FR": "• C'est Noël : une guirlande lumineuse et un peu de neige sur l'accueil jusqu'au 6 janvier (désactivables dans Réglages › Apparence).\n• Découvre Deskbread, le petit pied qui empêche ton Duo de basculer sur ses caméras. Les précommandes sont ouvertes.\n• RetroFold, notre console de poche des années 90 pour le Duo, est dans Réglages › Aussi pour ton Duo.\n• Nouveau : le bilan de la charnière (Foldly+, 2 bilans gratuits). Une fois par mois, 30 secondes pour voir si ta charnière se ferme, s'ouvre à plat et tient sa position comme au premier jour.\n• Merci pour les 5 000 téléchargements ! Les articles de BGR et Gadget Review sont dans Quoi de neuf.\n• Ajuster le compteur ou importer ton historique, maintenant dans les Réglages, quel que soit le thème.",
        "de-DE": "• Weihnachten ist da: eine Lichterkette und etwas Schnee auf dem Startbildschirm bis zum 6. Januar (in Einstellungen › Darstellung abschaltbar).\n• Neu: Deskbread, der kleine Fuß, der dein Duo nicht mehr auf seinen Kameras kippeln lässt. Vorbestellung offen.\n• RetroFold, unsere 90er-Taschenkonsole für das Duo, findest du unter Einstellungen › Auch für dein Duo.\n• Neu: der Scharnier-Check (Foldly+, 2 kostenlose Checks). Einmal im Monat 30 Sekunden, um zu sehen, ob dein Scharnier noch wie am ersten Tag schließt, flach öffnet und die Position hält.\n• Danke für 5.000 Downloads! Die Artikel von BGR und Gadget Review findest du unter Neuigkeiten.\n• Zähler anpassen oder Verlauf importieren jetzt in den Einstellungen, bei jedem Design.",
        "es-ES": "• Llega la Navidad: una guirnalda de luces y un poco de nieve en la pantalla de inicio hasta el 6 de enero (se pueden quitar en Ajustes › Apariencia).\n• Descubre Deskbread, el pequeño pie que evita que tu Duo se balancee sobre sus cámaras. Reservas abiertas.\n• RetroFold, nuestra consola de bolsillo de los 90 para el Duo, está en Ajustes › También para tu Duo.\n• Nuevo: la revisión de la bisagra (Foldly+, 2 revisiones gratis). Una vez al mes, 30 segundos para ver si tu bisagra se cierra, se abre del todo y mantiene la posición como el primer día.\n• ¡Gracias por las 5000 descargas! Los artículos de BGR y Gadget Review están en Novedades.\n• Ajustar el contador o importar tu historial, ahora en Ajustes, con cualquier tema.",
        "it": "• È Natale: una ghirlanda di luci e un po' di neve nella schermata principale fino al 6 gennaio (disattivabili in Impostazioni › Aspetto).\n• Scopri Deskbread, il piedino che impedisce al tuo Duo di dondolare sulle fotocamere. Preordini aperti.\n• RetroFold, la nostra console tascabile anni '90 per il Duo, è in Impostazioni › Anche per il tuo Duo.\n• Novità: il controllo della cerniera (Foldly+, 2 controlli gratuiti). Una volta al mese, 30 secondi per vedere se la cerniera si chiude, si apre del tutto e mantiene la posizione come il primo giorno.\n• Grazie per i 5.000 download! Gli articoli di BGR e Gadget Review sono in Novità.\n• Correggi il conteggio o importa la cronologia, ora nelle Impostazioni, con qualsiasi tema.",
        "pt-BR": "• Chegou o Natal: um pisca-pisca e um pouco de neve na tela inicial até 6 de janeiro (dá para desligar em Ajustes › Aparência).\n• Conheça o Deskbread, o pezinho que impede seu Duo de balançar sobre as câmeras. Pré-venda aberta.\n• O RetroFold, nosso console de bolso dos anos 90 para o Duo, está em Ajustes › Também para o seu Duo.\n• Novo: o check-up da dobradiça (Foldly+, 2 check-ups grátis). Uma vez por mês, 30 segundos para ver se a dobradiça ainda fecha, abre por completo e mantém a posição como no primeiro dia.\n• Obrigado pelos 5.000 downloads! Os artigos do BGR e do Gadget Review estão em Novidades.\n• Ajustar a contagem ou importar seu histórico, agora em Ajustes, em qualquer tema.",
        "nl-NL": "• Het is kerst: een lichtsnoer en wat sneeuw op het beginscherm tot 6 januari (uit te zetten in Instellingen › Weergave).\n• Maak kennis met Deskbread, het voetje dat je Duo niet meer op zijn camera's laat wiebelen. Voorbestellen kan.\n• RetroFold, onze zakconsole uit de jaren 90 voor de Duo, staat in Instellingen › Ook voor je Duo.\n• Nieuw: de scharniercheck (Foldly+, 2 gratis checks). Eén keer per maand 30 seconden om te zien of je scharnier nog sluit, plat opengaat en zijn stand houdt zoals op de eerste dag.\n• Bedankt voor 5.000 downloads! De artikelen van BGR en Gadget Review staan in Wat is er nieuw.\n• Teller aanpassen of je geschiedenis importeren, nu in Instellingen, bij elk thema.",
        "ja": "• クリスマスがやってきました：1月6日までホーム画面にイルミネーションと雪（設定 › 外観でオフにできます）。\n• Deskbreadが登場：Duoがカメラの出っ張りでぐらつかなくなる小さな脚。予約受付中です。\n• Duo用の90年代風ポケットゲーム機RetroFoldは、設定 › Duoのためにからどうぞ。\n• 新機能：ヒンジチェック（Foldly+、無料で2回）。月に一度、30秒で、ヒンジが初日と同じように閉じ、平らに開き、角度を保てるか確かめられます。\n• 5,000ダウンロード、ありがとうございます！BGRとGadget Reviewの記事は「新機能」でご覧いただけます。\n• カウントの調整や履歴の読み込みが、どのテーマでも設定からできるようになりました。",
        "ko": "• 크리스마스예요: 1월 6일까지 홈 화면에 전구 장식과 눈이 내려요(설정 › 모양에서 끌 수 있어요).\n• Deskbread를 만나 보세요: Duo가 카메라 돌출부 때문에 흔들리지 않게 해 주는 작은 받침이에요. 사전 예약 중.\n• Duo를 위한 90년대 포켓 게임기 RetroFold는 설정 › Duo를 위해서에서 볼 수 있어요.\n• 새 기능: 힌지 점검(Foldly+, 무료 2회). 한 달에 한 번, 30초로 힌지가 첫날처럼 닫히고, 완전히 펼쳐지고, 각도를 유지하는지 확인해요.\n• 5,000 다운로드 감사합니다! BGR과 Gadget Review 기사는 ‘새로운 기능’에서 볼 수 있어요.\n• 횟수 조정 또는 기록 가져오기를 이제 어떤 테마에서든 설정에서 할 수 있어요.",
        "zh-Hans": "• 圣诞节到了：1 月 6 日前，主屏幕上有彩灯和雪花（可在设置 › 外观中关闭）。\n• 认识 Deskbread：让 Duo 不再因摄像头凸起而摇晃的小脚垫。预购已开放。\n• 我们为 Duo 打造的 90 年代掌机 RetroFold，在设置 › 也适用于你的 Duo 中。\n• 新功能：铰链检查（Foldly+，可免费试用 2 次）。每月一次，30 秒看看铰链是否仍像第一天那样合上、完全展平并保持角度。\n• 感谢 5,000 次下载！BGR 和 Gadget Review 的文章见“新功能”。\n• 调整计数或导入历史记录，现在任何主题都可在设置中找到。",
        "zh-Hant": "• 聖誕節到了：1 月 6 日前，主畫面上有彩燈和雪花（可在設定 › 外觀中關閉）。\n• 認識 Deskbread：讓 Duo 不再因相機凸起而搖晃的小腳墊。預購已開放。\n• 我們為 Duo 打造的 90 年代掌機 RetroFold，在設定 › 也適用於你的 Duo 中。\n• 新功能：鉸鏈檢查（Foldly+，可免費試用 2 次）。每月一次，30 秒看看鉸鏈是否仍像第一天那樣闔上、完全攤平並保持角度。\n• 感謝 5,000 次下載！BGR 和 Gadget Review 的文章見「新功能」。\n• 調整計數或匯入歷史紀錄，現在任何主題都可在設定中找到。",
        "ru": "• Новый год близко: гирлянда и немного снега на главном экране до 6 января (можно выключить в Настройки › Оформление).\n• Знакомьтесь, Deskbread: маленькая ножка, с которой Duo не качается на блоке камер. Предзаказ открыт.\n• RetroFold, наша карманная консоль в стиле 90-х для Duo, — в Настройки › Также для вашего Duo.\n• Новое: проверка шарнира (Foldly+, 2 проверки бесплатно). Раз в месяц, 30 секунд, чтобы узнать, закрывается ли шарнир, раскрывается ли полностью и держит ли положение, как в первый день.\n• Спасибо за 5000 загрузок! Статьи BGR и Gadget Review — в разделе «Что нового».\n• Изменить счётчик или импортировать историю теперь можно в Настройках, с любой темой.",
    },
    "1.0.31": {
        "en-US": "• New: the hinge check-up. Once a month, 30 seconds to see if your hinge still closes, opens flat and holds its position like on day one. Foldly compares each check-up with your first one. Included with Foldly+, with 2 free check-ups to try it.\n• Settings › Hinge check-up.\n• Thank you for 5,000 downloads! The press articles are in What's new.",
        "fr-FR": "• Nouveau : le bilan de la charnière. Une fois par mois, 30 secondes pour voir si ta charnière se ferme, s'ouvre à plat et tient sa position comme au premier jour. Foldly compare chaque bilan avec le premier. Inclus dans Foldly+, avec 2 bilans gratuits pour l'essayer.\n• Réglages › Bilan de la charnière.\n• Merci pour les 5 000 téléchargements ! Les articles de presse sont dans Quoi de neuf.",
        "de-DE": "• Neu: der Scharnier-Check. Einmal im Monat 30 Sekunden, um zu sehen, ob dein Scharnier noch wie am ersten Tag schließt, flach öffnet und die Position hält. Foldly vergleicht jeden Check mit deinem ersten. In Foldly+ enthalten, mit 2 kostenlosen Checks zum Ausprobieren.\n• Einstellungen › Scharnier-Check.\n• Danke für 5.000 Downloads! Die Presseartikel findest du unter Neuigkeiten.",
        "es-ES": "• Nuevo: la revisión de la bisagra. Una vez al mes, 30 segundos para ver si tu bisagra se cierra, se abre del todo y mantiene la posición como el primer día. Foldly compara cada revisión con la primera. Incluida en Foldly+, con 2 revisiones gratis para probarla.\n• Ajustes › Revisión de la bisagra.\n• ¡Gracias por las 5000 descargas! Los artículos de prensa están en Novedades.",
        "it": "• Novità: il controllo della cerniera. Una volta al mese, 30 secondi per vedere se la cerniera si chiude, si apre del tutto e mantiene la posizione come il primo giorno. Foldly confronta ogni controllo con il primo. Incluso in Foldly+, con 2 controlli gratuiti per provarlo.\n• Impostazioni › Controllo della cerniera.\n• Grazie per i 5.000 download! Gli articoli di stampa sono in Novità.",
        "pt-BR": "• Novo: o check-up da dobradiça. Uma vez por mês, 30 segundos para ver se a dobradiça ainda fecha, abre por completo e mantém a posição como no primeiro dia. O Foldly compara cada check-up com o primeiro. Incluído no Foldly+, com 2 check-ups grátis para experimentar.\n• Ajustes › Check-up da dobradiça.\n• Obrigado pelos 5.000 downloads! Os artigos da imprensa estão em Novidades.",
        "nl-NL": "• Nieuw: de scharniercheck. Eén keer per maand 30 seconden om te zien of je scharnier nog sluit, plat opengaat en zijn stand houdt zoals op de eerste dag. Foldly vergelijkt elke check met je eerste. Inbegrepen bij Foldly+, met 2 gratis checks om het te proberen.\n• Instellingen › Scharniercheck.\n• Bedankt voor 5.000 downloads! De persartikelen staan in Wat is er nieuw.",
        "ja": "• 新機能：ヒンジチェック。月に一度、30秒で、ヒンジが初日と同じように閉じ、平らに開き、角度を保てるか確かめられます。毎回のチェックを最初のチェックと比べます。Foldly+に含まれ、無料で2回お試しいただけます。\n• 設定 › ヒンジチェック。\n• 5,000ダウンロード、ありがとうございます！メディア記事は「新機能」でご覧いただけます。",
        "ko": "• 새 기능: 힌지 점검. 한 달에 한 번, 30초로 힌지가 첫날처럼 닫히고, 완전히 펼쳐지고, 각도를 유지하는지 확인해요. 매번 첫 점검과 비교해요. Foldly+에 포함되며, 무료로 2번 써 볼 수 있어요.\n• 설정 › 힌지 점검.\n• 5,000 다운로드 감사합니다! 언론 기사는 ‘새로운 기능’에서 볼 수 있어요.",
        "zh-Hans": "• 新功能：铰链检查。每月一次，30 秒看看铰链是否仍像第一天那样合上、完全展平并保持角度。Foldly 会把每次检查与第一次比较。包含在 Foldly+ 中，可免费试用 2 次。\n• 设置 › 铰链检查。\n• 感谢 5,000 次下载！媒体文章见“新功能”。",
        "zh-Hant": "• 新功能：鉸鏈檢查。每月一次，30 秒看看鉸鏈是否仍像第一天那樣闔上、完全攤平並保持角度。Foldly 會把每次檢查與第一次比較。包含在 Foldly+ 中，可免費試用 2 次。\n• 設定 › 鉸鏈檢查。\n• 感謝 5,000 次下載！媒體文章見「新功能」。",
        "ru": "• Новое: проверка шарнира. Раз в месяц, 30 секунд, чтобы узнать, закрывается ли шарнир, раскрывается ли полностью и держит ли положение, как в первый день. Foldly сравнивает каждую проверку с первой. Входит в Foldly+, 2 проверки можно сделать бесплатно.\n• Настройки › Проверка шарнира.\n• Спасибо за 5000 загрузок! Статьи в прессе — в разделе «Что нового».",
    },
    "1.0.30": {
        "en-US": "• New option: show your all-time total first in the medium widget (Settings › Appearance).\n• More accurate counting: handling your Duo half open no longer counts a burst of folds. It has to really open again (past 45°) to count.",
        "fr-FR": "• Nouvelle option : ton total depuis toujours en premier dans le widget moyen (Réglages › Apparence).\n• Comptage plus juste : manipuler ton Duo à moitié ouvert ne compte plus une rafale de plis. Il faut vraiment le rouvrir (au-delà de 45°) pour compter.",
        "de-DE": "• Neue Option: deine Gesamtzahl zuerst im mittleren Widget (Einstellungen › Darstellung).\n• Genauere Zählung: Ein halb geöffnetes Duo zählt keine Serie von Faltungen mehr. Es muss wirklich wieder geöffnet werden (über 45°), um zu zählen.",
        "es-ES": "• Nueva opción: tu total de siempre primero en el widget mediano (Ajustes › Apariencia).\n• Conteo más preciso: manipular tu Duo medio abierto ya no cuenta una ráfaga de pliegues. Tiene que abrirse de verdad (más de 45°) para contar.",
        "it": "• Nuova opzione: il tuo totale di sempre per primo nel widget medio (Impostazioni › Aspetto).\n• Conteggio più preciso: maneggiare il Duo mezzo aperto non conta più una raffica di chiusure. Deve riaprirsi davvero (oltre 45°) per contare.",
        "pt-BR": "• Nova opção: seu total de sempre primeiro no widget médio (Ajustes › Aparência).\n• Contagem mais precisa: mexer no Duo meio aberto não conta mais uma rajada de dobras. Ele precisa abrir de verdade (mais de 45°) para contar.",
        "nl-NL": "• Nieuwe optie: je totaal aller tijden eerst in de middelgrote widget (Instellingen › Weergave).\n• Nauwkeuriger tellen: een half open Duo hanteren telt geen reeks vouwen meer. Hij moet echt weer open (voorbij 45°) om te tellen.",
        "ja": "• 新しいオプション：中サイズのウィジェットで累計を先に表示（設定 › 外観）。\n• より正確なカウント：Duo を半開きで扱っても、連続して折りたたみが数えられなくなりました。数えるには本当に開く（45°以上）必要があります。",
        "ko": "• 새 옵션: 중간 위젯에서 누적 합계를 먼저 표시 (설정 › 모양).\n• 더 정확한 집계: Duo를 반쯤 연 채로 다뤄도 접기가 연달아 집계되지 않아요. 집계되려면 정말로 다시 열어야 해요 (45° 이상).",
        "zh-Hans": "• 新选项：在中号小组件中优先显示累计总数（设置 › 外观）。\n• 计数更准确：半开状态下摆弄 Duo 不再连续计入折叠。必须真正打开（超过 45°）才会计数。",
        "zh-Hant": "• 新選項：在中型小工具中優先顯示累計總數（設定 › 外觀）。\n• 計數更準確：半開狀態下擺弄 Duo 不再連續計入折疊。必須真正打開（超過 45°）才會計數。",
        "ru": "• Новая опция: общий итог за всё время первым в среднем виджете (Настройки › Оформление).\n• Точнее подсчёт: если держать Duo полуоткрытым, серия складываний больше не засчитывается. Чтобы засчитать, его нужно по-настоящему открыть (больше 45°).",
    },
    "1.0.29": {
        "en-US": "• Black Friday extended: Foldly+ is half price until December 31 with the code FOLDLY50. Paid once, yours for good.",
        "fr-FR": "• Black Friday prolongé : Foldly+ est à moitié prix jusqu'au 31 décembre avec le code FOLDLY50. Payé une fois, à toi pour de bon.",
        "de-DE": "• Black Friday verlängert: Foldly+ kostet bis zum 31. Dezember mit dem Code FOLDLY50 die Hälfte. Einmal bezahlt, für immer deins.",
        "es-ES": "• Black Friday ampliado: Foldly+ está a mitad de precio hasta el 31 de diciembre con el código FOLDLY50. Pagas una vez y es tuyo para siempre.",
        "it": "• Black Friday prolungato: Foldly+ è a metà prezzo fino al 31 dicembre con il codice FOLDLY50. Paghi una volta, è tuo per sempre.",
        "pt-BR": "• Black Friday prorrogada: o Foldly+ está pela metade do preço até 31 de dezembro com o código FOLDLY50. Pague uma vez, é seu para sempre.",
        "nl-NL": "• Black Friday verlengd: Foldly+ is tot 31 december half geld met de code FOLDLY50. Eén keer betalen, voor altijd van jou.",
        "ja": "• ブラックフライデー延長：コード FOLDLY50 で、12月31日まで Foldly+ が半額。一度の支払いでずっと使えます。",
        "ko": "• 블랙 프라이데이 연장: 코드 FOLDLY50으로 12월 31일까지 Foldly+ 반값. 한 번 결제하면 계속 내 것이에요.",
        "zh-Hans": "• 黑色星期五延长：使用代码 FOLDLY50，Foldly+ 半价优惠至 12 月 31 日。一次付费，永久拥有。",
        "zh-Hant": "• 黑色星期五延長：使用代碼 FOLDLY50，Foldly+ 半價優惠至 12 月 31 日。一次付費，永久擁有。",
        "ru": "• Чёрная пятница продлена: Foldly+ за полцены до 31 декабря с кодом FOLDLY50. Платите один раз — навсегда ваше.",
    },
    "1.0.28": {
        "en-US": "• Now in Traditional Chinese.\n• Fixed: if the “Foldly utilisé” shortcut didn't run after Sleep, rest mode stayed on and time open showed 0. Rest mode now ends by itself after 12 hours, and Foldly shows when it's on, with a button to end it.",
        "fr-FR": "• Foldly parle maintenant chinois traditionnel.\n• Corrigé : si le raccourci « Foldly utilisé » ne passait pas après le mode Sommeil, le mode Repos restait allumé et le temps ouvert affichait 0. Il s'arrête maintenant tout seul au bout de 12 heures, et Foldly montre quand il est allumé, avec un bouton pour l'arrêter.",
        "de-DE": "• Jetzt auch auf traditionellem Chinesisch.\n• Behoben: Lief der Kurzbefehl „Foldly utilisé“ nach dem Schlafmodus nicht, blieb der Ruhemodus an und die offene Zeit zeigte 0. Er endet jetzt nach 12 Stunden von selbst, und Foldly zeigt an, wenn er an ist, mit einer Taste zum Beenden.",
        "es-ES": "• Ahora en chino tradicional.\n• Corregido: si el atajo «Foldly utilisé» no se ejecutaba tras el modo Sueño, el modo Reposo seguía activo y el tiempo abierto mostraba 0. Ahora termina solo a las 12 horas, y Foldly muestra cuándo está activo, con un botón para terminarlo.",
        "it": "• Ora anche in cinese tradizionale.\n• Corretto: se il comando rapido «Foldly utilisé» non partiva dopo la modalità Sonno, la modalità Riposo restava attiva e il tempo aperto segnava 0. Ora termina da sola dopo 12 ore, e Foldly mostra quando è attiva, con un pulsante per terminarla.",
        "pt-BR": "• Agora em chinês tradicional.\n• Corrigido: se o atalho “Foldly utilisé” não rodava depois do modo Sono, o modo Repouso ficava ativo e o tempo aberto mostrava 0. Agora ele termina sozinho após 12 horas, e o Foldly mostra quando está ativo, com um botão para encerrar.",
        "nl-NL": "• Nu ook in traditioneel Chinees.\n• Opgelost: als de opdracht ‘Foldly utilisé’ na de slaapstand niet liep, bleef de rustmodus aan en toonde de open tijd 0. Hij stopt nu vanzelf na 12 uur, en Foldly laat zien wanneer hij aan staat, met een knop om hem te stoppen.",
        "ja": "• 繁体字中国語に対応しました。\n• 修正：睡眠モードの後に「Foldly utilisé」ショートカットが実行されないと、休息モードがオンのままになり、開いていた時間が 0 と表示されていました。休息モードは 12 時間で自動的に終了し、オンのときは表示され、ボタンで終了できます。",
        "ko": "• 이제 번체 중국어를 지원해요.\n• 수정: 수면 모드 후 ‘Foldly utilisé’ 단축어가 실행되지 않으면 휴식 모드가 계속 켜져 열린 시간이 0으로 표시되던 문제를 고쳤어요. 휴식 모드는 12시간 후 자동으로 끝나고, 켜져 있을 때 표시되며 버튼으로 끌 수 있어요.",
        "zh-Hans": "• 现已支持繁体中文。\n• 修复：如果睡眠模式结束后“Foldly utilisé”快捷指令没有运行，休息模式会一直开启，打开时长显示为 0。现在休息模式会在 12 小时后自动结束，开启时会有提示，并可一键结束。",
        "zh-Hant": "• 現已支援繁體中文。\n• 修正：如果睡眠模式結束後「Foldly utilisé」捷徑沒有執行，休息模式會一直開啟，打開時長顯示為 0。現在休息模式會在 12 小時後自動結束，開啟時會有提示，並可一鍵結束。",
        "ru": "• Теперь на традиционном китайском.\n• Исправлено: если после режима «Сон» не срабатывала команда «Foldly utilisé», режим отдыха оставался включённым и время открытия показывало 0. Теперь он сам выключается через 12 часов, а Foldly показывает, когда он включён, с кнопкой, чтобы его завершить.",
    },
    "1.0.27": {
        "en-US": "• Importing your history: Foldly now reads many more files from Scriptable, shortcuts and other apps.\n• After an import, Foldly offers to take over the all-time total your previous counter kept.\n• A clearer message when you pick the script instead of its data file.",
        "fr-FR": "• Import de ton historique : Foldly lit maintenant beaucoup plus de fichiers venus de Scriptable, de Raccourcis et d'autres apps.\n• Après un import, Foldly propose de reprendre le total depuis toujours que tenait ton ancien compteur.\n• Un message plus clair quand tu choisis le script au lieu de son fichier de données.",
        "de-DE": "• Verlauf importieren: Foldly liest jetzt viel mehr Dateien aus Scriptable, Kurzbefehlen und anderen Apps.\n• Nach einem Import bietet Foldly an, die Gesamtzahl deines bisherigen Zählers zu übernehmen.\n• Eine klarere Meldung, wenn du das Skript statt seiner Datendatei auswählst.",
        "es-ES": "• Importar tu historial: Foldly ahora lee muchos más archivos de Scriptable, Atajos y otras apps.\n• Tras importar, Foldly te propone recuperar el total histórico de tu contador anterior.\n• Un mensaje más claro si eliges el script en lugar de su archivo de datos.",
        "it": "• Importazione della cronologia: Foldly ora legge molti più file da Scriptable, Comandi e altre app.\n• Dopo un'importazione, Foldly propone di riprendere il totale complessivo del tuo contatore precedente.\n• Un messaggio più chiaro se scegli lo script invece del suo file di dati.",
        "pt-BR": "• Importação do histórico: o Foldly agora lê muito mais arquivos do Scriptable, de Atalhos e de outros apps.\n• Depois de importar, o Foldly oferece recuperar o total geral do seu contador anterior.\n• Uma mensagem mais clara quando você escolhe o script em vez do arquivo de dados.",
        "nl-NL": "• Je geschiedenis importeren: Foldly leest nu veel meer bestanden uit Scriptable, Opdrachten en andere apps.\n• Na een import stelt Foldly voor om het totaal van je vorige teller over te nemen.\n• Een duidelijkere melding als je het script kiest in plaats van het gegevensbestand.",
        "ja": "• 履歴の読み込み：Scriptable、ショートカット、ほかのアプリのファイルを、より多くの形式で読み込めるようになりました。\n• 読み込み後、以前のカウンターが記録していた累計を引き継ぐかどうかを選べます。\n• データファイルではなくスクリプト本体を選んだときのメッセージをわかりやすくしました。",
        "ko": "• 기록 가져오기: 이제 Scriptable, 단축어, 다른 앱의 파일을 훨씬 더 다양한 형식으로 읽어요.\n• 가져온 뒤에는 이전 카운터의 전체 횟수를 이어받을 수 있어요.\n• 데이터 파일 대신 스크립트를 선택했을 때 더 알기 쉬운 안내가 나와요.",
        "zh-Hans": "• 导入历史记录：Foldly 现在能读取更多来自 Scriptable、快捷指令和其他 App 的文件。\n• 导入后，Foldly 会提示沿用你之前计数器的累计次数。\n• 选到脚本而不是数据文件时，提示更清楚。",
        "ru": "• Импорт истории: Foldly теперь читает гораздо больше файлов из Scriptable, «Команд» и других приложений.\n• После импорта Foldly предлагает взять общий итог прежнего счётчика.\n• Более понятное сообщение, если выбран сам скрипт, а не его файл данных.",
    },
    "1.0.26": {
        "en-US": "• Fixed: folds could be counted during the night while your iPhone was locked and charging.\n• Report a bug now includes your latest folds, so we can track down any wrong count.",
        "fr-FR": "• Corrigé : des plis pouvaient être comptés la nuit, iPhone verrouillé et en charge.\n• Signaler un bug joint maintenant tes derniers plis, pour retrouver vite un comptage faux.",
        "de-DE": "• Behoben: Nachts konnten Faltungen gezählt werden, während dein iPhone gesperrt war und geladen wurde.\n• Fehler melden enthält jetzt deine letzten Faltungen, damit wir falsche Zählungen schnell finden.",
        "es-ES": "• Corregido: se podían contar pliegues por la noche con el iPhone bloqueado y cargando.\n• Informar de un error ahora incluye tus últimos pliegues, para encontrar rápido un recuento incorrecto.",
        "it": "• Corretto: di notte potevano essere contate piegature con l'iPhone bloccato e in carica.\n• Segnala un bug ora include le tue ultime piegature, per trovare subito un conteggio sbagliato.",
        "pt-BR": "• Corrigido: dobras podiam ser contadas à noite com o iPhone bloqueado e carregando.\n• Relatar um bug agora inclui suas últimas dobras, para encontrar rápido uma contagem errada.",
        "nl-NL": "• Opgelost: 's nachts konden vouwen worden geteld terwijl je iPhone vergrendeld was en oplaadde.\n• Meld een bug bevat nu je laatste vouwen, zodat we een verkeerde telling snel vinden.",
        "ja": "• 修正：iPhoneがロック中で充電中の夜間に、折りたたみが数えられることがある問題を修正しました。\n• 「バグを報告」に最近の折りたたみの記録が含まれるようになり、誤ったカウントを素早く特定できます。",
        "ko": "• 수정: 밤에 iPhone이 잠긴 채 충전 중일 때 접기가 세어지던 문제를 고쳤어요.\n• 이제 버그 신고에 최근 접기 기록이 함께 담겨, 잘못된 횟수를 빠르게 찾을 수 있어요.",
        "zh-Hans": "• 修复：夜间 iPhone 锁定并充电时可能被计入折叠次数的问题。\n• 「报告错误」现在会附上最近的折叠记录，便于快速找出计数错误。",
        "ru": "• Исправлено: ночью, когда iPhone заблокирован и заряжается, могли засчитываться сгибы.\n• «Сообщить об ошибке» теперь прикладывает последние сгибы, чтобы быстро найти неверный подсчёт.",
    },
    "1.0.4": {
        "en-US": "• Foldly+ is now available: every widget, limit alerts, your full history, widget colors and CSV export, in one purchase.\n• Fixes and improvements.",
        "fr-FR": "• Foldly+ est maintenant disponible : tous les widgets, les alertes de limite, tout l'historique, les couleurs des widgets et l'export CSV, en un seul achat.\n• Corrections et améliorations.",
        "de-DE": "• Foldly+ ist jetzt verfügbar: alle Widgets, Limit-Hinweise, dein ganzer Verlauf, Widget-Farben und CSV-Export, mit einem einzigen Kauf.\n• Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• Foldly+ ya está disponible: todos los widgets, avisos de límite, todo tu historial, colores de widgets y exportación CSV, en una sola compra.\n• Correcciones y mejoras.",
        "ja": "• Foldly+が利用可能になりました：すべてのウィジェット、上限の通知、全履歴、ウィジェットの色、CSV書き出しを一度の購入で。\n• 不具合の修正と改善。",
        "ko": "• 이제 Foldly+를 이용할 수 있습니다: 모든 위젯, 한도 알림, 전체 기록, 위젯 색상, CSV 내보내기를 한 번의 구입으로.\n• 버그 수정 및 개선.",
        "zh-Hans": "• Foldly+ 现已推出：所有小组件、限额提醒、完整历史、小组件颜色和 CSV 导出，一次购买即可。\n• 问题修复和改进。",
    },
    "1.0.5": {
        "en-US": "• New with Foldly+: Why you open it. When you unfold your Duo, answer in one tap (a notification, boredom, work or someone) and see the real reasons behind your opens in your history.\n• Fixed: a single fold could sometimes be counted twice when you closed your phone with Foldly on screen. Thanks to everyone who reported it!",
        "fr-FR": "• Nouveau avec Foldly+ : Pourquoi tu l'ouvres. Quand tu déplies ton Duo, réponds en un toucher (une notif, l'ennui, le boulot ou quelqu'un) et découvre dans l'historique la vraie raison de tes ouvertures.\n• Corrigé : un même pli pouvait parfois être compté deux fois quand tu fermais ton téléphone avec Foldly à l'écran. Merci à ceux qui l'ont signalé !",
        "de-DE": "• Neu mit Foldly+: Warum du es öffnest. Beim Aufklappen deines Duo antwortest du mit einem Tippen (Mitteilung, Langeweile, Arbeit oder jemand) und siehst im Verlauf die wahren Gründe für deine Öffnungen.\n• Behoben: Ein einzelnes Falten wurde manchmal doppelt gezählt, wenn du dein Telefon mit Foldly auf dem Bildschirm geschlossen hast. Danke für eure Hinweise!",
        "es-ES": "• Nuevo con Foldly+: Por qué lo abres. Al desplegar tu Duo, responde con un toque (una notificación, aburrimiento, trabajo o alguien) y descubre en el historial las verdaderas razones de tus aperturas.\n• Corregido: un mismo pliegue a veces se contaba dos veces al cerrar el teléfono con Foldly en pantalla. ¡Gracias a quienes lo avisasteis!",
        "ja": "• Foldly+の新機能「開く理由」：Duoを開いたら1タップで答える（通知、退屈、仕事、誰か）と、開く本当の理由が履歴でわかります。\n• 修正：Foldlyを表示したまま閉じたとき、1回の折りたたみが2回数えられることがある問題を修正しました。ご報告ありがとうございました！",
        "ko": "• Foldly+ 새 기능 '여는 이유': Duo를 펼칠 때 한 번 탭으로 답하면(알림, 심심해서, 일, 누군가) 기록에서 여는 진짜 이유를 볼 수 있어요.\n• 수정: Foldly를 화면에 띄운 채 휴대폰을 닫으면 한 번 접은 것이 가끔 두 번 세어지던 문제를 고쳤어요. 알려 주셔서 감사합니다!",
        "zh-Hans": "• Foldly+ 新功能“打开的原因”：展开 Duo 时轻点一下回答（通知、无聊、工作或某个人），在历史中看清你打开手机的真正原因。\n• 已修复：在 Foldly 显示时合上手机，一次折叠有时会被计为两次。感谢所有反馈的朋友！",
    },
    "1.0.6": {
        "en-US": "• Fixed: on the outer screen with the Modern look, the fold count could be cut to “…” (especially with a larger display setting). The hinge gauge now moves under the number when space is tight. Thanks Matthew for reporting it!",
        "fr-FR": "• Corrigé : sur l'écran extérieur avec le look Moderne, le nombre de plis pouvait être coupé en « … » (surtout avec un affichage agrandi). La jauge de la charnière passe maintenant sous le nombre quand la place manque. Merci à Matthew pour le signalement !",
        "de-DE": "• Behoben: Auf dem Außendisplay im Look Modern konnte die Anzahl der Faltungen zu „…“ abgeschnitten werden (vor allem mit vergrößerter Anzeige). Die Scharnieranzeige rückt jetzt unter die Zahl, wenn der Platz knapp ist. Danke für den Hinweis!",
        "es-ES": "• Corregido: en la pantalla exterior con el aspecto Moderno, el número de pliegues podía cortarse en «…» (sobre todo con la pantalla ampliada). Ahora el indicador de la bisagra se coloca debajo del número cuando falta espacio. ¡Gracias por avisar!",
        "ja": "• 修正：外側の画面でモダンの見た目のとき、折りたたみ回数が「…」と切れて表示されることがある問題（特に画面表示を拡大している場合）。スペースが足りないときは、ヒンジのゲージが数字の下に移動します。ご報告ありがとうございました！",
        "ko": "• 수정: 바깥 화면에서 모던 모양을 쓸 때 접은 횟수가 “…”로 잘려 보일 수 있던 문제(특히 화면 확대 설정 시). 이제 공간이 부족하면 힌지 게이지가 숫자 아래로 이동해요. 알려 주셔서 감사합니다!",
        "zh-Hans": "• 已修复：在外屏使用“现代”外观时，折叠次数可能被截断为“…”（尤其是放大显示时）。现在空间不足时，铰链仪表会移到数字下方。感谢反馈！",
    },
    "1.0.7": {
        "en-US": "• Bring your past stats: in Adjust the count, import a file from Scriptable, a shortcut or another app (CSV, text or JSON), or add past days by hand. Your history keeps each day.\n• Foldly+ is at its launch price until November 13: pay once, keep it for life.\n• After 3 days, Foldly sums up your first folds and your peak hour.\n• You can now buy Foldly+ straight from the App Store page.\n• Small fixes and improvements.",
        "fr-FR": "• Reprends tes anciennes stats : dans Corriger le compteur, importe un fichier de Scriptable, d'un raccourci ou d'une autre app (CSV, texte ou JSON), ou ajoute des jours à la main. L'historique garde chaque jour.\n• Foldly+ est à son prix de lancement jusqu'au 13 novembre : un seul achat, à vie.\n• Après 3 jours, Foldly résume tes premiers plis et ton heure de pointe.\n• Tu peux maintenant acheter Foldly+ directement depuis la fiche App Store.\n• Petites corrections et améliorations.",
        "de-DE": "• Übernimm deine alten Daten: Füge unter „Zähler anpassen“ die Tage vor Foldly hinzu (Faltungen und Aufklappen) sowie deine Gesamtzahl an Aufklappvorgängen.\n• Foldly+ gibt es bis 13. November zum Einführungspreis: einmal kaufen, für immer behalten.\n• Nach 3 Tagen fasst Foldly deine ersten Faltungen und deine Spitzenzeit zusammen.\n• Du kannst Foldly+ jetzt direkt auf der App Store-Seite kaufen.\n• Kleine Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• Trae tus estadísticas anteriores: en Ajustar el contador, añade los días que registraste antes de Foldly (pliegues y aperturas) y tu total de aperturas.\n• Foldly+ tiene precio de lanzamiento hasta el 13 de noviembre: un solo pago, para siempre.\n• Tras 3 días, Foldly resume tus primeros pliegues y tu hora pico.\n• Ahora puedes comprar Foldly+ directamente desde la página del App Store.\n• Pequeñas correcciones y mejoras.",
        "ja": "• 以前の記録を取り込めます：「回数を修正」で、Foldly以前に記録した日（折りたたみ・開いた回数）と、開いた回数の合計を追加できます。\n• Foldly+は11月13日までリリース記念価格：一度の購入でずっと使えます。\n• 3日後、最初の折りたたみ回数とピークの時間をまとめてお見せします。\n• App StoreのページからFoldly+を直接購入できるようになりました。\n• 細かな修正と改善。",
        "ko": "• 예전 기록 가져오기: '횟수 조정'에서 Foldly 이전에 기록한 날(접힘·펼침)과 전체 펼친 횟수를 추가할 수 있어요.\n• Foldly+를 11월 13일까지 출시 기념 가격으로: 한 번 구입으로 평생 사용.\n• 3일이 지나면 처음 접은 횟수와 가장 많이 접는 시간을 정리해 드려요.\n• 이제 App Store 페이지에서 바로 Foldly+를 구입할 수 있어요.\n• 작은 수정 및 개선.",
        "zh-Hans": "• 导入以前的数据：在“调整计数”中添加使用 Foldly 之前记录的日子（折叠和展开），以及展开总次数。\n• Foldly+ 首发价至 11 月 13 日：一次购买，永久使用。\n• 使用 3 天后，Foldly 会总结你最初的折叠次数和高峰时段。\n• 现在可以直接在 App Store 页面购买 Foldly+。\n• 小问题修复和改进。",
    },
    "1.0.8": {
        "en-US": "• New in Foldly+: Your sessions. See how long your Duo stays open each time: your average session, short vs long sessions, your longest one, weekdays vs weekends, and how much of your waking day you spend unfolded. Thanks BraXzy for the idea!\n• Small fixes and improvements.",
        "fr-FR": "• Nouveau dans Foldly+ : Tes sessions. Combien de temps ton Duo reste ouvert à chaque fois : ta session moyenne, les courtes et les longues, la plus longue, la semaine contre le week-end, et la part de ta journée passée déplié. Merci BraXzy pour l'idée !\n• Petites corrections et améliorations.",
        "de-DE": "• Neu in Foldly+: Deine Sitzungen. Wie lange dein Duo jedes Mal offen bleibt: deine durchschnittliche Sitzung, kurze und lange Sitzungen, die längste, Wochentage gegen Wochenende und wie viel deines wachen Tages du aufgeklappt verbringst.\n• Kleine Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• Nuevo en Foldly+: Tus sesiones. Cuánto tiempo sigue abierto tu Duo cada vez: tu sesión media, sesiones cortas y largas, la más larga, entre semana frente a fin de semana, y cuánto de tu día pasas con él desplegado.\n• Pequeñas correcciones y mejoras.",
        "ja": "• Foldly+の新機能「セッション」：Duoを開くたびに開いている時間を表示。平均時間、短い／長いセッション、最長記録、平日と週末の比較、起きている時間のうち開いていた割合が分かります。\n• 細かな修正と改善。",
        "ko": "• Foldly+ 새 기능 ‘내 세션’: Duo를 펼칠 때마다 열려 있는 시간을 보여 줘요. 평균 세션, 짧은/긴 세션, 가장 긴 세션, 평일과 주말 비교, 깨어 있는 시간 중 펼친 비율까지.\n• 작은 수정 및 개선.",
        "zh-Hans": "• Foldly+ 新功能“你的使用时段”：查看 Duo 每次展开多久——平均时长、短时段与长时段、最长一次、工作日与周末对比，以及清醒时间中展开的比例。\n• 小问题修复和改进。",
    },
    "1.0.9": {
        "en-US": "• New in Foldly+: Your sessions. See how long your Duo stays open each time: your average session, short vs long sessions, your longest one, weekdays vs weekends, and how much of your waking day you spend unfolded. Thanks BraXzy for the idea!\n• A calmer, cleaner look: simpler titles, line icons instead of emoji, and shorter durations in Your sessions so everything fits.\n• Small fixes and improvements.",
        "fr-FR": "• Nouveau dans Foldly+ : Tes sessions. Combien de temps ton Duo reste ouvert à chaque fois : ta session moyenne, les courtes et les longues, la plus longue, la semaine contre le week-end, et la part de ta journée passée déplié. Merci BraXzy pour l'idée !\n• Un design plus calme et plus net : des titres plus simples, des icônes à la place des emojis, et des durées plus courtes dans Tes sessions pour que tout tienne.\n• Petites corrections et améliorations.",
        "de-DE": "• Neu in Foldly+: Deine Sitzungen. Wie lange dein Duo jedes Mal offen bleibt: deine durchschnittliche Sitzung, kurze und lange Sitzungen, die längste, Wochentage gegen Wochenende und wie viel deines wachen Tages du aufgeklappt verbringst.\n• Ein ruhigeres, klareres Design: einfachere Titel, Symbole statt Emojis und kürzere Zeitangaben in Deine Sitzungen, damit alles passt.\n• Kleine Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• Nuevo en Foldly+: Tus sesiones. Cuánto tiempo sigue abierto tu Duo cada vez: tu sesión media, sesiones cortas y largas, la más larga, entre semana frente a fin de semana, y cuánto de tu día pasas con él desplegado.\n• Un diseño más tranquilo y limpio: títulos más sencillos, iconos en lugar de emojis y duraciones más cortas en Tus sesiones para que todo quepa.\n• Pequeñas correcciones y mejoras.",
        "ja": "• Foldly+の新機能「セッション」：Duoを開くたびに開いている時間を表示。平均時間、短い／長いセッション、最長記録、平日と週末の比較、起きている時間のうち開いていた割合が分かります。\n• より落ち着いたすっきりデザインに：シンプルな見出し、絵文字の代わりにアイコン、セッションの時間表示を短くしました。\n• 細かな修正と改善。",
        "ko": "• Foldly+ 새 기능 ‘내 세션’: Duo를 펼칠 때마다 열려 있는 시간을 보여 줘요. 평균 세션, 짧은/긴 세션, 가장 긴 세션, 평일과 주말 비교, 깨어 있는 시간 중 펼친 비율까지.\n• 더 차분하고 깔끔한 디자인: 단순해진 제목, 이모지 대신 아이콘, ‘내 세션’의 더 짧은 시간 표시.\n• 작은 수정 및 개선.",
        "zh-Hans": "• Foldly+ 新功能“你的使用时段”：查看 Duo 每次展开多久——平均时长、短时段与长时段、最长一次、工作日与周末对比，以及清醒时间中展开的比例。\n• 更安静、更清爽的设计：更简洁的标题、用图标代替表情符号，“你的使用时段”中的时长更简短。\n• 小问题修复和改进。",
    },
    "1.0.25": {
        "en-US": "• Your counts, stats and Foldly+ now survive a restart: nothing is lost if your iPhone reboots before you unlock it.\n• Widgets keep showing Foldly+ and your numbers, and the last digit is readable on clear icons.\n• New: Report a bug, right from Settings.",
        "fr-FR": "• Tes chiffres, tes statistiques et Foldly+ résistent au redémarrage : plus rien ne se perd si l'iPhone redémarre avant d'être déverrouillé.\n• Les widgets gardent Foldly+ et tes chiffres, et le dernier chiffre se lit bien avec les icônes claires.\n• Nouveau : Signaler un bug, directement depuis les Réglages.",
        "de-DE": "• Deine Zahlen, Statistiken und Foldly+ überstehen jetzt einen Neustart: Nichts geht verloren, wenn dein iPhone vor dem Entsperren neu startet.\n• Widgets zeigen weiterhin Foldly+ und deine Zahlen, und die letzte Ziffer ist bei hellen Symbolen gut lesbar.\n• Neu: Fehler melden, direkt in den Einstellungen.",
        "es-ES": "• Tus cifras, estadísticas y Foldly+ sobreviven a un reinicio: no se pierde nada si el iPhone se reinicia antes de desbloquearlo.\n• Los widgets siguen mostrando Foldly+ y tus cifras, y el último dígito se lee bien con iconos claros.\n• Nuevo: Informar de un error, desde Ajustes.",
        "it": "• I tuoi numeri, le statistiche e Foldly+ resistono al riavvio: non si perde nulla se l'iPhone si riavvia prima dello sblocco.\n• I widget continuano a mostrare Foldly+ e i tuoi numeri, e l'ultima cifra si legge bene con le icone chiare.\n• Novità: Segnala un bug, direttamente dalle Impostazioni.",
        "pt-BR": "• Seus números, estatísticas e o Foldly+ agora resistem a reinícios: nada se perde se o iPhone reiniciar antes de ser desbloqueado.\n• Os widgets continuam mostrando o Foldly+ e seus números, e o último dígito fica legível nos ícones claros.\n• Novo: Relatar um bug, direto nos Ajustes.",
        "nl-NL": "• Je tellingen, statistieken en Foldly+ overleven nu een herstart: er gaat niets verloren als je iPhone herstart voordat je hem ontgrendelt.\n• Widgets blijven Foldly+ en je cijfers tonen, en het laatste cijfer is goed leesbaar bij lichte iconen.\n• Nieuw: Meld een bug, rechtstreeks vanuit Instellingen.",
        "ja": "• 再起動しても回数・統計・Foldly+が消えなくなりました。ロック解除前にiPhoneが再起動しても何も失われません。\n• ウィジェットにFoldly+と数字が表示され続け、クリアアイコンでも最後の数字が読みやすくなりました。\n• 新機能：設定から「バグを報告」。",
        "ko": "• 재시동해도 횟수, 통계, Foldly+가 사라지지 않아요. 잠금 해제 전에 iPhone이 재시동되어도 아무것도 잃지 않아요.\n• 위젯에 Foldly+와 숫자가 계속 표시되고, 투명 아이콘에서도 마지막 숫자가 잘 보여요.\n• 새로운 기능: 설정에서 바로 버그 신고.",
        "zh-Hans": "• 重启后次数、统计和 Foldly+ 都不会再丢失：即使 iPhone 在解锁前重启，也不会丢失任何数据。\n• 小组件会继续显示 Foldly+ 和你的数字，透明图标下最后一位数字也清晰可读。\n• 新功能：在设置中直接报告错误。",
        "ru": "• Счётчики, статистика и Foldly+ теперь сохраняются после перезагрузки: ничего не теряется, если iPhone перезагрузится до разблокировки.\n• Виджеты продолжают показывать Foldly+ и ваши числа, а последняя цифра хорошо читается на светлых значках.\n• Новое: «Сообщить об ошибке» прямо в Настройках.",
    },
    "1.0.24": {
        "en-US": "New: an All time open & closed widget showing your lifetime hours unfolded vs folded. Tap or drag any bar in Your week and Today by hour to see the exact fold count and open/closed time. Play Foldly's opening and closing sounds from Shortcuts, even when the app isn't open.",
        "fr-FR": "Nouveau : un widget « Ouvert et fermé, au total » qui montre tes heures dépliées et pliées depuis le début. Touche ou fais glisser une barre dans Ta semaine et Aujourd'hui, heure par heure pour voir le nombre exact de plis et le temps ouvert et fermé. Joue les sons d'ouverture et de fermeture de Foldly depuis Raccourcis, même quand l'app n'est pas ouverte.",
        "de-DE": "Neu: ein Widget „Offen und zu, insgesamt“, das deine Stunden aufgeklappt und zugeklappt seit dem ersten Tag zeigt. Tippe oder ziehe einen Balken in „Deine Woche“ und „Heute, Stunde für Stunde“, um die genaue Zahl der Faltungen und die offene und geschlossene Zeit zu sehen. Spiele Foldlys Öffnungs- und Schließton über Kurzbefehle ab, auch wenn die App nicht geöffnet ist.",
        "es-ES": "Nuevo: un widget «Abierto y cerrado, en total» que muestra tus horas desplegado y plegado desde el primer día. Toca o arrastra una barra en Tu semana y Hoy, hora a hora para ver el número exacto de pliegues y el tiempo abierto y cerrado. Reproduce los sonidos de apertura y cierre de Foldly desde Atajos, aunque la app no esté abierta.",
        "ja": "新機能：開いていた時間と閉じていた時間の累計を表示するウィジェットを追加しました。使い始めてからの開いていた時間と閉じていた時間が見られます。「今週」と「今日の1時間ごと」の棒をタップまたはドラッグすると、その回数と開いていた・閉じていた正確な時間が表示されます。アプリを開かなくても、ショートカットから開く音と閉じる音を鳴らせます。",
        "ko": "새로운 기능: 처음 사용한 날부터 펼친 시간과 접힌 시간을 보여주는 위젯 ‘열린·닫힌 시간 (전체)’. ‘이번 주’와 ‘오늘 시간별’에서 막대를 누르거나 드래그하면 정확한 접은 횟수와 열린·닫힌 시간을 볼 수 있어요. 앱을 열지 않아도 단축어에서 여는 소리와 닫는 소리를 재생할 수 있어요.",
        "zh-Hans": "新功能：新增小组件「打开与合上，累计」，显示你从第一天起展开与合上的总时长。在「你的一周」和「今天按小时」中点按或拖动任意柱形，即可查看准确的折叠次数以及打开和合上的时长。即使不打开 App，也可以用快捷指令播放打开音和合上音。",
        "it": "Novità: un widget «Aperto e chiuso, da sempre» che mostra le ore aperte e chiuse da sempre. Tocca o trascina una barra in La tua settimana e Oggi, ora per ora per vedere il numero esatto di chiusure e il tempo aperto e chiuso. Riproduci i suoni di apertura e chiusura di Foldly da Comandi, anche se l'app non è aperta.",
        "pt-BR": "Novidade: um widget «Aberto e fechado, desde sempre» que mostra suas horas aberto e fechado desde o primeiro dia. Toque ou arraste uma barra em Sua semana e Hoje, hora a hora para ver o número exato de fechamentos e o tempo aberto e fechado. Toque os sons de abertura e fechamento do Foldly pelos Atalhos, mesmo com o app fechado.",
        "nl-NL": "Nieuw: een widget ‘Open en gesloten, altijd’ die laat zien hoeveel uur je telefoon sinds de eerste dag open en dicht is geweest. Tik of sleep een staaf in Jouw week en Vandaag per uur om het exacte aantal keren dicht en de open- en gesloten tijd te zien. Speel Foldly's open- en sluitgeluid af via Opdrachten, ook als de app niet open is.",
        "ru": "Новое: виджет «Открыт и закрыт, за всё время» показывает, сколько часов телефон был открыт и закрыт с первого дня. Нажмите или проведите по столбцу в «Ваша неделя» и «Сегодня по часам», чтобы увидеть точное число закрытий и время в открытом и закрытом виде. Воспроизводите звуки открытия и закрытия Foldly из «Команд», даже когда приложение не открыто.",
    },
    "1.0.23": {
        "en-US": "• Your ideas, done: the menu icons now sit on the right, under the time and battery, in every theme.\n• A softer close sound (you can switch back to the snap in Settings › Advanced).",
        "fr-FR": "• Vos idées, réalisées : les icônes de menu passent à droite, sous l'heure et la batterie, dans tous les thèmes.\n• Un son de fermeture plus doux (le clac d'origine reste disponible dans Réglages › Avancé).",
        "de-DE": "• Eure Ideen, umgesetzt: Die Menüsymbole stehen jetzt in allen Designs rechts unter Uhrzeit und Akku.\n• Ein sanfterer Schließton (der alte Klick bleibt unter Einstellungen › Erweitert verfügbar).",
        "es-ES": "• Vuestras ideas, hechas: los iconos de menú pasan a la derecha, bajo la hora y la batería, en todos los temas.\n• Un sonido de cierre más suave (el clic original sigue en Ajustes › Avanzado).",
        "ja": "• みなさんのアイデアを反映：すべてのテーマでメニューアイコンが右側、時刻とバッテリーの下に並びます。\n• 閉じる音がやわらかくなりました（設定 › 詳細で元の音に戻せます）。",
        "ko": "• 여러분의 아이디어 반영: 모든 테마에서 메뉴 아이콘이 오른쪽, 시간과 배터리 아래로 이동했어요.\n• 더 부드러운 닫힘 소리(설정 › 고급에서 기존 소리로 바꿀 수 있어요).",
        "zh-Hans": "• 采纳你们的想法：所有主题的菜单图标都移到右侧，位于时间和电量下方。\n• 更柔和的合上音效（可在 设置 › 高级 中换回原来的声音）。",
        "it": "• Le vostre idee, realizzate: le icone dei menu ora stanno a destra, sotto ora e batteria, in tutti i temi.\n• Un suono di chiusura più morbido (il clic originale resta in Impostazioni › Avanzate).",
        "pt-BR": "• Suas ideias, feitas: os ícones de menu agora ficam à direita, abaixo da hora e da bateria, em todos os temas.\n• Um som de fechamento mais suave (o clique original continua em Ajustes › Avançado).",
        "nl-NL": "• Jullie ideeën, uitgevoerd: de menupictogrammen staan nu in elk thema rechts, onder tijd en batterij.\n• Een zachter sluitgeluid (de oude klik blijft beschikbaar via Instellingen › Geavanceerd).",
        "ru": "• Ваши идеи воплощены: значки меню теперь справа, под временем и батареей, во всех темах.\n• Более мягкий звук закрытия (прежний щелчок доступен в Настройки › Дополнительно).",
    },
    "1.0.22": {
        "en-US": "• Thanks for 2,000 downloads: Foldly+ is half price for everyone until November 17.\n• New iPhone Duo? Start a fresh count in Settings › My iPhone Duo, your old history stays saved.\n• Ideas box: ideas in your language come first, and the others are translated automatically on your iPhone.\n• History: the last 7 days as exact numbers, no need to read the chart.\n• The widget previews no longer spill outside their card.",
        "fr-FR": "• Merci pour les 2 000 téléchargements : Foldly+ à moitié prix pour tout le monde jusqu'au 17 novembre.\n• Nouvel iPhone Duo ? Repars de zéro dans Réglages › Mon iPhone Duo, ton ancien historique reste gardé.\n• Boîte à idées : les idées dans ta langue d'abord, les autres traduites automatiquement sur ton iPhone.\n• Historique : les 7 derniers jours en chiffres exacts, sans lire le graphique.\n• Les aperçus de widgets ne débordent plus de leur carte.",
        "de-DE": "• Danke für 2.000 Downloads: Foldly+ bis zum 17. November für alle zum halben Preis.\n• Neues iPhone Duo? Starte unter Einstellungen › Mein iPhone Duo neu, dein alter Verlauf bleibt gespeichert.\n• Ideenbox: Ideen in deiner Sprache zuerst, die anderen werden automatisch auf deinem iPhone übersetzt.\n• Verlauf: die letzten 7 Tage als genaue Zahlen, ganz ohne Diagramm.\n• Die Widget-Vorschauen ragen nicht mehr über ihre Karte hinaus.",
        "es-ES": "• Gracias por las 2000 descargas: Foldly+ a mitad de precio para todos hasta el 17 de noviembre.\n• ¿Nuevo iPhone Duo? Empieza de cero en Ajustes › Mi iPhone Duo, tu historial anterior se conserva.\n• Buzón de ideas: primero las ideas en tu idioma, las demás se traducen automáticamente en tu iPhone.\n• Historial: los últimos 7 días en cifras exactas, sin leer el gráfico.\n• Las vistas previas de widgets ya no se salen de su tarjeta.",
        "ja": "• 2,000ダウンロード感謝：Foldly+が11月17日まで全員半額。\n• 新しいiPhone Duo？設定 › マイiPhone Duoでカウントを新しく始められます。以前の履歴は保存されたままです。\n• アイデアボックス：あなたの言語のアイデアが先に表示され、ほかの言語はiPhone上で自動翻訳されます。\n• 履歴：過去7日間の回数を数字で表示。\n• ウィジェットのプレビューがカードからはみ出さなくなりました。",
        "ko": "• 2,000 다운로드 감사: 11월 17일까지 모두에게 Foldly+ 반값.\n• 새 iPhone Duo인가요? 설정 › 내 iPhone Duo에서 새로 시작하세요. 이전 기록은 그대로 저장됩니다.\n• 아이디어 상자: 내 언어로 된 아이디어가 먼저 표시되고, 다른 언어는 iPhone에서 자동으로 번역됩니다.\n• 기록: 최근 7일을 정확한 숫자로 표시합니다.\n• 위젯 미리보기가 더 이상 카드 밖으로 넘치지 않습니다.",
        "zh-Hans": "• 感谢 2,000 次下载：11 月 17 日前所有人 Foldly+ 半价。\n• 换了新 iPhone Duo？在 设置 › 我的 iPhone Duo 中重新开始计数，旧的历史会保留。\n• 想法箱：先显示你的语言的想法，其他语言会在 iPhone 上自动翻译。\n• 历史：最近 7 天以准确数字显示。\n• 小组件预览不再溢出卡片。",
        "it": "• Grazie per i 2.000 download: Foldly+ a metà prezzo per tutti fino al 17 novembre.\n• Nuovo iPhone Duo? Ricomincia da zero in Impostazioni › Il mio iPhone Duo, la cronologia precedente resta salvata.\n• Box delle idee: prima le idee nella tua lingua, le altre tradotte automaticamente sul tuo iPhone.\n• Cronologia: gli ultimi 7 giorni in numeri esatti, senza leggere il grafico.\n• Le anteprime dei widget non escono più dalla loro scheda.",
        "pt-BR": "• Obrigado pelos 2.000 downloads: Foldly+ pela metade do preço para todos até 17 de novembro.\n• iPhone Duo novo? Comece do zero em Ajustes › Meu iPhone Duo, seu histórico antigo fica salvo.\n• Caixa de ideias: as ideias no seu idioma primeiro, as outras traduzidas automaticamente no seu iPhone.\n• Histórico: os últimos 7 dias em números exatos, sem ler o gráfico.\n• As prévias dos widgets não saem mais do cartão.",
        "nl-NL": "• Bedankt voor 2.000 downloads: Foldly+ tot 17 november voor iedereen de halve prijs.\n• Nieuwe iPhone Duo? Begin opnieuw via Instellingen › Mijn iPhone Duo, je oude geschiedenis blijft bewaard.\n• Ideeënbus: ideeën in jouw taal eerst, de rest wordt automatisch op je iPhone vertaald.\n• Geschiedenis: de laatste 7 dagen als exacte getallen, zonder de grafiek te lezen.\n• De widgetvoorbeelden steken niet meer buiten hun kaart uit.",
        "ru": "• Спасибо за 2000 загрузок: Foldly+ за полцены для всех до 17 ноября.\n• Новый iPhone Duo? Начните счёт заново в Настройки › Мой iPhone Duo, старая история сохранится.\n• Ящик идей: сначала идеи на вашем языке, остальные автоматически переводятся на iPhone.\n• История: последние 7 дней в точных числах, без графика.\n• Превью виджетов больше не выходят за пределы карточки.",
    },
    "1.0.21": {
        "en-US": "• Thanks for 2,000 downloads: Foldly+ is half price for everyone until November 17.\n• History: the last 7 days as exact numbers, today, yesterday and each day before, no need to read the chart.\n• The widget previews no longer spill outside their card.",
        "fr-FR": "• Merci pour les 2 000 téléchargements : Foldly+ à moitié prix pour tout le monde jusqu'au 17 novembre.\n• Historique : les 7 derniers jours en chiffres exacts, aujourd'hui, hier et chaque jour d'avant, sans lire le graphique.\n• Les aperçus de widgets ne débordent plus de leur carte.",
        "de-DE": "• Danke für 2.000 Downloads: Foldly+ bis zum 17. November für alle zum halben Preis.\n• Verlauf: die letzten 7 Tage als genaue Zahlen, heute, gestern und jeder Tag davor, ganz ohne Diagramm.\n• Die Widget-Vorschauen ragen nicht mehr über ihre Karte hinaus.",
        "es-ES": "• Gracias por las 2000 descargas: Foldly+ a mitad de precio para todos hasta el 17 de noviembre.\n• Historial: los últimos 7 días en cifras exactas, hoy, ayer y cada día anterior, sin leer el gráfico.\n• Las vistas previas de widgets ya no se salen de su tarjeta.",
        "ja": "• 2,000ダウンロード感謝：Foldly+が11月17日まで全員半額。\n• 履歴：過去7日間の回数を数字で表示。今日・昨日・それ以前の日も、グラフを読まずに確認できます。\n• ウィジェットのプレビューがカードからはみ出さなくなりました。",
        "ko": "• 2,000 다운로드 감사: 11월 17일까지 모두에게 Foldly+ 반값.\n• 기록: 최근 7일을 정확한 숫자로 표시합니다. 오늘, 어제, 그 이전 날까지 그래프 없이 확인하세요.\n• 위젯 미리보기가 더 이상 카드 밖으로 넘치지 않습니다.",
        "zh-Hans": "• 感谢 2,000 次下载：11 月 17 日前所有人 Foldly+ 半价。\n• 历史：最近 7 天以准确数字显示，今天、昨天及之前每一天，无需看图表。\n• 小组件预览不再溢出卡片。",
        "it": "• Grazie per i 2.000 download: Foldly+ a metà prezzo per tutti fino al 17 novembre.\n• Cronologia: gli ultimi 7 giorni in numeri esatti, oggi, ieri e ogni giorno precedente, senza leggere il grafico.\n• Le anteprime dei widget non escono più dalla loro scheda.",
        "pt-BR": "• Obrigado pelos 2.000 downloads: Foldly+ pela metade do preço para todos até 17 de novembro.\n• Histórico: os últimos 7 dias em números exatos, hoje, ontem e cada dia anterior, sem precisar ler o gráfico.\n• As prévias dos widgets não saem mais do cartão.",
        "nl-NL": "• Bedankt voor 2.000 downloads: Foldly+ tot 17 november voor iedereen de halve prijs.\n• Geschiedenis: de laatste 7 dagen als exacte getallen, vandaag, gisteren en elke dag ervoor, zonder de grafiek te lezen.\n• De widgetvoorbeelden steken niet meer buiten hun kaart uit.",
        "ru": "• Спасибо за 2000 загрузок: Foldly+ за полцены для всех до 17 ноября.\n• История: последние 7 дней в точных числах — сегодня, вчера и каждый день до этого, без графика.\n• Превью виджетов больше не выходят за пределы карточки.",
    },
    "1.0.20": {
        "en-US": "• Thank you for 2,000 downloads: two new themes, Bento and Atelier! Move your cards wherever you want, hide the ones you don't need and pick your color. Included in Foldly+, or free for 3 days.\n• Ideas box: suggest what Foldly should do next and vote for the best ideas.\n• Better layout on the open Duo.",
        "fr-FR": "• Merci pour les 2 000 téléchargements : deux nouveaux thèmes, Bento et Atelier ! Déplace tes cartes où tu veux, cache celles qui ne te servent pas et choisis ta couleur. Inclus dans Foldly+, ou gratuits pendant 3 jours.\n• Boîte à idées : propose ce que Foldly devrait faire ensuite et vote pour les meilleures idées.\n• Meilleure disposition sur le Duo ouvert.",
        "de-DE": "• Danke für 2.000 Downloads: zwei neue Themen, Bento und Atelier! Verschiebe deine Karten, blende aus, was du nicht brauchst, und wähle deine Farbe. In Foldly+ enthalten oder 3 Tage gratis.\n• Ideenbox: Schlag vor, was Foldly als Nächstes können soll, und stimme für die besten Ideen.\n• Besseres Layout auf dem geöffneten Duo.",
        "es-ES": "• Gracias por las 2000 descargas: ¡dos temas nuevos, Bento y Atelier! Mueve tus tarjetas, oculta las que no uses y elige tu color. Incluidos en Foldly+, o gratis 3 días.\n• Buzón de ideas: propón lo próximo que debería hacer Foldly y vota las mejores ideas.\n• Mejor disposición con el Duo abierto.",
        "ja": "• 2,000ダウンロードの感謝を込めて、新テーマ「Bento」と「Atelier」！カードを自由に動かし、不要なものは隠して、色も選べます。Foldly+に含まれ、3日間無料でお試しできます。\n• アイデアボックス：Foldlyの次の機能を提案して、いいアイデアに投票しよう。\n• 開いたDuoでのレイアウトを改善。",
        "ko": "• 2,000 다운로드 감사 선물: 새 테마 Bento와 Atelier! 카드를 원하는 곳으로 옮기고, 필요 없는 카드는 숨기고, 색상을 고르세요. Foldly+에 포함, 또는 3일 무료 체험.\n• 아이디어 상자: Foldly가 다음에 할 일을 제안하고 최고의 아이디어에 투표하세요.\n• 펼친 Duo에서 더 나은 배치.",
        "zh-Hans": "• 感谢 2000 次下载：两款新主题 Bento 和 Atelier！卡片可随意移动、隐藏用不到的，还能挑选颜色。包含在 Foldly+ 中，或免费试用 3 天。\n• 想法箱：告诉我们 Foldly 接下来该做什么，并为最好的想法投票。\n• 展开 Duo 时布局更好。",
        "it": "• Grazie per i 2.000 download: due nuovi temi, Bento e Atelier! Sposta le schede dove vuoi, nascondi quelle che non ti servono e scegli il tuo colore. Inclusi in Foldly+, o gratis per 3 giorni.\n• Box delle idee: suggerisci cosa dovrebbe fare Foldly e vota le idee migliori.\n• Disposizione migliore con il Duo aperto.",
        "pt-BR": "• Obrigado pelos 2.000 downloads: dois temas novos, Bento e Atelier! Mova seus cartões, esconda os que não usa e escolha sua cor. Incluídos no Foldly+, ou grátis por 3 dias.\n• Caixa de ideias: sugira o que o Foldly deve fazer a seguir e vote nas melhores ideias.\n• Layout melhor com o Duo aberto.",
        "nl-NL": "• Bedankt voor 2.000 downloads: twee nieuwe thema’s, Bento en Atelier! Zet je kaarten waar je wilt, verberg wat je niet nodig hebt en kies je kleur. Inbegrepen in Foldly+, of 3 dagen gratis.\n• Ideeënbus: stel voor wat Foldly hierna moet doen en stem op de beste ideeën.\n• Betere indeling op de geopende Duo.",
        "ru": "• Спасибо за 2 000 загрузок: две новые темы, Bento и Atelier! Двигайте карточки куда угодно, скрывайте лишние и выбирайте цвет. Входят в Foldly+ или бесплатно 3 дня.\n• Ящик идей: предложите, что Foldly стоит сделать дальше, и голосуйте за лучшие идеи.\n• Улучшенная раскладка на открытом Duo."
    },
    "1.0.19": {
        "en-US": "• Founders: thank you for 2,000 downloads! Everyone who opens Foldly before December 1 gets the Founder badge and Gold 2K, an exclusive widget color.\n• Light widgets: widgets now follow your iPhone (light by day), or pick light or dark in Settings.\n• Medium and large widgets now show your all-time total, your last 7 days and when you'll reach your next milestone.\n• A simpler, nicer Settings screen.\n• Duo Pack: with Foldly+, get Foldboard Pro for €1.99 until November 30.\n• Automatic counting: a clear checklist when it doesn't count yet.",
        "fr-FR": "• Fondateurs : merci pour les 2 000 téléchargements ! Tous ceux qui ouvrent Foldly avant le 1er décembre reçoivent le badge Fondateur et l'Or 2K, une couleur de widget exclusive.\n• Widgets clairs : ils suivent ton iPhone (clairs en journée), ou choisis clair ou sombre dans les Réglages.\n• Les widgets moyen et grand affichent ton total, tes 7 derniers jours et quand tu atteindras ton prochain palier.\n• Des Réglages plus simples et plus beaux.\n• Pack Duo : avec Foldly+, Foldboard Pro à 1,99 € jusqu'au 30 novembre.\n• Comptage automatique : une liste claire à vérifier quand ça ne compte pas encore.",
        "de-DE": "• Gründer: Danke für 2.000 Downloads! Wer Foldly vor dem 1. Dezember öffnet, bekommt das Gründer-Abzeichen und Gold 2K, eine exklusive Widget-Farbe.\n• Helle Widgets: Sie folgen deinem iPhone (tagsüber hell), oder wähle hell oder dunkel in den Einstellungen.\n• Mittlere und große Widgets zeigen jetzt deine Gesamtzahl, die letzten 7 Tage und wann du den nächsten Meilenstein erreichst.\n• Einfachere, schönere Einstellungen.\n• Duo-Paket: Mit Foldly+ gibt es Foldboard Pro bis 30. November für 1,99 €.\n• Automatisches Zählen: eine klare Checkliste, wenn noch nichts gezählt wird.",
        "es-ES": "• Fundadores: ¡gracias por las 2000 descargas! Quien abra Foldly antes del 1 de diciembre recibe la insignia de Fundador y Oro 2K, un color de widget exclusivo.\n• Widgets claros: siguen a tu iPhone (claros de día), o elige claro u oscuro en Ajustes.\n• Los widgets mediano y grande muestran tu total, tus últimos 7 días y cuándo alcanzarás tu próxima meta.\n• Ajustes más simples y bonitos.\n• Pack Duo: con Foldly+, Foldboard Pro por 1,99 € hasta el 30 de noviembre.\n• Conteo automático: una lista clara para revisar si aún no cuenta.",
        "ja": "• ファウンダー：2,000ダウンロードありがとう！12月1日までにFoldlyを開いた方に、ファウンダーバッジと専用ウィジェットカラー「ゴールド2K」を。\n• ライトなウィジェット：iPhoneに合わせて昼は明るく。設定でライト／ダークも選べます。\n• 中・大サイズのウィジェットに、累計・直近7日間・次のマイルストーンまでの目安を表示。\n• よりシンプルで見やすい設定画面。\n• Duoパック：Foldly+をお持ちなら、11月30日までFoldboard Proが1.99ユーロ。\n• 自動カウント：まだカウントされないときの確認リストを追加。",
        "ko": "• 파운더: 다운로드 2,000회 감사합니다! 12월 1일 전에 Foldly를 연 모든 분께 파운더 배지와 전용 위젯 색상 골드 2K를 드려요.\n• 밝은 위젯: iPhone을 따라 낮에는 밝게, 설정에서 라이트/다크 선택도 가능해요.\n• 중간·큰 위젯에 누적, 최근 7일, 다음 목표까지 예상 기간을 표시해요.\n• 더 간단하고 보기 좋은 설정.\n• Duo 팩: Foldly+ 사용자는 11월 30일까지 Foldboard Pro를 1.99유로에.\n• 자동 카운트: 아직 세어지지 않을 때 확인할 목록을 추가했어요.",
        "zh-Hans": "• 创始用户：感谢 2000 次下载！12 月 1 日前打开 Foldly 的用户将获得创始用户徽章和专属小组件颜色「金色 2K」。\n• 浅色小组件：跟随 iPhone（白天浅色），也可在设置中选择浅色或深色。\n• 中号和大号小组件显示累计次数、最近 7 天以及达到下一个里程碑的预计时间。\n• 更简洁美观的设置页面。\n• Duo 套装：拥有 Foldly+，11 月 30 日前 Foldboard Pro 仅需 1.99 欧元。\n• 自动计数：尚未计数时提供清晰的检查清单。",
        "it": "• Fondatori: grazie per i 2.000 download! Chi apre Foldly prima del 1° dicembre riceve il badge Fondatore e Oro 2K, un colore dei widget esclusivo.\n• Widget chiari: seguono il tuo iPhone (chiari di giorno), oppure scegli chiaro o scuro nelle Impostazioni.\n• I widget medio e grande mostrano il totale, gli ultimi 7 giorni e quando raggiungerai il prossimo traguardo.\n• Impostazioni più semplici e belle.\n• Pack Duo: con Foldly+, Foldboard Pro a 1,99 € fino al 30 novembre.\n• Conteggio automatico: una lista chiara da controllare se non conta ancora.",
        "pt-BR": "• Fundadores: obrigado pelos 2.000 downloads! Quem abrir o Foldly antes de 1º de dezembro ganha o selo de Fundador e o Ouro 2K, uma cor de widget exclusiva.\n• Widgets claros: seguem o seu iPhone (claros de dia), ou escolha claro ou escuro nos Ajustes.\n• Os widgets médio e grande mostram seu total, os últimos 7 dias e quando você chegará ao próximo marco.\n• Ajustes mais simples e bonitos.\n• Pacote Duo: com o Foldly+, Foldboard Pro por 1,99 € até 30 de novembro.\n• Contagem automática: uma lista clara para conferir quando ainda não conta.",
        "nl-NL": "• Oprichters: bedankt voor 2.000 downloads! Wie Foldly vóór 1 december opent, krijgt de Oprichter-badge en Goud 2K, een exclusieve widgetkleur.\n• Lichte widgets: ze volgen je iPhone (overdag licht), of kies licht of donker in Instellingen.\n• De middelgrote en grote widgets tonen je totaal, je laatste 7 dagen en wanneer je je volgende mijlpaal haalt.\n• Eenvoudigere, mooiere instellingen.\n• Duo-pakket: met Foldly+ Foldboard Pro voor € 1,99 tot 30 november.\n• Automatisch tellen: een duidelijke checklist als er nog niets geteld wordt.",
        "ru": "• Основатели: спасибо за 2 000 загрузок! Все, кто откроет Foldly до 1 декабря, получат значок Основателя и Золото 2K — эксклюзивный цвет виджетов.\n• Светлые виджеты: они следуют за iPhone (днём светлые), или выберите светлые или тёмные в Настройках.\n• Средний и большой виджеты показывают общий итог, последние 7 дней и когда вы достигнете следующей отметки.\n• Более простые и красивые Настройки.\n• Пакет Duo: с Foldly+ — Foldboard Pro за 1,99 € до 30 ноября.\n• Автоматический подсчёт: понятный список проверок, если он ещё не работает."
    },
    "1.0.18": {
        "en-US": "• Founders: thank you for 2,000 downloads! Everyone who opens Foldly before December 1 gets the Founder badge and Gold 2K, an exclusive widget color.\n• Light widgets: widgets now follow your iPhone (light by day), or pick light or dark in Settings.\n• Medium and large widgets now show your all-time total, your last 7 days and when you'll reach your next milestone.\n• A simpler, nicer Settings screen.\n• Duo Pack: with Foldly+, get Foldboard Pro for €1.99 until November 30.",
        "fr-FR": "• Fondateurs : merci pour les 2 000 téléchargements ! Tous ceux qui ouvrent Foldly avant le 1er décembre reçoivent le badge Fondateur et l'Or 2K, une couleur de widget exclusive.\n• Widgets clairs : ils suivent ton iPhone (clairs en journée), ou choisis clair ou sombre dans les Réglages.\n• Les widgets moyen et grand affichent ton total, tes 7 derniers jours et quand tu atteindras ton prochain palier.\n• Des Réglages plus simples et plus beaux.\n• Pack Duo : avec Foldly+, Foldboard Pro à 1,99 € jusqu'au 30 novembre.",
        "de-DE": "• Gründer: Danke für 2.000 Downloads! Wer Foldly vor dem 1. Dezember öffnet, bekommt das Gründer-Abzeichen und Gold 2K, eine exklusive Widget-Farbe.\n• Helle Widgets: Sie folgen deinem iPhone (tagsüber hell), oder wähle hell oder dunkel in den Einstellungen.\n• Mittlere und große Widgets zeigen jetzt deine Gesamtzahl, die letzten 7 Tage und wann du den nächsten Meilenstein erreichst.\n• Einfachere, schönere Einstellungen.\n• Duo-Paket: Mit Foldly+ gibt es Foldboard Pro bis 30. November für 1,99 €.",
        "es-ES": "• Fundadores: ¡gracias por las 2000 descargas! Quien abra Foldly antes del 1 de diciembre recibe la insignia de Fundador y Oro 2K, un color de widget exclusivo.\n• Widgets claros: siguen a tu iPhone (claros de día), o elige claro u oscuro en Ajustes.\n• Los widgets mediano y grande muestran tu total, tus últimos 7 días y cuándo alcanzarás tu próxima meta.\n• Ajustes más simples y bonitos.\n• Pack Duo: con Foldly+, Foldboard Pro por 1,99 € hasta el 30 de noviembre.",
        "ja": "• ファウンダー：2,000ダウンロードありがとう！12月1日までにFoldlyを開いた方に、ファウンダーバッジと専用ウィジェットカラー「ゴールド2K」を。\n• ライトなウィジェット：iPhoneに合わせて昼は明るく。設定でライト／ダークも選べます。\n• 中・大サイズのウィジェットに、累計・直近7日間・次のマイルストーンまでの目安を表示。\n• よりシンプルで見やすい設定画面。\n• Duoパック：Foldly+をお持ちなら、11月30日までFoldboard Proが1.99ユーロ。",
        "ko": "• 파운더: 다운로드 2,000회 감사합니다! 12월 1일 전에 Foldly를 연 모든 분께 파운더 배지와 전용 위젯 색상 골드 2K를 드려요.\n• 밝은 위젯: iPhone을 따라 낮에는 밝게, 설정에서 라이트/다크 선택도 가능해요.\n• 중간·큰 위젯에 누적, 최근 7일, 다음 목표까지 예상 기간을 표시해요.\n• 더 간단하고 보기 좋은 설정.\n• Duo 팩: Foldly+ 사용자는 11월 30일까지 Foldboard Pro를 1.99유로에.",
        "zh-Hans": "• 创始用户：感谢 2000 次下载！12 月 1 日前打开 Foldly 的用户将获得创始用户徽章和专属小组件颜色「金色 2K」。\n• 浅色小组件：跟随 iPhone（白天浅色），也可在设置中选择浅色或深色。\n• 中号和大号小组件显示累计次数、最近 7 天以及达到下一个里程碑的预计时间。\n• 更简洁美观的设置页面。\n• Duo 套装：拥有 Foldly+，11 月 30 日前 Foldboard Pro 仅需 1.99 欧元。",
        "it": "• Fondatori: grazie per i 2.000 download! Chi apre Foldly prima del 1° dicembre riceve il badge Fondatore e Oro 2K, un colore dei widget esclusivo.\n• Widget chiari: seguono il tuo iPhone (chiari di giorno), oppure scegli chiaro o scuro nelle Impostazioni.\n• I widget medio e grande mostrano il totale, gli ultimi 7 giorni e quando raggiungerai il prossimo traguardo.\n• Impostazioni più semplici e belle.\n• Pack Duo: con Foldly+, Foldboard Pro a 1,99 € fino al 30 novembre.",
        "pt-BR": "• Fundadores: obrigado pelos 2.000 downloads! Quem abrir o Foldly antes de 1º de dezembro ganha o selo de Fundador e o Ouro 2K, uma cor de widget exclusiva.\n• Widgets claros: seguem o seu iPhone (claros de dia), ou escolha claro ou escuro nos Ajustes.\n• Os widgets médio e grande mostram seu total, os últimos 7 dias e quando você chegará ao próximo marco.\n• Ajustes mais simples e bonitos.\n• Pacote Duo: com o Foldly+, Foldboard Pro por 1,99 € até 30 de novembro.",
        "nl-NL": "• Oprichters: bedankt voor 2.000 downloads! Wie Foldly vóór 1 december opent, krijgt de Oprichter-badge en Goud 2K, een exclusieve widgetkleur.\n• Lichte widgets: ze volgen je iPhone (overdag licht), of kies licht of donker in Instellingen.\n• De middelgrote en grote widgets tonen je totaal, je laatste 7 dagen en wanneer je je volgende mijlpaal haalt.\n• Eenvoudigere, mooiere instellingen.\n• Duo-pakket: met Foldly+ Foldboard Pro voor € 1,99 tot 30 november.",
        "ru": "• Основатели: спасибо за 2 000 загрузок! Все, кто откроет Foldly до 1 декабря, получат значок Основателя и Золото 2K — эксклюзивный цвет виджетов.\n• Светлые виджеты: они следуют за iPhone (днём светлые), или выберите светлые или тёмные в Настройках.\n• Средний и большой виджеты показывают общий итог, последние 7 дней и когда вы достигнете следующей отметки.\n• Более простые и красивые Настройки.\n• Пакет Duo: с Foldly+ — Foldboard Pro за 1,99 € до 30 ноября."
    },
    "1.0.17": {
        "en-US": "• Open vs closed while you're awake: the Time closed card now also shows your open and closed time during your waking hours only, so nights no longer weigh on it. Thanks for the idea!\n• Only use the “Opened” automation? Foldly now also counts the fold before each opening.\n• New from us: Foldboard, the keyboard for your Duo.",
        "fr-FR": "• Ouvert et fermé quand tu es éveillé : la carte Temps fermé montre aussi ton temps ouvert et fermé pendant tes heures d'éveil seulement, la nuit ne pèse plus. Merci pour l'idée !\n• Tu n'utilises que l'automatisation « Ouvert » ? Foldly compte maintenant aussi le pli avant chaque ouverture.\n• Nouveau chez nous : Foldboard, le clavier pour ton Duo.",
        "de-DE": "• Offen und zu, während du wach bist: Die Karte „Zeit zugeklappt“ zeigt jetzt auch nur deine Wachstunden, die Nacht zählt nicht mehr mit.\n• Nur die Automation „Geöffnet“? Foldly zählt jetzt auch das Zuklappen vor jedem Öffnen.\n• Neu von uns: Foldboard, die Tastatur für dein Duo.",
        "es-ES": "• Abierto y cerrado mientras estás despierto: la tarjeta Tiempo cerrado muestra ahora solo tus horas de vigilia, la noche ya no pesa.\n• ¿Solo usas la automatización «Abierto»? Foldly cuenta también el cierre anterior a cada apertura.\n• Nuevo: Foldboard, el teclado para tu Duo.",
        "ja": "• 起きている時間の開閉：「閉じた時間」カードに起きている時間だけの開閉時間を表示。夜の時間が影響しなくなりました。\n• 「開いたとき」のオートメーションだけでも、開く前の折りたたみを数えます。\n• 新登場：Duo のためのキーボード Foldboard。",
        "ko": "• 깨어 있는 동안의 열림/닫힘: ‘닫힌 시간’ 카드에 깨어 있는 시간만의 열림·닫힘 시간이 표시돼요. 밤 시간은 더 이상 반영되지 않아요.\n• ‘열렸을 때’ 자동화만 써도 열기 전의 접기를 셉니다.\n• 새로운 앱: Duo를 위한 키보드 Foldboard.",
        "zh-Hans": "• 清醒时段的展开与合上：“合上时间”卡片现在也显示仅在清醒时段的展开和合上时间，夜晚不再影响统计。\n• 只用“打开时”自动化？Foldly 也会统计每次打开前的合上。\n• 新品：Foldboard，为你的 Duo 打造的键盘。",
        "it": "• Aperto e chiuso mentre sei sveglio: la scheda Tempo chiuso mostra ora anche solo le ore di veglia, la notte non pesa più.\n• Usi solo l'automazione “Aperto”? Foldly conta anche la chiusura prima di ogni apertura. Grazie Marco!\n• Novità: Foldboard, la tastiera per il tuo Duo.",
        "pt-BR": "• Aberto e fechado enquanto você está acordado: o cartão Tempo fechado agora mostra só as suas horas acordado, a noite não pesa mais.\n• Usa só a automação “Aberto”? O Foldly também conta o fechamento antes de cada abertura.\n• Novo: Foldboard, o teclado para o seu Duo.",
        "nl-NL": "• Open en dicht terwijl je wakker bent: de kaart Tijd dicht toont nu ook alleen je wakkere uren, de nacht telt niet meer mee.\n• Alleen de automatisering “Geopend”? Foldly telt nu ook het dichtklappen vóór elke keer openen.\n• Nieuw: Foldboard, het toetsenbord voor je Duo.",
        "ru": "• Открыт и закрыт, пока вы не спите: карточка «Время в закрытом виде» теперь показывает и только часы бодрствования — ночь больше не искажает данные.\n• Только автоматизация «Открыт»? Foldly считает и закрытие перед каждым открытием.\n• Новинка: Foldboard — клавиатура для вашего Duo.",
    },
    "1.0.16": {
        "en-US": "• Only use the “Opened” automation? Foldly now also counts the fold that came before each opening.\n• Small fixes and improvements.",
        "fr-FR": "• Tu n'utilises que l'automatisation « Ouvert » ? Foldly compte maintenant aussi le pli qui précède chaque ouverture.\n• Petites corrections et améliorations.",
        "de-DE": "• Du nutzt nur die Automation „Geöffnet“? Foldly zählt jetzt auch das Zuklappen vor jedem Öffnen.\n• Kleine Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• ¿Solo usas la automatización «Abierto»? Foldly ahora también cuenta el cierre anterior a cada apertura.\n• Pequeñas correcciones y mejoras.",
        "ja": "• 「開いたとき」のオートメーションだけでも、開く前の折りたたみを数えるようになりました。\n• 細かな修正と改善。",
        "ko": "• ‘열렸을 때’ 자동화만 사용해도 이제 열기 전의 접기를 함께 셉니다.\n• 작은 수정 및 개선.",
        "zh-Hans": "• 只用“打开时”自动化？Foldly 现在也会统计每次打开前的那次合上。\n• 小问题修复和改进。",
        "it": "• Usi solo l'automazione “Aperto”? Ora Foldly conta anche la chiusura prima di ogni apertura. Grazie Marco!\n• Piccole correzioni e miglioramenti.",
        "pt-BR": "• Usa só a automação “Aberto”? Agora o Foldly também conta o fechamento antes de cada abertura.\n• Pequenas correções e melhorias.",
        "nl-NL": "• Gebruik je alleen de automatisering “Geopend”? Foldly telt nu ook het dichtklappen vóór elke keer openen.\n• Kleine verbeteringen.",
        "ru": "• Используете только автоматизацию «Открыт»? Теперь Foldly считает и закрытие перед каждым открытием.\n• Небольшие исправления и улучшения.",
    },
    "1.0.15": {
        "en-US": "• Foldly now speaks Italian, Portuguese, Dutch and Russian. Grazie Marco for the idea!\n• Small fixes and improvements.",
        "fr-FR": "• Foldly parle maintenant italien, portugais, néerlandais et russe. Grazie Marco pour l'idée !\n• Petites corrections et améliorations.",
        "de-DE": "• Foldly spricht jetzt Italienisch, Portugiesisch, Niederländisch und Russisch.\n• Kleine Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• Foldly ya habla italiano, portugués, neerlandés y ruso.\n• Pequeñas correcciones y mejoras.",
        "ja": "• Foldly がイタリア語、ポルトガル語、オランダ語、ロシア語に対応しました。\n• 細かな修正と改善。",
        "ko": "• Foldly가 이제 이탈리아어, 포르투갈어, 네덜란드어, 러시아어를 지원해요.\n• 작은 수정 및 개선.",
        "zh-Hans": "• Foldly 现已支持意大利语、葡萄牙语、荷兰语和俄语。\n• 小问题修复和改进。",
        "it": "• Foldly ora parla italiano! Grazie Marco per l'idea.\n• Piccole correzioni e miglioramenti.",
        "pt-BR": "• O Foldly agora fala português!\n• Pequenas correções e melhorias.",
        "nl-NL": "• Foldly spreekt nu Nederlands!\n• Kleine verbeteringen.",
        "ru": "• Foldly теперь говорит по-русски!\n• Небольшие исправления и улучшения.",
    },
    "1.0.14": {
        "en-US": "• Open all night? The whole night now counts as rest, even if you go to bed before your rest hours or get up after them (up to 3 hours before and after). Thanks for the idea!\n• Small fixes and improvements.",
        "fr-FR": "• Ouvert toute la nuit ? Toute la nuit compte maintenant comme du repos, même si tu te couches avant tes heures de repos ou te lèves après (jusqu'à 3 h avant et après). Merci pour l'idée !\n• Petites corrections et améliorations.",
        "de-DE": "• Die ganze Nacht offen? Jetzt zählt die ganze Nacht als Ruhe, auch wenn du vor deinen Ruhezeiten schlafen gehst oder danach aufstehst (bis zu 3 Stunden davor und danach). Danke für die Idee!\n• Kleine Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• ¿Abierto toda la noche? Ahora toda la noche cuenta como reposo, aunque te acuestes antes de tus horas de reposo o te levantes después (hasta 3 horas antes y después). ¡Gracias por la idea!\n• Pequeñas correcciones y mejoras.",
        "ja": "• 一晩中開いていた場合、休止時間の前に寝ても後に起きても、夜全体が休止として数えられるようになりました（前後3時間まで）。アイデアをありがとう！\n• 細かな修正と改善。",
        "ko": "• 밤새 열려 있었나요? 휴식 시간대보다 일찍 자거나 늦게 일어나도 이제 밤 전체가 휴식으로 계산돼요(앞뒤 최대 3시간). 아이디어 고마워요!\n• 작은 수정 및 개선.",
        "zh-Hans": "• 整晚都展开？现在即使你在静置时段之前睡觉或之后起床，整晚也都算作静置（前后最多各 3 小时）。感谢你的建议！\n• 小问题修复和改进。",
    },
    "1.6.2": {
        "en-US": "• MINI GOLF: the ball no longer gets stuck against a wall on the slope.\n• FIREFLY: no more fireflies in hidden areas.\n• SCHOOL: chalk digits are recognized much more reliably.\n• Small fixes and improvements.",
        "fr-FR": "• MINIGOLF : la balle ne reste plus bloquée contre un mur sur la pente.\n• LUCIOLE : plus de lucioles dans les zones cachées.\n• ÉCOLE : les chiffres écrits à la craie sont bien mieux reconnus.\n• Petites corrections et améliorations.",
        "de-DE": "• MINIGOLF: Der Ball bleibt am Hang nicht mehr an einer Wand hängen.\n• GLÜHWÜRMCHEN: keine Glühwürmchen mehr in verdeckten Bereichen.\n• SCHULE: Kreidezahlen werden viel zuverlässiger erkannt.\n• Kleine Korrekturen und Verbesserungen.",
        "es-ES": "• MINIGOLF: la bola ya no se queda atascada contra una pared en la pendiente.\n• LUCIÉRNAGA: ya no hay luciérnagas en zonas ocultas.\n• ESCUELA: las cifras escritas con tiza se reconocen mucho mejor.\n• Pequeñas correcciones y mejoras.",
        "ja": "• ミニゴルフ：坂の壁にボールが引っかからなくなりました。\n• ホタル：隠れた場所にホタルが出なくなりました。\n• 学校：チョークで書いた数字の認識が大きく向上しました。\n• 細かな修正と改善。",
        "ko": "• 미니 골프: 경사면에서 공이 벽에 끼지 않아요.\n• 반딧불이: 가려진 곳에 반딧불이가 나오지 않아요.\n• 학교: 분필로 쓴 숫자를 훨씬 정확하게 알아봐요.\n• 작은 수정 및 개선.",
        "zh-Hans": "• 迷你高尔夫：球不会再卡在斜坡的墙边。\n• 萤火虫：隐藏区域不再出现萤火虫。\n• 学校：粉笔写的数字识别更加准确。\n• 小问题修复和改进。",
    },
    "1.0.13": {
        "en-US": "• Open but not in use: set your Rest hours in Settings (23:00 to 7:00 by default). Time your Duo stays open then counts as rest, and is left out of your open time. Shortcuts for the Sleep focus are optional.\n• The App Store page now speaks more than 30 languages.\n• Small fixes and improvements.",
        "fr-FR": "• Ouvert mais pas utilisé : règle tes heures de repos dans les réglages (de 23 h à 7 h par défaut). Le temps où ton Duo reste ouvert à ces heures compte comme du repos, et Foldly montre la part de ton temps ouvert passée au repos. Des raccourcis pour le mode Repos sont facultatifs.\n• La fiche App Store parle maintenant plus de 30 langues.\n• Petites corrections et améliorations.",
        "de-DE": "• Offen, aber nicht benutzt: Lege deine Ruhezeiten in den Einstellungen fest (standardmäßig 23:00 bis 7:00 Uhr). Die Zeit, in der dein Duo dann offen bleibt, zählt als Ruhe, und Foldly zeigt, wie viel deiner offenen Zeit im Ruhemodus war. Kurzbefehle für den Schlaf-Fokus sind optional.\n• Die App-Store-Seite spricht jetzt über 30 Sprachen.\n• Kleine Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• Abierto pero sin usar: define tus horas de reposo en Ajustes (de 23:00 a 7:00 por defecto). El tiempo que tu Duo permanece abierto en ese horario cuenta como reposo, y Foldly muestra cuánto de tu tiempo abierto fue en reposo. Los atajos para el modo Sueño son opcionales.\n• La ficha de la App Store ya habla más de 30 idiomas.\n• Pequeñas correcciones y mejoras.",
        "ja": "• 開いているだけで使っていない時間：設定で休止時間を決められます（初期設定は23:00〜7:00）。その時間帯にDuoが開いている時間は休止として数え、開いている時間のうち休止中の時間が表示されます。睡眠モード用のショートカットは任意です。\n• App Storeのページが30以上の言語に対応しました。\n• 細かな修正と改善。",
        "ko": "• 열려 있지만 사용하지 않는 시간: 설정에서 휴식 시간대를 정할 수 있어요(기본 23:00~7:00). 이 시간대에 Duo가 열려 있는 시간은 휴식으로 계산하고, 열려 있던 시간 중 휴식 시간을 보여 줘요. 수면 집중 모드용 단축어는 선택 사항이에요.\n• App Store 페이지가 30개 이상의 언어를 지원해요.\n• 작은 수정 및 개선.",
        "zh-Hans": "• 展开但未使用：可在设置中设定静置时段（默认 23:00 至 7:00）。Duo 在该时段内保持展开的时间会算作静置，Foldly 会显示展开时间中有多少处于静置状态。睡眠专注模式的快捷指令为可选项。\n• App Store 页面现已支持 30 多种语言。\n• 小问题修复和改进。",
    },
    "1.0.12": {
        "en-US": "• Leaderboards are now free for everyone, with new ones: who folds the most today, this week and since day one. Share your rank!\n• Contest of the month: the winners get Foldly+ for free and pick a new feature.\n• Today, hour by hour, right on the home screen.\n• Your weekly and monthly recaps are always one tap away, and the notification opens them.",
        "fr-FR": "• Les classements sont gratuits pour tous, avec des nouveaux : qui plie le plus aujourd'hui, cette semaine et depuis le début. Partage ton rang !\n• Le concours du mois : les gagnants reçoivent Foldly+ gratuit et choisissent une nouvelle fonctionnalité.\n• Aujourd'hui, heure par heure, directement sur l'écran principal.\n• Tes bilans de la semaine et du mois sont toujours à portée de main, et la notification les ouvre.",
        "de-DE": "• Ranglisten sind jetzt für alle kostenlos, mit neuen: Wer faltet heute, diese Woche und seit Tag eins am meisten? Teile deinen Rang!\n• Wettbewerb des Monats: Die Gewinner bekommen Foldly+ gratis und wählen eine neue Funktion.\n• Heute, Stunde für Stunde, direkt auf dem Startbildschirm.\n• Deine Wochen- und Monatsrückblicke sind immer einen Tipp entfernt, und die Mitteilung öffnet sie.",
        "es-ES": "• Las clasificaciones son gratis para todos, con nuevas: quién pliega más hoy, esta semana y desde el primer día. ¡Comparte tu puesto!\n• Concurso del mes: los ganadores reciben Foldly+ gratis y eligen una nueva función.\n• Hoy, hora a hora, en la pantalla principal.\n• Tus resúmenes semanales y mensuales siempre a un toque, y la notificación los abre.",
        "ja": "• ランキングが誰でも無料に。新ランキング：今日・今週・これまででいちばん折った人。順位をシェアしよう！\n• 今月のコンテスト：優勝者は Foldly+ が無料になり、新機能を選べます。\n• 今日の1時間ごとの回数をホーム画面に表示。\n• 週間・月間まとめにいつでもすぐアクセス。通知からも開けます。",
        "ko": "• 순위가 모두에게 무료예요. 새 순위: 오늘, 이번 주, 처음부터 가장 많이 접은 사람. 내 순위를 공유하세요!\n• 이달의 대회: 우승자는 Foldly+를 무료로 받고 새 기능을 골라요.\n• 오늘 시간대별 기록을 홈 화면에서 바로.\n• 주간·월간 요약을 언제든 한 번에 열 수 있고, 알림을 누르면 바로 열려요.",
        "zh-Hans": "• 排行榜现在对所有人免费，并新增：今天、本周和至今谁折得最多。分享你的排名！\n• 本月比赛：冠军免费获得 Foldly+ 并挑选一个新功能。\n• 今天按小时的数据，直接显示在主屏幕上。\n• 每周和每月总结随时一键打开，通知也能直接打开。",
    },
    "1.0.11": {
        "en-US": "• 1,000 downloads in 3 days, thank you! To celebrate, Foldly+ is at its lowest price ever with a gift code, until November 16.\n• New setting: count each movement. Opening and closing then count as 2 instead of 1. Your history, widgets and watch follow too.\n• Importing your history works with Scriptable files as they are, no need to convert them first.\n• When a day was counted both by Foldly and by your old tool, Foldly now keeps the higher count, today included, so no fold gets lost.\n• Small fixes and improvements.",
        "fr-FR": "• 1 000 téléchargements en 3 jours, merci ! Pour fêter ça, Foldly+ est à son prix le plus bas avec un code cadeau, jusqu'au 16 novembre.\n• Nouveau réglage : compter chaque mouvement. Ouvrir puis fermer compte alors pour 2 au lieu de 1. L'historique, les widgets et la montre suivent aussi.\n• L'import de ton historique lit directement les fichiers Scriptable, plus besoin de les convertir.\n• Quand un jour a été compté à la fois par Foldly et par ton ancien outil, Foldly garde le plus grand des deux nombres, aujourd'hui compris : aucun pli n'est perdu.\n• Petites corrections et améliorations.",
        "de-DE": "• 1.000 Downloads in 3 Tagen, danke! Zur Feier gibt es Foldly+ mit einem Geschenkcode so günstig wie nie, bis zum 16. November.\n• Neue Einstellung: jede Bewegung zählen. Öffnen und Schließen zählen dann als 2 statt 1. Verlauf, Widgets und Uhr passen sich an.\n• Der Import deines Verlaufs liest Scriptable-Dateien direkt, ohne Umwandeln.\n• Wenn ein Tag sowohl von Foldly als auch von deinem alten Tool gezählt wurde, behält Foldly die höhere Zahl, auch für heute: Kein Zuklappen geht verloren.\n• Kleine Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• ¡1000 descargas en 3 días, gracias! Para celebrarlo, Foldly+ está a su precio más bajo con un código de regalo, hasta el 16 de noviembre.\n• Nuevo ajuste: contar cada movimiento. Abrir y cerrar cuentan entonces como 2 en lugar de 1. El historial, los widgets y el reloj también.\n• La importación de tu historial lee directamente los archivos de Scriptable, sin convertirlos antes.\n• Si un día lo contaron tanto Foldly como tu herramienta anterior, Foldly conserva la cifra más alta, también la de hoy: no se pierde ningún pliegue.\n• Pequeñas correcciones y mejoras.",
        "ja": "• 3日間で1,000ダウンロード、ありがとう！お祝いに、ギフトコードで Foldly+ が過去最安値に（11月16日まで）。\n• 新しい設定：動きごとに数える。開いて閉じると1回ではなく2回に。履歴、ウィジェット、Apple Watchも同じ数え方に。\n• 履歴の読み込みがScriptableのファイルにそのまま対応。変換は不要です。\n• Foldlyと以前のツールの両方で記録された日は、多い方の数を残します（今日も含む）。折りたたみの記録が失われません。\n• 細かな修正と改善。",
        "ko": "• 3일 만에 1,000 다운로드, 고마워요! 기념으로 11월 16일까지 선물 코드로 Foldly+를 역대 최저가에 드려요.\n• 새 설정: 동작마다 세기. 열고 닫으면 1회가 아니라 2회로 셉니다. 기록, 위젯, 워치도 함께 바뀌어요.\n• 기록 가져오기가 Scriptable 파일을 그대로 읽어요. 따로 변환할 필요가 없어요.\n• Foldly와 이전 도구가 모두 센 날은 두 숫자 중 큰 쪽을 남겨요(오늘 포함). 접은 횟수가 사라지지 않아요.\n• 작은 수정 및 개선.",
        "zh-Hans": "• 3 天 1,000 次下载，谢谢你！为了庆祝，使用礼物代码即可以史上最低价获得 Foldly+，至 11 月 16 日。\n• 新设置：每个动作都计数。打开再合上将算作 2 次而不是 1 次。历史、小组件和手表也会同步。\n• 导入历史记录可直接读取 Scriptable 文件，无需先转换。\n• 如果某一天 Foldly 和你之前的工具都有记录，Foldly 会保留较大的数字（包括今天），不会漏掉任何一次折叠。\n• 小问题修复和改进。",
    },
    "1.0.10": {
        "en-US": "• Importing your history works with Scriptable files as they are, no need to convert them first.\n• When a day was counted both by Foldly and by your old tool, Foldly now keeps the higher count, today included, so no fold gets lost.\n• Small fixes and improvements.",
        "fr-FR": "• L'import de ton historique lit directement les fichiers Scriptable, plus besoin de les convertir.\n• Quand un jour a été compté à la fois par Foldly et par ton ancien outil, Foldly garde le plus grand des deux nombres, aujourd'hui compris : aucun pli n'est perdu.\n• Petites corrections et améliorations.",
        "de-DE": "• Der Import deines Verlaufs liest Scriptable-Dateien direkt, ohne Umwandeln.\n• Wenn ein Tag sowohl von Foldly als auch von deinem alten Tool gezählt wurde, behält Foldly die höhere Zahl, auch für heute: Kein Zuklappen geht verloren.\n• Kleine Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• La importación de tu historial lee directamente los archivos de Scriptable, sin convertirlos antes.\n• Si un día lo contaron tanto Foldly como tu herramienta anterior, Foldly conserva la cifra más alta, también la de hoy: no se pierde ningún pliegue.\n• Pequeñas correcciones y mejoras.",
        "ja": "• 履歴の読み込みがScriptableのファイルにそのまま対応。変換は不要です。\n• Foldlyと以前のツールの両方で記録された日は、多い方の数を残します（今日も含む）。折りたたみの記録が失われません。\n• 細かな修正と改善。",
        "ko": "• 기록 가져오기가 Scriptable 파일을 그대로 읽어요. 따로 변환할 필요가 없어요.\n• Foldly와 이전 도구가 모두 센 날은 두 숫자 중 큰 쪽을 남겨요(오늘 포함). 접은 횟수가 사라지지 않아요.\n• 작은 수정 및 개선.",
        "zh-Hans": "• 导入历史记录可直接读取 Scriptable 文件，无需先转换。\n• 如果某一天 Foldly 和你之前的工具都有记录，Foldly 会保留较大的数字（包括今天），不会漏掉任何一次折叠。\n• 小问题修复和改进。",
    },
    "1.3": {
        "en-US": "• New game: CASCADE! A pixel-art coin pusher made for the Duo folded into an L: coins rain down the standing half, bounce off the pins and land on the flat board, where the pusher shoves them off the edge. Upgrade your machine, aim for the pink target, find the diamond, and fold-unfold the Duo to shake the board.\n• Small fixes and improvements.",
        "fr-FR": "• Nouveau jeu : CASCADE ! Une machine à pièces en pixel art, faite pour le Duo plié en L : les pièces pleuvent sur la moitié debout, rebondissent sur les clous et tombent sur le plateau à plat, où le poussoir les fait tomber du bord. Améliore ta machine, vise la cible rose, trouve le diamant, et plie-déplie le Duo pour secouer le plateau.\n• Petites corrections et améliorations.",
        "de-DE": "• Neues Spiel: CASCADE! Ein Münzschieber in Pixel-Art für den Duo im L-Modus: Münzen regnen über die stehende Hälfte, prallen an den Stiften ab und landen auf dem flachen Brett, wo der Schieber sie über die Kante schiebt. Verbessere deinen Automaten, triff das pinke Ziel, finde den Diamanten und klappe den Duo zu und auf, um das Brett zu rütteln.\n• Kleine Fehlerbehebungen und Verbesserungen.",
        "es-ES": "• ¡Nuevo juego: CASCADA! Una máquina de monedas en pixel art pensada para el Duo plegado en L: las monedas caen por la mitad de pie, rebotan en los clavos y aterrizan en el tablero plano, donde el empujador las tira por el borde. Mejora tu máquina, apunta a la diana rosa, encuentra el diamante y pliega y despliega el Duo para sacudir el tablero.\n• Pequeñas correcciones y mejoras.",
        "ja": "• 新ゲーム「カスケード」！L字に折ったDuoのためのピクセルアートのコインプッシャー。立てた側をコインが落ち、ピンで跳ねて平らな台へ。プッシャーで端から押し出そう。マシンを強化し、ピンクのターゲットを狙い、ダイヤを見つけ、Duoを折って戻すと台が揺れます。\n• 細かな修正と改善。",
        "ko": "• 새 게임: 캐스케이드! L자로 접은 Duo를 위한 픽셀 아트 코인 푸셔. 코인이 세운 쪽으로 쏟아져 핀에 튕기고, 평평한 판에 떨어지면 푸셔가 가장자리로 밀어내요. 머신을 업그레이드하고, 분홍 타깃을 노리고, 다이아몬드를 찾고, Duo를 접었다 펴서 판을 흔드세요.\n• 작은 수정 및 개선.",
        "zh-Hans": "• 新游戏：瀑布！专为折成 L 形的 Duo 打造的像素风推币机：硬币从竖起的一半落下，在钉子上弹跳，落到平放的平台上，推板把它们推下边缘。升级你的机器，瞄准粉色目标，找到钻石，快速折叠再展开 Duo 来摇晃平台。\n• 小问题修复和改进。",
    },
    "1.6.1": {
        "en-US": "• The App Store page now speaks more than 30 languages.\n• Small fixes and improvements.",
        "fr-FR": "• La fiche App Store parle maintenant plus de 30 langues.\n• Petites corrections et améliorations.",
        "de-DE": "• Die App-Store-Seite gibt es jetzt in über 30 Sprachen.\n• Kleine Korrekturen und Verbesserungen.",
        "es-ES": "• La ficha del App Store ya está en más de 30 idiomas.\n• Pequeñas correcciones y mejoras.",
        "ja": "• App Storeのページが30以上の言語に対応しました。\n• 細かな修正と改善。",
        "ko": "• App Store 페이지가 이제 30개 이상의 언어로 제공돼요.\n• 작은 수정 및 개선.",
        "zh-Hans": "• App Store 页面现已支持 30 多种语言。\n• 小问题修复和改进。",
    },
    "1.6": {
        "en-US": "• FISHING: fold the Duo into an L, the hinge is the waterline. Cast with a flick of the hinge, strike when it bites, then reel by folding gently. 15 catches to find.\n• MINI GOLF: 9 holes, solo or with two. Fold the Duo and the top half becomes a slope: the ball rolls toward the hinge.\n• COMET: a pixel shoot 'em up across both screens. Fold halfway to drop a bomb.\n• Translation fixes in German, Spanish, Japanese, Korean and Chinese.\n• Try any locked game for free once, and a new free game of the day, every day.\n• Dark mode for the home screen and menus (Settings: Auto, Light or Dark).\n• Leaderboards with Game Center: COMET, MINI GOLF, MINESWEEPER, FISHING and more.\n• CASCADE: fixed a bug that gave endless coins.",
        "fr-FR": "• PÊCHE : Duo plié en L, la charnière est la ligne de l'eau. Lance d'un coup de charnière, ferre quand ça mord, puis mouline en pliant doucement. 15 prises à trouver.\n• MINIGOLF : 9 trous, seul ou à deux. Plie le Duo : la moitié du haut devient une pente et la balle roule vers la charnière.\n• COMÈTE : un shoot'em up pixel sur les deux écrans. Plie à moitié pour lâcher une bombe.\n• Corrections de traduction en allemand, espagnol, japonais, coréen et chinois.\n• Essaie gratuitement chaque jeu fermé une fois, et un nouveau jeu du jour gratuit, tous les jours.\n• Mode sombre pour l'accueil et les menus (Réglages : Auto, Clair ou Sombre).\n• Classements Game Center : COMÈTE, MINIGOLF, DÉMINEUR, PÊCHE et d'autres.\n• CASCADE : correction d'un bug qui donnait des pièces à l'infini.",
        "de-DE": "• ANGELN: Klapp den Duo zum L, das Scharnier ist die Wasserlinie. Wirf mit einem Scharnier-Schwung, schlag an, wenn es beißt, und kurble durch sanftes Klappen. 15 Fänge zu entdecken.\n• MINIGOLF: 9 Löcher, allein oder zu zweit. Klapp den Duo und die obere Hälfte wird zum Hang: Der Ball rollt zum Scharnier.\n• KOMET: ein Pixel-Shoot-'em-up über beide Bildschirme. Halb zuklappen für eine Bombe.\n• Übersetzungen korrigiert.\n• Teste jedes gesperrte Spiel einmal gratis, und jeden Tag ein neues Gratis-Spiel des Tages.\n• Dunkelmodus für Startseite und Menüs (Einstellungen: Auto, Hell oder Dunkel).\n• Bestenlisten mit Game Center: KOMET, MINIGOLF, MINENSUCHE, ANGELN und mehr.\n• CASCADE: Fehler mit endlosen Münzen behoben.",
        "es-ES": "• PESCA: pliega el Duo en L, la bisagra es la línea del agua. Lanza con un golpe de bisagra, tira cuando piquen y recoge plegando suave. 15 capturas por descubrir.\n• MINIGOLF: 9 hoyos, solo o a dos. Pliega el Duo y la mitad de arriba se vuelve una cuesta: la bola rueda hacia la bisagra.\n• COMETA: un matamarcianos pixel en las dos pantallas. Pliega a medias para soltar una bomba.\n• Correcciones de traducción.\n• Prueba gratis una vez cada juego bloqueado, y un nuevo juego del día gratis, cada día.\n• Modo oscuro para el inicio y los menús (Ajustes: Auto, Claro u Oscuro).\n• Clasificaciones con Game Center: COMETA, MINIGOLF, BUSCAMINAS, PESCA y más.\n• CASCADE: corregido un fallo que daba monedas infinitas.",
        "ja": "• つり：DuoをL字に折ると、ヒンジが水面に。ヒンジをクイッと動かして投げ、アタリでアワセて、ゆっくり開閉して巻こう。全15種。\n• ミニゴルフ：9ホール、1人でも2人でも。Duoを折ると上半分が坂になり、ボールがヒンジへ転がる。\n• コメット：2画面を使ったドット絵シューティング。半分折ってボム。\n• 翻訳を修正しました。\n• ロック中のゲームを1回無料でお試し。毎日「今日のゲーム」が無料に。\n• ホームとメニューにダークモード（設定：自動・ライト・ダーク）。\n• Game Centerのランキング：コメット、ミニゴルフ、マインスイーパー、つりなど。\n• CASCADE：コインが無限に出る不具合を修正。",
        "ko": "• 낚시: Duo를 L자로 접으면 힌지가 수면이에요. 힌지를 휙 움직여 던지고, 입질이 오면 챔질, 천천히 접었다 펴서 감아요. 15종을 찾아요.\n• 미니 골프: 9홀, 혼자 또는 둘이서. Duo를 접으면 위쪽 절반이 경사가 되어 공이 힌지 쪽으로 굴러요.\n• 혜성: 두 화면을 쓰는 픽셀 슈팅 게임. 반쯤 접으면 폭탄!\n• 번역을 고쳤어요.\n• 잠긴 게임을 한 번씩 무료로 체험하고, 매일 새로운 오늘의 게임을 무료로.\n• 홈과 메뉴에 다크 모드 (설정: 자동, 라이트, 다크).\n• Game Center 순위표: 혜성, 미니 골프, 지뢰찾기, 낚시 등.\n• CASCADE: 코인이 끝없이 나오던 버그 수정.",
        "zh-Hans": "• 钓鱼：把 Duo 折成 L 形，铰链就是水面。动一下铰链抛竿，咬钩时提竿，再轻轻开合收线。共 15 种待发现。\n• 迷你高尔夫：9 个洞，单人或双人。折起 Duo，上半部分变成斜坡，球会滚向铰链。\n• 彗星：横跨两块屏幕的像素射击游戏。折到一半投下炸弹。\n• 修正了翻译。\n• 每个未解锁的游戏都能免费试玩一次，每天还有一个免费的今日游戏。\n• 首页和菜单支持深色模式（设置：自动、浅色或深色）。\n• Game Center 排行榜：彗星、迷你高尔夫、扫雷、钓鱼等。\n• CASCADE：修复了金币无限产生的问题。",
    },
    "1.5": {
        "en-US": "• FISHING: fold the Duo into an L, the hinge is the waterline. Cast with a flick of the hinge, strike when it bites, then reel by folding gently. 15 catches to find.\n• MINI GOLF: 9 holes, solo or with two. Fold the Duo and the top half becomes a slope: the ball rolls toward the hinge.\n• COMET: a pixel shoot 'em up across both screens. Fold halfway to drop a bomb.\n• Translation fixes in German, Spanish, Japanese, Korean and Chinese.\n• Try any locked game for free once, and a new free game of the day, every day.",
        "fr-FR": "• PÊCHE : Duo plié en L, la charnière est la ligne de l'eau. Lance d'un coup de charnière, ferre quand ça mord, puis mouline en pliant doucement. 15 prises à trouver.\n• MINIGOLF : 9 trous, seul ou à deux. Plie le Duo : la moitié du haut devient une pente et la balle roule vers la charnière.\n• COMÈTE : un shoot'em up pixel sur les deux écrans. Plie à moitié pour lâcher une bombe.\n• Corrections de traduction en allemand, espagnol, japonais, coréen et chinois.\n• Essaie gratuitement chaque jeu fermé une fois, et un nouveau jeu du jour gratuit, tous les jours.",
        "de-DE": "• ANGELN: Klapp den Duo zum L, das Scharnier ist die Wasserlinie. Wirf mit einem Scharnier-Schwung, schlag an, wenn es beißt, und kurble durch sanftes Klappen. 15 Fänge zu entdecken.\n• MINIGOLF: 9 Löcher, allein oder zu zweit. Klapp den Duo und die obere Hälfte wird zum Hang: Der Ball rollt zum Scharnier.\n• KOMET: ein Pixel-Shoot-'em-up über beide Bildschirme. Halb zuklappen für eine Bombe.\n• Übersetzungen korrigiert.\n• Teste jedes gesperrte Spiel einmal gratis, und jeden Tag ein neues Gratis-Spiel des Tages.",
        "es-ES": "• PESCA: pliega el Duo en L, la bisagra es la línea del agua. Lanza con un golpe de bisagra, tira cuando piquen y recoge plegando suave. 15 capturas por descubrir.\n• MINIGOLF: 9 hoyos, solo o a dos. Pliega el Duo y la mitad de arriba se vuelve una cuesta: la bola rueda hacia la bisagra.\n• COMETA: un matamarcianos pixel en las dos pantallas. Pliega a medias para soltar una bomba.\n• Correcciones de traducción.\n• Prueba gratis una vez cada juego bloqueado, y un nuevo juego del día gratis, cada día.",
        "ja": "• つり：DuoをL字に折ると、ヒンジが水面に。ヒンジをクイッと動かして投げ、アタリでアワセて、ゆっくり開閉して巻こう。全15種。\n• ミニゴルフ：9ホール、1人でも2人でも。Duoを折ると上半分が坂になり、ボールがヒンジへ転がる。\n• コメット：2画面を使ったドット絵シューティング。半分折ってボム。\n• 翻訳を修正しました。\n• ロック中のゲームを1回無料でお試し。毎日「今日のゲーム」が無料に。",
        "ko": "• 낚시: Duo를 L자로 접으면 힌지가 수면이에요. 힌지를 휙 움직여 던지고, 입질이 오면 챔질, 천천히 접었다 펴서 감아요. 15종을 찾아요.\n• 미니 골프: 9홀, 혼자 또는 둘이서. Duo를 접으면 위쪽 절반이 경사가 되어 공이 힌지 쪽으로 굴러요.\n• 혜성: 두 화면을 쓰는 픽셀 슈팅 게임. 반쯤 접으면 폭탄!\n• 번역을 고쳤어요.\n• 잠긴 게임을 한 번씩 무료로 체험하고, 매일 새로운 오늘의 게임을 무료로.",
        "zh-Hans": "• 钓鱼：把 Duo 折成 L 形，铰链就是水面。动一下铰链抛竿，咬钩时提竿，再轻轻开合收线。共 15 种待发现。\n• 迷你高尔夫：9 个洞，单人或双人。折起 Duo，上半部分变成斜坡，球会滚向铰链。\n• 彗星：横跨两块屏幕的像素射击游戏。折到一半投下炸弹。\n• 修正了翻译。\n• 每个未解锁的游戏都能免费试玩一次，每天还有一个免费的今日游戏。",
    },
    "1.4": {
        "en-US": "• 4 new games!\n• CASCADE: a pixel-art coin pusher made for the Duo folded into an L. Coins rain down, the pusher shoves them off the edge. Upgrade your machine and fold-unfold the Duo to shake the board.\n• SEA BATTLE: sink the other fleet. Two players: close the Duo and pass it, the fold hides your grid. Or play the computer.\n• DOTS & BOXES: face to face with the Duo open flat. Close a box, it takes your color and initial.\n• MINES: the classic, with three grid sizes. Fold the Duo a little to place flags.",
        "fr-FR": "• 4 nouveaux jeux !\n• CASCADE : une machine à pièces en pixel art, faite pour le Duo plié en L. Les pièces pleuvent, le poussoir les fait tomber. Améliore ta machine et plie-déplie le Duo pour secouer le plateau.\n• BATAILLE NAVALE : coule la flotte d'en face. À deux : ferme le Duo et passe-le, le pli cache ta grille. Ou contre l'ordinateur.\n• CARRÉS : face à face, Duo ouvert à plat. Ferme un carré, il prend ta couleur et ton initiale.\n• DÉMINEUR : le classique, en trois tailles. Plie un peu le Duo pour poser des drapeaux.",
        "de-DE": "• 4 neue Spiele!\n• CASCADE: ein Münzschieber in Pixel-Art für den Duo im L-Modus. Münzen regnen, der Schieber schiebt sie über die Kante. Verbessere deinen Automaten und klappe den Duo zu und auf, um das Brett zu rütteln.\n• SCHIFFE VERSENKEN: Versenke die gegnerische Flotte. Zu zweit: Duo zuklappen und weitergeben, der Knick versteckt dein Feld. Oder gegen den Computer.\n• KÄSTCHEN: Gesicht an Gesicht, Duo flach. Schließ ein Kästchen, es bekommt deine Farbe und deinen Buchstaben.\n• MINENSUCHE: der Klassiker in drei Größen. Klappe den Duo etwas zu, um Flaggen zu setzen.",
        "es-ES": "• ¡4 juegos nuevos!\n• CASCADA: una máquina de monedas en pixel art para el Duo plegado en L. Llueven monedas y el empujador las tira por el borde. Mejora tu máquina y pliega y despliega el Duo para sacudir el tablero.\n• HUNDIR LA FLOTA: hunde la flota rival. A dos: cierra el Duo y pásalo, el pliegue esconde tu tablero. O contra el ordenador.\n• CUADRADOS: cara a cara con el Duo abierto en plano. Cierra un cuadrado y se lleva tu color y tu inicial.\n• BUSCAMINAS: el clásico en tres tamaños. Pliega un poco el Duo para poner banderas.",
        "ja": "• 新しいゲームが4つ！\n• カスケード：L字に折ったDuoのためのピクセルアートのコインプッシャー。マシンを強化し、Duoを折って戻すと台が揺れます。\n• 海戦：相手の艦隊を沈めよう。2人ならDuoを閉じて渡すと、折り目がグリッドを隠します。コンピュータとも対戦できます。\n• ドット＆ボックス：Duoを平らに開いて向かい合って。箱を閉じると色とイニシャルが入ります。\n• マインスイーパ：定番を3サイズで。Duoを少し折ると旗を置けます。",
        "ko": "• 새 게임 4개!\n• 캐스케이드: L자로 접은 Duo를 위한 픽셀 아트 코인 푸셔. 머신을 업그레이드하고 Duo를 접었다 펴서 판을 흔드세요.\n• 해전: 상대 함대를 침몰시키세요. 2인: Duo를 닫아 건네면 접힘이 판을 숨겨요. 컴퓨터와도 대결.\n• 점과 상자: Duo를 평평하게 펼치고 마주 보고. 상자를 닫으면 내 색과 이니셜이 들어가요.\n• 지뢰 찾기: 클래식을 세 가지 크기로. Duo를 살짝 접으면 깃발을 꽂아요.",
        "zh-Hans": "• 4 款新游戏！\n• 瀑布：专为折成 L 形的 Duo 打造的像素风推币机。升级机器，折叠再展开 Duo 摇晃平台。\n• 海战：击沉对方舰队。双人：合上 Duo 递给对方，折叠藏住你的棋盘。也可以和电脑对战。\n• 点格棋：Duo 平放面对面。围成格子就填上你的颜色和首字母。\n• 扫雷：经典玩法，三种尺寸。把 Duo 稍微折起就能插旗。",
    },
}
NEW_VERSION = os.environ.get("NEW_VERSION", "").strip()
if NEW_VERSION:
    existing = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&filter[versionString]={NEW_VERSION}").get("data", [])
    if existing:
        print(f"ok     version {NEW_VERSION} déjà créée ({existing[0]['attributes'].get('appStoreState')})")
        new_vid = existing[0]["id"]
    else:
        # Une app jamais publiée garde sa première version modifiable : on la renomme plutôt que d'en créer une autre.
        all_v = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])
        never_live = not any(x["attributes"].get("appStoreState") in ("READY_FOR_SALE", "READY_FOR_DISTRIBUTION") for x in all_v)
        editable_v = [x for x in all_v if x["attributes"].get("appStoreState") in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")]
        # 1.0.6 retirée puis remplacée par 1.0.7 : on renomme aussi la version modifiable plutôt que d'en créer une autre.
        if editable_v:
            ev = editable_v[0]
            r = step(f"version {ev['attributes']['versionString']} renommée en {NEW_VERSION}", call("PATCH", f"/v1/appStoreVersions/{ev['id']}",
                     {"data": {"type": "appStoreVersions", "id": ev["id"], "attributes": {"versionString": NEW_VERSION}}}))
            new_vid = ev["id"]
        else:
            r = step(f"version {NEW_VERSION} créée", call("POST", "/v1/appStoreVersions", {"data": {"type": "appStoreVersions",
                     "attributes": {"platform": "IOS", "versionString": NEW_VERSION, "releaseType": "MANUAL" if BUNDLE == "com.padelup.clapet" and NEW_VERSION not in ("1.0.4", "1.0.5", "1.0.6", "1.0.7", "1.0.8", "1.0.9", "1.0.10", "1.0.11", "1.0.12", "1.0.13", "1.0.14", "1.0.15", "1.0.16", "1.0.17", "1.0.21", "1.0.22", "1.0.23", "1.0.24", "1.0.25", "1.0.26", "1.0.27", "1.0.28", "1.0.29", "1.0.30", "1.0.31", "1.0.32", "1.0.33", "1.0.34", "1.0.35", "1.0.36", "1.0.37", "1.0.38", "1.0.39", "1.0.40", "1.0.41", "1.0.42", "1.6", "1.6.1", "1.6.2") else "AFTER_APPROVAL"},
                     "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
            new_vid = r.get("data", {}).get("id")
    # Les numéros de version se recoupent entre les apps : chaque app a ses propres notes quand il le faut.
    notes = (APP_NOTES.get(BUNDLE, {}).get(NEW_VERSION) if BUNDLE in APP_NOTES else RELEASE_NOTES.get(NEW_VERSION)) or {}
    if new_vid and notes:
        for l in call("GET", f"/v1/appStoreVersions/{new_vid}/appStoreVersionLocalizations").get("data", []):
            loc = l["attributes"]["locale"]
            # Apple exige « Nouveautés » dans chaque langue d'une mise à jour : langue proche, sinon l'anglais.
            text = (notes.get(loc) or notes.get({"fr": "fr-FR", "es": "es-ES", "de": "de-DE", "pt": "en-US",
                    "zh": "zh-Hans"}.get(loc.split("-")[0], "")) or notes.get("en-US"))
            if text:
                step(f"nouveautés {l['attributes']['locale']}", call("PATCH", f"/v1/appStoreVersionLocalizations/{l['id']}", {"data": {
                     "type": "appStoreVersionLocalizations", "id": l["id"], "attributes": {"whatsNew": text}}}),
                     tolerate=("cannot be edited at this time",))  # première version d'une app : pas de « Nouveautés »

# ---------------------------------------------------------------- version 1.0
versions = call("GET", f"/v1/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=10").get("data", [])
version = next((v for v in versions if v["attributes"].get("appStoreState") in
                ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")), None)
if not version:
    print("aucune version modifiable :", [(v["attributes"].get("versionString"), v["attributes"].get("appStoreState")) for v in versions])
    ready = next((v for v in versions if v["attributes"].get("appStoreState") == "READY_FOR_REVIEW"), None)
    if ready and SUBMIT:
        # La version est déjà dans une demande de vérification pas encore envoyée : on l'envoie.
        subs = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[state]=READY_FOR_REVIEW,UNRESOLVED_ISSUES").get("data", [])
        print("demandes ouvertes :", [(x["id"], x["attributes"].get("state")) for x in subs])
        for sub in subs:
            items = call("GET", f"/v1/reviewSubmissions/{sub['id']}/items").get("data", [])
            print("  éléments :", len(items))
            if items:
                step("ENVOI À LA VÉRIFICATION D'APPLE", call("PATCH", f"/v1/reviewSubmissions/{sub['id']}", {"data": {
                     "type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}}))
                break
        v = call("GET", f"/v1/appStoreVersions/{ready['id']}").get("data", {}).get("attributes", {})
        print("état de la version :", v.get("appStoreState"))
        print("\nENVOYÉ" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
    sys.exit(0 if not problems else 1)
vid = version["id"]
print("VERSION", version["attributes"].get("versionString"), version["attributes"].get("appStoreState"))

origamo = call("GET", "/v1/apps?filter[bundleId]=" + os.environ.get("ORIGAMO_BUNDLE_ID", "")).get("data", [])
owner = "PadelUp"
if origamo:
    for v in call("GET", f"/v1/apps/{origamo[0]['id']}/appStoreVersions?limit=5").get("data", []):
        c = v["attributes"].get("copyright")
        if c:
            owner = c.split(" ", 1)[1] if c[:4].isdigit() and " " in c else c
            break
step(f"copyright « 2026 {owner} » et sortie dès l'accord d'Apple", call("PATCH", f"/v1/appStoreVersions/{vid}", {"data": {
    "type": "appStoreVersions", "id": vid, "attributes": {"copyright": f"2026 {owner}", "releaseType": "MANUAL" if NEW_VERSION and BUNDLE == "com.padelup.clapet" and NEW_VERSION not in ("1.0.4", "1.0.5", "1.0.6", "1.0.7", "1.0.8", "1.0.9", "1.0.10", "1.0.11", "1.0.12", "1.0.13", "1.0.14", "1.0.15", "1.0.16", "1.0.17", "1.0.21", "1.0.22", "1.0.23", "1.0.24", "1.0.25", "1.0.26", "1.0.27", "1.0.28", "1.0.29", "1.0.30", "1.0.31", "1.0.32", "1.0.33", "1.0.34", "1.0.35", "1.0.36", "1.0.37", "1.0.38", "1.0.39", "1.0.40", "1.0.41", "1.0.42", "1.6", "1.6.1", "1.6.2") else "AFTER_APPROVAL"}}}))

# Coordonnées pour la vérification : celles déjà données pour la bêta
contact = call("GET", f"/v1/apps/{app_id}/betaAppReviewDetail").get("data", {}).get("attributes", {})
if not contact.get("contactFirstName"):
    # Nouvelle app sans bêta publique : on reprend les coordonnées de Foldly.
    other = call("GET", "/v1/apps?filter[bundleId]=com.padelup.clapet").get("data", [])
    if other:
        contact = call("GET", f"/v1/apps/{other[0]['id']}/betaAppReviewDetail").get("data", {}).get("attributes", {})
attrs = {k: contact.get(k) for k in ("contactFirstName", "contactLastName", "contactPhone", "contactEmail") if contact.get(k)}
attrs.update({"notes": REVIEW_NOTES, "demoAccountRequired": False})
detail = call("GET", f"/v1/appStoreVersions/{vid}/appStoreReviewDetail").get("data")
if detail:
    step("coordonnées et notes pour la vérification", call("PATCH", f"/v1/appStoreReviewDetails/{detail['id']}",
         {"data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": attrs}}))
else:
    step("coordonnées et notes pour la vérification", call("POST", "/v1/appStoreReviewDetails", {"data": {
        "type": "appStoreReviewDetails", "attributes": attrs,
        "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}))

# URL d'assistance et de confidentialité
if SITE:
    for path in ("fr/", "en/", "fr/privacy.html", "en/privacy.html"):
        try:
            code = urllib.request.urlopen(f"{SITE}/{path}", timeout=20).getcode()
        except Exception as e:
            code = str(e)
        print(f"       {SITE}/{path} -> {code}")
        if code != 200:
            problems.append(f"page {path}")
    _site_ok = {}

    def site_lang(locale):
        """La langue du site pour cette langue de fiche (l'anglais si le site n'a pas cette langue)."""
        lang = LOCALES.get(locale, "en")
        if lang not in _site_ok:
            try:
                _site_ok[lang] = urllib.request.urlopen(f"{SITE}/{lang}/privacy.html", timeout=20).getcode() == 200
            except Exception:
                _site_ok[lang] = False
        return lang if _site_ok[lang] else "en"

    for l in call("GET", f"/v1/appInfos/{info_id}/appInfoLocalizations").get("data", []):
        lang = site_lang(l["attributes"]["locale"])
        step(f"confidentialité {l['attributes']['locale']}", call("PATCH", f"/v1/appInfoLocalizations/{l['id']}", {"data": {
            "type": "appInfoLocalizations", "id": l["id"], "attributes": {"privacyPolicyUrl": f"{SITE}/{lang}/privacy.html"}}}))
    for l in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations").get("data", []):
        lang = site_lang(l["attributes"]["locale"])
        step(f"assistance {l['attributes']['locale']}", call("PATCH", f"/v1/appStoreVersionLocalizations/{l['id']}", {"data": {
            "type": "appStoreVersionLocalizations", "id": l["id"], "attributes": {"supportUrl": f"{SITE}/{lang}/", "marketingUrl": f"{SITE}/{lang}/"}}}))
else:
    print("       pas encore de site (SITE_URL) : assistance et confidentialité à faire")

# Captures d'écran : iPhone 6,7" et iPhone Duo (le badge « conçu pour l'iPhone Duo » demande ces dernières)
SHOT_SETS = [(SHOT_TYPE, ""), ("APP_IPHONE_DUO", "duo-"), ("APP_WATCH_ULTRA", "watch-"), ("APP_IPAD_PRO_3GEN_129", "ipad-")]
for l in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations").get("data", []):
    loc = l["attributes"]["locale"]
    lang = LOCALES.get(loc)
    # Les autres variantes d'une langue (en-GB, fr-CA…) reprennent les captures de cette langue.
    if not lang and os.path.exists(os.path.join(SHOTS_DIR, f"{loc[:2]}-1.png")):
        lang = loc[:2]
    if not lang:
        continue
    sets = call("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get("data", [])
    for shot_type, prefix in SHOT_SETS:
        files = [os.path.join(SHOTS_DIR, f"{prefix}{lang}-{i}.png") for i in range(1, 11)]
        files = [f for f in files if os.path.exists(f)]
        if not files:
            continue
        s_ = next((x for x in sets if x["attributes"].get("screenshotDisplayType") == shot_type), None)
        if not s_:
            r = call("POST", "/v1/appScreenshotSets", {"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": shot_type},
                     "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": l["id"]}}}}})
            if "error" in r:
                step(f"jeu de captures {shot_type} {lang}", r)
                continue
            s_ = r["data"]
        existing_shots = call("GET", f"/v1/appScreenshotSets/{s_['id']}/appScreenshots").get("data", [])
        wanted = sorted(hashlib.md5(open(f, "rb").read()).hexdigest() for f in files)
        have = sorted((x["attributes"].get("sourceFileChecksum") or "") for x in existing_shots)
        if wanted == have:
            print(f"ok     {len(files)} capture(s) {l['attributes']['locale']} ({shot_type}) déjà à jour")
            continue
        for old in existing_shots:
            call("DELETE", f"/v1/appScreenshots/{old['id']}")
        ok_count = 0
        for f in files:
            data = open(f, "rb").read()
            r = call("POST", "/v1/appScreenshots", {"data": {"type": "appScreenshots",
                     "attributes": {"fileName": os.path.basename(f), "fileSize": len(data)},
                     "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": s_["id"]}}}}})
            if "error" in r:
                step(f"capture {os.path.basename(f)}", r)
                continue
            sid = r["data"]["id"]
            for op in r["data"]["attributes"].get("uploadOperations", []):
                req = urllib.request.Request(op["url"], data=data[op["offset"]:op["offset"] + op["length"]], method=op["method"],
                                             headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
                urllib.request.urlopen(req).read()
            r = call("PATCH", f"/v1/appScreenshots/{sid}", {"data": {"type": "appScreenshots", "id": sid,
                     "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(data).hexdigest()}}})
            if "error" in r:
                step(f"capture {os.path.basename(f)}", r)
            else:
                ok_count += 1
        print(f"ok     {ok_count} capture(s) {l['attributes']['locale']} ({shot_type})")

# Build
if BUILD:
    build = None
    # Le build TestFlight peut encore être en traitement chez Apple.
    for attempt in range(40):
        builds = call("GET", f"/v1/builds?filter[app]={app_id}&filter[version]={BUILD}&limit=5").get("data", [])
        states = [(b["attributes"].get("processingState"), b["attributes"].get("version")) for b in builds]
        build = next((b for b in builds if b["attributes"].get("processingState") == "VALID"), None)
        if build or any(s == "FAILED" for s, _ in states):
            break
        print(f"       build {BUILD} pas encore prêt ({states or 'introuvable'}), nouvel essai")
        time.sleep(30)
    if build:
        step(f"build {BUILD} choisi pour la version 1.0", call("PATCH", f"/v1/appStoreVersions/{vid}/relationships/build",
             {"data": {"type": "builds", "id": build["id"]}}))
    else:
        problems.append("build")
        print(f"ÉCHEC  build {BUILD} pas prêt")

# Les vidéos d'en-tête et de recherche (iOS 27), déjà dans la bibliothèque : placées sur cette version, par langue.
ASSETS_DIR = os.environ.get("ASSETS_DIR", "")
if ASSETS_DIR and os.path.isdir(ASSETS_DIR):
    import subprocess
    r = subprocess.run([sys.executable, os.path.join(HERE, "asc_assets.py")], env={**os.environ, "MODE": "place"},
                       capture_output=True, text=True)
    print("\n".join("       " + x for x in (r.stdout + r.stderr).strip().splitlines()[-12:]))

# Les captures doivent être traitées par Apple avant l'envoi
if os.environ.get("SUBMIT") == "1":
    for attempt in range(30):
        pending = 0
        for l in call("GET", f"/v1/appStoreVersions/{vid}/appStoreVersionLocalizations").get("data", []):
            for s_ in call("GET", f"/v1/appStoreVersionLocalizations/{l['id']}/appScreenshotSets").get("data", []):
                for x in call("GET", f"/v1/appScreenshotSets/{s_['id']}/appScreenshots").get("data", []):
                    st = ((x["attributes"].get("assetDeliveryState") or {}).get("state"))
                    if st not in ("COMPLETE",):
                        pending += 1
        if not pending:
            print("ok     captures traitées par Apple")
            break
        print(f"       {pending} capture(s) encore en traitement chez Apple")
        time.sleep(15)

# ---------------------------------------------------------------- envoi à Apple
if SUBMIT:
    # Sur une mise à jour d'une app déjà en ligne, la fiche (catégories, âge, confidentialité) est figée et déjà remplie.
    if NEW_VERSION:
        problems = [x for x in problems if not x.startswith(("catégories", "classification", "confidentialité", "nom "))]
    if problems:
        print("\nPAS ENVOYÉ : il reste des points à régler :", ", ".join(problems))
        sys.exit(1)
    time.sleep(20)   # le temps que les captures soient traitées
    open_subs = call("GET", f"/v1/reviewSubmissions?filter[app]={app_id}&filter[state]=READY_FOR_REVIEW").get("data", [])
    if open_subs:
        sub_id = open_subs[0]["id"]
    else:
        r = step("demande de vérification créée", call("POST", "/v1/reviewSubmissions", {"data": {"type": "reviewSubmissions",
                 "attributes": {"platform": "IOS"}, "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}}))
        if "error" in r:
            sys.exit(1)
        sub_id = r["data"]["id"]
    r_ = step("version ajoutée à la demande", call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems",
         "relationships": {"reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                           "appStoreVersion": {"data": {"type": "appStoreVersions", "id": vid}}}}}), tolerate=("already",))
    if "error" in r_ and "already" not in r_.get("detail", ""):
        # Jamais d'envoi sans la version (sinon les vidéos partent seules).
        print(r_.get("detail", "")[:4000])
        print("\nPAS ENVOYÉ : la version n'a pas pu être ajoutée")
        sys.exit(1)
    # Les vidéos d'en-tête et de recherche (iOS 27) placées sur cette version partent avec elle.
    # ASSETS_DIR=none : pas de vidéos cette fois (on retire celles déjà mises dans la demande).
    if os.environ.get("ASSETS_DIR") == "none":
        for it in call("GET", f"/v1/reviewSubmissions/{sub_id}/items?include=appAssetLibraryVideo,appStoreVersion&limit=50").get("data", []):
            rels = it.get("relationships", {})
            vid_rel = (rels.get("appAssetLibraryVideo") or {}).get("data")
            if vid_rel is None and "appAssetLibraryVideo" not in rels:
                # Relation non renvoyée : on la demande directement.
                rr = call("GET", f"/v1/reviewSubmissionItems/{it['id']}/relationships/appAssetLibraryVideo")
                vid_rel = rr.get("data") if isinstance(rr, dict) and "error" not in rr else None
            if vid_rel:
                step("ancienne vidéo d'en-tête retirée de la demande", call("DELETE", f"/v1/reviewSubmissionItems/{it['id']}"))
    for v_ in ([] if os.environ.get("ASSETS_DIR") == "none" else call("GET", f"/v1/appAssetLibraries/{app_id}/videos?limit=50").get("data", [])):
        st = str(v_["attributes"].get("state") or "")
        if "APPROVED" in st or "REVIEW" in st or "REJECTED" in st:
            continue
        step(f"vidéo d'en-tête {v_['attributes'].get('referenceName')} ajoutée à la demande", call("POST", "/v1/reviewSubmissionItems", {"data": {
             "type": "reviewSubmissionItems", "relationships": {
                 "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                 "appAssetLibraryVideo": {"data": {"type": "appAssetLibraryVideos", "id": v_["id"]}}}}}),
             tolerate=("already", "ENTITY_ERROR", "STATE_ERROR"))
    # Le premier achat intégré (Foldly+) part avec cette version.
    late_iaps = []
    late_subs = []
    for x in call("GET", f"/v1/apps/{app_id}/inAppPurchasesV2?limit=50").get("data", []):
        st = x["attributes"].get("state")
        print("       achat", x["attributes"].get("productId"), st)
        if st in ("READY_TO_SUBMIT", "DEVELOPER_ACTION_NEEDED", "REJECTED"):
            r_iap = step(f"achat {x['attributes'].get('productId')} envoyé avec la version", call("POST", "/v1/inAppPurchaseSubmissions", {"data": {
                 "type": "inAppPurchaseSubmissions", "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": x["id"]}}}}}),
                 tolerate=("already",))
            if isinstance(r_iap, dict) and "error" in r_iap and "no pending version" in r_iap.get("detail", ""):
                # Déjà ajouté à la version dans App Store Connect : il part avec la demande.
                problems.remove(f"achat {x['attributes'].get('productId')} envoyé avec la version")
                print(f"ok     achat {x['attributes'].get('productId')} déjà joint à la version")
                continue
            if isinstance(r_iap, dict) and "error" in r_iap and "FIRST_NON_CONSUMABLE" in r_iap.get("detail", ""):
                # Nouvelle app : le premier achat doit être dans la même demande que la version.
                r2 = step(f"achat {x['attributes'].get('productId')} ajouté à la demande", call("POST", "/v1/reviewSubmissionItems", {"data": {
                     "type": "reviewSubmissionItems", "relationships": {
                         "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                         "inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": x["id"]}}}}}), tolerate=("already",))
                if isinstance(r2, dict) and "error" in r2:
                    print(r2.get("detail", "")[:1500])
                    late_iaps.append(x)
                continue
            if isinstance(r_iap, dict) and "error" in r_iap and "already" not in r_iap.get("detail", ""):
                print(r_iap.get("detail", "")[:3000])
                print("\nPAS ENVOYÉ : l'achat intégré n'a pas pu partir avec la version")
                sys.exit(1)
    # Abonnements (première fois : ils partent avec la version).
    for g in call("GET", f"/v1/apps/{app_id}/subscriptionGroups?limit=20").get("data", []):
        for sx in call("GET", f"/v1/subscriptionGroups/{g['id']}/subscriptions?limit=50").get("data", []):
            st = sx["attributes"].get("state")
            print("       abonnement", sx["attributes"].get("productId"), st)
            if st in ("READY_TO_SUBMIT", "DEVELOPER_ACTION_NEEDED", "REJECTED"):
                pid = sx["attributes"].get("productId")
                # Premier abonnement de l'app : Apple le veut dans la même demande que la version.
                ri = call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                          "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub_id}},
                          "subscription": {"data": {"type": "subscriptions", "id": sx["id"]}}}}})
                print("       abonnement", pid, "dans la demande :", "oui" if "error" not in ri else "non — " + ri.get("detail", "")[:400])
                rs = call("POST", "/v1/subscriptionSubmissions", {"data": {"type": "subscriptionSubmissions",
                          "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sx["id"]}}}}})
                print("       abonnement", pid, "envoyé avec la version" if "error" not in rs else "— " + rs.get("detail", "")[:600])
                if "error" in rs and "FIRST_SUBSCRIPTION" in rs.get("detail", ""):
                    late_subs.append(sx)
    r = step("ENVOI À LA VÉRIFICATION D'APPLE", call("PATCH", f"/v1/reviewSubmissions/{sub_id}", {"data": {
         "type": "reviewSubmissions", "id": sub_id, "attributes": {"submitted": True}}}))
    # Le premier abonnement, juste après la version (même moment pour Apple).
    for sx in late_subs:
        rs = call("POST", "/v1/subscriptionSubmissions", {"data": {"type": "subscriptionSubmissions",
                  "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sx["id"]}}}}})
        print("       abonnement", sx["attributes"].get("productId"), "juste après la version :",
              "envoyé" if "error" not in rs else rs.get("detail", "")[:600])
    for sx in late_subs:
        st = call("GET", f"/v1/subscriptions/{sx['id']}").get("data", {}).get("attributes", {}).get("state")
        print("       abonnement", sx["attributes"].get("productId"), "état :", st)
        if st in ("READY_TO_SUBMIT", "DEVELOPER_ACTION_NEEDED", "REJECTED"):
            problems.append(f"abonnement {sx['attributes'].get('productId')} pas envoyé")
    # Dernier essai : les achats envoyés juste après la version (même moment pour Apple).
    for x in late_iaps:
        step(f"achat {x['attributes'].get('productId')} envoyé juste après la version", call("POST", "/v1/inAppPurchaseSubmissions", {"data": {
             "type": "inAppPurchaseSubmissions", "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": x["id"]}}}}}),
             tolerate=("already",))
    v = call("GET", f"/v1/appStoreVersions/{vid}").get("data", {}).get("attributes", {})
    print("état de la version :", v.get("appStoreState"))

print("\nPRÊT" if not problems else "\nÀ REVOIR : " + ", ".join(problems))
