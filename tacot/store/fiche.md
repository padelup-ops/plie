# Tacot : la fiche App Store

Tout ce qu'il faut saisir sur App Store Connect. `python3 tacot/store/verifier.py` contrôle les longueurs.

## 1. Créer la fiche

| Champ | Valeur |
| --- | --- |
| Plateformes | iOS |
| Nom | `Tacot : annonce auto fiable ?` |
| Langue principale | Français |
| Identifiant de lot | `com.padelup.tacot` |
| SKU | `tacot-001` |
| Catégorie principale | Utilitaires |
| Catégorie secondaire | Shopping |
| Disponibilité | France, Belgique, Suisse, Luxembourg, Monaco. Les règles de droit affichées sont françaises. |
| Classification par âge | Tout à « Non » |
| Droits sur le contenu | L'app affiche des données publiques, citées dans Réglages > Sources et licences |
| Chiffrement | Rien à déclarer, c'est déjà dans l'app |
| Confidentialité | « Données non collectées ». L'app n'a pas de serveur. Le nom ou le numéro d'entreprise tapé part vers l'annuaire de l'État pour répondre à la demande, sans être conservé par l'éditeur. |
| Statut DSA | Professionnel |

## 2. Textes

| Champ | Texte |
| --- | --- |
| Sous-titre | `Vérifiez avant de payer` |
| Texte promotionnel | Une annonce de voiture vous tente ? Faites une capture d'écran : Tacot vous dit ce qui cloche et quoi demander au vendeur, avant de verser un euro. |
| Mots-clés | `voiture,occasion,arnaque,vendeur,fiabilité,panne,comparer,kilométrage,acompte,garage,RIB,véhicule` |

Description :

```
Une annonce de voiture vous tente ? Faites une capture d'écran, où que soit l'annonce. Tacot la lit et vous dit ce qui cloche.

CE QUI SE CONTREDIT
Deux carburants, deux kilométrages, deux garanties : Tacot montre les phrases qui ne vont pas ensemble.

AVANT DE VERSER UN EURO
Acompte demandé avant la visite, prix trop bas, garage sans numéro SIRET : chaque alerte dit pourquoi, et quoi faire.

LE MESSAGE AU VENDEUR
Il est prêt : contrôle technique, factures, carte grise, démarrage à froid en vidéo. Il ne reste qu'à l'envoyer.

AVANT LE VIREMENT, GRATUIT
Ajoutez le RIB ou les messages du vendeur. Tacot contrôle l'IBAN, compare le nom, et voit si le compte a changé en cours de route.

LE PRIX DANS LE TEMPS
Reprenez une capture plus tard : Tacot note la baisse, la hausse, ou un kilométrage qui a changé.

LA FIABILITÉ, AVEC SES SOURCES
Les points faibles de plus de 140 modèles, tirés de plus de 22 millions de contrôles techniques britanniques, et les pannes connues de moteurs et de boîtes. Quand Tacot ne sait pas, il le dit.

LES DOCUMENTS
Photo ou PDF du contrôle technique, du rapport HistoVec ou d'une facture : Tacot compare les kilométrages, les dates et la plaque à l'annonce. Les anciennes plaques sont lues aussi.

UN DOSSIER À PARTAGER
Un PDF clair pour un proche ou un garagiste, sans le nom du vendeur ni la plaque.

RIEN À PERDRE
Pas de compte à créer, pas de limite par jour. Une sauvegarde en un fichier, à ranger où vous voulez.

LA VISITE
Une liste de contrôle adaptée au modèle, à cocher devant la voiture.

LAQUELLE CHOISIR ?
Vos voitures côte à côte. Tacot a le droit de répondre « aucune ».

PENSÉ POUR L'IPHONE DUO
Fermé, une page à la fois. Ouvert, la liste d'un côté et la voiture de l'autre, ou vos voitures côte à côte.

GRATUIT, ET UN SEUL ACHAT SI VOUS VOULEZ TOUT
Vérifier vos annonces est gratuit et sans limite, avec le contrôle du RIB, le suivi du prix, le message au vendeur, la recherche du garage, le dossier PDF et une voiture analysée en entier. Le Pass, un achat unique sans abonnement, ouvre l'analyse complète de toutes vos voitures et la comparaison.

Pas de compte, pas de publicité. Vos captures sont lues sur votre iPhone. Elles ne nous sont jamais envoyées.

Tacot est une aide à la décision. Il ne remplace ni la visite, ni un contrôle par un professionnel, et ne juge pas l'honnêteté d'un vendeur. Tacot n'est lié à aucun constructeur ni à aucun site d'annonces.
```

## 3. L'achat

« Tacot - achat » (GitHub Actions, à lancer à la main) crée le Pass : `com.padelup.tacot.pass`, non consommable, 2,99 €.
Capture pour la vérification : `store/iap-review.png`. L'ajouter à la première version avant de l'envoyer.

## 4. Note pour la vérification d'Apple

```
Tacot helps a private buyer read a used-car ad. No account is needed. The introduction can be skipped ("Passer"). Tap "Voir avec 3 annonces d'exemple" on the first screen to try every feature with fictional ads, including the comparison. Images are read on device with Vision. The only network call is the "Chercher" button, which queries the French government company register (recherche-entreprises.api.gouv.fr). The app does not report anyone and does not publish anything about sellers.
```
