"""Deskbread — fiche technique fournisseur (anglais + chinois), en HTML prêt à imprimer en PDF.

Usage : python3 build_spec.py            -> spec.html, files/deskbread-face-artwork.svg
        node spec_pdf.js                 -> files/deskbread-spec-rfq.pdf
Les cotes viennent de cad/build_cad.py (mêmes constantes) : garder les deux fichiers d'accord.
"""
import base64, math, os
from pathlib import Path

HERE = Path(__file__).parent
REV, DATE = "A", "2026-12-04"
R, WALL, EXP = 5.0, 0.16, 0.8
TAPE, GEL = 0.15, 0.50
DISC_T, DISC_TAPE, DISC_D = 0.30, 0.13, 9.0
MAG_D, MAG_T, POCKET_D, POCKET_T = 6.0, 1.5, 6.1, 1.6
SAMPLES = [("A-54", 5.4), ("A-56", 5.6), ("A-58", 5.8)]
NOM = 5.6
HM = round(NOM - TAPE, 2)                       # hauteur moulée nominale, version A
HM_B2 = round(NOM - DISC_T - DISC_TAPE, 2)
HM_B1 = round(NOM - GEL, 2)
FACE_A = 47                                     # position du visage sur le profil (angle du paramètre)
COLORS = [  # nom, 中文, corps, encre visage, joues
    ("Black", "黑色", "#23252B", "#F4F1EA", "#FF8FA8"),
    ("Chalk", "米白", "#F4F1EA", "#16181D", "#FF8FA8"),
    ("Cobalt", "钴蓝", "#2438E8", "#F4F1EA", "#FF8FA8"),
    ("Citron", "柠檬黄绿", "#DDF247", "#16181D", "#FF8FA8"),
    ("Coral", "珊瑚橙", "#FF6F59", "#16181D", "#FFD3C8"),
    ("Forest", "森林绿", "#1F6B4E", "#F4F1EA", "#FF8FA8"),
]
# Visage, à plat (mm, mesurés le long de la surface) : yeux, reflets, joues, bouche.
EYE_DX, EYE_W, EYE_H = 1.58, 1.25, 1.10
GL_DX, GL_DY, GL_W, GL_H = 0.20, 0.18, 0.35, 0.30
CHEEK_DX, CHEEK_W, CHEEK_H = 3.10, 1.60, 0.90
MOUTH_W, MOUTH_H = 0.50, 0.45


def profile(h, n=48):
    w = h * WALL
    pts = [(R, 0.0), (R, w)]
    for i in range(1, n + 1):
        a = (i / n) * math.pi / 2
        pts.append((R * math.cos(a) ** EXP if i < n else 0.0, w + (h - w) * math.sin(a)))
    return pts


def face_z(h):
    return h * WALL + h * (1 - WALL) * math.sin(math.radians(FACE_A))


def face_r():
    return R * math.cos(math.radians(FACE_A)) ** EXP


# ---------- dessins ----------
INK, DIM, FILL = "#16181D", "#2438E8", "#EDEAE2"


def fmt(v, d=2):
    return f"{v:.{d}f}"


def dim_h(x1, x2, y, label, ext_from=None, above=True):
    """Cote horizontale (coordonnées écran)."""
    s = ""
    if ext_from is not None:
        for x in (x1, x2):
            s += f'<line x1="{x}" y1="{ext_from}" x2="{x}" y2="{y + (4 if y > ext_from else -4)}" class="ext"/>'
    s += f'<line x1="{x1}" y1="{y}" x2="{x2}" y2="{y}" class="dim" marker-start="url(#a)" marker-end="url(#a)"/>'
    s += f'<text x="{(x1 + x2) / 2}" y="{y - 7 if above else y + 19}" class="dt" text-anchor="middle">{label}</text>'
    return s


def dim_v(x, y1, y2, label, ext_from=None, side="right"):
    s = ""
    if ext_from is not None:
        for y in (y1, y2):
            s += f'<line x1="{ext_from}" y1="{y}" x2="{x + (4 if x > ext_from else -4)}" y2="{y}" class="ext"/>'
    s += f'<line x1="{x}" y1="{y1}" x2="{x}" y2="{y2}" class="dim" marker-start="url(#a)" marker-end="url(#a)"/>'
    tx = x + 7 if side == "right" else x - 7
    anchor = "start" if side == "right" else "end"
    s += f'<text x="{tx}" y="{(y1 + y2) / 2 + 6}" class="dt" text-anchor="{anchor}">{label}</text>'
    return s


DEFS = ('<defs><marker id="a" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
        f'<path d="M0 1.5 L10 5 L0 8.5 z" fill="{DIM}"/></marker>'
        '<pattern id="hatch" width="5" height="5" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><line x1="0" y1="0" x2="0" y2="5" stroke="#9aa0ad" stroke-width="1"/></pattern>'
        '<pattern id="hatch2" width="4" height="4" patternUnits="userSpaceOnUse" patternTransform="rotate(-45)"><line x1="0" y1="0" x2="0" y2="4" stroke="#555" stroke-width="1.2"/></pattern></defs>')


def outline(h, s, cx, base, pocket=False):
    """Contour du profil complet (deux côtés), base en bas."""
    p = profile(h)
    right = [(cx + r * s, base - z * s) for r, z in p]
    left = [(cx - r * s, base - z * s) for r, z in reversed(p)]
    pts = right + left
    d = "M" + " L".join(f"{x:.2f} {y:.2f}" for x, y in pts)
    if pocket:
        d += f" L{cx - POCKET_D / 2 * s:.2f} {base} L{cx - POCKET_D / 2 * s:.2f} {base - POCKET_T * s:.2f} L{cx + POCKET_D / 2 * s:.2f} {base - POCKET_T * s:.2f} L{cx + POCKET_D / 2 * s:.2f} {base}"
    return d + " Z"


def fig_side():
    s, cx, base = 36, 310, 262
    h, w = HM, HM * WALL
    top = base - h * s
    fz = base - face_z(h) * s
    g = f'<svg viewBox="0 0 700 340" class="fig">{DEFS}'
    g += f'<rect x="{cx - 4.75 * s}" y="{base}" width="{9.5 * s}" height="{max(TAPE * s, 4)}" fill="{DIM}" opacity=".55"/>'
    g += f'<path d="{outline(h, s, cx, base)}" fill="{FILL}" stroke="{INK}" stroke-width="1.8"/>'
    g += f'<line x1="{cx}" y1="{top - 22}" x2="{cx}" y2="{base + 22}" class="axis"/>'
    g += f'<line x1="{cx - R * s}" y1="{base - w * s}" x2="{cx + R * s}" y2="{base - w * s}" class="thin"/>'
    # visage : hauteur de la ligne des yeux
    g += f'<line x1="{cx - face_r() * s}" y1="{fz}" x2="{cx + face_r() * s}" y2="{fz}" class="thin" stroke-dasharray="3 3"/>'
    g += f'<circle cx="{cx - 0.9 * s}" cy="{fz}" r="5" fill="{INK}"/><circle cx="{cx + 0.9 * s}" cy="{fz}" r="5" fill="{INK}"/>'
    g += dim_h(cx - R * s, cx + R * s, base + 46, "Ø10.00 ±0.15", ext_from=base + 8, above=False)
    g += dim_v(cx + R * s + 44, top, base, f"H = {fmt(h)} ±0.10", ext_from=cx + 6, side="right")
    g += dim_v(cx - R * s - 26, base - w * s, base, fmt(w), ext_from=cx - R * s - 2, side="left")
    g += dim_v(cx - R * s - 82, fz, base, fmt(face_z(h), 1), ext_from=cx - face_r() * s - 2, side="left")
    g += f'<text x="{cx}" y="{fz - 12}" class="note" text-anchor="middle">face centre line</text>'
    g += f'<text x="{cx + R * s + 12}" y="{base + 18}" class="note">adhesive {fmt(TAPE)}</text>'
    g += f'<text x="{cx}" y="{top - 30}" class="note" text-anchor="middle">smooth dome, see profile table</text>'
    return g + "</svg>"


def fig_bottom():
    s, cx, cy = 22, 150, 150
    g = f'<svg viewBox="0 0 300 320" class="fig">{DEFS}'
    g += f'<circle cx="{cx}" cy="{cy}" r="{R * s}" fill="{FILL}" stroke="{INK}" stroke-width="1.8"/>'
    g += f'<circle cx="{cx}" cy="{cy}" r="{4.75 * s}" fill="url(#hatch)" stroke="{DIM}" stroke-width="1.2"/>'
    g += f'<line x1="{cx - R * s - 14}" y1="{cy}" x2="{cx + R * s + 14}" y2="{cy}" class="axis"/><line x1="{cx}" y1="{cy - R * s - 14}" x2="{cx}" y2="{cy + R * s + 14}" class="axis"/>'
    g += dim_h(cx - 4.75 * s, cx + 4.75 * s, cy + R * s + 34, "adhesive Ø9.50", ext_from=cy + 20, above=False)
    return g + "</svg>"


def fig_b2():
    s, cx, base = 30, 330, 250
    h = HM_B2
    top = base - h * s
    g = f'<svg viewBox="0 0 640 380" class="fig">{DEFS}'
    g += f'<path d="{outline(h, s, cx, base, pocket=True)}" fill="url(#hatch)" stroke="{INK}" stroke-width="1.8" fill-rule="evenodd"/>'
    g += f'<rect x="{cx - MAG_D / 2 * s}" y="{base - MAG_T * s}" width="{MAG_D * s}" height="{MAG_T * s}" fill="url(#hatch2)" stroke="{INK}" stroke-width="1.4"/>'
    dy = base + 3
    g += f'<rect x="{cx - DISC_D / 2 * s}" y="{dy}" width="{DISC_D * s}" height="{DISC_T * s}" fill="#8b90a0" stroke="{INK}" stroke-width="1.2"/>'
    g += f'<rect x="{cx - DISC_D / 2 * s}" y="{dy + DISC_T * s}" width="{DISC_D * s}" height="{max(DISC_TAPE * s, 4)}" fill="{DIM}" opacity=".55"/>'
    g += f'<line x1="{cx}" y1="{top - 20}" x2="{cx}" y2="{base + 40}" class="axis"/>'
    g += dim_h(cx - MAG_D / 2 * s, cx + MAG_D / 2 * s, base - MAG_T * s - 16, f"magnet Ø{fmt(MAG_D, 1)} × {fmt(MAG_T, 1)}")
    g += dim_h(cx - DISC_D / 2 * s, cx + DISC_D / 2 * s, base + 64, f"steel disc Ø{fmt(DISC_D, 1)} × {fmt(DISC_T)} + adhesive", ext_from=base + 22, above=False)
    g += dim_v(cx + R * s + 44, top, base, f"H = {fmt(h)} ±0.10", ext_from=cx + 6, side="right")
    g += dim_v(cx - R * s - 30, base - POCKET_T * s, base, f"pocket {fmt(POCKET_T, 1)} deep", ext_from=cx - POCKET_D / 2 * s - 2, side="left")
    g += f'<text x="{cx}" y="{base + 116}" class="note" text-anchor="middle">installed height {fmt(NOM)} (disc + adhesive + foot)</text>'
    return g + "</svg>"


def face_svg(body, ink, cheek, scale=60, standalone=False, dims=False):
    """Visage à plat. 1 unité = 1 mm ; les reflets sont des ouvertures (la couleur du corps apparaît)."""
    wmm, hmm = 9.4, (4.4 if dims else 2.4)
    cy = 1.2
    cx = wmm / 2
    el = []
    for d in (-1, 1):
        el.append(f'<ellipse cx="{cx + d * CHEEK_DX:.3f}" cy="{cy}" rx="{CHEEK_W / 2}" ry="{CHEEK_H / 2}" fill="{cheek}"/>')
    for d in (-1, 1):
        ex = cx + d * EYE_DX
        el.append(f'<ellipse cx="{ex:.3f}" cy="{cy}" rx="{EYE_W / 2}" ry="{EYE_H / 2}" fill="{ink}"/>')
        for v in (-1, 1):
            el.append(f'<ellipse cx="{ex + GL_DX:.3f}" cy="{cy + v * GL_DY:.3f}" rx="{GL_W / 2}" ry="{GL_H / 2}" fill="{body}"/>')
    el.append(f'<ellipse cx="{cx}" cy="{cy}" rx="{MOUTH_W / 2}" ry="{MOUTH_H / 2}" fill="{ink}"/>')
    extra = ""
    if dims:
        k = 1 / scale   # 1 px écran en mm
        def t(x, y, s, anchor="middle"):
            return f'<text x="{x:.3f}" y="{y:.3f}" font-size="{11 * k:.3f}" fill="{DIM}" text-anchor="{anchor}" font-family="Inter,sans-serif">{s}</text>'
        def hl(x1, x2, y, s):
            return (f'<line x1="{x1:.3f}" y1="{y}" x2="{x2:.3f}" y2="{y}" stroke="{DIM}" stroke-width="{k:.3f}"/>'
                    + "".join(f'<line x1="{x:.3f}" y1="{y - 0.12}" x2="{x:.3f}" y2="{y + 0.12}" stroke="{DIM}" stroke-width="{k:.3f}"/>' for x in (x1, x2))
                    + t((x1 + x2) / 2, y + 0.27, s))
        extra += hl(cx - EYE_DX, cx + EYE_DX, 2.35, f"eye centres {fmt(2 * EYE_DX)}")
        extra += hl(cx - CHEEK_DX, cx + CHEEK_DX, 3.0, f"cheek centres {fmt(2 * CHEEK_DX)}")
        extra += hl(cx - CHEEK_DX - CHEEK_W / 2, cx + CHEEK_DX + CHEEK_W / 2, 3.65, f"overall {fmt(2 * CHEEK_DX + CHEEK_W)} × {fmt(EYE_H)}")
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {wmm} {hmm}" width="{wmm * scale}" height="{hmm * scale}"'
           + (f' data-unit="mm"' if standalone else ' class="face"') + ">"
           + f'<rect width="{wmm}" height="{hmm if not dims else 2.4}" fill="{body}"{"" if standalone else " rx=\"0.25\""}/>' + "".join(el) + extra + "</svg>")
    return svg


def img(path):
    data = base64.b64encode((HERE.parent / path).read_bytes()).decode()
    return f"data:image/jpeg;base64,{data}"


def rows(items):
    return "".join(f"<tr><th>{a}</th><td>{b}</td></tr>" for a, b in items)


def build():
    prof = profile(HM, 12)
    ptable = "".join(f"<tr><td>{fmt(r, 2)}</td><td>{fmt(z, 2)}</td></tr>" for r, z in prof[1:])
    half = (len(prof)) // 2
    pt1 = "".join(f"<tr><td>{fmt(r)}</td><td>{fmt(z)}</td></tr>" for r, z in prof[:half + 1])
    pt2 = "".join(f"<tr><td>{fmt(r)}</td><td>{fmt(z)}</td></tr>" for r, z in prof[half + 1:])
    samples = "".join(f"<tr><td>{ref}</td><td>{fmt(h)}</td><td>{fmt(h - TAPE)}</td><td>deskbread-A-stick-on-H{h:.1f}.step</td></tr>" for ref, h in SAMPLES)
    swatches = "".join(
        f'<tr><td><span class="sw" style="background:{body}"></span></td><td><b>{en}</b> {zh}</td><td>{body}</td>'
        f'<td><span class="sw s" style="background:{ink}"></span>{ink}</td><td><span class="sw s" style="background:{cheek}"></span>{cheek}</td>'
        f'<td>{face_svg(body, ink, cheek, scale=11)}</td></tr>' for en, zh, body, ink, cheek in COLORS)
    fonts = os.environ.get("CJK_FONTS", "")
    cjk = f'<link rel="stylesheet" href="file://{fonts}/noto-sans-sc/400.css"><link rel="stylesheet" href="file://{fonts}/noto-sans-sc/700.css">' if fonts else ""
    foot = ''

    html = f"""<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Deskbread — Specification & RFQ (Rev {REV})</title>{cjk}
<style>
@page{{size:A4;margin:14mm 16mm 17mm}}
*{{box-sizing:border-box}}
body{{margin:0;font:10.2pt/1.42 Inter,"Noto Sans SC",sans-serif;color:#16181D;-webkit-print-color-adjust:exact;print-color-adjust:exact}}
.page.cover{{break-after:page}} .newpage{{break-before:page;margin-top:0}} h2{{margin-top:7mm}} .page>h2:first-child{{margin-top:0}}
table,.figbox,.box,.keep,tr{{break-inside:avoid}} h2,h3{{break-after:avoid}}
h1{{font:800 25pt/1.1 Inter,"Noto Sans SC",sans-serif;margin:0 0 2mm;letter-spacing:-.02em}}
h2{{font:700 14pt/1.2 Inter,"Noto Sans SC",sans-serif;margin:0 0 3.5mm;padding-bottom:2mm;border-bottom:1.5pt solid #16181D}}
h2 span,h3 span{{font-weight:400;color:#565A65;margin-left:2mm}}
h3{{font:700 10.5pt/1.3 Inter,"Noto Sans SC",sans-serif;margin:5mm 0 1.5mm}}
p{{margin:0 0 2.2mm}} .zh{{color:#474b56}} .lede{{font-size:11.5pt;max-width:150mm}}
table{{border-collapse:collapse;width:100%;font-size:9.3pt;margin:0 0 3mm}}
th,td{{border:.6pt solid #c9c5ba;padding:1.5mm 2.2mm;text-align:left;vertical-align:top}}
th{{background:#F4F1EA;font-weight:600;width:42mm}} thead th{{width:auto}}
.grid{{display:grid;grid-template-columns:1fr 1fr;gap:6mm}} .grid.g3{{grid-template-columns:1.25fr 1fr}}
.fig{{width:100%;height:auto;display:block}} .figbox{{border:.6pt solid #c9c5ba;border-radius:2mm;padding:2mm;background:#fff}}
.cap{{font-size:8.6pt;color:#565A65;margin:1.2mm 0 0}}
.dim{{stroke:{DIM};stroke-width:1}} .ext{{stroke:{DIM};stroke-width:.6}} .thin{{stroke:#16181D;stroke-width:.7}} .axis{{stroke:#16181D;stroke-width:.6;stroke-dasharray:10 3 2 3}}
.dt{{font:600 17px Inter,sans-serif;fill:{DIM}}} .note{{font:15px Inter,sans-serif;fill:#565A65}}
.photo{{width:100%;border-radius:2mm;display:block}}
.sw{{display:inline-block;width:9mm;height:9mm;border-radius:50%;border:.6pt solid #b9b5aa;vertical-align:middle}} .sw.s{{width:4mm;height:4mm;margin-right:1.5mm}}
.face{{display:block;border:.4pt solid #c9c5ba}}
.box{{border:1pt solid #16181D;border-radius:2mm;padding:3mm 4mm;margin:0 0 3mm}} .box.warn{{border-color:#c2410c;background:#fff7ed}}
ul{{margin:0 0 2.5mm;padding-left:5mm}} li{{margin:0 0 .9mm}}
.tag{{display:inline-block;font:700 8.5pt Inter,sans-serif;background:#DDF247;border-radius:10mm;padding:1mm 3mm;margin-bottom:4mm}}
.fill td{{height:8.5mm}} .small{{font-size:8.6pt}}
.mono{{font-variant-numeric:tabular-nums}} .tight td,.tight th{{padding:.8mm 2.2mm}} th{{white-space:nowrap}} tbody th{{white-space:normal}}
</style></head><body>

<section class="page cover">
<span class="tag">REQUEST FOR QUOTATION · 询价单</span>
<h1>Deskbread — silicone foot for iPhone Duo</h1>
<p class="lede">Product specification and request for quotation, revision {REV}, {DATE}.<br><span class="zh">产品规格书及询价单：iPhone Duo 手机背面硅胶防晃脚垫（定制模具、移印、背胶）。</span></p>
<div class="grid" style="margin-top:5mm">
 <div><img class="photo" src="{img('site/src/media/detail.jpg')}"><p class="cap">The foot under the phone, flat on a desk (3D render). 脚垫贴在手机背面，手机平放在桌面上（效果图）。</p></div>
 <div><img class="photo" src="{img('site/src/media/back.jpg')}"><p class="cap">Position on the back of the phone, opposite the cameras (3D render). 粘贴位置：摄像头对角一侧（效果图）。</p></div>
</div>
<h3>What it is <span>产品说明</span></h3>
<p>The iPhone Duo rocks on its camera bump when it lies flat. Deskbread is a small dome-shaped silicone foot that the user sticks on the back of the phone. Its height matches the camera bump, so the phone stops rocking. The height is the critical dimension.</p>
<p class="zh">iPhone Duo 平放时会因摄像头凸起而晃动。Deskbread 是一个半球形硅胶小脚垫，用户将其贴在手机背面，其高度与摄像头凸起一致，使手机不再晃动。<b>高度是关键尺寸。</b></p>
<h3>Summary <span>概要</span></h3>
<table>{rows([
 ("Part 零件", "Solid silicone rubber dome foot, Ø10.0 mm, installed height 5.6 mm (3 heights to sample: 5.4 / 5.6 / 5.8)<br><span class='zh'>实心硅胶半球脚垫，直径 10.0 mm，安装后总高 5.6 mm（打样三种高度：5.4 / 5.6 / 5.8）</span>"),
 ("Material 材料", "Silicone rubber (VMQ), 60 ±5 Shore A, matte finish, 6 solid colours<br><span class='zh'>硅橡胶，邵氏 A 60 ±5，哑光表面，6 种实色</span>"),
 ("Decoration 装饰", "Small face pad-printed on the side of the dome, 2 ink colours<br><span class='zh'>半球侧面移印小表情，2 色油墨</span>"),
 ("Fixing 固定方式", "Version A: die-cut double-sided adhesive (3M 9731 or equivalent). Version B (option): removable<br><span class='zh'>A 款：模切双面胶（3M 9731 或同等品）；B 款（选项）：可拆卸</span>"),
 ("Quantities 数量", "Samples first, then 1,000 / 3,000 / 5,000 / 10,000 pcs (6 colours mixed)<br><span class='zh'>先打样，之后 1,000 / 3,000 / 5,000 / 10,000 个（6 色混合）</span>"),
 ("Files 文件", "STEP + STL models (mm), face artwork SVG. The STEP file is the master for shape.<br><span class='zh'>STEP、STL 三维文件（单位 mm），表情图稿 SVG。外形以 STEP 文件为准。</span>"),
])}</table>
{foot}</section>

<section class="page">
<h2>1 · Version A — stick-on foot <span>A 款：背胶脚垫</span></h2>
<div class="grid g3" style="align-items:start">
 <div class="figbox">{fig_side()}<p class="cap">Side view, nominal size A-56. Dimensions in mm. 侧视图（标准款 A-56），单位 mm。</p></div>
 <div class="figbox"><div style="width:72%;margin:0 auto">{fig_bottom()}</div><p class="cap">Bottom view: flat base, adhesive disc centred. 底视图：底面平整，背胶居中。</p></div>
</div>
<h3>Sample heights <span>打样高度</span></h3>
<table class="mono"><thead><tr><th style="width:22mm">Ref</th><th>Installed height 安装总高</th><th>Moulded height H 硅胶件高度</th><th>3D file 三维文件</th></tr></thead>{samples}</table>
<p class="small">Installed height = moulded part + adhesive ({fmt(TAPE)} mm). We will test the three heights on the phone and confirm one for production.<br><span class="zh">安装总高 = 硅胶件高度 + 背胶厚度（{fmt(TAPE)} mm）。我们会在真机上测试三种高度，确认一种后再量产。</span></p>
<div class="grid keep" style="margin-top:4mm">
<div>
<h3 style="margin-top:0">Tolerances <span>公差</span></h3>
<table>{rows([
 ("Height H 高度", "±0.10 mm — critical 关键尺寸"),
 ("Diameter 直径", "Ø10.00 ±0.15 mm"),
 ("Other 其他", "ISO 3302-1 class M2"),
 ("Flash 毛边", "≤ 0.10 mm, at the base edge only 仅限底边"),
])}</table>
<p class="small">r = radius from the axis, z = height above the base. Straight wall up to z = {fmt(HM * WALL)}, then a smooth dome. For other heights the profile is scaled in z only.<br><span class="zh">r 为到中心轴的半径，z 为距底面的高度。z = {fmt(HM * WALL)} 以下为直壁，以上为平滑圆顶。其他高度仅在 z 方向按比例缩放。</span></p>
</div>
<div>
<h3 style="margin-top:0">Outer profile, size A-56 <span>外轮廓坐标</span></h3>
<div class="grid" style="gap:3mm;align-items:start">
<table class="mono tight"><thead><tr><th>r (mm)</th><th>z (mm)</th></tr></thead>{pt1}</table>
<table class="mono tight"><thead><tr><th>r (mm)</th><th>z (mm)</th></tr></thead>{pt2}</table>
</div>
</div>
</div>
<h3>Material and finish <span>材料与表面</span></h3>
<table>{rows([
 ("Material 材料", "Solid silicone rubber (VMQ), compression moulded (HCR) or LSR, post-cured. No metallic or conductive filler.<br><span class='zh'>实心硅橡胶，模压或液态硅胶注射，需二次硫化。不得含金属或导电填料。</span>"),
 ("Hardness 硬度", "60 ±5 Shore A"),
 ("Surface 表面", "Uniform matte, soft touch. No parting line, gate or vent mark on the dome (base only). Please quote an anti-dust hand-feel coating as an option.<br><span class='zh'>均匀哑光、手感柔滑。圆顶表面不得有分模线、进胶点或排气痕（只允许在底面）。请另报防尘手感油选项。</span>"),
 ("Base 底面", "Flat within 0.05 mm, clean, ready for the adhesive 平面度 0.05 mm 以内，洁净，便于贴胶"),
])}</table>
{foot}</section>

<section class="page">
<h2>2 · Colours and face print <span>颜色与表情移印</span></h2>
<table><thead><tr><th style="width:14mm"></th><th>Colour 颜色</th><th>Body 本体 (sRGB)</th><th>Face ink 表情油墨</th><th>Cheek ink 腮红油墨</th><th style="width:34mm">Face 表情</th></tr></thead>{swatches}</table>
<p class="small">Colours are given as sRGB values. Please propose the nearest Pantone C reference for each and send colour chips or photos for approval before production.<br><span class="zh">颜色以 sRGB 数值给出。请为每种颜色建议最接近的 Pantone C 色号，并在量产前提供色板或照片供确认。</span></p>
<h3>Face artwork, flat <span>表情图稿（展开图）</span></h3>
<div class="figbox" style="padding:4mm 22mm">{face_svg("#DDF247", "#16181D", "#FF8FA8", scale=64, dims=True).replace('class="face"', 'style="width:100%;height:auto;display:block"')}<p class="cap" style="margin:3mm -18mm 0">Dimensions in mm, measured along the surface. Vector file: deskbread-face-artwork.svg. 尺寸单位 mm，沿曲面测量。矢量文件：deskbread-face-artwork.svg。</p></div>
<table>{rows([
 ("Elements 图案", f"2 eyes {fmt(EYE_W)} × {fmt(EYE_H)}; mouth {fmt(MOUTH_W)} × {fmt(MOUTH_H)}; 2 cheeks {fmt(CHEEK_W)} × {fmt(CHEEK_H)}; each eye has 2 unprinted highlights {fmt(GL_W)} × {fmt(GL_H)} (body colour shows through)<br><span class='zh'>双眼、嘴、两处腮红；每只眼睛内有 2 个不印刷的高光点（露出本体颜色）</span>"),
 ("Position 位置", f"On the side of the dome, centre line {fmt(face_z(HM), 1)} mm above the base (size A-56), where the radius is {fmt(face_r(), 1)} mm. The face wraps about 122° around the dome.<br><span class='zh'>印在圆顶侧面，中心线距底面 {fmt(face_z(HM), 1)} mm（A-56），该处半径 {fmt(face_r(), 1)} mm；图案环绕约 122°。</span>"),
 ("Process 工艺", "Pad printing with silicone ink, 2 colours (face ink + cheek ink), heat cured. Must pass a 3M 610 tape test and 50 rubs with a dry cloth with no visible loss.<br><span class='zh'>硅胶油墨移印，2 色（表情色 + 腮红色），烘烤固化。须通过 3M 610 胶带测试及干布摩擦 50 次无明显脱落。</span>"),
 ("Your advice 请建议", "If the 0.3 mm highlights or the 122° wrap are not feasible, please tell us the smallest feature and widest wrap you can print; we will simplify the artwork.<br><span class='zh'>如 0.3 mm 高光点或 122° 环绕难以实现，请告知可印的最小细节和最大环绕角度，我们会简化图稿。</span>"),
])}</table>
<h3>Adhesive, version A <span>A 款背胶</span></h3>
<table>{rows([
 ("Tape 胶带", "3M 9731 double-coated tape (silicone adhesive side on the foot, acrylic side on the phone), or an equivalent you propose for approval<br><span class='zh'>3M 9731 双面胶（硅胶面贴脚垫，亚克力面贴手机），或贵司建议的同等品（需确认）</span>"),
 ("Shape 形状", "Die-cut disc Ø9.5 mm, centred, with an easy-peel liner 模切圆片 Ø9.5 mm，居中，带易撕离型纸"),
 ("Performance 性能", "On glass, after 24 h: holds a 10 N side force; removable by hand with no residue<br><span class='zh'>贴玻璃 24 小时后：可承受 10 N 侧向力；可徒手取下且不残胶</span>"),
])}</table>
{foot}</section>

<section class="page">
<h2 class="newpage">3 · Version B — removable foot (option) <span>B 款：可拆卸（选项）</span></h2>
<p>Same outer shape, colours and print as version A. The user can take the foot off and put it back. Please quote both options below; we will choose one after testing samples.</p>
<p class="zh">外形、颜色、印刷与 A 款相同，用户可以取下并重新装上。请对以下两个方案分别报价，我们测试样品后选定其一。</p>
<h3>B1 — reusable gel pad <span>可水洗重复粘贴胶垫</span></h3>
<table>{rows([
 ("Foot 脚垫", f"Silicone body, moulded height {fmt(HM_B1)} mm (file deskbread-B1-gel-H5.6.step)"),
 ("Pad 胶垫", f"Washable reusable PU gel pad (nano gel), Ø9.5 × {fmt(GEL)} mm, transparent, permanently bonded to the base<br><span class='zh'>可水洗重复使用的 PU 纳米无痕胶垫，Ø9.5 × {fmt(GEL)} mm，透明，与底面永久粘合</span>"),
 ("Performance 性能", "On glass: holds a 5 N side force; 100 remove-and-stick cycles; no residue<br><span class='zh'>贴玻璃：可承受 5 N 侧向力；反复粘贴 100 次；不残胶</span>"),
 ("Height 高度", f"Installed height {fmt(NOM)} mm 安装总高"),
])}</table>
<h3>B2 — magnetic <span>磁吸款</span></h3>
<table>{rows([
 ("Foot 脚垫", f"Silicone body, moulded height {fmt(HM_B2)} mm, with a pocket Ø{fmt(POCKET_D, 1)} × {fmt(POCKET_T, 1)} mm in the base"),
 ("Magnet 磁铁", f"NdFeB disc Ø{fmt(MAG_D, 1)} × {fmt(MAG_T, 1)} mm, axially magnetised, NiCuNi plated, flush with the base. Glued after moulding, or insert-moulded with a high-temperature grade (N42SH or better): please propose.<br><span class='zh'>钕铁硼圆片，轴向充磁，镀镍铜镍，与底面平齐。成型后粘接，或采用耐高温牌号（N42SH 及以上）包胶成型，请建议。</span>"),
 ("Base disc 底片", f"Stainless steel SUS430, Ø{fmt(DISC_D, 1)} × {fmt(DISC_T)} mm, deburred, with die-cut 3M 468MP adhesive ({fmt(DISC_TAPE)} mm) and liner. Stays on the phone.<br><span class='zh'>SUS430 不锈钢片，去毛刺，背面模切 3M 468MP 胶，留在手机上。</span>"),
 ("Hold 吸力", "Pull-off force foot / disc: 3 N minimum 脚垫与钢片的拉脱力不小于 3 N"),
])}</table>
<div class="grid keep" style="margin-top:4mm;align-items:start">
<div class="figbox">{fig_b2()}<p class="cap">B2, section view. File: deskbread-B2-magnetic-assembly-H5.6.step. B2 剖视图。</p></div>
<div class="box"><b>Note 说明</b><br>B2 is for evaluation samples only at this stage. We must first check on the phone that a magnet at this position causes no problem.<br><span class="zh">B2 目前仅用于评估样品，我们需先在真机上确认该位置的磁铁不会造成问题。</span></div>
</div>
<h2>4 · Quality and compliance <span>质量与合规</span></h2>
<table>{rows([
 ("Regulations 法规", "RoHS (2011/65/EU and 2015/863), REACH (SVHC below 0.1 %), California Proposition 65. Please send existing third-party test reports for the silicone, inks and adhesive.<br><span class='zh'>符合 RoHS、REACH（SVHC 低于 0.1%）、加州 65 号提案。请提供硅胶、油墨、背胶现有的第三方检测报告。</span>"),
 ("Inspection 检验", "Height measured on 100 % of samples and by AQL 1.0 in production; appearance and print by AQL 2.5. No bubbles, no contamination, no colour streaks.<br><span class='zh'>样品高度全检，量产按 AQL 1.0；外观及印刷按 AQL 2.5。不得有气泡、杂质、色纹。</span>"),
 ("Approval 确认", "Production starts only after we approve the pre-production samples (shape, height, colour, print, adhesive) in writing.<br><span class='zh'>产前样（外形、高度、颜色、印刷、背胶）经我方书面确认后方可量产。</span>"),
])}</table>
{foot}</section>

<section class="page">
<h2>5 · Samples, packing and quotation <span>打样、包装与报价</span></h2>
<h3 style="margin-top:0">Samples requested <span>打样需求</span></h3>
<table>{rows([
 ("Version A A 款", "Heights A-54, A-56 and A-58: 10 pcs each, in Black and in Citron, with face print and adhesive (60 pcs in total)<br><span class='zh'>A-54、A-56、A-58 三种高度，各 10 个，黑色和柠檬黄绿各一套，带印刷和背胶（共 60 个）</span>"),
 ("Version B B 款", "B1 and B2 at installed height 5.6 mm: 10 pcs each, any colour 5.6 mm 高度 B1、B2 各 10 个，颜色不限"),
 ("Method 方式", "Please tell us how you would make the samples (prototype mould, 3-cavity test mould…), the cost and the lead time.<br><span class='zh'>请说明打样方式（样品模、三穴试模等）、费用和交期。</span>"),
])}</table>
<h3>Packing <span>包装</span></h3>
<table>{rows([
 ("Bulk 散装", "Each foot with its adhesive liner; PE bags of 100 pcs sorted by colour and height, labelled; export carton<br><span class='zh'>每个脚垫带离型纸；按颜色和高度分装，每袋 100 个并贴标签；外箱出口纸箱</span>"),
 ("Retail option 零售选项", "Please also quote: 2 or 4 feet on a printed card (about 60 × 90 mm, 350 g paper, our artwork) in a clear resealable bag<br><span class='zh'>另请报价：2 个或 4 个脚垫固定在印刷卡片上（约 60 × 90 mm，350 g 纸，我方提供图稿），装入透明自封袋</span>"),
])}</table>
<h3>Please quote <span>请报价</span></h3>
<table class="fill"><thead><tr><th style="width:74mm">Item 项目</th><th>Your answer 贵司回复</th></tr></thead>
<tr><td>Sample cost and lead time 打样费用及交期</td><td></td></tr>
<tr><td>Production tooling: cost, cavities, tool life 量产模具：费用、穴数、寿命</td><td></td></tr>
<tr><td>Unit price, version A with print and adhesive, at 1,000 / 3,000 / 5,000 / 10,000 pcs<br><span class="zh">A 款含印刷及背胶的单价（各数量档）</span></td><td></td></tr>
<tr><td>Extra cost per piece for B1 and for B2 B1、B2 每个加价</td><td></td></tr>
<tr><td>MOQ per colour and per order 每色及每单最小起订量</td><td></td></tr>
<tr><td>Retail packing, per pack of 2 and of 4 零售包装单价（2 个装、4 个装）</td><td></td></tr>
<tr><td>Production lead time after sample approval 样品确认后的量产交期</td><td></td></tr>
<tr><td>Price terms: EXW, FOB Shenzhen, and DDP France by air 价格条款</td><td></td></tr>
<tr><td>Payment terms 付款方式</td><td></td></tr>
<tr><td>Test reports available (RoHS, REACH) 可提供的检测报告</td><td></td></tr>
</table>
<p class="small">The drawings, models and artwork in this file belong to Deskbread and are sent for quotation only. Please do not share them or use them for other customers.<br><span class="zh">本文件中的图纸、三维模型及图稿归 Deskbread 所有，仅供报价使用，请勿外传或用于其他客户。</span></p>
{foot}</section>
</body></html>"""
    (HERE / "spec.html").write_text(html, encoding="utf-8")
    art = face_svg("#DDF247", "#16181D", "#FF8FA8", scale=100, standalone=True)
    art = art.replace('width="940.0" height="240.0"', 'width="9.4mm" height="2.4mm"')
    (HERE / "files" / "deskbread-face-artwork.svg").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n<!-- Deskbread face artwork, flat. 1 unit = 1 mm. Example on the Citron body: background = body colour, '
        'dark = face ink, pink = cheek ink, highlights inside the eyes are unprinted. -->\n' + art + "\n", encoding="utf-8")
    print("ok", len(html))


if __name__ == "__main__":
    build()
