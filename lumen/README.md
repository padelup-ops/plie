# Lumen Clash

Laser game en réalité augmentée qui se joue dans le navigateur : le téléphone est le blaster.
Jeu original (nom, règles, graphismes, sons et code), dans le genre « AR laser tag ».

- **Aucune installation** : une page web (environ 1 Mo, plus la détection des joueurs chargée seulement en multijoueur).
- **Rendu 3D** : blaster en vue subjective (recul, flash, rechargement), drones et créatures en volume autour de toi, hologrammes sur les joueurs détectés.
- **Gratuit, sans compte et sans pub** : le solo, le duel à 2 et trois blasters (Pulse, Gerbe, et l'Aiguille gagnée au rang 3).
- **Pass Arène** (achat unique dans l'app iOS, ni abonnement ni monnaie virtuelle) : les 8 blasters, les parties de 3 à 12 joueurs,
  les modes Équipes, Invasion coop et Balise. Seul l'hôte en a besoin : chez lui, tout est débloqué pour ses invités.
- **Carrière** : expérience à chaque partie, 12 rangs, contrat du jour à trois objectifs, série de jours, records. Tout reste sur l'appareil.
- **Solo hors ligne**, duel, équipes et coop de 2 à 12 joueurs.
- **Solo, deux façons de jouer** : l'Invasion (des vagues, jusqu'à tomber) et le Contre la montre (90 secondes, un record à battre).
- **Sons et musique fabriqués par le jeu** (Web Audio, aucun fichier) : bruitages mats et graves, une boucle électro qui se cale
  sur l'horloge du serveur pour que tous les téléphones d'une partie jouent la même mesure. La musique se coupe à part des sons.
- **Radar au poignet** (Apple Watch, avec l'app iOS) : les ennemis autour de toi, la vie, le temps, et un coup au poignet
  quand une menace arrive hors de l'écran du téléphone.
- 9 langues : français, anglais, espagnol, allemand, russe, arabe, japonais, chinois simplifié, coréen.

## Lancer

```bash
npm install
npm start            # http://localhost:8080  (PORT=xxxx pour changer)
npm test             # tests unitaires (parties, Pass, tenues, suivi, carrière)
PORT=8791 PASS_DEV_TOKEN=dev npm start &   # serveur de test : accepte le jeton d'achat simulé « dev »
npm run e2e          # tests de bout en bout sur ce serveur
node tests/menu.mjs   # captures du menu et de l'introduction (LOCALE=ar pour l'arabe)
node tests/audio.mjs  # bruitages et musique rendus hors ligne : niveaux, durées (OUT=dossier pour les écouter)
node tests/look.mjs   # captures du rendu 3D sur une photo servie comme caméra
```

Sur iPhone, Safari n'ouvre la caméra et les capteurs de mouvement qu'en **HTTPS** :
il faut donc héberger le serveur (n'importe quel hébergeur Node avec WebSocket :
Railway, Fly, Render, un VPS…). Un seul processus sert les fichiers et les parties ;
il n'y a ni base de données ni variable d'environnement obligatoire.

Ajoute ensuite la page à l'écran d'accueil (Partager → « Sur l'écran d'accueil »)
pour jouer en plein écran. Après la première visite, le mode Solo fonctionne sans réseau.

## En ligne

Une instance tourne sur Railway : **https://web-production-39cec913.up.railway.app**
(un seul processus Node, pas de base de données). Les salons vivent en mémoire : un
redémarrage du serveur ferme les parties en cours.

## Application iOS

`ios/` contient un projet Xcode (Capacitor 8) qui embarque le jeu ; les parties à
plusieurs passent par le serveur indiqué dans `app.config.json`.

```bash
npm run app:build    # prépare app-build/ et synchronise ios/
npm run app:open     # ouvre Xcode (macOS)
```

La marche à suivre jusqu'à TestFlight puis l'App Store, les textes de la fiche et les
réponses de confidentialité sont dans [docs/app-store.md](docs/app-store.md).
La compilation et l'envoi à TestFlight passent par les workflows `lumen-setup.yml` et
`lumen-testflight.yml` du dépôt. **L'app n'a pas encore été essayée sur un iPhone réel.**

La vidéo promo (anglais, japonais, chinois ; vertical et paysage) se refait avec [tools/promo](tools/promo/README.md) :
le vrai jeu, un joueur simulé, une pièce dessinée à la place de la caméra.

### Apple Watch

L'app iPhone embarque une app de montre (`ios/App/LumenWatch`, SwiftUI, watchOS 10 et plus) : le radar du jeu au poignet.

- **Ce qu'elle montre** : le radar (le haut, c'est là où regarde le téléphone ; mêmes couleurs que sur l'iPhone), la vie en arc,
  la vague ou le temps restant, le score. Un écran d'attente hors partie, « Signal perdu » après deux secondes sans nouvelles.
- **Ce qu'elle fait sentir** : un coup au poignet quand tu es touché, hors combat, à chaque élimination en duel, au début
  d'une vague, à la fin ; et surtout quand un ennemi charge ou arrive tout près **hors du champ de vision** du téléphone.
- **Comment** : `public/js/watch.js` réduit le radar à quelques nombres, cinq fois par seconde ; le module natif
  `LumenWatchPlugin` les passe à la montre par WatchConnectivity. Rien ne part si l'app n'est pas ouverte au poignet.
- **Duel et équipes** : vie, temps et éliminations, mais pas de points sur le radar — le téléphone ne voit les autres joueurs
  que dans le champ de sa caméra, il ne sait pas où ils sont dans la pièce.
- **Vérifié** : les paquets (tests unitaires), le parcours complet avec une montre simulée côté page (`npm run e2e`), la
  compilation des deux cibles, et l'affichage réel sur le simulateur de montre (la compilation des branches lance l'app avec
  `-demo solo | rush | danger | down | lost | idle` et publie les captures avec ses journaux).
  **Jamais essayé sur une vraie montre** : la liaison avec l'iPhone, les vibrations et la tenue en plein mouvement restent à constater.
- La cible a été ajoutée au projet par `tools/watch/add-target.rb` (à relancer seulement pour refaire l'opération).

## Menu et première ouverture

- Direction artistique « signalétique d'arène » : titres en Oswald, étiquettes en
  chasse fixe, blocs à coins coupés, jaune de sécurité sur encre. Le blaster choisi
  tourne en 3D en haut de l'accueil, avec ses vraies statistiques.
- **Ouverture de l'app** (`public/js/boot.js`) : la première image est celle de l'écran de lancement
  iOS (logo centré, même taille, au pixel près), que l'app garde affiché jusqu'à ce que la page soit
  peinte (`@capacitor/splash-screen`) : aucune coupure. Ensuite les équerres verrouillent le viseur,
  il tire, le titre sort du faisceau et l'écran se fend le long du tir pour révéler l'accueil, déjà
  chargé. Version complète (1,9 s) à la première ouverture du jour, version courte (0,9 s) ensuite et
  pour un lien d'invitation ; un toucher passe tout ; simple fondue si « réduire les animations » est
  activé. Uniquement `transform` et `opacity`, programmés d'un bloc : la séquence tourne pendant que
  le jeu charge. Règles de mouvement tirées du guide appllama-skills (voir Crédits).
- Au premier lancement, une introduction en 4 écrans (viser, zones de dégâts, sécurité,
  autorisations + pseudo). « Passer » la ferme, mais la fiche sécurité reste affichée
  avant la première partie. On peut la revoir depuis Réglages.
- Sur un écran large tenu à l'horizontale (Duo déplié), l'introduction passe en deux colonnes.

## Comment ça marche

| Élément | Choix |
|---|---|
| Détection des joueurs | MediaPipe Pose, exécuté **sur l'appareil**. Les images ne quittent jamais le téléphone. |
| Qui est touché ? | À 2, l'adversaire. À 3 et plus, une « signature de tenue » scannée dans le salon : histogramme de couleurs du haut **et du bas** (22 nombres). Le téléphone du tireur moyenne la signature de chaque personne suivie et envoie aussi celles des autres personnes à l'image : le serveur les attribue toutes ensemble, une personne par joueur, puis s'en souvient tant que la personne reste suivie. Le salon signale deux tenues trop proches avant la partie. |
| Pénombre | Mode nuit : sous un seuil de luminosité, la détection travaille sur une copie éclaircie de l'image (courbe gamma), la caméra pose plus longtemps (15 images/s) et la lampe du téléphone est proposée quand le navigateur la donne. `?night=off` le coupe, pour comparer. |
| Suivi de la marche | App iOS seulement : le module natif `LumenAR` (ARKit) affiche la caméra sous la page et envoie la pose du téléphone. En solo et en coop, les ennemis gardent leur place dans la pièce quand on marche. Sans ARKit (navigateur, refus, panne), repli automatique sur la rotation seule. |
| Achat | `server/pass.js` vérifie hors ligne la transaction StoreKit 2 signée par Apple (chaîne de certificats jusqu'à la racine Apple G3 épinglée). Le Pass de l'hôte ouvre la partie à tous. |
| Zones | Tête (dégâts majorés), torse, membres (dégâts réduits). Les dégâts baissent avec la distance (taille apparente). |
| Points faibles (solo, coop) | Viser la tête d'une créature ou l'œil d'un drone l'élimine d'un coup, quel que soit le blaster, avec 50 % de score en plus ; l'œil du boss multiplie seulement les dégâts. La zone de tête est calculée à partir de la vraie place de la tête du modèle 3D (corps penché, attaque comprise) ; le viseur passe au jaune dessus. Demandé par un joueur : « quand tu vises bien la tête, ça ne change rien ». |
| Serveur | Node + `ws`, autorité sur les PV, les cadences de tir, les éliminations. Salons à code de 4 lettres + QR code. |
| Coupures réseau | Reconnexion automatique, reprise de siège par jeton, bouton « Reprendre la partie », passation d'hôte. |
| Solo / coop | Deux zones de jeu, demandées avant la première partie et modifiables dans Réglages. **Devant moi** (par défaut) : les ennemis restent dans un secteur de ±29° face au joueur, à la hauteur où il tient son téléphone — jouable assis, sans se retourner ; le secteur suit lentement son regard et « Pause › Recentrer » ramène tout devant lui. **Tout autour** : ennemis à 360°, il faut tourner sur soi. Repérage par le gyroscope (ou au doigt sans capteurs). |
| Suivi entre deux détections | `public/js/game/tracks.js` : chaque personne détectée est ancrée dans la pièce grâce au gyroscope, lissée par un filtre One Euro et garde un numéro stable. Le cadre reste sur la personne quand on tourne le téléphone, au lieu de glisser jusqu'à la détection suivante. |
| Rendu 3D | three.js par-dessus l'image de la caméra. Tous les modèles (8 blasters, drones, créatures, boss) sont construits par le code : aucun fichier 3D à télécharger. Sans WebGL, le jeu retombe sur un dessin 2D. |

Fichiers principaux :

```
server/index.js      fichiers statiques + WebSocket
server/rooms.js      logique des parties (pure, testée)
shared/config.js     armes, gadgets, règles, signature de tenue
public/js/main.js    écrans, salon, lancement des parties
public/js/game/      scène AR, blasters, HUD, modes Solo / Duel / Balise
public/js/game/gfx3d.js  rendu 3D (armes, ennemis, hologrammes)
public/js/vision.js  détection, mode nuit, signature
public/js/ar.js      suivi de la marche (pont vers ARKit dans l'app iOS)
public/js/pass.js    Pass Arène côté app ; server/pass.js le vérifie
public/js/career.js  carrière : rangs, contrat du jour, série, records
ios/App/App/Lumen*Plugin.swift  modules natifs : ARKit et StoreKit 2
public/js/layout.js  mise en page adaptative (écrans pliables)
public/js/orient.js  capteurs -> repère caméra
```

## iPhone Duo (et autres écrans pliables)

- **Mode Console** — écran déplié : la vue caméra occupe un panneau entier, sans
  aucun bouton par-dessus ; la gâchette, les munitions, les gadgets, le radar et le
  classement passent sur l'autre panneau, sous les pouces. Plié à mi-course et tenu
  comme une console portable, l'écran du haut vise et celui du bas commande.
- **Mode Balise** — plié à 90° et posé sur une table, le téléphone devient une
  tourelle : sa caméra garde une zone et touche les adversaires qui la traversent,
  son écran affiche le classement à toute la pièce. Une Balise peut être neutre ou
  protéger une équipe. (Fonctionne aussi avec un vieux téléphone sur un trépied.)
- La mise en page ne suppose jamais une orientation : elle est recalculée à chaque
  rotation et à chaque pliage/dépliage, en pleine partie compris.
- Détection : Viewport Segments et Device Posture quand Safari les expose (encore
  derrière un réglage expérimental dans Safari 27.1), sinon repli sur la forme de la
  fenêtre (large et presque carrée). Réglages manuels : un/deux panneaux, côté du
  panneau, correction d'orientation AR.

## Limites connues

- Testé dans Chromium (émulation des tailles d'écran de l'iPhone, de l'iPad et du Duo, caméra
  factice, capteurs simulés). Sur appareil réel, un seul retour pour l'instant (TestFlight, iPhone) :
  « c'est marrant, mais il faut se tordre ». D'où la zone « devant moi », devenue le réglage par
  défaut — elle-même vérifiée dans Chromium seulement, pas encore rejouée sur un iPhone.
  **Rien n'a été essayé sur un iPad ni un iPhone Duo réels.**
- **Suivi de la marche** : écrit pour l'app iOS (ARKit) et testé ici avec un module natif simulé ;
  le code Swift est compilé par la CI mais n'a jamais tourné sur un appareil. Il ne sert qu'au solo
  et à la coop : dans les modes où l'on vise des joueurs, la caméra reste à la page pour la détection.
  Quand il est actif, un pas de côté de plus de 50 cm fait rater un tir ennemi.
  Les ennemis ne passent pas encore derrière les meubles (pas d'occultation).
- **Ouverture** : vérifiée image par image au ralenti dans Chromium, et sa première image comparée à
  l'écran de lancement sur quatre tailles d'écran (écart d'un pixel au plus). L'enchaînement réel
  écran de lancement iOS → page, la fluidité à 60 images par seconde et la vibration du tir restent
  à constater sur un iPhone.
- **Tenues identiques** : le haut et le bas comptent, l'attribution est groupée et mémorisée par
  personne suivie. Deux joueurs habillés exactement pareil restent indiscernables pour une caméra :
  le salon le dit et demande à l'un des deux de se changer.
- **Pénombre** : le mode nuit a été mesuré sur une photo assombrie (5 % de sa lumière : aucune
  personne détectée sans lui, la personne est retrouvée avec). Le bruit d'un vrai capteur dans le noir
  n'est pas simulé ; une pièce presque noire restera difficile.
- **Achat** : la vérification côté serveur est testée avec une chaîne de certificats de test ;
  le parcours StoreKit réel (bac à sable, TestFlight) n'a pas encore été joué.
- **Apple Watch** : l'app doit être ouverte au poignet (elle ne se lance pas seule et ne reste pas active écran baissé :
  il faudrait une séance d'exercice, non demandée ici). Pas de points sur le radar en duel et en équipes.
- Safari sur iPhone n'expose pas l'API de vibration : le retour y est visuel et sonore. L'application iOS, elle, utilise le moteur haptique (module `@capacitor/haptics`).
- Les tirs sont détectés par le téléphone du tireur et le rang de carrière est déclaré par
  l'appareil : c'est un jeu entre amis, pas un jeu compétitif protégé contre la triche.

## Crédits

Détection de pose : MediaPipe (Apache 2.0). Rendu 3D : three.js (MIT). QR code : qrcode-generator (MIT).
Police des titres : Oswald (SIL Open Font License 1.1). Enveloppe iOS : Capacitor (MIT).
Ouverture de l'app : règles de mouvement et de lancement du guide appllama-app-design-skill
(Appllama, MIT) ; aucun code repris.
Photos des tests : exemple MediaPipe (pose) et picsum.photos (pièce).
Traductions, moteur de sons et tests unitaires du serveur rédigés avec
NVIDIA Nemotron 3.5 via opencode, puis relus et corrigés.

Pour regénérer la copie de three.js embarquée :

```bash
printf "export * from 'three';\nexport { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';\n" > entry.js
npx esbuild entry.js --bundle --minify --format=esm --outfile=public/vendor/three/three.min.mjs && rm entry.js
```
