"""Prépare les écrans de la démo du site (rosace/site/demo/shots) à partir des captures du flux « Rosace - captures ».

    python rosace/tools/demo.py <dossier des captures>            (tout)
    python rosace/tools/demo.py <dossier des captures> --zones    (seulement les zones touchables)

Dans rosace/ci.txt, pour cette série : devices=duo, et les écrans de SCREENS dans closed et open (voir README du site).
Par langue : les écrans fermés (f-*.webp) et ouverts (o-*.webp) à 2 pixels par point, la planche des étiquettes de la
rosace (x-rosace.webp), et zones.json, les endroits où l'on peut toucher et où ils mènent. Les zones viennent de l'app
elle-même : elle écrit les cadres de ses boutons à côté des captures (cibles-duo.txt) ; ici, on dit où chacun mène.
"""
import json
import math
import multiprocessing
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
CALENDAR_ORDER = ["liste", "semaine", "mois", "tags"]
LANG = "fr"                                            # la langue en cours, pour where()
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
    folder, images = pathlib.Path(sys.argv[1]), "--zones" not in sys.argv
    with multiprocessing.Pool(len(LANGS)) as pool:     # une langue par processus
        pool.starmap(prepare, [(folder, lang, images) for lang in LANGS])


def prepare(folder, lang, images=True):
    global LANG
    LANG = lang
    frames = targets(folder)
    out = OUT / lang
    out.mkdir(parents=True, exist_ok=True)
    if images:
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
            if images:
                image.resize(size, Image.LANCZOS).save(out / f"{pose}-{name}.webp", quality=86, method=6)
            weight += (out / f"{pose}-{name}.webp").stat().st_size
            if name != "pave":
                zones[pose][name] = where(pose, name, pick(frames, pose, lang, name))
    (out / "zones.json").write_text(json.dumps(zones, separators=(",", ":")), encoding="utf-8")
    print(lang, len(zones["f"]), "écrans fermés,", len(zones["o"]), "ouverts,", weight // 1024, "Ko")


CALENDAR = ("mois", "liste", "semaine", "tags")
EDITORS = ("detail", "nouveau", "nouvelle-tache", "nouvelle-note")
PLUS = {"taches": "nouvelle-tache", "notes": "nouvelle-note", "echeances": "app"}
SIDE = ["accueil", "boite", "mois", "taches", "notes", "scan", "echeances"]      # la colonne de droite, ouvert


def tidy(frames):
    """Un même bouton peut être noté deux fois, à un point près : on n'en garde qu'un."""
    out = []
    for f in sorted(frames, key=lambda f: (f[1], f[0])):
        if not any(all(abs(a - b) < 3 for a, b in zip(f, o)) for o in out):
            out.append(f)
    return out


def pick(frames, pose, lang, name):
    """Les cadres d'un écran. L'app en note parfois un de moins : on prend alors le même écran dans une autre langue,
    et pour la liste et le détail fermés, ce qu'ils partagent avec le mois et la création."""
    if frames.get((pose, lang, name)):
        return tidy(frames[(pose, lang, name)])
    if name in EDITORS:                                # mêmes boutons « Annuler » et « Enregistrer »
        for other in EDITORS:
            if frames.get((pose, lang, other)):
                return [f for f in tidy(frames[(pose, lang, other)]) if f[1] < 60 or f[0] < 526 and pose == "o"]
    for other in ("en", "ja", "fr") if lang != "fr" else ("en", "ja"):
        if frames.get((pose, other, name)):
            found = tidy(frames[(pose, other, name)])
            if name not in CALENDAR:
                return found
            # L'en-tête change de largeur avec la langue : il vient du mois, qui est toujours noté.
            line = 155 if pose == "f" and lang == "fr" else 110
            return [f for f in pick(frames, pose, lang, "mois") if f[1] < line or f[0] > 860] + \
                   [f for f in found if f[1] > 150 and f[0] < 860 and name != "semaine"]
    if name == "liste":
        head = [f for f in pick(frames, pose, lang, "mois") if f[1] < 200 and f[3] < 60]
        return head + [[*box, 0.0] for box in listed(lang)]
    return []


def listed(lang):
    """La liste, fermé : la rangée du billet, mesurée dans l'image pour le film (film/shots/geo.js)."""
    text = (OUT.parent.parent.parent / "film" / "shots" / "geo.js").read_text(encoding="utf-8")
    geo = json.loads(text[text.index("{"): text.rindex("}") + 1])[lang]
    x, y, w, h = geo["row"]
    return [[20, y, geo["route"][0] - 28, h], geo["route"], geo["link"], geo["thumb"]]


def where(pose, name, frames):
    """Où mène chaque cadre d'un écran. Un vrai bouton sans suite dans la démo mène à « app », qui le dit."""
    w, h = SIZE[pose]
    out, sheet = [], name in EDITORS or name in ("jour", "pave-dates", "image")
    pane = pose == "o" and name in EDITORS + ("jour",)
    if pane:
        frames = [f for f in frames if 526 <= f[0] < 867]
    elif sheet:
        top = max((f[4] for f in frames), default=0)
        frames = [f for f in frames if f[4] == top]
    thumb = next((f for f in frames if 54 < f[2] < 58 and 54 < f[3] < 58), None)
    modes = []
    if name in CALENDAR:
        rows = {}
        for f in frames:
            if 26 <= f[3] <= 28:
                rows.setdefault(round(f[1]), []).append(f)
        modes = next((sorted(r) for r in rows.values() if len(r) == 4), [])
    cells = sorted((f for f in frames if name == "mois" and f[3] > 60 and f[2] < 72), key=lambda f: (round(f[1]), f[0]))
    first = 0 if LANG == "fr" else 1                   # en français la semaine commence un lundi
    pills = sorted((f for f in frames if thumb and 28 <= f[3] <= 30 and f[0] < thumb[0] and thumb[1] - 14 < f[1] < thumb[1] + 56),
                   key=lambda f: f[1])
    for f in frames:
        x, y, fw, fh, _ = f
        go = "app"
        if fw >= w - 2 and fh >= h - 2:
            continue
        if f in modes:
            go = CALENDAR_ORDER[modes.index(f)]
        elif f in cells:
            go = "jour" if cells.index(f) == 28 + first else "jour28"
        elif f is thumb:
            go = "image"
        elif f in pills:
            go = "itineraire" if f is pills[0] else "lien"
        elif thumb and x < 30 + (526 if pane else 0) and fw > 140 and 60 < fh < 200 and y <= thumb[1] + 6 and y + fh >= thumb[1] + 50:
            go = "detail"
        elif pose == "o" and x > 860 and name != "image":
            go = SIDE[round((y - 48) / 48)] if y < 400 else ("reglages" if y < 520 else "saisie")
        elif not sheet and 34 <= fw <= 38 and 38 <= fh <= 42 and y < 40 and x == max(g[0] for g in frames if g[1] < 40 and g[0] < 526):
            go = "reglages" if name == "accueil" else PLUS.get(name, "nouveau")
        elif name == "accueil" and y < 110 and 36 < fh < 40:
            go = ("liste", "taches", "app")[round((x - 16) / (147 if pose == "f" else 167))]
        elif name == "accueil" and y < 40 and x > 300 and x == max(g[0] for g in frames if g[1] < 40 and g[0] < 526):
            go = "reglages"
        elif name in ("taches", "notes") and y < 80 and 26 <= fh <= 28:
            go = "taches" if x < 40 else "notes"
        elif name == "jour" and 29 <= fw <= 31 and y < 200 and 29 <= fh <= 31:
            go = "fermer"
        elif name == "jour" and 90 < fw < 145 and 33 <= fh <= 35:
            go = ("nouveau", "nouvelle-tache", "app")[sorted(g[0] for g in frames if abs(g[1] - y) < 2 and abs(g[2] - fw) < 2).index(x)]
        elif name in EDITORS and fh == 44 and y < 40:
            go = "fermer"
        elif name == "pave-dates" and 29 <= fw <= 31 and y < 300:
            go = "fermer"
        elif name == "image" and 35 <= fw <= 37 and y < 80:
            go = "fermer"
        elif sheet and fw * fh > 0.3 * w * h:
            go = "rien"                                # le corps de la feuille : le toucher ne la referme pas
        elif 28.5 <= fh <= 29.5 and 70 < fw < 96 and x > 260 and name in (*CALENDAR, "accueil", "jour"):
            go = "itineraire"
        out.append([round(v, 1) for v in (x, y, fw, fh)] + [go])
    if name in ("jour", "pave-dates") and not pane:
        out.append([0, 0, w, h, "fermer"])
    if name == "image" and not any(z[4] == "fermer" for z in out):
        out.append([w - 110, 25, 44, 44, "fermer"])
    return out


if __name__ == "__main__":
    main()
