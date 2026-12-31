"""Contrôle les longueurs de la fiche App Store (store/fiche.md) contre les limites d'Apple."""
import os
import re
import sys

t = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "fiche.md"), encoding="utf-8").read()


def cell(name):
    return re.search(r"\| " + re.escape(name) + r" \| `?(.*?)`? \|", t).group(1)


checks = [("Nom", cell("Nom"), 30), ("Sous-titre", cell("Sous-titre"), 30), ("Texte promotionnel", cell("Texte promotionnel"), 170),
          ("Mots-clés", cell("Mots-clés"), 100), ("Description", re.search(r"Description :\n\n```\n(.*?)\n```", t, re.S).group(1), 4000)]
bad = [n for n, v, m in checks if len(v) > m]
for n, v, m in checks:
    print(("ÉCHEC " if len(v) > m else "ok    ") + f"{n} : {len(v)}/{m}")
sys.exit(1 if bad else 0)
