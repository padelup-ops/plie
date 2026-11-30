"""LUCARNE : dessine les défis et les équipes de la coupe, les fait jouer par le robot, et écrit lucarne/Lucarne/Levels.json.

python3 lucarne/tools/levels.py           -> tout vérifier et écrire le fichier
python3 lucarne/tools/levels.py w2-3 c05  -> ne jouer que ces terrains (rien n'est écrit)

Chaque défi doit être terminé par le robot, et chaque match de coupe gagné par lui. Les temps des étoiles des défis
viennent de son temps à lui : trois étoiles à 1,6 fois son temps environ, deux à 2,4 fois.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sim  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Lucarne", "Levels.json")
W = 12.0


# ---------------------------------------------------------------- Les pièces d'un terrain

def cone(x, y):
    return {"kind": "cone", "x": x, "y": y}


def dummy(x, y):
    return {"kind": "dummy", "x": x, "y": y}


def wall(x, y, n, gap=1.0):
    """Un mur de mannequins, centré en x."""
    return [dummy(x + (i - (n - 1) / 2) * gap, y) for i in range(n)]


def hurdle(y, x=0.0, w=W):
    return {"kind": "hurdle", "x": x, "y": y, "w": w, "h": 0.3}


def board(x, y, w, h=0.5):
    return {"kind": "board", "x": x, "y": y, "w": w, "h": h}


def defender(x, y, x2, y2=None, speed=3.0, phase=0.0, pause=0.0):
    return {"kind": "defender", "x": x, "y": y, "x2": x2, "y2": y if y2 is None else y2, "speed": speed, "phase": phase, "pause": pause}


def slider(x, y, x2, y2=None, speed=6.0, phase=0.0, pause=0.9):
    return {"kind": "slider", "x": x, "y": y, "x2": x2, "y2": y if y2 is None else y2, "speed": speed, "phase": phase, "pause": pause}


def chaser(x, y, reach=6.0, speed=4.0):
    return {"kind": "chaser", "x": x, "y": y, "reach": reach, "speed": speed}


def keeper(speed=3.0):
    return {"kind": "keeper", "speed": speed}


def mud(x, y, w, h):
    return {"kind": "mud", "x": x, "y": y, "w": w, "h": h}


def boost(x, y, dx=0.0, dy=1.0, w=2.4, h=3.0):
    return {"kind": "boost", "x": x, "y": y, "w": w, "h": h, "dx": dx, "dy": dy}


def flat(*parts):
    out = []
    for p in parts:
        out.extend(p if isinstance(p, list) else [p])
    return out


def level(id, world, fr, en, length, actors, tip=None, goal=3.0, width=W):
    lv = {"id": id, "world": world, "fr": fr, "en": en, "width": width, "length": float(length), "goal": goal,
          "start": [0.0, 3.0], "actors": flat(*actors)}
    if tip:
        lv["tipFr"], lv["tipEn"] = tip
    return lv


# ---------------------------------------------------------------- Les défis

CAREER = [
    # Monde 1 : le terrain d'entraînement. Chaque terrain apprend une chose.
    level("w1-1", 0, "Premier but", "First goal", 32, [],
          ("Tu es le ballon. Glisse le doigt pour rouler jusqu'au but !", "You are the ball. Swipe to roll into the goal!")),
    level("w1-2", 0, "Le slalom", "The slalom", 46,
          [dummy(-1.5, 11), dummy(2.2, 17), dummy(-2.6, 23), dummy(1.2, 29), dummy(-0.8, 35),
           cone(4, 11), cone(-4.5, 17), cone(4.5, 23), cone(-4.5, 29), cone(4, 35)],
          ("Plus tu glisses loin, plus tu roules vite. Contourne les mannequins.", "The longer the swipe, the faster you roll. Go around the dummies.")),
    level("w1-3", 0, "Les haies", "The hurdles", 48,
          [hurdle(13), hurdle(23), hurdle(33), cone(-5, 18), cone(5, 18), cone(-5, 28), cone(5, 28)],
          ("Touche l'écran pour sauter. Ce qui est bas se saute !", "Tap to jump. Anything low can be jumped!")),
    level("w1-4", 0, "Le défenseur", "The defender", 50,
          [defender(-4.5, 17, 4.5, speed=3.0), defender(4.5, 31, -4.5, speed=3.8), cone(-3, 24), cone(3, 24)],
          ("Un défenseur debout te dégage loin derrière. Passe dans son dos.", "A standing defender boots you back. Slip behind them.")),
    level("w1-5", 0, "Le tacle glissé", "The sliding tackle", 52,
          [slider(-5, 15, 5, speed=6.0), slider(5, 26, -5, speed=6.5, phase=0.3), slider(-5, 37, 5, speed=7.0, phase=0.6),
           dummy(-3, 20.5), dummy(3, 31.5)],
          ("Un joueur qui glisse est à terre : saute par-dessus.", "A sliding player is on the ground: jump over them.")),
    level("w1-6", 0, "Le gardien", "The keeper", 46,
          [wall(0, 16, 3), defender(-4, 27, 4, speed=3.2), keeper(2.0)],
          ("Le gardien suit le ballon. Attire-le d'un côté, puis file de l'autre.", "The keeper follows the ball. Draw them one way, then go the other.")),

    # Monde 2 : le stade de quartier. La boue, les flèches, les chiens de garde.
    level("w2-1", 1, "Jour de pluie", "Rainy day", 54,
          [mud(-2.5, 14, 6, 5), mud(3, 25, 5.5, 5), mud(-3, 36, 6, 4.5), defender(1, 19.5, 5, speed=2.6),
           defender(-5, 30.5, 0, speed=2.8), keeper(2.8)],
          ("La boue freine. Roule à côté, ou saute par-dessus.", "Mud slows you down. Roll around it, or jump over.")),
    level("w2-2", 1, "La voie rapide", "The fast lane", 62,
          [boost(-3.5, 10), boost(3.5, 22), boost(-3.5, 34), hurdle(17, -3.5, 5), hurdle(29, 3.5, 5), hurdle(41, -3.5, 5),
           board(0, 16, 1.0, 8), board(0, 34, 1.0, 8), defender(-5, 47, 5, speed=4.0), keeper(3.0)],
          ("Les flèches te lancent à toute vitesse.", "Arrows launch you at full speed.")),
    level("w2-3", 1, "Le chien de garde", "The watchdog", 54,
          [chaser(0, 18, reach=6.0, speed=3.6), wall(-3.5, 28, 3), wall(3.5, 28, 3), chaser(0, 37, reach=6.5, speed=4.0), keeper(3.0)],
          ("Certains joueurs te courent après. Sème-les : ils se fatiguent vite.", "Some players chase you. Shake them off: they tire quickly.")),
    level("w2-4", 1, "Double rideau", "Double curtain", 58,
          [defender(-4.5, 14, 4.5, speed=3.2), defender(4.5, 19, -4.5, speed=3.2), slider(-5, 27, 5, speed=7.0),
           defender(-4.5, 35, 4.5, speed=3.6, phase=0.25), defender(4.5, 40, -4.5, speed=3.6, phase=0.25), mud(0, 47, 5, 3), keeper(3.2)]),
    level("w2-5", 1, "La chicane", "The chicane", 60,
          [board(-2.5, 13, 7), board(2.5, 21, 7), board(-2.5, 29, 7), board(2.5, 37, 7),
           slider(2, 17, 5, speed=5.0, pause=0.6), slider(-2, 25, -5, speed=5.0, pause=0.6), chaser(-3, 33, reach=4.5, speed=3.4),
           boost(4.5, 42), keeper(3.4)]),
    level("w2-6", 1, "Le derby", "The derby", 64,
          [defender(-4.5, 13, 4.5, speed=4.0), mud(-3, 20, 5, 4), slider(5, 20, 0.5, speed=6.5), chaser(2, 28, reach=5.5, speed=4.0),
           hurdle(35), wall(0, 41, 4), defender(-5, 47, 5, speed=4.6), defender(5, 51, -5, speed=4.6), keeper(3.6)]),

    # Monde 3 : le stade municipal. Tout se mélange, et le gardien ne rigole plus.
    level("w3-1", 2, "Le coup d'envoi", "Kick-off", 60,
          [wall(-3.5, 12, 4), wall(3.5, 18, 4), slider(-5, 24, 5, speed=8.0, pause=0.5), slider(5, 29, -5, speed=8.0, pause=0.5),
           chaser(-2, 38, reach=6.0, speed=4.4), chaser(3, 44, reach=5.0, speed=4.0), keeper(3.8)]),
    level("w3-2", 2, "Contre-attaque", "Counter-attack", 72,
          [boost(0, 9), hurdle(15), hurdle(21), defender(-5, 28, 5, speed=5.0), boost(-4, 33), boost(4, 33),
           board(0, 40, 6), mud(0, 46, 12, 2.5), slider(-5, 52, 5, speed=8.0, pause=0.4), defender(5, 58, -5, speed=5.0), keeper(4.0)]),
    level("w3-3", 2, "Marquage serré", "Tight marking", 58,
          [chaser(-3, 14, reach=5.0, speed=4.2), chaser(3, 22, reach=5.0, speed=4.2), chaser(-3, 30, reach=5.0, speed=4.4),
           chaser(3, 38, reach=5.0, speed=4.4), cone(0, 18), cone(0, 26), cone(0, 34), keeper(4.0)]),
    level("w3-4", 2, "Le carré magique", "The magic square", 62,
          [defender(-4, 14, 4, 14, speed=4.0), defender(4, 14, 4, 22, speed=4.0), defender(4, 22, -4, 22, speed=4.0),
           defender(-4, 22, -4, 14, speed=4.0), dummy(0, 18),
           defender(-4, 34, 4, 34, speed=4.6), defender(4, 34, 4, 42, speed=4.6), defender(4, 42, -4, 42, speed=4.6),
           defender(-4, 42, -4, 34, speed=4.6), dummy(0, 38), slider(-5, 49, 5, speed=7.5), keeper(4.2)]),
    level("w3-5", 2, "Terrain lourd", "Heavy pitch", 64,
          [mud(0, 13, 12, 3), mud(-3.5, 22, 5, 6), mud(3.5, 32, 5, 6), mud(0, 42, 12, 3), defender(0, 19, 5, speed=3.6),
           defender(-5, 29, 0, speed=3.6), slider(-5, 37, 5, speed=7.0), chaser(0, 49, reach=6.0, speed=4.6), boost(0, 8), keeper(4.2)]),
    level("w3-6", 2, "La demi-finale", "The semi-final", 76,
          [defender(-5, 12, 5, speed=5.0), slider(5, 17, -5, speed=8.0, pause=0.5), board(-4.0, 24, 4.0), board(4.0, 24, 4.0),
           chaser(0, 30, reach=5.0, speed=4.6), hurdle(36), boost(-4, 40), boost(4, 40), wall(0, 48, 5),
           defender(-5, 54, 5, speed=5.4), defender(5, 58, -5, speed=5.4), slider(-5, 64, 5, speed=8.5, pause=0.4), keeper(4.4)]),

    # Monde 4 : la nocturne. Le grand soir.
    level("w4-1", 3, "Sous les projecteurs", "Under the lights", 66,
          [slider(-5, 12, 5, speed=8.5, pause=0.4), slider(5, 16, -5, speed=8.5, pause=0.4), slider(-5, 20, 5, speed=8.5, pause=0.4, phase=0.5),
           chaser(-3, 29, reach=5.5, speed=4.8), chaser(3, 29, reach=5.5, speed=4.8), wall(0, 38, 6),
           defender(-5, 45, 5, speed=5.6), defender(5, 50, -5, speed=5.6), keeper(4.6)]),
    level("w4-2", 3, "Le couloir", "The corridor", 74,
          [board(-3.2, 22, 0.6, 28), board(3.2, 22, 0.6, 28), slider(-2.6, 13, 2.6, speed=5.0, pause=0.5), hurdle(19, 0, 5.8),
           defender(-2.4, 25, 2.4, speed=3.4), hurdle(31, 0, 5.8), boost(0, 40), chaser(-4, 50, reach=6.0, speed=5.0),
           chaser(4, 56, reach=6.0, speed=5.0), mud(0, 62, 8, 3), keeper(4.8)]),
    level("w4-3", 3, "La tempête", "The storm", 70,
          [mud(0, 12, 12, 4), defender(-5, 12, 5, speed=4.4), boost(-4.5, 19, 1.0, 0.0, 3, 2.4), boost(4.5, 25, -1.0, 0.0, 3, 2.4),
           slider(-5, 31, 5, speed=9.0, pause=0.3), mud(0, 37, 12, 3), chaser(0, 43, reach=7.0, speed=5.0),
           hurdle(49), defender(-5, 54, 5, speed=6.0), defender(5, 58, -5, speed=6.0), keeper(4.8)]),
    level("w4-4", 3, "La meute", "The pack", 64,
          [chaser(-4, 13, reach=5.0, speed=4.8), chaser(0, 17, reach=5.0, speed=5.0), chaser(4, 13, reach=5.0, speed=4.8),
           boost(0, 25), hurdle(31), chaser(-4, 39, reach=5.5, speed=5.2), chaser(4, 39, reach=5.5, speed=5.2),
           chaser(0, 46, reach=5.0, speed=5.0), keeper(5.0)]),
    level("w4-5", 3, "Le mur", "The wall", 68,
          [wall(0, 12, 8, 1.1), slider(-5, 18, 5, speed=9.0, pause=0.3), wall(-1.6, 25, 7, 1.1), defender(2.8, 25, 5.2, speed=3.0),
           wall(1.6, 34, 7, 1.1), defender(-5.2, 34, -2.8, speed=3.0), mud(0, 41, 12, 3), wall(0, 48, 7, 1.1),
           slider(-5, 53, 5, speed=9.0, pause=0.3), slider(5, 57, -5, speed=9.0, pause=0.3), keeper(5.0)]),
    level("w4-6", 3, "La finale", "The final", 86,
          [defender(-5, 11, 5, speed=5.6), defender(5, 15, -5, speed=5.6), mud(-3.5, 21, 5, 4), slider(5, 21, 0, speed=7.0, pause=0.4),
           board(-4.0, 28, 4.0), board(4.0, 28, 4.0), chaser(0, 33, reach=5.0, speed=5.0), hurdle(39), boost(0, 43),
           slider(-5, 50, 5, speed=9.5, pause=0.3), slider(5, 54, -5, speed=9.5, pause=0.3), wall(-3.5, 61, 4), wall(3.5, 61, 4),
           chaser(-3, 67, reach=5.5, speed=5.2), chaser(3, 67, reach=5.5, speed=5.2), defender(-5, 74, 5, speed=6.2), keeper(5.4)]),
]


# ---------------------------------------------------------------- La coupe

# Les postes d'une équipe, du plus avancé au plus reculé (le ballon engage au centre, y = 30).
SPOTS = [(0.0, 37.0), (-4.0, 40.0), (4.0, 40.0), (0.0, 44.0), (-5.0, 47.0), (5.0, 47.0), (-2.2, 50.0), (2.2, 50.0), (-4.8, 53.0), (4.8, 53.0)]


def team(id, fr, en, kit, shorts, players, speed, press, keeper_speed, slide=1, zone=5.0):
    actors = [{"kind": "player", "x": x, "y": y, "speed": speed, "slide": slide} for x, y in SPOTS[:players]]
    actors.append(keeper(keeper_speed))
    return {"id": id, "mode": "match", "fr": fr, "en": en, "kit": kit, "shorts": shorts, "width": 14.0, "length": 60.0, "goal": 3.2,
            "duration": 90.0, "press": press, "zone": zone, "actors": actors}


# Douze adversaires, du club du dimanche aux invaincus. `world` choisit le stade (0 jour, 1 fin d'après-midi, 2 crépuscule, 3 nuit).
CUP = [
    team("c01", "FC Dimanche Matin", "Sunday Morning FC", "F2C230", "2B3A55", 5, 3.4, 1, 2.0, slide=0),
    team("c02", "Les Vétérans du Canal", "Canal Veterans", "3FA7D6", "F4F4F4", 6, 3.7, 1, 2.3),
    team("c03", "AS Rond-Point", "Roundabout United", "F08A24", "20242C", 6, 4.0, 2, 2.6),
    team("c04", "Olympique du Parking", "Car Park Olympic", "8E5BD0", "F4F4F4", 7, 4.3, 2, 2.9),
    team("c05", "Racing des Pelouses", "Lawn Racing Club", "2FB67C", "13402B", 7, 4.6, 2, 3.2),
    team("c06", "Étoile du Kiosque", "Kiosk Star", "E5E7EB", "D13B4F", 8, 4.9, 2, 3.5),
    team("c07", "Sporting Bitume", "Sporting Asphalt", "30343C", "F2C230", 8, 5.2, 2, 3.8),
    team("c08", "Union des Clochers", "Steeple Union", "D8527A", "2A1830", 9, 5.4, 3, 4.1),
    team("c09", "Dynamo Périphérique", "Ring Road Dynamo", "1F6FEB", "0B1F44", 9, 5.7, 3, 4.4),
    team("c10", "Athlétic Grande Roue", "Big Wheel Athletic", "12B5B0", "083B3A", 10, 5.9, 3, 4.7),
    team("c11", "Real Belvédère", "Real Belvedere", "F4F4F4", "C9A227", 10, 6.2, 3, 5.0),
    team("c12", "Les Invaincus", "The Unbeaten", "111318", "E0B43A", 10, 6.5, 3, 5.4, zone=6.0),
]
for k, t in enumerate(CUP):
    t["world"] = k // 3


# ---------------------------------------------------------------- Vérification

def check(lv, label):
    time, lost = sim.play(lv)
    if time is None:
        print(f"ÉCHEC  {label} : le robot n'arrive pas au but ({lost} ballons perdus)")
        return None
    print(f"ok     {label:<8} robot {time:5.1f} s, {lost} ballon(s) perdu(s), longueur {lv['length']:.0f}")
    return time, lost


def main():
    only = sys.argv[1:]
    failed = 0
    for lv in CAREER:
        if only and lv["id"] not in only:
            continue
        result = check(lv, lv["id"])
        if result is None:
            failed += 1
            continue
        lv["gold"] = round(result[0] * 1.6 + 1.5, 1)
        lv["silver"] = round(result[0] * 2.4 + 3.0, 1)
    for t in CUP:
        if only and t["id"] not in only:
            continue
        mine, theirs, dodges, lost = sim.duel(t)
        won = "ok    " if mine > theirs else "ÉCHEC "
        print(f"{won} {t['id']:<8} robot {mine} - {theirs}, {dodges} esquives, {lost} ballons perdus")
        if mine <= theirs:
            failed += 1
    if only:
        return
    if failed:
        print(f"{failed} problème(s) : rien n'est écrit")
        sys.exit(1)
    with open(OUT, "w", encoding="utf-8") as f:
        f.write("{\n\"cup\": [\n" + ",\n".join("  " + json.dumps(t, ensure_ascii=False) for t in CUP) + "\n],\n")
        f.write("\"drills\": [\n" + ",\n".join("  " + json.dumps(lv, ensure_ascii=False) for lv in CAREER) + "\n]\n}\n")
    print("écrit", OUT)


if __name__ == "__main__":
    main()
