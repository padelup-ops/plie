"""La fiche App Store de Punching (nom de code : Pichenette), en français et en anglais.

Écrit `tools/meta/pichenette.json` (lu par `tools/asc_meta.py`) et `pichenette/store/listing.json` (les notes pour
Apple, lues par `clapet/tools/asc_release.py`). Vérifie les longueurs imposées par l'App Store.

python3 pichenette/tools/listing.py
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SITE = "https://foldly.netlify.app/pichenette/"

FR = {
    "name": "Punching: Who's the Strongest?",
    "subtitle": "Frappe l'écran, vise le 999",
    "promo": "Appuie sur le bouton, le ballon descend : frappe l'écran d'un doigt. L'accéléromètre note ton coup de 0 à 999. Trois coups par partie. Feras-tu sonner la cloche ?",
    "keywords": "force,doigt,frapper,punching-ball,boxe,machine,fête foraine,score,record,défi,amis,soirée,arcade",
    "description": """Punching, c'est la machine à coup de poing de la fête foraine, pour le doigt.

Appuie sur le gros bouton rouge : le ballon se décroche et descend. Tiens ton iPhone dans une main et frappe l'écran d'un doigt de l'autre. L'accéléromètre mesure le choc, le ballon repart s'accrocher en haut de la borne et l'afficheur compte ton score, de 000 à 999. À 999, la cloche sonne.

TROIS COUPS PAR PARTIE
• Comme sur les vraies machines, tu as trois coups.
• Le meilleur des trois est retenu.
• Ton record reste affiché sur la borne.

UNE VRAIE MESURE
• Le choc est lu par l'accéléromètre de l'iPhone, cent fois par seconde.
• C'est la sécheresse du coup qui fait le score, pas le poids de la main.
• Secouer le téléphone ne rapporte rien : seul le coup de doigt compte.

DIX RANGS À GRAVIR
Poids plume, Échauffement, Pichenette, Jab, Crochet, Uppercut, Coup de massue, Marteau-pilon, Bulldozer… et tout en haut, K.-O. Chaque rang a sa couleur sur l'échelle lumineuse de la borne.

CINQ LIEUX
• Salle de boxe.
• Salle d'arcade, sous les néons.
• Fête foraine, la nuit.
• Toit de la ville.
• Entrepôt.

À TOI, PUIS À TES AMIS
• Bats ton record, puis passe le téléphone : qui est le plus fort ?
• Partage ton score en un geste.

GRATUIT
Le jeu est gratuit et sans compte. Une publicité passe de temps en temps entre deux parties, jamais pendant tes trois coups. L'achat unique Punching Pro retire toutes les publicités, pour toujours. Ton record reste sur ton appareil.

DEUX CONSEILS
• Tiens bien ton téléphone et frappe du bout du doigt, jamais avec le poing ni avec un objet.
• La borne lance des éclairs lumineux quand le score monte. Le réglage « Réduire les animations » de l'iPhone les coupe.""",
}

EN = {
    "name": "Punching: Who's the Strongest?",
    "subtitle": "Hit the screen, score 999",
    "promo": "Press the button, the bag drops: hit the screen with one finger. The accelerometer scores your hit from 0 to 999. Three hits a game. Can you ring the bell?",
    "keywords": "strength,finger,tap,hit,punching bag,boxing,machine,arcade,funfair,score,record,party,challenge",
    "description": """Punching is the funfair boxing machine, for your finger.

Press the big red button: the bag unlatches and drops. Hold your iPhone in one hand and hit the screen with one finger of the other. The accelerometer measures the hit, the bag swings back up into the cabinet and the display counts your score, from 000 to 999. At 999, the bell rings.

THREE HITS A GAME
• Just like the real machines, you get three hits.
• The best of the three counts.
• Your best score stays lit on the cabinet.

A REAL MEASUREMENT
• The hit is read by the iPhone's accelerometer, a hundred times a second.
• A sharp hit scores more than a heavy one.
• Shaking the phone earns nothing: only the finger hit counts.

TEN RANKS TO CLIMB
Featherweight, Warm-up, Flick, Jab, Hook, Uppercut, Sledgehammer, Pile driver, Bulldozer… and at the very top, Knockout. Each rank has its colour on the cabinet's light ladder.

FIVE VENUES
• Boxing gym.
• Arcade, under the neon lights.
• Funfair by night.
• City rooftop.
• Warehouse.

YOU, THEN YOUR FRIENDS
• Beat your best, then pass the phone around: who's the strongest?
• Share your score in one tap.

FREE
The game is free, with no account. An ad plays between two games from time to time, never during your three hits. The one-time purchase Punching Pro removes all ads, forever. Your best score stays on your device.

TWO TIPS
• Hold your phone firmly and hit with your fingertip, never with your fist or an object.
• The cabinet flashes its lights while the score counts up. The iPhone setting "Reduce Motion" turns the flashes off.""",
}

# La version en préparation.
VERSION = "1.0"

# code App Store Connect : textes
LOCALES = {
    "fr-FR": FR, "fr-CA": FR,
    "en-US": EN, "en-GB": EN, "en-AU": EN, "en-CA": EN,
}

REVIEW = (
    "Punching is a finger strength tester styled as a funfair boxing machine. The player holds the iPhone in one hand and taps "
    "the screen once with a fingertip of the other hand. The app reads the accelerometer (Core Motion device motion, 100 Hz) in a "
    "short window around the touch and turns the peak of the tap into a score from 0 to 999 (100 points per g). The score is "
    "shown on the cabinet's display, a ladder of ten lamps lights up to the score, and a bell rings at 999.\n\n"
    "HOW TO PLAY DURING REVIEW: tap \"Play\" on the home screen, then tap the round red button: the punching bag drops. Tap "
    "anywhere on the screen with one finger while holding the device in the other hand (it must be a real device held in the "
    "hand: on a table or in the Simulator there is nothing to measure). The display counts up to the score and the rank is "
    "shown. A game is three hits: the red button brings the bag down again for hits 2 and 3, then the best of the three is "
    "shown with the share button (standard share sheet, a short text) and \"Again\". The arrow at the top left goes back home.\n\n"
    "An ordinary fingertip tap, like tapping on a table, already gives a score of around 100; nothing in the app asks for more "
    "than a fingertip tap, and the app reminds the player to hold the phone firmly. If the phone was already being shaken before "
    "the tap, the measurement is refused and the app asks the player to hold the phone still.\n\n"
    "The five square buttons on the home screen change the scenery (boxing gym, arcade, funfair by night, city rooftop, "
    "warehouse); they are all free. The best score and the chosen scenery are stored on the device only (UserDefaults).\n\n"
    "ADS AND PURCHASE: the app is free, with no account. It shows a full-screen ad (Google AdMob interstitial) between two games "
    "from time to time: only when the player taps \"Again\" after the third hit, at most once every two games and never twice "
    "within 90 seconds, never during a game. At first launch the app shows Google's consent message where the law requires it, "
    "then the iOS tracking question (App Tracking Transparency); ads work either way. One in-app purchase, Punching Pro "
    "(non-consumable, com.padelup.pichenette.pro), removes all ads forever. Its card opens from \"Play without ads\" under the "
    "PLAY button on the home screen; Restore Purchases and, where required, the ad privacy choices are on the same card.\n\n"
    "FLASHING LIGHTS: while the score counts up, the cabinet's lights flash for about two seconds, below three flashes per "
    "second. The flashes are turned off when Reduce Motion is enabled in iOS Settings."
)


def main():
    for code, m in LOCALES.items():
        assert len(m["name"]) <= 30, (code, "name", len(m["name"]))
        assert len(m["subtitle"]) <= 30, (code, "subtitle", len(m["subtitle"]))
        assert len(m["keywords"]) <= 100, (code, "keywords", len(m["keywords"]))
        assert len(m["promo"]) <= 170, (code, "promo", len(m["promo"]))
        assert len(m["description"]) <= 4000, (code, "description")
    assert len(REVIEW) <= 4000, len(REVIEW)
    with open(os.path.join(ROOT, "tools", "meta", "pichenette.json"), "w", encoding="utf-8") as f:
        json.dump({"support": SITE, "version": VERSION, "locales": LOCALES}, f, ensure_ascii=False, indent=1)
        f.write("\n")
    listing = {code: {"name": m["name"], "subtitle": m["subtitle"], "promotionalText": m["promo"],
                      "keywords": m["keywords"], "description": m["description"]} for code, m in LOCALES.items()}
    listing["reviewNotes"] = REVIEW
    os.makedirs(os.path.join(ROOT, "pichenette", "store"), exist_ok=True)
    with open(os.path.join(ROOT, "pichenette", "store", "listing.json"), "w", encoding="utf-8") as f:
        json.dump(listing, f, ensure_ascii=False, indent=2)
        f.write("\n")
    for code in ("fr-FR", "en-US"):
        m = LOCALES[code]
        print(code, "nom", len(m["name"]), "sous-titre", len(m["subtitle"]), "mots-clés", len(m["keywords"]), "promo", len(m["promo"]), "description", len(m["description"]))
    print(len(LOCALES), "langues, notes pour Apple :", len(REVIEW), "caractères")


if __name__ == "__main__":
    main()
