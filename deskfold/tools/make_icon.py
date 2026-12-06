#!/usr/bin/env python3
"""Dessine l'icône de Deskfold : l'iPhone ouvert comme un petit portable, l'écran en haut,
le clavier et le pavé tactile en bas, la pliure entre les deux.

    python3 tools/make_icon.py   # écrit app/DuoDesktop/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
"""
import os
import numpy as np
from PIL import Image, ImageDraw

S = 4            # dessiné 4 fois plus grand, puis réduit : des bords nets
N = 1024 * S

# Le fond : un dégradé du bleu nuit au bleu vif, en diagonale
y, x = np.mgrid[0:N, 0:N].astype(np.float64) / N
t = np.clip(0.55 * x + 0.75 * y, 0, 1)[..., None]
top, bottom = np.array([36, 110, 255.0]), np.array([12, 22, 78.0])
img = Image.fromarray((top * (1 - t) + bottom * t).astype(np.uint8), "RGB")
d = ImageDraw.Draw(img)


def box(x0, y0, x1, y1, r, fill):
    d.rounded_rectangle([x0 * S, y0 * S, x1 * S, y1 * S], radius=r * S, fill=fill)


# Le volet du haut : l'écran de l'ordinateur
box(172, 150, 852, 500, 44, (245, 248, 255))
box(196, 174, 828, 476, 24, (16, 24, 52))
# Une fenêtre et son pointeur
box(236, 214, 620, 420, 14, (44, 120, 255))
box(236, 214, 620, 252, 14, (96, 160, 255))
box(650, 214, 788, 300, 14, (40, 56, 104))
box(650, 320, 788, 420, 14, (40, 56, 104))
px, py = 560, 360
d.polygon([(px * S, py * S), (px * S, (py + 84) * S), ((px + 22) * S, (py + 62) * S),
           ((px + 40) * S, (py + 98) * S), ((px + 58) * S, (py + 90) * S), ((px + 40) * S, (py + 54) * S),
           ((px + 70) * S, (py + 54) * S)], fill=(255, 255, 255), outline=(16, 24, 52), width=5 * S)

# La pliure
box(172, 508, 852, 520, 6, (150, 176, 232))

# Le volet du bas : le clavier, puis le pavé tactile
box(172, 528, 852, 878, 44, (245, 248, 255))
key = (26, 38, 80)
for row in range(3):
    y0 = 560 + row * 58
    n = 9 - row % 2
    w, gap = 56, 14
    x0 = 512 - (n * w + (n - 1) * gap) / 2
    for k in range(n):
        box(x0 + k * (w + gap), y0, x0 + k * (w + gap) + w, y0 + 44, 10, key)
box(352, 746, 672, 846, 22, (44, 120, 255))

out = os.path.join(os.path.dirname(__file__), "..", "app", "DuoDesktop", "Assets.xcassets", "AppIcon.appiconset",
                   "AppIcon-1024.png")
img.resize((1024, 1024), Image.LANCZOS).save(out, optimize=True)
print(os.path.normpath(out))
