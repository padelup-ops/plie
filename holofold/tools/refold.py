# Replie une capture d'écran « mode coin » dans l'espace et la photographie depuis l'œil pour lequel elle a été dessinée :
# si la géométrie est juste, l'objet se recolle et tient debout dans le coin.
import sys, math
import numpy as np
from PIL import Image

def refold(path, out, fold_deg, view, shift=(0,0,0), fov=17, size_px=900):
    img = np.asarray(Image.open(path).convert('RGB')).astype(np.float32)
    Hpx, Wpx, _ = img.shape
    ppm = 2868 / (2868 / 460 * 0.0254) / 3.0   # points par mètre (460 ppp, 3 pixels par point)
    W = (Wpx / 3) / ppm; H = (Hpx / 3) / ppm
    Hw = Hf = H / 2
    lift = math.radians(180 - fold_deg)
    size = min(Hf * 0.8, W * 0.5, Hw * 0.8)
    pivot = np.array([0, size * 0.45, Hf * 0.5])
    turn, rise, dist = math.radians(view[0]), math.radians(view[1]), view[2] / 100
    eye = pivot + dist * np.array([math.sin(turn) * math.cos(rise), math.sin(rise), math.cos(turn) * math.cos(rise)])
    cam = eye + np.array(shift)   # l'endroit d'où l'on photographie (= l'œil, sauf pour montrer que l'illusion casse ailleurs)
    f = pivot - cam; f /= np.linalg.norm(f)
    r = np.cross(f, [0, 1, 0]); r /= np.linalg.norm(r)
    u = np.cross(r, f)
    n = size_px
    t = math.tan(math.radians(fov) / 2)
    xs, ys = np.meshgrid(np.linspace(-t, t, n), np.linspace(t, -t, n))
    d = f[None, None, :] + xs[..., None] * r + ys[..., None] * u
    out_img = np.zeros((n, n, 3), np.float32) + 18
    best = np.full((n, n), np.inf)
    # le sol : y = 0, z de 0 à Hf
    with np.errstate(divide='ignore', invalid='ignore'):
        s = -cam[1] / d[..., 1]
        p = cam + s[..., None] * d
        ok = (s > 0) & (np.abs(p[..., 0]) <= W / 2) & (p[..., 2] >= 0) & (p[..., 2] <= Hf)
        col = np.clip(((p[..., 0] / W + 0.5) * Wpx).astype(int), 0, Wpx - 1)
        row = np.clip((Hpx / 2 + p[..., 2] / Hf * Hpx / 2).astype(int), 0, Hpx - 1)
        out_img[ok] = img[row[ok], col[ok]]; best[ok] = s[ok]
        # le mur : passe par la pliure, relevé de lift
        up = np.array([0, math.sin(lift), -math.cos(lift)]); nor = np.array([0, math.cos(lift), math.sin(lift)])
        s = -(cam @ nor) / (d @ nor)
        p = cam + s[..., None] * d
        v = p @ up
        ok = (s > 0) & (np.abs(p[..., 0]) <= W / 2) & (v >= 0) & (v <= Hw) & (s < best)
        col = np.clip(((p[..., 0] / W + 0.5) * Wpx).astype(int), 0, Wpx - 1)
        row = np.clip((Hpx / 2 - v / Hw * Hpx / 2).astype(int), 0, Hpx // 2 - 1)
        out_img[ok] = img[row[ok], col[ok]]
    Image.fromarray(out_img.clip(0, 255).astype(np.uint8)).save(out)

if __name__ == '__main__':
    # Usage : python3 holofold/tools/refold.py <dossier des captures>   (écrit replie.png dans le dossier courant)
    S = sys.argv[1].rstrip('/') + '/'
    refold(S + 'iphone-09-coin-planete-primary.png', 'planete.png', 95, (0, math.degrees(0.87), 42))
    refold(S + 'iphone-10-coin-astrolabe-gauche-primary.png', 'astrolabe.png', 95, (335, 45, 42))
    refold(S + 'iphone-11-coin-fusee-droite-primary.png', 'fusee.png', 105, (25, 55, 40))
    refold(S + 'iphone-11-coin-fusee-droite-primary.png', 'fusee-ailleurs.png', 105, (25, 55, 40), shift=(-0.18, -0.08, 0.05))
    ims = [Image.open(x) for x in ('planete.png', 'astrolabe.png', 'fusee.png', 'fusee-ailleurs.png')]
    sheet = Image.new('RGB', (4 * 904, 900), (40, 40, 40))
    for i, im in enumerate(ims): sheet.paste(im, (i * 904, 0))
    sheet.save('replie.png')
