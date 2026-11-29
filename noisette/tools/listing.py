"""La fiche App Store de ButterPanic (dossier noisette), en français et en anglais.

Écrit `tools/meta/butterpanic.json` (lu par `tools/asc_meta.py`) et `noisette/store/listing.json` (les notes pour Apple,
lues par `clapet/tools/asc_release.py`). Vérifie les longueurs imposées par l'App Store.

python3 noisette/tools/listing.py
"""
import json, os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SITE = "https://foldly.netlify.app/butterpanic/"

FR = {
    "name": "ButterPanic : nappe la poêle",
    "subtitle": "Incline, fais fondre, nappe",
    "promo": "Ton téléphone devient une poêle. Incline-le : le beurre glisse, fond et nappe le fond. Douze poêles, quatre ingrédients, et un contre-la-montre avec classement mondial.",
    "keywords": "gyroscope,adresse,cuisine,beurre,incliner,arcade,chrono,classement,équilibre,chocolat,miel,réflexe",
    "description": """ButterPanic est un jeu d'adresse qui se joue en inclinant ton téléphone, comme une vraie poêle.

Une noisette de beurre attend au milieu. Penche l'appareil : elle glisse, fond et laisse un voile doré derrière elle. Ton but : napper tout le fond, jusqu'au dernier recoin, le plus vite possible. Trois étoiles si tu es rapide.

TOUT AU GYROSCOPE
• Aucun bouton pendant la partie : la poêle à l'écran suit ta main.
• Tu sens le beurre glisser grâce aux vibrations, et tu l'entends grésiller sur le feu.
• Choisis ta position de jeu : assis, debout ou allongé, « Recentrer » la prend comme repos.
• Pas envie de bouger ? Fais glisser ton doigt sur la poêle.

DOUZE POÊLES, DOUZE PIÈGES
La crêpière pour apprendre, puis le wok creux où le beurre retombe au centre, la poêle bombée où il file vers les bords, le gril à rainures, le moule à savarin et son trou, la tomate cerise qui roule et te bouscule, le réchaud bancal qui penche tout seul…

QUATRE INGRÉDIENTS
• Le beurre : l'équilibre parfait.
• Le miel : lent et collant, il s'étale large.
• Le chocolat : il fige dès qu'il s'arrête, il faut un coup sec pour le décoller.
• L'huile : elle file et rebondit partout.
Chaque ingrédient change la physique, et a sa propre série d'étoiles.

CONTRE LA MONTRE
Enchaîne les poêles sur un seul chrono, sans pause, et compare ton temps au monde entier dans le classement Game Center.

BONUS : LES CRÊPES SAUTÉES
Un coup de poignet vers le haut : la crêpe saute, se retourne, et tu dois la rattraper. Combien d'affilée ?

POUR TOUS LES ÉCRANS
iPhone, iPad et iPhone Duo. Sur un écran large, la poêle prend toute la hauteur et les commandes se rangent à côté.

GRATUIT, SANS PUBLICITÉ
Les quatre premières poêles au beurre et le premier contre-la-montre sont gratuits. Le Pass ButterPanic, un achat unique et facultatif, sans abonnement, débloque les douze poêles, les trois autres ingrédients et le grand contre-la-montre.

TA VIE PRIVÉE
Aucune donnée collectée, aucun compte, aucune publicité. Tes records restent sur ton appareil.""",
}

EN = {
    "name": "ButterPanic: Tilt the Pan",
    "subtitle": "Tilt, melt, coat it all",
    "promo": "Your phone becomes a pan. Tilt it: the butter slides, melts and coats the bottom. Twelve pans, four ingredients, and a time attack with a world ranking.",
    "keywords": "gyroscope,tilt,skill,cooking,butter,arcade,time attack,leaderboard,balance,chocolate,honey,reflex",
    "description": """ButterPanic is a skill game you play by tilting your phone, just like a real pan.

A knob of butter sits in the middle. Tip the device: it slides, melts and leaves a golden film behind it. Your goal: coat the whole bottom, down to the last corner, as fast as you can. Three stars if you are quick.

ALL GYROSCOPE
• No buttons while you play: the pan on screen follows your hand.
• You feel the butter slide through the haptics, and hear it sizzle over the flame.
• Play in any position: sitting, standing or lying down, "Recentre" takes it as rest.
• Do not feel like moving? Drag your finger on the pan.

TWELVE PANS, TWELVE TRICKS
The crêpe pan to learn, then the curved wok where butter slides back to the centre, the warped pan where it runs to the edges, the ridged grill, the ring mould and its hole, the cherry tomato that rolls and shoves you, the wobbly stove that leans on its own…

FOUR INGREDIENTS
• Butter: the perfect balance.
• Honey: slow and sticky, it spreads wide.
• Chocolate: it sets the moment it stops, and needs a sharp tilt to break free.
• Oil: it shoots off and bounces everywhere.
Each ingredient changes the physics and has its own set of stars.

TIME ATTACK
Chain the pans on a single clock, with no break, and compare your time with the whole world on the Game Center leaderboard.

BONUS: CRÊPE FLIP
A flick of the wrist upwards: the crêpe jumps, flips over, and you have to catch it. How many in a row?

FOR EVERY SCREEN
iPhone, iPad and iPhone Duo. On a wide screen the pan takes the full height and the controls sit beside it.

FREE, NO ADS
The first four pans with butter and the first time attack are free. The ButterPanic Pass, a single optional purchase with no subscription, unlocks all twelve pans, the three other ingredients and the long time attack.

YOUR PRIVACY
No data collected, no account, no ads. Your best times stay on your device.""",
}

# code App Store Connect : textes
LOCALES = {
    "fr-FR": FR, "fr-CA": FR,
    "en-US": EN, "en-GB": EN, "en-AU": EN, "en-CA": EN,
}

REVIEW = (
    "ButterPanic is a skill game. The device is the frying pan: tilting it makes a knob of butter slide, melt and coat the "
    "bottom of the pan; the level ends when the whole bottom is coated, and the time gives 1 to 3 stars.\n\n"
    "HOW TO PLAY DURING REVIEW: tap a pan on the menu, then \"Let's go!\". Tilt the device to move the butter. If the device "
    "cannot be tilted (on a desk, or in a simulator), drag a finger on the pan instead: it tilts that way. The game uses the "
    "device motion sensors (Core Motion) only; no permission prompt is shown and nothing is recorded or sent.\n\n"
    "The app is free with no ads. There is a single optional in-app purchase, the ButterPanic Pass (non-consumable, "
    "com.padelup.noisette.full). The first 4 pans with butter and the short time attack are free. Tapping a pan or an "
    "ingredient marked \"Pass\" on the menu, or the \"The Pass: unlock everything\" button under the pans, opens the purchase "
    "screen; \"Restore purchase\" is on the same screen. The Pass unlocks all 12 pans, the three other ingredients (honey, "
    "chocolate, oil) and the long time attack.\n\n"
    "BONUS MODE (\"Bonus: crêpe flip\" on the menu): a quick upward flick of the device makes the crêpe jump and flip; "
    "tilting brings it back over the pan. Without moving the device: swipe up on the screen to flip, drag to tilt.\n\n"
    "Game Center: the two time-attack modes post the total time, and the bonus mode posts its score, to three leaderboards "
    "(butterpanic.sprint, butterpanic.marathon and butterpanic.crepes). The app never shows a Game Center sign-in screen at launch; it appears only if the player taps a "
    "trophy button while signed out. The game is fully playable without Game Center."
)


def main():
    for code, m in LOCALES.items():
        assert len(m["name"]) <= 30, (code, "name", len(m["name"]))
        assert len(m["subtitle"]) <= 30, (code, "subtitle", len(m["subtitle"]))
        assert len(m["keywords"]) <= 100, (code, "keywords", len(m["keywords"]))
        assert len(m["promo"]) <= 170, (code, "promo", len(m["promo"]))
        assert len(m["description"]) <= 4000, (code, "description")
    assert len(REVIEW) <= 4000, len(REVIEW)
    meta = {"support": SITE, "locales": LOCALES}
    with open(os.path.join(ROOT, "tools", "meta", "butterpanic.json"), "w", encoding="utf-8") as f:
        json.dump(meta, f, ensure_ascii=False, indent=1)
        f.write("\n")
    listing = {code: {"name": m["name"], "subtitle": m["subtitle"], "promotionalText": m["promo"],
                      "keywords": m["keywords"], "description": m["description"]} for code, m in LOCALES.items()}
    listing["reviewNotes"] = REVIEW
    os.makedirs(os.path.join(ROOT, "noisette", "store"), exist_ok=True)
    with open(os.path.join(ROOT, "noisette", "store", "listing.json"), "w", encoding="utf-8") as f:
        json.dump(listing, f, ensure_ascii=False, indent=2)
        f.write("\n")
    for code in ("fr-FR", "en-US"):
        m = LOCALES[code]
        print(code, "nom", len(m["name"]), "sous-titre", len(m["subtitle"]), "mots-clés", len(m["keywords"]), "promo", len(m["promo"]), "description", len(m["description"]))
    print(len(LOCALES), "langues, notes pour Apple :", len(REVIEW), "caractères")


if __name__ == "__main__":
    main()
