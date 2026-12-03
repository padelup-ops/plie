# Serveur de production : routes attendues par l'app (carte, match OSM, météo)

Les quatre patchs s'appliquent dans l'ordre sur le dépôt du backend de production (padelup-backend-forked), à partir
de `main` (commit 2d042f6) :

```
git checkout -b feature/clubs-osm-meteo main
git am /chemin/vers/0001-clubs-osm-meteo.patch /chemin/vers/0002-nettoyer-clubs.patch \
       /chemin/vers/0003-clubs-recensement-sirene.patch /chemin/vers/0004-google-places.patch
python manage.py test app        # 70 tests, tous passent
```

Il ajoute :

| Route | Rôle |
|---|---|
| `POST /api/clubs/from-osm/` | « Créer un match ici » sur la fiche d'un club OpenStreetMap. Le serveur relit le lieu chez OSM (Overpass, sans clé) et crée le club (201), ou renvoie celui qu'il connaît déjà (200). Utilisateur connecté, 20 demandes par minute au plus. |
| `GET /api/weather/?lat=&lon=` | Météo de jeu des fiches club : prévisions heure par heure de MET Norway, gardées 3 h par position. Ouverte sans connexion, 60 demandes par minute et par adresse IP au plus. |

La migration `0026_clubs_osm_weather` ajoute `Club.source`, `Club.osm_id` et la table `WeatherForecast`. Elle passe
toute seule au déploiement (`migrate` dans le Procfile). Les clubs saisis à la main ne sont pas touchés.

## Clubs français absents d'OpenStreetMap (`0003-clubs-recensement-sirene.patch`)

L'app affiche aussi, en France, des clubs qu'OpenStreetMap ne connaît pas, tirés de deux sources ouvertes (Licence
Ouverte 2.0, réutilisation libre en citant la source, mention affichée sur la fiche du club) :

| Identifiant | Source | Relu sur |
|---|---|---|
| `res/I595080012` | Recensement des équipements sportifs (ministère des Sports) : installations avec des pistes de padel | equipements.sports.gouv.fr (sans clé) |
| `sirene/<siret>` | Répertoire Sirene (INSEE) : centres de padel exploités par une société | recherche-entreprises.api.gouv.fr (sans clé) |

« Créer un match ici » sur un de ces clubs envoie cet identifiant à `POST /api/clubs/from-osm/` : le serveur relit le
lieu sur l'API publique avant de créer le club (sources `res` et `sirene`, migration `0027_club_source_opendata_fr`).
Pour Sirene, il revérifie que c'est un lieu de jeu : jamais un siège social en ville, une adresse d'appartement, de
lotissement ou de domiciliation, ni un entrepreneur individuel (leur adresse est souvent celle d'une personne).

Sans ce patch, ces clubs restent visibles dans l'app mais « Créer un match ici » y répond « Club introuvable ».

## Google Maps, service payant (`0004-google-places.patch`)

L'app ajoute à la carte les clubs que seul Google Maps connaît et affiche sur la fiche d'un club ses photos, sa note
Google, ses horaires, son téléphone et son site. Tout passe par le serveur, qui garde la clé :

| Route | Rôle | Tarif Google |
|---|---|---|
| `GET /api/places/google/?lat=&lng=&radius_km=` | clubs de padel autour d'un point (30 km au plus) | Text Search Pro |
| `GET /api/places/google/<id>/`, `GET /api/places/google/match/?name=&lat=&lng=` | fiche d'un club | Place Details Enterprise (recherche de l'identifiant : gratuite) |
| `GET /api/places/google/photo/?name=&w=` | une photo (redirection vers l'image chez Google) | Place Photos |

À faire une fois :

1. Console Google Cloud, projet PadelUp (facturation active) : activer « Places API (New) ».
2. Créer une clé API limitée à « Places API (New) » ; fixer un plafond par jour et une alerte de budget.
3. Railway, service du serveur : variable `GOOGLE_PLACES_API_KEY` (et, si besoin, `GOOGLE_PLACES_DAILY_LIMIT`,
   2000 appels facturés par jour par défaut ; 0 = sans plafond).

Les appels facturés du jour sont visibles dans l'admin (« Api usages »). Sans clé, les routes répondent 503 et l'app
masque tout ce qui vient de Google. Conditions de Google : rien n'est gardé, sauf l'identifiant du lieu ; l'app cite
« Google Maps » et les auteurs des photos.

## Notes et prix inventés (`0002-nettoyer-clubs.patch`)

Sur la production, beaucoup de clubs affichent la même note (4.0) sans aucun avis de joueur, et le prix par défaut
du modèle (25–60 €) alors qu'aucun terrain n'est saisi. L'app n'affiche plus ces valeurs (note seulement s'il y a des
avis, prix seulement d'après les terrains du club), mais la base les garde. La commande `nettoyer_clubs` les remet à 0,
sans rien supprimer :

```
python manage.py nettoyer_clubs            # aperçu : nombre de clubs touchés, rien n'est modifié
python manage.py nettoyer_clubs --apply    # applique
```

- note remise à 0 : seulement les clubs avec `review_count = 0` ;
- prix remis à 0 : seulement les clubs sans aucun terrain dont la fourchette vaut exactement 25–60 (une fourchette
  saisie à la main est gardée) ;
- les clubs, terrains, matchs et réservations ne sont pas touchés.

Faire une sauvegarde de la base avant `--apply`, comme pour toute modification de données.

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
