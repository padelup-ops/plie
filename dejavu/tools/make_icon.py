"""Dessine l'icône de Rewind Mirror : une silhouette qui laisse derrière elle ses reflets d'il y a quelques secondes.

    python3 dejavu/tools/make_icon.py   ->  dejavu/DejaVu/Assets.xcassets/AppIcon.appiconset/icon.png
"""
import os

from PIL import Image, ImageDraw

SIZE, K = 1024, 4
S = SIZE * K
INK, BONE, SIGNAL = (10, 10, 10), (239, 235, 226), (255, 91, 38)


def figure(draw, cx, color):
    """Un personnage tout simple : une tête et un corps arrondi."""
    head = 78 * K
    draw.ellipse([cx - head, 300 * K - head, cx + head, 300 * K + head], fill=color)
    draw.rounded_rectangle([cx - 92 * K, 410 * K, cx + 92 * K, 760 * K], radius=92 * K, fill=color)


img = Image.new("RGB", (S, S), INK)
# Les reflets du passé, orange et de plus en plus effacés vers la gauche, puis le présent en blanc cassé.
for cx, color, alpha in ((250, SIGNAL, 0.22), (400, SIGNAL, 0.45), (550, SIGNAL, 0.8), (715, BONE, 1.0)):
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    figure(ImageDraw.Draw(layer), cx * K, color + (int(255 * alpha),))
    img.paste(layer, (0, 0), layer)

out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "DejaVu", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
img.resize((SIZE, SIZE), Image.LANCZOS).save(out, "PNG")
print("icône écrite :", os.path.normpath(out))
