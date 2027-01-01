"""Prépare les deux prises de la démonstration (reddit.js) à partir du flux « Rosace - captures » (films=demo-film).

    python film/reddit_prepare.py <dossier avec demo-film-duo-ferme-en.mp4, demo-film-duo-ouvert-en.mp4 et leurs .txt>

L'app affiche un éclair rose puis écrit l'heure de chacun de ses gestes (Rosace/Demo.swift). L'instant zéro est la première
image sans rose. Chaque prise devient une image par 1/60 s dans footage/closed et footage/open, et le modèle 3D du site est recopié à côté :
la page du film ne lit que son propre dossier. Rien de footage/ n'est gardé dans le dépôt.
"""
import json
import pathlib
import shutil
import subprocess
import sys

import numpy as np

HERE = pathlib.Path(__file__).resolve().parent
TAKES = {"closed": ("demo-film-duo-ferme-en", 932, 1356), "open": ("demo-film-duo-ouvert-en", 1902, 1338)}


def start(movie):
    """L'instant où l'éclair rose s'éteint."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(movie), "-vf", "fps=60,scale=8:8", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                         capture_output=True, check=True).stdout
    color = np.frombuffer(raw, "u1").reshape(-1, 64, 3).astype(int)[:, 18:46].mean(axis=1)
    pink = np.flatnonzero((color[:, 0] > 200) & (color[:, 2] > 200) & (color[:, 1] < 90))
    if not len(pink):
        sys.exit(f"éclair introuvable dans {movie.name}")
    return (pink[-1] + 1) / 60, len(color) / 60


marks = {}
source = pathlib.Path(sys.argv[1])
for take, (name, w, h) in TAKES.items():
    lines = [line.split(" ", 1) for line in (source / f"{name}.txt").read_text(encoding="utf-8").splitlines() if line.strip()]
    wrong = [what for _, what in lines if what.startswith("ÉCHEC")]
    if wrong:
        sys.exit(f"{name} : {wrong}")
    zero, total = start(source / f"{name}.mp4")
    at = {what: float(when) for when, what in lines}
    folder = HERE / "footage" / take
    folder.mkdir(parents=True, exist_ok=True)
    for old in folder.glob("*.jpg"):
        old.unlink()
    subprocess.run(["ffmpeg", "-v", "error", "-i", str(source / f"{name}.mp4"), "-vf",
                    f"fps=60,trim=start={zero:.4f}:duration={at['fin'] + 0.5:.3f},setpts=PTS-STARTPTS,scale={w}:{h}:flags=lanczos",
                    "-q:v", "2", str(folder / "%05d.jpg")], check=True)
    marks[take] = {"frames": len(list(folder.glob("*.jpg"))), "at": at}
    print(take, "éclair", round(zero, 2), "s | durée", round(total, 2), "s |", marks[take]["frames"], "images |", at)
(HERE / "footage" / "marks.js").write_text("// Écrit par reddit_prepare.py : l'heure de chaque geste dans les prises. Ne pas modifier à la main.\nexport default "
                                           + json.dumps(marks, indent=1, ensure_ascii=False) + ";\n", encoding="utf-8")
model = HERE / "footage" / "duo"
model.mkdir(exist_ok=True)
for name in ("duo.js", "duo.bin", "duo-couleur.webp", "duo-metal.webp", "duo-relief.webp", "three.min.mjs"):
    shutil.copyfile(HERE.parent / "site" / "demo" / name, model / name)
