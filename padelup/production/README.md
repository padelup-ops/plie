# Serveur de production : routes attendues par l'app (carte, match OSM, Google Maps, comment réserver, PadelUp+)

Les sept patchs s'appliquent dans l'ordre sur le dépôt du backend de production (padelup-backend-forked), à partir
de `main` (commit 2d042f6) :

```
git checkout -b feature/clubs-osm main
git am --keep-cr /chemin/vers/0001-clubs-osm-meteo.patch /chemin/vers/0002-nettoyer-clubs.patch \
       /chemin/vers/0003-clubs-recensement-sirene.patch /chemin/vers/0004-google-places.patch \
       /chemin/vers/0005-comment-reserver.patch /chemin/vers/0006-retirer-meteo.patch \
       /chemin/vers/0007-padelup-plus.patch
pip install -r requirements.txt  # le patch 0007 ajoute app-store-server-library
python manage.py test app store  # 73 tests, tous passent
```

`--keep-cr` est nécessaire : certains fichiers du dépôt (`app/admin.py`) ont des fins de ligne Windows, et sans cette
option le patch 0004 ne s'applique pas.

La météo de jeu ajoutée par le patch 0001 est retirée par le patch 0006 (l'app ne l'affiche plus) : au bout du compte,
pas de route `/api/weather/`, pas de table de météo, et rien à régler pour MET Norway. Le 0006 marche aussi si les
premiers patchs sont déjà en production (la migration `0030` supprime alors la table, qui n'est qu'un cache).

Il ajoute :

| Route | Rôle |
|---|---|
| `POST /api/clubs/from-osm/` | « Créer un match ici » sur la fiche d'un club OpenStreetMap. Le serveur relit le lieu chez OSM (Overpass, sans clé) et crée le club (201), ou renvoie celui qu'il connaît déjà (200). Utilisateur connecté, 20 demandes par minute au plus. |

La migration `0026_clubs_osm_weather` ajoute `Club.source`, `Club.osm_id` (et la table de météo, retirée par `0030`). Elle passe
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

## « Comment réserver ici ? » (`0005-comment-reserver.patch`)

Pour les clubs qui ne sont ni sur Playtomic ni sur Anybuddy, les joueurs indiquent eux-mêmes comment on réserve : le
lien du club sur Playtomic ou Anybuddy (la réservation automatique devient alors possible pour tous), le site de
réservation du club (Doinsport, Ten'Up, Gestion Sports… reconnus à l'adresse), le téléphone, ou « réservé aux
adhérents », et, s'ils le savent, quand les réservations ouvrent (J-7 à 00:00 par exemple). L'app s'en sert pour la
réservation assistée : un rappel à l'ouverture des réservations, avec le site du club, l'appel ou un message déjà
rédigé (SMS, WhatsApp, e-mail).

| Route | Rôle |
|---|---|
| `GET /api/clubs/booking-info/?ref=` | réponses des joueurs pour un club, regroupées (même lien, même numéro), la plus confirmée d'abord |
| `POST /api/clubs/booking-info/` | ma réponse `{ref, method, url, phone, release_days, release_minutes}` ; une par joueur et par club, la dernière remplace la précédente ; 60 envois par heure au plus |
| `DELETE /api/clubs/booking-info/?ref=` | retire ma réponse |
| `GET /api/clubs/booking-info/bulk/?refs=a,b` | la réponse la plus confirmée de chaque club (200 au plus par appel) : onglets Playtomic et Anybuddy de la carte |

Utilisateur connecté pour toutes les routes. `ref` est l'identifiant du club dans l'app (`way/123`, `google/<id>`,
`res/…`, `sirene/<siret>`, `club/<id>`). Les liens sont vérifiés (https, nom de domaine, pas d'identifiants dans
l'adresse ; un lien Playtomic doit contenir l'identifiant du club). La migration `0029_club_booking_info` ajoute la
table `ClubBookingInfo` (visible dans l'admin). Ce sont des données des joueurs : rien n'est copié depuis une
plateforme. Sans ce patch, la réservation assistée marche avec le site et le téléphone du club, mais
l'app ne propose pas aux joueurs de partager comment ils réservent.

## PadelUp+ : réservation auto payante (`0007-padelup-plus.patch`)

La réservation auto devient payante sur iPhone après **3 réservations auto offertes** par compte : abonnement App Store
au mois ou à l'année. Tout le reste reste gratuit (créneaux libres, réservation manuelle, réservation assistée,
« Comment réserver ici ? »). Nouvelle app Django `store` (migration `store.0001_initial`) :

| Route | Rôle |
|---|---|
| `GET /api/store/autobook/?bundle=` | abonnement en cours, réservations offertes restantes, produits à vendre pour l'app |
| `POST /api/store/autobook/subscription/` | transactions StoreKit 2 envoyées par l'app (achat, restauration, renouvellement), vérifiées par la signature d'Apple ; un abonnement Apple ne sert qu'à un compte PadelUp |
| `POST /api/store/autobook/use/` | une réservation auto payée chez le club : offerte tant qu'il en reste, sinon réponse 402 ; une même réservation n'est comptée qu'une fois |
| `POST /api/store/apple/notifications/` | notifications serveur d'Apple (renouvellement, expiration, remboursement), sans connexion : seule une notification signée par Apple compte |

À faire une fois :

1. **App Store Connect** (titulaire du compte) : accord « Applications payantes » signé, coordonnées bancaires et
   fiscales remplies.
2. App PadelUp, **Abonnements** : un groupe « PadelUp+ » avec deux abonnements renouvelables :
   `padelup.plus.mensuel` (1 mois, 4,99 €) et `padelup.plus.annuel` (1 an, prix réduit, par exemple 39,99 €). Nom et
   description en français, capture d'écran de l'écran d'achat pour la vérification d'Apple.
3. **Notifications serveur** (App Store Connect, app PadelUp, Informations sur l'app) : version 2, adresse
   `https://<serveur de production>/api/store/apple/notifications/` (production et sandbox).
4. **Variable** `APPLE_APP_IDS=com.padelup.padelup-new=<identifiant Apple de l'app>` (le nombre affiché dans App Store
   Connect, Informations sur l'app) : sans elle, les achats réels sont refusés (ceux de TestFlight et de la
   vérification d'Apple passent quand même, en sandbox).

Sans ce patch, l'app ne bloque rien : la route manque (404), la réservation auto reste gratuite.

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

Le patch 0004 (Google Maps) demande la clé `GOOGLE_PLACES_API_KEY`, et le patch 0007 (PadelUp+) les réglages App
Store Connect et la variable `APPLE_APP_IDS` (voir plus haut). Les autres patchs n'ont besoin de rien.

## Tant que ce n'est pas déployé

L'app ne casse pas : elle masque le bouton « Créer un match ici » si la route manque (réponse 404), ce qui vient de
Google Maps si ses routes ne répondent pas, et le partage de « Comment réserver ici ? » si sa route manque.

## Si la production passe un jour sur le backend de plie

Le backend de plie a déjà ces champs et cette table, avec d'autres migrations (`0023_opendata_security_bot`,
`0027_weather_forecast`). Il faudra alors marquer les siennes comme déjà faites (`migrate --fake`) pour ces deux
changements, au lieu de les rejouer.
