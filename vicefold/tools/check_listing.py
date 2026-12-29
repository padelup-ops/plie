"""VICEFOLD : refuse toute marque tierce dans la fiche App Store (règle 4.1 d'Apple) et vérifie les longueurs.

Usage : python3 check_listing.py   (code de sortie 1 s'il y a un problème)
Contrôle : tools/meta/vicefold.json (les sept langues), le nom affiché sous l'icône et les textes des autorisations
(project.yml et les InfoPlist.strings de chaque langue), les titres des captures (compose.py). La note pour Apple peut nommer le jeu : elle n'est pas publique.
"""
import glob
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
BRANDS = re.compile(r"\bGTA\b|GTADB|grand theft|leonida|vice\W?city|vice beach|rockstar|take\W?two|playstation|xbox|\bPS5\b|"
                    r"\blucia\b|\bjason\b|cocaine|WAiNK", re.I)
LIMITS = {"name": 30, "subtitle": 30, "keywords": 100, "promo": 170, "description": 4000}
EULA = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
bad = []


def look(where, text):
    for m in BRANDS.finditer(text):
        bad.append(f"{where} : « {m.group(0)} » dans « {text[max(0, m.start() - 30):m.end() + 30].strip()} »")


with open(os.path.join(ROOT, "tools", "meta", "vicefold.json"), encoding="utf-8") as f:
    locales = json.load(f)["locales"]
for loc, meta in locales.items():
    for key, limit in LIMITS.items():
        text = meta.get(key) or ""
        look(f"{loc}/{key}", text)
        if not text or len(text) > limit:
            bad.append(f"{loc}/{key} : {len(text)} caractères (de 1 à {limit})")
    if EULA not in meta.get("description", ""):
        bad.append(f"{loc} : lien EULA absent")

with open(os.path.join(HERE, "..", "project.yml"), encoding="utf-8") as f:
    for n, line in enumerate(f, 1):
        if re.search(r"CFBundleDisplayName|UsageDescription", line):
            look(f"project.yml:{n}", line)
# Sous l'icône et dans la barre d'état de l'iPad, le nom vient de ces fichiers (ils passent avant project.yml).
names = sorted(glob.glob(os.path.join(HERE, "..", "*", "*.lproj", "InfoPlist.strings")))
if not names:
    bad.append("InfoPlist.strings introuvables")
for path in names:
    with open(path, encoding="utf-8") as f:
        text = f.read()
    look(os.path.relpath(path, os.path.join(HERE, "..")), text)
with open(os.path.join(HERE, "compose.py"), encoding="utf-8") as f:
    look("compose.py (titres des captures)", re.search(r"^C = \{.*?^\}", f.read(), re.S | re.M).group(0))

print("\n".join(bad) if bad else f"fiche sans marque : {len(locales)} langues, longueurs correctes")
sys.exit(1 if bad else 0)
