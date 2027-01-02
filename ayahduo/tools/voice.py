"""AYAHDUO : les consignes dites à voix haute (« Écoute bien », « À toi ! »), enregistrées une fois pour toutes
avec une voix d'ElevenLabs et rangées dans l'appli. L'appli ne contacte jamais ElevenLabs : elle joue ces fichiers.

    python3 tools/voice.py            enregistre les consignes qui manquent ou dont le texte a changé
    python3 tools/voice.py --all      les réenregistre toutes
    python3 tools/voice.py --check    ne contacte personne : vérifie que chaque consigne a son fichier, au bon texte

Les textes sont ceux de `Prompt` dans AyahDuo/Player.swift : c'est là qu'on les change, puis on relance cet outil.
La voix ne dit que des consignes. Elle ne récite jamais le Coran et n'en lit aucune traduction (voir SOURCES.md).

Chaque consigne est enregistrée trois fois. Chaque prise est réécoutée par une transcription automatique : une
prise qui ne dit pas exactement le texte est écartée, et parmi celles qui restent on garde celle de durée médiane.
Le fichier gardé est débarrassé de ses silences, mis au même niveau que les autres, et écrit en AAC.

Clé : ELEVENLABS_API_KEY (ou un proxy qui la pose). Il faut ffmpeg et numpy. Un forfait payant d'ElevenLabs est
nécessaire pour un usage commercial des voix.
"""
import difflib
import json
import os
import pathlib
import re
import statistics
import subprocess
import sys
import unicodedata
import urllib.error
import urllib.request
import uuid

HERE = pathlib.Path(__file__).resolve().parent
APP = HERE.parent / "AyahDuo"
OUT = APP / "Content" / "prompts"
NOTE = OUT / "prompts.json"
API = "https://api.elevenlabs.io"
# Jessica : une voix jeune, claire et chaleureuse, vérifiée par ElevenLabs en anglais et en français avec ce modèle.
VOICE = {"name": "Jessica", "id": "cgSgspJ2msm6clMCkdW9", "model": "eleven_multilingual_v2",
         "settings": {"stability": 0.5, "similarity_boost": 0.8, "style": 0.25, "use_speaker_boost": True, "speed": 0.92}}
SEEDS = (11, 23, 37)
RATE = 44100
LEVEL, CEILING = 10 ** (-19 / 20), 10 ** (-1.5 / 20)      # le niveau moyen visé, et la crête à ne pas dépasser


def lines():
    """Les consignes de l'appli : {nom: {"en": texte, "fr": texte}}, lues dans Player.swift."""
    source = (APP / "Player.swift").read_text()
    body = source[source.index("enum Prompt"):source.index("final class Voice")]
    found = re.findall(r'case \.(\w+): return tr\("((?:[^"\\]|\\.)*)", "((?:[^"\\]|\\.)*)"\)', body)
    names = re.search(r"case ([\w, ]+)\n", body).group(1).replace(" ", "").split(",")
    if sorted(names) != sorted(n for n, _, _ in found):
        sys.exit(f"ÉCHEC   les consignes de Player.swift ne se lisent pas toutes : {names} / {[n for n, _, _ in found]}")
    return {name: {"en": en, "fr": fr} for name, en, fr in found}


def headers(extra):
    key = os.environ.get("ELEVENLABS_API_KEY")
    return {**extra, **({"xi-api-key": key} if key else {})}


def speak(text, seed):
    req = urllib.request.Request(f"{API}/v1/text-to-speech/{VOICE['id']}?output_format=mp3_44100_128", method="POST",
                                 data=json.dumps({"text": text, "model_id": VOICE["model"], "seed": seed, "voice_settings": VOICE["settings"]}).encode(),
                                 headers=headers({"Content-Type": "application/json", "Accept": "audio/mpeg"}))
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def heard(mp3, tongue):
    """Ce qu'une transcription automatique entend dans la prise."""
    mark = uuid.uuid4().hex
    parts = b""
    for name, value in (("model_id", "scribe_v1"), ("language_code", tongue)):
        parts += f'--{mark}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode()
    parts += f'--{mark}\r\nContent-Disposition: form-data; name="file"; filename="prise.mp3"\r\nContent-Type: audio/mpeg\r\n\r\n'.encode() + mp3 + f"\r\n--{mark}--\r\n".encode()
    req = urllib.request.Request(f"{API}/v1/speech-to-text", method="POST", data=parts,
                                 headers=headers({"Content-Type": f"multipart/form-data; boundary={mark}"}))
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.loads(r.read()).get("text", "")


def plain(text):
    """Le texte sans ponctuation ni majuscules, pour comparer ce qui est dit à ce qui devait l'être."""
    text = unicodedata.normalize("NFC", text).lower().replace("’", "'")
    return " ".join(re.sub(r"[^\w' ]", " ", text).split())


def samples(mp3):
    import numpy as np
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", "pipe:0", "-f", "f32le", "-ac", "1", "-ar", str(RATE), "pipe:1"],
                         input=mp3, capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def tidy(x):
    """Sans les silences du début et de la fin, au niveau commun, avec une entrée et une sortie douces."""
    import numpy as np
    window = int(0.01 * RATE)
    loud = np.sqrt(np.convolve(x ** 2, np.ones(window) / window, mode="same"))
    on = np.nonzero(loud > loud.max() * 10 ** (-38 / 20))[0]
    x = x[max(0, on[0] - int(0.03 * RATE)):min(len(x), on[-1] + int(0.14 * RATE))].copy()
    voiced = x[np.abs(x) > np.abs(x).max() * 0.05]
    x *= min(LEVEL / np.sqrt(np.mean(voiced ** 2)), CEILING / np.abs(x).max())
    a, r = int(0.008 * RATE), int(0.07 * RATE)
    x[:a] *= np.linspace(0, 1, a)
    x[-r:] *= np.linspace(1, 0, r)
    return x


def write(x, path):
    import numpy as np
    path.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "pipe:0",
                    "-c:a", "aac", "-b:a", "96k", "-movflags", "+faststart", str(path)], input=x.astype(np.float32).tobytes(), check=True)


def check(want, note):
    bad = []
    for name, texts in want.items():
        for tongue, text in texts.items():
            kept = ((note.get("lines") or {}).get(tongue) or {}).get(name) or {}
            if not (OUT / tongue / f"{name}.m4a").exists():
                bad.append(f"{tongue}/{name} : pas de fichier")
            elif kept.get("text") != text:
                bad.append(f"{tongue}/{name} : le texte a changé (« {kept.get('text')} » → « {text} »)")
    for f in sorted(OUT.glob("*/*.m4a")):
        if f.stem not in want:
            bad.append(f"{f.parent.name}/{f.name} : ce fichier ne correspond plus à aucune consigne")
    return bad


def main():
    want = lines()
    note = json.loads(NOTE.read_text()) if NOTE.exists() else {}
    if "--check" in sys.argv:
        bad = check(want, note)
        for b in bad:
            print("ÉCHEC  ", b)
        print(f"CONSIGNES {len(want)} en {len(next(iter(want.values())))} langues :", "toutes enregistrées" if not bad else f"{len(bad)} à refaire (python3 tools/voice.py)")
        sys.exit(1 if bad else 0)

    every = "--all" in sys.argv or note.get("voice") != VOICE
    note = {"voice": VOICE, "lines": note.get("lines") or {}} if not every else {"voice": VOICE, "lines": {}}
    failed = 0
    for name, texts in want.items():
        for tongue, text in texts.items():
            kept = note["lines"].setdefault(tongue, {})
            path = OUT / tongue / f"{name}.m4a"
            if not every and path.exists() and (kept.get(name) or {}).get("text") == text:
                continue
            takes = []
            for seed in SEEDS:
                try:
                    mp3 = speak(text, seed)
                    said = heard(mp3, tongue)
                except urllib.error.HTTPError as e:
                    sys.exit(f"ÉCHEC   ElevenLabs a refusé : {e.code} {e.read()[:300]!r}")
                close = difflib.SequenceMatcher(None, plain(said), plain(text)).ratio()
                x = tidy(samples(mp3))
                takes.append({"seed": seed, "said": said, "close": close, "seconds": len(x) / RATE, "x": x})
            good = [t for t in takes if t["close"] >= 0.92 and 0.35 <= t["seconds"] <= 0.9 + 0.13 * len(text)]
            print(f"{tongue}/{name:9} « {text} » :", " | ".join(f"{t['seconds']:.2f} s, entendu « {t['said']} »" + ("" if t in good else " ✗") for t in takes))
            if not good:
                failed += 1
                print("ÉCHEC   aucune prise ne dit ce texte : le fichier n'est pas écrit")
                continue
            middle = statistics.median(t["seconds"] for t in good)
            best = min(good, key=lambda t: abs(t["seconds"] - middle))
            write(best["x"], path)
            kept[name] = {"text": text, "seed": best["seed"], "seconds": round(best["seconds"], 2)}
    for tongue in list(note["lines"]):      # une consigne retirée de l'appli n'a plus de fichier
        for name in [n for n in note["lines"][tongue] if n not in want]:
            (OUT / tongue / f"{name}.m4a").unlink(missing_ok=True)
            del note["lines"][tongue][name]
    NOTE.write_text(json.dumps(note, ensure_ascii=False, indent=1, sort_keys=True) + "\n")
    bad = check(want, note)
    print("CONSIGNES", "toutes enregistrées" if not bad else f"{len(bad)} manquent", f"| {failed} échec(s)" if failed else "")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
