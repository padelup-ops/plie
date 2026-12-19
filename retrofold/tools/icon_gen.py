"""L'icône de RetroFold, dessinée par le code : l'icône est la console elle-même, ouverte. L'écran et son cœur
en pixels en haut, le pli au milieu, la croix et les deux boutons en bas.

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

YELLOW_TOP, YELLOW_LOW = (255, 214, 64), (255, 188, 28)
INK, MINT, PINK = (27, 34, 51), (110, 231, 183), (240, 56, 107)
HEART = [".XX.XX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."]


def grey(v, a=255):
    return (v, v, v, a)


def rounded(d, box, radius, fill):
    d.rounded_rectangle([v * S for v in box], radius=radius * S, fill=fill)


def controls(d, pixel, pad, buttons):
    """Ce qui se lit dans toutes les variantes : le cœur, la croix, les deux boutons."""
    for r, row in enumerate(HEART):
        for c, ch in enumerate(row):
            if ch == "X":
                x, y = 381 + c * 38, 164 + r * 38
                d.rectangle([x * S, y * S, (x + 32) * S, (y + 32) * S], fill=pixel)
    cx, cy = 322, 735
    rounded(d, (cx - 44, cy - 128, cx + 44, cy + 128), 18, pad)
    rounded(d, (cx - 128, cy - 44, cx + 128, cy + 44), 18, pad)
    for bx, by in ((776, 672), (632, 792)):
        d.ellipse([(bx - 72) * S, (by - 72) * S, (bx + 72) * S, (by + 72) * S], fill=buttons)


def full():
    """L'icône normale : la coque jaune sur toute la surface."""
    img = Image.new("RGBA", (N * S, N * S))
    d = ImageDraw.Draw(img)
    for y in range(N * S):
        t = y / (N * S - 1)
        d.line([(0, y), (N * S, y)], fill=tuple(round(YELLOW_TOP[i] + (YELLOW_LOW[i] - YELLOW_TOP[i]) * t) for i in range(3)) + (255,))
    # La moitié du haut un peu plus claire, et le pli.
    over = Image.new("RGBA", img.size, (0, 0, 0, 0))
    od = ImageDraw.Draw(over)
    od.rectangle([0, 0, N * S, 507 * S], fill=(255, 255, 255, 34))
    od.rectangle([0, 507 * S, N * S, 513 * S], fill=(90, 50, 0, 70))
    od.rectangle([0, 513 * S, N * S, 518 * S], fill=(255, 255, 255, 90))
    img = Image.alpha_composite(img, over)
    shade = Image.new("RGBA", img.size, (0, 0, 0, 0))
    rounded(ImageDraw.Draw(shade), (196, 128, 828, 452), 52, (60, 30, 0, 90))
    img = Image.alpha_composite(img, shade.filter(ImageFilter.GaussianBlur(10 * S)))
    d = ImageDraw.Draw(img)
    rounded(d, (196, 112, 828, 440), 52, INK + (255,))
    controls(d, MINT + (255,), INK + (255,), PINK + (255,))
    return img.resize((N, N), Image.LANCZOS)


def outline(frame, inside, pixel, pad, buttons, fold):
    """Sombre et teintée : pas de coque, iOS met son propre fond. L'écran devient un cadre."""
    img = Image.new("RGBA", (N * S, N * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rounded(d, (196, 112, 828, 440), 52, frame)
    rounded(d, (212, 128, 812, 424), 38, inside)
    d.rectangle([150 * S, 509 * S, 874 * S, 515 * S], fill=fold)
    controls(d, pixel, pad, buttons)
    return img.resize((N, N), Image.LANCZOS)


def main():
    icon_dir = os.path.join(ASSETS, "AppIcon.appiconset")
    icon = full().convert("RGB")
    icon.save(os.path.join(icon_dir, "AppIcon.png"), optimize=True)
    outline(YELLOW_TOP + (255,), (20, 24, 36, 255), MINT + (255,), YELLOW_TOP + (255,), PINK + (255,), YELLOW_TOP + (110,)) \
        .save(os.path.join(icon_dir, "AppIcon-dark.png"), optimize=True)
    outline(grey(215), grey(28), grey(255), grey(255), grey(190), grey(255, 90)) \
        .save(os.path.join(icon_dir, "AppIcon-tinted.png"), optimize=True)
    icon.resize((256, 256), Image.LANCZOS).save(os.path.join(ASSETS, "BrandIcon.imageset", "BrandIcon.png"), optimize=True)
    print("icônes écrites")


if __name__ == "__main__":
    main()
