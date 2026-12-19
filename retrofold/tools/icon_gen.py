"""L'icône de RetroFold, dessinée par le code : la console ouverte, à plat, avec son cœur en pixels.

    python3 retrofold/tools/icon_gen.py

Écrit dans Assets.xcassets l'icône (1024, sans transparence), sa variante sombre et sa variante teintée
(en niveaux de gris : iOS s'en sert pour les icônes teintées et transparentes), et l'icône de la barre d'outils.
"""
import os

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "..", "RetroCartridge", "Assets.xcassets")
S = 4  # dessiné quatre fois plus grand, puis réduit : des bords nets
N = 1024

COLORS = {
    "rim": (228, 219, 204), "face": (247, 241, 230), "screen": (30, 38, 52), "pixel": (110, 231, 183),
    "hinge": (205, 195, 178), "body": (247, 241, 230), "pad": (30, 38, 52), "a": (46, 196, 182),
    "b": (255, 196, 0), "pill": (170, 160, 145),
}
# Variante teintée : seule la clarté compte (iOS y met sa teinte, ou du verre pour les icônes transparentes).
GREYS = {"rim": 205, "face": 240, "screen": 34, "pixel": 255, "hinge": 170, "body": 240, "pad": 34, "a": 120,
         "b": 165, "pill": 150}
HEART = [".XX.XX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."]


def P(*pts):
    return [(x * S, y * S) for x, y in pts]


def device(colors):
    """La console seule, sur fond transparent."""
    img = Image.new("RGBA", (N * S, N * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def fill(name):
        c = colors[name]
        return (c, c, c, 255) if isinstance(c, int) else c + (255,)

    # Le couvercle, vu légèrement d'en bas : plus étroit en haut.
    d.polygon(P((318, 150), (706, 150), (742, 504), (282, 504)), fill=fill("rim"))
    d.polygon(P((327, 160), (697, 160), (732, 499), (292, 499)), fill=fill("face"))
    d.polygon(P((367, 207), (657, 207), (681, 451), (343, 451)), fill=fill("screen"))
    for r, row in enumerate(HEART):
        for c, ch in enumerate(row):
            if ch == "X":
                x, y = 422 + c * 26, 263 + r * 26
                d.rectangle([x * S, y * S, (x + 20) * S, (y + 20) * S], fill=fill("pixel"))
    # La charnière, puis le corps avec ses commandes.
    d.rounded_rectangle([263 * S, 505 * S, 761 * S, 560 * S], radius=16 * S, fill=fill("hinge"))
    d.rounded_rectangle([263 * S, 540 * S, 761 * S, 879 * S], radius=48 * S, fill=fill("body"))
    d.rectangle([263 * S, 540 * S, 761 * S, 600 * S], fill=fill("body"))
    d.rounded_rectangle([361 * S, 629 * S, 410 * S, 782 * S], radius=9 * S, fill=fill("pad"))
    d.rounded_rectangle([309 * S, 681 * S, 462 * S, 730 * S], radius=9 * S, fill=fill("pad"))
    for name, (cx, cy) in (("a", (672, 671)), ("b", (600, 735))):
        d.ellipse([(cx - 39) * S, (cy - 39) * S, (cx + 39) * S, (cy + 39) * S], fill=fill(name))
    for x in (423, 523):
        d.rounded_rectangle([x * S, 812 * S, (x + 64) * S, 830 * S], radius=9 * S, fill=fill("pill"))
    return img


def shadow(dev, color, blur=22, dy=26):
    alpha = dev.getchannel("A")
    sh = Image.new("RGBA", dev.size, color[:3] + (0,))
    sh.putalpha(alpha.point(lambda a: a * color[3] // 255))
    moved = Image.new("RGBA", dev.size, (0, 0, 0, 0))
    moved.paste(sh, (0, dy * S))
    return moved.filter(ImageFilter.GaussianBlur(blur * S))


def small(img):
    return img.resize((N, N), Image.LANCZOS)


def main():
    dev = device(COLORS)
    # Le fond : du corail au rose.
    bg = Image.new("RGBA", (N * S, N * S))
    top, low = (254, 121, 89), (233, 46, 118)
    d = ImageDraw.Draw(bg)
    for y in range(N * S):
        t = y / (N * S - 1)
        d.line([(0, y), (N * S, y)], fill=tuple(round(top[i] + (low[i] - top[i]) * t) for i in range(3)) + (255,))
    full = Image.alpha_composite(Image.alpha_composite(bg, shadow(dev, (150, 20, 70, 150))), dev)
    icon_dir = os.path.join(ASSETS, "AppIcon.appiconset")
    small(full).convert("RGB").save(os.path.join(icon_dir, "AppIcon.png"), optimize=True)
    # Sombre : la console seule, iOS met son propre fond sombre derrière.
    dark = Image.alpha_composite(shadow(dev, (0, 0, 0, 170)), dev)
    small(dark).save(os.path.join(icon_dir, "AppIcon-dark.png"), optimize=True)
    # Teintée : la console en gris, sans fond.
    small(device(GREYS)).save(os.path.join(icon_dir, "AppIcon-tinted.png"), optimize=True)
    # Dans l'app (barre d'outils).
    small(full).convert("RGB").resize((256, 256), Image.LANCZOS).save(
        os.path.join(ASSETS, "BrandIcon.imageset", "BrandIcon.png"), optimize=True)
    print("icônes écrites")


if __name__ == "__main__":
    main()
