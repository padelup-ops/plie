"""PadelUp — film de démonstration (portrait 1080 × 1920, 60 i/s, 27,5 s).

Les images de l'app viennent de vraies captures (takes/, produites par test/film_capture_test.dart de l'app).
Le montage est calé sur « So Good » de LiQWYD à 110 BPM : une mesure = 130,9 images.

    python film.py still 1100 out/f1100.png      une image
    python film.py proof 880 1080 out/proof.mp4  un extrait muet
    python film.py picture out/picture.mp4       l'image entière, muette
    python film.py master out/padelup-demo.mp4   image + musique + bruitages
"""
import math
import sys
from functools import lru_cache
from pathlib import Path

import cv2 as cv
import numpy as np
import skia

ROOT = Path(__file__).parent
SKILL = Path("/home/user/leonxlnx/cinetic/skills/cinetic-studio/scripts")
sys.path.insert(0, str(SKILL))
sys.path.insert(0, str(ROOT))

import fx  # noqa: E402
import stage as st  # noqa: E402
from takes import Take  # noqa: E402

W, H, FPS = 1080, 1920, 60
SECONDS = 27.5
TOTAL = round(SECONDS * FPS)
VT = 400  # haut de la fenêtre où vit l'app
VH = H - VT
BAR = 4 * 60 / 110 * FPS  # images par mesure
LIME = (195, 214, 1)
APP_BG = (11, 11, 13)
FONTS = ROOT / "fonts/inter/extras/ttf"


def bar(n):
    return round(n * BAR)


def beat(k):
    return round(k * BAR / 4)


# Découpage (images). Mesures : 0 131 262 393 524 655 785 916 1047 1178 1309 1440 1571
OPEN, CLUBS, AUTO, RADAR, CREATE, READY, END = 0, bar(1), bar(3), bar(5), bar(7), bar(9), bar(11)
DROP = bar(8)  # le temps fort : le premier ami tombe sur le terrain
RADAR_T0 = RADAR - 15  # image du film où commence la séquence radar
CREATE_T0 = CREATE - 16  # idem pour « créer un match » (ses gestes sont calés là-dessus)
CREATE_Y0 = 130

terrain, radar, creer, auto, clubs = (Take(n) for n in ("terrain", "radar", "creer", "auto", "clubs"))


# ── Courbes ───────────────────────────────────────────────────────────────────

def clamp(x):
    return 0.0 if x <= 0 else 1.0 if x >= 1 else float(x)


def smooth(x):
    x = clamp(x)
    return x * x * (3 - 2 * x)


def out_cubic(x):
    return 1 - (1 - clamp(x)) ** 3


def out_quint(x):
    return 1 - (1 - clamp(x)) ** 5


# ── Dessin ────────────────────────────────────────────────────────────────────

@lru_cache(maxsize=None)
def typeface(weight):
    return skia.Typeface.MakeFromFile(str(FONTS / f"Inter-{weight}.ttf"))


@lru_cache(maxsize=None)
def text(string, size, weight="Medium", color=(255, 255, 255), pad=40, tracking=0.0):
    """Une ligne de texte, RGBA prémultiplié, avec une marge transparente autour."""
    font = skia.Font(typeface(weight), size)
    font.setSubpixel(True)
    font.setEdging(skia.Font.Edging.kAntiAlias)
    glyphs = font.textToGlyphs(string)
    widths = font.getWidths(glyphs)
    width = sum(widths) + tracking * (len(glyphs) - 1)
    metrics = font.getMetrics()
    w = math.ceil(width) + 2 * pad
    h = math.ceil(metrics.fDescent - metrics.fAscent) + 2 * pad
    surface = skia.Surface(w, h)
    canvas = surface.getCanvas()
    canvas.clear(skia.ColorTRANSPARENT)
    paint = skia.Paint(AntiAlias=True, Color=skia.Color(*color))
    canvas.drawString(string, float(pad), pad - metrics.fAscent, font, paint)
    return premultiplied(surface)


def premultiplied(surface):
    rgba = surface.makeImageSnapshot().toarray(colorType=skia.kRGBA_8888_ColorType, alphaType=skia.kPremul_AlphaType)
    return np.ascontiguousarray(rgba)


def over(base, layer, x, y, opacity=1.0):
    """Pose un calque RGBA prémultiplié sur une image RGB, en coupant ce qui dépasse."""
    h, w = layer.shape[:2]
    x, y = int(round(x)), int(round(y))
    x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + w, base.shape[1]), min(y + h, base.shape[0])
    if x0 >= x1 or y0 >= y1 or opacity <= 0:
        return
    part = layer[y0 - y:y1 - y, x0 - x:x1 - x].astype(np.float32)
    if opacity < 1:
        part = part * opacity
    zone = base[y0:y1, x0:x1].astype(np.float32)
    zone = part[..., :3] + zone * (1 - part[..., 3:4] / 255)
    base[y0:y1, x0:x1] = np.rint(zone).clip(0, 255).astype(np.uint8)


def centered(base, layer, cx, cy, opacity=1.0):
    over(base, layer, cx - layer.shape[1] / 2, cy - layer.shape[0] / 2, opacity)


def make_stage(glow=0.11, center=(540, 120), radius=900):
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    d = np.hypot(xx - center[0], yy - center[1]) / radius
    g = np.clip(1 - d, 0, 1) ** 2.2 * glow
    base = np.empty((H, W, 3), np.float32)
    base[:] = (5, 6, 8)
    for c in range(3):
        base[..., c] += g * LIME[c]
    # Un grain très léger évite les bandes dans le dégradé.
    noise = np.random.default_rng(7).uniform(-0.6, 0.6, (H, W, 1)).astype(np.float32)
    return np.rint(base + noise).clip(0, 255).astype(np.uint8)


STAGE = make_stage()
END_STAGE = make_stage(glow=0.15, center=(540, 420), radius=1100)


def white_logo(width):
    src = cv.imread(str(ROOT / "logo.png"), cv.IMREAD_UNCHANGED)
    rgba = cv.cvtColor(src, cv.COLOR_BGRA2RGBA).astype(np.float32)
    dark = (rgba[..., :3].max(axis=2, keepdims=True) < 90)
    rgba[..., :3] = np.where(dark, 255, rgba[..., :3])  # le lettrage noir passe en blanc, la balle reste citron
    rgba[..., :3] *= rgba[..., 3:4] / 255
    h = round(src.shape[0] * width / src.shape[1])
    small = cv.resize(rgba, (width, h), interpolation=cv.INTER_AREA)
    pad = 40
    out = np.zeros((h + 2 * pad, width + 2 * pad, 4), np.float32)
    out[pad:-pad, pad:-pad] = small
    return np.rint(out).clip(0, 255).astype(np.uint8)


LOGO_SMALL = white_logo(440)
LOGO_BIG = white_logo(700)


def corner_mask(radius=56):
    """Couverture de la fenêtre de l'app : coins du haut arrondis."""
    surface = skia.Surface(W, radius)
    canvas = surface.getCanvas()
    canvas.clear(skia.ColorTRANSPARENT)
    canvas.drawRRect(skia.RRect.MakeRectXY(skia.Rect.MakeXYWH(0, 0, W, radius * 3), radius, radius),
                     skia.Paint(AntiAlias=True, Color=skia.ColorWHITE))
    return premultiplied(surface)[..., 3].astype(np.float32) / 255


def corner_edge(radius=56):
    """Un filet clair sur l'arête du haut de la fenêtre."""
    surface = skia.Surface(W, radius + 4)
    canvas = surface.getCanvas()
    canvas.clear(skia.ColorTRANSPARENT)
    paint = skia.Paint(AntiAlias=True, Style=skia.Paint.kStroke_Style, StrokeWidth=2, Color=skia.Color(255, 255, 255, 46))
    canvas.drawRRect(skia.RRect.MakeRectXY(skia.Rect.MakeXYWH(1, 1, W - 2, radius * 3), radius, radius), paint)
    return premultiplied(surface)


CORNER, EDGE = corner_mask(), corner_edge()
LIME_PLATE = np.empty((VH, W, 3), np.uint8)
LIME_PLATE[:] = LIME


# ── Les écrans de l'app, dans la fenêtre (VH × W) ─────────────────────────────

CLUB_CARDS = [(47, 412), (491, 857), (936, 1301), (1380, 1745), (1824, 2189)]
CLUB_TAP = CLUBS + 236  # on touche le premier club
CLUB_PAGE = np.ascontiguousarray(clubs.rgb(0))


def view_clubs(f):
    """Les cartes de clubs arrivent en cascade, puis la liste glisse doucement."""
    page = CLUB_PAGE
    if f < CLUBS + 60:
        page = np.empty_like(CLUB_PAGE)
        page[:] = APP_BG
        for k, (top, bottom) in enumerate(CLUB_CARDS):
            e = out_quint((f - (CLUBS - 4 + k * 6)) / 22)
            if e <= 0:
                continue
            a, b = top - 30, min(bottom + 30, CLUB_PAGE.shape[0])
            dy = round((1 - e) * 130)
            band = CLUB_PAGE[a:b]
            if a + dy >= page.shape[0]:
                continue
            n = min(b - a, page.shape[0] - (a + dy))
            page[a + dy:a + dy + n] = cv.addWeighted(band[:n], e, page[a + dy:a + dy + n], 1 - e, 0) if e < 1 else band[:n]
    y0 = club_y0(f)
    m = np.float32([[1, 0, 0], [0, 1, -y0]])
    return cv.warpAffine(page, m, (W, VH), flags=cv.INTER_LINEAR, borderMode=cv.BORDER_REPLICATE)


def club_y0(f):
    return 70 * smooth((f - (CLUBS + 30)) / 215)


AUTO_A, AUTO_B, AUTO_C = (np.ascontiguousarray(auto.rgb(i)[:VH]) for i in (0, 2, 4))
FOUND = AUTO + beat(3)  # « Trouvé ! »
BOOKED = AUTO + beat(5)  # « Prochaine partie »
STATUS_MASK = np.zeros((VH, W), np.float32)
STATUS_MASK[806:850, 84:716] = 1
STATUS_MASK = cv.GaussianBlur(STATUS_MASK, (0, 0), 6)
BOOKED_MASK = np.zeros((VH, W), np.float32)
BOOKED_MASK[481:729, 44:1036] = 1
BOOKED_FRONT = fx.Front.from_mask(BOOKED_MASK, cell=12, jitter=.05, seed=4)
BOOKED_RIM = cv.GaussianBlur(BOOKED_MASK, (0, 0), 3)


def view_auto(f):
    """Trois états réels de l'écran : je guette → trouvé → prochaine partie."""
    if f < FOUND:  # « Je guette… » : la ligne d'état respire, deux fois par mesure
        watch = .5 - .5 * math.cos(2 * math.pi * (f - AUTO) / (BAR / 2))
        return fx.spill(AUTO_A, STATUS_MASK, LIME, radius=40, gain=.75 * watch * clamp((f - AUTO) / 12))
    if f < BOOKED:
        u = (f - FOUND) / 5
        plate = AUTO_B if u >= 1 else cv.addWeighted(AUTO_A, 1 - u, AUTO_B, u, 0)
        glow = (1 - clamp((f - FOUND) / 26)) ** 2
        return fx.spill(plate, STATUS_MASK, LIME, radius=46, gain=1.5 * glow) if glow > .01 else plate
    t = (f - BOOKED) / 16
    plate = BOOKED_FRONT.cut(AUTO_B, AUTO_C, t, softness=.03, width=.05, ink=LIME_PLATE) if t < 1 else AUTO_C
    glow = (1 - clamp((f - BOOKED - 6) / 30)) ** 2 * clamp((f - BOOKED) / 6)
    return fx.spill(plate, BOOKED_RIM, LIME, radius=54, gain=.9 * glow) if glow > .01 else plate


RADAR_TAP = RADAR_T0 + radar.event("tap:proposer")["frame"]


def radar_y0(f):
    return 560 + 190 * out_cubic((f - RADAR_TAP - 2) / 26)


def view_radar(f):
    y0 = round(radar_y0(f))
    return radar.rgb(f - RADAR_T0)[y0:y0 + VH]


def view_create(f):
    return creer.rgb(f - CREATE_T0)[CREATE_Y0:CREATE_Y0 + VH]


CLUB_FRONT = None  # construit à la première utilisation, autour du point touché


def club_front():
    global CLUB_FRONT
    if CLUB_FRONT is None:
        m = np.zeros((VH, W), np.float32)
        cv.circle(m, (540, round(230 - club_y0(CLUB_TAP))), 46, 1, -1)
        CLUB_FRONT = fx.Front.from_mask(m, cell=12, jitter=.07, seed=3)
    return CLUB_FRONT


def view(f):
    """L'écran de l'app visible à l'image f, transitions comprises."""
    if f < AUTO - 15:
        return view_clubs(f)
    if f < AUTO + 3:  # le club touché s'ouvre sur la réservation auto
        t = (f - (AUTO - 15)) / 18
        return club_front().cut(view_clubs(f), view_auto(f), t, softness=.03, width=.045, ink=LIME_PLATE)
    if f < RADAR - 15:
        return view_auto(f)
    if f < RADAR + 3:  # les lignes de l'écran partent, le radar arrive
        t = (f - (RADAR - 15)) / 18
        return fx.bands(np.ascontiguousarray(view_auto(f)), np.ascontiguousarray(view_radar(f)), t,
                        cuts=[250, 450, 760, 950, 1220], order=[.5, .15, 0, .35, .7, 1], lag=.43, blur=26, direction=-1)
    if f < CREATE - 14:
        return view_radar(f)
    if f < CREATE + 3:  # coupe en gros carreaux, centrée sur le terrain qui arrive
        t = (f - (CREATE - 14)) / 17
        return fx.coarse_cut(np.ascontiguousarray(view_radar(f)), np.ascontiguousarray(view_create(f)), t,
                             cell=48, origin=(540, 350), peak=7 / 17)
    return view_create(f)


# ── Titres : une seule ligne, toujours au même endroit ────────────────────────

TITLE_Y = 236
OPEN_LOGO_Y, OPEN_COURT_Y, OPEN_LINE_Y = 500, 640, 1420
TITLES = [
    (CLUBS, "Trouve un club près de toi"),
    (AUTO, "PadelUp guette ton créneau"),
    (RADAR, "Des joueurs autour de toi"),
    (CREATE, "Pose tes amis sur le terrain"),
    (READY, "Ton match est prêt"),
    (END - 9, None),
]


def arrive(base, patch, cx, cy, u, shift=(0, 18), sigma=5):
    """Entrée d'un mot : il arrive net en 11 images, d'un petit décalage flou."""
    if u <= 0:
        return
    centered(base, fx.rack(patch, u, shift=shift, sigma=sigma) if u < 1 else patch, cx, cy, clamp(u * 2.2))


def titles(frame, f):
    if f < CLUBS:  # le nom d'abord, au-dessus du terrain ; une ligne dessous
        leave = clamp((CLUBS - 6 - f) / 7)
        line = text("Ton prochain match commence ici", 54)
        if f < CLUBS - 13:
            arrive(frame, LOGO_SMALL, W / 2, OPEN_LOGO_Y, (f - 3) / 13)
            arrive(frame, line, W / 2, OPEN_LINE_Y, (f - beat(2)) / 11)
        else:
            centered(frame, LOGO_SMALL, W / 2, OPEN_LOGO_Y - (1 - leave) * 14, leave)
            centered(frame, line, W / 2, OPEN_LINE_Y - (1 - leave) * 14, leave)
        return
    for (start, string), (stop, _) in zip(TITLES, TITLES[1:]):
        if start <= f < stop and string:
            patch = text(string, 70)
            if f >= stop - 6:
                leave = (stop - f) / 6
                centered(frame, patch, W / 2, TITLE_Y - (1 - leave) * 12, leave)
            else:
                arrive(frame, patch, W / 2, TITLE_Y, (f - start) / 11)


# ── Le doigt ──────────────────────────────────────────────────────────────────

def taps():
    out = [(CLUB_TAP, 540.0, VT + 230 - club_y0(CLUB_TAP))]
    e = radar.event("tap:proposer")
    out.append((RADAR_TAP, e["x"], VT + e["y"] - 560))
    for e in creer.events:
        if e["what"].startswith("tap:"):
            out.append((CREATE_T0 + e["frame"], e["x"], VT + e["y"] - CREATE_Y0))
    return out


TAPS = taps()
# (image du film, x, y dans l'écran capturé) : où chaque ami apparaît, sur le temps fort puis les deux temps suivants.
LANDINGS = [(DROP, 660, 575), (DROP + beat(2), 450, 406), (READY, 629, 406)]
DRAG = (CREATE_T0 + creer.event("down:tour")["frame"], CREATE_T0 + creer.event("up:tour")["frame"],
        creer.event("down:tour")["x"], creer.event("up:tour")["x"], VT + creer.event("down:tour")["y"] - CREATE_Y0)


def ring(frame, cx, cy, radius, thickness, alpha, fill=0.0):
    r = int(radius + thickness + 6)
    x0, y0 = int(cx) - r, int(cy) - r
    size = 2 * r + 1
    mask = np.zeros((size, size), np.float32)
    c = (cx - x0, cy - y0)
    shift = 4
    pt = (int(round(c[0] * 16)), int(round(c[1] * 16)))
    if fill > 0:
        cv.circle(mask, pt, int(round(radius * 16)), fill, -1, cv.LINE_AA, shift)
    cv.circle(mask, pt, int(round(radius * 16)), 1.0, max(1, int(round(thickness))), cv.LINE_AA, shift)
    layer = np.empty((size, size, 4), np.float32)
    for i in range(3):
        layer[..., i] = LIME[i] * mask * alpha
    layer[..., 3] = 255 * mask * alpha
    over(frame, layer, x0, y0)


def finger(frame, f):
    for at, x, y in TAPS:
        u = (f - at) / 20
        if -5 <= f - at < 0:  # le doigt se pose
            ring(frame, x, y, 30 - 6 * (f - at + 5) / 5, 3, .0, fill=.20 * (f - at + 5) / 5)
        elif 0 <= u < 1:
            e = out_cubic(u)
            ring(frame, x, y, 24 + 62 * e, 5 - 3 * e, (1 - u) ** 1.5 * .9, fill=.22 * (1 - clamp(u * 3)))
    for at, x, y in LANDINGS:
        u = (f - at) / 26
        if 0 <= u < 1:
            e = out_cubic(u)
            cy = VT + y - CREATE_Y0
            ring(frame, x, cy, 40 + 96 * e, 7 - 5 * e, (1 - u) ** 1.6)
            ring(frame, x, cy, 40 + 40 * e, 3, (1 - u) ** 2.4 * .6)
    a, b, x0, x1, y = DRAG
    if a - 6 <= f <= b:
        p = smooth((f - a) / (b - a))
        x = x0 + (x1 - x0) * p
        edge = clamp((W - 70 - x) / 110)  # le doigt s'efface avant le bord : le geste continue hors champ
        if edge > 0:
            ring(frame, x, y, 30, 3, .75 * clamp((f - a + 6) / 6) * edge, fill=.30)


# ── La fin ────────────────────────────────────────────────────────────────────

END_TURN = terrain.event("down:tour")["frame"], terrain.event("up:tour")["frame"]


def end_card(f):
    """Le logo, le terrain plein qui fait un tour complet (retour à l'image d'ouverture), puis les deux lignes."""
    frame = END_STAGE.copy()
    arrive(frame, LOGO_BIG, W / 2, 470, (f - END - 2) / 13, shift=(0, 26), sigma=7)
    a, b = END_TURN
    k = min(a + (f - (END + 10)) * 1.23, b) if f < END + 10 + (b - a) / 1.23 else b + (f - (END + 10) - (b - a) / 1.23)
    enter = out_quint((f - (END + 4)) / 18)
    if enter > 0:
        layer = terrain.rgba(max(a, round(k))).astype(np.float32)
        layer[..., :3] *= layer[..., 3:4] / 255
        over(frame, layer, 0, 640 + (1 - enter) * 120, enter)
    arrive(frame, text("Gratuit sur iPhone et Android", 54), W / 2, 1420, (f - (END + beat(2))) / 11)
    arrive(frame, text("padel-up.io", 46, "SemiBold", LIME), W / 2, 1512, (f - (END + beat(3))) / 11)
    return frame


# ── L'image ───────────────────────────────────────────────────────────────────

def body(f):
    frame = STAGE.copy()
    if f < CLUBS + 12:  # ouverture : le terrain plein, les quatre joueurs tombent dessus
        push = out_cubic((f - (CLUBS - 9)) / 18)
        court = terrain.rgba(f)
        layer = court.astype(np.float32)
        layer[..., :3] *= layer[..., 3:4] / 255
        over(frame, layer, 0, OPEN_COURT_Y - 150 * push, 1 - .85 * push)
    if f >= CLUBS - 9:
        rise = out_quint((f - (CLUBS - 9)) / 20)
        top = round(VT + (H - VT) * (1 - rise))
        v = view(max(f, CLUBS))
        n = H - top
        if n > 0:
            frame[top:H] = v[:n]
            r = CORNER.shape[0]
            m = min(r, n)
            zone = STAGE[top:top + m].astype(np.float32)
            a = CORNER[:m, :, None]
            frame[top:top + m] = np.rint(v[:m] * a + zone * (1 - a)).astype(np.uint8)
            over(frame, EDGE[:min(EDGE.shape[0], n)], 0, top)
    titles(frame, f)
    finger(frame, f)
    return frame


END_IN = END - 8


def scene(t, frame):
    f = int(frame)
    if f < END_IN:
        return body(f)
    if f >= END_IN + 17:
        return end_card(f)
    # Le terrain qui tourne encore laisse la place au logo : colonnes qui partent vers le haut et le bas.
    u = (f - END_IN) / 17
    return fx.bands(body(f), end_card(f), u, cuts=[216, 432, 648, 864], order=[.2, .6, 0, .8, .4], lag=.4,
                    blur=30, direction=[1, -1, 1, -1, 1], axis="y")


# ── Le son ────────────────────────────────────────────────────────────────────

MUSIC = str(ROOT / "audio/so-good.mp3")
SRC_BAR = 0.0091 + 36 * 60 / 110  # mesure 9 du morceau : le film commence sur son premier coup
SRC_LAST = 0.0091 + 228 * 60 / 110  # dernière mesure du morceau, pour finir avec lui


def cues():
    fxdir = str(ROOT / "audio/fx")
    c = []

    def cue(name, frame, hit_ms, db, action, length=1.2, pan=0.0, speed=1.0):
        c.append(st.Cue(f"{fxdir}/{name}.wav", frame, hit_ms, 0, length, db, action, pan=pan, speed=speed))

    cue("whoosh", CLUBS - 2, 170, -17, "La fenêtre de l'app monte")
    for at, x, _ in TAPS:
        cue("tick", at, 2, -15, "Le doigt touche l'écran", .2, pan=round((x - 540) / 540 * .4, 2))
    cue("whoosh", AUTO - 6, 170, -19, "Le club s'ouvre sur la réservation auto", speed=1.15)
    cue("ping", FOUND, 4, -13, "Trouvé ! 1 créneau libre")
    cue("chime", BOOKED, 4, -12, "Prochaine partie")
    cue("whoosh", RADAR - 6, 170, -18, "Le radar arrive", speed=.95)
    cue("whoosh", CREATE - 6, 170, -19, "Créer un match", speed=1.1)
    for k, (at, x, _) in enumerate(LANDINGS):
        cue("pop", at, 6, -9, "Un ami tombe sur le terrain", .5, pan=round((x - 540) / 540 * .4, 2), speed=(1.0, 1.19, 1.5)[k])
    cue("whoosh", END - 5, 170, -16, "Le logo", speed=.85)
    return c


def master(picture, output):
    bed = st.music_cut(MUSIC, [(0, SRC_BAR), (END, SRC_LAST)], seconds=SECONDS, fps=FPS)
    st.finish(picture, output, SECONDS, FPS, bed=bed, cues=cues(), fade=.9, log=str(Path(output).with_suffix(".cues.json")))


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "still":
        cv.imwrite(sys.argv[3], cv.cvtColor(scene(int(sys.argv[2]) / FPS, int(sys.argv[2])), cv.COLOR_RGB2BGR))
    elif cmd == "proof":
        a, b = int(sys.argv[2]), int(sys.argv[3])
        st.render(scene, sys.argv[4], SECONDS, width=W, height=H, fps=FPS, start=a, stop=b, samples=1, crf=18)
    elif cmd == "picture":
        st.render(scene, sys.argv[2], SECONDS, width=W, height=H, fps=FPS, samples=1, crf=15,
                  cuts=[CLUBS, AUTO, RADAR, CREATE, END])
    elif cmd == "master":
        master(sys.argv[2], sys.argv[3])
