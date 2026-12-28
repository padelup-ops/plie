"""SUBFLIP : dessine l'icône de l'app et la décline pour l'iPhone, Android et les fiches des stores.

    python3 tools/icon.py

Le signe de l'app : une pièce sur un fil, entre deux jours. Le fil traverse l'icône d'un bord à l'autre.
Tout est dessiné ici (Pillow), sans image ni logo d'un tiers. Le dessin est fait en grand puis réduit.
"""
import json
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SS = 3  # dessin trois fois plus grand que la sortie, pour des bords lisses
U = 1024  # le dessin est décrit sur une grille de 1024

# Les couleurs du thème clair (lib/design.dart).
PAPER = (255, 255, 255)
INK = (10, 10, 11)
GREEN = (10, 122, 85)


def artwork(px, scale=1.0, background=True):
    """Le dessin, sur un carré de `px` pixels. `scale` réduit le sujet autour du centre (icône adaptative)."""
    n = px * SS
    k = n / U
    img = Image.new("RGBA", (n, n), PAPER + (255 if background else 0,))
    d = ImageDraw.Draw(img)

    def disc(x, r, color):
        x, r = 512 + (x - 512) * scale, r * scale
        d.ellipse(((x - r) * k, (512 - r) * k, (x + r) * k, (512 + r) * k), fill=color)

    d.rectangle((0, (512 - 27 * scale) * k, n, (512 + 27 * scale) * k), fill=GREEN)
    disc(142, 74, GREEN)
    disc(882, 74, GREEN)
    disc(512, 236, INK)
    return img.resize((px, px), Image.LANCZOS)


def notification_icon(px):
    """L'icône des rappels dans la barre d'état d'Android : la pièce sur son fil, en blanc sur du vide.

    Android n'en garde que la silhouette (la couche de transparence) et la colore lui-même. Décrite sur une
    grille de 24, avec la marge de 2 que demande Android.
    """
    n = px * 8
    k = n / 24
    alpha = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(alpha)
    d.rectangle((4 * k, 11.1 * k, 20 * k, 12.9 * k), fill=255)
    # Un vide autour de la pièce la détache du fil : ici tout est de la même couleur.
    for x, r, value in ((4.2, 2.2, 255), (19.8, 2.2, 255), (12, 6, 0), (12, 4.9, 255)):
        d.ellipse(((x - r) * k, (12 - r) * k, (x + r) * k, (12 + r) * k), fill=value)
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
            '    <color name="ic_launcher_background">#FFFFFF</color>\n'
            "</resources>\n"
        )
    print("ok     icône : store/icon-1024.png, iPhone (%d tailles), Android, rappels Android" % len(contents["images"]))


if __name__ == "__main__":
    main()
