"""Deskbread — patin Ø10 avec visage moulé en relief (sans impression), STEP + STL.

Variante proposée par le fournisseur : corps mat, visage poli brillant, même couleur.
Les yeux et la bouche dépassent de RELIEF mm, en suivant la surface du dôme ;
le reflet de chaque œil est un creux qui redescendent au niveau du corps.
Usage : python cad/build_face_relief.py files
"""
import json, math, sys
from pathlib import Path
import cadquery as cq

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import build_cad as C
import build_spec as S

RELIEF = 0.20
HL_DX, HL_DY, HL_D = 0.15, 0.12, 0.40   # reflet rond dans chaque œil, en haut à droite


def surface(h, a_deg):
    """Point (r, z), normale (nr, nz) et tangente montante (tr, tz) du profil au paramètre a."""
    a = math.radians(a_deg)
    w = h * C.WALL
    r = C.R * math.cos(a) ** C.EXP
    z = w + (h - w) * math.sin(a)
    dr = -C.R * C.EXP * math.cos(a) ** (C.EXP - 1) * math.sin(a)
    dz = (h - w) * math.cos(a)
    n = math.hypot(dr, dz)
    return r, z, (dz / n, -dr / n), (dr / n, dz / n)


def offset_body(h, t):
    """Corps gonflé de t mm le long de la normale (sert à découper le relief)."""
    pts = []
    n = 60
    for i in range(0, n + 1):
        a = 90 * i / n
        r, z, (nr, nz), _ = surface(h, a)
        pts.append((r + t * nr, z + t * nz))
    pts[-1] = (0.0, pts[-1][1])
    wp = cq.Workplane("XZ").moveTo(0, -1).lineTo(C.R + t, -1).lineTo(*pts[0])
    wp = wp.spline(pts[1:], includeCurrent=True).close()
    return wp.revolve(360, (0, 0, 0), (0, 1, 0))


def prism(h, dx, du, dv, w, hh):
    """Cylindre elliptique w x hh posé sur le dôme, orienté selon la normale locale.

    dx : décalage horizontal mesuré le long de la surface (azimut = dx / r) ;
    du, dv : petit décalage dans le plan tangent (reflets).
    Le visage regarde vers -Y.
    """
    r, z, (nr, nz), (tr, tz) = surface(h, S.FACE_A)
    phi = dx / r
    d = cq.Vector(math.sin(phi), -math.cos(phi), 0)
    up = cq.Vector(0, 0, 1)
    nrm = d * nr + up * nz
    t1 = cq.Vector(math.cos(phi), math.sin(phi), 0)
    t2 = d * tr + up * tz
    origin = d * r + up * z + t1 * du + t2 * dv - nrm * 1.0
    plane = cq.Plane(origin=origin.toTuple(), xDir=t1.toTuple(), normal=nrm.toTuple())
    return cq.Workplane(plane).ellipse(w / 2, hh / 2).extrude(2.0)


def face_relief(h, base):
    shell = offset_body(h, RELIEF).cut(base)
    feats = [prism(h, d * S.EYE_DX, 0, 0, S.EYE_W, S.EYE_H) for d in (-1, 1)]
    feats.append(prism(h, 0, 0, 0, S.MOUTH_W, S.MOUTH_H))
    raised = None
    for f in feats:
        part = shell.intersect(f)
        raised = part if raised is None else raised.union(part)
    for d in (-1, 1):
        # un seul reflet par œil : avec deux, la cloison entre eux ne faisait que 0,06 mm
        raised = raised.cut(prism(h, d * S.EYE_DX, HL_DX, HL_DY, HL_D, HL_D))
    return base.union(raised)


def assembly_b2(body, out):
    """B2 complet : corps + aimant N33 Ø6×1,5 (dessous nu, au ras de la base) + pastille SUS430 Ø9×0,3
    + adhésif 3M 468MP 0,13 mm sous la pastille (côté téléphone). Hauteur totale 5,6 mm."""
    magnet = cq.Workplane("XY").circle(C.MAG_D / 2).extrude(C.MAG_T)
    disc = cq.Workplane("XY").workplane(offset=-C.DISC_T).circle(C.DISC_D / 2).extrude(C.DISC_T)
    tape = cq.Workplane("XY").workplane(offset=-C.DISC_T - C.DISC_TAPE).circle(C.DISC_D / 2).extrude(C.DISC_TAPE)
    asm = cq.Assembly(name="deskbread-B2-magnetic-H5.6")
    asm.add(body, name="silicone_body", color=cq.Color(0.87, 0.95, 0.28))
    asm.add(magnet, name="magnet_N33_D6x1.5", color=cq.Color(0.7, 0.7, 0.72))
    asm.add(disc, name="steel_disc_SUS430_D9x0.3", color=cq.Color(0.45, 0.45, 0.48))
    asm.add(tape, name="adhesive_3M_468MP_0.13", color=cq.Color(0.9, 0.9, 0.85))
    asm.save(str(out / f"deskbread-B2-magnetic-assembly-H{C.NOMINAL:.1f}-face-relief.step"))


def main(out):
    out.mkdir(parents=True, exist_ok=True)
    rep = {"relief_mm": RELIEF, "parts": {}}
    hm_b = round(C.NOMINAL - C.DISC_T - C.DISC_TAPE, 2)
    jobs = [(f"deskbread-A-stick-on-H{h:.1f}-face-relief", round(h - C.TAPE, 2), False) for h in C.INSTALLED]
    jobs.append((f"deskbread-B2-magnetic-body-H{C.NOMINAL:.1f}-face-relief", hm_b, True))
    for name, hm, pocket in jobs:
        part = face_relief(hm, C.body(hm, pocket=pocket))
        C.export(part, out, name)
        if pocket:
            assembly_b2(part, out)
        bb = part.val().BoundingBox()
        rep["parts"][name] = {"moulded": hm, "volume_mm3": round(part.val().Volume(), 2),
                              "bbox": [round(bb.xlen, 3), round(bb.ylen, 3), round(bb.zlen, 3)],
                              "valid": part.val().isValid()}
    (out / "cad-report-face-relief.json").write_text(json.dumps(rep, indent=1))
    print(json.dumps(rep, indent=1))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
