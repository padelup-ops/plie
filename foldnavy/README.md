# FoldNavy: 3D Battleship

Une bataille navale en hologramme pour l'iPhone Duo posé à demi plié. Le plateau rouge de l'ennemi occupe la moitié
relevée, le plateau bleu du joueur la moitié à plat. Chaque moitié de l'écran est une fenêtre sur son plateau, dessinée
pour l'endroit où sont les yeux du joueur : ce qui s'élève au-dessus des plateaux (navires en hologramme, missiles,
fumée, explosions) semble flotter au-dessus de la pliure.

## Le jeu

- On pose ses cinq navires un par un : le navire quitte son casier, flotte au-dessus de la pliure, et on le dessine du
  doigt sur la grille bleue (le sens du glissement donne le sens du navire). Le dé pose le reste de la flotte au hasard.
- On tire en touchant une case de la grille rouge : le tir part, au relâchement, sur la case jaune. Un coup au but
  donne le droit de rejouer, pour l'ennemi aussi.
- Un navire ennemi coulé se montre, s'élève, rougit, se cabre et explose ; sa silhouette s'éteint dans la jauge de droite.
  Son épave reste ensuite à plat sur la mer rouge, dans ses cases, sous ses pions : ce plateau se dresse face au
  joueur, un navire laissé debout y pointerait vers ses yeux et déborderait de la grille.
- La flèche ronde recommence une partie (deux touches de suite). La partie en cours est enregistrée.
- Les navires sont des hologrammes : du verre lumineux aux arêtes claires, qui flotte au-dessus de son ombre et de sa
  flaque de lumière. Une escadrille tourne autour du porte-avions. Quatre projecteurs, aux quatre coins de la mer
  bleue, s'allument tant qu'un hologramme flotte : chacun jette vers la coque un éventail de rayons en pointillés,
  qui suit le navire sans clignoter, et l'ombre du navire sur la mer est tramée comme une image projetée.
- Les bacs de côté sont creusés plus bas que la mer, leurs parois s'assombrissent vers le fond. Chaque flotte y garde
  ses missiles en tas (corps blanc, ogive à sa couleur, bague, ailerons, tuyère) : ce sont eux qui partent au tir.
  Les navires qui attendent y sont posés à la main, jamais tout à fait droits, chacun sur son ombre ; ce sont des
  maquettes larges, coque à la couleur de la flotte et superstructures blanches.
- La mer est une houle : plusieurs trains de vagues de longueurs différentes, les longues plus rapides que les
  courtes, éclairés par la lampe. L'écume naît sur les crêtes, reste où elle est et se défait en dentelle.
- « Règles du jeu », dans l'écran des modes, rappelle tout en cinq lignes : placer, tirer, rejouer quand on touche,
  couler, gagner ; la flotte (5, 4, 3, 3, 2 cases, les navires peuvent se toucher) ; les délais du jeu en ligne.

## L'allure

Le plateau est l'interface. L'écran des modes est fait des deux bacs du jeu : le rouge, debout, porte le nom ; le bleu,
à plat sous les doigts, porte les touches (sur l'iPhone Duo plié, chacun sa moitié d'écran). Les cartes sont des
plaques du même plastique, les touches des pièces jaunes qui s'enfoncent, les réglages et la progression de l'accueil
des pions dans leurs trous. Le lettrage est en Barlow Condensed (`Web/fonts/`, licence SIL OFL 1.1, voir `OFL.txt`),
en capitales, comme imprimé sur le plateau. Pas de verre dépoli, pas de halo.

## Le son

La musique (`Web/audio/theme.mp3`, 84 à la noire, ré mineur) tourne en boucle sans couture : deux mesures d'ouverture
puis seize mesures reprises (`TURN` dans la page donne les deux instants, 5,7543 s et 51,4686 s ; le fichier porte un
fondu de raccord et une demi-seconde de marge). Son volume suit le moment (`LEVEL` : accueil, modes, placement,
bataille, fin) et s'efface sous les explosions. Les bruitages enregistrés (`boom-a`, `boom-b`, `boom-c`, `sunk`,
`splash`, `launch`) remplacent les sons de synthèse dès qu'ils sont chargés ; sans eux, le jeu garde ses anciens sons.
« Sons » et « Musique » se coupent séparément en bas de l'écran des modes (choix gardés). L'app prévient la page
quand une autre app joue déjà de la musique (`FoldNavy.quiet`) : celle du jeu se tait, les bruitages restent.
La musique et les bruitages ont été générés avec ElevenLabs (compte de l'éditeur, forfait Starter), sans crédit à
afficher. Ce que disent ses conditions, lues le 2 janvier 2027 : la musique est utilisable dans un jeu tant qu'il reste
un « Indie Game » (moins de 500 000 $ de recettes pour le jeu, moins de 1 000 000 $ par an pour l'éditeur, tous jeux
confondus) ; au-delà, il faut un forfait qui couvre les « Studio Games » dans les 60 jours. Le forfait Starter est
réservé à un usage individuel : si l'éditeur est une société, il faut le forfait Scale (moins de 10 salariés) ou plus.
Les bruitages peuvent être intégrés à un jeu, pas distribués seuls.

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

## Jouer à deux : en ligne, classé, entre amis

Au lancement (et au second toucher du bouton rond), l'écran des modes propose : **Solo** contre l'ordinateur,
**Face à face** (deux joueurs, un seul iPhone), **En ligne** (partie amicale contre un autre joueur), **Classé** (des
points et des grades), puis « Inviter un ami », « Ajouter un ami », « Classement » et « Règles du jeu ».

**Face à face** se joue sans réseau. Chacun place sa flotte en secret, puis on tire à tour de rôle ; entre deux tours,
un rideau de la couleur du joueur appelé (bleu pour le joueur 1, rouge pour le joueur 2) cache les deux mers. Sur
l'iPhone Duo, on referme le téléphone pour le passer : l'écran extérieur dit à qui c'est le tour, et le rouvrir lance
ce tour. Le joueur qui reprend voit d'abord les tirs de l'autre tomber sur sa mer. Une partie face à face n'est pas
enregistrée ; elle compte dans les trois batailles offertes une fois les deux flottes posées.

Il n'y a pas de serveur à nous : Game Center met les deux joueurs en relation, transporte leurs messages, tient la
liste d'amis et le classement (`Online.swift`). Les règles sont dans la page :

- chacun place sa flotte (90 s, sinon elle est placée au hasard) puis tire à son tour (30 s, sinon le tir part au hasard) ;
  un tir qui touche donne droit à un autre ;
- personne n'envoie sa flotte : chaque mer répond elle-même aux tirs, après avoir promis sa flotte par une empreinte
  (SHA-256 des positions et d'un sel) que la fin de partie vérifie. Une flotte qui a bougé ou menti annule la défaite ;
- quitter la partie, abandonner, ne plus répondre (45 s de patience) ou laisser l'app à l'arrière-plan plus de 20 s
  donne la victoire à l'autre ; avant le premier tir, la partie ne compte pas ;
- le classement est un Elo : 1 000 points au départ, 40 points d'enjeu pendant les dix premières parties puis 24,
  six grades (Mousse, Matelot, Enseigne, Lieutenant, Capitaine, Amiral). Il est calculé par l'app de chaque joueur et
  envoyé au classement Game Center `foldnavy.rating` (dernier score envoyé) : un joueur qui modifierait son app
  pourrait donc le fausser.

Les batailles en ligne comptent comme les autres dans les trois batailles offertes.

Côté Apple : la capacité Game Center sur l'identifiant (`tools/setup.py`), Game Center activé pour l'app et le
classement créé avec ses textes (`tools/gamecenter.py`, lancé par le workflow TestFlight ; `VERSION=1.0` le lie à la
version avant la soumission).

## Comment c'est fait

| Dossier | Contenu |
|---|---|
| `Web/` | Le jeu : une page WebGL autonome (`index.html`, three.js r128 sous licence MIT). S'ouvre aussi dans un navigateur. |
| `Web/` (suite) | `GLTFLoader.js` (three.js, licence MIT) lit le modèle 3D ; `models/duo.glb` est préparé au moment du build ; `audio/` porte la musique et les bruitages, `fonts/` la police. |
| `FoldNavy/` | L'app : une vue web plein écran, la lecture de la charnière (`onHingeChange`, derrière `DUO_SDK`), le suivi de la tête (`HeadTracker.swift`, repris de Peekaclaw), les vibrations, la boutique (`Shop.swift`), le jeu à deux par Game Center (`Online.swift`). |
| `tools/model.py` | Va chercher le modèle 3D de l'iPhone Duo dans sa branche et l'allège. |
| `tools/setup.py` | Prépare App Store Connect (identifiant, capacité Game Center, groupe de testeurs). La fiche se crée à la main. |
| `tools/gamecenter.py` | Active Game Center pour l'app et crée le classement des parties classées. |
| `film/` | Le film de présentation (Cinetic Studio) : la page du film rejoue une vraie partie sur le modèle 3D de l'iPhone Duo. |

L'app sert le dossier `Web` à la page sous `foldnavy://app/` (une page ouverte comme un simple fichier ne pourrait pas
lire le modèle 3D, ni la musique). Elle lui parle avec `FoldNavy.setPose(état, angle)`, `FoldNavy.setEye(x, y, z)`,
`FoldNavy.setPass(…)` et `FoldNavy.quiet(…)` ; la page répond par les messages `ready`, `stage` (ce qu'elle montre : accueil, vérification
de la pliure ou jeu), `haptic` et `pass`.

L'identifiant de l'app est `com.padelup.duonavy` : la fiche App Store Connect « FoldNavy : 3D battleship » a été créée
avant que le jeu ne prenne son nom. Sur un écran qui ne se plie pas (autres iPhone, iPad, écran extérieur, navigateur), la page montre un
téléphone plié posé sur une table, que l'on fait tourner du doigt : le jeu est le même.

La caméra avant ne s'allume que sur l'écran intérieur de l'iPhone Duo, ouvert. Aucune image n'est enregistrée ni envoyée.

## Essayer sans l'appareil

Servir le dossier `Web` (`python3 -m http.server` dedans) et ouvrir la page. Paramètres utiles :

- `?fold=105` : l'écran à demi plié (fenêtre en 669 × 951), avec un angle de charnière de 105° ;
- `?shot=pose`, `?shot=combat`, `?shot=fin`, `?shot=pass`, `?shot=menu`, `?shot=duel` : une position fixe, pour les captures ;
- `?menu=0` : directement une partie solo, sans l'écran des modes ;
- `?net=loop` : le jeu à deux sans Game Center, entre deux onglets du même navigateur (`&name=Alice` donne un pseudo) ;
- `?intro=0` à `?intro=4` : l'accueil de l'écran extérieur, à cette page (fenêtre en 466 × 678) ;
- `?check=150` : la vérification de la pliure, comme si la charnière était à cet angle (fenêtre en 669 × 951) ;
- `?pass=0` : sans le Pass, pour voir la carte d'achat après trois batailles ;
- `?speed=3` : le temps du jeu trois fois plus vite.

Les mêmes existent en arguments de lancement de l'app : `-fold 105`, `-shot combat`, `-intro 2`, `-check 150`, `-orient tourne`.
Pour les captures sur un Mac sans carte graphique, `?still=7` (`-still 7`) : après sept secondes la page garde son image et ne
dessine plus ; l'app pose alors un fichier témoin dans ses caches, que `tools/shots.sh` attend avant de capturer.

## Compiler et envoyer

- `.github/workflows/foldnavy-shots.yml` : compile pour le simulateur et pour un vrai appareil, capture les écrans sur
  iPhone Duo (ouvert, à demi plié, fermé), iPhone et iPad (branche `ci-foldnavy-shots`). Se lance à chaque envoi sur
  une branche `claude/**`. Les captures sont faites par `tools/shots.sh`, une phase par étape : chaque commande du
  simulateur a un délai, chaque capture est notée avec son heure (`simulateur.txt`), et l'état est publié pendant le
  travail, si bien qu'une série interrompue laisse ce qu'elle a déjà pris. Au-delà de 35 minutes, plus de nouvelle
  capture : pour les appareils qui manquent, relancer à la main avec `devices: "iphone ipad"`, ils s'ajoutent.
- `.github/workflows/foldnavy-testflight.yml` : signe et envoie sur TestFlight, sur `main` ou lancé à la main. Il
  prépare aussi Game Center sur App Store Connect et vérifie que l'app signée en porte l'autorisation.

## Mettre en vente

La fiche App Store se complète et s'envoie par `.github/workflows/foldnavy-fiche.yml` : voir `store/fiche.md`.
`site/` porte les pages d'assistance et de confidentialité (Netlify, projet `foldnavy`), `store/` les affiches et le
plan de sortie (`release.json`), `tools/listing.py` les textes. La bêta externe (25 testeurs choisis, lien public
TestFlight limité) s'ouvre par le même workflow, `beta` à 1 (`tools/beta.py`) ; `store/reddit-beta.md` porte le
message pour recruter les testeurs.

## Le film

`film/build.sh` rend le film de 27,5 secondes (1080 × 1350, 60 images par seconde, en anglais) avec Cinetic Studio :
`CINETIC=<dossier scripts de Cinetic Studio> PY=<python> film/build.sh`. La page du film (`film/index.html`,
`film/film.js`) fait tourner le jeu en « mode film » (`?film`) : une vraie partie, toujours la même, dessinée sur le
modèle 3D de l'iPhone Duo et filmée par une caméra qui tourne autour. `film/cues.py` relève ce qui sonne dans la
partie, `film/sound.py` compose la bande-son. Le résultat est `film/out/foldnavy-en-x-reddit.mp4`.
