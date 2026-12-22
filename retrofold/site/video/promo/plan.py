"""Le minutage : les coupes (sur le temps, 120 BPM) et l'instant de chaque phrase lue."""
import json, sys
BEAT = 0.5
# scène, phrases lues (id, retard après la coupe ou après la phrase précédente), temps de respiration après la dernière
SCENES = [("A", [("hook", .55), ("hook2", .45)], .45), ("B", [("nom", .35)], .7), ("C", [("pick", .3)], .7), ("D", [("play", .3)], 2.0),
          ("E", [("jeux", .3)], .75), ("F", [("opts", .45)], .6), ("G", [("skins", .3)], .9), ("H", [("prix", .3)], .7), ("I", [("fin", .45)], 2.3)]
def plan(durees):
    t, cuts, vo = 0.0, {}, {}
    for name, lines, tail in SCENES:
        cuts[name] = t; x = t
        for sid, lead in lines:
            x += lead; vo[sid] = {"t": round(x, 3), "d": durees[sid]}; x += durees[sid]
        n = -(-(x + tail - t) // BEAT)          # arrondi au temps suivant
        t = round(t + n * BEAT, 3)
    return {"cuts": cuts, "vo": vo, "total": t}
if __name__ == "__main__":
    p = plan(json.load(open(sys.argv[1]))); json.dump(p, open(sys.argv[2], "w"), indent=1); print(p)
