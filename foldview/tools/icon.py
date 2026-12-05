"""FOLDVIEW CLOCK : dessine l'icône de l'app (1024 × 1024).

Une pièce quadrillée vue par une fenêtre, de biais (la perspective hors axe qui fait l'app), avec une horloge au fond.

python3 foldview/tools/icon.py
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "App", "Resources", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
S = 2048  # dessiné en double, puis réduit

# La fenêtre fait toute l'icône ; l'œil est en haut à droite, la pièce s'enfonce derrière.
W, H, D = 1.0, 1.0, 1.15
EYE = (0.26, 0.20, 1.9)


def project(x, y, z):
    """Le point (x, y, z) de la pièce (fenêtre centrée en 0, z négatif derrière) vu depuis EYE, en pixels."""
    t = EYE[2] / (EYE[2] - z)
    sx = EYE[0] + (x - EYE[0]) * t
    sy = EYE[1] + (y - EYE[1]) * t
    return ((sx / W + 0.5) * S, (0.5 - sy / H) * S)


def shade(z, base, far=0.22):
    k = 1 - (1 - far) * min(1, -z / D)
    return tuple(int(c * k) for c in base)


img = Image.new("RGB", (S, S), (8, 15, 26))
glow = Image.new("RGB", (S, S), (0, 0, 0))
d, g = ImageDraw.Draw(img), ImageDraw.Draw(glow)
LINE = (64, 190, 242)
x0, x1, y0, y1 = -W / 2, W / 2, -H / 2, H / 2
N = 6
steps = 24


def seg(a, b, width):
    """Un trait de la pièce, découpé en petits bouts pour s'assombrir avec la profondeur."""
    for i in range(steps):
        p = [a[k] + (b[k] - a[k]) * i / steps for k in range(3)]
        q = [a[k] + (b[k] - a[k]) * (i + 1) / steps for k in range(3)]
        color = shade((p[2] + q[2]) / 2, LINE)
        for layer in (d, g):
            layer.line([project(*p), project(*q)], fill=color, width=width)


for i in range(N + 1):
    u = i / N
    x, y, z = x0 + (x1 - x0) * u, y0 + (y1 - y0) * u, -D * u
    w = 14 if i in (0, N) else 8
    # sol et plafond
    seg((x, y0, 0), (x, y0, -D), w); seg((x, y1, 0), (x, y1, -D), w)
    seg((x0, y0, z), (x1, y0, z), w); seg((x0, y1, z), (x1, y1, z), w)
    # murs
    seg((x0, y, 0), (x0, y, -D), w); seg((x1, y, 0), (x1, y, -D), w)
    seg((x0, y0, z), (x0, y1, z), w); seg((x1, y0, z), (x1, y1, z), w)
    # fond
    seg((x, y0, -D), (x, y1, -D), w); seg((x0, y, -D), (x1, y, -D), w)

# L'horloge, sur le mur du fond
cx, cy = project(0, 0.02, -D)
r = 0.27 * S * EYE[2] / (EYE[2] + D)
for layer in (d, g):
    layer.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(12, 24, 40), outline=(120, 242, 255), width=26)
    for k in range(12):
        a = k * math.pi / 6
        layer.line([cx + math.sin(a) * r * 0.80, cy - math.cos(a) * r * 0.80, cx + math.sin(a) * r * 0.90, cy - math.cos(a) * r * 0.90],
                   fill=(120, 242, 255), width=14)
    # 10 h 09
    for a, length, width in ((math.radians(304.5), 0.50, 30), (math.radians(54), 0.72, 22)):
        layer.line([cx, cy, cx + math.sin(a) * r * length, cy - math.cos(a) * r * length], fill=(255, 255, 255), width=width)
    layer.ellipse([cx - 20, cy - 20, cx + 20, cy + 20], fill=(255, 190, 80))

# Un halo : les traits débordent un peu, comme un néon.
bloom = np.asarray(glow.filter(ImageFilter.GaussianBlur(30)), dtype="int32")
img = Image.fromarray(np.clip(np.asarray(img, dtype="int32") + bloom * 0.6, 0, 255).astype("uint8"))
img.resize((1024, 1024), Image.LANCZOS).save(OUT)
print("écrit", os.path.normpath(OUT))
