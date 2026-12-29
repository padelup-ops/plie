"""Le mannequin : un squelette que l'on pose, et la peau qui suit.

Le corps (corps.json) et la façon de le plier viennent de free-exercise-3d et de MakeHuman, domaine public (CC0).
Repère : y vers le haut, z vers l'avant du corps, x vers sa gauche. Mètres et degrés.
"""
import json
from pathlib import Path

import numpy as np

X, Y, Z = np.eye(3)
SIDES = (('L', 1), ('R', -1))


def V(*a):
    return np.array(a, float)


def unit(v):
    return v / max(1e-9, np.linalg.norm(v))


def clamp(x, a=0.0, b=1.0):
    return min(b, max(a, x))


def turn(w):
    """Rotation d'un vecteur (axe × angle en radians)."""
    a = np.linalg.norm(w)
    if a < 1e-9:
        return np.eye(3)
    x, y, z = w / a
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + np.sin(a) * k + (1 - np.cos(a)) * k @ k


def rot(axis, deg):
    return turn(unit(axis) * np.radians(deg))


def log(m):
    a = np.arccos(clamp((np.trace(m) - 1) / 2, -1, 1))
    if a < 1e-6:
        return np.zeros(3)
    if a > np.pi - 1e-4:
        w, v = np.linalg.eigh((m + m.T) / 2)
        return v[:, -1] * a
    return a / (2 * np.sin(a)) * V(m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1])


def slerp(a, b, k):
    return a @ turn(log(a.T @ b) * k)


def basis(d, h):
    a = unit(d)
    c = unit(np.cross(a, h))
    return np.stack([a, np.cross(c, a), c], 1)


def frame(d0, h0, d, h):
    """La rotation qui amène (direction, charnière) du repos à une autre."""
    return basis(d, h) @ basis(d0, h0).T


def between(a, b):
    a, b = unit(a), unit(b)
    c = np.cross(a, b)
    s, d = np.linalg.norm(c), a @ b
    if s < 1e-7:
        return np.eye(3) if d > 0 else rot(np.cross(a, X if abs(a[0]) < 0.9 else Y), 180)
    return turn(c / s * np.arctan2(s, d))


# Où est chaque muscle : sur un membre (t le long de l'os, a l'angle autour : 0 devant, 90 dehors, 180 derrière)
# ou sur le tronc, une ellipse vue de face (side 1) ou de dos (-1).
MUSCLES = {
    'abs': [dict(side=1, x=.036, y=1.245, w=.036, h=.040, p=3.2), dict(side=1, x=.036, y=1.165, w=.036, h=.044, p=3.2), dict(side=1, x=.034, y=1.075, w=.034, h=.060, p=3.2)],
    'obliques': [dict(side=1, x=.112, y=1.12, w=.034, h=.105, r=8, nz=-.35)],
    'quads': [dict(seg='thigh', a=4, hw=24, t0=.14, t1=.90), dict(seg='thigh', a=54, hw=30, t0=.16, t1=.93), dict(seg='thigh', a=-42, hw=26, t0=.42, t1=.99)],
    'adductors': [dict(seg='thigh', a=-88, hw=30, t0=.04, t1=.76)],
    'hamstrings': [dict(seg='thigh', a=148, hw=28, t0=.22, t1=.97), dict(seg='thigh', a=-154, hw=30, t0=.22, t1=.97)],
    'calves': [dict(seg='shin', a=150, hw=34, t0=.03, t1=.52), dict(seg='shin', a=-146, hw=34, t0=.03, t1=.56)],
    'glutes': [dict(side=-1, x=.082, y=.925, w=.088, h=.098, r=-20, nz=-.35)],
    'lower_back': [dict(side=-1, x=.036, y=1.10, w=.034, h=.115)],
    'lats': [dict(side=-1, x=.115, y=1.245, w=.062, h=.13, r=-14, nz=-.2)],
    'upper_back': [dict(side=-1, x=.045, y=1.40, w=.066, h=.125, r=-24, nz=-.3)],
    'chest': [dict(side=1, x=.094, y=1.356, w=.096, h=.068, r=16, k=.28, p=2.7, nz=-.1, maxArm=.5)],
    'shoulders': [dict(seg='arm', a=20, hw=40, t0=-.22, t1=.42, minw=.12), dict(seg='arm', a=95, hw=36, t0=-.25, t1=.46, minw=.12), dict(seg='arm', a=168, hw=36, t0=-.22, t1=.40, minw=.12)],
    'biceps': [dict(seg='arm', a=-8, hw=44, t0=.34, t1=.98)],
    'triceps': [dict(seg='arm', a=178, hw=64, t0=.30, t1=.94)],
    'forearms': [dict(seg='fore', a=40, hw=42, t0=-.02, t1=.66), dict(seg='fore', a=-50, hw=42, t0=.03, t1=.66), dict(seg='fore', a=150, hw=50, t0=.05, t1=.70)],
}


class Arm:
    pass


class Body:
    def __init__(self):
        d = json.loads((Path(__file__).parent / 'corps.json').read_text())
        self.bones = d['bones']
        self.names = [b['name'] for b in self.bones]
        self.ix = {n: i for i, n in enumerate(self.names)}
        self.h = np.array([b['head'] for b in self.bones])
        self.t = np.array([b['tail'] for b in self.bones])
        self.rest = np.array(d['v']).reshape(-1, 3)
        quads = np.array(d['f'])
        self.tri = np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])
        width = max(len(w) for w in d['w'])
        self.wi = np.zeros((len(d['w']), width), int)
        self.ww = np.zeros((len(d['w']), width))
        for v, w in enumerate(d['w']):
            for k, (i, x) in enumerate(w):
                self.wi[v, k], self.ww[v, k] = i, x
        self.head_v = np.array(d['hv']).reshape(-1, 3) - self.R('head')
        hq = np.array(d['hf'])
        self.head_tri = np.concatenate([hq[:, [0, 1, 2]], hq[:, [0, 2, 3]]])
        self.arm, self.leg = {}, {}
        for s, g in SIDES:
            a = self.arm[s] = Arm()
            a.S, a.E, a.W = self.R(f'upperarm01.{s}'), self.R(f'lowerarm01.{s}'), self.R(f'wrist.{s}')
            a.u, a.f = a.E - a.S, a.W - a.E
            a.a, a.b = np.linalg.norm(a.u), np.linalg.norm(a.f)
            k = [None, None] + [self.R(f'finger{i}-1.{s}') for i in range(2, 6)]
            mid = (k[3] + k[4]) / 2
            a.hd = unit(mid - a.W)
            pn = unit(np.cross(k[2] - a.W, k[5] - a.W))
            if pn @ (self.t[self.ix[f'finger3-3.{s}']] - k[3]) < 0:
                pn = -pn
            a.pn = unit(pn - a.hd * (pn @ a.hd))
            a.hinge = unit(np.cross(a.u, a.f))
            a.grip = mid + a.pn * .028 - a.hd * .008
            a.palm = mid + a.pn * .016
            l = self.leg[s] = Arm()
            l.H, l.K, l.A = self.R(f'upperleg01.{s}'), self.R(f'lowerleg01.{s}'), self.R(f'foot.{s}')
            l.u, l.f, l.hinge = l.K - l.H, l.A - l.K, X
            l.a, l.b = np.linalg.norm(l.u), np.linalg.norm(l.f)
        self.fields = self.paint()
        self.reset()

    def R(self, n):
        return self.h[self.ix[n]]

    # ---- les muscles, peints une fois sur le corps au repos
    def paint(self):
        P, N = self.rest, normals(self.rest, self.tri)
        part = np.array([[n.startswith(p) for p in ('upperleg', 'lowerleg', 'upperarm', 'lowerarm')] for n in self.names], float)
        wb = np.einsum('vk,vkp->vp', self.ww, part[self.wi])
        out = {}
        for name, shapes in MUSCLES.items():
            best = np.full(len(P), -1.0)
            for r in shapes:
                if 'seg' in r:
                    for s, g in SIDES:
                        R = lambda m: self.R(f'{m}.{s}')
                        fa, ua = R('wrist') - R('lowerarm01'), R('lowerarm01') - R('upperarm01')
                        a, b, front = {'thigh': (R('upperleg01'), R('lowerleg01'), Z), 'shin': (R('lowerleg01'), R('foot'), Z),
                                       'arm': (R('upperarm01'), R('lowerarm01'), fa), 'fore': (R('lowerarm01'), R('wrist'), -ua)}[r['seg']]
                        l = np.linalg.norm(b - a)
                        d = (b - a) / l
                        f = unit(front - d * (front @ d))
                        o = unit(np.cross(f, d))
                        o = o if o[0] * g > 0 else -o
                        q = P - a
                        t = q @ d / l
                        th = np.degrees(np.arctan2(q @ o, q @ f)) - r['a']
                        th = (th + 540) % 360 - 180
                        u = (t - (r['t0'] + r['t1']) / 2) / ((r['t1'] - r['t0']) / 2)
                        v = 1 - np.abs(u) ** 2.2 - (th / r['hw']) ** 2
                        v = np.minimum(v, (wb[:, ('thigh', 'shin', 'arm', 'fore').index(r['seg'])] - r.get('minw', .35)) * 3)
                        best = np.where(P[:, 0] * g >= 0, np.maximum(best, v), best)
                else:
                    a, p = np.radians(r.get('r', 0)), r.get('p', 2.2)
                    dx, dy = np.abs(P[:, 0]) - r['x'], P[:, 1] - r['y']
                    u = (dx * np.cos(a) + dy * np.sin(a)) / r['w']
                    v = (-dx * np.sin(a) + dy * np.cos(a)) / (r['h'] * np.maximum(.2, 1 - r.get('k', 0) * u))
                    f = 1 - np.abs(u) ** p - np.abs(v) ** p
                    f = np.minimum(f, (r.get('maxArm', .6) - wb[:, 2]) * 3)
                    best = np.where(r['side'] * N[:, 2] >= r.get('nz', -.05), np.maximum(best, f), best)
            out[name] = np.maximum(best, -1)
        return out

    def field(self, muscles):
        return np.max([self.fields[m] for m in muscles], 0) if muscles else np.full(len(self.rest), -1.0)

    # ---- poser le squelette
    def reset(self):
        self.q = np.repeat(np.eye(3)[None], len(self.bones), 0)
        self.p = self.h.copy()

    def world(self, n, r):
        i = self.ix[n]
        return self.q[i] @ (r - self.h[i]) + self.p[i]

    def at(self, n):
        return self.p[self.ix[n]].copy()

    def set(self, n, q, pr, pw):
        i = self.ix[n]
        self.q[i], self.p[i] = q, q @ (self.h[i] - pr) + pw

    def fk(self, n, extra=None):
        i, parent = self.ix[n], self.bones[self.ix[n]]['parent']
        q = self.q[self.ix[parent]]
        self.q[i] = q if extra is None else extra @ q
        self.p[i] = self.world(parent, self.h[i])

    def torso(self, hip, base, spine=0, neck=0, head=0, twist=0, side=0, shrug=-3, scap=6, look=0):
        """hip : le milieu des deux hanches ; base : la rotation du bassin ; spine, twist, side : le dos."""
        self.reset()
        self.gird = (shrug, scap)
        off = self.leg['L'].H - self.R('root')
        off[0] = 0
        self.q[0], self.p[0] = base, hip - base @ off
        for b in ('spine05', 'spine04', 'spine03', 'spine02', 'spine01'):
            q = self.q[self.ix[self.bones[self.ix[b]]['parent']]]
            self.fk(b, rot(q @ Z, side / 5) @ rot(q @ Y, twist / 5) @ rot(q @ X, spine / 5))
        q = self.q[self.ix['spine01']]
        for b in ('neck01', 'neck02', 'neck03'):
            self.fk(b, rot(q @ Y, look / 4) @ rot(q @ X, neck / 3))
        self.fk('head', rot(q @ Y, look / 4) @ rot(q @ X, head))
        for s, g in SIDES:
            self.fk(f'pelvis.{s}')
            self.girdle(s, None)
            self.fk(f'upperarm01.{s}')
            self.fk(f'upperleg01.{s}')

    def girdle(self, s, u):
        """L'omoplate et le deltoïde suivent le bras."""
        g = 1 if s == 'L' else -1
        q = self.q[self.ix['spine01']]
        up, yy = q @ Z, q @ Y
        shrug, scap = self.gird
        own = rot(up, g * shrug) @ rot(yy, g * scap)
        if u is None:
            self.fk(f'clavicle.{s}', own)
            self.fk(f'shoulder01.{s}')
            return
        sw = between(q @ self.arm[s].u, u)
        el = unit(u) @ yy
        self.fk(f'clavicle.{s}', turn(log(sw) * clamp((el + .6) * .12, 0, .17)) @ own)
        self.fk(f'shoulder01.{s}', turn(log(sw) * .24))

    @staticmethod
    def ik(S, T, a, b, pole):
        d = T - S
        L = min(np.linalg.norm(d), (a + b) * .9995)
        d = unit(d)
        x = (a * a - b * b + L * L) / (2 * L)
        y = np.sqrt(max(0, a * a - x * x))
        p = pole - d * (pole @ d)
        p = unit(p if np.linalg.norm(p) > 1e-6 else np.cross(d, X))
        return unit(np.cross(p, d)), S + d * x + p * y, S + d * L

    @staticmethod
    def swing(parent, d0, d, full, k):
        return slerp(between(parent @ d0, d) @ parent, full, k)

    def solve_leg(self, s, ankle, foot, pole, toes=None, plantar=None):
        """foot : rotation du pied ; ou plantar : l'angle qu'il garde avec le tibia (pointe tendue si positif)."""
        l = self.leg[s]
        self.fk(f'upperleg01.{s}')
        S = self.at(f'upperleg01.{s}')
        h, J, E = self.ik(S, ankle, l.a, l.b, pole)
        q1, q2 = frame(l.u, l.hinge, J - S, h), frame(l.f, l.hinge, E - J, h)
        if plantar is not None:
            foot = rot(q2 @ X, plantar) @ q2
        pq = self.q[self.ix[f'pelvis.{s}']]
        self.set(f'upperleg01.{s}', self.swing(pq, l.u, J - S, q1, .5), l.H, S)
        self.set(f'upperleg02.{s}', q1, l.H, S)
        self.set(f'lowerleg01.{s}', q2, l.K, J)
        self.set(f'lowerleg02.{s}', q2, l.K, J)
        self.set(f'foot.{s}', foot, l.A, E)
        for i in range(1, 6):
            self.fk(f'toe{i}-1.{s}', rot(foot @ X, -toes) if toes else None)
            for j in range(2, 3 if i == 1 else 4):
                self.fk(f'toe{i}-{j}.{s}')
        return J, E

    def solve_arm(self, s, target, hand, pole, flat=False, curl=1.0):
        a = self.arm[s]
        W = target - hand @ ((a.palm if flat else a.grip) - a.W)
        self.fk(f'upperarm01.{s}')
        S = self.at(f'upperarm01.{s}')
        h, J, E = self.ik(S, W, a.a, a.b, pole)
        u, f = J - S, E - J
        q1, q2 = frame(a.u, a.hinge, u, h), frame(a.f, a.hinge, f, h)
        self.set(f'upperarm01.{s}', self.swing(self.q[self.ix[f'shoulder01.{s}']], a.u, u, q1, .45), a.S, S)
        self.set(f'upperarm02.{s}', q1, a.S, S)
        base = self.swing(hand, a.f, f, q2, 0)
        self.set(f'lowerarm01.{s}', self.swing(q2, a.f, f, base, .3), a.E, J)
        self.set(f'lowerarm02.{s}', self.swing(q2, a.f, f, base, .75), a.E, J)
        self.set(f'wrist.{s}', hand, a.W, E)
        self.fingers(s, hand, 0 if flat else curl)
        return S, J, E

    def fingers(self, s, hq, c):
        a, g = self.arm[s], 1 if s == 'L' else -1
        pal, d = hq @ a.pn, hq @ a.hd
        ax = unit(np.cross(d, pal))
        for i in range(1, 5):
            self.fk(f'metacarpal{i}.{s}')
        for i in range(2, 6):
            for j, k in enumerate((50, 80, 55) if c else (-16, -24, -18)):
                self.fk(f'finger{i}-{j + 1}.{s}', rot(ax, k * (c or 1)))
        self.fk(f'finger1-1.{s}', rot(d, g * (42 * c if c else -32)))
        for j in (2, 3):
            self.fk(f'finger1-{j}.{s}', rot(ax, 34 * c) if c else None)

    # ---- les mains
    def hand(self, s, d, palm):
        a = self.arm[s]
        return frame(a.hd, a.pn, d, palm)

    def grip(self, s, at, axis, palm, pole, curl=1.0, bend=0):
        """Main fermée sur une poignée (centre, axe, côté de la paume) ; le poignet reste droit, sauf bend."""
        axis = unit(axis)
        self.girdle(s, at - self.at(f'shoulder01.{s}'))
        f = unit(at - self.at(f'upperarm01.{s}'))
        for i in range(7):
            d = rot(axis, bend) @ f
            d = unit(d - axis * (d @ axis))
            p = unit(np.cross(axis, d))
            p = p if p @ palm > 0 else -p
            S, J, E = self.solve_arm(s, at, self.hand(s, d, p), pole, curl=curl)
            f = unit(E - J)
            if i < 3:
                self.girdle(s, J - S)
        return S, J, E

    def flat(self, s, at, d, palm, pole):
        """Main ouverte : la paume posée en `at`, doigts vers d."""
        d = unit(d)
        hq = self.hand(s, d, unit(palm - d * (palm @ d)))
        self.girdle(s, at - self.at(f'shoulder01.{s}'))
        for i in range(4):
            S, J, E = self.solve_arm(s, at, hq, pole, flat=True)
            self.girdle(s, J - S)
        return self.solve_arm(s, at, hq, pole, flat=True)

    def free(self, s, at, palm, pole, curl=0.0):
        """Main dans le prolongement de l'avant-bras."""
        self.girdle(s, at - self.at(f'shoulder01.{s}'))
        f = unit(at - self.at(f'upperarm01.{s}'))
        for i in range(6):
            p = palm - f * (palm @ f)
            S, J, E = self.solve_arm(s, at, self.hand(s, f, unit(p)), pole, flat=not curl, curl=curl or 1)
            f = unit(E - J)
            if i < 3:
                self.girdle(s, J - S)
        return S, J, E

    # ---- la peau (quaternions doubles : les plis gardent leur volume)
    def skin(self):
        q = quats(self.q)
        t = self.p - np.einsum('bij,bj->bi', self.q, self.h)
        x, y, z, w = q.T
        tx, ty, tz = t.T
        e = .5 * np.stack([tx * w + ty * z - tz * y, -tx * z + ty * w + tz * x, tx * y - ty * x + tz * w, -(tx * x + ty * y + tz * z)], 1)
        dq = np.concatenate([q, e], 1)[self.wi]
        sign = np.where(np.einsum('vkc,vc->vk', dq[:, :, :4], dq[:, 0, :4]) < 0, -1, 1)
        b = np.einsum('vkc,vk->vc', dq, self.ww * sign)
        b /= np.linalg.norm(b[:, :4], axis=1)[:, None]
        r, s = b[:, :3], b[:, 4:7]
        P = self.rest
        out = P + 2 * np.cross(r, np.cross(r, P) + b[:, 3:4] * P)
        out += 2 * (b[:, 3:4] * s - b[:, 7:8] * r + np.cross(r, s))
        i = self.ix['head']
        return out, self.head_v @ self.q[i].T + self.p[i]


def quats(m):
    """Matrices de rotation vers quaternions (x, y, z, w)."""
    k = np.zeros((len(m), 4, 4))
    a, b, c = m[:, 0], m[:, 1], m[:, 2]
    k[:, 0, 0], k[:, 1, 1], k[:, 2, 2], k[:, 3, 3] = a[:, 0] - b[:, 1] - c[:, 2], b[:, 1] - a[:, 0] - c[:, 2], c[:, 2] - a[:, 0] - b[:, 1], a[:, 0] + b[:, 1] + c[:, 2]
    for i, j, v in ((0, 1, a[:, 1] + b[:, 0]), (0, 2, a[:, 2] + c[:, 0]), (1, 2, b[:, 2] + c[:, 1]), (0, 3, c[:, 1] - b[:, 2]), (1, 3, a[:, 2] - c[:, 0]), (2, 3, b[:, 0] - a[:, 1])):
        k[:, i, j] = k[:, j, i] = v
    return np.linalg.eigh(k)[1][:, :, -1]


def normals(P, tri):
    n = np.cross(P[tri[:, 1]] - P[tri[:, 0]], P[tri[:, 2]] - P[tri[:, 0]])
    out = np.zeros_like(P)
    for k in range(3):
        for c in range(3):
            out[:, c] += np.bincount(tri[:, k], n[:, c], len(P))
    return out / np.maximum(1e-12, np.linalg.norm(out, axis=1))[:, None]
