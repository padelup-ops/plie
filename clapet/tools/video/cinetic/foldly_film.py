#!/usr/bin/env python3
"""Foldly : le film de lancement (24 s, 1920×1080, 60 i/s), réalisé avec Cinetic Studio.

Idée : tout se plie. Le trait de la charnière compte les plis, son arc devient l'anneau du compteur,
puis les vraies captures de l'app s'ouvrent et se referment comme un Duo, sur le tempo (120 à la noire).

Le compteur des dix premières secondes est redessiné en vectoriel d'après la carte de l'app (mêmes
proportions, mêmes couleurs, police Inter à la place de SF Pro). Tout le reste est fait de captures
réelles de l'app (clapet/tools/video/render/tex et assets/en-marks.png).

Usage (dans un environnement Python avec numpy, scipy, skia-python, opencv-python-headless, et FFmpeg) :
    CINETIC=<dossier scripts de cinetic-studio> python foldly_film.py still 15 240 470 ...   images fixes
    CINETIC=... python foldly_film.py sheet            planche de contrôle
    CINETIC=... python foldly_film.py proof 0 300      extrait muet
    CINETIC=... python foldly_film.py film             image, musique, bruitages et fichier final
"""
import functools
import math
import os
import sys

import cv2
import numpy as np
import skia

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.environ.get("CINETIC", os.path.join(HERE, "cinetic-studio", "scripts")))
import stage as st  # noqa: E402

W, H, FPS = 1920, 1080, 60
SECONDS = 24
TEX = os.environ.get("FOLDLY_TEX", os.path.join(HERE, "..", "render", "tex"))
ICON = os.environ.get("FOLDLY_ICON", os.path.join(HERE, "..", "..", "icon", "duofolds.png"))
MARKS = os.path.join(HERE, "assets", "en-marks.png")
SOUNDS = os.environ.get("FOLDLY_SOUNDS", os.path.join(HERE, "..", "..", "..", "Clapet", "Sounds"))
OUT = os.environ.get("FOLDLY_OUT", os.path.join(HERE, "out"))
FONTS = "/usr/share/fonts/opentype/inter"

BG = (242, 242, 247)
INK = (10, 10, 12)
GREEN = (23, 158, 120)
TRACK = (220, 239, 233)
GRAY = (138, 138, 142)
ORANGE = (255, 149, 0)
WHITE = (255, 255, 255)

# ---------------------------------------------------------------- temps (en images, 30 par temps musical)

CLAPS1 = (15, 45, 75, 105)            # les quatre premiers plis
ROLL = tuple(range(145, 226, 10))     # le compteur s'emballe : 4 → 46
SLOW = (300, 330)                     # 47, 48
FAST = tuple(372 + 5 * i for i in range(1, 12))   # 49 → 59, puis on s'arrête sous la limite
LIMIT = 60

LINES = [  # début, fin, [(texte, couleur, image d'arrivée)]
    (0, 113, [("Every fold, ", INK, -12), ("counted.", GREEN, 15)]),
    (120, 233, [("Foldly reads your iPhone Duo’s hinge.", INK, 120)]),
    (240, 353, [("Set a daily limit.", INK, 240)]),
    (360, 471, [("Stay under it.", INK, 360)]),
    (480, 593, [("See your week.", INK, 480)]),
    (600, 711, [("Your month, day by day.", INK, 600)]),
    (720, 831, [("Widgets on your Home Screen.", INK, 720)]),
    (840, 951, [("Themes to make it yours.", INK, 840)]),
    (960, 1071, [("Log what happens to your Duo.", INK, 960)]),
    (1080, 1191, [("Dated, with your fold count.", INK, 1080)]),
]


def clamp(x, a=0.0, b=1.0):
    return a if x < a else b if x > b else x


def ph(f, a, b):
    return clamp((f - a) / (b - a))


def e_out(x):
    return 1 - (1 - clamp(x)) ** 3


def e_in(x):
    return clamp(x) ** 2.4


def e_io(x):
    x = clamp(x)
    return x * x * (3 - 2 * x)


def back(x, s=1.9):
    x = clamp(x) - 1
    return 1 + x * x * ((s + 1) * x + s)


def lerp(a, b, k):
    return a + (b - a) * k


def mixc(a, b, k):
    return tuple(int(round(lerp(x, y, k))) for x, y in zip(a, b))


# ---------------------------------------------------------------- texte

@functools.lru_cache(None)
def font(name, size):
    f = skia.Font(skia.Typeface.MakeFromFile(f"{FONTS}/{name}.otf"), size)
    f.setSubpixel(True)
    f.setEdging(skia.Font.Edging.kAntiAlias)
    f.setHinting(skia.FontHinting.kNone)
    return f


@functools.lru_cache(None)
def run(s, name, size):
    """Le texte mis en forme, la largeur d'avance et les bords réels de l'encre (pour centrer à l'œil)."""
    f = font(name, size)
    blob = skia.TextBlob.MakeFromShapedText(s, f)
    adv = f.measureText(s)
    m = int(size)
    surf = skia.Surface(int(adv + 2 * m + 8), int(size * 3))
    c = surf.getCanvas()
    c.clear(0)
    c.drawTextBlob(blob, m, m * 0.5, skia.Paint(AntiAlias=True, Color=skia.ColorWHITE))
    a = surf.makeImageSnapshot().toarray()[..., 3]
    xs = np.where(a.max(0) > 8)[0]
    ys = np.where(a.max(1) > 8)[0]
    if len(xs) == 0:
        return blob, adv, (0, adv), -f.getMetrics().fAscent
    return blob, adv, (xs[0] - m, xs[-1] + 1 - m), -f.getMetrics().fAscent


def text(c, s, name, size, x, y, color, align="center", alpha=1.0, scale=1.0):
    """y est la ligne de base. align : center (encre centrée sur x), left, right."""
    if alpha <= 0.003 or not s:
        return
    blob, adv, (x0, x1), asc = run(s, name, size)
    if align == "center":
        ox = -(x0 + x1) / 2
    elif align == "left":
        ox = -x0
    else:
        ox = -x1
    p = skia.Paint(AntiAlias=True, Color=skia.Color(*color, int(round(255 * clamp(alpha)))))
    c.save()
    c.translate(x, y)
    if scale != 1.0:
        c.scale(scale, scale)
    c.drawTextBlob(blob, ox, -asc, p)
    c.restore()


def caption(c, f):
    for a, b, parts in LINES:
        if not (a - 1 <= f < b + 1):
            continue
        whole = "".join(p[0] for p in parts)
        _, _, (x0, x1), _ = run(whole, "InterDisplay-Medium", 78)
        left = 960 - (x0 + x1) / 2
        out = ph(f, b - 7, b)
        used = ""
        for s, col, start in parts:
            k = ph(f, start, start + 9)
            al = ph(f, start, start + 5) * (1 - out)
            dy = (1 - e_out(k)) * 18 - 10 * e_in(out)
            off = font("InterDisplay-Medium", 78).measureText(used)
            blob, _, _, asc = run(s, "InterDisplay-Medium", 78)
            if al > 0.003:
                p = skia.Paint(AntiAlias=True, Color=skia.Color(*col, int(round(255 * al))))
                c.drawTextBlob(blob, left + off, 160 + dy - asc, p)
            used += s


# ---------------------------------------------------------------- le compteur (images 0 à 480)

def count_at(i):
    n = sum(1 for k in CLAPS1 if i >= k)
    if i >= 128:
        n = 4 + int(round(42 * e_io(ph(i, 128, 225))))
    n += sum(1 for k in SLOW if i >= k) + sum(1 for k in FAST if i >= k)
    return n


def last_hit(f):
    hits = [k for k in CLAPS1 + (225,) + SLOW + FAST if k <= f]
    return hits[-1] if hits else -999


def angle_at(f):
    """L'angle de la charnière : 0 fermé, 120 ouvert au repos."""
    OPEN = 120.0
    if f < 105:
        for k in CLAPS1:
            if k - 13 <= f < k:
                return OPEN * (1 - e_in(ph(f, k - 13, k)))
            if k <= f < k + 6:
                return 0.0
            if k + 6 <= f < k + 17:
                return OPEN * back(ph(f, k + 6, k + 17), 1.4)
        return OPEN
    if f < 140:
        return 0.0
    if f < 226:
        for k in ROLL:
            if k - 5 <= f < k:
                return 96 * (1 - e_in(ph(f, k - 5, k)))
            if k <= f < k + 1:
                return 0.0
            if k + 1 <= f < k + 5:
                return 96 * e_out(ph(f, k + 1, k + 5))
        return 96.0 if f >= 141 else 96 * e_out(ph(f, 140, 141))
    if f < 238:
        return 0.0
    if f < 290:
        return OPEN * back(ph(f, 238, 252), 1.4)
    for k in SLOW:
        if k - 10 <= f < k:
            return OPEN * (1 - e_in(ph(f, k - 10, k)))
        if k <= f < k + 5:
            return 0.0
        if k + 5 <= f < k + 16:
            return OPEN * back(ph(f, k + 5, k + 16), 1.4)
    if f < 368:
        return OPEN
    if f < FAST[-1] + 1:
        for k in FAST:
            if k - 3 <= f < k:
                return 80 * (1 - ph(f, k - 3, k))
            if k <= f < k + 2:
                return 80 * e_out(ph(f, k, k + 2))
        return 80.0 if f >= 372 else lerp(OPEN, 80, ph(f, 368, 372))
    return lerp(80, OPEN, e_out(ph(f, FAST[-1] + 1, FAST[-1] + 14)))


def hinge(c, px, py, L, th, ang, alpha=1.0, arc=True):
    a = math.radians(ang)
    ex, ey = px + L * math.cos(a), py - L * math.sin(a)
    if arc and ang > 4:
        r = L * 0.42
        p = skia.Paint(AntiAlias=True, Style=skia.Paint.kStroke_Style, StrokeWidth=th * 0.42,
                       StrokeCap=skia.Paint.kRound_Cap,
                       Color=skia.Color(*GREEN, int(255 * alpha * clamp((ang - 4) / 14))))
        c.drawArc(skia.Rect.MakeLTRB(px - r, py - r, px + r, py + r), -ang, ang, False, p)
    p = skia.Paint(AntiAlias=True, Style=skia.Paint.kStroke_Style, StrokeWidth=th,
                   StrokeCap=skia.Paint.kRound_Cap, StrokeJoin=skia.Paint.kRound_Join,
                   Color=skia.Color(*INK, int(255 * alpha)))
    path = skia.Path()
    path.moveTo(ex, ey)
    path.lineTo(px, py)
    path.lineTo(px + L, py)
    c.drawPath(path, p)


def counter(c, f, i):
    """Le trait de charnière, le nombre, l'anneau puis la carte du jour (reconstruite d'après l'app)."""
    m = e_io(ph(f, 105, 132))            # le nombre va au centre, l'arc devient l'anneau
    k = e_io(ph(f, 236, 262))            # tout se range dans la carte
    n = count_at(i)
    hit = last_hit(i)
    pop = 1 - e_out(ph(f, hit, hit + 9))
    ang = angle_at(f)
    status = ORANGE if n >= 0.8 * LIMIT else GREEN

    # la carte
    if k > 0:
        s = lerp(0.955, 1, k)
        c.save()
        c.translate(959.5, 640.5)
        c.scale(s, s)
        c.translate(-959.5, -640.5)
        c.drawRRect(skia.RRect.MakeRectXY(skia.Rect.MakeLTRB(514, 262, 1405, 1019), 52, 52),
                    skia.Paint(AntiAlias=True, Color=skia.Color(*WHITE, int(255 * k))))
        c.restore()
        # l'en-tête
        a = ph(f, 244, 256)
        ic = skia.Paint(AntiAlias=True, Style=skia.Paint.kStroke_Style, StrokeWidth=3.4,
                        Color=skia.Color(*GREEN, int(255 * a)))
        c.drawRRect(skia.RRect.MakeRectXY(skia.Rect.MakeLTRB(561, 327, 595, 355), 6, 6), ic)
        c.drawLine(561, 336.5, 595, 336.5, ic)
        for gx in (569.5, 578, 586.5):
            for gy in (343.5, 349.5):
                c.drawCircle(gx, gy, 1.6, skia.Paint(AntiAlias=True, Color=skia.Color(*GREEN, int(255 * a))))
        text(c, "Friday, October 30", "Inter-SemiBold", 36, 615, 354, GREEN, "left", a)
        c.drawCircle(1326, 341, 38, skia.Paint(AntiAlias=True, Color=skia.Color(239, 239, 240, int(255 * a))))
        pen = skia.Paint(AntiAlias=True, Style=skia.Paint.kStroke_Style, StrokeWidth=5,
                         StrokeCap=skia.Paint.kRound_Cap, Color=skia.Color(*GREEN, int(255 * a)))
        c.drawLine(1317, 350, 1335, 332, pen)
        # la colonne de droite
        for j, (lab, val, yl, yv) in enumerate((("Daily limit", str(LIMIT), 541, 598), ("Yesterday", "43", 664, 721))):
            a = ph(f, 256 + 8 * j, 266 + 8 * j)
            dy = (1 - e_out(a)) * 14
            text(c, lab, "Inter-Regular", 31, 943, yl + dy, GRAY, "left", a)
            text(c, val, "Inter-SemiBold", 48, 943, yv + dy, INK, "left", a)
        a = ph(f, 248, 258)
        left = LIMIT - n
        text(c, f"{left} left today", "Inter-SemiBold", 43, 943, 475 + (1 - e_out(a)) * 14, status, "left", a,
             scale=1 + 0.07 * pop * (f > 290))

    # l'anneau
    cx, cy = lerp(lerp(610, 960, m), 722, k), lerp(lerp(800, 600, m), 582, k)
    r = lerp(lerp(20, 250, m), 167, k)
    sw = lerp(lerp(16, 50, m), 36, k)
    if m > 0:
        ring = skia.Rect.MakeLTRB(cx - r, cy - r, cx + r, cy + r)
        c.drawOval(ring, skia.Paint(AntiAlias=True, Style=skia.Paint.kStroke_Style, StrokeWidth=sw,
                                    Color=skia.Color(*TRACK, int(255 * m))))
        frac = n / LIMIT if i >= 128 else 4 / LIMIT * e_out(ph(f, 105, 128))
        if i >= 128:
            # entre deux valeurs, l'arc avance sans à-coup pendant l'emballement
            frac = (4 + 42 * e_io(ph(f, 128, 225))) / LIMIT if f < 225 else n / LIMIT
        c.drawArc(ring, -90, 360 * frac, False,
                  skia.Paint(AntiAlias=True, Style=skia.Paint.kStroke_Style, StrokeWidth=sw * (1 + 0.10 * pop * (f > 225)),
                             StrokeCap=skia.Paint.kRound_Cap, Color=skia.Color(*status, 255)))

    # le nombre
    nx, ny = lerp(lerp(1300, 960, m), 722, k), lerp(lerp(800, 676, m), 598, k)
    size = lerp(lerp(420, 212, m), 96, k)
    sc = 1 + (0.16 if f < 120 else 0.07 if f > 226 else 0.0) * pop
    if n == 0:
        text(c, "0", "InterDisplay-Bold", 420, nx, ny, INK, alpha=0.16)
    else:
        text(c, str(n), "InterDisplay-Bold", 420, nx, ny, INK, scale=size / 420 * sc)
    a = ph(f, 150, 164)
    text(c, "folds", "Inter-Regular", 46, nx, lerp(740, 656, k), GRAY, alpha=a, scale=lerp(1, 32 / 46, k))

    # le trait de charnière
    L = lerp(lerp(310, 92, m), 66, k)
    th = lerp(lerp(56, 17, m), 12, k)
    px, py = lerp(lerp(610, 937, m), 945, k), lerp(lerp(800, 994, m), 890, k)
    squash = 1 + (0.22 if f < 140 else 0.0) * pop
    hinge(c, px, py + (4 * pop if f < 140 else 0), L, th * squash, ang)
    if k > 0:
        text(c, f"{int(round(ang))}°", "Inter-Regular", 30, 961, 968, GRAY, alpha=ph(f, 250, 262))


# ---------------------------------------------------------------- les volets (captures réelles)

D_CAM = 2600.0
PAD = 56


def premul(surf):
    return surf.makeImageSnapshot().toarray(colorType=skia.kRGBA_8888_ColorType, alphaType=skia.kPremul_AlphaType)


def sprite(rgb, radius, shadow=True):
    h, w = rgb.shape[:2]
    surf = skia.Surface(w + 2 * PAD, h + 2 * PAD)
    c = surf.getCanvas()
    c.clear(0)
    rr = skia.RRect.MakeRectXY(skia.Rect.MakeXYWH(PAD, PAD, w, h), radius, radius)
    if shadow:
        c.save()
        c.translate(0, 14)
        c.drawRRect(rr, skia.Paint(AntiAlias=True, Color=skia.Color(18, 30, 44, 40),
                                   MaskFilter=skia.MaskFilter.MakeBlur(skia.kNormal_BlurStyle, 17)))
        c.restore()
    img = skia.Image.fromarray(np.ascontiguousarray(np.dstack([rgb, np.full((h, w), 255, np.uint8)])),
                               colorType=skia.kRGBA_8888_ColorType)
    c.save()
    c.clipRRect(rr, True)
    c.drawImage(img, PAD, PAD)
    c.restore()
    return premul(surf)


@functools.lru_cache(None)
def shot(name):
    path = MARKS if name == "marks" else os.path.join(TEX, f"outer-{name}.jpg")
    im = cv2.imread(path, cv2.IMREAD_COLOR)
    if im is None:
        raise SystemExit(f"capture introuvable : {path}")
    return np.ascontiguousarray(im[..., ::-1])


@functools.lru_cache(None)
def crop(name, x0, y0, x1, y1, scale):
    im = shot(name)[y0:y1, x0:x1]
    w, h = int(round((x1 - x0) * scale)), int(round((y1 - y0) * scale))
    return cv2.resize(im, (w, h), interpolation=cv2.INTER_AREA if scale < 1 else cv2.INTER_CUBIC)


def piece(frame, spr, lx0, x, y, hx, h, theta):
    """Pose un morceau de volet. lx0 : abscisse (dans le volet) de son bord gauche ; hx : abscisse de la charnière."""
    hh, ww = spr.shape[:2]
    t = math.radians(theta)
    cy = y + h / 2

    def proj(lx, ly):
        u = lx - hx
        p = D_CAM / (D_CAM - abs(u) * math.sin(t))
        return [x + hx + u * math.cos(t) * p, cy + (ly - h / 2) * p]

    dst = np.float32([proj(lx0, -PAD), proj(lx0 + ww, -PAD), proj(lx0 + ww, hh - PAD), proj(lx0, hh - PAD)])
    bx0, by0 = max(0, int(math.floor(dst[:, 0].min()))), max(0, int(math.floor(dst[:, 1].min())))
    bx1, by1 = min(W, int(math.ceil(dst[:, 0].max())) + 1), min(H, int(math.ceil(dst[:, 1].max())) + 1)
    if bx1 - bx0 < 1 or by1 - by0 < 1:
        return
    M = cv2.getPerspectiveTransform(np.float32([[0, 0], [ww, 0], [ww, hh], [0, hh]]), dst - np.float32([bx0, by0]))
    out = cv2.warpPerspective(spr, M, (bx1 - bx0, by1 - by0), flags=cv2.INTER_LINEAR).astype(np.float32)
    a = out[..., 3:4] / 255
    shade = 1 - 0.34 * math.sin(t)
    roi = frame[by0:by1, bx0:bx1].astype(np.float32)
    frame[by0:by1, bx0:bx1] = np.clip(roi * (1 - a) + out[..., :3] * shade, 0, 255).astype(np.uint8)


def pane(frame, spr, x, y, theta=0.0, hinge_side="left"):
    """Un volet qui tourne autour de son bord gauche ou droit (90 = sur la tranche)."""
    if theta >= 89.6:
        return
    h, w = spr.shape[0] - 2 * PAD, spr.shape[1] - 2 * PAD
    piece(frame, spr, -PAD, x, y, 0 if hinge_side == "left" else w, h, theta)


def book(frame, spr, x, y, theta=0.0):
    """Un volet qui se ferme comme un Duo : ses deux moitiés tournent autour de la ligne du milieu."""
    if theta >= 89.6:
        return
    h, w = spr.shape[0] - 2 * PAD, spr.shape[1] - 2 * PAD
    if theta <= 0.01:
        piece(frame, spr, -PAD, x, y, w / 2, h, 0)
        return
    mid = PAD + w // 2
    piece(frame, np.ascontiguousarray(spr[:, :mid]), -PAD, x, y, w // 2, h, theta)
    piece(frame, np.ascontiguousarray(spr[:, mid:]), w // 2, x, y, w // 2, h, theta)


def cover(spr, x0, y0, x1, y1, color=WHITE, alpha=1.0):
    """Cache une zone d'un volet (coordonnées du volet sans marge) pour la révéler ensuite."""
    if alpha <= 0 or x1 <= x0 or y1 <= y0:
        return
    x0, y0, x1, y1 = (int(round(v)) + PAD for v in (x0, y0, x1, y1))
    reg = spr[y0:y1, x0:x1, :3].astype(np.float32)
    spr[y0:y1, x0:x1, :3] = (reg * (1 - alpha) + np.float32(color) * alpha).astype(np.uint8)


def opening(f, a, n=14):
    return 90 * (1 - e_out(ph(f, a, a + n)))


def closing(f, b, n=8):
    return 90 * e_in(ph(f, b - n, b))


S = 0.8           # échelle des captures (1090 × 1000 points de capture → un volet de 872 × 800)
HS = 800 / 955    # échelle de l'historique
PY = 236          # haut des volets
LX, RX = 76, 972  # volet gauche, volet droit (la charnière du film est à x = 960)


@functools.lru_cache(None)
def base(key):
    if key == "week":
        return sprite(crop("week", 40, 440, 1130, 1440, S), 44)
    if key == "history":
        return sprite(crop("history", 60, 230, 1110, 1185, HS), 44)
    if key == "calendar":
        return sprite(crop("history", 60, 1200, 1110, 2034, HS), 44)
    if key == "classic":
        return sprite(crop("classic", 30, 70, 1120, 1070, S), 44)
    if key == "night":
        return sprite(crop("night", 30, 6, 1120, 1006, S), 44)
    if key == "minimal":
        return sprite(crop("minimal", 30, 30, 1120, 1030, S), 44)
    if key == "log-a":
        return sprite(crop("marks", 40, 95, 1130, 1095, S), 44)
    if key == "log-b":
        return sprite(crop("marks", 40, 1034, 1130, 2034, S), 44)
    if key == "row":
        return sprite(crop("marks", 82, 1128, 1138, 1458, 1.5), 84)
    if key == "wall":
        col = shot("widgets")[60:1960, 1100].astype(np.float32)
        col = cv2.resize(col.reshape(-1, 1, 3), (1, 800), interpolation=cv2.INTER_AREA)
        col = cv2.GaussianBlur(col, (1, 31), 0)
        return sprite(np.repeat(col, 1400, axis=1).astype(np.uint8), 62)
    if key == "icon":
        im = cv2.imread(ICON, cv2.IMREAD_COLOR)[..., ::-1]
        return sprite(cv2.resize(im, (240, 240), interpolation=cv2.INTER_AREA), 54)
    raise KeyError(key)


TILES = [  # zone dans la capture, position dans le fond d'écran (volet de 1400 × 800), image d'arrivée
    ((145, 198, 1002, 599), (162, 54), 738),
    ((145, 654, 546, 1055), (904, 54), 746),
    ((601, 654, 1002, 1055), (162, 413), 754),
    ((145, 1111, 1002, 1512), (521, 413), 762),
]


@functools.lru_cache(None)
def tile(n):
    (x0, y0, x1, y1), _, _ = TILES[n]
    rgb = crop("widgets", x0 + 2, y0 + 2, x1 - 2, y1 - 2, 0.84)
    h, w = rgb.shape[:2]
    surf = skia.Surface(w, h)
    c = surf.getCanvas()
    c.clear(0)
    img = skia.Image.fromarray(np.ascontiguousarray(np.dstack([rgb, np.full((h, w), 255, np.uint8)])),
                               colorType=skia.kRGBA_8888_ColorType)
    c.clipRRect(skia.RRect.MakeRectXY(skia.Rect.MakeWH(w, h), 61, 61), True)
    c.drawImage(img, 0, 0)
    return premul(surf)


def over(dst, src, x, y, scale=1.0, alpha=1.0):
    """Pose une vignette (prémultipliée) dans un volet, autour de son centre."""
    if alpha <= 0:
        return
    h, w = src.shape[:2]
    if scale != 1.0:
        nw, nh = max(2, int(round(w * scale))), max(2, int(round(h * scale)))
        src = cv2.resize(src, (nw, nh), interpolation=cv2.INTER_AREA)
        x, y = x + (w - nw) / 2, y + (h - nh) / 2
        h, w = nh, nw
    x, y = int(round(x)), int(round(y))
    a = src[..., 3:4].astype(np.float32) / 255 * alpha
    reg = dst[y:y + h, x:x + w, :3].astype(np.float32)
    dst[y:y + h, x:x + w, :3] = np.clip(reg * (1 - a) + src[..., :3].astype(np.float32) * alpha, 0, 255).astype(np.uint8)


def week_sprite(f):
    spr = base("week").copy()
    for j in range(7):
        p = e_out(ph(f, 492 + 4 * j, 510 + 4 * j))
        x0 = (132 + 129.3 * j - 40) * S
        cover(spr, x0, (856 - 440) * S, x0 + 129.3 * S, (1318 - 440 - p * 462) * S)
    p = e_io(ph(f, 534, 556))
    if p > 0:
        x0, x1, y = (86 - 40) * S + PAD, (812 - 40) * S + PAD, (780 - 440) * S + PAD
        cv2.line(spr, (int(x0), int(y)), (int(lerp(x0, x1, p)), int(y)), (*GREEN, 255), 5, cv2.LINE_AA)
    return spr


def history_sprite(f):
    spr = base("history").copy()
    p = e_io(ph(f, 612, 648))
    cover(spr, (178 + p * 876 - 60) * HS, (566 - 230) * HS, (1050 - 60) * HS, (1067 - 230) * HS)
    return spr


def calendar_sprite(f):
    spr = base("calendar").copy()
    for r in range(5):
        a = 1 - ph(f, 670 + 6 * r, 678 + 6 * r)
        cover(spr, (110 - 60) * HS, (1430 + 120 * r - 1200) * HS, (1060 - 60) * HS, (1548 + 120 * r - 1200) * HS, alpha=a)
    return spr


def widgets_sprite(f):
    spr = base("wall").copy()
    for n, (_, (x, y), start) in enumerate(TILES):
        k = ph(f, start, start + 11)
        if k > 0:
            over(spr, tile(n), x + PAD, y + PAD, scale=lerp(0.72, 1, back(k, 2.2)), alpha=ph(f, start, start + 5))
    return spr


def log_sprite(f):
    spr = base("log-b").copy()
    for r, (y0, y1) in enumerate(((1146, 1462), (1486, 1732), (1756, 2034))):
        a = 1 - ph(f, 978 + 14 * r, 987 + 14 * r)
        cover(spr, (84 - 40) * S, (y0 - 1034) * S, (1136 - 40) * S, (y1 - 1034) * S, alpha=a)
    return spr


def row_sprite(f):
    spr = base("row").copy()
    for (xa, xb, yy), (a, b) in (((266, 506, 1369), (1100, 1116)), ((266, 744, 1426), (1128, 1152))):
        p = e_io(ph(f, a, b))
        if p > 0:
            x0, x1, y = (xa - 82) * 1.5 + PAD, (xb - 82) * 1.5 + PAD, (yy - 1128) * 1.5 + PAD
            cv2.line(spr, (int(x0), int(y)), (int(lerp(x0, x1, p)), int(y)), (*GREEN, 255), 7, cv2.LINE_AA)
    return spr


def panes(frame, f):
    if 480 <= f < 720:                                   # la semaine, puis le mois
        x = lerp(524, LX, e_io(ph(f, 596, 614)))
        if f < 712:
            book(frame, week_sprite(f), x, PY, opening(f, 480))
        else:
            pane(frame, base("week"), LX, PY, closing(f, 720), "right")
        if 600 <= f < 660:
            th = opening(f, 600, 18) if f < 652 else closing(f, 660)
            pane(frame, history_sprite(f), RX, PY, th, "left")
        elif f >= 660:
            th = opening(f, 660) if f < 712 else closing(f, 720)
            pane(frame, calendar_sprite(f), RX, PY + 50, th, "left")
    elif 720 <= f < 840:                                 # les widgets
        book(frame, widgets_sprite(f), 260, PY, opening(f, 720) if f < 832 else closing(f, 840))
    elif 840 <= f < 960:                                 # les thèmes
        th = opening(f, 840) if f < 952 else closing(f, 960)
        pane(frame, base("classic"), LX, PY, th, "right")
        if f < 902:
            pane(frame, base("night"), RX, PY, th if f < 894 else closing(f, 902), "left")
        else:
            pane(frame, base("minimal"), RX, PY, opening(f, 902) if f < 952 else th, "left")
    elif 960 <= f < 1080:                                # le carnet
        pane(frame, base("log-a"), LX, PY, opening(f, 960) if f < 1072 else closing(f, 1080), "right")
        pane(frame, log_sprite(f), RX, PY, opening(f, 966) if f < 1072 else closing(f, 1080), "left")
    elif 1080 <= f < 1200:                               # une ligne du carnet, en grand
        spr = row_sprite(f)
        book(frame, spr, 960 - (spr.shape[1] - 2 * PAD) / 2, 388, opening(f, 1080) if f < 1192 else closing(f, 1200))
    elif f >= 1200:                                      # l'icône
        book(frame, base("icon"), 840, 240, opening(f, 1200, 16))


def ending(c, f):
    a = ph(f, 1222, 1234)
    text(c, "Foldly", "InterDisplay-Bold", 128, 960, 628 + (1 - e_out(a)) * 18, INK, alpha=a)
    a = ph(f, 1240, 1252)
    text(c, "The fold counter for iPhone Duo", "InterDisplay-Medium", 46, 960, 706 + (1 - e_out(a)) * 14,
         (98, 98, 104), alpha=a)
    a = ph(f, 1290, 1302)
    if a > 0:
        s = lerp(0.86, 1, back(a, 2.0))
        _, _, (x0, x1), _ = run("Free on the App Store", "Inter-SemiBold", 38)
        w = (x1 - x0) + 84
        c.save()
        c.translate(960, 812)
        c.scale(s, s)
        c.drawRRect(skia.RRect.MakeRectXY(skia.Rect.MakeLTRB(-w / 2, -39, w / 2, 39), 39, 39),
                    skia.Paint(AntiAlias=True, Color=skia.Color(*GREEN, int(255 * a))))
        c.restore()
        text(c, "Free on the App Store", "Inter-SemiBold", 38, 960, 825.5, WHITE, alpha=a, scale=s)


def layer(draw, f, i):
    surf = skia.Surface(W, H)
    c = surf.getCanvas()
    c.clear(0)
    draw(c, f, i)
    return premul(surf)


def scene(t, i):
    f = t * FPS
    surf = skia.Surface(W, H)
    c = surf.getCanvas()
    c.clear(skia.Color(*BG))
    caption(c, f)
    if f < 468:
        counter(c, f, i)
    elif f >= 1200:
        ending(c, f)
    frame = np.ascontiguousarray(surf.makeImageSnapshot().toarray(colorType=skia.kRGBA_8888_ColorType)[..., :3])
    if 468 <= f < 480:                                   # la carte se referme comme un Duo
        card = layer(counter, 467.0, 467)[262 - PAD:1019 + PAD, 514 - PAD:1405 + PAD]
        book(frame, np.ascontiguousarray(card), 514, 262, closing(f, 480, 12))
    panes(frame, f)
    return frame


def samples(t):
    f = t * FPS
    fast = (2 <= f < 136) or (138 <= f < 256) or (288 <= f < 348) or (366 <= f < 444)
    turn = f >= 464 and (f % 120 < 20 or f % 120 >= 106) or 594 <= f < 622 or 650 <= f < 678 or 892 <= f < 920
    return 8 if fast or turn else 1


def cues():
    """Les bruitages : les vrais sons de l'app (clap à la fermeture, pop à l'ouverture, soft pour les petits pas)."""
    hit = {"clap": 0.5, "pop": 4.1, "soft": 34.2}
    length = {"clap": 0.5, "pop": 0.45, "soft": 0.26}

    def cue(name, frame, db, action, pan=0.0, speed=1.0):
        return st.Cue(os.path.join(SOUNDS, name + ".wav"), frame, hit[name], 0, length[name], db, action, pan, speed)

    out = []
    for n, k in enumerate(CLAPS1):
        out.append(cue("clap", k, -9, f"pli {n + 1}", -0.25))
        if n < 3:
            out.append(cue("pop", k + 6, -13, "le Duo se rouvre", -0.25))
    for n, k in enumerate(ROLL[:-1]):
        out.append(cue("clap", k, -21 + 1.2 * n, "le compteur s'emballe", 0.0, 1.35))
    out.append(cue("clap", 225, -9, "46"))
    out.append(cue("pop", 238, -13, "la carte s'ouvre", 0.0))
    for k in SLOW:
        out.append(cue("clap", k, -9, "un pli de plus", 0.0))
        out.append(cue("pop", k + 5, -15, "réouverture", 0.0))
    for n, k in enumerate(FAST):
        out.append(cue("soft", k, -15, "vers la limite", -0.2, 1.0 + 0.05 * n))
    for k, pan in ((480, 0.0), (720, 0.0), (840, 0.0), (960, 0.0), (1080, 0.0)):
        out.append(cue("clap", k, -10, "le volet se referme", pan))
        out.append(cue("pop", k + 2, -12, "le suivant s'ouvre", pan))
    out.append(cue("pop", 600, -12, "le mois se déplie", 0.3))
    out.append(cue("clap", 660, -14, "le calendrier", 0.3, 1.2))
    for n, (_, _, k) in enumerate(TILES):
        out.append(cue("pop", k, -12, f"widget {n + 1}", (-0.3, 0.3, -0.3, 0.2)[n], (1.0, 1.12, 1.26, 1.5)[n]))
    out.append(cue("clap", 902, -14, "un autre thème", 0.3, 1.2))
    out.append(cue("pop", 966, -13, "le carnet", 0.3, 1.1))
    for n in range(3):
        out.append(cue("soft", 978 + 14 * n, -15, f"repère {n + 1}", 0.3, 1.0 + 0.12 * n))
    out.append(cue("soft", 1100, -16, "la date", -0.2, 1.0))
    out.append(cue("soft", 1128, -15, "le compte de plis", 0.0, 1.25))
    out.append(cue("clap", 1200, -6, "tout se referme"))
    out.append(cue("pop", 1202, -10, "le logo"))
    out.append(cue("pop", 1290, -14, "le bouton", 0.0, 1.3))
    return out


def still(i, n=1):
    return st.expose(scene, i, fps=FPS, samples=n)


def main():
    os.makedirs(OUT, exist_ok=True)
    cmd = sys.argv[1] if len(sys.argv) > 1 else "sheet"
    if cmd == "still":
        for a in sys.argv[2:]:
            cv2.imwrite(os.path.join(OUT, f"f{int(a):04d}.png"), still(int(a))[..., ::-1])
    elif cmd == "sheet":
        frames = [int(a) for a in sys.argv[2:]] or [8, 20, 60, 118, 170, 232, 290, 440, 474, 487, 540, 640, 700,
                                                    716, 760, 820, 880, 930, 1010, 1150, 1206, 1300]
        cols = 4
        rows = -(-len(frames) // cols)
        sheet = np.full((rows * 270, cols * 480, 3), 255, np.uint8)
        for j, a in enumerate(frames):
            im = cv2.resize(still(a), (480, 270), interpolation=cv2.INTER_AREA)
            cv2.putText(im, str(a), (8, 262), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 0, 90), 1, cv2.LINE_AA)
            sheet[(j // cols) * 270:(j // cols + 1) * 270, (j % cols) * 480:(j % cols + 1) * 480] = im
        cv2.imwrite(os.path.join(OUT, "sheet.jpg"), sheet[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 88])
    elif cmd == "proof":
        a, b = int(sys.argv[2]), int(sys.argv[3])
        st.render(scene, os.path.join(OUT, f"proof-{a}-{b}.mp4"), SECONDS, fps=FPS, start=a, stop=b, samples=samples, crf=20)
    elif cmd == "strip":
        a, b, step = int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
        frames = list(range(a, b, step))
        cols = 4
        rows = -(-len(frames) // cols)
        sheet = np.full((rows * 270, cols * 480, 3), 255, np.uint8)
        for j, fr in enumerate(frames):
            im = cv2.resize(still(fr, samples(fr / FPS)), (480, 270), interpolation=cv2.INTER_AREA)
            cv2.putText(im, str(fr), (8, 262), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 0, 90), 1, cv2.LINE_AA)
            sheet[(j // cols) * 270:(j // cols + 1) * 270, (j % cols) * 480:(j % cols + 1) * 480] = im
        cv2.imwrite(os.path.join(OUT, f"strip-{a}.jpg"), sheet[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 88])
    elif cmd == "film":
        tag = sys.argv[2] if len(sys.argv) > 2 else "v1"
        picture = os.path.join(OUT, f"picture-{tag}.mp4")
        if not os.path.exists(picture):
            st.render(scene, picture, SECONDS, fps=FPS, samples=samples, crf=15, threads=4)
        import subprocess
        score = os.path.join(OUT, f"score-{tag}.wav")
        subprocess.run([sys.executable, os.path.join(HERE, "foldly_score.py"), score], check=True)
        st.finish(picture, os.path.join(OUT, f"foldly-film-{tag}.mp4"), SECONDS, FPS, bed=(score, 0), cues=cues(),
                  log=os.path.join(OUT, f"cues-{tag}.json"))


if __name__ == "__main__":
    main()
