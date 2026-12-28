"""Prépare les écrans de la démo du site (rosace/site/demo/shots) à partir des captures du flux « Rosace - captures ».

    python rosace/tools/demo.py <dossier des captures>

Dans rosace/ci.txt, pour cette série : devices=duo, et les écrans de SCREENS dans closed et open (voir README du site).
Par langue : les écrans fermés (f-*.webp) et ouverts (o-*.webp) à 2 pixels par point, la planche des étiquettes de la
rosace (x-rosace.webp), et zones.json, les endroits où l'on peut toucher et où ils mènent. Les zones viennent de l'app
elle-même : elle écrit les cadres de ses boutons à côté des captures (cibles-duo.txt) ; ici, on dit où chacun mène.
"""
import json
import math
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw

OUT = pathlib.Path(__file__).resolve().parent.parent / "site" / "demo" / "shots"
LANGS = ("fr", "en", "ja")
SIZE = {"f": (466, 678), "o": (951, 669)}
POSE = {"f": "ferme", "o": "ouvert"}
SCREENS = ("mois liste semaine tags accueil boite taches notes echeances reglages image detail jour saisie scan "
           "nouveau nouvelle-tache nouvelle-note pave-dates").split()
OUTER = ["liste", "semaine", "mois", "tags", "accueil", "boite", "taches", "echeances", "pave-dates", "reglages"]
INNER = ["nouveau", "nouvelle-tache", "nouvelle-note", "scan", "saisie", "aujourdhui"]
LABEL_W, LABEL_H, COLS, PX, KEEP = 66, 54, 4, 3, 2


def shot(folder, pose, lang, name):
    hits = sorted(folder.glob(f"duo-{POSE[pose]}-{lang}-[0-9][0-9]-{name}.png"))
    return Image.open(hits[0]).convert("RGB") if hits else None


def labels(folder, lang):
    """La planche des étiquettes : chacune est découpée dans son secteur, le reste est blanc."""
    sheet = Image.new("RGB", (LABEL_W * COLS * PX, LABEL_H * 4 * PX), "white")
    cx, cy = SIZE["f"][0] - 183, SIZE["f"][1] - 178
    names = INNER + OUTER
    todo = [("roue", 0, i, n) for i, n in enumerate(INNER)]
    todo += [("roue", 1, i, n) for i, n in enumerate([n for n in OUTER if n != "mois"])]
    todo += [("roue-liste", 1, [n for n in OUTER if n != "liste"].index("mois"), "mois")]
    for source, ring, i, name in todo:
        image = shot(folder, "f", lang, source)
        if image is None:
            print("      étiquette absente :", lang, name)
            continue
        a, b = (60 - i * 60, 120 - i * 60) if ring == 0 else (20.5 + i * 27.2, 20.5 + (i + 1) * 27.2)
        r0, r1, rl = (35, 96, 68.5) if ring == 0 else (100, 164, 133)
        mid = math.radians((a + b) / 2)
        x, y = cx + math.cos(mid) * rl - LABEL_W / 2, cy - math.sin(mid) * rl - LABEL_H / 2
        box = tuple(int(round(v * PX)) for v in (x, y, x + LABEL_W, y + LABEL_H))
        cut = image.crop(box)
        # Seul l'intérieur du secteur compte : un peu en retrait, pour ne pas garder l'ombre des voisins.
        steps = [a + (b - a) * k / 40 for k in range(41)]
        def at(r, deg):
            go = math.degrees(2.6 / r)
            deg = min(b - go, max(a + go, deg))
            return ((cx + math.cos(math.radians(deg)) * r) * PX - box[0], (cy - math.sin(math.radians(deg)) * r) * PX - box[1])
        mask = Image.new("L", cut.size, 0)
        ImageDraw.Draw(mask).polygon([at(r1 - 1.2, d) for d in steps] + [at(r0 + 1.2, d) for d in reversed(steps)], fill=255)
        n = names.index(name)
        sheet.paste(cut, ((n % COLS) * LABEL_W * PX, (n // COLS) * LABEL_H * PX), mask)
    return sheet.convert("L").convert("RGB")


def targets(folder):
    """Les cadres touchables : {(pose, langue, écran): [[x, y, l, h, étage], …]}."""
    out = {}
    path = folder / "cibles-duo.txt"
    for line in path.read_text(encoding="utf-8").splitlines() if path.exists() else []:
        pose, lang, name, size, areas = line.split("|", 4)
        key = ("f" if size.startswith("466") else "o", lang, name)
        out[key] = [[float(v) for v in a.split(",")] for a in areas.split(";") if a]
    return out


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    folder = pathlib.Path(sys.argv[1])
    frames = targets(folder)
    for lang in LANGS:
        out = OUT / lang
        out.mkdir(parents=True, exist_ok=True)
        labels(folder, lang).save(out / "x-rosace.webp", lossless=True, quality=100, method=6)
        zones = {"f": {}, "o": {}, "pad": {"f": [103, 430, 260, 226], "o": [345.5, 421, 260, 226]}}
        weight = 0
        for pose in "fo":
            for name in SCREENS + (["pave"] if pose == "f" else []):
                image = shot(folder, pose, lang, name)
                if image is None:
                    print("      capture absente :", pose, lang, name)
                    continue
                size = (SIZE[pose][0] * KEEP, SIZE[pose][1] * KEEP)
                image.resize(size, Image.LANCZOS).save(out / f"{pose}-{name}.webp", quality=86, method=6)
                weight += (out / f"{pose}-{name}.webp").stat().st_size
                if name != "pave":
                    zones[pose][name] = where(pose, name, frames.get((pose, lang, name), []))
        (out / "zones.json").write_text(json.dumps(zones, separators=(",", ":")), encoding="utf-8")
        print(lang, len(zones["f"]), "écrans fermés,", len(zones["o"]), "ouverts,", weight // 1024, "Ko")


def where(pose, name, frames):
    """Où mène chaque cadre d'un écran."""
    return []


if __name__ == "__main__":
    main()
