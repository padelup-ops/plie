# AyahDuo (nom de travail)

Un parent et son enfant mémorisent ensemble les sourates courtes, cinq minutes par jour, et pendant le Ramadan ils
allument une lanterne par jour pendant 30 jours. Pour les 5 à 10 ans : gros boutons, audio partout, rien à lire pour
commencer. Ce n'est pas un lecteur de Coran généraliste.

Zéro pub, zéro donnée collectée, zéro compte enfant : la progression et les enregistrements restent sur l'appareil, et
ne passent par l'iCloud de la famille que si le parent relie un deuxième appareil.

Décision du 2 janvier 2027. PouchPact reste la priorité de lancement ; AyahDuo vient ensuite. Le Ramadan 2027 est
attendu autour du 8 février : soumission avant si la qualité suit, sinon lancement propre après.

## Changer le nom ou l'identifiant

Le nom (AyahDuo, Lantern Duo, NoorDuo : à trancher) et l'identifiant (`com.padelup.ayahduo`, provisoire) ne sont
écrits qu'à un endroit : les deux lignes `APP_DISPLAY_NAME` et `APP_BUNDLE_ID` de `project.yml`. L'appli, les
abonnements (`<identifiant>.family.monthly` et `.family.yearly`), le conteneur iCloud (`iCloud.<identifiant>`) et les
outils les relisent de là. Restent à reprendre à la main : les textes de `store/FICHE-APP-STORE.md` et de `site/`,
et l'adresse du site (`Brand.policy` dans `Shared/Brand.swift`, et le nom du projet Netlify).

## Ce que contient l'appli

- **Le parcours** : 23 sourates courtes, Al-Fatiha puis Al-Ikhlas, Al-Falaq, An-Nas, Al-Kawthar, Al-Asr, et la suite
  du Juz Amma. Chaque sourate est découpée en morceaux de quatre versets au plus.
- **Une séance en quatre temps** : écouter le verset, le répéter mot à mot (chaque mot a son audio), s'enregistrer,
  puis le parent écoute et donne l'étoile. « Encore une fois » fait revenir le morceau sans reproche. Pas de
  correction automatique : le parent est le juge.
- **Le rythme** : une nouvelle sourate par semaine (réglable), des révisions espacées (1, 3, 7, 14, 30, 60, 120
  jours), des séries douces : un jour manqué ne retire rien.
- **Le Ramadan** : 30 lanternes, une par jour, chacune avec un court passage et une bonne action simple ; badges à
  10, 20 et 30 lanternes et pour l'Aïd. Les dates sont calculées (calendrier d'Umm al-Qura) et réglables par le
  parent selon l'annonce que suit la famille.
- **Lire** : toutes les sourates du parcours, texte arabe, translittération et traduction, toujours gratuites et
  sans connexion ; l'écoute demande internet.
- **Le duo** : côte à côte sur un appareil, ou sur deux appareils reliés par l'iCloud de la famille. Plusieurs
  enfants, chacun son parcours. Des encouragements choisis dans une liste ; aucun message libre.
- **L'espace parent**, derrière une porte (une multiplication) : écouter et donner les étoiles, enfants,
  progression, temps de séance par jour, dates du Ramadan, lien familial, abonnement, sources, confidentialité,
  tout effacer. Tout achat, tout lien vers l'extérieur et tout réglage sont là et nulle part ailleurs.
- **Deux langues** dans l'appli : anglais et français.

Ce qu'il n'y a pas, par choix : pub, mesure d'audience, compte, classement, messagerie, image de prophète, texte
religieux généré. La voix enregistrée ne dit que des consignes (« Écoute », « À toi »), jamais le Coran.

## La voix et les bruitages

- **Les consignes** (« Écoute bien », « À toi ! », « Bravo ! ») sont dites par une voix enregistrée une fois pour
  toutes avec ElevenLabs (`tools/voice.py`, voix « Jessica », anglais et français) et rangée dans
  `AyahDuo/Content/prompts/<langue>/`. L'appli ne contacte jamais ElevenLabs. Les textes sont ceux de `Prompt` dans
  `AyahDuo/Player.swift` : on les change là, puis `python3 tools/voice.py` réenregistre ce qui a changé. Chaque
  prise est vérifiée par une transcription automatique avant d'être gardée.
- **Les bruitages** (`Fx` dans `AyahDuo/Player.swift` : un appui, une étape franchie, la fin d'un enregistrement,
  l'étoile, la lanterne, un encouragement, un badge, « encore une fois ») sont synthétisés par `tools/sounds.py` :
  un tambour sur cadre, des mains, des souffles, des étincelles. Aucune mélodie, aucune cloche : le même choix que
  pour le film. Aucun bruitage ne joue pendant une récitation, et une récitation ou une consigne attend la fin du
  bruitage en cours. « Encore une fois » n'a pas de son d'échec.
- L'espace parent coupe séparément les consignes et les bruitages (Réglages).
- Le flux des captures vérifie qu'aucune consigne ni aucun bruitage ne manque (`--check`), y compris dans l'appli
  construite.

## L'allure

Un monde de jeu, clair et franc. L'accueil de l'enfant est un chemin : un rond par morceau de sourate, qui devient
doré quand il a son étoile, et deux lanternes (la grande et la petite, le parent et l'enfant) qui attendent là où
l'on en est. Chaque sourate a sa couleur le long du chemin. Les boutons sont posés sur leur chant et s'enfoncent
quand on appuie ; l'or, la lumière des lanternes, est la couleur de ce qu'on touche pour avancer et de ce qu'on sait.
L'espace du parent est plus calme, sur un fond clair. La nuit est réservée au Ramadan : les trente lanternes s'y
suivent sur un chemin qui serpente.

Tout est dessiné dans le code (`AyahDuo/Theme.swift`, `Mascot.swift`, `LanternView.swift`) : aucune image importée.
Les deux lanternes ont des yeux et un sourire ; une seule ligne les retire (`Look.faces` dans `Theme.swift`), si la
personne qui relit l'appli le préfère. Les lettres sont Nunito pour l'interface, Fredoka pour les titres et Amiri
Quran pour l'arabe, toutes sous licence SIL Open Font, embarquées dans `AyahDuo/Fonts/`. L'icône (`tools/icon.py`)
est la grande lanterne.

## iPhone, iPhone Duo, iPad

La mise en page suit la taille de l'écran (`AyahDuo/Layout.swift`), pas le nom de l'appareil.

| Écran | Ce que fait l'appli |
| --- | --- |
| iPhone | une colonne, les onglets en bas |
| iPhone Duo fermé (466 × 678) | une colonne sur toute la largeur ; l'appli va jusqu'en haut de l'écran et la première rangée se range à côté de l'appareil photo (le système réserve sinon toute la colonne sous l'appareil photo, 84 points). L'abonnement et la fiche d'un enfant prennent tout l'écran au lieu d'une feuille |
| iPhone Duo ouvert (951 × 669) | les onglets en colonne à gauche et deux pages de part et d'autre de la pliure : aujourd'hui et le chemin, le titre du Ramadan et ses lanternes, la liste des sourates et celle qu'on lit. Pendant la séance, la lanterne et sa consigne à gauche, le verset et les boutons à droite. Rien ne reste à cheval sur la pliure : le premier lancement et l'espace parent tiennent sur la page de droite (les lanternes à gauche), l'abonnement a une page de chaque côté |
| iPad debout | les onglets en colonne, deux pages pour l'accueil, le Ramadan et la lecture ; l'espace parent dans une colonne au milieu. Le premier lancement, la séance et la question posée au parent sont dessinés pour 760 points de petit côté puis agrandis d'un bloc (jusqu'à 1,4 fois sur un iPad 13 pouces) |
| iPad couché | comme l'iPhone Duo ouvert, la séance agrandie de la même façon. Non capturé en CI : le simulateur de la CI ne tourne pas l'iPad |
| iPad de 11 pouces tenu droit | comme le 13 pouces, avec une page de gauche plus étroite : le bouton des parents n'y garde que son cadenas, pour que le prénom reste entier |
| iPad mini tenu droit (744 points) | trop étroit pour deux pages : la colonne unique d'un iPhone |

On peut plier et déplier l'iPhone Duo pendant une séance : où l'on en est et l'enregistrement en cours sont gardés
par l'écran de la séance, au-dessus des pages. Un iPhone classique reste droit ; l'iPhone Duo et l'iPad suivent
l'appareil.

## Les sources (à lire avant tout lancement)

Tout est dans [`SOURCES.md`](SOURCES.md) : d'où vient chaque texte, sous quelle licence, ce qu'il faut créditer, et
ce qui reste à confirmer par écrit. Trois points qui engagent :

1. **Aucune récitation n'est livrée dans l'appli.** Aucune des récitations connues n'est redistribuable dans une
   appli payante sans accord écrit. L'appli les écoute donc depuis les serveurs de Quran Foundation (Al-Husary,
   Muallim ; audio mot à mot), les garde au plus sept jours, et demande une connexion pour écouter. Cela suppose
   d'accepter leurs conditions pour développeurs. La voie propre à terme : une récitation commandée ou un accord
   écrit, pour livrer l'audio dans l'appli.
2. **Trois confirmations écrites, qui ne bloquent plus le lancement** (décision de Hamza, 2 janvier 2027 : lancer
   sans les attendre) : QuranEnc (usage dans une appli avec abonnement), Tanzil (idem), Quran Foundation (compte
   développeur et conditions).
3. **Relecture par une personne compétente avant lancement** : translittération (générée par machine à la source),
   traductions retenues pour des enfants, noms français des sourates, plan des 30 jours et bonnes actions,
   encouragements, ordre du parcours.

Le contenu se régénère avec `python3 tools/content.py` (`--audio` vérifie en plus que chaque verset et chaque mot a
son audio : 878 fichiers vérifiés le 2 janvier 2027).

## AyahDuo Famille (l'abonnement)

| Gratuit | Famille : 6,99 $ par mois ou 39,99 $ par an, 7 jours d'essai |
|---|---|
| Al-Fatiha et 3 sourates courtes complètes | Tout le parcours guidé |
| Le duo côte à côte | Le lien entre deux appareils |
| Les 7 premières lanternes du Ramadan | Les 30 lanternes et leurs badges |
| Un enfant | Jusqu'à 4 enfants |
| Le texte de toutes les sourates, à lire et à écouter | Les rapports parent et les enregistrements gardés |

Le texte du Coran n'est jamais payant : le paiement porte sur le parcours guidé, le duo, le Ramadan et les rapports.
L'écran d'achat ne s'ouvre que depuis l'espace parent. L'achat est vérifié sur l'appareil (StoreKit 2) ; un appareil
relié à la famille profite de l'abonnement vu chez un autre appareil, tant qu'il a été confirmé dans les 3 jours.

Les deux produits se créent avec le flux **AyahDuo - abonnements** (`tools/iap.py`) : un envoi qui touche l'outil ne
fait que lire la fiche et dire ce qui manque (mode `check`, rapport dans la branche `ci-ayahduo-iap`) ; créer ce qui
manque se lance à la main, en mode `apply`. Le partage familial d'Apple reste désactivé : une fois
activé, il ne se retire plus.

## Le lien familial par iCloud

L'appareil qui invite crée une zone dans sa base iCloud privée et la partage par un lien. Chaque appareil y écrit sa
copie de la famille et y dépose les récitations qui attendent un parent ; les copies se fusionnent sans conflit (la
date la plus récente gagne, une étoile donnée n'est jamais reprise). Un lien ouvert depuis l'extérieur ne relie rien
tout seul : le parent passe la porte, puis accepte. Rejoindre une famille remplace les enfants de l'appareil qui
rejoint.

Deux appareils qui ont le même compte iCloud (le téléphone d'un parent et la tablette de la famille) se relient
aussi : le second lit et écrit directement dans la zone, qui est déjà la sienne, sans rien accepter. S'il quitte la
famille, il n'en retire que sa copie.

### À faire une fois côté Apple (à la main, l'API d'Apple ne le permet pas)

Le pas à pas est dans `store/ICLOUD-POUR-MUSE.md`. En bref :

1. Portail développeur › Identifiers › iCloud Containers : créer `iCloud.com.padelup.ayahduo`, puis le rattacher à
   l'identifiant de l'appli (capacité iCloud › CloudKit).
2. CloudKit Console, environnement de développement : créer les types `Member` (champ `state`, texte) et `Clip`
   (champs `state`, texte, et `audio`, fichier). Un build TestFlight ne peut pas les créer : il parle à la
   production, où rien ne se crée tout seul.
3. Toujours en développement : faire un partage de zone d'essai dans la console, pour qu'Apple crée son type
   `cloudkit.share`. Sans lui en production, créer le lien familial échoue (« Cannot create new type cloudkit.share
   in production schema »).
4. CloudKit Console › Deploy Schema Changes : déployer en production, et vérifier que les trois types y sont.

Tant que ce n'est pas fait, le flux TestFlight signe l'appli sans iCloud et le lien familial s'y éteint proprement.

## Compiler sans Mac

- **AyahDuo - captures** (`.github/workflows/ayahduo-shots.yml`) : à chaque envoi sur une branche `claude/**`, fait
  tourner les essais du cœur, compile l'appli, capture les écrans listés dans `ci.txt` et vérifie que la version pour
  un vrai iPhone se construit. Résultat dans la branche `ci-ayahduo-shots`. Ne touche ni à la signature ni au compte
  Apple.
- **AyahDuo - TestFlight** (`ayahduo-testflight.yml`) : à la main seulement. Crée l'identifiant sur le compte
  développeur la première fois, signe et envoie sur TestFlight si la fiche existe. Ne soumet rien à la validation.
- **AyahDuo - abonnements** (`ayahduo-iap.yml`) : lecture seule à l'envoi, création à la main seulement.

Les essais du cœur, sans interface : `swiftc -swift-version 5 -o essais Shared/*.swift Tests/main.swift && ./essais`
depuis ce dossier.

## Où sont les choses

| Dossier | Contenu |
|---|---|
| `Shared/` | Le cœur, sans interface : famille, parcours, révisions, Ramadan, fusion entre appareils, abonnement |
| `Tests/` | Les essais du cœur |
| `AyahDuo/` | L'appli SwiftUI ; `Content/quran.json` est généré |
| `tools/` | `content.py` (contenu), `voice.py` (consignes parlées), `sounds.py` (bruitages), `icon.py` (icône), `setup.py`, `iap.py` et `store.py` (App Store Connect), `screens.py` (images de la fiche) |
| `store/` | `FICHE-APP-STORE.md` : la fiche App Store, textes anglais et français ; `ICLOUD-POUR-MUSE.md` : iCloud à mettre en place chez Apple |
| `site/` | Assistance et confidentialité, anglais et français ; en ligne sur https://ayahduo.netlify.app (projet Netlify « ayahduo ») |

## Ce qui reste à décider ou à faire avant de soumettre

- Le nom définitif, et la vérification auprès d'Apple au moment de créer la fiche.
- Les confirmations écrites des sources et la relecture religieuse ne bloquent plus : Hamza a décidé le 2 janvier
  2027 de lancer sans attendre les premières, et de lancer tel quel, translittération comprise, sans la seconde.
  Elles restent à faire après le lancement (`SOURCES.md`).
- Le lien familial reste dans la première version (décision de Hamza, 2 janvier 2027) : iCloud est à mettre en
  place chez Apple (`store/ICLOUD-POUR-MUSE.md`), puis un build avec iCloud et un essai sur deux appareils.
- « Conçu pour les enfants » (catégorie Enfants) : l'appli en respecte les règles (pas de pub, pas de mesure
  d'audience, porte parentale), mais l'audio vient d'un serveur tiers qui voit l'adresse IP de l'appareil, et ce
  choix ne se retire plus. À trancher une fois la question de l'audio réglée.
- Un essai sur de vrais appareils, par Hamza, avant l'envoi à Apple : micro, voix et bruitages, lien entre deux
  appareils, achat en bac à sable.
