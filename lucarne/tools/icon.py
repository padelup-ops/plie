"""LUCARNE : dessine l'icône de l'app (1024 x 1024, sans transparence).

python3 lucarne/tools/icon.py  ->  lucarne/Lucarne/Assets.xcassets/AppIcon.appiconset/icon.png

Le ballon file dans la lucarne : l'angle du but, en haut, là où le gardien n'arrive jamais.
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import balls  # noqa: E402

S = 2048  # dessiné en double puis réduit
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Lucarne", "Assets.xcassets", "AppIcon.appiconset", "icon.png")


def main():
    # Le ciel du soir derrière le filet : un dégradé du vert nuit au vert pelouse.
    small = 128
    bg = Image.new("RGB", (small, small))
    px = bg.load()
    for y in range(small):
        for x in range(small):
            d = min(1.0, math.hypot(x - small * 0.62, y - small * 0.6) / (small * 0.85))
            px[x, y] = tuple(int(a + (b - a) * d) for a, b in zip((0x35, 0xC4, 0x6E), (0x07, 0x2A, 0x1C)))
    bg = bg.resize((S, S), Image.BICUBIC)

    # Le filet : un quadrillage en biais, qui s'estompe vers le bas.
    net = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(net)
    gap = S // 9
    for k in range(-12, 24):
        d.line([(k * gap, 0), (k * gap + S, S)], fill=150, width=S // 150)
        d.line([(k * gap, 0), (k * gap - S, S)], fill=150, width=S // 150)
    fade = Image.linear_gradient("L").resize((S, S)).point(lambda v: int(255 - v * 0.75))
    net = Image.composite(net, Image.new("L", (S, S), 0), fade).filter(ImageFilter.GaussianBlur(S / 900))
    bg = Image.composite(Image.new("RGB", (S, S), (0xFF, 0xFF, 0xFF)), bg, net.point(lambda v: int(v * 0.55)))

    # Le sillage du ballon : trois traits qui montent vers l'angle.
    streak = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(streak)
    cx, cy, r = S * 0.56, S * 0.52, S * 0.27
    for off, length, width in ((-0.55, 0.62, 0.05), (0.0, 0.8, 0.07), (0.55, 0.58, 0.05)):
        ox, oy = off * r * 0.9, off * r * 0.9
        x0, y0 = cx + ox + r * 0.45, cy - oy + r * 0.45
        d.line([(x0, y0), (x0 + length * r * 1.6, y0 + length * r * 1.6)], fill=255, width=int(S * width))
    streak = streak.filter(ImageFilter.GaussianBlur(S * 0.012))
    bg = Image.composite(Image.new("RGB", (S, S), (0xFF, 0xE8, 0x7A)), bg, streak.point(lambda v: int(v * 0.6)))

    # L'ombre du ballon, puis le ballon.
    shadow = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shadow).ellipse([cx - r + S * 0.03, cy - r + S * 0.05, cx + r + S * 0.03, cy + r + S * 0.05], fill=170)
    shadow = shadow.filter(ImageFilter.GaussianBlur(S * 0.03))
    bg = Image.composite(Image.new("RGB", (S, S), (0x03, 0x14, 0x0D)), bg, shadow)
    ball = balls.thumbnail("classic", int(r * 2 / 0.92))
    bg.paste(ball, (int(cx - ball.width / 2), int(cy - ball.height / 2)), ball)

    # Le poteau et la barre : l'angle du but, en haut à gauche, bien blanc.
    frame = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(frame)
    thick = int(S * 0.085)
    edge = int(S * 0.13)
    d.rounded_rectangle([edge, edge, edge + thick, S + thick], radius=thick // 2, fill=255)
    d.rounded_rectangle([edge, edge, S + thick, edge + thick], radius=thick // 2, fill=255)
    drop = frame.filter(ImageFilter.GaussianBlur(S * 0.012))
    bg = Image.composite(Image.new("RGB", (S, S), (0x03, 0x14, 0x0D)), bg, drop.point(lambda v: int(v * 0.5)))
    bg = Image.composite(Image.new("RGB", (S, S), (0xFB, 0xFB, 0xF7)), bg, frame)
    # Un reflet gris sur le bord intérieur du cadre, pour lui donner du rond.
    inner = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(inner)
    d.rectangle([edge + thick * 0.68, edge + thick * 0.68, edge + thick, S], fill=255)
    d.rectangle([edge + thick * 0.68, edge + thick * 0.68, S, edge + thick], fill=255)
    bg = Image.composite(Image.new("RGB", (S, S), (0xC9, 0xD2, 0xCD)), bg, inner)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bg.resize((1024, 1024), Image.LANCZOS).save(OUT, optimize=True)
    print("écrit", OUT)


if __name__ == "__main__":
    main()
