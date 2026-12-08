"""Dessine l'icône de Holofold : une planète à anneaux posée dans le coin de deux écrans qui font un angle.
Usage : python3 holofold/tools/icon.py   (écrit holofold/Holofold/Assets.xcassets/AppIcon.appiconset/icon.png)"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter

S = 1024
K = 2  # dessiné en double puis réduit : des bords nets


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def main():
    n = S * K
    img = Image.new("RGB", (n, n), (4, 6, 10))
    d = ImageDraw.Draw(img)
    # Le fond : nuit en haut, noir en bas.
    for y in range(n):
        d.line([(0, y), (n, y)], fill=lerp((14, 22, 40), (2, 3, 6), min(1, y / (n * 0.8))))

    cx, fold = n // 2, int(n * 0.60)
    # Le mur (moitié relevée) et le sol (moitié à plat), vus d'en haut et de devant.
    wall = [(int(n * 0.17), int(n * 0.13)), (int(n * 0.83), int(n * 0.13)), (int(n * 0.83), fold), (int(n * 0.17), fold)]
    floor = [(int(n * 0.17), fold), (int(n * 0.83), fold), (int(n * 0.97), int(n * 0.93)), (int(n * 0.03), int(n * 0.93))]
    d.polygon(wall, fill=(9, 13, 22))
    d.polygon(floor, fill=(6, 9, 15))

    # La flaque de lumière sur le sol, et l'ombre de la planète.
    glow = Image.new("RGB", (n, n), (0, 0, 0))
    g = ImageDraw.Draw(glow)
    g.ellipse([cx - n * 0.34, fold + n * 0.02, cx + n * 0.34, fold + n * 0.30], fill=(70, 46, 22))
    g.ellipse([cx - n * 0.30, n * 0.20, cx + n * 0.30, n * 0.62], fill=(60, 36, 16))
    glow = glow.filter(ImageFilter.GaussianBlur(n * 0.06))
    img = Image.composite(Image.blend(img, Image.eval(glow, lambda v: min(255, v * 2)), 0.55), img, Image.new("L", (n, n), 255))
    d = ImageDraw.Draw(img)
    shadow = Image.new("L", (n, n), 0)
    ImageDraw.Draw(shadow).ellipse([cx - n * 0.17, fold + n * 0.12, cx + n * 0.17, fold + n * 0.19], fill=150)
    shadow = shadow.filter(ImageFilter.GaussianBlur(n * 0.015))
    img = Image.composite(Image.new("RGB", (n, n), (0, 0, 0)), img, shadow)
    d = ImageDraw.Draw(img)

    # Les néons : le contour des deux écrans et le pli.
    neon = Image.new("RGB", (n, n), (0, 0, 0))
    q = ImageDraw.Draw(neon)
    w = int(n * 0.007)
    cyan = (110, 215, 255)
    q.line(wall + [wall[0]], fill=cyan, width=w, joint="curve")
    q.line(floor + [floor[0]], fill=cyan, width=w, joint="curve")
    halo = neon.filter(ImageFilter.GaussianBlur(n * 0.012))
    img = Image.fromarray(__import__("numpy").clip(
        __import__("numpy").asarray(img).astype("int32") + __import__("numpy").asarray(halo).astype("int32") * 1
        + __import__("numpy").asarray(neon).astype("int32"), 0, 255).astype("uint8"))
    d = ImageDraw.Draw(img)

    # La planète, à cheval sur le pli.
    r = int(n * 0.185)
    py = int(n * 0.47)
    ball = Image.new("RGB", (2 * r, 2 * r), (0, 0, 0))
    b = ImageDraw.Draw(ball)
    bands = [(232, 194, 138), (217, 160, 102), (242, 221, 176), (201, 136, 80), (239, 208, 160), (185, 116, 74), (226, 178, 120)]
    y = 0
    i = 0
    while y < 2 * r:
        h = int(r * (0.10 + 0.07 * ((i * 7) % 5) / 4))
        b.rectangle([0, y, 2 * r, y + h], fill=bands[i % len(bands)])
        y += h
        i += 1
    ball = ball.filter(ImageFilter.GaussianBlur(r * 0.02)).rotate(-14, resample=Image.BICUBIC)
    # L'ombre propre : la lumière vient d'en haut à gauche.
    shade = Image.new("L", (2 * r, 2 * r), 0)
    sd = ImageDraw.Draw(shade)
    for k in range(60, 0, -1):
        t = k / 60
        rr = r * (0.35 + 1.25 * t)
        sd.ellipse([r * 0.68 - rr, r * 0.62 - rr, r * 0.68 + rr, r * 0.62 + rr], fill=int(255 * (1 - t) ** 0.9 * 0.95 + 12))
    ball = Image.composite(ball, Image.new("RGB", (2 * r, 2 * r), (20, 10, 6)), shade)
    mask = Image.new("L", (2 * r, 2 * r), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, 2 * r - 1, 2 * r - 1], fill=255)

    def ring(front):
        layer = Image.new("RGBA", (n, n), (0, 0, 0, 0))
        e = ImageDraw.Draw(layer)
        for rx, ry, width, col in [(1.95, 0.52, 0.11, (240, 224, 192, 215)), (1.62, 0.43, 0.07, (216, 195, 160, 235))]:
            box = [cx - r * rx, py - r * ry, cx + r * rx, py + r * ry]
            if front:
                e.arc(box, 0, 180, fill=col, width=int(r * width))
            else:
                e.arc(box, 180, 360, fill=col, width=int(r * width))
        return layer.rotate(14, resample=Image.BICUBIC, center=(cx, py))

    img = img.convert("RGBA")
    img.alpha_composite(ring(False))
    img.paste(ball, (cx - r, py - r), mask)
    img.alpha_composite(ring(True))
    img = img.convert("RGB").resize((S, S), Image.LANCZOS)
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "Holofold", "Assets.xcassets", "AppIcon.appiconset", "icon.png")
    img.save(out)
    print("écrit", os.path.normpath(out))


if __name__ == "__main__":
    main()
