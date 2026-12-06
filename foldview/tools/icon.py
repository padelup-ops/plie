"""FOLDHOLO : dessine l'icône de l'app (1024 × 1024).

Une pièce quadrillée vue par une fenêtre, de biais (la perspective hors axe qui fait l'app). Au milieu, un objet 3D à
facettes flotte au-dessus d'un présentoir cerclé d'orange, comme dans la scène vide : c'est ce que l'app montre.

python3 foldview/tools/icon.py
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "App", "Resources", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
if len(sys.argv) > 1:
    OUT = sys.argv[1]
S = 2048  # dessiné en double, puis réduit

# La fenêtre fait toute l'icône ; l'œil est en haut à droite, la pièce s'enfonce derrière.
W, H, D = 1.0, 1.0, 1.15
EYE = (0.26, 0.20, 1.9)


def project(x, y, z):
    """Le point (x, y, z) de la pièce (fenêtre centrée en 0, z négatif derrière) vu depuis EYE, en pixels."""
    t = EYE[2] / (EYE[2] - z)
    sx = EYE[0] + (x - EYE[0]) * t
    sy = EYE[1] + (y - EYE[1]) * t
    return ((sx / W + 0.5) * S, (0.5 - sy / H) * S)


def shade(z, base, far=0.22):
    k = 1 - (1 - far) * min(1, -z / D)
    return tuple(int(c * k) for c in base)


img = Image.new("RGB", (S, S), (8, 15, 26))
glow = Image.new("RGB", (S, S), (0, 0, 0))
d, g = ImageDraw.Draw(img), ImageDraw.Draw(glow)
# Le quadrillage est en retrait : c'est l'objet qu'on regarde.
LINE = (40, 122, 160)
x0, x1, y0, y1 = -W / 2, W / 2, -H / 2, H / 2
N = 6
steps = 24


def seg(a, b, width, color=LINE, layers=None):
    """Un trait de la pièce, découpé en petits bouts pour s'assombrir avec la profondeur."""
    for i in range(steps):
        p = [a[k] + (b[k] - a[k]) * i / steps for k in range(3)]
        q = [a[k] + (b[k] - a[k]) * (i + 1) / steps for k in range(3)]
        tint = shade((p[2] + q[2]) / 2, color)
        for layer in (layers or (d, g)):
            layer.line([project(*p), project(*q)], fill=tint, width=width)


for i in range(N + 1):
    u = i / N
    x, y, z = x0 + (x1 - x0) * u, y0 + (y1 - y0) * u, -D * u
    w = 12 if i in (0, N) else 7
    # sol et plafond
    seg((x, y0, 0), (x, y0, -D), w); seg((x, y1, 0), (x, y1, -D), w)
    seg((x0, y0, z), (x1, y0, z), w); seg((x0, y1, z), (x1, y1, z), w)
    # murs
    seg((x0, y, 0), (x0, y, -D), w); seg((x1, y, 0), (x1, y, -D), w)
    seg((x0, y0, z), (x0, y1, z), w); seg((x1, y0, z), (x1, y1, z), w)
    # fond
    seg((x, y0, -D), (x, y1, -D), w); seg((x0, y, -D), (x1, y, -D), w)

# Le présentoir : un disque sombre sur le sol, cerclé d'orange (celui de la scène vide).
CENTER = (0.0, 0.02, -0.52)
SIGNAL = (240, 96, 30)
ring = [(CENTER[0] + 0.36 * math.cos(a), y0 + 0.004, CENTER[2] + 0.36 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 97)]
d.polygon([project(*p) for p in ring], fill=(10, 13, 20))
for a, b in zip(ring, ring[1:]):
    for layer in (d, g):
        layer.line([project(*a), project(*b)], fill=shade((a[2] + b[2]) / 2, SIGNAL, far=0.55), width=20)

# L'objet : un icosaèdre, vingt facettes éclairées d'en haut à droite. Il flotte, un peu tourné.
PHI = (1 + 5 ** 0.5) / 2
verts = np.array([(-1, PHI, 0), (1, PHI, 0), (-1, -PHI, 0), (1, -PHI, 0), (0, -1, PHI), (0, 1, PHI), (0, -1, -PHI), (0, 1, -PHI),
                  (PHI, 0, -1), (PHI, 0, 1), (-PHI, 0, -1), (-PHI, 0, 1)], dtype=float)
verts /= np.linalg.norm(verts[0])
faces = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
         (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]


def turn(points, yaw, pitch):
    cy, sy, cp, sp = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch)
    ry = np.array([(cy, 0, sy), (0, 1, 0), (-sy, 0, cy)])
    rx = np.array([(1, 0, 0), (0, cp, -sp), (0, sp, cp)])
    return points @ ry.T @ rx.T


RADIUS = 0.33
solid = turn(verts, math.radians(24), math.radians(14)) * RADIUS + np.array(CENTER)
light = np.array((0.45, 0.80, 0.42)); light /= np.linalg.norm(light)
eye = np.array(EYE)
DEEP, BRIGHT, EDGE = np.array((14, 58, 104)), np.array((176, 246, 255)), (214, 252, 255)

front = []
for f in faces:
    a, b, c = solid[list(f)]
    normal = np.cross(b - a, c - a); normal /= np.linalg.norm(normal)
    middle = (a + b + c) / 3
    if np.dot(normal, eye - middle) <= 0:
        continue  # une facette qui tourne le dos
    lit = max(0.0, float(np.dot(normal, light)))
    color = tuple(int(v) for v in DEEP + (BRIGHT - DEEP) * (0.10 + 0.90 * lit ** 1.25))
    front.append((float(np.linalg.norm(eye - middle)), [project(*p) for p in (a, b, c)], color))
for _, points, color in sorted(front, reverse=True):
    d.polygon(points, fill=color)
    g.polygon(points, fill=tuple(int(v * 0.30) for v in color))
for _, points, color in front:
    for layer in (d, g):
        layer.line(points + [points[0]], fill=EDGE, width=11, joint="curve")

# Un halo : les traits débordent un peu, comme un néon.
bloom = np.asarray(glow.filter(ImageFilter.GaussianBlur(34)), dtype="int32")
img = Image.fromarray(np.clip(np.asarray(img, dtype="int32") + bloom * 0.6, 0, 255).astype("uint8"))
img.resize((1024, 1024), Image.LANCZOS).save(OUT)
print("écrit", os.path.normpath(OUT))
