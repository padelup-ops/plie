# Publier Lumen Clash sur l'App Store

Le projet Xcode est dans `ios/` (Capacitor 8, Swift Package Manager, iOS 15 minimum).
Le jeu y est **embarqué** : l'app démarre sans réseau, le Solo est jouable hors ligne,
et seules les parties à plusieurs contactent le serveur indiqué dans `app.config.json`.

> État : le projet a été généré et configuré sous Linux. **Il n'a encore jamais été lancé
> sur un iPhone.** Prévoir une première passe de mise au point.

## La chaîne de build (dépôt plie)

Comme les autres apps du dépôt, tout passe par GitHub Actions, avec les secrets Apple déjà
en place (`ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_PRIVATE_KEY`, `APPLE_TEAM_ID`, `BUNDLE_ID`).

| Workflow | Rôle |
| --- | --- |
| **Lumen Clash - préparation** (`lumen-setup.yml`) | Crée l'identifiant `com.padelup.lumenclash` dans le compte développeur, dit si la fiche existe, crée le groupe de testeurs internes. Rapport : branche `ci-lumen-setup`. |
| **Lumen Clash - TestFlight** (`lumen-testflight.yml`) | Sur une branche `claude/**` : vérifie que l'app compile. Sur `main` : signe et envoie à TestFlight si la fiche existe. Journaux : branche `ci-lumen-logs`. |

Une seule étape ne peut pas être automatisée (l'API d'Apple ne le permet pas) : **créer la
fiche de l'app**. Sur App Store Connect : **Apps → + → Nouvelle app**, plateforme iOS, nom
`Lumen Clash`, langue principale Français, identifiant de lot `com.padelup.lumenclash`
(proposé dans la liste une fois la préparation passée), SKU `lumenclash-001`.

L'adresse du serveur de parties embarquée dans l'app est celle de `lumen/app.config.json` ;
la variable de dépôt `LUMEN_SERVER_URL` la remplace si elle est définie.

Sur un Mac : `npm install && npm run app:build && npm run app:open`, puis choisir l'équipe
dans **App → Signing & Capabilities**.

## De TestFlight à la production

Tout ce qu'Apple accepte par son API est fait par `tools/release.py` (workflow « Lumen Clash - fiche et
envoi », rapport dans la branche `ci-lumen-release`). L'outil est relançable sans risque : chaque étape
regarde d'abord ce qui existe.

1. TestFlight : installe l'app, joue une partie en Solo et une partie à deux téléphones.
2. La fiche : catégories (Jeux → Action, Famille), app gratuite, classification par âge (violence
   « de dessin animé ou fantastique » et armes : peu fréquent/léger, rien d'autre), droits sur le
   contenu, disponibilité dans tous les pays, textes, adresses, copyright, contact et notes pour la
   vérification, captures d'écran. Adresses :
   `https://web-production-39cec913.up.railway.app/privacy.html` (politique, avec l'adresse de contact),
   `…/site/#questions` (assistance), `…/site/` (marketing).
3. Les captures d'écran viennent de `store/shots` ; `node tools/shots/shots.mjs` les refait : le vrai
   jeu, piloté dans un navigateur devant une pièce dessinée (aucune photo, aucune personne).
   iPhone 6,7 pouces (1290 × 2796) et iPad 13 pouces (2048 × 2732), quatre par langue.
4. **Confidentialité de l'app : à remplir à la main** dans App Store Connect (Apple ne l'ouvre pas à
   l'API) → voir plus bas.
5. L'envoi : dans `store/release.json`, `"build"` (numéro du build, vide = le plus récent validé) et
   `"submit": true`. `"release": "manual"` : après l'accord d'Apple, l'app n'est publiée que quand tu
   appuies sur « Publier cette version » ; `"auto"` la publie dès l'accord. `"withdraw": true` retire
   l'app de la file de vérification. Apple répond en général sous 24 à 48 h.

### Notes pour l'équipe de vérification (champ « Notes »)

> Lumen Clash is an AR laser-tag game. No account is needed. Solo mode works on a single
> device: tap SOLO, allow camera and motion, move the phone to aim, hold FIRE.
> Multiplayer needs two devices: tap CREATE on one, enter the 4-letter code on the other.
> The camera feed is processed on device and never recorded or uploaded.
> In-app purchase: "Arena Pass" (non-consumable). Free tier = solo, 2-player duels, blasters
> Pulse and Scatter. To see the paywall: on the home screen tap a blaster tagged PASS, then the
> yellow "Unlock" bar. The Pass unlocks all blasters, 3-12 player matches and the Teams, Co-op
> and Sentinel modes. "Restore purchases" is on the same sheet.

### Confidentialité (« App Privacy »)

Le jeu n'a ni compte, ni publicité, ni outil de mesure. Les images restent sur l'appareil.
En partie à plusieurs, le serveur reçoit le pseudo, les événements de jeu et de courtes
signatures de couleur des tenues (22 nombres au plus chacune) ; il les garde en mémoire le temps
de la partie, sans les enregistrer. Pour le Pass Arène, il reçoit la preuve d'achat signée par
Apple, la vérifie et la garde en mémoire une heure au plus. Au sens d'Apple, des données traitées en temps réel et non conservées ne sont pas
« collectées » : la réponse cohérente est **« Données non collectées »**. Relis la définition
d'Apple au moment de répondre, c'est toi qui engages ta responsabilité sur cette déclaration.

### Textes de la fiche

Dix langues, quinze déclinaisons locales : français (France, Canada), anglais (États-Unis, Royaume-Uni,
Australie, Canada), espagnol (Espagne, Mexique), allemand, russe, arabe, japonais, chinois simplifié,
chinois traditionnel, coréen. Un fichier par langue dans `tools/fiche/` (nom, sous-titre, texte
promotionnel, mots-clés, description) ; `python tools/listing.py` vérifie les longueurs imposées par
Apple. Le nom est « Lumen Clash » partout ; le genre n'apparaît que dans le sous-titre.

Ces textes n'ont pas été relus par des personnes dont c'est la langue maternelle.

En Chine continentale, un jeu n'est distribué qu'avec un numéro d'agrément (版号) : sans lui, Apple ne
publie pas le jeu là-bas. Le chinois simplifié sert donc les lecteurs hors de Chine continentale, le
chinois traditionnel Taïwan, Hong Kong et Macao.

## Point d'attention pour la vérification

Apple refuse les apps qui ne sont qu'un site web emballé (règle 4.2). Ici le contenu est
embarqué, l'app utilise la caméra et les capteurs et fonctionne hors ligne, ce qui la place
du bon côté de la règle — mais la décision appartient à Apple et ne peut pas être garantie.

## iPad

L'application est universelle (iPhone + iPad, `TARGETED_DEVICE_FAMILY = "1,2"`). Sur tablette, la mise en page
à deux panneaux (vue caméra d'un côté, commandes de l'autre) s'active d'elle-même et les textes parlent de
« tablette ». Conséquence pour la fiche : App Store Connect demande aussi des captures iPad 13 pouces
(2064 × 2752 ou 2048 × 2732) en plus des captures iPhone 6,9 pouces.

## Apple Watch

L'app de la montre (`com.padelup.lumenclash.watchkitapp`) voyage dans celle de l'iPhone : rien à créer de plus dans
App Store Connect, l'identifiant est enregistré par `tools/setup.py` et la signature se fait avec celle de l'app.

- **TestFlight** : dès qu'un build la contient, elle s'installe depuis l'app Watch de l'iPhone (« Apps disponibles »).
- **Fiche App Store** : une version dont le build contient l'app de la montre demande des **captures d'écran Apple Watch**.
  La compilation des branches en produit sur le simulateur (dossier `montre/` de la branche `ci-lumen-logs`, 416 × 496
  pour la grande montre). Trois d'entre elles sont dans `store/shots/watch-<n>.png` ; `tools/release.py` les dépose
  dans chaque langue (type `APP_WATCH_SERIES_10`).
- La version 1.0 a d'abord été envoyée avec le build 6 (sans la montre), puis retirée et renvoyée avec le **build 14**,
  qui contient la montre, les nouveaux sons, la musique et le contre la montre. Les notes pour l'équipe de vérification
  expliquent comment essayer l'app de la montre.
- La **version 1.0 (build 14) a été approuvée et mise en vente** le 22 décembre 2026, avec le Pass Arène.
- **Mise à jour 1.0.1** : la zone de jeu « devant moi » en solo et le tir à la tête qui élimine d'un coup, après les
  premiers retours de joueurs sur de vrais iPhone. Envoyée une première fois avec le build 18 (zone seule), puis retirée
  et renvoyée le 23 décembre 2026 avec le **build 20** (les deux correctifs), avec sortie automatique dès l'accord
  d'Apple (`"release": "auto"` dans `store/release.json` ; `"manual"` pour garder la main sur le bouton « Publier »).
- Tant qu'une version attend la vérification, on peut y remplacer le build sans changer de numéro : fusionner vers
  `main` (nouveau build), lancer le workflow avec « withdraw », puis avec le nouveau build et « submit ».
- Ouvrir une mise à jour : changer `MARKETING_VERSION` dans le projet Xcode (app iPhone **et** app de la montre),
  mettre le même numéro dans `store/release.json` (`"version"`), écrire le texte « Nouveautés » dans
  `tools/listing.py`, fusionner vers `main` pour produire le build, puis lancer le workflow avec ce build et « submit ».
  `tools/release.py` crée la version chez Apple si elle n'existe pas ; les captures de la version précédente sont reprises.
- `STATUS=1` (champ « status » du workflow) lit où en sont la version, la vérification et les builds, sans rien modifier.

## Achat intégré : Pass Arène

| Champ | Valeur |
|---|---|
| Type | Non consommable (achat unique) |
| Identifiant du produit | `com.padelup.lumenclash.pass` |
| Nom affiché | Pass Arène / Arena Pass |
| Prix | 4,99 € (France), équivalents ailleurs |
| Partage familial | Activé |

L'outil `tools/iap.py` (lancé par le workflow « Lumen Clash - préparation ») crée le produit, ses
textes dans chaque langue de la fiche, son prix et sa disponibilité, et envoie la capture demandée par la vérification.
Il ne soumet rien.

À faire à la main sur App Store Connect, parce que l'API ne le permet pas ou que cela t'engage :

1. **Contrat « Apps payantes »** (Accords, fiscalité et opérations bancaires) : il doit être signé et
   les coordonnées bancaires et fiscales renseignées. Sans lui, le produit ne se charge pas dans l'app,
   même en test, et le bouton d'achat n'apparaît pas.
2. **Premier achat intégré** : Apple demande de le joindre à une version de l'app. `tools/release.py`
   le joint à l'envoi de la première version ; rien à faire à la main.
3. **Essai** : dans TestFlight, les achats sont gratuits (bac à sable). Vérifie l'achat, la
   restauration, puis un remboursement simulé.

Le serveur n'a besoin d'aucune clé pour vérifier un achat : il contrôle la signature d'Apple.

