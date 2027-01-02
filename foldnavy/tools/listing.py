"""La fiche App Store de FoldNavy, en anglais et en français, lue par `release.py` et `iap.py`.

La fiche a été créée et remplie à la main sur App Store Connect (nom, sous-titres, catégories, prix, classification,
achat intégré) : ces textes ne servent qu'à compléter un champ resté vide. Une seule exception, dite par `outdated`
et `stale_notes` : la première description, écrite avant le jeu en ligne, et les textes que ces outils ont eux-mêmes
posés avant le mode Face à face sont remplacés par ceux d'ici.

Lancé seul, vérifie les longueurs imposées par l'App Store :

    python3 foldnavy/tools/listing.py
"""

# Jeux, puis les deux sous-catégories : jeux de société et stratégie.
CATEGORIES = ["GAMES", "GAMES_BOARD", "GAMES_STRATEGY"]

LOCALES = {
    "en-US": {
        "name": "FoldNavy : 3D battleship",
        "subtitle": "Hologram sea battle",
        "promo": "Fold your iPhone Duo halfway and the sea battle rises above the screen. Play the computer, a friend, "
                 "or climb the ranks online. Three full battles are free.",
        "keywords": "naval,warship,fleet,ships,strategy,board game,foldable,fold,online,multiplayer,ranked,pvp,friends",
        "description": """FoldNavy turns a half-folded iPhone Duo into a sea battle you can almost touch.

Set the phone on a table, open it halfway, and the enemy's red board stands up in front of you while your blue sea lies flat. Ships, missile trails and explosions seem to float above the fold.

HOW IT PLAYS
• Place your five ships with a drag, or let the dice do it.
• Touch a square of the red board to aim, let go to fire.
• A hit lets you fire again. Sink the whole enemy fleet to win.

A HOLOGRAM ABOVE THE FOLD
With your permission, the front camera follows your head so the scene keeps its depth when you move. Nothing is recorded or sent, and the game works without it.

PLAY AGAINST PEOPLE
• Face to face: two players, one iPhone. Close it to hide your fleet, hand it over, and watch the other player's shots land on your sea.
• Online: a friendly game against another player.
• Ranked: win points and climb from Cadet to Admiral.
• Friends: invite a Game Center friend, or add a new one.
Online, thirty seconds per shot keep every game lively.

SOUND AND MUSIC
An original score that rises with the battle, and explosions you can feel. Each can be switched off.

ON EVERY SCREEN
Made for iPhone Duo. On other iPhones and on iPad, the game shows the folded phone in perspective and plays the same way.

FREE, AND A PASS IF YOU WANT MORE
Three full battles are free. FoldNavy Pass, a one-time purchase with no subscription, unlocks unlimited battles, alone or online.

No account with us, no ads, nothing collected. Online play uses Game Center.""",
    },
    "fr-FR": {
        "name": "FoldNavy : 3D battleship",
        "subtitle": "Bataille navale en hologramme",
        "promo": "Pliez votre iPhone Duo à moitié : la bataille navale se dresse au-dessus de l'écran. Jouez contre "
                 "l'ordinateur, un ami, ou en classé. Trois batailles offertes.",
        "keywords": "touché coulé,navires,flotte,stratégie,jeu de société,pliable,en ligne,multijoueur,classé,amis,guerre",
        "description": """FoldNavy transforme un iPhone Duo à demi plié en bataille navale que l'on croit pouvoir toucher.

Posez le téléphone sur une table, ouvrez-le à moitié : le plateau rouge de l'ennemi se dresse devant vous, votre mer bleue est à plat. Navires, traînées de missiles et explosions semblent flotter au-dessus de la pliure.

COMMENT ON JOUE
• Placez vos cinq navires d'un glissement du doigt, ou laissez faire le dé.
• Touchez une case du plateau rouge pour viser, relâchez pour tirer.
• Un coup au but donne le droit de rejouer. Coulez toute la flotte ennemie pour gagner.

UN HOLOGRAMME AU-DESSUS DE LA PLIURE
Avec votre accord, la caméra avant suit votre tête pour que la scène garde son relief quand vous bougez. Rien n'est enregistré ni envoyé, et le jeu fonctionne sans.

JOUEZ CONTRE D'AUTRES
• Face à face : deux joueurs, un seul iPhone. Refermez-le pour cacher votre flotte, passez-le, et regardez les tirs de l'autre tomber sur votre mer.
• En ligne : une partie amicale contre un autre joueur.
• Classé : gagnez des points et montez de Mousse à Amiral.
• Amis : invitez un ami Game Center, ou ajoutez-en un.
En ligne, trente secondes par tir : les parties restent vives.

DU SON ET DE LA MUSIQUE
Une musique originale qui monte avec la bataille, et des explosions qui se sentent. Chacune se coupe d'une touche.

SUR TOUS LES ÉCRANS
Pensé pour l'iPhone Duo. Sur les autres iPhone et sur iPad, le jeu montre le téléphone plié en perspective et se joue de la même façon.

GRATUIT, ET UN PASS POUR ALLER PLUS LOIN
Trois batailles complètes sont offertes. Le Pass FoldNavy, un achat unique sans abonnement, débloque des batailles sans limite, seul ou en ligne.

Pas de compte chez nous, pas de publicité, rien n'est collecté. Le jeu en ligne passe par Game Center.""",
    },
}


def outdated(current, mine):
    """Une description à remplacer : celle saisie à la création de la fiche, avant le jeu en ligne (courte, et qui n'en
    dit rien), ou celle que ces outils ont posée avant le mode Face à face (on la reconnaît à sa phrase sur les trente
    secondes). Un texte réécrit à la main n'est ni l'une ni l'autre : il est gardé."""
    text = (current or "").lower()
    first = len(mine) > 1000 and len(text) < 800 and "game center" not in text and "online" not in text and "en ligne" not in text
    ours = ("thirty seconds per shot keep every game lively" in text or "trente secondes par tir : les parties restent vives" in text) \
        and "face to face" not in text and "face à face" not in text
    return first or ours


def stale_notes(current):
    """Les notes de vérification que ces outils ont posées avant le mode Face à face : à remplacer par celles d'ici."""
    text = current or ""
    return text.startswith("FoldNavy is a two-board sea battle") and "Face to face" not in text


# Ce que les testeurs TestFlight lisent sous « À tester ».
BETA_NOTES = {
    "en-US": "Please try: the introduction on the outer screen with the phone closed; the fold check when you open it "
             "halfway; a solo battle; a face-to-face game on one phone; the music and sounds; an online and a ranked game (sign in to Game Center first); inviting a friend; "
             "the Pass screen after three battles and \"Restore purchases\". The purchase is free while testing.",
    "fr-FR": "À essayer : l'accueil sur l'écran extérieur, téléphone fermé ; la vérification de la pliure en l'ouvrant "
             "à moitié ; une bataille en solo ; une partie face à face sur un seul téléphone ; la musique et les sons ; une partie en ligne et une classée (connectez-vous d'abord à Game "
             "Center) ; l'invitation d'un ami ; l'écran du Pass après trois batailles et « Restaurer mes achats ». "
             "L'achat est gratuit en test.",
}

# Notes pour l'équipe de vérification d'Apple.
REVIEW = """FoldNavy is a two-board sea battle designed for a half-folded iPhone Duo. It needs no account of ours and has no server of its own.

How to test on an iPhone Duo: open the phone halfway (between 85° and 125°) and set it on a table. The fold check screen shows the angle; once it stays in the green zone for about a second, the game appears. If the phone is not folded, "Play without folding" appears after 8 seconds and the game plays flat. On other iPhones and on iPad the game is shown flat, in perspective, with the same rules.

Closed phone: on the outer screen the app shows a short introduction with a 3D model of the phone. Opening the phone continues to the game.

Playing: the mode screen opens at launch (and on the second touch of the round button). "Solo" plays against the computer: drag on the blue board to place five ships (or touch the round dice button), then touch a square of the red board and let go to fire. A hit lets you fire again.

"Face to face" is for two players on one iPhone, with no network: each places a fleet in secret, then after each turn a full-screen colour asks to hand the phone over (on an iPhone Duo, closing the phone hides the fleet, and opening it starts the other player's turn).

Online play uses Game Center (GameKit real-time matches): sign in to Game Center in Settings first. "Online" is a casual match. "Ranked" changes a rating (1000 at the start) posted to the leaderboard "Ranked battles" (foldnavy.rating). "Invite a friend" opens the Game Center invitation sheet, "Add a friend" the Game Center friend request. With a single device the search keeps looking until "Cancel" is touched; two devices signed in to different Game Center accounts can play each other. Clocks: 90 seconds to place the fleet, 30 seconds per shot.

Camera: the front camera (TrueDepth face tracking when available) is used only to follow the position of the player's head, to shift the 3D perspective. Frames are processed on the device; nothing is recorded or sent. The game works if access is denied.

In-app purchase: "FoldNavy Pass" (non-consumable, com.padelup.duonavy.pass), bought once, no subscription. Three full battles are free, solo or online. When a fourth battle is started, the Pass screen appears with the price, "Unlock" and "Restore purchases". The Pass unlocks unlimited battles.

Sound: the music and the sound effects can be switched off at the bottom of the mode screen. The music stops by itself when another app is playing audio.

No ads, no analytics, no data collected."""

# Note de l'achat intégré, lue par `iap.py`.
IAP_REVIEW_NOTE = (
    "Optional one-time unlock, no subscription. Three full battles are free (solo or online). To reach the purchase "
    "screen: finish three battles, then start a fourth one (mode card > Solo): the FoldNavy Pass screen appears by "
    "itself, with the price, \"Unlock\" and \"Restore purchases\". The Pass unlocks unlimited battles."
)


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
    assert len(IAP_REVIEW_NOTE) <= 4000, len(IAP_REVIEW_NOTE)


check()

if __name__ == "__main__":
    for code in sorted(LOCALES):
        m = LOCALES[code]
        print(code.ljust(8), "| nom", len(m["name"]), "| sous-titre", len(m["subtitle"]), "| mots-clés", len(m["keywords"]),
              "| promo", len(m["promo"]), "| description", len(m["description"]))
    print(len(LOCALES), "langues | notes pour Apple :", len(REVIEW), "caractères | note de l'achat :", len(IAP_REVIEW_NOTE))
