# Le film d'Hélium

25,5 s, en anglais, 1080 × 1350 (4:5), 60 images par seconde : le format qui prend le plus de place dans les fils de X et de Reddit.

Chaque point est une pilule. Les questions du matin lâchent leur point, les pilules tombent dans le sachet du jour ; à la
fin « Did I take it? » devient « I did. », et la pilule se pose sur le « i » d'Hélium.

- `sim/` compile la scène de l'app (`Stage.swift`, sans SwiftUI) et la joue image par image → `data/scene.json`.
- `film.js` redessine cette scène avec le shader de l'app (`data/core.glsl`, tiré de `Shaders.metal`) ; les textes et les boutons sont redessinés à ses mesures.
- `sound.py` pose la musique et les bruits ; les chocs des pilules sont lus dans la physique.

```sh
export CINETIC=<cinetic>/skills/cinetic-studio/scripts PY=<python avec numpy, scipy, pillow, opencv, playwright>
film/build.sh                       # images et son → out/helium-en-x-reddit.mp4 (environ 1 min 30)
PIC=1 film/build.sh                 # le son seul
SCENE=1 SWIFTC=swiftc film/build.sh # rejoue d'abord la scène, si l'app ou la chute a changé
```

Ouvrir `index.html?t=8.5` (servi en local) montre l'image à 8,5 s.
