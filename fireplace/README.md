# Fireplace

Un feu de cheminée pour l'iPhone Duo. Posé à moitié plié sur une table, le volet debout devient le mur
(la cheminée en briques, le foyer, les bûches, les flammes) et le volet couché devient le sol (l'âtre, le parquet,
le tapis, un chat qui dort). L'app est faite pour l'iPhone Duo seulement (iPhone uniquement, pas d'iPad) : Duo fermé, l'écran extérieur invite à l'ouvrir ; un autre iPhone voit la même invitation et un aperçu. Tourner le téléphone donne du relief au foyer (gyroscope).

Reconstruit d'après une vidéo de l'app d'origine, dont le dépôt a été perdu.

## Ce que fait l'app

- Le feu est dessiné en direct, jamais deux fois le même. Toucher le feu l'attise (flammes, étincelles, craquements, vibration).
- Le chat respire, remue une oreille, rêve. Le caresser le fait ronronner (son et vibrations).
- Toucher l'écran ailleurs fait apparaître trois réglages pendant cinq secondes : son, chat, veille (15, 30, 60, 120 minutes).
- L'écran reste allumé tant que le feu brûle. À la fin de la veille, il ne reste que des braises et l'écran peut s'éteindre.
- Le son se mêle à la musique qui joue déjà et respecte le bouton silence.
- Aucune donnée collectée, aucun réseau, aucun achat.

## Organisation

```
project.yml              le projet Xcode, généré par XcodeGen (`xcodegen generate`)
Fireplace/
  FireplaceApp.swift     l'app, l'écran, les trois réglages
  Hearth.swift           le foyer : réglages, veille, sons, vibrations, charnière, pont avec la scène
  Web/index.html         toute la scène, dans un seul shader (WebGL 2), et ce que les doigts touchent
  Sounds/                le feu, les craquements, le ronronnement (calculés par tools/sounds.py)
  Assets.xcassets/       l'icône (tools/icon.py) et le fond noir du lancement
store/release.json       ce que la mise en production doit faire (version, build, envoi à Apple)
tools/
  preview.js             dessine la scène dans Chromium : `node fireplace/tools/preview.js image.png 535 760 "t=12"`
  sounds.py  icon.py     fabriquent les sons et l'icône
  site.py                les pages d'assistance et de confidentialité (clapet/tools/site/fireplace)
  setup.py               identifiant de l'app et groupe de testeurs sur App Store Connect
  listing.py release.py  la fiche App Store et l'envoi à la vérification d'Apple
```

## La scène

L'écran est coupé à la pliure. Au-dessus, le mur vu de face : le foyer est un vrai renfoncement, dessiné en perspective
depuis un œil placé devant et au-dessus (côtés, fond, sol de cendres, bûches et grille trouvés en avançant le long du
regard, trois nappes de flammes l'une derrière l'autre). En dessous, le sol vu d'en haut, éclairé par le feu à travers
l'ouverture (l'ombre du seuil et des jambages est douce parce que les flammes sont hautes).

Les longueurs sont en « U », la largeur du téléphone tenu debout. Paramètres de l'adresse pour les essais :
`t` (un instant figé), `level` (0 braises, 1 feu), `cat` (0 ou 1), `split` (où passe la pliure), `scale`.

## Envoyer

| Workflow | Quand | Ce qu'il fait |
|---|---|---|
| Fireplace - TestFlight | à chaque changement de l'app | sur `main` : compile, signe, envoie sur TestFlight ; sur `claude/**` : vérifie que l'app compile |
| Fireplace - captures | sur `claude/**`, ou à la main | lance l'app sur les simulateurs et publie les écrans (branche `ci-fireplace-shots`) |
| Fireplace - préparation | à la main | crée l'identifiant `com.padelup.fireplace` et le groupe de testeurs |
| Fireplace - mise en production | à chaque changement de la fiche | remplit la fiche App Store ; envoie à Apple si `store/release.json` dit `"submit": true` |

La fiche de l'app doit être créée une fois à la main sur App Store Connect (Apple ne le permet pas autrement) :
Mes apps > + > Nouvelle app, iOS, identifiant de lot `com.padelup.fireplace`, SKU `fireplace-001`.
