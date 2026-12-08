"""Le dinosaure prêt à l'emploi : triangles, poids des os, poses de chaque animation. Repère du fichier (Y en haut)."""
import os
import sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dino_lire import Scene

def ears(points):
    """Découpe un polygone plan (liste de points 3D) en triangles : indices dans la liste."""
    n = len(points)
    if n == 3:
        return [(0, 1, 2)]
    p = np.array(points)
    # La normale du polygone (méthode de Newell), puis sa mise à plat.
    normal = np.zeros(3)
    for i in range(n):
        a, b = p[i], p[(i + 1) % n]
        normal += np.array([(a[1] - b[1]) * (a[2] + b[2]), (a[2] - b[2]) * (a[0] + b[0]), (a[0] - b[0]) * (a[1] + b[1])])
    length = np.linalg.norm(normal)
    if length < 1e-12:
        return [(0, i, i + 1) for i in range(1, n - 1)]
    normal /= length
    u = np.cross(normal, [1.0, 0, 0] if abs(normal[0]) < 0.9 else [0, 1.0, 0])
    u /= np.linalg.norm(u)
    v = np.cross(normal, u)
    flat = np.c_[p @ u, p @ v]
    def area2(a, b, c):
        return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    left = list(range(n))
    out = []
    guard = 0
    while len(left) > 3 and guard < 10000:
        guard += 1
        done = False
        for k in range(len(left)):
            i, j, l = left[k - 1], left[k], left[(k + 1) % len(left)]
            a, b, c = flat[i], flat[j], flat[l]
            if area2(a, b, c) <= 1e-12:
                continue
            inside = False
            for m in left:
                if m in (i, j, l):
                    continue
                q = flat[m]
                if area2(a, b, q) > 0 and area2(b, c, q) > 0 and area2(c, a, q) > 0:
                    inside = True
                    break
            if inside:
                continue
            out.append((i, j, l))
            left.pop(k)
            done = True
            break
        if not done:
            # Polygone dégénéré : on finit en éventail.
            out += [(left[0], left[i], left[i + 1]) for i in range(1, len(left) - 1)]
            left = []
            break
    if len(left) == 3:
        out.append(tuple(left))
    return out

class Dino:
    def __init__(self, path):
        s = Scene(path)
        self.scene = s
        owner, points, normals, polygons, poly_mat, names, colors = s.mesh()
        skin = s.skin()
        bind = skin[0][4] @ skin[0][3]
        self.fps = s.fps
        self.material_names, self.colors = names, colors
        # Les os qui déforment le maillage, dans l'ordre du fichier.
        self.bones = [b for b, *_ in skin]
        self.bone_names = [s.models[b].name for b in self.bones]
        self.link = np.array([l for *_, l in skin])
        weights = np.zeros((len(points), len(skin)))
        for j, (bone, idx, w, tr, link) in enumerate(skin):
            for i, x in zip(idx, w):
                weights[i, j] += x
        # Quatre os au plus par point, poids ramenés à un total de 1.
        top = np.argsort(-weights, axis=1)[:, :4]
        kept = np.take_along_axis(weights, top, axis=1)
        self.lost = float((weights.sum(1) - kept.sum(1)).max())
        kept /= kept.sum(1, keepdims=True)
        world = (bind @ np.c_[points, np.ones(len(points))].T).T[:, :3]
        rot3 = bind[:3, :3]
        nrm = normals @ np.linalg.inv(rot3)   # (R^-T n) écrit en lignes
        nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
        verts, index, tris, tri_mat = [], {}, [], []
        for poly, mat in zip(polygons, poly_mat):
            corners = []
            for point, corner in poly:
                key = (point, tuple(np.round(nrm[corner], 5)))
                if key not in index:
                    index[key] = len(verts)
                    verts.append((point, nrm[corner]))
                corners.append(index[key])
            for a, b, c in ears([world[p] for p, _ in poly]):
                tris.append((corners[a], corners[b], corners[c]))
                tri_mat.append(mat)
        self.positions = np.array([world[p] for p, _ in verts])
        self.normals = np.array([n for _, n in verts])
        self.joints = np.array([top[p] for p, _ in verts])
        self.weights = np.array([kept[p] for p, _ in verts])
        self.triangles = np.array(tris)
        self.triangle_material = np.array(tri_mat)
        self.clips = {}
        for name, start, stop, tracks in s.clips():
            short = name.split("|")[-1].split("_")[-1]
            times = np.concatenate([c[0] for by in tracks.values() for ch in by.values() for c in ch if c is not None])
            count = int(round((times.max() - times.min()) * s.fps)) + 1
            frames = np.zeros((count, len(self.bones), 4, 4))
            for f in range(count):
                world_now = s.world(s.pose(tracks, times.min() + f / s.fps))
                for j, b in enumerate(self.bones):
                    frames[f, j] = world_now[b]
            self.clips[short] = frames

    def skinned(self, frames_row):
        """Les points et les normales pour une pose (une matrice globale par os)."""
        inv = np.linalg.inv(self.link)
        m = np.einsum("jab,jbc->jac", frames_row, inv)
        p = np.c_[self.positions, np.ones(len(self.positions))]
        out = np.zeros((len(p), 3))
        nout = np.zeros((len(p), 3))
        for k in range(4):
            mk = m[self.joints[:, k]]
            out += self.weights[:, k:k + 1] * np.einsum("vab,vb->va", mk, p)[:, :3]
            nout += self.weights[:, k:k + 1] * np.einsum("vab,vb->va", mk[:, :3, :3], self.normals)
        nout /= np.linalg.norm(nout, axis=1, keepdims=True) + 1e-12
        return out, nout
