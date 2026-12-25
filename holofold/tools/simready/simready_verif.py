"""Relit un fichier « SIMR » comme le fait le code Swift et en tire une image de contrôle.

    python simready_verif.py <fichier.simr> <image.png> [tour en degrés] [hauteur du regard en degrés]

L'image est un rendu sommaire (des points semés sur les triangles, la couleur de l'image, un éclairage simple) :
elle sert à vérifier la forme allégée, le sens des faces et le placement de l'image, pas à juger des matières."""
import io, struct, sys
import numpy as np
from PIL import Image

GLASS, ROUGH_MAP, METAL_MAP, OCCLUSION_MAP = 1, 2, 4, 8


def octahedral_back(e):
    z = 1 - np.abs(e[:, 0]) - np.abs(e[:, 1])
    t = np.clip(-z, 0, None)
    x = e[:, 0] + np.where(e[:, 0] >= 0, -t, t)
    y = e[:, 1] + np.where(e[:, 1] >= 0, -t, t)
    v = np.stack([x, y, z], axis=1)
    return v / np.linalg.norm(v, axis=1, keepdims=True)


def load(path):
    b = open(path, "rb").read()
    assert b[:4] == b"SIMR", "pas un fichier SIMR"
    version, n_images, n_materials, n_pieces, _ = struct.unpack_from("<5I", b, 4)
    assert version == 1, version
    radius, height, real, _ = struct.unpack_from("<4f", b, 24)
    at = 40
    def align():
        nonlocal at
        at = (at + 3) & ~3
    images = []
    for _ in range(n_images):
        w, h, length = struct.unpack_from("<3I", b, at); at += 12
        images.append({"size": (w, h), "data": b[at:at + length]}); at += length
        align()
    materials = []
    for _ in range(n_materials):
        r, g, bl, a, rough, metal, er, eg, eb, _, color, normal, settings, flags = struct.unpack_from("<4Bff4Biiii", b, at); at += 32
        materials.append({"tint": (r, g, bl, a), "roughness": rough, "metallic": metal, "glow": (er, eg, eb),
                          "color": color, "normal": normal, "settings": settings, "flags": flags})
    pieces = []
    for _ in range(n_pieces):
        material, nv, ni, width_of_index = struct.unpack_from("<4I", b, at); at += 16
        origin = np.array(struct.unpack_from("<3f", b, at)); span = np.array(struct.unpack_from("<3f", b, at + 12)); at += 24
        uv_origin = np.array(struct.unpack_from("<2f", b, at)); uv_span = np.array(struct.unpack_from("<2f", b, at + 8)); at += 16
        positions = np.frombuffer(b, "<u2", nv * 3, at).reshape(nv, 3) / 65535 * span + origin; at += nv * 6; align()
        normals = octahedral_back(np.frombuffer(b, "<i2", nv * 2, at).reshape(nv, 2) / 32767); at += nv * 4; align()
        packed = np.frombuffer(b, "<i2", nv * 2, at).reshape(nv, 2); at += nv * 4; align()
        sign = np.where(packed[:, 0] & 1, 1.0, -1.0)
        tangents = octahedral_back(packed / 32767)
        uvs = np.frombuffer(b, "<u2", nv * 2, at).reshape(nv, 2) / 65535 * uv_span + uv_origin; at += nv * 4; align()
        kind = "<u4" if width_of_index == 4 else "<u2"
        indices = np.frombuffer(b, kind, ni, at).reshape(-1, 3).astype(np.int64); at += ni * width_of_index; align()
        assert indices.max() < nv
        pieces.append({"material": material, "positions": positions, "normals": normals, "tangents": tangents, "sign": sign,
                       "uvs": uvs, "indices": indices})
    assert at == len(b), (at, len(b))
    return {"radius": radius, "height": height, "real": real, "images": images, "materials": materials, "pieces": pieces}


def render(model, turn=30.0, rise=20.0, side=900, density=2.2):
    a, e = np.radians(turn), np.radians(rise)
    spin = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    tilt = np.array([[1, 0, 0], [0, np.cos(e), -np.sin(e)], [0, np.sin(e), np.cos(e)]])
    view = tilt @ spin
    light = np.array([0.35, 0.75, 0.55]); light /= np.linalg.norm(light)
    rng = np.random.default_rng(5)
    xs, ys, zs, colors = [], [], [], []
    scale = side * 0.8
    for piece in model["pieces"]:
        material = model["materials"][piece["material"]]
        p, n, t, idx = piece["positions"] @ view.T, piece["normals"] @ view.T, piece["uvs"], piece["indices"]
        p0, p1, p2 = p[idx[:, 0]], p[idx[:, 1]], p[idx[:, 2]]
        area = np.linalg.norm(np.cross(p1 - p0, p2 - p0), axis=1) / 2
        count = np.maximum(1, np.ceil(area * scale * scale * density)).astype(np.int64)
        which = np.repeat(np.arange(len(idx)), count)
        u, v = rng.random(len(which)), rng.random(len(which))
        over = u + v > 1
        u[over], v[over] = 1 - u[over], 1 - v[over]
        w = 1 - u - v
        tri = idx[which]
        place = p[tri[:, 0]] * w[:, None] + p[tri[:, 1]] * u[:, None] + p[tri[:, 2]] * v[:, None]
        normal = n[tri[:, 0]] * w[:, None] + n[tri[:, 1]] * u[:, None] + n[tri[:, 2]] * v[:, None]
        normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
        uv = t[tri[:, 0]] * w[:, None] + t[tri[:, 1]] * u[:, None] + t[tri[:, 2]] * v[:, None]
        if material["color"] >= 0:
            image = np.asarray(Image.open(io.BytesIO(model["images"][material["color"]]["data"])).convert("RGB"), dtype=np.float32) / 255
            h, wd = image.shape[:2]
            # v vers le haut de l'image dans le fichier : la ligne 0 de l'image est son haut.
            col = np.clip(((uv[:, 0] % 1) * wd).astype(np.int64), 0, wd - 1)
            row = np.clip(((1 - uv[:, 1] % 1) * h).astype(np.int64), 0, h - 1)
            base = image[row, col]
        else:
            base = np.tile(np.array(material["tint"][:3], dtype=np.float32) / 255, (len(which), 1))
        facing = normal[:, 2] > 0
        shade = 0.28 + 0.72 * np.clip(np.abs(normal @ (view @ light)), 0, 1)
        lit = base * shade[:, None]
        if material["flags"] & GLASS:
            lit = lit * 0.5 + 0.25
        lit[~facing] *= 0.55
        xs.append(place[:, 0]); ys.append(place[:, 1]); zs.append(place[:, 2]); colors.append(lit)
    x, y, z, c = np.concatenate(xs), np.concatenate(ys), np.concatenate(zs), np.concatenate(colors)
    px = np.clip((x * scale + side / 2).astype(np.int64), 0, side - 1)
    py = np.clip((side * 0.93 - y * scale).astype(np.int64), 0, side - 1)
    order = np.argsort(z, kind="stable")
    canvas = np.full((side, side, 3), 0.11, dtype=np.float32)
    canvas[py[order], px[order]] = c[order]
    return Image.fromarray((np.clip(canvas, 0, 1) ** (1 / 1.0) * 255).astype(np.uint8))


if __name__ == "__main__":
    model = load(sys.argv[1])
    turn = float(sys.argv[3]) if len(sys.argv) > 3 else 30.0
    rise = float(sys.argv[4]) if len(sys.argv) > 4 else 20.0
    render(model, turn, rise).save(sys.argv[2])
    triangles = sum(len(p["indices"]) for p in model["pieces"])
    print(f"{sys.argv[1]} : {len(model['pieces'])} morceaux, {triangles} triangles, rayon {model['radius']:.3f}, hauteur "
          f"{model['height']:.3f}, hauteur réelle {model['real']:.3f} m, images {[i['size'] for i in model['images']]}")
