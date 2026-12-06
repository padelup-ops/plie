"""Dessine l'icône de Rewind Mirror : une silhouette qui laisse derrière elle ses reflets d'il y a quelques secondes.

    python3 dejavu/tools/make_icon.py   ->  dejavu/DejaVu/Assets.xcassets/AppIcon.appiconset/icon.png
"""
import os

from PIL import Image, ImageDraw, ImageFilter

SIZE, K = 1024, 4
S = SIZE * K
INK, LIME = (11, 13, 16), (198, 255, 61)


def figure(draw, cx, color):
    """Un personnage tout simple : une tête et un corps arrondi."""
    head = 78 * K
    draw.ellipse([cx - head, 300 * K - head, cx + head, 300 * K + head], fill=color)
    draw.rounded_rectangle([cx - 92 * K, 410 * K, cx + 92 * K, 760 * K], radius=92 * K, fill=color)


img = Image.new("RGB", (S, S), INK)
# Un halo doux derrière la silhouette du présent.
glow = Image.new("RGB", (S, S), INK)
ImageDraw.Draw(glow).ellipse([430 * K, 180 * K, 1010 * K, 860 * K], fill=(38, 52, 20))
img = Image.blend(img, glow.filter(ImageFilter.GaussianBlur(90 * K)), 0.9)

# Les reflets du passé, de plus en plus effacés vers la gauche, puis le présent en plein.
for cx, alpha in ((250, 0.14), (400, 0.30), (550, 0.55), (715, 1.0)):
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    figure(ImageDraw.Draw(layer), cx * K, LIME + (int(255 * alpha),))
    img.paste(layer, (0, 0), layer)

out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "DejaVu", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
img.resize((SIZE, SIZE), Image.LANCZOS).save(out, "PNG")
print("icône écrite :", os.path.normpath(out))
