# Somewho

Chat texte entre adultes de pays différents, à 2, 3 ou 4 : avant chaque discussion on voit la fiche de l'autre (prénom ou pseudo, pays, centres d'intérêt) et on choisit de discuter ou de passer. Pas de compte, pas d'historique. Et, à côté, des lettres : on écrit à un inconnu, on reçoit la lettre de quelqu'un d'autre.

- `app/` — application Expo (iOS, Android, web), React Native + TypeScript.
- `server/` — serveur de mise en relation, Node.js + WebSocket ; les lettres sont une API HTTP (`/v1`) sur une base SQLite (`node:sqlite`, Node 22.13 ou plus).
- `store/` — fiche App Store : textes, captures d'écran, marche à suivre (`store/README.md`).

## Lancer en local

```bash
# 1. Serveur (port 8787)
cd server && npm install && npm start

# 2. App
cd app && npm install            # télécharge aussi la police Satoshi
cp .env.example .env.local        # adresse du serveur
npx expo start                    # puis « i », « a » ou « w »
```

Sur un vrai téléphone, remplacer `localhost` dans `.env.local` par l'adresse IP de la machine qui fait tourner le serveur.

## Tests

```bash
cd server && npm test             # mise en relation, filtres, signalements, bannissement, lettres
cd app && npm run typecheck
```

### Charge

`server/tools/load.js` simule des milliers de personnes qui se comportent comme l'app (fiche, recherche, réponse aux propositions, un message toutes les quelques secondes, départ au bout d'une minute ou deux) et mesure le délai entre l'envoi et la réception d'un message. Il se lance contre un serveur à part, jamais contre la production : voir l'en-tête du fichier.

Mesuré sur une machine de développement (un cœur pour le serveur) : 19 500 personnes en même temps, 3 000 messages par seconde, 95 % des messages remis en 1 ms, 20 % d'un cœur et moins de 400 Mo de mémoire ; même résultat quand elles arrivent toutes en quatre secondes. Le test n'est pas allé plus haut (limite de fichiers ouverts de la machine), d'où `MAX_CONNECTIONS` à 20 000. `/health` indique les connexions ouvertes, ce plafond et la limite de fichiers du système (`sockets`).

Le serveur garde les files d'attente et les discussions en mémoire : il tourne en un seul exemplaire. Deux exemplaires ne se verraient pas l'un l'autre.

## Fonctionnement

1. Au premier lancement, après les règles, chacun remplit sa **fiche** : un prénom ou pseudo (2 à 16 caractères, passé par les mêmes filtres que les messages) et un à trois centres d'intérêt parmi douze. Elle reste sur le téléphone et se modifie depuis l'accueil.
2. L'app ouvre un WebSocket sur `/ws` et s'annonce avec un identifiant d'appareil créé par l'app et sa fiche (protocole 4 ; sans fiche valable, le serveur refuse la recherche).
3. La personne choisit un salon d'attente (« Monde », ouvert à tous, ou celui de la langue de son app, réservé aux personnes dont l'app est dans cette langue : le serveur refuse le salon d'une autre langue) et la taille de la discussion (2, 3 ou 4). Le serveur la place dans la file d'attente de ce salon et de cette taille.
4. Dès qu'assez de personnes compatibles attendent, le serveur leur envoie une **proposition** : la fiche de chacun (nom, pays, centres d'intérêt), avec « Discuter » et « Passer ». Personne ne peut écrire à ce stade. La discussion ne s'ouvre que si tout le monde accepte, dans les 30 secondes (90 si l'app est en arrière-plan : une notification prévient). Si quelqu'un passe, les autres retournent en tête de file et ces deux personnes ne sont plus proposées l'une à l'autre pendant 30 minutes ; qui ne répond pas sort de la file. On peut signaler ou bloquer quelqu'un dès sa fiche.
5. Les messages sont relayés par le serveur aux autres membres du salon, sans être enregistrés. Chacun apparaît sous le nom de sa fiche.
6. « Passer », pendant une discussion, la fait quitter et relance une recherche. Un groupe continue tant qu'il reste au moins deux personnes.

### Quitter l'app sans perdre la discussion

Le serveur garde la place d'une personne quand sa connexion disparaît : 10 minutes si son app est passée en arrière-plan ou peut recevoir des notifications, 45 secondes pour une simple coupure réseau. Passé ce délai, elle quitte la discussion.

- **Sur iPhone**, l'app prévient le serveur en passant en arrière-plan et ferme sa connexion. Chaque message reçu pendant l'absence part en notification (service d'Apple). Au retour, l'app se reconnecte et reçoit exactement ce qu'elle a manqué ; si elle a été fermée entre-temps, elle reçoit la discussion entière (les 40 derniers messages).
- Les autres voient « est sorti de l'app » au bout de quelques secondes d'absence.
- Quelqu'un qui attend dans la file avec les notifications actives peut être mis en relation pendant son absence : il est prévenu que la discussion commence.
- **Sans clé de notification** (`APNS_KEY` vide), la place est gardée de la même façon mais personne n'est prévenu, et l'app ne l'annonce pas.
- Sur le web et sur Android il n'y a pas de notifications pour l'instant.

### Lettres

Deuxième façon de rencontrer quelqu'un, depuis le bouton « Lettres » de l'accueil (`app/src/letters`, `server/src/letters`).

1. Une lettre (20 à 300 caractères) est remise à **une seule** personne, de préférence dans la même langue ; au bout de 6 heures d'attente, à n'importe qui. Elle ne voit que le texte et le pays.
2. Qui écrit une lettre en reçoit une : la prochaine écrite par quelqu'un d'autre. La personne qui reçoit peut répondre **une fois**, puis la lettre est close.
3. **Partage** : chacun peut partager sa propre lettre ; une lettre reçue n'est proposée au partage que si son auteur a coché « Elle peut être partagée » en l'écrivant (`shareable` en base). Une réponse n'est jamais proposée. Sur iPhone le partage est une image 1080 × 1920 (`ShareCard`), sur le web le texte seul.
4. Les lettres sont **enregistrées** (contrairement aux messages du chat) dans `DATA_DIR/letters.db` et supprimées au bout de 90 jours. « Effacer mes lettres » supprime tout de suite tout ce qu'une personne a écrit, y compris chez ses lecteurs.
5. Modération propre aux lettres : liens, coordonnées et noms de réseaux refusés ; un texte qui évoque une détresse (`server/care.txt`) n'est pas envoyé et l'app propose une ligne d'écoute ; trois signalements en 30 jours suspendent l'écriture 30 jours ; une personne bannie du chat ne peut pas écrire non plus. Page `/moderation/letters?key=…`.
6. Une notification annonce une lettre ou une réponse (même clé Apple que le chat). L'adresse de notification est gardée en base pour cela.

Si `node:sqlite` n'est pas disponible, le serveur démarre sans les lettres (`/v1` répond 503) et le chat n'est pas touché.

### Modération

- **Signalement** : fait quitter la discussion (dans un groupe, on choisit qui signaler), empêche les deux personnes d'être remises en relation pendant un an, et enregistre les derniers messages et le nom de la fiche signalée dans `DATA_DIR/reports.jsonl` (effacés au bout de 90 jours). Trois signalements par des personnes différentes en 24 h entraînent un bannissement de 24 h.
- **Blocage** : le même écran (« Signaler ou bloquer ») permet de bloquer sans signaler. En tête-à-tête la discussion se termine ; dans un groupe, les messages de la personne bloquée disparaissent de l'écran et aucun des deux ne voit plus ceux de l'autre. Dans les lettres, « Bloquer cette personne » retire la lettre de la boîte. Un blocage n'expire pas, ne transmet rien à la modération et empêche toute nouvelle mise en relation, en discussion comme par lettre.
- **Contact dans l'app** : « Aide et contact » (écran des règles, accueil, écran de signalement, menu des lettres) affiche l'adresse `CONTACT_EMAIL`, que l'app lit sur `/about`.
- **Filtres** : liens refusés, termes de `server/blocklist.txt` refusés (liste en français et en anglais : elle ne couvre pas les autres langues de l'app), 1000 caractères maximum, débit limité.
- **Règles** : écran d'acceptation (18+) au premier lancement, pages `/legal` et `/support` servies par le serveur dans les 14 langues de l'app (`server/src/pages`, un fichier par langue sur le modèle de `en.js`).
- **Modération** : la page `/moderation?key=…` (clé `ADMIN_KEY`) liste les signalements avec leurs messages, dit où en est chaque personne signalée, et propose deux boutons : « Bannir définitivement » (la personne est sortie de l'app sur-le-champ) et « Classer sans suite » (lève la suspension). `REPORT_ALERT_URL` reçoit une ligne par signalement, sans aucun message de la discussion, pour prévenir le modérateur sur son téléphone.

### Stickers

Seize dessins de l'app (un personnage « bulle »), envoyés d'un geste depuis le bouton à côté du champ de texte. Ils sont dessinés une fois en SVG dans `tools/stickers/art.mjs` ; `node tools/stickers/make.mjs` écrit ce que lisent l'app (`app/src/stickers/art.ts`, affiché avec react-native-svg) et le serveur (`server/src/stickers.js`). Ce sont des dessins du projet : ne pas y copier un autre jeu de stickers.

L'app envoie `{ t: 'sticker', s: '<nom>' }` ; le serveur n'accepte que les noms de sa liste et transmet un message ordinaire dont le texte est un emoji et dont `s` nomme le dessin. Une app d'avant les stickers affiche donc l'emoji, et les notifications comme les signalements n'ont rien de nouveau à connaître. Un sticker compte dans la même limite de débit qu'un message. Rien de la personne n'y est attaché : il n'y a rien à y filtrer.

### Messages vocaux

Un vocal est un enregistrement de 30 secondes au plus (`app/src/voice/`, `server/src/voice.js`).

- **Un choix des deux côtés** : personne ne reçoit ni n'envoie de vocal sans l'avoir activé dans son app (fenêtre « Messages vocaux », ouverte par le micro de la discussion ou depuis l'accueil, où on peut aussi les désactiver). Le serveur ne transmet un vocal qu'aux personnes de la discussion qui les ont activés ; les autres n'en voient rien. Quand quelqu'un veut en envoyer et que personne d'autre ne les a activés, les autres sont prévenus une fois par discussion et décident ; qui a déjà dit non n'est plus sollicité.
- **Rien ne se lit tout seul** : un vocal arrive comme un message qui nomme l'enregistrement ; l'app ne va chercher le son (`GET /voice/<nom>.m4a`) que quand la personne appuie.
- **Format** : AAC dans un fichier MP4 (téléphones, Chrome, Safari), 22 kHz mono à 32 kbit/s, soit environ 120 Ko pour 30 secondes ; Opus dans un fichier WebM depuis les navigateurs qui ne savent pas faire le premier (une app iPhone ne sait pas lire celui-là). Le serveur reconnaît le fichier à ses premiers octets et refuse tout le reste.
- **Conservation** : en mémoire seulement, sous un nom impossible à deviner, les 20 derniers par discussion (`VOICE_PER_CHAT`), dans la limite de `VOICE_MEMORY_MB` pour tout le serveur, et oubliés 10 minutes après la fin de la discussion. Seul un signalement écrit des vocaux sur disque (`<DATA_DIR>/voices/`), pour que le modérateur les écoute sur la page de modération ; ils sont supprimés avec le signalement.
- **Limites** : 4 vocaux d'affilée puis un toutes les 10 secondes, en plus de la limite des messages.
- **Ce que ça ne fait pas** : aucun filtre n'écoute les vocaux (ni liste de termes, ni détection d'âge, ni rappel de prudence). La protection tient au choix des deux côtés, à la durée, et au signalement.

À faire **au moment de sortir une version avec les vocaux**, pas avant (les fiches décrivent la version en ligne) : retirer « No photos, video or voice » des notes pour l'examen dans `store/listing.json` et y décrire les vocaux ; déclarer les données audio dans « Confidentialité de l'app » (App Store Connect) et dans « Sécurité des données » (console Play) ; revoir le questionnaire de classification du contenu de Google Play.

### Protection des mineurs

L'app est réservée aux adultes. Quatre protections, toutes côté serveur (`server/src/safety.js`, `moderation.js`), donc valables pour l'iPhone, Android et le web :

- **Âge déclaré** : une personne qui écrit avoir moins de 18 ans (« j'ai 15 ans », « I'm 16 », « tengo 14 años »… dans les 14 langues, ou un simple « 15 » en réponse à « quel âge ? ») est sortie de la discussion, son message n'est pas transmis et son appareil est exclu un an (`MINOR_BAN_DAYS`). Seul ce message est gardé pour le modérateur, qui peut lever l'exclusion si le serveur a mal compris. Ce qui est dit de façon détournée n'est pas reconnu : les signalements restent la protection principale. Les lettres ne passent pas par ce contrôle.
- **Signalement « mineur ou mise en danger »** : un seul suffit à suspendre la personne signalée tout de suite, jusqu'à la décision du modérateur, 72 h au plus (`MINOR_HOLD_HOURS`). Pour qu'on ne puisse pas vider l'app avec de faux signalements, chaque personne ne peut en déclencher que deux par 24 h (`MINOR_HOLDS_PER_REPORTER`) ; ses signalements suivants comptent comme des signalements ordinaires. L'alerte `REPORT_ALERT_URL` part alors en priorité urgente.
- **Décision du modérateur** : les boutons de la page `/moderation` ; ces signalements y sont encadrés en rouge.
- **Rappel de prudence** : quand quelqu'un cite une autre application (Snapchat, Instagram, Telegram, WhatsApp…), un identifiant « @… » ou un numéro de téléphone, le message passe, et les personnes qui le reçoivent voient une fois par discussion un rappel dans le fil (`notice` de code `safety`).

L'app affiche la raison d'une suspension (`why` du message `banned` : `reports`, `review`, `age`, `mod`). Une app plus ancienne ignore le rappel et affiche le texte de suspension habituel.

La page `/safety` (anglais et français) publie les normes contre l'exploitation sexuelle des enfants que Google Play demande, avec l'adresse `CONTACT_EMAIL` comme contact. Elle engage l'éditeur à signaler aux autorités ce dont il a connaissance : ce signalement se fait à la main, le serveur ne le fait pas.

### Langues

L'app suit la langue du téléphone parmi 14 (`app/src/locales`, un fichier par langue, tous sur le modèle de `fr.ts`) et retombe sur l'anglais. Les noms de pays viennent de `scripts/gen-countries.mjs`. Les notifications sont écrites dans la langue de la personne (`server/src/push.js`). En arabe le texte s'écrit de droite à gauche mais la disposition des écrans n'est pas inversée.

## Android

`.github/workflows/somewho-android.yml` compile l'APK depuis le projet Expo, l'installe sur un émulateur et parcourt l'app avec Maestro (`tools/android/flow.yaml`) pendant qu'un figurant (`tools/android/stranger.mjs`) attend sur le serveur : règles, fiche, proposition, discussion, écran de signalement. Captures et journaux sont publiés dans la branche `ci-somewho-android`. Sur Android comme sur le web, il n'y a pour l'instant ni notifications ni Somewho Plus (`notifications.ts`, `plus/purchases.ts`). Avec les secrets `ANDROID_KEYSTORE_BASE64` et `ANDROID_KEYSTORE_PASSWORD`, le fichier signé pour Google Play (AAB) est aussi produit.

## Configuration du serveur

| Variable | Rôle | Défaut |
|---|---|---|
| `PORT` | Port d'écoute | `8787` |
| `HASH_SALT` | Sel de hachage des identifiants ; à fixer en production pour que les bannissements survivent à un redémarrage | aléatoire |
| `DATA_DIR` | Dossier du journal des signalements, des blocages et des bannissements | `./data` |
| `REPORT_RETENTION_DAYS` | Durée de conservation des signalements ; la page `/legal` affiche ce chiffre | `90` |
| `REPORT_WEBHOOK_URL` | Webhook (Discord, Slack) qui reçoit chaque signalement, messages compris | — |
| `REPORT_ALERT_URL` | Adresse qui reçoit une ligne de texte par signalement, sans les messages (un sujet ntfy par exemple) | — |
| `ADMIN_KEY` | Clé de la page `/moderation` ; sans elle la page n'existe pas | — |
| `CONTACT_EMAIL` | Adresse affichée sur les pages `/legal` et `/support`, et dans l'app (« Aide et contact », via `/about`) | — |
| `ALLOW_LINKS` | `1` pour autoriser les liens | refusés |
| `REPORT_BAN_THRESHOLD`, `BAN_HOURS`, `BLOCK_HOURS` | Seuils de modération | `3`, `24`, `8760` |
| `VOICE_MAX_SECONDS`, `VOICE_MAX_KB`, `VOICE_PER_CHAT`, `VOICE_MEMORY_MB`, `VOICE_LINGER_MINUTES` | Messages vocaux : durée et taille maximales d'un vocal, nombre gardé par discussion, mémoire totale, délai d'oubli après la fin de la discussion | `30`, `300`, `20`, `128`, `10` |
| `MINOR_HOLD_HOURS`, `MINOR_HOLDS_PER_REPORTER`, `MINOR_BAN_DAYS` | Protection des mineurs : durée de la suspension en attente de décision, nombre de suspensions qu'une même personne peut déclencher par 24 h, durée d'exclusion après un âge déclaré inférieur à 18 ans | `72`, `2`, `365` |
| `MAX_CONNECTIONS`, `MAX_PER_IP` | Connexions simultanées acceptées en tout, et depuis une même adresse IP ; au-delà l'app affiche que le serveur est plein | `20000`, `20` |
| `LETTER_RETENTION_DAYS` | Durée de conservation des lettres ; la page `/legal` affiche ce chiffre | `90` |
| `LETTER_REPORT_BAN_THRESHOLD`, `LETTER_REPORT_WINDOW_DAYS`, `LETTER_BAN_DAYS` | Suspension de l'écriture de lettres après des signalements | `3`, `30`, `30` |
| `APNS_KEY` | Contenu de la clé de notifications Apple (fichier `.p8`, les retours à la ligne peuvent être écrits `\n`) | — (notifications coupées) |
| `APNS_KEY_ID`, `APNS_TEAM_ID` | Identifiant de cette clé et identifiant de l'équipe Apple | — |
| `APNS_TOPIC` | Identifiant de l'app | `com.padelup.somewho` |
| `AWAY_MINUTES`, `RECONNECT_SECONDS` | Durée pendant laquelle une place est gardée (app en arrière-plan, coupure réseau) | `10`, `45` |
| `PROPOSAL_SECONDS`, `PROPOSAL_AWAY_SECONDS` | Temps laissé pour répondre à une proposition (app ouverte, app en arrière-plan) | `30`, `90` |
| `PASS_MINUTES` | Durée pendant laquelle deux personnes ne sont plus proposées l'une à l'autre après un « Passer » | `30` |

La clé `.p8` se crée sur le compte développeur Apple (Certificates, Identifiers & Profiles → Keys, service « Apple Push Notifications service »). Elle ne va jamais dans le dépôt : uniquement dans les variables du serveur.

## Publier

- **Nom de l'app** : `app/app.json` (`name`) et `app/src/brand.ts`.
- **Identifiant** : `com.padelup.somewho` dans `app/app.json`.
- **TestFlight** : le workflow `.github/workflows/somewho-testflight.yml` compile l'app sur un Mac de GitHub. Sur `main`, il la signe et l'envoie sur TestFlight dès que la fiche `com.padelup.somewho` existe sur App Store Connect ; sur une branche `claude/**`, il vérifie seulement qu'elle compile.
- **App Store** : `store/README.md` et le workflow `.github/workflows/somewho-store.yml`, qui remplit le brouillon de la fiche sans jamais l'envoyer à Apple.
- **Web** : `EXPO_PUBLIC_SERVER_URL=https://… npm run build:web`, puis publier `app/dist/`.

Avant une mise en ligne publique : faire relire la page `/legal`, renseigner `CONTACT_EMAIL`, pouvoir lire les signalements (`ADMIN_KEY`, et `REPORT_ALERT_URL` ou `REPORT_WEBHOOK_URL` pour être prévenu) afin de les traiter sous 24 h (exigence d'Apple), et placer `DATA_DIR` sur un volume persistant.
