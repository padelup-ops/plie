"""FIREPLACE : fabrique l'icône de l'app (1024 x 1024, sans transparence) à partir de la scène elle-même.

    python3 fireplace/tools/icon.py

Dessine la scène dans Chromium (tools/preview.js), puis garde un carré autour du foyer.
"""
import os
import subprocess
import tempfile

from PIL import Image

HERE = os.path.dirname(__file__)
OUT = os.path.join(HERE, "..", "Fireplace", "Assets.xcassets", "AppIcon.appiconset", "icon.png")


def main():
    width, height, density = 1024, 1464, 2
    with tempfile.TemporaryDirectory() as tmp:
        shot = os.path.join(tmp, "scene.png")
        subprocess.run(["node", os.path.join(HERE, "preview.js"), shot, str(width), str(height), "t=58.6&cat=0&level=1.18", str(density)], check=True)
        scene = Image.open(shot).convert("RGB")
    unit = width * density                    # la largeur de l'écran, en pixels
    hinge = scene.height / 2
    side = 0.74 * unit
    cx, cy = scene.width / 2, hinge - 0.285 * unit
    box = (round(cx - side / 2), round(cy - side / 2), round(cx + side / 2), round(cy + side / 2))
    icon = scene.crop(box).resize((1024, 1024), Image.LANCZOS)
    icon.save(OUT, optimize=True)
    print("ok", os.path.normpath(OUT), icon.size)


if __name__ == "__main__":
    main()
