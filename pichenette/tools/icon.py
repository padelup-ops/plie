"""PICHENETTE : dessine l'icône de l'app (1024 x 1024, sans transparence).

python3 pichenette/tools/icon.py  ->  pichenette/Pichenette/Assets.xcassets/AppIcon.appiconset/icon.png

La fusée de jouet décolle, penchée, au-dessus de l'onde du coup de doigt.
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

S = 2048  # dessiné en double puis réduit
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Pichenette", "Assets.xcassets", "AppIcon.appiconset", "icon.png")

NAVY = (0x14, 0x23, 0x4B)
CORAL = (0xFF, 0x5A, 0x4E)
WHITE = (0xFD, 0xFD, 0xFD)
SUN = (0xFF, 0xC8, 0x3D)
GLASS = (0x9F, 0xE3, 0xFF)


def mix(a, b, k):
    return tuple(int(x + (y - x) * k) for x, y in zip(a, b))


def main():
    # Le ciel : du bleu nuit en haut au bleu clair en bas.
    stops = [(0.0, (0x0B, 0x16, 0x47)), (0.45, (0x1B, 0x48, 0xA8)), (0.8, (0x3B, 0x8F, 0xE0)), (1.0, (0x8F, 0xD2, 0xF8))]
    column = Image.new("RGB", (1, S))
    for y in range(S):
        k = y / (S - 1)
        for (k0, c0), (k1, c1) in zip(stops, stops[1:]):
            if k0 <= k <= k1:
                column.putpixel((0, y), mix(c0, c1, (k - k0) / (k1 - k0)))
                break
    img = column.resize((S, S))
    d = ImageDraw.Draw(img, "RGBA")

    # Quelques étoiles en haut.
    for x, y, r in ((0.14, 0.12, 9), (0.3, 0.26, 6), (0.82, 0.1, 10), (0.9, 0.3, 6), (0.62, 0.07, 6), (0.1, 0.42, 5), (0.74, 0.2, 5)):
        d.ellipse([x * S - r, y * S - r, x * S + r, y * S + r], fill=(255, 255, 255, 230))

    # L'onde du coup : trois anneaux écrasés, en bas.
    cx, cy = S * 0.5, S * 0.86
    for rx, width, alpha in ((0.46, 26, 110), (0.33, 34, 170), (0.2, 44, 255)):
        d.ellipse([cx - rx * S, cy - rx * S * 0.3, cx + rx * S, cy + rx * S * 0.3], outline=(255, 255, 255, alpha), width=width)

    # La fusée, dessinée droite sur un calque puis penchée.
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    r = ImageDraw.Draw(layer)
    mx, w = S * 0.5, S * 0.125   # l'axe et la demi-largeur du corps
    top, bottom = S * 0.2, S * 0.64
    line = 22

    # La flamme.
    r.polygon([(mx - w * 0.7, bottom + 30), (mx + w * 0.7, bottom + 30), (mx, bottom + S * 0.26)], fill=(0xFF, 0x8A, 0x1E, 255))
    r.polygon([(mx - w * 0.38, bottom + 30), (mx + w * 0.38, bottom + 30), (mx, bottom + S * 0.16)], fill=(0xFF, 0xE2, 0x7A, 255))

    # Les ailerons.
    for side in (-1, 1):
        r.polygon([(mx + side * w * 0.9, bottom - S * 0.17), (mx + side * w * 2.05, bottom + S * 0.03),
                   (mx + side * w * 2.05, bottom + S * 0.075), (mx + side * w * 0.9, bottom - S * 0.01)],
                  fill=CORAL + (255,), outline=NAVY + (255,), width=line)

    # La tuyère, le corps, le nez.
    r.polygon([(mx - w * 0.55, bottom - 6), (mx + w * 0.55, bottom - 6), (mx + w * 0.75, bottom + 44), (mx - w * 0.75, bottom + 44)], fill=(0x3A, 0x44, 0x60, 255))
    r.rounded_rectangle([mx - w, top + S * 0.13, mx + w, bottom], radius=30, fill=WHITE + (255,), outline=NAVY + (255,), width=line)
    nose = [(mx - w, top + S * 0.14)]
    for i in range(41):
        a = math.pi * i / 40
        nose.append((mx - w * math.cos(a), top + S * 0.14 - S * 0.2 * math.sin(a) ** 0.75))
    nose.append((mx + w, top + S * 0.14))
    r.polygon(nose, fill=CORAL + (255,), outline=NAVY + (255,), width=line)
    r.line(nose + [nose[0]], fill=NAVY + (255,), width=line, joint="curve")
    r.rectangle([mx - w + line, bottom - S * 0.085, mx + w - line, bottom - S * 0.055], fill=CORAL + (255,))

    # Le hublot.
    wy, wr = top + S * 0.25, w * 0.52
    r.ellipse([mx - wr, wy - wr, mx + wr, wy + wr], fill=GLASS + (255,), outline=NAVY + (255,), width=line + 6)
    r.ellipse([mx - wr * 0.5, wy - wr * 0.55, mx - wr * 0.05, wy - wr * 0.1], fill=(255, 255, 255, 220))

    layer = layer.rotate(-14, resample=Image.BICUBIC, center=(mx, S * 0.5))

    # Une ombre douce sous la fusée pour la détacher du ciel.
    shade = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    shade.paste((0x0B, 0x16, 0x47, 110), mask=layer.split()[3])
    shade = shade.filter(ImageFilter.GaussianBlur(26))
    img = img.convert("RGBA")
    img.alpha_composite(shade, (18, 26))
    img.alpha_composite(layer)

    img.convert("RGB").resize((1024, 1024), Image.LANCZOS).save(OUT)
    print("ok", OUT)


if __name__ == "__main__":
    main()
