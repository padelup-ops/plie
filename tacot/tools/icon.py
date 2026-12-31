"""Dessine l'icône de Tacot : une vieille voiture blanche, de profil, phare allumé, sur un bleu de panneau routier.
Usage : python3 tacot/tools/icon.py  (écrit Tacot/Assets.xcassets/AppIcon.appiconset/icon.png)
"""
import os

from PIL import Image, ImageDraw

S = 4
N = 1024 * S
BLUE, WHITE, INK, YELLOW = (27, 79, 156), (255, 255, 255), (18, 24, 31), (255, 201, 74)
img = Image.new("RGB", (N, N), BLUE)
d = ImageDraw.Draw(img)


def p(*xy):
    return [v * S for v in xy]


def poly(points, fill):
    d.polygon([(x * S, y * S) for x, y in points], fill=fill)


# Le faisceau du phare
poly([(800, 566), (1024, 470), (1024, 700), (800, 600)], YELLOW)
# La cabine haute, la vitre, le capot long, le marchepied
d.rounded_rectangle(p(210, 288, 540, 640), 58 * S, fill=WHITE)
d.rounded_rectangle(p(262, 344, 486, 482), 26 * S, fill=BLUE)
d.rectangle(p(364, 344, 384, 482), fill=WHITE)
d.rounded_rectangle(p(470, 470, 790, 650), 44 * S, fill=WHITE)
for x in (590, 634, 678):
    d.rounded_rectangle(p(x, 520, x + 16, 606), 8 * S, fill=BLUE)
d.rounded_rectangle(p(150, 622, 860, 676), 27 * S, fill=WHITE)
# Le phare rond
d.ellipse(p(752, 528, 846, 622), fill=WHITE)
d.ellipse(p(772, 548, 826, 602), fill=YELLOW)
# Les roues et leurs ailes
for cx in (312, 706):
    d.ellipse(p(cx - 134, 556, cx + 134, 824), fill=BLUE)
    d.ellipse(p(cx - 112, 578, cx + 112, 802), fill=WHITE)
    d.ellipse(p(cx - 78, 612, cx + 78, 768), fill=INK)
    d.ellipse(p(cx - 28, 662, cx + 28, 718), fill=WHITE)
here = os.path.dirname(os.path.abspath(__file__))
img.resize((1024, 1024), Image.LANCZOS).save(os.path.join(here, "..", "Tacot", "Assets.xcassets", "AppIcon.appiconset", "icon.png"))
