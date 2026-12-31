#!/usr/bin/env python3
"""Les affiches de la fiche App Store de Sisyfold : une phrase en haut, une vraie capture du jeu en dessous.

Les captures viennent du flux « Sisyfold - captures » (branche ci-sisyfold-shots), prises sur les simulateurs de
l'iPhone Duo ouvert et d'un iPhone Pro Max. Rien n'est retouché : l'image est seulement réduite et encadrée.

    git fetch origin ci-sisyfold-shots && git worktree add /tmp/shots FETCH_HEAD
    python3 sisyfold/tools/affiches.py /tmp/shots

Écrit store/<langue>/NN-nom.png (2796 × 1290, iPhone 6,7 pouces) et store/<langue>/duo/NN-nom.png (2853 × 2007,
iPhone Duo). Demande Pillow et une police à empattements (DejaVu Serif ou Liberation Serif).
"""
import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
STORE = os.path.join(HERE, "..", "store")
GLAZE, CLAY, CLAY_LIGHT, WHITE = (24, 18, 14), (201, 106, 48), (217, 128, 63), (241, 229, 204)
FONTS = ["/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf", "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf",
         "/System/Library/Fonts/Supplemental/Georgia Bold.ttf"]
FONT = next((f for f in FONTS if os.path.exists(f)), None)

# (taille de l'affiche, préfixe des captures, sous-dossier de store/<langue>)
SETS = {
    "duo": ((2853, 2007), "duo-ouvert", "duo"),
    "iphone": ((2796, 1290), "iphone", ""),
}
# Pour chaque jeu : (nom de l'affiche, écran capturé, phrase en français, phrase en anglais)
POSTERS = {
    "duo": [
        ("colline", "accueil", "Sisyphe pousse son rocher. Toi, tu es la colline.", "Sisyphus pushes his boulder. You are the hill."),
        ("plie", "chute", "Plie ton iPhone Duo : la pente se dresse, tout dévale.", "Fold your iPhone Duo: the slope rises, down he goes."),
        ("pres", "pres", "Plus il tombe de haut, plus tu marques.", "The higher he falls from, the more you score."),
        ("attend", "attend", "Garde le téléphone plié : il attend. Il n'est pas idiot.", "Keep it folded and he waits. He is no fool."),
        ("libre", "fin", "S'il atteint le sommet, il est libre.", "If he reaches the summit, he is free."),
    ],
    "iphone": [
        ("colline", "accueil", "Sisyphe pousse son rocher. Toi, tu es la colline.", "Sisyphus pushes his boulder. You are the hill."),
        ("doigt", "chute", "Sans charnière ? Glisse le doigt : la colline se lève.", "No hinge? Drag a finger up: the hill rises."),
        ("pres", "pres", "Plus il tombe de haut, plus tu marques.", "The higher he falls from, the more you score."),
        ("libre", "fin", "S'il atteint le sommet, il est libre.", "If he reaches the summit, he is free."),
    ],
}


def capture(folder, prefix, lang, screen):
    found = sorted(glob.glob(os.path.join(folder, f"{prefix}-{lang}-*-{screen}.png")))
    return found[-1] if found else None


def fit(draw, text, width, start):
    """La plus grande taille de police qui fait tenir la phrase sur une ligne."""
    size = start
    while size > 20:
        font = ImageFont.truetype(FONT, size)
        if draw.textlength(text, font=font) <= width:
            return font
        size -= 2
    return ImageFont.truetype(FONT, size)


def poster(size, shot, text):
    w, h = size
    image = Image.new("RGB", size, GLAZE)
    draw = ImageDraw.Draw(image)
    band = round(h * 0.15)
    margin = round(h * 0.035)
    # La phrase, sur une ligne, couleur d'argile, entre deux filets comme sur le vase.
    font = fit(draw, text, w - 6 * margin, round(band * 0.44))
    box = draw.textbbox((0, 0), text, font=font)
    draw.text(((w - (box[2] - box[0])) / 2 - box[0], (band - (box[3] - box[1])) / 2 - box[1] + margin * 0.25), text, font=font, fill=CLAY_LIGHT)
    # La capture, entière, sous la phrase.
    picture = Image.open(shot).convert("RGB")
    if picture.height > picture.width:
        raise SystemExit(f"{shot} est debout : le flux doit la recoucher")
    room_w, room_h = w - 2 * margin, h - band - margin
    scale = min(room_w / picture.width, room_h / picture.height)
    pw, ph = round(picture.width * scale), round(picture.height * scale)
    picture = picture.resize((pw, ph), Image.LANCZOS)
    x, y = (w - pw) // 2, band + (room_h - ph) // 2
    radius = round(ph * 0.045)
    mask = Image.new("L", (pw, ph), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, pw - 1, ph - 1), radius, fill=255)
    line = max(3, round(h * 0.004))
    draw.rounded_rectangle((x - line, y - line, x + pw + line - 1, y + ph + line - 1), radius + line, fill=CLAY)
    image.paste(picture, (x, y), mask)
    return image


def main():
    if len(sys.argv) < 2 or not FONT:
        raise SystemExit(__doc__)
    folder = sys.argv[1]
    missing = []
    for kind, (size, prefix, sub) in SETS.items():
        for lang in ("fr", "en"):
            out = os.path.join(STORE, lang, sub)
            os.makedirs(out, exist_ok=True)
            for old in glob.glob(os.path.join(out, "[0-9][0-9]-*.png")):
                os.remove(old)
            for n, (name, screen, fr, en) in enumerate(POSTERS[kind], 1):
                shot = capture(folder, prefix, lang, screen)
                if not shot:
                    missing.append(f"{prefix}-{lang}-*-{screen}.png")
                    continue
                path = os.path.join(out, f"{n:02d}-{name}.png")
                poster(size, shot, fr if lang == "fr" else en).save(path, optimize=True)
                print(os.path.relpath(path, os.path.join(HERE, "..")), "<-", os.path.basename(shot))
    if missing:
        raise SystemExit("captures manquantes : " + ", ".join(missing))


if __name__ == "__main__":
    main()
