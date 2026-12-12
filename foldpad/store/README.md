# Foldpad : la fiche App Store

- `listing.json` : les notes pour la relecture d'Apple. Les textes de la fiche (nom, sous-titre, description, mots-clés,
  16 langues) sont dans `tools/meta/foldpad.json`, à la racine du dépôt.
- `duo-<langue>-N.png` : les captures pour l'iPhone Duo (2007 × 2853).
- `<langue>-N.png` : les mêmes pour l'iPhone 6,7" (1290 × 2796).
- `ipad-<langue>-N.png` : les captures pour l'iPad 13" (2048 × 2732), sur un iPad dessiné de face : pas de Duo sur les
  captures iPad (Apple refuse qu'elles montrent un autre appareil).
- `video/foldpad-<langue>.mp4` : la vidéo (1080 × 1350, 23 s) : le téléphone se plie, puis joue les cinq gestes.
- `video/promo-<langue>-<format>.mp4` : la vidéo pour les réseaux (22 s, 60 images par seconde), en vertical
  (`9x16`, 1080 × 1920 : Reels, TikTok, Shorts) et en `4x5` (1080 × 1350 : le fil d'Instagram). Le Duo se plie, joue
  les gestes, puis l'iPhone et l'iPad ; les trois à la fin. En anglais, avec une voix. Elle n'est pas sur la fiche.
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
    node store/tools/ipad.cjs                                    # les captures iPad (sans le modèle), 11 langues
    node store/tools/promo.cjs /chemin/vers/duo.glb en 9x16      # la vidéo pour les réseaux (en ou fr ; 9x16 ou 4x5)

- `tools/stage.html` : la scène. Le modèle plié en équerre, sur fond noir ; sur son écran intérieur, les deux moitiés
  de la démonstration du site (`site/public/assets/demo.js`) : la page et son curseur en haut, le pavé en bas.
- `tools/ipad.html` et `tools/ipad.cjs` : les captures iPad. Les mêmes gestes aux mêmes instants, l'iPad de face, la
  page sur la moitié du haut et le pavé sur celle du bas ; le titre de la première capture est celui de `ipad` dans
  `copy.json` (sur iPad, rien à plier).
- `tools/copy.json` : les titres, les légendes et la page d'exemple, langue par langue.
- `tools/shots.cjs` : joue un geste, arrête l'horloge de la page au bon instant, photographie. Il prévient
  (« à revoir ») si une légende déborde ou si un titre a dû être réduit.
- `tools/film.cjs` : avance l'horloge image par image et envoie les images à ffmpeg.
- `tools/header.cjs` : même principe pour les vidéos de la fiche ; il vérifie que chaque boucle se referme.

### La vidéo pour les réseaux

- `tools/promo.html` : la scène. Le Duo (le modèle acheté), l'iPhone et l'iPad du site (`site/public/assets/devices.js`),
  chacun avec sa propre démonstration à l'écran, posés sur un sol qui les reflète.
- `tools/promo.cjs` : les textes, le déroulé (quel geste, quel appareil, quel cadrage, à quel instant) et le rendu.
  La caméra se règle seule pour que les appareils tiennent dans la zone prévue sous le titre. Le rendu se partage
  entre quatre navigateurs, puis ffmpeg assemble. `FRAMES=2.5,9` sort seulement ces instants en images, et
  `EVERY=15` une planche de toute la vidéo : c'est ainsi qu'on vérifie avant le rendu complet (7 minutes environ).
- `tools/promo-voice.json` et `tools/voice.py` : la voix. Le premier donne les phrases, le second les enregistre dans
  `video/voice/<langue>/` avec Kokoro (un moteur de voix libre, qui tourne sur l'ordinateur, sans compte) :

      python store/tools/voice.py en    # ce qu'il faut installer est dit en tête du fichier

  `promo.cjs` pose chaque phrase à son instant et met le tout au niveau sonore des réseaux. `MUX=1` refait seulement
  le son sur une vidéo gardée avec `KEEP=1` ; `VOICE=0` sort la vidéo sans voix. Sans phrases enregistrées pour une
  langue (le français aujourd'hui), la vidéo est muette.

Il faut Playwright (Chromium), ffmpeg pour la vidéo, et, pour le japonais, le coréen et le chinois, les polices
Noto CJK (`fonts-noto-cjk` et `fonts-noto-cjk-extra` sous Debian ou Ubuntu).
