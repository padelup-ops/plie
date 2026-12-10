# Fold Holo pour Android (pliables livre et à clapet)

Le portage Android de Fold Holo, pour les pliables posés à moitié pliés avec le pli horizontal : un pliable livre
(Galaxy Z Fold, Pixel Fold…) tourné à l'horizontale, ou un pliable à clapet (Galaxy Z Flip…). En mode livre (pli
vertical), l'app affiche au centre la consigne de tourner le téléphone.
la moitié du haut est le mur, la moitié du bas le sol, et l'objet est fixé sur le pli. Kotlin, OpenGL ES 3.0 écrit à
la main, Jetpack WindowManager, CameraX et ML Kit. Android 11 minimum (le capteur d'angle de charnière y apparaît).

## Ce que fait l'app

- **Le coin plié** : deux zones de dessin séparées exactement au pli, chacune avec sa propre projection hors axe
  (méthode de Kooima) depuis le même œil. Les calculs sont ceux de la version iOS, repris un pour un
  (`geometry/Geometry.kt` ↔ `ScreenGeometry.swift`, `FrustumCalculator.swift`, `ProjectionMatrixBuilder.swift`).
- **Le décor à points** (mur et sol), l'anneau de lumière, les faisceaux, la révélation de bas en haut au toucher,
  la rotation au doigt, les sons d'apparition.
- **La galerie** : Terre et Lune, sapin de Noël, Lune, Saturne, Jupiter, Mars, T-Rex, diplodocus. Les cartes des
  astres, les sons et les fichiers `.dino` sont ceux de l'app iOS, lus directement dans `../Holofold` (aucune copie).
- **Les dinosaures** : les fichiers `.dino` sont lus et vérifiés comme sur iOS ; le squelette (29 os) déforme le
  maillage dans le programme de sommets ; le numéro (attente, cri, attente, saut) et ses sons suivent l'animation.
- **La surprise des fêtes** : du 1er décembre au 6 janvier, le premier toucher projette le sapin avec les vœux.

## Ce qui est mesuré, annoncé, estimé ou supposé

L'app l'affiche en haut de l'écran ; rien n'est remplacé en silence.

| Valeur | Source | Statut |
| --- | --- | --- |
| Angle de charnière | `Sensor.TYPE_HINGE_ANGLE` (API publique) | **mesuré** ; sans capteur, 90° **supposé** et affiché |
| Place du pli | `FoldingFeature.bounds` (Jetpack WindowManager) | donné par le système |
| Posture « à moitié plié » | `FoldingFeature.state`, ou l'angle mesuré entre 20° et 160° | la source est affichée quand c'est l'angle |
| Taille physique de l'écran | `DisplayMetrics.xdpi/ydpi` | **annoncée par le système, non vérifiée** |
| Direction des yeux | place dans l'image + optique Camera2 (focale, taille du capteur) | dérivée de valeurs annoncées, pas calibrée |
| Distance des yeux | écart entre les yeux dans l'image, 63 mm supposés | **estimée**, affichée comme telle |
| Place de la caméra | centre de l'encoche (`DisplayCutout`) | sans encoche déclarée : **supposée** en haut au milieu, affichée |
| Images par seconde | intervalle mesuré entre deux images | **mesuré** sur l'appareil qui fait tourner l'app |

Le pli n'est pas une barrière optique : les deux yeux voient la même image. Le relief vient de la perspective qui
suit la tête et de la continuité du décor d'une moitié à l'autre ; ce n'est pas de la stéréoscopie.

## Vérifié, et pas encore vérifié

- **Vérifié** : la compilation ; 29 tests unitaires (géométrie, projection, découpe au pli, posture, calcul de
  l'œil, filtre, apparition, lecture des vrais fichiers `.dino`, déformation du squelette dans les limites du
  modèle) ; l'affichage sur deux émulateurs Android : « 6,7 pouces à pli horizontal » (clapet) et « 7,6 pouces » (livre,
  1768 × 2208), ce dernier en mode livre (la consigne s'affiche) puis tourné à l'horizontale (le coin s'affiche), à
  plusieurs angles imposés (120°, 100°, 90°, 75°), avec captures.
- **Pas encore vérifié** : rien n'a tourné sur un vrai téléphone pliable. Le suivi du visage n'a été essayé sur aucun
  visage (la caméra de l'émulateur n'en montre pas). Les images par seconde mesurées sur l'émulateur (rendu
  logiciel, environ 2 à 12 images/s) ne disent rien des performances sur un téléphone.
- Sur l'émulateur, WindowManager décrit le pli comme « à plat » alors que le système est en état « à moitié ouvert »
  et que le capteur mesure l'angle : c'est ce qui a conduit à accepter aussi la posture d'après l'angle mesuré.

## Compiler et tester

```
ANDROID_HOME=/chemin/du/sdk ./gradlew assembleDebug testDebugUnitTest
```

La CI (`.github/workflows/holofold-android.yml`) compile, lance les tests, puis ouvre l'app sur l'émulateur pliable
et range les captures, le journal de l'app et l'état du pli dans l'artefact « holofold-android »
(`tools/emulator.sh`). Arguments de lancement pour les captures : `--es exhibit <id>`, `--ez summon true`,
`--ez festive true|false`.

## Publication sur Google Play

Paquet : `com.padelup.foldholo`, compte d'entreprise PadelUp. `.github/workflows/holofold-android-play.yml` vérifie à
chaque envoi que le compte de service voit l'app ; quand le message du commit contient « [play] », il compile le
paquet signé avec la clé d'envoi et le dépose en version de production à l'état de brouillon (`tools/play.py`).
Secrets du dépôt : `PLAY_SERVICE_ACCOUNT_JSON`, `FOLDHOLO_UPLOAD_KEYSTORE_BASE64`, `FOLDHOLO_UPLOAD_PASSWORD`. La clé
d'envoi n'est pas dans le dépôt ; si elle se perd, Google Play peut la remplacer sur demande (signature par Google
Play). Les formulaires de la fiche (confidentialité, classification, public, sécurité des données) se remplissent
dans la Play Console.

## Pas encore porté

L'hologramme (petit robot), la fusée, le phare, l'astrolabe, les cristaux, le bonsaï ; le reflet dans le sol ; le
guide de position ; le grossissement au pincement ; l'achat Pro (Google Play Billing) et la publication sur
Google Play.
