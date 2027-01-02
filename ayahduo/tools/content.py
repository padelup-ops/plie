"""AYAHDUO : prépare le contenu embarqué dans l'appli (AyahDuo/Content/quran.json, AyahDuo/Fonts).

Rien n'est généré ni réécrit : chaque texte vient tel quel de sa source, avec sa licence (voir SOURCES.md).
  - texte arabe et noms des sourates : Tanzil (CC BY 3.0, copie à l'identique) ;
  - traduction anglaise : ClearQuran, Talal Itani (CC BY-ND 4.0, usage commercial permis) ;
  - traduction française : QuranEnc, Rachid Maach (republication à l'identique, avec source et version) ;
  - translittération : quran-json (CC BY-SA 4.0, produite par règles, PAS ENCORE RELUE par un lecteur qualifié) ;
  - police : Amiri Quran (SIL Open Font License 1.1).
Aucun audio n'est embarqué : les conditions de Quran Foundation interdisent de l'inclure dans l'appli. L'appli
l'écoute ou le télécharge chez Quran Foundation à la demande de l'utilisateur (AyahDuo/Recitations.swift).

  python3 tools/content.py            # télécharge et écrit le contenu
  python3 tools/content.py --audio    # vérifie en plus que chaque audio existe chez Quran Foundation et que le
                                      # découpage en mots correspond à celui de l'audio mot à mot
"""
import concurrent.futures
import io
import json
import pathlib
import re
import sys
import urllib.request
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "AyahDuo" / "Content"
FONTS = ROOT / "AyahDuo" / "Fonts"
CACHE = ROOT / "tools" / ".cache"
AGENT = "AyahDuoBuild/0.1"

# Le parcours (le même que Shared/Journey.swift) : numéro, nom en lettres latines, sens du nom en français.
# Les noms français sont les titres d'usage des traductions françaises ; à faire relire avec le reste.
SURAHS = [
    (1, "Al-Fatiha", "L'Ouverture"), (93, "Ad-Duha", "Le Jour montant"), (94, "Ash-Sharh", "L'Ouverture de la poitrine"),
    (95, "At-Tin", "Le Figuier"), (96, "Al-Alaq", "L'Adhérence"), (97, "Al-Qadr", "La Destinée"),
    (98, "Al-Bayyinah", "La Preuve"), (99, "Az-Zalzalah", "La Secousse"), (100, "Al-Adiyat", "Les Coursiers"),
    (101, "Al-Qari'ah", "Le Fracas"), (102, "At-Takathur", "La Course aux richesses"), (103, "Al-Asr", "Le Temps"),
    (104, "Al-Humazah", "Les Calomniateurs"), (105, "Al-Fil", "L'Éléphant"), (106, "Quraysh", "Quraych"),
    (107, "Al-Ma'un", "L'Ustensile"), (108, "Al-Kawthar", "L'Abondance"), (109, "Al-Kafirun", "Les Infidèles"),
    (110, "An-Nasr", "Le Secours"), (111, "Al-Masad", "Les Fibres"), (112, "Al-Ikhlas", "Le Monothéisme pur"),
    (113, "Al-Falaq", "L'Aube naissante"), (114, "An-Nas", "Les Hommes"),
]

TANZIL_TEXT = "https://tanzil.net/pub/download/index.php?quranType=uthmani&outType=txt-2&agree=true"
TANZIL_META = "https://tanzil.net/res/text/metadata/quran-data.js"
CLEARQURAN = "https://d.clearquran.com/text/clearquran-txt-allah-edition.zip"
QURANENC = "https://quranenc.com/api/v1/translation/sura/french_rashid/{}"
QURANENC_LIST = "https://quranenc.com/api/v1/translations/list/fr"
TRANSLIT = "https://quran.datatins.com/transliteration/en-simple/chapters/{}.json"
FONT = "https://cdn.jsdelivr.net/gh/google/fonts@main/ofl/amiriquran/AmiriQuran-Regular.ttf"
FONT_LICENSE = "https://cdn.jsdelivr.net/gh/google/fonts@main/ofl/amiriquran/OFL.txt"
# Les audios, chez Quran Foundation (les mêmes adresses que Shared/Quran.swift).
VERSE_AUDIO = "https://mirrors.quranicaudio.com/everyayah/Husary_Muallim_128kbps/{:03d}{:03d}.mp3"
WORD_AUDIO = "https://audio.qurancdn.com/wbw/{:03d}_{:03d}_{:03d}.mp3"
WORDS_API = "https://api.quran.com/api/v4/verses/by_chapter/{}?words=true&per_page=50"


def fetch(url, name=None, binary=False):
    """Télécharge une fois, puis relit la copie locale (tools/.cache, hors du dépôt)."""
    CACHE.mkdir(parents=True, exist_ok=True)
    path = CACHE / (name or re.sub(r"[^A-Za-z0-9.]+", "_", url)[-120:])
    if not path.exists():
        req = urllib.request.Request(url, headers={"User-Agent": AGENT})
        with urllib.request.urlopen(req, timeout=60) as r:
            path.write_bytes(r.read())
    return path.read_bytes() if binary else path.read_text(encoding="utf-8")


def marks_only(token):
    """Un signe de pause ou d'annotation seul : il appartient au mot qui le précède."""
    return all(0x06D6 <= ord(c) <= 0x06ED for c in token)


def words_of(text):
    out = []
    for token in text.split(" "):
        if out and marks_only(token):
            out[-1] += " " + token
        else:
            out.append(token)
    return out


def main():
    wanted = {n for n, _, _ in SURAHS}

    # Le texte arabe de Tanzil, à l'identique, avec son avis de licence.
    raw = fetch(TANZIL_TEXT, "tanzil-uthmani.txt")
    lines = [l for l in raw.splitlines() if re.match(r"^\d+\|\d+\|", l)]
    notice = "\n".join(l for l in raw.splitlines() if l.startswith("#"))
    assert len(lines) == 6236 and "Tanzil Quran Text (Uthmani" in notice, "le fichier de Tanzil n'a pas la forme attendue"
    arabic = {}
    for line in lines:
        s, a, text = line.split("|", 2)
        arabic[(int(s), int(a))] = text
    basmala = arabic[(1, 1)]

    # Les noms des sourates : métadonnées de Tanzil (CC BY 3.0).
    meta = fetch(TANZIL_META, "tanzil-quran-data.js")
    names = {}
    for i, m in enumerate(re.finditer(r"\[(\d+), (\d+), (\d+), (\d+), '([^']+)', \"([^\"]+)\", '((?:[^'\\]|\\.)*)', '(\w+)'\]", meta), start=1):
        names[i] = {"ayas": int(m.group(2)), "ar": m.group(5), "en": m.group(7).replace("\\'", "'")}
        if i == 114:
            break
    assert len(names) == 114, f"métadonnées de Tanzil : {len(names)} sourates lues"

    # La traduction anglaise : ClearQuran (Talal Itani), édition « Allah ».
    z = zipfile.ZipFile(io.BytesIO(fetch(CLEARQURAN, "clearquran-allah.zip", binary=True)))
    english = {}
    for line in z.read("clearquran-allah-edition.txt").decode("utf-8").splitlines():
        m = re.match(r"^(\d+)\|(\d+)\|(.*)$", line)
        if m:
            english[(int(m.group(1)), int(m.group(2)))] = m.group(3).strip()
    assert len(english) == 6236, f"ClearQuran : {len(english)} versets lus"

    # La traduction française : QuranEnc, Rachid Maach, avec sa version.
    listing = json.loads(fetch(QURANENC_LIST, "quranenc-list-fr.json"))
    edition = next(t for t in listing["translations"] if t["key"] == "french_rashid")

    surahs = []
    for n, latin, french_name in sorted(SURAHS):
        info = names[n]
        fr = {int(r["aya"]): r for r in json.loads(fetch(QURANENC.format(n), f"quranenc-fr-{n}.json"))["result"]}
        tl = {int(v["id"]): v["transliteration"] for v in json.loads(fetch(TRANSLIT.format(n), f"translit-{n}.json"))["verses"]}
        verses, opening = [], None
        for a in range(1, info["ayas"] + 1):
            text = arabic[(n, a)]
            # Tanzil écrit la basmala devant le premier verset (sauf Al-Fatiha, où elle est le verset 1) : l'appli
            # l'affiche à part, au-dessus de la sourate, telle que Tanzil l'écrit pour cette sourate (dans 95 et 97,
            # son premier mot porte une chadda).
            if a == 1 and n != 1:
                tokens = text.split(" ")
                opening, text = " ".join(tokens[:4]), " ".join(tokens[4:])
                assert opening.replace("\u0651", "") == basmala.replace("\u0651", ""), f"{n}:1 ne commence pas par la basmala"
            verse = {"n": a, "ar": text, "words": words_of(text), "tl": tl[a], "en": english[(n, a)], "fr": fr[a]["translation"].strip()}
            note = (fr[a].get("footnotes") or "").strip()
            if note:
                verse["frNote"] = note
            assert " ".join(verse["words"]) == text
            verses.append(verse)
        surah = {"id": n, "ar": info["ar"], "name": latin, "en": info["en"], "fr": french_name, "verses": verses}
        if opening:
            surah["basmala"] = opening
        surahs.append(surah)

    OUT.mkdir(parents=True, exist_ok=True)
    library = {"frenchEdition": f'{edition["title"]} ({edition["version"]})', "surahs": surahs}
    (OUT / "quran.json").write_text(json.dumps(library, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    (OUT / "TANZIL-NOTICE.txt").write_text(notice + "\n", encoding="utf-8")

    FONTS.mkdir(parents=True, exist_ok=True)
    (FONTS / "AmiriQuran-Regular.ttf").write_bytes(fetch(FONT, "AmiriQuran-Regular.ttf", binary=True))
    (FONTS / "AmiriQuran-OFL.txt").write_text(fetch(FONT_LICENSE, "AmiriQuran-OFL.txt"), encoding="utf-8")

    verses = sum(len(s["verses"]) for s in surahs)
    words = sum(len(v["words"]) for s in surahs for v in s["verses"])
    print(f"CONTENU  ok : {len(surahs)} sourates, {verses} versets, {words} mots ; français : {library['frenchEdition']}")

    if "--audio" in sys.argv:
        check_audio(surahs)


def exists(url):
    req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": AGENT})
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            return r.status == 200
    except Exception:
        return False


def check_audio(surahs):
    """Le découpage en mots doit être celui de l'audio mot à mot, et chaque fichier doit exister."""
    urls, bad = [], 0
    for s in surahs:
        api = json.loads(fetch(WORDS_API.format(s["id"]), f"words-{s['id']}.json"))
        counts = {v["verse_number"]: sum(1 for w in v["words"] if w["char_type_name"] == "word") for v in api["verses"]}
        for v in s["verses"]:
            if counts.get(v["n"]) != len(v["words"]):
                bad += 1
                print(f"ÉCART  {s['id']}:{v['n']} : {len(v['words'])} mots ici, {counts.get(v['n'])} dans l'audio mot à mot")
            urls.append(VERSE_AUDIO.format(s["id"], v["n"]))
            urls += [WORD_AUDIO.format(s["id"], v["n"], i + 1) for i in range(len(v["words"]))]
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        missing = [u for u, ok in zip(urls, pool.map(exists, urls)) if not ok]
    for u in missing[:20]:
        print("ABSENT ", u)
    print(f"AUDIO  {'ok' if not missing and not bad else 'ÉCHEC'} : {len(urls)} fichiers vérifiés, {len(missing)} absents, {bad} écarts de découpage")
    sys.exit(1 if missing or bad else 0)


if __name__ == "__main__":
    main()
