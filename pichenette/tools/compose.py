"""Les captures de la fiche App Store de Punching : un titre d'affiche de combat, et l'écran du jeu dans un cadre,
sur le noir et la braise du jeu.

Les écrans viennent du workflow « Pichenette - captures » lancé avec store=1 (branche ci-pichenette-shots),
pris sur le simulateur d'iPhone grand format.

python3 pichenette/tools/compose.py <dossier des captures>
-> pichenette/store/{fr,en}-N.png
"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "store")
FONT = os.path.join(HERE, "..", "..", "vicefold", "Fonts", "Anton-Regular.ttf")
RAW = sys.argv[1]
GOLD, WHITE = (255, 196, 61), (255, 255, 255)
SIZE = (1290, 2796)
# Les titres penchent, comme ceux du jeu.
LEAN = 0.16

# numéro de la capture brute (ordre du workflow) : (titre en doré, suite en blanc)
SCREENS = [
    (3, {"fr": ("Qui est le plus fort ?", "Fais sonner la cloche à 999"), "en": ("Who's the strongest?", "Ring the bell at 999")}),
    (2, {"fr": ("Le ballon descend", "Frappe l'écran d'un doigt"), "en": ("The bag drops", "Hit the screen with one finger")}),
    (1, {"fr": ("L'accéléromètre", "mesure la force de ton coup"), "en": ("The accelerometer", "measures how hard you hit")}),
    (4, {"fr": ("Trois coups par partie", "comme sur les vraies machines"), "en": ("Three hits a game", "just like the real machines")}),
    (6, {"fr": ("Dix rangs à gravir", "de Poids plume à K.-O."), "en": ("Ten ranks to climb", "from Featherweight to Knockout")}),
    (5, {"fr": ("Cinq lieux", "de la salle de boxe au toit de la ville"), "en": ("Five venues", "from the boxing gym to the rooftop")}),
]


def background(w, h):
    """Le fond : du noir, avec la lueur de braise de la borne en haut derrière le titre."""
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot((xs - w / 2) / w, (ys - h * 0.06) / h)
    glow = np.clip(1 - d / 0.7, 0, 1) ** 2
    arr = np.zeros((h, w, 3), np.float32)
    for c, (low, high) in enumerate(((10, 150), (10, 34), (14, 22))):
        arr[:, :, c] = low + (high - low) * glow
    return Image.fromarray(arr.astype(np.uint8)).convert("RGBA")


def title(text, width, size, color):
    """Une ligne de titre en capitales penchées, réduite si elle ne tient pas dans la largeur."""
    text = text.upper()
    f = ImageFont.truetype(FONT, size)
    while f.getlength(text) * 1.0 + size * LEAN > width and size > 20:
        size -= 4
        f = ImageFont.truetype(FONT, size)
    tw, th = int(f.getlength(text)) + 8, int(size * 1.32)
    line = Image.new("RGBA", (tw + int(th * LEAN) + 8, th), (0, 0, 0, 0))
    ImageDraw.Draw(line).text((4 + int(th * LEAN), int(size * 0.02)), text, font=f, fill=color + (255,))
    # penche vers la droite : le haut de la ligne avance
    return line.transform(line.size, Image.AFFINE, (1, LEAN, -th * LEAN, 0, 1, 0), Image.BICUBIC)


def raw_file(lang, number):
    found = sorted(glob.glob(os.path.join(RAW, f"{lang}-{number:02d}-*.png")))
    return found[0] if found else None


def compose(lang, number, lines):
    w, h = SIZE
    path = raw_file(lang, number)
    if not path:
        return None
    shot = Image.open(path).convert("RGB")
    img = background(w, h)
    y = int(h * 0.04)
    for text, size, color in ((lines[0], int(w * 0.118), GOLD), (lines[1], int(w * 0.074), WHITE)):
        line = title(text, w * 0.92, size, color)
        img.alpha_composite(line, ((w - line.width) // 2, y))
        y += int(size * 1.3)
    # l'écran, dans son cadre (il déborde un peu en bas, comme un appareil qu'on tient)
    sw = int(w * 0.80)
    sh = int(sw * shot.height / shot.width)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    radius = int(sw * 0.125)
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), radius, fill=255)
    bezel = int(w * 0.014)
    x0, y0 = (w - sw) // 2, int(h * 0.215)
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((x0 - bezel, y0 - bezel + int(w * 0.02), x0 + sw + bezel, y0 + sh + bezel + int(w * 0.02)),
                                             radius + bezel, fill=(0, 0, 0, 200))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(w * 0.022)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((x0 - bezel, y0 - bezel, x0 + sw + bezel, y0 + sh + bezel), radius + bezel, fill=(74, 30, 26, 255))
    d.rounded_rectangle((x0 - bezel // 2, y0 - bezel // 2, x0 + sw + bezel // 2, y0 + sh + bezel // 2), radius + bezel // 2, fill=(8, 8, 10, 255))
    img.paste(shot, (x0, y0), mask)
    return img.convert("RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    made = 0
    for lang in ("fr", "en"):
        for n, (number, texts) in enumerate(SCREENS, start=1):
            img = compose(lang, number, texts[lang])
            if img is None:
                print("manque", lang, number)
                continue
            assert img.size == SIZE
            img.save(os.path.join(OUT, f"{lang}-{n}.png"), optimize=True)
            made += 1
    print(made, "captures composées")


if __name__ == "__main__":
    main()
