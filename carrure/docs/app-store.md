# Carrure : la fiche App Store

Ce que contient la fiche. La fiche et l'achat intégré se créent à la main ; les textes, les captures, les
réglages et les détails de l'achat sont ensuite déposés par `tools/release.py`, `tools/captures.py` et
`tools/iap.py` (flux `carrure-release.yml`). Les textes font foi dans `tools/listing.py` ; ils sont recopiés ici.

## Avant le premier envoi

1. **Identifiant** : enregistrer `com.padelup.carrure` (developer.apple.com, Identifiers, App IDs, App, identifiant explicite).
2. **App** : la créer dans App Store Connect (iOS, identifiant de lot `com.padelup.carrure`, langue principale : français).
3. **Achat intégré** : un achat non consommable, identifiant `com.padelup.carrure.pass`, 0,99 € (voir plus bas).
   Sans lui, l'écran du Pass affiche « L'App Store ne répond pas » et le bouton d'achat reste inactif ; tout le reste marche.
4. **Testeurs** : un groupe de testeurs internes dans TestFlight.
5. **Lien de l'app** (fait : https://apps.apple.com/app/id6852574260) : la coller dans `site/site.js` (`APP_STORE_URL`) et republier le site
   (`npm run site:build`, puis le dossier `site-build/` sur le projet Netlify `carrure-app`).

Le flux `.github/workflows/carrure-testflight.yml` compile sur les branches `claude/**` et n'envoie sur TestFlight que
depuis `main`. `tools/fiche.py` ne fait que lire l'état du compte (identifiant, app, achat).

Reste à faire à la main sur App Store Connect, car l'API ne le permet pas :

- la « Confidentialité de l'app » : répondre « aucune donnée collectée » ;
- la déclaration « dispositif médical réglementé », exigée depuis 2026 pour la catégorie Forme et santé :
  Informations sur l'app, « App Store Regulations & Permits », « Declare Regulated Medical Device », répondre « Non »
  pour chaque région (Carrure n'est ni autorisée ni enregistrée comme dispositif médical). Sans elle, Apple refuse
  l'envoi avec `CANNOT_SUBMIT_MISSING_REGULATED_MEDICAL_DEVICE_APP_DECLARATION`. Rôle requis : titulaire du compte ou admin.
 L'envoi à la vérification se fait en passant `"submit"` à `true` dans
`store/release.json`.

## Une mise à jour

1. Monter le numéro dans le projet Xcode (`MARKETING_VERSION`), l'écran des réglages et `package.json` ; un test
   vérifie qu'ils s'accordent, et que `store/release.json` vise le même numéro.
2. Écrire le texte « Nouveautés » de ce numéro dans `tools/listing.py` (`WHATS_NEW`), en français et en anglais.
3. Fusionner dans `main` : le build part sur TestFlight.
4. Relancer le flux `carrure-release.yml` : dès que la version précédente est en vente, il crée la nouvelle version
   sur la fiche, y dépose les textes et les captures, choisit le build de ce numéro. Tant qu'une version est encore
   chez Apple, il ne touche à rien. Pour une mise à jour, les réglages de l'app acceptés avec la version en vente
   (catégories, prix, âge, pays, nom, sous-titre) ne sont pas redéposés.
5. Envoyer à la vérification : `"submit": true`, ou le flux lancé à la main avec `submit` à 1.

Les langues affichées sur la fiche viennent des dossiers `fr.lproj` et `en.lproj` de l'app (`ios/App/App/`), pas de
`CFBundleLocalizations` ni des textes déposés : sans ces dossiers, la 1.1 était annoncée « en anglais » seulement.
Le flux TestFlight vérifie qu'ils sont dans l'archive.

Cas particulier, la première version n'a jamais été en vente : Apple ne permet pas d'en ouvrir une deuxième à côté.
Pour la remplacer avant sa vérification, la retirer (flux lancé à la main avec `withdraw` à 1), puis mettre son numéro
dans `"replaces"` : la version retirée prend le numéro de `"version"`, le build de ce numéro et les captures du jour.
C'est ainsi que la 1.1 (iPhone Duo) a remplacé la 1.0 avant sa sortie.

## Adresses

| Champ | Valeur |
| --- | --- |
| Site (marketing) | `https://carrure-app.netlify.app/` |
| Assistance | `https://carrure-app.netlify.app/#questions` |
| Confidentialité | `https://carrure-app.netlify.app/app/privacy.html` |

## Réglages

- Appareils : iPhone seulement (aucune capture iPad à fournir). L'app s'ouvre quand même sur iPad, en format iPhone.
- Catégorie : Forme et santé. Catégorie secondaire : Sports.
- Prix : gratuit. Âge : calculé par Apple ; seule réponse positive, « sujets de santé ou de bien-être ».
- Confidentialité de l'app : **aucune donnée collectée** (ni compte, ni serveur, ni mesure d'audience, ni publicité).
- Chiffrement : l'app n'utilise que le chiffrement du système (déjà déclaré dans `Info.plist` si la clé
  `ITSAppUsesNonExemptEncryption` vaut `false` ; sinon répondre « non »).

## Français

**Nom** (30 max) : `Carrure : coach de muscu`

**Sous-titre** (30 max) : `Programme, séances et suivi`

**Texte promotionnel** (170 max) :
Marre des abonnements ? Ici, tout ce qui sert à s'entraîner est gratuit : programme sur mesure, séances guidées, suivi complet. Sans compte et sans pub.

**Mots-clés** (100 max) :
`musculation,muscu,fitness,salle,programme,séance,haltères,sport,entraînement,exercices,force,coach`

**Description** :

Marre des apps de sport qui te font payer tous les mois ? Carrure te fait un programme de musculation à ta mesure et te guide séance après séance. Tout ce qui sert à s'entraîner est gratuit, sans limite de temps : pas d'abonnement, pas de compte à créer, pas de publicité.

UN PROGRAMME À TA MESURE
Quatre questions, toutes passables : ton objectif, ton niveau, ton matériel, ta semaine. Le programme n'utilise que ce que tu as (salle, maison, barre de traction, ou rien du tout). Chaque exercice se remplace, s'ajoute ou se retire.

CHAQUE SÉRIE GUIDÉE
La charge à viser d'après ta dernière séance, un chrono de repos qui part tout seul, les disques à mettre sur la barre, et une fiche claire pour chacun des 153 exercices.

TOUT TON SUIVI
Ton historique complet, une courbe par exercice, tes records, ton poids. Rien de tout ça n'est limité ni verrouillé.

TON CORPS A SON MOT À DIRE
La carte des muscles prêts et de ceux qui récupèrent, une séance allégée les jours sans, tes besoins en calories et en protéines, une semaine de menus et la liste de courses.

GRATUIT ET PAYANT, EN CLAIR
Gratuit pour de bon : programme, séances guidées et libres, chrono, charges conseillées, exercices, historique, courbes, records, récupération, forme du jour, nutrition, sauvegarde et export.
Un seul achat existe, facultatif : le Pass Carrure, payé une fois, pour cinq extras de confort (tout le catalogue animé, couleurs de l'app, équilibre musculaire, projection des records, accent sur un muscle). L'écran du Pass ne s'ouvre jamais tout seul et se ferme d'un geste.

TES DONNÉES RESTENT CHEZ TOI
Tout est enregistré sur ton iPhone. Tu peux exporter ou effacer tes données quand tu veux.

Carrure n'est pas un dispositif médical : les charges, les temps de récupération et les repères de nutrition sont des estimations.

**Nouveautés (1.0)** : Première version.

## English

**Name** : `Carrure: Lifting Coach`

**Subtitle** : `Program, workouts, tracking`

**Promotional text** :
Tired of subscriptions? Here, everything you need to train is free: a custom program, guided workouts, full tracking. No account and no ads.

**Keywords** :
`strength,gym,workout,lifting,bodybuilding,fitness,program,dumbbell,barbell,training,exercise,planner`

**Description** :

Tired of fitness apps that charge you every month? Carrure builds a strength program around you and guides you through every workout. Everything you need to train is free, with no time limit: no subscription, no account, no ads.

A PROGRAM THAT FITS YOU
Four questions, all skippable: your goal, your level, your equipment, your week. The program only uses what you have (gym, home, a pull-up bar, or nothing at all). Every exercise can be swapped, added or removed.

EVERY SET, GUIDED
The load to aim for based on your last session, a rest timer that starts by itself, the plates to load on the bar, and clear instructions for each of the 153 exercises.

ALL YOUR PROGRESS
Your full history, a chart per exercise, your records, your body weight. None of it is limited or locked.

YOUR BODY GETS A SAY
A map of which muscles are ready and which are recovering, a lighter session on rough days, your calorie and protein targets, a week of menus and the shopping list.

FREE AND PAID, SPELLED OUT
Free for good: program, guided and free workouts, timer, suggested loads, exercises, history, charts, records, recovery, daily check-in, nutrition, backup and export.
There is a single optional purchase: the Carrure Pass, paid once, for five comfort extras (the whole catalogue animated, app colours, muscle balance, record forecast, focus on one muscle). The Pass screen never opens by itself and closes with one tap.

YOUR DATA STAYS WITH YOU
Everything is stored on your iPhone. You can export or erase your data at any time.

Carrure is not a medical device: loads, recovery times and nutrition targets are estimates.

## L'achat intégré

| Champ | Valeur |
| --- | --- |
| Type | Non consommable |
| Nom de référence | Pass Carrure |
| Identifiant du produit | `com.padelup.carrure.pass` |
| Prix | 0,99 € (palier équivalent dans les autres pays) |
| Nom affiché (fr / en) | Pass Carrure / Carrure Pass |
| Description (fr, 45 max) | Couleurs, équilibre, projection, accent |
| Description (en, 45 max) | Colours, balance, forecast, muscle focus |
| Capture pour la vérification | l'écran du Pass (`store/iap-review.png`) |

## Notes pour la vérification

- Aucun compte ni identifiant : l'app s'utilise dès l'ouverture. Les quatre questions du départ peuvent toutes être passées.
- Tout le contenu d'entraînement est gratuit. Le seul achat est le Pass (non consommable), accessible depuis
  Réglages (icône en haut à droite de l'écran Aujourd'hui), ligne « Pass Carrure », ou depuis Progrès, « Analyses du Pass ».
- « Restaurer mes achats » se trouve sur l'écran du Pass.
- L'app ne collecte aucune donnée et ne se connecte à aucun serveur.
- Avec `"duo": true` : l'app suit toutes les positions de l'iPhone Duo (fermé, ouvert en deux pages, posé à moitié
  plié pendant une séance, fermé et couché), avec les mêmes commandes partout et rien d'interactif sur la pliure.

## Captures d'écran

Six affiches 1290 × 2796 (iPhone 6,7 et 6,9 pouces) par langue, dans `store/fr/` et `store/en/`, faites à partir de
la vraie app : les trois zéros (abonnement, compte, pub), les séances guidées, le suivi, la récupération,
la fiche d'un exercice, le programme. Aucune ne cite de prix : Apple n'en veut pas dans les captures.
`npm run store:shots` les refait.

Six affiches 2007 × 2853 (iPhone Duo, l'écran intérieur) par langue, dans `store/fr/duo/` et `store/en/duo/` :
les trois zéros sur deux pages, le tableau d'affichage quand l'appareil est posé à moitié plié, la séance
sur deux pages, le suivi, la fiche d'un exercice, l'app fermée et ouverte. `npm run store:duo` les refait.
Ce sont elles qui valent à la fiche la mention « iPhone Duo ». Elles ne sont déposées, avec le paragraphe
« Sur iPhone Duo » de la description et la ligne correspondante des notes pour Apple, que si
`store/release.json` dit `"duo": true` : à n'allumer qu'avec un build qui contient l'adaptation au Duo, sur
une version encore modifiable. Sur le site d'App Store Connect, cocher alors « optimisé pour iPhone Duo » et
« prend en charge toutes les positions de l'appareil » si ces cases sont proposées. Le nom de l'app ne cite
pas l'appareil : Apple l'a refusé ailleurs.

Le film (`film/out/carrure-film.mp4`,
1920 × 1080) sert pour le site et les réseaux ; un aperçu App Store demande un format portrait, à refaire au besoin.
