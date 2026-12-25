"""Convertit les objets NVIDIA SimReady embarqués dans l'app.

    python simready_lot.py <dossier des modèles téléchargés> <dossier de sortie> [identifiant ...]

Chaque objet : son identifiant dans l'app, son dossier dans le jeu de données, de combien le tourner pour le
montrer de face, combien de triangles lui laisser, et les retouches de ses images."""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from simready_export import export
from simready_verif import load
from simready_vignette import picture

# Le réveil porte deux marques déposées de NVIDIA (sur le cadran et, gravée deux fois, sur une pièce) : elles sont
# effacées de ses images. Les rectangles sont en points des images d'origine (4096 de côté).
CLOCK = {
    "t_measurement_clock_alarm_alb.png": [("lettres", (1555, 1800, 1905, 1912)), ("lignes", (940, 330, 1108, 415)),
                                          ("lignes", (940, 535, 1108, 620))],
    "t_measurement_clock_alarm_nor.png": [("plat", (940, 330, 1108, 415), (128, 128, 255)),
                                          ("plat", (940, 535, 1108, 620), (128, 128, 255))],
    "t_measurement_clock_alarm_orm.png": [("lignes", (940, 330, 1108, 415)), ("lignes", (940, 535, 1108, 620))],
}

ITEMS = [
    # identifiant, dossier du jeu de données, tour (degrés), triangles, retouches
    ("simfan", "appliance_fan_vintage_a01", -90, 90000, None),
    ("simclock", "measurement_clock_alarm_a01", -90, 90000, CLOCK),
    ("simlamp", "lighting_tableLamp_old_a01", 0, 80000, None),
    ("simscale", "appliance_scale_vintage_a01", -90, 80000, None),
    ("simguitar", "decor_guitar_a01", -90, 80000, None),
    ("simphones", "misc_headphones_a01", 0, 80000, None),
    ("simteapot", "dishware_utah_teapot_a01", 0, 60000, None),
    ("simfrog", "decor_figure_frogBronze_a01", -90, 60000, None),
    ("simlion", "decor_figure_lionBronze_a01", -90, 60000, None),
    ("simpixiu", "decor_figure_pixiuJade_a01", -90, 80000, None),
]

if __name__ == "__main__":
    source, target, only = sys.argv[1], sys.argv[2], set(sys.argv[3:])
    for name, folder, turn, triangles, retouch in ITEMS:
        if only and name not in only:
            continue
        export(os.path.join(source, folder), os.path.join(target, name + ".simr"), triangles=triangles, turn=turn, retouch=retouch)
        # Sa vignette pour la galerie, dessinée à partir du fichier que l'app embarque.
        picture(load(os.path.join(target, name + ".simr"))).save(os.path.join(target, name + "-vignette.jpg"), quality=86)
