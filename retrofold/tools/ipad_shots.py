"""Captures iPad de la fiche App Store (2048 × 2732), montées à partir des captures brutes du simulateur iPad.

    python3 retrofold/tools/ipad_shots.py <dossier des captures brutes> <dossier des polices CJK>

Les captures brutes viennent de l'essai sur simulateur (branche ci-retrofold-ipad, dossier ipad/ :
fiche-<langue>-<écran>.jpg). Les polices Noto Sans CJK (Bold, jp / kr / sc) ne sont pas dans le dépôt.
Écrit retrofold/store/ipad-<langue>-N.jpg.
"""
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
STORE = os.path.join(HERE, "..", "store")
SILK = os.path.join(HERE, "..", "RetroCartridge", "Resources", "Silkscreen-Bold.ttf")
W, H = 2048, 2732

# (écran brut, couleur de la deuxième ligne, {langue: (ligne 1, ligne 2)})
SHOTS = [
    ("brickbreaker", (255, 107, 107), {
        "en": ("YOUR IPAD", "IS A 90S HANDHELD"), "fr": ("TON IPAD", "DEVIENT UNE CONSOLE"),
        "de": ("DEIN IPAD", "WIRD ZUM HANDHELD"), "es": ("TU IPAD", "ES UNA CONSOLA PORTÁTIL"),
        "ja": ("iPadが", "90年代の携帯ゲーム機に"), "ko": ("iPad가", "90년대 휴대용 게임기로"),
        "zh-Hans": ("你的 iPad", "变身 90 年代掌机")}),
    ("snake", (255, 190, 85), {
        "en": ("12 CARTRIDGES,", "ONE CONSOLE"), "fr": ("12 CARTOUCHES,", "UNE CONSOLE"),
        "de": ("12 MODULE,", "EINE KONSOLE"), "es": ("12 CARTUCHOS,", "UNA CONSOLA"),
        "ja": ("12本のカートリッジ、", "ひとつのゲーム機"), "ko": ("카트리지 12개,", "게임기 하나"),
        "zh-Hans": ("12 款卡带，", "一台掌机")}),
    ("fallingblocks", (255, 70, 160), {
        "en": ("7 SKINS,", "3 RETRO SCREENS"), "fr": ("7 COQUES,", "3 ÉCRANS RÉTRO"),
        "de": ("7 SKINS,", "3 RETRO-BILDSCHIRME"), "es": ("7 CARCASAS,", "3 PANTALLAS RETRO"),
        "ja": ("7つのスキン、", "3つのレトロ画面"), "ko": ("스킨 7개,", "레트로 화면 3개"),
        "zh-Hans": ("7 款外壳，", "3 种复古屏幕")}),
    ("store", (255, 200, 87), {
        "en": ("FREE FOR A DAY.", "THEN YOURS FOR GOOD."), "fr": ("GRATUIT UN JOUR.", "ENSUITE À TOI POUR DE BON."),
        "de": ("EINEN TAG GRATIS.", "DANN FÜR IMMER DEINS."), "es": ("GRATIS UN DÍA.", "LUEGO TUYO PARA SIEMPRE."),
        "ja": ("1日無料。", "その後はずっとあなたのもの。"), "ko": ("하루 무료.", "그다음엔 영원히 내 것."),
        "zh-Hans": ("免费玩一天，", "之后永久拥有。")}),
]
CJK = {"ja": "NotoSansCJKjp-Bold.otf", "ko": "NotoSansCJKkr-Bold.otf", "zh-Hans": "NotoSansCJKsc-Bold.otf"}


def background():
    """Le ciel des autres captures : dégradé nuit → violet, étoiles, grille en perspective en bas."""
    img = Image.new("RGB", (W, H))
    px = img.load()
    top, mid, low = (15, 12, 40), (38, 18, 62), (58, 22, 84)
    for y in range(H):
        t = y / (H - 1)
        a, b, u = (top, mid, t / 0.55) if t < 0.55 else (mid, low, (t - 0.55) / 0.45)
        c = tuple(round(a[i] + (b[i] - a[i]) * u) for i in range(3))
        for x in range(W):
            px[x, y] = c
    rng = random.Random(27)
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(260):
        x, y = rng.randrange(W), rng.randrange(int(H * 0.84))
        s = rng.choice([3, 3, 4, 4, 6])
        d.rectangle([x, y, x + s, y + s], fill=(255, 255, 255, rng.randrange(90, 230)))
    horizon = int(H * 0.865)
    line = (120, 105, 230, 120)
    n = 12
    for k in range(n + 1):
        y = horizon + (H - horizon) * (k / n) ** 1.9
        d.line([(0, y), (W, y)], fill=line, width=3)
    for k in range(-16, 17):
        d.line([(W / 2 + k * 46, horizon), (W / 2 + k * 330, H)], fill=line, width=3)
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(glow).rectangle([0, horizon - 8, W, horizon + 8], fill=(150, 110, 255, 150))
    layer = Image.alpha_composite(glow.filter(ImageFilter.GaussianBlur(40)), layer)
    return Image.alpha_composite(img.convert("RGBA"), layer)


def text_width(font, text, tracking):
    return sum(font.getlength(ch) for ch in text) + tracking * (len(text) - 1)


def draw_line(canvas, text, y, color, lang, fonts_dir):
    cjk = lang in CJK
    size = 128 if cjk else 112
    while True:
        font = ImageFont.truetype(os.path.join(fonts_dir, CJK[lang]) if cjk else SILK, size)
        tracking = 0 if cjk else size * 0.11
        width = text_width(font, text, tracking)
        if width <= W - 200 or size < 40:
            break
        size -= 4
    for (dx, dy), fill in (((7, 7), (10, 6, 30, 255)), ((0, 0), color + (255,))):
        d = ImageDraw.Draw(canvas)
        x = (W - width) / 2 + dx
        for ch in text:
            d.text((x, y + dy), ch, font=font, fill=fill)
            x += font.getlength(ch) + tracking
    return size


def device(shot):
    """La capture dans un cadre d'iPad : bords arrondis, cadre sombre, ombre."""
    sh = 2000
    sw = round(sh * shot.width / shot.height)
    screen = shot.convert("RGB").resize((sw, sh), Image.LANCZOS)
    bezel, r_in = 30, 58
    dw, dh = sw + bezel * 2, sh + bezel * 2
    pad = 120
    out = Image.new("RGBA", (dw + pad * 2, dh + pad * 2), (0, 0, 0, 0))
    shadow = Image.new("RGBA", out.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([pad, pad + 36, pad + dw, pad + dh + 36], radius=r_in + bezel, fill=(0, 0, 0, 190))
    out = Image.alpha_composite(out, shadow.filter(ImageFilter.GaussianBlur(44)))
    d = ImageDraw.Draw(out)
    d.rounded_rectangle([pad, pad, pad + dw, pad + dh], radius=r_in + bezel, fill=(24, 24, 28, 255), outline=(96, 96, 104, 255), width=4)
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, sw - 1, sh - 1], radius=r_in, fill=255)
    out.paste(screen, (pad + bezel, pad + bezel), mask)
    return out, pad


def main():
    raw_dir, fonts_dir = sys.argv[1], sys.argv[2]
    sky = background()
    made = 0
    for lang in ("en", "fr", "de", "es", "ja", "ko", "zh-Hans"):
        for n, (screen, color, captions) in enumerate(SHOTS, 1):
            path = os.path.join(raw_dir, f"fiche-{lang}-{screen}.jpg")
            if not os.path.exists(path):
                path = os.path.join(raw_dir, f"fiche-en-{screen}.jpg")
            shot = Image.open(path)
            canvas = sky.copy()
            first, second = captions[lang]
            top = 170 if lang in CJK else 190
            size = draw_line(canvas, first, top, (255, 255, 255), lang, fonts_dir)
            draw_line(canvas, second, top + (size + 36 if lang in CJK else 150), color, lang, fonts_dir)
            dev, pad = device(shot)
            canvas.alpha_composite(dev, ((W - dev.width) // 2, 560 - pad))
            out = os.path.join(STORE, f"ipad-{lang}-{n}.jpg")
            canvas.convert("RGB").save(out, quality=93, subsampling=0, optimize=True)
            made += 1
    print(made, "captures iPad écrites")


if __name__ == "__main__":
    main()
