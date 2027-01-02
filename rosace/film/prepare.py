"""Prépare les captures du film de Rosace à partir de celles du flux « Rosace - captures » (branche ci-rosace-tour).

    python film/prepare.py <dossier des captures>        → film/shots/<langue>/*.png et film/shots/geo.js
    python film/prepare.py <dossier des captures> de     → seulement les positions de cette langue, ajoutées à geo.js (pour les affiches)

Les captures sont réduites aux deux tiers (2 pixels par point), et les positions dont le film a besoin sont
mesurées dans l'image même : elles changent avec la langue (largeur des boutons, en-tête sur une ou deux lignes).
geo.js les donne en points de l'écran, par langue : le bouton rond (fermé et ouvert), le sélecteur de vue, la rangée
du rendez-vous avec ses boutons « Itinéraire » et « Lien » et sa vignette, le pavé virtuel, la rangée choisie
quand l'appareil est ouvert, le bouton « Afficher le calendrier de l'iPhone » de l'app encore vide, et chaque
étiquette du mois : ce qui change entre le mois vide et le mois plein.
"""
import json
import pathlib
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

HERE = pathlib.Path(__file__).resolve().parent
LANGS = ("fr", "en", "ja")
CLOSED = {"vide": "vide", "mois-vide": "mois-vide", "mois": "mois", "roue": "roue", "pave": "pave", "liste": "liste", "image": "image"}
OPEN = {"ouvert-accueil": "accueil", "ouvert-detail": "detail"}
PX = 3            # pixels par point dans les captures du simulateur
OUT = 2           # pixels par point gardés pour le film


def find(folder, pose, lang, route):
    hits = sorted(folder.glob(f"duo-{pose}-{lang}-??-{route}.png"))
    if not hits:
        sys.exit(f"capture absente : duo-{pose}-{lang}-??-{route}.png")
    return Image.open(hits[0]).convert("RGB")


def boxes(mask, min_w, min_h, max_h):
    """Les rectangles (en points) des zones connexes du masque, d'une taille donnée."""
    labels, count = ndimage.label(mask)
    out = []
    for sl in ndimage.find_objects(labels):
        y, x = sl
        w, h = (x.stop - x.start) / PX, (y.stop - y.start) / PX
        if w >= min_w and min_h <= h <= max_h:
            out.append([x.start / PX, y.start / PX, w, h])
    return out


def near(a, color, tol):
    return (np.abs(a - np.array(color)).sum(axis=2) <= tol)


def measure(shots):
    geo = {}
    blue = (54, 97, 227)

    def button(image, x0, y0):
        """Le centre du bouton rond : la plus grande tache du bleu de l'app dans le coin donné."""
        zone = near(np.asarray(image).astype(int), blue, 40)
        zone[: int(y0 * PX)] = False
        zone[:, : int(x0 * PX)] = False
        spots = boxes(zone, 36, 36, 64)
        x, y, w, h = max(spots, key=lambda b: b[2] * b[3])
        return [round(x + w / 2, 1), round(y + h / 2, 1), round((w + h) / 4, 1)]

    geo["fab"] = button(shots["mois"], 330, 520)
    geo["fabOpen"] = button(shots["ouvert-accueil"], 800, 480)
    mois = np.asarray(shots["mois"]).astype(int)
    pave = np.asarray(shots["pave"]).astype(int)
    liste = np.asarray(shots["liste"]).astype(int)

    # L'app vide : le bouton bleu de la carte de bienvenue, le plus large des aplats bleus.
    vide = near(np.asarray(shots["vide"]).astype(int), blue, 40)
    geo["ask"] = [round(v, 1) for v in max(boxes(ndimage.binary_closing(vide, iterations=4), 200, 34, 52), key=lambda b: b[2])]
    # Les étiquettes du mois : des aplats colorés, absents du mois vide, tous de la même hauteur.
    empty = np.asarray(shots["mois-vide"]).astype(int)
    fresh = (np.abs(mois - empty).sum(axis=2) > 90) & (mois.sum(axis=2) < 560)
    solid = ndimage.binary_opening(ndimage.binary_fill_holes(fresh), np.ones((5, 5)))
    chips = [b for b in boxes(solid, 30, 9, 18) if b[1] > 150]
    if len(chips) < 40:
        sys.exit(f"étiquettes du mois : {len(chips)} trouvées, c'est trop peu")
    geo["chips"] = [[round(v, 1) for v in b] for b in chips]

    # Le sélecteur de vue (Liste, Semaine, Mois, Par tag) : la plus haute des plages grises de l'en-tête.
    seg = [b for b in boxes(near(mois, (236, 237, 239), 9)[: 200 * PX], 150, 26, 44)]
    seg.sort(key=lambda b: b[1])
    geo["modes"] = [round(v, 1) for v in seg[0]]

    # Le pavé virtuel : ce qui change entre « mois » et « pave » dans le bas de l'écran, sans le bouton rond.
    diff = np.abs(mois - pave).sum(axis=2) > 60
    low = diff.copy()
    low[: 300 * PX] = False
    low[:, 385 * PX:] = False
    panel = max(boxes(ndimage.binary_closing(low, iterations=6), 150, 120, 320), key=lambda b: b[2] * b[3])
    geo["pad"] = [round(v, 1) for v in panel]
    # Le pointeur figé de la capture : le film le remplace par le sien, qui bouge.
    up = diff.copy()
    up[300 * PX:] = False
    ys, xs = np.where(up)
    cursor = [xs.min() / PX - 2, ys.min() / PX - 2, (xs.max() - xs.min()) / PX + 4, (ys.max() - ys.min()) / PX + 4]
    geo["cursor"] = [round(v, 1) for v in cursor]

    # La première rangée qui porte une vignette : le rendez-vous, ses deux boutons, son image.
    back = near(liste, (250, 250, 250), 10)
    right = ~back
    right[:, : 250 * PX] = False
    right[: 170 * PX] = False
    right[560 * PX:] = False
    parts = boxes(ndimage.binary_closing(right, iterations=3), 36, 26, 70)
    thumb = min((b for b in parts if b[2] <= 70 and b[3] >= 44 and b[0] > 380), key=lambda b: b[1])
    pills = sorted((b for b in parts if b[3] <= 40 and b[0] + b[2] <= thumb[0] and b[1] >= thumb[1] - 12
                    and b[1] + b[3] <= thumb[1] + thumb[3] + 12), key=lambda b: b[1])
    geo["thumb"] = [round(v, 1) for v in thumb]
    geo["route"] = [round(v, 1) for v in pills[0]]
    geo["link"] = [round(v, 1) for v in pills[1]]
    # La rangée entière : entre les deux filets qui l'encadrent.
    line = near(liste, (230, 231, 234), 8)
    rows = np.where(line[:, 120 * PX: 300 * PX].mean(axis=1) > 0.9)[0] / PX
    above = [y for y in rows if y < thumb[1]]
    below = [y for y in rows if y > thumb[1] + thumb[3]]
    geo["row"] = [14, round(max(above) + 3, 1), 438, round(min(below) - max(above) - 6, 1)]

    # Ouvert : la rangée choisie est celle qui se colore quand le détail s'affiche.
    a = np.asarray(shots["ouvert-accueil"]).astype(int)
    d = np.asarray(shots["ouvert-detail"]).astype(int)
    left = np.abs(a - d).sum(axis=2) > 18
    split = boxes(near(a, (242, 242, 247), 4), 200, 300, 700)
    pane = min(split, key=lambda b: b[0])
    geo["pane"] = [round(v, 1) for v in pane]
    left[:, int(pane[0] * PX) - 6:] = False
    ys, xs = np.where(left)
    geo["picked"] = [round(xs.min() / PX, 1), round(ys.min() / PX, 1),
                     round((xs.max() - xs.min()) / PX, 1), round((ys.max() - ys.min()) / PX, 1)]
    return geo


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    source = pathlib.Path(sys.argv[1])
    only = sys.argv[2:]
    every = {}
    if only:
        text = (HERE / "shots" / "geo.js").read_text(encoding="utf-8")
        every = json.loads(text[text.index("{"): text.rindex("}") + 1])
    for lang in only or LANGS:
        shots = {name: find(source, "ferme", lang, route) for name, route in CLOSED.items()}
        shots.update({name: find(source, "ouvert", lang, route) for name, route in OPEN.items()})
        geo = measure(shots)
        # Le pavé sans son pointeur figé : la zone est reprise de la capture « mois ».
        x, y, w, h = (int(round(v * PX)) for v in geo["cursor"])
        clean = shots["pave"].copy()
        clean.paste(shots["mois"].crop((x, y, x + w, y + h)), (x, y))
        shots["pave"] = clean
        out = HERE / "shots" / lang
        if not only:
            out.mkdir(parents=True, exist_ok=True)
        for name, image in shots.items() if not only else ():
            size = (image.width * OUT // PX, image.height * OUT // PX)
            image.resize(size, Image.LANCZOS).save(out / f"{name}.png", optimize=True)
        every[lang] = geo
        print(lang, len(geo["chips"]), "étiquettes", json.dumps({k: v for k, v in geo.items() if k != "chips"}))
    # Le pavé a la même place dans toutes les langues, mais sa poignée blanche ne se voit que là où elle passe
    # devant une case remplie : on garde le plus grand des rectangles mesurés.
    pads = [geo["pad"] for geo in every.values()]
    x0, y0 = min(p[0] for p in pads), min(p[1] for p in pads)
    x1, y1 = max(p[0] + p[2] for p in pads), max(p[1] + p[3] for p in pads)
    for geo in every.values():
        geo["pad"] = [round(x0, 1), round(y0, 1), round(x1 - x0, 1), round(y1 - y0, 1)]
    text = "// Positions mesurées dans les captures par prepare.py, en points de l'écran. Ne pas modifier à la main.\n"
    text += "export default " + json.dumps(every, indent=1) + ";\n"
    (HERE / "shots" / "geo.js").write_text(text, encoding="utf-8")


if __name__ == "__main__":
    main()
