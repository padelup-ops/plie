# PouchPact (nom de travail)

Appli iOS pour réduire puis arrêter les sachets de nicotine, côté **argent** et **duo** : chaque sachet non pris
fait tomber de la vraie monnaie dans un porte-monnaie transparent, jusqu'à un objectif d'achat précis.
Marché visé : États-Unis (interface en anglais). Tout reste sur l'iPhone, aucun compte, aucune donnée collectée.

> Outil d'auto-suivi. Ne donne pas d'avis médical et ne remplace pas un professionnel de santé.
> Aucune promesse d'arrêt, aucune « timeline de guérison ». Aucune marque de sachets dans le nom ni dans l'appli.

## Changer le nom ou l'identifiant

Deux lignes dans `project.yml`, et rien d'autre :

```yaml
APP_DISPLAY_NAME: PouchPact
APP_BUNDLE_ID: com.padelup.pouchpact
```

Le nom affiché dans l'appli (`Brand.name`), l'identifiant du widget (`….widget`), le groupe de trousseau partagé
(`ÉQUIPE.….shared`), `tools/setup.py` et le workflow TestFlight en découlent. Les dossiers et la cible Xcode gardent
le nom de travail.

## Ce que contient le prototype

| Écran | Fichier |
|---|---|
| Installation en 5 écrans (sachets par jour, prix de la boîte, objectif, arrêt net ou réduction) | `PouchPact/OnboardingView.swift` |
| Accueil : porte-monnaie, argent mis de côté en direct, jauge de l'objectif, SOS, écart en un toucher | `PouchPact/HomeView.swift`, `Stage.swift` |
| SOS envie : 60 secondes de respiration guidée et rappel de l'objectif | `PouchPact/SOSView.swift` |
| Pacte : semaine, chiffres, plan de réduction sur 4 semaines modifiable | `PouchPact/PactView.swift` |
| Objectif (et objectif suivant une fois atteint) | `PouchPact/GoalView.swift` |
| Duo **en maquette** : code d'invitation, partenaire simulé | `PouchPact/DuoView.swift` |
| Abonnement **en maquette** : 9,99 $/mois, 39,99 $/an, essai 7 jours, rien n'est facturé | `PouchPact/PaywallView.swift` |
| Widgets écran d'accueil (petit, moyen) et écran verrouillé (rond, rectangle, ligne) | `PouchPactWidget/`, `Shared/WidgetViews.swift` |

Le cœur ne dépend que de Foundation et s'essaie sans iPhone :

- `Shared/Pact.swift` : l'argent (`dépense par jour × jours écoulés − sachets pris × prix d'un sachet`), le plan,
  les séries, l'historique. Un écart retire le prix d'un sachet et fait repartir la série ; le reste demeure.
- `PouchPact/Physics.swift` : les pièces qui roulent au fond du porte-monnaie.
- `PouchPact/Scene.swift` : les billets en liasse, la fermeture éclair qui s'ouvre pour laisser entrer ou sortir l'argent.
- `PouchPact/Shaders.metal` : le dessin (porte-monnaie, fermeture éclair, billets et pièces stylisés : aucun portrait,
  sceau ni texte de vrais billets).

```sh
cd pouchpact
swiftc -O -swift-version 5 -o /tmp/essais Shared/Pact.swift PouchPact/Physics.swift PouchPact/Scene.swift Tests/main.swift && /tmp/essais
node tools/apercu.mjs scene.json image.png     # aperçu du shader sans Mac (Chromium)
python3 tools/icon.py                          # régénère l'icône
```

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
- Duo en temps réel : décision technique à prendre (CloudKit partagé, sans serveur à payer, ou un petit serveur).
- Rappels (notifications), partage de l'historique, objectifs enchaînés, widgets premium.
