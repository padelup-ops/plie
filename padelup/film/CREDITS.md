# PadelUp — film de démonstration

- Format : 1080 × 1920 (portrait), 60 i/s, 27,5 s, H.264 + AAC stéréo 48 kHz, −14,5 LUFS.
- Images de l'app : captures réelles, image par image, de l'app de test (mode sombre), produites par
  `test/film_capture_test.dart` du dépôt de l'app (branche `test/radar`). Noms de clubs et de joueurs : exemples.
- Montage : `film.py` (outils de rendu : Cinetic Studio, https://github.com/Leonxlnx/cinetic).
- Police : Inter 4.1 (SIL Open Font License) — https://rsms.me/inter/
- Bruitages : synthétisés pour ce film par `sfx.py` (aucun enregistrement tiers).

## Musique — crédit obligatoire partout où la vidéo est publiée

So Good by LiQWYD | https://www.liqwydmusic.com
Royalty Free Music by https://www.free-stock-music.com
Creative Commons / Attribution 3.0 Unported License (CC BY 3.0)
https://creativecommons.org/licenses/by/3.0/deed.en_US

Source : https://www.free-stock-music.com/liqwyd-so-good.html (licence vérifiée sur cette page).
Le morceau est monté : mesures 9 à 19 du morceau, puis sa dernière mesure pour finir avec lui.

## Refaire le film

1. Captures : `FILM_OUT=<dossier>/takes FILM_FONTS=<Inter>/extras/ttf flutter test test/film_capture_test.dart --tags film`
2. `python sfx.py` puis `python film.py picture out/picture.mp4` et `python film.py master out/picture.mp4 out/padelup-demo.mp4`
