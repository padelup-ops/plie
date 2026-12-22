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

1. TestFlight : ajoute-toi comme testeur interne, installe l'app, joue une partie en Solo et
   une partie à deux téléphones.
2. Fiche de l'app (textes ci-dessous), captures d'écran **6,9 pouces** (1320 × 2868) obligatoires.
3. Confidentialité de l'app → voir plus bas. URL de la politique :
   `https://web-production-39cec913.up.railway.app/privacy.html` (elle donne l'adresse de contact).
   URL d'assistance : `https://web-production-39cec913.up.railway.app/site/#questions` ;
   URL marketing : `https://web-production-39cec913.up.railway.app/site/`.
4. Classification par âge : questionnaire Apple — violence « de dessin animé ou fantastique :
   peu fréquente/légère », rien d'autre.
5. **Soumettre pour vérification.** Apple répond en général sous 24 à 48 h.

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

| Champ | Français | English |
|---|---|---|
| Nom | Lumen Clash | Lumen Clash |
| Sous-titre (30 car.) | Laser game en réalité augmentée | AR laser tag with friends |
| Catégorie | Jeux → Action | Games → Action |
| Mots-clés | laser,tag,réalité augmentée,AR,amis,soirée,multijoueur,blaster,duel,pliable | laser,tag,augmented reality,AR,friends,party,multiplayer,blaster,duel,foldable |

**Description (FR)**

Ton téléphone devient un blaster. Vise tes amis à travers la caméra, tire, esquive.

• Solo : des vagues de drones envahissent ta pièce. Jouable seul, même sans réseau.
• À plusieurs : de 2 à 12 joueurs, chacun pour soi, en équipes ou en coopération.
  Un code de 4 lettres ou un QR code suffit pour rejoindre.
• Huit blasters : Pulse, Gerbe, Aiguille, Lance, Arc, Écho, Vortex, Nova.
• Une carrière : 12 rangs, un contrat du jour, tes records.
• Chaque joueur fait scanner sa tenue : le jeu sait qui est touché.
• Écran pliable : déplié, l'écran se partage entre la visée et une console tactique ;
  posé sur une table, le téléphone devient une Balise qui défend une zone.
• Gratuit, sans compte et sans publicité : le solo, le duel à 2 et trois blasters.
  Le Pass Arène (achat unique, sans abonnement) ouvre les parties de 3 à 12 joueurs, tous les
  modes et tous les blasters. Seul l'hôte en a besoin : ses invités jouent avec tout.
• Les images de la caméra ne quittent jamais ton téléphone.

Joue dans un espace dégagé et regarde où tu marches.

**Description (EN)**

Your phone is the blaster. Aim at your friends through the camera, fire, dodge.

• Solo: waves of drones invade your room. Playable alone, even offline.
• Multiplayer: 2 to 12 players, free-for-all, teams or co-op. Join with a 4-letter code
  or a QR code.
• Eight blasters: Pulse, Scatter, Needle, Lance, Arc, Echo, Vortex, Nova.
• A career: 12 ranks, a daily contract, your records.
• Each player scans their outfit so the game knows who was hit.
• Foldables: unfolded, the screen splits between the sight and a tactical console;
  laid on a table, the phone becomes a Sentinel defending an area.
• Free, no account, no ads: solo, 2-player duels and three blasters. The Arena Pass (one-time
  purchase, no subscription) opens 3-12 player matches, every mode and every blaster. Only the
  host needs it: guests play with everything.
• Camera images never leave your phone.

Play in a clear space and watch where you walk.

## Point d'attention pour la vérification

Apple refuse les apps qui ne sont qu'un site web emballé (règle 4.2). Ici le contenu est
embarqué, l'app utilise la caméra et les capteurs et fonctionne hors ligne, ce qui la place
du bon côté de la règle — mais la décision appartient à Apple et ne peut pas être garantie.

## iPad

L'application est universelle (iPhone + iPad, `TARGETED_DEVICE_FAMILY = "1,2"`). Sur tablette, la mise en page
à deux panneaux (vue caméra d'un côté, commandes de l'autre) s'active d'elle-même et les textes parlent de
« tablette ». Conséquence pour la fiche : App Store Connect demande aussi des captures iPad 13 pouces
(2064 × 2752 ou 2048 × 2732) en plus des captures iPhone 6,9 pouces.

## Achat intégré : Pass Arène

| Champ | Valeur |
|---|---|
| Type | Non consommable (achat unique) |
| Identifiant du produit | `com.padelup.lumenclash.pass` |
| Nom affiché | Pass Arène / Arena Pass |
| Prix | 4,99 € (France), équivalents ailleurs |
| Partage familial | Activé |

L'outil `tools/iap.py` (lancé par le workflow « Lumen Clash - préparation ») crée le produit, ses
textes dans six langues, son prix et sa disponibilité, et envoie la capture demandée par la vérification.
Il ne soumet rien.

À faire à la main sur App Store Connect, parce que l'API ne le permet pas ou que cela t'engage :

1. **Contrat « Apps payantes »** (Accords, fiscalité et opérations bancaires) : il doit être signé et
   les coordonnées bancaires et fiscales renseignées. Sans lui, le produit ne se charge pas dans l'app,
   même en test, et le bouton d'achat n'apparaît pas.
2. **Premier achat intégré** : Apple demande de le joindre à une version de l'app. Sur la page de la
   version, section « Achats intégrés et abonnements », ajoute le Pass Arène avant de soumettre.
3. **Essai** : dans TestFlight, les achats sont gratuits (bac à sable). Vérifie l'achat, la
   restauration, puis un remboursement simulé.

Le serveur n'a besoin d'aucune clé pour vérifier un achat : il contrôle la signature d'Apple.

