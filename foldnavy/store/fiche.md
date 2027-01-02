# FoldNavy : la fiche App Store

Fiche « FoldNavy : 3D battleship », identifiant `com.padelup.duonavy` (créé avant que le jeu ne prenne son nom), SKU
`duonavy3d`. Les longueurs des textes sont vérifiées par `python3 foldnavy/tools/listing.py`.

## 1. Ce qui a été saisi à la main, et qui n'est jamais remplacé

Nom et sous-titres (« Hologram sea battle », « Bataille navale en hologramme »), langues anglaise et française,
gratuité dans tous les pays, catégories (Jeux : jeux de société, stratégie), classification 9+, copyright, mots-clés,
et l'achat intégré **Pass FoldNavy** (`com.padelup.duonavy.pass`, achat unique, 1,99 $ / 1,99 €) avec ses textes.

## 2. Ce que les outils remplissent (flux « FoldNavy - fiche »)

| Outil | Ce qu'il fait |
| --- | --- |
| `tools/iap.py` | Pass : pays, note pour la vérification, capture de vérification (`store/iap-review.png`) |
| `tools/links.py` | Adresses des pages : confidentialité et assistance, par langue |
| `tools/captures.py` | Affiches de `store/en` et `store/fr` : iPhone 6,7 pouces, iPhone Duo (`duo/`), iPad 13 pouces (`ipad/`) |
| `tools/gamecenter.py` | Game Center et le classement « Ranked battles » (`foldnavy.rating`) |
| `tools/release.py` | Textes restés vides, droits sur le contenu, coordonnées et notes de vérification, build, Game Center lié à la version, sortie, puis l'envoi |

| Champ | Valeur |
| --- | --- |
| Politique de confidentialité | `https://foldnavy.netlify.app/en/privacy.html` (français : `/fr/privacy.html`) |
| Assistance | `https://foldnavy.netlify.app/en/` (français : `/fr/`) |
| Droits sur le contenu | Contenu de tiers sous licence : le modèle 3D de l'iPhone Duo de l'accueil, acheté à son auteur |
| Chiffrement | Aucun soumis à déclaration (comme dans Info.plist) |
| Sortie | `store/release.json`, `"release"` : `"auto"` (dès l'accord d'Apple) ou `"manual"` |

Les pages sont celles de `foldnavy/site`, publiées sur Netlify (projet `foldnavy`). Les affiches sont composées par
`store/make.mjs` : le jeu lui-même, dessiné sur le modèle 3D de l'iPhone Duo.

La description saisie à la création de la fiche datait d'avant le jeu en ligne : `release.py` la remplace
(`listing.outdated`), ainsi que la description et les notes de vérification qu'il avait lui-même posées avant le mode
Face à face (`listing.stale_notes`). Un texte réécrit à la main est gardé.

## 3. À répondre sur le site d'Apple (l'API ne le permet pas)

| Page | Réponse |
| --- | --- |
| Confidentialité de l'app | « Non, nous ne collectons pas de données », puis **Publier** |
| Apps, FoldNavy, Général, **Conformité de l'app** (App Compliance), « AI-Generated or Synthetic Content », Modifier | Apple demande si l'app offre un service de génération par IA en Chine continentale (chatbot, génération d'image ou de vidéo, modification de voix ou de visage). Le jeu n'en offre aucun. |
| Même page, « Security Assessment », Modifier | Apple demande si l'app a des fonctions soumises à une évaluation de sécurité en Chine continentale (exemples donnés : diffuser du contenu généré par IA, messagerie chiffrée de bout en bout). Le jeu n'a ni messagerie ni contenu publié par les joueurs. À savoir avant de répondre : sa musique et ses bruitages ont été créés avec un outil d'IA (ElevenLabs). |

Ces deux déclarations ne peuvent être faites que par le titulaire du compte ou un administrateur (aide d'Apple,
« View China mainland compliance information »). Répondre « Non » ne demande aucun document ; « Oui » demande des
numéros d'enregistrement et des pièces chinoises.

Le jeu en ligne passe par Game Center : ce qu'Apple y reçoit n'est pas une collecte de notre part.

Tant que ces trois réponses manquent, Apple refuse l'envoi (`APP_DATA_USAGES_REQUIRED`, `SECURITYASF…`,
`AIGENERATE…` dans `release.txt`). Une fois faites, relancer le flux avec `submit` à 1.

## 4. Envoyer, retirer, lire

Flux « FoldNavy - fiche », lancé à la main :

- `submit` à 1 : envoie la version, le Pass et le classement à la vérification d'Apple, si rien ne manque ;
- `withdraw` à 1 : retire la demande de la vérification ;
- `status` à 1 : lit seulement où en sont la fiche, la vérification, les builds et l'achat ;
- `build` : le numéro du build à publier (vide : le plus récent qui soit prêt) ;
- `beta` à 1 : ouvre la bêta externe sur TestFlight avec ce build, sans toucher à la fiche (voir plus bas).

Le rapport est sur la branche `ci-foldnavy-fiche`.

## 5. La bêta externe

`tools/beta.py` (flux « FoldNavy - fiche », `beta` à 1, `build` au numéro voulu) crée le groupe de testeurs externes
« FoldNavy bêta », lui donne un lien public limité à 25 places (`BETA_LIMIT`), y ajoute le build, complète les
informations de test (description, pages, coordonnées reprises de la fiche) et envoie le build à la vérification bêta
d'Apple. Relancé plus tard, il dit seulement où en est la bêta (`beta.txt`).

Apple ne vérifie qu'un build d'une version à la fois : un build envoyé pendant qu'un autre attend est ajouté au
groupe mais pas à la vérification, et le flux finit en échec pour le dire. Il suffit de le relancer une fois la
première vérification finie. Pour ne pas attendre : `expire` au numéro du build qui occupe la place. Apple ne
supprime pas un build ; expiré, il est retiré de TestFlight pour de bon et sa vérification est annulée.

Le lien public n'est pas dans le rapport, qui est public : il se lit dans App Store Connect, TestFlight, groupe
« FoldNavy bêta », et s'envoie en message privé aux personnes choisies (`store/reddit-beta.md`). Il ne s'ouvre aux
testeurs qu'une fois le build accepté par Apple.

L'adresse pour les retours, que les testeurs voient dans TestFlight, n'est jamais inventée : l'outil garde celle de
l'app, sinon reprend celle qu'une autre app du compte montre déjà à ses testeurs, sinon s'arrête et demande de la
saisir (TestFlight, Informations de test).

`store/release.json` dit quand la version sort : `"release": "auto"` (dès l'accord d'Apple, le choix en place) ou
`"manual"` (elle attend qu'on appuie sur « Publier »). Le réglage s'applique aussi à une version déjà partie à la
vérification ; et si Apple l'a approuvée en sortie manuelle alors que le plan dit `"auto"`, le flux demande sa mise
en vente.
