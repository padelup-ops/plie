"""LUCARNE : fabrique le grain de la pelouse et les gradins (aucun fichier externe).

python3 lucarne/tools/grass.py  ->  lucarne/Lucarne/Art/grass.png    le grain de l'herbe, en gris, qui se répète sans raccord
                                    lucarne/Lucarne/Art/stand.png    un pan de tribune : des rangées de sièges et un public clairsemé (le jeu l'assombrit le soir)

Le grain est gris autour du gris moyen : le jeu le pose par-dessus la couleur de la pelouse (mode « overlay »),
ce qui éclaircit et assombrit l'herbe brin par brin sans changer sa teinte.
"""
import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Lucarne", "Art")
rng = np.random.default_rng(5)


def smooth(side, radius):
    """Du bruit lissé, qui se raccorde d'un bord à l'autre (filtré dans le domaine des fréquences)."""
    spectrum = np.fft.fft2(rng.standard_normal((side, side)))
    fx = np.fft.fftfreq(side)[:, None]
    fy = np.fft.fftfreq(side)[None, :]
    spectrum *= np.exp(-(fx * fx + fy * fy) * (2 * np.pi * radius) ** 2 / 2)
    out = np.real(np.fft.ifft2(spectrum))
    return out / (np.std(out) + 1e-9)


def grass(side=512):
    # Des brins : du bruit fin étiré dans le sens de la tonte, plus des touffes et de grandes nuances.
    blades = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((side, side))) *
                                  np.exp(-((np.fft.fftfreq(side)[:, None] * 2 * np.pi * 1.6) ** 2 +
                                           (np.fft.fftfreq(side)[None, :] * 2 * np.pi * 0.5) ** 2) / 2)))
    blades /= np.std(blades)
    value = 0.5 + 0.06 * blades + 0.035 * smooth(side, 3) + 0.03 * smooth(side, 11)
    return Image.fromarray((np.clip(value, 0, 1) * 255).astype("uint8"), "L")


def stand(width=512, height=256):
    """Des rangées de sièges sombres, des allées, et un public clairsemé aux couleurs éteintes."""
    img = np.zeros((height, width, 3))
    img[:] = (0x1C, 0x22, 0x2E)
    row = 16
    people = [(0xB8, 0xBC, 0xC6), (0x8C, 0x9A, 0xB0), (0xA8, 0x8E, 0x7C), (0x7E, 0x8C, 0x78), (0xC4, 0xB4, 0x8A), (0x9A, 0x7C, 0x86)]
    for r in range(height // row):
        y = r * row
        img[y + row - 3:y + row, :] = (0x12, 0x16, 0x1E)          # la marche
        for x in range(0, width, 8):
            if x % 128 < 10:
                img[y:y + row, x:x + 8] = (0x3A, 0x41, 0x4E)       # une allée
                continue
            img[y + 6:y + row - 3, x + 1:x + 7] = (0x2A, 0x34, 0x48)  # un siège
            if rng.random() < 0.62:
                shirt = np.array(people[rng.integers(len(people))]) * rng.uniform(0.7, 1.0)
                img[y + 5:y + row - 3, x + 1:x + 7] = shirt
                img[y + 1:y + 5, x + 2:x + 6] = np.array((0xC9, 0xA8, 0x8C)) * rng.uniform(0.7, 1.0)
    return Image.fromarray(np.clip(img, 0, 255).astype("uint8"), "RGB")


def main():
    os.makedirs(OUT, exist_ok=True)
    grass().save(os.path.join(OUT, "grass.png"), optimize=True)
    stand().save(os.path.join(OUT, "stand.png"), optimize=True)
    print("écrit grass.png, stand.png")


if __name__ == "__main__":
    main()
