"""La fiche App Store de SaveGIF, en français et en anglais, lue par `release.py`.

La fiche a été créée et remplie à la main sur App Store Connect : ces textes sont ceux de `store/fiche.md` et ne
servent qu'à compléter un champ resté vide. Rien de ce qui est déjà saisi n'est remplacé.

Lancé seul, vérifie les longueurs imposées par l'App Store :

    python3 savegif/tools/listing.py
"""

# Photo et vidéo, puis Utilitaires.
CATEGORIES = ["PHOTO_AND_VIDEO", "UTILITIES"]

# Ni le nom, ni le sous-titre, ni les mots-clés ne citent X ou Twitter (marques déposées), ni un prix.
LOCALES = {
    "fr-FR": {
        "name": "SaveGIF – Clavier GIF",
        "subtitle": "Stickers, éditeur, Live Photo",
        "promo": "Tes GIFs dans toutes tes apps : un clavier qui les garde à portée de pouce, des stickers détourés, "
                 "un éditeur, et l'export à la taille que tu veux.",
        "keywords": "mème,meme,animé,animation,boucle,réaction,mp4,vidéo,autocollant,drôle,créer,messages,recadrer,couper",
        "description": """SaveGIF garde tes GIFs préférés et les met là où tu en as besoin.

Colle le lien d'un post X : le GIF s'ouvre. Enregistre-le en GIF ou en MP4, puis fais-en ce que tu veux.

UN CLAVIER GIF À TOI
Ta bibliothèque dans toutes tes apps. Passe au clavier SaveGIF, touche un GIF, colle. Le clavier n'a pas de touches de lettres et n'envoie rien sur Internet.

DES STICKERS DÉTOURÉS
L'iPhone repère le sujet et retire le fond. Tes stickers animés arrivent dans Messages et peuvent partir en paquet vers WhatsApp.

LA BONNE TAILLE DU PREMIER COUP
Discord, X, WhatsApp ou « léger » : l'app ajuste la taille et la fluidité pour passer sous la limite.

UN PETIT ÉDITEUR
Couper, recadrer (1:1, 4:5, 16:9, 9:16), ralentir ou accélérer, jouer à l'envers ou en boomerang, écrire un texte.

UNE BIBLIOTHÈQUE QUI SE CHERCHE
Tape « chat » ou un mot écrit dans le GIF : l'iPhone reconnaît le contenu sur l'appareil. Favoris, collections, et ta liste te suit sur tes appareils avec iCloud.

SANS COPIER-COLLER
Depuis X : Partager, puis SaveGIF. Trois raccourcis sont prêts dès l'installation, pour Siri, l'app Raccourcis et le bouton Action.

LIVE PHOTO
Transforme un GIF en Live Photo dans ta photothèque.

GRATUIT, ET PRO SI TU VEUX
Enregistrer les GIFs, la bibliothèque et le partage depuis X sont gratuits. SaveGIF Pro, un achat unique sans abonnement, débloque le clavier, les stickers, l'éditeur, la taille cible, la Live Photo et les raccourcis d'automatisation. Trois essais des outils Pro sont offerts.

Pas de compte, pas de publicité, rien n'est collecté. N'enregistre que des contenus que tu as le droit d'utiliser. SaveGIF n'est pas affiliée à X Corp.""",
    },
    "en-US": {
        "name": "SaveGIF – GIF Keyboard",
        "subtitle": "Stickers, editor, Live Photos",
        "promo": "Your GIFs in every app: a keyboard that keeps them one tap away, cut-out stickers, an editor, and "
                 "exports at the size you need.",
        "keywords": "meme,memes,animated,loop,reaction,mp4,video,maker,funny,cutout,trim,crop,messages,save,boomerang",
        "description": """SaveGIF keeps your favorite GIFs and puts them where you need them.

Paste the link of an X post and the GIF opens. Save it as a GIF or an MP4, then make it yours.

YOUR OWN GIF KEYBOARD
Your library in every app. Switch to the SaveGIF keyboard, tap a GIF, paste. The keyboard has no letter keys and sends nothing over the Internet.

CUT-OUT STICKERS
Your iPhone finds the subject and removes the background. Your animated stickers show up in Messages and can be sent as a pack to WhatsApp.

THE RIGHT SIZE, FIRST TIME
Discord, X, WhatsApp or "light": the app adjusts size and smoothness to fit under the limit.

A SMALL EDITOR
Trim, crop (1:1, 4:5, 16:9, 9:16), slow down or speed up, play in reverse or as a boomerang, add a caption.

A LIBRARY YOU CAN SEARCH
Type "cat" or a word written in the GIF: your iPhone recognizes the content on device. Favorites, collections, and your list follows you across devices with iCloud.

NO COPY AND PASTE
From X: Share, then SaveGIF. Three shortcuts are ready at install, for Siri, the Shortcuts app and the Action button.

LIVE PHOTO
Turn a GIF into a Live Photo in your photo library.

FREE, AND PRO IF YOU WANT
Saving GIFs, your library and sharing from X are free. SaveGIF Pro, a one-time purchase with no subscription, unlocks the keyboard, stickers, the editor, target size, Live Photo and automation shortcuts. Three free tries of the Pro tools are included.

No account, no ads, nothing is collected. Only save content you have the right to use. SaveGIF is not affiliated with X Corp.""",
    },
}

# Ce que les testeurs TestFlight lisent sous « À tester ».
BETA_NOTES = {
    "fr-FR": "À essayer : coller le lien d'un post X et enregistrer le GIF ; le clavier SaveGIF dans une autre app "
             "(Réglages, Général, Clavier, puis « Autoriser l'accès complet ») ; Partager puis SaveGIF depuis X ; "
             "un sticker détouré envoyé dans Messages ; l'écran SaveGIF Pro et « Restaurer mon achat ». "
             "L'achat est gratuit en test.",
    "en-US": "Please try: pasting the link of an X post and saving the GIF; the SaveGIF keyboard in another app "
             "(Settings, General, Keyboard, then Allow Full Access); Share then SaveGIF from X; a cut-out sticker "
             "sent in Messages; the SaveGIF Pro screen and \"Restore my purchase\". The purchase is free while testing.",
}

# Notes pour l'équipe de vérification d'Apple (celles de store/fiche.md).
REVIEW = """SaveGIF needs no account and has no server of its own.

How to test: in X, copy the link of a public post that contains a GIF, open SaveGIF and tap Paste. The GIF opens; "Save to Photos" exports it as a GIF or an MP4. The app only reads public posts, one at a time, from a link the user provides.

Keyboard: Settings > General > Keyboard > Keyboards > Add New Keyboard > SaveGIF, then turn on Allow Full Access. Full access is only used to copy the tapped GIF to the clipboard. The keyboard has no letter keys and makes no network request.

Share extension: in X, share a post and pick SaveGIF.
Stickers: open a GIF > Sticker > Add to my stickers. They appear in the SaveGIF iMessage app.
App Shortcuts: "Save the copied GIF", "Save a GIF from X" and "Get my latest GIF" are available in the Shortcuts app without setup.

In-app purchase: "SaveGIF Pro" (non-consumable, com.padelup.savegif.pro), bought once, no subscription.
Free: saving GIFs from X as GIF or MP4, the library, the share extension, the "Save the copied GIF" shortcut.
Pro: the keyboard, stickers, exporting from the editor, target size, Live Photo, and the two shortcuts that return the GIF file. Three free uses of the Pro tools are offered before the purchase screen appears.
To see the purchase screen: tab "Keyboard & more" > "Unlock SaveGIF Pro". "Restore my purchase" is on the same screen.

No ads, no analytics, no data collected."""

# Note de l'achat intégré, lue par `iap.py`.
IAP_REVIEW_NOTE = (
    "Optional one-time unlock, no subscription. Saving GIFs, the library and the share extension are free. To reach "
    "the purchase screen: tab \"Keyboard & more\", then \"Unlock SaveGIF Pro\". Pro unlocks the GIF keyboard, "
    "stickers, exporting from the editor, target size, Live Photo and the two shortcuts that return the GIF file. "
    "Three free uses of the Pro tools are offered before the screen appears by itself. \"Restore my purchase\" is "
    "on the same screen."
)


def check():
    for code, m in LOCALES.items():
        assert len(m["name"]) <= 30, (code, "nom", len(m["name"]))
        assert len(m["subtitle"]) <= 30, (code, "sous-titre", len(m["subtitle"]))
        assert len(m["keywords"]) <= 100, (code, "mots-clés", len(m["keywords"]))
        assert len(m["promo"]) <= 170, (code, "promo", len(m["promo"]))
        assert len(m["description"]) <= 4000, (code, "description", len(m["description"]))
        for word in ("twitter", "tweet"):
            assert word not in (m["name"] + m["subtitle"] + m["keywords"]).lower(), (code, word)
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
