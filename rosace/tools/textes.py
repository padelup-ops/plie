#!/usr/bin/env python3
"""Liste les textes de l'appli (L("…") et LF("…")) et vérifie que chacun a sa traduction dans Strings.swift
   (anglais, japonais) et dans StringsDE.swift (allemand).
   python3 tools/textes.py          : dit ce qui manque et ce qui ne sert plus (code de sortie 1 s'il en manque)
   python3 tools/textes.py --liste  : affiche toutes les clés
"""
import pathlib, re, sys

root = pathlib.Path(__file__).resolve().parent.parent / "Rosace"
call = re.compile(r'\bLF?\(\s*"((?:[^"\\]|\\.)*)"')
keys = {}
for path in sorted(root.glob("*.swift")):
    if path.name in ("Strings.swift", "StringsDE.swift"):
        continue
    for match in call.finditer(path.read_text(encoding="utf-8")):
        keys.setdefault(match.group(1), path.name)

table = (root / "Strings.swift").read_text(encoding="utf-8")
entry = re.compile(r'^\s*"((?:[^"\\]|\\.)*)":\s*\("((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"\),?\s*$', re.M)
have = {m.group(1): (m.group(2), m.group(3)) for m in entry.finditer(table)}
entry_de = re.compile(r'^\s*"((?:[^"\\]|\\.)*)":\s*"((?:[^"\\]|\\.)*)",?\s*$', re.M)
german = {m.group(1): m.group(2) for m in entry_de.finditer((root / "StringsDE.swift").read_text(encoding="utf-8"))}

if "--liste" in sys.argv:
    for key in keys:
        print(key)
    sys.exit(0)

missing = [k for k in keys if k not in have or k not in german]
unused = [k for k in {**have, **german} if k not in keys]
bad = []
for key, (en, ja) in have.items():
    for text in (en, ja, german.get(key, key)):
        if sorted(re.findall(r"%[@d]", key)) != sorted(re.findall(r"%[@d]", text)):
            bad.append(key)
# Les exemples et les jours fériés portent leurs langues à l'appel : il en faut quatre (fr, en, ja, de).
literal = r'"(?:[^"\\]|\\.)*"'
for path in sorted(root.glob("*.swift")):
    for match in re.finditer(r'\b(?:s|pick)\((' + literal + r'(?:\s*,\s*' + literal + r')*)\)', path.read_text(encoding="utf-8")):
        if len(re.findall(literal, match.group(1))) != 4:
            bad.append(path.name + " : " + match.group(1))
print(f"{len(keys)} textes dans le code, {len(have)} traduits")
for key in missing:
    print("MANQUE  ", key, " (", keys[key], ")")
for key in unused:
    print("inutile ", key)
for key in sorted(set(bad)):
    print("VALEURS ", key)
sys.exit(1 if missing or bad else 0)
