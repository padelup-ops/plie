#!/usr/bin/env python3
"""Écrit le site de Subflip dans site/ : l'accueil, la confidentialité et l'assistance, en anglais et en français.

    python3 tools/site.py            # les pages et les données du calendrier
    python3 tools/site.py --assets   # aussi les polices réduites et les icônes (demande fonttools, brotli, Pillow)

Les pages sont écrites une fois pour toutes : le site se publie tel quel, sans étape de fabrication.
Le téléphone et le tas de pièces de l'accueil (site/assets/coins.js et site.js) reprennent le dessin de l'app ; les
abonnements montrés sont ceux de ses captures, et leurs logos viennent de son catalogue.
"""

import html
import re
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SITE = ROOT / "site"

# L'adresse du site une fois en ligne, sans barre finale (« https://subflip.netlify.app »). Vide : les pages ne
# portent ni adresse canonique ni image de partage.
SITE_URL = "https://subflip.netlify.app"

# Les liens des stores. Vides : la page dit « bientôt ».
APP_STORE = ""
GOOGLE_PLAY = ""

# L'adresse de contact, la même que sur les sites des autres apps du dépôt.
CONTACT = "hfreecsapple@gmail.com"

UPDATED = {"en": "December 28, 2026", "fr": "28 décembre 2026"}

# Les abonnements montrés, les mêmes que sur les captures de l'App Store (test/support.dart, richStore) : service,
# nom, prix en centimes, premier paiement, et s'il se paie à l'année.
EXAMPLES = [
    ("netflix", "Netflix", 1799, "2025-03-05", False),
    ("spotify", "Spotify", 1299, "2024-06-08", False),
    ("claude", "Claude", 2000, "2026-01-04", False),
    ("strava", "Strava", 1199, "2025-09-17", False),
    ("playstation", "PlayStation Plus", 1799, "2025-04-20", False),
    ("figma", "Figma", 1600, "2025-02-23", False),
    ("duolingo", "Duolingo", 1299, "2026-02-23", False),
    ("youtube", "YouTube Premium", 1399, "2024-11-26", False),
    ("adobe", "Adobe Creative Cloud", 2299, "2025-01-28", False),
    ("icloud", "iCloud+", 299, "2023-05-02", False),
    ("notion", "Notion", 1200, "2025-08-05", False),
    ("amazonprime", "Amazon Prime", 13900, "2025-07-09", True),
]

T = {
    "en": {
        "title": "Subflip — Your subscriptions on one calendar",
        "description": "See what’s due next and what’s left to pay this month. Every subscription you pay for, on one "
        "calendar, on iPhone.",
        "h1": "Your subscriptions<br>on one calendar",
        "lead": "See what’s due next and what’s left to pay this month.",
        "soon": "Coming soon on iPhone",
        "stage": "The Subflip screen. Each week is a thread, green up to today, and each payment is a coin on its day. "
        "The total of the month is above, the next payments below. The year shows one line per month.",
        "prev": "Previous",
        "next": "Next",
        "month": "Month",
        "year": "Year",
        "cost": "Your subscriptions cost you",
        "per": ["a year", "a month", "a day"],
        "cost_change": "Show the cost per year, per month or per day",
        "cost_alt": "The coins of the subscriptions fall and pile up under what they cost altogether.",
        "points": [
            ("What’s left this month", "One number for the month, then what you already paid and what’s still to come."),
            ("The whole year at a glance", "Pinch the calendar: twelve lines, one for each month, with every payment on "
             "its day."),
            ("What each one has cost", "Open a subscription to see its next payment, everything you paid so far and "
             "where it ranks."),
            ("Find what you already pay for", "Paste the lines of a bank statement. Subflip spots the services on your "
             "phone, and you decide what to add."),
            ("Reminders before it’s due", "A notification the same day or up to a week before, at the time you choose."),
            ("140+ services, or any name", "Pick one or type your own, with the icon and colour you like. Weekly, "
             "monthly, yearly and more."),
        ],
        "pro_h": "Free to start.<br>Pro is a one-time purchase.",
        "pro_p": [
            "Subflip is free for up to 5 subscriptions, reminders included.",
            "Subflip Pro is a one-time purchase, not a subscription. It removes the limit and adds Home Screen "
            "widgets that show what’s left to pay this month and your next payments.",
        ],
        "widget_left": "Left this month",
        "widget_alt": "The Subflip widget: what’s left to pay this month, and the next payments.",
        "private_h": "Private by design",
        "private_p": "No account, no sign-up, no ads. Everything stays on your phone.",
        "private_a": "Read the privacy policy",
        "privacy": "Privacy",
        "support": "Support",
        "marks": "Names and logos belong to their owners and only help you recognise your subscriptions. Subflip "
        "is not affiliated with any of these services.",
        "language": "Language",
    },
    "fr": {
        "title": "Subflip — Vos abonnements sur un seul calendrier",
        "description": "Voyez ce qui arrive et ce qu’il reste à payer ce mois-ci. Tous vos abonnements sur un seul "
        "calendrier, sur iPhone.",
        "h1": "Vos abonnements<br>sur un seul calendrier",
        "lead": "Voyez ce qui arrive et ce qu’il reste à payer ce mois-ci.",
        "soon": "Bientôt sur iPhone",
        "stage": "L’écran de Subflip. Chaque semaine est un fil, vert jusqu’à aujourd’hui, et chaque paiement une pièce "
        "posée sur son jour. Le total du mois est au-dessus, les prochains paiements en dessous. L’année montre une ligne "
        "par mois.",
        "prev": "Précédent",
        "next": "Suivant",
        "month": "Mois",
        "year": "Année",
        "cost": "Vos abonnements vous coûtent",
        "per": ["par an", "par mois", "par jour"],
        "cost_change": "Montrer le coût par an, par mois ou par jour",
        "cost_alt": "Les pièces des abonnements tombent et s’entassent sous ce qu’ils coûtent en tout.",
        "points": [
            ("Ce qu’il reste ce mois-ci", "Un seul chiffre pour le mois, puis ce que vous avez déjà payé et ce qui "
             "arrive encore."),
            ("Toute l’année d’un coup d’œil", "Pincez le calendrier : douze lignes, une par mois, avec chaque paiement à "
             "son jour."),
            ("Ce que chacun a déjà coûté", "Ouvrez un abonnement : son prochain paiement, tout ce que vous avez payé, et "
             "sa place parmi les autres."),
            ("Trouver ce que vous payez déjà", "Collez les lignes d’un relevé bancaire. Subflip y repère les services "
             "sur votre téléphone, et c’est vous qui choisissez."),
            ("Des rappels avant l’échéance", "Une notification le jour même ou jusqu’à une semaine avant, à l’heure que "
             "vous choisissez."),
            ("Plus de 140 services, ou le vôtre", "Choisissez-en un ou saisissez un nom, avec l’icône et la couleur que "
             "vous aimez. À la semaine, au mois, à l’année ou autrement."),
        ],
        "pro_h": "Gratuit pour commencer.<br>Pro est un achat unique.",
        "pro_p": [
            "Subflip est gratuit jusqu’à 5 abonnements, rappels compris.",
            "Subflip Pro est un achat unique, pas un abonnement. Il lève la limite et ajoute des widgets d’écran "
            "d’accueil qui montrent ce qu’il reste à payer ce mois-ci et vos prochains paiements.",
        ],
        "widget_left": "Reste ce mois-ci",
        "widget_alt": "Le widget de Subflip : ce qu’il reste à payer ce mois-ci, et les prochains paiements.",
        "private_h": "Confidentiel par construction",
        "private_p": "Pas de compte, pas d’inscription, pas de publicité. Tout reste sur votre téléphone.",
        "private_a": "Lire la politique de confidentialité",
        "privacy": "Confidentialité",
        "support": "Assistance",
        "marks": "Les noms et logos appartiennent à leurs propriétaires et servent seulement à reconnaître vos "
        "abonnements. Subflip n’est affilié à aucun de ces services.",
        "language": "Langue",
    },
}

PRIVACY = {
    "en": {
        "title": "Privacy — Subflip",
        "description": "Subflip collects nothing: no account, no analytics, no ads. Everything stays on your phone.",
        "h1": "Privacy",
        "updated": "Last updated: ",
        "sections": [
            ("In short", ["Subflip has no account, no ads, no tracking and no analytics. The app collects no data: "
                          "what you enter stays on your phone."]),
            ("What you enter", ["The names, prices, billing dates, card labels and settings you enter are stored on your phone, "
                                "in the app’s own storage. They are never sent to us or to anyone else. You can "
                                "change or delete them at any time in the app; deleting the app deletes them all.",
                                "A card label is a brand and, if you like, its last four digits, to tell your cards "
                                "apart. Subflip never asks for a full card number and cannot charge a card.",
                                "If you back up your phone with Apple’s backup service, the app’s data "
                                "is part of that backup, under your own account. We have no access to it.",
                                "You can also copy your list out of the app, from the settings. It goes to your "
                                "phone’s clipboard, and where you paste it is up to you."]),
            ("A bank statement you paste", ["To find what you already pay for, you can paste the lines of a bank "
                                            "statement. The app looks for the services it knows on your phone "
                                            "itself, sends the text nowhere and does not keep it. Only the "
                                            "subscriptions you approve are saved."]),
            ("Motion", ["On one screen, coins roll when you tilt your phone. The app reads the phone’s tilt only "
                        "while that screen is open, and does not record it."]),
            ("Writing to us", ["The feedback page prepares a message in your own email app: what you wrote, plus the "
                               "app’s version, your phone’s model and system, your language and your currency, all "
                               "shown before you send. Nothing leaves until you press send, and we use your "
                               "message only to answer you."]),
            ("Reminders", ["Payment reminders are notifications that the app schedules on your phone. No server "
                           "sends them, and nothing leaves the phone. You can turn them off in the app or in your "
                           "phone’s settings."]),
            ("Widgets", ["The Home Screen widgets read a short summary that the app keeps on the phone. It is not "
                         "shared with other apps and never leaves the device."]),
            ("Apple Watch", ["If you install the Apple Watch app, your iPhone sends your own watch the list it shows: "
                             "names, prices and billing dates. It goes from one device to the other, not through us, and "
                             "deleting the watch app deletes it."]),
            ("Purchases", ["Subflip Pro is a one-time purchase handled by the App Store. Apple "
                           "processes the payment: we receive no payment details and no information about "
                           "you. The app only learns whether the purchase is owned."]),
            ("Services and logos", ["The services you can pick are built into the app. Subflip does not connect to "
                                    "them, does not ask for their passwords and never connects to your bank."]),
            ("This website", ["This site uses no cookies, no analytics and no third-party content. Like any "
                              "website, its host processes technical data such as IP addresses to deliver the "
                              "pages."]),
            ("Changes", ["If this policy changes, the new version is published on this page with its date."]),
        ],
        "contact": "Contact",
    },
    "fr": {
        "title": "Confidentialité — Subflip",
        "description": "Subflip ne collecte rien : pas de compte, pas de mesure d’audience, pas de publicité. Tout "
        "reste sur votre téléphone.",
        "h1": "Confidentialité",
        "updated": "Dernière mise à jour : ",
        "sections": [
            ("En bref", ["Subflip n’a ni compte, ni publicité, ni pistage, ni mesure d’audience. L’app ne collecte "
                         "aucune donnée : ce que vous saisissez reste sur votre téléphone."]),
            ("Ce que vous saisissez", ["Les noms, les prix, les dates de prélèvement, les repères de carte et les réglages que vous "
                                       "saisissez sont enregistrés sur votre téléphone, dans l’espace de l’app. "
                                       "Ils ne sont jamais envoyés, ni à nous ni à personne. Vous pouvez les "
                                       "modifier ou les effacer à tout moment dans l’app ; supprimer l’app les "
                                       "efface tous.",
                                       "Un repère de carte, c’est une marque et, si vous voulez, ses quatre "
                                       "derniers chiffres, pour distinguer vos cartes. Subflip ne demande jamais un "
                                       "numéro entier et ne peut rien débiter.",
                                       "Si vous sauvegardez votre téléphone avec le service d’Apple, "
                                       "les données de l’app font partie de cette sauvegarde, sous votre propre "
                                       "compte. Nous n’y avons aucun accès.",
                                       "Vous pouvez aussi copier votre liste hors de l’app, depuis les réglages. Elle "
                                       "va dans le presse-papiers du téléphone, et vous la collez où vous voulez."]),
            ("Un relevé que vous collez", ["Pour trouver ce que vous payez déjà, vous pouvez coller les lignes d’un "
                                           "relevé bancaire. L’app y cherche les services qu’elle connaît sur le "
                                           "téléphone même, n’envoie le texte nulle part et ne le garde pas. Seuls "
                                           "les abonnements que vous acceptez sont enregistrés."]),
            ("Mouvement", ["Sur un écran, des pièces roulent quand vous penchez le téléphone. L’app lit "
                           "l’inclinaison seulement pendant que cet écran est ouvert, et ne l’enregistre pas."]),
            ("Nous écrire", ["La page « Votre avis » prépare un message dans votre propre app de courriel : ce que "
                             "vous avez écrit, avec la version de l’app, le modèle et le système du téléphone, votre "
                             "langue et votre devise, le tout montré avant l’envoi. Rien ne part avant que vous "
                             "n’appuyiez sur envoyer, et votre message ne sert qu’à vous répondre."]),
            ("Rappels", ["Les rappels de paiement sont des notifications que l’app programme sur votre téléphone. "
                         "Aucun serveur ne les envoie, et rien ne quitte le téléphone. Vous pouvez les couper dans "
                         "l’app ou dans les réglages du téléphone."]),
            ("Widgets", ["Les widgets de l’écran d’accueil lisent un court résumé que l’app garde sur le "
                         "téléphone. Il n’est pas partagé avec d’autres apps et ne quitte jamais l’appareil."]),
            ("Apple Watch", ["Si vous installez l’app Apple Watch, votre iPhone envoie à votre propre montre la liste "
                             "qu’elle affiche : noms, prix et dates de paiement. Elle passe d’un appareil à l’autre, "
                             "pas par nous, et supprimer l’app de la montre l’efface."]),
            ("Achats", ["Subflip Pro est un achat unique géré par l’App Store. Apple "
                        "traite le paiement : nous ne recevons ni coordonnées de paiement ni information sur vous. "
                        "L’app apprend seulement si l’achat est acquis."]),
            ("Services et logos", ["Les services proposés sont intégrés à l’app. Subflip ne s’y connecte pas, ne "
                                   "demande pas leurs mots de passe et ne se connecte jamais à votre banque."]),
            ("Ce site", ["Ce site n’utilise ni cookies, ni mesure d’audience, ni contenu tiers. Comme pour tout "
                         "site, son hébergeur traite des données techniques, dont l’adresse IP, pour servir les "
                         "pages."]),
            ("Modifications", ["Si cette politique change, la nouvelle version est publiée sur cette page avec sa "
                               "date."]),
        ],
        "contact": "Contact",
    },
}

SUPPORT = {
    "en": {
        "title": "Support — Subflip",
        "description": "Answers to common questions about Subflip, and how to reach us.",
        "h1": "Support",
        "intro": "Answers to the most common questions. If yours is not here, write to us.",
        "sections": [
            ("Add a subscription", ["Tap “+”, or tap a day on the calendar. Pick a service from the list or type "
                                    "any name, enter the price, then tap the underlined words to change how often "
                                    "it is billed, the date and the rest."]),
            ("Find what you already pay for", ["Copy the lines of a bank statement, tap “+”, then “Find what you "
                                               "already pay for”, and paste them. Subflip reads them on your phone "
                                               "and shows what it recognised, one by one: you decide what to add. "
                                               "iPhone does not let apps read your messages or notifications."]),
            ("Change or delete one", ["Tap it on the calendar or in a list, then the pencil to change it or the bin "
                                      "to delete it."]),
            ("Mark one as cancelled", ["Open it, then tap “Mark as cancelled”. Its past payments stay, and it no "
                                       "longer counts. Subflip cannot cancel for you: do that with the service "
                                       "first."]),
            ("See the year", ["Pinch the calendar, or tap the name of the month. Tap a month to open it, and swipe to "
                              "move from one to the next."]),
            ("Payment reminders", ["Open the settings (the gear at the top) and turn on “Reminders”. Slide the bell to "
                                   "choose how many days before, and tap the time to change it. If nothing arrives, "
                                   "check that notifications are allowed for Subflip in your phone’s settings."]),
            ("Free version and Subflip Pro", ["Subflip is free for up to 5 subscriptions, reminders included. "
                                              "Subflip Pro is a one-time purchase: it removes the limit and adds "
                                              "the Home Screen widgets. Nothing you have entered is ever removed."]),
            ("Restore a purchase", ["Open Subflip Pro from the settings and tap “Restore my purchase”. Use the "
                                    "same Apple account as for the purchase."]),
            ("Add the widget", ["Touch and hold the Home Screen, choose to add a widget, then look for "
                                "Subflip. Widgets come with Subflip Pro."]),
            ("Theme, currency and first day of the week", ["All three are in the settings."]),
            ("A service is missing", ["Type its name: it gets a coin with its initial, and you can choose its icon and colour."]),
            ("Changing phone", ["Your subscriptions live on your phone, with no account. They come back when you "
                                "restore your phone from its backup. You can also export a copy from the "
                                "settings, and import it on the new phone. Subflip Pro comes back with “Restore my "
                                "purchase”."]),
        ],
        "contact": "Contact",
    },
    "fr": {
        "title": "Assistance — Subflip",
        "description": "Les réponses aux questions courantes sur Subflip, et comment nous écrire.",
        "h1": "Assistance",
        "intro": "Les réponses aux questions les plus courantes. Si la vôtre n’y est pas, écrivez-nous.",
        "sections": [
            ("Ajouter un abonnement", ["Touchez « + », ou touchez un jour du calendrier. Choisissez un service dans "
                                       "la liste ou saisissez n’importe quel nom, tapez le prix, puis touchez les "
                                       "mots soulignés pour changer le rythme, la date et le reste."]),
            ("Trouver ce que vous payez déjà", ["Copiez les lignes d’un relevé bancaire, touchez « + », puis « Trouver "
                                                "ce que vous payez déjà », et collez-les. Subflip les lit sur votre "
                                                "téléphone et montre ce qu’il a reconnu, un par un : c’est vous qui "
                                                "choisissez. L’iPhone ne laisse pas les apps lire vos messages ni vos "
                                                "notifications."]),
            ("Modifier ou supprimer", ["Touchez-le sur le calendrier ou dans une liste, puis le crayon pour le "
                                       "modifier ou la corbeille pour le supprimer."]),
            ("Marquer comme résilié", ["Ouvrez-le, puis touchez « Marquer comme résilié ». Ses paiements passés "
                                       "restent, et il ne compte plus. Subflip ne résilie rien à votre place : "
                                       "faites-le d’abord auprès du service."]),
            ("Voir l’année", ["Pincez le calendrier, ou touchez le nom du mois. Touchez un mois pour l’ouvrir, et "
                              "balayez pour passer de l’un à l’autre."]),
            ("Rappels de paiement", ["Ouvrez les réglages (la roue en haut) et activez « Rappels ». Faites glisser la "
                                     "cloche pour choisir combien de jours avant, et touchez l’heure pour la changer. "
                                     "Si rien n’arrive, vérifiez que les notifications sont autorisées pour Subflip "
                                     "dans les réglages du téléphone."]),
            ("Version gratuite et Subflip Pro", ["Subflip est gratuit jusqu’à 5 abonnements, rappels compris. "
                                                 "Subflip Pro est un achat unique : il lève la limite et ajoute "
                                                 "les widgets d’écran d’accueil. Rien de ce que vous avez saisi "
                                                 "n’est jamais retiré."]),
            ("Restaurer un achat", ["Ouvrez Subflip Pro depuis les réglages et touchez « Restaurer mon achat ». "
                                    "Utilisez le même compte Apple que pour l’achat."]),
            ("Ajouter le widget", ["Touchez longuement l’écran d’accueil, choisissez d’ajouter un "
                                   "widget, puis cherchez Subflip. Les widgets font partie "
                                   "de Subflip Pro."]),
            ("Thème, devise et premier jour de la semaine", ["Les trois sont dans les réglages."]),
            ("Un service manque", ["Saisissez son nom : il reçoit une pièce avec son initiale, dont vous pouvez "
                                   "choisir l’icône et la couleur."]),
            ("Changer de téléphone", ["Vos abonnements sont sur votre téléphone, sans compte. Ils reviennent quand "
                                      "vous restaurez le téléphone depuis sa sauvegarde. Vous pouvez aussi exporter une "
                                      "copie depuis les réglages, et l’importer sur le nouveau. Subflip Pro revient avec "
                                      "« Restaurer mon achat »."]),
        ],
        "contact": "Contact",
    },
}


def esc(text):
    return html.escape(text, quote=True)


def txt(text):
    """Le texte d'un paragraphe : « ce mois-ci », « ce mois-là » ne se coupent pas au trait d'union."""
    return re.sub(r"\w+-(?:ci|là)\b", lambda m: f'<span class="nw">{m.group(0)}</span>', esc(text))


def demo():
    """Les abonnements d'exemple et le dessin de leurs tuiles, pour le calendrier de l'accueil."""
    catalog = {entry["id"]: entry for entry in json.loads((ROOT / "assets" / "catalog.json").read_text())}
    services = {}
    for service_id, *_ in EXAMPLES:
        entry = catalog[service_id]
        tile = {"bg": "#" + entry["bg"], "fg": "#" + entry["fg"]}
        if entry.get("border"):
            tile["border"] = True
        if entry.get("mono"):
            tile["mono"] = entry["mono"]
        elif entry.get("layers"):
            tile["layers"] = [["#" + layer["color"], layer["path"]] for layer in entry["layers"]]
        else:
            tile["layers"] = [["#" + entry["fg"], entry["path"]]]
        tile["scale"] = float(entry.get("scale", 0.70))
        services[service_id] = tile
    subs = [
        {"id": s, "name": name, "cents": cents, "start": start, **({"yearly": True} if yearly else {})}
        for s, name, cents, start, yearly in EXAMPLES
    ]
    data = json.dumps({"subs": subs, "services": services}, ensure_ascii=False, separators=(",", ":"))
    return "/* Écrit par tools/site.py à partir du catalogue de l'app. */\nwindow.SUBFLIP_DEMO = " + data + ";\n"


def page(lang, name, title, description, body, scripts=False):
    """Une page entière. [name] : index, privacy ou support."""
    t = T[lang]
    root = "" if lang == "en" else "../"
    other = {"en": root + name + ".html", "fr": root + "fr/" + name + ".html"}
    head = [
        '<meta charset="utf-8">',
        '<meta name="viewport" content="width=device-width, initial-scale=1">',
        f"<title>{esc(title)}</title>",
        f'<meta name="description" content="{esc(description)}">',
        '<meta name="theme-color" content="#ffffff">',
        '<meta name="color-scheme" content="light">',
        f'<meta property="og:title" content="{esc(title)}">',
        f'<meta property="og:description" content="{esc(description)}">',
        '<meta property="og:type" content="website">',
        '<meta property="og:site_name" content="Subflip">',
    ]
    if SITE_URL:
        path = ("" if lang == "en" else "fr/") + ("" if name == "index" else name + ".html")
        head += [
            f'<link rel="canonical" href="{SITE_URL}/{path}">',
            f'<meta property="og:url" content="{SITE_URL}/{path}">',
            f'<meta property="og:image" content="{SITE_URL}/assets/og.png">',
            '<meta name="twitter:card" content="summary_large_image">',
        ]
        for code in ("en", "fr"):
            alt = ("" if code == "en" else "fr/") + ("" if name == "index" else name + ".html")
            head.append(f'<link rel="alternate" hreflang="{code}" href="{SITE_URL}/{alt}">')
    head += [
        f'<link rel="icon" href="{root}assets/icon-32.png" sizes="32x32" type="image/png">',
        f'<link rel="apple-touch-icon" href="{root}assets/icon-180.png">',
        f'<link rel="preload" href="{root}assets/fonts/Inter-SemiBold.woff2" as="font" type="font/woff2" crossorigin>',
        f'<link rel="stylesheet" href="{root}assets/site.css">',
    ]
    if scripts:
        head += [
            f'<script src="{root}assets/demo.js" defer></script>',
            f'<script src="{root}assets/coins.js" defer></script>',
            f'<script src="{root}assets/site.js" defer></script>',
        ]

    def language(code, label):
        current = ' aria-current="page"' if code == lang else ""
        return f'<a href="{other[code]}" lang="{code}" hreflang="{code}"{current}>{label}</a>'

    return "\n".join([
        "<!doctype html>",
        f'<html lang="{lang}">',
        "<head>",
        *head,
        "</head>",
        f'<body class="{name}">',
        '<header class="top wrap">',
        f'<a class="brand" href="index.html"><img src="{root}assets/mark.svg" width="36" height="18" alt="">'
        "Subflip</a>",
        f'<nav class="lang" aria-label="{esc(t["language"])}">{language("en", "EN")}{language("fr", "FR")}</nav>',
        "</header>",
        "<main>",
        body,
        "</main>",
        '<footer class="foot wrap">',
        f'<nav><a href="index.html">Subflip</a><a href="privacy.html">{esc(t["privacy"])}</a>'
        f'<a href="support.html">{esc(t["support"])}</a></nav>',
        f'<p>{esc(t["marks"])}</p>',
        "</footer>",
        "</body>",
        "</html>",
        "",
    ])


def home(lang):
    t = T[lang]
    if APP_STORE or GOOGLE_PLAY:
        links = []
        if APP_STORE:
            links.append(f'<a class="store" href="{esc(APP_STORE)}">App Store</a>')
        if GOOGLE_PLAY:
            links.append(f'<a class="store" href="{esc(GOOGLE_PLAY)}">Google Play</a>')
        get = '<p class="stores">' + "".join(links) + "</p>"
    else:
        get = f'<p class="soon">{esc(t["soon"])}</p>'
    points = "\n".join(f"<div><h2>{txt(title)}</h2><p>{txt(text)}</p></div>" for title, text in t["points"])
    # Le widget, tel que l'accueil le montre avant que le script n'y écrive les vrais chiffres du jour.
    en = lang == "en"
    sample = [("Strava", "Thu, Dec 17" if en else "jeu. 17 déc.", "$11.99" if en else "11,99 €"),
              ("PlayStation Plus", "Sun, Dec 20" if en else "dim. 20 déc.", "$17.99" if en else "17,99 €"),
              ("Duolingo", "Wed, Dec 23" if en else "mer. 23 déc.", "$12.99" if en else "12,99 €")]
    rows = "\n".join(
        f'<li><span class="w-tile"></span><span class="w-text"><span class="w-name">{esc(n)}</span>'
        f'<span class="w-when">{esc(w)}</span></span><span class="w-price">{esc(p)}</span></li>'
        for n, w, p in sample
    )
    amount = "$95.95" if en else "95,95 €"
    body = f"""<section class="hero wrap">
<div class="pitch">
<h1>{t["h1"]}</h1>
<p class="lead">{txt(t["lead"])}</p>
{get}
</div>
<div class="stage" data-phone>
<canvas role="img" aria-label="{esc(t["stage"])}"></canvas>
<div class="turn">
<button type="button" class="arrow back" data-turn="-1" aria-label="{esc(t["prev"])}"></button>
<span class="either"><button type="button" data-month aria-pressed="true">{esc(t["month"])}</button><button type="button" data-year aria-pressed="false">{esc(t["year"])}</button></span>
<button type="button" class="arrow" data-turn="1" aria-label="{esc(t["next"])}"></button>
</div>
</div>
</section>
<section class="wrap">
<div class="cost" data-pile data-per="{esc(json.dumps(t["per"], ensure_ascii=False))}">
<canvas role="img" aria-label="{esc(t["cost_alt"])}"></canvas>
<h2>{esc(t["cost"])}</h2>
<button type="button" title="{esc(t["cost_change"])}">{esc(t["per"][0])}</button>
</div>
</section>
<section class="points wrap">
{points}
</section>
<section class="pro wrap">
<div class="pitch">
<h2>{t["pro_h"]}</h2>
{"".join(f"<p>{txt(p)}</p>" for p in t["pro_p"])}
</div>
<div class="shelf">
<div class="widget" data-widget role="img" aria-label="{esc(t["widget_alt"])}">
<div class="w-left"><span class="w-cap">{esc(t["widget_left"])}</span><span class="w-amount">{esc(amount)}</span></div>
<ul class="w-rows">
{rows}
</ul>
</div>
</div>
</section>
<section class="private wrap">
<h2>{esc(t["private_h"])}</h2>
<p>{txt(t["private_p"])}</p>
<p><a href="privacy.html">{esc(t["private_a"])}</a></p>
</section>"""
    return page(lang, "index", t["title"], t["description"], body, scripts=True)


def article(lang, name, texts, intro=""):
    parts = [f'<article class="text wrap">', f"<h1>{esc(texts['h1'])}</h1>"]
    if intro:
        parts.append(f'<p class="note">{txt(intro)}</p>')
    for title, paragraphs in texts["sections"]:
        parts.append(f"<h2>{esc(title)}</h2>")
        parts += [f"<p>{txt(p)}</p>" for p in paragraphs]
    parts.append(f"<h2>{esc(texts['contact'])}</h2>")
    parts.append(f'<p><a href="mailto:{CONTACT}">{CONTACT}</a></p>')
    parts.append("</article>")
    return page(lang, name, texts["title"], texts["description"], "\n".join(parts))


def assets():
    """Les polices réduites aux signes utiles, et les icônes du site."""
    from fontTools import subset
    from PIL import Image

    fonts = SITE / "assets" / "fonts"
    fonts.mkdir(parents=True, exist_ok=True)
    signs = "U+0020-007E,U+00A0-00FF,U+0152-0153,U+2013-2014,U+2018-201D,U+2022,U+2026,U+202F,U+20AC,U+24D8"
    for weight in ("Regular", "Medium", "SemiBold", "Bold"):
        options = subset.Options()
        options.flavor = "woff2"
        options.layout_features = ["kern", "liga", "calt", "ccmp", "locl", "mark", "mkmk", "tnum", "case"]
        options.unicodes = subset.parse_unicodes(signs)
        font = subset.load_font(str(ROOT / "assets" / "fonts" / f"Inter-{weight}.ttf"), options)
        subsetter = subset.Subsetter(options)
        subsetter.populate(unicodes=options.unicodes)
        subsetter.subset(font)
        subset.save_font(font, str(fonts / f"Inter-{weight}.woff2"), options)
    (fonts / "OFL.txt").write_bytes((ROOT / "assets" / "fonts" / "OFL.txt").read_bytes())
    icon = Image.open(ROOT / "store" / "icon-1024.png").convert("RGB")
    for size in (180, 32):
        icon.resize((size, size), Image.LANCZOS).save(SITE / "assets" / f"icon-{size}.png", optimize=True)


def main():
    (SITE / "assets").mkdir(parents=True, exist_ok=True)
    (SITE / "fr").mkdir(parents=True, exist_ok=True)
    (SITE / "assets" / "demo.js").write_text(demo())
    for lang in ("en", "fr"):
        folder = SITE if lang == "en" else SITE / "fr"
        (folder / "index.html").write_text(home(lang))
        (folder / "privacy.html").write_text(
            article(lang, "privacy", PRIVACY[lang], PRIVACY[lang]["updated"] + UPDATED[lang])
        )
        (folder / "support.html").write_text(article(lang, "support", SUPPORT[lang], SUPPORT[lang]["intro"]))
    if "--assets" in sys.argv:
        assets()
    print("site écrit dans", SITE)


if __name__ == "__main__":
    main()
