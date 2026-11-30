"""Les captures de la fiche App Store de ButterPanic : un titre, et l'écran du jeu dans un cadre, sur le fond sombre du jeu.

Les écrans viennent du workflow « Noisette - captures » lancé avec store=1 et lang="fr en" (branche ci-noisette-shots),
pris sur les simulateurs aux tailles de l'App Store : iPhone 6,9 pouces, iPad 13 pouces, iPhone Duo ouvert.

python3 noisette/tools/compose.py <dossier des captures>
-> noisette/store/{fr,en}-N.png, ipad-{fr,en}-N.png, duo-{fr,en}-N.png et noisette/tools/review/full_review.png
"""
import glob, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "store")
REVIEW = os.path.join(HERE, "review", "full_review.png")
FONT = os.path.join(HERE, "..", "..", "pince", "tools", "fonts", "Fredoka-Bold.woff")
RAW = sys.argv[1]
BUTTER, CREAM = (255, 215, 94), (255, 246, 222)

# numéro de la capture brute (ordre du workflow) : (titre en jaune beurre, suite en crème)
SCREENS = [
    (1, {"fr": ("Incline ton téléphone", "le beurre glisse et fond"), "en": ("Tilt your phone", "the butter slides and melts")}),
    (2, {"fr": ("Douze poêles", "douze pièges"), "en": ("Twelve pans", "twelve tricks")}),
    (3, {"fr": ("Miel, chocolat, huile", "chacun sa physique"), "en": ("Honey, chocolate, oil", "each with its own physics")}),
    (4, {"fr": ("Contre la montre", "et classement mondial"), "en": ("Time attack", "and a world ranking")}),
    (5, {"fr": ("144 étoiles", "à décrocher"), "en": ("144 stars", "to earn")}),
    (6, {"fr": ("Bonus : fais sauter", "la crêpe et rattrape-la"), "en": ("Bonus: flip the crêpe", "and catch it")}),
]
# appareil : préfixe du fichier final, taille finale, arrondi de l'écran (part de sa largeur)
DEVICES = {"iphone": ("", (1290, 2796), 0.125), "ipad": ("ipad-", (2064, 2752), 0.035), "duo": ("duo-", (2007, 2853), 0.055)}


def background(w, h):
    """Le fond du jeu : une cuisinière sombre, avec une lueur chaude en haut derrière le titre."""
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot((xs - w / 2) / w, (ys - h * 0.08) / h)
    glow = np.clip(1 - d / 0.75, 0, 1) ** 2
    arr = np.zeros((h, w, 3), np.float32)
    for c, (low, high) in enumerate(((16, 74), (17, 60), (20, 44))):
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
    if device == "ipad":
        # Sur la fiche iPad, on parle d'iPad.
        lines = tuple(t.replace("ton téléphone", "ton iPad").replace("your phone", "your iPad") for t in lines)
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
    for text, f, color in ((lines[0], f1, BUTTER), (lines[1], f2, CREAM)):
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
    d.rounded_rectangle((x0 - bezel, y0 - bezel, x0 + sw + bezel, y0 + sh + bezel), radius + bezel, fill=(58, 61, 68, 255))
    d.rounded_rectangle((x0 - bezel // 2, y0 - bezel // 2, x0 + sw + bezel // 2, y0 + sh + bezel // 2), radius + bezel // 2, fill=(8, 8, 9, 255))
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
    # La capture demandée par Apple pour vérifier l'achat : l'écran du Pass, tel quel.
    review = raw_file("iphone", "en", 7)
    if review:
        os.makedirs(os.path.dirname(REVIEW), exist_ok=True)
        Image.open(review).convert("RGB").save(REVIEW, optimize=True)
        print("capture de l'achat :", os.path.normpath(REVIEW))
    print(made, "captures composées")


if __name__ == "__main__":
    main()
