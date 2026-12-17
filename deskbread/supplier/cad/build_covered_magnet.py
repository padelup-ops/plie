"""Deskbread B2 — variante « aimant entièrement couvert » (idée du fournisseur Qeehin).

L'aimant N33 Ø6×1,5 est surmoulé : SKIN mm de silicone dessous, le reste du corps autour et dessus.
Aimantation après moulage. Hauteur posée inchangée : corps 5,17 + pastille 0,30 + adhésif 0,13 = 5,6 mm.
Usage : python cad/build_covered_magnet.py files
"""
import json, sys
from pathlib import Path
import cadquery as cq

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_cad as C
import build_face_relief as F

SKIN = 0.20   # silicone sous l'aimant


def main(out):
    out.mkdir(parents=True, exist_ok=True)
    hm = round(C.NOMINAL - C.DISC_T - C.DISC_TAPE, 2)
    magnet = cq.Workplane("XY").workplane(offset=SKIN).circle(C.MAG_D / 2).extrude(C.MAG_T)
    body = F.face_relief(hm, C.body(hm)).cut(magnet)          # vide fermé = place de l'aimant
    tag = f"H{C.NOMINAL:.1f}-face-relief-magnet-covered"
    C.export(body, out, f"deskbread-B2-magnetic-body-{tag}")
    disc = cq.Workplane("XY").workplane(offset=-C.DISC_T).circle(C.DISC_D / 2).extrude(C.DISC_T)
    tape = cq.Workplane("XY").workplane(offset=-C.DISC_T - C.DISC_TAPE).circle(C.DISC_D / 2).extrude(C.DISC_TAPE)
    asm = cq.Assembly(name="deskbread-B2-magnetic-H5.6-magnet-covered")
    asm.add(body, name="silicone_body", color=cq.Color(0.87, 0.95, 0.28))
    asm.add(magnet, name="magnet_N33_D6x1.5_insert_moulded", color=cq.Color(0.7, 0.7, 0.72))
    asm.add(disc, name="steel_disc_SUS430_D9x0.3", color=cq.Color(0.45, 0.45, 0.48))
    asm.add(tape, name="adhesive_3M_468MP_0.13", color=cq.Color(0.9, 0.9, 0.85))
    asm.save(str(out / f"deskbread-B2-magnetic-assembly-{tag}.step"))
    v = body.val()
    print(json.dumps({"skin_under_magnet": SKIN, "magnet_z": [SKIN, SKIN + C.MAG_T], "body_h": hm,
                      "silicone_above_magnet_at_centre": round(hm - SKIN - C.MAG_T, 2),
                      "volume_mm3": round(v.Volume(), 2), "shells": len(v.Shells()), "valid": v.isValid()}))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
