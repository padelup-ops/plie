"""HÉLIUM : fabrique la texture des froissures du plastique (Assets.xcassets/Folds.imageset/folds.png).

Chaque point donne la pente du film : rouge pour x, vert pour y, 0,5 pour un film à plat. Le film froissé est fait de
facettes presque planes (cellules d'un pavage déformé), reliées par des arêtes, avec une ondulation plus large.

    python3 helium/tools/plis.py
"""
import json
import pathlib

import numpy as np
from PIL import Image

N = 640
rng = np.random.default_rng(11)


def smooth(field, k):
    """Flou gaussien, bords repliés."""
    f = np.fft.fftfreq(N)
    g = np.exp(-2 * (np.pi * k) ** 2 * (f[:, None] ** 2 + f[None, :] ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(field) * g))


def wave(k):
    w = smooth(rng.standard_normal((N, N)), k)
    return w / w.std()


yy, xx = np.mgrid[0:N, 0:N].astype(float)


def facets(cells, warp, stretch):
    """Pente presque constante par facette, avec une légère courbure dans chacune."""
    x = xx + wave(N / 16) * warp + wave(N / 40) * warp * 0.35
    y = (yy + wave(N / 16) * warp + wave(N / 40) * warp * 0.35) * stretch
    pts = rng.uniform(0, N, (cells, 2)) * [1, stretch]
    best = np.full((N, N), 1e9)
    who = np.zeros((N, N), int)
    for i, (px, py) in enumerate(pts):
        dx = np.abs(x - px)
        dx = np.minimum(dx, N - dx)
        dy = np.abs(y - py)
        dy = np.minimum(dy, N * stretch - dy)
        d = dx * dx + dy * dy
        m = d < best
        best[m] = d[m]
        who[m] = i
    ang = rng.uniform(0, 2 * np.pi, cells)
    amp = rng.uniform(0.15, 1.0, cells)
    size = np.sqrt(N * N * stretch / cells)
    gx = (np.cos(ang) * amp)[who] + (x - pts[who, 0]) / size * 0.35 * (np.abs(x - pts[who, 0]) < N / 2)
    gy = (np.sin(ang) * amp)[who] + (y - pts[who, 1]) / size * 0.35 * (np.abs(y - pts[who, 1]) < N * stretch / 2)
    return gx, gy


gx = np.zeros((N, N))
gy = np.zeros((N, N))
for cells, warp, stretch, weight, blur in ((46, 26, 1.5, 0.62, 2.4), (150, 14, 1.3, 0.34, 1.3)):
    a, b = facets(cells, warp, stretch)
    gx += smooth(a, blur) * weight
    gy += smooth(b, blur) * weight
h = wave(N / 26)
gx += np.gradient(h, axis=1) / np.gradient(h, axis=1).std() * 0.20
gy += np.gradient(h, axis=0) / np.gradient(h, axis=0).std() * 0.20
out = np.stack([gx, gy, np.zeros_like(gx)], -1)
out = np.clip(out / 1.25 * 0.5 + 0.5, 0, 1)
out[..., 2] = 0.5
dest = pathlib.Path(__file__).resolve().parent.parent / "Helium" / "Assets.xcassets" / "Folds.imageset"
dest.mkdir(parents=True, exist_ok=True)
Image.fromarray((out * 255).round().astype(np.uint8)).save(dest / "folds.png", optimize=True)
(dest / "Contents.json").write_text(json.dumps({"images": [{"idiom": "universal", "filename": "folds.png"}],
                                                "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")
print("folds.png", (dest / "folds.png").stat().st_size // 1024, "Ko")
