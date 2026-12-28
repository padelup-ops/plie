# Estran

Tu es la lune. La mer te suit.

Estran est un jeu de réflexion pour navigateur, au doigt, à la souris ou au clavier. On fait glisser la lune dans le ciel : la mer, simulée pour de vrai, monte sous elle, et il faut s'en servir pour ramener les bateaux au port avant l'aube. Dessiné dans l'esprit des bois gravés d'Henri Rivière.

- **Trente nuits** en cinq chapitres : hauts-fonds, ponts trop bas, châteaux de sable, nuages, cloches, clapets, deux bateaux pour une lune, et une baleine échouée. Trois étoiles et un temps à battre par nuit.
- **La marée du jour** : un estran nouveau chaque jour, le même pour tout le monde, avec la vraie phase de la lune. La lune tire plus fort en vives-eaux.
- **L'atelier** : on dessine son estran, on le fait vérifier, on le partage avec un code.
- En français et en anglais. Aucun compte, aucune publicité, aucune bibliothèque.

## Jouer en local

```sh
npm start        # puis http://localhost:8080
```

Il n'y a rien à installer ni à compiler : `public/` est le site, tel quel. N'importe quel hébergeur de fichiers statiques suffit.

| Geste | Effet |
| --- | --- |
| Glisser la lune, ou toucher le ciel | La lune vient sous le doigt |
| Descendre la lune | Elle tire plus fort |
| Glisser sous la mer | La lune bouge sans que le doigt la cache |
| Flèches, `R`, `Échap` | Déplacer la lune, recommencer, revenir |

## Comment c'est fait

| Fichier (`public/js/`) | Rôle |
| --- | --- |
| `sim.js` | La mer (équations de Saint-Venant à une dimension), les bateaux, les obstacles |
| `solver.js` | Le « gardien » : un robot qui cherche une traversée |
| `levels.js`, `solutions.js` | Les trente nuits et les traversées du gardien |
| `gen.js`, `moon.js`, `daily.js`, `daily-data.js` | La marée du jour : tirage, lune, table des jours vérifiés |
| `render.js`, `shaders.js`, `sprites.js`, `palettes.js` | L'image (WebGL2), les figures, les cinq ciels |
| `audio.js` | Tous les sons, fabriqués à la volée |
| `editor.js`, `code.js`, `solve-worker.js` | L'atelier et ses codes |
| `main.js`, `ui.js`, `store.js`, `i18n.js`, `print.js` | Écrans, sauvegarde, textes, estampe à garder |

La simulation n'utilise que des opérations dont le résultat est identique dans tous les navigateurs (`+ − × ÷ √`). Une partie se rejoue donc au bit près, et une traversée trouvée par le gardien vaut partout.

## Outils

```sh
npm test                               # simulation, niveaux, textes, marées du jour
npm run e2e                            # une vraie partie dans Chromium (demande Playwright)
node tools/check.mjs 6 raz grain       # ces niveaux sont-ils faisables ?
node tools/solutions.mjs 20 raz        # recalculer la traversée du gardien
node tools/daily.mjs 800               # préparer les marées jusqu'au 800e jour
```

Après avoir changé un niveau, relancer `tools/solutions.mjs` pour lui : les tests refusent un niveau dont la traversée ne se rejoue pas avec ses trois étoiles.

Après avoir changé `sim.js` ou `gen.js`, il faut tout recalculer, y compris les marées du jour (vider `DAYS` dans `daily-data.js` d'abord).

## À savoir

- La table des marées du jour commence le 14 décembre 2026. Au-delà de la période préparée, le jeu reprend un ancien jour, avec sa marée d'origine.
- Le coefficient affiché est une estimation à partir de quatre ondes de marée. Sur les six dates connues essayées, il tombe à 6 points près au plus. Il ne sert pas à naviguer.
- Polices : Federo et Alegreya Sans, sous licence SIL Open Font (textes dans `public/fonts/`).
