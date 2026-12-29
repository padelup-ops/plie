"""La fiche App Store de Carrure, en français et en anglais, lue par `release.py`.

Lancé seul, vérifie les longueurs imposées par l'App Store :

    python3 carrure/tools/listing.py
"""

import json
import os

BASE = "https://carrure-app.netlify.app"
MARKETING = BASE + "/"
SUPPORT = BASE + "/#questions"
PRIVACY = BASE + "/app/privacy.html"

# Forme et santé, puis Sports.
CATEGORIES = ["HEALTH_AND_FITNESS", "SPORTS"]

# Classification par âge : tout est à « non » ou « aucun », sauf ce qui suit.
# L'app parle d'entraînement, de récupération et d'alimentation : des sujets de santé et de bien-être.
AGE = {"healthOrWellnessTopics": True}

# L'adaptation à l'iPhone Duo n'est annoncée (texte, notes pour Apple, captures Duo) que si store/release.json
# dit "duo": true. À n'allumer qu'avec un build qui contient cette adaptation : une fiche qui montre des écrans
# que le build attaché n'a pas serait refusée, à raison.
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "store", "release.json"), encoding="utf-8") as _f:
    DUO = bool(json.load(_f).get("duo"))

DUO_TEXT = {
    "fr-FR": """SUR IPHONE DUO
Fermé, Carrure tient dans une main. Ouvert, chaque écran se déplie en deux pages : la séance du jour à gauche, ta semaine à droite. Posé à moitié plié sur le banc, le haut de l'écran affiche l'exercice et le chrono de repos en grand, le bas garde tes séries sous les doigts.""",
    "en-US": """ON IPHONE DUO
Closed, Carrure fits in one hand. Open, every screen unfolds into two pages: today's workout on the left, your week on the right. Half-folded on the bench, the top half shows the lift and the rest clock in large type, and the bottom half keeps your sets under your fingers.""",
}
# Le paragraphe se glisse avant celui des données, que la description garde en dernier.
DUO_BEFORE = {"fr-FR": "TES DONNÉES RESTENT CHEZ TOI", "en-US": "YOUR DATA STAYS WITH YOU"}

# Ni le nom, ni le sous-titre, ni les captures ne parlent de prix : Apple le refuse à ces endroits.
# Le texte promotionnel et la description, eux, peuvent le dire.
LOCALES = {
    "fr-FR": {
        "name": "Carrure : coach de muscu",
        "subtitle": "Programme, séances et suivi",
        "promo": "Marre des abonnements ? Ici, tout ce qui sert à s'entraîner est gratuit : programme sur mesure, "
                 "séances guidées, suivi complet. Sans compte et sans pub.",
        "keywords": "musculation,muscu,fitness,salle,programme,séance,haltères,sport,entraînement,exercices,force,coach",
        "description": """Marre des apps de sport qui te font payer tous les mois ? Carrure te fait un programme de musculation à ta mesure et te guide séance après séance. Tout ce qui sert à s'entraîner est gratuit, sans limite de temps : pas d'abonnement, pas de compte à créer, pas de publicité.

UN PROGRAMME À TA MESURE
Quatre questions, toutes passables : ton objectif, ton niveau, ton matériel, ta semaine. Le programme n'utilise que ce que tu as (salle, maison, barre de traction, ou rien du tout). Chaque exercice se remplace, s'ajoute ou se retire.

CHAQUE SÉRIE GUIDÉE
La charge à viser d'après ta dernière séance, un chrono de repos qui part tout seul, les disques à mettre sur la barre.

TON PROGRAMME, EN MOUVEMENT
Chaque exercice de ton programme te montre le geste en boucle, dessiné, avec les muscles qui travaillent en couleur, et trois consignes courtes. C'est gratuit, et ça marche sans réseau, même au sous-sol de la salle. Les 153 exercices du catalogue ont tous leur fiche et leur dessin ; le Pass les anime tous.

TA SÉRIE EN PLEIN ÉCRAN
Charge la barre d'un geste, puis pose le téléphone : l'app compte au rythme que tu choisis, ou à chaque appui, et la couleur monte jusqu'à la dernière répétition. Un record remplit l'écran. Pendant le repos, tu choisis la suite : plus léger, pareil ou plus lourd.

TOUT TON SUIVI
Ton historique complet, une courbe par exercice, tes records, ton poids. Rien de tout ça n'est limité ni verrouillé.

TON CORPS A SON MOT À DIRE
La carte des muscles prêts et de ceux qui récupèrent, une séance allégée les jours sans, tes besoins en calories et en protéines, une semaine de menus et la liste de courses.

GRATUIT ET PAYANT, EN CLAIR
Gratuit pour de bon : programme, séances guidées et libres, chrono, charges conseillées, exercices, historique, courbes, records, récupération, forme du jour, nutrition, sauvegarde et export.
Un seul achat existe, facultatif : le Pass Carrure, payé une fois, pour cinq extras de confort (tout le catalogue animé, couleurs de l'app, équilibre musculaire, projection des records, accent sur un muscle). L'écran du Pass ne s'ouvre jamais tout seul et se ferme d'un geste.

TES DONNÉES RESTENT CHEZ TOI
Tout est enregistré sur ton iPhone. Tu peux exporter ou effacer tes données quand tu veux.

Carrure n'est pas un dispositif médical : les charges, les temps de récupération et les repères de nutrition sont des estimations.""",
    },
    "en-US": {
        "name": "Carrure: Lifting Coach",
        "subtitle": "Program, workouts, tracking",
        "promo": "Tired of subscriptions? Here, everything you need to train is free: a custom program, guided "
                 "workouts, full tracking. No account and no ads.",
        "keywords": "strength,gym,workout,lifting,bodybuilding,fitness,program,dumbbell,barbell,training,exercise,planner",
        "description": """Tired of fitness apps that charge you every month? Carrure builds a strength program around you and guides you through every workout. Everything you need to train is free, with no time limit: no subscription, no account, no ads.

A PROGRAM THAT FITS YOU
Four questions, all skippable: your goal, your level, your equipment, your week. The program only uses what you have (gym, home, a pull-up bar, or nothing at all). Every exercise can be swapped, added or removed.

EVERY SET, GUIDED
The load to aim for based on your last session, a rest timer that starts by itself, the plates to load on the bar.

YOUR PROGRAM, IN MOTION
Every exercise in your program shows you the movement on a loop, drawn, with the working muscles in colour, and three short cues. It's free, and it works offline, even in a basement gym. All 153 exercises in the catalogue have their page and their drawing; the Pass animates every one of them.

YOUR SET, FULL SCREEN
Load the bar with one swipe, then put the phone down: the app counts at the pace you choose, or each time you tap, and the colour rises until the last rep. A new record fills the screen. While you rest, pick what comes next: lighter, same or heavier.

ALL YOUR PROGRESS
Your full history, a chart per exercise, your records, your body weight. None of it is limited or locked.

YOUR BODY GETS A SAY
A map of which muscles are ready and which are recovering, a lighter session on rough days, your calorie and protein targets, a week of menus and the shopping list.

FREE AND PAID, SPELLED OUT
Free for good: program, guided and free workouts, timer, suggested loads, exercises, history, charts, records, recovery, daily check-in, nutrition, backup and export.
There is a single optional purchase: the Carrure Pass, paid once, for five comfort extras (the whole catalogue animated, app colours, muscle balance, record forecast, focus on one muscle). The Pass screen never opens by itself and closes with one tap.

YOUR DATA STAYS WITH YOU
Everything is stored on your iPhone. You can export or erase your data at any time.

Carrure is not a medical device: loads, recovery times and nutrition targets are estimates.""",
    },
}

# Ce que les testeurs TestFlight lisent sous « À tester ».
BETA_NOTES = {
    "fr-FR": "À essayer : les quatre questions du départ (toutes passables), une séance entière avec le chrono de repos, "
             "les onglets Progrès et Nutrition, et l'écran du Pass (Réglages, puis Pass Carrure) : il ne doit jamais "
             "s'ouvrir tout seul et se fermer d'un appui. L'achat est gratuit en test.",
    "en-US": "Please try: the four opening questions (all skippable), a full workout with the rest timer, the Progress "
             "and Nutrition tabs, and the Pass screen (Settings, then Carrure Pass): it must never open by itself and "
             "must close with one tap. The purchase is free while testing.",
}

if DUO:
    BETA_NOTES["fr-FR"] += (" Sur iPhone Duo : l'ouvrir, le fermer, le poser à moitié plié pendant une séance ; "
                            "les commandes doivent rester les mêmes dans toutes les positions.")
    BETA_NOTES["en-US"] += (" On iPhone Duo: open it, close it, set it down half-folded during a workout; "
                            "the controls must stay the same in every pose.")

# « Nouveautés » : ce que la fiche dit d'une mise à jour, par version. La première version n'en a pas.
WHATS_NEW = {
    "1.2.1": {
        "fr-FR": """Appuyer deux fois de suite ne zoome plus l'écran : tu peux régler ta charge aussi vite que tu veux.

Merci à ceux qui l'ont signalé.""",
        "en-US": """Tapping twice in a row no longer zooms the screen: set your load as fast as you like.

Thanks to those who reported it.""",
    },
    "1.1": {
        "fr-FR": """Carrure s'adapte à l'iPhone Duo.

• Ouvert : chaque écran se déplie en deux pages.
• Posé à moitié plié pendant une séance : l'exercice et le chrono de repos s'affichent en grand sur la moitié debout, tes séries restent sous les doigts.
• Fermé : une mise en page resserrée pour le petit écran.

Rien ne change sur les autres iPhone, et tout l'entraînement reste gratuit.""",
        "en-US": """Carrure now fits iPhone Duo.

• Open: every screen unfolds into two pages.
• Half-folded on the bench during a workout: the lift and the rest clock show in large type on the upright half, and your sets stay under your fingers.
• Closed: a tighter layout for the small display.

Nothing changes on other iPhones, and all the training stays free.""",
    },
    "1.2": {
        "fr-FR": """Ton programme te montre le geste, et ta série passe en plein écran.

• Les exercices de ton programme sont animés : le mouvement en boucle, les muscles qui travaillent en couleur, sans réseau. Les 153 exercices ont leur dessin ; le Pass les anime tous.
• Charge la barre d'un geste : les disques s'enfilent, et l'app te dit si ce serait ton record.
• Fais ta série : les répétitions se comptent au rythme que tu choisis, ou à chaque appui, et la couleur monte jusqu'à la dernière.
• Un record ? Tout l'écran le dit.
• Pendant le repos, respire avec l'app et choisis la suite : plus léger, pareil ou plus lourd.

La liste des séries est toujours là, à un appui. Les disques à mettre sur la barre s'affichent aussi en livres. Carrure est maintenant bien indiquée en français et en anglais sur l'App Store.

Pour t'entraîner, tout reste gratuit. Le Pass, facultatif, se paie une seule fois.""",
        "en-US": """Your program now shows you the movement, and your set goes full screen.

• The exercises in your program are animated: the movement on a loop, the working muscles in colour, no network needed. All 153 exercises have a drawing; the Pass animates every one of them.
• Load the bar with one swipe: the plates slide on, and the app tells you if it would be a record.
• Do your set: reps are counted at the pace you choose, or each time you tap, and the colour rises until the last one.
• A new record? The whole screen says so.
• While you rest, breathe with the app and pick what comes next: lighter, same or heavier.

The list of sets is still there, one tap away. Plates to load on the bar now show in pounds too. Carrure is now properly listed in both French and English on the App Store.

Everything you need to train stays free. The optional Pass is paid once.""",
    },
}

# Notes pour l'équipe de vérification d'Apple.
REVIEW = (
    "Carrure is a strength-training coach. No account or login is needed: the app is usable as soon as it opens, and "
    "the four opening questions can all be skipped. The app collects no data and connects to no server; everything "
    "is stored on the device.\n\n"
    "All training content is free with no time limit: custom program, guided and free workouts, rest timer, suggested "
    "loads, 153 exercises, history, charts, records, recovery map, nutrition, backup and export.\n\n"
    "NEW IN THIS VERSION: a fix only. Double-tapping no longer zooms the page.\n\n"
    "THE FULL-SCREEN SET (added in 1.2): start a workout on the Today screen, then tap \"Start set 1\" at the bottom. "
    "Slide the dial to choose the load, tap \"Start set\", and the app counts reps at a chosen pace (or by tapping the "
    "screen; see the settings icon). It measures nothing: no sensor, camera or microphone is used, and the count can be "
    "corrected after each set. The icon at the top left goes back to the list.\n\n"
    "IN-APP PURCHASE: one optional non-consumable, \"Carrure Pass\" (com.padelup.carrure.pass), for five comfort "
    "extras: the whole exercise catalogue animated, app colours, muscle balance, record forecast, focus on one muscle. "
    "Exercises that are in the user's program or current workout are animated for free; the others show a still drawing "
    "with a \"Pass\" label. To see the purchase sheet: on the Today screen tap the settings icon (top right), then "
    "\"Carrure Pass\"; or open the Exercises tab, pick an exercise that is not in the program and tap its drawing. The sheet never opens by itself and closes with the cross. \"Restore purchases\" is "
    "on the same sheet.\n\n"
    "DEVICE SUPPORT: %s The app asks for no permission (no camera, photos, location, notifications or tracking).\n\n"
    "Carrure is not a medical device: loads, recovery times and nutrition targets are estimates."
) % (
    "iPhone, including iPhone Duo. On iPhone Duo the layout follows every pose: closed (one column); open like a "
    "book (two pages, with nothing interactive on the fold); half-folded on a table during a workout (the upright "
    "half shows the exercise, the next set and the rest clock in large type, the flat half keeps the controls); "
    "closed in landscape. Every pose offers the same controls and no feature depends on the hinge. On other "
    "iPhones the app stays in portrait." if DUO else "iPhone."
)

if DUO:
    for _code, _text in DUO_TEXT.items():
        _d = LOCALES[_code]["description"]
        assert _d.count(DUO_BEFORE[_code]) == 1, (_code, "repère introuvable dans la description")
        LOCALES[_code]["description"] = _d.replace(DUO_BEFORE[_code], _text + "\n\n" + DUO_BEFORE[_code])


def check():
    for code, m in LOCALES.items():
        assert len(m["name"]) <= 30, (code, "nom", len(m["name"]))
        assert len(m["subtitle"]) <= 30, (code, "sous-titre", len(m["subtitle"]))
        assert len(m["keywords"]) <= 100, (code, "mots-clés", len(m["keywords"]))
        assert len(m["promo"]) <= 170, (code, "promo", len(m["promo"]))
        assert len(m["description"]) <= 4000, (code, "description", len(m["description"]))
    for code, text in BETA_NOTES.items():
        assert code in LOCALES and len(text) <= 4000, (code, "à tester")
    assert len(REVIEW) <= 4000, len(REVIEW)
    for number, texts in WHATS_NEW.items():
        assert set(texts) == set(LOCALES), (number, "nouveautés : une par langue")
        for code, text in texts.items():
            assert len(text) <= 4000, (number, code, "nouveautés", len(text))


check()

if __name__ == "__main__":
    for code in sorted(LOCALES):
        m = LOCALES[code]
        print(code.ljust(8), "| nom", len(m["name"]), "| sous-titre", len(m["subtitle"]), "| mots-clés", len(m["keywords"]),
              "| promo", len(m["promo"]), "| description", len(m["description"]))
    print(len(LOCALES), "langues | notes pour Apple :", len(REVIEW), "caractères | iPhone Duo annoncé :", "oui" if DUO else "non")
