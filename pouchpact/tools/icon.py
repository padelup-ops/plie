#!/usr/bin/env python3
"""L'icône : le porte-monnaie dessiné par le vrai shader de l'appli, un billet de 20 $ en train d'entrer, sur un vert franc.
   python3 pouchpact/tools/icon.py  (demande node, Playwright et Pillow)
   La scène (tools/icone-scene.json) est une image de la vraie animation : PurseScene, 19 pas après l'arrivée du billet."""
import pathlib, subprocess, tempfile
from PIL import Image

root = pathlib.Path(__file__).resolve().parent.parent
with tempfile.TemporaryDirectory() as tmp:
    png = pathlib.Path(tmp) / "porte-monnaie.png"
    subprocess.run(["node", str(root / "tools/apercu.mjs"), str(root / "tools/icone-scene.json"), str(png)], check=True)
    purse = Image.open(png).convert("RGBA")
strip = Image.new("RGB", (1, 1024))
for y in range(1024):
    k = y / 1023
    strip.putpixel((0, y), tuple(round(a + (b - a) * k) for a, b in zip((92, 214, 140), (18, 150, 92))))
icon = strip.resize((1024, 1024)).convert("RGBA")
icon.alpha_composite(purse)
out = root / "PouchPact/Assets.xcassets/AppIcon.appiconset"
out.mkdir(parents=True, exist_ok=True)
icon.convert("RGB").save(out / "icon.png")          # sans transparence : Apple la refuse
(out / "Contents.json").write_text('{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}\n')
print("icône :", out / "icon.png")
