"""La fiche App Store de Fireplace, en français et en anglais, lue par `release.py`.

Lancé seul, vérifie les longueurs imposées par l'App Store :

    python3 fireplace/tools/listing.py
"""

BASE = "https://foldly.netlify.app/fireplace"
PRIVACY = BASE + "/privacy.html"
SUPPORT = BASE + "/#questions"
MARKETING = BASE + "/"

# Divertissement, puis art de vivre (une ambiance pour la maison).
CATEGORIES = ["ENTERTAINMENT", "LIFESTYLE"]

# Classification par âge : tout est à « non » ou « aucun ». Un feu, un chat : rien à déclarer.
AGE = {}

FR = {
    "name": "Fireplace Fold : coin du feu",
    "subtitle": "Un feu et un chat dans le pli",
    "promo": "Pliez l'iPhone Duo à moitié : le volet debout devient le mur et le feu, le volet couché devient le sol, "
             "avec un chat qui dort sur le tapis.",
    "keywords": "cheminée,feu,chat,ambiance,cosy,détente,crépitement,hiver,noël,pliable,duo,sommeil,ronron,veille",
    "description": (
        "Un feu de cheminée qui se plie en deux.\n\n"
        "Pliez l'iPhone Duo à moitié et posez-le sur la table. Le volet debout devient le mur : une cheminée en briques, "
        "un foyer profond, des bûches sur leur grille, des flammes. Le volet couché devient le sol : l'âtre, le parquet, "
        "un tapis, et un chat qui dort. La pliure fait le coin de la pièce.\n\n"
        "UN FEU JAMAIS PAREIL\n"
        "• Les flammes, les étincelles et la lueur sur les briques sont dessinées en direct : on ne voit jamais deux fois le même feu.\n"
        "• Touchez le feu pour l'attiser : les flammes bondissent, des étincelles montent, les bûches craquent.\n"
        "• Le crépitement se mêle à la musique qui joue déjà, et respecte le bouton silence.\n\n"
        "LE CHAT\n"
        "• Il respire, remue une oreille, rêve en bougeant une patte.\n"
        "• Caressez-le : il ronronne, et on le sent sous le doigt.\n"
        "• Vous préférez le feu seul ? Le chat peut aller dormir ailleurs.\n\n"
        "POUR LA SOIRÉE, POUR LA NUIT\n"
        "• L'écran reste allumé tant que le feu brûle.\n"
        "• Veille de 15 minutes à 2 heures : le feu retombe en braises, puis l'écran peut s'éteindre.\n"
        "• Rien devant le feu : les trois réglages n'apparaissent que si on touche l'écran, et s'effacent seuls.\n\n"
        "PENSÉ POUR L'IPHONE DUO\n"
        "Fonctionne aussi sur tous les iPhone et sur iPad : sans pliure, la même image se coupe au milieu de l'écran.\n\n"
        "VOTRE VIE PRIVÉE\n"
        "Aucune donnée collectée, aucun compte, aucune publicité. L'app ne se connecte à rien."
    ),
}

EN = {
    "name": "Fireplace Fold: Cozy Hearth",
    "subtitle": "A fire and a cat in the fold",
    "promo": "Half-fold your iPhone Duo: the upright half becomes the wall and the fire, the flat half becomes the floor, "
             "with a cat asleep on the rug.",
    "keywords": "fire,cat,cosy,ambience,relax,crackling,winter,christmas,foldable,duo,sleep,purr,yule,log,flames",
    "description": (
        "A fireplace that folds in two.\n\n"
        "Half-fold your iPhone Duo and set it on the table. The upright half becomes the wall: a brick fireplace, "
        "a deep firebox, logs on their grate, flames. The half lying flat becomes the floor: the hearth, the boards, "
        "a rug, and a cat fast asleep. The fold is the corner of the room.\n\n"
        "A FIRE THAT IS NEVER THE SAME\n"
        "• Flames, sparks and the glow on the bricks are drawn live: you will not see the same fire twice.\n"
        "• Tap the fire to stoke it: the flames jump, sparks fly up, the logs crackle.\n"
        "• The crackling mixes with the music you are already playing, and follows the silent switch.\n\n"
        "THE CAT\n"
        "• It breathes, flicks an ear, twitches a paw in its dreams.\n"
        "• Stroke it: it purrs, and you can feel it under your finger.\n"
        "• Prefer the fire alone? The cat can go and sleep somewhere else.\n\n"
        "FOR THE EVENING, FOR THE NIGHT\n"
        "• The screen stays on as long as the fire burns.\n"
        "• Sleep timer from 15 minutes to 2 hours: the fire dies down to embers, then the screen may turn off.\n"
        "• Nothing in front of the fire: the three settings only appear when you tap the screen, and fade on their own.\n\n"
        "MADE FOR IPHONE DUO\n"
        "Also works on every iPhone and on iPad: without a fold, the same picture splits in the middle of the screen.\n\n"
        "YOUR PRIVACY\n"
        "No data collected, no account, no ads. The app does not connect to anything."
    ),
}

# code App Store Connect : (textes, langue des captures d'écran). Les captures n'ont pas de texte : les mêmes partout.
LOCALES = {
    "en-US": (EN, "en"), "en-GB": (EN, "en"), "en-AU": (EN, "en"), "en-CA": (EN, "en"),
    "fr-FR": (FR, "fr"), "fr-CA": (FR, "fr"),
}

# « Nouveautés de cette version » : demandé par Apple pour toute mise à jour (pas pour la première version).
_NEWS = {"fr": "Améliorations et corrections.", "en": "Improvements and fixes."}
WHATS_NEW = {code: _NEWS[lang] for code, (_, lang) in LOCALES.items()}

# Ce que les testeurs TestFlight lisent sous « À tester ».
BETA_NOTES = {
    "fr-FR": "À essayer : sur iPhone Duo, pliez-le à moitié et posez-le comme un ordinateur portable (le mur en haut, le sol en bas). "
             "Touchez le feu pour l'attiser, caressez le chat, touchez ailleurs pour les réglages (son, chat, veille). "
             "Dites-nous si le crépitement et le ronronnement sonnent juste, et si l'app chauffe ou consomme trop.",
    "en-US": "Please try: on iPhone Duo, half-fold it and set it down like a laptop (wall on top, floor below). "
             "Tap the fire to stoke it, stroke the cat, tap elsewhere for the settings (sound, cat, sleep timer). "
             "Tell us whether the crackling and the purring sound right, and whether the app runs hot or drains the battery.",
}

REVIEW = (
    "Fireplace is an ambience app: a fireplace with a live, procedurally drawn fire and a sleeping cat. "
    "No account, no network access, no ads, no in-app purchase, no data collected.\n\n"
    "WHAT TO TRY\n"
    "1. Launch the app: the fire burns and crackles (turn the volume up; the sound follows the silent switch).\n"
    "2. Tap the fire: the flames jump, sparks fly, you hear a burst of crackling and feel a haptic tap.\n"
    "3. Stroke the cat on the rug with a finger: it purrs (sound and haptics) and its tail swishes.\n"
    "4. Tap anywhere else: three buttons appear at the bottom for five seconds. Sound on/off, Cat on/off, "
    "Sleep timer (15, 30, 60, 120 minutes, off). When the timer ends the fire dies down to embers and the screen "
    "is allowed to sleep; tap the screen to light it again.\n\n"
    "IPHONE DUO\n"
    "The app is designed for iPhone Duo half folded and set on a table like a laptop: the picture is cut exactly at "
    "the hinge, the upright half shows the wall and the fireplace (the firebox is drawn in perspective), the half "
    "lying flat shows the floor seen from above (hearth, boards, rug, cat). It reads the hinge angle with "
    "onHingeChange only to shade the corner between wall and floor when the device is flat.\n\n"
    "OTHER DEVICES\n"
    "On every other iPhone and on iPad the same picture is split in the middle of the screen. The screen stays "
    "awake while the fire burns (isIdleTimerDisabled), which is the purpose of the app; the sleep timer releases it."
)


def check():
    for code, (m, _) in LOCALES.items():
        assert len(m["name"]) <= 30, (code, "nom", len(m["name"]))
        assert len(m["subtitle"]) <= 30, (code, "sous-titre", len(m["subtitle"]))
        assert len(m["keywords"]) <= 100, (code, "mots-clés", len(m["keywords"]))
        assert len(m["promo"]) <= 170, (code, "promo", len(m["promo"]))
        assert len(m["description"]) <= 4000, (code, "description", len(m["description"]))
    for code, text in BETA_NOTES.items():
        assert len(text) <= 4000, (code, "à tester")
    assert set(WHATS_NEW) == set(LOCALES), "nouveautés : une langue manque"
    assert len(REVIEW) <= 4000, len(REVIEW)


check()

if __name__ == "__main__":
    for code in sorted(LOCALES):
        m = LOCALES[code][0]
        print(code.ljust(8), "| nom", len(m["name"]), "| sous-titre", len(m["subtitle"]), "| mots-clés", len(m["keywords"]),
              "| promo", len(m["promo"]), "| description", len(m["description"]))
    print(len(LOCALES), "langues | notes pour Apple :", len(REVIEW), "caractères")
