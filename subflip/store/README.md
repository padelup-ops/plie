# Fiches des stores

Ce qui se fait à la main, dans l'ordre, et les textes à coller. Les deux fiches se créent une seule fois.

## App Store (iPhone)

### 1. Les identifiants

Créés par le workflow `Subflip - préparation` (il se lance tout seul quand `tools/setup.py` change sur une branche
`claude/**`, ou à la main depuis l'onglet Actions) : `com.padelup.subflip` pour l'app et
`com.padelup.subflip.widget` pour son widget d'écran d'accueil. Son rapport, dans la branche `ci-subflip-setup`,
dit pour chacun `identifiant créé` ou `identifiant déjà là`, puis `FICHE  à créer sur App Store Connect` ou
`FICHE  ok`. Le widget n'a pas de fiche à lui : il voyage dans l'app.

### 2. La fiche — à créer dès que l'identifiant existe

App Store Connect → Apps → « + » → Nouvelle app :

| Champ | Valeur |
|---|---|
| Plateforme | iOS |
| Nom | `Subflip` (s'il est pris : `Subflip: Subscription Calendar`) |
| Langue principale | Anglais (États-Unis) |
| Identifiant de lot | `com.padelup.subflip` (proposé dans la liste une fois l'identifiant créé) |
| SKU | `subflip-001` |
| Accès utilisateur | Accès complet |

Rien d'autre n'est nécessaire pour envoyer un build sur TestFlight : ni capacité, ni capture d'écran. L'achat
intégré se prépare à part (point 4) ; tant qu'il n'existe pas, l'app fonctionne mais son bouton « Débloquer »
répond que la boutique est injoignable.
Le nom affiché peut changer plus tard ; l'identifiant de lot et le SKU sont définitifs.

État : la fiche existe (nom `Subflip`, anglais des États-Unis, SKU `subflip-001`, identifiant Apple `6852589381`).
Le rapport de `Subflip - préparation` dit `FICHE  ok 6852589381` et le groupe « Subflip interne » est créé.

### 3. TestFlight

Le workflow `Subflip - TestFlight` envoie un build à chaque changement de l'app sur `main`, dès que la fiche existe
(sans fiche, il signe l'app mais n'envoie rien). Pour envoyer le build d'une autre branche, le lancer à la main
avec `send = testflight`. Le build apparaît dans TestFlight après 15 à 30 minutes ; le rapport de
`Subflip - préparation` (à relancer à la main) dit quels builds Apple a reçus et où en est leur traitement.
Le groupe « Subflip interne » reçoit tous les builds. Il reste à y ajouter les testeurs (App Store Connect →
TestFlight → Subflip interne → « + »), qui doivent être membres de l'équipe App Store Connect.

L'app déclare ne pas utiliser de chiffrement soumis à déclaration (`ITSAppUsesNonExemptEncryption`), donc
aucune question n'est posée à chaque build.

### 4. L'achat intégré « Subflip Pro »

Un achat unique (non consommable), pas un abonnement : il lève la limite de 5 abonnements de la version gratuite
et débloque les widgets de l'écran d'accueil. Les rappels de paiement sont gratuits.

| Champ | Valeur |
|---|---|
| Identifiant du produit | `com.padelup.subflip.pro` (définitif : l'app le demande sous ce nom) |
| Type | Non consommable |
| Nom de référence | `Subflip Pro` |
| Prix | 4,99 € en France, équivalents ailleurs |
| Partage familial | Non |
| Nom affiché / description | `Subflip Pro` / `Unlimited subscriptions and widgets.` — `Abonnements illimités et widgets.` |
| Capture pour la vérification | `store/iap-review.png` (la feuille de Subflip Pro, faite par `test/shots_test.dart`, puis aplatie : voir plus bas) |

Le produit existe chez Apple depuis le 27 décembre 2026, complet et prêt à être soumis (`READY_TO_SUBMIT`) :
textes en anglais et en français, 4,99 € en France, 175 pays, capture acceptée.

Le workflow `Subflip - achat intégré` s'en charge (`tools/iap.py`) :

- à chaque changement de l'outil ou de la capture, il **regarde seulement** : son rapport (branche
  `ci-subflip-iap`) dit ce qui existe chez Apple et ce qu'il resterait à faire ;
- lancé à la main avec `mode = create`, il crée ce qui manque — le produit en brouillon, ses textes, son prix,
  ses pays, sa capture — et ne soumet rien. Le champ `price` change le prix (`3.99`, `5.99`…) ; vide, un prix
  déjà fixé est gardé.

Le produit part à la vérification d'Apple avec la première version de l'app : au moment de soumettre la
version, l'ajouter dans la section « Achats intégrés et abonnements » de la page de la version.
Sur TestFlight, l'achat se fait sans rien payer (compte de test) dès que le produit existe.

Pour changer la limite de la version gratuite : `Pro.freeLimit` dans `lib/pro.dart`.

La capture ne doit garder aucune couche de transparence : Apple la refuse, et l'outil s'arrête avant de l'envoyer.
L'image que fait le test en a une ; après l'avoir refaite, l'aplatir :

```sh
python3 -c "from PIL import Image; p = 'subflip/store/iap-review.png'; Image.open(p).convert('RGB').save(p, optimize=True)"
```

### 5. Avant la mise en vente

| Champ | Anglais (États-Unis) | Français |
|---|---|---|
| Sous-titre (30) | Subscriptions on one calendar | Vos abonnements, un calendrier |
| Texte promotionnel (170) | See what's due next and what's left to pay this month. | Voyez ce qui arrive et ce qu'il reste à payer ce mois-ci. |
| Mots-clés (100) | tracker,recurring,bills,budget,renewal,payment,manager,monthly,expenses,spending,money,finance,cost | abonnement,suivi,prélèvement,factures,budget,renouvellement,paiement,mensuel,dépenses,argent,finance |

- Catégorie : Finance ; catégorie secondaire : Productivité.
- Prix : gratuit, avec un achat intégré (« Subflip Pro », point 4).
- Classification par âge : 4+ (aucun contenu sensible).
- Confidentialité de l'app : « Données non collectées ». Les rappels sont des notifications posées par l'app sur
  le téléphone, les widgets lisent une fiche qui ne quitte pas le téléphone, et l'achat passe par Apple : l'app
  n'envoie rien nulle part.
- Icône de la fiche : `store/icon-1024.png` (elle est aussi dans l'app, App Store Connect la reprend du build).
- Adresses à saisir dans la fiche (le site de `subflip/site`, en ligne) : politique de confidentialité
  `https://subflip.netlify.app/privacy.html`, assistance `https://subflip.netlify.app/support.html`,
  site de l'app `https://subflip.netlify.app`.
- Il faudra des captures d'écran : `flutter run --dart-define=DEMO=true` montre l'app avec les abonnements de
  l'exemple.

Description, en anglais :

```
Subflip puts every subscription you pay for on one calendar.

Flip through a spiral-bound calendar and see, day by day, when each payment lands. The icon of the service marks its billing day, a green check shows what has already been paid, and the amount at the top tells you what is left to pay this month.

• One glance: what's left this month, what's due next month, what you paid last month
• Upcoming payments listed by date, price or name
• Payment reminders: a notification the same day, the day before, 3 days or a week before, at the time you choose
• 140+ services ready to pick, or type any name
• Weekly, monthly, quarterly, half-yearly and yearly billing
• Average cost per month and per year
• Your currency, and weeks starting on Monday or Sunday
• English and French

Subflip is free for up to 5 subscriptions, reminders included. Subflip Pro is a one-time purchase, not a subscription: it removes the limit and adds Home Screen widgets that show what's left to pay this month and your next payments.

Private by design: no account, no sign-up, nothing leaves your phone.

Names and logos belong to their owners and only help you recognise your subscriptions. Subflip is not affiliated with any of these services.
```

Description, en français :

```
Subflip réunit tous vos abonnements sur un seul calendrier.

Tournez les pages d'un calendrier à spirale et voyez, jour après jour, quand tombe chaque prélèvement. L'icône du service marque son jour, une coche verte signale ce qui est déjà payé, et le montant en haut indique ce qu'il vous reste à payer ce mois-ci.

• En un coup d'œil : ce qu'il reste ce mois-ci, ce qui arrive le mois prochain, ce que vous avez payé le mois dernier
• Les paiements à venir, triés par date, par prix ou par nom
• Rappels de paiement : une notification le jour même, la veille, 3 jours ou une semaine avant, à l'heure choisie
• Plus de 140 services prêts à choisir, ou n'importe quel nom
• Prélèvements à la semaine, au mois, au trimestre, au semestre ou à l'année
• Coût moyen par mois et par an
• Votre devise, et la semaine qui commence le lundi ou le dimanche
• En français et en anglais

Subflip est gratuit jusqu'à 5 abonnements, rappels compris. Subflip Pro est un achat unique, pas un abonnement : il lève la limite et ajoute des widgets d'écran d'accueil qui montrent ce qu'il reste à payer ce mois-ci et vos prochains paiements.

Confidentiel par construction : pas de compte, pas d'inscription, rien ne quitte votre téléphone.

Les noms et logos appartiennent à leurs propriétaires et servent seulement à reconnaître vos abonnements. Subflip n'est affilié à aucun de ces services.
```

**Logos des services.** L'app montre les logos de services connus pour que chacun reconnaisse ses abonnements.
Apple peut demander à l'examen de justifier ou de retirer des logos de marques : dans ce cas, `NOTICE.md` explique
comment passer un service (ou tous) en simples lettres, sans toucher au reste de l'app.

## Google Play (Android)

### 1. Le fichier

Le workflow `Subflip - Android` compile l'app à chaque changement sur une branche `claude/**` et garde avec le run :

- `subflip-android-apk` : l'APK, à installer directement sur un téléphone pour essayer ;
- `subflip-android-aab` : le fichier pour Google Play, signé avec la clé d'envoi du dépôt (secrets
  `ANDROID_KEYSTORE_BASE64` et `ANDROID_KEYSTORE_PASSWORD`, alias `upload`) quand elle existe.

### 2. La fiche — à créer quand le premier fichier signé est prêt

Console Play → Créer une application :

| Champ | Valeur |
|---|---|
| Nom de l'application | `Subflip` |
| Langue par défaut | Anglais (États-Unis) |
| Application ou jeu | Application |
| Gratuite ou payante | Gratuite |

Google ne demande pas l'identifiant à la création : il est lu dans le premier fichier déposé
(`com.padelup.subflip`) et devient alors définitif.

### 3. Le premier fichier, à la main

Google refuse que le tout premier fichier d'une app arrive par son API. Dans la console : Tests → Tests internes →
Créer une release → déposer le fichier `.aab` téléchargé depuis le run → enregistrer. C'est à ce moment que Google
enregistre la clé d'envoi de l'app.

### 4. Ensuite, par le workflow

Une fois le premier fichier déposé, et le compte de service du dépôt (secret `PLAY_SERVICE_ACCOUNT_JSON`) autorisé
sur l'app (console Play → Utilisateurs et autorisations), lancer `Subflip - Android` à la main avec `play = upload` :
le fichier part sur la piste de test interne, à l'état brouillon tant que l'app n'a jamais été publiée.
Avec `play = check` (par défaut), le workflow vérifie seulement l'accès et écrit l'état dans `play.txt`
(branche `ci-subflip-android`).

### 5. L'achat intégré « Subflip Pro »

Le produit se crée à la main dans la console, une fois le premier fichier déposé (point 3 : la console attend
un fichier qui contient la bibliothèque de paiement, ce qui est le cas de celui-ci) et un profil de paiement de
marchand ouvert sur le compte.
Console Play → Monétiser → Produits → Produits ponctuels → Créer un produit :

| Champ | Valeur |
|---|---|
| ID du produit | `com.padelup.subflip.pro` (définitif : l'app le demande sous ce nom) |
| Nom | `Subflip Pro` |
| Description | `Unlimited subscriptions and widgets.` / `Abonnements illimités et widgets.` |
| Prix | 4,99 € ; Google propose les équivalents dans les autres pays |

Puis « Activer ». Les testeurs de la piste de test interne achètent sans rien payer s'ils sont inscrits comme
testeurs de licence (console Play → Paramètres → Tests de licence).

### 6. Avant la mise en ligne

- Description courte (80) : `Your subscriptions on one calendar: what's due next, what's left this month.` /
  `Vos abonnements sur un calendrier : ce qui arrive, ce qu'il reste à payer.`
- Description complète : celle de l'App Store, ci-dessus.
- Catégorie : Finance. Icône : `store/play-icon-512.png`. Il faut aussi une bannière 1024 × 500 et des captures.
- Sécurité des données : aucune donnée collectée ni partagée. Pas de publicité. L'app contient un achat
  intégré (à cocher dans le questionnaire de contenu).
- Adresse de politique de confidentialité : la même que pour l'App Store.
- Si le compte Play est un compte personnel créé après novembre 2023, Google impose un test fermé avec
  12 testeurs pendant 14 jours avant d'ouvrir la production : autant créer la fiche tôt.
