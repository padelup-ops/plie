# La démo du site

Une page, un iPhone Duo en 3D, et l'app qui répond sur ses deux écrans : la rosace, le pavé virtuel, les listes, le
détail, le pliage. Page statique, sans étape de construction ; aucun contact avec un autre site, aucune mesure d'audience.

| Fichier | Rôle |
| --- | --- |
| `../index.html`, `page.css`, `page.js` | la page, ses textes (fr, en, ja), la scène 3D, le doigt et la souris |
| `ecran.js` | l'écran de l'app : captures, rosace, pavé, pointeur ; ne dépend pas de la 3D (sans WebGL, il s'affiche à plat) |
| `duo.js` | l'iPhone Duo : relit le modèle, le plie, dit où le doigt touche les écrans |
| `duo.bin`, `duo-*.webp` | le modèle 3D acheté, allégé (12 Mo → 0,7 Mo) par `rosace/tools/duo3d.py` |
| `shots/` | les écrans et les zones touchables, faits par `rosace/tools/demo.py` |
| `three.min.mjs` | three.js r187 (licence MIT), la même copie que `lumen` |
| `fonts/` | Inter et Inter Display, réduites aux lettres utiles (licence OFL) |

## Le parti pris

Un studio clair, le téléphone au centre, une phrase, deux boutons. Le bleu n'appartient qu'au bouton rond de l'app et au
lien de téléchargement. La rosace et le pavé se découvrent en touchant le téléphone ; au clavier, deux boutons de plus
apparaissent. Un vrai bouton de l'app sans suite dans la démo le dit sous le téléphone.

## Le modèle 3D

L'iPhone Duo est le modèle articulé acheté pour les vidéos (`duo.glb`, branche `ci-foldboard-video-src`). L'original n'est pas
publié : le site ne reçoit qu'une version réduite à ce qu'il dessine, dans un format à lui, sans les fonds d'écran d'Apple.

    git show origin/ci-foldboard-video-src:duo.glb > duo.glb
    python rosace/tools/duo3d.py duo.glb

## Le lien vers l'App Store

L'app est publiée depuis le 1er janvier 2027 : `live: true` dans `page.js`, et le bouton mène à l'App Store. Avec `live: false`,
la page demanderait `/app-store.json`, que Netlify va chercher chez Apple (`../_redirects`), et le bouton dirait
« Bientôt sur l'App Store » tant qu'Apple ne répond pas.

## Refaire les écrans

Dans `rosace/ci.txt`, `devices=duo`, et dans `closed` comme dans `open` : `mois liste semaine tags accueil boite taches notes
echeances reglages roue roue-liste pave pave-dates image detail jour saisie scan nouveau nouvelle-tache nouvelle-note`. Puis, avec le
contenu de la branche `ci-rosace-tour` : `python rosace/tools/demo.py <dossier>` (`--zones` pour ne refaire que les zones touchables).
