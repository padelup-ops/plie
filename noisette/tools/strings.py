"""BUTTERPANIC (dossier noisette) : vérifie que chaque texte du jeu est traduit dans toutes les langues.

Dans le code, un texte s'écrit T("français", "anglais"). Le français et l'anglais sont donc dans le code ; les autres
langues (japonais, chinois simplifié, chinois traditionnel) sont dans Noisette/Strings.json, rangées sous le texte anglais,
où chaque valeur glissée dans la phrase est remplacée par %@ (ou %1$@, %2$@ quand l'ordre change).

python3 noisette/tools/strings.py          -> liste ce qui manque ou ne sert plus
python3 noisette/tools/strings.py --keys   -> affiche tous les textes anglais attendus
"""
import glob
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(HERE, "..", "Noisette")
LANGS = ["ja", "zh-Hans", "zh-Hant"]


def literal(src, i):
    """Lit une chaîne Swift à partir du guillemet ouvrant ; rend (modèle avec %@, position après le guillemet fermant)."""
    assert src[i] == '"', src[i:i + 30]
    i += 1
    out = []
    while src[i] != '"':
        if src[i] == "\\":
            nxt = src[i + 1]
            if nxt == "(":
                depth, i = 1, i + 2
                while depth:
                    if src[i] == '"':            # une chaîne à l'intérieur de la valeur glissée
                        _, i = literal(src, i)
                        continue
                    depth += src[i] == "("
                    depth -= src[i] == ")"
                    i += 1
                out.append("%@")
                continue
            out.append({"n": "\n", '"': '"', "\\": "\\", "t": "\t"}.get(nxt, nxt))
            i += 2
            continue
        out.append(src[i])
        i += 1
    return "".join(out), i + 1


def keys():
    found = {}
    for path in sorted(glob.glob(os.path.join(APP, "*.swift"))):
        src = open(path, encoding="utf-8").read()
        for m in re.finditer(r'(?<![A-Za-z0-9_.])T\(\s*"', src):
            fr, i = literal(src, m.end() - 1)
            j = re.match(r'\s*,\s*', src[i:])
            if not j or src[i + j.end()] != '"':
                continue
            en, _ = literal(src, i + j.end())
            found.setdefault(en, (fr, os.path.basename(path)))
        # Les noms des contre-la-montre : Course(id: …, fr: "…", en: "…")
        for m in re.finditer(r'\bfr:\s*"([^"\\]*)",\s*en:\s*"([^"\\]*)"', src):
            found.setdefault(m.group(2), (m.group(1), os.path.basename(path)))
    # Les textes des fichiers de données : noms et conseils des poêles, des ingrédients.
    for name in ("Levels.json", "Ingredients.json"):
        for item in json.load(open(os.path.join(APP, name), encoding="utf-8")):
            for fr, en in (("fr", "en"), ("tipFr", "tipEn")):
                if item.get(en):
                    found.setdefault(item[en], (item[fr], name))
    return found


def main():
    wanted = keys()
    if "--keys" in sys.argv:
        for en, (fr, where) in wanted.items():
            print(json.dumps(en, ensure_ascii=False), "  #", fr, "·", where)
        print(len(wanted), "textes")
        return
    path = os.path.join(APP, "Strings.json")
    have = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {}
    bad = 0
    for en in wanted:
        for lang in LANGS:
            text = have.get(en, {}).get(lang)
            if not text:
                bad += 1
                print("MANQUE", lang, json.dumps(en, ensure_ascii=False))
            elif len(re.findall(r"%(?:\d\$)?@", text)) != en.count("%@"):
                bad += 1
                print("VALEURS", lang, json.dumps(en, ensure_ascii=False), "->", text)
    for en in have:
        if en not in wanted:
            print("inutile", json.dumps(en, ensure_ascii=False))
    print("TOUT EST TRADUIT" if not bad else f"{bad} problème(s)", "·", len(wanted), "textes,", len(LANGS), "langues")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
