# Repline

Repline est un carnet de musculation pour iPhone, iPhone Duo, iPad et Apple Watch : on planifie sa semaine, on note
chaque série d'un geste, on fixe un objectif et l'app donne la date où la tendance l'atteint.

C'est une **version modifiée d'[openGym](https://github.com/DuarteSantos8/openGym)** (© Duarte Santos et contributeurs,
licence AGPL-3.0). Ce dossier contient tout ce que Repline ajoute ou change, et de quoi reconstruire l'app à l'identique :
c'est la « source correspondante » que la licence demande de publier. Voir [NOTICE.md](NOTICE.md) et [LICENSE](LICENSE).

- Site, confidentialité, assistance : https://repline-app.netlify.app
- Identifiant : `com.padelup.repline` · achat unique : `com.padelup.repline.pass` (29,99 $, 5 séances gratuites avant ; offre de lancement −50 % : 14,99 $ jusqu'au 1er janvier 2027 inclus)

## Ce que Repline apporte en plus d'openGym

| | |
|---|---|
| **Lignes de force** (`app/src/lib/lift-goals.js`, `components/LiftLines.jsx`) | Les mouvements suivis, chacun en courbe de 1RM estimé, l'évolution sur 30 jours, un objectif chiffré et la date où la tendance des 12 dernières semaines l'atteint. |
| **Figure musculaire animée** (`components/MuscleMotion.jsx`) | Chaque exercice montre les muscles qu'il travaille, allumés et animés. Dessinée par l'app : aucun média sous licence. |
| **iPhone Duo** (`lib/display.js`, `repline-adaptive.css`, `ios/HingePlugin.swift`) | Fermé : mise en page resserrée. Ouvert : deux pages, la gouttière sur la pliure, les feuilles et le dock sur la page de droite. Posé sur le banc, plié à moitié, pendant une séance : la moitié debout devient un tableau d'affichage (exercice, muscles, chrono), les commandes restent sur la moitié à plat (`components/FoldStage.jsx`). |
| **iPad** | Deux pages, dock centré, feuilles en panneau. |
| **Habillage et animations** (`repline.css`, `repline-motion.css`) | Thème graphite et braise, police Outfit, dock flottant, entrées en cascade, courbes qui se tracent, chiffres qui comptent, écran d'accueil animé. Tout respecte « Réduire les animations ». |
| **Achat unique** (`lib/pass.js`, `components/Paywall.jsx`, `ios/PassPlugin.swift`) | StoreKit 2, non consommable. 5 séances gratuites, puis le Pass. Pas d'abonnement, pas de pub, pas de compte. |
| **Offre de lancement** (`app/src/lib/offer.json`) | Un seul fichier : l'app y lit le bandeau « −50 % jusqu'au… » de l'écran d'achat, `tools/iap.py` y lit le prix à mettre dans l'App Store et programme le retour au prix normal le lendemain de la fin. Passé cette date, le bandeau disparaît tout seul. |
| **26 langues** (`app/locales/*.json`) | Les textes propres à Repline, dans toutes les langues d'openGym (dont japonais, chinois simplifié et traditionnel, coréen, arabe). L'app suit la langue du téléphone dès le premier écran (openGym restait en anglais sans serveur). |

## Comment l'app est construite

Repline ne copie pas le code d'openGym dans ce dépôt : il est récupéré au commit épinglé dans `upstream.env`, puis ce
dossier est posé dessus.

```
repline/assemble/prepare.sh <dossier de travail>
```

1. clone openGym au commit de `upstream.env` ;
2. `assemble/apply.mjs features` : copie `app/src`, `app/public`, `app/ios` et retouche une quinzaine de fichiers d'openGym
   (chaque retouche échoue bruyamment si le code d'origine a bougé, pour ne jamais produire une app à moitié modifiée) ;
3. `assemble/apply.mjs brand` : nom, identifiants (`com.padelup.repline`, groupe d'apps, schéma `repline://`), couleur, icône ;
4. construit la couche web (`VITE_MOBILE=1 vite build`) et la copie dans le projet iOS (Capacitor) ;
5. sur Mac : ajoute l'app Apple Watch, les widgets et les fichiers natifs de Repline au projet Xcode.

Mettre openGym à jour : changer `UPSTREAM_SHA`, relancer, corriger les retouches qui ne s'appliquent plus.

`TESTS=1` lance les tests de Repline dans l'outillage d'openGym. La suite complète d'openGym passe aussi, sauf les tests
qui vérifient ce que Repline retire exprès (médias, liens de don, décor saisonnier, icônes alternatives).

## Les images et animations des exercices

Les images et animations d'openGym viennent de **Gym visual** et ne sont licenciées qu'à openGym. Repline n'en embarque
donc **aucune** par défaut et affiche sa propre figure musculaire animée. Une fois ta propre licence achetée sur
gymvisual.com (pour une app commerciale), deux façons de les remettre : cocher « Inclure les images et animations » en
lançant le workflow, ou créer la variable de dépôt `REPLINE_MEDIA=1`. Ne l'active pas avant d'avoir la licence.

### Les dessins des mouvements (libres)

Sans Gym visual, 237 exercices classiques (développés, squats, soulevés de terre, tractions, curls, extensions…) montrent
quand même leur mouvement : deux dessins au trait, le départ et l'arrivée, que l'app alterne au rythme d'une répétition
(`app/src/components/MoveClip.jsx`). Ils viennent d'**Everkinetic** (github.com/everkinetic/data, créé par Greg Priday),
sous licence **CC BY-SA 4.0** : usage commercial permis, à condition de créditer l'auteur (Réglages → À propos, et
`NOTICE.md`) et de laisser les dessins sous la même licence (ils sont dans ce dépôt public, `app/public/moves`).

La correspondance exercice → dessin est faite à la main dans `tools/moves.py`, chaque paire contrôlée à l'œil : pas de
rapprochement approximatif, un mauvais dessin enseignerait un mauvais geste. Les autres exercices gardent la figure
musculaire animée. Pour régénérer :

```sh
git clone --depth 1 https://github.com/everkinetic/data /tmp/everkinetic
pip install potracer pillow numpy && npm i -g svgo
SVGO=$(command -v svgo) python3 repline/tools/moves.py /tmp/everkinetic
```

Sources écartées : `free-exercise-db` / `wrkout/exercises.json` (photos aspirées du web, leur propre guide déconseille
l'usage commercial) et les jeux de GIF « ExerciseDB » (ce sont les animations de Gym visual, sous sa licence).

## Publier

| Workflow | Rôle |
|---|---|
| `Repline - préparation` | crée les 4 identifiants (app, widgets, montre, widgets de la montre), leurs capacités, le groupe de test interne |
| `Repline - TestFlight` | assemble, compile sur Xcode 27.1, signe, envoie sur TestFlight si la fiche existe |
| `Repline - TestFlight`, case « watch_shots » | ne compile pas pour TestFlight : fait les captures de l'app Apple Watch dans un simulateur (branche `ci-repline-watch`), qu'Apple exige avec un build qui contient l'app montre ; elles sont ensuite copiées dans `store/watch-<langue>-N.png` |
| `Repline - achat` | crée l'achat « Repline Pass » (prix, textes, pays) |
| `Repline - voix de la vidéo` | la voix de la vidéo (Kokoro), une phrase par scène, dans la branche `ci-repline-voice` |

Quatre choses ne se font qu'à la main, une seule fois, parce qu'Apple ne les ouvre pas à l'API :

1. **la fiche** de l'app sur App Store Connect (identifiant `com.padelup.repline`) ;
2. **le groupe d'apps** `group.com.padelup.repline` : developer.apple.com → Certificates, Identifiers & Profiles →
   Identifiers → menu « App Groups » → **+** ; puis, menu « App IDs », dans chacun des 4 identifiants
   (`com.padelup.repline`, `.widgets`, `.watchkitapp`, `.watchkitapp.widgets`) : ligne « App Groups » → **Configure** →
   cocher le groupe → Continue → Save. Sans cela, la signature échoue avec « Authentication failed » puis
   « No profiles for 'com.padelup.repline…' were found » : avec une clé API, Apple refuse à Xcode la requête sur les
   groupes d'apps (visible dans le journal détaillé que le workflow affiche quand la signature échoue).

3. **la déclaration « dispositif médical réglementé »** (App Store Connect → Repline → Informations sur l'app) :
   répondre Non. Sans elle la soumission est refusée
   (`CANNOT_SUBMIT_MISSING_REGULATED_MEDICAL_DEVICE_APP_DECLARATION`) ;
4. **la confidentialité de l'app** (App Privacy) : « aucune donnée collectée », puis Publier.

La mise en production passe par les workflows communs du dépôt : `ASC - fiches multilingues` (app `repline`, textes de
`tools/meta/repline.json`) puis `Clapet - mise en production` (app `repline`, numéro du build ; `submit` = 1 pour
envoyer à la vérification). Les captures de `store/` viennent de `store/shots.js` (iPhone, iPhone Duo, iPad) et du
simulateur de montre.

À faire à la main, une fois : créer la fiche **Repline** sur App Store Connect (identifiant `com.padelup.repline`), l'API
d'Apple ne le permet pas. Les secrets sont ceux des autres apps du dépôt (`ASC_KEY_ID`, `ASC_ISSUER_ID`,
`ASC_PRIVATE_KEY`, `APPLE_TEAM_ID`).

Le site (`site/`) est sur Netlify (`repline-app`).

## La vidéo (`promo/`)

`repline-promo-en.mp4` et `repline-promo-fr.mp4` : 36,1 s, 1200 × 1200, 30 images par seconde, sur le modèle des vidéos de Foldly et de Foldboard (`clapet/tools/video/render/foldboard-promo.html`) : la même page claire, les mêmes coupes, la même musique. Rien n'y est filmé à la main :

1. `capture.js` filme les vrais écrans de l'app (la build web) image par image, en faisant avancer ses animations CSS ;
2. `promo.html` les pose sur le modèle 3D articulé de l'iPhone Duo (`models/duo.glb`), un iPhone et un iPad (`devices.js`) ;
3. `render.js` photographie chaque image de la scène et les passe à ffmpeg ;
4. `mix.py` prend la musique et, si elle existe, la voix de chaque scène (workflow « Repline - voix de la vidéo », branche `ci-repline-voice`).

Le modèle et la musique ne sont pas dans `main` (trop lourds), ils viennent des branches où ils vivent déjà :

```
cd repline/promo && mkdir -p models out
git show origin/ci-foldboard-video-src:duo.glb > models/duo.glb
git show origin/ci-foldly-music-stem:music.wav > out/music.wav
node capture.js <url de la build> <état de démo.json> [fr-FR]     # src/ ou src-fr/
(cd ../.. && python3 -m http.server 4180) &                        # à la racine du dépôt
node render.js http://localhost:4180 en out/video-en.mp4
python3 mix.py en out/mix-en.wav
ffmpeg -i out/video-en.mp4 -i out/mix-en.wav -c:v copy -c:a aac -b:a 192k -shortest repline-promo-en.mp4
```

## Ce qui n'a pas pu être vérifié sans Mac

Tout le web (mise en page Duo/iPad, animations, achat en mode démo, tests) est vérifié ici. Le natif ne l'est pas tant
que le premier build n'a pas tourné : compilation de `PassPlugin.swift` et `HingePlugin.swift`, lecture de la charnière
depuis une vue SwiftUI d'un point dans l'écran Capacitor, signature avec le groupe d'apps et HealthKit, app Apple Watch.

## Limites connues

- Quelques fonctions passent encore par le site d'openGym (bibliothèque de routines partagées, liens de partage).
- Pas de Garmin, pas d'étiquettes NFC, pas d'icônes alternatives, pas de packs d'animations haute définition.
- Les objectifs des Lignes de force sont gardés sur l'appareil, hors de l'export d'openGym.
- La version affichée dans l'app reprend celle d'openGym (« basé sur openGym v… ») ; la version App Store est 1.0.0.
