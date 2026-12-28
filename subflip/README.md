# Subflip

Vos abonnements sur un seul calendrier : un bloc à spirale dont on tourne les pages, le jour de chaque
prélèvement marqué par l'icône du service, et en haut ce qu'il reste à payer ce mois-ci.

App Flutter, un seul code pour l'iPhone et Android. Tout reste sur le téléphone : pas de compte, pas de serveur,
aucune donnée envoyée.

- `lib/` — l'app.
- `test/` — les tests (calculs, puis l'app de bout en bout sur un écran simulé) et, dans `test/fixtures/`, les
  fiches d'exemple sur lesquelles les widgets sont vérifiés.
- `assets/` — le catalogue de services (`catalog.json`) et la police Inter.
- `widget_assets/` — les dessins des services, en images, pour les widgets de l'écran d'accueil.
- `tools/` — fabrication du catalogue et de l'icône, préparation d'App Store Connect (identifiants, achat
  intégré), mise en vente sur l'App Store, mise en page des captures d'écran des fiches, envoi sur Google Play,
  vérification du widget de l'iPhone, écriture du site, enregistrement de la vidéo de présentation.
- `site/` — le site : l'accueil avec le calendrier qui tourne ses pages, la confidentialité, l'assistance, en
  anglais et en français.
- `promo/` — la vidéo de présentation, dessinée dans le navigateur avec le calendrier du site.
- `store/` — icônes, textes et captures d'écran des fiches, et marche à suivre (`store/README.md`).
- `ios/`, `android/` — les deux projets natifs (générés par Flutter, puis réglés : nom, icône, portrait, signature),
  avec le widget de chaque système (`ios/SubflipWidget/`, `android/app/src/main/kotlin/.../SubflipWidget.kt`).

## Ce que fait l'app

- **Le mois** : chaque jour de paiement porte la tuile du service et une pastille avec la date ; un ✓ vert
  quand le paiement est passé. Aujourd'hui est un rond noir.
- **Le montant** : ce qu'il reste à payer ce mois-ci ; pour un mois à venir, ce qui sera dû ; pour un mois passé,
  ce qui a été payé. Les chiffres défilent quand on change de mois.
- **Tourner la page** : flèches, ou balayer le calendrier. La feuille se soulève, passe par-dessus la reliure et
  disparaît derrière. Toucher le nom du mois ramène à aujourd'hui.
- **La liste** : les paiements à venir du mois, triés par date, prix ou nom. Le calendrier reste en place et
  la liste défile dessous ; ce qui continue au-delà d'un bord s'y floute et s'efface, comme sur la vidéo. Sur
  un petit écran, où il n'y a pas la place, c'est toute la page qui défile.
- **Ajouter** : bouton « + », ou toucher un jour. On choisit un service dans le catalogue (143, avec recherche)
  ou on saisit un nom libre, puis le prix, le rythme (semaine, mois, 3 mois, 6 mois, an) et la date du
  prélèvement. Toucher un paiement l'ouvre pour le modifier ou le supprimer.
- **La planche** (bouton couteau, version 1.1.0) : les abonnements en autocollants, avec un visage, leur prix et leur
  prochain paiement ; mensuels ou annuels, tous ou ceux d'une carte. On amène le couteau sur l'un d'eux et on
  lâche : il est tranché, et l'app ne le compte plus (total, calendrier, rappels, widgets). Ce qu'il a déjà coûté
  reste dans les mois passés, et l'app dit ce qu'on dépense en moins par an. Elle ne résilie rien chez le service :
  elle le rappelle à chaque coupe. On peut annuler, ou remettre plus tard un abonnement coupé.
- **La carte** : on peut noter, sur un abonnement, la carte qui le paie (sa marque et ses quatre derniers
  chiffres, jamais le numéro entier).
- **Réglages** (bouton ⓘ) : coût moyen par mois et par an, devise, premier jour de la semaine, liste complète.
- **Rappels de paiement** (dans les réglages, gratuits) : une notification le jour même, la veille, 3 jours ou
  une semaine avant chaque paiement, à l'heure choisie. Ce sont des notifications posées sur le téléphone par
  l'app elle-même : aucun serveur n'envoie rien.
- **Subflip Pro** : un achat unique (pas un abonnement), `com.padelup.subflip.pro`. La version gratuite garde
  5 abonnements ; Subflip Pro les garde tous et débloque les widgets. Les abonnements de l'exemple ne comptent
  pas dans la limite, et rien de ce qui est déjà saisi n'est jamais retiré.
- **Widgets de l'écran d'accueil** (avec Subflip Pro) : ce qui reste à payer ce mois-ci et les prochains
  paiements, en petite et en moyenne case sur l'iPhone, dans une case redimensionnable sur Android. Sans
  Subflip Pro, le widget invite à le débloquer et ouvre l'app sur la feuille d'achat.
- Anglais et français, selon la langue du téléphone. La devise proposée au départ suit le pays du téléphone.

## Lancer en local

Flutter 3.50.4 (la version utilisée par les workflows).

```bash
cd subflip
flutter pub get
flutter run                                   # sur un simulateur, un émulateur ou un téléphone branché
flutter run --dart-define=DEMO=true           # les abonnements et la date de la vidéo du concept
flutter run --dart-define=DEMO=true --dart-define=AUTOFLIP=true   # la page tourne toute seule
```

## Tests

```bash
flutter analyze
flutter test
```

- `test/model_test.dart` : jours de paiement (fin de mois, années bissextiles, semaines), montants, lecture
  d'un prix tapé à la main, devises, sauvegarde, catalogue, mouvement de la page.
- `test/app_test.dart` : l'écran d'accueil, la page qui tourne, l'ajout, la modification, la suppression,
  le tri, les réglages, le français, les petits et grands écrans.
- `test/intro_test.dart` : la présentation du premier lancement, scène par scène, en anglais et en français,
  avec et sans mouvement ; elle ne revient pas au lancement suivant. Avec `INTRO_DIR=/chemin` et
  `--update-goldens`, il dépose une image de chaque scène.
- `test/board_test.dart` : la planche — couper au couteau, annuler, un geste interrompu qui ne coupe rien, les
  cartes et leurs totaux, une longue liste, sans animations. Avec `BOARD_DIR=/chemin` et `--update-goldens`, il
  dépose une image de chaque étape ; avec `BOARD_FRAMES=/chemin`, un film image par image.
- `test/reminders_test.dart` : quels rappels sont posés, quand, et ce qu'ils disent.
- `test/pro_test.dart`, `test/shop_test.dart` : la limite de la version gratuite, la feuille de Subflip Pro,
  l'achat, la restauration, une boutique qui ne répond pas.
- `test/home_widgets_test.dart` : la fiche que l'app écrit pour ses widgets, et ce qui se passe quand on en
  touche un.
- `test/shots_test.dart` : rend l'app image par image pour la comparer à la vidéo du concept. Ne tourne
  que sur demande : `SHOTS_DIR=/un/dossier flutter test test/shots_test.dart --update-goldens`
  (`test/app_test.dart` y dépose aussi une image de chaque écran avec la même variable).
- `test/store_shots_test.dart` : rend les écrans que montrent les fiches des stores, en anglais et en français.
  Sur demande aussi : `SHOTS_DIR=/un/dossier SHOTS_RATIO=2.5 flutter test test/store_shots_test.dart
  --update-goldens`, puis `python3 tools/screens.py /un/dossier` les met en page (voir `store/README.md`).

## Les widgets

L'app écrit pour ses widgets une fiche (`lib/widget_data.dart`) : les paiements des 400 jours à venir, déjà mis
en forme — prix, dates, et ce qui reste à payer dans le mois à partir de chaque paiement. Le widget n'a plus
qu'à regarder quel jour on est : il reste donc juste jour après jour, à minuit compris, sans que l'app soit
rouverte. Sans Subflip Pro, la fiche ne contient aucun abonnement.

La fiche ne quitte pas le téléphone. Sur l'iPhone, elle est rangée dans le trousseau que l'app partage avec son
widget (`ios/SubflipWidget/WidgetData.swift`) ; sur Android, dans les préférences de l'app. Les dessins des
services voyagent avec le widget (`widget_assets/tiles/`, refaits par
`TILES=1 flutter test test/home_widgets_test.dart`, qui récrit aussi les fiches d'exemple).

Les trois côtés sont vérifiés sur les mêmes cent jours d'exemple (`test/fixtures/*_days.json`), que l'app écrit
avec son propre calcul du mois :

```bash
flutter test test/home_widgets_test.dart            # la fiche donne ce que l'app affiche
cd android && ./gradlew :app:testDebugUnitTest      # le widget Android lit la même chose, et se dessine
                                                    # dans android/app/build/widget/
# Sur un Mac : le widget de l'iPhone lit la même chose, puis se dessine dans le dossier donné.
swiftc -parse-as-library -O -o widget_render ios/SubflipWidget/WidgetData.swift \
    ios/SubflipWidget/WidgetViews.swift tools/widget_render.swift
./widget_render test/fixtures widget_assets/tiles /un/dossier
```

Les workflows font ces vérifications à chaque changement et publient les images avec leurs journaux.

## Le mouvement de la page

`lib/flip.dart`. La feuille est une bande souple tenue par la reliure : à plat jusqu'à un point de décollement,
puis un arc, puis droite jusqu'au bord libre. Quatre nombres la décrivent à chaque instant (décollement, angle,
rayon, vrille), plus un repli pour la fin, quand elle bascule derrière la reliure. Leurs valeurs ont été relevées
image par image sur la vidéo du concept (0,77 s en tout). La feuille est dessinée en bandes, recto puis verso,
avec son ombre sur la page du dessous ; les anneaux passent devant ou derrière selon le moment.

Le défilement des chiffres (`lib/rolling_amount.dart`) suit lui aussi la vidéo : 0,35 s par chiffre, de gauche
à droite, seulement pour les chiffres qui changent.

## La présentation du premier lancement

Au premier lancement, `lib/intro.dart` explique l'app en quatre scènes, avec son propre calendrier d'exemple
(il ne lit ni n'écrit rien sur le téléphone) : les tuiles des services tournent autour du calendrier ; celles
de l'exemple vont se poser sur leur jour de prélèvement et le montant apparaît ; la page tourne vers le mois
suivant et le montant défile ; une notification de rappel descend. Puis la présentation s'efface et l'écran de
l'app, déjà là dessous, apparaît. « Passer » y mène tout de suite. Elle ne se montre qu'une fois (clé
`subflip.intro.v1` du stockage), et sans mouvement quand le téléphone demande des animations réduites.

## La planche

`lib/board.dart` tient l'écran et le mouvement, `lib/sticker.dart` dessine les autocollants et le couteau,
`lib/cards.dart` les cartes. Tout bouge dans une seule boucle, qui s'arrête dès que plus rien ne bouge. Le corps
d'un autocollant est dessiné une fois puis rejoué ; seul son visage est redessiné : les yeux suivent le couteau,
s'écarquillent sous la lame, se plissent quand un voisin est coupé. Les deux moitiés sont le même dessin, découpé
le long de la lame. VoiceOver et TalkBack proposent l'action « Couper » sur chaque abonnement, et l'écran ne
bouge pas quand le téléphone demande des animations réduites.

## Le catalogue et l'icône

```bash
npm pack simple-icons && tar xzf simple-icons-*.tgz       # donne le dossier « package »
python3 tools/catalog.py package                           # réécrit assets/catalog.json
python3 tools/icon.py                                      # redessine l'icône (iPhone, Android, fiches)
```

Les logos viennent de simple-icons (CC0) ; quand un service n'y est pas, sa tuile porte une ou deux lettres.
Voir `NOTICE.md` pour les licences et les marques.

## Le site

`site/` est un site statique, sans étape de construction : le dossier se publie tel quel. Trois pages
(`index.html`, `privacy.html`, `support.html`) en anglais, les mêmes en français dans `fr/`. Ni cookies, ni mesure
d'audience, ni contenu tiers ; la police Inter, réduite aux signes utiles, est servie par le site, et `_headers`
(format Netlify) interdit tout ce qui ne vient pas du site.

```bash
python3 tools/site.py            # réécrit les pages et assets/demo.js (les abonnements d'exemple, le catalogue)
python3 tools/site.py --assets   # refait aussi les polices réduites et les icônes (il faut fonttools et brotli)
python3 -m http.server --directory site 8000   # le voir : http://localhost:8000
```

Les textes et les réglages sont en tête de `tools/site.py` : `SITE_URL` (l'adresse du site ; vide : pas
d'adresse canonique ni d'image de partage), `APP_STORE` et `GOOGLE_PLAY` (vides : « Coming soon » à la place des
boutons), `CONTACT`.

`site/assets/calendar.js` est le calendrier de l'app redessiné pour le navigateur : mêmes mesures
(`lib/design.dart`), même page qui tourne (`lib/flip.dart`), même montant qui défile. Il montre les abonnements
d'exemple de l'app à la date du jour ; les pages tournent seules, ou avec les flèches et le doigt, et ne bougent
pas chez qui a demandé moins d'animations. Pour une capture : `?date=2026-12-17` fixe le jour, `?still` arrête
les pages. Sa première moitié, ce qui dessine, est rangée dans `window.SubflipKit` : la vidéo s'en sert.

Le site est en ligne : <https://subflip.netlify.app> (projet Netlify `subflip`). Pour le republier après un
changement, comme les autres sites du dépôt : le workflow `Clapet - site`, à la main, avec `dir = subflip/site`,
`url = https://subflip.netlify.app`, l'identifiant du projet et le chemin de déploiement que Netlify donne pour
lui. Netlify ferme ses nouveaux projets par une connexion d'équipe : la production de celui-ci est ouverte au
public, les aperçus de déploiement restent fermés. Netlify réécrit les liens internes sans `.html`
(`/privacy`, `/fr/support`) ; les adresses en `.html` répondent aussi.

## La vidéo de présentation

`promo/` : dix-sept secondes et demie, avec le son, sur un tempo de 120 à la minute. « Your subscriptions » arrive
lettre à lettre et les abonnements surgissent autour, avec un visage ; « on one calendar », ils se posent sur leur
jour ; « See what's due next », la page tourne ; puis le couteau tranche l'image elle-même, dont les deux moitiés
tombent et découvrent la planche ; « Cut what you don't use », deux abonnements y passent et le montant descend ;
« and what's left to pay this month » ; un carton de fin porte l'icône et le nom. Chaque image est calculée à partir
du temps (`promo/promo.js`), avec le dessin du site ; `promo/stickers.js` refait les autocollants et le couteau de
`lib/sticker.dart`.

Le son est fabriqué par la page elle-même (`promo/sound.js`) : rien n'est enregistré ni emprunté, il n'y a donc
aucun droit à demander. `promo.js` dresse la liste de ce qui se passe à l'image, et quand ; `sound.js` en tire la
bande-son : une nappe douce en ré majeur qui change d'accord à chaque moment de la vidéo, un rythme qui se tait
juste avant que la lame ne tranche l'image, une note de marimba pour chaque abonnement qui surgit puis qui se pose,
un souffle pour le texte et pour la caméra, un cliquetis quand le montant défile et une clochette quand il s'arrête,
du papier quand la page tourne, l'acier du couteau et son coup sur la planche, l'accord égrené au carton de
fin. Changer un instant dans `promo.js` déplace donc l'image et le son ensemble.

```bash
node tools/promo.js                    # promo/out/subflip-promo.mp4 : 1920 × 1080
node tools/promo.js --format square    # promo/out/subflip-promo-square.mp4 : 1080 × 1080
node tools/promo.js --cta "Now on the App Store and Google Play"   # la dernière ligne du carton de fin
node tools/promo.js --silent           # la même vidéo, sans le son
node tools/promo.js --sound bande.wav  # la bande-son seule, sans enregistrer la vidéo
```

Il faut Node, Playwright (avec son Chromium) et ffmpeg. Le fichier est en H.264, 60 images par seconde, avec le
son en AAC (48 kHz, stéréo) : ce que X accepte tel quel. La bande-son est mise au niveau pour que son instant le
plus fort reste 1,5 dB sous le maximum, soit environ −16 LUFS sur l'ensemble. `--date` change le jour montré (par
défaut le 17 décembre 2026, celui des captures). Les vidéos ne sont pas gardées dans le dépôt. Pour la regarder
sans l'enregistrer : `python3 -m http.server 8000` dans ce dossier, puis
`http://localhost:8000/promo/index.html` (`?format=square` pour le carré) ; un clic sur la vidéo lance le son,
calé sur l'image, un autre le coupe.

## Compilation et envoi

Cinq workflows GitHub, sur le modèle des autres apps du dépôt :

| Workflow | Quand | Ce qu'il fait |
|---|---|---|
| `Subflip - préparation` | branche `claude/**`, quand `tools/setup.py` change, ou à la main | Crée chez Apple les identifiants de l'app (`com.padelup.subflip`) et de son widget (`com.padelup.subflip.widget`), regarde si la fiche existe, crée le groupe de testeurs internes, puis dit quels builds Apple a reçus et où en est leur traitement. Rapport : branche `ci-subflip-setup`. |
| `Subflip - achat intégré` | branche `claude/**`, quand `tools/iap.py` ou la capture change : vérification seulement. À la main avec `mode = create` : création | Regarde l'achat intégré « Subflip Pro » sur App Store Connect et dit ce qui manque ; en mode `create`, crée le produit en brouillon avec ses textes, son prix, ses pays et sa capture. Rapport : branche `ci-subflip-iap`. |
| `Subflip - TestFlight` | `main` et `claude/**` | Vérifie et dessine le widget, puis compile sur un Mac de GitHub. Sur `claude/**` : vérifie seulement que l'app compile, widget compris. Sur `main` : signe et, si la fiche existe, envoie sur TestFlight. À la main avec `send = testflight` : signe et envoie aussi depuis la branche choisie. Journaux et images du widget : branche `ci-subflip-logs`. |
| `Subflip - mise en vente` | branche `claude/**`, quand `tools/release.py`, les textes ou les captures de la fiche changent : vérification seulement. À la main avec `mode = prepare` ou `mode = submit` | Regarde la fiche de l'App Store et dit ce qui manque ; en mode `prepare`, la remplit (textes, catégories, classification par âge, prix, pays, captures, build) sans rien soumettre ; en mode `submit`, la soumet ensuite à l'examen d'Apple s'il ne manque rien. Rapport : branche `ci-subflip-release`. |
| `Subflip - Android` | `claude/**`, ou à la main | Analyse, tests, APK et AAB gardés avec le run, puis vérification du widget. À la main avec `play = upload` : envoie l'AAB signé sur Google Play. Journaux et images du widget : branche `ci-subflip-android`. |

La création des fiches (App Store Connect et Google Play) se fait à la main, comme quelques déclarations avant
la mise en vente : voir `store/README.md`.
