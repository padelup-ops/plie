#!/usr/bin/env python3
"""L'icône de Sisyfold : Sisyphe arc-bouté sur la pente, dessiné par le moteur du jeu (tools/apercu), cadré serré.
   python3 sisyfold/tools/icon.py  (demande swiftc, node avec Playwright, et Pillow)"""
import pathlib, subprocess, tempfile
from PIL import Image

root = pathlib.Path(__file__).resolve().parent.parent
core = sorted(str(p) for p in (root / "Sisyfold/Core").glob("*.swift"))
SHOT = """
const { chromium } = require('playwright');
const fs = require('fs');
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 }, deviceScaleFactor: 1 });
  await page.setContent('<body style="margin:0">' + fs.readFileSync(process.argv[2], 'utf8') + '</body>');
  await page.screenshot({ path: process.argv[3] });
  await browser.close();
})();
"""
with tempfile.TemporaryDirectory() as tmp:
    tmp = pathlib.Path(tmp)
    subprocess.run(["swiftc", "-O", "-o", str(tmp / "apercu"), *core, str(root / "tools/apercu/main.swift")], check=True)
    subprocess.run([str(tmp / "apercu"), str(tmp)], check=True, stdout=subprocess.DEVNULL)
    (tmp / "shot.js").write_text(SHOT)
    subprocess.run(["node", str(tmp / "shot.js"), str(tmp / "icone.svg"), str(tmp / "icone.png")], check=True)
    icon = Image.open(tmp / "icone.png").convert("RGB")      # sans transparence : Apple la refuse
out = root / "Sisyfold/Assets.xcassets/AppIcon.appiconset"
out.mkdir(parents=True, exist_ok=True)
icon.save(out / "icon.png")
(out / "Contents.json").write_text('{"images":[{"filename":"icon.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}}\n')
print("icône :", out / "icon.png", icon.size)
