# FoldNavy: 3D Battleship

Une bataille navale en hologramme pour l'iPhone Duo posé à demi plié. Le plateau rouge de l'ennemi occupe la moitié
relevée, le plateau bleu du joueur la moitié à plat. Chaque moitié de l'écran est une fenêtre sur son plateau, dessinée
pour l'endroit où sont les yeux du joueur : ce qui s'élève au-dessus des plateaux (navires en hologramme, missiles,
fumée, explosions) semble flotter au-dessus de la pliure.

## Le jeu

- On pose ses cinq navires un par un : le navire quitte son casier, flotte au-dessus de la pliure, et on le dessine du
  doigt sur la grille bleue (le sens du glissement donne le sens du navire). Le dé pose le reste de la flotte au hasard.
- On tire en touchant une case de la grille rouge. Un coup au but donne le droit de rejouer, pour l'ennemi aussi.
- Un navire ennemi coulé se montre, s'élève, rougit, se cabre et explose ; sa silhouette s'éteint dans la jauge de droite.
- La flèche ronde recommence une partie (deux touches de suite). La partie en cours est enregistrée.

## L'accueil, sur l'écran extérieur

Téléphone fermé, le jeu ne peut pas se jouer comme il est pensé : le petit écran extérieur (466 × 678 pt) sert donc à
l'apprendre. Cinq pages, sur le modèle 3D de l'iPhone Duo lui-même : la couverture, « Ouvrez-le à moitié » (le
téléphone se pose et s'ouvre à 105°), « Posez-le devant vous » (la mer ennemie en haut, la vôtre en bas), « Regardez,
ça flotte » (le navire en hologramme, un missile, la caméra qui suit le regard) et « Ouvrez pour jouer ». On avance au
bouton, au doigt ou aux flèches. Dès que le téléphone s'ouvre, le jeu prend la place. Une fois l'accueil vu, l'écran
extérieur montre directement la dernière page, ou « Partie en pause » si une bataille est en cours ; « Jouer sur cet
écran » ouvre le jeu sur le petit écran.

## La vérification de la pliure

Dès que le téléphone s'ouvre, l'app lit la charnière et vérifie qu'il est bien plié à moitié avant de montrer la
bataille. Sur la moitié relevée, le modèle 3D suit l'angle réel, un contour en pointillés montre où amener la moitié
du haut ; sur la moitié à plat, l'angle en grand, une jauge et sa zone verte (85° à 125°), et la consigne : « Ouvrez
un peu plus », « Relevez la moitié du haut », « Tournez votre iPhone » (pliure verticale), puis « Ne bougez plus » et
« C'est parfait » quand l'angle a tenu 0,9 s. En cours de partie, l'angle peut bouger un peu (68° à 142°) ; au-delà
pendant 1,6 s, la bataille se met en pause et la vérification revient. Après 8 s sans y arriver, « Jouer sans plier »
apparaît : le jeu s'ouvre tel quel jusqu'à la prochaine fermeture. Les réglages sont dans `CHECK`, dans la page.
La caméra (suivi du regard) ne s'allume qu'une fois la pliure vérifiée et la bataille à l'écran.

Le modèle 3D (`duo.glb`, articulé) n'est pas dans `main` : il vit dans la branche `ci-foldboard-video-src`.
`python3 tools/model.py` va l'y chercher, ne garde que ce qui sert (3,7 Mo au lieu de 12) et l'écrit dans
`Web/models/duo.glb`, que git ne suit pas. Les deux workflows le font avant de compiler. Sans ce fichier, l'accueil
montre un téléphone fait de deux plaques blanches.

## Le Pass

Le jeu est gratuit : trois batailles sont offertes (`FREE_BATTLES` dans la page). Ensuite, un achat unique, le Pass
FoldNavy (`com.padelup.duonavy.pass`), débloque les batailles sans limite. La carte d'achat est dans la page ;
`Shop.swift` parle à l'App Store (achat, restauration, achats faits ailleurs).

## Comment c'est fait

| Dossier | Contenu |
|---|---|
| `Web/` | Le jeu : une page WebGL autonome (`index.html`, three.js r128 sous licence MIT). S'ouvre aussi dans un navigateur. |
| `Web/` (suite) | `GLTFLoader.js` (three.js, licence MIT) lit le modèle 3D ; `models/duo.glb` est préparé au moment du build. |
| `FoldNavy/` | L'app : une vue web plein écran, la lecture de la charnière (`onHingeChange`, derrière `DUO_SDK`), le suivi de la tête (`HeadTracker.swift`, repris de Peekaclaw), les vibrations, la boutique (`Shop.swift`). |
| `tools/model.py` | Va chercher le modèle 3D de l'iPhone Duo dans sa branche et l'allège. |
| `tools/setup.py` | Prépare App Store Connect (identifiant, groupe de testeurs). La fiche se crée à la main. |

L'app sert le dossier `Web` à la page sous `foldnavy://app/` (une page ouverte comme un simple fichier ne pourrait pas
lire le modèle 3D). Elle lui parle avec `FoldNavy.setPose(état, angle)`, `FoldNavy.setEye(x, y, z)` et
`FoldNavy.setPass(…)` ; la page répond par les messages `ready`, `stage` (ce qu'elle montre : accueil, vérification
de la pliure ou jeu), `haptic` et `pass`.

L'identifiant de l'app est `com.padelup.duonavy` : la fiche App Store Connect « FoldNavy : 3D battleship » a été créée
avant que le jeu ne prenne son nom. Sur un écran qui ne se plie pas (autres iPhone, iPad, écran extérieur, navigateur), la page montre un
téléphone plié posé sur une table, que l'on fait tourner du doigt : le jeu est le même.

La caméra avant ne s'allume que sur l'écran intérieur de l'iPhone Duo, ouvert. Aucune image n'est enregistrée ni envoyée.

## Essayer sans l'appareil

Servir le dossier `Web` (`python3 -m http.server` dedans) et ouvrir la page. Paramètres utiles :

- `?fold=105` : l'écran à demi plié (fenêtre en 669 × 951), avec un angle de charnière de 105° ;
- `?shot=pose`, `?shot=combat`, `?shot=fin`, `?shot=pass` : une position fixe, pour les captures ;
- `?intro=0` à `?intro=4` : l'accueil de l'écran extérieur, à cette page (fenêtre en 466 × 678) ;
- `?check=150` : la vérification de la pliure, comme si la charnière était à cet angle (fenêtre en 669 × 951) ;
- `?pass=0` : sans le Pass, pour voir la carte d'achat après trois batailles ;
- `?speed=3` : le temps du jeu trois fois plus vite.

Les mêmes existent en arguments de lancement de l'app : `-fold 105`, `-shot combat`, `-intro 2`, `-check 150`, `-orient tourne`.

## Compiler et envoyer

- `.github/workflows/foldnavy-shots.yml` : compile pour le simulateur et pour un vrai appareil, capture les écrans sur
  iPhone Duo (ouvert, à demi plié, fermé), iPhone et iPad (branche `ci-foldnavy-shots`). Se lance à chaque envoi sur
  une branche `claude/**`.
- `.github/workflows/foldnavy-testflight.yml` : signe et envoie sur TestFlight, sur `main` ou lancé à la main.
