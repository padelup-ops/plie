"""LUCARNE : dessine les ballons (aucun fichier externe).

python3 lucarne/tools/balls.py  ->  lucarne/Lucarne/Balls/ball-<nom>.png   la peau du ballon, à enrouler sur la sphère
                                    lucarne/Lucarne/Balls/skin-<nom>.png   sa vignette pour le menu

Le motif est celui d'un ballon cousu : 12 pentagones et 20 hexagones (un icosaèdre tronqué). Pour chaque point de la
sphère, on cherche le panneau le plus proche ; la couture passe là où deux panneaux sont à égale distance.
"""
import math
import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Lucarne", "Balls")

# nom : (hexagones, pentagones, coutures)
SKINS = {
    "classic": ((0xF6, 0xF6, 0xF2), (0x1B, 0x1D, 0x22), (0x9A, 0x9E, 0xA6)),
    "sunset": ((0xFF, 0xB2, 0x4A), (0x2A, 0x2F, 0x6B), (0xB8, 0x5A, 0x2A)),
    "mint": ((0xEC, 0xFF, 0xF4), (0x1F, 0xA8, 0x7A), (0x8F, 0xD6, 0xBB)),
    "retro": ((0xB8, 0x74, 0x3C), (0x8A, 0x4F, 0x26), (0x4A, 0x2A, 0x14)),
    "neon": ((0x16, 0x18, 0x22), (0x2B, 0xF5, 0xC8), (0xFF, 0x3D, 0xA8)),
    "gold": ((0xFF, 0xD7, 0x5E), (0xC9, 0x8A, 0x12), (0xFF, 0xF2, 0xB8)),
}


def centers():
    """Les centres des 12 pentagones (sommets d'un icosaèdre) et des 20 hexagones (centres de ses faces)."""
    phi = (1 + math.sqrt(5)) / 2
    verts = []
    for a in (-1, 1):
        for b in (-phi, phi):
            verts += [(0, a, b), (a, b, 0), (b, 0, a)]
    verts = np.array(verts, dtype=float)
    verts /= np.linalg.norm(verts, axis=1)[:, None]
    edge = min(np.linalg.norm(verts[0] - v) for v in verts[1:])
    faces = []
    n = len(verts)
    for i in range(n):
        for j in range(i + 1, n):
            for k in range(j + 1, n):
                if all(abs(np.linalg.norm(verts[p] - verts[q]) - edge) < 1e-6 for p, q in ((i, j), (j, k), (i, k))):
                    c = verts[i] + verts[j] + verts[k]
                    faces.append(c / np.linalg.norm(c))
    return verts, np.array(faces)


PENTA, HEXA = centers()


def shade(points, skin):
    """La couleur de chaque point de la sphère (points : tableau (..., 3) de vecteurs de longueur 1)."""
    hexa, penta, seam = (np.array(c, dtype=float) for c in SKINS[skin])
    flat = points.reshape(-1, 3)
    # L'angle à chaque centre, ramené à la taille du panneau : un pentagone est plus petit qu'un hexagone.
    dp = np.arccos(np.clip(flat @ PENTA.T, -1, 1)) / 0.365
    dh = np.arccos(np.clip(flat @ HEXA.T, -1, 1)) / 0.412
    both = np.concatenate([dp, dh], axis=1)
    order = np.sort(both, axis=1)
    nearest = np.argmin(both, axis=1)
    color = np.where((nearest < len(PENTA))[:, None], penta, hexa)
    # La couture : là où les deux panneaux les plus proches sont à égale distance.
    line = np.clip(1 - (order[:, 1] - order[:, 0]) / 0.07, 0, 1)[:, None]
    color = color * (1 - line) + seam * line
    return color.reshape(points.shape)


def texture(skin, width=1024):
    """La peau à plat : la longitude en travers, la latitude de haut en bas."""
    height = width // 2
    lon = (np.arange(width) + 0.5) / width * 2 * np.pi
    lat = (np.arange(height) + 0.5) / height * np.pi
    lon, lat = np.meshgrid(lon, lat)
    points = np.stack([np.sin(lat) * np.cos(lon), np.cos(lat), np.sin(lat) * np.sin(lon)], axis=-1)
    return Image.fromarray(shade(points, skin).astype("uint8"), "RGB")


def thumbnail(skin, side=256):
    """La vignette : le ballon vu de face, éclairé d'en haut à gauche, sur fond transparent."""
    big = side * 2
    u = (np.arange(big) + 0.5) / big * 2 - 1
    x, y = np.meshgrid(u, -u)
    r2 = (x * x + y * y) / 0.92 ** 2
    inside = r2 < 1
    z = np.sqrt(np.clip(1 - r2, 0, 1))
    normal = np.stack([x / 0.92, y / 0.92, z], axis=-1)
    # Le ballon est un peu tourné, pour ne pas montrer un pentagone pile au centre.
    a, b = 0.45, 0.3
    turn = np.array([[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]]) @ \
        np.array([[1, 0, 0], [0, math.cos(b), -math.sin(b)], [0, math.sin(b), math.cos(b)]])
    points = normal @ turn.T
    points /= np.maximum(1e-9, np.linalg.norm(points, axis=-1))[..., None]
    color = shade(points, skin)
    light = np.array([-0.45, 0.6, 0.66])
    light /= np.linalg.norm(light)
    lit = np.clip(normal @ light, 0, 1)
    color = color * (0.42 + 0.68 * lit)[..., None] + 255 * (np.clip(lit, 0, 1) ** 28)[..., None] * 0.35
    rgba = np.zeros((big, big, 4))
    rgba[..., :3] = np.clip(color, 0, 255)
    rgba[..., 3] = np.where(inside, 255, 0)
    return Image.fromarray(rgba.astype("uint8"), "RGBA").resize((side, side), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    for skin in SKINS:
        texture(skin).save(os.path.join(OUT, f"ball-{skin}.png"), optimize=True)
        thumbnail(skin).save(os.path.join(OUT, f"skin-{skin}.png"), optimize=True)
        print("écrit", skin)


if __name__ == "__main__":
    main()
