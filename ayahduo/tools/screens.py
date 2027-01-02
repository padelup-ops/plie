"""AYAHDUO : les images de la fiche App Store, faites à partir des vraies captures de l'appli.

Chaque image est une capture de la CI (branche ci-ayahduo-shots), posée telle quelle sous un titre : rien n'est
retouché dans la capture, rien n'est dessiné à côté. Les titres, l'ordre et les couleurs sont ceux de
store/FICHE-APP-STORE.md (§8).

  python3 tools/screens.py <dossier des captures> <dossier de sortie>

Sortie : <sortie>/<langue>/<appareil>/NN-nom.png, pour en-US et fr-FR, iphone (1320 x 2868, l'emplacement 6,9 pouces)
et ipad (2064 x 2752, l'emplacement 13 pouces). Une capture absente est signalée et son image n'est pas faite.
"""
import pathlib
import re
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = pathlib.Path(__file__).resolve().parent
FONT = HERE.parent / "AyahDuo" / "Fonts" / "Fredoka-SemiBold.ttf"

# L'ordre de la fiche : l'écran, son titre anglais, son titre français, et s'il est de nuit (Ramadan).
SCREENS = [
    ("accueil", "Five minutes a day, together", "Cinq minutes par jour, ensemble", False),
    ("lecon-mots", "Word by word, at their pace", "Mot à mot, à son rythme", False),
    ("lecon-micro", "Your child recites", "Votre enfant récite", False),
    ("lecon-parent", "You listen and give the star", "Vous écoutez et donnez l'étoile", False),
    ("ramadan", "30 lanterns for Ramadan", "30 lanternes pour le Ramadan", True),
    ("ramadan-bravo", "One lantern, one good deed a day", "Une lanterne, une bonne action par jour", True),
    ("sourate", "The text is always free", "Le texte est toujours gratuit", False),
    ("parent", "A parent area, behind a lock", "Un espace parent, sous verrou", False),
]
LOCALES = {"en-US": ("", 1), "fr-FR": ("_fr", 2)}
# Par appareil : la taille de l'image, le début du nom des captures, et la mise en page (tout en pixels).
DEVICES = {
    "iphone": dict(size=(1320, 2868), prefix="", top=150, font=118, side=110, bar=(140, 16), gap=76, bottom=44, radius=132, edge=18),
    "ipad": dict(size=(2064, 2752), prefix="ipad-", top=120, font=136, side=150, bar=(170, 18), gap=66, bottom=52, radius=52, edge=20),
}
DAY = dict(back="#FFFFFF", ink="#1B2250", line="#E3E7F1", edge="#CBD2E2")
NIGHT = dict(back="#141A4A", ink="#FFFFFF", line="#343C86", edge="#0B0F33")
GOLD = "#FFC629"


def find(folder, prefix, name, suffix):
    """La capture de cet écran : <début>NN-<nom><_fr>.png."""
    rule = re.compile(rf"^{re.escape(prefix)}\d\d-{re.escape(name)}{re.escape(suffix)}\.png$")
    hits = sorted(p for p in folder.iterdir() if rule.match(p.name))
    return hits[-1] if hits else None


def lines_of(draw, text, font, width):
    """Une ligne si elle tient. Sinon deux : coupées à la virgule si les deux tiennent, ou les plus équilibrées, sans
    laisser un petit mot (« a », « et », « par ») seul au bout de la première."""
    if draw.textlength(text, font=font) <= width:
        return [text]
    words = text.split()
    pairs = [[" ".join(words[:i]), " ".join(words[i:])] for i in range(1, len(words))]
    widest = lambda pair: max(draw.textlength(x, font=font) for x in pair)
    comma = [p for p in pairs if p[0].endswith(",") and widest(p) <= width]
    if comma:
        return min(comma, key=widest)
    return min(pairs, key=lambda p: widest(p) + (width if len(p[0].split()[-1].strip(",")) <= 3 else 0))


def rounded(size, radius):
    """Un masque aux coins arrondis, dessiné quatre fois plus grand pour un bord net."""
    big = Image.new("L", (size[0] * 4, size[1] * 4), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, big.width - 1, big.height - 1), radius * 4, fill=255)
    return big.resize(size, Image.LANCZOS)


def compose(shot, title, night, d):
    tone = NIGHT if night else DAY
    w, h = d["size"]
    page = Image.new("RGB", (w, h), tone["back"])
    draw = ImageDraw.Draw(page)

    # Le titre : une ou deux lignes, centrées dans une bande de hauteur fixe, pour que la capture ne bouge pas d'une
    # image à l'autre.
    size = d["font"]
    font = ImageFont.truetype(str(FONT), size)
    rows = lines_of(draw, title, font, w - 2 * d["side"])
    while max(draw.textlength(r, font=font) for r in rows) > w - 2 * d["side"]:
        size -= 4
        font = ImageFont.truetype(str(FONT), size)
        rows = lines_of(draw, title, font, w - 2 * d["side"])
    step = round(d["font"] * 1.17)
    band = 2 * step
    y = d["top"] + (band - len(rows) * step) // 2
    for row in rows:
        draw.text((w / 2, y + step / 2), row, font=font, fill=tone["ink"], anchor="mm")
        y += step
    bar_w, bar_h = d["bar"]
    bar_y = d["top"] + band + 34
    draw.rounded_rectangle(((w - bar_w) // 2, bar_y, (w + bar_w) // 2, bar_y + bar_h), bar_h // 2, fill=GOLD)

    # La capture, entière, sous le titre : un contour et un chant, comme les cartes de l'appli.
    top = bar_y + bar_h + d["gap"]
    room = h - top - d["bottom"] - d["edge"]
    scale = min(room / shot.height, (w - 2 * d["side"]) / shot.width)
    sw, sh = round(shot.width * scale), round(shot.height * scale)
    x = (w - sw) // 2
    radius, border = d["radius"], 6
    frame = (sw + 2 * border, sh + 2 * border)
    for offset, color in ((d["edge"], tone["edge"]), (0, tone["line"])):
        block = Image.new("RGB", frame, color)
        page.paste(block, (x - border, top - border + offset), rounded(frame, radius + border))
    page.paste(shot.convert("RGB").resize((sw, sh), Image.LANCZOS), (x, top), rounded((sw, sh), radius))
    return page


def main():
    source, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
    made, absent = 0, []
    for locale, (suffix, which) in LOCALES.items():
        for device, d in DEVICES.items():
            folder = out / locale / device
            folder.mkdir(parents=True, exist_ok=True)
            for n, screen in enumerate(SCREENS, 1):
                shot = find(source, d["prefix"], screen[0], suffix)
                if shot is None:
                    absent.append(f"{locale} {device} {screen[0]}")
                    continue
                compose(Image.open(shot), screen[which], screen[3], d).save(folder / f"{n:02d}-{screen[0]}.png", optimize=True)
                made += 1
    print(f"IMAGES  {made} faites")
    for one in absent:
        print("ABSENTE", one)


if __name__ == "__main__":
    main()
