# Instructions pour Muse : créer la fiche App Store de l'appli Coran enfant en duo

Rédigé le 2 janvier 2027. À suivre tel quel. Ce qui est marqué **À DÉCIDER PAR HAMZA** ne se devine pas : laisser
vide et le signaler.

## 1. Ce qu'il faut faire, et ce qu'il ne faut pas faire

À faire : créer la fiche de l'appli dans App Store Connect, la remplir avec les textes ci-dessous (anglais et
français), créer le groupe d'abonnement et ses deux formules, remplir la confidentialité et la classification d'âge.

À ne pas faire :

- ne rien soumettre à la validation d'Apple, ne rien publier, ne pas ouvrir de test externe TestFlight ;
- ne pas cocher « Conçu pour les enfants » (voir §5) ;
- ne pas activer le partage familial de l'abonnement (irréversible, voir §6) ;
- ne fabriquer aucune image : ni capture d'écran inventée, ni illustration générée. Aucune image de prophète ni de
  personnage religieux, aucun texte religieux réécrit ou généré. Les seules images de la fiche sont les vraies
  captures de l'appli (§8) ;
- ne pas écrire de promesse absente de cette fiche : pas de « hors ligne », pas d'« IA », pas de « validé par des
  savants », pas de classement ni de compétition.

## 2. L'appli en une phrase

Un parent et son enfant (5 à 10 ans) mémorisent ensemble les sourates courtes, 5 minutes par jour, et pendant le
Ramadan ils allument une lanterne par jour pendant 30 jours. Ce n'est pas un lecteur de Coran généraliste.

## 3. Créer la fiche (App Store Connect → Apps → Nouvelle app)

| Champ | Valeur |
|---|---|
| Plateforme | iOS (iPhone seulement, iOS 17 ou plus) |
| Nom | `AyahDuo` — **provisoire, À DÉCIDER PAR HAMZA** entre AyahDuo, Lantern Duo et NoorDuo. Aucune appli ne porte exactement l'un de ces noms sur l'App Store (États-Unis et France, vérifié le 2 janvier 2027). Si App Store Connect refuse `AyahDuo` seul, utiliser le nom long du §7. |
| Langue principale | Anglais (États-Unis). Ajouter ensuite la langue Français (France). |
| Identifiant de lot | `com.padelup.ayahduo` (créé par le flux TestFlight du dépôt s'il n'apparaît pas encore dans la liste : dans ce cas, s'arrêter et le signaler) |
| SKU | `ayahduo` |
| Accès utilisateur | Accès complet |

Ensuite, sur la fiche :

- Catégorie principale : **Éducation**. Catégorie secondaire : **Références**.
- Prix de l'appli : **gratuit**, tous les pays.
- Droits sur le contenu : « Oui, l'appli contient du contenu tiers, et nous en avons les droits ». Trois confirmations
  écrites sont encore attendues (QuranEnc, Tanzil, Quran Foundation, détail dans `ayahduo/SOURCES.md`) : c'est une
  raison de plus de ne rien soumettre.
- Chiffrement : rien à déclarer (l'appli déclare déjà qu'elle n'utilise pas de chiffrement non exempté).
- Copyright : **À DÉCIDER PAR HAMZA** (« © 2027 » suivi du nom de l'éditeur tel qu'il figure sur le compte Apple).
- URL d'assistance : `https://ayahduo.netlify.app/en/` (fiche anglaise), `https://ayahduo.netlify.app/fr/` (fiche
  française).
- URL de la politique de confidentialité : `https://ayahduo.netlify.app/en/privacy.html` (fiche anglaise),
  `https://ayahduo.netlify.app/fr/privacy.html` (fiche française). Le site est en ligne depuis le 2 janvier 2027
  (sources dans `ayahduo/site/`). Si le nom définitif change, l'adresse changera avec lui : le signaler.

## 4. Confidentialité de l'app (étiquette Apple)

Réponse : **« Données non collectées »**. Rien d'autre à cocher.

Pourquoi c'est vrai : aucune pub, aucun outil de mesure, aucun compte. La progression et les enregistrements de
l'enfant restent sur l'appareil ; si le parent relie un deuxième appareil, ils passent par l'iCloud privé de la
famille, que l'éditeur ne peut pas lire. Les récitations sont téléchargées depuis les serveurs de Quran Foundation
sans aucun identifiant.

## 5. Classification d'âge

- Questionnaire : répondre **« Aucun »** partout ; accès web sans restriction : **Non** ; jeux d'argent : **Non**.
  Résultat attendu : **4+**.
- « Conçu pour les enfants » : **ne pas cocher. À DÉCIDER PAR HAMZA.** L'appli est conçue pour respecter la catégorie
  Enfants (ni pub ni mesure tierce, porte parentale avant tout achat, lien externe ou réglage), mais deux points sont
  à trancher avant : elle télécharge l'audio depuis un serveur tiers, et ce choix engage toutes les mises à jour
  suivantes. Si Hamza dit oui : tranche **6 à 8 ans**.

## 6. L'abonnement

Créer un groupe d'abonnement, puis deux abonnements à renouvellement automatique.

| | Groupe | Mensuel | Annuel |
|---|---|---|---|
| Nom de référence | `AyahDuo Family` | `Family Monthly` | `Family Yearly` |
| Identifiant de produit | | `com.padelup.ayahduo.family.monthly` | `com.padelup.ayahduo.family.yearly` |
| Durée | | 1 mois | 1 an |
| Prix (États-Unis) | | 6,99 $ | 39,99 $ |
| Offre de lancement | | Essai gratuit 7 jours, nouveaux abonnés | Essai gratuit 7 jours, nouveaux abonnés |
| Niveau dans le groupe | | 1 | 1 |

Les identifiants doivent être exactement ceux-là : l'appli les cherche sous ce nom. Autres pays : laisser Apple
calculer les prix équivalents. Partage familial : **ne pas activer** (une fois activé, il ne peut plus être retiré ;
à décider par Hamza).

Textes affichés (à saisir dans les deux langues) :

| | Anglais | Français |
|---|---|---|
| Nom du groupe | AyahDuo Family | AyahDuo Famille |
| Nom du mensuel | Family, monthly | Famille, mensuel |
| Nom de l'annuel | Family, yearly | Famille, annuel |
| Description (les deux) | Full guided path, family link, 30 lanterns | Parcours complet, lien familial, 30 lanternes |

Ce que l'abonnement ouvre : le parcours guidé au-delà des quatre premières sourates, le lien entre deux appareils,
les lanternes 8 à 30 du Ramadan, jusqu'à 4 enfants, les rapports parent. Gratuit pour tous : Al-Fatiha, Al-Ikhlas,
Al-Falaq et An-Nas guidées en entier, le duo sur un même appareil, les 7 premières lanternes, et la lecture et
l'écoute de toutes les sourates. Le texte du Coran n'est jamais payant : ne jamais écrire l'inverse.

## 7. Les textes de la fiche

Les longueurs ont été comptées : tout tient dans les limites d'Apple. Ne pas écrire de prix dans la description
(Apple les affiche lui-même, et ils changent selon le pays).

### Anglais (États-Unis)

- **Nom** (si `AyahDuo` seul est refusé) : `AyahDuo: Quran for Kids`
- **Sous-titre** : `Learn short surahs together`
- **Texte promotionnel** : `A parent and a child memorize the short surahs together, 5 minutes a day. During Ramadan, light one lantern a day. No ads, no account, nothing collected.`
- **Mots-clés** : `quran,kids,surah,hifz,memorize,ramadan,juz amma,islam,muslim,children,arabic,lantern,family,fatiha`
- **Description** :

```
A parent and a child memorize the short surahs together, five minutes a day. And during Ramadan, they light one lantern a day for thirty days.

AyahDuo does one thing: it helps a family learn Al-Fatiha and the short surahs of Juz Amma, step by step, side by side.

HOW A SESSION WORKS
1. Listen to the verse.
2. Repeat it word by word: each word lights up and is recited on its own.
3. Your child records their recitation.
4. You listen and give a star.
There is no automatic correction: the parent is the judge. "Once more" takes nothing away. The verses simply come back.

MADE FOR AGES 5 TO 10
• Big buttons and spoken instructions: no reading needed to start.
• Al-Fatiha first, then Al-Ikhlas, Al-Falaq, An-Nas, Al-Kawthar, Al-Asr and 17 more short surahs.
• One surah a week, with gentle reviews so nothing is forgotten.
• No rankings, no strangers, no chat. A missed day changes nothing.

THE RAMADAN CALENDAR
• 30 lanterns, one a day: a few verses and a simple good deed.
• Badges at 10, 20 and 30 lanterns, and on Eid.
• A missed lantern can be caught up, and you adjust the dates to your local moon sighting.

TOGETHER, ON ONE DEVICE OR TWO
• Side by side on the same iPhone.
• Or link a second device through your family's own iCloud: your child recites on one, you listen and give the star from yours.

FOR PARENTS
• A parent area behind a parental gate: progress, session time limit, Ramadan dates, subscription.
• No ads. No account. No data collected. Progress and recordings stay on your device, or in your family's own iCloud if you link a second device.
• An internet connection is needed to listen to the recitations.

THE TEXT OF THE QURAN IS ALWAYS FREE
Every surah in the app can be read and listened to for free. Al-Fatiha, Al-Ikhlas, Al-Falaq and An-Nas are fully guided for free, with the first 7 Ramadan lanterns.
AyahDuo Family adds the rest of the guided path, the link between two devices, all 30 lanterns, up to 4 children and the parent reports. It starts with a 7-day free trial.

The subscription is charged to your Apple Account and renews automatically unless it is cancelled at least 24 hours before the end of the current period. You can manage or cancel it in your Apple Account settings.
Terms of Use: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

SOURCES
Quran text: Tanzil Project (tanzil.net). English translation by Talal Itani, ClearQuran.com. French translation: Rachid Maach, QuranEnc.com. Recitation: Mahmoud Khalil Al-Husary. Quran data provided by Quran Foundation.
```

### Français (France)

- **Nom** (si `AyahDuo` seul est refusé) : `AyahDuo : Coran des enfants`
- **Sous-titre** : `Les sourates courtes, à deux`
- **Texte promotionnel** : `Un parent et son enfant mémorisent ensemble les sourates courtes, 5 minutes par jour. Pendant le Ramadan, une lanterne par jour. Sans pub, sans compte, sans collecte.`
- **Mots-clés** : `coran,enfant,sourate,hifz,mémoriser,ramadan,juz amma,islam,musulman,arabe,lanterne,famille,fatiha`
- **Description** :

```
Un parent et son enfant mémorisent ensemble les sourates courtes, cinq minutes par jour. Et pendant le Ramadan, ils allument une lanterne par jour pendant trente jours.

AyahDuo fait une seule chose : aider une famille à apprendre Al-Fatiha et les sourates courtes de Juz Amma, pas à pas, côte à côte.

COMMENT SE PASSE UNE SÉANCE
1. Écouter le verset.
2. Le répéter mot à mot : chaque mot s'allume et se fait entendre seul.
3. Votre enfant enregistre sa récitation.
4. Vous écoutez et vous donnez l'étoile.
Aucune correction automatique : le parent est le juge. « Encore une fois » ne retire rien. Les versets reviennent, simplement.

POUR LES 5 À 10 ANS
• De gros boutons et des consignes dites à voix haute : pas besoin de savoir lire pour commencer.
• Al-Fatiha d'abord, puis Al-Ikhlas, Al-Falaq, An-Nas, Al-Kawthar, Al-Asr et 17 autres sourates courtes.
• Une sourate par semaine, avec des révisions douces pour ne rien oublier.
• Aucun classement, aucun inconnu, aucune messagerie. Un jour manqué ne change rien.

LE CALENDRIER DU RAMADAN
• 30 lanternes, une par jour : quelques versets et une bonne action simple.
• Des badges à 10, 20 et 30 lanternes, et pour l'Aïd.
• Une lanterne manquée se rattrape, et vous ajustez les dates selon l'observation de la lune.

ENSEMBLE, SUR UN APPAREIL OU SUR DEUX
• Côte à côte sur le même iPhone.
• Ou reliez un deuxième appareil par l'iCloud de votre famille : votre enfant récite sur l'un, vous écoutez et donnez l'étoile depuis le vôtre.

POUR LES PARENTS
• Un espace parent derrière une porte parentale : progression, durée des séances, dates du Ramadan, abonnement.
• Aucune pub. Aucun compte. Aucune donnée collectée. La progression et les enregistrements restent sur votre appareil, ou dans l'iCloud de votre famille si vous reliez un deuxième appareil.
• Une connexion internet est nécessaire pour écouter les récitations.

LE TEXTE DU CORAN EST TOUJOURS GRATUIT
Chaque sourate de l'appli se lit et s'écoute gratuitement. Al-Fatiha, Al-Ikhlas, Al-Falaq et An-Nas sont guidées en entier gratuitement, avec les 7 premières lanternes du Ramadan.
AyahDuo Famille ajoute la suite du parcours guidé, le lien entre deux appareils, les 30 lanternes, jusqu'à 4 enfants et les rapports parent. Il commence par 7 jours d'essai gratuit.

L'abonnement est prélevé sur votre compte Apple et se renouvelle automatiquement, sauf résiliation au moins 24 heures avant la fin de la période en cours. Vous le gérez ou le résiliez dans les réglages de votre compte Apple.
Conditions d'utilisation : https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

SOURCES
Texte du Coran : Tanzil Project (tanzil.net). Traduction française : Rachid Maach, QuranEnc.com. Traduction anglaise : Talal Itani, ClearQuran.com. Récitation : Mahmoud Khalil Al-Husary. Quran data provided by Quran Foundation.
```

Si le nom retenu n'est pas AyahDuo : remplacer « AyahDuo » partout dans ces textes, y compris dans les noms de
l'abonnement, et rien d'autre.

## 8. Les captures d'écran

Elles sortent de la compilation de l'appli, sur la branche `ci-ayahduo-shots` du dépôt `padelup-ops/plie` (les
fichiers sont à la racine de la branche ; `origine.txt` dit de quel commit vient le jeu de chaque appareil). Ce sont
les écrans de la vraie appli, avec la famille d'exemple : ne rien retoucher dedans. Les mettre
dans cet ordre, avec ce titre au-dessus de chacune :

| Ordre | Capture | Titre anglais | Titre français |
|---|---|---|---|
| 1 | `accueil` | Five minutes a day, together | Cinq minutes par jour, ensemble |
| 2 | `lecon-mots` | Word by word, at their pace | Mot à mot, à son rythme |
| 3 | `lecon-micro` | Your child recites | Votre enfant récite |
| 4 | `lecon-parent` | You listen and give the star | Vous écoutez et donnez l'étoile |
| 5 | `ramadan` | 30 lanterns for Ramadan | 30 lanternes pour le Ramadan |
| 6 | `ramadan-bravo` | One lantern, one good deed a day | Une lanterne, une bonne action par jour |
| 7 | `sourate` | The text is always free | Le texte est toujours gratuit |
| 8 | `parent` | A parent area, behind a lock | Un espace parent, sous verrou |

Quatre jeux de captures, parce que l'appli tourne sur les quatre :

| Appareil | Fichiers | À mettre dans |
|---|---|---|
| iPhone | `NN-nom.png` (anglais), `NN-nom_fr.png` (français) | iPhone 6,9 pouces : obligatoire |
| iPad 13 pouces | `ipad-NN-nom.png` | iPad 13 pouces : obligatoire, l'appli est aussi une appli iPad |
| iPad 11 pouces | `ipad11-NN-nom.png` | rien : Apple reprend les captures du 13 pouces. Ce jeu (huit écrans) sert de contrôle, pas à la fiche |
| iPhone Duo ouvert | `duo-ouvert-NN-nom.png` | iPhone Duo, si App Store Connect propose l'emplacement : sinon ne rien mettre |

Sur l'iPad et l'iPhone Duo, les captures n'existent qu'en anglais pour l'instant : la fiche française reprend alors
celles de la langue principale, c'est ce que fait Apple quand un emplacement est vide. Ne pas étirer une capture
d'iPhone pour remplir un emplacement d'iPad.

Fond des titres : blanc `#FFFFFF`, texte bleu encre `#1B2250`, accent doré `#FFC629` ; pour les deux captures du
Ramadan, fond bleu nuit `#141A4A` et texte blanc. Police des titres : Fredoka SemiBold (celle de l'appli, licence
OFL). Aucun visage humain, aucun personnage ajouté : les deux lanternes de l'appli suffisent.

## 9. Notes pour la validation Apple (à coller dans « Notes », sans soumettre)

```
AyahDuo helps a parent and a child (ages 5-10) memorize short surahs of the Quran together.

No account or login is needed. To test: complete the short setup (adult name, child name and age), then tap Start on the home screen.

Parental gate: the Parents button, every purchase, every external link and every setting sit behind a parental gate (a multiplication such as 14 x 7, answered on a keypad).

Microphone: the child records their own recitation so that the parent can listen and give a star. Recordings stay on the device. They are sent only to the family's own private iCloud database if the parent links a second device. Recording can be skipped.

Network: recitation audio is downloaded from Quran Foundation servers under their Developer Terms. The requests carry no identifier. The app contains no ads, no analytics and no third-party SDK.

iCloud: optional. It is used only when a parent links a second device of the same family (CloudKit private database and a shared zone). The developer cannot read it.

Subscription: AyahDuo Family (monthly or yearly, 7-day free trial). The text and audio of every surah stay free; the subscription unlocks the rest of the guided path, the second-device link, Ramadan lanterns 8-30, up to 4 children and parent reports.

Content sources and licences are listed in the app: Parents > Sources.
```

## 10. Ce que j'attends en retour

1. L'identifiant Apple de l'appli (le nombre à 10 chiffres de la fiche).
2. Le nom finalement enregistré, et s'il a fallu le nom long.
3. La confirmation que les deux identifiants de produit sont exactement ceux du §6.
4. La liste de tout ce qu'App Store Connect a refusé ou laissé en « Métadonnées manquantes ».
5. La liste des champs laissés vides parce qu'ils sont à décider par Hamza : nom définitif, copyright,
   « Conçu pour les enfants », partage familial.
