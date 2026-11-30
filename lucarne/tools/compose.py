"""Les captures de la fiche App Store de Lucarne : un titre, et l'écran du jeu dans un cadre, sur le vert nuit du jeu.

Les écrans viennent du workflow « Lucarne - captures » lancé avec store=1 (branche ci-lucarne-shots),
pris sur les simulateurs aux tailles de l'App Store : iPhone grand format et iPad 13 pouces.

python3 lucarne/tools/compose.py <dossier des captures>
-> lucarne/store/{fr,en}-N.png et ipad-{fr,en}-N.png
"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "store")
FONT = os.path.join(HERE, "..", "..", "pince", "tools", "fonts", "Fredoka-Bold.woff")
RAW = sys.argv[1]
GOLD, CHALK = (255, 215, 94), (245, 247, 242)

# numéro de la capture brute (ordre du workflow) : (titre en doré, suite en blanc craie)
SCREENS = [
    (1, {"fr": ("Le ballon, c'est toi", "esquive toute une équipe"), "en": ("You are the ball", "dodge a whole team")}),
    (2, {"fr": ("Dans la surface", "arme ta frappe et vise"), "en": ("In the box", "wind up your shot and aim")}),
    (3, {"fr": ("Saute par-dessus", "les tacles glissés"), "en": ("Jump over", "the sliding tackles")}),
    (4, {"fr": ("Chaque but", "te fait monter d'un niveau"), "en": ("Every goal", "takes you up a level")}),
    (5, {"fr": ("Revois tes temps forts", "et bats ton record"), "en": ("Watch your highlights", "and beat your best")}),
    (6, {"fr": ("Six ballons", "à débloquer"), "en": ("Six balls", "to unlock")}),
]
# appareil : préfixe du fichier final, taille finale, arrondi de l'écran (part de sa largeur)
DEVICES = {"iphone": ("", (1290, 2796), 0.125), "ipad": ("ipad-", (2064, 2752), 0.035)}


def background(w, h):
    """Le fond du jeu : la nuit d'un stade, avec la lueur verte de la pelouse en haut derrière le titre."""
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot((xs - w / 2) / w, (ys - h * 0.08) / h)
    glow = np.clip(1 - d / 0.75, 0, 1) ** 2
    arr = np.zeros((h, w, 3), np.float32)
    for c, (low, high) in enumerate(((9, 28), (18, 78), (14, 48))):
        arr[:, :, c] = low + (high - low) * glow
    return Image.fromarray(arr.astype(np.uint8)).convert("RGBA")


def fit(text, width, size):
    f = ImageFont.truetype(FONT, size)
    while f.getlength(text) > width and size > 20:
        size -= 4
        f = ImageFont.truetype(FONT, size)
    return f


def raw_file(device, lang, number):
    found = sorted(glob.glob(os.path.join(RAW, f"{device}-{lang}-{number:02d}-*.png")))
    return found[0] if found else None


def compose(device, lang, number, lines):
    prefix, (w, h), round_k = DEVICES[device]
    path = raw_file(device, lang, number)
    if not path:
        return None
    shot = Image.open(path).convert("RGB")
    img = background(w, h)
    d = ImageDraw.Draw(img)
    size = int(w * 0.088)
    f1, f2 = fit(lines[0], w * 0.9, size), fit(lines[1], w * 0.9, size)
    y = int(h * 0.05)
    for text, f, color in ((lines[0], f1, GOLD), (lines[1], f2, CHALK)):
        tw = f.getlength(text)
        d.text(((w - tw) / 2, y), text, font=f, fill=color + (255,))
        y += int(size * 1.16)
    # l'écran, dans son cadre (il déborde un peu en bas, comme un appareil qu'on tient)
    sw = int(w * 0.80)
    sh = int(sw * shot.height / shot.width)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    radius = int(sw * round_k)
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), radius, fill=255)
    bezel = int(w * 0.014)
    x0, y0 = (w - sw) // 2, int(h * 0.215)
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((x0 - bezel, y0 - bezel + int(w * 0.02), x0 + sw + bezel, y0 + sh + bezel + int(w * 0.02)),
                                             radius + bezel, fill=(0, 0, 0, 190))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(w * 0.022)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((x0 - bezel, y0 - bezel, x0 + sw + bezel, y0 + sh + bezel), radius + bezel, fill=(44, 74, 58, 255))
    d.rounded_rectangle((x0 - bezel // 2, y0 - bezel // 2, x0 + sw + bezel // 2, y0 + sh + bezel // 2), radius + bezel // 2, fill=(6, 10, 8, 255))
    img.paste(shot, (x0, y0), mask)
    return img.convert("RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    made = 0
    for device, (prefix, size, _) in DEVICES.items():
        for lang in ("fr", "en"):
            for n, (number, texts) in enumerate(SCREENS, start=1):
                img = compose(device, lang, number, texts[lang])
                if img is None:
                    print("manque", device, lang, number)
                    continue
                assert img.size == size
                img.save(os.path.join(OUT, f"{prefix}{lang}-{n}.png"), optimize=True)
                made += 1
    print(made, "captures composées")


if __name__ == "__main__":
    main()
