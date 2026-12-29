#!/usr/bin/env python3
"""Vérifie que chaque texte de l'app (L("…") et LF("…")) a sa traduction anglaise dans Strings.swift.
   python3 helium/tools/textes.py   (code de sortie 1 s'il en manque)"""
import pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent / "Helium"
text = r'"((?:[^"\\]|\\.)*)"'
keys = {}
for path in sorted(root.glob("*.swift")):
    if path.name != "Strings.swift":
        for m in re.finditer(r'\bLF?\(\s*' + text, path.read_text(encoding="utf-8")):
            keys.setdefault(m.group(1), path.name)
table = (root / "Strings.swift").read_text(encoding="utf-8").split("let ENGLISH")[1]
have, double = {}, []
for m in re.finditer(text + r"\s*:\s*" + text, table):
    if m.group(1) in have: double.append(m.group(1))
    have[m.group(1)] = m.group(2)
missing = [k for k in keys if k not in have]
bad = [k for k, v in have.items() if sorted(re.findall("%[@d]", k)) != sorted(re.findall("%[@d]", v))]
print(f"{len(keys)} textes dans le code, {len(have)} traduits")
for k in missing: print("MANQUE  ", k, "(", keys[k], ")")
for k in have:
    if k not in keys: print("inutile ", k)
for k in bad: print("VALEURS ", k)
for k in double: print("DOUBLE  ", k)          # une clé en double arrêterait l'app au lancement
sys.exit(1 if missing or bad or double else 0)
