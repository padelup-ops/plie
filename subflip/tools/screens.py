#!/usr/bin/env python3
"""SUBFLIP : met en page les captures d'écran de la fiche App Store (1290 × 2796, anglais et français).

    SHOTS_DIR=/tmp/ecrans SHOTS_RATIO=2.5 flutter test test/store_shots_test.dart --update-goldens
    python3 tools/screens.py /tmp/ecrans            # écrit store/screenshots/<langue>/<n>-<nom>.png

Chaque image : une phrase en haut, et dessous l'écran de l'app dans un cadre de téléphone qui dépasse par le bas.
Les écrans viennent de test/store_shots_test.dart (l'app elle-même, avec les abonnements de l'exemple) ; la
dernière image montre les widgets tels que les dessine le Mac de GitHub (store/widgets/, copiés de la branche
ci-subflip-logs). Rien n'est retouché : les écrans sont posés tels quels dans le cadre.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
FONTS = os.path.join(ROOT, "assets", "fonts")
WIDGETS = os.path.join(ROOT, "store", "widgets")

W, H = 1290, 2796          # la taille demandée par Apple pour un iPhone de 6,9 pouces
K = 2.5                    # pixels par point de l'écran posé dans le cadre : un écran de 430 × 932 points
SW, SH = 1075, 2330        # l'écran, en pixels
BEZEL, RADIUS = 18, 150    # le cadre du téléphone et son arrondi
TOP = 590                  # le haut du téléphone
SS = 3                     # les formes sont dessinées trois fois trop grandes puis réduites : bords lisses
INK, GREY, BACK = (17, 17, 20), (110, 110, 120), (242, 242, 246)

# L'ordre des images, l'écran que chacune montre, et sa phrase dans les deux langues.
SHOTS = [
    ("month", "Your subscriptions\non one calendar", "Vos abonnements\nsur un seul calendrier"),
    ("flip", "Flip the page to see\nwhat’s due next", "Tournez la page :\nvoici ce qui arrive"),
    ("next", "Every month’s total\nat a glance", "Le total du mois\nd’un coup d’œil"),
    ("reminders", "A reminder before\neach payment", "Un rappel avant\nchaque paiement"),
    ("add", "140+ services\nready to pick", "Plus de 140 services\nprêts à choisir"),
    ("widgets", "Widgets on your\nHome Screen", "Des widgets sur\nl’écran d’accueil"),
]
PRO = {"en": "With Subflip Pro", "fr": "Avec Subflip Pro"}


def font(weight, size):
    return ImageFont.truetype(os.path.join(FONTS, f"Inter-{weight}.ttf"), size)


def line(draw, text, f, y, fill, tracking=0.0, cx=W / 2):
    """Écrit une ligne centrée sur [cx], les lettres resserrées de [tracking] fois la taille du texte."""
    step = tracking * f.size
    width = f.getlength(text) + step * (len(text) - 1)
    x = cx - width / 2
    for i, ch in enumerate(text):
        # La place de la lettre : la fin du texte jusqu'à elle, moins sa propre largeur (le crénage est ainsi gardé).
        draw.text((x + f.getlength(text[: i + 1]) - f.getlength(ch) + step * i, y), ch, font=f, fill=fill)


def rounded(size, radius, fill):
    """Un rectangle arrondi aux bords lisses, sur fond transparent."""
    big = Image.new("RGBA", (size[0] * SS, size[1] * SS), (0, 0, 0, 0))
    ImageDraw.Draw(big).rounded_rectangle((0, 0, size[0] * SS - 1, size[1] * SS - 1), radius * SS, fill=fill)
    return big.resize(size, Image.LANCZOS)


def shadow(canvas, box, radius, blur, dy, alpha):
    """L'ombre douce d'un rectangle arrondi."""
    x0, y0, x1, y1 = box
    pad = blur * 3
    layer = Image.new("RGBA", (x1 - x0 + 2 * pad, y1 - y0 + 2 * pad), (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle((pad, pad, pad + x1 - x0, pad + y1 - y0), radius, fill=(0, 0, 0, alpha))
    canvas.alpha_composite(layer.filter(ImageFilter.GaussianBlur(blur)), (x0 - pad, y0 - pad + dy))


def status_bar(dark=False):
    """L'heure, le réseau et la batterie d'un iPhone, et la pastille noire du haut de l'écran."""
    layer = Image.new("RGBA", (SW * SS, int(60 * K) * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    u = K * SS  # un point de l'écran
    ink = (255, 255, 255, 255) if dark else (0, 0, 0, 255)
    d.rounded_rectangle((152 * u, 11 * u, 278 * u, 48 * u), 18.5 * u, fill=(0, 0, 0, 255))
    f = font("SemiBold", int(17 * u))
    d.text((61 * u, 30 * u), "9:41", font=f, fill=ink, anchor="mm")
    # Le réseau : quatre barres qui montent.
    for i in range(4):
        x = (332 + i * 5.2) * u
        d.rounded_rectangle((x, (34.5 - 3.4 - i * 2.4) * u, x + 3.2 * u, 35.5 * u), 0.9 * u, fill=ink)
    # Le wifi : un point et deux arcs.
    cx, cy = 363.5 * u, 35 * u
    for n, r in enumerate((4.2, 8.2, 12.2)):
        if n == 0:
            d.pieslice((cx - r * u, cy - r * u, cx + r * u, cy + r * u), 225, 315, fill=ink)
        else:
            d.arc((cx - r * u, cy - r * u, cx + r * u, cy + r * u), 225, 315, fill=ink, width=int(2.3 * u))
    # La batterie, pleine.
    d.rounded_rectangle((377 * u, 24 * u, 402 * u, 36.5 * u), 3.8 * u, outline=ink[:3] + (115,), width=int(1.1 * u))
    d.rounded_rectangle((379 * u, 26 * u, 400 * u, 34.5 * u), 2.2 * u, fill=ink)
    d.rounded_rectangle((403.3 * u, 28 * u, 404.8 * u, 32.5 * u), 0.7 * u, fill=ink[:3] + (115,))
    return layer.resize((SW, int(60 * K)), Image.LANCZOS)


def home_screen(lang):
    """Un écran d'accueil sobre, avec les deux widgets à leur taille réelle et des emplacements d'apps vides."""
    screen = Image.new("RGBA", (SW, SH))
    top, bottom = (196, 212, 250), (236, 222, 240)
    px = screen.load()
    for y in range(SH):
        t = y / (SH - 1)
        row = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,)
        for x in range(SW):
            px[x, y] = row
    suffix = "_fr" if lang == "fr" else ""

    def widget(name, x, y):
        image = Image.open(os.path.join(WIDGETS, name)).convert("RGBA")
        image = image.resize((round(image.width * K / 3), round(image.height * K / 3)), Image.LANCZOS)
        at = (round(x * K), round(y * K))
        shadow(screen, (at[0], at[1], at[0] + image.width, at[1] + image.height), 55, 22, 14, 38)
        screen.alpha_composite(image, at)

    def slot(x, y, size=64):
        screen.alpha_composite(rounded((round(size * K), round(size * K)), round(size * K * 0.225), (255, 255, 255, 120)),
                               (round(x * K), round(y * K)))

    widget(f"medium{suffix}.png", 46, 84)
    widget(f"small{suffix}.png", 46, 270)
    for row in range(2):
        for col in range(2):
            slot(226 + col * 94, 270 + row * 94)
    for row in range(3):
        for col in range(4):
            slot(46 + col * 91.3, 458 + row * 98)
    dock = rounded((round(398 * K), round(96 * K)), round(34 * K), (255, 255, 255, 90))
    screen.alpha_composite(dock, (round(16 * K), round(808 * K)))
    for col in range(4):
        slot(46 + col * 91.3, 824)
    return screen


def page(screen, title, note=None):
    """Une image de la fiche : la phrase, puis l'écran dans son cadre de téléphone."""
    canvas = Image.new("RGBA", (W, H), BACK + (255,))
    draw = ImageDraw.Draw(canvas)
    lines = title.split("\n")
    f = font("Bold", 112)
    y = 150 if len(lines) > 1 else 215
    for text in lines:
        line(draw, text, f, y, INK, -0.035)
        y += 128
    if note:
        line(draw, note, font("SemiBold", 46), y + 22, GREY, -0.01)

    x0 = (W - SW - 2 * BEZEL) // 2
    box = (x0, TOP, x0 + SW + 2 * BEZEL, TOP + SH + 2 * BEZEL)
    shadow(canvas, box, RADIUS, 46, 34, 70)
    canvas.alpha_composite(rounded((box[2] - box[0], box[3] - box[1]), RADIUS, (12, 12, 14, 255)), (box[0], box[1]))
    inner = rounded((SW + 6, SH + 6), RADIUS - BEZEL + 3, (58, 58, 64, 255))  # un liseré plus clair au bord de l'écran
    canvas.alpha_composite(inner, (box[0] + BEZEL - 3, box[1] + BEZEL - 3))
    mask = rounded((SW, SH), RADIUS - BEZEL, (255, 255, 255, 255)).getchannel("A")
    shown = screen.convert("RGBA")
    shown.alpha_composite(status_bar(), (0, 0))
    canvas.paste(shown, (box[0] + BEZEL, box[1] + BEZEL), mask)
    return canvas.convert("RGB")


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    raw = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "store", "screenshots")
    for lang in ("en", "fr"):
        os.makedirs(os.path.join(out, lang), exist_ok=True)
        for n, (name, en, fr) in enumerate(SHOTS, 1):
            if name == "widgets":
                screen, note = home_screen(lang), PRO[lang]
            else:
                screen, note = Image.open(os.path.join(raw, f"ios-{lang}-{name}.png")), None
                if screen.size != (SW, SH):
                    sys.exit(f"ÉCHEC  {name} ({lang}) fait {screen.size} : relancer le test avec SHOTS_RATIO={K}")
            image = page(screen, fr if lang == "fr" else en, note)
            path = os.path.join(out, lang, f"{n}-{name}.png")
            image.save(path, optimize=True)
            print("ok    ", os.path.relpath(path, ROOT), image.size, image.mode)


if __name__ == "__main__":
    main()
