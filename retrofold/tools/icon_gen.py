"""Les icônes de RetroFold, dessinées par le code.

    python3 retrofold/tools/icon_gen.py

L'app en propose six, au choix dans Réglages (`AppIconChoice`) :

    AppIcon           blanc cassé, la couleur de la Game Boy d'origine : l'icône est la console elle-même,
                      ouverte (celle par défaut). En mode sombre, elle reste comme avant : fond noir, traits jaunes.
    AppIconYellow     la même, coque jaune (l'icône par défaut jusqu'à la 1.0.18)
    AppIconCoral      la même, coque corail
    AppIconCartridge  une cartouche sur fond violet
    AppIconClassic    la première icône, à plat
    AppIconNight      l'icône en relief, bleu nuit

Les quatre premières sont dessinées ici, chacune avec sa variante sombre et sa variante teintée (en niveaux de
gris : iOS s'en sert pour les icônes teintées et transparentes). Les deux dernières sont des images gardées
telles quelles dans leur jeu d'icônes. Pour chacune, une vignette `BrandIcon…` : un jeu d'icônes ne se charge
pas comme une image, il en faut une pour la barre d'outils et pour le choix dans Réglages.
"""
import json
import os

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "..", "RetroCartridge", "Assets.xcassets")
S = 4  # dessiné quatre fois plus grand, puis réduit : des bords nets
N = 1024

YELLOW = ((255, 214, 64), (255, 188, 28))
DMG = ((224, 220, 209), (199, 195, 184))  # le plastique blanc cassé de la Game Boy d'origine
DMG_BUTTONS = (156, 36, 88)  # et le magenta de ses boutons
CORAL = ((255, 112, 92), (236, 56, 110))
INK, MINT, PINK, GOLD = (27, 34, 51), (110, 231, 183), (240, 56, 107), (255, 205, 60)
HEART = [".XX.XX.", "XXXXXXX", "XXXXXXX", ".XXXXX.", "..XXX..", "...X..."]


def grey(v, a=255):
    return (v, v, v, a)


def rounded(d, box, radius, fill):
    d.rounded_rectangle([v * S for v in box], radius=radius * S, fill=fill)


def gradient(top, low, diagonal=False):
    if diagonal:
        small = Image.new("RGB", (256, 256))
        p = small.load()
        for y in range(256):
            for x in range(256):
                t = (x + y) / 510
                p[x, y] = tuple(round(top[i] + (low[i] - top[i]) * t) for i in range(3))
        return small.resize((N * S, N * S), Image.BILINEAR).convert("RGBA")
    img = Image.new("RGBA", (N * S, N * S))
    d = ImageDraw.Draw(img)
    for y in range(N * S):
        t = y / (N * S - 1)
        d.line([(0, y), (N * S, y)], fill=tuple(round(top[i] + (low[i] - top[i]) * t) for i in range(3)) + (255,))
    return img


def heart(d, x0, y0, fill):
    for r, row in enumerate(HEART):
        for c, ch in enumerate(row):
            if ch == "X":
                x, y = x0 + c * 38, y0 + r * 38
                d.rectangle([x * S, y * S, (x + 32) * S, (y + 32) * S], fill=fill)


def console(mode, body=YELLOW, buttons=PINK):
    """L'icône est la console : l'écran et son cœur en pixels en haut, le pli, la croix et les deux boutons.
    Sombre et teintée : pas de coque, iOS met son propre fond, et l'écran devient un cadre."""
    if mode == "full":
        img = gradient(*body)
        over = Image.new("RGBA", img.size, (0, 0, 0, 0))
        od = ImageDraw.Draw(over)
        od.rectangle([0, 0, N * S, 507 * S], fill=(255, 255, 255, 34))  # la moitié du haut un peu plus claire
        od.rectangle([0, 507 * S, N * S, 513 * S], fill=(90, 50, 0, 70))  # le pli
        od.rectangle([0, 513 * S, N * S, 518 * S], fill=(255, 255, 255, 90))
        img = Image.alpha_composite(img, over)
        shade = Image.new("RGBA", img.size, (0, 0, 0, 0))
        rounded(ImageDraw.Draw(shade), (196, 128, 828, 452), 52, (60, 30, 0, 90))
        img = Image.alpha_composite(img, shade.filter(ImageFilter.GaussianBlur(10 * S)))
        d = ImageDraw.Draw(img)
        rounded(d, (196, 112, 828, 440), 52, INK + (255,))
        pixel, pad, dots = MINT + (255,), INK + (255,), buttons + (255,)
    else:
        img = Image.new("RGBA", (N * S, N * S), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        if mode == "dark":
            frame, inside, fold = body[0] + (255,), (20, 24, 36, 255), body[0] + (110,)
            pixel, pad, dots = MINT + (255,), body[0] + (255,), buttons + (255,)
        else:
            frame, inside, fold = grey(215), grey(28), grey(255, 90)
            pixel, pad, dots = grey(255), grey(255), grey(190)
        rounded(d, (196, 112, 828, 440), 52, frame)
        rounded(d, (212, 128, 812, 424), 38, inside)
        d.rectangle([150 * S, 509 * S, 874 * S, 515 * S], fill=fold)
    heart(d, 381, 164, pixel)
    cx, cy = 322, 735
    rounded(d, (cx - 44, cy - 128, cx + 44, cy + 128), 18, pad)
    rounded(d, (cx - 128, cy - 44, cx + 128, cy + 44), 18, pad)
    for bx, by in ((776, 672), (632, 792)):
        d.ellipse([(bx - 72) * S, (by - 72) * S, (bx + 72) * S, (by + 72) * S], fill=dots)
    return img.resize((N, N), Image.LANCZOS)


def cartridge(mode):
    """Une cartouche penchée, le cœur en pixels sur son étiquette. Sombre et teintée : la cartouche seule."""
    layer = Image.new("RGBA", (N * S, N * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    if mode == "tinted":
        shell, ridge, label, pixel, teeth, slot = grey(235), grey(175), grey(30), grey(255), grey(200), grey(90)
        stripes = [grey(230), grey(200), grey(170), grey(140)]
    else:
        shell, ridge, label, pixel = (247, 241, 230, 255), (205, 195, 178, 255), INK + (255,), MINT + (255,)
        teeth, slot = (255, 196, 0, 255), (60, 66, 84, 255)
        stripes = [(255, 90, 95, 255), (255, 196, 0, 255), MINT + (255,), (86, 156, 255, 255)]
    x0, x1 = 232, 792
    rounded(d, (x0, 150, x1, 800), 48, shell)
    rounded(d, (x0 + 60, 760, x1 - 60, 880), 26, shell)  # le pied de la cartouche
    rounded(d, (x0 + 92, 822, x1 - 92, 862), 10, slot)
    for i in range(7):
        tx = x0 + 112 + i * 49
        rounded(d, (tx, 828, tx + 30, 856), 5, teeth)
    for i in range(3):
        rounded(d, (x0 + 56, 196 + i * 30, x1 - 56, 210 + i * 30), 7, ridge)
    rounded(d, (x0 + 52, 300, x1 - 52, 720), 34, label)
    heart(d, 381, 402, pixel)
    for i, colour in enumerate(stripes):
        sx = x0 + 92 + i * 94
        rounded(d, (sx, 662, sx + 82, 682), 8, colour)
    layer = layer.rotate(8, resample=Image.BICUBIC)
    if mode != "full":
        return layer.resize((N, N), Image.LANCZOS)
    img = gradient((70, 40, 190), (255, 72, 140), diagonal=True)
    shadow = Image.new("RGBA", layer.size, (40, 10, 70, 0))
    shadow.putalpha(layer.getchannel("A").point(lambda v: v * 150 // 255))
    moved = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    moved.paste(shadow, (0, 30 * S))
    img = Image.alpha_composite(img, moved.filter(ImageFilter.GaussianBlur(24 * S)))
    return Image.alpha_composite(img, layer).resize((N, N), Image.LANCZOS)


def write_json(path, images):
    with open(path, "w") as f:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, f, indent=2)
        f.write("\n")


def write_set(name, full, dark=None, tinted=None):
    """Un jeu d'icônes (1024, l'icône normale sans transparence) et ses variantes s'il y en a."""
    folder = os.path.join(ASSETS, name + ".appiconset")
    os.makedirs(folder, exist_ok=True)
    images = []
    for suffix, image, look in (("", full, None), ("-dark", dark, "dark"), ("-tinted", tinted, "tinted")):
        if image is None:
            continue
        filename = name + suffix + ".png"
        image.save(os.path.join(folder, filename), optimize=True)
        entry = {"filename": filename, "idiom": "universal", "platform": "ios", "size": "1024x1024"}
        if look:
            entry["appearances"] = [{"appearance": "luminosity", "value": look}]
        images.append(entry)
    write_json(os.path.join(folder, "Contents.json"), images)


def write_preview(name, full):
    folder = os.path.join(ASSETS, name + ".imageset")
    os.makedirs(folder, exist_ok=True)
    full.convert("RGB").resize((256, 256), Image.LANCZOS).save(os.path.join(folder, name + ".png"), optimize=True)
    write_json(os.path.join(folder, "Contents.json"), [{"filename": name + ".png", "idiom": "universal"}])


def main():
    drawn = {
        # Le mode sombre et la variante teintée de l'icône par défaut sont ceux de la jaune, comme avant.
        "": lambda mode: console(mode, body=DMG, buttons=DMG_BUTTONS) if mode == "full" else console(mode),
        "Yellow": lambda mode: console(mode),
        "Coral": lambda mode: console(mode, body=CORAL, buttons=GOLD),
        "Cartridge": cartridge,
    }
    for suffix, draw in drawn.items():
        full = draw("full").convert("RGB")
        write_set("AppIcon" + suffix, full, draw("dark"), draw("tinted"))
        write_preview("BrandIcon" + suffix, full)
    for suffix in ("Classic", "Night"):  # gardées telles quelles : seulement leur vignette
        name = "AppIcon" + suffix
        write_preview("BrandIcon" + suffix, Image.open(os.path.join(ASSETS, name + ".appiconset", name + ".png")))
    print("icônes écrites")


if __name__ == "__main__":
    main()
