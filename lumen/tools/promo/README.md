# Vidéo promo

Une vidéo d'environ 35 secondes, en typographie animée, avec du vrai jeu dans une maquette de téléphone.
Trois langues (anglais, japonais, chinois), deux formats (vertical 1080×1920, paysage 1920×1080).

Rien n'est filmé : le **vrai jeu** tourne dans un navigateur, un joueur simulé vise et tire, et une pièce
dessinée (`tools/shots/room.html?live=1`) remplace la caméra en suivant le regard. La vidéo l'indique à l'écran
(« Real gameplay · simulated room »). La musique et les bruitages sont ceux du jeu ; la voix off est produite par
Kokoro, un modèle de synthèse vocale libre qui tourne sur la machine.

## Refaire la vidéo

```bash
PASS_DEV_TOKEN=dev PORT=8791 node server/index.js &          # le jeu
D=/chemin/de/travail

SEED=11 node tools/promo/capture.mjs $D/clips                 # 1. les images du jeu (5 clips × 3 langues)
OUT=$D/sons node tests/audio.mjs                              # les sons et la musique du jeu, en fichiers

python3.12 -m venv venv && . venv/bin/activate                # 2. la voix off
pip install "kokoro>=0.9.4" "misaki[en,ja,zh]" "torch==2.6.0" soundfile scipy && python -m unidic download
python tools/promo/voix.py $D/voix

for l in en ja zh; do
  node tools/promo/render.mjs $D $l v plan                    # le plan : scènes calées sur les temps de la musique
  python tools/promo/mix.py $D $l $D/sons                     # 3. la bande-son (-14 LUFS)
  node tools/promo/render.mjs $D $l v                         # 4. le montage vertical
  node tools/promo/render.mjs $D $l h                         #    et paysage
done
```

Les textes (voix, titres, étiquettes) sont dans `textes.json`. `STILLS=0,5.6,12 node tools/promo/render.mjs …`
sort quelques images au lieu de la vidéo, pour vérifier une mise en page.

## La scène Apple Watch

Le clip `wrist` est une vague 12 que le joueur simulé laisse d'abord l'entourer. À chaque image, la capture note le
paquet que l'iPhone enverrait à la montre (`public/js/watch.js`, le même code que dans l'app). L'écran de la montre est
redessiné à partir de ces paquets, aux mesures relevées sur le simulateur de montre ; la vibration (image et son) tombe
quand une menace apparaît hors du champ de vision, selon la règle de l'app. La vidéo l'indique à l'écran
(« Real gameplay · simulated room and watch screen »). `SEED` rejoue la même vague dans les trois langues.

## Ce qui est vérifié, et ce qui ne l'est pas

- Les voix sont relues par un logiciel de reconnaissance vocale (Whisper), seules puis dans le mixage : le texte
  est reconnu dans les trois langues. Personne ne les a écoutées avant livraison, et un locuteur natif devrait
  valider le japonais et le chinois (ton, naturel) avant une campagne.
- Niveau sonore mesuré : -14 LUFS, crêtes à -1,5 dB.
- La pièce est dessinée : pour une publicité, de vraies images de joueurs filmés convaincront davantage.
