# FoldView Clock

L'écran devient une fenêtre sur une petite pièce 3D avec une horloge. La caméra avant suit la position des yeux et la
perspective est recalculée à chaque image : en allant à droite, on découvre le fond du mur gauche ; ce qui est devant
la vitre semble sortir du cadre. Pensée d'abord pour l'**iPhone Duo** posé à moitié plié sur un bureau, l'app marche
sur tout iPhone sous iOS 17 ou plus.

Swift, SwiftUI et SceneKit. SceneKit plutôt que RealityKit : sur iOS 17, RealityKit ne laisse pas imposer une matrice
de projection, or tout l'effet repose sur une pyramide de vue asymétrique.

## Où en est le projet

| Étape | État |
| --- | --- |
| Cœur technique : projection hors axe, pose de l'écran, suivi de la tête, calibration | fait, testé |
| Prototype : pièce quadrillée, accueil en 3 étapes, réglages | fait, compilé pour simulateur et appareil |
| Simulation sur un iPhone Duo en 3D | faite (voir plus bas) |
| Horloges et décors | à faire |
| Photos dans la pièce, mode concentration | à faire |
| Pièce vivante (météo, calendrier, musique), personnage, mode nuit, packs, achats | à faire |

L'effet n'a pas encore été jugé sur un vrai appareil : la compilation, les tests et la simulation passent, mais le
suivi de la tête ne peut se vérifier qu'en main.

## Compiler

Il faut Xcode 27.1 ou plus récent (les outils de l'iPhone Duo) et [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
cd foldview
xcodegen generate          # écrit FoldView.xcodeproj et App/Info.plist
open FoldView.xcodeproj
```

Dans Xcode : cible **FoldView** > Signing & Capabilities > choisir l'équipe, puis lancer sur un iPhone. Le simulateur
n'a ni caméra ni capteur d'inclinaison : on y fait glisser le doigt sur la pièce pour déplacer le point de vue.

Avec un Xcode plus ancien, retirer `DUO_SDK` de `SWIFT_ACTIVE_COMPILATION_CONDITIONS` dans `project.yml` : l'app
compile et marche partout, sans la lecture de la charnière.

Sans Mac : chaque envoi qui touche `foldview/` lance `.github/workflows/foldview-build.yml` sur un Mac de GitHub
(tests, compilation simulateur et appareil, captures sur les simulateurs iPhone Duo et iPhone). Les journaux et les
captures arrivent dans la branche `ci-foldview`.

### Les tests

```sh
cd foldview/Core
swift test
```

Ils tournent sur le Mac lui-même, sans simulateur : le cœur ne dépend ni de l'interface ni du moteur 3D.

### Capacités à activer

Aujourd'hui, une seule autorisation :

| Capacité | Pourquoi | Où |
| --- | --- | --- |
| Caméra | suivi de la tête | `NSCameraUsageDescription` (déjà dans `project.yml`, en français et en anglais) |

Les étapes suivantes en demanderont d'autres, à ajouter au moment où le code arrive :

| Capacité | Pourquoi | Où |
| --- | --- | --- |
| WeatherKit | la météo à la fenêtre | capacité **WeatherKit** sur l'identifiant de l'app (developer.apple.com) et dans Signing & Capabilities |
| Photos | les photos accrochées au mur | aucune : `PhotosPicker` ne demande pas d'autorisation, l'utilisateur choisit lui-même ses photos |
| Calendrier | le prochain rendez-vous | `NSCalendarsFullAccessUsageDescription` (lecture seule) |
| Position | lever et coucher du soleil, météo | `NSLocationWhenInUseUsageDescription` |
| Musique | le morceau en cours | `NSAppleMusicUsageDescription` (MusicKit) |
| Notifications | minuteur et alarme quand l'app est fermée | demande à l'exécution, pas de clé |
| Achats intégrés | Pro et packs saisonniers | capacité **In-App Purchase** (incluse par défaut), produits dans App Store Connect |

## Comment c'est rangé

```
foldview/
  project.yml            le projet Xcode (XcodeGen)
  Core/                  paquet Swift « FoldViewCore » : pur, testé avec `swift test`
    Sources/Projection/    la fenêtre : projection hors axe, pose de l'écran, pièce, taille réelle de l'écran
    Sources/HeadTracking/  le suivi de la tête : ARKit, Vision, filtre, étalonnage
    Tests/
  App/
    Model/               l'état de l'app : réglages, capteurs, lien avec la fenêtre
    Posture/             l'inclinaison (CoreMotion)
    Scene/               la vue SceneKit, la caméra pilotée à chaque image, la pièce du prototype
    UI/                  accueil, réglages, pupitre de l'iPhone Duo
    Support/             charnière de l'iPhone Duo, textes français et anglais, modèle de l'appareil
  tools/
    sim/                 la simulation three.js et les captures
    icon.py              l'icône
```

Les modules Clock, Photos, Focus, Weather, Character et Store viendront chacun dans leur dossier sous `App/`, avec
la même règle : un décor ou un objet reçoit la forme de la pièce (`RoomLayout`) et ne sait rien de la projection.

## Le cœur technique

### Trois repères

- **L'écran** : x vers la droite, y vers le haut de la vitre, z qui sort vers le spectateur.
- **La pièce** : x vers la droite, y la vraie verticale, z horizontal vers le spectateur. L'origine est au milieu du
  bord bas de l'écran, sur le bureau. La pièce virtuelle est construite ici : son sol reste donc dans le plan du vrai
  bureau quelle que soit l'inclinaison de l'écran.
- **La caméra** : la mesure du suivi, remise d'aplomb d'après le visage lui-même.

Tout est en mètres, à l'échelle 1 : un carreau du quadrillage fait un vrai centimètre.

### 1. Le suivi de la tête (`HeadTracking`)

- `HeadTracker` : ARKit (`ARFaceTrackingConfiguration`, caméra TrueDepth) donne le milieu des deux yeux en vrais
  mètres. Sans TrueDepth, ou si ARKit ne voit personne au bout de 3,5 s, repli sur la caméra avant ordinaire avec
  Vision (`VNDetectFaceLandmarksRequest`).
- `EyeEstimator` : sans profondeur, la distance se lit à l'écart des yeux dans l'image, par rapport à une distance de
  référence de 55 cm. Le bouton « Je suis à 55 cm » étalonne sur l'utilisateur.
- `OneEuroFilter` : lisse beaucoup quand la tête est immobile, presque plus quand elle bouge. Entre deux mesures, la
  fenêtre prolonge le mouvement d'après la vitesse (un centimètre au plus).
- `FaceUpright` : c'est le visage qui dit où est le haut, pas l'orientation de l'interface (elle trompe sur l'écran
  intérieur de l'iPhone Duo).
- `CameraMount` : ramène la mesure dans la pièce, selon l'endroit où se trouve la caméra : au bord de la vitre, ou sur
  la moitié posée à plat de l'iPhone Duo.

Les images de la caméra sont analysées à la volée sur l'appareil. Rien n'est enregistré, rien n'est envoyé ; le suivi
se coupe d'un bouton, et la caméra s'éteint alors.

### 2. L'inclinaison (`ScreenPose`, `TiltSensor`)

La gravité de CoreMotion (`CMDeviceMotion.gravity`) donne l'angle de l'écran par rapport au bureau, en arrière et sur
le côté. Sur l'iPhone Duo à moitié plié, c'est la charnière qui donne l'angle de la moitié relevée. « Calibrer »
(téléphone posé à plat) efface le biais du capteur.

### 3. La projection hors axe (`OffAxis`)

La perspective généralisée de Kooima. À partir de l'œil E et de trois coins réels de l'écran (pa, pb, pc) :

```
vr = (pb − pa) normalisé      vu = (pc − pa) normalisé      vn = vr × vu
d  = −vn · (pa − E)                         distance de l'œil au plan de l'écran
l  = vr · (pa − E) · n/d      r = vr · (pb − E) · n/d
b  = vu · (pa − E) · n/d      t = vu · (pc − E) · n/d
```

La caméra est placée en E, orientée selon (vr, vu, vn) : elle regarde toujours perpendiculairement à l'écran, et c'est
la pyramide (l, r, b, t) qui devient oblique. Un point P de la pièce s'affiche là où le rayon E→P traverse l'écran :
S = E + t (P − E), avec t = n·(H − E) / n·(P − E), n la normale de l'écran et H le milieu de son bord bas. Les tests
vérifient que la matrice et cette formule donnent le même point.

La taille réelle de l'écran vient de `ScreenMetrics` : la finesse de la dalle par modèle (pixels par pouce), qui donne
les millimètres de n'importe quelle zone, y compris une moitié d'iPhone Duo.

### 4. La calibration

Dans les réglages : zéro de l'inclinaison, correction de la distance, centre (ou « Recentrer sur ma position »),
profondeur de la pièce, force de l'effet. La feuille n'occupe que le bas de l'écran : chaque réglage se voit en direct.

## L'iPhone Duo

- **Plié à moitié, posé comme un ordinateur portable** : la moitié haute est la fenêtre, la moitié basse sert de
  support. Elle est dans le plan du sol de la pièce : le quadrillage s'y prolonge à l'échelle 1.
- **Fermé ou grand ouvert, sur un support** : tout l'écran est la fenêtre, en portrait comme en paysage.
- **Plié à moitié, debout comme un livre** : traité pour l'instant comme un écran plat. Les deux moitiés forment un
  angle : il faudra une projection par moitié.

Deux points à vérifier sur un vrai iPhone Duo, que je n'ai pas pu trancher sans l'appareil :

1. sur quelle moitié se trouve la caméra intérieure quand il est posé en portable (réglage « Caméra sur la moitié
   posée à plat », activé par défaut comme dans Peekaclaw) ;
2. sur quelle moitié se trouve le capteur d'inclinaison (l'app compare la gravité à la charnière pour le deviner).

## La simulation

`tools/sim` pose un iPhone Duo à moitié plié sur un bureau et joue les yeux du spectateur avec la caméra : l'écran est
redessiné pour ces yeux avec la même projection que l'app (`core.js` est la copie du paquet Swift).

```sh
cd foldview/tools/sim
npm install
node capture.mjs stills     # quelques positions de l'œil, avec et sans suivi
node capture.mjs check      # compare à la vraie pièce 3D vue par un trou à la place de l'écran
node capture.mjs film 8     # le mouvement de tête de démonstration, avec et sans suivi
```

`check` rend la scène deux fois, une fois avec l'écran qui affiche la projection hors axe, une fois avec la vraie
pièce en 3D derrière un trou découpé à la place de l'écran. Les deux images se superposent (32 à 35 dB d'écart, dû
aux seules différences d'éclairage) : c'est la preuve que la projection affiche bien ce qu'on verrait par une vitre.

Pour ouvrir la page et bouger la tête à la souris : servir le dossier (`npx http-server`) et ouvrir `index.html`.

### Le modèle 3D acheté

La simulation utilise le modèle 3D de l'iPhone Duo s'il est présent dans
`tools/sim/models/iphone_duo_static_opened.fbx` (le fichier n'est pas dans le dépôt : c'est une licence achetée).
Sans lui, elle dessine un Duo aux bonnes proportions. Le chargement du modèle reprend le pliage des vidéos de Foldly
(maillages `right…`, `middle…`, `screen_lg`, `screen_sm`, `glass`), mais **n'a pas encore été essayé avec le vrai
fichier**.
