"""Les vidéos d'en-tête de la fiche App Store de Fold Holo (« creative assets » d'iOS 27) : l'en-tête de la fiche
(21:9, 3840 × 1646) et la vidéo des résultats de recherche (3:2, 2400 × 1600). Boucle muette de 12 s, sans saut.

python3 entete.py <dossier des images du téléphone> fr|en header|search [--preview t1,t2] [--out dossier]

Les images du téléphone viennent de film.js : le modèle 3D de l'iPhone Duo, l'écran allumé par les captures de
l'app, vu par un spectateur qui passe de droite à gauche et revient. Ici on ajoute le fond et le titre, qui reste
visible à chaque image (n'importe laquelle peut servir d'affiche), et on encode. L'habillage est celui du site :
du noir, une seule couleur d'accent, le nom en Instrument Serif, la mention en JetBrains Mono.
"""
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
FONTS = os.path.join(HERE, "..", "site-src", "fonts")   # les polices du site, pour que la fiche et le site se ressemblent
SERIF = os.path.join(FONTS, "instrument-serif-latin-400-normal.woff2")
ITALIC = os.path.join(FONTS, "instrument-serif-latin-400-italic.woff2")
MONO = os.path.join(FONTS, "jetbrains-mono-latin-500-normal.woff2")
PAPER, ACCENT = (236, 232, 223), (159, 178, 255)   # le texte et l'unique couleur d'accent du site
FRAMES = sys.argv[1]
LANG = sys.argv[2]
KIND = sys.argv[3]
W, H = (3840, 1646) if KIND == "header" else (2400, 1600)
FPS, DUR = 30, 12.0
# La vidéo commence une seconde après le fondu qui referme la boucle : sa première image et son image d'affiche
# montrent un seul objet, net, et non le mélange des deux.
START = 1.0

TEXT = {
    "fr": {"lines": ["Comme un hologramme,", "dans le pli de votre écran"], "badge": "Conçue spécialement pour l’iPhone Duo"},
    "en": {"lines": ["Like a hologram,", "in the fold of your screen"], "badge": "Designed especially for iPhone Duo"},
}[LANG]

# La mise en page. L'en-tête : tout ce qui compte tient dans la zone sûre du modèle d'Apple (1646 × 661 au centre) ;
# le haut et le bas du téléphone en débordent. Les résultats de recherche : le titre à gauche, le téléphone à droite.
if KIND == "header":
    PHONE = {"center": (2345, 815), "height": 930}
    TITLE = {"left": 1105, "width": 760, "middle": 823, "name": 232, "line": 66, "badge": 27}
    GLOW = [((2345, 930), 1250, 640, 0.2)]
else:
    PHONE = {"center": (1650, 800), "height": 1330}
    TITLE = {"left": 150, "width": 860, "middle": 800, "name": 290, "line": 82, "badge": 33}
    GLOW = [((1650, 930), 1400, 900, 0.2)]


def font(path, size):
    return ImageFont.truetype(path, size)


def background():
    """Du noir, et une lueur à peine visible derrière le téléphone pour détacher son cadre sombre."""
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    img = np.zeros((H, W, 3), np.float32)
    for (cx, cy), rx, ry, power in GLOW:
        d = np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2)
        k = np.clip(1 - d, 0, 1) ** 2 * power
        img += k[..., None] * np.array(ACCENT, np.float32) * 0.5
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def spaced(d, x, y, text, f, fill, gap):
    """Un texte aux lettres espacées de `gap` pixels ; rend sa largeur."""
    start = x
    for ch in text:
        d.text((x, y), ch, font=f, fill=fill)
        x += f.getlength(ch) + gap
    return x - gap - start


def spaced_width(text, f, gap):
    return sum(f.getlength(ch) for ch in text) + gap * (len(text) - 1)


# Le nom est dessiné morceau par morceau : `TIGHT` resserre deux morceaux voisins (un trait d'union de cette police
# serait entouré de trop de blanc en grand corps). « Fold Holo » tient en un seul morceau.
NAME, TIGHT = ["Fold Holo"], 0.035


def name_width(f):
    return sum(f.getlength(part) for part in NAME) - f.size * TIGHT * (len(NAME) - 1)


def title_layer():
    """Le nom en grand, l'accroche en italique, un filet, puis la mention en chasse fixe : rien d'autre."""
    over = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(over)
    t = TITLE
    nsize = t["name"]
    while name_width(font(SERIF, nsize)) > t["width"] and nsize > 40:
        nsize -= 2
    name = font(SERIF, nsize)
    size = t["line"]
    while max(font(ITALIC, size).getlength(line) for line in TEXT["lines"]) > t["width"] and size > 20:
        size -= 1
    lines = font(ITALIC, size)
    bsize = t["badge"]
    while spaced_width(TEXT["badge"], font(MONO, bsize), bsize * 0.06) > t["width"] and bsize > 14:
        bsize -= 1
    badge = font(MONO, bsize)
    box = name.getbbox("".join(NAME))
    name_h = box[3] - box[1]
    line_h = int(size * 1.16)
    rule_gap = int(size * 0.72)
    total = name_h + int(size * 0.62) + line_h * len(TEXT["lines"]) + rule_gap + 2 + int(rule_gap * 0.8) + bsize
    y = int(t["middle"] - total / 2)
    x = t["left"] - box[0]
    for part in NAME:
        d.text((x, y - box[1]), part, font=name, fill=PAPER + (255,))
        x += name.getlength(part) - name.size * TIGHT
    y += name_h + int(size * 0.62)
    for line in TEXT["lines"]:
        d.text((t["left"], y), line, font=lines, fill=PAPER + (214,))
        y += line_h
    y += rule_gap
    d.rectangle((t["left"], y, t["left"] + int(size * 1.5), y + 2), fill=ACCENT + (255,))
    y += 2 + int(rule_gap * 0.8)
    spaced(d, t["left"], y - badge.getbbox("X")[1], TEXT["badge"], badge, ACCENT + (255,), bsize * 0.06)
    return over


BG = background()
TITLE_LAYER = title_layer()
BG.alpha_composite(TITLE_LAYER)
NAMES = sorted(n for n in os.listdir(FRAMES) if n.startswith("tel-") and n.endswith(".png"))


def render(index):
    """L'image `index` du film (les images du téléphone peuvent être moins nombreuses pendant un essai)."""
    index = (index + int(START * FPS)) % int(DUR * FPS)
    name = NAMES[min(len(NAMES) - 1, round(index * len(NAMES) / (DUR * FPS)))] if len(NAMES) < DUR * FPS else NAMES[index]
    phone = Image.open(os.path.join(FRAMES, name)).convert("RGBA")
    k = PHONE["height"] / phone.height
    phone = phone.resize((round(phone.width * k), PHONE["height"]), Image.LANCZOS)
    c = BG.copy()
    c.alpha_composite(phone, (PHONE["center"][0] - phone.width // 2, PHONE["center"][1] - phone.height // 2))
    return c.convert("RGB")


if __name__ == "__main__":
    out_dir = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else os.path.join(HERE, "out")
    os.makedirs(out_dir, exist_ok=True)
    total = int(DUR * FPS)
    if "--preview" in sys.argv:
        for t in [float(x) for x in sys.argv[sys.argv.index("--preview") + 1].split(",")]:
            path = os.path.join(out_dir, f"{KIND}-{LANG}-{t:04.1f}.jpg")
            render(min(total - 1, int(t * FPS))).save(path, quality=88)
            print("aperçu :", path)
        sys.exit(0)
    out = os.path.join(out_dir, f"{KIND}-{LANG}.mp4")
    ff = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                           "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "17",
                           "-profile:v", "high", "-level:v", "5.1", "-pix_fmt", "yuv420p", "-tag:v", "avc1",
                           "-movflags", "+faststart", "-an", out], stdin=subprocess.PIPE)
    for i in range(total):
        ff.stdin.write(np.asarray(render(i)).tobytes())
        if i % 60 == 0:
            print(f"{i}/{total}", flush=True)
    ff.stdin.close()
    ff.wait()
    print("vidéo :", out)
