"""Les captures de la fiche App Store de Peekaclaw : un titre, et l'écran du jeu dans un cadre, sur un fond pastel.

Les écrans viennent du workflow « Peekaclaw - captures » (branche ci-pince-shots), pris sur les simulateurs aux tailles
de l'App Store (iPhone 6,9 pouces, iPad 13 pouces, iPhone Duo ouvert), en français et en anglais.

python3 pince/tools/compose.py <dossier des captures>
-> pince/store/{fr,en}-N.png, ipad-{fr,en}-N.png, duo-{fr,en}-N.png, iap-review.png
"""
import glob, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "store")
FONT = os.path.join(HERE, "fonts", "Fredoka-Bold.woff")
RAW = sys.argv[1]
ROSE, PLUM = (232, 85, 140), (74, 44, 79)

# écran : (titre en rose, suite en prune)
SCREENS = [
    ("game", {"fr": ("La machine à pince", "en relief"), "en": ("The claw machine", "in real 3D")}),
    ("left", {"fr": ("Bouge la tête :", "tu vois derrière la vitre"), "en": ("Move your head:", "peek behind the glass")}),
    ("grab", {"fr": ("Vise juste", "et attrape-le !"), "en": ("Aim true", "and grab it!")}),
    ("win", {"fr": ("Gagné !", "Partage ta prise"), "en": ("You got one!", "Share your catch")}),
    ("all", {"fr": ("Quinze doudous", "à collectionner"), "en": ("Fifteen plushies", "to collect")}),
    # Pendant les fêtes
    ("noel", {"fr": ("La machine de Noël", "et ses doudous de saison"), "en": ("The Christmas machine", "and its seasonal plushies")}),
    ("advent", {"fr": ("Calendrier de l'Avent :", "une surprise par jour"), "en": ("Advent calendar:", "a surprise every day")}),
]
DUO_LABEL = {"fr": "iPhone Duo ouvert : la plus grande vitrine", "en": "iPhone Duo unfolded: the biggest window"}
# appareil : préfixe du fichier final, taille finale, arrondi de l'écran (part de sa largeur)
DEVICES = {"iphone": ("", (1290, 2796), 0.125), "ipad": ("ipad-", (2064, 2752), 0.035), "duo": ("duo-", (2007, 2853), 0.055)}


def background(w, h):
    stops = [(255, 211, 226), (255, 232, 204), (214, 243, 234)]
    ys = np.linspace(0, len(stops) - 1, h)
    arr = np.zeros((h, w, 3), np.float32)
    for c in range(3):
        arr[:, :, c] = np.interp(ys, np.arange(len(stops)), [s[c] for s in stops])[:, None]
    img = Image.fromarray(arr.astype(np.uint8)).convert("RGBA")
    d = ImageDraw.Draw(img)
    for s in range(14):                                      # quelques étoiles claires
        cx, cy, r = (s * 733 + 190) % w, (s * 977 + 240) % h, w * (0.008 + 0.006 * (s % 3))
        pts = []
        for i in range(8):
            import math
            a = math.pi / 4 * i
            rr = r if i % 2 == 0 else r * 0.32
            pts.append((cx + rr * math.sin(a), cy - rr * math.cos(a)))
        d.polygon(pts, fill=(255, 255, 255, 190))
    return img


def fit(text, width, size):
    f = ImageFont.truetype(FONT, size)
    while f.getlength(text) > width and size > 20:
        size -= 4
        f = ImageFont.truetype(FONT, size)
    return f


def raw_file(device, lang, route):
    """La capture brute : pour l'iPhone Duo, celle de l'écran intérieur (le plus grand des deux)."""
    found = sorted(glob.glob(os.path.join(RAW, f"{device}-{lang}-??-{route}-primary*.png")))
    found = [f for f in found if "-large-" not in f]
    if not found:
        return None
    return max(found, key=lambda f: Image.open(f).size[0] * Image.open(f).size[1])


def compose(device, lang, route, lines):
    lang = lang if lang in DUO_LABEL else "en"
    prefix, (w, h), round_k = DEVICES[device]
    path = raw_file(device, lang, route)
    if not path:
        return None
    shot = Image.open(path).convert("RGB")
    img = background(w, h)
    d = ImageDraw.Draw(img)
    wide_raw = Image.open(path).width > Image.open(path).height
    size = int(w * (0.098 if wide_raw else 0.088))
    f1, f2 = fit(lines[0], w * 0.9, size), fit(lines[1], w * 0.9, size)
    y = int(h * (0.085 if wide_raw else 0.052))
    for text, f, color in ((lines[0], f1, ROSE), (lines[1], f2, PLUM)):
        tw = f.getlength(text)
        d.text(((w - tw) / 2, y), text, font=f, fill=color + (255,), stroke_width=max(4, size // 12), stroke_fill=(255, 255, 255, 255))
        y += int(size * 1.16)
    # l'écran, dans son cadre (l'iPhone Duo ouvert est plus large que haut : il prend presque toute la largeur)
    wide = shot.width > shot.height
    sw = int(w * (0.92 if wide else 0.80))
    sh = int(sw * shot.height / shot.width)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    radius = int(sw * round_k)
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), radius, fill=255)
    bezel = int(w * 0.014)
    x0, y0 = (w - sw) // 2, int(h * (0.33 if wide else 0.215))
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((x0 - bezel, y0 - bezel + int(w * 0.02), x0 + sw + bezel, y0 + sh + bezel + int(w * 0.02)),
                                             radius + bezel, fill=(74, 44, 79, 120))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(w * 0.022)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((x0 - bezel, y0 - bezel, x0 + sw + bezel, y0 + sh + bezel), radius + bezel, fill=(43, 24, 48, 255))
    img.paste(shot, (x0, y0), mask)
    if wide:
        # Sous l'iPhone Duo ouvert, une étiquette : c'est l'appareil pour lequel le jeu est pensé.
        text = DUO_LABEL[lang]
        f = fit(text, w * 0.8, int(w * 0.05))
        tw = f.getlength(text)
        cy, half = int(h * 0.885), int(w * 0.052)
        d.rounded_rectangle(((w - tw) / 2 - half, cy - half, (w + tw) / 2 + half, cy + half), half, fill=ROSE + (255,))
        d.text(((w - tw) / 2, cy - int(w * 0.034)), text, font=f, fill=(255, 255, 255, 255))
    return img.convert("RGB")


def main():
    made = 0
    for device, (prefix, size, _) in DEVICES.items():
        for lang in ("fr", "en"):
            for n, (route, texts) in enumerate(SCREENS, start=1):
                img = compose(device, lang, route, texts[lang])
                if img is None:
                    print("manque", device, lang, route)
                    continue
                img.save(os.path.join(OUT, f"{prefix}{lang}-{n}.png"), optimize=True)
                made += 1
    # La capture demandée par Apple pour vérifier l'achat : la carte du Pass, telle quelle.
    review = raw_file("iphone", "en", "pass")
    if review:
        Image.open(review).convert("RGB").save(os.path.join(OUT, "iap-review.png"), optimize=True)
    print(made, "captures composées")


if __name__ == "__main__":
    main()
