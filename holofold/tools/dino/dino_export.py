"""Écrit le fichier compact d'un dinosaure pour l'app (format « DINO », petit-boutiste)."""
import os
import colorsys, struct, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from dino_modele import Dino

def quaternion(m):
    t = m[0, 0] + m[1, 1] + m[2, 2]
    if t > 0:
        s = np.sqrt(t + 1) * 2
        q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s, 0.25 * s]
    elif m[0, 0] > m[1, 1] and m[0, 0] > m[2, 2]:
        s = np.sqrt(1 + m[0, 0] - m[1, 1] - m[2, 2]) * 2
        q = [0.25 * s, (m[0, 1] + m[1, 0]) / s, (m[0, 2] + m[2, 0]) / s, (m[2, 1] - m[1, 2]) / s]
    elif m[1, 1] > m[2, 2]:
        s = np.sqrt(1 + m[1, 1] - m[0, 0] - m[2, 2]) * 2
        q = [(m[0, 1] + m[1, 0]) / s, 0.25 * s, (m[1, 2] + m[2, 1]) / s, (m[0, 2] - m[2, 0]) / s]
    else:
        s = np.sqrt(1 + m[2, 2] - m[0, 0] - m[1, 1]) * 2
        q = [(m[0, 2] + m[2, 0]) / s, (m[1, 2] + m[2, 1]) / s, 0.25 * s, (m[1, 0] - m[0, 1]) / s]
    q = np.array(q)
    return q / np.linalg.norm(q)

def rebuild(t, q, s):
    x, y, z, w = q
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m = np.eye(4)
    m[:3, :3] = r * s
    m[:3, 3] = t
    return m

def lively(linear, boost):
    """De la couleur du fichier (linéaire, sombre) à une couleur d'écran plus vive."""
    srgb = [c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055 for c in linear]
    h, s, v = colorsys.rgb_to_hsv(*srgb)
    s, v = min(0.9, s * boost[0]), min(1.0, v * boost[1])
    return [int(round(c * 255)) for c in colorsys.hsv_to_rgb(h, s, v)]

def export(source, target, clips, events, boost=(1.5, 1.45), overrides=None):
    d = Dino(source)
    # Toutes les poses utilisées : le plus grand rayon autour de l'axe du plateau, le point le plus bas, le plus haut.
    lo, hi = d.positions.min(0), d.positions.max(0)
    center = np.array([(lo[0] + hi[0]) / 2, 0, (lo[2] + hi[2]) / 2])
    radius, low, high = 0.0, 1e9, -1e9
    for name in clips:
        for f in range(d.clips[name].shape[0]):
            p, _ = d.skinned(d.clips[name][f])
            q = p - center
            radius = max(radius, float(np.hypot(q[:, 0], q[:, 2]).max()))
            low, high = min(low, float(p[:, 1].min())), max(high, float(p[:, 1].max()))
    ground = float(lo[1])
    k = 1 / radius
    N = np.eye(4)
    N[:3, :3] *= k
    N[:3, 3] = -center * k
    N[1, 3] = -ground * k
    positions = (d.positions - center) * k
    positions[:, 1] = (d.positions[:, 1] - ground) * k
    link = np.einsum("ab,jbc->jac", N, d.link)
    inverse = np.linalg.inv(link)
    # Les triangles rangés par matière.
    order = np.argsort(d.triangle_material, kind="stable")
    tris = d.triangles[order]
    mats = d.triangle_material[order]
    used = sorted(set(int(m) for m in mats))
    out = bytearray()
    out += b"DINO" + struct.pack("<I", 1)
    out += struct.pack("<IIIII", len(positions), len(tris), len(d.bones), len(used), len(clips))
    out += struct.pack("<ffff", d.fps, float((hi[1] - ground) * k), float((low - ground) * k), float((high - ground) * k))
    for m in used:
        first = int(np.argmax(mats == m))
        count = int((mats == m).sum())
        rgb = (overrides or {}).get(d.material_names[m]) or lively(d.colors[m], boost)
        out += struct.pack("<BBBBII", rgb[0], rgb[1], rgb[2], 255, first, count)
        print("   matière", d.material_names[m], "#%02X%02X%02X" % tuple(rgb), count, "triangles")
    out += positions.astype("<f4").tobytes()
    out += d.normals.astype("<f4").tobytes()
    out += d.joints.astype("<u2").tobytes()
    out += d.weights.astype("<f4").tobytes()
    assert len(positions) < 65536
    out += tris.astype("<u2").tobytes()
    if (len(tris) * 3) % 2:
        out += b"\0\0"
    # Une matrice inverse de liaison par os, colonne par colonne.
    out += np.transpose(inverse, (0, 2, 1)).astype("<f4").tobytes()
    worst = 0.0
    for name in clips:
        frames = np.einsum("ab,fjbc->fjac", N, d.clips[name])
        ev = events.get(name, [])
        label = name.encode("ascii")
        label += b"\0" * (-len(label) % 4)
        out += struct.pack("<I", len(label)) + label
        out += struct.pack("<II", frames.shape[0], len(ev))
        for time, kind in ev:
            out += struct.pack("<fI", time, kind)
        table = np.zeros((frames.shape[0], frames.shape[1], 10), dtype="<f4")
        previous = [None] * frames.shape[1]
        for f in range(frames.shape[0]):
            for j in range(frames.shape[1]):
                m = frames[f, j]
                s = np.linalg.norm(m[:3, :3], axis=0)
                assert np.linalg.det(m[:3, :3]) > 0
                q = quaternion(m[:3, :3] / s)
                if previous[j] is not None and float(q @ previous[j]) < 0:
                    q = -q
                previous[j] = q
                table[f, j] = [*m[:3, 3], *q, *s]
                worst = max(worst, float(np.abs(rebuild(m[:3, 3], q, s) - m).max()))
        out += table.tobytes()
        print("   animation", name, frames.shape[0], "images", "%.3f s" % ((frames.shape[0] - 1) / d.fps), "repères", ev)
    open(target, "wb").write(out)
    print(target.split("/")[-1], len(out), "octets ; sommets", len(positions), "triangles", len(tris), "os", len(d.bones),
          "; hauteur %.3f" % ((hi[1] - ground) * k), "bas %.3f haut %.3f" % ((low - ground) * k, (high - ground) * k),
          "; écart de recomposition %.2e" % worst)
    # Des valeurs de contrôle pour les essais : quelques sommets déformés par une pose connue.
    name = clips[1]
    f = d.clips[name].shape[0] // 3
    p, _ = d.skinned(d.clips[name][f])
    p = (p - center) * k
    p[:, 1] = (d.skinned(d.clips[name][f])[0][:, 1] - ground) * k
    for v in (0, len(p) // 2, len(p) - 1):
        print("   contrôle", name, "image", f, "sommet", v, np.round(p[v], 5).tolist(), "au repos", np.round(positions[v], 5).tolist())

if __name__ == "__main__":
    # python3 dino_export.py <dossier des FBX de l'auteur> <dossier de sortie>
    src = sys.argv[1].rstrip("/") + "/"
    out = sys.argv[2]
    export(src + "FBX_Trex.fbx", out + "/trex.dino", ["Idle", "Attack", "Jump"],
           {"Attack": [(0.04, 0), (0.5, 1)], "Jump": [(0.667, 1)]},
           overrides={"Green": (0x5E, 0x9A, 0x4B), "LightGreen": (0xD9, 0xCF, 0x8A), "LightYellow": (0xF4, 0xE3, 0xB0),
                      "Red": (0xD4, 0x30, 0x3D), "Black": (0x14, 0x14, 0x14)})
    export(src + "FBX_Apatosaurus.fbx", out + "/diplodocus.dino", ["Idle", "Attack", "Jump"],
           {"Attack": [(0.0, 0), (0.833, 1)], "Jump": [(0.792, 1)]},
           overrides={"Brown": (0xB0, 0x86, 0x58), "Material": (0xE8, 0xD7, 0xA6)})
