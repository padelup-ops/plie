"""La fiche App Store de Lucarne, en français et en anglais.

Écrit `tools/meta/lucarne.json` (lu par `tools/asc_meta.py`) et `lucarne/store/listing.json` (les notes pour Apple,
lues par `clapet/tools/asc_release.py`). Vérifie les longueurs imposées par l'App Store.

python3 lucarne/tools/listing.py
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SITE = "https://foldly.netlify.app/lucarne/"

FR = {
    "name": "Lucarne : le ballon, c'est toi",
    "subtitle": "Esquive, saute, marque",
    "promo": "Tu n'es pas un joueur : tu es le ballon. Esquive toute une équipe, saute les tacles, arme ta frappe dans la surface. Chaque but te fait monter d'un niveau.",
    "keywords": "football,foot,ballon,but,arcade,esquive,tacle,gardien,tir,adresse,sport,réflexe,sans fin,stade",
    "description": """Dans Lucarne, tu n'es pas un joueur. Tu es le ballon.

Tu roules, tu sautes, tu files entre les défenseurs, et tu vas te loger tout seul au fond des filets. En face, une équipe entière te court après, tacle, et te dégage en touche. Si tu sors du terrain, la partie est finie.

ALLER LE PLUS LOIN POSSIBLE
• Chaque but te fait monter d'un niveau.
• L'équipe d'en face revient plus nombreuse, plus pressante, plus rapide, et ses tacles labourent la pelouse.
• Il n'y a pas de dernier niveau : jusqu'où iras-tu ?

DES GESTES SIMPLES
• Balaie l'écran du doigt : le ballon suit ton geste. Plus le geste est long, plus il va vite.
• Touche l'écran : il saute par-dessus les tacles glissés.
• Dans la surface, le jeu se fige : tire le doigt en arrière, vise, relâche. Trop fort, ça passe au-dessus de la barre.
• Le ballon décolle dans la surface ? Reprends-le de volée.
• Un tutoriel te montre tout en jouant, et tu règles la vitesse du ballon à ton goût.

DES GESTES QUI COMPTENT
En pleine lucarne, boulet de canon, reprise de volée, tacle esquivé, saute-mouton, crochet, sauvetage sur la ligne : chaque geste réussi rapporte des points, et davantage quand tu les enchaînes. Monte en rang, de débutant à légende, bats ton record et revois tes temps forts à la fin de chaque partie.

SIX BALLONS, QUATRE STADES
Débloque de nouveaux ballons à force de marquer des points, et joue de nuit sous les projecteurs, au crépuscule ou en plein jour.

POUR TOUS LES ÉCRANS
iPhone et iPad.

GRATUIT
Le jeu est gratuit et sans compte. Une publicité s'affiche de temps en temps entre deux parties, jamais pendant le jeu.

LUCARNE PRO
Un achat unique retire toutes les publicités, pour toujours.

TA VIE PRIVÉE
Tes records restent sur ton appareil. Les publicités sont fournies par Google AdMob, selon les choix que tu fais au premier lancement.""",
}

EN = {
    "name": "Lucarne: You Are the Ball",
    "subtitle": "Dodge, jump, score",
    "promo": "You are not a player: you are the ball. Dodge a whole team, jump the tackles, wind up your shot in the box. Every goal takes you up a level.",
    "keywords": "football,soccer,ball,goal,arcade,dodge,tackle,keeper,shot,skill,sports,reflex,endless,stadium",
    "description": """In Lucarne you are not a player. You are the ball.

You roll, you jump, you slip between defenders, and you tuck yourself into the back of the net. Facing you, a whole team chases you, tackles, and boots you into touch. Leave the pitch and the run is over.

GO AS FAR AS YOU CAN
• Every goal takes you up a level.
• The other team comes back bigger, pressing harder, running faster, and its tackles scar the pitch.
• There is no last level: how far will you go?

SIMPLE MOVES
• Sweep your finger: the ball follows your move. The longer the sweep, the faster it goes.
• Tap the screen: it jumps over sliding tackles.
• In the box, the game freezes: pull your finger back, aim, let go. Too hard and it sails over the bar.
• The ball goes up in the box? Hit it on the volley.
• A tutorial teaches you everything as you play, and you set the ball speed to your taste.

MOVES THAT COUNT
Top corner, thunderbolt, volley, tackle dodged, leapfrog, side-step, saved on the line: every move you pull off scores points, and more when you chain them. Climb the ranks from rookie to legend, beat your best, and watch your highlights at the end of each run.

SIX BALLS, FOUR STADIUMS
Unlock new balls as you score points, and play at night under the floodlights, at dusk or in broad daylight.

FOR EVERY SCREEN
iPhone and iPad.

FREE
The game is free, with no account. An ad shows from time to time between two runs, never during play.

LUCARNE PRO
A one-time purchase removes all ads, forever.

YOUR PRIVACY
Your best scores stay on your device. Ads are provided by Google AdMob, following the choices you make on first launch.""",
}

# La version en préparation et ce qu'elle apporte (« Nouveautés » de la fiche), au plus 4 000 signes.
VERSION = "1.1"
FR["whatsNew"] = """• Frappe de partout : un grand coup de pouce très vif vers le but, et le ballon part.
• Tirs à effet : un geste courbe, ou un balayage de côté pendant le vol, fait tourner la frappe.
• Jauge de feu : elle monte au fil de la partie et rend tes frappes plus fortes. Pleine, c'est la frappe de feu, qui renverse tout sur son passage.
• Le saut répond toujours, même en pleine action, et d'un doigt pendant que l'autre fait rouler le ballon.
• L'équipe d'en face court plus vite et presse plus tôt : à toi de tenir."""
EN["whatsNew"] = """• Shoot from anywhere: one long, very sharp flick towards goal and the ball is off.
• Curled shots: a curved flick, or a sideways sweep during the flight, bends the shot.
• Fire gauge: it rises as the run goes on and makes your shots stronger. When full, it's the fire shot, knocking over everything in its way.
• The jump always answers, even in the thick of it, and with one finger while the other keeps the ball rolling.
• The other team runs faster and presses sooner: hold on."""

# code App Store Connect : textes
LOCALES = {
    "fr-FR": FR, "fr-CA": FR,
    "en-US": EN, "en-GB": EN, "en-AU": EN, "en-CA": EN,
}

REVIEW = (
    "Lucarne is an arcade football game where the player IS the ball. The run is endless: score as many goals as possible; "
    "each goal raises the level (the opposing team gets more players, faster, pressing harder). The run ends when the ball "
    "leaves the pitch.\n\n"
    "HOW TO PLAY DURING REVIEW: tap \"Play\" on the home screen. The first run is a short interactive tutorial with an animated "
    "hand (the opposing team stands still): sweep a finger to send the ball rolling (it follows the finger; a slow drag does nothing), tap without moving to jump, roll into the penalty "
    "box, then pull the finger back and release to shoot (like a slingshot). \"Skip\" is at the top of the tutorial card, and "
    "\"How to play\" on the home screen replays it. After the tutorial, the real game starts: opponents chase the ball, slide-tackle "
    "(jump over them) and kick it towards the touchline.\n\n"
    "The score at the top is goals scored versus the opposing team (which never scores); the smaller number is the points earned by "
    "moves such as dodging a tackle or scoring in the top corner. Settings (home screen and pause menu) has one slider for the "
    "ball speed.\n\n"
    "ADS AND PURCHASE: the app is free and has no account. A full-screen ad (Google AdMob) may show when the player taps "
    "\"Play again\" on the end-of-run card, at most every other run and never during play. One non-consumable in-app purchase, "
    "\"Lucarne Pro\", removes all ads forever; its card opens from the home screen, from Settings and from the end-of-run card, "
    "and has a \"Restore purchases\" button. On first launch the app shows Google's consent message where the law requires it, "
    "then the App Tracking Transparency prompt. Best scores and settings are stored on the device only. The share button on "
    "the end screen opens the standard share sheet with a short text."
)


def main():
    for code, m in LOCALES.items():
        assert len(m["name"]) <= 30, (code, "name", len(m["name"]))
        assert len(m["subtitle"]) <= 30, (code, "subtitle", len(m["subtitle"]))
        assert len(m["keywords"]) <= 100, (code, "keywords", len(m["keywords"]))
        assert len(m["promo"]) <= 170, (code, "promo", len(m["promo"]))
        assert len(m["description"]) <= 4000, (code, "description")
    assert len(REVIEW) <= 4000, len(REVIEW)
    with open(os.path.join(ROOT, "tools", "meta", "lucarne.json"), "w", encoding="utf-8") as f:
        json.dump({"support": SITE, "version": VERSION, "locales": LOCALES}, f, ensure_ascii=False, indent=1)
        f.write("\n")
    listing = {code: {"name": m["name"], "subtitle": m["subtitle"], "promotionalText": m["promo"],
                      "keywords": m["keywords"], "description": m["description"]} for code, m in LOCALES.items()}
    listing["reviewNotes"] = REVIEW
    os.makedirs(os.path.join(ROOT, "lucarne", "store"), exist_ok=True)
    with open(os.path.join(ROOT, "lucarne", "store", "listing.json"), "w", encoding="utf-8") as f:
        json.dump(listing, f, ensure_ascii=False, indent=2)
        f.write("\n")
    for code in ("fr-FR", "en-US"):
        m = LOCALES[code]
        print(code, "nom", len(m["name"]), "sous-titre", len(m["subtitle"]), "mots-clés", len(m["keywords"]), "promo", len(m["promo"]), "description", len(m["description"]))
    print(len(LOCALES), "langues, notes pour Apple :", len(REVIEW), "caractères")


if __name__ == "__main__":
    main()
