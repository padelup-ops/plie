"""Dessine le logo de Fold Holo : un téléphone plié en équerre, son semis de points sur les deux moitiés, et un
hologramme qui se dresse dans le coin, à cheval sur le pli.
Usage : python3 holofold/tools/icon.py
Écrit l'icône (holofold/Holofold/Assets.xcassets/AppIcon.appiconset/icon.png, 1024 px) et le logo montré dans l'app
(holofold/Holofold/Assets.xcassets/Logo.imageset/logo.png, 512 px)."""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 1024
K = 2  # dessiné en double puis réduit : des bords nets
N = S * K

CYAN = (88, 200, 255)
VIOLET = (168, 120, 255)
DOT = (159, 178, 255)


def layer():
    return Image.new("L", (N, N), 0)


def tint(mask, color, gain=1.0):
    """Un masque gris devient de la lumière de cette couleur."""
    m = np.asarray(mask, dtype=np.float32)[..., None] / 255.0
    return m * np.array(color, dtype=np.float32)[None, None, :] * gain


def glow(mask, radius):
    return mask.filter(ImageFilter.GaussianBlur(radius))


def vertical(top, bottom, y0, y1):
    """Une couleur qui passe de `top` à `bottom` entre les lignes y0 et y1."""
    t = np.clip((np.arange(N, dtype=np.float32) - y0) / max(1.0, y1 - y0), 0, 1)[:, None, None]
    return np.array(top, dtype=np.float32)[None, None, :] * (1 - t) + np.array(bottom, dtype=np.float32)[None, None, :] * t


def main():
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    cx = N / 2
    fold = N * 0.585
    top, bottom = N * 0.15, N * 0.89
    half_wall, half_floor = N * 0.29, N * 0.43
    left, right = cx - half_wall, cx + half_wall

    # Le fond : une nuit violette au centre, noire sur les bords.
    d = np.sqrt(((xx - cx) / (N * 0.75)) ** 2 + ((yy - N * 0.42) / (N * 0.75)) ** 2)
    t = np.clip(d, 0, 1)[..., None]
    img = np.array((34, 24, 92), dtype=np.float32) * (1 - t) ** 2 + np.array((3, 3, 10), dtype=np.float32) * (1 - (1 - t) ** 2)

    # Les deux moitiés de l'écran : celle relevée (un rectangle aux coins ronds) et celle posée à plat, en fuite.
    panels = Image.new("L", (N, N), 0)
    p = ImageDraw.Draw(panels)
    radius = int(N * 0.05)
    p.rounded_rectangle([left, top, right, fold + radius], radius=radius, fill=255)
    floor = [(left, fold), (right, fold), (cx + half_floor, bottom), (cx - half_floor, bottom)]
    p.polygon(floor, fill=255)
    m = np.asarray(panels, dtype=np.float32)[..., None] / 255.0
    shade = vertical((11, 13, 30), (5, 6, 14), top, bottom)
    img = img * (1 - m) + shade * m

    # Le semis de points : régulier sur la moitié relevée, en fuite sur la moitié posée.
    dots = layer()
    q = ImageDraw.Draw(dots)
    step = N * 0.058
    columns = [i for i in range(-4, 5)]
    y = fold - step * 0.5
    while y > top + step * 0.4:
        for i in columns:
            x = cx + i * step
            if left + step * 0.3 < x < right - step * 0.3:
                r = N * 0.0058
                q.ellipse([x - r, y - r, x + r, y + r], fill=200)
        y -= step
    for j in range(1, 7):
        s = (j / 6.6) ** 1.35
        y = fold + s * (bottom - fold)
        spread = 1 + s * (half_floor / half_wall - 1)
        for i in columns:
            x = cx + i * step * spread
            r = N * 0.0058 * (1 + 0.7 * s)
            q.ellipse([x - r, y - r * 0.62, x + r, y + r * 0.62], fill=200)
    dots = Image.composite(dots, layer(), panels)
    img += tint(dots, DOT, 0.62)

    # Le contour des deux moitiés et le pli : un trait de lumière, cyan en haut, violet en bas.
    lines = layer()
    q = ImageDraw.Draw(lines)
    w = int(N * 0.0075)
    q.rounded_rectangle([left, top, right, fold + radius], radius=radius, outline=255, width=w)
    q.rectangle([left - w, fold + 1, right + w, fold + radius + w], fill=0)
    q.line(floor + [floor[0]], fill=255, width=w, joint="curve")
    for x, y in floor:
        q.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=255)
    stroke = vertical(CYAN, VIOLET, top, bottom) / 255.0
    for mask, gain in [(lines, 1.0), (glow(lines, N * 0.008), 0.9), (glow(lines, N * 0.03), 0.55)]:
        img += np.asarray(mask, dtype=np.float32)[..., None] * stroke * gain

    # L'hologramme : un globe de lumière, au-dessus d'un anneau posé sur la moitié à plat.
    gy, radius_g = N * 0.445, N * 0.205
    ring_y = N * 0.785

    # Le faisceau qui monte de l'anneau jusqu'au globe.
    beam = layer()
    ImageDraw.Draw(beam).polygon([(cx - N * 0.085, ring_y), (cx + N * 0.085, ring_y), (cx + radius_g * 0.98, gy + radius_g * 0.2),
                                  (cx - radius_g * 0.98, gy + radius_g * 0.2)], fill=255)
    fade = np.clip((yy - gy) / (ring_y - gy), 0, 1) ** 1.6
    beam = Image.fromarray((np.asarray(glow(beam, N * 0.012), dtype=np.float32) * fade).astype(np.uint8))
    img += tint(beam, CYAN, 0.30)

    ring = layer()
    q = ImageDraw.Draw(ring)
    q.ellipse([cx - N * 0.125, ring_y - N * 0.034, cx + N * 0.125, ring_y + N * 0.034], outline=255, width=int(N * 0.008))
    q.ellipse([cx - N * 0.05, ring_y - N * 0.013, cx + N * 0.05, ring_y + N * 0.013], fill=255)
    for mask, gain in [(ring, 1.0), (glow(ring, N * 0.01), 1.0), (glow(ring, N * 0.035), 0.8)]:
        img += tint(mask, CYAN, gain)

    # Le corps du globe : presque éteint au centre, clair sur son bord, strié de lignes.
    r = np.sqrt((xx - cx) ** 2 + (yy - gy) ** 2) / radius_g
    inside = np.clip((1 - r) * radius_g / (K * 1.5), 0, 1)
    body = (0.16 + 0.62 * np.clip(r, 0, 1) ** 3.2) * inside
    stripes = 0.72 + 0.28 * (np.sin(yy * 2 * math.pi / (N * 0.0235)) > 0)
    body_color = np.array((70, 170, 255), dtype=np.float32)
    img += (body * stripes)[..., None] * body_color

    # Les méridiens et les parallèles, vus d'un peu au-dessus.
    wire = layer()
    q = ImageDraw.Draw(wire)
    lw = int(N * 0.0042)
    lean = math.radians(20)
    for k in range(1, 6):
        rx = radius_g * abs(math.cos(k * math.pi / 6))
        if rx > N * 0.004:
            q.ellipse([cx - rx, gy - radius_g, cx + rx, gy + radius_g], outline=235, width=lw)
    q.line([(cx, gy - radius_g), (cx, gy + radius_g)], fill=235, width=lw)
    for lat in (-60, -30, 0, 30, 60):
        a = math.radians(lat)
        yc = gy - radius_g * math.sin(a) * math.cos(lean)
        rx, ry = radius_g * math.cos(a), radius_g * math.cos(a) * math.sin(lean)
        q.ellipse([cx - rx, yc - ry, cx + rx, yc + ry], outline=235, width=lw)
    disc = layer()
    ImageDraw.Draw(disc).ellipse([cx - radius_g, gy - radius_g, cx + radius_g, gy + radius_g], fill=255)
    wire = Image.composite(wire, layer(), disc)
    for mask, gain in [(wire, 0.55), (glow(wire, N * 0.006), 0.5)]:
        img += tint(mask, (150, 225, 255), gain)

    # Le bord du globe, et son halo.
    rim = layer()
    ImageDraw.Draw(rim).ellipse([cx - radius_g, gy - radius_g, cx + radius_g, gy + radius_g], outline=255, width=int(N * 0.009))
    for mask, gain in [(rim, 1.0), (glow(rim, N * 0.012), 1.0), (glow(rim, N * 0.05), 0.75)]:
        img += tint(mask, CYAN, gain)

    # Deux éclats.
    sparks = layer()
    q = ImageDraw.Draw(sparks)
    for sx, sy, size in [(cx + radius_g * 1.02, gy - radius_g * 0.92, N * 0.034), (cx - radius_g * 1.12, gy - radius_g * 0.38, N * 0.02)]:
        q.polygon([(sx, sy - size), (sx + size * 0.16, sy - size * 0.16), (sx + size, sy), (sx + size * 0.16, sy + size * 0.16),
                   (sx, sy + size), (sx - size * 0.16, sy + size * 0.16), (sx - size, sy), (sx - size * 0.16, sy - size * 0.16)], fill=255)
    for mask, gain in [(sparks, 1.0), (glow(sparks, N * 0.01), 0.9)]:
        img += tint(mask, (235, 245, 255), gain)

    out = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")
    here = os.path.dirname(os.path.abspath(__file__))
    assets = os.path.join(here, "..", "Holofold", "Assets.xcassets")
    icon = out.resize((S, S), Image.LANCZOS)
    icon.save(os.path.join(assets, "AppIcon.appiconset", "icon.png"))
    os.makedirs(os.path.join(assets, "Logo.imageset"), exist_ok=True)
    icon.resize((512, 512), Image.LANCZOS).save(os.path.join(assets, "Logo.imageset", "logo.png"))
    print("icône et logo écrits")


if __name__ == "__main__":
    main()
