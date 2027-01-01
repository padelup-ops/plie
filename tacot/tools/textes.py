"""Les textes de Tacot dans chaque langue.

Le français est écrit dans le code : tr("Un acompte de {0} est demandé", …). Les autres langues sont dans
Tacot/Donnees/textes.<langue>.json, avec la phrase française comme clé. Cet outil relève tout ce qui doit être traduit, et refuse :
une phrase sans traduction, une traduction qui ne sert plus, un emplacement {0} perdu ou ajouté.

  python3 tools/textes.py             contrôle
  python3 tools/textes.py --manque en la liste de ce qui manque, en JSON
  python3 tools/textes.py --nettoie   retire les traductions qui ne servent plus
"""
import glob
import json
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Tacot")
LANGS = ["en", "de", "nl"]


def literal(s, i):
    """La chaîne Swift qui commence en s[i] == '"' : (texte, position après)."""
    out, i = [], i + 1
    while s[i] != '"':
        if s[i] == "\\":
            c = s[i + 1]
            if c == "(":
                raise ValueError("interpolation interdite dans tr() : " + s[i - 40:i + 40])
            if c == "u":
                end = s.index("}", i)
                out.append(chr(int(s[i + 3:end], 16)))
                i = end + 1
                continue
            out.append({"n": "\n", "t": "\t"}.get(c, c))
            i += 2
            continue
        out.append(s[i])
        i += 1
    return "".join(out), i + 1


def keys():
    """Toutes les phrases françaises à traduire, dans l'ordre du code, avec l'endroit où elles servent."""
    found = {}
    for path in sorted(glob.glob(os.path.join(ROOT, "*.swift"))) + [os.path.join(ROOT, "..", "tools", "site", "main.swift")]:
        s = open(path, encoding="utf-8").read()
        for m in re.finditer(r'(?<![A-Za-z_])tr\((?=")', s):
            text, _ = literal(s, m.end())
            found.setdefault(text, os.path.basename(path) if "site" not in path else "site")
    for p in json.load(open(os.path.join(ROOT, "Donnees", "pannes.json"), encoding="utf-8")):
        texts = [p["nom"], p["resume"], p["probleme"], p.get("prise_en_charge")] + p["a_demander"] + p["a_verifier_sur_place"]
        texts += [u.get("note") for u in p["applications"]]
        for t in texts:
            if t:
                found.setdefault(t, "pannes.json")
    return found


def path(lang):
    return os.path.join(ROOT, "Donnees", f"textes.{lang}.json")


def table(lang):
    return json.load(open(path(lang), encoding="utf-8")) if os.path.exists(path(lang)) else {}


def write(lang, t, order):
    rank = {k: i for i, k in enumerate(order)}
    t = dict(sorted(t.items(), key=lambda kv: rank.get(kv[0], 10 ** 6)))
    json.dump(t, open(path(lang), "w", encoding="utf-8"), ensure_ascii=False, indent=0)


if __name__ == "__main__":
    k = keys()
    if "--manque" in sys.argv:
        t = table(sys.argv[sys.argv.index("--manque") + 1])
        print(json.dumps([x for x in k if x not in t], ensure_ascii=False, indent=0))
        sys.exit(0)
    bad = 0
    for lang in LANGS:
        t = table(lang)
        if "--nettoie" in sys.argv:
            t = {a: b for a, b in t.items() if a in k}
            write(lang, t, k)
        missing, extra = [x for x in k if not t.get(x)], [x for x in t if x not in k]
        holes = [x for x in k if t.get(x) and sorted(re.findall(r"\{\d\}", x)) != sorted(re.findall(r"\{\d\}", t[x]))]
        print(f"{lang} : {len(k)} phrases, {len(missing)} sans traduction, {len(extra)} en trop, {len(holes)} emplacements faux")
        for name, some in (("manque", missing), ("en trop", extra), ("emplacement", holes)):
            for x in some[:5]:
                print(f"   {name} [{k.get(x, '?')}] {x[:90]!r}")
        bad += len(missing) + len(extra) + len(holes)
    sys.exit(1 if bad else 0)
