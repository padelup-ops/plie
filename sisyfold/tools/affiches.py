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
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFont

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
# Pour chaque jeu : (nom de l'affiche, écran capturé, phrase en français, phrase en anglais, vue)
# vue « plie » : la capture est posée sur un iPhone Duo vu de trois quarts, moitié droite relevée.
POSTERS = {
    "duo": [
        ("colline", "accueil", "Sisyphe pousse son rocher. Toi, tu es la colline.", "Sisyphus pushes his boulder. You are the hill.", "plat"),
        ("plie", "chute", "Plie ton iPhone Duo : la pente se dresse, tout dévale.", "Fold your iPhone Duo: the slope rises, down he goes.", "plie"),
        ("pres", "pres", "Plus il tombe de haut, plus tu marques.", "The higher he falls from, the more you score.", "plat"),
        ("attend", "attend", "Garde le téléphone plié : il attend. Il n'est pas idiot.", "Keep it folded and he waits. He is no fool.", "plie"),
        ("libre", "fin", "S'il atteint le sommet, il est libre.", "If he reaches the summit, he is free.", "plat"),
    ],
    "iphone": [
        ("colline", "accueil", "Sisyphe pousse son rocher. Toi, tu es la colline.", "Sisyphus pushes his boulder. You are the hill.", "plat"),
        ("doigt", "chute", "Sans charnière ? Glisse le doigt : la colline se lève.", "No hinge? Drag a finger up: the hill rises.", "plat"),
        ("pres", "pres", "Plus il tombe de haut, plus tu marques.", "The higher he falls from, the more you score.", "plat"),
        ("libre", "fin", "S'il atteint le sommet, il est libre.", "If he reaches the summit, he is free.", "plat"),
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


def caption(draw, size, text):
    """La phrase, sur une ligne, couleur d'argile. Renvoie la hauteur du bandeau et la marge."""
    w, h = size
    band, margin = round(h * 0.15), round(h * 0.035)
    font = fit(draw, text, w - 6 * margin, round(band * 0.44))
    box = draw.textbbox((0, 0), text, font=font)
    draw.text(((w - (box[2] - box[0])) / 2 - box[0], (band - (box[3] - box[1])) / 2 - box[1] + margin * 0.25), text, font=font, fill=CLAY_LIGHT)
    return band, margin


def flat(image, draw, picture, area):
    """La capture entière, à plat, cernée d'argile."""
    x0, y0, room_w, room_h = area
    scale = min(room_w / picture.width, room_h / picture.height)
    pw, ph = round(picture.width * scale), round(picture.height * scale)
    picture = picture.resize((pw, ph), Image.LANCZOS)
    x, y = x0 + (room_w - pw) // 2, y0 + (room_h - ph) // 2
    radius = round(ph * 0.07)
    mask = Image.new("L", (pw, ph), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, pw - 1, ph - 1), radius, fill=255)
    line = max(3, round(image.height * 0.004))
    draw.rounded_rectangle((x - line, y - line, x + pw + line - 1, y + ph + line - 1), radius + line, fill=CLAY)
    image.paste(picture, (x, y), mask)


def smear(alpha, dx, dy):
    """Une silhouette traînée de (dx, dy) points : l'épaisseur du téléphone."""
    n = max(1, math.ceil(max(abs(dx), abs(dy))))
    out = alpha.copy()
    for i in range(1, n + 1):
        out = ImageChops.lighter(out, ImageChops.offset(alpha, round(dx * i / n), round(dy * i / n)))
    return out


def folded(image, picture, area, fold=33.0, tilt=54.0):
    """La capture posée sur un iPhone Duo couché, vu d'en haut et de face, la moitié droite relevée de `fold` degrés.

    Projection sans fuite : un point (d, y, z) du téléphone (d le long du grand côté, y vers le fond, z vers le haut)
    tombe en (d, -(y sin tilt + z cos tilt)). La moitié gauche reste à plat ; la droite tourne autour de la charnière.
    """
    x0, y0, room_w, room_h = area
    # Le téléphone vu du dessus : un corps noir aux coins ronds, cerné d'argile, la capture au milieu.
    bezel = round(0.016 * picture.width)
    W, H = picture.width + 2 * bezel, picture.height + 2 * bezel
    radius = round(picture.height * 0.085)
    top = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(top).rounded_rectangle((0, 0, W - 1, H - 1), radius + bezel, fill=(10, 8, 6, 255), outline=CLAY + (255,),
                                          width=max(3, round(0.0022 * W)))
    mask = Image.new("L", picture.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, picture.width - 1, picture.height - 1), radius, fill=255)
    top.paste(picture, (bezel, bezel), mask)

    a = W / 2
    ct, st = math.cos(math.radians(fold)), math.sin(math.radians(fold))
    sp, cp = math.sin(math.radians(tilt)), math.cos(math.radians(tilt))
    thick = 0.026 * W
    reach = a + 0.075 * W                            # jusqu'où va la flèche, à droite de la charnière
    rise = a * st * cp                               # ce dont le bord droit monte sur l'image
    box_w, box_h = a + reach, H * sp + rise + thick
    S = 2                                            # dessiné deux fois trop grand, puis réduit : bords lisses
    k = min(room_w / box_w, room_h / box_h) * S
    pad = math.ceil(thick * k) + 8
    cw, ch = math.ceil(box_w * k) + 2 * pad, math.ceil(box_h * k) + 2 * pad
    ox, oy = pad + a * k, pad + rise * k             # où tombe le haut de la charnière

    def at(d, y, z=0.0):
        """Un point de l'espace sur la toile. d : distance à la charnière, y : 0 au bord du fond, z : hauteur."""
        return (ox + d * k, oy + (y * sp - z * cp) * k)

    layer = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    pen = ImageDraw.Draw(layer)
    # Là où la moitié droite reposait, à plat : un trait léger.
    lw = max(2, round(0.0016 * W * k))
    ghost = [at(0, 0), at(a, 0), at(a, H), at(0, H)]
    pen.line(ghost + [ghost[0]], fill=CLAY + (90,), width=lw)
    tops, sides = [], []
    for right in (False, True):
        half = top.crop((int(a), 0, W, H) if right else (0, 0, int(a), H))
        if right:
            # Toile -> moitié : u = (X - ox) / (k cos) ; v = (Y - oy) / (k sin tilt) + u sin cos tilt / sin tilt
            kx = 1 / (k * ct)
            ky = st * cp / sp * kx
            coeffs = (kx, 0, -ox * kx, ky, 1 / (k * sp), -oy / (k * sp) - ky * ox)
            drag = (thick * st * k, thick * ct * cp * k)
        else:
            hx = ox - a * k
            coeffs = (1 / k, 0, -hx / k, 0, 1 / (k * sp), -oy / (k * sp))
            drag = (0, thick * cp * k)
        warped = half.transform((cw, ch), Image.AFFINE, coeffs, resample=Image.BICUBIC)
        if not right:
            # La moitié à plat reçoit un peu moins de lumière que celle qui se dresse.
            dark = Image.new("RGBA", (cw, ch), (0, 0, 0, 255))
            dark.putalpha(warped.getchannel("A"))
            warped = Image.blend(warped, dark, 0.10)
        tops.append(warped)
        side = Image.new("RGBA", (cw, ch), (62, 36, 21, 255) if right else (48, 28, 17, 255))
        side.putalpha(smear(warped.getchannel("A"), *drag))
        sides.append(side)
    for part in sides + tops:
        layer.alpha_composite(part)
    # Le pli, et une flèche qui dit le geste.
    pen = ImageDraw.Draw(layer)
    pen.line([at(0, 0), at(0, H)], fill=(10, 8, 6, 255), width=max(2, round(0.003 * W * k)))
    r = a + 0.04 * W
    arc = [at(r * math.cos(math.radians(t)), H * 0.5, r * math.sin(math.radians(t))) for t in [3 + (fold * 0.95 - 3) * i / 24 for i in range(25)]]
    pen.line(arc, fill=CLAY_LIGHT + (255,), width=max(3, round(0.0045 * W * k)), joint="curve")
    (x1, y1), (x2, y2) = arc[-3], arc[-1]
    n = math.hypot(x2 - x1, y2 - y1) or 1
    ux, uy = (x2 - x1) / n, (y2 - y1) / n
    head = 0.022 * W * k
    pen.polygon([(x2 + ux * head, y2 + uy * head), (x2 - uy * head * 0.6, y2 + ux * head * 0.6), (x2 + uy * head * 0.6, y2 - ux * head * 0.6)],
                fill=CLAY_LIGHT + (255,))
    layer = layer.crop(layer.getbbox())
    f = min(1 / S, room_w / layer.width, room_h / layer.height)
    layer = layer.resize((max(1, round(layer.width * f)), max(1, round(layer.height * f))), Image.LANCZOS)
    image.paste(layer, (x0 + (room_w - layer.width) // 2, y0 + (room_h - layer.height) // 2), layer)


def poster(size, shot, text, view="plat"):
    w, h = size
    image = Image.new("RGB", size, GLAZE)
    draw = ImageDraw.Draw(image)
    band, margin = caption(draw, size, text)
    picture = Image.open(shot).convert("RGB")
    if picture.height > picture.width:
        raise SystemExit(f"{shot} est debout : le flux doit la recoucher")
    area = (margin, band, w - 2 * margin, h - band - margin)
    if view == "plie":
        folded(image, picture, area)
    else:
        flat(image, draw, picture, area)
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
            for n, (name, screen, fr, en, view) in enumerate(POSTERS[kind], 1):
                shot = capture(folder, prefix, lang, screen)
                if not shot:
                    missing.append(f"{prefix}-{lang}-*-{screen}.png")
                    continue
                path = os.path.join(out, f"{n:02d}-{name}.png")
                poster(size, shot, fr if lang == "fr" else en, view).save(path, optimize=True)
                print(os.path.relpath(path, os.path.join(HERE, "..")), "<-", os.path.basename(shot))
    if missing:
        raise SystemExit("captures manquantes : " + ", ".join(missing))


if __name__ == "__main__":
    main()
