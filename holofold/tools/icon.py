"""Dessine le logo de Fold Holo : le coin d'un téléphone plié en équerre, vu de trois quarts (deux pans debout et la
moitié à plat), avec le semis de points de l'app, et une bille holographique qui flotte dans le coin, son ombre et
son reflet sur la moitié à plat. Des aplats et une seule matière (la feuille irisée) : ni néon, ni halo, ni éclat.

Usage : python3 holofold/tools/icon.py
Écrit :
  - l'icône iOS (holofold/Holofold/Assets.xcassets/AppIcon.appiconset/icon.png, 1024 px) ;
  - le logo montré dans l'app (holofold/Holofold/Assets.xcassets/Logo.imageset/logo.png, 512 px) ;
  - l'icône Android : l'ancienne forme carrée (mipmap-*/ic_launcher.png) et l'icône adaptative (le dessin sans fond
    dans mipmap-*/ic_launcher_foreground.png, le fond uni dans values/ic_launcher_background.xml) ;
  - l'icône de la fiche Google Play (android/play/listing/*/icon.png, 512 px) ;
  - les icônes du site (site/icon.png, site/assets/icon-192.png).
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 1024
K = 3  # dessiné en triple puis réduit : des bords nets
N = S * K
BACK = (18, 17, 24)

# La feuille irisée : rose, lilas, ciel, menthe, paille.
STOPS = np.array([(255, 168, 212), (200, 168, 255), (140, 212, 255), (140, 244, 212), (255, 234, 160),
                  (255, 168, 212), (200, 168, 255)], np.float32)


def u(v):
    return int(v * K)


def ramp(t):
    t = np.clip(t, 0, 0.9999) * (len(STOPS) - 1)
    i = np.floor(t).astype(int)
    f = (t - i)[..., None]
    return STOPS[i] * (1 - f) + STOPS[i + 1] * f


def sphere(grid, cx, cy, r, angle=0.9):
    """Une bille holographique : un dégradé en diagonale qui se courbe sur la sphère, un bord un peu plus sombre et un
    reflet doux en haut à gauche."""
    yy, xx = grid
    dx = (xx - cx) / r
    dy = (yy - cy) / r
    z = np.sqrt(1 - np.clip(dx * dx + dy * dy, 0, 1))
    t = 0.5 + 0.42 * (dx * np.cos(angle) + dy * np.sin(angle)) * (1.15 - 0.3 * z)
    shade = 0.86 + 0.14 * z - 0.06 * np.clip(dy, 0, 1)
    hi = np.exp(-(((dx + 0.38) ** 2 + (dy + 0.42) ** 2) / 0.05)) * 0.24
    return ramp(t) * shade[..., None] + 255 * hi[..., None]


def mask(fn):
    m = Image.new("L", (N, N), 0)
    fn(ImageDraw.Draw(m))
    return m


def disc(cx, cy, r):
    return mask(lambda d: d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255))


def dots(quad, rows, cols, r):
    """Le semis de points d'un pan : une grille posée dans le quadrilatère (coins dans l'ordre du tour)."""
    m = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(m)
    p00, p10, p11, p01 = [np.array(p, np.float32) for p in quad]
    for i in range(rows):
        for j in range(cols):
            s, t = (j + 0.5) / cols, (i + 0.5) / rows
            p = (p00 * (1 - s) + p10 * s) * (1 - t) + (p01 * (1 - s) + p11 * s) * t
            d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=255)
    return m


def draw():
    """Le dessin en RGBA : la couleur et la couverture (le fond n'y est pas : il est ajouté selon l'usage)."""
    grid = np.mgrid[0:N, 0:N].astype(np.float32)
    color = np.zeros((N, N, 3), np.float32)
    cover = np.zeros((N, N, 1), np.float32)

    def put(c, m, alpha=1.0):
        nonlocal color, cover
        a = np.asarray(m, np.float32)[..., None] / 255.0 * alpha
        col = c if isinstance(c, np.ndarray) else np.array(c, np.float32)[None, None, :]
        color = color * (1 - a) + col * a
        cover = cover * (1 - a) + a

    left = [(u(160), u(236)), (u(512), u(132)), (u(512), u(628)), (u(160), u(732))]
    right = [(u(512), u(132)), (u(864), u(236)), (u(864), u(732)), (u(512), u(628))]
    floor = [(u(160), u(732)), (u(512), u(628)), (u(864), u(732)), (u(512), u(886))]
    put((46, 44, 60), mask(lambda d: d.polygon(left, fill=255)))
    put((36, 34, 48), mask(lambda d: d.polygon(right, fill=255)))
    put((64, 62, 82), mask(lambda d: d.polygon(floor, fill=255)))
    put((110, 106, 140), dots(left, 7, 5, u(5)), 0.8)
    put((96, 92, 124), dots(right, 7, 5, u(5)), 0.8)
    put((120, 116, 150), dots(floor, 5, 5, u(5)), 0.8)

    r = u(160)
    cx, cy = u(512), u(500)
    # Le reflet sur la moitié à plat : la bille retournée, floue et pâle, coupée au bord du sol.
    ry = u(812) - (cy - u(660))
    on_floor = np.asarray(mask(lambda d: d.polygon(floor, fill=255)))
    blurred = np.asarray(disc(cx, ry, r).filter(ImageFilter.GaussianBlur(u(6))))
    put(sphere(grid, cx, ry, r, angle=-0.9), Image.fromarray(np.minimum(blurred, on_floor)), 0.22)
    shadow = mask(lambda d: d.ellipse([cx - u(130), u(670), cx + u(130), u(730)], fill=255))
    put((10, 9, 14), shadow.filter(ImageFilter.GaussianBlur(u(16))), 0.7)
    put(sphere(grid, cx, cy, r), disc(cx, cy, r))
    return color, cover


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    root = os.path.join(here, "..")
    color, cover = draw()

    # Sur fond uni : l'icône iOS, le logo, la fiche, le site, l'ancienne icône Android.
    flat = color + np.array(BACK, np.float32)[None, None, :] * (1 - cover)
    icon = Image.fromarray(np.clip(flat, 0, 255).astype(np.uint8), "RGB").resize((S, S), Image.LANCZOS)
    assets = os.path.join(root, "Holofold", "Assets.xcassets")
    icon.save(os.path.join(assets, "AppIcon.appiconset", "icon.png"))
    os.makedirs(os.path.join(assets, "Logo.imageset"), exist_ok=True)
    icon.resize((512, 512), Image.LANCZOS).save(os.path.join(assets, "Logo.imageset", "logo.png"))
    for lang in ("fr-FR", "en-US"):
        icon.resize((512, 512), Image.LANCZOS).save(os.path.join(root, "android", "play", "listing", lang, "icon.png"))
    icon.save(os.path.join(root, "site", "icon.png"))
    icon.resize((192, 192), Image.LANCZOS).save(os.path.join(root, "site", "assets", "icon-192.png"), optimize=True)

    # Android : la forme carrée d'avant, et l'icône adaptative. Le dessin adaptatif occupe 76 dp sur 108 : les coins
    # des pans restent dans le cercle de 66 dp que tout lanceur garde visible.
    res = os.path.join(root, "android", "app", "src", "main", "res")
    rgba = np.concatenate([np.where(cover > 0, color / np.maximum(cover, 1e-6), 0), cover * 255], axis=2)
    art = Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA")
    for folder, legacy in (("mipmap-xhdpi", 96), ("mipmap-xxhdpi", 144), ("mipmap-xxxhdpi", 192)):
        icon.convert("RGBA").resize((legacy, legacy), Image.LANCZOS).save(os.path.join(res, folder, "ic_launcher.png"))
        full = legacy * 108 // 48
        inner = full * 76 // 108
        layer = Image.new("RGBA", (full, full), (0, 0, 0, 0))
        layer.paste(art.resize((inner, inner), Image.LANCZOS), ((full - inner) // 2, (full - inner) // 2))
        layer.save(os.path.join(res, folder, "ic_launcher_foreground.png"))
    with open(os.path.join(res, "values", "ic_launcher_background.xml"), "w") as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
                f'    <color name="ic_launcher_background">#{BACK[0]:02X}{BACK[1]:02X}{BACK[2]:02X}</color>\n</resources>\n')
    os.makedirs(os.path.join(res, "mipmap-anydpi-v26"), exist_ok=True)
    with open(os.path.join(res, "mipmap-anydpi-v26", "ic_launcher.xml"), "w") as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n'
                '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '    <background android:drawable="@color/ic_launcher_background" />\n'
                '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
                '</adaptive-icon>\n')
    print("icône, logo, icônes Android, fiche Google Play et site écrits")


if __name__ == "__main__":
    main()
