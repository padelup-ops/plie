"""LUCARNE : le montage de la vidéo de présentation, à partir des rushes du simulateur et de leur journal.

Les rushes viennent du workflow « Lucarne - film » (branche ci-lucarne-film) : pour chaque prise, la vidéo (60 images/s),
l'heure du début de l'enregistrement (.debut) et le journal de l'app (.log : gestes du robot et faits de jeu, avec l'heure).

python3 promo_edit.py <rushes> resume              -> les faits de jeu de chaque prise, à l'heure de la vidéo
python3 promo_edit.py <rushes> montage <langue> <dossier de la page>
    -> edl-<langue>.json (quelle image de quel rush à chaque image de la vidéo, les gestes à montrer, les buts),
       bruitages-<langue>.json (les sons du jeu posés sur l'image), et les images des rushes dans clips/
"""
import json
import math
import os
import re
import subprocess
import sys

FPS_OUT = 30
FPS_IN = 60
DURATION = 32.0
# Décalage entre l'heure notée au début de l'enregistrement et la première image (vérifié à l'image).
SYNC = 0.0

LINE = re.compile(r"^(\d+\.\d+) (act|ev) (.*?) t=([\d.]+) x=([-\d.]+) y=([-\d.]+) h=([-\d.]+) state=(\d+) level=(\d+) points=(\d+) gauge=([\d.]+)(?: tick=(\d+))?")
FRAME = re.compile(r"^\d+\.\d+ frame (\d+) tick (\d+)")


_SYNC = {}


def sync(rushes, name, kickoffs):
    """Le décalage entre le journal et l'image : à chaque engagement, le ballon revient d'un coup au centre (la plus
    grosse différence entre deux images). On le cherche autour de chaque engagement noté, et on garde la médiane."""
    if name in _SYNC:
        return _SYNC[name]
    import numpy as np
    path = os.path.join(rushes, name + ".mp4")
    w, h = 72, 156
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf", f"scale={w}:{h},format=gray", "-f", "rawvideo", "-"],
                         capture_output=True).stdout
    frames = np.frombuffer(raw, dtype=np.uint8).reshape(-1, h, w).astype(np.int16)
    diff = np.abs(np.diff(frames, axis=0)).mean(axis=(1, 2))
    # Les vraies coupes : le ballon et la caméra qui reviennent au centre d'un coup (les entrées dans la surface
    # font aussi des coupes, moins nettes). On cherche le décalage qui pose le plus d'engagements sur une coupe.
    idx = np.where(diff >= 20)[0]
    cuts = []
    for i in idx:
        t = (i + 1) / FPS_IN
        if not cuts or t - cuts[-1] > 0.3:
            cuts.append(t)
    cuts = np.array(cuts)
    best = (-1, 0.0, 0.0)
    if len(cuts):
        for off in np.arange(-8, 8, 0.005):
            err = [np.min(np.abs(cuts - (v + off))) for v in kickoffs if v + off < len(diff) / FPS_IN - 0.2]
            hit = [e for e in err if e < 0.07]
            score = (len(hit), -sum(hit))
            if score > best[:2]:
                best = (score[0], score[1], float(off))
    off = best[2] if best[0] > 0 else 0.55
    found = [(0.0, off)]
    _SYNC[name] = found
    print(f"  {name} : décalage {off:+.3f} s ({best[0]} engagements sur {len(kickoffs)} retrouvés)", file=sys.stderr)
    return found


_CODES = {}
_GEOM = {}


def geometry(rushes, name):
    """La place du code-barres dans les images d'une prise : (largeur de l'écran en points, décalage vertical, écart des cases)."""
    if name not in _GEOM:
        codes(rushes, name)
        g = os.path.join(rushes, name + ".geom.json")
        _GEOM[name] = tuple(json.load(open(g))) if os.path.exists(g) else (440, 0, 0)
    return _GEOM[name]


def codes(rushes, name):
    """Rushes tournés avec l'horloge de film (-shotClock YES) : chaque image porte son numéro F en code-barres
    (voir FilmCode dans Pitch.swift). Rend {F: rang de l'image dans le fichier}, ou None si la prise n'en a pas.
    Le numéro F vaut exactement F/60 s de jeu : les rushes remis dans l'ordre des numéros sont parfaitement fluides."""
    if name in _CODES:
        return _CODES[name]
    cache = os.path.join(rushes, name + ".codes.json")
    if os.path.exists(cache):
        _CODES[name] = {int(k): v for k, v in json.load(open(cache)).items()} or None
        return _CODES[name]
    import numpy as np
    path = os.path.join(rushes, name + ".mp4")
    w, h = [int(x) for x in subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=width,height",
                                             "-of", "csv=p=0", path], capture_output=True, text=True).stdout.strip().split(",")]
    # La largeur de l'écran en points dépend du simulateur (iPhone 11 Pro Max : 414, iPhone 17 Pro Max : 440...)
    candidates = (1024, 1032) if w / h > 0.6 else (414, 428, 430, 440)
    band_h = 70
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf", f"crop={w}:{band_h}:0:0,format=gray", "-fps_mode", "passthrough",
                          "-f", "rawvideo", "-"], capture_output=True).stdout
    band = np.frombuffer(raw, dtype=np.uint8).reshape(-1, band_h, w)
    del raw

    def read(f, pts, dy, dc):
        scale = w / pts
        cell = max(4, round(pts / 110)) * scale + dc
        y = int(round(21 * scale)) + dy
        if y < 1 or y > band_h - 2:
            return None
        vals = []
        for k in range(18):
            x = int(round(w / 2 + (k - 8.5) * cell))
            vals.append(float(band[f, y - 1:y + 2, x - 1:x + 2].mean()))
        lo, hi = min(vals), max(vals)
        # Seuil adaptatif : sur l'iPad, la barre du score passe en transparence par-dessus le code
        if hi - lo < 30:
            return None
        cut = (lo + hi) / 2
        out = [1 if v > cut else 0 for v in vals]
        n = sum(b << i for i, b in enumerate(out[:16]))
        ones = bin(n).count("1")
        # La marge noire, juste avant la première case
        margin = float(band[f, y - 1:y + 2, int(round(w / 2 - 9 * cell - scale))].mean())
        ok = out[16] == (ones & 1) and out[17] == ((ones >> 1) & 1) and margin < lo + 0.35 * (hi - lo)
        return n if ok else None

    # Le bon réglage (largeur en points, hauteur exacte, pas des cases) : celui qui lit le plus de numéros valides
    sample = range(0, len(band), max(1, len(band) // 60))
    best = max(((pts, dy, dc) for pts in candidates for dy in range(-4, 5) for dc in (-0.3, 0, 0.3)),
               key=lambda p: sum(1 for f in sample if read(f, *p) not in (None, 0)))
    _GEOM[name] = best
    json.dump(best, open(os.path.join(rushes, name + ".geom.json"), "w"))
    nums = [read(f, *best) for f in range(len(band))]
    # La dernière suite croissante (la scène 3D peut être recréée au lancement : les numéros repartent de 1)
    runs, cur, last = [], [], -1
    for i, n in enumerate(nums):
        if n is None:
            continue
        if n < last - 3:
            runs.append(cur)
            cur = []
        cur.append((n, i))
        last = n
    runs.append(cur)
    run = max(runs, key=len)
    mapping = {}
    for n, i in run:
        mapping.setdefault(n, i)
    # Les images sans numéro lisible (pendant la visée, les bandes noires du cinéma couvrent le code) : leur numéro se
    # déduit de leur place entre deux images lues
    for (n0, i0), (n1, i1) in zip(run, run[1:]):
        if n1 > n0 + 1 and i1 > i0 + 1:
            for m in range(n0 + 1, n1):
                mapping.setdefault(m, int(round(i0 + (m - n0) * (i1 - i0) / (n1 - n0))))
    json.dump(mapping, open(cache, "w"))
    _CODES[name] = mapping or None
    lost = (max(mapping) - min(mapping) + 1 - len(mapping)) if mapping else 0
    print(f"  {name} : {len(mapping)} images numérotées ({min(mapping) if mapping else 0} à {max(mapping) if mapping else 0}), "
          f"{lost} manquantes, réglage {best}", file=sys.stderr)
    return _CODES[name]


def take(rushes, name):
    """Les faits de jeu d'une prise : (temps vidéo, genre, détail, état de la partie)."""
    base = os.path.join(rushes, name)
    debut = float(open(base + ".debut").read().strip())
    out = []
    if not os.path.exists(base + ".log"):
        return out
    for line in open(base + ".log", errors="replace"):
        m = LINE.match(line.strip())
        if not m:
            continue
        wall, kind, what = float(m.group(1)), m.group(2), m.group(3)
        state = dict(t=float(m.group(4)), x=float(m.group(5)), y=float(m.group(6)), h=float(m.group(7)), state=int(m.group(8)),
                     level=int(m.group(9)), points=int(m.group(10)), gauge=float(m.group(11)))
        out.append(dict(v=round(wall - debut, 3), kind=kind, what=what, tick=int(m.group(12)) if m.group(12) else None, **state))
    pairs = [(int(m.group(1)), int(m.group(2))) for m in (FRAME.match(l) for l in open(base + ".log", errors="replace")) if m]
    if pairs and os.path.exists(base + ".mp4") and codes(rushes, name):
        # Horloge de film : l'image F montre le pas de jeu T = F - décalage (noté toutes les 30 images)
        pairs.sort(key=lambda p: p[1])
        for e in out:
            # Le décalage noté juste avant ce pas de jeu (il change quand le jeu s'arrête, après la sortie du ballon)
            before = [f - t for f, t in pairs if t <= e["tick"]]
            off = before[-1] if before else pairs[0][0] - pairs[0][1]
            e["v"] = round((e["tick"] + off) / FPS_IN, 4)
        return out
    kick = [e["v"] for e in out if e["kind"] == "ev" and e["what"] == "kickoff"]
    if kick and os.path.exists(base + ".mp4"):
        offs = sync(rushes, name, kick)
        for e in out:
            # Le décalage du dernier engagement avant ce fait de jeu (ou du premier)
            off = offs[0][1]
            for v, x in offs:
                if v <= e["v"] + 0.01:
                    off = x
            e["v"] = round(e["v"] + off, 3)
    return out


def short(e):
    w = e["what"]
    tr = re.match(r"trick\((?:\w+\.)*(\w+), (\d+)\)", w)
    if tr:
        return f"trick:{tr.group(1)}+{tr.group(2)}"
    sw = re.match(r"swipe\(dx: ([-\d.e]+), dy: ([-\d.e]+), power: ([\d.]+)\)", w)
    if sw:
        return f"swipe({float(sw.group(1)):+.2f},{float(sw.group(2)):+.2f},{float(sw.group(3)):.2f})"
    sh = re.match(r"shoot\(angle: ([-\d.e]+), power: ([\d.]+)\)", w)
    if sh:
        return f"shoot({float(sh.group(1)):+.3f},{float(sh.group(2)):.2f})"
    nu = re.match(r"nudge\(dx: ([-\d.e]+), dy: ([-\d.e]+)\)", w)
    if nu:
        return f"nudge({float(nu.group(1)):+.2f})"
    return w


def resume(rushes):
    names = sorted({f[:-6] for f in os.listdir(rushes) if f.endswith(".debut")})
    for n in names:
        ev = take(rushes, n)
        print(f"\n===== {n} : {len(ev)} lignes")
        for e in ev:
            s = short(e)
            if s in ("swoosh",) or s.startswith("swipe") and False:
                continue
            if e["kind"] == "act" and s.startswith("swipe"):
                continue
            if s in ("land", "slide", "dive", "thrown", "swipe"):
                continue
            print(f"  {e['v']:7.2f}s  {e['kind']:3} {s:28} t={e['t']:6.2f} y={e['y']:5.1f} x={e['x']:+5.1f} niv={e['level']} pts={e['points']} jauge={e['gauge']:.2f}")


def find(ev, what, n=0, after=-1e9, before=1e9, kind=None):
    """Le n-ième fait de jeu dont le libellé commence par `what` (entre `after` et `before`, en temps vidéo)."""
    hits = [e for e in ev if short(e).startswith(what) and after <= e["v"] < before and (kind is None or e["kind"] == kind)]
    if n >= len(hits) or -n > len(hits):
        raise LookupError(f"{what} n°{n} introuvable entre {after} et {before}")
    return hits[n]


_STILL = {}


def stalls(rushes, name, intentional=()):
    """Les moments où l'image ne bouge plus du tout (le simulateur qui hoquette), hors des moments voulus
    (le jeu figé dans la surface, `intentional`). Rend [(début, fin), ...] en temps vidéo."""
    if name not in _STILL:
        import numpy as np
        w, h = 72, (96 if "ipad" in name else 156)
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(rushes, name + ".mp4"), "-vf", f"scale={w}:{h},format=gray",
                              "-f", "rawvideo", "-"], capture_output=True).stdout
        f = np.frombuffer(raw, dtype=np.uint8).reshape(-1, h, w).astype(np.int16)
        d = np.abs(np.diff(f, axis=0)).mean(axis=(1, 2))
        still = d < 0.08
        runs, i = [], 0
        while i < len(still):
            if still[i]:
                j = i
                while j < len(still) and still[j]:
                    j += 1
                if j - i >= 7:
                    runs.append(((i + 1) / FPS_IN, (j + 1) / FPS_IN))
                i = j
            else:
                i += 1
        _STILL[name] = runs
    return [(a, b) for a, b in _STILL[name] if not any(x - 0.05 <= a and b <= y + 0.05 for x, y in intentional)]


def ui_start(rushes, name):
    """Le moment où l'écran de lancement (blanc) laisse place à l'app."""
    import numpy as np
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(rushes, name + ".mp4"), "-vf", "scale=36:78,format=gray",
                          "-f", "rawvideo", "-"], capture_output=True).stdout
    f = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 78, 36).astype(np.float32)
    white = np.where(f.mean(axis=(1, 2)) > 235)[0]
    return (white[-1] + 1) / FPS_IN if len(white) else 0.0


def seg(take_name, o0, o1, s0, s1, cut=()):
    """Un morceau de plan : [o0, o1] de la vidéo finale <- [s0, s1] du rush, sans les arrêts sur image `cut`."""
    pieces = [(s0, s1)]
    for a, b in cut:
        nxt = []
        for x, y in pieces:
            if b <= x or a >= y:
                nxt.append((x, y))
                continue
            if a > x:
                nxt.append((x, a))
            if b < y:
                nxt.append((b, y))
        pieces = nxt
    total = sum(y - x for x, y in pieces)
    anchors, o = [], o0
    for x, y in pieces:
        d = (y - x) / total * (o1 - o0)
        anchors.append((o, x))
        anchors.append((o + d, y))
        o += d
    return anchors


class Remap:
    """Un plan : le temps de la vidéo finale -> le temps d'un rush, par morceaux linéaires entre des repères."""

    def __init__(self, take, anchors):
        self.take = take
        self.anchors = anchors  # [(temps final, temps du rush), ...], croissants

    @property
    def start(self):
        return self.anchors[0][0]

    @property
    def end(self):
        return self.anchors[-1][0]

    def src(self, T):
        a = self.anchors
        for (o0, s0), (o1, s1) in zip(a, a[1:]):
            if o1 <= o0:
                continue
            if T < o1 or (o1, s1) == a[-1]:
                return s0 + (T - o0) * (s1 - s0) / (o1 - o0)
        return a[-1][1]

    def out(self, v):
        a = self.anchors
        for (o0, s0), (o1, s1) in zip(a, a[1:]):
            if s0 <= v < s1 and o1 > o0:
                return o0 + (v - s0) * (o1 - o0) / (s1 - s0)
        return None


def frames_of(rushes, name):
    out = subprocess.run(["ffprobe", "-v", "error", "-count_packets", "-select_streams", "v:0", "-show_entries", "stream=nb_read_packets",
                          "-of", "csv=p=0", os.path.join(rushes, name + ".mp4")], capture_output=True, text=True).stdout.strip()
    return int(out)


def extract_coded(rushes, name, out, numbers, cmap):
    """Sort les images numérotées `numbers` (rang dans le fichier d'après `cmap`), et efface le code-barres
    en recopiant par-dessus la bande d'image juste en dessous."""
    from PIL import Image
    if not numbers:
        return
    want = {}
    for n in numbers:
        want.setdefault(cmap[n], []).append(n)
    idx = sorted(want)
    tmp = os.path.join(out, "_tmp")
    os.makedirs(tmp, exist_ok=True)
    # Par morceaux de rangs consécutifs (à 40 près)
    groups = []
    for i in idx:
        if groups and i - groups[-1][-1] <= 40:
            groups[-1].append(i)
        else:
            groups.append([i])
    for g in groups:
        a, b = g[0], g[-1]
        for f in os.listdir(tmp):
            os.remove(os.path.join(tmp, f))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(rushes, name + ".mp4"), "-vf", f"select='between(n\\,{a}\\,{b})',setpts=N/(60*TB)",
                        "-fps_mode", "cfr", "-r", "60", "-q:v", "2", "-start_number", str(a), os.path.join(tmp, "%06d.jpg")], check=True)
        for i in g:
            src = os.path.join(tmp, f"{i:06d}.jpg")
            if not os.path.exists(src):
                continue
            im = Image.open(src).convert("RGB")
            w, h = im.size
            pts, dy, dc = geometry(rushes, name)
            sc = w / pts
            half = int(10.5 * (max(4, round(pts / 110)) * sc + dc))
            yc = 21 * sc + dy
            y0, y1 = max(0, int(round(yc - 11 * sc))), int(round(yc + 11 * sc))
            # Le code-barres s'efface en fondant, colonne par colonne, la ligne juste au-dessus dans celle juste en dessous
            # (sur l'iPad, il passe sous la barre du score : une copie de la bande voisine la dédoublerait)
            import numpy as np
            a = np.asarray(im).astype(np.float32).copy()
            x0, x1 = max(0, w // 2 - half), min(w, w // 2 + half)
            top_row = a[max(0, y0 - 1), x0:x1]
            zone = a[y0:y1 + 1, x0:x1]
            # Ce qui est dessiné par-dessus le code (les chiffres blancs du score, les pastilles de couleur) reste ;
            # le reste (le code, gris) reprend le fond de la ligne juste au-dessus, adouci
            lum = zone.mean(axis=2)
            sat = zone.max(axis=2) - zone.min(axis=2)
            keep = (lum > 175) | (sat > 45)
            kernel = np.ones(15) / 15
            soft = np.stack([np.convolve(np.pad(top_row[:, c], 7, mode="edge"), kernel, mode="valid") for c in range(3)], axis=1)
            fill = np.repeat(soft[None, :, :], y1 - y0 + 1, axis=0)
            a[y0:y1 + 1, x0:x1] = np.where(keep[..., None], zone, fill)
            im = Image.fromarray(a.clip(0, 255).astype(np.uint8))
            for n in want[i]:
                im.save(os.path.join(out, f"{n:05d}.jpg"), quality=95)
    for f in os.listdir(tmp):
        os.remove(os.path.join(tmp, f))
    os.rmdir(tmp)


def montage(rushes, lang, page, plan):
    """plan(ev, lang) -> {"phone": [Remap...], "pad": [Remap...], "hits": [...], "aimPull": t}"""
    takes = {}

    def ev(name):
        if name not in takes:
            takes[name] = take(rushes, f"{name}-{lang}")
        return takes[name]

    p = plan(ev, lang)
    n_out = int(round(DURATION * FPS_OUT))
    need = {}
    track = {}
    for dev in ("phone", "pad"):
        track[dev] = [None] * n_out
        for r in p[dev]:
            name = r.take
            cmap = codes(rushes, name)
            if cmap:
                known = sorted(cmap)
                import bisect
            total = frames_of(rushes, name)
            for i in range(n_out):
                T = i / FPS_OUT
                if r.start <= T < r.end:
                    f = int(round(r.src(T) * FPS_IN))
                    if cmap:
                        # Une image perdue à l'enregistrement : la précédente la remplace
                        j = max(0, bisect.bisect_right(known, f) - 1)
                        f = known[j]
                    else:
                        f = min(total - 1, max(0, f))
                    track[dev][i] = f"{name}/{f:05d}"
                    need.setdefault(name, set()).add(f)
    # Les gestes du robot à montrer à l'écran, et les sons du jeu
    touches, sfx = [], []
    for dev in ("phone", "pad"):
        for r in p[dev]:
            evs = take(rushes, r.take)
            for k, e in enumerate(evs):
                T = r.out(e["v"])
                if T is None or not (r.start <= T < r.end):
                    continue
                s = short(e)
                if e["kind"] == "act" and s.startswith("swipe"):
                    dx, dy, pw = [float(v) for v in re.findall(r"[-\d.]+", s[6:])]
                    touches.append(dict(dev=dev, t=round(T, 3), kind="swipe", dx=dx, dy=dy, u=.5, v=.8))
                    sfx.append(dict(t=round(T, 3), sound="swoosh", gain=.22 if dev == "phone" else .12))
                elif e["kind"] == "act" and s.startswith("shoot") and e["state"] in (0, 1):
                    a, pw = [float(v) for v in re.findall(r"[-\d.]+", s[6:])]
                    touches.append(dict(dev=dev, t=round(T, 3), kind="flick", dx=math.sin(a), dy=math.cos(a), u=.5, v=.82))
                elif e["kind"] == "act" and s == "jump":
                    touches.append(dict(dev=dev, t=round(T, 3), kind="tap", u=.5, v=.8))
                elif e["kind"] == "ev" and s == "jump":
                    sfx.append(dict(t=round(T, 3), sound="jump", gain=.4))
                elif e["kind"] == "ev" and s == "aim":
                    shot = next((x for x in evs[k:] if x["kind"] == "act" and short(x).startswith("shoot")), None)
                    if shot:
                        a, pw = [float(v) for v in re.findall(r"[-\d.]+", short(shot)[6:])]
                        t0 = r.out(e["v"] + 8 / 60)
                        t1 = r.out(shot["v"])
                        # Le plan s'arrête avant la frappe : le doigt reste tiré jusqu'à la coupe
                        if t1 is None and t0 is not None and shot["v"] >= r.anchors[-1][1]:
                            t1 = r.end
                        if t0 is not None and t1 is not None:
                            touches.append(dict(dev=dev, t=round(t0, 3), kind="pull", hold=round(t1 - t0, 3), angle=a, power=pw, u=.5, v=.76))
                    sfx.append(dict(t=round(T, 3), sound="tap", gain=.5))
                elif e["kind"] == "ev" and s in ("shot", "kick", "tackle", "caught", "knock"):
                    sfx.append(dict(t=round(T, 3), sound="kick", gain=.85 if s == "shot" else .45))
                elif e["kind"] == "ev" and s == "blaze":
                    sfx.append(dict(t=round(T, 3), sound="fire", gain=.8))
                elif e["kind"] == "ev" and s == "post":
                    sfx.append(dict(t=round(T, 3), sound="post", gain=.7))
                elif e["kind"] == "ev" and s in ("slide", "dive"):
                    sfx.append(dict(t=round(T, 3), sound="slide", gain=.3))
                elif e["kind"] == "ev" and s.startswith("trick:") and not s.startswith("trick:goal"):
                    sfx.append(dict(t=round(T, 3), sound="dodge", gain=.22))
    cuts = sorted({round(r.start, 3) for r in p["phone"]} - {0.0})
    edl = dict(phone=track["phone"], pad=track["pad"], touches=touches, hits=p["hits"], cuts=cuts, aimPull=p.get("aimPull", 10.4))
    json.dump(edl, open(os.path.join(page, f"edl-{lang}.json"), "w"))
    json.dump(sfx, open(os.path.join(page, f"bruitages-{lang}.json"), "w"), indent=0)
    # Les images des rushes dont la vidéo a besoin
    for name, frames in need.items():
        out = os.path.join(page, "clips", name)
        os.makedirs(out, exist_ok=True)
        have = {int(f[:5]) for f in os.listdir(out) if f.endswith(".jpg")}
        todo = sorted(frames - have)
        ranges = []
        for f in todo:
            if ranges and f - ranges[-1][1] <= 20:
                ranges[-1][1] = f
            else:
                ranges.append([f, f])
        cmap = codes(rushes, name)
        if cmap:
            extract_coded(rushes, name, out, todo, cmap)
            ranges = todo
        else:
            for a, b in ranges:
                subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{a / FPS_IN:.4f}", "-i", os.path.join(rushes, name + ".mp4"),
                                "-frames:v", str(b - a + 1), "-start_number", str(a), "-q:v", "2", os.path.join(out, "%05d.jpg")], check=True)
        print(name, len(frames), "images,", len(ranges), "morceaux")
    print("écrit", f"edl-{lang}.json", len(touches), "gestes,", len(sfx), "bruitages")


def plan(rushes):
    """Le montage de la vidéo (32 s, 120 battements par minute) : les mêmes moments de jeu en français et en anglais
    (les parties du robot se rejouent à l'identique), retrouvés dans chaque prise par leurs faits de jeu."""

    def build(ev, lang):
        names = {k: f"{k}-{lang}" for k in ("run-iphone", "fire-iphone", "long-iphone", "pad-ipad", "menu-iphone", "over-iphone")}
        run, fire, lng, pad = ev("run-iphone"), ev("fire-iphone"), ev("long-iphone"), ev("pad-ipad")

        def frozen(evs):
            # Les moments voulus où le jeu est figé : de l'entrée dans la surface à la frappe
            out = []
            for e in evs:
                if e["kind"] == "ev" and e["what"] == "aim":
                    shot = next((x for x in evs if x["v"] > e["v"] and x["kind"] == "act" and x["what"].startswith("shoot")), None)
                    if shot:
                        out.append((e["v"], shot["v"]))
            return out

        def S(key, evs, o0, o1, s0, s1, clean=True):
            clean = clean and not codes(rushes, names[key])
            cut = stalls(rushes, names[key], frozen(evs)) if clean else ()
            return seg(names[key], o0, o1, s0, s1, cut)

        kick = lambda evs, n: find(evs, "kickoff", n)["v"]
        phone, padr = [], []
        # Les vitesses sont 1 (une image sur deux des rushes à 60 images/s) ou 1/2 (toutes les images, ralenti) : le
        # mouvement reste régulier. Seuls les moments immobiles (le ballon posé au coup d'envoi) prennent d'autres vitesses.
        smooth = all(codes(rushes, names[k]) for k in ("run-iphone", "fire-iphone", "long-iphone"))
        # 0 à 3 s : l'accroche. Le ballon file entre les joueurs, puis le jeu se fige dans la surface (au ralenti).
        k3 = kick(run, 1)
        aim_a = find(run, "aim", after=k3)["v"]
        shot_a = find(run, "shoot", after=aim_a, kind="act")["v"]
        if smooth:
            hold = 2 * (shot_a - 0.06 - aim_a)
            phone.append(Remap(names["run-iphone"], [(0.0, aim_a - (3.0 - hold)), (3.0 - hold, aim_a), (3.0, shot_a - 0.06)]))
        else:
            phone.append(Remap(names["run-iphone"], S("run-iphone", run, 0.0, 3.0, k3 + 0.07, shot_a - 0.06)))
        # 3 à 6 s : glisse pour esquiver (les tacles qui passent à côté)
        k6 = kick(run, 4)
        tackle = find(run, "tackle", after=k6)["v"]
        aim_c = find(run, "aim", after=tackle)["v"]
        if smooth:
            phone.append(Remap(names["run-iphone"], [(3.0, aim_c - 3.03), (6.0, aim_c - 0.03)]))
        else:
            phone.append(Remap(names["run-iphone"], S("run-iphone", run, 3.0, 6.0, tackle - 0.1, aim_c - 0.03)))
        # 6 à 8,5 s : touche pour sauter (saute-mouton par-dessus les tacles), au ralenti
        kf3 = kick(fire, 1)
        leap = find(fire, "trick:leap", after=kf3)["v"]
        if smooth:
            phone.append(Remap(names["fire-iphone"], [(6.0, leap + 0.12 - 1.25), (8.5, leap + 0.12)]))
        else:
            phone.append(Remap(names["fire-iphone"], S("fire-iphone", fire, 6.0, 8.5, leap - 1.05, leap + 0.12)))
        # 8,5 à 13,5 s : le temps s'arrête dans la surface, on arme, BUT en pleine lucarne à 12 s
        aim_b = find(run, "aim", after=k3, n=1)["v"]
        shot_b = find(run, "shoot", after=aim_b, kind="act")["v"]
        goal_b = find(run, "goal", after=shot_b)["v"]
        if smooth:
            t_shot = 12.0 - 2 * (goal_b - shot_b)
            t_aim = t_shot - 2 * (shot_b - aim_b)
            a3 = [(8.5, aim_b - (t_aim - 8.5)), (t_aim, aim_b), (t_shot, shot_b), (12.0, goal_b), (13.5, goal_b + 1.5)]
        else:
            cut = stalls(rushes, names["run-iphone"], frozen(run))
            a3 = seg(names["run-iphone"], 8.5, 9.1, aim_b - 0.55, aim_b, cut)[:-1] + [(9.1, aim_b), (11.55, shot_b), (12.0, goal_b)] \
                + seg(names["run-iphone"], 12.0, 13.5, goal_b, goal_b + 1.5, cut)[1:]
        phone.append(Remap(names["run-iphone"], a3))
        # 13,5 à 17 s : une frappe enroulée depuis le rond central, BUT à 16 s (le vol au ralenti)
        curl = find(lng, "curl")["v"]
        shot_l = [e for e in lng if e["kind"] == "act" and e["what"].startswith("shoot") and e["v"] <= curl][-1]["v"]
        kl = [e for e in lng if e["what"] == "kickoff" and e["v"] < shot_l][-1]["v"]
        goal_l = find(lng, "goal", after=curl)["v"]
        if smooth:
            t_shot = 16.0 - 2 * (goal_l - shot_l)
            a4 = [(13.5, kl + 0.03), (t_shot, shot_l), (16.0, goal_l), (17.0, goal_l + 1.0)]
        else:
            cut = stalls(rushes, names["long-iphone"], frozen(lng))
            a4 = [(13.5, kl + 0.03), (13.8, shot_l), (16.0, goal_l)] + seg(names["long-iphone"], 16.0, 17.0, goal_l, goal_l + 1.0, cut)[1:]
        phone.append(Remap(names["long-iphone"], a4))
        # 17 à 21 s : jauge pleine, frappe de feu, BUT à 20 s (la visée et le vol de la frappe au ralenti)
        aim_f = find(fire, "aim")["v"]
        shot_f = find(fire, "shoot", after=aim_f, kind="act")["v"]
        goal_f = find(fire, "goal", after=shot_f)["v"]
        if smooth:
            t_shot = 20.0 - 2 * (goal_f - shot_f)
            t_aim = t_shot - 2 * (shot_f - aim_f)
            a5 = [(17.0, aim_f - (t_aim - 17.0)), (t_aim, aim_f), (t_shot, shot_f), (20.0, goal_f), (21.0, goal_f + 1.0)]
        else:
            cut = stalls(rushes, names["fire-iphone"], frozen(fire))
            a5 = seg(names["fire-iphone"], 17.0, 18.1, aim_f - 1.1, aim_f, cut)[:-1] + [(18.1, aim_f), (19.3, shot_f), (20.0, goal_f)] \
                + seg(names["fire-iphone"], 20.0, 21.0, goal_f, goal_f + 1.0, cut)[1:]
        phone.append(Remap(names["fire-iphone"], a5))
        # 21 à 24 s : chaque but, un niveau (trois engagements, trois équipes)
        for k, (n, o) in enumerate(((0, 21.0), (2, 22.0), (5, 23.0))):
            kk = kick(run, n)
            phone.append(Remap(names["run-iphone"], S("run-iphone", run, o, o + 1.0, kk + 0.25, kk + 1.25)))
        # 24 à 28 s : l'accueil sur l'iPhone (les ballons), une frappe de feu sur l'iPad
        def opening(key, lead):
            # Le premier moment où l'app est à l'écran (avec l'horloge de film : la première image numérotée)
            cmap = codes(rushes, names[key])
            return min(cmap) / FPS_IN + lead if cmap else ui_start(rushes, names[key]) + lead

        menu = opening("menu-iphone", 0.0)
        span_menu = 4.0 if codes(rushes, names["menu-iphone"]) else 2.9
        phone.append(Remap(names["menu-iphone"], [(24.0, menu + 0.3), (28.0, menu + 0.3 + span_menu)]))
        if codes(rushes, names["pad-ipad"]):
            # Sur l'iPad : une visée et un but, l'engagement suivant, puis la frappe de feu qui renverse tout (≈ 31 s)
            kp2 = kick(pad, 0)
            padr.append(Remap(names["pad-ipad"], [(24.0, kp2 + 1.0), (32.0, kp2 + 9.0)]))
        else:
            kp3 = kick(pad, 1)
            padr.append(Remap(names["pad-ipad"], S("pad-ipad", pad, 24.0, 32.0, kp3 + 0.08, kp3 + 8.6)))
        # 28 à 32 s : la fin de partie sur l'iPhone
        over = opening("over-iphone", 0.0)
        phone.append(Remap(names["over-iphone"], [(28.0, over + 0.85), (32.0, over + 4.85)]))
        return dict(phone=phone, pad=padr, hits=[dict(t=12.0, kind="goal"), dict(t=16.0, kind="goal"), dict(t=20.0, kind="fire")], aimPull=10.0)

    return build


if __name__ == "__main__":
    rushes, mode = sys.argv[1], sys.argv[2]
    if mode == "resume":
        resume(rushes)
    elif mode == "montage":
        montage(rushes, sys.argv[3], sys.argv[4], plan(rushes))
