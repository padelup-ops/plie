# Subflip

Vos abonnements sur un seul calendrier : un bloc à spirale dont on tourne les pages, le jour de chaque
prélèvement marqué par l'icône du service, et en haut ce qu'il reste à payer ce mois-ci.

App Flutter, un seul code pour l'iPhone et Android. Tout reste sur le téléphone : pas de compte, pas de serveur,
aucune donnée envoyée.

- `lib/` — l'app.
- `test/` — les tests (calculs, puis l'app de bout en bout sur un écran simulé).
- `assets/` — le catalogue de services (`catalog.json`) et la police Inter.
- `tools/` — fabrication du catalogue et de l'icône, préparation d'App Store Connect, envoi sur Google Play.
- `store/` — icônes des fiches et marche à suivre pour les créer (`store/README.md`).
- `ios/`, `android/` — les deux projets natifs (générés par Flutter, puis réglés : nom, icône, portrait, signature).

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
- Anglais et français, selon la langue du téléphone. La devise proposée au départ suit le pays du téléphone.

Pas de rappels ni de notifications dans cette version, et rien à acheter dans l'app.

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
- `test/shots_test.dart` : rend l'app image par image pour la comparer à la vidéo du concept. Ne tourne
  que sur demande : `SHOTS_DIR=/un/dossier flutter test test/shots_test.dart --update-goldens`
  (`test/app_test.dart` y dépose aussi une image de chaque écran avec la même variable).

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

Trois workflows GitHub, sur le modèle des autres apps du dépôt :

| Workflow | Quand | Ce qu'il fait |
|---|---|---|
| `Subflip - préparation` | branche `claude/**`, quand `tools/setup.py` change, ou à la main | Crée l'identifiant `com.padelup.subflip` chez Apple, regarde si la fiche existe, crée le groupe de testeurs internes. Rapport : branche `ci-subflip-setup`. |
| `Subflip - TestFlight` | `main` et `claude/**` | Compile sur un Mac de GitHub. Sur `claude/**` : vérifie seulement que l'app compile. Sur `main` : signe et, si la fiche existe, envoie sur TestFlight. Journaux : branche `ci-subflip-logs`. |
| `Subflip - Android` | `claude/**`, ou à la main | Analyse, tests, puis APK et AAB gardés avec le run. À la main avec `play = upload` : envoie l'AAB signé sur Google Play. Journaux : branche `ci-subflip-android`. |

La création des fiches (App Store Connect et Google Play) se fait à la main : voir `store/README.md`.
