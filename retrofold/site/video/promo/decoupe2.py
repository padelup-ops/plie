import os
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage as ni
S = os.environ.get("PROMO", ".")
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../store/")
B = {"gris":("en-1.png",(20,700,1270,2440)),"couv":("en-2.png",(0,1000,1290,1960)),"noir":("en-3.png",(20,700,1270,2440)),
     "jaune":("en-4.png",(20,700,1270,2440)),"creme":("en-5.png",(20,700,1270,2440)),"boutique":("en-6.png",(20,700,1270,2440))}
for name,(src,box) in B.items():
    rgb = Image.open(R+src).convert("RGB").crop(box)
    a = np.array(Image.open(f"{S}/film/img/{name}.png").split()[3]) if name+"0" else None
    m = a > (40 if name != "couv" else 12)
    m = ni.binary_closing(m, iterations=12)
    m = ni.binary_fill_holes(m)
    # ouverture par un grand disque, à échelle 1/4 : enlève les bavures (sol, reflets) plus fines que ~200 px
    small = np.array(Image.fromarray((m*255).astype("uint8")).resize((m.shape[1]//4, m.shape[0]//4), Image.BILINEAR)) > 127
    r = 26; yy, xx = np.ogrid[-r:r+1, -r:r+1]; disk = xx*xx + yy*yy <= r*r
    small = ni.binary_opening(np.pad(small, r+2), structure=disk)[r+2:-(r+2), r+2:-(r+2)]
    m = np.array(Image.fromarray((small*255).astype("uint8")).resize((m.shape[1], m.shape[0]), Image.BICUBIC)) > 127
    lab, n = ni.label(m); sizes = ni.sum(m, lab, range(1, n+1)); m = lab == (1 + int(np.argmax(sizes)))
    m = ni.binary_fill_holes(m)
    soft = Image.fromarray((m*255).astype("uint8")).filter(ImageFilter.GaussianBlur(3))
    soft = soft.point(lambda v: max(0, min(255, int((v-110)*255/60))))   # bord net, légèrement rentré
    out = rgb.copy(); out.putalpha(soft)
    bb = out.getbbox(); out = out.crop(bb)
    out.save(f"{S}/film/img/{name}-c.png")
    bg = Image.new("RGB", out.size, (0,255,0)); bg.paste(out, mask=out.split()[3])
    bg.resize((out.width//3, out.height//3)).save(f"{S}/work/cut-{name}.jpg", quality=80)
    print(name, out.size, bb, (box[0]+bb[0], box[1]+bb[1]))
