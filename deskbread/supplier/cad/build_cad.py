"""Deskbread — modèles de fabrication (STEP + STL) et profils pour la fiche technique.

Usage : python build_cad.py <dossier de sortie>
Unités : millimètres. Le fichier STEP fait foi pour la forme.
"""
import json, math, sys
from pathlib import Path
import cadquery as cq

R = 5.0            # rayon de la base (Ø10)
WALL = 0.16        # part de la hauteur moulée en paroi droite
EXP = 0.8          # exposant du profil du dôme : r = R·cos(a)^EXP
INSTALLED = [5.4, 5.6, 5.8]   # hauteurs posées à échantillonner (du dos du téléphone au sommet)
NOMINAL = 5.6
TAPE = 0.15        # adhésif double face (3M 9731, 0,14 mm)
GEL = 0.50         # pastille gel réutilisable
DISC_T, DISC_TAPE, DISC_D = 0.30, 0.13, 9.0    # pastille acier + adhésif
MAG_D, MAG_T = 6.0, 1.5                         # aimant
POCKET_D, POCKET_T = 6.1, 1.6


def profile(h, n=40):
    """Points (r, z) du profil extérieur, de la base au sommet."""
    w = h * WALL
    pts = [(R, 0.0), (R, w)]
    for i in range(1, n + 1):
        a = (i / n) * math.pi / 2
        pts.append((R * math.cos(a) ** EXP if i < n else 0.0, w + (h - w) * math.sin(a)))
    return pts


def body(h, pocket=False):
    p = profile(h)
    wp = cq.Workplane("XZ").moveTo(0, 0).lineTo(*p[0]).lineTo(*p[1])
    wp = wp.spline(p[2:], tangents=[(0, 1), (-1, 0)], includeCurrent=True).close()
    solid = wp.revolve(360, (0, 0, 0), (0, 1, 0))
    if pocket:
        solid = solid.cut(cq.Workplane("XY").circle(POCKET_D / 2).extrude(POCKET_T))
    return solid


def export(shape, out, name):
    cq.exporters.export(shape, str(out / f"{name}.step"))
    cq.exporters.export(shape, str(out / f"{name}.stl"), tolerance=0.005, angularTolerance=0.05)


def main(out):
    out.mkdir(parents=True, exist_ok=True)
    report = {"R": R, "wall": WALL, "exp": EXP, "parts": {}}

    def add(name, shape, **info):
        export(shape, out, name)
        report["parts"][name] = dict(info, volume_mm3=round(shape.val().Volume(), 1))

    for h in INSTALLED:                       # version A : à coller
        hm = round(h - TAPE, 2)
        add(f"deskbread-A-stick-on-H{h:.1f}", body(hm), installed=h, moulded=hm)
    hm = round(NOMINAL - GEL, 2)              # version B1 : gel réutilisable
    add(f"deskbread-B1-gel-H{NOMINAL:.1f}", body(hm), installed=NOMINAL, moulded=hm)
    hm = round(NOMINAL - DISC_T - DISC_TAPE, 2)   # version B2 : aimantée
    b2 = body(hm, pocket=True)
    add(f"deskbread-B2-magnetic-body-H{NOMINAL:.1f}", b2, installed=NOMINAL, moulded=hm)
    magnet = cq.Workplane("XY").circle(MAG_D / 2).extrude(MAG_T)
    disc = cq.Workplane("XY").workplane(offset=-DISC_T).circle(DISC_D / 2).extrude(DISC_T)
    asm = cq.Assembly(name="deskbread-B2")
    asm.add(b2, name="body", color=cq.Color(0.87, 0.95, 0.28))
    asm.add(magnet, name="magnet", color=cq.Color(0.7, 0.7, 0.72))
    asm.add(disc, name="steel_disc", color=cq.Color(0.5, 0.5, 0.52))
    asm.save(str(out / f"deskbread-B2-magnetic-assembly-H{NOMINAL:.1f}.step"))

    report["profile_nominal"] = [[round(r, 3), round(z, 3)] for r, z in profile(round(NOMINAL - TAPE, 2), 20)]
    (out / "cad-report.json").write_text(json.dumps(report, indent=1))
    print(json.dumps(report["parts"], indent=1))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
