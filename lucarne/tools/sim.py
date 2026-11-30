"""LUCARNE : la physique du jeu, en Python, et un robot qui joue.

C'est le même calcul que lucarne/Lucarne/Match.swift, ligne pour ligne : il sert à vérifier que chaque défi
se termine, à fixer les temps des étoiles et à doser les équipes de la coupe (tools/levels.py). Le robot essaie
chaque geste possible quelques instants à l'avance et garde le meilleur.

Deux sortes de terrains :
- un défi (`mode` absent) : un parcours d'obstacles, fini dès que le ballon est dans le but ;
- un match (`mode` = "match") : le ballon seul contre une équipe, pendant `duration` secondes. Le but adverse est en
  haut (y = length), le sien en bas (y = 0). L'équipe marque en renvoyant le ballon dans son propre but.

Repère : x en travers du terrain (0 au milieu), y vers le but adverse (0 derrière le ballon, `length` sur la ligne de but),
h la hauteur du ballon au-dessus de l'herbe.
"""
import math

DT = 1.0 / 60
BALL = 0.45          # rayon du ballon
GRAVITY = 20.0
JUMP = 7.0           # vitesse du saut
TOP = 10.0           # vitesse maximale en roulant (les flèches font aller plus vite)
DRAG = 0.5           # freinage de l'herbe (par seconde)
MUD = 3.6            # freinage de la boue
BRAKE = 1.1          # freinage constant
PUSH_MIN = 3.5       # élan d'un petit glissement du doigt
PUSH_MAX = 7.5       # élan d'un grand glissement
AIR = 0.4            # part de l'élan qui reste quand le ballon est en l'air
REST = 0.22          # temps minimal entre deux glissements du doigt
LOW = 0.5            # au-dessus de cette hauteur, le ballon passe par-dessus ce qui est bas
BOOST = 13.5         # vitesse donnée par une flèche
KICK = 9.0           # force d'un dégagement

TURN = 16.0          # accélération d'un joueur de l'équipe (il lui faut un instant pour changer de direction)
LUNGE = 9.5          # vitesse de départ d'un tacle glissé
NEAR = 1.2           # un tacle qui passe à moins de ça sans toucher : esquive de justesse

# Avant le premier geste, en jeu, après un but (le temps de la célébration), terminé.
READY, PLAY, GOAL, OVER = 0, 1, 2, 3

RADIUS = {"cone": 0.38, "dummy": 0.45, "defender": 0.55, "chaser": 0.55, "slider": 0.6, "keeper": 0.62, "player": 0.55}


class Match:
    __slots__ = ("level", "width", "length", "goal", "t", "clock", "state", "x", "y", "vx", "vy", "h", "vh",
                 "held", "cool", "actors", "st", "kicks", "events", "throws",
                 "duel", "duration", "mine", "theirs", "pause", "dodges", "net", "press", "zone")

    def __init__(self, level):
        self.level = level
        self.width = level["width"]
        self.length = level["length"]
        self.goal = level["goal"]
        self.t = 0.0
        self.clock = 0.0
        self.state = READY
        self.duel = level.get("mode") == "match"
        self.duration = level.get("duration", 0.0)
        self.press = level.get("press", 2)      # combien de joueurs courent après le ballon en même temps
        self.zone = level.get("zone", 5.0)      # un joueur sort aussi quand le ballon passe près de son poste
        self.mine = self.theirs = 0             # le score
        self.pause = 0.0                        # temps avant l'engagement, après un but
        self.dodges = 0
        self.net = 0                            # 1 : ballon dans le but adverse, -1 : dans le sien
        self.x, self.y = level.get("start", [0.0, self.length / 2 if self.duel else 3.0])
        self.vx = self.vy = 0.0
        self.h = self.vh = 0.0
        self.held = -1          # numéro du gardien qui tient le ballon
        self.cool = 0.0         # temps avant le prochain glissement possible
        self.actors = level["actors"]
        # État de chaque acteur : [x, y, délai avant de pouvoir retoucher le ballon, mode, minuteur,
        #                           direction x, direction y, vitesse x, vitesse y, plus petite distance au ballon]
        self.st = []
        for a in self.actors:
            if a["kind"] == "keeper":
                self.st.append([0.0, self.length - 0.9, 0.0, 0, 0.0, 1.0, 0.0, 0.0, 0.0, 9.0])
            else:
                self.st.append([a.get("x", 0.0), a.get("y", 0.0), 0.0, 0, 0.0, 0.0, -1.0, 0.0, 0.0, 9.0])
        self.kicks = 0
        self.throws = 0
        self.events = []

    def clone(self):
        m = Match.__new__(Match)
        m.level = self.level
        m.width, m.length, m.goal = self.width, self.length, self.goal
        m.t, m.clock, m.state = self.t, self.clock, self.state
        m.x, m.y, m.vx, m.vy, m.h, m.vh = self.x, self.y, self.vx, self.vy, self.h, self.vh
        m.held = self.held
        m.cool = self.cool
        m.actors = self.actors
        m.st = [s[:] for s in self.st]
        m.kicks = self.kicks
        m.throws = self.throws
        m.events = []
        m.duel, m.duration, m.press, m.zone = self.duel, self.duration, self.press, self.zone
        m.mine, m.theirs, m.pause, m.dodges, m.net = self.mine, self.theirs, self.pause, self.dodges, self.net
        return m


def ping(a, t):
    """Position d'un acteur qui fait des allers-retours entre (x, y) et (x2, y2), avec une pause à chaque bout."""
    dx, dy = a["x2"] - a["x"], a["y2"] - a["y"]
    dist = math.hypot(dx, dy)
    if dist < 1e-6:
        return a["x"], a["y"], 0.0, 0.0, False
    leg = dist / a["speed"]
    pause = a.get("pause", 0.0)
    cycle = 2 * (leg + pause)
    u = (t + a.get("phase", 0.0) * cycle) % cycle
    if u < leg:
        k, way, moving = u / leg, 1.0, True
    elif u < leg + pause:
        k, way, moving = 1.0, 1.0, False
    elif u < 2 * leg + pause:
        k, way, moving = 1.0 - (u - leg - pause) / leg, -1.0, True
    else:
        k, way, moving = 0.0, -1.0, False
    return a["x"] + dx * k, a["y"] + dy * k, way * dx / dist, way * dy / dist, moving


def inside(a, x, y):
    return abs(x - a["x"]) <= a["w"] / 2 and abs(y - a["y"]) <= a["h"] / 2


def step(m, action=None):
    """Avance d'un soixantième de seconde. `action` : None, ("jump",) ou ("swipe", dx, dy, force de 0 à 1)."""
    ev = m.events
    m.t += DT
    if action is not None and m.state == READY:
        m.state = PLAY
    if m.state == GOAL:
        m.pause -= DT
        if m.pause <= 0:
            kickoff(m)
    if m.state == PLAY:
        m.clock += DT
        if m.duel and m.clock >= m.duration:
            m.state = OVER
            ev.append("whistle")
    live = m.state <= PLAY

    # Le geste du joueur
    if m.cool > 0:
        m.cool -= DT
    if action is not None and m.state == PLAY and m.held < 0:
        if action[0] == "jump":
            if m.h <= 0.02:
                m.vh = JUMP
                ev.append("jump")
        elif m.cool <= 0:
            gain = 1.0 if m.h <= 0.02 else AIR
            push = (PUSH_MIN + (PUSH_MAX - PUSH_MIN) * action[3]) * gain
            before = math.hypot(m.vx, m.vy)
            m.vx += action[1] * push
            m.vy += action[2] * push
            # Le doigt ne fait pas dépasser la vitesse maximale (mais ne freine pas un ballon lancé par une flèche).
            after = math.hypot(m.vx, m.vy)
            limit = max(TOP, before)
            if after > limit:
                m.vx *= limit / after
                m.vy *= limit / after
            m.cool = REST
            ev.append("swipe")

    ground = m.h <= 0.02 and m.vh <= 0
    if m.held < 0:
        # La hauteur
        if not ground:
            m.vh -= GRAVITY * DT
            m.h += m.vh * DT
            if m.h <= 0:
                m.h = 0.0
                if m.vh < -5:
                    m.vh = -m.vh * 0.3
                    ev.append("land")
                else:
                    m.vh = 0.0
        # L'herbe, la boue, les flèches
        if ground:
            drag = DRAG
            for a in m.actors:
                k = a["kind"]
                if k == "mud" and inside(a, m.x, m.y):
                    drag = MUD
                elif k == "boost" and inside(a, m.x, m.y):
                    along = m.vx * a["dx"] + m.vy * a["dy"]
                    if along < BOOST:
                        gain = min(BOOST - along, 60 * DT)
                        m.vx += a["dx"] * gain
                        m.vy += a["dy"] * gain
                        if along < BOOST - 4:
                            ev.append("boost")
            speed = math.hypot(m.vx, m.vy)
            if speed > 0:
                slower = max(0.0, speed * math.exp(-drag * DT) - BRAKE * DT)
                m.vx *= slower / speed
                m.vy *= slower / speed
        m.x += m.vx * DT
        m.y += m.vy * DT

    # Les acteurs
    chasing = pressers(m) if m.duel else ()
    for i, a in enumerate(m.actors):
        k = a["kind"]
        s = m.st[i]
        if s[2] > 0:
            s[2] -= DT
        if k == "player":
            player(m, i, a, s, live, chasing)
            continue
        if k == "defender" or k == "slider":
            s[0], s[1], fx, fy, moving = ping(a, m.t)
            s[3] = 1 if moving else 0
            if m.held < 0 and live and s[2] <= 0 and (k == "defender" or m.h < LOW):
                dx, dy = m.x - s[0], m.y - s[1]
                reach = RADIUS[k] + BALL
                if dx * dx + dy * dy < reach * reach:
                    if k == "defender":
                        clear(m, dx, dy)
                    else:
                        # Le tacle emporte le ballon dans le sens de la glissade.
                        m.vx = fx * 7.5
                        m.vy = fy * 7.5 - 3.0
                        m.vh = 4.0
                        m.h = max(m.h, 0.03)
                        m.kicks += 1
                        ev.append("tackle")
                    s[2] = 0.9
        elif k == "chaser":
            hx, hy = a["x"], a["y"]
            tx, ty = hx, hy
            if s[2] <= 0 and live and math.hypot(m.x - hx, m.y - hy) < a["reach"]:
                tx, ty = m.x, m.y
            dx, dy = tx - s[0], ty - s[1]
            dist = math.hypot(dx, dy)
            s[3] = 0
            if dist > 0.05 and s[2] <= 0.4:
                move = min(dist, a["speed"] * DT)
                s[0] += dx / dist * move
                s[1] += dy / dist * move
                s[3] = 1
            if m.held < 0 and live and s[2] <= 0:
                dx, dy = m.x - s[0], m.y - s[1]
                reach = RADIUS[k] + BALL
                if dx * dx + dy * dy < reach * reach:
                    clear(m, dx, dy)
                    s[2] = 1.3
        elif k == "keeper":
            keeper(m, i, a, s)
        elif k == "cone" or k == "dummy":
            if m.held < 0 and (k == "dummy" or m.h < LOW):
                bounce(m, a["x"], a["y"], RADIUS[k], 0.55)
        elif k == "board" or k == "hurdle":
            if m.held < 0 and (k == "board" or m.h < LOW):
                box(m, a)

    # Les bords du terrain et les buts
    if m.held < 0:
        half = m.width / 2 - BALL
        if m.net != 0:
            # Le ballon finit sa course dans le filet.
            m.vx *= 0.9
            m.vy *= 0.9
            side = m.goal - BALL
            m.x = max(-side, min(side, m.x))
            if m.net > 0:
                m.y = min(m.y, m.length + 2.0)
            else:
                m.y = max(m.y, -2.0)
            return
        if m.x < -half:
            m.x = -half
            if m.vx < 0:
                if m.vx < -3:
                    ev.append("bump")
                m.vx = -m.vx * 0.55
        elif m.x > half:
            m.x = half
            if m.vx > 0:
                if m.vx > 3:
                    ev.append("bump")
                m.vx = -m.vx * 0.55
        # Le but adverse, en haut
        for px in (-m.goal, m.goal):
            if bounce(m, px, m.length, 0.16, 0.7):
                ev.append("post")
        if m.y > m.length - BALL and (abs(m.x) > m.goal or not live):
            m.y = m.length - BALL
            if m.vy > 0:
                if m.vy > 3:
                    ev.append("bump")
                m.vy = -m.vy * 0.55
        if live and m.y > m.length + BALL * 0.6 and abs(m.x) < m.goal:
            m.net = 1
            m.mine += 1
            ev.append("goal")
            if m.duel:
                m.state = GOAL
                m.pause = 2.2
            else:
                m.state = OVER
        # Son propre but, en bas (en match seulement)
        if m.duel:
            for px in (-m.goal, m.goal):
                if bounce(m, px, 0.0, 0.16, 0.7):
                    ev.append("post")
        if m.y < BALL and (not m.duel or abs(m.x) > m.goal or not live):
            m.y = BALL
            if m.vy < 0:
                if m.vy < -3:
                    ev.append("bump")
                m.vy = -m.vy * 0.55
        if m.duel and live and m.y < -BALL * 0.6 and abs(m.x) < m.goal:
            m.net = -1
            m.theirs += 1
            m.state = GOAL
            m.pause = 2.2
            ev.append("conceded")


def kickoff(m):
    """L'engagement : le ballon au centre, chacun à son poste."""
    m.state = PLAY
    m.net = 0
    m.x, m.y = 0.0, m.length / 2
    m.vx = m.vy = m.h = m.vh = 0.0
    m.held = -1
    for i, a in enumerate(m.actors):
        s = m.st[i]
        if a["kind"] == "keeper":
            s[0], s[2], s[3], s[4] = 0.0, 0.0, 0, 0.0
        else:
            s[0], s[1], s[2], s[3], s[4] = a.get("x", 0.0), a.get("y", 0.0), 0.8, 0, 0.0
            s[5], s[6], s[7], s[8], s[9] = 0.0, -1.0, 0.0, 0.0, 9.0
    m.events.append("kickoff")


def pressers(m):
    """Les joueurs debout les plus proches du ballon : ce sont eux qui lui courent après, les autres gardent leur poste."""
    near = []
    for i, a in enumerate(m.actors):
        if a["kind"] == "player" and m.st[i][3] == 0:
            s = m.st[i]
            near.append(((m.x - s[0]) ** 2 + (m.y - s[1]) ** 2, i))
    near.sort()
    return tuple(i for _, i in near[:m.press])


def player(m, i, a, s, live, chasing):
    """Un joueur de l'équipe adverse. Modes : 0 debout, 1 en plein tacle glissé, 2 à terre."""
    dx, dy = m.x - s[0], m.y - s[1]
    dist = math.hypot(dx, dy)
    if s[3] == 1:
        # Le tacle : il glisse tout droit en ralentissant. Bas, donc sautable.
        slow = math.exp(-2.4 * DT)
        s[7] *= slow
        s[8] *= slow
        s[0] += s[7] * DT
        s[1] += s[8] * DT
        s[4] -= DT
        if dist < s[9]:
            s[9] = dist
        if live and m.held < 0 and s[2] <= 0 and m.h < LOW and dist < RADIUS["player"] + BALL + 0.1:
            # Il emporte le ballon dans le sens de la glissade, et vers le but du joueur.
            m.vx = s[5] * 6.0
            m.vy = s[6] * 6.0 - 4.5
            m.vh = 4.0
            m.h = max(m.h, 0.03)
            m.kicks += 1
            s[2] = 1.0
            s[9] = -1.0
            m.events.append("tackle")
        if s[4] <= 0:
            if live and 0 <= s[9] < NEAR:
                m.dodges += 1
                m.events.append("dodge")
            s[3] = 2
            s[4] = 0.9
            s[7] = s[8] = 0.0
        return
    if s[3] == 2:
        s[4] -= DT
        if s[4] <= 0:
            s[3] = 0
            s[2] = max(s[2], 0.25)
        return
    # Debout : il presse le ballon ou revient à son poste (qui suit un peu le ballon).
    hx = a["x"] + m.x * 0.2
    hy = a["y"] + (m.y - m.length / 2) * 0.35
    hy = max(7.0, min(m.length - 5.0, hy))
    wants = live and s[2] <= 0.4 and (i in chasing or math.hypot(m.x - hx, m.y - hy) < m.zone)
    pace = a["speed"]
    if wants:
        tx, ty = m.x + m.vx * 0.25, m.y + m.vy * 0.25
        if chasing and i == chasing[-1] and len(chasing) > 1:
            # Le dernier des presseurs coupe la route vers l'arrière au lieu de courir dans le dos du ballon.
            ty -= 2.5
    else:
        tx, ty = hx, hy
        pace *= 0.7
    gx, gy = tx - s[0], ty - s[1]
    gap = math.hypot(gx, gy)
    if gap > 0.15:
        wx, wy = gx / gap * pace, gy / gap * pace
    else:
        wx = wy = 0.0
    ax, ay = wx - s[7], wy - s[8]
    need = math.hypot(ax, ay)
    most = TURN * DT
    if need > most:
        ax *= most / need
        ay *= most / need
    s[7] += ax
    s[8] += ay
    s[0] += s[7] * DT
    s[1] += s[8] * DT
    run = math.hypot(s[7], s[8])
    if run > 0.3:
        s[5], s[6] = s[7] / run, s[8] / run
    if not live or m.held >= 0 or s[2] > 0:
        return
    dx, dy = m.x - s[0], m.y - s[1]
    dist = math.hypot(dx, dy)
    if dist < RADIUS["player"] + BALL and m.h < 1.5:
        shoot(m, dx)
        s[2] = 1.1
        return
    # Le tacle glissé : à bonne distance, ballon au sol, il se jette vers l'endroit où le ballon sera.
    if wants and a.get("slide", 0) > 0 and m.h < 0.3 and 1.5 < dist < 3.1:
        px, py = m.x + m.vx * 0.22 - s[0], m.y + m.vy * 0.22 - s[1]
        far = math.hypot(px, py) or 1.0
        s[5], s[6] = px / far, py / far
        s[7], s[8] = s[5] * LUNGE, s[6] * LUNGE
        s[3] = 1
        s[4] = 0.5
        s[9] = dist
        s[2] = 0.0
        m.events.append("slide")


def shoot(m, dx):
    """Un joueur adverse frappe le ballon vers le but du joueur, en cloche."""
    aim = max(-(m.goal - 1.0), min(m.goal - 1.0, m.x * 0.4 + dx))
    gx, gy = aim - m.x, -m.y
    far = math.hypot(gx, gy) or 1.0
    m.vx = gx / far * KICK
    m.vy = gy / far * KICK
    m.vh = 5.5
    m.h = max(m.h, 0.03)
    m.kicks += 1
    m.events.append("kick")


def clear(m, dx, dy):
    """Un joueur dégage le ballon : loin du but, en cloche."""
    dy -= 1.3
    dist = math.hypot(dx, dy) or 1.0
    m.vx = dx / dist * KICK
    m.vy = min(-4.0, dy / dist * KICK)
    m.vh = 5.5
    m.h = max(m.h, 0.03)
    m.kicks += 1
    m.events.append("kick")


def bounce(m, cx, cy, radius, spring):
    """Le ballon rebondit sur un rond immobile."""
    dx, dy = m.x - cx, m.y - cy
    reach = radius + BALL
    d2 = dx * dx + dy * dy
    if d2 >= reach * reach or d2 < 1e-9:
        return False
    dist = math.sqrt(d2)
    nx, ny = dx / dist, dy / dist
    m.x = cx + nx * reach
    m.y = cy + ny * reach
    into = m.vx * nx + m.vy * ny
    if into < 0:
        m.vx -= (1 + spring) * into * nx
        m.vy -= (1 + spring) * into * ny
        if into < -3:
            m.events.append("bump")
        return into < -1.5
    return False


def box(m, a):
    """Le ballon rebondit sur un rectangle immobile (panneau, haie)."""
    hw, hh = a["w"] / 2, a["h"] / 2
    px = max(a["x"] - hw, min(a["x"] + hw, m.x))
    py = max(a["y"] - hh, min(a["y"] + hh, m.y))
    dx, dy = m.x - px, m.y - py
    d2 = dx * dx + dy * dy
    if d2 >= BALL * BALL:
        return
    if d2 < 1e-9:
        # Le centre est dans le rectangle : on ressort par le côté le plus proche.
        left, right = m.x - (a["x"] - hw), (a["x"] + hw) - m.x
        down, up = m.y - (a["y"] - hh), (a["y"] + hh) - m.y
        least = min(left, right, down, up)
        if least == down:
            nx, ny, dist = 0.0, -1.0, -down
        elif least == up:
            nx, ny, dist = 0.0, 1.0, -up
        elif least == left:
            nx, ny, dist = -1.0, 0.0, -left
        else:
            nx, ny, dist = 1.0, 0.0, -right
    else:
        dist = math.sqrt(d2)
        nx, ny = dx / dist, dy / dist
    m.x += nx * (BALL - dist)
    m.y += ny * (BALL - dist)
    into = m.vx * nx + m.vy * ny
    if into < 0:
        m.vx -= 1.55 * into * nx
        m.vy -= 1.55 * into * ny
        if into < -3:
            m.events.append("bump")


def keeper(m, i, a, s):
    """Le gardien : il suit le ballon sur sa ligne, plonge, attrape et relance.
    Modes : 0 debout, 1 en plein plongeon, 2 à terre, 3 ballon en main."""
    line = m.length - 0.9
    span = m.goal - 0.5
    s[1] = line
    mode = s[3]
    if mode == 3:
        m.x, m.y, m.h = s[0], line - 0.5, 0.9
        m.vx = m.vy = m.vh = 0.0
        s[4] -= DT
        if s[4] <= 0:
            # La relance : loin devant, d'un côté puis de l'autre.
            side = 1.0 if m.throws % 2 == 0 else -1.0
            m.throws += 1
            m.held = -1
            m.vx = side * 3.0
            m.vy = -10.5
            m.vh = 6.5
            s[3] = 0
            s[2] = 1.2
            m.events.append("throw")
        return
    if mode == 1:
        s[0] = max(-span, min(span, s[0] + s[5] * a["speed"] * 2.2 * DT))
        s[4] -= DT
        if s[4] <= 0:
            s[3] = 2
            s[4] = 1.0
    elif mode == 2:
        s[4] -= DT
        if s[4] <= 0:
            s[3] = 0
    else:
        near = m.state <= PLAY and m.y > m.length - 16
        aim = max(-span, min(span, m.x + m.vx * 0.25)) if near else 0.0
        gap = aim - s[0]
        move = min(abs(gap), a["speed"] * DT)
        if abs(gap) > 0.02:
            s[0] += math.copysign(move, gap)
        # Le plongeon : le ballon arrive vite et il est trop loin pour être rejoint en marchant.
        if near and s[2] <= 0 and m.vy > 3 and line - m.y < 3.5 and m.y < line:
            landing = m.x + m.vx * (line - m.y) / m.vy
            if abs(landing - s[0]) > 0.9 and abs(landing) < m.goal + 0.5:
                s[3] = 1
                s[4] = 0.28
                s[5] = 1.0 if landing > s[0] else -1.0
                m.events.append("dive")
    # L'arrêt : debout il attrape à toute hauteur, à terre seulement les ballons au sol.
    if m.held < 0 and m.state <= PLAY and s[2] <= 0 and (s[3] != 2 or m.h < LOW):
        dx, dy = m.x - s[0], m.y - line
        reach = RADIUS["keeper"] + BALL + (0.25 if s[3] == 1 else 0.0)
        if dx * dx + dy * dy < reach * reach:
            m.held = i
            s[3] = 3
            s[4] = 0.55
            m.kicks += 1
            m.events.append("catch")


# ---------------------------------------------------------------- Le robot
#
# Un plan, c'est une courte suite de gestes datés : ((image, geste), ...). Le robot essaie chaque plan sur une copie
# de la partie, regarde où en est le ballon un peu plus tard, et joue le meilleur.

DIRS = [(math.sin(k * math.pi / 8), math.cos(k * math.pi / 8)) for k in range(16)]
AHEAD = [DIRS[k] for k in (0, 1, 15, 2, 14)]
PLANS = [(), ((0, ("jump",)),)]
PLANS += [((0, ("swipe", dx, dy, f)),) for dx, dy in DIRS for f in (0.25, 1.0)]
# Un élan puis un saut : pour les haies, les tacles et le gardien à terre.
PLANS += [((0, ("swipe", dx, dy, 1.0)), (wait, ("jump",))) for dx, dy in AHEAD for wait in (6, 16, 28)]
# Quand le ballon n'avance plus : un coup de côté puis un coup vers l'avant, pour contourner.
DETOURS = [((0, ("swipe", dx, dy, 1.0)), (wait, ("swipe", ax, ay, 1.0)))
           for dx, dy in DIRS for ax, ay in AHEAD[:3] for wait in (20, 40)]
HORIZON = 100        # images regardées à l'avance
EVERY = 15           # une décision tous les quarts de seconde


def worth(m, plan, horizon=HORIZON):
    """Ce que vaut un plan : on le joue, on laisse rouler, on regarde où en est le ballon."""
    trial = m.clone()
    before = trial.kicks
    due = dict(plan)
    for i in range(horizon):
        step(trial, due.get(i))
        if trial.net > 0:
            return 2000.0 - i
        if trial.net < 0:
            return -2000.0 + i
    score = trial.y + 0.2 * max(-6.0, min(10.0, trial.vy))
    score -= 30.0 * (trial.kicks - before)
    if trial.held >= 0:
        score -= 30.0
    if trial.y > trial.length - 14:
        # Près du but : viser l'intérieur des poteaux.
        score -= 0.6 * max(0.0, abs(trial.x) - (trial.goal - 1.0))
    return score


def choose(m, stuck, horizon=HORIZON):
    """Le meilleur plan du moment."""
    best, value = (), -1e9
    for plan in PLANS:
        v = worth(m, plan, horizon)
        # À valeur égale, ne rien faire : le robot ne gesticule pas.
        if not plan:
            v += 0.15
        if v > value:
            best, value = plan, v
    if stuck:
        for plan in DETOURS:
            v = worth(m, plan, 150) - 1.0
            if v > value:
                best, value = plan, v
    return best


def play(level, limit=120.0, record=False):
    """Fait jouer le robot. Rend (temps, nombre de ballons perdus) ou (None, ...) s'il n'y arrive pas."""
    m = Match(level)
    frame = 0
    trace = []
    best_y, since = m.y, 0
    queue = {}
    while m.t < limit:
        if frame % EVERY == 0 and m.held < 0 and not queue:
            if m.y > best_y + 0.5:
                best_y, since = m.y, frame
            plan = choose(m, frame - since > 75)
            queue = {frame + wait: action for wait, action in plan}
        action = queue.pop(frame, None)
        if m.state == READY and action is None and not queue:
            action = ("swipe", 0.0, 1.0, 0.6)
        m.events = []
        step(m, action)
        if record:
            trace.append((m.x, m.y, m.h, action))
        frame += 1
        if m.state == OVER:
            return (m.clock, m.kicks, trace) if record else (m.clock, m.kicks)
    return (None, m.kicks, trace) if record else (None, m.kicks)


def duel(level, record=False):
    """Fait jouer un match entier au robot. Rend (buts marqués, buts encaissés, esquives, ballons perdus)."""
    m = Match(level)
    frame = 0
    trace = []
    queue = {}
    since, best_y = 0, m.y
    while m.state != OVER:
        if m.state == GOAL:
            queue = {}
            best_y, since = m.length / 2, frame
        elif frame % EVERY == 0 and m.held < 0 and not queue:
            if m.y > best_y + 0.5:
                best_y, since = m.y, frame
            plan = choose(m, frame - since > 90, 70)
            queue = {frame + wait: action for wait, action in plan}
        action = queue.pop(frame, None)
        if m.state == READY and action is None and not queue:
            action = ("swipe", 0.0, 1.0, 0.6)
        m.events = []
        step(m, action)
        if record:
            trace.append((m.x, m.y, m.h, [(s[0], s[1], s[3]) for s in m.st]))
        frame += 1
    out = (m.mine, m.theirs, m.dodges, m.kicks)
    return out + (trace,) if record else out
