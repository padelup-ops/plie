# PouchPact (nom de travail)

Appli iOS pour réduire puis arrêter les sachets de nicotine, côté **argent** et **duo** : chaque sachet non pris
fait tomber de la vraie monnaie dans un porte-monnaie transparent, jusqu'à un objectif d'achat précis.
Marché visé : États-Unis (interface en anglais). Le suivi reste sur l'iPhone, aucun compte, aucune donnée collectée ;
seul le duo, si on s'en sert, passe par iCloud, entre les deux partenaires.

> Outil d'auto-suivi. Ne donne pas d'avis médical et ne remplace pas un professionnel de santé.
> Aucune promesse d'arrêt, aucune « timeline de guérison ». Aucune marque de sachets dans le nom ni dans l'appli.

## Changer le nom ou l'identifiant

Deux lignes dans `project.yml`, et rien d'autre :

```yaml
APP_DISPLAY_NAME: PouchPact
APP_BUNDLE_ID: com.padelup.pouchpact
```

Le nom affiché dans l'appli (`Brand.name`), l'identifiant du widget (`….widget`), le groupe de trousseau partagé
(`ÉQUIPE.….shared`), le conteneur iCloud du duo (`iCloud.…`), `tools/setup.py` et le workflow TestFlight en
découlent. Changer l'identifiant demande de refaire une fois les étapes « iCloud » plus bas. Les dossiers et la cible Xcode gardent
le nom de travail.

## Ce que contient le prototype

| Écran | Fichier |
|---|---|
| Installation en 5 écrans (sachets par jour, prix de la boîte, objectif, arrêt net ou réduction) | `PouchPact/OnboardingView.swift` |
| Accueil : porte-monnaie, argent mis de côté en direct, jauge de l'objectif, SOS, écart en un toucher | `PouchPact/HomeView.swift`, `Stage.swift` |
| SOS envie : 60 secondes de respiration guidée et rappel de l'objectif | `PouchPact/SOSView.swift` |
| Pacte : semaine, chiffres, plan de réduction sur 4 semaines modifiable | `PouchPact/PactView.swift` |
| Objectif (et objectif suivant une fois atteint) | `PouchPact/GoalView.swift` |
| Duo **en temps réel** par iCloud : lien d'invitation, série et argent de chacun en direct, encouragement | `PouchPact/DuoView.swift`, `DuoEngine.swift`, `DuoCloud.swift`, `Shared/Duo.swift` |
| Abonnement **en maquette** : 9,99 $/mois, 39,99 $/an, essai 7 jours, rien n'est facturé | `PouchPact/PaywallView.swift` |
| Widgets écran d'accueil (petit, moyen) et écran verrouillé (rond, rectangle, ligne) | `PouchPactWidget/`, `Shared/WidgetViews.swift` |

Le cœur ne dépend que de Foundation et s'essaie sans iPhone :

- `Shared/Pact.swift` : l'argent (`dépense par jour × jours écoulés − sachets pris × prix d'un sachet`), le plan,
  les séries, l'historique. Un écart retire le prix d'un sachet et fait repartir la série ; le reste demeure.
- `Shared/Duo.swift` : la fiche que chaque partenaire publie, ce qui s'annonce quand celle de l'autre arrive
  (un encouragement, un écart, une arrivée, un départ), le lien d'invitation retrouvé dans un texte collé.
- `PouchPact/Physics.swift` : les pièces qui roulent au fond du porte-monnaie.
- `PouchPact/Scene.swift` : les billets en liasse, la fermeture éclair qui s'ouvre pour laisser entrer ou sortir l'argent.
- `PouchPact/Shaders.metal` : le dessin (porte-monnaie, fermeture éclair, billets et pièces stylisés : aucun portrait,
  sceau ni texte de vrais billets).

```sh
cd pouchpact
swiftc -O -swift-version 5 -o /tmp/essais Shared/Pact.swift Shared/Duo.swift PouchPact/Physics.swift PouchPact/Scene.swift Tests/main.swift && /tmp/essais
node tools/apercu.mjs scene.json image.png     # aperçu du shader sans Mac (Chromium)
python3 tools/icon.py                          # régénère l'icône
```

## Le duo par iCloud

Pas de serveur, pas de compte à créer : le duo se sert du compte iCloud déjà présent sur l'iPhone (CloudKit).

- **Inviter** : l'hôte crée une zone dans sa base iCloud *privée* et la partage par un lien (`CKShare`, ouvert à qui a
  le lien). Il envoie ce lien à une personne.
- **Rejoindre** : le partenaire touche le lien (l'appli s'ouvre) ou le colle dans l'écran du duo. La zone apparaît
  dans sa base iCloud *partagée*.
- **En direct** : chacun écrit sa fiche (`Member` nommé `host` ou `guest`, un seul champ texte `state`) et lit celle
  de l'autre. L'appli relit iCloud toutes les 20 secondes quand elle est à l'écran, toutes les 5 sur l'écran du duo,
  et iCloud la réveille par une notification silencieuse dès que l'autre écrit. Un encouragement ou un écart du
  partenaire s'annonce par un bandeau, ou par une notification quand l'appli est fermée.
- **Vie privée** : les deux bases sont privées. L'éditeur de l'appli ne peut pas les lire : rien n'est collecté.
- Un sachet déclaré ne part chez le partenaire qu'une fois le délai d'annulation passé (8 secondes).

### À faire une fois côté Apple (à la main, l'API d'Apple ne le permet pas)

1. **Créer le conteneur iCloud** : portail développeur › Certificates, Identifiers & Profiles › Identifiers ›
   menu en haut à droite « iCloud Containers » › « + » › identifiant `iCloud.com.padelup.pouchpact`.
2. **Le rattacher à l'appli** : Identifiers › App IDs › `com.padelup.pouchpact` › iCloud › « Configure » (ou
   « Edit ») › cocher `iCloud.com.padelup.pouchpact` › Save.
3. **Déclarer la fiche et la déployer** : CloudKit Console (icloud.developer.apple.com) › ce conteneur › Schema ›
   Record Types › « + » › nom `Member` › ajouter un champ `state` de type `String` › Save ; puis
   « Deploy Schema Changes… » pour l'envoyer en production (TestFlight et l'App Store lisent la production).

Tant que 1 et 2 ne sont pas faits, la signature avec iCloud est refusée : le workflow TestFlight signe alors sans
iCloud et envoie quand même le build, où l'écran du duo dit qu'il n'est pas encore activé (`droits.txt` dans la
branche `ci-pouchpact-logs` dit « Duo par iCloud dans ce build : oui / non »). Tant que 3 n'est pas fait, créer une
invitation affiche « Duo isn't switched on for this version yet » avec le message d'iCloud en petit.

Sur le simulateur il n'y a ni droits iCloud ni compte : les captures d'écran utilisent un partenaire d'exemple
(`DemoDuo`).

## Compiler sans Mac

- **`PouchPact - captures`** (`.github/workflows/pouchpact-shots.yml`) : à chaque envoi sur une branche `claude/**`,
  essais du cœur, compilation pour le simulateur, captures des écrans listés dans `ci.txt` (branche
  `ci-pouchpact-shots`), puis compilation pour un vrai iPhone. Ne signe rien.
- **`PouchPact - TestFlight`** (`.github/workflows/pouchpact-testflight.yml`) : à chaque envoi sur `main`, ou lancé à
  la main (depuis `main` ou une branche `claude/**`), archive, signe et envoie sur TestFlight avec les secrets du
  dépôt (`ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY`, `APPLE_TEAM_ID`). Aucun secret dans le code.
  La fiche de l'appli doit d'abord être créée à la main sur App Store Connect (nom et identifiant ci-dessus) :
  tant qu'elle n'existe pas, le build est signé mais pas envoyé.

## Étapes suivantes (hors prototype)

- StoreKit 2 pour l'abonnement (produits, essai, restauration, conditions).
- Duo : l'essayer à deux sur de vrais iPhone (rien de CloudKit ne tourne sur le simulateur), puis le partenaire
  dans un widget, plusieurs duos pour l'abonnement.
- Rappels (notifications locales), partage de l'historique, objectifs enchaînés, widgets premium.
