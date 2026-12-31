# Holofold — SpatialDepthEngine

> Nom public depuis le 9 décembre 2026 : **Fold Holo : hologram** sur l'App Store, « Fold Holo » sous l'icône et
> dans l'app (le 8 décembre, l'app s'est appelée Veyra pendant quelques builds). Le projet, la cible, le dossier
> et l'identifiant `com.padelup.holofold` gardent le nom Holofold, que personne ne voit.
>
> Depuis Fold Holo, l'app ne montre plus qu'une chose : l'objet debout dans le coin de l'iPhone Duo plié en
> équerre (§ 18). Les sections 1 à 17 décrivent le moteur tel qu'il a été construit ; ce qu'elles disent de
> l'écran ordinaire, de l'iPad, de la pièce en retrait et du rendu en deux images reste dans le code, mais
> n'est plus proposé au spectateur.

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

iPhone Duo : l'angle de la charnière est lu quand le système le donne. Entre 40° et 150°, quand le pli est
horizontal et que la scène occupe les deux moitiés, l'écran devient deux rectangles (`Rig.corner`) : une moitié
à plat, l'autre relevée, chacune avec sa propre projection hors axe. L'image est continue au pli (vérifié par un
test). Le détail des écrans et des postures du Duo est au § 15.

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

Corrections du 12 décembre 2026, d'après une comparaison avec le projet libre Ghostlight (Nyllon LLC, licence
MIT ; aucun code n'en est copié, seules les idées sont reprises et réécrites ici) :

- **Center Stage coupé** pour l'app (`AVCaptureDevice.centerStageControlMode = .app`, `isCenterStageEnabled =
  false`) : il recadre l'image pour garder le visage au milieu, ce qui annule le déplacement que l'on mesure.
- **Cadence de la caméra tenue entre 30 et 60 images par seconde** (Vision) quand le format en service le permet
  (`activeVideoMin/MaxFrameDuration`, appliqué après le lancement de la session) ; sinon rien n'est changé. Le
  premier relevé sur un vrai Duo donnait 15 mesures par seconde : l'effet de ce réglage n'est pas encore mesuré.
- **Bonds écartés** : d'une image à la suivante (moins de 0,25 s), un déplacement de plus de 14 cm du milieu des
  yeux est ignoré ; s'il se confirme sur 3 images de suite au même endroit, il est accepté et le filtre repart de
  là. Essai : `testIsolatedJumpsAreRejectedAndConfirmedOnesAccepted`.
- **Caméra refusée** : la ligne d'état dit « Caméra refusée : touchez ici pour l'autoriser » et ouvre les réglages
  de l'app (`UIApplication.openSettingsURLString`), au lieu du seul « inclinez l'appareil ».

Restent à essayer : ARKit sur la caméra intérieure du Duo, l'anticipation dans la posture pliée, l'origine du
trait noir au pli.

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

131 tests dans `HolofoldTests/`, sans caméra ni appareil :

| Fichier | Tests | Ce qui est vérifié |
|---|---|---|
| `GeometryTests.swift` | 15 | Œil centré, à gauche, à droite, en haut, en bas, plus près, plus loin ; coins de l'écran pour plusieurs tailles et orientations ; un point du plan de l'écran ne bouge pas ; sens de la parallaxe ; matrices finies ; entrées invalides refusées ; vue = inverse de la pose ; OpenGL et Metal ; disposition des structures ; continuité au pli ; calibration |
| `StereoTests.swift` | 13 | Symétrie gauche-droite ; indépendance des deux yeux ; disparité nulle sur l'écran ; `p = b·z/(d+z)` pour plusieurs écarts des yeux ; limite de disparité ; séparation ; vue unique ; coin ; bornes des réglages ; choix du mode |
| `TrackingTests.swift` | 16 | Ordre des yeux ; miroir capteur-écran ; quarts de tour ; mesuré, estimé, simulé ; mesures invraisemblables ; point neutre ; tremblement et retard du filtre ; perte, reprise, interruption, source muette ; scénarios simulés |
| `PerspectiveTests.swift` | 14 | Point de vue par défaut ; la vue suit la tête ; convergence sans saut ; perspective coupée ; point de vue fixe ; œil directeur ; position absolue ; bornes ; anticipation ; inclinaison ; coin vu depuis la moitié relevée ; le coin suit la tête sans à-coup ; un œil à l'aplomb de l'objet ne fait pas basculer la vue de côté ; l'œil reste devant les deux écrans |
| `FoldTests.swift` | 34 | Appareil pliable : pli lu dans la zone de séparation, ou supposé (et signalé) dans une fenêtre qui occupe toute la dalle, jamais dans une fenêtre partielle ; cadence d'écran transitoire non retenue ; écran en service et posture ; état par paliers, sans clignotement ; scène à cheval sur le pli ou d'un côté ; projection du coin ; zones de dessin jointes sur le pli ; mise en page de chaque configuration et rien d'interactif sur le pli ; caméra sur l'autre moitié (repère, rotation autour du pli) ; taille de l'objet identique d'un écran à l'autre ; scène conservée à chaque changement ; calibration propre à chaque écran, enregistrée et relue ; taille réelle tirée de la dalle en service ; profils ; plan, ordre et reprise des transitions ; choix de la caméra ; côté du pli qui porte l'objectif (zone du système, puis place relevée sur le modèle, puis réglage) ; place relevée de l'objectif ramenée au centre de la scène |
| `EngineTests.swift` | 11 | Intégration : rendu piloté par des yeux simulés, suivi vers rendu par le seul protocole, quatre caméras dans le coin, intensité et convergence géométriques, mesures de performance, cadence selon la température, rapport de compatibilité, anciens réglages relus, objets existants conservés |
| `DinosaurTests.swift` | 10 | Dinosaures animés (§ 16) : les deux fichiers se lisent, avec leur maillage, leurs os et leurs animations ; un fichier coupé ou incohérent est refusé ; la pose de repos laisse chaque sommet à sa place ; des sommets déformés par une pose connue tombent où le fichier de l'auteur les met ; le numéro boucle sans saut d'un geste à l'autre ; chaque son part une fois par tour, jamais après une pause ni quand le temps est figé ; le reflet suit le vrai animal et reste muet ; le mouvement part de l'instant où l'objet est exposé ; les six fichiers de sons se lisent (trois pour les dinosaures, deux pour l'anneau, le carillon des fêtes) ; le réglage « Sons » est enregistré |
| `CornerTests.swift` | 18 | Coin à points (§ 17 et 18) : l'objet remplit le coin (hauteur, largeur ou profondeur selon l'écran) ; grossissement et avance bornés, pieds sur l'écran ; l'anneau et le semis tiennent sur la moitié à plat ; le demi-cercle (dormant) et l'angle qu'un doigt y parcourt ; un doigt qui glisse sur la moitié à plat tourne l'objet, rien hors d'elle ; le décor construit (mur, sol, ombre, anneau, faisceaux, textures) et la pièce en retrait rétablie ; le moteur montre le coin à points par défaut ; l'objet reste fixé sur le pli quel que soit l'œil ; la matérialisation ; l'objet appelé depuis l'anneau (faisceaux, révélation de bas en haut, renvoi) ; toucher l'anneau renvoie l'objet, toucher ailleurs non ; le guide de position (charnière, distance, hauteur du regard, hystérésis, aiguille de la jauge) ; la galerie, les cartes des astres, l'hologramme ; la rotation tenue par le doigt, arrêtée, reprise ; les commandes sur la moitié à plat, hors des marges et du pli ; réglages enregistrés et relus |

Lancement : `xcodegen generate`, puis `xcodebuild test -scheme Holofold` sur un simulateur. Le job
`.github/workflows/holofold-shots.yml` le fait à chaque poussée et range le résultat dans `tests.txt`.

Visualisation : le réglage « Diagnostic sur la scène » affiche l'état et la qualité du suivi, la position des deux
yeux dans le repère de l'écran, l'angle de la tête, les matrices de projection gauche et droite, la cadence, et un
schéma vu de dessus (plan de l'écran et sa normale, yeux ou caméras, champs de vision, étendue de la scène, objet).

Arguments de lancement des versions de mise au point : `-shot <écran ou objet>`, `-fold <degrés>`,
`-view <tour>,<hauteur>,<distance en cm>`, `-mode <0 à 3>`, `-sim <scénario>`, `-diag 1`, `-studio 1` (panneau
du studio à côté de la scène), `-arrange 1` ou `2` (dispositions côte à côte ou superposée du système, à l'essai),
`-orient laptop` ou `book` (demande au système de tourner l'interface pour que le pli soit horizontal ou vertical),
`-clock <secondes>` (fige l'objet exposé tel qu'il est tant de secondes après son arrivée), `-spin <degrés>`
(tourne l'objet de cet angle et l'y laisse), `-zoom <facteur>` (sa taille dans le coin à points), `-decor 1`
(la pièce en retrait sur l'écran plié), `-controls 1` (les commandes restent affichées), `-summon idle` (l'anneau
attend, objet rangé) ou `-summon <0 à 1>` (fige l'apparition à cette fraction), `-tray objects` ou `size` (déplie le
tiroir des objets ou le curseur de taille).
`-fold` impose une charnière à l'app : c'est une simulation, utile pour les captures sur un simulateur
d'iPhone ordinaire, jamais présentée comme le comportement d'un appareil réel.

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

- **Aucun essai sur un vrai appareil n'a été fait d'ici** (un seul relevé a été reçu, § 14). Le suivi par ARKit et par Vision, la justesse des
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
7. iPhone Duo : tourner l'appareil pour que le pli soit horizontal, le plier à angle droit, une moitié posée à
   plat, masquer le panneau ; vérifier que les rails de la grille de réglage restent droits au pli. La suite des
   vérifications propres au Duo est au § 15.

## 14. Résultats relevés

Tout ce qui suit vient de l'intégration continue (Xcode 27.1, simulateurs « iPhone 17 Pro Max » et « iPhone Duo »
sous iOS 27.2), sauf le paragraphe « Premier relevé sur un iPhone Duo réel » plus bas. **Aucune vitesse n'a été
mesurée sur un vrai appareil** : ces résultats prouvent que le code compile, que le
moteur tourne et que ses compteurs fonctionnent. Ils ne disent rien de la vitesse réelle d'un iPhone, ni du suivi
du visage par une vraie caméra (les simulateurs n'en ont pas).

**Compilation.** Aucune erreur, aucun avertissement dans le code de l'app.

**Tests automatiques.** 121 tests, 0 échec (géométrie 15, deux caméras 13, suivi 16, perspective 13, appareil
pliable 34, moteur 11, dinosaures 10, coin à points 9).

**Captures sur l'iPhone 17 Pro Max** (49 écrans). Tous s'affichent : scène test, anaglyphe, côte à côte, colonnes
entrelacées, visage simulé avec diagnostic, panneau « Relief et suivi », objets de la galerie, studio ouvert et
plié, les neuf écrans des dinosaures (§ 16 : T-Rex au repos, rugissant de face et de côté, en plein saut ;
Diplodocus au repos et fouettant de la queue ; les deux dans le coin de l'écran plié ; T-Rex en anaglyphe), et les
quatre écrans du coin à points (§ 17 : T-Rex vu d'en bas, avec les commandes, grossi, et l'ancienne pièce rappelée
par le réglage). Les quatre écrans pliés en deux images, qui sortaient noirs, s'affichent : la correction décrite
au § 15 est confirmée. Sur cet iPhone le pli est imposé à l'app (`-fold`), et le diagnostic l'écrit : « pli
supposé au milieu ».

Les écrans en fenêtre (appareil non plié) ont été comparés un à un à ceux de la version précédente : même pièce,
même socle, même objet. Un écran, la planète en anaglyphe, est sorti noir à la première prise et correct à la
seconde, quelques secondes plus tard : le relevé de la pile montre le simulateur occupé à compiler un programme
de dessin, pas l'app en défaut. Ce délai n'a pas été mesuré sur un vrai appareil.

**Captures sur le simulateur iPhone Duo** (31 écrans, puis une suite de transitions). Ici rien n'est imposé à
l'app : la charnière du simulateur est déplacée de l'extérieur, et l'app lit ce que le système lui en dit.
Dans la version qui apporte le coin à points, seuls les treize écrans où l'interface est tournée (le coin, le
studio, le réglage, l'appareil rouvert) ont été repris ; les écrans fermé, ouvert et en livre sont ceux de la
version précédente, dont la mise en page n'a pas changé.

| Simulateur | Ce que l'app lit du système | Ce que l'app affiche |
|---|---|---|
| Fermé | Écran extérieur, fenêtre 466 × 678 points, 0° | Scène en plein écran, commandes par-dessus ; réglage « Écran extérieur · 77,2 × 112,3 mm » |
| Ouvert | Écran intérieur, fenêtre 951 × 669 points (interface en paysage), 180°, pli vertical à 476 points donné par le système, à plat | Scène en grand, panneau du studio à droite ; ou scène en plein écran |
| À moitié plié | 87° à 95° pour 90° demandés, pli vertical actif | Scène sur la moitié gauche, panneau, commandes, réglage ou accueil sur la moitié droite ; rien sur le pli |
| Ouvert, interface tournée | Fenêtre 669 × 951 points (interface en portrait), pli horizontal à 476 points, à plat | Scène en haut, panneau dessous |
| À moitié plié, interface tournée | 87° à 93° pour 90° demandés, 113° pour 110°, 118° pour 115° ; pli horizontal actif | Panneau caché : l'objet dans le coin à points (§ 17), à cheval sur le pli, deux fenêtres hors axe, le cartouche affiche l'angle lu ; panneau montré : scène sur la moitié relevée, commandes sur la moitié posée ; l'anaglyphe s'affiche aussi sur l'écran plié |

Ce que ces essais ont appris :

- L'écran intérieur s'ouvre en paysage, avec un pli **vertical**. La posture naturelle à moitié plié est donc
  celle du livre (scène d'un côté, commandes de l'autre). Le coin holographique demande de tourner l'appareil
  pour que le pli soit horizontal, une moitié posée à plat.
- La rotation a été obtenue en demandant au système de tourner l'interface (`requestGeometryUpdate`, argument
  `-orient` des versions de mise au point). Le simulateur l'accepte dans les deux sens ; la rotation en main n'a
  pas pu être essayée.
- L'angle lu n'est pas l'angle demandé (87° à 95° pour 90°, 121° à 123° pour 120°). La mise en page n'en dépend
  pas : elle suit l'état de la charnière et les zones du système.
- Suite de dix transitions dans la même app, sans la relancer (fermé, ouvert, à moitié plié, 120°, fermé, ouvert,
  à moitié plié, fermé, à moitié plié, ouvert) : l'app passe d'un écran à l'autre à chaque fois, reste en marche,
  garde sa scène, et ses compteurs continuent. Une fermeture suivie d'une ouverture produit environ sept
  changements d'état (la charnière, la fenêtre et la zone de séparation arrivent séparément).
- La même suite avec un visage simulé qui disparaît deux secondes toutes les six secondes : le diagnostic passe
  de « suivi · visage simulé » à « visage perdu » et retour, et le suivi reprend après chaque changement d'écran.
  C'est la chaîne du suivi qui est essayée là, pas une caméra.
- Juste après une fermeture, l'écran extérieur a annoncé un instant une cadence de 1 image par seconde, et l'app
  l'a retenue comme objectif. Corrigé : une cadence d'écran inférieure à 30 n'est plus retenue, et le réglage est
  refait dès que l'écran en annonce une autre. Au passage suivant, l'objectif affiché est resté à 60.
- La machine de l'intégration continue est inégale : au dernier passage, deux captures (studio ouvert, anaglyphe
  dans le coin) ont été prises avant que l'app ait fini de démarrer, et l'outil de charnière a manqué un pas de
  la suite. Ces deux écrans sont ceux du passage précédent, dont le code de rendu est le même.
- Le simulateur n'a pas de caméra : le diagnostic affiche « aucune caméra tournée vers vous » et le suivi reste
  « indisponible ». Ni le choix de la caméra par le système, ni ARKit, ni Vision n'ont pu être essayés là.
- Le redimensionnement libre de la fenêtre (mode « resizable » de Device Hub) n'a pas démarré sur la machine de
  l'intégration continue : il n'a pas été essayé. Les changements de taille essayés sont ceux du passage d'un
  écran à l'autre et de la rotation.

L'outil qui déplace la charnière du simulateur (`duo-hinge`, logiciel libre, pris à une version relue) passe par
des interfaces privées du simulateur. Il ne sert qu'à ces essais, sur la machine de l'intégration continue, et
n'entre jamais dans l'app, qui n'utilise que des API publiques.

**Valeurs lues sur le diagnostic** (simulateurs, sans valeur pour un appareil réel) :

| | Images par seconde (visées : 60) | Temps par image, moyen / pire | Processeur, mémoire |
|---|---|---|---|
| iPhone, vue unique, visage simulé | 54 | 18,6 ms / 168,1 ms | 23 %, 30 Mo |
| iPhone, anaglyphe, visage simulé | 39 | 25,4 ms / 183,4 ms | 26 %, 32 Mo |
| iPhone, anaglyphe sur l'écran plié, visage simulé | 25 | 39,7 ms / 397,4 ms | 16 %, 32 Mo |
| Duo fermé (écran extérieur) | 59 | 17,1 ms / 51,9 ms | 15 %, 31 Mo |
| Duo ouvert, panneau du studio | 60 | 16,7 ms / 25,8 ms | 23 %, 47 Mo |
| Duo à moitié plié, pli vertical | 59 | 17,1 ms / 68,9 ms | 12 %, 33 Mo |
| Duo, coin à cheval sur le pli (87°) | 58 | 17,4 ms / 88,8 ms | 23 %, 38 Mo |
| Duo, coin à cheval sur le pli (113°) | 55 | 18,2 ms / 88,4 ms | 31 %, 32 Mo |

Suivi simulé sur l'iPhone : 60 à 61 mesures par seconde, avance appliquée de 20 à 26 ms. En anaglyphe, le temps
de carte graphique lu est de 0,3 à 0,4 ms, et l'écart des caméras a été réduit de lui-même (71 % de l'écart des
yeux en vue droite, 62 % sur l'écran plié) pour que la disparité ne dépasse pas 2°. L'anaglyphe sur l'écran plié
est le mode le plus lourd (quatre rendus par image) : c'est le premier à mesurer sur un appareil.

### Premier relevé sur un iPhone Duo réel (8 décembre 2026)

Trois captures d'écran prises sur un iPhone Duo (iPhone19,4, iOS 27.2.1 ; le build 2 de la version 1.0 était alors
le seul distribué), écran intérieur à moitié plié, pli horizontal, appareil décrit comme « plié à 90 degrés ».
Ce qu'elles montrent :

| | Relevé |
|---|---|
| Dalle intérieure | 2007 × 2853 points de dalle, fenêtre de 669 × 951 points, 120 images par seconde : comme le simulateur |
| Carte graphique | Apple A20 Pro GPU |
| Charnière | angle fourni par le système ; 114° lu au moment de la capture |
| Caméra du suivi | « Inner Ultra Wide Camera », désignée par le système |
| Suivi | Vision (pas ARKit) : 15 mesures par seconde, 69 ms de retard |
| Objectif | boîtier contre le bord gauche de la moitié du haut (à 6 % de la largeur, 27 % de la hauteur de la fenêtre) |

**Le défaut constaté.** L'app supposait l'objectif sur la moitié posée à plat, qui voit le visage par en dessous
(réglage « Caméra sur la moitié relevée » éteint par défaut). Sur l'appareil, il est sur la moitié relevée. Deux
conséquences, visibles sur les captures :

- dans le coin, « vers le haut de l'image » était lu comme « vers le fond » et la distance comme une hauteur :
  l'œil était placé à l'aplomb de l'objet, et le moindre écart de côté faisait basculer la vue jusqu'à sa butée
  (mur et sol déformés en biais, objet couché) ;
- avec le panneau sur la moitié du bas, les mesures tournaient autour du pli alors que l'objectif était déjà sur
  la moitié de la scène : vue rasante, scène étirée.

**La correction** (build 4, non encore vérifiée sur l'appareil au moment où ces lignes sont écrites ; sur le
simulateur iPhone Duo plié à 87°, le diagnostic écrit bien « objectif moitié du haut · relevé sur ce modèle ») : la moitié qui porte
l'objectif n'est plus un réglage par défaut, elle vient du système ou du relevé ci-dessus (§ 15, « Les
caméras ») ; un œil mesuré à l'aplomb de l'objet garde une part « vers l'avant » au lieu de partir de côté ; la
focale qui sert à estimer la distance est lue sur la caméra lancée.

**Ce que ce relevé ne dit pas.** Ni si le système signale lui-même la zone de l'objectif, ni si 114° est l'angle
réel du pli, ni la justesse de la distance estimée, ni la cadence du rendu. Le suivi à 15 mesures par seconde est
bas pour un effet de parallaxe ; il n'a pas été modifié ici.

## 15. iPhone Duo : deux écrans, un pli

Le code propre à l'appareil pliable est dans `Holofold/Foldable/`, ses tests dans `HolofoldTests/FoldTests.swift`.
Il n'ajoute pas d'application à côté de l'existante : il règle la géométrie du rendu et la mise en page de
l'interface, et laisse intacts le moteur 3D, les objets, les modes de rendu et les réglages.

**Le pli n'est pas une optique.** C'est une limite de mise en page et un angle entre deux moitiés d'écran. Il ne
sépare pas les images de l'œil gauche et de l'œil droit, et l'app ne le prétend nulle part : le rapport de
compatibilité l'écrit en toutes lettres (ligne « Écran en service »).

### Ce que le système dit, et ce que l'app en fait

Seules des API publiques d'iOS 27.1 sont utilisées, vérifiées dans le SDK installé (job `holofold-sdk.yml`) :

| Information | API | Usage |
|---|---|---|
| État et angle de la charnière | `onHingeChange`, `DeviceHingeContext`, `DeviceHinge.status`, `.angle` | Fermé, à moitié ouvert, ouvert à fond ; l'angle sert à la projection du coin |
| Où passe le pli | `GeometryProxy.reservedRegions(kind: .division, options: [.includeInactive], layoutDirectionBehavior: .fixed)` | Position, sens et bande à laisser libre |
| Zones masquées | `reservedRegions(kind: .occlusion, …)` | De quel côté du pli se trouve l'élément masquant |
| Contenu principal et secondaire | `ArrangementView`, `ArrangementViewStyle` | La scène est le contenu principal, le panneau le secondaire |
| Caméras tournées vers le spectateur | `AVCaptureDeviceDirectionCoordinator`, `forwardFacingDeviceDescriptors` | Choix de la caméra du suivi |
| Caméras de l'appareil | `AVCaptureDevice.DiscoverySession` (dont `.builtInInnerUltraWideCamera`, `.builtInOuterUltraWideCamera`) | Liste des candidates |
| Suivi 3D possible avec une caméra | `ARFaceTrackingConfiguration.isSupported`, `supportedVideoFormats[].captureDeviceType` | ARKit, sinon Vision |
| Écran qui montre la fenêtre | `UIWindowScene.screen`, `effectiveGeometry.interfaceOrientation` | Échelle, cadence, orientation |

Aucune API privée, aucun capteur d'angle lu directement, et plus aucune référence à `UIScreen.main`. Le système
ne garantit ni la cadence ni la précision de l'angle : l'état de la mise en page ne dépend que de l'état de la
charnière (par paliers), l'angle ne sert qu'à la projection. Quand une information manque, le code le dit au lieu
de l'inventer : sans zone de séparation, le pli est supposé au milieu et marqué `measured: false`, et le
diagnostic affiche « pli supposé au milieu ». Cette supposition n'est faite que pour une fenêtre qui occupe toute
la dalle intérieure (ou quand les dalles de l'appareil ne sont pas connues) : dans une fenêtre partielle, rien
ne dit où passe le pli, et l'app n'en dessine aucun (test `testFoldIsNotAssumedInAPartialWindow`).

### Les modules

| Fichier | Rôle |
|---|---|
| `FoldableDisplayProfile.swift` | Les écrans (`DisplayRole`), les postures (`FoldPosture`), les dalles connues (`FoldableCatalog`) et d'où vient chaque chiffre (`PanelSource`), la calibration d'un écran (`DisplayCalibration`), et les profils `InnerDisplayProfile`, `OuterDisplayProfile`, `FoldedDisplayProfile`, `SingleDisplayProfile` |
| `FoldGeometryEngine.swift` | Le pli dans la fenêtre, l'écran en service, la posture ; ce que le pli fait à la vue 3D (`StageFold`) ; les écrans vus par la projection ; le relais d'une caméra placée sur l'autre moitié ; la taille de l'objet |
| `FoldableDeviceManager.swift` | Reçoit la charnière et la fenêtre, en tire l'état, ne prévient que quand il change par paliers (avec une marge de 5° autour des limites) |
| `SpatialLayoutEngine.swift` | Où vont la scène et les commandes (`SpatialPlan`), sans rien sur le pli |
| `MultiDisplayCalibrationEngine.swift` | Une calibration par écran ; la taille réelle de la zone dessinée ; le profil en service |
| `FoldTransitionCoordinator.swift` | Ce qui est refait, et dans quel ordre, quand l'appareil change d'état ; la reprise du suivi |
| `AdaptiveCameraManager.swift` | La caméra à utiliser pour le suivi, et si ARKit sait travailler avec elle |
| `FoldAwareRenderer.swift` | Le découpage des zones de dessin sur le pli |
| `FoldableStudioView.swift` | Le conteneur SwiftUI (`ArrangementView` et son style), commun à toutes les dispositions |

Le suivi, la calibration, la projection, le rendu et l'interface restent séparés : `Showcase` les relie, et les
fonctions de décision sont pures (testées sans appareil).

### Les trois configurations

| Configuration | Mise en page | Projection |
|---|---|---|
| **Ouvert à plat** (écran intérieur) | La scène en grand, un panneau de commandes à côté (en paysage) ou dessous (en portrait), 36 % de la fenêtre borné entre 280 et 380 points. Le panneau se cache : la scène reprend tout l'écran | Une seule fenêtre hors axe, de la taille réelle de la zone dessinée |
| **À moitié plié, pli horizontal** | Panneau montré : la scène sur la moitié relevée, les commandes sur la moitié posée. Panneau caché : l'objet tient dans le coin, à cheval sur le pli (entre 40° et 150°) | Deux fenêtres hors axe qui font l'angle de la charnière, coupées là où le système situe le pli |
| **À moitié plié, pli vertical** | La scène d'un côté du pli (celui de la zone masquée quand le système en signale une, sinon à gauche, au choix du spectateur), les commandes de l'autre | Une fenêtre hors axe sur une moitié |
| **Fermé** (écran extérieur) | La scène en plein écran, les commandes par-dessus, qui s'effacent seules | Une fenêtre hors axe, avec la dalle et la calibration de l'écran extérieur |

Dans toutes les configurations, ni le panneau ni les commandes ne touchent la bande du pli (test
`testNothingInteractiveEverSitsOnTheFold`, y compris pour un pli très excentré).

Sur le simulateur de l'iPhone Duo, l'écran intérieur s'ouvre en paysage (951 × 669 points) et son pli est
vertical : ouvert à moitié sans le tourner, l'appareil est donc dans la troisième ligne du tableau. Le coin
holographique de la deuxième ligne s'obtient en tournant l'appareil d'un quart de tour, une moitié posée à plat.
Le panneau du studio le dit quand l'appareil est plié en livre ; une fois l'appareil tourné, il dit de masquer le
panneau, qui occupe la moitié posée, pour que l'objet prenne le coin.

La vue 3D garde la même identité SwiftUI dans toutes les dispositions : elle est déplacée et redimensionnée,
jamais recréée. C'est la place réelle de la vue dans la fenêtre (`view.convert(bounds, to: nil)`) qui décide de la
projection : le moteur ne dépend pas de la façon dont l'interface est écrite.

### La taille de l'objet ne dépend pas de l'écran

Sur un appareil pliable connu, la taille de l'objet est fixée une fois : la plus petite de celles que chaque
configuration choisirait seule (`FoldGeometryEngine.objectSize`, 51,3 mm pour les dalles du Duo). L'objet garde
donc sa taille réelle quand on ouvre, plie ou ferme l'appareil. Sur les autres appareils rien ne change : chaque
fenêtre choisit, comme avant.

### La calibration, écran par écran

Les corrections du spectateur (taille réelle, angle du pli, hauteur du regard, axes, côté de la caméra, distance
de vue) sont celles de l'écran en service. Celles des autres écrans attendent dans `Tuning.displays`, et sont
échangées quand l'app change d'écran (`MultiDisplayCalibrationEngine.switched`). Un écran jamais réglé part des
valeurs par défaut : il n'hérite jamais de celles d'un autre.

Taille physique : pour une dalle connue, `points par mètre = densité / échelle native / 0,0254`. Les dalles du
Duo viennent du profil « iPhone Duo » du simulateur de Xcode 27.1 (identifiant `iPhone19,4`) :

| Écran | Points d'image | Densité | Points | Taille calculée |
|---|---|---|---|---|
| Extérieur | 1398 × 2034 | 460 par pouce | 466 × 678 | 77,2 × 112,3 mm |
| Intérieur | 2007 × 2853 | 460 par pouce | 669 × 951 | 110,8 × 157,5 mm |

**Ces valeurs n'ont pas été vérifiées sur un appareil réel.** Elles sont marquées « profil du simulateur Xcode, à
vérifier sur l'appareil » (`PanelSource.simulatorProfile`, `densityVerified = false`), et la barre de 5 cm du
réglage « taille réelle » reste le juge, pour chaque écran séparément.

### Les caméras

Rien n'est supposé sur les caméras d'un appareil pliable :

- celle qui regarde le spectateur est demandée au système, pour la vue qui montre la scène ; s'il ne répond pas,
  c'est la caméra avant habituelle ;
- le suivi 3D d'ARKit n'est retenu que si ARKit annonce le suivi du visage **et** sait travailler avec le type de
  la caméra retenue ; sinon la caméra est analysée par Vision ; sans caméra, l'inclinaison de l'appareil ;
- une seule caméra sert à la fois : le suivi n'est jamais lancé sur deux caméras ;
- quand la caméra change (autre écran), le suivi est arrêté puis relancé proprement.

Sur un écran à moitié plié, l'objectif peut être sur l'autre moitié que celle qui montre la scène. Ses mesures
tournent alors autour du pli avant de servir (`CameraRelay`, `FoldGeometryEngine.pose`). Laquelle des deux moitiés
porte l'objectif est décidé dans cet ordre (`FoldGeometryEngine.lens`, résultat dans `LensPlacement`) :

1. **ce que le système signale** : une zone masquée (`.occlusion`) d'un seul côté du pli est le boîtier de
   l'objectif ;
2. sinon **la place relevée sur un appareil réel de ce modèle** (`FoldableCatalog.innerLens`) : pour l'iPhone Duo,
   contre le bord gauche, dans la moitié du haut de la fenêtre tenue en portrait. C'est un relevé sur des captures
   d'écran, pas une donnée d'Apple ; hors du portrait, le côté est déduit par quarts de tour, pas observé ;
3. sinon **le réglage du spectateur** (« Caméra sur la moitié relevée », « Caméra sur l'autre moitié »).

Le spectateur peut reprendre la main : « Place de la caméra automatique », dans « La vue part du mauvais côté ? ».
Le panneau « Relief et suivi » écrit ce qui a été retenu et d'où on le tient (ligne « Place de l'objectif »), et le
diagnostic aussi (ligne « objectif »).

La même place relevée sert de position de l'objectif par rapport au centre de la scène
(`FoldGeometryEngine.observedMount`), à la place de la position nominale d'un iPhone (en haut, au milieu) ; elle ne
compte que pour la « position absolue ».

Sans ARKit, la distance des yeux vient de la focale de la caméra. Elle est lue dans la matrice jointe à chaque
image quand la caméra la fournit (`isCameraIntrinsicMatrixDeliveryEnabled`), sinon dans le champ annoncé pour le
format en service, lu une fois la caméra lancée (champ de l'image redressée pour une caméra très grand-angle).

### Les transitions

`FoldTransitionCoordinator.plan` dit ce qu'un changement d'état demande, et rien de plus :

| Changement | Calibration | Géométrie et rendu | Suivi |
|---|---|---|---|
| Autre écran (fermer, ouvrir) | Celle de l'écran rejoint | Recalculés | Arrêté puis relancé (la caméra a pu changer) |
| Même écran, autre posture | — | Recalculés | Continue ; « bien en face » est repris |
| Même posture, coin possible ou non | — | Recalculés | Continue |
| Seul l'angle bouge | — | Projection seule | Continue |

L'ordre est toujours : calibration, puis géométrie, puis suivi. La scène n'est jamais reconstruite : l'objet, sa
rotation, les réglages de profondeur et le mode de rendu restent ce qu'ils étaient (test
`testSceneSurvivesEveryLayoutChange`). Pendant 0,6 seconde après un changement de géométrie, la vue rejoint sa
nouvelle place en douceur au lieu d'y sauter. Si, trois secondes après un changement d'écran, le suivi est resté
sans caméra, il est relancé ; une seconde fois six secondes plus tard ; pas davantage. `Showcase` appartient à
l'app et non à la fenêtre : si le système remplace la fenêtre en changeant d'écran, la scène reste.

### Le rendu en deux images sur un écran plié

L'anaglyphe et les colonnes entrelacées sortaient noirs sur un écran plié. La pile d'appels relevée sur le
simulateur a donné la cause : SceneKit ne laisse que trois rendus en attente par `SCNRenderer`, et le quatrième
rendu d'un même tampon de commandes (œil droit, moitié du bas) attendait pour toujours un tampon pas encore
envoyé. Chaque moitié d'écran a désormais son moteur de rendu (deux rendus par tampon et par moteur) ; celui du
sol est créé à la demande et libéré quand l'écran est déplié.

### Ce qui n'a pas pu être vérifié d'ici

Un seul relevé a été fait sur un iPhone Duo réel (trois captures d'écran, § 14). Restent à vérifier sur
l'appareil :

1. Le suivi du visage par ARKit avec chacune des caméras avant (écran intérieur, écran extérieur). Sur l'écran
   intérieur, le relevé montre que c'est Vision qui a servi, pas ARKit.
2. Quelle moitié de l'écran intérieur porte l'objectif quand l'appareil est tenu en paysage (pli vertical) : seule
   la tenue en portrait a été relevée. Et si le système signale lui-même la zone masquée par l'objectif : la
   ligne « Place de l'objectif » le dira.
3. La densité réelle des deux dalles (barre de 5 cm, une fois par écran).
4. La convention d'angle de la charnière : 0° fermé et 180° à plat sur le simulateur, à confirmer sur l'appareil.
   Le relevé donne 114° pour un pli décrit comme « à 90 degrés » : l'écart n'est pas expliqué (angle réel, ou
   lecture du capteur). Le réglage du pli permet de le corriger à la main.
5. Le passage d'un écran à l'autre en main : sur le simulateur la même app continue et garde sa scène, mais le
   temps que prend la bascule et le comportement de la caméra pendant ce temps ne s'y voient pas.
6. La cadence réelle (60 et 120 images par seconde) dans chaque configuration, à commencer par l'anaglyphe sur
   l'écran plié.
7. La rotation en main : sur le simulateur elle n'a été obtenue qu'en demandant au système de tourner l'interface.
8. Le redimensionnement libre de la fenêtre, si l'appareil le propose : il n'a pas pu être essayé.
9. Les dispositions `.split` et `.overlay` du système (`ArrangementView`) : l'app utilise son propre style ;
   celles du système ont seulement été regardées sur le simulateur, appareil ouvert.

## 16. Les dinosaures animés

La galerie montre deux animaux animés, pensés pour les enfants : un **T-Rex** et un **Diplodocus**. Ce sont les
seuls objets qui viennent de fichiers embarqués ; tous les autres sont faits de formes simples dans le code.

### D'où ils viennent

| Élément | Source | Auteur | Licence |
|---|---|---|---|
| Les deux modèles et leurs animations | « Animated Dinosaur Pack » (décembre 2018), `FBX_Trex.fbx` et `FBX_Apatosaurus.fbx` | Quaternius | CC0 1.0 (fichier `License.txt` du pack) |
| Le rugissement du T-Rex et l'appel du sauropode | « T-rex Calls » (OpenGameArt) | CaveboyTup | CC0 |
| Le choc au sol | `stomp_01`, dans « 80 CC0 creature SFX #2 » (OpenGameArt) | rubberduck | CC0 |

Le sauropode du pack est nommé **Apatosaurus** par son auteur. Il est présenté sous le nom « Diplodocus », un
animal de la même famille et de même allure ; le nom se change en un mot dans `Gallery.all`.

Les deux voix sont deux passages du même enregistrement : personne n'a jamais entendu un dinosaure, ce sont des
sons d'ambiance, pas une reconstitution.

### Du fichier de l'auteur au fichier de l'app

Les outils sont dans `tools/dino/` ; ils refont les cinq fichiers de `Holofold/Dinos/` à l'octet près (vérifié).

- `fbx.py` lit un FBX binaire (un arbre de nœuds) ; `dino_lire.py` en tire le maillage, le squelette et les
  courbes d'animation ; `dino_modele.py` découpe les faces en triangles, garde les quatre os les plus influents
  par sommet et calcule la place de chaque os à chaque image.
- `dino_export.py` écrit le fichier « .dino » : l'animal est posé sur y = 0, la tête vers +z, et réduit pour que
  son plus grand rayon autour de l'axe du plateau, toutes poses confondues, vaille 1.
- `dino_sons.py` coupe les trois sons ; ils sont ensuite codés en AAC par ffmpeg.
- `dino_verif.py` refait en Python les calculs de l'app (lecture, poses, numéro) : c'est de là que viennent les
  positions de référence des tests.

Aucun logiciel de modélisation n'a servi : la conversion est faite par ces seuls outils.

Le format « .dino » (petit-boutiste) :

```
"DINO", version (1)
nombre de sommets, de triangles, d'os, de matières, d'animations
images par seconde (24), hauteur au repos, point le plus bas et le plus haut atteints
par matière : couleur (4 octets), premier triangle, nombre de triangles
positions, normales (3 réels par sommet), os (4 entiers de 16 bits), poids (4 réels)
triangles (3 entiers de 16 bits)
par os : l'inverse de sa matrice de repos (16 réels, colonne par colonne)
par animation : nom, nombre d'images, repères sonores (instant, nature),
                puis par image et par os : place (3), orientation (4), échelle (3)
```

| | Sommets | Triangles | Os | Matières | Repos | Attaque | Saut | Taille du fichier |
|---|---|---|---|---|---|---|---|---|
| T-Rex | 3 432 | 1 820 | 29 | 5 | 2,5 s | 1,17 s | 1,46 s | 324 ko |
| Diplodocus | 2 870 | 1 442 | 29 | 2 | 4,25 s | 1,88 s | 1,83 s | 373 ko |

### Dans l'app

- `Dinosaurs.swift`. `DinoModel` lit le fichier en vérifiant chaque longueur (un fichier coupé ou incohérent est
  refusé en entier). `DinoBody` construit le maillage et un nœud par os ; `SCNSkinner` déforme le maillage quand
  les os bougent. `DinoScript` est le numéro, en boucle : repos, attaque, repos, saut, avec un fondu (0,18 s pour
  le T-Rex, 0,35 s pour le Diplodocus) entre deux gestes. Tout se déduit du temps écoulé depuis que l'animal est
  exposé : le vrai et son reflet font les mêmes gestes au même instant.
- `SoundBoard.swift`. Chaque animation porte ses repères sonores : la voix au début de l'attaque, un choc quand
  l'animal retombe. `CueTracker` ne laisse partir un son que si le temps avance d'une image à l'autre : après une
  pause ou un retour au premier plan, rien n'est rattrapé. Seul le vrai animal se fait entendre, jamais son
  reflet. Les sons ne réagissent pas au micro : ils suivent l'animation.
- La session audio est de catégorie « ambiance » : les sons se mêlent à la musique en cours et **le bouton
  silencieux de l'appareil les coupe**. Le réglage « Sons » (activé par défaut, dans les réglages et dans le
  panneau du studio) les coupe aussi ; changer d'objet arrête le son en cours.
- Le mouvement de chaque objet part maintenant de l'instant où il est exposé (avant, de l'instant où l'app avait
  démarré). Les objets existants bougent comme avant ; ils commencent simplement leur mouvement au début.
- L'animal occupe un rayon de 0,58 hauteur d'objet sur le plateau, plus que les autres objets (0,42) : de
  face, sa tête sort d'environ un tiers de hauteur d'objet en avant de l'écran. Le socle s'élargit pour lui
  (`Exhibit.spread`, 0,62 au lieu de 0,52), sans toucher les murs : sinon le reflet de la tête et de la queue,
  qui vit sous le dessus du socle, dépassait sur les côtés. Le socle des autres objets ne change pas.
- Deux lampes douces l'accompagnent, haut placées, loin devant et loin derrière lui, et sa matière garde un peu
  de sa couleur dans l'ombre. Elles n'éclairent que lui (catégorie d'éclairage à part) : en tournant avec le
  plateau, elles passeraient sinon tout près des murs. Leur force dépend de la robe de l'animal, plus faible pour
  le Diplodocus, qui est clair. Les deux premières versions ont été écartées au vu des captures : une lampe forte
  au-dessus brûlait les faces du dessus et blanchissait le sol de l'écran plié ; deux lampes ordinaires
  laissaient une tache blanche sur les murs.
- Argument de mise au point : `-clock <secondes>` fige l'objet exposé tel qu'il est tant de secondes après son
  arrivée (les captures montrent ainsi un geste précis).

### Ce qui n'a pas pu être vérifié d'ici

1. **Les sons eux-mêmes.** Les fichiers se lisent et ont la bonne durée (test), mais personne ne les a écoutés :
   leur timbre, leur volume sur le haut-parleur d'un téléphone et leur accord avec le geste sont à juger à
   l'oreille, sur l'appareil.
2. Le bouton silencieux et le mélange avec une musique en cours : ils découlent de la catégorie « ambiance » du
   système, et n'ont pas été essayés sur un appareil.
3. La fluidité de l'animation sur l'appareil (les captures sont des images fixes).

## 17. Le coin à points

Ce que montre l'iPhone Duo plié en équerre, une moitié à plat sur la table, quand le panneau du studio est
caché. C'est le décor par défaut de l'écran plié depuis cette version ; la pièce en retrait des versions
précédentes reste proposée (Réglages, « Décor de l'écran plié » : « Points » ou « Pièce »).

> **Ce qui a changé depuis.** Le demi-cercle gradué, le curseur vertical, le cartouche de l'angle et les
> commandes sur la moitié relevée décrits ci-dessous ont été remplacés le 9 décembre 2026 par l'anneau lumineux,
> la barre flottante et le guide de position du § 18. La taille de l'objet, le semis de points dans le plan des
> écrans et les vérifications de géométrie de cette section restent valables. Le code du demi-cercle
> (`CornerDial.turn`, `Tex.dial`) est gardé, dormant.

### Ce que l'on voit

- **Un semis de points sur les deux moitiés.** Les points sont dessinés dans le plan même de chaque moitié
  d'écran : leur parallaxe est nulle, ils ne bougent pas quand la tête bouge. Ils donnent à l'œil la surface
  réelle de l'appareil, et tout ce qui s'en détache est lu comme étant devant elle. Quinze colonnes sur la
  largeur du Duo (un point tous les 7,4 mm), les rangées comptées depuis la charnière des deux côtés : le semis
  est le même au-dessus et au-dessous du pli, et aucune rangée ne tombe dessus.
- **Un grand objet, debout sur la moitié à plat.** Sa taille n'est plus celle, commune à tous les écrans, des
  autres configurations (51,3 mm sur le Duo) : il remplit le coin. `Layout.cornerShow` prend la plus grande
  taille qui le laisse tourner sans sortir de l'écran par les côtés, sans dépasser la hauteur de la moitié
  relevée : 78,8 mm sur le Duo. Il est posé au milieu de la moitié à plat ; un objet plus large que cette moitié
  (un dinosaure) s'avance de la moitié de ce qui dépasse, ses pieds restent sur l'écran.
- **Pas de pièce, pas de reflet, pas de brume.** La moitié relevée est noire, dessinée en premier et sans
  profondeur : ce qui passerait derrière elle (le bout d'une queue) reste visible au lieu d'être coupé. La
  moitié à plat est une surface mate et sombre, à demi transparente sur le fond noir : elle reçoit l'ombre de
  l'objet, qui est ce qui le pose sur l'écran, et un peu de sa lumière. Ses points sont ajoutés par-dessus :
  ils ont le même éclat que ceux de la moitié relevée, dans l'ombre comme dans la lumière.
- **Un demi-cercle gradué** sur la moitié à plat, ouvert vers la charnière, aux bouts arrondis : une bande
  large comme un doigt (11 mm), qui tient entre les deux bords de l'écran (3 mm de marge) et s'arrête à 6 mm du
  bord avant, où le système réserve ses propres gestes. Il fait partie de la scène (l'objet le cache là où il
  passe devant), et ses graduations tournent avec l'objet : un grand trait tous les 30°, un moyen tous les 10°,
  un fin tous les 5°.

Ce que cela ne fait pas : la moitié relevée n'est pas un écran en relief. Chaque moitié montre une seule image,
calculée pour le point de vue suivi (ou pour le point de vue par défaut sans suivi). L'objet paraît debout et
d'un seul tenant d'une moitié à l'autre **depuis ce point de vue** ; vu d'ailleurs, il se déforme. Que son image
passe ou non le pli dépend de la hauteur de l'œil : vu de haut, l'objet se dessine presque entièrement sur la
moitié à plat ; plus l'œil descend, plus sa tête monte sur la moitié relevée.

### Les commandes

| Geste ou commande | Effet |
|---|---|
| Glisser un doigt le long du demi-cercle | L'objet tourne de l'angle que le doigt parcourt le long du demi-cercle (`CornerDial.turn`) : un demi-tour d'un bout à l'autre, sans élan. La rotation automatique s'arrête : l'objet reste comme on l'a mis |
| Écarter deux doigts, ou le curseur vertical à droite de la moitié relevée | La taille de l'objet, de 0,5 à 1,8 fois celle qui remplit le coin (course logarithmique). Enregistrée (`Tuning.cornerZoom`) |
| Bouton rond lecture / pause | La rotation automatique (`Tuning.autoSpin`, aussi dans les réglages et dans le panneau du studio) |
| Glisser ailleurs, toucher | Comme avant : glisser fait tourner l'objet d'un élan, toucher montre ou cache les commandes |

Le cartouche à gauche de la moitié relevée affiche **l'angle lu sur la charnière** (celui qui sert au dessin,
correction du spectateur comprise, borné entre 50° et 150° comme la projection), précédé d'un point : vert quand
le regard est suivi, orange quand la caméra cherche un visage, gris quand le suivi ne passe pas par la caméra.
Sans angle lu, le cartouche n'affiche pas de nombre : aucune valeur n'est supposée.

Dans le coin à points, les commandes habituelles (objets, actions) passent sur la moitié relevée : la moitié à
plat est laissée au doigt qui tourne l'objet (`SpatialLayoutEngine.plan(…, dial:)`). Rien n'est posé sur la
bande du pli.

Devant un objet qui ne tourne pas (la mire de réglage, la scène d'essai), le demi-cercle n'est ni montré ni
pris par le doigt : il ne servirait à rien.

### Dans le code

| Fichier | Rôle |
|---|---|
| `SpatialDepth/ScreenGeometry.swift` | `CornerShow` et `Layout.cornerShow` : taille de l'objet, place, demi-cercle, pas du semis. Fonctions pures |
| `Stage.swift` | `Room.buildDotted` : les deux moitiés, l'objet, le demi-cercle, le projecteur. `Room.turnDial` fait glisser les graduations |
| `Exhibits.swift` | `Tex.dot`, `Tex.dial`, `Shape.arc` |
| `SpatialDepth/SceneManager.swift`, `SpatialDepthEngine.swift` | `StageLook` (décor, taille, rotation automatique), `rotate(by:)` pour le doigt, `set(heading:)` pour les captures |
| `Showcase.swift` | `CornerDial` (du point touché à l'angle), `CornerReadout` (l'angle affiché) |
| `ContentView.swift` | `ControlsView`, `SummonHint`, `PoseLine`, `SizeSlider`, les gestes |

Arguments de mise au point : `-spin <degrés>` tourne l'objet de cet angle et l'y laisse, `-zoom <facteur>` fixe
sa taille dans le coin, `-decor 1` remet la pièce en retrait, `-controls 1` laisse les commandes affichées.

### Ce qui a été vérifié

- Neuf tests (§ 10) : la taille et la place de l'objet, le demi-cercle et ses marges, l'angle tourné par le
  doigt, le décor construit, les réglages, la mise en page.
- Des captures sur le simulateur iPhone Duo, charnière déplacée de l'extérieur (87° lus pour 90° demandés, 118°
  pour 115°) : le semis sur les deux moitiés, le T-Rex et le Diplodocus debout sur la moitié à plat avec leur
  ombre, le demi-cercle et ses graduations, le cartouche de l'angle (« 87° », « 118° »), le bouton de
  rotation, le curseur, les commandes sur la moitié relevée, la pièce en retrait avec `-decor 1`. Les mêmes
  écrans sur l'iPhone 17 Pro Max, où le pli est imposé à l'app (`-fold`).
- Le sens des graduations, relevé sur les images : entre deux captures où l'objet est tourné de 95° puis de
  107°, les grands traits, espacés de 30°, se déplacent de 12° dans le sens de la rotation.
- La géométrie de l'effet. Une capture d'écran du coin est une image déformée exprès : elle n'est juste que vue
  de l'œil. Un outil d'essai (hors de l'app) replace l'image de chaque moitié sur un écran plié à l'angle lu et
  le regarde depuis le point de vue pour lequel l'app a dessiné : le T-Rex y est debout, d'un seul tenant d'une
  moitié à l'autre, avec ses proportions ; regardé d'ailleurs, il se déforme, comme attendu sans suivi. C'est
  une vérification du calcul, pas une photo d'appareil.

Deux défauts ont été vus sur les captures et corrigés : la lampe que portent la planète et l'astrolabe teintait
toute la moitié à plat de sa couleur (ces lampes n'éclairent plus cette surface : catégorie d'éclairage
`Room.groundCategory`) ; devant l'écran ouvert, le reflet de la tête du T-Rex dépassait sous le socle (le socle
descend maintenant sous le sol d'une hauteur d'objet).

### Ce qui n'a pas pu être vérifié d'ici

1. **Le toucher.** La prise du demi-cercle sous le doigt, le pincement, le curseur, et leur voisinage avec les
   gestes du système près du bord avant : les captures sont des images fixes, aucun geste n'a été joué.
2. L'angle affiché sur un vrai Duo. Le relevé du 8 décembre donnait 114° pour un pli décrit comme « à 90
   degrés » (§ 15) : le cartouche affichera ce que la charnière dit, correction du spectateur comprise.
3. Le suivi du visage dans cette posture, dont l'effet dépend : sans lui, l'image est calculée pour le point de
   vue par défaut et n'est juste que de là.
4. L'éclat des points et la teinte de la moitié à plat sur la vraie dalle, regardée de biais.
5. La fluidité, en particulier pendant que le curseur de taille refait le décor.

## 18. Fold Holo

Le 9 décembre 2026 l'app a été resserrée autour de ce qui marche le mieux : l'objet debout dans le coin de
l'iPhone Duo plié en équerre (§ 17). Tout le reste a quitté l'interface.

### Une seule posture

`SpatialLayoutEngine.gate(state:size:)` dit ce qui empêche de montrer la scène (`FoldGate`) :

| Situation | Ce que l'app montre |
|---|---|
| l'appareil n'a pas de charnière | « Fold Holo fonctionne sur iPhone Duo », et rien d'autre |
| l'appareil est fermé (écran extérieur) | « Ouvrez le téléphone pour utiliser l'application » |
| écran intérieur ouvert à plat, ou plié hors de 40°–150° | « Pliez le téléphone à angle droit » |
| à moitié plié mais tenu comme un livre | « Tournez le téléphone » |
| plié en équerre, le pli à l'horizontale | la scène |

La scène n'est dessinée, et la caméra allumée, que dans le dernier cas, accueil passé et app au premier plan
(`RootView.run()`) ; partout ailleurs le rendu est en pause et la caméra éteinte. La vue 3D garde sa place dans
la hiérarchie : plier ou déplier la cache ou la montre sans la recréer. Au lancement, l'app attend la première
lecture de la charnière (ou une demi-seconde) avant de conclure qu'il n'y en a pas.

**L'App Store ne sait pas réserver une app à l'iPhone Duo.** Il n'existe pas de clé `UIRequiredDeviceCapabilities`
pour une charnière : l'app s'installe sur tout iPhone (`TARGETED_DEVICE_FAMILY` 1, plus d'iPad), et c'est l'écran
« Fold Holo fonctionne sur iPhone Duo » qui fait la réserve, avec la fiche qui le dit dès ses premières lignes.

### L'objet au milieu, la même couleur des deux côtés

- **Au milieu.** L'objet était posé au milieu de la moitié à plat : vu d'en haut, il paraissait bas. Il est
  maintenant placé pour que, du point de vue par défaut, son milieu tombe sur le pli :
  `standDepth = taille × milieu / tan(cornerRise)`, borné pour que ses appuis restent sur la moitié à plat
  (`Layout.cornerShow`). Ce qui passe derrière le plan de la moitié relevée s'y dessine, comme derrière une vitre.
  Les astres flottent à `Gallery.afloat` (0,5 hauteur d'objet), à peu près à la hauteur du pli.
  Chaque objet dit où est son milieu et quel est le rayon de ses appuis (`Exhibit.middle`, `Exhibit.stance`,
  0,45 et 0,3 hauteur d'objet par défaut). Un dinosaure est plus long que haut : son milieu est à la moitié de
  sa vraie hauteur (0,245 pour le T-Rex, 0,128 pour le Diplodocus) et ses pattes sont près de son axe (0,12).
  Il est donc posé plus près de la charnière ; avec la règle des astres il tenait tout entier sur la moitié à plat.
- **La même couleur sur la pliure.** Le mur est noir à points blancs. Le sol porte le même semis sur un gris qui
  sort du noir (voir « Le décor, l'anneau et l'apparition ») : au pied du mur il est noir comme lui. L'ombre de
  l'objet tombe sur un plan qui ne reçoit que l'ombre (`.shadowOnly`).

### L'objet fixé sur le pli (9 décembre 2026)

Sur l'appareil, l'objet « partait dans tous les sens » dès que la tête bougeait. La cause est géométrique : l'objet
se dressait devant les deux moitiés de l'écran, donc loin de leur plan, et tout ce qui est loin du plan d'un
écran glisse à l'image quand l'œil se déplace, d'autant plus que la mesure de l'œil tremble (15 mesures par
seconde avec Vision, voir le relevé du § 14).

- **Le décor recule, l'objet ne bouge plus.** `CornerShow.anchor` = (0, hauteur du milieu de l'objet, distance de
  l'objet au mur). `Room.buildDotted` recule toute la pièce de `anchor` : le milieu de l'objet tombe au milieu de
  la charnière, l'origine du monde. C'est le seul endroit qui appartient aux deux écrans à la fois : ce qui s'y
  trouve se dessine au même endroit quel que soit l'œil (`testTheObjectStaysPinnedOnTheFold` le vérifie par la
  projection). Le sol à points est maintenant sous la moitié à plat, le mur à points derrière la moitié
  relevée ; ils débordent largement de l'écran (`Room.overflow`), et ce sont eux qui défilent quand le spectateur
  bouge. Vue du point de vue par défaut, l'arête sol-mur du décor se dessine sur le pli : au repos l'image est
  celle d'avant, à la taille près (l'objet est 4 à 5 cm plus loin de l'œil, donc un dixième plus petit).
- **L'anneau reste sous l'objet.** Il fait partie du décor et recule avec lui ; ce que le doigt touche sur la
  vitre est sa projection depuis l'œil (`CornerShow.haloSeen`, voir plus bas).
- **Le suivi est adouci dans le coin.** La vue rejoint la tête avec une constante de temps d'un douzième de
  seconde (`DynamicPerspectiveEngine.cornerPace`), sans anticipation (elle amplifiait le tremblement), et le
  tour autour de l'objet est borné à 0,9 rad de chaque côté (`cornerTurn`).
- **Pas vérifié sur l'appareil.** Compilé, testé et capturé sur le simulateur ; le ressenti sur un iPhone Duo réel
  (stabilité, retard perçu) reste à constater.

### Le décor, l'anneau et l'apparition (9 décembre 2026)

La scène a pris l'allure d'un présentoir : rien que l'objet, un anneau de lumière sous lui, et le semis.

- **Le décor.** `Room.buildDotted` pose cinq pièces dans `shell`, dessinées dans cet ordre : le mur noir à points
  blancs (`dotSkin`), le sol à points (`floorDotSkin`), le plan qui ne reçoit que l'ombre,
  l'anneau (`haloSkin`, texture `Tex.halo`, ajouté à l'image et teinté `Room.haloTint`), et les faisceaux
  (`beamSkin`, texture `Tex.beams` sur un entonnoir `Shape.funnel`, cachés au repos). Le semis est plus serré
  qu'avant : un point tous les 5 mm, 22 colonnes sur le Duo. Le rayon de l'anneau est `CornerShow.haloRadius`.
- **Le sol sort du noir.** Le premier build de cette interface avait un sol gris uni : sur l'appareil, un trait
  sombre très fin se voyait sur la pliure. Rien n'est tracé là par l'app (aucune vue, aucune bordure, et les deux
  moitiés sont dessinées bord à bord) ; ce qui s'y trouvait, c'était l'arête entre le sol gris et le mur noir, qui
  se dessine sur le pli ou tout près selon la hauteur de l'œil, et un aplat clair de part et d'autre du pli de la
  dalle, là où le moindre défaut se découpe. Le fond du sol est donc une texture (`Tex.floorFade`, tramée pour
  ne pas faire de paliers) : noir au pied du mur, il prend son gris (`Tex.floorGrey`) entre 0,3 et 1,5 fois la
  distance de l'objet au mur (`Room.floorFade`). La pliure montre le sol à moins d'une fois cette distance du mur,
  et à moins de la moitié pour un œil à moins de 65° au-dessus de la table : il y est noir, ou presque. Le semis,
  lui, garde tout son éclat, du mur au bord avant. **La cause n'a pas pu être constatée d'ici** (pas d'appareil,
  et le simulateur n'a pas de pli) : le correctif enlève tout ce qui était clair à cet endroit.
- **Au repos, l'anneau attend.** `Showcase.summoned` est faux au lancement : l'objet est rangé, l'anneau respire, et
  une ligne sur la moitié à plat dit « Touchez pour faire apparaître : la Terre » (`SummonHint`).
- **Un toucher l'appelle.** `Showcase.summon(true)` → `SpatialDepthEngine.summon` → `SceneManager.summoned`. La
  montée dure 1,25 s (`SceneManager.riseTime`), le renvoi 0,6 s (`fallTime`) ; `SceneManager.rise(from:since:up:)`
  donne l'avancement, `beams(rise:)` l'éclat des faisceaux (ils montent sur le premier cinquième), `reveal(rise:)`
  la part de l'objet révélée (de 0,16 à 1). Le premier dessin se fait sans transition ; un nouvel objet choisi
  pendant que la scène est appelée repart de zéro.
- **L'objet se dessine de bas en haut.** `Reveal` (Exhibits.swift) pose sur chaque matière de l'objet un
  modificateur de shader SceneKit, point d'entrée `.surface` : au-dessus d'une hauteur du monde (`holoCut`) le
  fragment est écarté, et une tranche sous la coupe (`holoBand`) s'allume en bleu clair. C'est l'API publique
  `SCNShadable.shaderModifiers` ; les deux valeurs passent par `setValue(_:forKey:)`. Une fois l'objet entier, la
  coupe est renvoyée très haut (`Reveal.whole`). La matérialisation d'avant (`SceneManager.presence`) est gardée
  pour les changements d'objet.
- **Un toucher sur l'anneau le renvoie.** `Showcase.haloGrabs` compare le point touché à l'anneau tel que l'œil le
  voit à travers la moitié à plat (`CornerShow.haloSeen(from:)`, marge de 16 points). Le menu « ··· » propose
  aussi « Ranger l'objet ». Renvoyer l'objet coupe son son.
- **Deux sons.** L'objet qui apparaît (`holo-rise`, 1,75 s : une mise sous tension, un souffle qui monte pendant
  que l'objet se dessine, une note claire quand il est entier) et l'objet qui repart (`holo-fall`, 0,7 s).
  `tools/holo_sons.py` les calcule entièrement (aucun enregistrement, donc aucun droit à demander) ; l'app
  embarque leur version AAC (`Holofold/Sons/`). `SoundBoard` les ouvre à l'avance et les joue dans
  `Showcase.summon` ; un objet choisi pendant que la scène est appelée rejoue le premier, plus bas. Le réglage
  « Sons » et le bouton silencieux de l'appareil les coupent, comme les autres.
- **Glisser tourne l'objet.** Un glissement parti de la moitié à plat tourne l'objet de l'angle balayé autour de
  l'anneau (`CornerDial.sweep`) et arrête la rotation automatique ; ailleurs, l'élan d'avant. Pincer règle la
  taille.

Les vidéos qui ont servi de modèle montraient un personnage et des chansons sous droits : rien n'en a été repris,
seulement la disposition (anneau, faisceaux, légende, barre).

### La barre de commandes

*(Remplacée le 25 décembre par la pastille et la galerie à onglets de la section 25.)*

Les commandes sont revenues sur la moitié à plat, sous l'objet (`SpatialPlan.deck` : la moitié à plat moins les
marges et la bande du pli). `ControlsView` : une légende (le nom de l'objet et la ligne de position), puis une barre
flottante en trois morceaux : à gauche lecture/pause de la rotation, son, recentrer ; au milieu une pastille ronde
à l'image de l'objet, qui déplie le tiroir des objets (cadenas sans Fold Holo Pro) ; à droite la taille (curseur
horizontal logarithmique, 0,5 à 1,8), les réglages, et « ··· » (ranger l'objet, importer un modèle, Fold Holo Pro,
guide d'installation). Elle se cache seule après quelques secondes ; un toucher hors de l'anneau la ramène.

### Le guide de position

L'effet n'est juste que pour un écran plié à angle droit et un visage à la bonne place. `PoseCoach.advice` dit,
dans cet ordre, ce qui manque : ouvrir ou refermer l'écran (charnière hors de 82°–100°), s'approcher ou reculer
(œil hors de 27–62 cm du milieu de l'objet), regarder de plus haut ou de plus bas (élévation du regard hors de
0,5–1,25 rad), sinon « Position idéale ». Une fois l'idéal atteint, il faut en sortir de 3°, 4 cm ou 0,07 rad pour
le perdre (pas de clignotement au bord). `Showcase` l'évalue toutes les 0,4 s à partir de l'angle lu sur la
charnière et du milieu des yeux que le suivi a mesuré ; sans visage vu, aucun conseil de distance ni de hauteur
n'est inventé : la ligne dit que le visage est cherché. `PoseLine` l'affiche sous la légende et sous la ligne
« Touchez pour faire apparaître », avec une petite jauge de charnière (`HingeGauge`) verte, orange ou grise. Le
guide d'installation a deux étapes de plus : « La bonne position » et « Faites apparaître l'objet ».

**Ces plages sont celles de la mise en scène, pas une mesure.** Elles entourent le point de vue pour lequel le coin
est réglé (`cornerRise` 0,87 rad, `cornerDistance` 0,42 m) ; elles n'ont pas été ajustées sur un iPhone Duo réel,
et la distance dépend de la place de l'objectif que l'app retient (§ 15).

### La surprise des fêtes (9 décembre 2026)

- **Le sapin.** `Gallery.festiveTree` : quatre étages de branches (des cônes), une guirlande de 44 lampes en
  spirale dont les cinq couleurs s'allument à tour de rôle, des boules, une étoile à cinq branches (`SCNShape`) qui
  tourne et palpite au sommet, trois cadeaux qui sautillent chacun leur tour, et 46 flocons qui tombent en se
  balançant. Tout est construit sur place et ne dépend que du temps, comme les autres objets. Il est dans la liste
  (« Sapin de Noël ») et il est offert, comme la Terre (`Gallery.free`).
- **La surprise.** Du 1er décembre au 6 janvier (`Festive.inSeason`), le premier toucher après chaque ouverture de
  l'app ne fait pas apparaître l'objet qui attendait mais le sapin (`RootView.summon`), avec le son d'apparition et
  un carillon (`holo-fete` : des grelots, puis un arpège de clochettes écrit ici, aucun air connu). La ligne
  d'invitation dit « Touchez pour ouvrir votre surprise » sans dire ce que c'est. Les vœux (`FestiveGreeting` :
  « Joyeuses fêtes de fin d'année ! ») s'affichent sur la moitié relevée, au-dessus du sapin, pendant neuf
  secondes ; les commandes reviennent ensuite. Le sapin devient l'objet choisi ; on en change par la pastille de
  la barre.
- **Vu sur les captures du build envoyé (build 26).** `coin-sapin-attente` : l'anneau seul et « Touchez pour
  ouvrir votre surprise » ; `coin-sapin` : le sapin, ses lampes, l'étoile, les cadeaux, les flocons et les vœux en
  haut de la zone du mur. Le tapis de neige sort très blanc. Le carillon, l'enchaînement au toucher et le retrait
  des vœux au bout de neuf secondes n'ont été vus sur aucun appareil. Arguments de mise au point : `-festive 1`
  rejoue la surprise hors saison, `-shot festive -festive 1` montre le sapin et ses vœux.

### Ce qui a été vérifié de cette interface, et ce qui ne l'a pas été

Vérifié sur la CI (simulateur iPhone Duo, charnière à 87°), sur le build 23 (première version de cette interface)
puis sur le build 26 (celui envoyé à Apple) :

- **Les tests.** Les 131 tests passent sur le build 26, dont ceux du sol qui sort du noir, des sons et de la
  saison des fêtes. Sur le build 23, un test se trompait lui-même (il lisait la boîte englobante d'un nœud caché,
  qui est vide) ; il a été corrigé.
- **Les captures.** `coin-attente` : l'anneau seul et la ligne « Touchez pour faire apparaître : Terre » avec la
  jauge (« 87° ») ; `coin-apparition` (`-summon 0.55`) : les faisceaux debout sur l'anneau, la Terre coupée à
  mi-hauteur avec sa tranche lumineuse, donc le modificateur de shader s'exécute et la texture des faisceaux est
  dans le bon sens ; `coin-terre`, `coin-terre-commandes`, `coin-objets`, `coin-taille` : l'objet entier, la
  légende, la barre en trois morceaux, les tiroirs.
- **Le pli.** Sur ces captures, relevées rangée par rangée autour du pli : l'objet passe d'une moitié à l'autre sans
  rangée sombre, et rien d'autre que le décor n'y est dessiné. Le trait signalé sur l'appareil ne vient donc pas
  d'une jointure entre les deux vues. Sur les captures du build 26, le sol est noir au pied du mur et prend son
  gris plus bas : il n'y a plus d'arête claire sur le pli.

Pas vérifié : tout ce qui demande l'appareil. Le toucher (appeler, renvoyer, glisser, pincer), les sons (écoutés
par personne d'ici ; leur durée, leur niveau et leur spectre ont été mesurés), la justesse des plages du guide de
position, la disparition du trait sur la pliure avec le sol qui sort du noir, la lisibilité de la barre posée à
plat sur la table.

### Les objets

`Gallery.all` : la Terre (avec la Lune), le sapin des fêtes, l'hologramme, la Lune, Saturne, Jupiter (quatre lunes), Mars (deux),
le T-Rex, le Diplodocus, la fusée, le phare, l'astrolabe, les cristaux, le bonsaï, et le modèle importé.

- **Les astres.** Une sphère habillée d'une carte du domaine public, embarquée dans l'app (`Holofold/Astres/`) :
  la Terre (NASA, Blue Marble), la Lune (NASA, LRO), Mars (USGS, Viking MDIM 2.1), Jupiter (NASA/JPL/SSI,
  PIA07782). Saturne garde sa carte dessinée sur place. La Lune est à sa vraie taille par rapport à la Terre,
  pas à sa vraie distance.
- **L'hologramme.** Un petit robot, personnage maison (aucune licence), projeté par un socle. Pas de shader
  écrit à la main : une matière additive (`Mat.hologram`) dont l'émission est une texture de lignes qui défile
  (`contentsTransform`), un liseré par `fresnelExponent`, pas d'écriture dans le tampon de profondeur, pas
  d'ombre. Il salue, cligne des yeux et grésille de temps en temps.
- **La matérialisation.** Tout objet exposé apparaît en 0,7 s avec un grésillement (`SceneManager.presence`).

### L'accueil

Quatre écrans (`OnboardingView`), chacun avec une image projetée par `HoloStage` : un anneau s'allume, un
faisceau monte, l'image se dessine de bas en haut sous une barre de lumière, striée de lignes, puis flotte.
Tout est fonction du temps (`TimelineView`), sans état animé. La caméra n'est demandée qu'après, une fois dit
à quoi elle sert. Le logo (`Logo.imageset`, `tools/icon.py`) : le téléphone plié et un globe en fil de lumière.

### Gratuit, avec Fold Holo Pro

L'app est gratuite parce qu'elle ne marche que sur un iPhone Duo et que l'App Store ne peut pas la lui
réserver : personne ne paie avant d'avoir vu l'effet sur son appareil. `Shop.swift` (StoreKit 2) vend un seul
achat non consommable, `com.padelup.holofold.pro`, à 4,99 $ (prix de base États-Unis). Offerts : l'accueil,
la Terre et le sapin des fêtes (`Gallery.free`). Fold Holo Pro ouvre les autres objets et l'importation de modèles USDZ ; un objet
verrouillé porte un cadenas et ouvre la carte d'achat (`ProView`), qui restaure aussi les achats.

### Confidentialité et vérification d'Apple

Ce que l'app lit du visage (`SpatialDepth/FaceTrackingProvider.swift`) : la transformation de l'ancre du visage
et de ses deux yeux, et l'estimation de lumière ambiante. Ni expressions, ni géométrie, ni image ; rien n'est
écrit ni envoyé ; l'app n'a aucun appel réseau hors StoreKit. `tools/listing.py` écrit les notes pour Apple
(réponse à la règle 2.1 sur l'API TrueDepth, comment vérifier sur un Duo, l'achat) et cite mot pour mot la
première rubrique de la politique de confidentialité, publiée sur https://fold-holo.netlify.app
(`tools/site.py`).

### Outils

| Outil | Rôle |
|---|---|
| `tools/icon.py` | l'icône et le logo |
| `tools/holo_sons.py` | les deux sons de l'anneau |
| `tools/listing.py`, `listing-langues.json` | la fiche App Store (15 langues) et les notes pour Apple |
| `tools/site.py` | les pages d'assistance et de confidentialité (`holofold/site/`) |
| `tools/listing-duo.json` | « conçue spécialement pour l'iPhone Duo » dans les autres langues (sous-titre, première phrase) |
| `tools/fiche3d/rendu.js`, `fiche.html`, `plan.json` | les images de la fiche (huit par langue et par format) : chaque capture de l'app posée sur le modèle 3D articulé de l'iPhone Duo (`models/duo.glb`, hors dépôt : branche `ci-foldboard-video-src`), photographié depuis l'œil pour lequel l'app a dessiné l'image. Usage : `node rendu.js <captures> all [dossier de sortie]` ; une capture dont le nom finit par « -en » sert à la série anglaise |
| `tools/fiche3d/film.js`, `film.json`, `entete.py` | les vidéos d'en-tête de la fiche (3840 × 1646 et 2400 × 1600, boucle de 12 s) : le même modèle 3D, vu par un spectateur qui passe de droite à gauche ; à chaque instant l'écran montre la capture que l'app a dessinée pour cet endroit (captures « film », lancées à la main sur le workflow de captures avec `film=1`) |
| `tools/compose.py` | ancien outil des images de la fiche (écran plié tracé à la main), gardé en secours |
| `tools/iap.py`, `iap-texts.json` | l'achat Fold Holo Pro sur App Store Connect (workflow « Holofold - achat ») |
| `.github/workflows/holofold-release.yml` | la mise en production (lancée par `tools/release-run.txt`) |

**L'envoi à Apple (9 décembre).** La version 1.0, build 26, est partie en vérification (état
`WAITING_FOR_REVIEW`) avec sept images par langue, pour l'iPhone 6,7 pouces et pour l'iPhone Duo. Deux choses à
savoir sur l'achat :

- **La capture de vérification de l'achat a une taille imposée.** Apple refusait celle de 1426 × 2007
  (`IMAGE_INCORRECT_DIMENSIONS`), sans autre message que l'état « métadonnées manquantes » de l'achat.
  `store/iap-review.png` fait maintenant 1320 × 2868 ; l'achat est passé à `READY_TO_SUBMIT`. `tools/iap.py` affiche
  l'état de livraison de la capture, l'état des textes et celui de l'achat.
- **Depuis le 31 décembre, `asc_release.py` joint l'achat lui-même**, comme élément de la demande
  (`inAppPurchaseVersion`, API 4.6), relit la demande et n'envoie rien si l'achat n'y est pas. Ce qui suit date
  d'avant.
- **Le premier achat ne se joint pas par l'API** (vrai le 9 décembre). Apple exige que le premier achat non consommable parte avec une
  version (`FIRST_NON_CONSUMABLE_MUST_BE_SUBMITTED_ON_VERSION`), et l'API ne propose pas cette relation sur une
  demande de vérification (réponse d'Apple : `'inAppPurchaseV2' is not a relationship on the resource
  'reviewSubmissionItems'`). Il se joint donc à la main dans App Store Connect : page de la version 1.0, rubrique
  « Achats intégrés et abonnements », choisir Fold Holo Pro, puis renvoyer la version **depuis App Store Connect**
  (bouton d'envoi de la page) : un renvoi par l'API ne l'emporte pas, l'achat reste `READY_TO_SUBMIT` (constaté le
  9 décembre). Tant que ce n'est pas fait, la version est en vérification **sans** son achat.
  Ce qui a marché le 9 décembre : la version retirée, Fold Holo Pro sélectionné dans App Store Connect, ce qui crée
  un brouillon de demande (`READY_FOR_REVIEW`) contenant la version et l'achat ; puis ce brouillon envoyé par l'API
  (`release-run.txt` avec `submit=1`, sans `draft`). L'achat est alors passé à `WAITING_FOR_REVIEW` avec la version.
  `draft=1` lit un brouillon (ou en prépare un) sans jamais l'envoyer.

**Les vidéos d'en-tête (9 décembre).** `store/creative/<langue>/header.mp4` (3840 × 1646) et `search.mp4`
(2400 × 1600), 12 s en boucle, sans son : la Terre puis le T-Rex, vus par un spectateur qui passe d'un côté à
l'autre du téléphone ; à chaque instant, l'écran du modèle 3D montre la capture que l'app a dessinée pour cet
endroit (62 captures « film » du simulateur). La vidéo commence une seconde après le fondu entre les deux objets,
pour que l'image d'affiche montre la Terre seule. Les six langues de la fiche (fr-FR, fr-CA, en-US, en-GB, en-AU,
en-CA) sont dans la bibliothèque d'App Store Connect (état `PREPARE_FOR_SUBMISSION`). Elles ne sont pas encore
placées sur la version : Apple ne l'accepte que sur une version modifiable, et la 1.0 était déjà en vérification.
La mise en production les place et les joint à la demande d'elle-même au prochain envoi (`ASSETS_DIR`).
Elles ont été placées sur la version 1.0 pour les six langues et sont parties en vérification avec elle le 9 décembre
(état `WAITING_FOR_REVIEW`).

Arguments de mise au point ajoutés : `-fold <degrés>` donne une charnière à l'app sur un simulateur qui n'en a
pas, `-page <n>` ouvre l'accueil à cet écran, `-unlock 1` ouvre les objets de Fold Holo Pro sans achat, et
`-shot pro` montre la carte d'achat. Avec `-shot`, la boutique ne parle jamais à l'App Store.


## 19. La main : un second détecteur à l'essai (19 décembre 2026)

Les gestes de la main (`HandGestures.swift`) lisent la main avec Vision (`VNDetectHumanHandPoseRequest`). Un second
détecteur est proposé à l'essai dans Réglages, « Détection de la main » : **MediaPipe (essai)**. Vision reste le
choix par défaut.

- **Ce qui est repris de MediaPipe : ses deux modèles, pas sa bibliothèque.** Les binaires iOS de MediaPipe
  (MediaPipeTasksVision 1.5.0) contiennent un envoi de statistiques d'usage à Google (`play.googleapis.com/log`,
  `TasksStatsProtoLogger`) et leur fiche de confidentialité déclare des données de performance collectées ; aucun
  réglage public ne le coupe. L'app promet que rien ne quitte l'appareil : la bibliothèque n'est donc pas intégrée.
  Les deux modèles du « Hand Landmarker » (Apache 2.0) sont convertis en Core ML par `tools/handmodel` et rangés
  dans `Holofold/HandModels` avec leur licence et une notice (7,7 Mo en tout). Ils tournent sur l'appareil.
- **Le suivi** (`HandLandmarks.swift`) refait les étapes de MediaPipe : recherche de la paume dans l'image entière
  (2016 ancres, fusion des doublons), carré tourné autour de la main, 21 points avec profondeur, puis carré de
  l'image suivante tiré des points. La paume n'est recherchée de nouveau que si la main est perdue, ou après une
  pause de plus d'une demi-seconde.
- **Un écart voulu avec MediaPipe Tasks 1.5** : à la première image, MediaPipe calcule le sens de la main avec un
  angle cible de « 90 » lu en radians ; ici c'est 90°, comme aux images suivantes.
- **Ce que les gestes en retiennent** : le centre (moyenne des 21 points), le bout de l'index, la prise entre le
  pouce et l'index. L'écart du pouce et de l'index est compté dans l'espace, sur les points « monde » du modèle,
  rapporté à la distance du poignet à la base du majeur. **Ces profondeurs sont des estimations du modèle à partir
  d'une seule image, pas des mesures.** Les seuils de pincement (0,3 et 0,5) sont ceux réglés pour Vision : ils
  n'ont pas été réglés de nouveau pour ce détecteur.
- **La mesure affichée** dans Réglages (`HandMeasure`) : durée moyenne d'une analyse et analyses par seconde,
  relevées sur l'appareil pendant que la main est cherchée. Si les modèles ne se chargent pas, Vision prend le
  relais et la ligne le dit.

Vérifié avant l'intégration, sous Linux : la copie PyTorch des modèles rend les mêmes sorties que le moteur TFLite
(écart relatif maximal 1,7e-6 pour la paume, 3,0e-5 pour les points) ; le suivi de référence en Python
(`refpipe.py`) retrouve les points attendus par MediaPipe sur ses deux images de test à 2,7 % et 0,7 % de la taille
de l'image au plus (0,5 % et 0,3 % en reproduisant l'angle de travers). `HandLandmarkTests.swift` compare le code
Swift et les modèles Core ML à cette référence, sur le simulateur.

**Non mesuré** : la détection sur un vrai iPhone Duo (caméra intérieure ultra grand-angle, main proche de
l'écran), sa durée par image, et si elle fait mieux que Vision pour les gestes. C'est l'objet de l'essai interne.

## 20. Ce qui vient de Ghostlight (19 décembre 2026)

Quatre ajouts reprennent des idées du projet libre Ghostlight (github.com/nyllon-software/ghostlight, copyright 2026
Nyllon LLC, licence MIT ; le texte de la licence est dans l'app, `Holofold/LICENSE-Ghostlight.txt`). Ghostlight est
écrit pour Metal ; Fold Holo est en SceneKit : rien n'a été copié tel quel, les scènes sont redessinées et le code
récrit. Deux choses de Ghostlight n'ont volontairement pas été reprises : son robot et son buste, qui imitent des
personnages de cinéma, et la lecture de vrais cours de bourse en ligne (l'app ne se connecte à aucun serveur).

- **Le miroir holographique** (`Mirror.swift`, offert). Un buste en hologramme qui reprend la tête et les
  expressions du spectateur : bouche ouverte, sourire, yeux fermés, sourcils, tête tournée, levée, penchée.
  - Avec le capteur de profondeur (ARKit), les expressions sont les coefficients qu'ARKit donne (`blendShapes`).
  - Avec la caméra ordinaire (Vision, le cas de l'écran intérieur de l'iPhone Duo), elles sont **estimées** d'après
    les contours du visage (`FaceReading`) : hauteur des yeux et de la bouche rapportée à leur largeur, coins de la
    bouche, hauteur des sourcils. Les formules et leurs seuils sont ceux de Ghostlight. **Ils n'ont pas été vérifiés
    sur un vrai visage** : ni par nous, ni sur l'iPhone Duo. Les essais automatiques ne portent que sur des contours
    dessinés à la main.
  - La pose : la caméra ne voit pas le spectateur de face (au bord de l'écran, ou d'en dessous quand l'iPhone est
    plié). Le buste reprend donc l'écart à sa tenue habituelle (`Mirror.Pose`, moyenne lente sur 8 secondes), pas
    l'angle brut. Le sens des angles de Vision (gauche et droite, haut et bas) dans cette posture **n'a pas été
    vérifié sur l'appareil** : si le buste tourne à l'envers du spectateur, c'est là qu'il faut regarder.
  - L'œil qui cligne est le bon : le suivi remet déjà les yeux dans l'ordre de l'écran, et l'expression suit le
    même échange (`AlignedFace.swapped`).
  - Rien n'est gardé : la dernière mesure vit une demi-seconde en mémoire (`FaceMirror`), puis le buste se remet au
    repos. Le texte de l'autorisation de la caméra et celui de la confidentialité disent que les expressions sont
    lues, dans les quinze langues.
- **Le robot** (`Robot.swift`, Fold Holo Pro). Un robot de bureau dessiné pour l'app. Sa tête se tourne vers l'œil
  suivi (`ViewerEye`, que le moteur écrit à chaque image) ; sans visage suivi, elle se promène.
- **Les courbes en relief** (`Chart.swift`, Fold Holo Pro). Trois courbes de cours en rideaux de lumière. **Les
  cours et les noms sont inventés** (`Chart.series`, un tirage fixé d'avance) ; l'écran l'écrit sous l'objet
  (« Données fictives »). Aucun réseau.
- **Le cube de test** (`TestCube.swift`, offert). Un cube en fil de lumière, une tige dorée qui traverse le pli et
  une règle de 5 cm. La règle ne mesure 5 cm que si la taille de l'écran connue de l'app et la correction « Taille
  réelle » sont justes : c'est justement ce qu'elle sert à vérifier, contre une vraie règle.
- **Le réglage guidé de la vue** (`ViewExam.swift`, dans Réglages). Comme chez l'opticien : deux propositions,
  « 1 » et « 2 », pour quatre réglages à la suite (sens du mouvement, angle du pli, force du relief, stabilité).
  `PairSearch` resserre la recherche à chaque réponse et s'arrête au bout de quatre questions par réglage, ou dès
  que le spectateur dit « pareil ». À la fin, on garde les nouveaux réglages ou on reprend les anciens.
  Simulé avec un spectateur qui répond sans se tromper, l'examen retrouve la valeur préférée à 6 % de la plage près
  au plus. **Avec de vraies réponses, sur l'appareil, rien n'a été mesuré** : les plages proposées (pli de −12° à
  18°, relief de 0,7 à 1,6, stabilité de 0,15 à 0,85) et la plus petite différence supposée visible sont des choix
  de départ.

Essais : `GhostlightTests.swift`. Captures de la CI : `miroir`, `miroir-repos`, `robot`, `robot-regard`, `courbes`,
`courbes-trace`, `cube`, `examen`.

## 21. La pochette surprise (19 décembre 2026)

Une pochette de cartes posée sur le pli (`CardPack.swift`, offerte), d'après une vidéo envoyée en modèle : on la
tourne du doigt, un bouton la déchire, le haut s'envole, une carte brillante en sort et la pochette tombe. La carte
a deux faces ; un bouton apporte une autre pochette. La marque, la pochette et la photo de la vidéo ne sont pas
reprises : tous les dessins sont faits par l'app (`CardArt`).

- **Les cartes** (`Cards`) : une par objet de la galerie (sauf la pochette et le cube de test), avec le symbole et
  le nom de l'objet. Trois raretés : commune (6 pochettes sur 10), rare (3 sur 10), légendaire (1 sur 10). Le tirage
  est fait sur l'appareil (`Cards.pick`) ; jamais deux fois de suite la même carte.
- **La collection** (`CardAlbum`) : les cartes trouvées sont gardées dans les réglages de l'app, sur l'appareil.
  Rien ne s'achète, rien ne se gagne, rien n'est envoyé.
- **Le mouvement** (`CardPack.pose`) : une fonction du temps écoulé depuis la déchirure (1,6 seconde en tout), que
  les essais parcourent pas à pas. L'état (`PackTable`) est partagé entre le bouton et la scène.
- **Le reflet** : des bandes de couleur ajoutées par-dessus l'impression, qui glissent selon la direction de l'œil
  suivi (`CardPack.sheen`) ; sans visage suivi, selon le tour donné à l'objet. C'est un effet d'image, pas un
  hologramme imprimé : il ne dépend pas de l'éclairage de la pièce.
- **Les formes** : deux feuilles bombées, plates aux bords soudés, coupées à la hauteur de la déchirure
  (`CardPack.sheet`) ; la carte est une tranche extrudée et deux plans aux coins ronds.
- **Un défaut des builds 53 et 54** : une fois la pochette ouverte, la carte ne se voyait pas. Relevé sur les
  captures de la CI, valeurs affichées à l'écran : la pochette à -0,44 dans la scène et à 0,50 à l'image, la carte
  montrée dans la scène et cachée à l'image. Les deux valeurs restées à l'image étaient celles posées à la
  construction (la place de la pochette, « cachée » pour la carte) ; celles que seule l'animation règle suivaient.
  Le jeu de tir avait eu le même défaut (`SpaceRun.park`). Depuis, les pièces qui bougent (`pack`, `strip`, `card`,
  `spark`) ne reçoivent rien à la construction : `animate` seul les règle, et un essai le vérifie. Il en va de même
  de l'image du devant de la carte : posée à la construction (le dos, en attendant), elle revenait à l'écran à la
  place de la carte tirée. La cause exacte
  dans SceneKit n'est pas établie ; sur les captures, le défaut n'apparaissait qu'après quelques secondes
  d'affichage (correct à 179 images, faux à 472). Corrigé dans la build 59, vérifié sur les captures `carte`,
  `carte-commune` et `carte-dos`.
- **Une capture vide, non expliquée** : dans une série de vérification, la capture `casse-tete` (cube en ordre) ne
  montrait aucun cube. Sept captures répétées du même écran l'ont toutes montré ensuite ; la cause n'est pas connue.

Essais : `CardPackTests.swift`. Captures de la CI : `pochette`, `pochette-dos`, `pochette-dechiree`, `carte`,
`carte-commune`, `carte-dos`. **Non essayé sur un iPhone Duo** : la lisibilité de la carte à sa taille réelle, et
l'effet du reflet avec le vrai suivi du visage.

## 22. Le cube casse-tête (19 décembre 2026)

Un cube de 3 × 3 × 3 pièces dont chaque tranche tourne d'un quart de tour (`Twist.swift`, offert), d'après une vidéo
envoyée en modèle. Le principe est celui de tous les casse-tête de ce genre ; le dessin est celui de Fold Holo : un
corps bleu nuit, des pastilles lumineuses aux couleurs de l'app (rose, or, blanc, violet, bleu, vert), aucun nom ni
aucune couleur d'un produit du commerce.

- **L'état** (`TwistState`) : vingt-six pièces, chacune avec sa place et la direction de ses trois axes, en nombres
  entiers. Un tour est exact, mille tours aussi. Le cube est en ordre quand chaque face n'a qu'une couleur, même
  tourné tout entier.
- **Le pavé** (`TwistPad`), en bas de la moitié à plat : la face de devant en neuf cases. Glisser le long d'une
  ligne la pousse à droite ou à gauche, le long d'une colonne la fait monter ou descendre (`TwistPad.swipe`).
  Quatre flèches tournent ou basculent le cube entier, pour amener une autre face devant. Le cube ne tourne pas
  tout seul (`still`) : la « face de devant » reste devant.
- **Mélanger** : vingt-deux quarts de tour tirés au sort, jamais deux fois de suite la même face.
- **Remettre en ordre** : ce n'est pas un solveur. L'app retient les tours faits depuis que le cube était en ordre
  (`Twist.record`, qui efface un tour et son contraire) et les défait à l'envers. Le cube revient exactement à son
  état de départ.
- **Démonter** : les pièces s'écartent pour montrer l'intérieur ; le jeu continue de marcher.
- **Le compte** : les tours de tranche faits à la main depuis le dernier mélange ; « Résolu en N tours » quand le
  cube est remis en ordre à la main.
- **Le temps** (`TwistTable`) : un tour à la main dure 0,24 seconde, un tour de mélange 0,07. Trois tours au plus
  attendent leur tour. L'état est partagé entre le pavé et la scène, et n'est pas gardé d'une ouverture de l'app à
  l'autre.

Essais : `TwistTests.swift`, dont une suite connue de quatre tours qui ne remet le cube en ordre qu'à la sixième
fois. Captures de la CI : `casse-tete`, `casse-tete-melange`, `casse-tete-tour`, `casse-tete-demonte`,
`casse-tete-commandes`. **Non essayé sur un iPhone Duo** : la taille des cases du pavé sous le doigt et le confort
des glissements.

## 23. Le fond noir à points (25 décembre 2026)

Demandé d'après une vidéo d'une autre app, posée en L sur un iPhone Duo : « le même fond noir avec les points ».
Le décor du coin (§ 17 et 18) a donc changé ; les passages plus haut qui décrivent un sol gris, un semis de 15 ou
de 22 colonnes, `Tex.floorFade`, `Tex.floorGrey` et `floorDotSkin` racontent l'état d'avant.

- **Mesuré sur la vidéo** (une image de 900 × 1280, l'écran intérieur entier) : mur et sol d'un noir pur ; sur le
  bas du sol, un point tous les 32,5 points d'image, soit 27,7 points sur la largeur ; un point plus gros et plus
  clair tous les cinq, dans les deux sens, dont un sur l'axe de l'écran ; les petits points ont un diamètre de
  4,5 points d'image et un gris de 155 à 160 sur 255, les gros 6,5 et 245.
- **Dans l'app.** Une seule matière pour le mur et le sol (`dotSkin`) : noire, sans lumière reçue, son émission
  est la texture `Tex.dots`, une dalle de 5 × 5 points sur fond noir (`Tex.dotsAcross`), le point du milieu plus
  gros et plus clair (`Tex.bigDot`, `Tex.smallDot`). L'émission est à 1 : le blanc des gros points est celui de
  l'écran.
- **L'écart.** `Layout.cornerPitch` = 4,4 mm dans le décor, qui est reculé derrière la vitre : du point de vue de
  repos il se dessine à 4,0 mm environ sur la moitié à plat. Sur le Duo, dont la largeur vient du profil du
  simulateur (0,1108 m, **non vérifiée sur un appareil**), cela fait 25 colonnes. `CornerShow.pitch` reste un
  diviseur exact de la largeur.
- **Le grand point sur l'axe.** La demi-largeur du mur et du sol est un nombre entier de dalles plus une demie
  (`Room.buildDotted`) : le gros point du milieu d'une dalle tombe sur l'axe de l'écran, comme dans la vidéo.
  Les rangées sont comptées depuis la charnière des deux côtés : la première est à un demi-écart du pli, la
  première rangée de gros points à deux écarts et demi, au-dessus comme au-dessous.
- **Ce qui est gardé.** Le plan qui ne reçoit que l'ombre, l'anneau, les faisceaux, l'apparition.
- **La vague de points** que montre la vidéo quand l'objet change est venue ensuite : voir la section 25.

Vérifié sur la CI (commit `450d0a28`) : 232 tests sans échec, dont ceux du décor (`CornerTests` : une seule
matière pour le mur et le sol, les 25 points de la dalle un par un, le gros point sur l'axe, les 25 colonnes du
Duo). Sur les 59 captures, relevé sur `terre` : le fond est à 0 sur 255, les rangées sont espacées de 71 à 72
points d'image au-dessus comme au-dessous du pli, les colonnes aussi, et un point sur cinq est plus gros dans les
deux sens. Ces captures viennent d'un simulateur large comme un iPhone : on y compte 19 colonnes, pas les 25 du
Duo. L'envoi aux testeurs internes est raconté à la fin de la section 25. **Non vu sur un iPhone Duo** : la taille réelle des points, leur
éclat sur la dalle, et le trait sombre signalé sur le pli (§ 18), que le sol noir devrait faire disparaître mais
qu'aucune capture ne peut montrer.

## 24. Les objets de NVIDIA SimReady (25 décembre 2026)

Demandé : « pour les modèles 3D, utilise https://huggingface.co/datasets/nvidia/simready-assets ». Dix objets de
ce jeu de données sont dans la galerie (`SimReady.swift`), entre le sapin et l'hologramme : le ventilateur ancien
et le réveil ancien sont offerts, la lampe de table, la balance, la guitare, le casque, la théière, la grenouille
et le lion de bronze et le pixiu de jade viennent avec Fold Holo Pro.

### La licence

Le jeu de données est publié par NVIDIA sous licence CC BY 4.0 (étiquette de sa fiche, et fichier
`.metadata/LICENSE.txt` de chaque objet, comparé octet pour octet pour les dix). Elle permet l'usage commercial
et la modification, et demande de citer l'auteur, de donner la licence et de signaler les modifications :

- sous l'objet, en haut de la moitié relevée : « Modèle 3D : NVIDIA SimReady · CC BY 4.0 » (`sceneNote`) ;
- dans les réglages, une section « Crédits » : la source, la licence, les modifications, et que NVIDIA ne
  cautionne pas l'app ; les deux adresses y sont écrites, sans lien (l'app n'ouvre aucune connexion) ;
- dans l'app, `LICENSE-SimReady.txt` : ces mentions, puis le texte entier de la licence.

La fiche du jeu de données ne donne aucune mention de droit d'auteur à reproduire : l'app n'en invente pas.

### Rien n'est téléchargé

L'app promet de ne se connecter à aucun serveur. Les modèles sont donc convertis à l'avance et embarqués
(`Holofold/SimReady/*.simr`, 29 Mo pour les dix). Tels que téléchargés (fichiers USD et images), ils pèsent de
22 à 328 Mo chacun, 850 Mo en tout : jusqu'à 490 000 triangles, et des images de 4096 points de côté.

### Du fichier de NVIDIA au fichier de l'app

`tools/simready/` (Python, avec `usd-core`, `meshoptimizer`, `numpy` et `Pillow`) :

| Outil | Rôle |
|---|---|
| `lister.py`, `prendre.py` | la liste des fichiers d'un objet et leur téléchargement |
| `simready_lire.py` | lit la scène USD : maillages visibles, transformations, matières (`UsdPreviewSurface`), verre (matière MDL « Glass ») |
| `simready_export.py` | soude les sommets, allège le maillage, calcule les tangentes, réduit les images et écrit le fichier « .simr » |
| `simready_retouche.py` | efface une inscription d'une image |
| `simready_lot.py` | la table des dix objets (dossier, tour, triangles, retouches) et leur conversion |
| `simready_verif.py` | relit un fichier « .simr » comme l'app le fait, et en dessine une image de contrôle |

- **L'objet** est posé sur y = 0, centré sur son axe, tourné pour montrer sa face, et ramené à une hauteur de 1
  au plus et un rayon de 0,42 au plus (la règle des modèles importés).
- **Le maillage** est allégé à 60 000 – 90 000 triangles (`meshopt_simplifyWithAttributes`, appelée par son
  interface C : l'enveloppe Python de cette fonction ne déclare pas ses arguments). Le lion et la grenouille,
  déjà sous cette taille, ne sont pas touchés. Les fils de la grille du ventilateur deviennent anguleux.
- **Les images** : la couleur à 2048 points de côté, les normales et les réglages (occlusion dans le rouge,
  rugosité dans le vert, métal dans le bleu) à 1024, en JPEG.
- **Le format « .simr »** (version 1, petit-boutiste, blocs alignés sur quatre octets) : un en-tête, les images,
  les matières (32 octets chacune), puis les morceaux — places sur 16 bits dans leur boîte, normales et tangentes
  sur un octaèdre déplié (deux fois 16 bits), coordonnées de texture sur 16 bits, indices sur 2 ou 4 octets.
- **Le verre.** Les fichiers ne donnent la transparence que dans leur matière MDL, que l'outil ne sait pas
  évaluer : l'opacité est celle de l'aperçu quand elle y est (0,1 → 0,12 au moins), sinon 0,35. **C'est une
  valeur choisie, pas une valeur du fichier.**

### Ce qui a été écarté ou retouché

Les images de chaque objet ont été regardées avant de l'embarquer. Écartés : le poste de radio (une marque sur sa
façade), le tricycle et la trottinette (une marque, un dessin reconnaissable), une figurine qui représente une
personne réelle, un cube casse-tête de marque. Le réveil porte deux marques déposées de NVIDIA (sur le cadran, et
gravée deux fois sur une pièce) : elles sont effacées de ses images, y compris du relief (`CLOCK` dans
`simready_lot.py`). Cette modification est signalée dans les crédits.

### Dans l'app

- **`SimModel`** lit le fichier sans rien supposer : chaque longueur est vérifiée, un fichier tronqué, trop long
  ou incohérent (une matière, une image ou un sommet qui n'existe pas) est refusé en entier.
- **La géométrie** : un nœud par morceau, avec ses sources (place, normale, tangente et son signe, coordonnée de
  texture — v est retourné, SceneKit le compte vers le bas).
- **Les matières** sont physiques ; l'image de réglages est lue canal par canal
  (`SCNMaterialProperty.textureComponents`). Toutes sont visibles des deux côtés, comme le déclarent les fichiers
  d'origine.
- **Le verre.** Sa transparence est celle de son **nœud** (`SCNNode.opacity`, par `SimModel.opacity`), pas celle
  de sa matière : réglée sur la matière (`transparency`, en mode ordinaire comme en `dualLayer`), elle n'était pas
  prise en compte et le verre sortait opaque sur les captures — blanc d'abord, noir ensuite. Il est dessiné après
  le reste de l'objet et n'écrit pas dans le tampon de profondeur. Un verre clair (sans image de couleur : la
  vitre du réveil, celle de la balance, les panneaux de la lampe) ne renvoie pas de lumière diffuse — avec sa
  teinte blanche il voilait ce qui est derrière lui — et n'est jamais opaque à plus de 20 % ; une matière
  translucide qui a sa couleur (les pales du ventilateur) reste opaque à 70 % au moins. **Ces deux seuils sont
  choisis sur les captures, ce ne sont pas des valeurs du fichier.**
- **L'objet exposé** (`SimReady.exhibit`) : deux lampes à lui, qui tournent avec lui et n'éclairent ni le mur ni
  le sol. Leur puissance (`lampUnits` : 3 devant, 1,5 derrière, pour un objet d'un mètre) a été réglée sur les
  captures : à 60 et 30, la théière, le ventilateur et l'abat-jour étaient brûlés et le casque noir paraissait
  gris ; à 7 et 3,5 le flanc de la théière l'était encore ; sans lampes du tout l'objet tient déjà, éclairé par le
  projecteur de la pièce. Un objet bas (le casque, la théière, le pixiu) a son milieu plus bas : il est posé plus
  près de la charnière.
- **Pour régler sur les captures** (versions de mise au point seulement) : « -simlight 2 » multiplie la puissance
  des deux lampes ; « -simglass hide » retire le verre, « -simglass white » lui rend sa teinte.
- **Construit hors du fil de l'interface** (`Showcase.show`, à partir du build qui suit le 68). Lire un fichier de
  plusieurs mégaoctets et monter sa géométrie prend du temps (mesures plus bas) : choisi dans la galerie, un objet
  de SimReady est construit dans un atelier à part (une file d'attente, un objet à la fois), puis exposé sur le
  fil principal ; l'objet d'avant reste en place en attendant. Si un autre objet a été choisi entre-temps, celui
  qui n'est plus attendu n'est ni construit ni exposé. Ce fil n'ayant pas de boucle d'événements, ses réglages
  sont validés explicitement (`SCNTransaction`). Les autres objets, légers, restent construits sur place.
- Un seul modèle est gardé en mémoire à la fois.

### Ce qui a été vérifié, et ce qui ne l'a pas été

- Hors de l'app : les dix fichiers sont relus par `simready_verif.py` (tout le fichier est consommé, aucun
  indice hors du maillage) et dessinés ; les images de contrôle, regardées, montrent les dix objets de face,
  entiers, avec leurs images au bon endroit. Les deux inscriptions du réveil n'y sont plus.
- Sur la CI (commit `0d347129`, celui du build 68) : compilé ; 244 tests sans échec, dont `SimReadyTests` (le
  lecteur sur un fichier écrit à la main, les fichiers abîmés refusés, les directions, la géométrie, les matières,
  le verre, les dix objets embarqués un par un, leur place dans la galerie, les crédits et la licence). Sur le
  commit `6149dfab` (construction hors du fil de l'interface) : 246 tests sans échec.
- **Dessinés pour de bon dans les essais** (SceneKit et Metal, hors écran) : `testTheGlassLetsTheDialShow` dessine
  le réveil, la balance et la lampe avec leur verre, sans lui, et avec un verre rendu opaque, puis compare les
  images. Écart moyen par couleur, sur 255 : 2,35 avec le verre contre 12,23 s'il était opaque (réveil), 1,69
  contre 15,59 (balance), 0,65 contre 5,31 (lampe). `testEveryObjectIsDrawnAndTimed` dessine chacun des dix
  objets et relève le temps qu'il y faut.
- Captures regardées, sur le simulateur : les dix objets (`ventilateur`, `reveil`, `lampe`, `balance`, `guitare`,
  `casque`, `theiere`, `grenouille`, `lion`, `pixiu`), le réveil de face et de dos, le ventilateur de côté. Ils
  sont entiers, à l'endroit, avec leurs couleurs ; le crédit « Modèle 3D : NVIDIA SimReady · CC BY 4.0 » est
  affiché au-dessus de chacun. On lit le cadran du réveil et celui de la balance à travers leur vitre, et
  l'abat-jour rouge à travers ses panneaux. Les captures de réglage (lampes à 0, ×2, ×4 ; verre retiré, verre
  teinté) ont servi à choisir, puis ont été retirées de la liste.
- Ce qui reste visible : l'intérieur de la théière, que le projecteur de la pièce éclaire d'en haut, est blanc
  uni ; le bas du cadran de la balance aussi. La théière du jeu de données n'a pas de couvercle.
- **Non vérifié** : rien n'a été vu sur un iPhone Duo. Le sens du relief (les images de normales) n'a pas été
  comparé à une référence : aucun défaut visible sur les captures, sans plus. La mémoire n'a pas été mesurée, et
  aucun temps de chargement n'a été relevé sur un iPhone.

### Le temps de chargement, mesuré sur le simulateur de la CI

Ces durées sont celles d'une version de mise au point, sur le simulateur d'une machine de la CI dont la vitesse
varie du simple au triple d'une passe à l'autre (les mêmes 246 tests y prennent de 26 à 117 secondes). **Elles ne
disent pas ce que sera un iPhone** ; elles disent où va le temps.

| Passe (commit) | Construire l'objet | Sa première image | L'image suivante |
|---|---|---|---|
| `47a88ed6` | 151 à 795 ms | 34 à 510 ms | 3 à 13 ms |
| `d1a9fd33` (machine lente) | 158 à 1 842 ms | 87 à 1 291 ms | 4 à 24 ms |
| `6149dfab` | 153 à 668 ms | 77 à 551 ms | 4 à 15 ms |

La guitare est la plus longue à construire (668 à 1 842 ms), le casque et la lampe les plus rapides (151 à 267 ms).

- C'est ce qui a fait sortir la construction du fil de l'interface (plus haut) : dans le build 68, elle le figeait
  le temps de lire l'objet.
- La première image reste à la charge du fil de dessin : SceneKit ne remet les images de l'objet à la carte
  graphique qu'au moment de le dessiner. Le faire d'avance (`SCNView.prepare`) a été essayé (commit `d1a9fd33`) :
  dans les essais, la première image tombait à 11–32 ms pour sept objets sur dix, mais restait de 272 à 647 ms
  pour le ventilateur, le réveil et la balance ; et rien ici ne permet de vérifier cet appel au lancement de
  l'app (une capture de cette passe est sortie avec une scène noire, sans qu'on puisse dire si c'était lui).
  Il a été retiré.

### Les captures prises trop tôt

Chaque capture est prise neuf secondes après le lancement de l'app. Le 25 décembre, sur plusieurs passes, quelques
captures montrent la scène juste avant ou juste pendant l'arrivée de l'objet — l'anneau, les faisceaux, la vague
à mi-course, pas encore d'objet : `ventilateur-cote` (passe de `0d347129`), `reveil` et `hologramme` (passe
complète de `4b1a229d` ; l'hologramme n'est pas un objet de SimReady), `lampe` et `balance` (passe de `6149dfab`).
Les mêmes captures, reprises, sont bonnes. Depuis `6149dfab`, une passe réduite regarde deux fois : la seconde
capture (`…-apres.png`), huit secondes plus tard, montre les dix-neuf scènes complètes, objet compris. C'est donc
la machine qui lance l'app lentement, pas l'app qui s'arrête. Les deux moitiés de l'écran étant dessinées par deux
vues, il arrive qu'à cet instant la vague soit visible sur le mur et pas encore sur le sol.

## 25. La pastille, la galerie à onglets et la vague de points (25 décembre 2026)

La vidéo du 25 décembre montre, sous l'objet, une seule pastille (la vignette et le nom de l'objet, puis deux
touches) et, quand on la touche, une galerie rangée par onglets, faite de vignettes rondes. Fold Holo reprend cette
disposition avec ses propres noms, ses propres textes et ses propres images ; aucune fonction n'est retirée.

### La pastille

`ControlsView`, toujours dans `SpatialPlan.deck` (la moitié à plat), de bas en haut :

- **la pastille** : la vignette ronde de l'objet, son nom, un chevron — les toucher déplie ou replie la galerie ;
  puis la touche de taille (le même curseur qu'avant) et « ··· ». Ce menu porte tout le reste : rotation
  automatique et sons (deux coches), recentrer, réglages, ranger l'objet, importer un modèle, Fold Holo Pro,
  tutoriel des gestes, guide d'installation. Rien n'a disparu ; la rotation, les sons et le recentrage, qui
  avaient chacun leur touche, sont maintenant à deux touchers ;
- **au-dessus**, la ligne de position (`PoseLine`), et pour les objets qui en ont une, leur commande (le curseur
  des monuments, la barre de la pochette, les flèches du cube).

### La galerie

- **Quatre rayons** (`Shelf`) : « À la une », « Objets », « Espace », « Expériences ». `Gallery.shelf(of:)` range
  chaque objet dans un seul des trois derniers ; « À la une » n'est pas un rangement mais un choix : les dix
  objets offerts (deux rangées de cinq), sans le cube de test, qui est un instrument. Le modèle importé et la
  touche « Importer » sont rangés avec les objets.
- **Une grille** de cinq vignettes par rangée, deux rangées visibles, le reste en faisant défiler.
- **La vignette** (`Thumb`) : pour les dix objets de SimReady, une petite photo (176 × 176, 2 à 5 Ko) dessinée
  hors de l'app, à partir du fichier même que l'app embarque, par `tools/simready/simready_vignette.py`
  (`simready_lot.py` la refait avec le modèle). Pour les autres, leur signe sur un disque de la couleur de leur
  carte (`Cards.tint(of:)`). L'objet exposé est cerclé de blanc ; ce qui vient avec Fold Holo Pro est estompé et
  porte un cadenas, et ouvre la carte d'achat.
- Les noms des rayons sont traduits dans les treize langues de `Strings.json`.

### Le fond à points derrière les consignes

L'accueil et les consignes (« pliez l'iPhone », « ouvrez-le »…) n'ont pas de scène 3D derrière eux. `DotField`
y dessine le même semis à plat (un point plus gros tous les cinq), estompé de moitié pour laisser lire le texte.
Ce n'est pas la scène : il ne bouge pas avec la tête.

### La vague de points

Quand un objet arrive (appelé du doigt, ou changé dans la galerie), un anneau de points grossis part du milieu
du pli et s'éloigne, sur le mur comme sur le sol, puis s'éteint.

- `SceneManager.ripple(age:)` : le rayon (18 cm par seconde) et la force (0,8 au départ, nulle au bout de
  1,2 seconde) ; `Room.ripple` les donne à la matière du semis.
- La matière du semis porte un programme de surface (`Room.wave`) : dans l'anneau — une distance à l'origine du
  monde, le milieu du pli —, chaque point est redessiné à sa place dans le carreau (`_surface.emissionTexcoord`),
  jusqu'à 2,2 fois plus large et plus clair. Il n'est jamais plus sombre que le point d'origine, et quand la force
  est nulle le programme ne touche à rien : le fond de la section 23 reste tel qu'il a été vérifié.
- Les valeurs (vitesse, durée, largeur de l'anneau, grossissement) sont choisies à l'œil sur la vidéo ; elles ne
  sont pas mesurées sur elle.

### Ce qui a été vérifié, et ce qui ne l'a pas été

- Sur la CI (commit `0d347129`, celui du build 68) : compilé ; 244 tests sans échec, dont `ShelfTests` (chaque
  objet dans un seul rayon, les dix objets à la une, les vignettes, les couleurs) et
  `testTheDotsRippleWhenAnObjectArrives` (la vague part de zéro, s'éloigne, s'éteint, et la matière du semis la
  porte).
- Captures regardées, sur le simulateur : `terre-commandes` (la pastille), `galerie`, `galerie-objets`,
  `galerie-objets-pro`, `galerie-espace`, `galerie-experiences` (les quatre rayons, les cadenas, l'objet exposé
  cerclé), `taille` (le curseur au-dessus de la pastille), `accueil` et les consignes (le semis à plat derrière le
  texte), `vague` (à 0,35 s : un anneau de points grossis, restés sur le semis) et `vague-fin` (à 0,8 s : plus
  rien à l'écran), `terre` (au repos : le fond de la section 23, inchangé).
- Deux défauts vus sur ces captures et corrigés : l'expression des onglets, que le compilateur renonçait à typer
  (découpée en petites fonctions) ; la deuxième rangée de la grille, qui coupait ses noms sur deux lignes
  (hauteur passée de 176 à 192 points, revue sur `galerie`).
- **Non vérifié** : rien n'a été vu sur un iPhone Duo. Le menu « ··· » n'a pas été vu ouvert (aucune capture ne
  l'ouvre) ; ses neuf entrées appellent les mêmes fonctions que les anciennes touches. Aucun test ne touche
  l'écran : le passage d'un onglet à l'autre est vu par captures, pas joué. Les noms des rayons dans les douze
  autres langues n'ont pas été vus à l'écran (ils rétrécissent s'ils sont trop longs). La vague n'a été vue que
  figée, à deux instants.

### Les envois

- **Build 61** (commit `0d2d0650`, le fond noir à points seul) : envoyé aux testeurs internes le 25 décembre à
  04 h 43 UTC, au troisième essai — aux deux premiers, GitHub n'a fourni aucune machine Mac en quinze minutes.
- **Build 68** (commit `11621024` ; le code est celui de `0d347129`) : les objets de SimReady, la pastille, la
  galerie et la vague, envoyés aux testeurs internes le 25 décembre à 07 h 38 UTC (« Upload succeeded »).
- **Build 71** (le code est celui de `6149dfab`) : le même, les objets de SimReady étant construits hors du fil
  de l'interface (section 24), envoyé aux testeurs internes le 25 décembre à 11 h 03 UTC, au troisième essai
  (deux fois, aucune machine Mac en quinze minutes).
- **Build 71 aux testeurs externes**, le même jour à 11 h 23 UTC, à la demande : notes « À tester » réécrites
  (`beta_externe.py`), build placé dans le groupe « Fold Holo bêta publique », état final `IN_BETA_TESTING`.
- **Build 71 soumis à l'App Store**, le même jour à 11 h 27 UTC, à la demande : la demande de vérification du
  build 59 (`WAITING_FOR_REVIEW`) a d'abord été retirée (version 1.0 `DEVELOPER_REJECTED`), puis la version 1.0 est
  repartie avec le build 71 (`WAITING_FOR_REVIEW`). Le journal porte les mêmes lignes que le 20 décembre pour
  l'achat intégré (un appel refusé, « no pending version for submission », puis « déjà joint à la version »).
  **Ces lignes étaient mal lues : l'achat n'était pas dans la demande** (voir le 31 décembre, plus bas).
  **Les images de la fiche n'ont pas été refaites** : elles montrent l'interface et le décor d'avant le
  25 décembre. Et aucun des builds 61, 68 et 71 n'avait été essayé sur un iPhone Duo au moment de l'envoi.

### Le Duo simulé et les images de la prochaine fiche (28 décembre)

- **L'app de build 71 regardée sur le simulateur de l'iPhone Duo** (passes 52377534011 et 52394496491, 246 tests
  réussis à chaque fois) : décor à points, pastille, galerie à onglets, réglages et sept des dix objets de SimReady
  s'affichent sur l'écran plié. C'est un simulateur : aucun essai sur un vrai iPhone Duo.
- Une capture sur vingt-deux était restée sur « Tournez le téléphone » : la rotation demandée par « -orient »
  (débogage seulement) partait avant que le pli soit connu. Elle est maintenant refaite chaque seconde, six fois au
  plus ; les sept captures de la seconde passe sont dans le bon sens. Ce code n'existe pas dans l'app publiée.
- **Seize images par langue** (huit pour l'iPhone 6,7 pouces, huit pour l'iPhone Duo) au nouveau look, dans `store/`.
  Prêtes le 28 décembre, elles sont parties le 31 à la demande : la demande de vérification du build 71
  (`WAITING_FOR_REVIEW` depuis le 25) a été retirée (version 1.0 `DEVELOPER_REJECTED`), puis la version 1.0 est
  repartie avec le même build et ces images.
- **L'achat Fold Holo Pro manquait dans les demandes du 20, du 25 et du 31 décembre à 11 h 46 UTC.** Retirer la
  demande du 15 (le 20) avait aussi retiré l'achat (sa version 1 est passée à `DEVELOPER_REJECTED`), et l'outil
  d'envoi prenait l'erreur « no pending version for submission » pour « déjà joint ». Constaté en lisant la demande :
  un seul élément. Outil corrigé, demande incomplète retirée, version 1.0 renvoyée à 11 h 56 UTC avec le build 71,
  les nouvelles images **et** l'achat : les deux sont `WAITING_FOR_REVIEW`. `fin_beta.py` en mode `probe` montre
  maintenant l'état de l'achat et le contenu de la demande.
