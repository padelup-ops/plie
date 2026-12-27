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
  intégré), envoi sur Google Play, vérification du widget de l'iPhone.
- `store/` — icônes des fiches et marche à suivre pour les créer (`store/README.md`).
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
- `test/reminders_test.dart` : quels rappels sont posés, quand, et ce qu'ils disent.
- `test/pro_test.dart`, `test/shop_test.dart` : la limite de la version gratuite, la feuille de Subflip Pro,
  l'achat, la restauration, une boutique qui ne répond pas.
- `test/home_widgets_test.dart` : la fiche que l'app écrit pour ses widgets, et ce qui se passe quand on en
  touche un.
- `test/shots_test.dart` : rend l'app image par image pour la comparer à la vidéo du concept. Ne tourne
  que sur demande : `SHOTS_DIR=/un/dossier flutter test test/shots_test.dart --update-goldens`
  (`test/app_test.dart` y dépose aussi une image de chaque écran avec la même variable).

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

## Le catalogue et l'icône

```bash
npm pack simple-icons && tar xzf simple-icons-*.tgz       # donne le dossier « package »
python3 tools/catalog.py package                           # réécrit assets/catalog.json
python3 tools/icon.py                                      # redessine l'icône (iPhone, Android, fiches)
```

Les logos viennent de simple-icons (CC0) ; quand un service n'y est pas, sa tuile porte une ou deux lettres.
Voir `NOTICE.md` pour les licences et les marques.

## Compilation et envoi

Quatre workflows GitHub, sur le modèle des autres apps du dépôt :

| Workflow | Quand | Ce qu'il fait |
|---|---|---|
| `Subflip - préparation` | branche `claude/**`, quand `tools/setup.py` change, ou à la main | Crée chez Apple les identifiants de l'app (`com.padelup.subflip`) et de son widget (`com.padelup.subflip.widget`), regarde si la fiche existe, crée le groupe de testeurs internes. Rapport : branche `ci-subflip-setup`. |
| `Subflip - achat intégré` | branche `claude/**`, quand `tools/iap.py` ou la capture change : vérification seulement. À la main avec `mode = create` : création | Regarde l'achat intégré « Subflip Pro » sur App Store Connect et dit ce qui manque ; en mode `create`, crée le produit en brouillon avec ses textes, son prix, ses pays et sa capture. Rapport : branche `ci-subflip-iap`. |
| `Subflip - TestFlight` | `main` et `claude/**` | Vérifie et dessine le widget, puis compile sur un Mac de GitHub. Sur `claude/**` : vérifie seulement que l'app compile, widget compris. Sur `main` : signe et, si la fiche existe, envoie sur TestFlight. Journaux et images du widget : branche `ci-subflip-logs`. |
| `Subflip - Android` | `claude/**`, ou à la main | Analyse, tests, APK et AAB gardés avec le run, puis vérification du widget. À la main avec `play = upload` : envoie l'AAB signé sur Google Play. Journaux et images du widget : branche `ci-subflip-android`. |

La création des fiches (App Store Connect et Google Play) se fait à la main : voir `store/README.md`.
