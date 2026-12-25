"""Télécharge ce qu'il faut d'un modèle SimReady : les fichiers USD, les textures, la licence, la vignette."""
import os, sys, urllib.request, urllib.parse
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lister import tree

def wanted(rel):
    if rel.startswith(".metadata/LICENSE"): return True
    if "/source_assets/" in rel or "/runnables/" in rel or rel.endswith(".mdl"): return False
    if "/.thumbs/" in rel: return "/Textures/" not in rel and "256x256" in rel
    if rel.startswith(".metadata/") or "/.simready/" in rel: return False
    return rel.endswith((".usd", ".usda", ".usdc", ".png", ".jpg", ".jpeg", ".json"))

def fetch(name, root):
    total = 0
    for path, size in tree(name):
        rel = path[len(name) + 1:]
        if not wanted(rel): continue
        dest = os.path.join(root, name, rel)
        if os.path.exists(dest) and os.path.getsize(dest) == size: continue
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        url = "https://huggingface.co/datasets/nvidia/simready-assets/resolve/main/" + urllib.parse.quote(path)
        req = urllib.request.Request(url, headers={"User-Agent": "curl/8"})
        with urllib.request.urlopen(req, timeout=300) as r, open(dest, "wb") as f:
            while True:
                chunk = r.read(1 << 20)
                if not chunk: break
                f.write(chunk)
        total += size
    return total

if __name__ == "__main__":
    for name in sys.argv[2:]:
        print(name, round(fetch(name, sys.argv[1]) / 1e6, 1), "Mo téléchargés")
