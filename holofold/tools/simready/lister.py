"""Liste les fichiers d'un dossier du jeu de données (chemin, taille)."""
import json, re, sys, urllib.request, urllib.parse
def tree(path):
    url = "https://huggingface.co/api/datasets/nvidia/simready-assets/tree/main/" + urllib.parse.quote(path) + "?recursive=true&limit=1000"
    out = []
    while url:
        req = urllib.request.Request(url, headers={"User-Agent": "curl/8"})
        with urllib.request.urlopen(req, timeout=60) as r:
            data = json.load(r)
            link = r.headers.get("Link") or ""
        out += [(d["path"], d.get("size", 0)) for d in data if d["type"] == "file"]
        m = re.search(r'<([^>]+)>;\s*rel="next"', link)
        url = m.group(1) if m else None
    return out
if __name__ == "__main__":
    for name in sys.argv[1:]:
        files = tree(name)
        keep = [f for f in files if "/.thumbs/" not in f[0]]
        print(name, len(files), "fichiers,", round(sum(s for _, s in keep) / 1e6, 1), "Mo sans vignettes")
        for p, s in keep: print("   ", s, p[len(name) + 1:])
        for p, s in files:
            if "/.thumbs/" in p and "Textures" not in p: print("    vignette", s, p[len(name) + 1:])
