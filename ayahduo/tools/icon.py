#!/usr/bin/env python3
"""L'icône : la lanterne allumée de l'appli (les mêmes proportions que LanternView.swift) sur le ciel de nuit,
   avec deux étoiles, une grande et une petite, pour le parent et l'enfant.
   python3 ayahduo/tools/icon.py  (demande Pillow)"""
import math, pathlib
from PIL import Image, ImageChops, ImageDraw, ImageFilter

root = pathlib.Path(__file__).resolve().parent.parent
S = 2048                                   # dessinée en grand, puis réduite : des bords nets
NIGHT_TOP, NIGHT_BOTTOM = (10, 14, 36), (58, 50, 112)
GOLD, GOLD_DEEP, EMBER, CREAM = (246, 185, 59), (217, 140, 26), (240, 138, 75), (255, 237, 158)


def quad(p0, c, p1, n=48):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * c[0] + t * t * p1[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * c[1] + t * t * p1[1]) for t in [i / n for i in range(n + 1)]]


def vertical(size, top, bottom):
    strip = Image.new("RGB", (1, size))
    for y in range(size):
        k = y / (size - 1)
        strip.putpixel((0, y), tuple(round(a + (b - a) * k) for a, b in zip(top, bottom)))
    return strip.resize((size, size)).convert("RGBA")


def star(draw, cx, cy, r, color):
    points = []
    for i in range(8):
        a = math.pi / 4 * i - math.pi / 2
        k = r if i % 2 == 0 else r * 0.32
        points.append((cx + math.cos(a) * k, cy + math.sin(a) * k))
    draw.polygon(points, fill=color)


icon = vertical(S, NIGHT_TOP, NIGHT_BOTTOM)

# Le cadre de la lanterne, comme dans l'appli : une boîte plus haute que large, centrée.
W, H = S * 0.50, S * 0.70
X0, Y0 = (S - W) / 2, S * 0.155
def P(fx, fy): return (X0 + W * fx, Y0 + H * fy)

# Le halo.
halo = Image.new("L", (S, S), 0)
hx, hy = P(0.5, 0.58)
ImageDraw.Draw(halo).ellipse([hx - S * 0.36, hy - S * 0.36, hx + S * 0.36, hy + S * 0.36], fill=150)
halo = halo.filter(ImageFilter.GaussianBlur(S * 0.09))
icon = Image.composite(Image.new("RGBA", (S, S), GOLD + (255,)), icon, halo)

draw = ImageDraw.Draw(icon)
line = round(W * 0.05)

# L'anneau et le chapeau.
rx, ry = P(0.41, 0.0)
draw.ellipse([rx, ry, rx + W * 0.18, ry + H * 0.12], outline=GOLD_DEEP, width=line)
draw.polygon(quad(P(0.24, 0.30), P(0.27, 0.13), P(0.50, 0.10)) + quad(P(0.50, 0.10), P(0.73, 0.13), P(0.76, 0.30)), fill=GOLD_DEEP)

# Le verre : un dégradé chaud, découpé à la forme.
glass = [P(0.28, 0.32), P(0.72, 0.32)] + quad(P(0.72, 0.32), P(0.96, 0.58), P(0.66, 0.84)) + [P(0.34, 0.84)] + quad(P(0.34, 0.84), P(0.04, 0.58), P(0.28, 0.32))
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).polygon(glass, fill=255)
warm = Image.new("RGBA", (S, S))
top, bottom = round(P(0, 0.32)[1]), round(P(0, 0.84)[1])
for y in range(top, bottom + 1):
    k = (y - top) / (bottom - top)
    a, b, kk = (CREAM, GOLD, k * 2) if k < 0.5 else (GOLD, EMBER, (k - 0.5) * 2)
    ImageDraw.Draw(warm).line([(0, y), (S, y)], fill=tuple(round(u + (v - u) * kk) for u, v in zip(a, b)) + (255,))
icon = Image.composite(warm, icon, mask)
draw = ImageDraw.Draw(icon)

# La flamme, puis les montants et le contour.
draw.polygon(quad(P(0.50, 0.42), P(0.72, 0.66), P(0.50, 0.76)) + quad(P(0.50, 0.76), P(0.28, 0.66), P(0.50, 0.42)), fill=(255, 255, 255, 235))
rib = round(W * 0.03)
draw.line([P(0.50, 0.32), P(0.50, 0.84)], fill=GOLD_DEEP, width=rib)
draw.line(quad(P(0.38, 0.32), P(0.27, 0.58), P(0.41, 0.84)), fill=GOLD_DEEP, width=rib, joint="curve")
draw.line(quad(P(0.62, 0.32), P(0.73, 0.58), P(0.59, 0.84)), fill=GOLD_DEEP, width=rib, joint="curve")
draw.line(glass + [glass[0]], fill=GOLD_DEEP, width=line, joint="curve")

# Le pied.
bx, by = P(0.26, 0.86)
draw.rounded_rectangle([bx, by, bx + W * 0.48, by + H * 0.12], radius=H * 0.04, fill=GOLD_DEEP)

# Deux étoiles : le parent et l'enfant.
star(draw, S * 0.80, S * 0.24, S * 0.060, (255, 255, 255, 255))
star(draw, S * 0.885, S * 0.355, S * 0.034, CREAM + (255,))
star(draw, S * 0.17, S * 0.30, S * 0.022, (255, 255, 255, 255))

out = root / "AyahDuo/Assets.xcassets/AppIcon.appiconset"
out.mkdir(parents=True, exist_ok=True)
icon.convert("RGB").resize((1024, 1024), Image.LANCZOS).save(out / "icon.png")          # sans transparence : Apple la refuse
(out / "Contents.json").write_text('{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}\n')
print("icône :", out / "icon.png")
