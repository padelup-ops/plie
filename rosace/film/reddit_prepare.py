"""Prépare les deux prises de la démonstration (reddit.js) à partir du flux « Rosace - captures » (films=demo-film).

    python film/reddit_prepare.py <dossier avec demo-film-duo-ferme-en.mp4, demo-film-duo-ouvert-en.mp4 et leurs .txt>

L'app affiche un éclair rose puis écrit l'heure de chacun de ses gestes (Rosace/Demo.swift). L'instant zéro est la première
image sans rose. Mais l'enregistreur du simulateur ne tient pas l'heure (plus d'une seconde d'écart au bout de vingt-cinq) :
l'heure écrite par l'app dit où chercher, et le geste est calé sur l'image où l'écran change vraiment. Chaque prise devient une image par 1/60 s dans footage/closed et footage/open, et le modèle 3D du site est recopié à côté :
la page du film ne lit que son propre dossier. Rien de footage/ n'est gardé dans le dépôt.
"""
import concurrent.futures
import json
import pathlib
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image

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


# Où l'écran change quand le geste agit, en points de l'app (x, y, largeur, hauteur). None : pas de changement net, on
# garde la place du geste entre ses deux voisins. Un cinquième nombre : la part du plus grand changement qui suffit (la
# tâche se coche bien avant que sa ligne s'en aille).
SIZE = {"closed": (466, 678), "open": (951, 669)}
EMPTY = (250, 130, 90, 18)                                           # rien là, sauf le voile de la rosace quand elle s'ouvre
WHERE = {
    "closed": {"roue": EMPTY, "roue-lache": EMPTY, "billet": (5, 100, 30, 400), "billet-ferme": (5, 100, 30, 400),
               "tache": (135, 262, 90, 16, 0.25), "pave-roue": EMPTY, "pave": EMPTY, "pointeur": None,
               "pointeur-clic": (10, 200, 100, 200), "pave-ferme": (180, 480, 160, 150), "roue-saisie": EMPTY,
               "roue-saisie-lache": (10, 200, 90, 200), "ecrire": (44, 76, 110, 24), "ajoute": (44, 76, 110, 24)},
    "open": {"aquarium": (540, 60, 300, 300), "courses": (560, 130, 200, 60), "calendrier": (40, 130, 400, 400), "jour": (540, 100, 300, 300),
             "mois-suivant": (40, 130, 400, 400)}}


def seen(take, folder, at):
    """L'instant de chaque geste dans la prise, lu dans l'image."""
    small = (SIZE[take][0] // 2, SIZE[take][1] // 2)
    files = sorted(folder.glob("*.jpg"))
    with concurrent.futures.ThreadPoolExecutor() as pool:
        film = np.stack(list(pool.map(lambda f: np.asarray(Image.open(f).convert("L").resize(small, Image.BILINEAR), dtype=np.int16), files)))
    found, late = {}, 0.0                                            # late : l'avance de l'image sur l'heure écrite
    for name, when in at.items():
        place = WHERE[take].get(name)
        if place is None:
            continue
        x, y, w, h = (v // 2 for v in place[:4])
        enough = place[4] if len(place) > 4 else 0.5
        zone = film[:, y:y + h, x:x + w]
        low, high = max(0, round((when - late - 2) * 60)), min(len(film) - 8, round((when - late + 1) * 60))
        if found:
            low = max(low, round((max(found.values()) + 0.5) * 60))
        moved = np.array([np.abs(zone[i + 6] - zone[i]).mean() for i in range(low, high)])
        most = moved.max()
        first = int(np.argmax(moved > most * enough))                   # le premier grand changement, puis son tout début
        while first > 0 and moved[first - 1] > most * enough * 0.4:
            first -= 1
        found[name] = (low + first + 5) / 60                         # la première image où quelque chose a bougé
        late = when - found[name]
    known = {"debut": 0.0, **found}
    for name, when in at.items():
        if name in known:
            continue
        before = max((n for n in known if at[n] <= when), key=lambda n: at[n])
        after = min((n for n in known if at[n] > when), key=lambda n: at[n], default=None)
        known[name] = known[before] + (when - at[before]) * ((known[after] - known[before]) / (at[after] - at[before]) if after else 1)
    return {name: round(known[name], 3) for name in at}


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
    written, at = at, seen(take, folder, at)
    print(take, "avance de l'image :", {name: round(written[name] - at[name], 2) for name in at})
    marks[take] = {"frames": len(list(folder.glob("*.jpg"))), "at": at}
    print(take, "éclair", round(zero, 2), "s | durée", round(total, 2), "s |", marks[take]["frames"], "images |", at)
(HERE / "footage" / "marks.js").write_text("// Écrit par reddit_prepare.py : l'heure de chaque geste dans les prises. Ne pas modifier à la main.\nexport default "
                                           + json.dumps(marks, indent=1, ensure_ascii=False) + ";\n", encoding="utf-8")
model = HERE / "footage" / "duo"
model.mkdir(exist_ok=True)
for name in ("duo.js", "duo.bin", "duo-couleur.webp", "duo-metal.webp", "duo-relief.webp", "three.min.mjs"):
    shutil.copyfile(HERE.parent / "site" / "demo" / name, model / name)
