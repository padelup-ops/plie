# Subflip

Vos abonnements sur un seul calendrier : chaque service est une pièce, posée sur le fil du mois au jour où il se
paie, et en haut ce que le mois coûte, ce qui est payé et ce qui reste.

App Flutter pour l'iPhone, l'iPhone Duo et l'iPad, avec une app Apple Watch (le code compile aussi pour Android). Tout reste sur le téléphone : pas de compte, pas de serveur,
aucune donnée envoyée.

- `lib/` — l'app.
- `test/` — les tests (calculs, puis l'app de bout en bout sur un écran simulé) et, dans `test/fixtures/`, les
  fiches d'exemple sur lesquelles les widgets sont vérifiés.
- `assets/` — le catalogue de services (`catalog.json`) et la police Inter.
- `widget_assets/` — les dessins des services, en images, pour les widgets de l'écran d'accueil.
- `watch_assets/` — les pièces des services, en images, pour l'Apple Watch.
- `tools/` — fabrication du catalogue et de l'icône, préparation d'App Store Connect (identifiants, achat
  intégré), mise en vente sur l'App Store, mise en page des captures d'écran des fiches, envoi sur Google Play,
  vérification du widget de l'iPhone, écriture du site, enregistrement de la vidéo de présentation.
- `site/` — le site : l'accueil avec l'écran de l'app et ses pièces, la confidentialité, l'assistance, en
  anglais et en français.
- `promo/` — la vidéo de présentation, dessinée dans le navigateur avec les pièces et les fils du site.
- `store/` — icônes, textes et captures d'écran des fiches, et marche à suivre (`store/README.md`).
- `ios/`, `android/` — les deux projets natifs (générés par Flutter, puis réglés : nom, icône, portrait, signature),
  avec le widget de chaque système (`ios/SubflipWidget/`, `android/app/src/main/kotlin/.../SubflipWidget.kt`).

## Ce que fait l'app

- **Le mois** : chaque abonnement est une pièce posée sur un fil, au jour où il se paie. Le fil est vert jusqu'à
  aujourd'hui, gris ensuite. En haut, ce que le mois coûte, ce qui est payé et ce qui reste ; en dessous, les
  prochains paiements. Toucher un jour ouvre ce qui s'y paie, ou propose d'y ajouter un abonnement.
- **L'année** : pincer l'écran (ou toucher le nom du mois) montre les douze mois, chacun sur son fil avec son total.
- **Tous** : la liste, triée par date, prix ou nom, puis les abonnements résiliés et ce qu'on dépense en moins.
- **Statistiques** : le coût par an, par mois ou par jour ; les pièces, d'autant plus grosses qu'elles coûtent cher,
  tombent en tas et roulent quand on penche le téléphone ; ce qui a couru depuis minuit ; treize mois en colonnes ;
  où ça part, par catégorie.
- **La fiche** : ce qu'il a coûté depuis le début, chaque paiement passé, les jours qui restent avant le prochain,
  son rang, ses réglages. On l'y modifie, on le marque résilié (ses paiements passés restent) ou on le supprime.
  Subflip ne résilie rien chez le service, et le dit.
- **Ajouter** : un service du catalogue (143, avec recherche) ou un nom libre, le prix sur un clavier dont on peut
  aussi glisser les chiffres, puis une phrase dont on touche les mots : rythme, date, fin, catégorie, carte (sa
  marque et ses quatre derniers chiffres, jamais le numéro entier), essai gratuit, note. L'icône et la couleur de la
  pièce se choisissent.
- **Trouver ce qu'on paie déjà** : on colle les lignes d'un relevé, l'app y repère les services de son catalogue
  (`lib/finder.dart`), avec prix, dates et rythme, puis les montre un par un. Le texte est lu sur le téléphone et
  n'est gardé nulle part. (Un iPhone ne laisse aucune app lire les SMS ou les notifications des autres.)
- **Réglages** : devise, thème clair, sombre ou celui du téléphone, rappels, premier jour de la semaine, copie de la
  liste à exporter et à réimporter, tout supprimer, écrire à l'assistance depuis sa propre app de courriel.
- **Rappels de paiement** (gratuits) : une notification du jour même à une semaine avant chaque paiement, à l'heure
  choisie. Ce sont des notifications posées sur le téléphone par l'app elle-même : aucun serveur n'envoie rien.
- **Subflip Pro** : un achat unique (pas un abonnement), `com.padelup.subflip.pro`. La version gratuite garde
  5 abonnements ; Subflip Pro les garde tous et débloque les widgets. Les abonnements de l'exemple ne comptent
  pas dans la limite, et rien de ce qui est déjà saisi n'est jamais retiré.
- **Widgets de l'écran d'accueil** (avec Subflip Pro) : ce qui reste à payer ce mois-ci et les prochains
  paiements, en petite et en moyenne case sur l'iPhone, dans une case redimensionnable sur Android. Sans
  Subflip Pro, le widget invite à le débloquer et ouvre l'app sur la feuille d'achat.
- **iPad et iPhone Duo** : l'app s'ouvre comme un livre, le calendrier à gauche, le reste à droite.
- **Apple Watch** (gratuite) : ce qui reste à payer, le mois sur ses fils, les prochains paiements. Ses complications
  font partie de Subflip Pro.
- Anglais et français, selon la langue du téléphone. La devise proposée au départ suit le pays du téléphone.

## Lancer en local

Flutter 3.50.4 (la version utilisée par les workflows).

```bash
cd subflip
flutter pub get
flutter run                                   # sur un simulateur, un émulateur ou un téléphone branché
flutter run --dart-define=DEMO=true           # les abonnements et la date de la vidéo du concept
```

## Tests

```bash
flutter analyze
flutter test
```

- `test/model_test.dart` : jours de paiement (fin de mois, années bissextiles, semaines), montants, lecture
  d'un prix tapé à la main, devises, catalogue. `test/store_test.dart` : ce que l'app garde, les résiliés, la
  sauvegarde exportée puis réimportée. `test/finder_test.dart` : la recherche dans un relevé collé.
- `test/app_test.dart` : le mois, l'année, l'ajout, la fiche, la résiliation, la suppression, le tri, les
  statistiques, les réglages, le français. `test/sizes_test.dart` : chaque écran sur chaque taille de téléphone, et
  avec un texte agrandi.
- `test/intro_test.dart` : la présentation du premier lancement, étape par étape, en anglais et en français,
  avec et sans mouvement ; elle ne revient pas au lancement suivant.
- `test/reminders_test.dart` : quels rappels sont posés, quand, et ce qu'ils disent.
- `test/pro_test.dart`, `test/shop_test.dart` : la limite de la version gratuite, la feuille de Subflip Pro,
  l'achat, la restauration, une boutique qui ne répond pas.
- `test/home_widgets_test.dart` : la fiche que l'app écrit pour ses widgets, et ce qui se passe quand on en
  touche un.
- `test/shots_test.dart` : rend tout le parcours en images. Ne tourne que sur demande :
  `SHOTS_DIR=/un/dossier flutter test test/shots_test.dart --update-goldens` (`DARK=1` pour le thème sombre, `FR=1`
  pour le français ; `test/sizes_test.dart` dépose aussi ses écrans avec la même variable).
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

## Le livre : iPad et iPhone Duo

`lib/book.dart` décide : une seule colonne, ou deux pages dès que la fenêtre fait 640 points de large et 480 de haut
(iPad, iPhone Duo ouvert). La page de gauche est le calendrier, toujours là ; celle de droite est l'app elle-même, avec
ses onglets (le premier devient « À venir », `lib/next_tab.dart`) et les écrans qu'elle ouvre. La coupure tombe au
milieu de la fenêtre, donc sur le pli du Duo, et rien ne se touche dessus. Quand on plie, déplie ou change la taille de
la fenêtre, la page ouverte, le mois et l'onglet restent. L'heure et la caméra du Duo ont une bande de 84 points sur le
côté : l'app la laisse vide. Le Duo n'a droit au plein écran qu'avec un build fait par Xcode 27.1 (`mac = xcode-27` dans
le workflow TestFlight). `test/book_test.dart` et `test/sizes_test.dart` vérifient tout cela.

## L'Apple Watch

L'iPhone écrit une fiche pour la montre (`lib/watch_data.dart`) : celle des widgets, depuis le premier jour du mois, avec
le total de chaque mois. `ios/Runner/WatchLink.swift` l'envoie directement à la montre jumelée, qui la garde : elle
reste juste jour après jour, même loin du téléphone. L'app est dans `ios/SubflipWatch/`, les complications dans
`ios/SubflipWatchWidget/` ; `tools/watch_target.rb` est ce qui a ajouté les deux cibles au projet Xcode.
`TILES=1 flutter test test/watch_test.dart` refait les pièces et les fiches d'exemple. Le workflow lance l'app sur le
simulateur avec ces fiches et range les images dans la branche `ci-subflip-logs` (`montre/`).

## Les dessins et le mouvement

Presque tout est dessiné à la main : `lib/coin.dart` (une pièce, plate ou qui tourne), `lib/threads.dart` (les fils
du mois et de l'année, et le passage de l'un à l'autre), `lib/pile.dart` (le tas : une petite simulation de disques
qui s'arrête quand plus rien ne bouge), `lib/arc.dart` (le grand bouton courbe et son texte), `lib/amount.dart` (les
chiffres qui défilent), `lib/theme.dart` (le nouveau thème qui s'étend en rond depuis le doigt). Les couleurs, claires
et sombres, sont dans `lib/design.dart`. Tout s'arrête quand le téléphone demande des animations réduites, et
VoiceOver lit chaque jour, chaque montant et chaque réglage.

`lib/phone.dart` parle à l'iPhone (`ios/Runner/AppDelegate.swift`) : l'inclinaison, lue seulement pendant que le tas
est à l'écran, l'ouverture d'un lien, et le modèle du téléphone joint à un message d'assistance.

## La présentation du premier lancement

`lib/intro.dart`, cinq étapes : les pièces s'entassent, chacune s'envole vers son jour, on choisit son thème, sa
devise et ses rappels, puis on ajoute un premier abonnement, on en cherche dans un relevé, ou on regarde d'abord.
« Passer » y mène tout de suite. Elle ne se montre qu'une fois (clé `subflip.intro.v1` du stockage).

## Le catalogue et l'icône

```bash
npm pack simple-icons && tar xzf simple-icons-*.tgz       # donne le dossier « package »
python3 tools/catalog.py package                           # réécrit assets/catalog.json
python3 tools/icon.py                                      # redessine l'icône (iPhone, Android, fiches)
```

L'icône est le signe de l'app, une pièce noire sur un fil vert ; `python3 tools/site.py --assets` la reprend ensuite
pour le site.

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
d'adresse canonique ni d'image de partage), `APP_STORE` et `GOOGLE_PLAY` (vides : « Coming soon on iPhone » à la
place des boutons), `CONTACT`.

`site/assets/coins.js` est le dessin de l'app refait pour le navigateur : les pièces, les fils du mois et de l'année
qui se pincent l'un dans l'autre, le montant qui défile, le cadran, le tas de pièces, aux mêmes mesures que `lib/`.
Il est rangé dans `window.SubflipKit`, et la vidéo s'en sert aussi. `site/assets/site.js` anime l'accueil : le
téléphone passe seul d'un mois à l'autre puis à l'année, jusqu'à ce qu'on y touche ; les pièces tombent sous ce que
tout coûte, et on peut les lancer. Rien ne bouge chez qui a demandé moins d'animations. Les abonnements montrés sont
ceux des captures de l'App Store. Pour une capture : `?date=2026-12-14` fixe le jour, `?still` arrête tout,
`?zoom=1` montre l'année.

Le site est en ligne : <https://subflip.netlify.app> (projet Netlify `subflip`). Pour le republier après un
changement, comme les autres sites du dépôt : le workflow `Clapet - site`, à la main, avec `dir = subflip/site`,
`url = https://subflip.netlify.app`, l'identifiant du projet et le chemin de déploiement que Netlify donne pour
lui. Netlify ferme ses nouveaux projets par une connexion d'équipe : la production de celui-ci est ouverte au
public, les aperçus de déploiement restent fermés. Netlify réécrit les liens internes sans `.html`
(`/privacy`, `/fr/support`) ; les adresses en `.html` répondent aussi.

## La vidéo de présentation

`promo/` : dix-huit secondes, avec le son, sur un tempo de 120 à la minute. « Your subscriptions » arrive lettre à
lettre et les pièces pleuvent dessous ; « on one calendar », elles sautent du tas sur leur jour ; « See what's due
next », la caméra recule sur la liste, dont la première pièce grandit jusqu'à prendre l'image, avec son cadran ;
« A whole year at a glance », la nuit tombe et le mois se pince dans l'année ; « and what's left to pay this month »,
le vert avance le long d'un seul fil, les paiements passés tombent et le montant descend ; les pièces qui restent
n'en font plus qu'une, le signe de l'app, et c'est le carton de fin. Chaque image est calculée à partir du temps
(`promo/promo.js`), avec le dessin du site.

Le son est fabriqué par la page elle-même (`promo/sound.js`) : rien n'est enregistré ni emprunté, il n'y a donc
aucun droit à demander. `promo.js` dresse la liste de ce qui se passe à l'image, et quand ; `sound.js` en tire la
bande-son : une nappe douce en ré majeur qui change d'accord à chaque moment de la vidéo, un rythme qui se tait
juste avant la fin, le tintement des pièces qui tombent, une note de marimba pour chacune qui se pose sur son jour, un
souffle pour le texte et pour la caméra, un cliquetis quand le montant défile et une clochette quand il s'arrête, les
crans du cadran, le fil qui vibre quand une pièce le quitte, l'accord égrené au carton de fin. Changer un instant dans `promo.js` déplace donc l'image et le son ensemble.

```bash
node tools/promo.js                    # promo/out/subflip-promo.mp4 : 1920 × 1080
node tools/promo.js --format square    # promo/out/subflip-promo-square.mp4 : 1080 × 1080
node tools/promo.js --cta "Now on the App Store"   # la dernière ligne du carton de fin
node tools/promo.js --silent           # la même vidéo, sans le son
node tools/promo.js --sound bande.wav  # la bande-son seule, sans enregistrer la vidéo
```

Il faut Node, Playwright (avec son Chromium) et ffmpeg. Le fichier est en H.264, 60 images par seconde, avec le
son en AAC (48 kHz, stéréo) : ce que X accepte tel quel. La bande-son est mise au niveau pour que son instant le
plus fort reste 1,5 dB sous le maximum, soit environ −12 LUFS sur l'ensemble. `--date` change le jour montré (par
défaut le 14 décembre 2026, celui des captures). Les vidéos ne sont pas gardées dans le dépôt. Pour la regarder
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
