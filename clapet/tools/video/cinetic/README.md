# Foldly : le film de lancement (Cinetic)

Film de 24 secondes, 1920 × 1080, 60 images par seconde, avec musique et bruitages.
Le fichier livré est `clapet/promo/foldly-film-en.mp4`.

Réalisé avec [Cinetic Studio](https://github.com/Leonxlnx/cinetic) (licence MIT) : ses guides de mise en
scène, son plateau de rendu (`stage.py`) et ses contrôles du fichier final (`review.py`, `tempo.py`).

## L'idée

Tout se plie. Le trait de la charnière compte les plis, son arc devient l'anneau du compteur, puis les
captures de l'app s'ouvrent et se referment comme un Duo, sur le tempo (120 à la noire, un pli par temps fort).

| Temps | Phrase à l'écran | Image |
| --- | --- | --- |
| 0 s | Every fold, counted. | Le trait de charnière se ferme, le compteur passe à 1, 2, 3, 4 |
| 2 s | Foldly reads your iPhone Duo's hinge. | L'arc devient l'anneau, le compteur file jusqu'à 46 |
| 4 s | Set a daily limit. | Tout se range dans la carte du jour : limite 60, 14 restants |
| 6 s | Stay under it. | L'anneau passe à l'orange à 80 %, le compteur s'arrête à 59 |
| 8 s | See your week. | La carte se referme, la semaine s'ouvre, les barres montent |
| 10 s | Your month, day by day. | Le mois se déplie à droite, puis le calendrier |
| 12 s | Widgets on your Home Screen. | Quatre widgets arrivent sur l'écran d'accueil |
| 14 s | Themes to make it yours. | Classic, Night, Minimal |
| 16 s | Log what happens to your Duo. | Le carnet du Duo, repère par repère |
| 18 s | Dated, with your fold count. | Un repère en grand, le compte de plis souligné |
| 20 s | Foldly. The fold counter for iPhone Duo. Free on the App Store. | L'icône s'ouvre, le nom se pose |

## Ce qui est réel, ce qui est redessiné

- De 0 à 8 secondes, le compteur est **redessiné en vectoriel** d'après la carte du jour de l'app : mêmes
  proportions, mêmes couleurs, mêmes textes, même règle de couleur (vert, puis orange à 80 % de la limite).
  La police est Inter (licence OFL) à la place de SF Pro.
- De 8 à 20 secondes, tout est fait de **captures réelles** de l'app : `../render/tex/outer-*.jpg` et
  `assets/en-marks.png`. Les barres, le calendrier et les repères sont révélés par des caches, rien n'est retouché.
- L'icône est celle de l'app (`../../icon/duofolds.png`).

## Son

- Musique : originale, entièrement synthétisée par `foldly_score.py` (12 mesures en ré majeur). Aucun
  enregistrement tiers, donc aucun droit à créditer.
- Bruitages : les vrais sons de l'app (`clapet/Clapet/Sounds/clap.wav`, `pop.wav`, `soft.wav`), posés à
  l'image près sur chaque pli. Mixage à −14,5 LUFS, crête à −1,8 dBTP.

## Refaire le film

```sh
git clone --depth 1 https://github.com/Leonxlnx/cinetic /tmp/cinetic
python3 -m venv venv && . venv/bin/activate
pip install numpy scipy skia-python uharfbuzz opencv-python-headless
apt-get install -y ffmpeg fonts-inter libegl1          # FFmpeg avec libx264, la police Inter
export CINETIC=/tmp/cinetic/skills/cinetic-studio/scripts
python foldly_film.py sheet            # planche de contrôle dans out/
python foldly_film.py strip 464 500 2  # une transition, image par image
python foldly_film.py film v1          # out/foldly-film-v1.mp4 (environ 6 minutes)
python $CINETIC/review.py out/foldly-film-v1.mp4 --out out/review --web --launch \
    --edit edit.json --cues out/cues-v1.json --fps 60 --seconds 24 --size 1920x1080
```

Pour changer un texte : la liste `LINES` au début de `foldly_film.py`. Pour changer le rythme : les
constantes `CLAPS1`, `ROLL`, `SLOW`, `FAST` (en images, 30 par temps). `edit.json` est le découpage relu
par `review.py`.
