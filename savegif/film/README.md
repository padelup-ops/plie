# SaveGIF : le film de lancement

24,5 secondes, 1920 × 1080, 60 images par seconde, avec musique et sons. Le film fini : `out/savegif-film.mp4`
(français) et `out/savegif-film-en.mp4` (anglais : mêmes plans, même bande-son, phrases et écrans en anglais).

## L'idée

La pastille « GIF » du nom **est** le GIF. Elle file hors d'une phrase (« Tu as vu passer un GIF. »), revient
s'amarrer à « Save » (le nom), entre dans l'app comme un lien collé, s'ouvre en GIF, se coupe, s'accélère, part
dans une conversation depuis le clavier, puis redevient la pastille du nom : « Ne le laisse plus passer. »

## Refaire le film

```sh
CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts savegif/film/build.sh                 # français
FILM_LANG=en CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts savegif/film/build.sh    # anglais
```

Il faut Python avec NumPy, SciPy, OpenCV et Playwright, FFmpeg, et la police Inter installée sur la machine.
`index.html` s'ouvre aussi dans un navigateur (servi en local) pour lire le film et le parcourir image par
image ; `?lang=en` y passe les phrases et les écrans en anglais. Pour le rendu anglais, `build.sh` fabrique
`en.html`, la même page avec `lang="en"`.

| Fichier | Rôle |
| --- | --- |
| `film.js` | l'image : chaque image est calculée à partir de son numéro (`T` donne tous les instants) |
| `sound.py` | la bande-son, synthétisée ; ses instants reprennent ceux de `T` |
| `edit.json`, `edit.en.json`, `cues.json` | le plan de montage (par langue) et les points de synchronisation, pour le contrôle |
| `shots/fr`, `shots/en` | les captures de l'app |
| `build.sh` | image, son, contrôle, version légère et image d'attente (dans `out/`) |

## Ce qui est vrai, ce qui est redessiné

- **Les écrans sont ceux de la vraie app**, capturés sur le simulateur avec les seuls GIFs de démonstration
  (flux « SaveGIF - captures » lancé avec `store=1`). Aucun contenu de tiers, aucun compte, aucune interface de X.
- **Le GIF « Bravo » est redessiné** d'après le fichier que l'app exporte, pour rester net et animé.
- **Dessinés par-dessus les captures** : les appuis, la pastille dans le champ, les puces de taille et de
  vitesse dans leur nouvel état, la poignée de coupe et la durée gardée. Dans l'éditeur, l'aperçu et la bande
  montrent le « Bravo » à la place de l'autre GIF de démonstration que montre la capture.
- **La conversation** est l'écran d'aperçu du clavier dans l'app (pas l'app Messages) ; la vignette collée,
  la flèche d'envoi allumée et le GIF envoyé sont dessinés.

## Crédits

- Méthode et outils de rendu, de mixage et de contrôle : Cinetic Studio 3.1 (licence MIT).
- Police : Inter et Inter Display (licence OFL).
- Musique et sons : écrits et synthétisés pour ce film par `sound.py`. Aucun enregistrement, aucun échantillon.

## Contrôle du fichier livré

H.264, 1470 images, 60 images par seconde, Rec. 709 ; son AAC stéréo, −14,5 LUFS, crête à −1,7 dBTP ; aucune
image doublée, aucun horodatage irrégulier. Le son n'a pas été écouté par une oreille humaine avant livraison :
les niveaux et la synchronisation sont mesurés, le goût reste à juger.
