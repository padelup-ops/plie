# Carrure

Un coach de musculation gratuit pour s'entraîner : programme sur mesure, séances guidées, suivi,
récupération, nutrition. Pas de compte, pas d'abonnement, pas de publicité. Les données restent sur
le téléphone.

Une app web (JavaScript sans bibliothèque ni étape de construction) dans `public/`, enveloppée pour
iPhone avec Capacitor dans `ios/`, comme Lumen.

## D'où ça part

Carrure répond aux avis laissés sur une app de coaching sportif du même genre. Tous les avis négatifs
disent la même chose : l'app est présentée comme gratuite, puis tout est payant, et l'écran d'achat
revient en boucle sans pouvoir être fermé. Les avis positifs, eux, aiment le suivi et la progression.

| Ce que disent les avis | Ce que fait Carrure |
| --- | --- |
| « 100 % payante, ce n'est pas clair du tout » | Le prix est dit sur le premier écran, avant toute question : 0 € pour s'entraîner. La liste complète gratuit / payant est à un appui, dès l'accueil. |
| « Impossible à utiliser sans payer » | Tout ce qui sert à s'entraîner est gratuit : programme, séances, chrono, exercices, historique, courbes, récupération, nutrition, export. La liste est figée dans `core/offer.js` et gardée par un test. |
| « Avant on pouvait l'utiliser sans payer » | Ce qui est gratuit le reste : une fonction gratuite ne peut pas devenir payante sans faire échouer `tests/offer.test.js`. |
| « Un paywall en boucle, impossible à fermer » | L'écran du Pass ne s'ouvre jamais seul (ni au lancement, ni après une séance, ni sur un minuteur). Croix active tout de suite, « Non merci » en un appui, aucune contre-offre, aucun rappel. Vérifié dans un vrai navigateur par `tests/e2e.mjs`. |
| « Tout mis sur le design de l'onboarding » | L'accueil est soigné mais ne retient personne : quatre questions, toutes passables, boutons actifs dès la première image, puis on arrive sur son programme. |
| « Abonnement obligatoire » | Aucun abonnement. Un seul achat existe, facultatif et définitif : le Pass (0,99 €), pour cinq extras de confort. |

Ce que Carrure ne reprend pas : le mannequin 3D, le scan du corps, la discussion avec une IA, le lien
avec Santé et le classement. Le nom, les textes, le dessin et le contenu sont originaux.

## Gratuit et payant

- **Gratuit, sans limite de temps** : programme sur mesure et modifiable, séances guidées, séance libre,
  chrono de repos, charges conseillées, 153 exercices avec fiches, historique complet, courbes et records,
  carte de récupération, forme du jour, conseils du coach, nutrition (besoins, menus, liste de courses),
  sauvegarde et export, français et anglais, kg et lb.
- **Pass Carrure, 0,99 € une seule fois** (`com.padelup.carrure.pass`) : couleurs de l'app, équilibre
  musculaire, projection des records, accent sur un muscle.

## Lancer

```sh
npm start        # http://localhost:8080 (PORT=… pour en changer)
npm test         # tests unitaires (Node, sans navigateur)
npm run e2e      # parcours complet dans Chromium (Playwright) ; SHOTS=1 garde des captures
```

Aucune dépendance n'est nécessaire pour l'app web : `public/` se sert tel quel.

## Comment c'est rangé

```
public/
  index.html, css/app.css, css/duo.css (iPhone Duo), css/live.css (série en plein écran), fonts/, icons/
  anim/          le geste de chaque exercice, dessiné (voir « Les gestes dessinés »)
  js/
    core/        logique pure, testée : programme, progression, récupération, nutrition, coach, offre
    data/        153 exercices, 36 repas, schéma des muscles et du matériel, liste des gestes dessinés
    lang/        français, anglais
    ui/          écrans (aujourd'hui, programme, exercices, progrès, nutrition, séance, réglages, Pass)
    ui/intro.js  l'ouverture animée de l'accueil ; ui/motion.js, son petit moteur de temps
    store.js     état local (localStorage) ; native.js : achat, vibreur, veille de l'écran, charnière
    display.js   quel écran, quelle pliure, quelle position : la mise en page qui en découle (iPhone Duo)
scripts/         serveur local, construction de l'app iPhone et du site
tests/           unitaires (*.test.js) et parcours navigateur (e2e.mjs)
ios/             projet Xcode (Capacitor, Swift Package Manager)
site/            la page d'accueil (index.html, site.css, site.js, images, film allégé)
film/            le film de lancement : source Canvas, son, plan de montage, film fini
store/           les affiches de la fiche App Store (fr/, en/ ; iPhone Duo dans fr/duo/, en/duo/) et leurs scripts
docs/            les textes de la fiche App Store
tools/           la fiche App Store : textes, captures, achat intégré, envoi (voir « La fiche App Store ») ;
                 animations/, l'atelier des gestes dessinés
```

## Le dessin

Une affiche de club de force : papier, encre, filets nets, aplats. Pas d'ombre, pas de dégradé, pas
de flou. Une couleur d'app (le jaune fonte, toujours avec du texte à l'encre dessus) et les quatre
couleurs des disques d'haltérophilie pour reconnaître les séances : rouge pour le haut du corps et la
poussée, bleu pour le tirage, jaune pour les jambes, vert pour le corps entier. Titres, boutons et
chiffres en Big Shoulders Display, une police dessinée pour des enseignes. Le mode sombre est une
ardoise : mêmes aplats, craie à la place de l'encre.

## La série en plein écran

« Lancer la série » ouvre un écran fait pour être regardé de loin, entre deux souffles :

1. **Charger.** La réglette se tire du doigt, les disques glissent sur la barre (ou l'haltère grossit, la goupille descend sur la
   machine) et une phrase dit ce que vaut cette charge : du jour, plus lourde, record possible, trop gros saut.
2. **La série.** La barre pivote, on voit les disques de face monter et descendre au rythme choisi. Chaque répétition compte, la
   couleur monte et change : bleu, vert à mi-chemin, jaune à deux de la fin, orange à une, rouge au bout.
3. **Le résultat.** La série est validée et le repos part tout de suite. Un record remplit l'écran de jaune. Le compte se corrige.
4. **Le repos.** On respire avec l'écran, et on choisit la suite : plus léger, pareil ou plus lourd.

Règles à garder : **rien d'inventé**. L'iPhone ne mesure ni la barre ni le cœur : pas de vitesse, pas de pouls. Le compte vient du
rythme (lent, normal, rapide) ou du doigt, et la courbe du résultat est l'historique de l'exercice. C'est la même séance que la liste
(`ui/workout.js`), avec les mêmes règles : on passe de l'une à l'autre à tout moment, et l'app rouvre celle qu'on a laissée.

- `js/core/live.js` : les calculs, sans dessin (rythme, couleur, phrase de charge, record, suite), testés dans `tests/live.test.js`.
- `js/ui/live.js` : les cinq étapes et leurs boutons. `js/ui/scene.js` : le dessin sur canvas. `js/ui/sound.js` : les sons.
- `css/live.css` : la place de chaque case, y compris sur le Duo. Le canvas lit la position des cases (`data-slot`) et s'y rend en
  douceur : c'est ce qui fait glisser l'objet et les chiffres d'une étape à l'autre.
- Tests et captures : `window.__carrure.live.time.rate = 5` accélère l'écran.

## Les gestes dessinés

Chaque exercice montre son geste en boucle : dans sa fiche, à côté du nom pendant la séance, et d'un appui sur le nom dans la série
en plein écran. C'est gratuit pour les exercices du programme et de la séance ; pour les autres, le dessin est fixe et le Pass
l'anime (`moveAnimated`, dans `core/offer.js`). Pendant une séance, un remplaçant montre son dessin fixe, sans proposer le Pass.
Rouge : le muscle principal. Jaune : les secondaires. Un toucher met en pause ; avec « Réduire les animations »,
le dessin est fixe.

`public/anim/<id>.bin` ne contient que des contours, image par image (15 par seconde). L'app les remplit avec ses propres couleurs
(`js/ui/moves.js`, variables `--mv-*`) : net sur tous les écrans, juste dans les deux modes, sans réseau. Deux origines, un seul style :

- `tools/animations/liste.json` : 89 gestes tirés des vidéos de free-exercise-3d (domaine public), triées en aplats par `dessin.py`.
  Une vidéo n'entre dans la liste que si elle montre bien ce que disent nos consignes.
- `tools/animations/mouvements.py` : 64 gestes que ce dépôt n'a pas, qu'il montre autrement que nos consignes, ou du côté où l'on ne voit pas le muscle. Ils sont posés ici,
  image clé par image clé, sur le même mannequin (`corps.py`), avec leur matériel (`atelier.py`).

```sh
pip install numpy opencv-python-headless      # il faut aussi ffmpeg, gcc et node
python tools/animations/convertir.py <dépôt free-exercise-3d>/out                # tout
python tools/animations/convertir.py <dépôt free-exercise-3d>/out push_up burpee # seulement ceux-là
```

Un nouvel exercice a besoin d'une ligne dans l'un des deux fichiers : `tests/moves.test.js` refuse un exercice sans dessin.
Les gestes ont été comparés un par un à nos consignes, pas relus par un coach diplômé.

## iPhone Duo

L'iPhone Duo se plie : un écran extérieur quand il est fermé (466 × 678 points), un grand écran intérieur
quand il est ouvert (951 × 669, la pliure au milieu). Carrure suit l'appareil, sans rien changer sur un
iPhone classique. `js/display.js` déduit la mise en page de la taille de la fenêtre et de la charnière,
et la pose sur `<html>` (`data-layout`) ; `css/duo.css` fait le reste.

| Position | `data-layout` | Ce que fait l'app |
| --- | --- | --- |
| Fermé, tenu droit | `one` | une colonne, resserrée pour le petit écran |
| Ouvert comme un livre | `book` | deux pages de part et d'autre de la pliure, chacune avec son défilement ; les onglets sous la page de droite |
| Posé à moitié plié | `table` | la moitié debout affiche l'exercice, la série à venir et le chrono de repos en grand ; la moitié à plat garde les commandes |
| Ouvert à plat, tenu droit | `one` | une colonne centrée |
| Fermé, tenu couché | `low` | le tableau d'affichage à gauche, les séries à droite, les onglets dans la colonne du système |

Les règles suivies : rien d'interactif sur la pliure, les mêmes commandes dans toutes les positions,
aucune fonction qui dépende de la charnière (sans elle, l'app retombe sur la taille de la fenêtre).
Chaque écran rend deux « pages » (`pages()` dans `ui/shell.js`) ; sur un iPhone classique elles
s'enchaînent dans la même colonne, comme avant.

Côté iPhone, `ios/App/App/HingePlugin.swift` lit la charnière (`onHingeChange`, iOS 27.1) et la transmet
à la page ; le code est derrière le drapeau `DUO_SDK`, qui demande Xcode 27.1. `MainViewController`
laisse tourner l'écran sur un Duo et garde le portrait partout ailleurs.

Pour essayer dans un navigateur : donner à la fenêtre la taille d'un écran du Duo, puis annoncer la
charnière depuis la console.

```js
__carrure.setHinge({ status: 'partial', angle: 100 })   // à moitié plié ; null pour revenir à plat
__carrure.display()                                     // { display, fold, posture, layout, rail }
```

`npm run e2e` parcourt les cinq positions après les deux parcours iPhone. Rien de tout cela n'a pu être
essayé sur un vrai Duo : les tailles viennent du simulateur, la mise en page est vérifiée dans Chromium.

## L'ouverture animée

L'accueil s'ouvre sur une courte scène dirigée avec la méthode de [Cinetic Studio](https://github.com/Leonxlnx/cinetic)
(une idée qu'on peut raconter, les mots dans l'action, un seul endroit à lire) :

1. le « 0 » de « 0 € » est un disque de fonte : il tombe, rebondit, et le prix se lit ;
2. le sol sur lequel il a rebondi monte et devient la barre, le zéro pivote et s'y glisse ;
3. chaque paire de disques qui se pose fait prendre du poids au mot CARRURE (la graisse de la police
   variable est animée) et amène une promesse à l'écran ;
4. la barre est soulevée, la phrase du début revient en signature.

La scène est une fonction du temps (`render(t)` dans `ui/intro.js`) : on peut la jouer, la passer d'un
appui, la figer à une image précise pour les tests et le film. Avec « réduire les animations », elle
affiche directement la dernière image. Les questions montrent en direct ce que chaque réponse change,
avec les vrais chiffres du programme, et la barre d'en-tête se charge d'une paire de disques par question.

## Le site

`site/` est la page d'accueil, dans la même identité que l'app : l'ouverture animée (la vraie scène de
l'app, importée telle quelle), les trois zéros, les écrans, huit gestes joués en direct avec les fichiers de l'app, le film, la liste gratuit / payant, les
questions. Français et anglais.

```sh
npm run site:build   # → site-build/ : la page à la racine, l'app web dans /app/, à publier tel quel
```

Le site est publié sur Netlify (projet `carrure-app`) : https://carrure-app.netlify.app

L'app est en vente depuis le 28 décembre 2026 : https://apps.apple.com/app/id6852574260

Tous les boutons principaux pointent vers **un seul lien**, `APP_STORE_URL` en tête de `site/site.js`
(et, pour qui n'a pas JavaScript, dans `site/index.html`). « Ouvrir dans le navigateur », en bas de page,
mène toujours à l'app web (`/app/`). `CONTACT_EMAIL`, au même endroit, ajoute un lien de contact
en bas de page. La page de confidentialité est `/app/privacy.html`.

## Le film

`film/out/carrure-film.mp4` : 40 secondes, 1920 × 1080, 60 images par seconde, fait avec la méthode et
les outils de [Cinetic Studio](https://github.com/Leonxlnx/cinetic). Il part du ras-le-bol des abonnements :
des étiquettes « par mois », « essai gratuit* », « dernière chance » s'empilent, la question « Marre des
abonnements ? » s'impose, puis le zéro tombe et balaie tout (aucune marque n'est citée). Ensuite, trois actes :
les gestes dessinés, un athlète par temps puis le mur des 153 (avec ce qui est gratuit et ce qui est dans le Pass) ;
une série en plein écran, dont la couleur sort du téléphone et remplit l'image jusqu'au record ; et le prix, dit en
entier. La fin est la plaque « Disponible sur l'App Store ». Les écrans sont ceux de la vraie app
(`film/capture.mjs` ; `film/live-frames.mjs` filme la série image par image), avec un historique de huit semaines
fabriqué pour l'occasion et une réponse de l'App Store simulée pour l'écran du Pass (`film/seed.mjs`, que les affiches
iPhone Duo réutilisent). Le son est une bande originale
synthétisée par `film/sound.py` (aucun échantillon, aucune musique sous licence).

```sh
CINETIC=/chemin/vers/cinetic/skills/cinetic-studio/scripts PYTHON=python npm run film:build
```

`film/film.js` est une fonction de l'image demandée : `film/index.html` la joue dans un navigateur et
l'expose à l'outil de rendu de Cinetic. `film/edit.json` et `film/cues.json` décrivent le montage et les
points de contact son / image pour le contrôle.

Pour les fils X et Reddit, le même film existe en portrait 4:5 (1080 × 1350, 30 images par seconde), en français
et en anglais : `film/social.sh`, après `film/build.sh`, donne `film/out/carrure-portrait-fr.mp4` et
`carrure-portrait-en.mp4`. Mêmes instants et même son ; `film/portrait.html` et `film/portrait-en.html` ne changent que
la mise en page, les textes et les captures (en anglais, avec le prix américain du Pass).

## La fiche App Store

La fiche se crée à la main sur App Store Connect (l'API d'Apple ne le permet pas), l'achat intégré aussi.
Tout le reste est déposé par le flux `.github/workflows/carrure-release.yml`, à chaque poussée sur une
branche `claude/**` qui touche ces fichiers :

| Fichier | Rôle |
| --- | --- |
| `tools/listing.py` | les textes (français, anglais), les « Nouveautés » de chaque mise à jour, les adresses, les catégories, l'âge, les notes pour Apple |
| `tools/captures.py` | dépose les affiches de `store/fr/` et `store/en/` (6,7 pouces) et, si `"duo": true`, celles de `store/*/duo/` (iPhone Duo) |
| `tools/header.py` | dépose l'en-tête de la page (`store/*/header/header.png`, 3840 × 1646, iOS 27) ; fabriqué par `film/header.sh`, avec les athlètes de l'app. Apple n'y veut pas de prix. `film/header.sh video` fait la même affiche animée, en boucle (non déposée) |
| `tools/iap.py` | complète le Pass : textes, prix, pays, note et capture pour la vérification |
| `tools/release.py` | catégories, prix, âge, textes, coordonnées, build ; envoie à Apple seulement si on le demande |
| `store/release.json` | `"version"` : la version que les outils préparent, et la seule qu'ils touchent. Si elle n'existe pas encore et qu'une version plus ancienne est en vente, elle est créée (mise à jour) ; tant qu'une autre version est chez Apple, rien n'est fait. `"replaces"` : le numéro d'une première version jamais mise en vente que celle-ci remplace ; retirée de la vérification, elle prend le nouveau numéro. `"submit": true` envoie la version à la vérification ; `false` prépare et dit ce qui manque. `"duo": true` annonce l'iPhone Duo (description, notes pour Apple, captures Duo) : à n'allumer qu'avec un build qui contient l'adaptation |
| `tools/fiche.py` | lit l'état du compte, sans rien modifier (utilisé par le flux TestFlight) |

Le rapport de chaque passage est dans la branche `ci-carrure-release`. La « Confidentialité de l'app »
(aucune donnée collectée) ne se déclare que sur le site d'App Store Connect. `docs/app-store.md` reprend
ce qui se saisit à la main. `npm run store:shots` refait les affiches 1290 × 2796 à partir de la vraie app,
`npm run store:duo` les affiches iPhone Duo 2007 × 2853 ; elles ne citent aucun prix, Apple n'en veut pas
dans les captures. Une version déjà chez Apple ne se modifie plus : les outils le disent et ne touchent à rien.

## iPhone

```sh
npm install
npm run app:build    # copie public/ vers app-build/, puis npx cap sync ios
npm run app:open     # ouvre Xcode (sur un Mac)
```

`.github/workflows/carrure-testflight.yml` compile sur les branches `claude/**` et n'envoie sur
TestFlight que depuis `main`.

## Crédits

Big Shoulders Display, © The Big Shoulders Project Authors, licence SIL Open Font 1.1
(`public/fonts/OFL.txt`).

Mannequin et 89 des gestes : [free-exercise-3d](https://github.com/webmatehq/free-exercise-3d), domaine public (CC0 1.0).
Aucune mention n'est exigée ; merci à ses auteurs.
