# Somewho : la fiche App Store

Tout ce qui sert à préparer la sortie sur l'App Store. L'envoi à la vérification d'Apple ne part que sur demande : workflow « Somewho - fiche App Store » lancé à la main avec `mode = submit` et le numéro du build (il ouvre aussi la vente dans tous les pays sauf la Chine continentale si aucun pays n'est choisi), ou à la main sur App Store Connect.

| Fichier | Rôle |
| --- | --- |
| `listing.json` | Textes de la fiche dans 15 langues de l'App Store (nom, sous-titre, texte promotionnel, description, mots-clés, liens), catégories, prix, notes pour la vérification |
| `shots/` | Captures d'écran : `iphone-<langue>-<1..5>.jpg` (1290 × 2796) et `ipad-<langue>-<1..5>.jpg` (2048 × 2732) |
| `shots.json` | Titres des captures et répliques des discussions mises en scène, par langue |
| `make-shots.js` | Refait les captures à partir de la vraie app (version web) et d'un serveur local |
| `../tools/store.py` | Remplit le brouillon sur App Store Connect (workflow « Somewho - fiche App Store ») |

## Remplir le brouillon

Un push sur la branche de travail qui touche ce dossier lance le workflow en mode `apply` : il remplit ce qui est vide et laisse tel quel tout ce qui a été saisi à la main sur App Store Connect. Depuis l'onglet Actions, on peut le lancer en `check` (lecture seule) ou avec `force = 1` pour remplacer aussi les textes saisis à la main. Le rapport est publié dans la branche `ci-somewho-store`.

Le script reprend les coordonnées du contact et le titulaire du copyright d'une autre app du compte : rien de personnel n'est écrit dans ce dépôt public.

## Ce qui reste à faire à la main

1. **Confidentialité de l'app** (App Store Connect > Confidentialité de l'app). L'API d'Apple ne permet pas de le remplir. Réponses qui correspondent à ce que fait le serveur :
   - Collecte de données : **oui**.
   - **Contenu utilisateur > E-mails ou messages texte** : les messages d'une discussion signalée sont conservés 90 jours pour la modération. Usage : fonctionnement de l'app. Lié à l'identité : non. Suivi : non.
   - **Identifiants > Identifiant de l'appareil** : identifiant aléatoire créé par l'app et adresse de notification, gardés sous forme brouillée. Usage : fonctionnement de l'app. Lié à l'identité : non. Suivi : non.
   - **Position > Position approximative** : le pays, déduit de l'adresse IP. Usage : fonctionnement de l'app. Lié à l'identité : non. Suivi : non.
   - Rien d'autre : pas de publicité, pas d'outil de mesure, pas de compte.
2. **Pays de vente** (Tarifs et disponibilité) : choisis en mode submit si rien ne l'était (tous les pays sauf la Chine continentale) ; à modifier à la main au besoin.
3. **Relire** la fiche, les notes pour la vérification et les pages `/legal` et `/support`.
4. **Envoyer à la vérification.**

## Avant d'envoyer

- `CONTACT_EMAIL` doit être renseigné sur le serveur : les pages `/legal` et `/support` l'affichent, et Apple exige des coordonnées publiées pour une app de discussion entre inconnus.
- Les signalements doivent arriver à quelqu'un : la page `/moderation` (`ADMIN_KEY`), une alerte (`REPORT_ALERT_URL` ou `REPORT_WEBHOOK_URL`), et `DATA_DIR` sur un volume persistant. La fiche et la page de règles promettent un examen sous 24 heures.
- `HASH_SALT` doit être fixé, sinon les blocages et les bannissements ne survivent pas à un redémarrage.
- Pendant la vérification, quelqu'un doit pouvoir répondre : Apple essaie l'app seul. Les notes expliquent comment ouvrir une seconde personne dans un navigateur.

## Refaire les captures

Voir l'en-tête de `make-shots.js`. Il faut Playwright et des polices pour toutes les écritures (Noto CJK, arabe, devanagari).

## Langues

L'app est écrite en 14 langues (`app/src/locales`) : français, anglais, espagnol, portugais, allemand, italien, russe, arabe, hindi, chinois simplifié, japonais, coréen, indonésien, turc. Les pages `/legal` et `/support` existent dans les mêmes 14 langues. Les traductions n'ont pas été relues par des personnes dont c'est la langue maternelle.
