# Foldpaper — origin and licences

Foldpaper is built from **Shader Lab** by Fede Sánchez, https://github.com/fedesanchez0/shader-lab, released under
the MIT Licence (`LICENSE`, kept as it came). The commit it was taken from is in `UPSTREAM`.

## What was taken

`App/` and `Tests/` as they were at that commit: the SwiftUI app, its Metal shaders (`App/Shaders.metal`, and the
copy the Code tab shows, `App/ShaderSource.txt`), the iPhone Duo hinge handling and the tests.

## What was left out, and why

| Left out | Reason |
|---|---|
| The **Rain** effect: its section of `Shaders.metal`, its entry in the catalogue, its drag gesture and `PhotoGlow` | It adapts "Heartfelt" by Martijn Steinrucken (BigWings), CC BY-NC-SA 3.0: no commercial use |
| Apple's macOS wallpapers (`10-6` … `13-dark`) and the Clownfish photo | They are Apple's; Shader Lab ships them for demonstration only |
| Shader Lab's icon, its name and the "Bitrig" default texts | They are the author's own marks |
| The Fractal's Title option (it prints the title of the book *Geometry of Grief*) | Someone else's title on a wallpaper; the value is still passed to the shader, at 0 |
| The Apple TV, Apple Vision Pro and Apple Watch apps, the UI tests and the documentation videos | This app is for iPhone |

## What was added

- `App/DuoWallpaperPair.swift` and the export in `ContentView.exportCanvas`: on an iPhone Duo, an export saves two
  images, one for the outer display and one for the inner, rendered from the same shader at the same instant.
- `project.yml` (XcodeGen), `tools/make_icon.py` and the icon it draws.

## Other credits, as Shader Lab gives them

- The `remap` helper follows paper-design/shaders (Apache 2.0), https://github.com/paper-design/shaders. Mesh
  Gradient, Grain Gradient, Dithering, Heatmap and Fluted Glass are effects that library also offers.
- Fluted Glass: the progressive falloff along the flutes follows a technique by Janum Trivedi.
- Sphere uses GGX (Cook–Torrance) specular; Dithering uses an 8×8 Bayer matrix.
- `App/Resources/val-toch-BHeQQmZM8jE-unsplash.jpg` is by Val Toch, https://unsplash.com/photos/BHeQQmZM8jE, under
  the Unsplash License.

Apple, iPhone and iPhone Duo are trademarks of Apple Inc. Foldpaper isn't affiliated with or endorsed by Apple, nor
by the author of Shader Lab.
