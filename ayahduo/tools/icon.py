#!/usr/bin/env python3
"""L'icône : la grande lanterne de l'appli (le même dessin que Mascot.swift, dans sa boîte de 200 sur 262), allumée
   dans sa nuit. Les couleurs sont celles de Theme.swift.
   python3 ayahduo/tools/icon.py [aperçu.png]  (demande Pillow)"""
import pathlib, sys
from PIL import Image, ImageDraw

root = pathlib.Path(__file__).resolve().parent.parent
S = 2048                                   # dessinée en grand, puis réduite : des bords nets
FACES = True                               # comme Look.faces


def rgb(h): return ((h >> 16) & 255, (h >> 8) & 255, h & 255)


NIGHT, GOLD, SHADE, SHINE, SKY, SKY_DEEP, INK, WHITE, CHEEK = (rgb(x) for x in (
    0x141A4A, 0xFFC629, 0xF5AE10, 0xFFE589, 0x2E9BFF, 0x1A7ADB, 0x1B2250, 0xFFFFFF, 0xFF8A4C))
STAR = rgb(0xFFE589)

# La lanterne : sa boîte de 200 sur 262, agrandie et centrée.
K = S * 0.0035
OX, OY = S / 2 - 100 * K, S * 0.50 - 131 * K


def P(x, y): return (OX + x * K, OY + y * K)


def cubic(p0, c1, c2, p1, n=40):
    out = []
    for i in range(n + 1):
        t = i / n
        a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
        out.append((a * p0[0] + b * c1[0] + c * c2[0] + d * p1[0], a * p0[1] + b * c1[1] + c * c2[1] + d * p1[1]))
    return out


def quad(p0, c, p1, n=30):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * c[0] + t * t * p1[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * c[1] + t * t * p1[1]) for t in [i / n for i in range(n + 1)]]


def oval(draw, cx, cy, rx, ry, **kw):
    x, y = P(cx, cy)
    draw.ellipse([x - rx * K, y - ry * K, x + rx * K, y + ry * K], **kw)


def stroke(draw, points, width, color):
    # Un trait épais à bouts ronds : des disques posés tout le long, serrés.
    r = width * K / 2
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        n = max(2, int(max(abs(x1 - x0), abs(y1 - y0)) / 2))
        for i in range(n + 1):
            x, y = x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n
            draw.ellipse([x - r, y - r, x + r, y + r], fill=color)


def blend(base, color, alpha):
    return tuple(round(b + (c - b) * alpha) for b, c in zip(base, color))


icon = Image.new("RGB", (S, S), NIGHT)
draw = ImageDraw.Draw(icon)

# Le halo : deux ronds de nuit plus claire, l'un dans l'autre. Puis quelques étoiles.
oval(draw, 100, 140, 190, 190, fill=rgb(0x1D2665))
oval(draw, 100, 140, 138, 138, fill=rgb(0x2A3585))
for fx, fy, r in ((0.10, 0.13, 12), (0.88, 0.10, 15), (0.93, 0.47, 10), (0.06, 0.52, 10), (0.13, 0.90, 14), (0.90, 0.88, 12)):
    draw.ellipse([S * fx - r, S * fy - r, S * fx + r, S * fy + r], fill=STAR)

# L'anneau, les bras levés, le pied.
x, y = P(100, 24)
draw.ellipse([x - 15 * K, y - 15 * K, x + 15 * K, y + 15 * K], outline=SKY_DEEP, width=round(9 * K))
stroke(draw, [P(44, 150), P(18, 112)], 15, SKY_DEEP)
stroke(draw, [P(156, 150), P(182, 112)], 15, SKY_DEEP)
draw.rounded_rectangle([*P(46, 214), *P(154, 242)], radius=10 * K, fill=SKY_DEEP)

# Le verre, son ombre, son reflet.
glass = [P(50, 96), P(150, 96)] + cubic(P(150, 96), P(176, 122), P(178, 186), P(146, 220)) + [P(54, 220)] + cubic(P(54, 220), P(22, 186), P(24, 122), P(50, 96))
draw.polygon(glass, fill=GOLD)
belly = cubic(P(54, 220), P(40, 205), P(33, 186), P(32, 168)) + cubic(P(32, 168), P(52, 196), P(148, 196), P(168, 168)) + cubic(P(168, 168), P(167, 186), P(160, 205), P(146, 220))
draw.polygon(belly, fill=SHADE)
stroke(draw, cubic(P(58, 110), P(46, 126), P(42, 146), P(44, 164)), 9, SHINE)

# Le chapeau et son bord.
cap = cubic(P(52, 92), P(54, 52), P(76, 40), P(100, 40)) + cubic(P(100, 40), P(124, 40), P(146, 52), P(148, 92))
draw.polygon(cap, fill=SKY)
draw.rounded_rectangle([*P(40, 84), *P(160, 104)], radius=10 * K, fill=SKY_DEEP)

# Le visage.
if FACES:
    oval(draw, 62, 170, 9, 9, fill=blend(GOLD, CHEEK, 0.55))
    oval(draw, 138, 170, 9, 9, fill=blend(GOLD, CHEEK, 0.55))
    for cx in (79, 121):
        oval(draw, cx, 148, 9.5, 13, fill=INK)
        oval(draw, cx - 3.5, 142.5, 3.8, 3.8, fill=WHITE)
    draw.polygon(quad(P(85, 168), P(100, 192), P(115, 168)), fill=INK)

out = root / "AyahDuo/Assets.xcassets/AppIcon.appiconset"
out.mkdir(parents=True, exist_ok=True)
final = icon.resize((1024, 1024), Image.LANCZOS)                                          # sans transparence : Apple la refuse
final.save(out / "icon.png")
(out / "Contents.json").write_text('{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}\n')
print("icône :", out / "icon.png")
if len(sys.argv) > 1:
    # Un aperçu : l'icône en grand et à la taille de l'écran d'accueil.
    sheet = Image.new("RGB", (700, 540), (120, 120, 120))
    sheet.paste(final.resize((512, 512), Image.LANCZOS), (14, 14))
    sheet.paste(final.resize((120, 120), Image.LANCZOS), (550, 14))
    sheet.paste(final.resize((60, 60), Image.LANCZOS), (550, 150))
    sheet.save(sys.argv[1])
