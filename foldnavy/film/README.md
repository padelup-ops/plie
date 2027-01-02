# Le film de FoldNavy

Un film de 27,5 secondes pour présenter le jeu (1080 × 1350, 60 images par seconde, en anglais), rendu avec Cinetic Studio.
Rien n'est dessiné à la main : la page du film fait jouer une vraie partie au jeu lui-même, sur le modèle 3D de
l'iPhone Duo, et une caméra tourne autour.

| Fichier | Rôle |
|---|---|
| `index.html`, `film.js` | La page du film : le plan de tournage (ce que fait le joueur, la caméra, les textes) et le contrat de Cinetic Studio (`window.cinetic`). Le jeu tourne dans un cadre à part, en « mode film » (`?film`). |
| `page.py` | Assemble la page du film avec le jeu (`../Web`) dans un dossier de travail. La partie est toujours la même (`SEED`). |
| `cues.py` | Rejoue la partie sans la dessiner et relève ce qui sonne (`data/cues.json`). |
| `sound.py` | Compose la bande-son à partir de ce relevé et la pose sur les images. |
| `build.sh` | Fait tout : `CINETIC=<dossier scripts de Cinetic Studio> PY=<python> ./build.sh`. |
| `out/foldnavy-en-x-reddit.mp4` | Le film. |

Cinetic Studio vérifie qu'une image redessinée est identique à elle-même : le jeu en mode film ne dépend donc ni de
l'horloge ni du hasard du navigateur, et une image demandée plus tôt que la précédente fait rejouer la partie depuis
le début.
