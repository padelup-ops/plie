# Serveur de production : routes attendues par l'app (carte, match OSM, météo)

`0001-clubs-osm-meteo.patch` s'applique sur le dépôt du backend de production (padelup-backend-forked), à partir de
`main` (commit 2d042f6) :

```
git checkout -b feature/clubs-osm-meteo main
git am /chemin/vers/0001-clubs-osm-meteo.patch
python manage.py test app        # 60 tests, tous passent
```

Il ajoute :

| Route | Rôle |
|---|---|
| `POST /api/clubs/from-osm/` | « Créer un match ici » sur la fiche d'un club OpenStreetMap. Le serveur relit le lieu chez OSM (Overpass, sans clé) et crée le club (201), ou renvoie celui qu'il connaît déjà (200). Utilisateur connecté, 20 demandes par minute au plus. |
| `GET /api/weather/?lat=&lon=` | Météo de jeu des fiches club : prévisions heure par heure de MET Norway, gardées 3 h par position. Ouverte sans connexion, 60 demandes par minute et par adresse IP au plus. |

La migration `0026_clubs_osm_weather` ajoute `Club.source`, `Club.osm_id` et la table `WeatherForecast`. Elle passe
toute seule au déploiement (`migrate` dans le Procfile). Les clubs saisis à la main ne sont pas touchés.

## Avant de déployer

1. **Conditions de MET Norway** (https://api.met.no/doc/TermsOfService) : elles doivent être lues et acceptées par un
   responsable de PadelUp. Le service est gratuit, même pour une app payante ou avec publicité. Les points à respecter
   sont déjà dans le code : pas d'appel direct depuis l'app, cache d'au moins 3 h, arrêt sur un refus, mention
   « MET Norway » sous le bloc météo.
2. **Variable `MET_USER_AGENT`** : le nom de l'app et un contact de l'équipe, par exemple
   `PadelUp/1.0.7 support@<domaine de PadelUp>`. Sans elle, le serveur envoie `PadelUp/1.0 (+https://padel-up.io)`.

## Tant que ce n'est pas déployé

L'app ne casse pas : elle masque le bouton « Créer un match ici » si la route manque (réponse 404), et le bloc météo ne
s'affiche pas.

## Si la production passe un jour sur le backend de plie

Le backend de plie a déjà ces champs et cette table, avec d'autres migrations (`0023_opendata_security_bot`,
`0027_weather_forecast`). Il faudra alors marquer les siennes comme déjà faites (`migrate --fake`) pour ces deux
changements, au lieu de les rejouer.
