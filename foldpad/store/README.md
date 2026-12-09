# Foldpad : la fiche App Store

- `listing.json` : les notes pour la relecture d'Apple. Les textes de la fiche (nom, sous-titre, description, mots-clés,
  16 langues) sont dans `tools/meta/foldpad.json`, à la racine du dépôt.
- `duo-<langue>-N.png` : les captures pour l'iPhone Duo (2007 × 2853).
- `<langue>-N.png` : les mêmes pour l'iPhone 6,7" (1290 × 2796).
- `video/foldpad-<langue>.mp4` : la vidéo (1080 × 1350, 23 s) : le téléphone se plie, puis joue les cinq gestes.
- `creative/<langue de la fiche>/header.mp4` et `search.mp4` : les vidéos d'en-tête de la fiche (21:9, 3840 × 1646) et
  des résultats de recherche (3:2, 2400 × 1600), iOS 27. Boucles muettes de 12 s qui finissent comme elles commencent ;
  le titre reste à l'écran. Les langues sans dossier à elles (en-GB, fr-CA, es-MX…) sont des liens vers une autre.

Le workflow « Foldpad - mise en production » envoie tout cela sur la fiche à chaque push qui touche ces fichiers,
sans jamais l'envoyer à la vérification d'Apple (cela se fait à la main, avec submit = 1).

Onze langues : en, fr, de, es, it, nl, pt, ja, ko, zh-Hans, zh-Hant.

## Refaire les captures et la vidéo

Le téléphone des images est le vrai modèle 3D de l'iPhone Duo (`duo.glb`). **Ce modèle a été acheté : il n'est pas
dans ce dépôt et ne doit pas être publié** (ni ici, ni sur le site). Les scripts le reçoivent en argument.

    node store/tools/shots.cjs /chemin/vers/duo.glb              # toutes les langues, les deux formats
    node store/tools/shots.cjs /chemin/vers/duo.glb fr,en        # deux langues seulement
    node store/tools/film.cjs  /chemin/vers/duo.glb fr           # la vidéo en français
    node store/tools/header.cjs /chemin/vers/duo.glb             # les vidéos d'en-tête et de recherche, 11 langues

- `tools/stage.html` : la scène. Le modèle plié en équerre, sur fond noir ; sur son écran intérieur, les deux moitiés
  de la démonstration du site (`site/public/assets/demo.js`) : la page et son curseur en haut, le pavé en bas.
- `tools/copy.json` : les titres, les légendes et la page d'exemple, langue par langue.
- `tools/shots.cjs` : joue un geste, arrête l'horloge de la page au bon instant, photographie. Il prévient
  (« à revoir ») si une légende déborde ou si un titre a dû être réduit.
- `tools/film.cjs` : avance l'horloge image par image et envoie les images à ffmpeg.
- `tools/header.cjs` : même principe pour les vidéos de la fiche ; il vérifie que chaque boucle se referme.

Il faut Playwright (Chromium), ffmpeg pour la vidéo, et, pour le japonais, le coréen et le chinois, les polices
Noto CJK (`fonts-noto-cjk` et `fonts-noto-cjk-extra` sous Debian ou Ubuntu).
