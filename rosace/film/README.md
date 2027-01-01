# Rosace : le film de lancement

28,8 secondes, 1920 × 1080, 60 images par seconde, avec musique et sons. Le film fini : `out/rosace-film.mp4`
(et `out/rosace-film-en.mp4`, `out/rosace-film-ja.mp4` pour l'anglais et le japonais).

## L'idée

Le bouton rond bleu **est** l'app. Il attire à lui les mots épars (rendez-vous, tâches, notes, trajets, billets :
« Tout au même endroit. »), se pose dans le coin du téléphone et allume l'écran, y répand le calendrier de
l'iPhone, ouvre la rosace puis le pavé virtuel, reste en place quand l'appareil se déplie, et finit en « o » du nom : « Tout sous le pouce. »

Les cinq moments suivent ce que l'app fait sur un iPhone Duo :

1. **Votre calendrier, déjà là** : l'app encore vide, un appui sur « Afficher le calendrier de l'iPhone », et les
   rendez-vous sortent du bouton rond pour rejoindre chacun leur case.
2. **Fermé, plein écran** : le mois occupe tout l'écran extérieur, jusqu'au bord de l'appareil photo.
3. **Une main suffit** : un appui ouvre la rosace, un second le pavé virtuel, dont le pointeur va toucher
   « Liste » tout en haut.
4. **Depuis la liste, un seul geste** : « Itinéraire », « Lien », puis le billet ouvert depuis sa vignette.
5. **Ouvert, deux volets** : un appui sur un rendez-vous, son détail s'ouvre à droite.

## Refaire le film

```sh
python rosace/film/prepare.py <dossier des captures>      # captures du flux « Rosace - captures »
CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts rosace/film/build.sh          # français
CINETIC=… rosace/film/build.sh fr en ja                                                   # les trois langues
```

Il faut Python avec NumPy, SciPy, Pillow, OpenCV et Playwright, FFmpeg, et les polices Inter, Inter Display et
Noto Sans JP installées sur la machine. `index.html` s'ouvre aussi dans un navigateur (servi en local) pour lire
le film et le parcourir image par image ; `?lang=en` ou `?lang=ja` change la langue.

| Fichier | Rôle |
| --- | --- |
| `film.js` | l'image : chaque image est calculée à partir de son numéro (`T` donne tous les instants) |
| `sound.py` | la bande-son, faite de vrais enregistrements ; ses instants reprennent ceux de `T` |
| `sons/` | les prises : piano, cordes, cartes, papier, souris (licence CC0, voir `sons/SOURCES.md`) |
| `edit.json`, `cues.json` | le plan de montage et les points de synchronisation, pour le contrôle |
| `prepare.py` | réduit les captures et mesure dans l'image la place des boutons (`shots/geo.js`) |
| `shots/fr`, `shots/en`, `shots/ja` | les captures de l'app, par langue |
| `index-en.html`, `index-ja.html` | la même page, dans une autre langue, pour le rendu |
| `build.sh` | image, son, contrôle, version légère et image d'attente (dans `out/`) |

## La démonstration pour Reddit et X

`out/rosace-reddit-en.mp4` : 40 secondes, 1080 × 1350, en anglais, lisible sans le son. L'app y est filmée pour de vrai : sur le
simulateur, un doigt piloté par `Rosace/Demo.swift` se sert de la rosace, d'un billet, du pavé, de la saisie, puis de l'appareil
ouvert. Les prises passent sur les deux écrans de l'iPhone Duo en 3D (le modèle acheté, celui du site), qui se déplie et se
referme. Le temps entre deux gestes est un peu étiré ou resserré, pour que chaque appui tombe sur un temps de la musique.

    CINETIC=… PYTHON=… film/reddit.sh <dossier « aucun » de la branche ci-rosace-tour>

`reddit.js` fait l'image, `reddit_sound.py` le son, `reddit_prepare.py` découpe les prises dans `footage/` (hors du dépôt).
`instruments.py` sert aux deux films.

## Ce qui est vrai, ce qui est redessiné

- **Les écrans sont ceux de la vraie app**, capturés sur le simulateur de l'iPhone Duo (fermé, puis ouvert)
  avec les données d'exemple de l'app (une famille inventée). Aucun contenu de tiers, aucun compte.
- **Dessinés par-dessus les captures** : le doigt et ses ondes, le pointeur du pavé virtuel (la capture du
  pavé le montre immobile ; il est effacé puis redessiné en mouvement), la teinte du secteur survolé, les ondes
  autour de l'appareil photo et des boutons « Itinéraire » et « Lien », la lentille de l'appareil photo.
- **Le mois qui se remplit** est une mise en scène : le mois vide et le mois plein sont deux captures, et chaque étiquette
  est découpée dans la seconde. Dans l'app, l'iPhone demande d'abord l'autorisation, puis les rendez-vous s'affichent
  d'un coup. Ce sont les données d'exemple, pas le calendrier de quelqu'un.
- **Les passages d'un écran à l'autre** (la rosace qui sort du bouton, le pavé qui monte, le billet qui
  s'ouvre depuis sa vignette, le détail qui apparaît) sont des fondus entre deux captures : l'app enchaîne
  ces écrans, mais son animation exacte n'est pas filmée.
- **Le boîtier et le dépliage** sont un dessin : un rectangle noir arrondi, pas une photo d'iPhone Duo.

## Contrôle du fichier livré

Mesuré par `review.py` de Cinetic Studio sur `out/rosace-film.mp4` (les versions anglaise et japonaise ont la
même durée, le même nombre d'images et la même bande-son) :

| | |
| --- | --- |
| Image | H.264, 1920 × 1080, 60 images par seconde, 1 728 images, 28,8 s, couleurs BT.709 |
| Son | AAC stéréo, 48 kHz, environ −16 LUFS, crête vraie −1,8 dBTP, calé sur l'image (décalage 0 ms) |
| Défauts cherchés | aucune image doublée, aucun saut d'horodatage, aucun éclair isolé, aucune erreur |

Regardé à l'œil : une planche d'images sur toute la durée, et les moments clés dans les trois langues
(le mois qui se remplit, la rosace qui sort du bouton, le secteur survolé, le pointeur qui arrive sur « Liste », le billet, le dépliage,
le nom). **Le son n'a pas été écouté** : seuls ses niveaux, sa justesse et l'absence de coups
parasites sont mesurés. À écouter avant de publier le film.

Fichiers dans `out/` : `rosace-film.mp4` (français), `rosace-film-en.mp4`, `rosace-film-ja.mp4`,
`rosace-film-720.mp4` (version légère, 1280 × 720 à 30 images par seconde) et `poster.jpg` (image d'attente).

## Crédits

- Méthode et outils de rendu, de mixage et de contrôle : Cinetic Studio (licence MIT).
- Polices : Inter, Inter Display et Noto Sans JP (licence OFL).
- Musique : écrite pour ce film, jouée note par note avec des prises de piano, de violoncelles et de violons.
- Bruitages : cartes, livre, papier, souris, enregistrés par Kenney et Ben Burnes. Tout est en CC0 (`sons/SOURCES.md`).
