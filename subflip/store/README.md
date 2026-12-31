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
Le groupe « Subflip interne » reçoit tous les builds, sans examen d'Apple. Pour y ajouter quelqu'un : App Store
Connect → TestFlight → Subflip interne → « + » (la personne doit être membre de l'équipe App Store Connect).
Chaque testeur installe l'app depuis l'app TestFlight de son iPhone.

État : le build `1.0.0 (7)`, envoyé à la main depuis une branche le 27 décembre 2026, est validé par Apple et
ouvert au groupe « Subflip interne », qui compte 18 testeurs.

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

Le produit part à la vérification d'Apple avec la première version de l'app : l'outil de mise en vente le joint
à la soumission (point 5).
Sur TestFlight, l'achat se fait sans rien payer (compte de test) dès que le produit existe.

Pour changer la limite de la version gratuite : `Pro.freeLimit` dans `lib/pro.dart`.

La capture ne doit garder aucune couche de transparence : Apple la refuse, et l'outil s'arrête avant de l'envoyer.
L'image que fait le test en a une ; après l'avoir refaite, l'aplatir :

```sh
python3 -c "from PIL import Image; p = 'subflip/store/iap-review.png'; Image.open(p).convert('RGB').save(p, optimize=True)"
```

### 5. La mise en vente

Le workflow `Subflip - mise en vente` (`tools/release.py`) remplit la fiche puis, à la fin, la soumet :

- à chaque changement de l'outil, des textes ou des captures, il **regarde seulement** : son rapport (branche
  `ci-subflip-release`) dit ce que la fiche contient chez Apple et ce qui manque ;
- lancé à la main avec `mode = prepare`, il remplit ce qu'il sait remplir, et ne soumet rien ;
- lancé à la main avec `mode = submit`, il fait de même, puis soumet la version à l'examen d'Apple, avec
  Subflip Pro, seulement s'il ne manque rien de ce qu'il peut voir. Le champ `build` choisit un build par son
  numéro ; vide, c'est le dernier qu'Apple a validé.
- lancé à la main avec `mode = withdraw`, il retire de l'examen la soumission en attente : la version se
  modifie de nouveau (un autre build, par exemple) et se resoumet avec `submit`.

État au 27 décembre 2026 : la version `1.0.0` est soumise à l'examen d'Apple avec le build `1.0.0 (9)` (celui qui
contient la présentation du premier lancement) et Subflip Pro. Une première soumission, avec le build 7, a été
retirée (`mode = withdraw`) pour changer de build.

Ce que l'outil remplit :

| Quoi | Valeur |
|---|---|
| Description, mots-clés, texte promotionnel, sous-titre | En anglais et en français, lus dans `store/listing/<langue>/` : `description.txt` (4000 caractères au plus), `keywords.txt` (100), `promo.txt` (170), `subtitle.txt` (30) |
| Adresses | Assistance `https://subflip.netlify.app/support.html`, site `https://subflip.netlify.app`, politique de confidentialité `https://subflip.netlify.app/privacy.html` (le site de `subflip/site`, en ligne) |
| Catégories | Finance, puis Productivité |
| Classification par âge | « Aucun » ou « non » à toutes les questions : 4 ans et plus |
| Prix | Gratuit, avec un achat intégré (« Subflip Pro », point 4) |
| Pays | Tous, et ceux qu'Apple ajoutera |
| Captures d’écran | Huit par langue, lues dans `store/screenshots/en/` et `store/screenshots/fr/` : 1290 × 2796, la taille de l'iPhone de 6,9 pouces, qu'Apple réduit pour les autres. Et dans leurs sous-dossiers : `ipad/` (2064 × 2752), `duo/` (2007 × 2853, elles valent à la fiche la mention « iPhone Duo ») et `watch/` (416 × 496, prises telles quelles sur le simulateur) |
| Build | Le dernier validé ; la version de la fiche prend son numéro (`1.0.0`) |
| Note pour l'équipe de vérification | Où trouver l'achat et les rappels (en tête de `tools/release.py`) ; écrite seulement si le champ est vide |

Ce qui reste à faire à la main, dans App Store Connect. L'outil ne le remplit jamais : cela engage la personne
qui publie l'app, ou donne ses coordonnées.

1. **Confidentialité de l'app** (page « Confidentialité de l'app ») : « Données non collectées », puis publier.
   Les rappels sont des notifications posées par l'app sur le téléphone, les widgets lisent une fiche qui ne
   quitte pas le téléphone, et l'achat passe par Apple : l'app n'envoie rien nulle part.
2. **Contact pour l'examen** (page de la version, « Informations utiles à la vérification ») : prénom, nom,
   téléphone, e-mail.
3. **Mention de copyright** (page de la version) : l'année, puis le nom du titulaire des droits.
4. **Déclaration sur les contenus de tiers** (Informations sur l'app → Droits sur le contenu) : l'app montre les
   logos de services connus (voir plus bas).
5. **Contrats** (Accords, informations fiscales et bancaires) : celui des apps payantes doit être signé pour
   vendre Subflip Pro.

Le rapport marque `À LA MAIN` les points qu'il peut voir (2, 3 et 4) tant qu'ils manquent ; Apple ne lui montre
pas les autres (1 et 5). Une fois tout fait : `mode = submit`.

**L'achat part avec la version.** Le premier achat d'une app ne peut être examiné qu'avec une version. L'outil
joint donc Subflip Pro à la soumission (Apple lui en donne une « version 1 » à soumettre : la ligne `ACHAT` du
rapport). Une app examinée sans son achat serait refusée, son bouton « Débloquer » ne répondant pas ; l'outil ne
soumet donc jamais l'une sans l'autre. Si Apple refuse d'y joindre l'achat, il retire ce qu'il avait joint, la
version redevient un brouillon, et il reste la voie manuelle : dans la page de la version, section « Achats
intégrés et abonnements », cocher « Subflip Pro », puis « Ajouter pour vérification ». Après une soumission, le
rapport donne l'état de Subflip Pro : s'il est resté `READY_TO_SUBMIT`, l'achat n'est pas parti.

Le rapport dit aussi comment la version sortira (`SORTIE après validation`) : `AFTER_APPROVAL`, toute seule dès
qu'Apple l'a validée ; `MANUAL`, quand on appuie sur le bouton de la page de la version.

**Captures d'écran.** Elles montrent l'app elle-même, avec les abonnements de l'exemple, dans un cadre de
téléphone et sous une phrase. Pour les refaire :

```sh
SHOTS_DIR=/tmp/ecrans SHOTS_RATIO=2.5 flutter test test/store_shots_test.dart --update-goldens
python3 tools/screens.py /tmp/ecrans                # App Store : store/screenshots/
SHOTS_DIR=/tmp/ecrans-play SHOTS_RATIO=2.4 flutter test test/store_shots_test.dart --update-goldens
python3 tools/screens.py --play /tmp/ecrans-play    # Google Play : store/play/
```

Le test rend les écrans, en anglais et en français, avec l'allure de l'iPhone et celle d'Android ; l'outil les
met en page. Les phrases sont en tête de `tools/screens.py`. La sixième image montre les widgets tels que les
dessinent le Mac de GitHub et le contrôle Android : `store/widgets/` en garde une copie, prise dans les branches
`ci-subflip-logs` (`widget/small.png`, `medium.png`, `small_fr.png`, `medium_fr.png`) et `ci-subflip-android`
(`widget/small.png`, `wide.png`, `small_fr.png`, `wide_fr.png`, rangées dans `store/widgets/android/`). Elle dit
« With Subflip Pro », parce qu'une image qui montre ce qui s'achète doit le dire. L'écran de Subflip Pro n'est
pas dans les captures : il affiche le prix de l'achat, et Apple ne veut pas de prix dans les images d'une fiche.

**Icône de la fiche.** `store/icon-1024.png` ; elle est aussi dans l'app, et App Store Connect la reprend du
build.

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
- Description complète : celle de l'App Store (`store/listing/en-US/description.txt` et
  `store/listing/fr-FR/description.txt`).
- Catégorie : Finance. Icône : `store/play-icon-512.png`.
- Images de la fiche, dans `store/play/` : la bannière (« image de présentation », 1024 × 500) `banner-en.png` et
  `banner-fr.png` ; sept captures de téléphone par langue, `en/` et `fr/` (1242 × 2208). Elles se refont avec
  `tools/screens.py --play` (voir plus haut, « Captures d'écran »).
- Sécurité des données : aucune donnée collectée ni partagée. Pas de publicité. L'app contient un achat
  intégré (à cocher dans le questionnaire de contenu).
- Adresse de politique de confidentialité : la même que pour l'App Store.
- Si le compte Play est un compte personnel créé après novembre 2023, Google impose un test fermé avec
  12 testeurs pendant 14 jours avant d'ouvrir la production : autant créer la fiche tôt.

## Envoyer une mise à jour

1. Augmenter la version dans `pubspec.yaml`, écrire les « Nouveautés » dans `listing/<langue>/whatsnew.txt`, envoyer le
   build sur TestFlight et l'essayer.
2. Attendre que la version précédente soit en vente : Apple n'examine qu'une version à la fois.
3. Lancer `Subflip - mise en vente` avec `mode = submit` : l'outil ouvre la nouvelle version au numéro du build, met les
   textes et les « Nouveautés », joint le build et soumet. `mode = check` dit d'abord ce qu'il ferait.
4. Avec la 1.1.0, publier tout le site avec `Clapet - site` : il montre la nouvelle app, et sa page de confidentialité
   dit ce que cette version ajoute. Il est déjà à jour ici.
