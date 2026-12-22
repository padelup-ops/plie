import os, sys
from PIL import Image
from rembg import remove, new_session
sess = new_session("isnet-general-use")
S = os.environ.get("PROMO", ".")
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../store/")
# nom, source, boîte (x0,y0,x1,y1) en pixels de la source
for name, src, box in [("gris","en-1.png",(20,700,1270,2440)),("couv","en-2.png",(0,1000,1290,1960)),("noir","en-3.png",(20,700,1270,2440)),
                       ("jaune","en-4.png",(20,700,1270,2440)),("creme","en-5.png",(20,700,1270,2440)),("boutique","en-6.png",(20,700,1270,2440))]:
    im = Image.open(R+src).convert("RGB").crop(box)
    out = remove(im, session=sess, alpha_matting=False)
    out.save(f"{S}/film/img/{name}.png")
    bg = Image.new("RGB", out.size, (0,255,0)); bg.paste(out, mask=out.split()[3])
    bg.resize((out.width//3, out.height//3)).save(f"{S}/work/cut-{name}.jpg", quality=80)
    print(name, out.size)
