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
        "D'UN CLAQUEMENT DE DOIGTS\n"
        "• Claquez deux fois des doigts : les flammes retombent, les braises s'éteignent, la pièce est dans le noir.\n"
        "• Claquez une fois, ou touchez l'écran : une flamme reprend, puis tout le feu.\n"
        "• C'est une option, éteinte tant que vous ne l'avez pas choisie. Le micro n'écoute que ce bruit-là, "
        "sur l'appareil : rien n'est enregistré, rien n'est envoyé.\n\n"
        "DU RELIEF\n"
        "• Tournez un peu le téléphone : le foyer se creuse. On voit une joue de la cheminée, puis l'autre, "
        "les bûches devant les flammes, comme dans une vraie niche.\n\n"
        "LE CHAT\n"
        "• Il respire, remue une oreille, rêve en bougeant une patte.\n"
        "• Caressez-le : il ronronne, et on le sent sous le doigt.\n"
        "• Vous préférez le feu seul ? Le chat peut aller dormir ailleurs.\n\n"
        "POUR LA SOIRÉE, POUR LA NUIT\n"
        "• Une horloge au mur donne l'heure : sur la table de nuit, l'iPhone Duo fait aussi pendule, "
        "même quand il ne reste que des braises.\n"
        "• L'écran reste allumé tant que le feu brûle.\n"
        "• Une veille de 15 minutes : le feu retombe en braises, puis l'écran peut s'éteindre.\n"
        "• Rien devant le feu : les réglages n'apparaissent que si on touche l'écran, et s'effacent seuls.\n\n"
        "FIREPLACE+ (ACHAT UNIQUE, FACULTATIF)\n"
        "• Le décor de Noël : guirlande lumineuse sur l'arche, cadeaux près du tapis, bonnet pour le chat, "
        "et une boîte à musique qui joue « Douce nuit ».\n"
        "• Les veilles longues : 30 minutes, 1 heure, 2 heures.\n"
        "• Les ambiances à venir, sans rien repayer. Pas d'abonnement.\n\n"
        "FAIT POUR L'IPHONE DUO, ET POUR LUI SEUL\n"
        "Fireplace se regarde Duo ouvert, à moitié plié. Duo fermé, l'écran extérieur vous invite simplement à l'ouvrir. "
        "Sur un autre iPhone, l'app ne montre qu'un aperçu : sans pliure, il n'y a pas de coin du feu.\n\n"
        "VOTRE VIE PRIVÉE\n"
        "Aucune donnée collectée, aucun compte, aucune publicité. L'app ne se connecte à rien, sauf à l'App Store pour l'achat."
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
        "AT THE SNAP OF YOUR FINGERS\n"
        "• Snap your fingers twice: the flames sink, the embers fade, the room goes dark.\n"
        "• Snap once, or tap the screen: one flame catches, then the whole fire.\n"
        "• It is an option, off until you turn it on. The microphone listens for that one sound, "
        "on the device: nothing is recorded, nothing is sent.\n\n"
        "REAL DEPTH\n"
        "• Turn the phone a little: the firebox opens up. You see one cheek of the fireplace, then the other, "
        "the logs in front of the flames, as in a real recess.\n\n"
        "THE CAT\n"
        "• It breathes, flicks an ear, twitches a paw in its dreams.\n"
        "• Stroke it: it purrs, and you can feel it under your finger.\n"
        "• Prefer the fire alone? The cat can go and sleep somewhere else.\n\n"
        "FOR THE EVENING, FOR THE NIGHT\n"
        "• A clock on the wall tells the time: on the bedside table, your iPhone Duo doubles as a clock, "
        "even when the fire is down to embers.\n"
        "• The screen stays on as long as the fire burns.\n"
        "• A 15-minute sleep timer: the fire dies down to embers, then the screen may turn off.\n"
        "• Nothing in front of the fire: the settings only appear when you tap the screen, and fade on their own.\n\n"
        "FIREPLACE+ (ONE-TIME PURCHASE, OPTIONAL)\n"
        "• The Christmas décor: fairy lights on the arch, presents by the rug, a hat for the cat, "
        "and a music box that plays Silent Night.\n"
        "• Long sleep timers: 30 minutes, 1 hour, 2 hours.\n"
        "• The ambiences to come, at no extra cost. No subscription.\n\n"
        "MADE FOR IPHONE DUO, AND ONLY FOR IT\n"
        "Fireplace is meant to be watched with the Duo open, half folded. With the Duo closed, the outer screen simply "
        "invites you to open it. On any other iPhone the app only shows a preview: without a fold, there is no fireside.\n\n"
        "YOUR PRIVACY\n"
        "No data collected, no account, no ads. The app connects to nothing but the App Store, for the purchase."
    ),
}

# code App Store Connect : (textes, langue des captures d'écran). Les captures n'ont pas de texte : les mêmes partout.
LOCALES = {
    "en-US": (EN, "en"), "en-GB": (EN, "en"), "en-AU": (EN, "en"), "en-CA": (EN, "en"),
    "fr-FR": (FR, "fr"), "fr-CA": (FR, "fr"),
}

# « Nouveautés de cette version » : demandé par Apple pour toute mise à jour (pas pour la première version).
_NEWS = {
    "fr": "• Une horloge au mur, à gauche de la cheminée : l'iPhone Duo donne l'heure, même quand il ne reste que des braises.\n"
          "• Des craquements refaits, plus proches du bois qui claque dans un vrai feu.\n\n"
          "Merci pour vos retours : ces deux idées viennent de vous.",
    "en": "• A clock on the wall, left of the fireplace: your iPhone Duo tells the time, even when the fire is down to embers.\n"
          "• Reworked crackling, closer to wood snapping in a real fire.\n\n"
          "Thank you for the feedback: both ideas came from you.",
}
WHATS_NEW = {code: _NEWS[lang] for code, (_, lang) in LOCALES.items()}

# Ce que les testeurs TestFlight lisent sous « À tester ».
BETA_NOTES = {
    "fr-FR": "À essayer : sur iPhone Duo, pliez-le à moitié et posez-le comme un ordinateur portable (le mur en haut, le sol en bas). "
             "Touchez le feu pour l'attiser, caressez le chat, touchez ailleurs pour les réglages (son, chat, veille). "
             "Tournez un peu le téléphone : le foyer doit prendre du relief. Fermez le Duo : l'écran extérieur invite à le rouvrir. "
             "Nouveau : le réglage « Clac ». Une fois allumé, claquez deux fois des doigts pour éteindre le feu, une fois "
             "(ou un doigt sur l'écran) pour le rallumer. Dites-nous s'il vous entend bien, et s'il lui arrive de s'éteindre tout seul. "
             "Nouveau dans la 1.1 : une horloge au mur, à gauche de la cheminée, et des craquements refaits. "
             "Dites-nous si le crépitement et le ronronnement sonnent juste, et si l'app chauffe ou consomme trop.",
    "en-US": "Please try: on iPhone Duo, half-fold it and set it down like a laptop (wall on top, floor below). "
             "Tap the fire to stoke it, stroke the cat, tap elsewhere for the settings (sound, cat, sleep timer). "
             "Turn the phone a little: the firebox should gain depth. Close the Duo: the outer screen invites you to open it again. "
             "New: the Snap setting. Once it is on, snap your fingers twice to put the fire out, once (or tap the screen) "
             "to light it again. Tell us whether it hears you well, and whether the fire ever goes out by itself. "
             "New in 1.1: a clock on the wall, left of the fireplace, and reworked crackling. "
             "Tell us whether the crackling and the purring sound right, and whether the app runs hot or drains the battery.",
}

REVIEW = (
    "Fireplace is an ambience app: a fireplace with a live, procedurally drawn fire and a sleeping cat. "
    "No account, no ads, no data collected. One optional non-consumable purchase, Fireplace+ (StoreKit 2).\n\n"
    "WHAT TO TRY\n"
    "1. Launch the app: the fire burns and crackles (turn the volume up; the sound follows the silent switch).\n"
    "2. Tap the fire: the flames jump, sparks fly, you hear a burst of crackling and feel a haptic tap.\n"
    "3. Stroke the cat on the rug with a finger: it purrs (sound and haptics) and its tail swishes.\n"
    "4. Tap anywhere else: five buttons appear at the bottom for five seconds. Sound on/off, Cat on/off, "
    "Sleep timer (15 minutes, off), Snap, Xmas. When the timer ends the fire dies down to embers and the screen "
    "is allowed to sleep; tap the screen to light it again.\n"
    "5. Fireplace+: tap Xmas (or tap Sleep twice) to open the purchase card. It unlocks the Christmas decorations "
    "(shown behind the card as a preview) and the 30, 60 and 120 minute timers. Restore purchases is on the card. "
    "After the purchase, and when the presents are tapped, a short music box tune plays: Silent Night (1818, public "
    "domain), synthesised by us like every other sound in the app.\n"
    "6. Snap (optional, off by default): tap Snap; iOS asks for the microphone. Then snap your fingers twice, less "
    "than a second apart: the fire goes out and the room goes dark. Snap once, or tap the screen: it lights again. "
    "The microphone is used for nothing else, and only while the fire is on screen with this setting on. The sound "
    "is analysed on the device by a small transient detector (an AVAudioEngine input tap); it is never recorded, "
    "stored or sent, and the setting can be turned off with the same button.\n\n"
    "IPHONE DUO\n"
    "The app is designed for iPhone Duo half folded and set on a table like a laptop: the picture is cut exactly at "
    "the hinge, the upright half shows the wall and the fireplace (the firebox is drawn in perspective), the half "
    "lying flat shows the floor seen from above (hearth, boards, rug, cat). It reads the hinge angle with "
    "onHingeChange to shade the corner between wall and floor when the device is flat, and to know when the Duo is "
    "closed: the outer screen then shows a quiet animated page (a small 3D iPhone Duo opening on a table, with the "
    "app's own picture on its screen) inviting the user to open the phone, instead of the fire.\n"
    "Turning the phone moves the point of view inside the firebox (parallax). This uses the gyroscope through "
    "CMMotionManager device motion only; nothing is recorded or sent.\n\n"
    "OTHER IPHONES\n"
    "The app is iPhone only and made for iPhone Duo. On an iPhone without a hinge the app opens on the same quiet "
    "page, which says it is made for iPhone Duo and offers a button, See a preview: the fire then plays with the "
    "picture split in the middle of the screen, and everything above can be tried there. The screen stays "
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
