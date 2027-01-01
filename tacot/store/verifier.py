"""Contrôle les longueurs de la fiche App Store (store/fiche.md) contre les limites d'Apple, langue par langue."""
import os
import re
import sys

t = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "fiche.md"), encoding="utf-8").read()
LIMITS = {"Nom": 30, "Sous-titre": 30, "Texte promotionnel": 170, "Mots-clés": 100}
bad = 0
for part in re.split(r"\n## ", t):
    title = part.split("\n")[0]
    if "| Sous-titre |" not in part:
        continue
    print(title)
    values = {n: re.search(r"\| " + re.escape(n) + r" \| `?(.*?)`? \|", part).group(1) for n in LIMITS}
    values["Description"] = re.search(r"Description :\n\n```\n(.*?)\n```", part, re.S).group(1)
    for n, v in values.items():
        limit = LIMITS.get(n, 4000)
        bad += len(v) > limit
        print(("  ÉCHEC " if len(v) > limit else "  ok    ") + f"{n} : {len(v)}/{limit}")
    # Un mot-clé déjà dans le nom ou le sous-titre ne sert à rien.
    words = set(re.findall(r"\w+", (values["Nom"] + " " + values["Sous-titre"]).lower()))
    twice = [k for k in values["Mots-clés"].lower().split(",") if k in words]
    if twice:
        print("  déjà dans le nom :", ", ".join(twice))
sys.exit(1 if bad else 0)
