# AyahDuo : le film de lancement

28,5 secondes, 1920 × 1080, 60 images par seconde, avec du son. Les films finis : `out/ayahduo-film-fr.mp4` et
`out/ayahduo-film-en.mp4`.

## L'idée

Une seule règle : **la lumière d'or**. La petite lanterne arrive seule, éteinte, sous la phrase « Cinq minutes par
jour ». La grande saute à côté d'elle : la petite s'allume, et la phrase se termine dans la couleur de la lumière,
« à deux. ». Ensuite tout ce qui est su devient or. Le téléphone montre la séance dans l'ordre où une famille la
vit (le chemin, écouter, répéter mot à mot, réciter, le parent donne l'étoile). L'étoile sort du téléphone, et la
nuit du Ramadan part d'elle : « une lanterne par jour ». À la fin, les deux lanternes allumées portent le nom.

Les deux lanternes sont à l'image du début à la fin : ce sont elles qui raccordent les plans, il n'y a aucune coupe.

## Refaire le film

```sh
CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts ayahduo/film/build.sh fr
CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts ayahduo/film/build.sh en
```

Il faut Python avec NumPy, SciPy, OpenCV et Playwright (la même version que le Chromium installé) et FFmpeg. Les
polices sont dans `fonts/` : rien à installer. `index.html` s'ouvre aussi dans un navigateur (servi en local) pour
lire le film et le parcourir image par image ; `?lang=en` le passe en anglais.

| Fichier | Rôle |
| --- | --- |
| `film.js` | l'image : chaque image est calculée à partir de son numéro (`T` donne tous les instants) |
| `sound.py` | la bande-son, synthétisée ; ses instants reprennent ceux de `T` |
| `edit.json`, `cues.json` | le plan de montage et les points de synchronisation, pour le contrôle |
| `shots/fr`, `shots/en` | les captures de l'appli |
| `build.sh` | image, son, contrôle, version légère et image d'attente (dans `out/`) |

Si un écran de l'appli change, recopier sa capture dans `shots/` et vérifier les appuis (`TAPS` dans `film.js`,
en parts de la largeur et de la hauteur de la capture).

## Ce qui est vrai, ce qui est redessiné

- **Les écrans sont ceux de la vraie appli**, capturés sur le simulateur (flux « AyahDuo - captures ») avec la
  famille d'exemple. Rien n'y est retouché.
- **Le texte du Coran n'apparaît que dans ces captures**, tel que l'appli l'affiche. Le film ne le redessine pas,
  ne l'anime pas, ne le déforme pas, et ne le fait pas entendre.
- **Les deux lanternes sont redessinées** trait pour trait d'après `Mascot.swift`, pour pouvoir sauter et
  s'allumer. Ce sont les mêmes que dans l'appli et sur l'icône.
- **Dessinés par-dessus les captures** : les appuis, les anneaux autour du micro, les confettis, l'étoile qui
  sort du téléphone.
- **Les phrases ne promettent que ce que l'appli fait** : cinq minutes par jour à deux, les sourates courtes, le
  parent qui donne l'étoile, une lanterne par jour pendant le Ramadan, sans pub, sans compte, tout sur l'appareil.

## Le son

Des percussions à la main et des bruitages, rien d'autre : un tambour sur cadre, un shaker, des claquements de
mains, les appuis, les souffles. **Aucun instrument mélodique, aucune voix, aucune récitation.** C'est un choix de
prudence pour une appli qui porte sur le Coran : toutes les familles n'ont pas le même rapport à la musique, et un
film qui en contient se ferme des portes qu'un film sans n'ouvre pas. Pour en mettre une, c'est dans `sound.py`.

## Crédits

- Méthode et outils de rendu, de mixage et de contrôle : Cinetic Studio 3.1 (licence MIT).
- Polices : Fredoka et Nunito (licence OFL), les mêmes que dans l'appli.
- Sons : écrits et synthétisés pour ce film par `sound.py`. Aucun enregistrement, aucun échantillon.

## Contrôle du fichier livré

Les deux versions, française et anglaise, donnent les mêmes mesures. H.264, 1710 images, 60 images par seconde,
Rec. 709 ; son AAC stéréo, −15,0 LUFS, crête à −1,6 dBTP ; aucune
image doublée, aucun horodatage irrégulier, aucune question ouverte au contrôle de Cinetic (lisibilité des
phrases, raccords, synchronisation du son sur les appuis). Le son n'a pas été écouté par une oreille humaine avant
livraison : les niveaux et la synchronisation sont mesurés, le goût reste à juger.
