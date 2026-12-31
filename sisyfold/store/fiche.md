# Sisyfold : la fiche App Store

Les longueurs sont vérifiées contre les limites d'Apple par `python3 sisyfold/tools/listing.py` (les textes viennent
de ce fichier ; `--fiche` réécrit les tableaux ci-dessous).

## 1. L'identifiant de l'app

`com.padelup.sisyfold` est créé par `sisyfold/tools/setup.py` (flux « Sisyfold - fiche »). Rien à cocher.

## 2. Créer la fiche (à la main : l'API d'Apple ne le permet pas)

appstoreconnect.apple.com → **Apps** → **+** → **Nouvelle app**

| Champ | Valeur |
| --- | --- |
| Plateformes | iOS |
| Nom | `Sisyfold – Sois la colline` |
| Langue principale | Français |
| Identifiant de lot | `com.padelup.sisyfold` |
| SKU | `sisyfold-001` |
| Accès utilisateur | Accès complet |

Si Apple dit que le nom est déjà pris, en choisir un voisin (`Sisyfold : la colline`, par exemple) : les outils
gardent ce qui a été saisi à la main.

## 3. À répondre sur le site d'Apple (l'API ne le permet pas)

| Page | Réponse |
| --- | --- |
| Confidentialité de l'app | « Non, nous ne collectons pas de données », puis **Publier** |
| Classification par âge | « Violence de dessin animé ou fantastique » : Rare/Légère (Sisyphe dégringole et voit des étoiles). Tout le reste : Non / Aucun |
| Conformité de l'app, « Security Assessment » (Chine continentale) | Non : ni contenu généré par IA, ni messagerie |
| Conformité de l'app, « AI-Generated Content » (Chine continentale) | Non : aucune IA générative dans l'app |

## 4. Ce que les outils remplissent

Catégories (Jeux, Divertissement), droits sur le contenu, textes, adresses des pages, captures, copyright,
coordonnées et notes de vérification, build, prix (`store/release.json`, `"price"` en euros ; `"0"` : gratuite).
Rien ne part chez Apple tant que `"submit"` est à `false`.

| Champ | Valeur |
| --- | --- |
| Politique de confidentialité | `https://sisyfold.netlify.app/fr/privacy.html` (anglais : `/en/privacy.html`) |
| Assistance | `https://sisyfold.netlify.app/fr/` (anglais : `/en/`) |

L'App Store ne sait pas réserver une app au seul iPhone Duo : la fiche est celle d'une app iPhone. Les captures
« iPhone Duo » lui valent la mention Duo ; sur un iPhone sans charnière, le jeu se joue au doigt.

## 5. Textes

<!-- textes -->
### Textes : français

| Champ | Texte |
| --- | --- |
| Nom (26/30) | `Sisyfold – Sois la colline` |
| Sous-titre (30/30) | `Plie pour faire tomber Sisyphe` |
| Texte promotionnel (147/170) | `Sisyphe pousse son rocher vers le sommet. Toi, tu es la colline : plie ton iPhone Duo, la pente se dresse et tout dévale. Sans compte ni publicité.` |
| Mots-clés (100/100) | `duo,pliable,charnière,rocher,mythe,grec,mythologie,physique,arcade,drôle,antique,vase,pente,montagne` |

Description (1558/4000) :

```
Sisyphe pousse son rocher vers le sommet. D'habitude, c'est lui qu'on plaint. Ici, tu es la colline.

Sisyfold est un jeu fait pour l'iPhone Duo. La charnière est le pied de la colline : à plat, Sisyphe monte ; plie le téléphone, le versant se dresse sous ses pieds, il lâche prise et dévale avec son rocher jusqu'au bord de l'écran. Remets à plat : il se relève et recommence. Évidemment.

TU ES LA COLLINE
Pas de bouton, pas de manette : on joue en pliant le téléphone. Un pli franc au bon moment, et tout redescend.

DÉFI
Plus Sisyphe tombe de haut, plus tu marques. Une pente levée d'un coup compte double. Une chute tout près du sommet compte triple. Mais à chaque chute il pousse plus vite et tient des pentes plus raides. S'il atteint le sommet, il est libre : la partie est finie.

ÉTERNITÉ
Ni score ni fin. Au sommet, le rocher repart tout seul, comme dans le mythe. À laisser tourner, à plier de temps en temps.

UN VASE GREC QUI BOUGE
Figures noires sur argile, frise de grecques, olivier, colonne et couronne de laurier : tout est dessiné par le code, image par image. Une lyre joue, la pierre gronde, Sisyphe grommelle.

BON À SAVOIR
• Pensé pour l'iPhone Duo (iOS 27.1 ou plus récent), tenu couché, la charnière au milieu.
• Sur un iPhone sans charnière, glisse un doigt vers le haut : la colline se lève à l'écran.
• Si tu gardes le téléphone plié, Sisyphe attend au pied de la pente. Il n'est pas idiot.
• Français et anglais.

RIEN NE QUITTE TON TÉLÉPHONE
Pas de compte, pas de réseau, pas de publicité, pas d'achat, aucune donnée collectée.
```

### Textes : anglais (États-Unis)

| Champ | Texte |
| --- | --- |
| Nom (22/30) | `Sisyfold – Be the Hill` |
| Sous-titre (23/30) | `Fold to topple Sisyphus` |
| Texte promotionnel (136/170) | `Sisyphus pushes his boulder to the summit. You are the hill: fold your iPhone Duo, the slope rises and down he goes. No account, no ads.` |
| Mots-clés (96/100) | `duo,foldable,hinge,boulder,myth,greek,mythology,physics,arcade,funny,ancient,vase,slope,mountain` |

Description (1521/4000) :

```
Sisyphus pushes his boulder to the summit. Usually he is the one we feel sorry for. Here, you are the hill.

Sisyfold is a game made for iPhone Duo. The hinge is the foot of the hill: flat, Sisyphus climbs; fold the phone, the slope rises under his feet, he loses his grip and tumbles down with his boulder to the edge of the screen. Lay it flat again: he gets up and starts over. Of course he does.

YOU ARE THE HILL
No buttons, no controller: you play by folding the phone. One sharp fold at the right moment, and down it all goes.

CHALLENGE
The higher Sisyphus falls from, the more you score. A slope raised all at once counts double. A fall right below the summit counts triple. But after every fall he pushes faster and holds steeper slopes. If he reaches the summit, he is free: game over.

ETERNITY
No score, no end. At the summit the boulder rolls back on its own, as in the myth. Leave it running, fold now and then.

A GREEK VASE THAT MOVES
Black figures on clay, a meander frieze, an olive tree, a column and a laurel wreath: everything is drawn by code, frame by frame. A lyre plays, the stone rumbles, Sisyphus grumbles.

GOOD TO KNOW
• Designed for iPhone Duo (iOS 27.1 or later), held in landscape with the hinge in the middle.
• On an iPhone without a hinge, drag a finger up: the hill rises on screen.
• If you keep the phone folded, Sisyphus waits at the foot of the slope. He is no fool.
• English and French.

NOTHING LEAVES YOUR PHONE
No account, no network, no ads, no purchases, no data collected.
```

<!-- fin des textes -->

## 6. Notes pour la vérification d'Apple

Elles sont dans `sisyfold/tools/listing.py` (`REVIEW`), en anglais : comment jouer sur l'iPhone Duo, d'où vient
l'angle de la charnière, comment jouer sans charnière, et le fait que tout est dessiné et calculé par l'app.
