"""Les « creative assets » iOS 27 de FoldView Clock, sur le modèle de ceux de Foldly : la vidéo d'en-tête de la
fiche App Store (21:9, 3840 × 1646) et celle des résultats de recherche (3:2, 2400 × 1600). Boucle muette de 12 s,
sans saut, en français et en anglais d'un seul passage.

    node ../sim/capture.mjs header          d'abord : l'iPhone Duo détouré, 360 images par vue (../sim/out/header)
    python3 header.py [header|search] [--preview t1,t2]

Le titre reste visible à chaque image (n'importe laquelle peut servir d'affiche). De chaque côté, l'iPhone Duo posé
à moitié plié, la pièce sur ses deux moitiés ; la tête de celui qui regarde décrit une boucle, la pièce la suit, et
le point orange sous le titre montre où elle est.
"""
import math, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
FRAMES = os.path.join(HERE, "..", "sim", "out", "header")
OUT = os.path.join(HERE, "..", "..", "promo")
KIND = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith("--") else "header"
W, H = (3840, 1646) if KIND == "header" else (2400, 1600)
FPS, DUR = 30, 12.0
N = int(FPS * DUR)

BRICOLAGE = os.path.join(HERE, "..", "..", "site", "assets", "bricolage.woff2")
PAPER = (237, 231, 219)
SIGNAL = (240, 89, 26)   # l'orange de la trotteuse, celui du site et de l'app

TEXT = {
    "fr": {"l1": "Ton écran devient", "l2": "une fenêtre.", "note": "Bouge la tête : la pièce te suit."},
    "en": {"l1": "Your screen becomes", "l2": "a window.", "note": "Move your head: the room follows."},
}


def font(size, weight=b"ExtraBold"):
    f = ImageFont.truetype(BRICOLAGE, size)
    f.set_variation_by_name(weight)
    return f


def background():
    y = np.linspace(0, 1, H)[:, None, None]
    top, bottom = np.array([9, 8, 7]), np.array([27, 21, 16])
    arr = np.repeat(top * (1 - y) + bottom * y, W, axis=1)
    # une lueur chaude derrière le titre, comme une lampe hors champ
    yy, xx = np.mgrid[0:H, 0:W]
    d = np.sqrt(((xx - W / 2) / (W * 0.34)) ** 2 + ((yy - H * 0.5) / (H * 0.6)) ** 2)
    glow = np.clip(1 - d, 0, 1)[..., None] ** 2
    arr = arr + glow * np.array([70, 44, 22]) * 0.5
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


S = W / 3840 if KIND == "header" else W / 2400
BG = background()
if KIND == "header":
    # Zone sûre du modèle d'Apple : 1646 × 661 au centre. Le titre, le trait et la note y tiennent.
    DEVICE_H = 1480
    LEFT_AT, RIGHT_AT = (625, 810), (3225, 810)
    TITLE_Y, TITLE_SIZE, TITLE_W = 545, 150, 1500
    TRACK_Y, TRACK_W, NOTE_SIZE = 965, 760, 50
else:
    DEVICE_H = 1150
    LEFT_AT, RIGHT_AT = (610, 1010), (1790, 1010)
    TITLE_Y, TITLE_SIZE, TITLE_W = 110, 132, 2100
    TRACK_Y, TRACK_W, NOTE_SIZE = 0, 0, 0


def title_layer(lang):
    t = TEXT[lang]
    over = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(over)
    size = TITLE_SIZE
    while True:
        f = font(size)
        w1, w2 = d.textlength(t["l1"], font=f), d.textlength(t["l2"], font=f)
        if max(w1, w2) <= TITLE_W or size < 60:
            break
        size -= 4
    lh = int(size * 1.08)
    d.text((W / 2, TITLE_Y), t["l1"], font=f, fill=(*PAPER, 255), anchor="mt")
    d.text((W / 2, TITLE_Y + lh), t["l2"], font=f, fill=(*SIGNAL, 255), anchor="mt")
    if NOTE_SIZE:
        d.text((W / 2, TRACK_Y + 62 * S), t["note"], font=font(NOTE_SIZE, b"Medium"), fill=(*PAPER, 150), anchor="mt")
    return over


def device(name, k):
    img = Image.open(os.path.join(FRAMES, f"{name}-{k:03d}.png")).convert("RGBA")
    scale = DEVICE_H / img.height
    return img.resize((int(img.width * scale), DEVICE_H), Image.LANCZOS)


def render(k):
    """L'image k de la boucle, sans le titre (le même fond sert aux deux langues)."""
    t = k / FPS
    c = BG.copy()
    # Les deux appareils, qui flottent à peine (période de 6 s : la boucle est parfaite)
    f1 = math.sin(2 * math.pi * t / 6) * 12 * S
    f2 = math.sin(2 * math.pi * t / 6 + 2) * 12 * S
    for name, (cx, cy), bob in (("gauche", LEFT_AT, f1), ("droite", RIGHT_AT, f2)):
        img = device(name, k % N)
        c.alpha_composite(img, (int(cx - img.width / 2), int(cy - img.height / 2 + bob)))
    if TRACK_W:
        # La tête de celui qui regarde : un point sur un trait gradué, au rythme de la vue de gauche.
        over = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(over)
        x0, x1 = W / 2 - TRACK_W / 2, W / 2 + TRACK_W / 2
        d.line((x0, TRACK_Y, x1, TRACK_Y), fill=(*PAPER, 90), width=max(2, int(3 * S)))
        for i in range(13):
            x = x0 + i * TRACK_W / 12
            tall = (18 if i % 3 == 0 else 10) * S
            d.line((x, TRACK_Y - tall, x, TRACK_Y), fill=(*PAPER, 110 if i % 3 == 0 else 70), width=max(2, int(3 * S)))
        x = W / 2 + math.sin(2 * math.pi * k / N) * TRACK_W * 0.42
        r = 15 * S
        d.ellipse((x - r, TRACK_Y - r, x + r, TRACK_Y + r), fill=(*SIGNAL, 255))
        c.alpha_composite(over)
    return c


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    titles = {lang: title_layer(lang) for lang in TEXT}
    if "--preview" in sys.argv:
        for t in [float(x) for x in sys.argv[sys.argv.index("--preview") + 1].split(",")]:
            k = int(round(t * FPS)) % N
            base = render(k)
            for lang, title in titles.items():
                frame = base.copy()
                frame.alpha_composite(title)
                frame.convert("RGB").save(os.path.join(OUT, f"essai-{KIND}-{lang}-{t:04.1f}.jpg"), quality=88)
        sys.exit(0)
    pipes = {}
    for lang in TEXT:
        out = os.path.join(OUT, f"foldview-{KIND}-{lang}.mp4")
        pipes[lang] = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}",
                                        "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "17",
                                        "-profile:v", "high", "-level:v", "5.1", "-pix_fmt", "yuv420p", "-tag:v", "avc1",
                                        "-movflags", "+faststart", "-an", out], stdin=subprocess.PIPE)
    for k in range(N):
        base = render(k)
        for lang, title in titles.items():
            frame = base.copy()
            frame.alpha_composite(title)
            pipes[lang].stdin.write(np.asarray(frame.convert("RGB")).tobytes())
        if k % 60 == 0:
            print(f"{k}/{N}", flush=True)
    for lang, pipe in pipes.items():
        pipe.stdin.close()
        pipe.wait()
        print("vidéo :", os.path.join(OUT, f"foldview-{KIND}-{lang}.mp4"))
