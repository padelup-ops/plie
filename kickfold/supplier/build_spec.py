"""Kickfold — fiche technique fournisseur (anglais + chinois), en HTML prêt à imprimer en PDF.

Usage : CJK_FONTS=<dossier @fontsource> python3 build_spec.py   -> spec.html
        node spec_pdf.js                                         -> files/kickfold-spec-rfq.pdf
Les cotes de contour viennent du rendu 3D (kickfold/site/render/stand3d.js) : garder les deux d'accord.
"""
import base64, math, os
from pathlib import Path

HERE = Path(__file__).parent
NAME = "Kickfold"
REV, DATE = "B", "2026-12-18"
W, L, R = 75.5, 84.5, 13.0          # un panneau : largeur, longueur, rayon des deux coins libres (mm)
RT = 2.5                            # rayon des deux coins du haut, au pli
BAND = 5.5                          # bande de charnière, en haut du panneau B : fixée sur A ; la béquille se plie juste dessous
LEG = L - BAND                      # longueur de la béquille, du pli au bord libre
HINGE = 1.5                         # pli souple entre le renfort de la bande et celui de la béquille
T_A, T_B = 2.0, 1.8                 # épaisseur visée des panneaux A (côté téléphone) et B (béquille)
RING_OD, RING_ID = 56.0, 46.0       # couronne d'aimants compatible MagSafe (valeurs usuelles des accessoires)
OPEN, LEAN = 42, 22                 # butée de la charnière ; inclinaison du téléphone par rapport à la verticale
COLORS = [("Slate", "石墨灰", "#3B4245", "Dark slate grey, same as the Apple Folio for iPhone Duo in dark grey; close to Pantone 446 C 深石墨灰，同 Apple 原装 Folio 深灰色，接近 Pantone 446 C"),
          ("Taupe", "灰褐色", "#8C7B66", "Warm taupe, between Pantone 7530 C and 7531 C 暖灰褐色，介于 Pantone 7530 C 与 7531 C 之间")]
INK, DIM = "#16181D", "#2438E8"


def img(name):
    return "data:image/jpeg;base64," + base64.b64encode((HERE / "img" / name).read_bytes()).decode()


def rows(items):
    return "".join(f"<tr><th>{a}</th><td>{b}</td></tr>" for a, b in items)


def f(v, d=1):
    return f"{v:.{d}f}"


def rrect(x, y, w, h, r, **kw):
    a = " ".join(f'{k.replace("_", "-")}="{v}"' for k, v in kw.items())
    return f'<rect x="{x:.2f}" y="{y:.2f}" width="{w:.2f}" height="{h:.2f}" rx="{r:.2f}" {a}/>'


def panel_path(x, y, w, h, tl, tr, br, bl, **kw):
    """Contour d'un panneau, avec un rayon par coin (haut gauche, haut droit, bas droit, bas gauche ; 0 = coin vif)."""
    a = " ".join(f'{k.replace("_", "-")}="{v}"' for k, v in kw.items())
    arc = lambda r, x2, y2: f"A{r:.2f} {r:.2f} 0 0 1 {x2:.2f} {y2:.2f}" if r else ""
    d = (f"M{x + tl:.2f} {y:.2f}H{x + w - tr:.2f}{arc(tr, x + w, y + tr)}V{y + h - br:.2f}{arc(br, x + w - br, y + h)}"
         f"H{x + bl:.2f}{arc(bl, x, y + h - bl)}V{y + tl:.2f}{arc(tl, x + tl, y)}Z")
    return f'<path d="{d}" {a}/>'


def hdim(x1, x2, y, text, k, up=True):
    """Cote horizontale (coordonnées en px), texte au-dessus."""
    ty = y - 5 if up else y + 15
    return (f'<line x1="{x1}" y1="{y}" x2="{x2}" y2="{y}" class="dim"/>'
            f'<path d="M{x1} {y - 5}v10M{x2} {y - 5}v10" class="dim"/>'
            f'<text x="{(x1 + x2) / 2}" y="{ty}" class="dt" text-anchor="middle">{text}</text>')


def vdim(x, y1, y2, text):
    return (f'<line x1="{x}" y1="{y1}" x2="{x}" y2="{y2}" class="dim"/>'
            f'<path d="M{x - 5} {y1}h10M{x - 5} {y2}h10" class="dim"/>'
            f'<text x="{x - 7}" y="{(y1 + y2) / 2}" class="dt" text-anchor="middle" transform="rotate(-90 {x - 7} {(y1 + y2) / 2})">{text}</text>')


def flat_svg():
    """Vue à plat, ouverte à 180°, face côté téléphone : béquille en haut, pli, bande de charnière, pli du haut, panneau A en bas."""
    k = 3.0                                   # px par mm
    ox, oy = 95, 40
    w, l, lg, bd = W * k, L * k, LEG * k, BAND * k
    yb = oy                                   # bord libre de la béquille
    yc = yb + lg                              # pli de travail (charnière)
    ya = yc + bd                              # pli du haut : bande rabattue et fixée sur A
    cx, cy = ox + w / 2, ya + l / 2
    r, rt = R * k, RT * k
    tx = ox + w + 14
    el = [panel_path(ox, yb, w, lg, r, r, 0, 0, fill="#EEF0F0", stroke=INK, stroke_width=1.6),
          panel_path(ox, yc, w, bd, 0, 0, rt, rt, fill="#DDE1E1", stroke=INK, stroke_width=1.6),
          panel_path(ox, ya, w, l, rt, rt, r, r, fill="#EEF0F0", stroke=INK, stroke_width=1.6),
          f'<line x1="{ox}" y1="{yc}" x2="{ox + w}" y2="{yc}" stroke="{DIM}" stroke-width="2" stroke-dasharray="9 5"/>',
          f'<circle cx="{cx}" cy="{cy}" r="{RING_OD / 2 * k}" fill="none" stroke="{INK}" stroke-width="1" stroke-dasharray="6 4"/>',
          f'<circle cx="{cx}" cy="{cy}" r="{RING_ID / 2 * k}" fill="none" stroke="{INK}" stroke-width="1" stroke-dasharray="6 4"/>',
          f'<rect x="{cx - 3 * k}" y="{cy + RING_OD / 2 * k + 3 * k}" width="{6 * k}" height="{4 * k}" fill="none" stroke="{INK}" stroke-width="1" stroke-dasharray="6 4"/>',
          f'<path d="M{cx - 14} {cy}h28M{cx} {cy - 14}v28" class="thin"/>',
          f'<text x="{cx}" y="{yb + lg / 2 - 6}" class="lab" text-anchor="middle">PANEL B</text><text x="{cx}" y="{yb + lg / 2 + 14}" class="note" text-anchor="middle">leg 支撑板</text>',
          f'<text x="{cx}" y="{cy - 22}" class="lab" text-anchor="middle">PANEL A</text><text x="{cx}" y="{cy + 34}" class="note" text-anchor="middle">phone side 贴手机面</text>',
          hdim(ox, ox + w, oy - 14, f(W), k),
          vdim(ox - 22, yb, yc, f(LEG)), vdim(ox - 22, yc, ya, f(BAND)), vdim(ox - 22, ya, ya + l, f(L)),
          vdim(ox - 58, yb, ya + l, f(2 * L)),
          f'<text x="{tx}" y="{yb + 20}" class="dt">2 × R{f(R, 0)}</text><text x="{tx}" y="{yb + 38}" class="note">free end 自由端</text>',
          f'<path d="M{ox + w + 4} {yc}h8" class="ext"/><text x="{tx}" y="{yc - 22}" class="dt" fill="{DIM}">fold line 折线</text><text x="{tx}" y="{yc - 5}" class="note">leg opens here 支撑板由此打开</text>',
          f'<text x="{tx}" y="{yc + 13}" class="note">hinge band, bonded on A 铰链带，贴合 A 板</text>',
          f'<text x="{tx}" y="{ya + 28}" class="dt">top fold 顶部折边</text><text x="{tx}" y="{ya + 45}" class="note">4 × R{f(RT)} (band + A)</text>',
          f'<text x="{tx}" y="{cy - 8}" class="dt">ring ≈ Ø{f(RING_OD, 0)} / Ø{f(RING_ID, 0)}</text>'
          f'<text x="{tx}" y="{cy + 10}" class="note">MagSafe-compatible</text><text x="{tx}" y="{cy + 27}" class="note">magnets, hidden 内置磁环</text>',
          f'<text x="{tx}" y="{cy + RING_OD / 2 * k + 5 * k + 5}" class="note">orientation magnet</text><text x="{tx}" y="{cy + RING_OD / 2 * k + 5 * k + 22}" class="note">定位磁铁</text>',
          f'<text x="{tx}" y="{ya + l + 16}" class="dt">2 × R{f(R, 0)}</text><text x="{tx + 58}" y="{ya + l + 16}" class="note">bottom 底部</text>',
          hdim(ox, cx, ya + l + 22, f(W / 2, 2) + " (TBC)", k, up=False),
          ]
    return f'<svg class="fig" viewBox="0 0 520 {ya + l + 50:.0f}" xmlns="http://www.w3.org/2000/svg">{"".join(el)}</svg>'


def stack_svg():
    """Coupe des deux panneaux fermés, hors échelle : couches."""
    x, w = 150, 250
    layers = [  # (hauteur px, couleur, texte)
        (16, "#3B4245", "B · outer skin: woven fabric 0.35 外层面料"),
        (26, "#D9D4C7", "B · stiffener: FR4 / glass-fibre 0.8–1.0 玻纤板"),
        (16, "#3B4245", "B · inner skin: woven fabric 0.35 内层面料"),
        (5, "#FFFFFF", ""),
        (16, "#3B4245", "A · inner skin: woven fabric 0.35 内层面料"),
        (26, "#D9D4C7", "A · stiffener FR4 0.8 + magnet ring in pocket 玻纤板 + 磁环"),
        (14, "#8A8F9C", "A · phone side: microfibre lining 0.3 超纤内衬"),
    ]
    y, el = 14, []
    for h, c, t in layers:
        if t:
            el.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{c}" stroke="{INK}" stroke-width=".8"/>')
            el.append(f'<path d="M{x + w} {y + h / 2}h16" class="ext"/><text x="{x + w + 20}" y="{y + h / 2 + 5}" class="note">{t}</text>')
        y += h
    ya = 14 + 16 + 26 + 16 + 5
    el.append(f'<rect x="{x + 40}" y="{ya + 16 + 4}" width="60" height="18" fill="#565A65"/><rect x="{x + 150}" y="{ya + 16 + 4}" width="60" height="18" fill="#565A65"/>')
    el.append(f'<rect x="{x + 40}" y="{14 + 16 + 8}" width="170" height="5" fill="#9aa0ad"/>')
    el.append(vdim(x - 18, 14, 14 + 58, f"B ≤ {f(T_B)}") + vdim(x - 18, ya, y, f"A ≤ {f(T_A)}") + vdim(x - 62, 14, y, "folded ≤ 4.0"))
    el.append(f'<text x="{x}" y="{y + 20}" class="note">Section, not to scale. Dark blocks: magnets. Grey strip in B: steel shim (holds B closed on A). 剖面示意，非比例。</text>')
    el.append(f'<text x="{x}" y="{y + 38}" class="note">Phone on this side ↓ 手机在此侧</text>')
    return f'<svg class="fig" viewBox="0 0 800 {y + 46}" xmlns="http://www.w3.org/2000/svg">{"".join(el)}</svg>'


def side_svg():
    """Vue de côté en position ouverte : téléphone incliné, béquille au sol."""
    k = 2.6
    a, o = math.radians(LEAN), math.radians(OPEN - LEAN)
    gx, gy = 130, 290                                  # arête basse du dos, au sol
    ph = 117.5 * k
    tx, ty = gx + ph * math.sin(a), gy - ph * math.cos(a)
    hl = (LEG + 2.5) * k                                # pli de la charnière, le long du dos
    tl = (L + 2.5) * k                                  # haut du stand (bande de charnière)
    ux, uy = gx + tl * math.sin(a), gy - tl * math.cos(a)
    hx, hy = gx + hl * math.sin(a), gy - hl * math.cos(a)
    lx, ly = hx + LEG * k * math.sin(o), gy
    nx, ny = -math.cos(a), -math.sin(a)                 # normale vers l'écran
    t = 6.5 * k
    el = [f'<line x1="40" y1="{gy}" x2="480" y2="{gy}" stroke="{INK}" stroke-width="1.2"/>',
          f'<polygon points="{gx:.1f},{gy:.1f} {tx:.1f},{ty:.1f} {tx + nx * t:.1f},{ty + ny * t:.1f} {gx + nx * t:.1f},{gy + ny * t:.1f}" fill="#E9E7E1" stroke="{INK}" stroke-width="1.4"/>',
          f'<line x1="{gx + 3:.1f}" y1="{gy - 4:.1f}" x2="{ux + 3:.1f}" y2="{uy:.1f}" stroke="#3B4245" stroke-width="6" stroke-linecap="round"/>',
          f'<line x1="{hx + 3:.1f}" y1="{hy:.1f}" x2="{lx + 3:.1f}" y2="{ly - 3:.1f}" stroke="#3B4245" stroke-width="6" stroke-linecap="round"/>',
          f'<text x="{tx - 46:.0f}" y="{ty - 10:.0f}" class="note">iPhone Duo (open) 展开状态</text>',
          f'<text x="{hx + 16:.0f}" y="{hy - 6:.0f}" class="dt">hinge stop {OPEN}° ±3°</text><text x="{hx + 16:.0f}" y="{hy + 12:.0f}" class="note">铰链限位角</text>',
          f'<text x="{lx + 14:.0f}" y="{ly - 30:.0f}" class="lab">B</text><text x="{(gx + hx) / 2 + 16:.0f}" y="{(gy + hy) / 2 + 6:.0f}" class="lab">A</text>',
          f'<path d="M{gx + 46:.1f} {gy} A46 46 0 0 0 {gx + 46 * math.sin(a):.1f} {gy - 46 * math.cos(a):.1f}" fill="none" class="dim"/>'
          f'<text x="{gx + 50:.0f}" y="{gy - 16:.0f}" class="dt">{90 - LEAN}°</text>',
          f'<text x="{gx - 86:.0f}" y="{gy - 120:.0f}" class="note">screen 屏幕</text>',
          hdim(gx, lx, gy + 22, f"≈ {f((lx - gx) / k, 0)}", k, up=False)]
    return f'<svg class="fig" viewBox="0 0 520 340" xmlns="http://www.w3.org/2000/svg">{"".join(el)}</svg>'


def build():
    fonts = os.environ.get("CJK_FONTS", "")
    cjk = f'<link rel="stylesheet" href="file://{fonts}/noto-sans-sc/400.css"><link rel="stylesheet" href="file://{fonts}/noto-sans-sc/700.css">' if fonts else ""
    sw = "".join(f'<tr><td><span class="sw" style="background:{c}"></span></td><td><b>{en}</b> {zh}</td><td>{p}</td></tr>' for en, zh, c, p in COLORS)
    qty = "".join(f"<tr><td>{q}</td><td></td><td></td><td></td></tr>" for q in ("Samples 样品 (5 pcs)", "300 pcs", "500 pcs", "1,000 pcs", "3,000 pcs"))
    html = f"""<!doctype html><html lang="en"><head><meta charset="utf-8"><title>{NAME} — Specification & RFQ (Rev {REV})</title>{cjk}
<style>
@page{{size:A4;margin:14mm 16mm 17mm}}
*{{box-sizing:border-box}}
body{{margin:0;font:9.6pt/1.4 Inter,"Noto Sans SC",sans-serif;color:{INK};-webkit-print-color-adjust:exact;print-color-adjust:exact}}
.newpage{{break-before:page}} table,.figbox,.box,tr{{break-inside:avoid}} h2,h3{{break-after:avoid}}
h1{{font:800 20.5pt/1.1 Inter,"Noto Sans SC",sans-serif;margin:0 0 2mm;letter-spacing:-.02em}}
h2{{font:700 13.5pt/1.2 Inter,"Noto Sans SC",sans-serif;margin:6mm 0 3mm;padding-bottom:2mm;border-bottom:1.5pt solid {INK}}}
.newpage>h2:first-child,h2.first{{margin-top:0}}
h2 span,h3 span{{font-weight:400;color:#565A65;margin-left:2mm}}
h3{{font:700 10.5pt/1.3 Inter,"Noto Sans SC",sans-serif;margin:4mm 0 1.5mm}}
p{{margin:0 0 2.2mm}} .zh{{color:#474b56}} .lede{{font-size:11.3pt;max-width:160mm}}
table{{border-collapse:collapse;width:100%;font-size:9.2pt;margin:0 0 3mm}}
th,td{{border:.6pt solid #c9c5ba;padding:1.4mm 2.2mm;text-align:left;vertical-align:top}}
th{{background:#F4F1EA;font-weight:600;width:40mm}} thead th{{width:auto}}
.grid{{display:grid;grid-template-columns:1fr 1fr;gap:5mm}} .g3{{grid-template-columns:1fr 1fr 1fr}} .g4{{grid-template-columns:1fr 1fr 1fr 1fr;gap:3mm}} .g21{{grid-template-columns:1.05fr 1fr}}
.fig{{width:100%;height:auto;display:block}} .figbox{{border:.6pt solid #c9c5ba;border-radius:2mm;padding:2mm;background:#fff}}
.cap{{font-size:8.5pt;color:#565A65;margin:1.2mm 0 0}}
.dim{{stroke:{DIM};stroke-width:1;fill:none}} .ext{{stroke:{DIM};stroke-width:.6;fill:none}} .thin{{stroke:{INK};stroke-width:.7}}
.dt{{font:600 14px Inter,sans-serif;fill:{DIM}}} .note{{font:12.5px Inter,"Noto Sans SC",sans-serif;fill:#565A65}} .lab{{font:700 15px Inter,sans-serif;fill:{INK}}}
.g4 .photo{{aspect-ratio:10/5.3;object-fit:cover}} .photo{{width:100%;border-radius:2mm;display:block;border:.6pt solid #dedbd2}}
.sw{{display:inline-block;width:8mm;height:8mm;border-radius:2mm;border:.6pt solid #b9b5aa;vertical-align:middle}}
.box{{border:1pt solid {INK};border-radius:2mm;padding:3mm 4mm;margin:0 0 3mm}} .box.warn{{border-color:#c2410c;background:#fff7ed}}
ul,ol{{margin:0 0 2.5mm;padding-left:5mm}} li{{margin:0 0 .9mm}}
.tag{{display:inline-block;font:700 8.5pt Inter,sans-serif;background:#DDF247;border-radius:10mm;padding:1mm 3mm;margin-bottom:4mm}}
.fill td{{height:6.5mm}}
</style></head><body>

<section>
<span class="tag">REQUEST FOR QUOTATION · 询价单</span>
<h1>{NAME} — MagSafe folding stand for iPhone Duo</h1>
<p class="lede">Product specification and request for quotation, revision {REV}, {DATE}.<br><span class="zh">产品规格书及询价单：iPhone Duo 磁吸折叠支架（精织斜纹面料、超纤内衬、内置 MagSafe 兼容磁环）。</span></p>
<div class="grid g4" style="margin-top:4mm">
 <div><img class="photo" src="{img('closed.jpg')}"><p class="cap">Folded flat on the back of the phone, below the cameras. 折叠状态，贴在摄像头下方。</p></div>
 <div><img class="photo" src="{img('open.jpg')}"><p class="cap">Open: panel B swings out and stands the phone up. 打开状态：B 板撑起手机。</p></div>
 <div><img class="photo" src="{img('side.jpg')}"><p class="cap">Side view, open. 3D renders, colour Slate. 侧视图（效果图）。</p></div>
 <div><img class="photo" src="{img('open-taupe.jpg')}"><p class="cap">Second colour: Taupe. 第二种颜色：灰褐色。</p></div>
</div>
<h3>What it is <span>产品说明</span></h3>
<p>{NAME} is a thin two-panel folding stand. Panel A holds onto the back of the iPhone Duo with a MagSafe-compatible magnet ring. Panel B is folded over the top edge of panel A, like a sheet folded in two: its top 5.5 mm (hinge band) are bonded onto panel A, and the leg opens at a fold line just below. Closed, the leg lies flat on panel A; open, it stops at a fixed angle and stands the phone up. The look and touch must match the Apple Folio for iPhone Duo: fine woven fabric (micro-twill) outside, microfibre against the phone, heat-sealed edges, no stitching.</p>
<p class="zh">{NAME} 是一款超薄双片折叠支架。A 板通过 MagSafe 兼容磁环吸附在 iPhone Duo 背面；B 板绕 A 板上缘折回，像一张对折的薄片：最上方 5.5 mm（铰链带）贴合在 A 板上，支撑板从其下方的折线处打开。合上时平贴在 A 板上，打开时在固定角度限位，撑起手机。<b>外观和手感要求与 Apple 原装 iPhone Duo Folio 保护夹一致</b>：外层为精织斜纹面料，贴手机一面为超纤，热压封边，无车线。</p>
<h3>Summary <span>概要</span></h3>
<table>{rows([
 ("Product 产品", f"Two-panel folding stand, outline {f(W)} × {f(L)} mm, bottom corners R{f(R, 0)}, hinge band {f(BAND)} mm at the top, folded thickness ≤ 4.0 mm<br><span class='zh'>双片折叠支架，外形 {f(W)} × {f(L)} mm，底部圆角 R{f(R, 0)}，顶部铰链带 {f(BAND)} mm，折叠总厚 ≤ 4.0 mm</span>"),
 ("Materials 材料", "Fine woven fabric skin (micro-twill), same touch as the Apple Folio for iPhone Duo; microfibre lining on the phone side; FR4 / glass-fibre stiffeners<br><span class='zh'>精织斜纹面料表皮（手感同 Apple 原装 iPhone Duo Folio）；贴手机面超纤内衬；玻纤板（FR4）骨架</span>"),
 ("Magnets 磁铁", "MagSafe-compatible ring + orientation magnet (N52), <b>built in and hidden inside panel A</b>. Panel B held closed magnetically<br><span class='zh'>MagSafe 兼容磁环及定位磁铁（N52）<b>内置隐藏在 A 板内部</b>；B 板合上时磁吸固定</span>"),
 ("Hinge 铰链", f"Flexible hinge with a stop at {OPEN}° ±3°, ≥ 5,000 cycles<br><span class='zh'>软铰链，限位角 {OPEN}° ±3°，寿命 ≥ 5,000 次</span>"),
 ("Colours 颜色", "2 colours: Slate (dark grey) and Taupe<br><span class='zh'>2 色：石墨灰、灰褐色</span>"),
])}</table>
<div class="box warn"><b>Two critical points 两个关键点：</b> (1) the fabric, touch and edge finish must match the Apple Folio for iPhone Duo; (2) the hinge must stop at the set angle and hold the phone without opening further.<br><span class="zh">(1) 面料、手感和封边工艺须与 Apple 原装 iPhone Duo Folio 一致；(2) 铰链必须在设定角度限位，撑住手机不再继续张开。</span></div>
</section>

<section class="newpage">
<h2>1. Dimensions <span>尺寸</span></h2>
<div class="grid" style="grid-template-columns:.8fr 1fr;align-items:start">
 <div class="figbox">{flat_svg()}<p class="cap">Fig. 1 — Flat pattern, unfolded, phone side. Units: mm. Black dashed: hidden magnets. Blue dashed: fold line. 图 1：展开平面图（贴手机面），单位 mm。黑虚线：内置磁铁；蓝虚线：折线。</p></div>
 <div>
  <div class="figbox">{side_svg()}<p class="cap">Fig. 2 — Side view, open, phone unfolded in landscape. 图 2：打开状态侧视图，手机展开横放。</p></div>
  <div style="margin-top:4mm"><p>The outline fits the camera half of the iPhone Duo back, from the bottom edge up to just below the camera block. <b>We will confirm the outline and the magnet ring position on the real phone with the first sample</b>, before production.</p>
<p class="zh">外形与 iPhone Duo 背面带摄像头的一半相配，从底边到摄像头模组下方。<b>外形尺寸及磁环位置将在首个样品上用真机确认</b>，之后再量产。</p></div>

 </div>
</div>
<table style="margin-top:3mm">{rows([
   ("Outline 外形", f"{f(W)} × {f(L)} mm, ±0.3 (panel A, and panel B folded on it) A 板及折叠后的 B 板"),
   ("Corners 圆角", f"Bottom / free end: 2 × R{f(R, 0)}. Top fold: 2 × R{f(RT)}<br><span class='zh'>底部／自由端：2 × R{f(R, 0)}；顶部折边：2 × R{f(RT)}</span>"),
   ("Hinge band 铰链带", f"Top {f(BAND)} mm of panel B, over the full {f(W)} mm width, bonded onto panel A<br><span class='zh'>B 板最上方 {f(BAND)} mm，通宽 {f(W)} mm，贴合固定在 A 板上</span>"),
   ("Fold line 折线", f"Straight, visible on the outside, {f(BAND)} mm below the top edge. Leg length {f(LEG)} mm. Soft gap ≈ {f(HINGE)} mm between stiffeners (please advise)<br><span class='zh'>直线折痕，外侧可见，距上缘 {f(BAND)} mm；支撑板长 {f(LEG)} mm；骨架间软区约 {f(HINGE)} mm（请建议）</span>"),
   ("Thickness 厚度", f"Panel A ≤ {f(T_A)} mm, panel B ≤ {f(T_B)} mm, folded ≤ 4.0 mm<br><span class='zh'>越薄越好，请告知可做到的最薄厚度</span>"),
   ("Stop angle 限位角", f"{OPEN}° ±3° between the panels 两片夹角"),
  ])}</table>
<h2>2. Construction <span>结构</span></h2>
<div class="figbox" style="padding:1.5mm 12mm">{stack_svg()}</div>
</section>

<section class="newpage">
<h2>3. Materials <span>材料</span></h2>
<table>{rows([
 ("Outer skin 表皮", "Fine woven fabric with a visible micro-twill texture (polyester or nylon, laminated with a PU/TPU backing), same touch and look as the Apple Folio for iPhone Duo. Stain and abrasion resistant, no pilling, no dye transfer. Please send your 2–3 closest references as swatches.<br><span class='zh'>精织面料，可见细斜纹（涤纶或尼龙，背面复合 PU/TPU），手感及外观同 Apple 原装 iPhone Duo Folio。耐污、耐磨、不起球、不沾色。请寄 2–3 种最接近的料样。</span>"),
 ("Lining 内衬", "Microfibre, same colour family as the skin, on the phone-contact face of panel A (protects the phone glass)<br><span class='zh'>超纤，与表皮同色系，用于 A 板贴手机一面（保护手机玻璃）</span>"),
 ("Stiffeners 骨架", "FR4 / glass-fibre board (or PC if you advise), 0.8–1.0 mm, one in panel A, one in the leg, none at the fold line<br><span class='zh'>玻纤板 FR4（或贵司建议的 PC 板），0.8–1.0 mm，A 板一块、支撑板一块，折线处无骨架</span>"),
 ("Edges 封边", "Heat-pressed, sealed edges all around, no stitching, no raw edge, no visible glue<br><span class='zh'>四周热压封边，无车线，无毛边，无溢胶</span>"),
 ("Magnets, panel A", f"MagSafe-compatible ring array, about Ø{f(RING_OD, 0)} outer / Ø{f(RING_ID, 0)} inner, N52, with orientation magnet, as used in MagSafe wallets. <b>Built in and hidden:</b> the magnets sit in a pocket of the stiffener, between the inner fabric and the microfibre lining, with no outline visible or felt on either face. Your standard MagSafe accessory ring is acceptable: please send its drawing.<br><span class='zh'>MagSafe 兼容磁环，外径约 Ø{f(RING_OD, 0)}、内径约 Ø{f(RING_ID, 0)}，N52，带定位磁铁（同 MagSafe 卡包）。<b>内置隐藏式：</b>磁铁嵌在骨架的槽位内，位于内层面料与超纤内衬之间，两面均看不出、摸不出轮廓。可用贵司现有标准磁环，请提供图纸。</span>"),
 ("Closure, panel B", "Thin steel shim or small magnets so that panel B snaps flat onto panel A and stays closed in a pocket<br><span class='zh'>薄钢片或小磁铁，使 B 板吸合在 A 板上，放入口袋时不张开</span>"),
 ("Hinge 铰链", f"Fabric living hinge. It must stop at {OPEN}° ±3° and hold this angle under load. Please propose the stop: inner fabric gusset or strap, or a thin friction hinge.<br><span class='zh'>面料软铰链，须在 {OPEN}° ±3° 限位并在受力时保持角度。请提出限位方案：内侧布带／拉带，或超薄阻尼铰链。</span>"),
 ("Logo 标志", "Small debossed logo (about 20 × 5 mm) on panel B, inner face. Artwork to follow.<br><span class='zh'>B 板内侧小号压印 LOGO（约 20 × 5 mm），图稿后补</span>"),
 ("Compliance 合规", "RoHS and REACH compliant materials. Sold as “MagSafe-compatible” (no Apple licence needed from you).<br><span class='zh'>材料符合 RoHS、REACH。以“兼容 MagSafe”名义销售。</span>"),
])}</table>

<h2>4. Colours <span>颜色</span></h2>
<table><thead><tr><th style="width:14mm"></th><th>Colour 颜色</th><th>Reference 参考色</th></tr></thead>{sw}</table>
<p>Skin, lining and edge in the same colour. Final Pantone references confirmed on your swatches.<br><span class="zh">表皮、内衬、封边同色。最终色号以贵司料样确认。</span></p>

</section>

<section class="newpage">
<h2>5. Requirements and tests <span>要求与测试</span></h2>
<table>{rows([
 ("Magnetic hold 吸力", "Pull-off force on an iPhone with MagSafe: ≥ 8 N (about 800 gf). The phone must not slide down the stand in use.<br><span class='zh'>在带 MagSafe 的 iPhone 上垂直拉脱力 ≥ 8 N（约 800 gf），使用时手机不下滑</span>"),
 ("Standing 支撑", "Open, the stand holds a 300 g phone at about 68° to the table, in landscape, without the leg opening further or sliding, while the user taps the screen<br><span class='zh'>打开后可将 300 g 手机以约 68° 横向撑在桌面上，点按屏幕时支撑板不继续张开、不滑动</span>"),
 ("Hinge life 铰链寿命", "≥ 5,000 open/close cycles with no crack, no delamination, stop angle still within ±3°<br><span class='zh'>开合 ≥ 5,000 次，无开裂、无脱层，限位角仍在 ±3° 内</span>"),
 ("Heat 耐热", "60 °C for 24 h: no delamination, no warping, no glue marks<br><span class='zh'>60 °C 放置 24 小时：无脱层、无翘曲、无溢胶</span>"),
 ("Flatness 平整度", "Closed, the panels lie flat: no visible magnet or stiffener outline through the skin<br><span class='zh'>合上后两片平整，表面不显磁铁或骨架印</span>"),
 ("Packaging 包装", "Each piece in a paper sleeve or card with PE bag. Please quote your standard option.<br><span class='zh'>单个纸套或纸卡加 PE 袋，请按贵司常规包装报价</span>"),
])}</table>

<h2>6. Your quotation <span>报价</span></h2>
<table class="fill"><thead><tr><th>Quantity 数量 (2 colours mixed 双色混合)</th><th>Unit price 单价 (USD, EXW or FOB)</th><th>Lead time 交期</th><th>Notes 备注</th></tr></thead>{qty}</table>
<table class="fill">{rows([
 ("Tooling 模具费", "Cutting dies / hot-press mould: cost, and is it refunded at a given quantity? 刀模／热压模费用，达到一定数量是否返还？"),
 ("MOQ 起订量", "Per order and per colour 每单及每色"),
 ("Payment 付款", "Terms 付款方式"),
 ("Shipping 运费", "DDP France by air, for 500 pcs 500 个空运到法国 DDP 价"),
])}</table>

<h3>Questions for you <span>请回复</span></h3>
<ol>
 <li>Which hinge stop do you propose, and can it hold {OPEN}° reliably? <span class="zh">贵司建议哪种铰链限位方案？能否可靠保持 {OPEN}°？</span></li>
 <li>What is the thinnest folded thickness you can reach with these materials? <span class="zh">用上述材料，折叠总厚最薄能做到多少？</span></li>
 <li>Which woven fabric is closest to the Apple Folio for iPhone Duo? Please send swatches in both colours. <span class="zh">哪款精织面料最接近 Apple 原装 iPhone Duo Folio？请寄两种颜色的料样。</span></li>
 <li>Which MagSafe ring do you use, and what pull force does it give? <span class="zh">贵司使用哪种 MagSafe 磁环？吸力多少？</span></li>
 <li>Have you made similar products (MagSafe wallets, folding stands, tablet folios)? Photos are welcome. <span class="zh">是否做过类似产品（MagSafe 卡包、折叠支架、平板保护夹）？欢迎提供照片。</span></li>
</ol>
<p class="cap">3D renders are illustrations. This document is confidential and for quotation only. 效果图仅供参考。本文件为保密资料，仅用于报价。</p>
</section>
</body></html>"""
    (HERE / "spec.html").write_text(html, encoding="utf-8")
    print("spec.html", len(html) // 1024, "Ko")


if __name__ == "__main__":
    build()
