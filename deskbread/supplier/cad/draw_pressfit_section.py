"""Coupe cotée du patin B2 « aimant emboîté », en PNG, pour le fournisseur.
Usage : python cad/draw_pressfit_section.py files/deskbread-B2-magnet-press-fit-section.png
"""
import sys
from pathlib import Path
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Polygon, Rectangle

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_cad as C
import build_pressfit_magnet as P

hm = round(C.NOMINAL - C.DISC_T - C.DISC_TAPE, 2)
prof = C.profile(hm)
half = [(r, z) for r, z in prof]
outer = [(-r, z) for r, z in reversed(half)] + half[1:]
fig, ax = plt.subplots(figsize=(10, 7.2), dpi=160)
# corps : silhouette moins le logement et l'ouverture
r_open, r_hole, lip, mt = P.LIP_D / 2, P.HOLE_D / 2, P.LIP, C.MAG_T
pts = ([(-r_open, 0), (-r_open, lip), (-r_hole, lip), (-r_hole, lip + mt), (r_hole, lip + mt), (r_hole, lip), (r_open, lip), (r_open, 0)]
       + [(r, z) for r, z in half] [0:1] + [(r, z) for r, z in half[1:]] + [(-r, z) for r, z in reversed(half[1:])] + [(-C.R, 0)])
ax.add_patch(Polygon(pts, closed=True, fc="#E3F27A", ec="#3B4A00", lw=1.4, hatch="////", label="silicone"))
ax.add_patch(Rectangle((-C.MAG_D / 2, lip), C.MAG_D, mt, fc="#B9BCC2", ec="#33363B", lw=1.4))
ax.add_patch(Rectangle((-C.DISC_D / 2, -C.DISC_T), C.DISC_D, C.DISC_T, fc="#74777C", ec="#2B2D30", lw=1.2))
ax.add_patch(Rectangle((-C.DISC_D / 2, -C.DISC_T - C.DISC_TAPE), C.DISC_D, C.DISC_TAPE, fc="#EDEBDF", ec="#6A6A60", lw=1))
ax.plot([-6.2, 6.2], [-C.DISC_T - C.DISC_TAPE] * 2, color="#888", lw=1, ls="--")

def dim_h(x0, x1, y, text, dy=0.18):
    ax.annotate("", (x0, y), (x1, y), arrowprops=dict(arrowstyle="<->", lw=1, color="#B4232A"))
    ax.text((x0 + x1) / 2, y + dy, text, ha="center", va="bottom", fontsize=10, color="#B4232A",
            bbox=dict(fc="white", ec="none", pad=1.5))

def dim_v(x, y0, y1, text, left=False):
    ax.annotate("", (x, y0), (x, y1), arrowprops=dict(arrowstyle="<->", lw=1, color="#B4232A"))
    ax.text(x + (-0.15 if left else 0.15), (y0 + y1) / 2, text, ha="right" if left else "left", va="center", fontsize=10, color="#B4232A")

dim_h(-r_open, r_open, -1.55, f"lip opening Ø{P.LIP_D:.1f}", dy=-0.42)
dim_h(-r_hole, r_hole, lip + mt + 0.25, f"magnet hole Ø{P.HOLE_D:.1f}  (magnet N33 Ø{C.MAG_D:.0f} × {C.MAG_T})")
dim_h(-C.R, C.R, -2.35, f"foot Ø{2 * C.R:.0f}", dy=-0.42)
dim_v(-6.0, lip, lip + mt, f"magnet {C.MAG_T}", left=True)
ax.annotate(f"lip {P.LIP:.2f} thick", (-2.75, lip / 2), (-8.6, -1.0), fontsize=10, color="#B4232A",
            arrowprops=dict(arrowstyle="->", lw=1, color="#B4232A"))
dim_v(6.0, 0, hm, f"body {hm}")
dim_v(8.9, -C.DISC_T - C.DISC_TAPE, hm, f"total {C.NOMINAL}")
ax.text(0, -C.DISC_T / 2, f"steel disc SUS430 Ø{C.DISC_D:.0f} × {C.DISC_T}", ha="center", va="center", fontsize=8.5, color="white")
ax.text(4.2, -0.75, f"adhesive 3M 468MP {C.DISC_TAPE}", ha="left", va="center", fontsize=8.5, color="#555")
ax.text(0, lip + mt / 2, "magnet (pressed in after moulding)", ha="center", va="center", fontsize=9)
ax.text(0, 3.6, "silicone", ha="center", fontsize=11, color="#3B4A00")
ax.text(-9.8, 6.25, "Deskbread B2 — magnet pressed into the moulded silicone (section view, mm)", fontsize=12.5, weight="bold")
ax.text(-9.8, 5.8, "The lip (Ø5.0 opening, 0.25 thick) is smaller than the magnet (Ø6) and holds it after it is pressed in.", fontsize=9.5)
ax.text(-9.8, -3.4, "Files: deskbread-B2-magnetic-body-H5.6-face-relief-magnet-press-fit.step (silicone body)\n"
        "        deskbread-B2-magnetic-assembly-H5.6-face-relief-magnet-press-fit.step (body + magnet + steel disc + adhesive)",
        fontsize=8.5, family="monospace", va="top")
ax.set_xlim(-10, 11.6); ax.set_ylim(-4.3, 6.6); ax.set_aspect("equal"); ax.axis("off")
fig.savefig(sys.argv[1], bbox_inches="tight", facecolor="white")
