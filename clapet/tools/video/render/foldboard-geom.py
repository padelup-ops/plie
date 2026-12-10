# Mesure, sur les deux captures (clavier à droite, clavier à gauche), la bande qui change de côté et le décalage du clavier.
import sys, json, numpy as np
from PIL import Image
right, left, out = sys.argv[1:4]
R = np.asarray(Image.open(right).convert('RGB')).astype(int)
L = np.asarray(Image.open(left).convert('RGB')).astype(int)
H, W, _ = R.shape
d = np.abs(R - L).sum(2)
rows = (d > 40).mean(1)
y0 = next(y for y in range(int(H * 0.35), H) if rows[y] > 0.05)
y0 = max(0, y0 - 6)
band_r, band_l = R[y0:], L[y0:]
# Le clavier de droite décalé de s vers la gauche doit retomber sur celui de gauche.
best = None
for s in range(60, W // 2):
    e = np.abs(band_r[:, s:] - band_l[:, :W - s]).mean()
    if best is None or e < best[1]:
        best = (s, e)
s = best[0]
vals, counts = np.unique(band_r.reshape(-1, 3) // 4 * 4, axis=0, return_counts=True)
bg = vals[counts.argmax()]
g = {'y0': int(y0), 'xr0': int(s), 'xl1': int(W - s), 'bg': '#%02x%02x%02x' % tuple(int(c) for c in bg), 'W': W, 'H': H, 'err': round(float(best[1]), 2)}
json.dump(g, open(out, 'w'))
print(g)
