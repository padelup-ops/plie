#!/usr/bin/env python3
"""L'icône d'Hélium : un sachet dessiné par le vrai shader de l'app, sur un bleu franc.
   python3 helium/tools/icon.py  (demande node, Playwright et Pillow)"""
import json, math, pathlib, subprocess, tempfile
from PIL import Image

root = pathlib.Path(__file__).resolve().parent.parent
RGB = {"yellow": (1, .875, .29), "red": (.937, .2, .25), "blue": (.235, .51, .96), "white": (.985, .985, .99)}


def pill(x, y, deg, kind, half, radius, c1, c2=None):
    a = math.radians(deg)
    return [x, y, math.cos(a), math.sin(a), 1, kind, half, radius, *RGB[c1], *RGB[c2 or c1], 1, 0]


down = 54
top, height, width = -330 + down, 590, 420
pocket = top + height + width * 0.034
scene = {"w": 512, "h": 512, "scale": 2, "clear": True, "layers": [{
    "type": "pouch", "frame": [46, top, width, height], "shape": [1, 1, 0, 40], "tear": [0, 0, 0, 1], "mode": 0, "seal": 1,
    "pills": [pill(256, pocket, 27, 0, 0, 88, "yellow"), pill(140, 140 + down, -62, 2, 44, 42, "blue", "white"),
              pill(368, 146 + down, 62, 3, 32, 50, "red")]}]}
with tempfile.TemporaryDirectory() as tmp:
    tmp = pathlib.Path(tmp)
    (tmp / "scene.json").write_text(json.dumps(scene))
    subprocess.run(["node", str(root / "tools/apercu.mjs"), str(tmp / "scene.json"), str(tmp / "sachet.png")], check=True)
    pouch = Image.open(tmp / "sachet.png").convert("RGBA")
strip = Image.new("RGB", (1, 1024))
for y in range(1024):
    k = y / 1023
    strip.putpixel((0, y), tuple(round(a + (b - a) * k) for a, b in zip((104, 168, 255), (34, 98, 238))))
icon = strip.resize((1024, 1024)).convert("RGBA")
icon.alpha_composite(pouch)
out = root / "Helium/Assets.xcassets/AppIcon.appiconset"
out.mkdir(parents=True, exist_ok=True)
icon.convert("RGB").save(out / "icon.png")          # sans transparence : Apple la refuse
(out / "Contents.json").write_text('{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}\n')
print("icône :", out / "icon.png")
