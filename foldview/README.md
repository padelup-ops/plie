# FoldHolo

(Anciennement « FoldView Clock » ; sur l'App Store : « FoldHolo: 3D View ». Le dossier, la cible Xcode et l'identifiant
`com.padelup.foldview` gardent l'ancien nom.)

L'écran devient une vitrine : on y importe ses modèles 3D, vus en relief dans une petite pièce, à côté d'une horloge. La caméra avant suit la position des yeux et la
perspective est recalculée à chaque image : en allant à droite, on découvre le fond du mur gauche ; ce qui est devant
la vitre semble sortir du cadre. Pensée d'abord pour l'**iPhone Duo** posé à moitié plié sur un bureau, l'app marche
sur tout iPhone sous iOS 17 ou plus.

Swift, SwiftUI et SceneKit. SceneKit plutôt que RealityKit : sur iOS 17, RealityKit ne laisse pas imposer une matrice
de projection, or tout l'effet repose sur une pyramide de vue asymétrique.

## Ce que fait l'app

- **La fenêtre** : projection hors axe recalculée à chaque image d'après la position des yeux (ARKit, sinon Vision),
  sol aligné sur le vrai bureau (CoreMotion), taille physique réelle de l'écran, calibration.
- **Décors** : bureau zen, chambre de nuit, néon rétro, serre au clair de lune ; lumière réglable (intensité,
  direction, chaleur).
- **Horloges 3D** : à volets, à aiguilles, néon, chiffres en volume ; date, 12/24 h, secondes ; on les déplace, les
  agrandit et les tourne au doigt.
- **Aquarium** (cinq poissons), **minuteur et alarme** (compte à rebours 3D, effets de fin, sonneries,
  notifications locales).
- **Photos** encadrées sur les murs (cinq styles de cadre, diaporama), **mode concentration** (Pomodoro dans la
  pièce, statistiques Swift Charts, série de jours).
- **Pièce vivante** : météo à la fenêtre (WeatherKit), lumière qui suit l'heure, prochain rendez-vous sur un post-it
  (EventKit), morceau en cours en affiche et enceinte qui vibre.
- **Compagnon** : un petit personnage qui regarde, salue, s'endort, travaille pendant les séances.
- **Mode nuit** : lumière rouge, luminosité au minimum, sons pour dormir, réveil progressif.
- **Achats** (StoreKit 2, achats uniques, pas d'abonnement) : « Pro » et trois packs saisonniers (Noël, Halloween,
  Saint-Valentin).

Tout est en français et en anglais. Rien ne quitte l'appareil : ni les images de la caméra, ni les photos, ni le
calendrier.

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

| Capacité | Pourquoi | Où |
| --- | --- | --- |
| Caméra | suivi de la tête, présence d'un visage pour le compagnon | `NSCameraUsageDescription` |
| WeatherKit | la météo à la fenêtre | capacité **WeatherKit** sur l'identifiant de l'app (Capabilities **et** App Services, sur developer.apple.com) ; `App/FoldView.entitlements` |
| Position | la météo du lieu, lever et coucher du soleil | `NSLocationWhenInUseUsageDescription` (précision réduite) |
| Photos | les photos accrochées au mur | aucune : `PhotosPicker` ne demande pas d'autorisation, l'utilisateur choisit lui-même ses photos |
| Calendrier | le prochain rendez-vous | `NSCalendarsFullAccessUsageDescription` (lecture seule) |
| Musique | le morceau en cours | `NSAppleMusicUsageDescription` |
| Notifications | minuteur, alarme et fin de séance quand l'app est fermée | demandée à l'exécution, pas de clé |
| Achats intégrés | Pro et packs saisonniers | capacité **In-App Purchase** (incluse d'office) ; produits `com.padelup.foldview.pro` et `com.padelup.foldview.pack.<christmas, halloween, valentine>` |

Les textes de ces autorisations sont dans `project.yml` (anglais) et `App/Resources/fr.lproj/InfoPlist.strings`
(français). Chaque autorisation n'est demandée qu'au moment où l'utilisateur allume la fonction qui en a besoin.

### TestFlight

`.github/workflows/foldview-testflight.yml` compile, signe et envoie un build sur TestFlight. Il part quand on change
`foldview/tools/testflight.txt` (une ligne par envoi). Il lui faut les secrets du dépôt (`ASC_KEY_ID`,
`ASC_ISSUER_ID`, `ASC_PRIVATE_KEY`, `APPLE_TEAM_ID`, `BUNDLE_ID`) et **la fiche de l'app sur App Store Connect**
(identifiant `com.padelup.foldview`), qui se crée à la main : l'API d'Apple ne le permet pas.

- `tools/setup.py` (workflow « FoldView - préparation ») : enregistre l'identifiant, active WeatherKit, crée le
  groupe de testeurs internes, dit si la fiche existe.
- `tools/iap.py` (workflow « FoldView - achats ») : crée les quatre achats, leurs textes et leurs prix. Ne soumet
  rien à Apple.

## Comment c'est rangé

```
foldview/
  project.yml            le projet Xcode (XcodeGen)
  Core/                  paquet Swift « FoldViewCore » : pur, testé avec `swift test`
    Sources/Projection/    la fenêtre : projection hors axe, pose de l'écran, pièce, taille réelle de l'écran
    Sources/HeadTracking/  le suivi de la tête : ARKit, Vision, filtre, étalonnage
    Tests/
  App/
    Model/               l'état de l'app, le catalogue (décors, horloges, effets, packs), le déplacement au doigt
    Scene/               la vue SceneKit, la caméra pilotée à chaque image, la pièce composée, la boîte à outils
    Decor/  Packs/       les décors de base et les packs saisonniers
    Clock/  Timer/  Aquarium/  Photos/  Focus/  Weather/  Living/  Character/  Night/   un module par dossier
    Sound/               les sons (sonneries, ambiances)
    Store/               les achats (StoreKit 2) et la page d'achat
    UI/                  accueil, panneau de réglages, pupitre de l'iPhone Duo
    Posture/  Support/   inclinaison, charnière, textes français et anglais, modèle de l'appareil
  tools/
    sim/                 la simulation three.js et les captures
    shots.txt            la liste des captures faites sur les simulateurs à chaque envoi
    sounds.py            fabrique les sons (tout est calculé)
    setup.py  iap.py     App Store Connect
    icon.py              l'icône
```

### Comment la pièce est composée

- `RoomScene` (fil du rendu) tient le décor, les objets et la lumière. `RoomStage` est sa poignée côté interface :
  on y pose un objet (`stage.set(objet, key:)`), on le déplace (`stage.place`), on règle la lumière (`stage.light`).
- Un **décor** (`Decor`) reconstruit ses murs et ses meubles d'après la boîte de la pièce (`RoomAnchors`), qui change
  avec l'écran et l'inclinaison, et dit où il préfère voir l'horloge, l'aquarium, les cadres (`spots`).
- Un **objet** (`RoomFeature`, `Placeable`) se construit dans son propre repère, où 1 vaut le petit côté de la pièce ;
  c'est `RoomAnchors.transform` qui le pose et le met à l'échelle. Il ne sait rien de la projection.
- Chaque module a un **pupitre** (`ClockDesk`, `TimerDesk`, `FocusDesk`…) : son état côté interface, gardé d'un
  lancement à l'autre, et sa page dans le panneau. `AppModel` les crée et les relie entre eux.
- La lumière (`LightDirector`) se décide à plusieurs : le décor, les réglages de l'utilisateur, l'heure du jour, la
  pause du mode concentration, le mode nuit, le réveil progressif.

### Ajouter un pack saisonnier

Un fichier dans `App/Packs/` : la classe du décor, puis `extension Pack { static let … }` avec son identifiant, ses
décors et ses effets ; l'ajouter à `Catalog.packs`. Son produit App Store s'appelle
`com.padelup.foldview.pack.<id>`. Les listes, la boutique et les droits suivent sans rien toucher d'autre.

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

- **Plié à moitié, posé comme un ordinateur portable** : les deux moitiés forment une scène, chacune avec sa propre
  projection hors axe pour le même œil. La moitié couchée **est** le sol (y = 0) ; le mur du fond se tient juste
  derrière la moitié relevée (0,78 × la profondeur d'une moitié × le réglage de profondeur) ; la scène déborde de
  l'écran sur les côtés et au-dessus (`RoomBox(window:deck:behind:apron:rise:)`). L'horloge et les modèles 3D se
  dressent sur la pliure, dans le coin des deux écrans : c'est là que l'effet est le plus fort, parce que l'objet
  est devant les deux vitres et non derrière. Des poussières flottent à des profondeurs différentes (`Motes`).
  Ce principe vient de l'étude de [tinyfolk](https://github.com/heyobi/tinyfolk) (licence MIT) : une pièce creusée
  derrière l'écran se lit comme un puits, une scène posée sur l'écran se lit comme un objet.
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

La simulation utilise le modèle 3D de l'iPhone Duo et ses textures s'ils sont dans `tools/sim/models/` (ils ne sont
pas dans le dépôt : c'est une licence achetée). Sans eux, elle dessine un Duo aux bonnes proportions. La moitié du
bloc photo est relevée et sert de fenêtre, l'autre est posée à plat (`raise=screen` pour l'inverse).
`node capture.mjs inspect models/fichier.fbx` liste ce que contient un modèle.

## Le site

`site/` est le site de l'app : accueil, assistance et confidentialité, en français et en anglais. Des pages fixes,
sans script ni traceur venus d'ailleurs. Il est publié sur Netlify (projet `foldview-clock`).

    python3 tools/site.py                      # réécrit les pages (textes et gabarit sont dans ce fichier)
    cd tools/sim && node capture.mjs site      # refait le film et les images du modèle 3D (site/assets)

Le site ne distribue pas le modèle 3D : il rejoue ce qui a été rendu ici (`tools/sim/site.js`), avec le bureau zen
refait pour la simulation (`tools/sim/zen.js`) dans l'écran.
- `film.mp4` : l'appareil se déplie, le point de vue va et vient, il se replie (une boucle de 11 s à 60 images/s) ;
- `seq/look-*` : 5 rangées de 31 points de vue, le pointeur du visiteur joue la tête ;
- `seq/turn-*` : un tour complet en 90 images, le visiteur fait pivoter l'appareil du doigt.

Les images des deux démonstrations sont détourées (fond transparent) et dessinées une seule fois par changement,
dans un canvas à leur taille : c'est ce qui les garde fluides. La police des titres est Bricolage Grotesque
(licence OFL), servie depuis `site/assets/`.

L'adresse publique est dans `BASE` (`tools/site.py`) : à remplacer par le nom de domaine quand il sera acheté.
