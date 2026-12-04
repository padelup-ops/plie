"""Deskbread — visage à plat en DXF (mm), pour les fabricants qui travaillent sous AutoCAD.

Usage : python cad/build_artwork_dxf.py files     (ezdxf)   ->  files/deskbread-face-artwork.dxf
Cotes reprises de build_spec.py. Un calque par encre ; les reflets des yeux ne sont pas imprimés.
"""
import sys
from pathlib import Path
import ezdxf

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import build_spec as S


def ellipse(msp, cx, cy, w, h, layer):
    """Ellipse pleine largeur w, hauteur h, centrée en (cx, cy)."""
    if w >= h:
        msp.add_ellipse((cx, cy), major_axis=(w / 2, 0), ratio=h / w, dxfattribs={"layer": layer})
    else:
        msp.add_ellipse((cx, cy), major_axis=(0, h / 2), ratio=w / h, dxfattribs={"layer": layer})


def main(out):
    doc = ezdxf.new("R2000")
    doc.units = ezdxf.units.MM
    for name, color in (("FACE_INK", 7), ("CHEEK_INK", 6), ("HIGHLIGHT_NOT_PRINTED", 3), ("CENTRE_LINE", 8), ("NOTES", 5)):
        doc.layers.add(name, color=color)
    msp = doc.modelspace()
    for d in (-1, 1):
        ellipse(msp, d * S.CHEEK_DX, 0, S.CHEEK_W, S.CHEEK_H, "CHEEK_INK")
        ex = d * S.EYE_DX
        ellipse(msp, ex, 0, S.EYE_W, S.EYE_H, "FACE_INK")
        for v in (-1, 1):
            ellipse(msp, ex + S.GL_DX, v * S.GL_DY, S.GL_W, S.GL_H, "HIGHLIGHT_NOT_PRINTED")
    ellipse(msp, 0, 0, S.MOUTH_W, S.MOUTH_H, "FACE_INK")
    half = S.CHEEK_DX + S.CHEEK_W / 2
    msp.add_line((-half - 0.5, 0), (half + 0.5, 0), dxfattribs={"layer": "CENTRE_LINE"})
    msp.add_line((0, -1.0), (0, 1.0), dxfattribs={"layer": "CENTRE_LINE"})
    notes = [
        "DESKBREAD - FACE ARTWORK, FLAT - UNITS: mm - REV " + S.REV,
        "FACE_INK: 2 eyes %.2f x %.2f, mouth %.2f x %.2f" % (S.EYE_W, S.EYE_H, S.MOUTH_W, S.MOUTH_H),
        "CHEEK_INK: 2 cheeks %.2f x %.2f" % (S.CHEEK_W, S.CHEEK_H),
        "HIGHLIGHT_NOT_PRINTED: 4 openings %.2f x %.2f inside the eyes (body colour shows)" % (S.GL_W, S.GL_H),
        "Dimensions measured along the surface. Centre line %.1f mm above the base (size H5.6)." % S.face_z(S.HM),
    ]
    for i, t in enumerate(notes):
        msp.add_text(t, dxfattribs={"layer": "NOTES", "height": 0.22}).set_placement((-half - 0.5, -1.6 - i * 0.4))
    doc.saveas(out / "deskbread-face-artwork.dxf")
    print("ok", len(list(msp)))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
