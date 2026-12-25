"""Convertit un modèle NVIDIA SimReady en un fichier compact pour l'app (format « SIMR », petit-boutiste).

Le modèle est ramené aux conventions des objets exposés (1 de haut, posé sur y = 0, centré sur son axe), allégé
(moins de triangles, images plus petites) et rangé dans un seul fichier : images, matières, morceaux.

    python simready_export.py <dossier téléchargé> <fichier.simr> [--triangles 70000] [--tour 90] [--albedo 2048]
"""
import argparse, ctypes, io, os, struct, sys
import numpy as np
from PIL import Image
import meshoptimizer

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from simready_lire import read
import simready_retouche

VERSION = 1
GLASS, ROUGH_MAP, METAL_MAP, OCCLUSION_MAP = 1, 2, 4, 8
# Le plus grand rayon d'un objet autour de son axe, en hauteurs d'objet : celui des modèles importés dans l'app.
WIDEST = 0.42
# L'opacité donnée à un verre ou à un plastique translucide que le fichier laisse opaque.
GLASS_OPACITY = 0.35
Image.MAX_IMAGE_PIXELS = 300_000_000


def weld(positions, normals, uvs):
    """Des coins de triangles aux sommets : deux coins au même endroit, de même normale et de même coordonnée
    de texture, deviennent un seul sommet."""
    corners = np.concatenate([positions.reshape(-1, 3), normals.reshape(-1, 3), uvs.reshape(-1, 2)], axis=1)
    keys = np.concatenate([np.round(corners[:, :3] * 2e5), np.round(corners[:, 3:6] * 512), np.round(corners[:, 6:] * 16384)],
                          axis=1).astype(np.int64)
    _, first, inverse = np.unique(keys, axis=0, return_index=True, return_inverse=True)
    vertices = corners[first]
    return vertices[:, :3], vertices[:, 3:6], vertices[:, 6:], inverse.reshape(-1, 3).astype(np.uint32)


def drop_flat(positions, indices):
    """Sans les triangles réduits à un trait ou à un point."""
    a, b, c = positions[indices[:, 0]], positions[indices[:, 1]], positions[indices[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1)
    return indices[area > 1e-12]


def _native():
    """La fonction de la bibliothèque meshoptimizer qui allège un maillage en tenant compte des normales et des
    coordonnées de texture. Le paquet Python ne déclare pas ses arguments : ils le sont ici, d'après son en-tête C."""
    from meshoptimizer._loader import lib
    call = lib.meshopt_simplifyWithAttributes
    call.argtypes = [ctypes.POINTER(ctypes.c_uint), ctypes.POINTER(ctypes.c_uint), ctypes.c_size_t,
                     ctypes.POINTER(ctypes.c_float), ctypes.c_size_t, ctypes.c_size_t,
                     ctypes.POINTER(ctypes.c_float), ctypes.c_size_t, ctypes.POINTER(ctypes.c_float), ctypes.c_size_t,
                     ctypes.POINTER(ctypes.c_ubyte), ctypes.c_size_t, ctypes.c_float, ctypes.c_uint,
                     ctypes.POINTER(ctypes.c_float)]
    call.restype = ctypes.c_size_t
    return call


def simplify(positions, normals, uvs, indices, target, error):
    """Moins de triangles, en gardant la forme, les arêtes vives et les coutures de l'image. `error` : l'écart
    toléré, en parts de la taille du morceau."""
    if len(indices) <= target:
        return indices
    flat = np.ascontiguousarray(indices.reshape(-1), dtype=np.uint32)
    places = np.ascontiguousarray(positions, dtype=np.float32)
    attributes = np.ascontiguousarray(np.concatenate([normals, uvs], axis=1), dtype=np.float32)
    weights = np.array([0.5, 0.5, 0.5, 1.0, 1.0], dtype=np.float32)
    out = np.zeros_like(flat)
    as_uint, as_float = ctypes.POINTER(ctypes.c_uint), ctypes.POINTER(ctypes.c_float)
    count = _native()(out.ctypes.data_as(as_uint), flat.ctypes.data_as(as_uint), len(flat),
                      places.ctypes.data_as(as_float), len(places), 12,
                      attributes.ctypes.data_as(as_float), 20, weights.ctypes.data_as(as_float), len(weights),
                      None, int(target) * 3, float(error), meshoptimizer.SIMPLIFY_PRUNE, None)
    return out[:count].reshape(-1, 3)


def lighten(positions, normals, uvs, indices, target, error):
    """Allège jusqu'à `target` triangles qui se voient. Les toutes petites pièces (les trous d'une grille, des
    vis) finissent en éclats sans surface, qui sont retirés : la cible est alors relevée pour que les triangles
    restants soient bien ceux qui étaient permis."""
    if len(indices) <= target:
        return indices
    wanted, best = target, None
    for _ in range(5):
        kept = drop_flat(positions, simplify(positions, normals, uvs, indices, wanted, error))
        if best is None or abs(len(kept) - target) < abs(len(best) - target):
            best = kept
        if len(kept) >= 0.85 * target or wanted >= len(indices):
            break
        wanted = min(len(indices), int(wanted * target / max(1, len(kept))))
    return best


def compact(positions, normals, uvs, indices):
    """Sans les sommets qui ne servent plus, et les triangles rangés pour le processeur graphique."""
    used, inverse = np.unique(indices.reshape(-1), return_inverse=True)
    indices = inverse.reshape(-1, 3).astype(np.uint32)
    positions, normals, uvs = positions[used], normals[used], uvs[used]
    flat = np.ascontiguousarray(indices.reshape(-1))
    out = np.zeros_like(flat)
    meshoptimizer.optimize_vertex_cache(out, flat, vertex_count=len(positions))
    return positions, normals, uvs, out.reshape(-1, 3)


def tangents(positions, normals, uvs, indices):
    """La tangente de chaque sommet : la direction où la coordonnée u de l'image grandit, perpendiculaire à la
    normale ; et un signe, +1 si la direction où v grandit (vers le haut de l'image) est normale × tangente."""
    p0, p1, p2 = positions[indices[:, 0]], positions[indices[:, 1]], positions[indices[:, 2]]
    t0, t1, t2 = uvs[indices[:, 0]], uvs[indices[:, 1]], uvs[indices[:, 2]]
    e1, e2, d1, d2 = p1 - p0, p2 - p0, t1 - t0, t2 - t0
    det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    safe = np.where(np.abs(det) > 1e-20, det, 1)
    tan = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / safe[:, None]
    bit = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / safe[:, None]
    tan[np.abs(det) <= 1e-20] = 0
    bit[np.abs(det) <= 1e-20] = 0
    # Chaque triangle pèse de sa surface : les dérivées ci-dessus sont déjà des directions, on les remet à
    # l'échelle de la surface pour que les grands triangles comptent plus.
    area = np.linalg.norm(np.cross(e1, e2), axis=1)[:, None]
    def unit(v):
        n = np.linalg.norm(v, axis=1, keepdims=True)
        return v / np.where(n > 1e-20, n, 1)
    tan, bit = unit(tan) * area, unit(bit) * area
    sum_t, sum_b = np.zeros_like(positions), np.zeros_like(positions)
    for k in range(3):
        np.add.at(sum_t, indices[:, k], tan)
        np.add.at(sum_b, indices[:, k], bit)
    ortho = sum_t - normals * np.sum(normals * sum_t, axis=1, keepdims=True)
    length = np.linalg.norm(ortho, axis=1, keepdims=True)
    # Sans direction (un sommet dont l'image ne varie pas) : n'importe quelle perpendiculaire à la normale.
    spare = np.cross(normals, np.where(np.abs(normals[:, 0:1]) < 0.9, [[1.0, 0, 0]], [[0, 1.0, 0]]))
    ortho = np.where(length > 1e-12, ortho / np.where(length > 1e-12, length, 1), unit(spare))
    sign = np.where(np.sum(np.cross(normals, ortho) * sum_b, axis=1) < 0, -1.0, 1.0)
    return ortho, sign


def octahedral(v):
    """Une direction sur deux nombres entre -1 et 1 (projection sur un octaèdre déplié)."""
    v = v / np.maximum(np.abs(v).sum(axis=1, keepdims=True), 1e-20)
    x, y = v[:, 0].copy(), v[:, 1].copy()
    lower = v[:, 2] < 0
    fx = (1 - np.abs(y)) * np.where(x >= 0, 1, -1)
    fy = (1 - np.abs(x)) * np.where(y >= 0, 1, -1)
    x[lower], y[lower] = fx[lower], fy[lower]
    return np.stack([x, y], axis=1)


def octahedral_back(e):
    """L'inverse : des deux nombres à la direction."""
    z = 1 - np.abs(e[:, 0]) - np.abs(e[:, 1])
    t = np.clip(-z, 0, None)
    x = e[:, 0] + np.where(e[:, 0] >= 0, -t, t)
    y = e[:, 1] + np.where(e[:, 1] >= 0, -t, t)
    v = np.stack([x, y, z], axis=1)
    return v / np.linalg.norm(v, axis=1, keepdims=True)


def srgb(linear):
    linear = np.clip(np.asarray(linear, dtype=np.float64), 0, 1)
    return np.where(linear <= 0.0031308, linear * 12.92, 1.055 * linear ** (1 / 2.4) - 0.055)


def pad(out):
    while len(out) % 4:
        out += b"\0"


class Images:
    """Les images du fichier, chacune une seule fois."""

    def __init__(self, retouch=None):
        self.blobs, self.sizes, self.index, self.retouch = [], [], {}, retouch or {}

    def add(self, path, role, side):
        key = (os.path.realpath(path), role, side)
        if key in self.index:
            return self.index[key]
        image = Image.open(path)
        image = image.convert("RGB")
        if os.path.basename(path) in self.retouch:
            image = simready_retouche.apply(image, self.retouch[os.path.basename(path)])
        if max(image.size) > side:
            k = side / max(image.size)
            image = image.resize((max(1, round(image.width * k)), max(1, round(image.height * k))), Image.LANCZOS)
        data = io.BytesIO()
        # Les couleurs supportent d'être rangées en demi-définition ; les normales et les réglages (rugosité,
        # métal), non : leurs trois canaux n'ont rien à voir entre eux.
        if role == "color":
            image.save(data, "JPEG", quality=88, subsampling=2, optimize=True)
        else:
            image.save(data, "JPEG", quality=90, subsampling=0, optimize=True)
        self.index[key] = len(self.blobs)
        self.blobs.append(data.getvalue())
        self.sizes.append(image.size)
        return self.index[key]


def export(folder, target, triangles=70000, turn=0.0, albedo=2048, detail=1024, error=0.02, quiet=False, retouch=None):
    pieces, materials = read(folder)
    if not pieces:
        raise SystemExit("aucun maillage")

    # Les matières, une seule fois chacune : les mêmes réglages et les mêmes images sous des chemins différents
    # (un par exemplaire du maillage) sont la même matière.
    def identity(m):
        return (m["name"], repr(sorted((k, v["file"], v["channel"]) for k, v in m["textures"].items())),
                repr([m[k] for k in ("color", "roughness", "metallic", "opacity", "emissive")]))
    order, merged = [], {}
    for piece in pieces:
        key = identity(materials[piece.material]) if piece.material in materials else ("", "", "")
        if key not in merged:
            merged[key] = {"material": materials.get(piece.material), "positions": [], "normals": [], "uvs": []}
            order.append(key)
        merged[key]["positions"].append(piece.positions)
        merged[key]["normals"].append(piece.normals)
        merged[key]["uvs"].append(piece.uvs)

    # Ramené aux conventions des objets exposés : tourné pour se montrer de face, 1 de haut, posé sur y = 0,
    # centré sur son axe.
    angle = np.radians(turn)
    spin = np.array([[np.cos(angle), 0, np.sin(angle)], [0, 1, 0], [-np.sin(angle), 0, np.cos(angle)]])
    everything = np.concatenate([np.concatenate(merged[k]["positions"]).reshape(-1, 3) for k in order]) @ spin.T
    low, high = everything.min(0), everything.max(0)
    real = float(high[1] - low[1])
    centre = np.array([(low[0] + high[0]) / 2, low[1], (low[2] + high[2]) / 2])
    reach = float(np.hypot(everything[:, 0] - centre[0], everything[:, 2] - centre[2]).max())
    # Pas plus haut que 1, et pas plus large que le socle : un objet trapu est rapetissé pour y tenir en tournant.
    scale = 1 / max(real, reach / WIDEST)
    radius, height = reach * scale, real * scale
    total = sum(len(np.concatenate(merged[k]["positions"])) for k in order)

    images = Images(retouch)
    out_materials, out_pieces, report = [], [], []
    for key in order:
        group = merged[key]
        positions = (np.concatenate(group["positions"]).reshape(-1, 3) @ spin.T - centre) * scale
        normals = np.concatenate(group["normals"]).reshape(-1, 3) @ spin.T
        uvs = np.concatenate(group["uvs"]).reshape(-1, 2)
        positions, normals, uvs, indices = weld(positions.reshape(-1, 3, 3), normals.reshape(-1, 3, 3), uvs.reshape(-1, 3, 2))
        indices = drop_flat(positions, indices)
        before = len(indices)
        share = max(200, round(triangles * before / max(1, total)))
        indices = lighten(positions, normals, uvs, indices, share, error)
        positions, normals, uvs, indices = compact(positions, normals, uvs, indices)
        length = np.linalg.norm(normals, axis=1, keepdims=True)
        normals = normals / np.where(length > 1e-20, length, 1)
        tangent, sign = tangents(positions, normals, uvs, indices)

        material = group["material"] or {"name": "", "color": [0.8, 0.8, 0.8], "roughness": 0.5, "metallic": 0.0,
                                         "opacity": 1.0, "emissive": [0, 0, 0], "textures": {}, "glass": False}
        textures = material["textures"]
        flags = GLASS if material.get("glass") else 0
        color_image = images.add(textures["color"]["file"], "color", albedo) if "color" in textures else -1
        normal_image = images.add(textures["normal"]["file"], "normal", detail) if "normal" in textures else -1
        settings_image = -1
        for name, channel, flag in (("roughness", "g", ROUGH_MAP), ("metallic", "b", METAL_MAP), ("occlusion", "r", OCCLUSION_MAP)):
            if name in textures:
                if textures[name]["channel"] != channel:
                    raise SystemExit(f"{name} : canal {textures[name]['channel']} au lieu de {channel}")
                index = images.add(textures[name]["file"], "settings", detail)
                if settings_image not in (-1, index):
                    raise SystemExit("rugosité, métal et occlusion dans des images différentes")
                settings_image, flags = index, flags | flag
        tint = [1.0, 1.0, 1.0] if "color" in textures else material["color"]
        opacity = float(material.get("opacity", 1.0))
        if flags & GLASS:
            # La surface de secours du fichier donne parfois un verre opaque : il est rendu translucide.
            opacity = min(opacity, GLASS_OPACITY) if opacity < 0.99 else GLASS_OPACITY
            opacity = max(opacity, 0.12)
        rgba = [int(round(c * 255)) for c in srgb(tint)] + [int(round(opacity * 255))]
        glow = [int(round(c * 255)) for c in srgb(material.get("emissive", [0, 0, 0]))]
        out_materials.append(struct.pack("<4Bff4Biiii", *rgba, float(material["roughness"]) if "roughness" not in textures else 1.0,
                                         float(material["metallic"]) if "metallic" not in textures else 1.0, *glow, 0,
                                         color_image, normal_image, settings_image, flags))

        # Les morceaux : les places et les coordonnées de texture sur seize bits dans leur boîte, les normales et
        # les tangentes sur leur octaèdre.
        origin, span = positions.min(0), np.maximum(positions.max(0) - positions.min(0), 1e-9)
        uv_origin, uv_span = uvs.min(0), np.maximum(uvs.max(0) - uvs.min(0), 1e-9)
        wide = len(positions) > 65535
        blob = bytearray()
        blob += struct.pack("<IIII", len(out_materials) - 1, len(positions), len(indices) * 3, 4 if wide else 2)
        blob += struct.pack("<6f", *origin, *span) + struct.pack("<4f", *uv_origin, *uv_span)
        blob += np.round((positions - origin) / span * 65535).astype("<u2").tobytes()
        pad(blob)
        blob += np.round(octahedral(normals) * 32767).astype("<i2").tobytes()
        pad(blob)
        packed = np.round(octahedral(tangent) * 32767).astype(np.int32)
        # Le signe de la tangente est rangé dans le bit de poids faible de son premier nombre.
        packed[:, 0] = (packed[:, 0] & ~1) | (sign > 0)
        blob += packed.astype("<i2").tobytes()
        pad(blob)
        blob += np.round((uvs - uv_origin) / uv_span * 65535).astype("<u2").tobytes()
        pad(blob)
        blob += indices.astype("<u4" if wide else "<u2").tobytes()
        pad(blob)
        out_pieces.append(bytes(blob))
        report.append((material["name"], before, len(indices), len(positions)))

    out = bytearray()
    out += b"SIMR" + struct.pack("<IIIII", VERSION, len(images.blobs), len(out_materials), len(out_pieces), 0)
    out += struct.pack("<4f", radius, height, real, 0.0)
    for blob, size in zip(images.blobs, images.sizes):
        out += struct.pack("<III", size[0], size[1], len(blob)) + blob
        pad(out)
    for blob in out_materials:
        out += blob
    for blob in out_pieces:
        out += blob
    os.makedirs(os.path.dirname(os.path.abspath(target)), exist_ok=True)
    open(target, "wb").write(out)
    if not quiet:
        print(f"{os.path.basename(target)} : {len(out) / 1e6:.2f} Mo, hauteur réelle {real:.3f} m, hauteur {height:.3f}, rayon {radius:.3f}, "
              f"{sum(r[2] for r in report)} triangles (au lieu de {sum(r[1] for r in report)}), "
              f"{sum(r[3] for r in report)} sommets, images {[len(b) // 1000 for b in images.blobs]} ko")
        for name, before, after, vertices in report:
            print(f"    {name[:60]} : {before} -> {after} triangles, {vertices} sommets")
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("folder")
    parser.add_argument("target")
    parser.add_argument("--triangles", type=int, default=70000)
    parser.add_argument("--tour", type=float, default=0.0, help="degrés autour de la verticale, pour montrer l'objet de face")
    parser.add_argument("--albedo", type=int, default=2048)
    parser.add_argument("--detail", type=int, default=1024)
    parser.add_argument("--erreur", type=float, default=0.02)
    a = parser.parse_args()
    export(a.folder, a.target, a.triangles, a.tour, a.albedo, a.detail, a.erreur)
