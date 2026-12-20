"""La fiche App Store de Fold Holo, en français et en anglais (les autres langues viennent de listing-langues.json).

Écrit `tools/meta/holofold.json` (lu par `tools/asc_meta.py`) et `holofold/store/listing.json` (les notes pour Apple,
lues par `clapet/tools/asc_release.py`). Vérifie les longueurs imposées par l'App Store.

python3 holofold/tools/listing.py
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
SITE = "https://fold-holo.netlify.app/"
VERSION = "1.0"

FR = {
    "name": "Fold Holo : hologramme 3D",
    "subtitle": "Un hologramme dans le pli",
    "promo": "Conçue spécialement pour l'iPhone Duo. Pliez-le à angle droit : la Terre, un robot ou un T-Rex se dresse sur le pli de l'écran, et l'image suit votre regard.",
    "keywords": "hologramme,3D,pliable,terre,planète,lune,saturne,dinosaure,robot,illusion,relief,usdz,modèle,espace",
    "description": """Conçue spécialement pour l'iPhone Duo.

Fold Holo transforme l'iPhone Duo plié en vitrine : un objet en 3D se dresse dans le coin de l'écran, à cheval sur le pli, comme un hologramme.

IMPORTANT : Fold Holo est fait pour l'iPhone Duo. Sur un iPhone qui ne se plie pas, l'app affiche seulement un message.

COMMENT ÇA MARCHE
• Ouvrez l'iPhone Duo, pliez-le à angle droit et posez-le comme un petit ordinateur portable.
• La caméra avant suit la position de vos yeux, et l'image est redessinée à chaque instant pour l'endroit exact d'où vous regardez.
• Bougez la tête : l'objet reste fixé sur le pli, vous le voyez sous un autre angle, et le décor défile derrière lui.
• Le secret : fermez un œil. L'illusion devient saisissante.

CE QUE VOUS POUVEZ EXPOSER
• La Terre et sa Lune (offertes)
• Un petit robot en hologramme, strié de lumière, qui vous salue
• La Lune, Saturne et ses anneaux, Jupiter et ses quatre lunes, Mars
• Un T-Rex et un Diplodocus animés, avec leurs cris
• Une fusée, un phare, un astrolabe, des cristaux, un bonsaï
• Vos propres modèles 3D (fichiers USDZ)

À VOTRE MAIN
• Tournez l'objet du doigt, grossissez-le en écartant deux doigts.
• Laissez-le tourner tout seul, ou arrêtez-le.
• Réglez l'angle du pli et la taille réelle pour votre appareil.

CE QUE FOLD HOLO N'EST PAS
Ce n'est pas un écran holographique ni de la 3D sans lunettes : l'écran reste plat et montre la même image aux deux yeux. L'effet vient de la perspective, recalculée d'après la position de votre regard. Il fonctionne pour une seule personne à la fois, et il est le plus fort avec un œil fermé.

GRATUIT, AVEC FOLD HOLO PRO
L'app est gratuite : l'accueil et la Terre sont offerts, pour voir l'effet sur votre appareil. Fold Holo Pro, un achat unique, ouvre tous les autres objets et l'importation de vos modèles 3D. Pas d'abonnement, pas de publicité.

VOTRE VIE PRIVÉE
La caméra avant sert à savoir où sont vos yeux, à voir votre main pour les gestes et, dans le Miroir holographique, à lire les expressions de votre visage. Les images sont analysées sur l'appareil, à l'instant, puis oubliées : rien n'est enregistré, rien n'est envoyé. Pas de compte, pas de statistiques, pas de publicité. Vous pouvez couper le suivi du visage et les gestes de la main dans les réglages.

Cartes des astres : NASA et USGS (domaine public).""",
    "whatsNew": "Première version.",
}

EN = {
    "name": "Fold Holo: 3D Hologram",
    "subtitle": "A hologram in the fold",
    "promo": "Designed especially for iPhone Duo. Fold it at a right angle: the Earth, a robot or a T-Rex stands on the fold of the screen, and the picture follows your eyes.",
    "keywords": "hologram,3D,foldable,fold,earth,planet,moon,saturn,dinosaur,robot,illusion,depth,usdz,model,space",
    "description": """Designed especially for iPhone Duo.

Fold Holo turns a folded iPhone Duo into a display case: a 3D object stands in the corner of the screen, right across the fold, like a hologram.

IMPORTANT: Fold Holo is made for iPhone Duo. On an iPhone that does not fold, the app only shows a message.

HOW IT WORKS
• Open your iPhone Duo, fold it at a right angle and set it down like a tiny laptop.
• The front camera follows the position of your eyes, and the picture is redrawn at every instant for the exact spot you are looking from.
• Move your head: the object stays pinned on the fold, you see it from another angle, and the backdrop slides behind it.
• The secret: close one eye. The illusion becomes striking.

WHAT YOU CAN DISPLAY
• The Earth and its Moon (free)
• A little hologram robot, striped with light, that waves at you
• The Moon, Saturn and its rings, Jupiter and its four moons, Mars
• An animated T-Rex and Diplodocus, with their roars
• A rocket, a lighthouse, an astrolabe, crystals, a bonsai
• Your own 3D models (USDZ files)

IN YOUR HANDS
• Turn the object with a finger, spread two fingers to make it bigger.
• Let it spin on its own, or stop it.
• Adjust the fold angle and the true size for your device.

WHAT FOLD HOLO IS NOT
It is not a holographic display, and it is not glasses-free 3D: the screen stays flat and shows the same picture to both eyes. The effect comes from perspective, recomputed from the position of your eyes. It works for one person at a time, and it is strongest with one eye closed.

FREE, WITH FOLD HOLO PRO
The app is free: the welcome screens and the Earth are free, so you can see the effect on your own device. Fold Holo Pro, a one-time purchase, unlocks every other object and the import of your own 3D models. No subscription, no ads.

YOUR PRIVACY
The front camera is used to know where your eyes are, to see your hand for gestures and, in the Holo mirror, to read your facial expressions. Images are analysed on the device, on the spot, then forgotten: nothing is recorded, nothing is sent. No account, no analytics, no ads. You can switch face tracking and hand gestures off in the settings.

Planet maps: NASA and USGS (public domain).""",
    "whatsNew": "First version.",
}

# code App Store Connect : textes
LOCALES = {
    "fr-FR": FR, "fr-CA": FR,
    "en-US": EN, "en-GB": EN, "en-AU": EN, "en-CA": EN,
}

# Les autres langues de l'app, traduites à part (holofold/tools/listing-langues.json) : code App Store -> textes.
OTHERS = os.path.join(HERE, "listing-langues.json")
if os.path.exists(OTHERS):
    for code, texts in json.load(open(OTHERS, encoding="utf-8")).items():
        LOCALES.setdefault(code, texts)

# « Conçue spécialement pour l'iPhone Duo », dans ces autres langues (holofold/tools/listing-duo.json) : la phrase
# qui ouvre la description. Le nom de l'appareil ne va ni dans le nom ni dans le sous-titre de la fiche (Apple a
# refusé « Duo Fold » pour une autre de nos apps) : chaque langue garde son sous-titre d'origine.
MADE_FOR = os.path.join(HERE, "listing-duo.json")
if os.path.exists(MADE_FOR):
    for code, texts in json.load(open(MADE_FOR, encoding="utf-8")).items():
        if code not in LOCALES or LOCALES[code] in (FR, EN):
            continue
        m = dict(LOCALES[code])
        lead = texts.get("lead", "").strip()
        if lead and not m["description"].startswith(lead):
            m["description"] = lead + "\n\n" + m["description"]
        LOCALES[code] = m

# La rubrique de la politique de confidentialité que la réponse à Apple cite mot pour mot (voir holofold/tools/site.py).
FACE_POLICY = (
    "On devices with a TrueDepth camera, Fold Holo uses Apple's ARKit face tracking for two purposes. First, to know where "
    "your eyes are in front of the screen, so that the 3D object can be redrawn from your point of view: the app reads the "
    "position of your head and of your two eyes, frame by frame, and whether the room is too dark for tracking. Second, in "
    "the Holo mirror, so that a drawn bust copies you: the app reads eight expression values (mouth open, smile, each eye "
    "closed, eyebrows raised or lowered). It does not use a map of your face, and it cannot identify "
    "you. These values are used instantly, on your device, and then discarded: they are never stored, never sent off the "
    "device, never shared with us or with any third party, and never used for advertising, analytics or profiling. "
    "Nothing is retained, so there is nothing to delete."
)

REVIEW = (
    "WHAT THE APP DOES\n"
    "Fold Holo shows a 3D object in the corner of a foldable iPhone (iPhone Duo) folded at a right angle, drawn with "
    "head-coupled perspective. It is not stereoscopic, and the description says so.\n\n"
    "HOW TO REVIEW (an iPhone Duo is required; the description says so)\n"
    "The hinge is read with the public SwiftUI API onHingeChange.\n"
    "1. Open the phone. Four welcome screens show, then camera permission is asked.\n"
    "2. Fold it at a right angle (about 40 to 150 degrees) and set it down like a tiny laptop. A ring of light waits: tap "
    "the screen and the object appears across the fold. From 1 December to 6 January, the first tap after each launch "
    "shows a Christmas tree with a greeting instead.\n"
    "3. Move your head: the perspective follows. Slide a finger on the flat half to turn the object; pinch to resize. Tap "
    "elsewhere to show the control bar; its round button lists objects.\n"
    "In any other posture an instruction replaces the scene. Without a hinge the app only shows \"Fold Holo works on "
    "iPhone Duo\".\n"
    "The \"Card pack\" object is a free toy: ripping it shows a card drawn at random on the device. Nothing can be "
    "bought, won or traded.\n\n"
    "GUIDELINE 2.1 (TrueDepth API, ARKit face tracking)\n"
    "1. Information collected: none. With a TrueDepth camera the app runs ARKit face tracking and reads the transform of "
    "the face anchor and of its two eyes, the ambient light estimate, and eight blend shapes (jawOpen, mouthSmileLeft/"
    "Right, eyeBlinkLeft/Right, browInnerUp, browDownLeft/Right). It reads no face geometry and cannot "
    "identify the user.\n"
    "2. Purpose, retention, storage: the eye position places the virtual camera of the 3D scene. The blend shapes have one "
    "use: in the \"Holo mirror\" object, a drawn bust copies the viewer's expressions. Each value is used for the frame "
    "being drawn, then replaced in memory. Never written to disk, logged, transmitted, or used for advertising, analytics "
    "or profiling.\n"
    "3. Third parties: not shared, not stored. No server, no account, no analytics, no advertising SDK; the only network "
    "use is Apple's StoreKit purchase.\n"
    "4. Privacy policy: https://fold-holo.netlify.app/en/privacy.html, sections \"Face data (TrueDepth camera)\" and "
    "\"The camera\".\n"
    "5. Quote: \"" + FACE_POLICY + "\"\n"
    "Without ARKit, the front camera and Vision are used the same way, on the device. The camera image is also analysed "
    "on the device (Vision hand pose, or Core ML models bundled in the app) to find the user's hand: a swipe in the air "
    "changes the object, a pinch turns or resizes it. No image is kept. Face tracking and hand gestures can each be "
    "switched off in the settings.\n\n"
    "PURCHASE\n"
    "Free app, no ads, no account. One in-app purchase, Fold Holo Pro (non-consumable, com.padelup.holofold.pro). Free: "
    "the Earth, the tree, the Holo mirror, the Card pack, the Puzzle cube and a few others; Pro unlocks every object with "
    "a padlock and the import of the user's own 3D models (USDZ, kept on the device). Its card opens from any object "
    "with a padlock, or from the \"...\" button > \"Fold Holo Pro\"; \"Restore purchases\" is on that card."
)


def main():
    for code, m in LOCALES.items():
        assert len(m["name"]) <= 30, (code, "name", len(m["name"]))
        assert len(m["subtitle"]) <= 30, (code, "subtitle", len(m["subtitle"]))
        assert len(m["keywords"]) <= 100, (code, "keywords", len(m["keywords"]))
        assert len(m["promo"]) <= 170, (code, "promo", len(m["promo"]))
        assert len(m["description"]) <= 4000, (code, "description")
        assert m["name"].startswith("Fold Holo"), (code, m["name"])
    assert len(REVIEW) <= 4000, len(REVIEW)
    with open(os.path.join(ROOT, "tools", "meta", "holofold.json"), "w", encoding="utf-8") as f:
        json.dump({"support": SITE, "version": VERSION, "locales": LOCALES}, f, ensure_ascii=False, indent=1)
        f.write("\n")
    listing = {code: {"name": m["name"], "subtitle": m["subtitle"], "promotionalText": m["promo"],
                      "keywords": m["keywords"], "description": m["description"]} for code, m in LOCALES.items()}
    listing["reviewNotes"] = REVIEW
    os.makedirs(os.path.join(ROOT, "holofold", "store"), exist_ok=True)
    with open(os.path.join(ROOT, "holofold", "store", "listing.json"), "w", encoding="utf-8") as f:
        json.dump(listing, f, ensure_ascii=False, indent=2)
        f.write("\n")
    for code in ("fr-FR", "en-US"):
        m = LOCALES[code]
        print(code, "nom", len(m["name"]), "sous-titre", len(m["subtitle"]), "mots-clés", len(m["keywords"]), "promo", len(m["promo"]), "description", len(m["description"]))
    print(len(LOCALES), "langues, notes pour Apple :", len(REVIEW), "caractères")


if __name__ == "__main__":
    main()
