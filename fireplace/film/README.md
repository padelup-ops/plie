# Fireplace Fold — le film

`fireplace-fold.mp4` : trente et une secondes, 1920 × 1080, 60 images par seconde, avec musique et sons. Le film n'a
qu'une règle : la charnière. En haut de l'écran plié il y a le mur et le feu, en bas le sol et le tapis ; la caméra
passe de l'un à l'autre en traversant le pli, et le film s'ouvre et se referme sur le Duo lui-même.

Il est monté avec **Cinetic Studio** (github.com/Leonxlnx/cinetic, licence MIT) : `stage.py` pour l'exposition, le
rendu et le mixage, `fx.py` pour l'ouverture le long du pli, `kinetic.py` et `lettering.py` pour le texte,
`review.py` et `tempo.py` pour la relecture.

## Ce qu'on voit

Tout ce qui est à l'image est la vraie scène de l'app (`Fireplace/Web/index.html`), dessinée image par image dans
Chromium avec une horloge qui avance d'un soixantième de seconde à la fois. Ce n'est pas un enregistrement d'écran
sur un téléphone. Les gestes (toucher le feu, caresser le chat, tirer le tapis) sont de vrais événements de
pointeur envoyés à la page ; le rond blanc qui les montre est ajouté au montage. L'inclinaison du téléphone, le
changement d'animal, les claquements de doigts et le décor de Noël passent par l'interface que l'app elle-même
utilise (`window.fireplace`). Le Duo en trois dimensions est celui de l'écran extérieur de l'app.

## Refaire le film

    # 1. les outils : Cinetic, puis Python avec numpy, scipy, opencv, skia-python, uharfbuzz ; ffmpeg ; Node et Playwright
    git clone https://github.com/Leonxlnx/cinetic && export CINETIC=$PWD/cinetic
    # 2. tourner les plans (environ une demi-heure sans carte graphique)
    node fireplace/film/shots.js plans
    # 3. monter l'image
    sh fireplace/film/render.sh plans travail
    # 4. poser la musique et les sons
    python fireplace/film/film.py sound travail/picture.mp4 fireplace-fold.mp4 aria.mp3 claquements.mp3 travail/son
    # 5. relire
    python $CINETIC/skills/cinetic-studio/scripts/review.py fireplace-fold.mp4 --fps 60 --size 1920x1080 --seconds 31 \
        --max-peak -1 --web --auto --launch --edit fireplace/film/edit.json --html --out travail/relecture

`timeline.json` est la seule source des temps : ce que l'app fait (`calls`, `fingers`, `tilt`), où la caméra regarde
(`camera`), les lignes de texte (`lines`) et le point de départ de la musique (`music`). `edit.json` décrit le film
battement par battement pour `review.py`.

Le tournage se répète à l'identique : `capture.js` remplace le hasard de la page par une suite toujours la même,
si bien que l'horloge de l'app part chaque fois du même instant. On peut donc ne refaire qu'un passage
(`node shots.js plans app - 800 975` rejoue le film jusqu'à l'image 800 et ne garde que les images 800 à 975), puis
ne rendre que les tranches touchées (`sh render.sh plans travail "15"`).

Les deux enregistrements ne sont pas dans le dépôt ; on les télécharge à leur source (voir ci-dessous). Le fichier
du dépôt est une copie allégée (19 Mo) ; l'étape 4 donne l'original (47 Mo).

## Crédits et licences

| Quoi | Source | Licence |
| --- | --- | --- |
| Musique : J.-S. Bach, *Variations Goldberg* BWV 988, Aria — Kimiko Ishizaka, piano (*Open Goldberg Variations*) | archive.org/details/OpenGoldbergVariations | CC0 1.0 (domaine public) |
| Claquements de doigts : « Finger clashes », son n° 0483, Joseph Sardin | bigsoundbank.com | CC0 1.0 (domaine public) |
| Feu, étincelles, ronron | les sons de l'app (`Fireplace/Sounds`), fabriqués par `tools/` | à nous |
| Froissement du tapis, souffle des deux passages | fabriqués par `film.py` | à nous |
| Caractère : Instrument Sans | `fonts/` | SIL Open Font License 1.1 (`fonts/OFL.txt`) |
| Outils de montage : Cinetic Studio, Leonxlnx | github.com/Leonxlnx/cinetic | MIT |

Ni la musique ni les claquements n'obligent à citer leurs auteurs ; les citer reste la moindre des choses.

Ce qui a été fait à la musique : on entend la fin de l'Aria, sans coupe, à partir de 263,89 s dans
l'enregistrement, pour que l'accord final tombe sur le carton de fin ; elle est mixée avec les sons, et les lignes
de texte arrivent sur ses notes.

## Relecture

`review.py` sur le fichier final : aucune erreur ; H.264 progressif yuv420p Rec. 709, 1860 images, AAC stéréo
48 kHz, −14,4 LUFS, crête vraie −1,8 dBTP, pas d'image doublée ni d'éclair. `tempo.py` signale deux passages calmes
voulus : la caresse du chat (8,7 à 11 s) et le carton de fin.
