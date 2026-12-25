"""Retouches des images d'un modèle avant son export : effacer une inscription (une marque déposée, par exemple).

Une retouche est un couple (mode, rectangle), le rectangle en points de l'image d'origine (x0, y0, x1, y1) :
- « lettres » : efface les signes sombres du rectangle, sauf ceux qui touchent son bord (un trait qui le traverse) ;
- « lignes » : remplace chaque ligne du rectangle par un fondu entre ce qu'il y a à sa gauche et à sa droite ;
- « plat » : remplit le rectangle d'une couleur (pour une image de normales : (128, 128, 255), la surface lisse)."""
import numpy as np
from PIL import Image


def _box(values, radius):
    """La somme de chaque fenêtre carrée de côté 2 × radius + 1."""
    padded = np.pad(values, ((radius + 1, radius), (radius + 1, radius)) + ((0, 0),) * (values.ndim - 2))
    total = padded.cumsum(0).cumsum(1)
    size = 2 * radius + 1
    return total[size:, size:] - total[:-size, size:] - total[size:, :-size] + total[:-size, :-size]


def _grow(mask, steps):
    for _ in range(steps):
        wide = mask.copy()
        wide[1:] |= mask[:-1]; wide[:-1] |= mask[1:]; wide[:, 1:] |= mask[:, :-1]; wide[:, :-1] |= mask[:, 1:]
        mask = wide
    return mask


def letters(pixels, rect, dark=0.62):
    x0, y0, x1, y1 = rect
    area = pixels[y0:y1, x0:x1].astype(np.float64)
    light = area.mean(axis=2)
    # Sombre : nettement sous le fond du rectangle.
    ink = light < np.median(light) * dark
    # Ce qui touche le bord est un trait qui traverse le rectangle : il reste.
    kept = np.zeros_like(ink)
    kept[0], kept[-1], kept[:, 0], kept[:, -1] = ink[0], ink[-1], ink[:, 0], ink[:, -1]
    while True:
        wider = _grow(kept, 1) & ink
        if (wider == kept).all():
            break
        kept = wider
    erased = _grow(ink & ~kept, 3) & ~_grow(kept, 2)
    # Le fond : la moyenne des points voisins qui ne sont pas de l'encre.
    paper = ~_grow(ink, 3)
    weight = _box(paper.astype(np.float64), 14)
    ground = _box(area * paper[:, :, None], 14) / np.maximum(weight, 1)[:, :, None]
    area[erased] = ground[erased]
    pixels[y0:y1, x0:x1] = np.clip(np.round(area), 0, 255).astype(np.uint8)
    return int(erased.sum())


def lines(pixels, rect):
    x0, y0, x1, y1 = rect
    left = pixels[y0:y1, x0 - 6:x0].astype(np.float64).mean(axis=1)
    right = pixels[y0:y1, x1:x1 + 6].astype(np.float64).mean(axis=1)
    share = np.linspace(0, 1, x1 - x0)[None, :, None]
    pixels[y0:y1, x0:x1] = np.clip(np.round(left[:, None, :] * (1 - share) + right[:, None, :] * share), 0, 255).astype(np.uint8)
    return (x1 - x0) * (y1 - y0)


def flat(pixels, rect, color):
    x0, y0, x1, y1 = rect
    pixels[y0:y1, x0:x1] = np.array(color, dtype=np.uint8)
    return (x1 - x0) * (y1 - y0)


def apply(image, operations):
    """L'image retouchée. `operations` : une liste de (mode, rectangle) ou (mode, rectangle, couleur)."""
    pixels = np.array(image.convert("RGB"))
    for operation in operations:
        mode, rect = operation[0], operation[1]
        if mode == "lettres":
            letters(pixels, rect)
        elif mode == "lignes":
            lines(pixels, rect)
        elif mode == "plat":
            flat(pixels, rect, operation[2])
        else:
            raise SystemExit(f"retouche inconnue : {mode}")
    return Image.fromarray(pixels)
