# Somewho : la fiche App Store

Tout ce qui sert à préparer la sortie sur l'App Store. L'envoi à la vérification d'Apple ne part que sur demande : workflow « Somewho - fiche App Store » lancé à la main avec `mode = submit` et le numéro du build (il ouvre aussi la vente dans tous les pays sauf la Chine continentale si aucun pays n'est choisi), ou à la main sur App Store Connect.

| Fichier | Rôle |
| --- | --- |
| `listing.json` | Textes de la fiche dans 15 langues de l'App Store (nom, sous-titre, texte promotionnel, description, mots-clés, liens), catégories, prix, notes pour la vérification |
| `shots/` | Captures d'écran : `iphone-<langue>-<1..6>.jpg` (1290 × 2796) et `ipad-<langue>-<1..6>.jpg` (2048 × 2732) ; la deuxième montre la fiche de l'autre et le choix « Passer / Discuter », la troisième une lettre reçue |
| `shots.json` | Titres des captures, répliques des discussions et lettre mises en scène, par langue |
| `make-shots.js` | Refait les captures à partir de la vraie app (version web) et d'un serveur local |
| `play/` | Google Play : titre et descriptions courtes (`listing.json`), icône 512 px, bannière 1024 × 500 (`feature.js` la refait) ; les captures sont `shots/android-<langue>-<1..6>.jpg` (1290 × 2580, `DEVICES=android node store/make-shots.js`) |
| `purchases.json` | Les deux achats de Somewho Plus : abonnement mensuel et pass de 24 h (identifiants, prix dans le pays de référence, textes en 15 langues, notes pour la vérification) |
| `purchases/plus.png` | Capture de l'écran d'achat, montrée seulement à l'équipe de vérification d'Apple |
| `../tools/store.py` | Remplit le brouillon et crée les achats sur App Store Connect (workflow « Somewho - fiche App Store ») |

## Remplir le brouillon

Un push sur la branche de travail qui touche ce dossier lance le workflow en mode `apply` : il remplit ce qui est vide et laisse tel quel tout ce qui a été saisi à la main sur App Store Connect. Depuis l'onglet Actions, on peut le lancer en `check` (lecture seule) ou avec `force = 1` pour remplacer aussi les textes saisis à la main. Le rapport est publié dans la branche `ci-somewho-store`.

Le script reprend les coordonnées du contact et le titulaire du copyright d'une autre app du compte : rien de personnel n'est écrit dans ce dépôt public.

## Ce qui reste à faire à la main

1. **Confidentialité de l'app** (App Store Connect > Confidentialité de l'app). L'API d'Apple ne permet pas de le remplir. Réponses qui correspondent à ce que fait le serveur :
   - Collecte de données : **oui**.
   - **Contenu utilisateur > E-mails ou messages texte** : les messages d'une discussion signalée sont conservés 90 jours pour la modération, et les lettres sont enregistrées 90 jours pour être remises et lues. Usage : fonctionnement de l'app. Lié à l'identité : non. Suivi : non.
   - **Coordonnées > Nom** : le prénom ou pseudo de la fiche, montré aux personnes à qui l'on est proposé ; il n'est gardé par le serveur que le temps de la connexion, et avec un signalement (90 jours). Usage : fonctionnement de l'app. Lié à l'identité : non. Suivi : non.
   - **Autres données** : les centres d'intérêt de la fiche, dans les mêmes conditions. Usage : fonctionnement de l'app. Lié à l'identité : non. Suivi : non.
   - **Identifiants > Identifiant de l'appareil** : identifiant aléatoire créé par l'app et adresse de notification, gardés sous forme brouillée. Usage : fonctionnement de l'app. Lié à l'identité : non. Suivi : non.
   - **Position > Position approximative** : le pays, déduit de l'adresse IP. Usage : fonctionnement de l'app. Lié à l'identité : non. Suivi : non.
   - **Achats > Historique des achats** : la preuve d'achat de Somewho Plus est vérifiée par le serveur, sans être conservée. Usage : fonctionnement de l'app. Lié à l'identité : non. Suivi : non.
   - Rien d'autre : pas de publicité, pas d'outil de mesure, pas de compte.
2. **Pays de vente** (Tarifs et disponibilité) : choisis en mode submit si rien ne l'était (tous les pays sauf la Chine continentale) ; à modifier à la main au besoin.
3. **Contrat « Apps payantes »** (Accords, informations fiscales et bancaires) : il doit être actif, avec coordonnées bancaires et formulaires fiscaux. Sans lui, l'app ne peut afficher ni l'abonnement ni le pass, et Apple les refuse.
4. **Joindre les achats à la version** si le script n'y arrive pas (Apple demande parfois que le tout premier achat d'une app soit joint depuis le site) : page de la version > « Achats intégrés et abonnements » > cocher l'abonnement et le pass.
5. **Relire** la fiche, les notes pour la vérification et les pages `/legal` et `/support`.
6. **Envoyer à la vérification.**

Pour une mise à jour de l'app en ligne : changer `version` dans `app/app.json`, écrire le texte « Nouveautés » (`whatsNew` dans `listing.json`), envoyer le code sur `main` (nouveau build), puis lancer le workflow en mode `submit` avec ce build : il ouvre la nouvelle version sur la fiche.

Pour remplacer une version déjà envoyée (nouveau build avant l'accord d'Apple) : lancer le workflow en mode `withdraw`, qui la retire de la vérification, puis en mode `submit` avec le numéro du nouveau build.

## Somewho Plus

Le script crée, s'ils manquent : le groupe d'abonnements « Somewho Plus », l'abonnement `com.padelup.somewho.plus.monthly` et l'achat à l'unité `com.padelup.somewho.plus.pass24` (consommable, 24 h d'options), avec leurs textes, leurs pays, leur prix et la capture pour la vérification. Le prix est fixé à la création. Pour changer ensuite celui de l'abonnement : modifier `price` (et `priceTerritory`, le pays où ce prix est exact ; les autres pays reçoivent l'équivalent d'Apple) dans `purchases.json`, puis lancer le workflow en mode `price`. Le même mode pose l'offre de lancement décrite sous `intro` (ici le premier mois à prix réduit pour les nouveaux abonnés) ; l'app l'affiche sur le bouton d'abonnement aux personnes qui y ont droit. Celui du pass se change sur App Store Connect. En mode submit, les deux achats partent dans le même envoi que la version.

Côté serveur : `PLUS_BUNDLE_ID`, `PLUS_SUBSCRIPTIONS`, `PLUS_PASS` et `PLUS_PASS_HOURS` ont déjà les bonnes valeurs par défaut ; rien n'est à régler.

## Avant d'envoyer

- `CONTACT_EMAIL` doit être renseigné sur le serveur : les pages `/legal` et `/support` l'affichent, et Apple exige des coordonnées publiées pour une app de discussion entre inconnus.
- Les signalements doivent arriver à quelqu'un : la page `/moderation` (`ADMIN_KEY`), une alerte (`REPORT_ALERT_URL` ou `REPORT_WEBHOOK_URL`), et `DATA_DIR` sur un volume persistant. La fiche et la page de règles promettent un examen sous 24 heures.
- `HASH_SALT` doit être fixé, sinon les blocages et les bannissements ne survivent pas à un redémarrage.
- Pendant la vérification, quelqu'un doit pouvoir répondre : Apple essaie l'app seul. Les notes expliquent comment ouvrir une seconde personne dans un navigateur.

## Refaire les captures

Voir l'en-tête de `make-shots.js`. Il faut Playwright et des polices pour toutes les écritures (Noto CJK, arabe, devanagari).

## Langues

L'app est écrite en 14 langues (`app/src/locales`) : français, anglais, espagnol, portugais, allemand, italien, russe, arabe, hindi, chinois simplifié, japonais, coréen, indonésien, turc. Les pages `/legal` et `/support` existent dans les mêmes 14 langues. Les traductions n'ont pas été relues par des personnes dont c'est la langue maternelle.

## Google Play

`tools/play.py`, lancé par le workflow « Somewho - Android » (entrée `play` : `check`, `listing` ou `upload`), utilise le compte de service du secret `PLAY_SERVICE_ACCOUNT_JSON`. Il reprend les textes de la fiche App Store sans ce qui n'existe pas sur Android (notifications, Somewho Plus, conditions d'Apple). Google n'ouvre l'API qu'après la création de l'app dans la console et le dépôt à la main d'un premier fichier AAB ; les déclarations (classification du contenu, public visé, sécurité des données, sécurité des enfants) se remplissent dans la console.

### Normes de sécurité des enfants (console Play)

Google demande cette déclaration aux apps de réseau social. Réponses, appuyées sur ce que fait le serveur :

| Question | Réponse |
|---|---|
| Normes publiées (URL) | `https://<serveur>/safety?lang=en` |
| Moyen de signaler dans l'app | Oui : bouton « Signaler » de chaque discussion et de chaque carte, motif « Mineur ou mise en danger » |
| Traitement des contenus pédocriminels | Oui : texte seul (ni image ni lien), bannissement définitif, signalement aux autorités |
| Respect des lois sur la sécurité des enfants | Oui : à confirmer par l'éditeur, c'est lui qui signale aux autorités (PHAROS en France, NCMEC) |
| Contact sécurité des enfants | L'adresse `CONTACT_EMAIL`, celle affichée sur la page |
