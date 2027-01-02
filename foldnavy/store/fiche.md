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

La description saisie à la création de la fiche datait d'avant le jeu en ligne : c'est le seul texte que
`release.py` remplace (`listing.outdated`).

## 3. À répondre sur le site d'Apple (l'API ne le permet pas)

| Page | Réponse |
| --- | --- |
| Confidentialité de l'app | « Non, nous ne collectons pas de données », puis **Publier** |
| Conformité de l'app, Chine continentale (si demandé) | Ni contenu généré par IA, ni messagerie |

Le jeu en ligne passe par Game Center : ce qu'Apple y reçoit n'est pas une collecte de notre part.

## 4. Envoyer, retirer, lire

Flux « FoldNavy - fiche », lancé à la main :

- `submit` à 1 : envoie la version, le Pass et le classement à la vérification d'Apple, si rien ne manque ;
- `withdraw` à 1 : retire la demande de la vérification ;
- `status` à 1 : lit seulement où en sont la fiche, la vérification, les builds et l'achat ;
- `build` : le numéro du build à publier (vide : le plus récent qui soit prêt).

Le rapport est sur la branche `ci-foldnavy-fiche`.
