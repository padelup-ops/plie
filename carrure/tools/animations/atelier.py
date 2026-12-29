"""L'atelier : pose le mannequin image par image, ajoute le matériel, et rend les mêmes aplats que dessin.py."""
import ctypes
import os
import subprocess
import tempfile
from pathlib import Path

import cv2
import numpy as np

import dessin
from corps import SIDES, V, X, Y, Z, Body, between, normals, rot, unit

SIZE = 1080
LIGHT = unit(V(2.2, 4.2, 3))


def _raster():
    lib = Path(tempfile.gettempdir()) / f'carrure-trame-{os.getuid()}.so'
    src = Path(__file__).parent / 'trame.c'
    if not lib.exists() or lib.stat().st_mtime < src.stat().st_mtime:
        subprocess.run(['cc', '-O2', '-shared', '-fPIC', '-o', str(lib), str(src)], check=True)
    return ctypes.CDLL(str(lib)).trame


RASTER = _raster()


def raster(size, points, tri, attr):
    p, t, a = (np.ascontiguousarray(m, k) for m, k in ((points, np.float32), (tri, np.int32), (attr, np.float32)))
    z, out = np.zeros((size, size), np.float32), np.zeros((size, size, a.shape[1]), np.float32)
    ptr = lambda m: m.ctypes.data_as(ctypes.c_void_p)
    RASTER(size, size, len(t), ptr(p), ptr(t), a.shape[1], ptr(a), ptr(z), ptr(out))
    return z, out


# ---- le matériel : des formes simples, chacune rend (points, normales, triangles)
def cyl(a, b, r, n=24, r2=None):
    a, b = np.asarray(a, float), np.asarray(b, float)
    q = between(Y, b - a)
    w = np.linspace(0, 2 * np.pi, n, endpoint=False)
    ring = np.stack([np.cos(w), 0 * w, np.sin(w)], 1) @ q.T
    r2 = r if r2 is None else r2
    P = [a + ring * r, b + ring * r2, a + ring * r, b + ring * r2, [a], [b]]
    axis = unit(b - a)
    N = [ring, ring, np.tile(-axis, (n, 1)), np.tile(axis, (n, 1)), [-axis], [axis]]
    T = []
    for i in range(n):
        j = (i + 1) % n
        T += [(i, j, n + i), (j, n + j, n + i), (2 * n + i, 2 * n + j, 4 * n), (3 * n + i, 3 * n + j, 4 * n + 1)]
    return np.concatenate(P), np.concatenate(N), np.array(T)


def box(c, size, q=np.eye(3)):
    P, N, T = [], [], []
    for ax in range(3):
        for sg in (-1, 1):
            u, v = np.eye(3)[(ax + 1) % 3], np.eye(3)[(ax + 2) % 3]
            o = len(P)
            for i, j in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                P.append(q @ ((np.eye(3)[ax] * sg + u * i + v * j) * np.asarray(size) / 2) + c)
                N.append(q @ (np.eye(3)[ax] * sg))
            T += [(o, o + 1, o + 2), (o, o + 2, o + 3)]
    return np.array(P), np.array(N), np.array(T)


def ball(c, r, n=20):
    a, b = np.meshgrid(np.linspace(0, np.pi, n), np.linspace(0, 2 * np.pi, 2 * n), indexing='ij')
    N = np.stack([np.sin(a) * np.cos(b), np.cos(a), np.sin(a) * np.sin(b)], -1).reshape(-1, 3)
    T = []
    for i in range(n - 1):
        for j in range(2 * n - 1):
            o = i * 2 * n + j
            T += [(o, o + 1, o + 2 * n), (o + 1, o + 2 * n + 1, o + 2 * n)]
    return N * r + c, N, np.array(T)


class Scene:
    def __init__(self, body, cam):
        self.b, self.cam, self.parts = body, cam, []

    def add(self, *shapes, dark=0, shadow=True):
        self.parts += [(*s, dark, shadow) for s in shapes]

    # élastique, câble, serviette : une ligne épaisse
    def band(self, *points, r=.011, dark=1):
        pts = [np.asarray(p, float) for p in points]
        self.add(*[cyl(a, b, r, 10) for a, b in zip(pts, pts[1:]) if np.linalg.norm(b - a) > 1e-3], *[ball(p, r, 6) for p in pts[1:-1]], dark=dark)

    def dumbbell(self, at, axis):
        axis = unit(axis)
        self.add(cyl(at - axis * .15, at + axis * .15, .014), dark=2)
        for g in (-1, 1):
            self.add(cyl(at + axis * g * .077, at + axis * g * .147, .056, 6), dark=2)

    def barbell(self, at, half=1.05, r=.20):
        """Une barre et ses disques, dans la largeur."""
        self.add(cyl(at - X * half, at + X * half, .014), dark=2)
        for g in (-1, 1):
            self.add(cyl(at + X * g * (half - .27), at + X * g * (half - .20), r, 32), cyl(at + X * g * (half - .20), at + X * g * (half - .15), r * .72, 32), dark=2)

    def kettlebell(self, at, axis, down, r=.085):
        axis, down = unit(axis), unit(down)
        c = at + down * (.05 + r)
        self.add(ball(c, r), dark=2)
        a, b = at - axis * .058, at + axis * .058
        self.add(cyl(a, b, .016, 12), cyl(a, c - axis * .05, .016, 12), cyl(b, c + axis * .05, .016, 12), ball(a, .016, 8), ball(b, .016, 8), dark=2)

    def mat(self, z=0, x=0, length=1.95, width=.68, along='z'):
        s = (width, .012, length) if along == 'z' else (length, .012, width)
        self.add(box(V(x, .006, z), s), shadow=False)

    def chair(self, z, x=0, back=-1, h=.45, turn=0):
        """back : de quel côté est le dossier (-1 derrière, 1 devant, 0 sans)."""
        q, o = rot(Y, turn), V(x, 0, z)
        at = lambda *p: q @ V(*p) + o
        self.add(box(at(0, h - .02, 0), (.42, .04, .42), q))
        for i in (-1, 1):
            for j in (-1, 1):
                self.add(cyl(at(i * .18, 0, j * .18), at(i * .18, h - .04, j * .18), .017, 12))
            if back:
                self.add(cyl(at(i * .18, h, back * .19), at(i * .18, h + .44, back * .22), .015, 12))
        if back:
            self.add(box(at(0, h + .38, back * .215), (.40, .16, .025), q))

    def bench(self, z=0, x=0, length=1.1, h=.44, along='x'):
        s = (length, .08, .30) if along == 'x' else (.30, .08, length)
        self.add(box(V(x, h - .04, z), s))
        for g in (-1, 1):
            p = V(x + g * length * .36, 0, z) if along == 'x' else V(x, 0, z + g * length * .36)
            self.add(cyl(p + Y * .03, p + Y * (h - .08), .022, 12), box(p + Y * .018, (.05, .036, .40) if along == 'x' else (.40, .036, .05)))

    def rig(self, y=2.1, z=0, half=.62):
        """Une barre de traction sur ses deux montants."""
        self.add(cyl(V(-half, y, z), V(half, y, z), .016))
        for g in (-1, 1):
            self.add(cyl(V(g * half, 0, z), V(g * half, y + .03, z), .028, 14), box(V(g * half, .02, z), (.07, .04, .62)))

    def tower(self, x, z, pulley, turn=0, h=2.05):
        """Une colonne à poulie ; pulley : hauteur de la poulie."""
        q, o = rot(Y, turn), V(x, 0, z)
        at = lambda *p: q @ V(*p) + o
        self.add(box(at(0, .03, 0), (.42, .06, .34), q), box(at(0, h, 0), (.30, .07, .09), q), box(at(0, .36, 0), (.17, .56, .07), q))
        for g in (-1, 1):
            self.add(box(at(g * .12, h / 2, 0), (.045, h, .07), q))
        p = at(0, pulley, .09)
        self.add(box(at(0, pulley, .04), (.21, .05, .06), q), cyl(p - q @ X * .015, p + q @ X * .015, .038))
        return p

    def pole(self, x=0, z=0, h=2.0, r=.032):
        self.add(cyl(V(x, 0, z), V(x, h, z), r), cyl(V(x, 0, z), V(x, .03, z), .16))

    def wall(self, z, h=2.05, width=1.3, x=0):
        g = np.sign(z) or 1
        self.add(box(V(x, h / 2, z + g * .04), (width, h, .08)), dark=3, shadow=False)

    # ---- l'image
    def view(self, P):
        az, el = np.radians(self.cam['az']), np.radians(self.cam.get('el', 8))
        at, d = np.asarray(self.cam['at'], float), self.cam['d']
        eye = at + d * V(np.sin(az) * np.cos(el), np.sin(el), np.cos(az) * np.cos(el))
        f = unit(at - eye)
        r = unit(np.cross(f, Y))
        u = np.cross(r, f)
        q = P - eye
        depth = np.maximum(.05, q @ f)
        k = SIZE / 2 / np.tan(np.radians(self.cam.get('fov', 26)) / 2)
        return np.stack([SIZE / 2 + q @ r / depth * k, SIZE / 2 - q @ u / depth * k, 1 / depth], 1)

    def render(self, main, side):
        skin, head = self.b.skin()
        none = np.full(len(head), -1.0)
        parts = [(skin, normals(skin, self.b.tri), self.b.tri, self.b.field(main), self.b.field(side), 0, True),
                 (head, normals(head, self.b.head_tri), self.b.head_tri, none, none, 0, True)]
        parts += [(p, n, t, np.full(len(p), -1.0), np.full(len(p), -1.0), dark, sh) for p, n, t, dark, sh in self.parts]
        at = np.cumsum([0] + [len(p[0]) for p in parts])
        P, N = np.concatenate([p[0] for p in parts]), np.concatenate([p[1] for p in parts])
        T = np.concatenate([p[2] + o for p, o in zip(parts, at)])
        casts = np.concatenate([p[2] + o for p, o in zip(parts, at) if p[6]])
        # Ce que la lampe voit : le reste est dans l'ombre.
        r = unit(np.cross(LIGHT, Y))
        u = np.cross(r, LIGHT)
        c = P[:len(skin)].mean(0)
        lp = np.stack([256 + (P - c) @ r * 170, 256 - (P - c) @ u * 170, 10 + (P - c) @ LIGHT], 1)
        depth, _ = raster(512, lp, casts, np.zeros((len(P), 1)))
        xy = np.clip(lp[:, :2].round().astype(int), 0, 511)
        seen = depth[xy[:, 1], xy[:, 0]] < lp[:, 2] + .035
        attr = np.stack([np.clip(N @ LIGHT, 0, 1) * seen, np.concatenate([p[3] for p in parts]), np.concatenate([p[4] for p in parts]),
                         np.concatenate([np.full(len(p[0]), p[5], float) for p in parts]),
                         np.concatenate([np.full(len(p[0]), min(i, 2) // 2, float) for i, p in enumerate(parts)])], 1)
        z, out = raster(SIZE, self.view(P), T, attr)
        kind = out[..., 3].round()                     # 1 : élastique, câble ; 2 : charge ; 3 : mur
        back, solid = kind == 3, (z > 0) & (kind != 3)
        # L'ombre portée : tout, aplati sur le sol le long de la lumière.
        flat = P - LIGHT * (P[:, 1:2] / LIGHT[1])
        flat[:, 1] = 0
        sz, _ = raster(SIZE, self.view(flat), casts, np.zeros((len(P), 1)))
        ground = cv2.morphologyEx((((sz > 0) | back) & ~solid).astype(np.uint8), cv2.MORPH_OPEN, dessin.DISC)
        lit = cv2.GaussianBlur(np.where(solid, out[..., 0], .5), (0, 0), 4)
        tone = np.where(lit > .2, dessin.LIGHT, dessin.DARK).astype(np.uint8)
        tone = np.where(out[..., 2] > -.12, dessin.SIDE, tone)
        tone = np.where(out[..., 1] > -.12, dessin.MAIN, tone).astype(np.uint8)
        tone = cv2.medianBlur(tone, 9)
        thin = kind == 1
        tone = np.where(kind == 2, dessin.DARK, tone)
        # Un filet là où une partie passe devant une autre : le matériel sur le corps, un bras sur le buste.
        far = np.where(solid, 1 / np.maximum(z, 1e-3), 0).astype(np.float32)
        gap = cv2.morphologyEx(far, cv2.MORPH_GRADIENT, np.ones((3, 3), np.uint8)) > .06
        own = out[..., 4].astype(np.float32)
        seam = cv2.morphologyEx(own, cv2.MORPH_GRADIENT, np.ones((3, 3), np.uint8)) > .5
        inside = cv2.erode(solid.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
        line = cv2.dilate(((gap | seam) & inside).astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))) > 0
        tone = np.where(thin | line, dessin.DEEP, tone).astype(np.uint8)
        return dessin.soft(cv2.dilate(ground, dessin.DISC), 5), dessin.soft(solid, 1.2) | thin, tone


# ---- les poses : un dictionnaire de nombres, que l'on mélange d'une pose à l'autre
FLIP = {'hip': 'x', 'ank': 'x', 'knee': 'x', 'hand': 'x', 'dir': 'x', 'palm': 'x', 'axis': 'x', 'elbow': 'x', 'foot': 'yaw'}
BOTH = ('leg', 'arm', 'ank', 'foot', 'plantar', 'toes', 'knee', 'hand', 'how', 'ref', 'axis', 'dir', 'palm', 'elbow', 'curl', 'bend')
SIGNED = ('yaw', 'roll', 'twist', 'side', 'look')
BASE = dict(hip=(0, .957, 0), yaw=0, lean=0, roll=0, spine=-2, neck=2, head=0, look=0, twist=0, side=0, shrug=-3, scap=6,
            ank=(.135, .074, .004), foot=(10, 0), knee=(.2, 0, 1), hand=(.30, .82, .05), how='free', palm=(-1, 0, 0), elbow=(.3, 0, -1), curl=.35)


def flip(name, v):
    if name not in FLIP or v is None:
        return v
    return (-v[0], *v[1:])


def full(**k):
    """Complète une pose : ce qui n'est donné qu'une fois vaut pour les deux côtés, en miroir (ankL, ankR pour un seul)."""
    m = {**BASE, **k}
    out = {n: v for n, v in m.items() if n not in BOTH and n[:-1] not in BOTH}
    for n in BOTH:
        for s, _ in SIDES:
            v = k.get(n + s, m.get(n) if s == 'L' else flip(n, m.get(n)))
            if v is not None:
                out[n + s] = v
    return out


def mirror(p):
    out = {}
    for n, v in p.items():
        if n[:-1] in BOTH:
            out[n[:-1] + ('R' if n[-1] == 'L' else 'L')] = flip(n[:-1], v)
        elif n in SIGNED:
            out[n] = -v
        else:
            out[n] = flip(n, v)
    return out


def smooth_path(keys):
    """Une courbe douce qui passe par toutes les poses, sans jamais les dépasser, et qui boucle (PCHIP).
    keys : [(instant, pose)…], la dernière pose égale à la première."""
    names = [n for n, v in keys[0][1].items() if not isinstance(v, (str, bool))]
    for _, p in keys:
        assert set(p) == set(keys[0][1]), set(p) ^ set(keys[0][1])
    t = np.array([k[0] for k in keys], float)
    flat = np.array([np.concatenate([np.atleast_1d(np.asarray(p[n], float)) for n in names]) for _, p in keys])
    h = np.diff(t)
    d = np.diff(flat, axis=0) / h[:, None]
    m = np.zeros_like(flat)
    for i in range(len(t)):
        a, b = d[i - 1], d[i % len(d)]
        ha, hb = h[i - 1], h[i % len(h)]
        w1, w2 = 2 * hb + ha, hb + 2 * ha
        with np.errstate(divide='ignore', invalid='ignore'):
            m[i] = np.where(a * b > 0, (w1 + w2) / (w1 / a + w2 / b), 0)

    def at(x):
        i = int(np.clip(np.searchsorted(t, x, 'right') - 1, 0, len(h) - 1))
        u = (x - t[i]) / h[i]
        v = ((1 + 2 * u) * (1 - u) ** 2 * flat[i] + u * (1 - u) ** 2 * h[i] * m[i] + u * u * (3 - 2 * u) * flat[i + 1] + u * u * (u - 1) * h[i] * m[i + 1])
        out, o = dict(keys[0][1]), 0
        for n in names:
            size = np.size(keys[0][1][n])
            out[n] = tuple(v[o:o + size]) if isinstance(keys[0][1][n], tuple) else v[o]
            o += size
        return out
    return at


def reps(a, b, go=1.35, hold=.3, back=1.8, rest=.45):
    return [(0, a), (go, b), (go + hold, b), (go + hold + back, a), (go + hold + back + rest, a)]


def chain(*steps):
    """Des poses et des durées qui alternent : pose, durée, pose, durée…"""
    out, t = [], 0
    for i in range(0, len(steps), 2):
        out.append((t, steps[i]))
        if i + 1 < len(steps):
            t += steps[i + 1]
    return out


def ray(g, ahead, out, length):
    """Un membre donné par son angle : vers l'avant et vers l'extérieur depuis la verticale, et sa longueur."""
    a, o = np.radians(ahead), np.radians(out)
    return V(g * np.sin(o), -np.cos(o) * np.cos(a), np.cos(o) * np.sin(a)) * length


REF = {'chest': 'spine01', 'head': 'head', 'hip': 'root', 'belly': 'spine04'}


def apply(b, k):
    base = rot(Y, k['yaw']) @ rot(X, k['lean']) @ rot(Z, k['roll'])
    b.torso(V(*k['hip']), base, **{n: k[n] for n in ('spine', 'neck', 'head', 'look', 'twist', 'side', 'shrug', 'scap')})
    b.info = {}
    for s, g in SIDES:
        foot = k['foot' + s]
        if 'leg' + s in k:
            k['ank' + s] = tuple(b.at(f'upperleg01.{s}') + ray(g, *k['leg' + s]))
        fq = rot(Y, foot[0]) @ rot(X, foot[1]) @ (rot(Z, foot[2]) if len(foot) > 2 else np.eye(3))
        b.solve_leg(s, V(*k['ank' + s]), fq, V(*k['knee' + s]), toes=k.get('toes' + s), plantar=k.get('plantar' + s))
    for s, g in SIDES:
        at, palm, pole = (V(*k[n + s]) for n in ('hand', 'palm', 'elbow'))
        if 'arm' + s in k:
            u = ray(g, *k['arm' + s])
            b.girdle(s, u)
            b.fk(f'upperarm01.{s}')
            at = b.at(f'upperarm01.{s}') + u
        d, axis = V(*k.get('dir' + s, (0, 0, 1))), V(*k.get('axis' + s, (1, 0, 0)))
        if 'ref' + s in k:
            bone = REF[k['ref' + s]]
            q = b.q[b.ix[bone]]
            at, palm, pole, d, axis = b.world(bone, at), q @ palm, q @ pole, q @ d, q @ axis
        how = k['how' + s]
        if how == 'grip':
            b.grip(s, at, axis, palm, pole, bend=k.get('bend' + s, 0))
        elif how == 'flat':
            b.flat(s, at, d, palm, pole)
        else:
            b.free(s, at, palm, pole, curl=k.get('curl' + s, 0))
        b.info['hand' + s] = b.world(f'wrist.{s}', b.arm[s].grip)
        b.info['axis' + s] = axis


BODY = None


def fit(move, path, length):
    """Recule et recentre la caméra pour que tout le geste tienne dans l'image."""
    cloud = []
    for t in np.linspace(0, length, 14):
        k = path(t)
        apply(BODY, k)
        sc = Scene(BODY, move['cam'])
        if 'props' in move:
            move['props'](sc, BODY, k)
        cloud += [*BODY.skin(), *[p[0] for p in sc.parts]]
    P = np.concatenate(cloud)
    cam = dict(move['cam'])
    for _ in range(6):
        q = Scene(BODY, cam).view(P)
        lo, hi = q[:, :2].min(0), q[:, :2].max(0)
        az, el = np.radians(cam['az']), np.radians(cam['el'])
        right, up = V(np.cos(az), 0, -np.sin(az)), V(-np.sin(az) * np.sin(el), np.cos(el), -np.cos(az) * np.sin(el))
        px = cam['d'] * np.tan(np.radians(13)) / (SIZE / 2)
        c = (lo + hi) / 2 - SIZE / 2
        cam['at'] = tuple(V(*cam['at']) + right * c[0] * px - up * c[1] * px)
        cam['d'] = max(3.4, cam['d'] * max(hi - lo) / (SIZE * .93))
    return cam


def film(move, muscles, fps=15, only=None):
    """Rend une à une les images (ombre, silhouette, tons) d'un mouvement."""
    global BODY
    BODY = BODY or Body()
    keys = move['keys']
    n = round(keys[-1][0] * fps)
    path = smooth_path(keys)
    cam = fit(move, path, keys[-1][0])
    for i in (only if only is not None else range(n)):
        i = round(i * n) if isinstance(i, float) else i
        k = path(i / fps)
        apply(BODY, k)
        sc = Scene(BODY, cam)
        if 'props' in move:
            move['props'](sc, BODY, k)
        yield sc.render(*muscles)
