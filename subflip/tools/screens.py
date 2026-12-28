#!/usr/bin/env python3
"""SUBFLIP : met en page les images des fiches des stores, en anglais et en français.

    SHOTS_DIR=/tmp/ecrans SHOTS_RATIO=2.5 flutter test test/store_shots_test.dart --update-goldens
    python3 tools/screens.py /tmp/ecrans               # App Store : store/screenshots/<langue>/<n>-<nom>.png
    SHOTS_DIR=/tmp/ecrans-play SHOTS_RATIO=2.4 flutter test test/store_shots_test.dart --update-goldens
    python3 tools/screens.py --play /tmp/ecrans-play   # Google Play : store/play/<langue>/…, et la bannière

    SHOTS_DEVICE=ipad SHOTS_DIR=/tmp/ecrans SHOTS_RATIO=1.6 flutter test test/store_shots_test.dart --update-goldens
    SHOTS_DEVICE=duo (puis duo-closed) SHOTS_RATIO=1.94 …    # iPhone Duo ouvert, puis fermé
    python3 tools/screens.py --ipad /tmp/ecrans        # store/screenshots/<langue>/ipad/, 2064 × 2752
    python3 tools/screens.py --duo /tmp/ecrans         # store/screenshots/<langue>/duo/, 2007 × 2853

Les captures de l'Apple Watch sont celles du simulateur, telles quelles (store/screenshots/<langue>/watch/, copiées de
la branche ci-subflip-logs).

Chaque capture : une phrase en haut, et dessous l'écran de l'app dans un cadre de téléphone qui dépasse par le bas.
Les écrans viennent de test/store_shots_test.dart (l'app elle-même, avec les abonnements de l'exemple) ; la
dernière image montre les widgets tels que les dessinent le Mac de GitHub (store/widgets/, copiés de la branche
ci-subflip-logs) et le contrôle Android (store/widgets/android/, copiés de ci-subflip-android). Rien n'est
retouché : les écrans sont posés tels quels dans le cadre.

Deux formats. App Store : 1290 × 2796, la taille de l'iPhone de 6,9 pouces. Google Play : 1242 × 2208 (9:16, Google
refuse une image plus de deux fois plus haute que large), avec en plus la bannière de 1024 × 500 de la fiche.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..")
FONTS = os.path.join(ROOT, "assets", "fonts")
STORE = os.path.join(ROOT, "store")
SS = 3                     # les formes sont dessinées trois fois trop grandes puis réduites : bords lisses
INK, GREY, BACK = (17, 17, 20), (110, 110, 120), (242, 242, 246)
SCREEN = (430, 932)        # l'écran du téléphone, en points


class Format:
    """Les mesures d'un format d'image : la toile, l'écran posé dedans, le cadre du téléphone."""

    def __init__(self, name, size, ratio, top, bezel, radius, title, look, widgets, out):
        self.name, self.size, self.k, self.top, self.bezel, self.radius = name, size, ratio, top, bezel, radius
        self.title, self.look, self.widgets, self.out = title, look, widgets, out
        self.screen = (round(SCREEN[0] * ratio), round(SCREEN[1] * ratio))


APP_STORE = Format("App Store", (1290, 2796), 2.5, top=590, bezel=18, radius=150, title=112, look="ios",
                   widgets=os.path.join(STORE, "widgets"), out=os.path.join(STORE, "screenshots"))
PLAY = Format("Google Play", (1242, 2208), 2.4, top=556, bezel=15, radius=112, title=106, look="android",
              widgets=os.path.join(STORE, "widgets", "android"), out=os.path.join(STORE, "play"))

# L'ordre des images, l'écran que chacune montre, et sa phrase dans les deux langues.
SHOTS = [
    ("month", "Your subscriptions\non one calendar", "Vos abonnements\nsur un seul calendrier"),
    ("insights", "See what they all\ncost you a year", "Voyez ce que tout\ncoûte en un an"),
    ("detail", "What each one\nhas cost so far", "Ce que chacun\nvous a déjà coûté"),
    ("year", "The whole year\nat a glance", "Toute l’année\nd’un coup d’œil"),
    ("find", "Find what you\nalready pay for", "Trouvez ce que\nvous payez déjà"),
    ("reminders", "A reminder before\neach payment", "Un rappel avant\nchaque paiement"),
    ("add", "140+ services\nready to pick", "Plus de 140 services\nprêts à choisir"),
    ("widgets", "Widgets on your\nHome Screen", "Des widgets sur\nl’écran d’accueil"),
]
# L'iPad et l'iPhone Duo : le calendrier reste à gauche, l'image dit ce qui change à droite.
WIDE = [
    ("month", "Your subscriptions\non one calendar", "Vos abonnements\nsur un seul calendrier"),
    ("detail", "Tap a day,\nsee what it costs", "Touchez un jour,\nvoyez ce qu’il coûte"),
    ("insights", "See what they all\ncost you a year", "Voyez ce que tout\ncoûte en un an"),
    ("year", "The whole year\nat a glance", "Toute l’année\nd’un coup d’œil"),
    ("add", "140+ services\nready to pick", "Plus de 140 services\nprêts à choisir"),
]
# Les écrans au fond sombre : l'heure et la batterie s'y écrivent en blanc.
DARK = {"detail", "year"}
PRO = {"en": "With Subflip Pro", "fr": "Avec Subflip Pro"}
# La bannière de Google Play : le nom, puis la phrase d'accroche.
BANNER = {"en": "Your subscriptions\non one calendar", "fr": "Vos abonnements\nsur un seul calendrier"}


def font(weight, size):
    return ImageFont.truetype(os.path.join(FONTS, f"Inter-{weight}.ttf"), int(size))


def line(draw, text, f, y, fill, tracking=0.0, cx=None, x=None):
    """Écrit une ligne, centrée sur [cx] ou partant de [x], les lettres resserrées de [tracking] fois la taille."""
    step = tracking * f.size
    if x is None:
        x = cx - (f.getlength(text) + step * (len(text) - 1)) / 2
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


def status_bar(fmt, dark=False):
    """Le haut de l'écran : l'heure, le réseau et la batterie, comme les montre un iPhone ou un téléphone Android."""
    width, height = fmt.screen[0], round(60 * fmt.k)
    layer = Image.new("RGBA", (width * SS, height * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    u = fmt.k * SS  # un point de l'écran
    ink, faint = ((255, 255, 255, 255), (255, 255, 255, 130)) if dark else ((0, 0, 0, 255), (0, 0, 0, 115))
    if fmt.look == "ios":
        d.rounded_rectangle((152 * u, 11 * u, 278 * u, 48 * u), 18.5 * u, fill=(0, 0, 0, 255))   # la pastille noire
        d.text((61 * u, 30 * u), "9:41", font=font("SemiBold", 17 * u), fill=ink, anchor="mm")
        for i in range(4):   # le réseau : quatre barres qui montent
            x = (332 + i * 5.2) * u
            d.rounded_rectangle((x, (34.5 - 3.4 - i * 2.4) * u, x + 3.2 * u, 35.5 * u), 0.9 * u, fill=ink)
        cx, cy = 363.5 * u, 35 * u   # le wifi : un point et deux arcs
        for n, r in enumerate((4.2, 8.2, 12.2)):
            if n == 0:
                d.pieslice((cx - r * u, cy - r * u, cx + r * u, cy + r * u), 225, 315, fill=ink)
            else:
                d.arc((cx - r * u, cy - r * u, cx + r * u, cy + r * u), 225, 315, fill=ink, width=int(2.3 * u))
        d.rounded_rectangle((377 * u, 24 * u, 402 * u, 36.5 * u), 3.8 * u, outline=faint, width=int(1.1 * u))
        d.rounded_rectangle((379 * u, 26 * u, 400 * u, 34.5 * u), 2.2 * u, fill=ink)
        d.rounded_rectangle((403.3 * u, 28 * u, 404.8 * u, 32.5 * u), 0.7 * u, fill=faint)
    else:
        d.ellipse((204 * u, 15 * u, 226 * u, 37 * u), fill=ink)   # l'objectif, au milieu
        d.text((28 * u, 26.5 * u), "12:30", font=font("Medium", 15 * u), fill=ink, anchor="lm")
        cx, cy = 356 * u, 33 * u   # le wifi : un éventail plein
        d.pieslice((cx - 13 * u, cy - 13 * u, cx + 13 * u, cy + 13 * u), 225, 315, fill=ink)
        d.polygon([(367 * u, 33 * u), (381 * u, 33 * u), (381 * u, 19 * u)], fill=ink)   # le réseau : un triangle
        d.rounded_rectangle((389 * u, 20 * u, 398 * u, 33.5 * u), 1.6 * u, fill=ink)     # la batterie, debout
        d.rounded_rectangle((391.5 * u, 18.4 * u, 395.5 * u, 20.5 * u), 0.6 * u, fill=ink)
    return layer.resize((width, height), Image.LANCZOS)


def home_screen(fmt, lang):
    """Un écran d'accueil sobre, avec les deux widgets à leur taille réelle et des emplacements d'apps vides."""
    width, height = fmt.screen
    k = fmt.k
    screen = Image.new("RGBA", (width, height))
    top, bottom = (196, 212, 250), (236, 222, 240)
    px = screen.load()
    for y in range(height):
        t = y / (height - 1)
        row = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,)
        for x in range(width):
            px[x, y] = row
    suffix = "_fr" if lang == "fr" else ""

    def widget(name, x, y, corner):
        image = Image.open(os.path.join(fmt.widgets, name)).convert("RGBA")
        # Les widgets sont dessinés à 3 pixels par point.
        image = image.resize((round(image.width * k / 3), round(image.height * k / 3)), Image.LANCZOS)
        at = (round(x * k), round(y * k))
        shadow(screen, (at[0], at[1], at[0] + image.width, at[1] + image.height), round(corner * k), 22, 14, 38)
        screen.alpha_composite(image, at)

    def slot(x, y, size, corner):
        side = round(size * k)
        screen.alpha_composite(rounded((side, side), round(side * corner), (255, 255, 255, 120)),
                               (round(x * k), round(y * k)))

    if fmt.look == "ios":
        widget(f"medium{suffix}.png", 46, 84, 22)
        widget(f"small{suffix}.png", 46, 270, 22)
        for row in range(2):
            for col in range(2):
                slot(226 + col * 94, 270 + row * 94, 64, 0.225)
        for row in range(3):
            for col in range(4):
                slot(46 + col * 91.3, 458 + row * 98, 64, 0.225)
        dock = rounded((round(398 * k), round(96 * k)), round(34 * k), (255, 255, 255, 90))
        screen.alpha_composite(dock, (round(16 * k), round(808 * k)))
        for col in range(4):
            slot(46 + col * 91.3, 824, 64, 0.225)
    else:
        widget(f"wide{suffix}.png", 55, 84, 24)
        widget(f"small{suffix}.png", 55, 260, 24)
        for row in range(2):
            for col in range(2):
                slot(245 + col * 81, 264 + row * 82, 58, 0.5)
        for row in range(3):
            for col in range(4):
                slot(62 + col * 82.7, 452 + row * 92, 58, 0.5)
        for col in range(4):
            slot(62 + col * 82.7, 758, 58, 0.5)
        bar = rounded((round(346 * k), round(52 * k)), round(26 * k), (255, 255, 255, 150))   # la barre de recherche
        screen.alpha_composite(bar, (round(42 * k), round(838 * k)))
    return screen


def page(fmt, screen, title, note=None, dark=False):
    """Une image de la fiche : la phrase, puis l'écran dans son cadre de téléphone."""
    width = fmt.size[0]
    sw, sh = fmt.screen
    canvas = Image.new("RGBA", fmt.size, BACK + (255,))
    draw = ImageDraw.Draw(canvas)
    lines = title.split("\n")
    f = font("Bold", fmt.title)
    y = fmt.title * (150 if len(lines) > 1 else 215) / 112
    for text in lines:
        line(draw, text, f, y, INK, -0.035, cx=width / 2)
        y += fmt.title * 128 / 112
    if note:
        line(draw, note, font("SemiBold", fmt.title * 46 / 112), y + fmt.title * 22 / 112, GREY, -0.01, cx=width / 2)

    x0 = (width - sw - 2 * fmt.bezel) // 2
    box = (x0, fmt.top, x0 + sw + 2 * fmt.bezel, fmt.top + sh + 2 * fmt.bezel)
    shadow(canvas, box, fmt.radius, 46, 34, 70)
    canvas.alpha_composite(rounded((box[2] - box[0], box[3] - box[1]), fmt.radius, (12, 12, 14, 255)), (box[0], box[1]))
    # Un liseré plus clair au bord de l'écran.
    inner = rounded((sw + 6, sh + 6), fmt.radius - fmt.bezel + 3, (58, 58, 64, 255))
    canvas.alpha_composite(inner, (box[0] + fmt.bezel - 3, box[1] + fmt.bezel - 3))
    mask = rounded((sw, sh), fmt.radius - fmt.bezel, (255, 255, 255, 255)).getchannel("A")
    shown = screen.convert("RGBA")
    shown.alpha_composite(status_bar(fmt, dark), (0, 0))
    canvas.paste(shown, (box[0] + fmt.bezel, box[1] + fmt.bezel), mask)
    return canvas.convert("RGB")


def framed(canvas, screen, x, y, bezel, radius):
    """Pose un écran dans un cadre noir aux coins arrondis, son coin haut gauche en (x, y)."""
    w, h = screen.width + 2 * bezel, screen.height + 2 * bezel
    shadow(canvas, (x, y, x + w, y + h), radius, 46, 34, 70)
    canvas.alpha_composite(rounded((w, h), radius, (12, 12, 14, 255)).crop((0, 0, w, min(h, canvas.height - y))), (x, y))
    mask = rounded(screen.size, radius - bezel, (255, 255, 255, 255)).getchannel("A")
    canvas.paste(screen.convert("RGBA"), (x + bezel, y + bezel), mask)


def clock(screen, k, at, dark, size=17):
    """L'heure en haut de l'écran, comme sur l'appareil ; [at] en points."""
    d = ImageDraw.Draw(screen)
    d.text((at[0] * k, at[1] * k), "9:41", font=font("SemiBold", size * k), fill=(255, 255, 255) if dark else (0, 0, 0),
           anchor="mm")


def wide(raw, kind, out):
    """Les images de l'iPad et de l'iPhone Duo ouvert, puis du Duo fermé."""
    canvas_size, k, bezel, radius, top, size = {
        "ipad": ((2064, 2752), 1.6, 30, 74, 560, 142),
        "duo": ((2007, 2853), 1.94, 20, 120, 860, 138),
    }[kind]
    shots = list(WIDE)
    if kind == "duo":
        shots.append(("closed", "Fold it,\nyour page stays", "Pliez-le,\nvotre page reste"))
    for lang in ("en", "fr"):
        where = os.path.join(out, lang, kind)
        os.makedirs(where, exist_ok=True)
        for n, (name, en, fr) in enumerate(shots, 1):
            source = f"duo-closed-{lang}-month.png" if name == "closed" else f"{kind}-{lang}-{name}.png"
            screen = Image.open(os.path.join(raw, source)).convert("RGBA")
            dark = name == "year"
            points = (screen.width / k, screen.height / k)
            if kind == "ipad":
                clock(screen, k, (36, 17), dark, 13)
            else:   # sur le Duo, l'heure et la caméra sont dans la bande de droite
                clock(screen, k, (points[0] - 42, 38), dark)
                r = 15 * k
                cx, cy = (points[0] - 42) * k, 82 * k
                ImageDraw.Draw(screen).ellipse((cx - r, cy - r, cx + r, cy + r), fill=(0, 0, 0))
            if name == "closed":
                screen = screen.resize((round(screen.width * 1.32), round(screen.height * 1.32)), Image.LANCZOS)
            canvas = Image.new("RGBA", canvas_size, BACK + (255,))
            draw = ImageDraw.Draw(canvas)
            y = 190 if kind == "ipad" else 300
            for text in (fr if lang == "fr" else en).split("\n"):
                line(draw, text, font("Bold", size), y, INK, -0.035, cx=canvas.width / 2)
                y += size * 128 / 112
            framed(canvas, screen, (canvas.width - screen.width - 2 * bezel) // 2, top, bezel, radius)
            path = os.path.join(where, f"{n}-{name}.png")
            canvas.convert("RGB").save(path, optimize=True)
            print("ok    ", os.path.relpath(path, ROOT), canvas.size)


def banner(screen, lang):
    """La bannière de Google Play (1024 × 500) : l'icône, le nom et la phrase à gauche, le haut de l'app à droite."""
    canvas = Image.new("RGBA", (1024, 500), (255, 255, 255, 255))
    draw = ImageDraw.Draw(canvas)
    # Le haut de l'écran d'accueil de l'app : le montant et le calendrier, du point 100 au point 612.
    k = screen.width / SCREEN[0]
    part = screen.convert("RGBA").crop((0, round(100 * k), screen.width, round(612 * k)))
    part = part.resize((round(part.width * 500 / part.height), 500), Image.LANCZOS)
    canvas.alpha_composite(part, (1024 - part.width - 36, 0))
    icon = Image.open(os.path.join(STORE, "icon-1024.png")).convert("RGBA").resize((104, 104), Image.LANCZOS)
    icon.putalpha(rounded((104, 104), 23, (255, 255, 255, 255)).getchannel("A"))
    shadow(canvas, (64, 116, 168, 220), 23, 12, 6, 40)
    canvas.alpha_composite(icon, (64, 116))
    line(draw, "Subflip", font("Bold", 64), 128, INK, -0.035, x=190)
    y = 264
    for text in BANNER[lang].split("\n"):
        line(draw, text, font("SemiBold", 41), y, GREY, -0.02, x=64)
        y += 54
    return canvas.convert("RGB")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    for kind in ("ipad", "duo"):
        if "--" + kind in sys.argv[1:] and args:
            return wide(args[0], kind, args[1] if len(args) > 1 else APP_STORE.out)
    fmt = PLAY if "--play" in sys.argv[1:] else APP_STORE
    if not args:
        sys.exit(__doc__)
    raw = args[0]
    out = args[1] if len(args) > 1 else fmt.out

    def screen_of(lang, name):
        image = Image.open(os.path.join(raw, f"{fmt.look}-{lang}-{name}.png"))
        if image.size != fmt.screen:
            sys.exit(f"ÉCHEC  {name} ({lang}) fait {image.size} : relancer le test avec SHOTS_RATIO={fmt.k}")
        return image

    for lang in ("en", "fr"):
        os.makedirs(os.path.join(out, lang), exist_ok=True)
        for n, (name, en, fr) in enumerate(SHOTS, 1):
            if name == "widgets":
                screen, note = home_screen(fmt, lang), PRO[lang]
            else:
                screen, note = screen_of(lang, name), None
            image = page(fmt, screen, fr if lang == "fr" else en, note, name in DARK)
            path = os.path.join(out, lang, f"{n}-{name}.png")
            image.save(path, optimize=True)
            print("ok    ", os.path.relpath(path, ROOT), image.size, image.mode)
        if fmt is PLAY:
            image = banner(screen_of(lang, "month"), lang)
            path = os.path.join(out, f"banner-{lang}.png")
            image.save(path, optimize=True)
            print("ok    ", os.path.relpath(path, ROOT), image.size, image.mode)


if __name__ == "__main__":
    main()
