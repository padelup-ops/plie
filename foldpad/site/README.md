# Site de Foldpad

Présentation, assistance et confidentialité (FR / EN), sur le modèle du site de Fold Holo. Pages statiques.

- `build.mjs` : les textes et la mise en page. `node build.mjs` réécrit `public/index.html`, `public/<langue>/index.html` et `public/<langue>/privacy/index.html`. L'adresse du site (balises `canonical` et de partage) se règle avec `SITE=https://… node build.mjs`.
- `public/assets/demo.js` : la démonstration du haut de page. Un iPhone Duo plié, dessiné par le code (aucun modèle acheté n'est publié), une page d'exemple sur la moitié relevée, le pavé de Foldpad sur la moitié à plat.
- `tools/demo.test.cjs` : vérifie la démonstration (souris, molette, gestes joués, doigts).
- `tools/make-images.cjs` : rend les images fixes et l'image de partage à partir de la démonstration.

Pour voir le site : `cd public && python3 -m http.server 8765`, puis http://localhost:8765/.
Mise en ligne : Netlify, dossier publié `public` (voir `netlify.toml`).
