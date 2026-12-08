# Holofold — SpatialDepthEngine

Documentation technique du moteur de relief de Holofold : suivi des yeux, perspective dynamique, rendu en deux
images. Tout le code du moteur est dans `Holofold/SpatialDepth/`, ses tests dans `HolofoldTests/`.

## 1. Ce que le moteur fait, et ce qu'il ne fait pas

- **Il fait** : suivre la position 3D des deux yeux du spectateur avec la caméra avant, et redessiner la scène à
  chaque image pour cet endroit exact, à travers une projection hors axe dont l'écran physique est la fenêtre.
  Il calcule aussi deux caméras indépendantes, une par œil, et sait remettre leurs deux images à une sortie.
- **Il ne fait pas** : envoyer une image différente à chaque œil sur l'écran nu. Un écran OLED d'iPhone ou d'iPad n'a
  ni barrière de parallaxe ni réseau de lentilles : les deux yeux y voient la même image. Le relief binoculaire
  demande un accessoire optique (lunettes rouge-cyan, visionneuse à deux lentilles, film lenticulaire). L'app le dit
  dans son rapport de compatibilité (« Relief sans lunettes : non ») et dans la description de chaque mode.

Le parallèle avec la New Nintendo 3DS : sa « 3D super-stable » suit le visage pour déplacer la barrière de parallaxe.
Holofold reprend le suivi du visage et la géométrie ; la barrière, elle, n'existe pas dans l'appareil.

## 2. État des lieux avant le travail

| Sujet | Constat |
|---|---|
| Langage, cible | Swift 5, iOS 17.0, iPhone et iPad, projet généré par XcodeGen (`project.yml`) |
| Interface | SwiftUI (`ContentView.swift`), 15 langues |
| Moteur 3D | SceneKit. Deux `SCNView` (l'écran entier, ou les deux moitiés d'un iPhone Duo plié) |
| Projection | Déjà hors axe (méthode de Kooima), mais pour un seul point de vue : le milieu des yeux |
| Suivi | ARKit (visage), caméra avant analysée par Vision en secours, inclinaison de l'appareil en dernier recours |
| Modèles | Objets construits en code ; import d'un fichier USDZ |
| Metal, shaders | Aucun code Metal direct, aucun shader |
| Dépendances | Aucune bibliothèque externe |
| Autorisations | Caméra (`NSCameraUsageDescription`), mouvement (`NSMotionUsageDescription`) |
| Tests | Aucun |
| Stéréoscopie | Aucune : une seule image, la même pour les deux yeux |

Décision : **SceneKit est gardé**. Il accepte une matrice de projection quelconque
(`SCNCamera.projectionTransform`), ce qui suffit à la projection hors axe, et il porte toutes les scènes existantes.
Metal n'est ajouté que là où il est nécessaire : dessiner la scène une fois par œil dans deux images séparées, puis
les remettre à une sortie.

## 3. Architecture

Le suivi ne connaît pas le rendu, et le rendu ne connaît du suivi qu'un protocole d'une méthode :

```swift
protocol EyeSampleSource: AnyObject {
    func currentSample() -> TrackingSample?
}
```

`HeadTrackingEngine` en est une source ; les tests en écrivent une autre à la main.

```
caméra ─► FaceTrackingProvider ─► HeadTrackingEngine ──(EyeSampleSource)──► SpatialDepthEngine ─► caméras SceneKit
           (ARKit, Vision,          EyePositionEstimator                      DynamicPerspectiveEngine      │
            inclinaison, simulé)    CoordinateConverter                       SceneManager                  ▼
                                    HeadPoseFilter                            StereoRenderingEngine   SCNView (vue unique)
                                                                              StereoCameraController  SpatialDepthRenderer ─► StereoOutput
```

| Module demandé | Fichier | Rôle |
|---|---|---|
| HeadTrackingEngine | `HeadTrackingEngine.swift` | Choix de la source, états du suivi, dernière mesure sous verrou |
| FaceTrackingProvider | `FaceTrackingProvider.swift` | Les quatre sources : `ARKitFaceProvider`, `VisionFaceProvider`, `TiltProvider`, `SimulatedFaceProvider` |
| EyePositionEstimator | `EyePositionEstimator.swift` | `EyeGeometry` (gauche, droite, milieu, écart), origine de la mesure, point neutre |
| HeadPoseFilter | `HeadPoseFilter.swift` | Filtre « 1 € », vitesse pour l'anticipation |
| CoordinateConverter | `CoordinateConverter.swift` | Du repère du capteur au repère de l'écran, puis au monde de la scène (`CameraPose`) |
| ScreenCalibrationEngine | `ScreenCalibrationEngine.swift` | Taille physique de l'écran, position de l'objectif, état de la charnière |
| ScreenGeometry | `ScreenGeometry.swift` | `ScreenRect` (pa, pb, pc, pd, axes, normale), `Layout`, `Rig` |
| DynamicPerspectiveEngine | `DynamicPerspectiveEngine.swift` | Les yeux dans le monde de la scène : gain, anticipation, garde-fous |
| StereoRenderingEngine | `StereoRenderingEngine.swift` | `SpatialFrame` : la vue unique et les deux vues d'une image |
| StereoCameraController | `StereoCameraController.swift` | `EyeCamera` gauche et droite, écart des caméras |
| ProjectionMatrixBuilder | `ProjectionMatrixBuilder.swift` | Matrices de vue et de projection (OpenGL et Metal), `CameraUniforms` |
| FrustumCalculator | `FrustumCalculator.swift` | Champ de vision hors axe, version tolérante et version stricte |
| DepthControlManager | `DepthControlManager.swift` | `DepthControls`, plages sûres, disparité, limite de disparité |
| RenderingModeManager | `RenderingModeManager.swift` | `RenderMode`, `StereoOptions`, repli quand un mode n'est pas possible |
| SpatialDepthRenderer | `SpatialDepthRenderer.swift`, `Stereo.metal` | Rendu Metal en deux images, protocole `StereoOutput` |
| DeviceCapabilityManager | `DeviceCapabilityManager.swift` | Capacités demandées au système, cadence selon la température |
| TrackingDiagnostics | `TrackingDiagnostics.swift` | Relevé de l'état cinq fois par seconde pour l'interface |
| PerformanceMonitor | `PerformanceMonitor.swift` | Cadence, temps par image, images en retard, processeur, mémoire |
| SceneManager | `SceneManager.swift` | La scène, indépendante du spectateur |
| ModelLoader | `ModelLoader.swift` | Import et chargement d'un fichier USDZ |
| (scène d'essai) | `DepthScene.swift` | Cube, sphères, cône à des profondeurs connues, un cube à cheval sur le plan de l'écran |
| (assemblage) | `SpatialDepthEngine.swift` | Relie les modules à chaque image |

Interface : `SpatialPanel.swift` (panneau « Relief et suivi », diagnostic sur la scène, schéma vu de dessus).

### Fils d'exécution

- Chaque source de mesure a sa file ; aucune mesure ne passe par le fil principal.
- `HeadTrackingEngine` garde **la dernière** mesure sous un verrou. Il n'y a ni file d'attente ni tâche créée par
  image : une mesure plus récente remplace la précédente. Le fil principal n'est prévenu que lorsqu'un état change.
- En vue unique, SceneKit dessine sur son propre fil et lit la dernière mesure au début de chaque image.
- En deux images, la vue Metal dessine sur le fil principal (limite connue, voir § 11).
- L'interface ne suit pas le rendu image par image : `TrackingDiagnostics` relève l'état toutes les 0,2 s, et
  seulement tant qu'un écran l'affiche.

## 4. Les repères

Quatre repères se suivent ; aucun n'est supposé égal à un autre.

1. **Monde d'ARKit.** ARKit y place le visage. Il ne sert que d'intermédiaire :
   `œil_monde = face.transform × face.leftEyeTransform`, puis `œil_capteur = camera.transform⁻¹ × œil_monde`.
2. **Capteur.** x vers la droite de l'image, y vers le haut de l'image, z = distance à l'objectif (positive).
3. **Écran, centré sur l'objectif.** x vers la droite de l'écran tel que le voit le spectateur, y vers le haut,
   z vers le spectateur. On y passe par des quarts de tour (déduits de la direction menton-front dans l'image, pas
   de l'orientation annoncée par l'interface), puis un retournement gauche-droite : la caméra regarde le
   spectateur. Les deux yeux sont ensuite remis dans l'ordre par la géométrie (l'œil gauche est celui qui a le plus
   petit x), jamais d'après le nom que la source leur donne.
4. **Monde de la scène.** En mètres, à l'échelle 1. Origine au milieu du bord bas de l'écran (la charnière sur un
   iPhone Duo plié), x à droite, y en haut, z vers le spectateur. `CameraPose` y place l'objectif.

Deux façons de relier 3 et 4 :

- **par défaut**, un point neutre : la moyenne des dix premières mesures (ou du dernier « Recentrer ») est prise
  pour « bien en face du centre de l'écran ». Aucune hypothèse sur l'emplacement de l'objectif ;
- **position absolue** (réglage) : l'objectif est supposé au milieu du petit côté du haut, à 6 mm du bord. C'est
  une position nominale, la même pour tous les modèles, non vérifiée appareil par appareil.

## 5. L'écran et sa calibration

L'écran est un rectangle physique `ScreenRect` : `pa` (bas gauche), `pb` (bas droite), `pc` (haut gauche),
`pd = pb + pc − pa`, avec

```
vr = normalize(pb − pa)    vu = normalize(pc − pa)    vn = normalize(vr × vu)
```

Points de l'interface, points d'image et mètres sont trois unités distinctes (`ScreenGeometry`). La taille
physique n'est jamais tirée de la seule résolution : elle vient de la résolution native **et** de la densité du
modèle (points d'image par pouce). La densité est celle du modèle quand elle est connue, sinon celle de sa famille,
et l'app le signale ; le spectateur la corrige avec une barre qui doit mesurer exactement 5 cm.

iPhone Duo : l'angle de la charnière est lu quand le système le donne. Entre 40° et 150°, appareil tenu en
hauteur, l'écran devient deux rectangles (`Rig.corner`) : une moitié à plat, l'autre relevée, chacune avec sa
propre projection hors axe. L'image est continue au pli (vérifié par un test).

## 6. La projection hors axe

Pour un œil `pe` et un écran, avec `n` le plan proche :

```
va = pa − pe    vb = pb − pe    vc = pc − pe
d  = −(va · vn)
l  = (vr · va) n / d      r = (vr · vb) n / d
b  = (vu · va) n / d      t = (vu · vc) n / d
```

Matrice de projection, convention OpenGL (profondeur de −1 à 1), celle qu'attend SceneKit :

```
| 2n/(r−l)   0          (r+l)/(r−l)    0          |
| 0          2n/(t−b)   (t+b)/(t−b)    0          |
| 0          0         −(f+n)/(f−n)   −2fn/(f−n)  |
| 0          0         −1              0          |
```

Convention Metal (profondeur de 0 à 1) : seule la troisième ligne change, `−f/(f−n)` et `−fn/(f−n)`
(`ProjectionMatrixBuilder.metal`). La matrice de vue est la rotation qui amène les axes de l'écran sur ceux de la
caméra, suivie de la translation `−pe`.

`CameraUniforms` (vue, projection, vue × projection, position de la caméra) a la même disposition en Swift et dans
`Stereo.metal` : 208 octets, vérifié par un test.

Garde-fous : la distance `d` ne descend jamais sous 3 cm (`FrustumCalculator.offAxis`), donc l'image ne se
retourne pas même si la mesure s'égare. `FrustumCalculator.checked` refuse au lieu de corriger (écran dégénéré,
œil trop près ou derrière, valeur non finie, plans incohérents) : c'est la version des tests.

## 7. Le suivi

| Source | Condition, vérifiée à l'exécution | Ce qu'elle donne | Étiquette |
|---|---|---|---|
| ARKit | `ARFaceTrackingConfiguration.isSupported` | Les deux yeux en mètres, ~60 fois par seconde | `measured` |
| Vision | Caméra avant autorisée | Les yeux dans l'image ; la distance est déduite de l'écart réglé des yeux | `estimated` |
| Inclinaison | Capteur de mouvement | Un déplacement de côté, sans distance | `tilt` |
| Simulée | Choisie dans le panneau ou par `-sim` | Sept scénarios rejoués à 60 Hz | `simulated` |

Une valeur estimée n'est jamais présentée comme mesurée. Si l'écart des yeux mesuré sort de 45–80 mm, on garde
la direction d'un œil à l'autre, on prend l'écart réglé, et la mesure devient `estimated`.

États (`TrackingState`) : `unavailable`, `initializing`, `tracking`, `limited` (pièce sombre, confiance basse,
inclinaison seule), `lost` (0,6 s sans visage ; la vue reste où elle était), `recovering` (0,4 s après le retour).
Après 6 s sans visage la vue revient lentement en face. Sont gérés : refus de la caméra, interruption (appel,
autre app), source muette (battement de cœur), ARKit qui ne donne rien au bout de 3,5 s (passage à Vision).

Lissage : filtre « 1 € » sur le milieu des yeux et sur leur demi-écart, pas sur chaque œil séparément : les deux
yeux bougent d'un bloc. Anticipation au moment du dessin : `position + vitesse × retard`, le retard étant l'âge
réel de la mesure (horodatage de l'image de la caméra) plus 12 ms, borné à 20–60 ms et à 2 cm ; aucune
anticipation sous 1 cm/s ni sur une mesure de plus de 0,25 s.

## 8. Les modes de rendu

| Mode | Images | Matériel nécessaire | Remarques |
|---|---|---|---|
| A. Perspective dynamique | 1 | Aucun | Mode par défaut. Monoculaire : ce n'est pas de la stéréoscopie |
| B. Côte à côte | 2 | Visionneuse à deux lentilles, téléviseur 3D, ou vision libre | Deux fenêtres aux bonnes proportions, ou image comprimée de moitié ; écart réglable ; échange des images |
| C. Anaglyphe | 2 | Lunettes rouge-cyan | Matrices de Dubois en lumière linéaire, ou gris |
| Optique externe | 2 | Film lenticulaire ou barrière de parallaxe posés sur l'écran | Colonnes entrelacées qui suivent la tête. **Expérimental, jamais essayé sur un vrai film** |

Dans les modes à deux images, chaque œil a sa caméra (`LeftEyeCamera`, `RightEyeCamera`) : sa position, sa matrice
de vue, sa projection et son champ de vision, calculés depuis la position de cet œil à travers le même rectangle
physique. Ce n'est pas une image dupliquée puis décalée.

Les deux images restent séparées jusqu'à la sortie :

```swift
protocol StereoOutput: AnyObject {
    func targetSize(width: Int, height: Int) -> (width: Int, height: Int)
    func present(_ images: StereoImages, frame: SpatialFrame, encoder: MTLRenderCommandEncoder)
}
```

`ScreenStereoOutput` les pose sur l'écran selon le mode. Une optique capable d'afficher deux images indépendantes
n'aurait qu'à fournir sa propre sortie (`SpatialDepthRenderer.output`) ; rien d'autre ne changerait.

Replis automatiques, toujours expliqués à l'écran : sans Metal, retour à la perspective dynamique ; côte à côte sur
un écran plié, idem.

## 9. Les réglages de profondeur

| Réglage | Plage | Effet |
|---|---|---|
| `depthIntensity` | 0,25 – 1,5 | Étire ou écrase réellement la scène le long de l'axe de l'écran |
| `interocularScale` | 0 – 1,5 | Écart des deux caméras par rapport à l'écart des yeux |
| `convergenceShift` | −8 cm – +6 cm | Avance ou recule l'objet par rapport au plan de l'écran |
| `virtualCameraDistance` | 25 – 80 cm | Distance de vue quand on ne la mesure pas |
| `nearPlane`, `farPlane` | 0,5–5 cm, 1–20 m | Plans de coupe |
| `maxParallax` | 0,5 – 4° | Disparité tolérée ; au-delà, les caméras sont rapprochées |
| `trackingSmoothing` | 0 – 1 | Lissage du suivi |
| `perspectiveSensitivity` | 0,5 – 1,5 | Gain des déplacements de côté et de hauteur |

Cinq notions sont tenues séparées : la profondeur géométrique (où sont les objets), la disparité (l'écart entre les
deux images d'un point, qui découle des caméras et n'est jamais ajoutée à la main), la profondeur apparente par
rapport à l'écran, la convergence, et l'écart optique d'une visionneuse.

Le plan de disparité nulle est l'écran lui-même, par construction : les deux projections passent par le même
rectangle. Pour un point à la profondeur `z` derrière l'écran, des yeux à la distance `d` et des caméras écartées
de `b` :

```
p = b · z / (d + z)        positif derrière l'écran, nul sur l'écran, négatif devant
```

Aucun grossissement ni décalage d'image ne simule la profondeur.

## 10. Vérifications

66 tests dans `HolofoldTests/`, sans caméra :

| Fichier | Tests | Ce qui est vérifié |
|---|---|---|
| `GeometryTests.swift` | 15 | Œil centré, à gauche, à droite, en haut, en bas, plus près, plus loin ; coins de l'écran pour plusieurs tailles et orientations ; un point du plan de l'écran ne bouge pas ; sens de la parallaxe ; matrices finies ; entrées invalides refusées ; vue = inverse de la pose ; OpenGL et Metal ; disposition des structures ; continuité au pli ; calibration |
| `StereoTests.swift` | 13 | Symétrie gauche-droite ; indépendance des deux yeux ; disparité nulle sur l'écran ; `p = b·z/(d+z)` pour plusieurs écarts des yeux ; limite de disparité ; séparation ; vue unique ; coin ; bornes des réglages ; choix du mode |
| `TrackingTests.swift` | 16 | Ordre des yeux ; miroir capteur-écran ; quarts de tour ; mesuré, estimé, simulé ; mesures invraisemblables ; point neutre ; tremblement et retard du filtre ; perte, reprise, interruption, source muette ; scénarios simulés |
| `PerspectiveTests.swift` | 11 | Point de vue par défaut ; la vue suit la tête ; convergence sans saut ; perspective coupée ; point de vue fixe ; œil directeur ; position absolue ; bornes ; anticipation ; inclinaison ; coin |
| `EngineTests.swift` | 11 | Intégration : rendu piloté par des yeux simulés, suivi vers rendu par le seul protocole, quatre caméras dans le coin, intensité et convergence géométriques, mesures de performance, cadence selon la température, rapport de compatibilité, anciens réglages relus, objets existants conservés |

Lancement : `xcodegen generate`, puis `xcodebuild test -scheme Holofold` sur un simulateur. Le job
`.github/workflows/holofold-shots.yml` le fait à chaque poussée et range le résultat dans `tests.txt`.

Visualisation : le réglage « Diagnostic sur la scène » affiche l'état et la qualité du suivi, la position des deux
yeux dans le repère de l'écran, l'angle de la tête, les matrices de projection gauche et droite, la cadence, et un
schéma vu de dessus (plan de l'écran et sa normale, yeux ou caméras, champs de vision, étendue de la scène, objet).

Arguments de lancement des versions de mise au point : `-shot <écran ou objet>`, `-fold <degrés>`,
`-view <tour>,<hauteur>,<distance en cm>`, `-mode <0 à 3>`, `-sim <scénario>`, `-diag 1`.

## 11. Compatibilité et limites

Rien n'est supposé d'après le nom du modèle ; `DeviceCapabilityManager.probe` interroge le système, et le panneau
affiche le résultat.

| Capacité | Comment elle est vérifiée | Sans elle |
|---|---|---|
| Suivi du visage en 3D | `ARFaceTrackingConfiguration.isSupported` | Vision : distance estimée |
| Caméra avant | `AVCaptureDevice`, autorisation demandée explicitement | Inclinaison de l'appareil |
| Metal | `MTLCreateSystemDefaultDevice()` | Perspective dynamique seulement |
| Angle de la charnière | Disponibilité de l'API (iOS 27.1) | Un seul écran |
| Cadence de l'écran | `UIScreen.maximumFramesPerSecond` | — |
| Relief sans lunettes | Aucune API ne l'annonce : toujours « non » | Accessoire optique |

Limites connues :

- **Aucun essai sur un vrai appareil n'a été fait d'ici.** Le suivi par ARKit et par Vision, la justesse des
  repères sur chaque modèle et les performances réelles restent à vérifier en main (voir § 13).
- En deux images, le dessin est préparé sur le fil principal ; SceneKit hors écran y impose son propre coût.
- En deux images, pas d'anticrénelage multi-échantillon (la vue unique en a un, 4×).
- Le mode pour film lenticulaire repose sur la géométrie seule ; ni le pas, ni la distance, ni le décalage de pose
  n'ont pu être réglés sur un vrai film.
- La position nominale de l'objectif n'est pas vérifiée modèle par modèle (d'où le point neutre par défaut).
- La densité d'écran n'est connue avec certitude que pour quelques modèles ; les autres prennent celle de leur
  famille.

## 12. Performances

`PerformanceMonitor` mesure, sur l'appareil : images par seconde et temps par image sur les 120 dernières images,
pire temps, images en retard, temps de préparation et temps de carte graphique (modes à deux images), charge du
processeur, mémoire. Ce qui n'a pas été mesuré est affiché comme tel, jamais remplacé par une estimation.

Mesures prises pour limiter le coût : cibles de rendu créées une fois puis réutilisées ; aucune allocation par
image dans le compteur ; une seule résolution du suivi par image, partagée par toutes les vues ; cadence abaissée
à 60 puis 30 images par seconde quand l'appareil chauffe ou économise sa batterie, résolution des deux images
réduite à 75 % puis 60 % ; une image par seconde quand personne n'est devant l'écran.

Les objectifs (60 images par seconde stables, 120 sur les écrans qui le permettent) **ne sont pas déclarés
atteints** : ils ne peuvent l'être que par une mesure sur l'appareil. Les seules valeurs relevées à ce jour
viennent d'un simulateur, et sont données au § 14 pour ce qu'elles valent.

## 13. À vérifier sur un vrai appareil

1. Autoriser la caméra ; le panneau « Relief et suivi » doit afficher « suivi » et « yeux mesurés en 3D »
   (ou « distance estimée » sur un appareil sans capteur de profondeur).
2. Tête à gauche : la valeur x des deux yeux doit devenir négative, et l'on doit voir le flanc gauche de l'objet.
   Sinon : « La vue part du mauvais côté ? » dans le réglage du pli.
3. Scène test : la barre claire au sol et le cadre doivent rester collés au plan de l'écran quand on bouge.
4. Barre de 5 cm du réglage « taille réelle » : la mesurer à la règle.
5. Anaglyphe avec des lunettes rouge-cyan : le cube à cheval sur l'écran doit sortir de moitié ; inverser les
   images si le relief est en creux.
6. Diagnostic : relever images par seconde, temps de carte graphique et images en retard dans chaque mode, après
   quelques minutes d'usage.
7. iPhone Duo : plier à angle droit, vérifier que les rails de la grille de réglage restent droits au pli.

## 14. Résultats relevés

Tout ce qui suit vient de l'intégration continue (Xcode 27.1, simulateur d'iPhone 17 Pro Max). **Rien n'a été
mesuré sur un vrai appareil** : ces valeurs prouvent que le moteur tourne et que ses compteurs fonctionnent,
elles ne disent rien de la vitesse réelle d'un iPhone.

**Compilation.** Aucune erreur, aucun avertissement dans le code de l'app.

**Tests automatiques.** 66 tests, 0 échec (géométrie 15, deux caméras 13, suivi 16, perspective 11, moteur 11).

**Captures.** Scène test (de face et de côté), anaglyphe, côte à côte, colonnes entrelacées, visage simulé avec
diagnostic, panneau « Relief et suivi », objets de la galerie, écran plié en vue unique : tous s'affichent.
Une capture est sortie noire : l'anaglyphe sur l'écran plié (fusée, pli à 95°). La cause n'est pas encore
établie ; l'intégration continue relève désormais l'état de l'app et sa pile d'appels dans ce cas.

**Valeurs lues sur le diagnostic, visage simulé** (simulateur, sans valeur pour un appareil réel) :

| | Vue unique, visage qui se balance | Anaglyphe, visage qui tourne |
|---|---|---|
| Cadence du suivi | 61 par seconde | 60 par seconde |
| Avance appliquée (prédiction) | 20 ms | 22 ms |
| Images par seconde (visées : 60) | 60 | 49 |
| Temps par image, moyen / pire | 16,8 ms / 45,6 ms | 20,4 ms / 91,0 ms |
| Temps de carte graphique | non mesuré dans ce mode | 0,3 ms |
| Images en retard | 9 sur 306 | 29 sur 266 |
| Processeur, mémoire | 19 %, 30 Mo | 49 %, 35 Mo |
| Écart des caméras | — | 48 % de l'écart des yeux (30,3 mm) |
| Disparité | — | de −0,2° à +2,0° (la limite réglée) |

La dernière ligne montre la limite de disparité au travail : l'écart des caméras a été réduit de lui-même pour
que le fond de la pièce ne dépasse pas 2°.
