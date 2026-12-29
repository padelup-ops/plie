"""Cherche l'élan de côté de chaque pilule pour que le tas reste bas et étalé : python sim/spread.py <binaire de la scène>."""
import json, os, random, subprocess, sys, tempfile
from concurrent.futures import ThreadPoolExecutor
here = os.path.dirname(os.path.abspath(__file__))
dots = json.load(open(f"{here}/../data/dots.json"))
random.seed(7)

WORDS = [(6.8, 7.5, 250), (8.45, 9.3, 230), (10, 11.5, 280), (11.7, 12.2, 230), (12.4, 13, 340)]      # début, fin, bord droit

def tops(frame):
    p = frame["p"]
    out = []
    for i in range(0, len(p), 16):
        x, y, c, s, k, _, half, r = p[i:i + 8]
        out.append((y - r * k - abs(s) * half * k, x))
    return out

def run(push):
    with tempfile.TemporaryDirectory() as d:
        json.dump([{**a, "vx": v, "w": w} for a, (v, w) in zip(dots, push)], open(f"{d}/i.json", "w"))
        subprocess.run([sys.argv[1], f"{d}/i.json", f"{d}/o.json"], env={**os.environ, "END": "13"}, capture_output=True, check=True)
        s = json.load(open(f"{d}/o.json"))
    # Les phrases s'écrivent en haut du sachet : une pilule n'y passe pas pendant qu'on les lit.
    cost = 0
    for a, b, right in WORDS:
        for f in s["frames"][round((a - 3.5) * 60):round((b - 3.5) * 60):3]:
            cost += sum(max(0, 372 - y) / 100 + 1 for y, x in tops(f) if y < 372 and x < right)
    rest = tops(s["frames"][round(2.7 * 60)])
    return min(y for y, x in rest) / 100 - cost

tries = [[(round(random.uniform(-420, 160)), round(random.uniform(-6, 6), 1)) for _ in dots] for _ in range(int(sys.argv[2]) if len(sys.argv) > 2 else 240)]
with ThreadPoolExecutor(4) as pool:
    scores = list(pool.map(run, tries))
best = max(range(len(tries)), key=lambda i: scores[i])
json.dump(tries[best], open(f"{here}/../data/push.json", "w"))
print("meilleur", round(scores[best], 1), tries[best])
