"""Deskbread — planche du visage imprimé (PNG à envoyer au fabricant).

Usage : python3 build_print_sheet.py && node print_sheet_png.js  ->  files/deskbread-print-artwork.png
"""
import os
from pathlib import Path
import build_spec as S

HERE = Path(__file__).parent


def build():
    fonts = os.environ.get("CJK_FONTS", "")
    cjk = f'<link rel="stylesheet" href="file://{fonts}/noto-sans-sc/400.css"><link rel="stylesheet" href="file://{fonts}/noto-sans-sc/700.css">' if fonts else ""
    big = S.face_svg("#DDF247", "#16181D", "#FF8FA8", scale=64, dims=True).replace('class="face"', 'style="width:100%;height:auto;display:block"')
    cards = "".join(
        f'<div class="card"><div class="art">{S.face_svg(body, ink, cheek, scale=30)}</div>'
        f'<b>{en}</b> {zh}<br><span>body {body}</span><br><span><i style="background:{ink}"></i>face ink {ink}</span><br>'
        f'<span><i style="background:{cheek}"></i>cheek ink {cheek}</span></div>'
        for en, zh, body, ink, cheek in S.COLORS)
    html = f"""<!doctype html><html><head><meta charset="utf-8">{cjk}<style>
*{{box-sizing:border-box}} body{{margin:0;width:1400px;padding:44px 48px;font:19px/1.45 Inter,"Noto Sans SC",sans-serif;color:#16181D;background:#fff}}
h1{{font:800 38px/1.1 Inter,"Noto Sans SC",sans-serif;margin:0 0 6px}} h2{{font:700 23px/1.2 Inter,"Noto Sans SC",sans-serif;margin:30px 0 12px;padding-bottom:8px;border-bottom:2px solid #16181D}}
h2 span,.sub{{font-weight:400;color:#565A65}} .top{{display:grid;grid-template-columns:1fr 330px;gap:28px;align-items:start}}
.box{{border:1px solid #c9c5ba;border-radius:10px;padding:18px 40px}} img{{width:100%;border-radius:10px;display:block}}
.cap{{font-size:15px;color:#565A65;margin-top:6px}}
.grid{{display:grid;grid-template-columns:repeat(3,1fr);gap:16px}} .card{{border:1px solid #c9c5ba;border-radius:10px;padding:14px;font-size:17px}}
.card .art{{margin-bottom:10px}} .card svg{{width:100%;height:auto;display:block;border-radius:4px}} .card span{{color:#474b56;font-size:15px}}
.card i{{display:inline-block;width:13px;height:13px;border-radius:50%;border:1px solid #b9b5aa;margin-right:6px;vertical-align:-1px}}
ul{{margin:0;padding-left:22px}} li{{margin-bottom:5px}} .zh{{color:#474b56}}
</style></head><body>
<h1>Deskbread — face print artwork <span class="sub">表情移印图稿</span></h1>
<div class="sub">Rev {S.REV} · {S.DATE} · dimensions in mm, measured along the surface 尺寸单位 mm，沿曲面测量</div>
<h2>1 · Artwork, flat <span>展开图</span></h2>
<div class="top"><div class="box">{big}</div>
<div><img src="{S.img('site/src/media/loupe-citron.jpg')}"><div class="cap">Printed foot, 3D render 印刷效果图</div></div></div>
<h2>2 · Details <span>说明</span></h2>
<ul>
<li>2 eyes {S.fmt(S.EYE_W)} × {S.fmt(S.EYE_H)} · mouth {S.fmt(S.MOUTH_W)} × {S.fmt(S.MOUTH_H)} · 2 cheeks {S.fmt(S.CHEEK_W)} × {S.fmt(S.CHEEK_H)} · each eye has 2 highlights {S.fmt(S.GL_W)} × {S.fmt(S.GL_H)}: NOT printed, the body colour shows through<br><span class="zh">双眼、嘴、两处腮红；每只眼睛内有 2 个高光点：不印刷，露出本体颜色</span></li>
<li>Position: on the side of the dome, centre line {S.fmt(S.face_z(S.HM), 1)} mm above the base (size H5.6); the face wraps about 122° around the dome<br><span class="zh">位置：圆顶侧面，中心线距底面 {S.fmt(S.face_z(S.HM), 1)} mm（H5.6 款），图案环绕约 122°</span></li>
<li>Pad printing, 2 colours: face ink (eyes + mouth) and cheek ink. Ink colours depend on the body colour, see below<br><span class="zh">移印 2 色：表情色（眼睛和嘴）+ 腮红色；油墨颜色随本体颜色变化，见下表</span></li>
<li>If the 0.3 mm highlights or the 122° wrap are too difficult, tell us what you can do and we will simplify<br><span class="zh">如 0.3 mm 高光点或 122° 环绕难以实现，请告知可行方案，我们会简化图稿</span></li>
</ul>
<h2>3 · The 6 colours <span>6 种颜色</span></h2>
<div class="grid">{cards}</div>
</body></html>"""
    (HERE / "print-sheet.html").write_text(html, encoding="utf-8")
    print("ok")


if __name__ == "__main__":
    build()
