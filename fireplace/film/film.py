#!/usr/bin/env python3
"""FIREPLACE, le film : monte les images tournées par shots.js, pose le texte et la bande-son.

    python film.py picture <plans> <image.mp4> [--app <autre dossier pour le plan de l'app>] [--from s] [--to s]
    python film.py sound   <image.mp4> <film.mp4> <musique.mp3> <claquements.mp3> <dossier de travail>

Le film n'a qu'une règle : la charnière. En haut de l'écran plié il y a le mur et le feu, en bas le sol et le tapis ;
la caméra passe de l'un à l'autre en traversant le pli, et le film s'ouvre et se referme sur le Duo lui-même.

Le montage, le rendu et le mixage passent par les outils de Cinetic Studio (github.com/Leonxlnx/cinetic, licence
MIT) : stage.py pour l'exposition, le rendu et le mixage, fx.py pour l'ouverture le long du pli, kinetic.py et
lettering.py pour le texte. La variable CINETIC dit où le dépôt est cloné.
"""
import json
import math
import os
import subprocess
import sys
from functools import lru_cache
from pathlib import Path

import cv2 as cv
import numpy as np
import skia as sk

HERE = Path(__file__).resolve().parent
CINETIC = Path(os.environ.get("CINETIC", "/home/user/leonxlnx/cinetic")) / "skills" / "cinetic-studio" / "scripts"
sys.path.insert(0, str(CINETIC))
import fx  # noqa: E402
import kinetic as kt  # noqa: E402
import lettering as lt  # noqa: E402
import stage as st  # noqa: E402

T = json.loads((HERE / "timeline.json").read_text())
W, H, FPS = 1920, 1080, T["fps"]
SECONDS = T["seconds"]
TALL = 2728                      # l'écran entier de l'app, à la largeur du film
HINGE = TALL // 2                # la charnière, dans cette image
DENSITY = W / T["screen"]["width"]
FACE = str(HERE / "fonts" / "InstrumentSans-Variable.ttf")
INK = 0xFFF4E4                   # un blanc chaud, celui de la lueur du feu
PLACE = 0.865                    # l'endroit où l'on lit, toujours le même

# Dans le plan d'ouverture, l'écran dressé du Duo une fois ouvert (mesuré sur l'image 180).
SCREEN = (621.0, 60.0, 1299.0, 552.0)

PLATES = {}


def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def smooth(u):
    u = clamp(u)
    return u * u * (3 - 2 * u)


def smoother(u):
    u = clamp(u)
    return u * u * u * (u * (6 * u - 15) + 10)


def along(keys, t, ease=smoother):
    if t <= keys[0][0]:
        return keys[0][1]
    for a, b in zip(keys, keys[1:]):
        if t <= b[0]:
            return a[1] + (b[1] - a[1]) * ease((t - a[0]) / (b[0] - a[0]))
    return keys[-1][1]


@lru_cache(maxsize=8)
def plate(name, k):
    im = cv.imread(str(PLATES[name] / f"{k:04d}.jpg"))
    if im is None:
        raise FileNotFoundError(f"{PLATES[name]}/{k:04d}.jpg")
    im = cv.cvtColor(im, cv.COLOR_BGR2RGB)
    want = (W, TALL) if name == "app" else (W, H)
    if (im.shape[1], im.shape[0]) != want:
        im = cv.resize(im, want, interpolation=cv.INTER_CUBIC)
    return im


def app_frame(t):
    n = round((T["app"]["to"] - T["app"]["from"]) * FPS)
    return plate("app", int(clamp(round((t - T["app"]["from"]) * FPS), 0, n - 1)))


def duo_frame(name, t):
    d = T["duo"][name]
    n = round((d["to"] - d["from"]) * FPS)
    return plate(name, int(clamp(round((t - d["from"]) * FPS), 0, n - 1)))


def view(im, offset):
    """La fenêtre du film dans l'écran de l'app : `offset` est son bord haut, en pixels, fractions comprises."""
    offset = clamp(offset, 0, TALL - H)
    i = int(math.floor(offset))
    f = offset - i
    if f < 1e-3 or i + 1 + H > TALL:
        return np.ascontiguousarray(im[i:i + H])
    a = im[i:i + H].astype(np.float32)
    b = im[i + 1:i + 1 + H].astype(np.float32)
    return np.rint(a * (1 - f) + b * f).astype(np.uint8)


def camera(t):
    return along(T["camera"], t)


# ---------------------------------------------------------------------------------------------------------------
# L'entrée : on entre dans l'écran dressé du Duo jusqu'à ce que le mur remplisse l'image.

def through(t):
    a, b = T["through"]["from"], T["through"]["to"]
    u = clamp((t - a) / (b - a))
    start = T["camera"][0][1]
    cw = SCREEN[2] - SCREEN[0]
    ch = cw * H / W
    cy = SCREEN[1] + (SCREEN[3] - SCREEN[1]) * ((start + H / 2) / HINGE)
    c0 = (SCREEN[0], cy - ch / 2)
    full = W / cw
    p = (c0[0] * full / (full - 1), c0[1] * full / (full - 1))     # le point qui ne bouge pas
    s = full ** smoother(u)
    m = np.float32([[s, 0, p[0] * (1 - s)], [0, s, p[1] * (1 - s)]])
    out = cv.warpAffine(duo_frame("open", t), m, (W, H), flags=cv.INTER_CUBIC, borderMode=cv.BORDER_REPLICATE)
    mix = smooth((u - 0.18) / 0.42)
    if mix <= 0:
        return out
    # Le vrai mur de l'app prend la place de celui que montre le petit écran, puis grandit avec lui.
    k = s / full
    x0, y0 = p[0] + (c0[0] - p[0]) * s, p[1] + (c0[1] - p[1]) * s
    w, h = max(2, round(W * k)), max(2, round(H * k))
    wall = cv.resize(view(app_frame(t), start), (w, h), interpolation=cv.INTER_AREA if k < 1 else cv.INTER_LINEAR)
    xa, ya = int(round(x0)), int(round(y0))
    xb, yb = min(W, xa + w), min(H, ya + h)
    xa2, ya2 = max(0, xa), max(0, ya)
    if xb <= xa2 or yb <= ya2:
        return out
    piece = wall[ya2 - ya:yb - ya, xa2 - xa:xb - xa].astype(np.float32)
    # Un bord doux, sauf là où le mur touche déjà le bord de l'image.
    soft = max(2.0, 7.0 * (1 - u))
    yy = np.arange(ya2, yb, dtype=np.float32)[:, None]
    xx = np.arange(xa2, xb, dtype=np.float32)[None, :]
    edge = np.minimum(np.minimum(xx - x0, x0 + w - xx), np.minimum(yy - y0, y0 + h - yy))
    alpha = (np.clip(edge / soft, 0, 1) * mix)[..., None]
    if u > 0.999:
        alpha[:] = 1.0
    under = out[ya2:yb, xa2:xb].astype(np.float32)
    out[ya2:yb, xa2:xb] = np.rint(under + (piece - under) * alpha).astype(np.uint8)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Le texte : une seule ligne, au même endroit, qui arrive mot par mot.

def line(text, groups, size, y, weight):
    run = kt.title(FACE, text, size=size, center=(0.5, y), tracking=-0.004, axes={"wght": weight})
    return kt.Phrase(run, groups)


LINES = [(spec, line(spec["text"], spec["groups"], 84, PLACE, 500)) for spec in T["lines"]]
END_TITLE = line(T["end"]["title"], [T["end"]["title"]], 92, 0.790, 500)
END_SUB = line(T["end"]["sub"], [T["end"]["sub"]], 50, 0.885, 400)

SURFACE = sk.Surface(W, H)
# Dans quel ordre la surface range ses couleurs : on y peint du rouge et on regarde où il est.
SURFACE.getCanvas().clear(0xFFFF0000)
ORDER = (0, 1, 2) if SURFACE.makeImageSnapshot().tobytes()[0] == 255 else (2, 1, 0)


def argb(alpha, rgb=INK):
    return (int(round(255 * clamp(alpha))) << 24) | rgb


def draw_phrase(canvas, phrase, t, starts, alpha, *, half=2.8, rise=18, rgb=INK):
    for group in phrase.read(t * FPS, [s * FPS for s in starts], half=half, offset=(0, rise)):
        shown = 1 - group.remaining
        shade = sk.Paint(AntiAlias=True, Color=argb(0.55 * alpha * shown, 0x000000))
        shade.setMaskFilter(sk.MaskFilter.MakeBlur(sk.kNormal_BlurStyle, 9))
        canvas.save()
        canvas.translate(group.dx, group.dy + 3)
        canvas.drawPath(group.ink.path, shade)
        canvas.restore()
        group.draw(canvas, argb(alpha, rgb), start_color=argb(0, rgb))


def finger(t):
    """Le doigt, quand il touche l'écran : (x, y dans l'écran de l'app, présence de 0 à 1)."""
    for f in T["fingers"]:
        a, b = f["path"][0][0], f["path"][-1][0]
        if a - 0.02 <= t <= b + 0.16:
            keys_x = [(p[0], p[1]) for p in f["path"]]
            keys_y = [(p[0], p[2]) for p in f["path"]]
            there = smooth((t - a + 0.02) / 0.08) * (1 - smooth((t - b) / 0.16))
            return along(keys_x, t, smooth), along(keys_y, t, smooth), there
    return None


def overlay(frame, t, offset, zoom=1.0):
    """Le doigt, le voile sous le texte et le texte, par-dessus l'image."""
    canvas = SURFACE.getCanvas()
    canvas.clear(0x00000000)
    veil, drawn = 0.0, False
    touch = finger(t)
    if touch and offset is not None and touch[2] > 0:
        x, y, there = touch
        cx, cy = x * DENSITY, y * DENSITY - offset
        cx, cy = PUSH_AT[0] + (cx - PUSH_AT[0]) * zoom, PUSH_AT[1] + (cy - PUSH_AT[1]) * zoom
        r = 30 + 10 * (1 - there)
        canvas.drawCircle(cx, cy, r, sk.Paint(AntiAlias=True, Color=argb(0.26 * there, 0xFFFFFF)))
        ring = sk.Paint(AntiAlias=True, Color=argb(0.70 * there, 0xFFFFFF), Style=sk.Paint.kStroke_Style, StrokeWidth=3)
        canvas.drawCircle(cx, cy, r, ring)
        drawn = True
    for spec, phrase in LINES:
        first, out = spec["at"][0], spec["out"]
        if first - 0.25 <= t <= out + 0.30:
            alpha = 1 - smooth((t - out) / 0.24)
            veil = max(veil, smooth((t - first + 0.25) / 0.35) * (1 - smooth((t - out) / 0.30)))
            if t >= first:
                draw_phrase(canvas, phrase, t, spec["at"], alpha)
                drawn = True
    e = T["end"]
    if t >= e["titleAt"] - 0.3:
        veil = max(veil, 0.7 * smooth((t - e["titleAt"] + 0.3) / 0.5))
        if t >= e["titleAt"]:
            draw_phrase(canvas, END_TITLE, t, [e["titleAt"]], 1.0, half=3.4, rise=24)
            drawn = True
        if t >= e["subAt"]:
            draw_phrase(canvas, END_SUB, t, [e["subAt"]], 0.86, half=3.4, rise=16, rgb=0xF1D9B8)
    out_frame = frame
    if veil > 0:
        rows = np.linspace(0, 1, H, dtype=np.float32)
        fall = 1 - 0.66 * veil * np.clip((rows - 0.60) / 0.34, 0, 1) ** 1.5
        out_frame = np.rint(frame.astype(np.float32) * fall[:, None, None]).astype(np.uint8)
    if not drawn:
        return np.ascontiguousarray(out_frame)
    px = np.frombuffer(SURFACE.makeImageSnapshot().tobytes(), dtype=np.uint8).reshape(H, W, 4)
    rgb = px[..., list(ORDER)].astype(np.float32)
    a = px[..., 3:4].astype(np.float32) / 255
    return np.rint(out_frame.astype(np.float32) * (1 - a) + rgb).clip(0, 255).astype(np.uint8)


# ---------------------------------------------------------------------------------------------------------------

PUSH_AT = (1100.0, 500.0)        # le point que la caméra vise quand elle avance sur le tapis


def push(t):
    return along(T["push"], t, lambda u: clamp(u))


def scene(t, i=0):
    offset, zoom = None, 1.0
    if t < T["through"]["from"]:
        frame = duo_frame("open", t)
    elif t < T["through"]["to"]:
        frame = through(t)
    elif t < T["split"]["from"]:
        offset = camera(t)
        frame = view(app_frame(t), offset)
        zoom = push(t)
        if zoom > 1.0005:
            # Sur le tapis, où presque rien ne bouge, la caméra avance très lentement vers celui qui dort.
            m = np.float32([[zoom, 0, PUSH_AT[0] * (1 - zoom)], [0, zoom, PUSH_AT[1] * (1 - zoom)]])
            frame = cv.warpAffine(frame, m, (W, H), flags=cv.INTER_CUBIC, borderMode=cv.BORDER_REPLICATE)
    elif t < T["split"]["to"]:
        # La sortie : l'image s'ouvre le long de la charnière, le mur vers le haut, le sol vers le bas.
        offset = camera(t)
        u = (t - T["split"]["from"]) / (T["split"]["to"] - T["split"]["from"])
        pivot = clamp((HINGE - offset) / H, 0.08, 0.92)
        frame = fx.split(view(app_frame(t), offset), np.ascontiguousarray(duo_frame("end", t)), smooth(u),
                         axis="y", pivot=pivot, bend=0.20, roll=0.50)
        offset = None
    else:
        frame = duo_frame("end", t)
    return overlay(frame, t, offset, zoom)


MOVING = [tuple(x) for x in T["travels"]] + [(T["through"]["from"], T["through"]["to"]),
                                             (T["split"]["from"], T["split"]["to"])]


def samples(t):
    return 8 if any(a - 1 / FPS <= t <= b + 1 / FPS for a, b in MOVING) else 1


def picture(args):
    plates, out = Path(args[0]).resolve(), Path(args[1]).resolve()
    for name in ("app", "open", "end"):
        PLATES[name] = plates / name
    start, stop = 0, None
    rest = args[2:]
    while rest:
        key, value, rest = rest[0], rest[1], rest[2:]
        if key == "--app":
            PLATES["app"] = Path(value).resolve()
        elif key == "--from":
            start = round(float(value) * FPS)
        elif key == "--to":
            stop = min(round(float(value) * FPS), round(SECONDS * FPS))
    if out.exists():
        out.unlink()
    st.render(scene, str(out), SECONDS, width=W, height=H, fps=FPS, samples=samples, crf=14, start=start, stop=stop)
    print("image :", out)


# ---------------------------------------------------------------------------------------------------------------
# Le son : la musique, le feu de l'app, le ronron de l'app, de vrais claquements de doigts.

RATE = 48000


def decode(path, start=0.0, length=None):
    cmd = ["ffmpeg", "-v", "error", "-ss", str(start)] + (["-t", str(length)] if length else []) + \
          ["-i", str(path), "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"]
    return np.frombuffer(subprocess.run(cmd, capture_output=True, check=True).stdout, dtype=np.float32).copy()


def write(path, mono):
    import wave
    data = np.clip(mono, -1, 1)
    with wave.open(str(path), "wb") as f:
        f.setnchannels(2)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((np.repeat(data[:, None], 2, axis=1) * 32767).astype("<i2").tobytes())


def envelope(keys, seconds):
    t = np.arange(round(seconds * RATE)) / RATE
    return np.interp(t, [k[0] for k in keys], [k[1] for k in keys]).astype(np.float32)


def level(x):
    return 20 * math.log10(float(np.sqrt(np.mean(x ** 2))) + 1e-9), 20 * math.log10(float(np.abs(x).max()) + 1e-9)


def band(noise, low, high):
    spec = np.fft.rfft(noise)
    f = np.fft.rfftfreq(len(noise), 1 / RATE)
    spec *= np.clip((f - low) / (low * 0.5), 0, 1) * np.clip((high * 1.5 - f) / (high * 0.5), 0, 1)
    return np.fft.irfft(spec, len(noise)).astype(np.float32)


def sound(args):
    silent, out, music, snaps, work = [Path(a).resolve() for a in args[:5]]
    work.mkdir(parents=True, exist_ok=True)
    sounds = HERE.parent / "Fireplace" / "Sounds"
    rng = np.random.default_rng(7)
    frame = lambda s: int(round(s * FPS))
    cues = []

    def cue(name, mono, at, rms=None, peak=None, tail=0.03, hit=0.0):
        """Pose un son à l'instant `at` ; son niveau est donné en moyenne (rms) ou en crête (peak), en dB."""
        path = work / (name + ".wav")
        write(path, mono)
        r, p = level(mono)
        db = peak if peak is not None else rms + (p - r)
        cues.append(st.Cue(str(path), frame(at), hit * 1000.0, 0.0, len(mono) / RATE - 0.001, min(db, -1.5), name, tail=tail))

    # Le feu : celui de l'app, qui suit ce que l'image montre. Il prend à l'ouverture, tombe aux deux
    # claquements, reprend au troisième.
    fire = decode(sounds / "fire.wav", 0, SECONDS)
    out_at = next(c[0] for c in T["calls"] if c[1] == "setOut" and c[2])
    lit_at = next(c[0] for c in T["calls"] if c[1] == "setOut" and not c[2])
    fire *= envelope([(0, 0), (0.5, 0), (1.9, 1), (out_at, 1), (out_at + 0.8, 0.22), (out_at + 1.8, 0.05), (lit_at, 0.05),
                      (lit_at + 0.45, 0.3), (lit_at + 0.9, 0.4), (lit_at + 1.85, 1), (SECONDS, 1)], SECONDS)
    cue("feu", fire, 0.0, rms=-28.5, tail=0.6)
    for name, at, peak in (("crackle3", 1.16, -15.0), ("crackle1", T["fingers"][0]["path"][-1][0], -9.0), ("crackle2", lit_at + 0.9, -9.0)):
        x = decode(sounds / (name + ".wav"))
        hit = int(np.abs(x).argmax())
        lead = min(hit, int(0.05 * RATE))
        cue("etincelles-" + name, x[hit - lead:], at, peak=peak, tail=0.25, hit=lead / RATE)
    # Le ronron : celui de l'app, le temps de la caresse.
    purr = decode(sounds / "purr.wav")
    purr *= envelope([(0, 0), (0.3, 1), (len(purr) / RATE - 0.7, 1), (len(purr) / RATE, 0)], len(purr) / RATE)[:len(purr)]
    cue("ronron", purr, T["fingers"][1]["path"][0][0] + 0.05, rms=-25.0, tail=0.3)
    # Le tapis : un froissement qui suit la vitesse du doigt.
    drag = T["fingers"][2]["path"]
    n = round((drag[-1][0] - drag[0][0] + 0.3) * RATE)
    tt = drag[0][0] + np.arange(n) / RATE
    xs = np.array([along([(p[0], p[1]) for p in drag], float(v), smooth) for v in tt[::480]])
    speed = np.abs(np.gradient(xs))
    speed = np.interp(np.arange(n), np.arange(len(speed)) * 480, speed / (speed.max() + 1e-9)).astype(np.float32)
    grain = np.maximum(0, band(rng.standard_normal(n).astype(np.float32), 30, 140)) ** 0.5
    rustle = band(rng.standard_normal(n).astype(np.float32), 900, 5200) * speed ** 0.8 * (0.55 + 0.45 * grain / (grain.max() + 1e-9))
    cue("tapis", rustle, drag[0][0], rms=-34.0, tail=0.2)
    # Les deux passages : un souffle léger.
    for name, (a, b) in (("entree", (T["through"]["from"], T["through"]["to"])), ("sortie", (T["split"]["from"], T["split"]["to"]))):
        n = round((b - a + 0.5) * RATE)
        swell = np.sin(np.linspace(0, math.pi, n)).astype(np.float32) ** 2.2
        cue("souffle-" + name, band(rng.standard_normal(n).astype(np.float32), 180, 1500) * swell, a - 0.12, rms=-36.0, tail=0.2)
    # Les claquements de doigts : un vrai enregistrement, trois claquements différents.
    whole = decode(snaps)
    for k, (at, near) in enumerate(zip(T["snaps"], (1.13, 2.29, 3.37))):
        a = int((near - 0.08) * RATE)
        hit = a + int(np.abs(whole[a:a + int(0.2 * RATE)]).argmax())
        lead = int(0.02 * RATE)
        snap = whole[hit - lead:hit + int(0.42 * RATE)].copy()
        cue(f"claquement-{k + 1}", snap, at, peak=-8.0, tail=0.2, hit=lead / RATE)
    ducks = [(frame(s), 0.04, 0.45, 3.0) for s in T["snaps"]] + [(frame(T["fingers"][1]["path"][0][0] + 0.6), 0.5, 2.2, 2.5)]
    for path in (out, work / "cues.json"):
        if path.exists():
            path.unlink()
    st.finish(str(silent), str(out), SECONDS, FPS, (str(music), T["music"]["start"]), cues, ducks, fade=0.9,
              lufs=-14.5, log=str(work / "cues.json"))
    print("film :", out)


if __name__ == "__main__":
    {"picture": picture, "sound": sound}[sys.argv[1]](sys.argv[2:])
