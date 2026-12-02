"""LUCARNE : le montage de la vidéo de présentation, à partir des rushes du simulateur et de leur journal.

Les rushes viennent du workflow « Lucarne - film » (branche ci-lucarne-film) : pour chaque prise, la vidéo (60 images/s),
l'heure du début de l'enregistrement (.debut) et le journal de l'app (.log : gestes du robot et faits de jeu, avec l'heure).

python3 promo_edit.py <rushes> resume              -> les faits de jeu de chaque prise, à l'heure de la vidéo
python3 promo_edit.py <rushes> montage <langue> <dossier de la page>
    -> edl-<langue>.json (quelle image de quel rush à chaque image de la vidéo, les gestes à montrer, les buts),
       bruitages-<langue>.json (les sons du jeu posés sur l'image), et les images des rushes dans clips/
"""
import json
import os
import re
import subprocess
import sys

FPS_OUT = 30
FPS_IN = 60
DURATION = 32.0
# Décalage entre l'heure notée au début de l'enregistrement et la première image (vérifié à l'image).
SYNC = 0.0

LINE = re.compile(r"^(\d+\.\d+) (act|ev) (.*?) t=([\d.]+) x=([-\d.]+) y=([-\d.]+) h=([-\d.]+) state=(\d+) level=(\d+) points=(\d+) gauge=([\d.]+)")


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
        out.append(dict(v=round(wall - debut + SYNC, 3), kind=kind, what=what, **state))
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
            if T < o1 or (o1, s1) == a[-1]:
                return s0 + (T - o0) * (s1 - s0) / (o1 - o0)
        return a[-1][1]

    def out(self, v):
        a = self.anchors
        for (o0, s0), (o1, s1) in zip(a, a[1:]):
            if s0 <= v < s1:
                return o0 + (v - s0) * (o1 - o0) / (s1 - s0)
        return None


def frames_of(rushes, name):
    out = subprocess.run(["ffprobe", "-v", "error", "-count_packets", "-select_streams", "v:0", "-show_entries", "stream=nb_read_packets",
                          "-of", "csv=p=0", os.path.join(rushes, name + ".mp4")], capture_output=True, text=True).stdout.strip()
    return int(out)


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
            total = frames_of(rushes, name)
            for i in range(n_out):
                T = i / FPS_OUT
                if r.start <= T < r.end:
                    f = min(total - 1, max(0, int(round(r.src(T) * FPS_IN))))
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
                    sfx.append(dict(t=round(T, 3), sound="dodge", gain=.35))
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
        for a, b in ranges:
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{a / FPS_IN:.4f}", "-i", os.path.join(rushes, name + ".mp4"),
                            "-frames:v", str(b - a + 1), "-start_number", str(a), "-q:v", "2", os.path.join(out, "%05d.jpg")], check=True)
        print(name, len(frames), "images,", len(ranges), "morceaux")
    print("écrit", f"edl-{lang}.json", len(touches), "gestes,", len(sfx), "bruitages")


if __name__ == "__main__":
    rushes, mode = sys.argv[1], sys.argv[2]
    if mode == "resume":
        resume(rushes)
