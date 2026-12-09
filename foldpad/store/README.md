# Foldpad : la fiche App Store

- `listing.json` : les notes pour la relecture d'Apple. Les textes de la fiche (nom, sous-titre, description, mots-clés,
  16 langues) sont dans `tools/meta/foldpad.json`, à la racine du dépôt.
- `duo-<langue>-N.png` : les captures pour l'iPhone Duo (2007 × 2853).
- `<langue>-N.png` : les mêmes pour l'iPhone 6,7" (1290 × 2796).
- `video/foldpad-<langue>.mp4` : la vidéo (1080 × 1350, 23 s) : le téléphone se plie, puis joue les cinq gestes.

Onze langues : en, fr, de, es, it, nl, pt, ja, ko, zh-Hans, zh-Hant.

## Refaire les captures et la vidéo

Le téléphone des images est le vrai modèle 3D de l'iPhone Duo (`duo.glb`). **Ce modèle a été acheté : il n'est pas
dans ce dépôt et ne doit pas être publié** (ni ici, ni sur le site). Les scripts le reçoivent en argument.

    node store/tools/shots.cjs /chemin/vers/duo.glb              # toutes les langues, les deux formats
    node store/tools/shots.cjs /chemin/vers/duo.glb fr,en        # deux langues seulement
    node store/tools/film.cjs  /chemin/vers/duo.glb fr           # la vidéo en français

- `tools/stage.html` : la scène. Le modèle plié en équerre, sur fond noir ; sur son écran intérieur, les deux moitiés
  de la démonstration du site (`site/public/assets/demo.js`) : la page et son curseur en haut, le pavé en bas.
- `tools/copy.json` : les titres, les légendes et la page d'exemple, langue par langue.
- `tools/shots.cjs` : joue un geste, arrête l'horloge de la page au bon instant, photographie. Il prévient
  (« à revoir ») si une légende déborde ou si un titre a dû être réduit.
- `tools/film.cjs` : avance l'horloge image par image et envoie les images à ffmpeg.

Il faut Playwright (Chromium), ffmpeg pour la vidéo, et, pour le japonais, le coréen et le chinois, les polices
Noto CJK (`fonts-noto-cjk` et `fonts-noto-cjk-extra` sous Debian ou Ubuntu).
