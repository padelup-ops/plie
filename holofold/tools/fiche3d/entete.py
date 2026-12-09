"""Les vidéos d'en-tête de la fiche App Store de Duo-gram (« creative assets » d'iOS 27) : l'en-tête de la fiche
(21:9, 3840 × 1646) et la vidéo des résultats de recherche (3:2, 2400 × 1600). Boucle muette de 12 s, sans saut.

python3 entete.py <dossier des images du téléphone> fr|en header|search [--preview t1,t2] [--out dossier]

Les images du téléphone viennent de film.js : le modèle 3D de l'iPhone Duo, l'écran allumé par les captures de
l'app, vu par un spectateur qui passe de droite à gauche et revient. Ici on ajoute le fond et le titre, qui reste
visible à chaque image (n'importe laquelle peut servir d'affiche), et on encode.
"""
import math
import os
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
FONT = os.path.join(ROOT, "pince", "tools", "fonts", "Fredoka-Bold.woff")
FRAMES = sys.argv[1]
LANG = sys.argv[2]
KIND = sys.argv[3]
W, H = (3840, 1646) if KIND == "header" else (2400, 1600)
FPS, DUR = 30, 12.0

TEXT = {
    "fr": {"lines": ["Comme un hologramme,", "dans le pli de votre écran"], "badge": "Conçue spécialement pour l'iPhone Duo"},
    "en": {"lines": ["Like a hologram,", "in the fold of your screen"], "badge": "Designed especially for iPhone Duo"},
}[LANG]

# La mise en page. L'en-tête : tout ce qui compte tient dans la zone sûre du modèle d'Apple (1646 × 661 au centre) ;
# le haut et le bas du téléphone en débordent. Les résultats de recherche : le titre à gauche, le téléphone à droite.
if KIND == "header":
    PHONE = {"center": (2345, 815), "height": 930}
    TITLE = {"left": 1105, "width": 760, "middle": 823, "name": 150, "line": 50, "badge": 31}
    GLOW = [((2345, 900), 1500, 760, 0.62), ((1400, 700), 1900, 900, 0.22), ((3300, 1100), 1500, 800, 0.16)]
else:
    PHONE = {"center": (1650, 800), "height": 1330}
    TITLE = {"left": 150, "width": 900, "middle": 800, "name": 176, "line": 58, "badge": 36}
    GLOW = [((1650, 900), 1700, 1100, 0.62), ((500, 700), 1500, 1000, 0.2)]


def font(size):
    return ImageFont.truetype(FONT, size)


def background():
    """Du noir bleuté, quelques lueurs, et le semis de points de l'app, très discret, qui s'efface vers les bords."""
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    img = np.zeros((H, W, 3), np.float32)
    img += np.array([5, 7, 12], np.float32)
    for (cx, cy), rx, ry, power in GLOW:
        d = np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2)
        k = np.clip(1 - d, 0, 1) ** 2 * power
        img += k[..., None] * np.array([40, 84, 190], np.float32)
    step = 64 if KIND == "header" else 60
    dots = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(dots)
    for j in range(H // step + 2):
        for i in range(W // step + 2):
            cx, cy = i * step + step // 2, j * step + step // 2
            d.ellipse((cx - 3, cy - 3, cx + 3, cy + 3), fill=255)
    fade = np.clip(1 - np.sqrt(((x - W / 2) / (W * 0.62)) ** 2 + ((y - H / 2) / (H * 0.75)) ** 2), 0, 1)
    k = np.asarray(dots, np.float32) / 255 * fade * 0.16
    img += k[..., None] * np.array([159, 178, 255], np.float32)
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def gradient_text(text, size, left, right):
    """Un mot en dégradé horizontal, sur fond transparent."""
    f = font(size)
    box = f.getbbox(text)
    w, h = box[2] - box[0], box[3] - box[1]
    mask = Image.new("L", (w + 8, h + 8), 0)
    ImageDraw.Draw(mask).text((4 - box[0], 4 - box[1]), text, font=f, fill=255)
    ramp = np.linspace(0, 1, w + 8, dtype=np.float32)[None, :, None]
    color = np.array(left, np.float32) * (1 - ramp) + np.array(right, np.float32) * ramp
    color = np.repeat(color, h + 8, axis=0).astype(np.uint8)
    out = Image.fromarray(color, "RGB").convert("RGBA")
    out.putalpha(mask)
    return out


def title_layer():
    over = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(over)
    t = TITLE
    name = gradient_text("Duo-gram", t["name"], (88, 200, 255), (168, 120, 255))
    # Les lignes d'accroche tiennent dans la largeur prévue.
    size = t["line"]
    while max(font(size).getlength(line) for line in TEXT["lines"]) > t["width"] and size > 20:
        size -= 1
    lines = font(size)
    bsize = t["badge"]
    while font(bsize).getlength(TEXT["badge"]) + bsize * 1.9 > t["width"] and bsize > 16:
        bsize -= 1
    badge = font(bsize)
    gap = int(size * 0.5)
    line_h = int(size * 1.28)
    pad_y, pad_x = int(bsize * 0.5), int(bsize * 0.95)
    badge_h = bsize + 2 * pad_y + 6
    total = name.height + gap + line_h * len(TEXT["lines"]) + int(gap * 1.5) + badge_h
    y = int(t["middle"] - total / 2)
    over.alpha_composite(name, (t["left"] - 4, y))
    y += name.height + gap
    for line in TEXT["lines"]:
        d.text((t["left"], y), line, font=lines, fill=(232, 240, 255, 255))
        y += line_h
    y += int(gap * 0.5)
    bw = int(badge.getlength(TEXT["badge"]) + 2 * pad_x)
    d.rounded_rectangle((t["left"], y, t["left"] + bw, y + badge_h), badge_h // 2, fill=(40, 80, 150, 70), outline=(120, 190, 255, 150), width=2)
    d.text((t["left"] + pad_x, y + pad_y - int(bsize * 0.08)), TEXT["badge"], font=badge, fill=(207, 232, 255, 255))
    return over


BG = background()
TITLE_LAYER = title_layer()
BG.alpha_composite(TITLE_LAYER)
NAMES = sorted(n for n in os.listdir(FRAMES) if n.startswith("tel-") and n.endswith(".png"))


def render(index):
    """L'image `index` du film (les images du téléphone peuvent être moins nombreuses pendant un essai)."""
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
