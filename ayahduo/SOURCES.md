# Les sources du contenu, et leurs licences

Vérifié le 2 janvier 2027, sur les pages des sources elles-mêmes. Ce n'est pas un avis juridique.
Règle de l'appli : rien n'est généré ni réécrit. Chaque texte est recopié tel quel par `tools/content.py`, et
`Tests/main.swift` vérifie que le verset affiché est, caractère pour caractère, la suite de ses mots.

## Ce qui est embarqué dans l'appli

| Contenu | Source | Licence | État |
|---|---|---|---|
| Texte arabe (Uthmani), noms des sourates | [Tanzil](https://tanzil.net), v1.1 | CC BY 3.0, copie à l'identique seulement, avis de licence conservé (`AyahDuo/Content/TANZIL-NOTICE.txt`), crédit « Tanzil Project » + lien tanzil.net | **Utilisable.** Un doute à lever par écrit : la FAQ de Tanzil dit de ses ressources « available for non-commercial purposes », alors que la licence du texte n'a pas de clause non commerciale. |
| Traduction anglaise | [ClearQuran](https://clearquran.com), Talal Itani, édition « Allah » | CC BY-ND 4.0, usage commercial permis explicitement (« including in commercial projects. You don't need to ask for permission »), mots inchangés, crédit « Translation by Talal Itani, ClearQuran.com » | **Utilisable.** |
| Traduction française | [QuranEnc.com](https://quranenc.com), Rachid Maach, v1.0.6 (`french_rashid`) | Republication permise à l'identique, avec éditeur, source et numéro de version ; mise à jour quand la source publie une nouvelle version ; pas de publicité inappropriée. Les notes du traducteur sont gardées (`frNote`). | **À confirmer par écrit avant la mise en vente** : les conditions ne disent rien de l'usage dans une appli payante. |
| Translittération | [quran-json](https://github.com/risan/quran-json) (`en-simple`) | CC BY-SA 4.0 | **À faire relire avant le lancement** : elle est produite par règles et la source dit elle-même « machine-generated and not yet reviewed by a qualified reader ». Orthographe de style anglais (« ee », « oo »), pas française. |
| Police arabe | Amiri Quran | SIL Open Font License 1.1 (`AyahDuo/Fonts/AmiriQuran-OFL.txt`) | **Utilisable.** |
| Police de l'interface | Nunito (les auteurs du projet Nunito), quatre dessins fixes tirés de la fonte variable | SIL Open Font License 1.1 (`AyahDuo/Fonts/Nunito-OFL.txt`), sans nom réservé | **Utilisable.** |
| Police des titres | Fredoka (les auteurs du projet Fredoka), un dessin fixe tiré de la fonte variable | SIL Open Font License 1.1 (`AyahDuo/Fonts/Fredoka-OFL.txt`), sans nom réservé | **Utilisable.** |

### La voix des consignes et les bruitages

| Contenu | Source | Droits |
|---|---|---|
| Consignes parlées (« Écoute bien », « À toi ! », « Bravo ! » : dix phrases, anglais et français) | Voix de synthèse « Jessica » d'ElevenLabs, modèle Multilingual v2, enregistrée une fois avec `tools/voice.py` | Usage commercial permis par le forfait payant du compte ElevenLabs de l'éditeur (forfait « Starter » le 2 janvier 2027). À garder payant tant que ces fichiers sont dans l'appli, ou vérifier les conditions avant de changer de forfait. |
| Bruitages | Synthétisés par `tools/sounds.py` | À nous : aucun enregistrement, aucun son sous licence. |

Cette voix ne dit que des consignes de jeu. **Elle ne récite jamais le Coran et n'en lit aucune traduction** : la
règle du brief (« aucun contenu généré sur la religion ») tient. Si l'on veut un jour faire lire à voix haute une
traduction ou une bonne action, ce sera par une personne, pas par une voix de synthèse.

## Ce qui n'est PAS embarqué : les récitations

Aucune récitation existante ne peut être incluse dans une appli payante sans l'accord écrit du détenteur des droits :
ni Al-Husary, ni Al-Minshawi, ni Alafasy (EveryAyah et QuranicAudio n'accordent pas ce droit), ni l'audio mot à mot de
Quran.com.

Les [conditions développeur de Quran Foundation](https://api-docs.quran.foundation/legal/developer-terms/) (mises à
jour le 28 décembre 2026) permettent en revanche qu'une appli payante **écoute** ces audios chez eux :

- une appli peut être payante ou à abonnement, tant que le contenu n'est ni vendu ni redistribué ;
- interdit : « a prepackaged database or build-time bundle of Quran Foundation Content » ;
- les fichiers pris sur leurs serveurs audio (dont `mirrors.quranicaudio.com` / EveryAyah et `audio.qurancdn.com`)
  ne se gardent pas plus d'une semaine, sauf téléchargement demandé par l'utilisateur et tenu à jour par leur API
  Content Sync ;
- crédit obligatoire : Quran Foundation et le récitant.

L'appli fait donc ceci (`AyahDuo/Recitations.swift`) : elle télécharge l'audio d'un morceau au moment où la famille
l'ouvre, le garde au plus 7 jours dans son espace privé, puis l'efface et le redemande. Rien n'est réhébergé.
Récitant des versets : Mahmoud Khalil Al-Husary, récitation d'enseignement (Muallim). Audio mot à mot : Quran Foundation
(leur documentation ne dit pas qui l'a enregistré).

Conséquences à connaître :

1. **Il faut du réseau** la première fois qu'un morceau est ouvert dans la semaine. Sans réseau, le texte reste
   lisible, l'enregistrement et l'étoile marchent, seule l'écoute manque.
2. **Hamza doit accepter ces conditions** en son nom (compte sur la Developer Console de Quran Foundation). Elles
   valent pour leurs serveurs audio « whether or not they are obtained through the APIs ».
3. **L'appli parle à un serveur tiers** pour l'audio. Elle n'envoie aucun identifiant, mais comme tout serveur web,
   celui-ci voit l'adresse IP. C'est écrit dans la politique de confidentialité. À juger avant de viser la
   catégorie Enfants de l'App Store.
4. La voie propre pour tout embarquer et marcher hors ligne : **faire enregistrer la récitation** par un récitant
   qualifié, avec cession de droits écrite, puis découper les mots. `Recitation` (dans `Shared/Quran.swift`) est le
   seul endroit à changer.

## Ce qui n'est pas utilisé, et pourquoi

- Saheeh International, Mustafa Khattab (The Clear Quran), Hamidullah : droits réservés, accord écrit nécessaire.
- Les traductions et la translittération distribuées par Tanzil : « for non-commercial purposes only ».
- Les traductions et translittérations mot à mot de Quran.com : contenu Quran Foundation, interdit dans l'appli
  elle-même. C'est pourquoi l'étape « mot à mot » montre le mot arabe et le fait entendre, sans traduction par mot.
- La police KFGQPC Hafs : gratuite, mais sa licence interdit de la « vendre » et de la modifier, en termes flous.

## Accords écrits à obtenir

**Décision de Hamza, 2 janvier 2027 : l'appli est lancée sans attendre ces réponses.** Les trois premiers points
ci-dessous ne bloquent donc plus le lancement. Ils restent utiles à demander, et les crédits et conditions de chaque
source continuent d'être respectés tels qu'ils sont écrits plus haut.

1. QuranEnc : confirmer qu'une appli à abonnement peut inclure la traduction française.
2. Tanzil : confirmer que la remarque « non-commercial » de la FAQ ne limite pas la licence du texte.
3. Quran Foundation : ouvrir le compte développeur, et leur décrire l'usage (appli enfants, écoute avec copie de
   7 jours, crédit).
4. Si l'on veut une récitation embarquée : le détenteur des droits de l'enregistrement choisi, ou un enregistrement
   commandé.

## Relecture par une personne compétente (exigée par le brief avant lancement)

**Décision de Hamza, 2 janvier 2027 : l'appli est lancée telle quelle, translittération comprise, sans attendre
cette relecture.** Elle reste à faire après le lancement ; ce qui suit est la liste de ce qu'il faudra faire relire.

- la translittération (non relue à la source) ;
- les deux traductions, lues à hauteur d'enfant de 5 à 10 ans : elles sont fidèles, pas simplifiées, et l'appli ne les
  réécrit pas ;
- les noms français des sourates (`SURAHS` dans `tools/content.py`) ;
- le plan des 30 jours du Ramadan et les 30 bonnes actions (`Shared/Ramadan.swift`) ;
- les quatre encouragements tout faits (`Cheer.kinds` dans `Shared/Family.swift`) ;
- l'ordre du parcours (`Journey.path`).

## Crédits affichés dans l'appli (Espace parent → Sources)

- Texte du Coran : Tanzil Project, tanzil.net (CC BY 3.0).
- Translation by Talal Itani, ClearQuran.com (CC BY-ND 4.0).
- Traduction française : Rachid Maach, QuranEnc.com, version 1.0.6.
- Translittération : quran-json (CC BY-SA 4.0).
- Quran data provided by Quran Foundation. Récitation : Mahmoud Khalil Al-Husary.
- Polices : Amiri Quran pour l'arabe, Nunito pour l'interface, Fredoka pour les titres (SIL OFL 1.1 toutes les trois).
