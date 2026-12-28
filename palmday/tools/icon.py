#!/usr/bin/env python3
"""Dessine l'icône de Palmday (1024 × 1024) : la rosace blanche, deux anneaux de secteurs, sur le bleu de l'appli.
   python3 tools/icon.py   (écrit Palmday/Assets.xcassets/AppIcon.appiconset/icon.png ; il faut Pillow)
"""
import math
import pathlib

from PIL import Image, ImageDraw

S = 4  # dessin quatre fois plus grand, puis réduit : des bords nets
N = 1024 * S
img = Image.new("RGB", (N, N))
px = img.load()
top, bottom = (0x4A, 0x78, 0xF0), (0x2A, 0x4C, 0xC8)
for y in range(N):
    t = y / (N - 1)
    row = tuple(round(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    for x in range(N):
        px[x, y] = row

draw = ImageDraw.Draw(img, "RGBA")
cx = cy = N / 2


def sector(r0, r1, a0, a1, fill):
    steps = 48
    pts = []
    for i in range(steps + 1):
        a = math.radians(a0 + (a1 - a0) * i / steps)
        pts.append((cx + r1 * math.sin(a), cy - r1 * math.cos(a)))
    for i in range(steps + 1):
        a = math.radians(a1 + (a0 - a1) * i / steps)
        pts.append((cx + r0 * math.sin(a), cy - r0 * math.cos(a)))
    draw.polygon(pts, fill=fill)


# Anneau extérieur : neuf secteurs, plus clairs vers le haut à droite ; anneau du centre : six secteurs blancs.
gap_out, gap_in = 2.6, 4.0
for i in range(9):
    a0 = i * 40 + gap_out / 2
    alpha = 150 + round(70 * (1 - abs(((i + 0.5) * 40 - 45 + 180) % 360 - 180) / 180))
    sector(300 * S, 430 * S, a0, a0 + 40 - gap_out, (255, 255, 255, alpha))
for i in range(6):
    a0 = i * 60 - 30 + gap_in / 2
    sector(128 * S, 282 * S, a0, a0 + 60 - gap_in, (255, 255, 255, 255))

# Le bouton du centre et son plus
r = 104 * S
draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(255, 255, 255, 255))
w, l = 15 * S, 52 * S
blue = (0x36, 0x61, 0xE3, 255)
draw.rounded_rectangle((cx - l, cy - w, cx + l, cy + w), radius=w, fill=blue)
draw.rounded_rectangle((cx - w, cy - l, cx + w, cy + l), radius=w, fill=blue)

out = pathlib.Path(__file__).resolve().parent.parent / "Palmday/Assets.xcassets/AppIcon.appiconset/icon.png"
img.resize((1024, 1024), Image.LANCZOS).save(out, optimize=True)
print(out, out.stat().st_size, "octets")
