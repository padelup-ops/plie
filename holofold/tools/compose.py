"""Les images de la fiche App Store de Fold Holo.

Une capture d'écran du coin est une image déformée exprès : elle n'est juste que vue de l'œil pour lequel l'app l'a
dessinée. Pour la fiche, chaque capture du simulateur iPhone Duo est donc replacée sur les deux moitiés d'un écran
plié (celle du haut relevée, celle du bas à plat) et regardée depuis cet œil, rayon par rayon : on voit le téléphone
plié et l'objet debout dans son coin, comme le voit la personne assise devant. Un titre est écrit au-dessus.

python3 holofold/tools/compose.py <dossier des captures>
-> holofold/store/{fr,en}-N.png (iPhone 6,7 pouces, 1290 × 2796), duo-{fr,en}-N.png (iPhone Duo, 2007 × 2853),
   iap-review.png (la carte Fold Holo Pro, pour la vérification de l'achat)
"""
import glob
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "store")
FONT = os.path.join(HERE, "..", "..", "pince", "tools", "fonts", "Fredoka-Bold.woff")
RAW = sys.argv[1] if len(sys.argv) > 1 else "."
BLUE, VIOLET, INK, DIM = (88, 200, 255), (168, 120, 255), (238, 244, 255), (150, 166, 190)
NIGHT = (5, 7, 12)

# Comme dans l'app (Layout, ScreenGeometry.swift).
CORNER_RISE, CORNER_DISTANCE, CORNER_PIVOT = 0.87, 0.42, 0.45

# capture du simulateur iPhone Duo : réglages de la vue, puis le titre (première ligne en dégradé, seconde en clair).
# `spread` : le rayon que l'objet balaie, en hauteurs d'objet ; `view` : tour, hauteur (degrés), distance (cm) quand la
# capture a été prise avec « -view » ; `angle` : l'ouverture de la charnière.
# Les dinosaures balaient plus large, et leurs appuis sont près de leur axe (Dinosaur.radius + 0,04, Dinosaur.stance) ;
# `middle` : la moitié de la hauteur de l'animal (Exhibit.middle).
DINO = {"spread": 0.62, "stance": 0.12}
SCREENS = [
    ("coin-terre", {}, {"fr": ("Comme un hologramme,", "dans le pli de votre écran"), "en": ("Like a hologram,", "in the fold of your screen")}),
    ("coin-hologramme", {}, {"fr": ("Un petit robot", "tout en lumière"), "en": ("A little robot", "made of light")}),
    ("coin-trex", DINO | {"middle": 0.245}, {"fr": ("Un T-Rex", "sur votre bureau"), "en": ("A T-Rex", "on your desk")}),
    ("coin-saturne", {}, {"fr": ("Saturne, Jupiter, Mars…", "à portée de main"), "en": ("Saturn, Jupiter, Mars…", "within reach")}),
    ("coin-diplodocus", DINO | {"middle": 0.128, "view": (340.0, 32.0, 45.0)}, {"fr": ("L'image suit", "votre regard"), "en": ("The picture follows", "your eyes")}),
    ("coin-terre-commandes-pro", {}, {"fr": ("Tournez, grossissez,", "importez vos modèles 3D"), "en": ("Turn it, resize it,", "import your 3D models")}),
]
NOTE = {"fr": "Sur iPhone Duo plié à angle droit · vue reconstituée à partir de l'écran de l'app",
        "en": "On an iPhone Duo folded at a right angle · view rebuilt from the app's screen"}
SIZES = {"": (1290, 2796), "duo-": (2007, 2853)}


def direction(turn, rise):
    return np.array([math.sin(turn) * math.cos(rise), math.sin(rise), math.cos(turn) * math.cos(rise)])


def corner_show(width, floor, wall, spread, zoom, middle, stance):
    """La taille et la place de l'objet, comme `Layout.cornerShow` dans l'app."""
    sweep = 2 * max(0.3, spread)
    size = min(min(width * 0.9, floor * 1.35) / sweep, wall) * zoom
    centred = size * middle / math.tan(CORNER_RISE)
    feet = size * stance
    nearest, farthest = min(floor / 2, feet), max(floor / 2, floor - feet)
    return size, max(nearest, min(farthest, centred))


RIM = 0.045                        # le bord du téléphone autour de l'écran, en largeurs d'écran


def frame(points, eye, look, aspect, fill):
    """Vise le milieu de ces points et choisit l'ouverture pour qu'ils remplissent l'image : (avant, droite, haut, demi-largeur)."""
    forward = look - eye
    for _ in range(4):
        forward = forward / np.linalg.norm(forward)
        right = np.cross(forward, np.array([0.0, 1.0, 0.0]))
        right /= np.linalg.norm(right)
        up = np.cross(right, forward)
        rel = points - eye[None, :]
        depth = rel @ forward
        x, y = rel @ right / depth, rel @ up / depth
        cx, cy = (x.min() + x.max()) / 2, (y.min() + y.max()) / 2
        forward = forward + cx * right + cy * up
    half = max((x.max() - x.min()) / 2, (y.max() - y.min()) / 2 / aspect) / fill
    return forward / np.linalg.norm(forward), right, up, half


def render(shot, width, wall, floor, lift, split, eye, look, out_size, fill):
    """Lance un rayon par point de l'image de sortie et lit la capture là où il touche l'écran plié."""
    w, h = out_size
    s, c = math.sin(lift), math.cos(lift)
    rim = width * RIM
    side, top, front = width / 2 + rim, wall + rim, floor + rim
    corners = np.array([[x, v * s, -v * c] for x in (-side, side) for v in (0.0, top)]
                       + [[x, 0.0, z] for x in (-side, side) for z in (0.0, front)])
    forward, right, up, half = frame(corners, eye, look, h / w, fill)
    xs = (np.arange(w) + 0.5) / w * 2 - 1
    ys = 1 - (np.arange(h) + 0.5) / h * 2
    gx, gy = np.meshgrid(xs * half, ys * half * h / w)
    rays = forward[None, None, :] + gx[..., None] * right[None, None, :] + gy[..., None] * up[None, None, :]

    pixels = np.asarray(shot, dtype=np.float32)
    ph, pw = pixels.shape[:2]
    out = np.zeros((h, w, 4), dtype=np.float32)
    best = np.full((h, w), np.inf)
    body = np.array([26.0, 28.0, 34.0])

    def paint(t, u, v, reach, v_to_row):
        seen = (t > 0) & (t < best)
        shell = seen & (np.abs(u) <= width / 2 + rim) & (v >= 0) & (v <= reach + rim)
        glass = shell & (np.abs(u) <= width / 2) & (v <= reach)
        col = np.clip((u / width + 0.5) * pw, 0, pw - 1.001)
        row = np.clip(v_to_row(v), 0, ph - 1.001)
        c0, r0 = np.floor(col).astype(int), np.floor(row).astype(int)
        fc, fr = (col - c0)[..., None], (row - r0)[..., None]
        color = (pixels[r0, c0] * (1 - fc) * (1 - fr) + pixels[r0, c0 + 1] * fc * (1 - fr)
                 + pixels[r0 + 1, c0] * (1 - fc) * fr + pixels[r0 + 1, c0 + 1] * fc * fr)
        out[shell, :3] = body
        out[shell, 3] = 255
        out[glass, :3] = color[glass]
        best[shell] = t[shell]

    # La moitié à plat : le plan y = 0, de la charnière (z = 0) au bord avant (z = floor).
    with np.errstate(divide="ignore", invalid="ignore"):
        t = -eye[1] / rays[..., 1]
    p = eye[None, None, :] + t[..., None] * rays
    paint(t, p[..., 0], p[..., 2], floor, lambda z: (split + z / floor * (1 - split)) * ph)

    # La moitié relevée : elle part de la charnière et monte, penchée de `lift`.
    normal = np.array([0.0, c, s])
    rise = np.array([0.0, s, -c])
    with np.errstate(divide="ignore", invalid="ignore"):
        t = -(eye @ normal) / (rays @ normal)
    p = eye[None, None, :] + t[..., None] * rays
    paint(t, p[..., 0], p @ rise, wall, lambda v: (1 - v / wall) * split * ph)
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8), "RGBA")


def phone(path, out_size, ppi=460.0, angle=94.6, view=None, spread=0.52, zoom=1.0, split=0.5, middle=CORNER_PIVOT, stance=0.3,
          fill=0.9):
    """Le téléphone plié portant cette capture, vu de l'œil pour lequel elle a été dessinée."""
    shot = Image.open(path).convert("RGB")
    width, length = shot.width / ppi * 0.0254, shot.height / ppi * 0.0254
    wall, floor = length * split, length * (1 - split)
    size, depth = corner_show(width, floor, wall, spread, zoom, middle, stance)
    pivot = np.array([0.0, size * middle, depth])
    turn, rise, distance = view or (0.0, math.degrees(CORNER_RISE), CORNER_DISTANCE * 100)
    eye = pivot + direction(math.radians(turn), math.radians(rise)) * distance / 100
    # On vise le téléphone plié et on le cadre : l'œil ne bouge pas, c'est ce qui garde l'image juste.
    look = np.array([0.0, wall * 0.3, floor * 0.3])
    return render(shot, width, wall, floor, math.radians(180 - angle), split, eye, look, out_size, fill)


def gradient_text(img, xy, text, font, top, bottom):
    """Un texte rempli d'un dégradé, du bleu au violet comme le trait du logo."""
    x, y = xy
    box = font.getbbox(text)
    w, h = box[2] - box[0] + 8, box[3] - box[1] + 8
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).text((4 - box[0], 4 - box[1]), text, font=font, fill=255)
    ramp = np.linspace(0, 1, w)[None, :, None]
    fill = (np.array(top)[None, None, :] * (1 - ramp) + np.array(bottom)[None, None, :] * ramp).astype(np.uint8)
    fill = Image.fromarray(np.repeat(fill, h, axis=0), "RGB")
    img.paste(fill, (int(x + box[0] - 4), int(y + box[1] - 4)), mask)


def fit(text, width, size):
    font = ImageFont.truetype(FONT, size)
    while font.getlength(text) > width and size > 20:
        size -= 4
        font = ImageFont.truetype(FONT, size)
    return font


def background(w, h):
    """La nuit, avec une lueur bleue derrière le téléphone."""
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    glow = np.exp(-(((xs - w / 2) / (w * 0.62)) ** 2 + ((ys - h * 0.56) / (h * 0.30)) ** 2))
    base = np.array(NIGHT, np.float32)[None, None, :]
    tint = np.array((22, 46, 92), np.float32)[None, None, :]
    return Image.fromarray(np.clip(base + glow[..., None] * tint, 0, 255).astype(np.uint8), "RGB")


def raw_file(name):
    """La capture de l'écran intérieur du simulateur iPhone Duo qui porte ce nom (« duo-11-coin-terre-primary-1.png »)."""
    found = sorted(glob.glob(os.path.join(RAW, f"duo-??-{name}-primary-1.png")))
    return found[0] if found else None


def compose(prefix, lang, name, options, lines):
    path = raw_file(name)
    if not path:
        return None
    w, h = SIZES[prefix]
    img = background(w, h)
    size = int(w * 0.098)
    y = int(h * 0.075)
    f1, f2 = fit(lines[0], w * 0.9, size), fit(lines[1], w * 0.9, size)
    gradient_text(img, ((w - f1.getlength(lines[0])) / 2, y), lines[0], f1, BLUE, VIOLET)
    d = ImageDraw.Draw(img)
    d.text(((w - f2.getlength(lines[1])) / 2, y + int(size * 1.2)), lines[1], font=f2, fill=INK)
    # Le téléphone plié, rendu à deux fois la taille puis réduit pour lisser les bords.
    box_w, box_h = w, int(h * 0.66)
    view = phone(path, (box_w * 2, box_h * 2), **options).resize((box_w, box_h), Image.LANCZOS)
    shadow = Image.new("RGBA", (box_w, box_h), (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 170), (0, int(h * 0.012)), view.split()[3])
    top = int(h * 0.245)
    img.paste(shadow.filter(ImageFilter.GaussianBlur(w * 0.02)), (0, top), shadow.filter(ImageFilter.GaussianBlur(w * 0.02)))
    img.paste(view, (0, top), view)
    note = NOTE[lang]
    f3 = fit(note, w * 0.9, int(w * 0.027))
    ImageDraw.Draw(img).text(((w - f3.getlength(note)) / 2, int(h * 0.945)), note, font=f3, fill=DIM)
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    made = 0
    for prefix in SIZES:
        for lang in ("fr", "en"):
            for n, (name, options, texts) in enumerate(SCREENS, start=1):
                img = compose(prefix, lang, name, options, texts[lang])
                if img is None:
                    print("manque", name)
                    continue
                img.save(os.path.join(OUT, f"{prefix}{lang}-{n}.png"), optimize=True)
                made += 1
    # La capture demandée par Apple pour vérifier l'achat : la carte Fold Holo Pro, telle quelle.
    review = raw_file("coin-pro")
    if review:
        card = Image.open(review).convert("RGB")
        if card.width > card.height:
            # Capture prise le pli à la verticale : la carte n'occupe qu'un volet, on ne garde que lui.
            half = card.width // 2
            left, right = card.crop((0, 0, half, card.height)), card.crop((half, 0, card.width, card.height))
            card = left if np.asarray(left).mean() >= np.asarray(right).mean() else right
        card.save(os.path.join(OUT, "iap-review.png"), optimize=True)
        print("carte de l'achat :", os.path.basename(review), card.size)
    print(made, "images composées")


if __name__ == "__main__":
    main()
