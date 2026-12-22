# Promo RetroFold (voix anglaise, 1920×1080, 34 s)

Typographie animée, coupes sur le temps (120 BPM), consoles détourées depuis les captures de `retrofold/store`.

1. Voix : `python voix.py DOSSIER_KOKORO am_michael` (kokoro-onnx ; lit `script.json`, écrit `am_michael/*.wav` et `durees.json`).
2. Minutage : `python plan.py am_michael/durees.json params.json`.
3. Consoles détourées : `PROMO=. python decoupe1.py` puis `PROMO=. python decoupe2.py` (rembg ; écrit `film/img/*-c.png`),
   et l'icône de l'app copiée en `img/icon.png`. `film.html`, `render.js`, les polices et `img/` vont dans le même dossier
   (les polices Silkscreen sont celles de l'app).
4. Images : `node render.js images params.json tout` (Playwright).
5. Son : `python audio.py params.json am_michael son.wav` (musique chiptune synthétisée ici, bruitages, voix).
6. Montage : `ffmpeg -framerate 30 -i images/f%05d.jpg -i son.wav -c:v libx264 -pix_fmt yuv420p -crf 18 -af loudnorm=I=-15 -c:a aac promo.mp4`.

Outfit : SIL Open Font License 1.1.
