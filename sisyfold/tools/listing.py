"""La fiche App Store de Sisyfold, en français et en anglais.

Ces textes sont ceux de `store/fiche.md`. Les outils de mise en vente complètent les champs restés vides, et
remplacent une ancienne version de ces mêmes textes (voir OURS). Ce qui a été saisi à la main n'est jamais remplacé.

Lancé seul, vérifie les longueurs imposées par l'App Store et écrit les textes dans store/fiche.md :

    python3 sisyfold/tools/listing.py            (vérifie)
    python3 sisyfold/tools/listing.py --fiche    (vérifie, puis réécrit les tableaux de store/fiche.md)
"""
import hashlib
import pathlib
import re
import sys

BUNDLE = "com.padelup.sisyfold"
SKU = "sisyfold-001"

# Jeux, puis Divertissement.
CATEGORIES = ["GAMES", "ENTERTAINMENT"]

LOCALES = {
    "fr-FR": {
        "name": "Sisyfold – Sois la colline",
        "subtitle": "Plie pour faire tomber Sisyphe",
        "promo": "Sisyphe pousse son rocher vers le sommet. Toi, tu es la colline : plie ton iPhone Duo, la pente se dresse "
                 "et tout dévale. Sans compte ni publicité.",
        "keywords": "duo,pliable,charnière,rocher,mythe,grec,mythologie,physique,arcade,drôle,antique,vase,pente,montagne",
        "description": """Sisyphe pousse son rocher vers le sommet. D'habitude, c'est lui qu'on plaint. Ici, tu es la colline.

Sisyfold est un jeu fait pour l'iPhone Duo. La charnière est le pied de la colline : à plat, Sisyphe monte ; plie le téléphone, le versant se dresse sous ses pieds, il lâche prise et dévale avec son rocher jusqu'au bord de l'écran. Remets à plat : il se relève et recommence. Évidemment.

TU ES LA COLLINE
Pas de bouton, pas de manette : on joue en pliant le téléphone. Un pli franc au bon moment, et tout redescend.

DÉFI
Plus Sisyphe tombe de haut, plus tu marques. Une pente levée d'un coup compte double. Une chute tout près du sommet compte triple. Mais à chaque chute il pousse plus vite et tient des pentes plus raides. S'il atteint le sommet, il est libre : la partie est finie.

ÉTERNITÉ
Ni score ni fin. Au sommet, le rocher repart tout seul, comme dans le mythe. À laisser tourner, à plier de temps en temps.

UN VASE GREC QUI BOUGE
Figures noires sur argile, frise de grecques, olivier, colonne et couronne de laurier : tout est dessiné par le code, image par image. Une lyre joue, la pierre gronde, Sisyphe grommelle.

BON À SAVOIR
• Pensé pour l'iPhone Duo (iOS 27.1 ou plus récent), tenu couché, la charnière au milieu.
• Sur un iPhone sans charnière, glisse un doigt vers le haut : la colline se lève à l'écran.
• Si tu gardes le téléphone plié, Sisyphe attend au pied de la pente. Il n'est pas idiot.
• Français et anglais.

RIEN NE QUITTE TON TÉLÉPHONE
Pas de compte, pas de réseau, pas de publicité, pas d'achat, aucune donnée collectée.""",
    },
    "en-US": {
        "name": "Sisyfold – Be the Hill",
        "subtitle": "Fold to topple Sisyphus",
        "promo": "Sisyphus pushes his boulder to the summit. You are the hill: fold your iPhone Duo, the slope rises "
                 "and down he goes. No account, no ads.",
        "keywords": "duo,foldable,hinge,boulder,myth,greek,mythology,physics,arcade,funny,ancient,vase,slope,mountain",
        "description": """Sisyphus pushes his boulder to the summit. Usually he is the one we feel sorry for. Here, you are the hill.

Sisyfold is a game made for iPhone Duo. The hinge is the foot of the hill: flat, Sisyphus climbs; fold the phone, the slope rises under his feet, he loses his grip and tumbles down with his boulder to the edge of the screen. Lay it flat again: he gets up and starts over. Of course he does.

YOU ARE THE HILL
No buttons, no controller: you play by folding the phone. One sharp fold at the right moment, and down it all goes.

CHALLENGE
The higher Sisyphus falls from, the more you score. A slope raised all at once counts double. A fall right below the summit counts triple. But after every fall he pushes faster and holds steeper slopes. If he reaches the summit, he is free: game over.

ETERNITY
No score, no end. At the summit the boulder rolls back on its own, as in the myth. Leave it running, fold now and then.

A GREEK VASE THAT MOVES
Black figures on clay, a meander frieze, an olive tree, a column and a laurel wreath: everything is drawn by code, frame by frame. A lyre plays, the stone rumbles, Sisyphus grumbles.

GOOD TO KNOW
• Designed for iPhone Duo (iOS 27.1 or later), held in landscape with the hinge in the middle.
• On an iPhone without a hinge, drag a finger up: the hill rises on screen.
• If you keep the phone folded, Sisyphus waits at the foot of the slope. He is no fool.
• English and French.

NOTHING LEAVES YOUR PHONE
No account, no network, no ads, no purchases, no data collected.""",
    },
}

# Ce que les testeurs TestFlight lisent sous « À tester ».
BETA_NOTES = {
    "fr-FR": "À essayer sur iPhone Duo, ouvert et tenu couché : Défi, puis plier le téléphone quand Sisyphe a passé la charnière "
             "(il doit dévaler et les points s'afficher) ; garder le téléphone plié (il attend au pied de la pente) ; refermer "
             "le téléphone en pleine partie (pause, puis reprise en le rouvrant) ; Éternité ; les réglages du bouton pause. "
             "Sur un iPhone sans charnière : glisser un doigt vers le haut.",
    "en-US": "Please try on iPhone Duo, open and held in landscape: Challenge, then fold the phone once Sisyphus is past the hinge "
             "(he should tumble down and points should show); keep the phone folded (he waits at the foot of the slope); close "
             "the phone mid-game (pause, then resume when reopened); Eternity; the settings behind the pause button. "
             "On an iPhone without a hinge: drag a finger up.",
}

# Notes pour l'équipe de vérification d'Apple (celles de store/fiche.md).
REVIEW = """Sisyfold is a small physics game designed for iPhone Duo. Sisyphus pushes his boulder from left to right; the player is the hill. It needs no account and no network. Only the best score and three settings are stored, on the device.

How to play on iPhone Duo: open the phone, hold it flat in landscape, tap CHALLENGE. Sisyphus climbs toward the column on the right. Once he is past the hinge, fold the phone by 20 to 40 degrees (lift the right half): the ground on that half becomes a slope, he loses his grip, tumbles back with the boulder and you score. Lay the phone flat and he starts again. If he reaches the summit, the game ends. ETERNITY is the same without score or ending.

The hinge angle is read with the system hinge API (SwiftUI onHingeChange, iOS 27.1). It is only used to compute the slope; it is neither stored nor sent. With the Duo closed, the app shows a short message asking to unfold it.

On an iPhone without a hinge the game is fully playable: hold it in landscape and drag a finger upward anywhere on the scene to raise the hill; release to lay it flat.

All graphics and sounds are generated by the app's own code; there are no third-party assets. The character and setting come from the ancient Greek myth of Sisyphus, drawn in the style of black-figure pottery. No ads, no purchases, no analytics, no data collected."""

# Les versions précédentes de nos descriptions et de nos notes (empreintes). Un champ de la fiche qui contient encore
# l'une d'elles est mis à jour ; un texte inconnu a été écrit à la main, il est gardé.
# Avant de changer un de ces textes, ajouter ici l'empreinte de l'ancien : `python3 sisyfold/tools/listing.py --empreintes`.
OURS = set()


def mark(text):
    return hashlib.sha256(text.strip().replace("\r\n", "\n").encode()).hexdigest()[:16]


def outdated(current, wanted):
    """Ce champ contient une ancienne version de notre propre texte."""
    return mark(current or "") in OURS and mark(current) != mark(wanted)


LIMITS = {"name": 30, "subtitle": 30, "keywords": 100, "promo": 170, "description": 4000}
LABELS = {"name": "Nom", "subtitle": "Sous-titre", "promo": "Texte promotionnel", "keywords": "Mots-clés"}


def check():
    for code, m in LOCALES.items():
        for field, limit in LIMITS.items():
            assert len(m[field]) <= limit, (code, field, len(m[field]), limit)
        assert not m["keywords"].endswith(","), code
        # Un mot-clé déjà dans le nom ou le sous-titre est une place perdue.
        for word in m["keywords"].split(","):
            assert word.lower() not in (m["name"] + " " + m["subtitle"]).lower(), (code, "déjà dans le nom", word)
    for code, text in BETA_NOTES.items():
        assert code in LOCALES and len(text) <= 4000, (code, "à tester")
    assert len(REVIEW) <= 4000, len(REVIEW)


def tables():
    """Les tableaux et descriptions de la fiche, pour store/fiche.md."""
    names = {"fr-FR": "français", "en-US": "anglais (États-Unis)"}
    out = []
    for code, m in LOCALES.items():
        out.append(f"### Textes : {names[code]}\n")
        out.append("| Champ | Texte |\n| --- | --- |")
        for field in ("name", "subtitle", "promo", "keywords"):
            out.append(f"| {LABELS[field]} ({len(m[field])}/{LIMITS[field]}) | `{m[field]}` |")
        out.append(f"\nDescription ({len(m['description'])}/4000) :\n\n```\n{m['description']}\n```\n")
    return "\n".join(out)


if __name__ == "__main__":
    check()
    for code, m in LOCALES.items():
        print(code, "| nom", len(m["name"]), "| sous-titre", len(m["subtitle"]), "| mots-clés", len(m["keywords"]),
              "| promo", len(m["promo"]), "| description", len(m["description"]))
    print("à tester", {c: len(t) for c, t in BETA_NOTES.items()}, "| vérification", len(REVIEW))
    if "--empreintes" in sys.argv:
        print("empreintes :", {c: mark(m["description"]) for c, m in LOCALES.items()}, "| vérification", mark(REVIEW))
    if "--fiche" in sys.argv:
        path = pathlib.Path(__file__).resolve().parent.parent / "store" / "fiche.md"
        text = path.read_text(encoding="utf-8")
        text = re.sub(r"<!-- textes -->.*<!-- fin des textes -->",
                      lambda _: "<!-- textes -->\n" + tables() + "\n<!-- fin des textes -->", text, flags=re.S)
        path.write_text(text, encoding="utf-8")
        print("store/fiche.md réécrit")
