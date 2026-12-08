"""Rejoue en Python ce que fait le code Swift (lecture du fichier, poses, numéro) pour vérifier les seuils des essais."""
import struct, sys
import numpy as np

def load(path):
    b = open(path, "rb").read()
    assert b[:4] == b"DINO"
    ver, nv, nt, nb, nm, nc = struct.unpack_from("<6I", b, 4)
    fps, height, low, high = struct.unpack_from("<4f", b, 28)
    at = 44
    mats = []
    for _ in range(nm):
        r, g, bl, a, first, count = struct.unpack_from("<4BII", b, at); at += 12
        mats.append((r, g, bl, first, count))
    pos = np.frombuffer(b, "<f4", nv * 3, at).reshape(nv, 3); at += nv * 12
    nor = np.frombuffer(b, "<f4", nv * 3, at).reshape(nv, 3); at += nv * 12
    joi = np.frombuffer(b, "<u2", nv * 4, at).reshape(nv, 4); at += nv * 8
    wei = np.frombuffer(b, "<f4", nv * 4, at).reshape(nv, 4); at += nv * 16
    idx = np.frombuffer(b, "<u2", nt * 3, at).reshape(nt, 3); at += nt * 6
    if (nt * 3) % 2: at += 2
    inv = np.frombuffer(b, "<f4", nb * 16, at).reshape(nb, 4, 4).transpose(0, 2, 1); at += nb * 64
    clips = []
    for _ in range(nc):
        (ln,) = struct.unpack_from("<I", b, at); at += 4
        name = b[at:at + ln].split(b"\0")[0].decode(); at += ln
        nf, ne = struct.unpack_from("<II", b, at); at += 8
        ev = []
        for _ in range(ne):
            ev.append(struct.unpack_from("<fI", b, at)); at += 8
        poses = np.frombuffer(b, "<f4", nf * nb * 10, at).reshape(nf, nb, 10); at += nf * nb * 40
        clips.append((name, nf, ev, poses))
    assert at == len(b), (at, len(b))
    return dict(nv=nv, nt=nt, nb=nb, fps=fps, height=height, low=low, high=high, mats=mats, pos=pos, nor=nor, joi=joi, wei=wei,
                idx=idx, inv=inv, clips=clips)

def slerp(a, b, t):
    d = float(a @ b)
    if d < 0: b, d = -b, -d
    if d > 0.9995:
        q = a + (b - a) * t
        return q / np.linalg.norm(q)
    th = np.arccos(d)
    return (np.sin((1 - t) * th) * a + np.sin(t * th) * b) / np.sin(th)

def mix(p, q, t):
    return np.concatenate([p[:3] + (q[:3] - p[:3]) * t, slerp(p[3:7], q[3:7], t), p[7:] + (q[7:] - p[7:]) * t])

def clip_pose(m, c, time):
    name, nf, ev, poses = m["clips"][c]
    exact = max(0.0, min(nf - 1.0, time * m["fps"]))
    f0 = int(np.floor(exact)); f1 = min(nf - 1, f0 + 1)
    if f0 == f1: return poses[f0].astype(float)
    return np.array([mix(poses[f0, j].astype(float), poses[f1, j].astype(float), exact - f0) for j in range(m["nb"])])

def matrix(p):
    x, y, z, w = p[3:7]
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    M = np.eye(4); M[:3, :3] = r * p[7:]; M[:3, 3] = p[:3]
    return M

def skinned(m, mats, v):
    rest = np.append(m["pos"][v].astype(float), 1)
    out = np.zeros(4)
    for k in range(4):
        j = m["joi"][v, k]
        out += m["wei"][v, k] * (mats[j] @ m["inv"][j].astype(float) @ rest)
    return out[:3]

class Script:
    def __init__(self, m, order=("Idle", "Attack", "Idle", "Jump")):
        self.steps, self.marks, self.period, self.fade = [], [], 0.0, 0.18
        names = [c[0] for c in m["clips"]]
        for n in order:
            c = names.index(n)
            length = (m["clips"][c][1] - 1) / m["fps"]
            for t, k in m["clips"][c][2]:
                if 0 <= t < length: self.marks.append((self.period + t, k))
            self.steps.append((c, self.period, length)); self.period += length
    def place(self, t):
        u = t % self.period
        i = max(k for k, s in enumerate(self.steps) if s[1] <= u)
        return i, u - self.steps[i][1]
    def poses(self, m, t):
        i, local = self.place(t)
        now = clip_pose(m, self.steps[i][0], local)
        if local >= self.fade: return now
        b = self.steps[i - 1]
        end = clip_pose(m, b[0], b[2])
        x = local / self.fade; s = x * x * (3 - 2 * x)
        return np.array([mix(end[j], now[j], s) for j in range(m["nb"])])

for path, frame, checks in [
    (sys.argv[1] + "/trex.dino", 9, {0: [-0.05645, 0.79045, 0.70269], 1716: [0.09655, 0.2519, -0.49977], 3431: [-0.07684, 0.59944, 0.64203]}),
    (sys.argv[1] + "/diplodocus.dino", 15, {0: [0.11101, 0.15303, 0.13962], 1435: [-0.00336, 0.15352, 0.14234], 2869: [-0.07474, 0.18509, -0.13791]})]:
    m = load(path)
    print(path.split("/")[-1], "matières", m["mats"], "clips", [(c[0], c[1], c[2]) for c in m["clips"]])
    assert m["joi"].max() < m["nb"] and m["idx"].max() < m["nv"]
    print("  somme des poids", m["wei"].sum(1).min(), m["wei"].sum(1).max(), "quaternions", np.linalg.norm(m["clips"][0][3][:, :, 3:7], axis=2).min())
    # Pose de liaison, inverse en simple précision.
    bind = [np.linalg.inv(m["inv"][j].astype(np.float32)).astype(np.float32).astype(float) for j in range(m["nb"])]
    worst = max(np.linalg.norm(skinned(m, bind, v) - m["pos"][v]) for v in range(0, m["nv"], 37))
    print("  pose de liaison : écart max %.2e" % worst)
    mats = [matrix(p) for p in clip_pose(m, 1, frame / 24)]
    for v, want in checks.items():
        print("  sommet", v, "écart %.2e" % np.linalg.norm(skinned(m, mats, v) - np.array(want)))
    s = Script(m)
    print("  période %.4f" % s.period, "étapes", [(a, round(b, 4), round(c, 4)) for a, b, c in s.steps], "repères", [(round(t, 3), k) for t, k in s.marks])
    prev = s.poses(m, 0); widest = 0; where = 0
    for k in range(1, int(s.period * 120) + 1):
        now = s.poses(m, k / 120)
        d = np.linalg.norm(now[:, :3] - prev[:, :3], axis=1).max()
        if d > widest: widest, where = d, k / 120
        prev = now
    print("  plus grand déplacement d'un os en 1/120 s : %.4f à %.2f s" % (widest, where))
    # Saut sans fondu, pour comparaison.
    for i in range(len(s.steps)):
        b = s.steps[i - 1]
        gap = np.linalg.norm(clip_pose(m, b[0], b[2])[:, :3] - clip_pose(m, s.steps[i][0], 0)[:, :3], axis=1).max()
        print("   écart entre la fin de l'étape", (i - 1) % len(s.steps), "et le début de", i, ": %.4f" % gap)
