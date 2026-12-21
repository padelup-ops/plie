"""Deskbread B2 — variante « aimant emboîté » (idée du fournisseur Qeehin, 18 décembre 2026).

Le corps en silicone est moulé seul, avec un logement pour l'aimant ouvert par-dessous. L'ouverture
(Ø LIP_D) est plus petite que l'aimant : une lèvre de LIP mm d'épaisseur le retient une fois enfoncé.
L'aimant N33 Ø6×1,5 est poussé dans le logement après moulage, déjà aimanté.
Hauteur posée inchangée : corps 5,17 + pastille 0,30 + adhésif 0,13 = 5,6 mm.
Usage : python cad/build_pressfit_magnet.py files
"""
import json, sys
from pathlib import Path
import cadquery as cq

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_cad as C
import build_face_relief as F

LIP = 0.25      # épaisseur de la lèvre sous l'aimant
LIP_D = 5.0     # ouverture de la lèvre (aimant Ø6 : 0,5 mm de lèvre tout autour)
HOLE_D = 6.0    # logement de l'aimant, à sa taille : le silicone le serre


def main(out):
    out.mkdir(parents=True, exist_ok=True)
    hm = round(C.NOMINAL - C.DISC_T - C.DISC_TAPE, 2)
    hole = cq.Workplane("XY").workplane(offset=LIP).circle(HOLE_D / 2).extrude(C.MAG_T)
    opening = cq.Workplane("XY").circle(LIP_D / 2).extrude(LIP + 0.01)
    body = F.face_relief(hm, C.body(hm)).cut(hole).cut(opening)
    tag = f"H{C.NOMINAL:.1f}-face-relief-magnet-press-fit"
    C.export(body, out, f"deskbread-B2-magnetic-body-{tag}")
    magnet = cq.Workplane("XY").workplane(offset=LIP).circle(C.MAG_D / 2).extrude(C.MAG_T)
    disc = cq.Workplane("XY").workplane(offset=-C.DISC_T).circle(C.DISC_D / 2).extrude(C.DISC_T)
    tape = cq.Workplane("XY").workplane(offset=-C.DISC_T - C.DISC_TAPE).circle(C.DISC_D / 2).extrude(C.DISC_TAPE)
    asm = cq.Assembly(name="deskbread-B2-magnetic-H5.6-magnet-press-fit")
    asm.add(body, name="silicone_body", color=cq.Color(0.87, 0.95, 0.28))
    asm.add(magnet, name="magnet_N33_D6x1.5_pressed_in", color=cq.Color(0.7, 0.7, 0.72))
    asm.add(disc, name="steel_disc_SUS430_D9x0.3", color=cq.Color(0.45, 0.45, 0.48))
    asm.add(tape, name="adhesive_3M_468MP_0.13", color=cq.Color(0.9, 0.9, 0.85))
    asm.save(str(out / f"deskbread-B2-magnetic-assembly-{tag}.step"))
    v = body.val()
    print(json.dumps({"lip": LIP, "lip_opening_d": LIP_D, "hole_d": HOLE_D, "magnet_z": [LIP, LIP + C.MAG_T],
                      "body_h": hm, "silicone_above_magnet_at_centre": round(hm - LIP - C.MAG_T, 2),
                      "volume_mm3": round(v.Volume(), 2), "solids": len(v.Solids()), "valid": v.isValid()}))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
