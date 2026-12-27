"""SUBFLIP : dessine l'icône de l'app et la décline pour l'iPhone, Android et les fiches des stores.

    python3 tools/icon.py

Une page de calendrier à spirale sur fond sombre, avec la tuile d'un abonnement et sa pastille de date.
Tout est dessiné ici (Pillow), sans image ni logo d'un tiers. Le dessin est fait en grand puis réduit.
"""
import json
import math
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SS = 3  # dessin trois fois plus grand que la sortie, pour des bords lisses
U = 1024  # le dessin est décrit sur une grille de 1024

BG_TOP, BG_BOTTOM = (30, 30, 34), (13, 13, 15)
PAPER = (255, 255, 255)
INK = (17, 17, 17)
DOT = (222, 222, 227)
TILE_TOP, TILE_BOTTOM = (98, 124, 255), (55, 84, 214)


def gradient(size, top, bottom):
    img = Image.new("RGB", (1, size))
    for y in range(size):
        t = y / max(1, size - 1)
        img.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    return img.resize((size, size))


def shadow(canvas, box, radius, blur, alpha, dy=0):
    """Une ombre douce sous un rectangle arrondi."""
    layer = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    x0, y0, x1, y1 = box
    ImageDraw.Draw(layer).rounded_rectangle((x0, y0 + dy, x1, y1 + dy), radius, fill=(0, 0, 0, alpha))
    canvas.alpha_composite(layer.filter(ImageFilter.GaussianBlur(blur)))


def artwork(px, scale=1.0, background=True):
    """Le dessin, sur un carré de `px` pixels. `scale` réduit le sujet autour du centre (icône adaptative)."""
    n = px * SS
    k = n / U

    def p(v, centre=512):
        return (centre + (v - centre) * scale) * k

    def box(x0, y0, x1, y1):
        return (p(x0), p(y0), p(x1), p(y1))

    s = scale * k
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    if background:
        img.paste(gradient(n, BG_TOP, BG_BOTTOM))
    d = ImageDraw.Draw(img)

    # Le bloc : deux feuilles qui dépassent en bas, puis la page.
    page = (196, 300, 828, 842)
    shadow(img, box(page[0] + 14, page[1] + 60, page[2] - 14, page[3] + 34), 90 * s, 34 * s, 150)
    d = ImageDraw.Draw(img)
    for i, grey in ((2, 196), (1, 226)):
        d.rounded_rectangle(box(page[0], page[1] + 22 * i, page[2], page[3] + 22 * i), 88 * s, fill=(grey, grey, grey + 4))
    d.rounded_rectangle(box(*page), 88 * s, fill=PAPER)

    # Trois jours sur la première rangée.
    for x in (336, 512, 688):
        r = 27
        d.ellipse(box(x - r, 452 - r, x + r, 452 + r), fill=DOT)

    # La tuile d'un abonnement, un peu penchée, et le signe du renouvellement.
    side = round(256 * s)
    tile = Image.new("RGBA", (side * 2, side * 2), (0, 0, 0, 0))
    td = ImageDraw.Draw(tile)
    face = gradient(side, TILE_TOP, TILE_BOTTOM).convert("RGBA")
    mask = Image.new("L", (side, side), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, side - 1, side - 1), 0.27 * side, fill=255)
    tile.paste(face, (side // 2, side // 2), mask)
    c = side  # centre du calque
    r, w = 0.235 * side, 0.085 * side
    td.arc((c - r, c - r, c + r, c + r), start=-50, end=215, fill=PAPER, width=round(w))
    # La pointe de la flèche, au bout de l'arc.
    a = math.radians(-50)
    tip = (c + r * math.cos(a), c + r * math.sin(a))
    h = 0.17 * side
    td.polygon(
        [
            (tip[0] + h * 0.15, tip[1] - h * 1.05),
            (tip[0] + h * 0.95, tip[1] + h * 0.35),
            (tip[0] - h * 0.75, tip[1] + h * 0.45),
        ],
        fill=PAPER,
    )
    tile = tile.rotate(7, resample=Image.BICUBIC)
    tx, ty = p(498), p(650)
    shadow(img, (tx - side * 0.46, ty - side * 0.40, tx + side * 0.46, ty + side * 0.56), 0.27 * side, 16 * s, 70)
    img.alpha_composite(tile, (round(tx - side), round(ty - side)))

    # La pastille de date, en bas à droite de la tuile.
    d = ImageDraw.Draw(img)
    badge = box(566, 706, 700, 806)
    shadow(img, badge, 40 * s, 10 * s, 70, dy=4 * s)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle(badge, 40 * s, fill=PAPER, outline=(232, 232, 236), width=max(1, round(3 * s)))
    font = ImageFont.truetype(os.path.join(ROOT, "assets", "fonts", "Inter-Bold.ttf"), round(68 * s))
    d.text(((badge[0] + badge[2]) / 2, (badge[1] + badge[3]) / 2 - 1 * s), "17", font=font, fill=INK, anchor="mm")

    # La reliure : cinq anneaux à cheval sur le haut de la page, chacun sortant d'un trou.
    for x in (296, 404, 512, 620, 728):
        d.ellipse(box(x - 26, 338, x + 26, 382), fill=(206, 206, 212))
        ring = box(x - 19, 222, x + 19, 368)
        d.rounded_rectangle(ring, 19 * s, fill=(150, 150, 157))
        d.rounded_rectangle((ring[0] + 5 * s, ring[1] + 4 * s, ring[2] - 14 * s, ring[3] - 8 * s), 9 * s, fill=(236, 236, 240))
        d.rounded_rectangle((ring[2] - 13 * s, ring[1] + 10 * s, ring[2] - 5 * s, ring[3] - 12 * s), 4 * s, fill=(196, 196, 202))

    return img.resize((px, px), Image.LANCZOS)


def notification_icon(px):
    """L'icône des rappels dans la barre d'état d'Android : la page à spirale, en blanc sur du vide.

    Android n'en garde que la silhouette (la couche de transparence) et la colore lui-même. Décrite sur une
    grille de 24, avec la marge de 2 que demande Android.
    """
    n = px * 8
    k = n / 24
    alpha = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(alpha)

    def box(x0, y0, x1, y1):
        return (x0 * k, y0 * k, x1 * k, y1 * k)

    d.rounded_rectangle(box(3, 6.5, 21, 21.5), 3.6 * k, fill=255)
    # Trois anneaux à cheval sur le haut de la page : un vide autour de chacun les détache de la page.
    for x in (7.5, 12, 16.5):
        d.rounded_rectangle(box(x - 2.1, 2, x + 2.1, 10.3), 2.1 * k, fill=0)
        d.rounded_rectangle(box(x - 1.05, 2.6, x + 1.05, 9.2), 1.05 * k, fill=255)
    # La tuile d'un abonnement, découpée dans la page.
    d.rounded_rectangle(box(8.6, 12.4, 15.4, 18.8), 1.9 * k, fill=0)
    alpha = alpha.resize((px, px), Image.LANCZOS)
    img = Image.new("RGBA", (px, px), (255, 255, 255, 0))
    img.putalpha(alpha)
    return img


def save(img, *parts, opaque=False):
    path = os.path.join(ROOT, *parts)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    # L'App Store refuse une icône qui garde une couche de transparence.
    (img.convert("RGB") if opaque else img).save(path, optimize=True)
    return path


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.width - 1, img.height - 1), radius, fill=255)
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(img, (0, 0), mask)
    return out


def main():
    master = artwork(1024)
    save(master, "store", "icon-1024.png", opaque=True)
    save(master.resize((512, 512), Image.LANCZOS), "store", "play-icon-512.png", opaque=True)

    # iPhone : chaque taille demandée par le catalogue d'images du projet.
    icons = os.path.join("ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    with open(os.path.join(ROOT, icons, "Contents.json"), encoding="utf8") as f:
        contents = json.load(f)
    for entry in contents["images"]:
        px = round(float(entry["size"].split("x")[0]) * int(entry["scale"][0]))
        save(master.resize((px, px), Image.LANCZOS), icons, entry["filename"], opaque=True)

    # Android : icône adaptative (sujet réduit dans la zone toujours visible, fond uni) et icône simple.
    res = os.path.join("android", "app", "src", "main", "res")
    subject = artwork(432, scale=0.66, background=False)
    for name, dp in (("mdpi", 1), ("hdpi", 1.5), ("xhdpi", 2), ("xxhdpi", 3), ("xxxhdpi", 4)):
        size = round(108 * dp)
        save(subject.resize((size, size), Image.LANCZOS), res, f"mipmap-{name}", "ic_launcher_foreground.png")
        legacy = round(48 * dp)
        small = master.resize((legacy, legacy), Image.LANCZOS)
        save(rounded(small, legacy * 0.22), res, f"mipmap-{name}", "ic_launcher.png")
        save(notification_icon(round(24 * dp)), res, f"drawable-{name}", "ic_stat_subflip.png")
    # L'app ne nomme cette icône que depuis Dart : sans cette ligne, la version publiée la jetterait.
    with open(os.path.join(ROOT, res, "raw", "keep.xml"), "w", encoding="utf8") as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@drawable/ic_stat_subflip" />\n'
        )
    with open(os.path.join(ROOT, res, "mipmap-anydpi-v26", "ic_launcher.xml"), "w", encoding="utf8") as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@color/ic_launcher_background" />\n'
            '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
            "</adaptive-icon>\n"
        )
    with open(os.path.join(ROOT, res, "values", "colors.xml"), "w", encoding="utf8") as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            "<resources>\n"
            '    <color name="ic_launcher_background">#18181B</color>\n'
            "</resources>\n"
        )
    print("ok     icône : store/icon-1024.png, iPhone (%d tailles), Android, rappels Android" % len(contents["images"]))


if __name__ == "__main__":
    main()
