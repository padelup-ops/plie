#!/usr/bin/env python3
"""L'icône : une porte en arc, cernée de zellige, et dedans la lanterne allumée de l'appli (les mêmes proportions
   que LanternView.swift) dans sa nuit. Les couleurs et le motif sont ceux de Theme.swift.
   python3 ayahduo/tools/icon.py  (demande Pillow)"""
import math, pathlib, sys
from PIL import Image, ImageDraw, ImageFilter

root = pathlib.Path(__file__).resolve().parent.parent
S = 2048                                   # dessinée en grand, puis réduite : des bords nets


def rgb(h): return ((h >> 16) & 255, (h >> 8) & 255, h & 255)


COBALT, EMERALD, SAFFRON, SAFFRON_DEEP = rgb(0x1F45B5), rgb(0x1D8A5B), rgb(0xF5B530), rgb(0xC4840F)
PLASTER, WHITE, NIGHT, GLOW, RIB, HEART = rgb(0xF3F1EB), (255, 255, 255), rgb(0x0B1846), rgb(0xFFD66E), rgb(0xE79A14), rgb(0xFFF6D8)
INNER = 0.76537                            # le creux d'une étoile à huit branches, rapporté à sa pointe


def quad(p0, c, p1, n=48):
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * c[0] + t * t * p1[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * c[1] + t * t * p1[1]) for t in [i / n for i in range(n + 1)]]


def khatam(cx, cy, radius):
    return [(cx + (radius if i % 2 == 0 else radius * INNER) * math.cos(i * math.pi / 8),
             cy + (radius if i % 2 == 0 else radius * INNER) * math.sin(i * math.pi / 8)) for i in range(16)]


def cross(cx, cy, radius, scale):
    points = []
    for sx, sy, start in ((-1, -1, 0), (-1, 1, 270), (1, 1, 180), (1, -1, 90)):
        for j in range(4):
            a = math.radians(start + j * 22.5)
            r = radius if j % 2 == 0 else radius * INNER
            points.append((cx + (sx * radius + r * math.cos(a)) * scale, cy + (sy * radius + r * math.sin(a)) * scale))
    return points


def arch(x0, x1, top, bottom, n=96):
    """Une arche outrepassée : deux montants, un arc un peu plus large qu'eux."""
    half = (x1 - x0) / 2
    radius = half * 1.024
    rise = math.sqrt(radius * radius - half * half)
    cx, cy = (x0 + x1) / 2, top + radius
    tilt = math.asin(rise / radius)
    arc = [(cx + radius * math.cos(math.pi - tilt + (math.pi + 2 * tilt) * i / n),
            cy + radius * math.sin(math.pi - tilt + (math.pi + 2 * tilt) * i / n)) for i in range(n + 1)]
    return [(x0, bottom)] + arc + [(x1, bottom)]


# Le zellige : des étoiles safran et blanches, des croix cobalt et émeraude, des joints de plâtre.
icon = Image.new("RGB", (S, S), PLASTER)
draw = ImageDraw.Draw(icon)
cell = S / 5
for j in range(-1, 7):
    for i in range(-1, 7):
        cx, cy = S / 2 + (i - 2) * cell, S * 0.08 + j * cell
        draw.polygon(khatam(cx, cy, cell / 2 * 0.9), fill=(SAFFRON, WHITE)[(i + j) % 2])
        draw.polygon(cross(cx + cell / 2, cy + cell / 2, cell / 2, 0.9), fill=(COBALT, EMERALD)[(i - j) % 2])

# La porte : un cadre de plâtre, la nuit dedans.
frame = S * 0.045
x0, x1, top = S * 0.19, S * 0.81, S * 0.115
draw.polygon(arch(x0, x1, top, S + 10), fill=PLASTER)
draw.polygon(arch(x0 + frame, x1 - frame, top + frame, S + 10), fill=NIGHT)

# Le cadre de la lanterne, comme dans l'appli : une boîte plus haute que large, centrée.
W, H = S * 0.40, S * 0.40 / 0.62
X0, Y0 = (S - W) / 2, S * 0.285
def P(fx, fy): return (X0 + W * fx, Y0 + H * fy)

# Le halo, retenu dans la porte.
halo = Image.new("L", (S, S), 0)
hx, hy = P(0.5, 0.58)
ImageDraw.Draw(halo).ellipse([hx - S * 0.27, hy - S * 0.27, hx + S * 0.27, hy + S * 0.27], fill=92)
halo = halo.filter(ImageFilter.GaussianBlur(S * 0.06))
door = Image.new("L", (S, S), 0)
ImageDraw.Draw(door).polygon(arch(x0 + frame, x1 - frame, top + frame, S + 10), fill=255)
halo = Image.composite(halo, Image.new("L", (S, S), 0), door)
icon = Image.composite(Image.new("RGB", (S, S), GLOW), icon, halo)
draw = ImageDraw.Draw(icon)

# Quelques étoiles, la ficelle, l'anneau, le chapeau.
for fx, fy, r in ((0.30, 0.42, 7), (0.69, 0.36, 9), (0.27, 0.72, 8), (0.72, 0.80, 7), (0.34, 0.93, 6), (0.66, 0.60, 6)):
    draw.ellipse([S * fx - r, S * fy - r, S * fx + r, S * fy + r], fill=WHITE)
line = round(W * 0.05)
draw.line([(S / 2, top + frame), P(0.5, 0.01)], fill=SAFFRON, width=round(W * 0.028))
rx, ry = P(0.41, 0.0)
draw.ellipse([rx, ry, rx + W * 0.18, ry + H * 0.12], outline=SAFFRON_DEEP, width=line)
draw.polygon(quad(P(0.24, 0.30), P(0.27, 0.13), P(0.50, 0.10)) + quad(P(0.50, 0.10), P(0.73, 0.13), P(0.76, 0.30)), fill=SAFFRON_DEEP)

# Le verre allumé, ses montants, la flamme, le pied.
glass = [P(0.28, 0.32), P(0.72, 0.32)] + quad(P(0.72, 0.32), P(0.96, 0.58), P(0.66, 0.84)) + [P(0.34, 0.84)] + quad(P(0.34, 0.84), P(0.04, 0.58), P(0.28, 0.32))
draw.polygon(glass, fill=GLOW)
rib = round(W * 0.035)
draw.line([P(0.50, 0.32), P(0.50, 0.84)], fill=RIB, width=rib)
draw.line(quad(P(0.38, 0.32), P(0.27, 0.58), P(0.41, 0.84)), fill=RIB, width=rib, joint="curve")
draw.line(quad(P(0.62, 0.32), P(0.73, 0.58), P(0.59, 0.84)), fill=RIB, width=rib, joint="curve")
draw.polygon(quad(P(0.50, 0.42), P(0.72, 0.66), P(0.50, 0.76)) + quad(P(0.50, 0.76), P(0.28, 0.66), P(0.50, 0.42)), fill=HEART)
bx, by = P(0.26, 0.86)
draw.rounded_rectangle([bx, by, bx + W * 0.48, by + H * 0.12], radius=H * 0.04, fill=SAFFRON_DEEP)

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
