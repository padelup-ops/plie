"""Assemble la page du film dans un dossier : le film (index.html, film.js) et le jeu, mis en mode film (game.html).

    python film/page.py <dossier de sortie>

Le jeu reçoit une fenêtre de 1080 × 1350 quelle que soit la vraie (ou celle d'une affiche, ?w=&h=), la pliure à 105°, le Pass, une mémoire vide et
toujours la même partie (SEED) : rechargé, il rejoue exactement la même chose.
"""
import pathlib
import shutil
import sys

SEED = 47         # la partie du film : le patrouilleur ennemi au milieu de la mer rouge, et une riposte qui touche
HERE = pathlib.Path(__file__).resolve().parent
WEB = HERE.parent / "Web"

out = pathlib.Path(sys.argv[1])
(out / "models").mkdir(parents=True, exist_ok=True)
(out / "fonts").mkdir(exist_ok=True)
page = (WEB / "index.html").read_text()
head = """<script>
  // le film : une image de 1080 × 1350 (une affiche : ?w=&h=) ; le jeu n'avance que lorsqu'on lui demande une image
  const asked = new URLSearchParams(location.search), wide = +asked.get("w") || 1080, high = +asked.get("h") || 1350;
  Object.defineProperty(window, "innerWidth", { get: () => wide }); Object.defineProperty(window, "innerHeight", { get: () => high });
  Object.defineProperty(window, "devicePixelRatio", { get: () => 1 });
  try { localStorage.clear(); } catch (e) { /* pas de mémoire : tant mieux */ }
  window.FoldNavyLaunch = { film: 1, fold: 105, pass: 1, seed: +asked.get("seed") || %d };
</script>
""" % SEED
mark = '<script src="three.min.js"></script>'
if page.count(mark) != 1:
    sys.exit("La page du jeu a changé : page.py ne sait plus où s'accrocher.")
(out / "game.html").write_text(page.replace(mark, head + mark))
for name in ("three.min.js", "GLTFLoader.js", "models/duo.glb", "fonts/barlow-condensed-600.woff2", "fonts/barlow-condensed-800.woff2"):
    shutil.copyfile(WEB / name, out / name)
for name in ("index.html", "film.js"):
    shutil.copyfile(HERE / name, out / name)
print("page du film :", out / "index.html")
