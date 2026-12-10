"""NOISETTE : dessine l'icône de l'app (1024 x 1024, sans transparence).

python3 noisette/tools/icon.py  ->  noisette/Noisette/Assets.xcassets/AppIcon.appiconset/icon.png
"""
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

S = 2048  # dessiné en double puis réduit
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Noisette", "Assets.xcassets", "AppIcon.appiconset", "icon.png")


def radial(size, center, radius, inner, outer):
    img = Image.new("RGB", (size, size), outer)
    px = img.load()
    for y in range(0, size):
        for x in range(0, size):
            d = min(1.0, math.hypot(x - center[0], y - center[1]) / radius)
            px[x, y] = tuple(int(inner[i] + (outer[i] - inner[i]) * d) for i in range(3))
    return img


def main():
    small = 256
    bg = radial(small, (small * 0.5, small * 0.45), small * 0.8, (0x34, 0x38, 0x40), (0x0E, 0x0F, 0x12)).resize((S, S), Image.BICUBIC)
    c = (S * 0.5, S * 0.5)
    R = S * 0.40

    def disc(img, center, radius, fill):
        ImageDraw.Draw(img).ellipse([center[0] - radius, center[1] - radius, center[0] + radius, center[1] + radius], fill=fill)

    # La couronne de flammes
    glow = Image.new("RGB", (S, S), (0, 0, 0))
    ImageDraw.Draw(glow).ellipse([c[0] - R * 1.1, c[1] - R * 1.1, c[0] + R * 1.1, c[1] + R * 1.1], outline=(0x3A, 0x8E, 0xE6), width=int(S * 0.045))
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.03))
    bg = ImageChops.add(bg, glow)

    # L'ombre, le rebord en acier, le fond sombre
    shadow = Image.new("L", (S, S), 0)
    disc(shadow, (c[0] + S * 0.012, c[1] + S * 0.03), R * 1.1, 150)
    shadow = shadow.filter(ImageFilter.GaussianBlur(S * 0.02))
    bg = Image.composite(Image.new("RGB", (S, S), (0, 0, 0)), bg, shadow)

    rim = Image.linear_gradient("L").resize((S, S)).rotate(45, resample=Image.BICUBIC, expand=False)
    rim_rgb = Image.merge("RGB", [rim.point(lambda v, a=a, b=b: int(a + (b - a) * v / 255)) for a, b in ((0xE6, 0x5A), (0xEA, 0x5E), (0xEF, 0x66))])
    mask = Image.new("L", (S, S), 0)
    disc(mask, c, R * 1.085, 255)
    bg = Image.composite(rim_rgb, bg, mask)
    disc(bg, c, R * 1.02, (0x1A, 0x1C, 0x1F))
    pan = radial(small, (small * 0.5, small * 0.5), small * 0.4, (0x36, 0x39, 0x3F), (0x22, 0x24, 0x28)).resize((S, S), Image.BICUBIC)
    mask = Image.new("L", (S, S), 0)
    disc(mask, c, R, 255)
    bg = Image.composite(pan, bg, mask)

    # Le sillage de beurre : une virgule dorée qui part du bord et finit sous la noisette
    trail = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(trail)
    steps = 220
    for i in range(steps + 1):
        u = i / steps
        ang = math.radians(215 - 235 * u)
        rad = R * (0.66 - 0.36 * u)
        x, y = c[0] + math.cos(ang) * rad, c[1] + math.sin(ang) * rad
        w = R * (0.2 + 0.1 * math.sin(u * math.pi))
        d.ellipse([x - w, y - w, x + w, y + w], fill=255)
    trail = ImageChops.multiply(trail.filter(ImageFilter.GaussianBlur(S * 0.006)), mask)
    gold = Image.linear_gradient("L").resize((S, S))
    gold_rgb = Image.merge("RGB", [gold.point(lambda v, a=a, b=b: int(a + (b - a) * v / 255)) for a, b in ((0xFF, 0xE9), (0xDD, 0xA4), (0x6A, 0x24))])
    bg = Image.composite(gold_rgb, bg, trail.point(lambda v: int(v * 0.92)))

    # La noisette de beurre
    end = math.radians(215 - 235)
    bx, by = c[0] + math.cos(end) * R * 0.30, c[1] + math.sin(end) * R * 0.30
    half = R * 0.25
    pat = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    pd = ImageDraw.Draw(pat)
    corner = half * 0.3
    pd.rounded_rectangle([bx - half, by - half + half * 0.42, bx + half, by + half + half * 0.42], corner, fill=(0, 0, 0, 80))
    pd.rounded_rectangle([bx - half, by - half + half * 0.2, bx + half, by + half + half * 0.2], corner, fill=(0xD9, 0xA5, 0x28, 255))
    pd.rounded_rectangle([bx - half, by - half, bx + half, by + half], corner, fill=(0xFF, 0xEC, 0x8E, 255))
    pd.rounded_rectangle([bx - half * 0.72, by - half * 0.74, bx + half * 0.25, by - half * 0.46], half * 0.14, fill=(255, 255, 255, 170))
    pat = pat.rotate(14, resample=Image.BICUBIC, center=(bx, by))
    bg.paste(pat, (0, 0), pat)

    # Un reflet sur le rebord
    shine = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shine).arc([c[0] - R * 1.055, c[1] - R * 1.055, c[0] + R * 1.055, c[1] + R * 1.055], 200, 250, fill=150, width=int(S * 0.012))
    shine = shine.filter(ImageFilter.GaussianBlur(S * 0.004))
    bg = Image.composite(Image.new("RGB", (S, S), (255, 255, 255)), bg, shine)

    bg.resize((1024, 1024), Image.LANCZOS).save(OUT, "PNG")
    print("icône :", OUT)


if __name__ == "__main__":
    main()
