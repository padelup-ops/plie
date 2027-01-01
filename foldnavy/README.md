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

## Comment c'est fait

| Dossier | Contenu |
|---|---|
| `Web/` | Le jeu : une page WebGL autonome (`index.html`, three.js r128 sous licence MIT). S'ouvre aussi dans un navigateur. |
| `FoldNavy/` | L'app : une vue web plein écran, la lecture de la charnière (`onHingeChange`, derrière `DUO_SDK`), le suivi de la tête (`HeadTracker.swift`, repris de Peekaclaw), les vibrations. |
| `tools/setup.py` | Prépare App Store Connect (identifiant, groupe de testeurs). La fiche se crée à la main. |

L'app parle à la page avec `FoldNavy.setPose(état, angle)` et `FoldNavy.setEye(x, y, z)` ; la page répond par les messages
`ready` et `haptic`. Sur un écran qui ne se plie pas (autres iPhone, iPad, écran extérieur, navigateur), la page montre un
téléphone plié posé sur une table, que l'on fait tourner du doigt : le jeu est le même.

La caméra avant ne s'allume que sur l'écran intérieur de l'iPhone Duo, ouvert. Aucune image n'est enregistrée ni envoyée.

## Essayer sans l'appareil

Ouvrir `Web/index.html` dans un navigateur. Paramètres utiles :

- `?fold=105` : l'écran à demi plié (fenêtre en 669 × 951), avec un angle de charnière de 105° ;
- `?shot=pose`, `?shot=combat`, `?shot=fin` : une position fixe, pour les captures ;
- `?speed=3` : le temps du jeu trois fois plus vite.

Les mêmes existent en arguments de lancement de l'app : `-fold 105`, `-shot combat`, `-orient tourne`.

## Compiler et envoyer

- `.github/workflows/foldnavy-shots.yml` : compile pour le simulateur et pour un vrai appareil, capture les écrans sur
  iPhone Duo, iPhone et iPad (branche `ci-foldnavy-shots`). Se lance à chaque envoi sur une branche `claude/**`.
- `.github/workflows/foldnavy-testflight.yml` : signe et envoie sur TestFlight, sur `main` ou lancé à la main.
