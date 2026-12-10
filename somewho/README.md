# Somewho

Chat texte anonyme avec des personnes tirées au hasard, à 2, 3 ou 4 : pas de compte, pas de nom, pas d'historique.

- `app/` — application Expo (iOS, Android, web), React Native + TypeScript.
- `server/` — serveur de mise en relation, Node.js + WebSocket.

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
cd server && npm test             # mise en relation, filtres, signalements, bannissement
cd app && npm run typecheck
```

## Fonctionnement

1. L'app ouvre un WebSocket sur `/ws` et s'annonce avec un identifiant d'appareil aléatoire.
2. La personne choisit la taille de la discussion (2, 3 ou 4). Le serveur la place dans la file d'attente de cette taille et ouvre un salon dès qu'assez de personnes compatibles attendent.
3. Les messages sont relayés par le serveur aux autres membres du salon, sans être enregistrés. Dans un groupe, chacun porte un numéro (« Inconnu 2 ») visible de tous.
4. « Passer » fait quitter le salon et relance une recherche. Un groupe continue tant qu'il reste au moins deux personnes.

### Modération

- **Signalement** : fait quitter la discussion (dans un groupe, on choisit qui signaler), empêche les deux personnes d'être remises en relation, et enregistre les derniers messages dans `DATA_DIR/reports.jsonl`. Trois signalements par des personnes différentes en 24 h entraînent un bannissement de 24 h.
- **Filtres** : liens refusés, termes de `server/blocklist.txt` refusés, 1000 caractères maximum, débit limité.
- **Règles** : écran d'acceptation (18+) au premier lancement, page `/legal` servie par le serveur.

## Configuration du serveur

| Variable | Rôle | Défaut |
|---|---|---|
| `PORT` | Port d'écoute | `8787` |
| `HASH_SALT` | Sel de hachage des identifiants ; à fixer en production pour que les bannissements survivent à un redémarrage | aléatoire |
| `DATA_DIR` | Dossier du journal des signalements | `./data` |
| `REPORT_WEBHOOK_URL` | Webhook (Discord, Slack) qui reçoit chaque signalement | — |
| `CONTACT_EMAIL` | Adresse affichée sur la page `/legal` | — |
| `ALLOW_LINKS` | `1` pour autoriser les liens | refusés |
| `REPORT_BAN_THRESHOLD`, `BAN_HOURS`, `BLOCK_HOURS` | Seuils de modération | `3`, `24`, `72` |
| `MAX_CONNECTIONS`, `MAX_PER_IP` | Limites de connexions | `5000`, `6` |

## Publier

- **Nom de l'app** : `app/app.json` (`name`) et `app/src/brand.ts`.
- **Identifiant** : `com.padelup.somewho` dans `app/app.json`.
- **TestFlight** : le workflow `.github/workflows/somewho-testflight.yml` compile l'app sur un Mac de GitHub. Sur `main`, il la signe et l'envoie sur TestFlight dès que la fiche `com.padelup.somewho` existe sur App Store Connect ; sur une branche `claude/**`, il vérifie seulement qu'elle compile.
- **Web** : `EXPO_PUBLIC_SERVER_URL=https://… npm run build:web`, puis publier `app/dist/`.

Avant une mise en ligne publique : faire relire la page `/legal`, renseigner `CONTACT_EMAIL`, brancher `REPORT_WEBHOOK_URL` pour traiter les signalements sous 24 h (exigence d'Apple), et placer `DATA_DIR` sur un volume persistant.
