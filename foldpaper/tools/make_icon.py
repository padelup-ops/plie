#!/usr/bin/env python3
"""Dessine l'icône de Foldpaper : un dégradé en vagues sur deux volets, pliés au milieu.

    python3 tools/make_icon.py   # écrit App/Assets.xcassets/AppIcon.appiconset/Icon.png
"""
import os
import numpy as np
from PIL import Image

N = 1024
y, x = np.mgrid[0:N, 0:N].astype(np.float64) / N
# Bandes obliques déformées, comme l'effet Wave de l'app
t = (x * 0.8 + y * 1.25) * 2.2 + 0.35 * np.sin(x * 5.0 + 1.3) + 0.25 * np.sin(y * 7.0)
v = 0.5 + 0.5 * np.sin(t * np.pi)
stops = np.array([[255, 214, 64], [255, 122, 36], [240, 48, 120], [92, 44, 190]], dtype=np.float64)
pos = v * (len(stops) - 1)
i = np.clip(pos.astype(int), 0, len(stops) - 2)
f = (pos - i)[..., None]
rgb = stops[i] * (1 - f) + stops[i + 1] * f
# La pliure : le volet de droite un peu plus sombre, une arête claire au milieu
shade = np.where(x > 0.5, 0.86 + 0.14 * np.clip((x - 0.5) * 6, 0, 1), 1.0)
rgb *= shade[..., None]
ridge = np.exp(-((x - 0.5) / 0.004) ** 2)[..., None]
rgb = rgb * (1 - 0.55 * ridge) + 255 * 0.55 * ridge
out = os.path.join(os.path.dirname(__file__), "..", "App", "Assets.xcassets", "AppIcon.appiconset", "Icon.png")
Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB").save(out, optimize=True)
print(os.path.normpath(out))
