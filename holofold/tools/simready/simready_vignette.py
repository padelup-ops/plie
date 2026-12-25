"""Dessine la vignette ronde d'un objet à partir de son fichier « .simr » : ce que l'app montre dans sa galerie.

    python simready_vignette.py <fichier.simr> <vignette.jpg> [tour] [hauteur du regard] [côté]

L'objet est vu de trois quarts, cadré pour remplir l'image, sur un fond sombre. Le verre laisse voir ce qu'il y a
derrière lui : une part de ses points seulement est dessinée, à la mesure de son opacité."""
import io, os, sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from simready_verif import GLASS, load


def picture(model, turn=-28.0, rise=16.0, out=176, over=4, density=6.0, fill=0.8):
    side = out * over
    a, e = np.radians(turn), np.radians(rise)
    spin = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    tilt = np.array([[1, 0, 0], [0, np.cos(e), -np.sin(e)], [0, np.sin(e), np.cos(e)]])
    view = tilt @ spin
    key = np.array([0.45, 0.7, 0.55]); key /= np.linalg.norm(key)
    rim = np.array([-0.6, 0.3, -0.5]); rim /= np.linalg.norm(rim)
    rng = np.random.default_rng(11)
    # Le cadre : l'objet entier, vu de là, au milieu de l'image.
    every = np.concatenate([piece["positions"] for piece in model["pieces"]]) @ view.T
    low, high = every[:, :2].min(axis=0), every[:, :2].max(axis=0)
    scale = side * fill / max(high - low)
    middle = (low + high) / 2
    xs, ys, zs, colors = [], [], [], []
    veil = rng.random((side, side))
    for piece in model["pieces"]:
        material = model["materials"][piece["material"]]
        p, n, t, idx = piece["positions"] @ view.T, piece["normals"] @ view.T, piece["uvs"], piece["indices"]
        p0, p1, p2 = p[idx[:, 0]], p[idx[:, 1]], p[idx[:, 2]]
        area = np.linalg.norm(np.cross(p1 - p0, p2 - p0)[:, :2], axis=1) / 2 + np.abs(np.cross(p1 - p0, p2 - p0)[:, 2]) / 2
        count = np.maximum(1, np.ceil(area * scale * scale * density)).astype(np.int64)
        which = np.repeat(np.arange(len(idx)), count)
        glass = bool(material["flags"] & GLASS)
        u, v = rng.random(len(which)), rng.random(len(which))
        over_edge = u + v > 1
        u[over_edge], v[over_edge] = 1 - u[over_edge], 1 - v[over_edge]
        w = 1 - u - v
        tri = idx[which]
        place = p[tri[:, 0]] * w[:, None] + p[tri[:, 1]] * u[:, None] + p[tri[:, 2]] * v[:, None]
        normal = n[tri[:, 0]] * w[:, None] + n[tri[:, 1]] * u[:, None] + n[tri[:, 2]] * v[:, None]
        normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
        # Tout est visible des deux côtés : la normale regarde le spectateur.
        normal[normal[:, 2] < 0] *= -1
        uv = t[tri[:, 0]] * w[:, None] + t[tri[:, 1]] * u[:, None] + t[tri[:, 2]] * v[:, None]
        if material["color"] >= 0:
            image = np.asarray(Image.open(io.BytesIO(model["images"][material["color"]]["data"])).convert("RGB").resize((512, 512), Image.LANCZOS),
                               dtype=np.float32) / 255
            h, wd = image.shape[:2]
            col = np.clip(((uv[:, 0] % 1) * wd).astype(np.int64), 0, wd - 1)
            row = np.clip(((1 - uv[:, 1] % 1) * h).astype(np.int64), 0, h - 1)
            base = image[row, col]
        else:
            base = np.tile(np.array(material["tint"][:3], dtype=np.float32) / 255, (len(which), 1))
        shade = 0.34 + 0.74 * np.clip(normal @ (view @ key), 0, 1) + 0.22 * np.clip(normal @ (view @ rim), 0, 1) ** 2
        lit = base * shade[:, None]
        px = np.clip(((place[:, 0] - middle[0]) * scale + side / 2).astype(np.int64), 0, side - 1)
        py = np.clip((side / 2 - (place[:, 1] - middle[1]) * scale).astype(np.int64), 0, side - 1)
        if glass:
            # Un point d'image sur quelques-uns seulement reçoit le verre : réduite, l'image le montre translucide.
            kept = veil[py, px] < material["tint"][3] / 255
            px, py, place, lit = px[kept], py[kept], place[kept], lit[kept] * 0.35 + 0.4
        xs.append(px); ys.append(py); zs.append(place[:, 2]); colors.append(lit)
    px, py, z, c = np.concatenate(xs), np.concatenate(ys), np.concatenate(zs), np.concatenate(colors)
    order = np.argsort(z, kind="stable")
    # Le fond : sombre, un peu plus clair derrière l'objet.
    grid = (np.indices((side, side)).astype(np.float32) + 0.5) / side - 0.5
    away = np.sqrt(grid[1] ** 2 + (grid[0] + 0.08) ** 2)
    glow = np.clip(1 - away / 0.62, 0, 1)[:, :, None] ** 1.6
    canvas = np.array([0.035, 0.04, 0.06], dtype=np.float32) + glow * np.array([0.13, 0.15, 0.2], dtype=np.float32)
    canvas[py[order], px[order]] = c[order]
    big = Image.fromarray((np.clip(canvas, 0, 1) * 255).astype(np.uint8))
    return big.resize((out, out), Image.LANCZOS)


if __name__ == "__main__":
    model = load(sys.argv[1])
    turn = float(sys.argv[3]) if len(sys.argv) > 3 else -28.0
    rise = float(sys.argv[4]) if len(sys.argv) > 4 else 16.0
    out = int(sys.argv[5]) if len(sys.argv) > 5 else 176
    picture(model, turn, rise, out).save(sys.argv[2], quality=86)
