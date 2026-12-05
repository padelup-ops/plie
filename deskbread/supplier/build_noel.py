"""Deskbread — édition Noël : illustration pour le fabricant.

Usage :
  CJK_FONTS=…/node_modules/@fontsource python3 build_noel.py      ->  files/deskbread-noel-artwork.svg, noel-sheet.html
  /chemin/venv/bin/python build_noel.py dxf                       ->  files/deskbread-noel-artwork.dxf (ezdxf)
  node noel_sheet_png.js                                           ->  files/deskbread-noel-sheet.png

Le dessin de la neige et du houx est vu de dessus, en millimètres, projeté (pas mesuré le long du dôme) ; +y vers le visage.
Mêmes formules que NOEL_TOP dans site/render/scene3d.js, qui sert aux rendus 3D. Le visage reprend les cotes de build_spec.py.
"""
import math
import os
import re
import sys
from pathlib import Path

import build_spec as S

HERE = Path(__file__).parent
FILES = HERE / "files"

BODY = "#C8102E"        # Pantone 186 C
WHITE = "#F4F1EA"
BLACK = "#16181D"
GREEN = "#1F6B4E"
PINK = "#FF8FA8"

HOLLY = dict(x=0.0, y=1.45, length=1.45, half=0.42, tilt=15)
BERRIES = [(-0.3, 0.1), (0.3, 0.1), (0.0, -0.26)]
BERRY_R, RING = 0.27, 0.12
CONTACT_R = 1.25        # zone qui touche la table, à titre indicatif


def smooth(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def cap_r(deg):
    """Rayon du bord de la neige, vu de dessus (mm) ; deg = angle depuis le côté du visage."""
    a = abs(((deg + 540) % 360) - 180)
    r = 2.5 + 0.5 * smooth((a - 62) / 25) + 0.05 * math.sin(deg * math.pi / 20)
    for c, w, ln in ((100, 13, 0.45), (140, 15, 0.6), (180, 13, 0.5), (-100, 13, 0.45), (-140, 15, 0.6)):
        d = (((deg - c + 540) % 360) - 180) / w
        if abs(d) < 1:
            r += ln * math.cos(d * math.pi / 2) ** 2
    return r


def leaf_half(t):
    return math.sin(math.pi * t) ** 0.85 * (0.78 + 0.22 * abs(math.cos(math.pi * 3 * t)))


def snow():
    out = []
    for i in range(720):
        d = i * 0.5
        r, a = cap_r(d), math.radians(d)
        out.append((r * math.sin(a), r * math.cos(a)))
    return out


def leaves():
    h = HOLLY
    res = []
    for side in (-1, 1):
        a = math.radians(180 + h["tilt"] if side < 0 else -h["tilt"])
        ux, uy = math.cos(a), math.sin(a)
        left, right = [], []
        for i in range(61):
            t = i / 60
            w = h["half"] * leaf_half(t)
            bx, by = h["x"] + ux * h["length"] * t, h["y"] + uy * h["length"] * t
            left.append((bx - uy * w, by + ux * w))
            right.append((bx + uy * w, by - ux * w))
        res.append(left + right[::-1])
    return res


def berries():
    return [(HOLLY["x"] + x, HOLLY["y"] + y) for x, y in BERRIES]


def top_svg(scale=60, dims=True):
    """Vue de dessus. Le visage est en bas du dessin."""
    half = 6.8
    P = lambda x, y: f"{x:.3f},{-y:.3f}"      # +y (visage) vers le bas de la page : on inverse y
    el = [f'<circle cx="0" cy="0" r="5" fill="{BODY}"/>']
    el.append(f'<polygon points="{" ".join(P(x, -y) for x, y in snow())}" fill="{WHITE}"/>')
    for lf in leaves():
        el.append(f'<polygon points="{" ".join(P(x, -y) for x, y in lf)}" fill="{GREEN}"/>')
    for x, y in berries():
        el.append(f'<circle cx="{x:.3f}" cy="{y:.3f}" r="{BERRY_R + RING}" fill="{WHITE}"/>')
    for x, y in berries():
        el.append(f'<circle cx="{x:.3f}" cy="{y:.3f}" r="{BERRY_R}" fill="{BODY}"/>')
    if dims:
        k = 1 / scale
        D = S.DIM
        t = lambda x, y, s, anc="middle", size=11: f'<text x="{x:.3f}" y="{y:.3f}" font-size="{size * k:.3f}" fill="{D}" text-anchor="{anc}" font-family="Inter,sans-serif">{s}</text>'
        line = lambda x1, y1, x2, y2, dash="": f'<line x1="{x1:.3f}" y1="{y1:.3f}" x2="{x2:.3f}" y2="{y2:.3f}" stroke="{D}" stroke-width="{k:.3f}"{dash}/>'
        el.append(f'<circle cx="0" cy="0" r="{CONTACT_R}" fill="none" stroke="{D}" stroke-width="{k:.3f}" stroke-dasharray="{4 * k:.3f} {3 * k:.3f}"/>')
        el.append(line(-5.6, 0, 5.6, 0, f' stroke-dasharray="{6 * k:.3f} {3 * k:.3f}"') + line(0, -5.6, 0, 5.6, f' stroke-dasharray="{6 * k:.3f} {3 * k:.3f}"'))
        # rayons de la neige : devant, sur le côté, au bout d'une coulure
        # rayons de la neige, en vue de dessus (+y vers le visage = vers le bas de la page)
        for deg, lab, lx, ly in ((0, "R 2.50", 0.25, 2.35), (90, "R 3.00", 5.15, -0.25), (-140, "R 3.60 drip", -2.55, -3.0)):
            r, a = cap_r(deg), math.radians(deg)
            x, y = r * math.sin(a), r * math.cos(a)
            el.append(line(0, 0, x, y) + t(lx, ly, lab, "start" if lx > 0 else "end", 17))
        el.append(t(0, 6.45, "FACE SIDE ↓  表情一侧", size=18))
        el.append(t(0, -5.95, "Ø10.0 dome, top view 圆顶俯视图", size=17))
        el.append(t(-6.7, -6.45, "- - -  Ø2.5 touches the desk 与桌面接触", "start", 15))
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{-half} {-half} {2 * half} {2 * half}" width="{2 * half * scale}" height="{2 * half * scale}">'
            + "".join(el) + "</svg>")


def face_noel(scale=60, dims=False):
    svg = S.face_svg(BODY, BLACK, PINK, scale=scale, dims=dims)
    # Reflets des yeux : imprimés en blanc (encre de la neige), au lieu d'être des ouvertures.
    return re.sub(r'(<ellipse [^>]*rx="%s"[^>]*fill=")%s(")' % (re.escape(str(S.GL_W / 2)), re.escape(BODY)), r"\g<1>%s\2" % WHITE, svg)


INKS = [
    ("Body 本体", BODY, "Silicone red, Pantone 186 C, 60 Shore A, matte", "红色硅胶，Pantone 186 C，邵氏 A 60，哑光"),
    ("Ink 1 白色", WHITE, "White: snow cap on the top + 4 eye highlights", "白色：顶部雪帽 + 眼睛内 4 个高光点"),
    ("Ink 2 黑色", BLACK, "Black: 2 eyes + mouth (same face as the standard foot)", "黑色：双眼 + 嘴（与标准款表情相同）"),
    ("Ink 3 绿色", GREEN, "Green: 2 holly leaves", "绿色：2 片冬青叶"),
    ("Ink 4 粉色", PINK, "Pink: 2 cheeks (can be removed if 4 colours cost too much)", "粉色：2 处腮红（如四色成本过高可取消）"),
    ("Berries 果实", BODY, "3 berries: NO ink, the red body shows; thin white ring 0.12 mm around each", "3 颗果实：不印刷，露出红色本体；外圈 0.12 mm 白边"),
]


def sheet():
    fonts = os.environ.get("CJK_FONTS", "")
    cjk = f'<link rel="stylesheet" href="file://{fonts}/noto-sans-sc/400.css"><link rel="stylesheet" href="file://{fonts}/noto-sans-sc/700.css">' if fonts else ""
    pic = lambda n: S.img(f"supplier/img/noel-{n}.jpg")
    inks = "".join(f'<tr><th>{a}</th><td><i style="background:{c}"></i>{c}</td><td>{en}<br><span class="zh">{zh}</span></td></tr>' for a, c, en, zh in INKS)
    h = S.HM
    return f"""<!doctype html><html><head><meta charset="utf-8">{cjk}<style>
*{{box-sizing:border-box}} body{{margin:0;width:1400px;padding:44px 48px;font:19px/1.45 Inter,"Noto Sans SC",sans-serif;color:#16181D;background:#fff}}
h1{{font:800 38px/1.1 Inter,"Noto Sans SC",sans-serif;margin:0 0 6px}} h2{{font:700 23px/1.2 Inter,"Noto Sans SC",sans-serif;margin:30px 0 12px;padding-bottom:8px;border-bottom:2px solid #16181D}}
h2 span,.sub{{font-weight:400;color:#565A65}} .pics{{display:grid;grid-template-columns:repeat(4,1fr);gap:12px}} .pics img{{width:100%;border-radius:10px;display:block}}
.two{{display:grid;grid-template-columns:600px 1fr;gap:28px;align-items:start}} .box{{border:1px solid #c9c5ba;border-radius:10px;padding:12px}} .box svg{{width:100%;height:auto;display:block}}
table{{border-collapse:collapse;width:100%;font-size:17px}} th,td{{border:1px solid #c9c5ba;padding:8px 10px;text-align:left;vertical-align:top}} th{{background:#F4F1EA;width:150px}}
td i{{display:inline-block;width:14px;height:14px;border-radius:50%;border:1px solid #b9b5aa;margin-right:6px;vertical-align:-2px}}
ul{{margin:0;padding-left:22px}} li{{margin-bottom:6px}} .zh{{color:#474b56}} .cap{{font-size:15px;color:#565A65;margin-top:6px}}
</style></head><body>
<h1>Deskbread — Christmas edition <span class="sub">圣诞款</span></h1>
<div class="sub">Rev {S.REV}-X1 · {S.DATE} · same mould and size as version A (stick-on, H5.6) · dimensions in mm 尺寸单位 mm</div>
<h2>1 · What it looks like <span>效果图</span></h2>
<div class="pics"><img src="{pic('front')}"><img src="{pic('three')}"><img src="{pic('top')}"><img src="{pic('back')}"></div>
<div class="cap">3D renders: front, three-quarter, top, back 三维效果图：正面、斜侧、俯视、背面</div>
<h2>2 · Top print: snow and holly <span>顶部图案：雪帽和冬青</span></h2>
<div class="two"><div class="box">{top_svg(scale=48)}</div>
<div><ul>
<li>Seen from the top and <b>projected</b> (not measured along the dome): print it with the pad coming straight down on the top of the dome.<br><span class="zh">俯视投影尺寸（非沿曲面测量）：移印头垂直压在圆顶顶部。</span></li>
<li>Snow edge: 2.50 mm from the centre on the face side, 3.00 mm on the sides and back, drips down to 3.60 mm at the back only. The snow must stay above the eyes and cheeks.<br><span class="zh">雪帽边缘：表情一侧距中心 2.50 mm，侧面和背面 3.00 mm，仅背面有下垂至 3.60 mm 的雪滴。雪帽不得压到眼睛和腮红。</span></li>
<li>Holly: centre 1.45 mm from the dome centre, towards the face. 2 leaves 1.45 × 0.84 mm, 3 berries Ø0.54 mm.<br><span class="zh">冬青：中心距圆顶中心 1.45 mm（朝表情方向）。2 片叶子 1.45 × 0.84 mm，3 颗果实 Ø0.54 mm。</span></li>
<li>Plates: <b>white</b> = snow minus the 3 berries; <b>green</b> = leaves minus the 3 berry rings (Ø0.78). Berries: no ink.<br><span class="zh">网版：白色 = 雪帽减去 3 颗果实；绿色 = 叶子减去 3 个果实外圈（Ø0.78）。果实不印刷。</span></li>
<li><b>The top of the dome touches the desk</b> (dashed circle). Please use silicone ink and tell us how well the print resists rubbing there.<br><span class="zh"><b>圆顶顶部与桌面接触</b>（虚线圆）。请使用硅胶油墨，并告知该处印刷的耐磨情况。</span></li>
</ul></div></div>
<h2>3 · Face <span>表情</span></h2>
<div class="two"><div class="box">{face_noel(scale=60, dims=True)}</div>
<div><ul>
<li>Same face, same size and position as the standard foot (centre line {S.fmt(S.face_z(h), 1)} mm above the base), but <b>black</b> eyes and mouth, and <b>white</b> eye highlights (printed with the white ink).<br><span class="zh">表情的尺寸和位置与标准款相同（中心线距底面 {S.fmt(S.face_z(h), 1)} mm），但眼睛和嘴为<b>黑色</b>，眼睛高光点用<b>白色</b>油墨印刷。</span></li>
<li>DXF and SVG files: deskbread-noel-artwork.dxf / .svg (one layer per ink).<br><span class="zh">DXF 和 SVG 文件：deskbread-noel-artwork.dxf / .svg（每种油墨一个图层）。</span></li>
</ul></div></div>
<h2>4 · Colours <span>颜色</span></h2>
<table>{inks}</table>
<h2>5 · Please quote <span>请报价</span></h2>
<ul>
<li>Stick-on only: 3M 9731 die-cut Ø9.5 mm on the base, like version A. 仅粘贴款：底部 3M 9731 模切 Ø9.5 mm，与 A 款相同。</li>
<li>Samples: 10 pcs, with print and adhesive: cost and lead time. 打样：10 个，带印刷和背胶：费用和交期。</li>
<li>Unit price at 500, 1,000 and 3,000 pcs; cost of the print plates; production lead time. 500、1,000、3,000 个的单价；印刷网版费用；生产交期。</li>
<li>Price with 4 print colours and with 3 (without the pink cheeks). 四色印刷与三色（不含粉色腮红）的价格。</li>
</ul>
</body></html>"""


def dxf():
    import ezdxf
    sys.path.insert(0, str(HERE / "cad"))
    from build_artwork_dxf import ellipse
    doc = ezdxf.new("R2000")
    doc.units = ezdxf.units.MM
    for name, color in (("DOME_OUTLINE", 8), ("SNOW_WHITE", 7), ("HOLLY_GREEN", 3), ("BERRY_RING_NO_GREEN", 4), ("BERRY_NO_INK", 1),
                        ("CONTACT_ZONE_REF", 8), ("FACE_BLACK", 250), ("EYE_HIGHLIGHT_WHITE", 7), ("CHEEK_PINK", 6), ("NOTES", 5)):
        doc.layers.add(name, color=color)
    msp = doc.modelspace()
    # Vue de dessus, centrée en (0, 0) ; le visage vers −y comme dans le dessin.
    flip = lambda pts: [(x, -y) for x, y in pts]
    msp.add_circle((0, 0), 5.0, dxfattribs={"layer": "DOME_OUTLINE"})
    msp.add_circle((0, 0), CONTACT_R, dxfattribs={"layer": "CONTACT_ZONE_REF"})
    msp.add_lwpolyline(flip(snow()), close=True, dxfattribs={"layer": "SNOW_WHITE"})
    for lf in leaves():
        msp.add_lwpolyline(flip(lf), close=True, dxfattribs={"layer": "HOLLY_GREEN"})
    for x, y in berries():
        msp.add_circle((x, -y), BERRY_R + RING, dxfattribs={"layer": "BERRY_RING_NO_GREEN"})
        msp.add_circle((x, -y), BERRY_R, dxfattribs={"layer": "BERRY_NO_INK"})
    # Visage à plat, à droite de la vue de dessus (mesuré le long de la surface).
    ox = 14.0
    for d in (-1, 1):
        ellipse(msp, ox + d * S.CHEEK_DX, 0, S.CHEEK_W, S.CHEEK_H, "CHEEK_PINK")
        ex = ox + d * S.EYE_DX
        ellipse(msp, ex, 0, S.EYE_W, S.EYE_H, "FACE_BLACK")
        for v in (-1, 1):
            ellipse(msp, ex + S.GL_DX, v * S.GL_DY, S.GL_W, S.GL_H, "EYE_HIGHLIGHT_WHITE")
    ellipse(msp, ox, 0, S.MOUTH_W, S.MOUTH_H, "FACE_BLACK")
    notes = [
        "DESKBREAD CHRISTMAS EDITION - UNITS: mm - REV " + S.REV + "-X1",
        "LEFT: TOP PRINT, SEEN FROM THE TOP, PROJECTED. FACE SIDE TOWARDS -Y. BODY RED PANTONE 186 C.",
        "WHITE PLATE = SNOW_WHITE MINUS BERRY_NO_INK. GREEN PLATE = HOLLY_GREEN MINUS BERRY_RING_NO_GREEN. BERRIES: NO INK.",
        "RIGHT: FACE, FLAT, MEASURED ALONG THE SURFACE, CENTRE LINE %.1f mm ABOVE THE BASE (H5.6)." % S.face_z(S.HM),
        "FACE_BLACK: EYES + MOUTH. EYE_HIGHLIGHT_WHITE: PRINTED WHITE. CHEEK_PINK: OPTIONAL 4TH COLOUR.",
        "CONTACT_ZONE_REF: TOP OF THE DOME TOUCHES THE DESK - USE SILICONE INK.",
    ]
    for i, t in enumerate(notes):
        msp.add_text(t, dxfattribs={"layer": "NOTES", "height": 0.25}).set_placement((-6, -6.6 - i * 0.45))
    doc.saveas(FILES / "deskbread-noel-artwork.dxf")
    print("dxf ok", len(list(msp)))


if __name__ == "__main__":
    if sys.argv[1:] == ["dxf"]:
        dxf()
    else:
        svg = top_svg(scale=60, dims=False).replace("<svg ", '<svg data-unit="mm" ', 1)
        (FILES / "deskbread-noel-artwork.svg").write_text(svg)
        (HERE / "noel-sheet.html").write_text(sheet())
        print("svg + sheet ok")
