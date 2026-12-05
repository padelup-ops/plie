"""LUCARNE : la physique du jeu, en Python, et un robot qui joue.

C'est le même calcul que lucarne/Lucarne/Match.swift, ligne pour ligne : il sert à doser la difficulté
(combien de buts le robot marque avant que le ballon sorte, combien de temps dure une partie).

python3 lucarne/tools/sim.py               -> quelques parties du robot, au football
python3 lucarne/tools/sim.py 240 basket    -> les mêmes au basket (240 secondes au plus)
python3 lucarne/tools/sim.py 240 match     -> des matchs entiers contre chaque équipe, de la plus faible à la plus forte

La règle : on est le ballon. On marque autant de buts que possible ; à chaque but, l'équipe d'en face se renforce.
Les joueurs dégagent le ballon vers la touche. La partie s'arrête quand le ballon sort du terrain.
Quand le ballon entre dans la surface, le jeu se fige : on arme sa frappe (une direction, une force) et on tire.
Plus la frappe est forte, plus elle part vite et haut ; trop forte, elle passe au-dessus de la barre.

Repère : x en travers du terrain (0 au milieu), y vers le but (0 derrière soi, LENGTH sur la ligne de but),
h la hauteur du ballon au-dessus de l'herbe.
"""
import math

DT = 1.0 / 60
WIDTH, LENGTH, GOAL = 40.0, 72.0, 3.6
BALL = 0.45          # rayon du ballon
GRAVITY = 20.0
PATIENCE = 0.35      # combien de temps un saut demandé en l'air attend la retombée
JUMP = 13.0          # vitesse du saut
TOP = 20.0           # vitesse maximale en roulant
DRAG = 0.55          # freinage de l'herbe (par seconde)
BRAKE = 1.2          # freinage constant
PUSH_MIN = 15.0      # élan d'un petit coup de doigt : il lance déjà franchement le ballon
PUSH_MAX = 20.0      # élan d'un coup de doigt vif
AIR = 0.4            # part de l'élan qui reste quand le ballon est en l'air
REST = 0.1           # temps minimal entre deux coups de doigt
LOW = 0.5            # au-dessus de cette hauteur, le ballon passe par-dessus un joueur à terre
KICK = 12.0          # force minimale d'un dégagement (il est plus fort quand la touche est loin)
TURN = 38.0          # accélération d'un joueur (il lui faut un instant pour changer de direction)
LUNGE = 19.0         # vitesse de départ d'un tacle glissé
NEAR = 1.2           # un tacle qui passe à moins de ça sans toucher : esquive
BODY = 0.55          # rayon d'un joueur
HEAD = 2.4           # un joueur debout touche le ballon jusqu'à cette hauteur : au sommet d'un grand saut, on lui passe au-dessus
KEEPER = 0.62        # rayon du gardien
BAR = 2.3            # au-dessus de cette hauteur, le ballon passe au-dessus de la barre
BOX_HALF = GOAL + 4.5  # la surface de réparation : sa demi-largeur et sa profondeur
BOX_DEEP = 9.5

# Le basket : le panier (la distance de l'anneau à la ligne de fond, sa hauteur, le rayon qui compte), la planche,
# la ligne à trois points, puis la salle (les panneaux derrière chaque ligne, leur hauteur, la profondeur des gradins,
# et la vitesse à laquelle un ballon traverse le mur du fond).
HOOP_Y = LENGTH - 1.7
HOOP_HIGH = 3.05
RING = 0.95
BOARD_Y = LENGTH - 0.75
BOARD_HALF, BOARD_LOW, BOARD_TOP = 1.9, 2.7, 4.8
ARC = 13.0
BOARDS = 3.0
BOARD_HIGH = 1.8
RISE = 0.7
TERRACES = 9.0
SMASH = 17.0

# Avant le premier geste, en jeu, après un but (le temps de la célébration), terminé (le ballon est sorti),
# figé dans la surface le temps d'armer la frappe.
READY, PLAY, GOAL_PAUSE, OVER, AIM = 0, 1, 2, 3, 4

# Les postes de l'équipe, du plus avancé au plus reculé (le ballon engage au centre).
SPOTS = [(0.0, 43.0), (-10.0, 45.0), (10.0, 45.0), (0.0, 50.0), (-14.0, 52.0), (14.0, 52.0), (-5.5, 56.0), (5.5, 56.0), (-12.0, 60.0), (12.0, 60.0)]
KEEPER_AT = len(SPOTS)   # le gardien est le dernier acteur
# Le caractère de chaque joueur de champ, pour que l'équipe ne bouge pas comme un seul homme : son allure (autour de 1),
# de combien son poste suit le ballon en travers et en long, la vivacité avec laquelle il le suit, l'avance qu'il prend
# en pressant (autour de 1), le rayon et le rythme de ses petits pas sur place, leur décalage, et le côté par lequel il
# arrive sur le ballon. Les moyennes sont celles de l'équipe d'avant.
QUIRKS = [(1.0, 0.12, 0.52, 3.45, 0.95, 1.58, 1.86, 0.38, -0.93),
          (0.97, 0.13, 0.23, 2.68, 0.88, 0.72, 1.25, 4.41, -1.07),
          (1.07, 0.2, 0.49, 3.19, 1.12, 1.02, 1.66, 4.06, -1.23),
          (0.95, 0.29, 0.3, 1.78, 1.07, 1.36, 1.55, 6.24, 0.75),
          (1.05, 0.13, 0.26, 1.77, 0.85, 0.75, 1.54, 5.16, -1.04),
          (1.01, 0.16, 0.25, 2.2, 1.01, 1.09, 1.4, 1.79, -0.71),
          (0.95, 0.24, 0.31, 3.57, 0.99, 0.64, 1.82, 2.42, -0.31),
          (1.04, 0.31, 0.47, 2.84, 1.16, 1.27, 1.94, 4.2, 1.04),
          (0.94, 0.23, 0.27, 2.51, 1.09, 1.36, 1.42, 0.14, -1.17),
          (1.02, 0.19, 0.4, 3.3, 0.87, 1.17, 1.63, 2.9, -0.14)]

# Les défis : les deux premiers niveaux n'en ont pas, ensuite chaque niveau a le sien, et à partir du dixième, deux
# à la fois. Le mur (cinq joueurs en ligne), le vent de travers, la pluie (tout glisse), le colosse, le brouillard
# (qui ne change rien au calcul), la gravité de la Lune, les bourrasques (un vent qui tourne).
WALL, WIND, RAIN, GIANT, FOG, MOON, GALE = (1 << k for k in range(7))
WALL_BACK = 16.0
GIANT_AT, GIANT_BODY, GIANT_HEAD, GIANT_PACE = 3, 1.0, 3.6, 0.85
BREEZE, GUST, WIND_LOW = 5.0, 8.0, 0.4
WET_DRAG, WET_BRAKE, WET_GRIP, WET_KEEP, WET_TURN = 0.2, 0.5, 12.0, 0.5, 24.0
MOON_GRAVITY, MOON_JUMP = 11.0, 10.5


TWISTS = True   # (pour comparer : la même partie sans aucun défi)


def twist(k):
    """Les défis du niveau k + 1, un bit par défi."""
    if k < 2 or not TWISTS:
        return 0
    first = 1 << ((k - 2) % 7)
    return first if k < 9 else first | 1 << ((k + 1) % 7)


def spot(i, wall):
    """Le poste du joueur i. Quand l'équipe fait le mur, les cinq premiers se mettent en ligne en travers du terrain."""
    return ((i - 2) * 6.0, LENGTH - WALL_BACK) if wall and i < 5 else SPOTS[i]


def wind(m, tw):
    """Le vent du niveau : l'accélération de côté qu'il donne au ballon en l'air."""
    if tw & GALE:
        return GUST * math.sin(m.t * 0.8)
    if tw & WIND:
        return BREEZE if m.goals % 2 == 0 else -BREEZE
    return 0.0


# Le match (deux équipes, un chrono) : on est toujours le ballon, mais on a des coéquipiers, et un but à défendre.
# L'équipe d'en face joue à dix, dont deux attaquants qui attendent dans notre camp. Elle ne dégage plus en touche :
# celui qui touche le ballon l'envoie vers notre but (un long ballon), et de près il frappe, du côté que notre gardien
# laisse ouvert. Pendant ce vol le ballon est sonné, mais pas tout à fait : il répond encore un peu au doigt
# (VS_GRIP), de quoi se dévier d'un attaquant ou du cadre. Nos coéquipiers nous relaient vers l'avant (une passe) ;
# notre gardien arrête et relance loin. Une sortie n'arrête plus la partie : c'est une remise en jeu.
# Leur gardien est plus fort qu'en solo : il plonge au bon moment et couvre son but ; on le bat de côté, quand il a
# suivi le ballon vers un poteau, ou en pleine lucarne (au-dessus de VS_DIVE, sous la barre).
# Le match dure FULL secondes de jeu.
FULL = 60.0
# Sept joueurs de champ et un gardien de chaque côté.
VS_PLAYERS = 7
# Ceux d'en face : deux attaquants dans notre camp, trois milieux, deux défenseurs (les trois derniers postes ne
# servent pas).
VS_SPOTS = [(-6.0, 17.0), (6.0, 20.0), (0.0, 40.0), (-12.0, 44.0), (12.0, 44.0), (-6.0, 57.0), (6.0, 57.0),
            (-13.0, 58.0), (13.0, 58.0), (0.0, 60.0)]
# Les nôtres : deux défenseurs (chacun marque l'attaquant d'en face de même numéro), trois milieux, deux attaquants.
MATE_SPOTS = [(-6.0, 11.0), (6.0, 13.0), (0.0, 30.0), (-12.0, 36.0), (12.0, 36.0), (-7.0, 54.0), (7.0, 58.0)]
GUARD_AT = len(MATE_SPOTS)   # notre gardien est le dernier des nôtres
MARK = 2.2           # un défenseur se tient à cette distance de son attaquant, du côté du ballon
FETCH = 2            # combien des nôtres courent sur un ballon perdu (les plus proches de là où il va)
BLOCK_NEAR = 11.0    # l'écran : un coéquipier va au contact d'un adversaire debout à moins de ça du ballon,
BLOCK_REACH = 9.0    # et à moins de ça de lui ; touché, l'adversaire reste à terre BLOCK_DOWN seconde,
BLOCK_DOWN = 1.3
BLOCK_REST = 6.0     # et le coéquipier ne refait pas d'écran avant ça (plus ce qu'ajoute chaque rang)
BLOCK_REST_MORE = 0.4
RELAY = 1.5          # après une passe, les nôtres laissent filer le ballon pendant ce temps (pas de passes en chaîne)
MATE_PACE = 13.0     # l'allure d'un coéquipier
GUARD_PACE = 7.0     # l'allure de notre gardien sur sa ligne
GUARD_DIVE = 5.2    # la vitesse de son plongeon contre la plus faible équipe, ce qu'il perd à chaque rang, son minimum
GUARD_LESS = 0.3
GUARD_LEAST = 2.5
GUARD_HIGH = 2.0     # il arrête en plongeant jusqu'à cette hauteur
FRONT = 34.0         # leurs deux attaquants ne pressent le ballon qu'en deçà de cette ligne : au-delà, ils attendent
LONG_DAZE = 0.2      # un long ballon reste sonné ce temps-là après être retombé, plus ce qu'ajoute chaque rang
LONG_DAZE_MORE = 0.06
SHOOT_MORE = 0.5     # chaque rang frappe d'un peu plus loin
STRIKE_TOP = 2.2     # une frappe adverse ne vise jamais plus haut (la barre est à 2,3)
GUARD_READY = 0.5    # après sa relance, il peut de nouveau arrêter au bout de ce temps
GUARD_CLEAR = 1.4    # et ceux d'en face ne touchent pas le ballon pendant celui-là
GUARD_SEES = 0.45    # il part quand le ballon est à ce temps de sa ligne (contre la plus faible équipe), ce qu'il perd
GUARD_SEES_LESS = 0.0   # à chaque rang, son minimum
GUARD_SEES_LEAST = 0.3
STRIKE = 19.0        # la vitesse d'une frappe adverse contre la plus faible équipe, ce qu'ajoute chaque rang, son maximum
STRIKE_MORE = 0.7
STRIKE_MOST = 27.0
STRIKE_INS = (1.8, 0.6, 1.2, 0.3)   # une frappe vise à tant du poteau, à l'intérieur : d'une fois à l'autre, plus ou moins près
STRIKE_HIGH = 0.05   # ce que chaque rang ajoute à la hauteur de ses frappes (les plus hautes passent au-dessus du plongeon)
SHOOT_FROM = 26.0    # à moins de ça de notre but, un adversaire frappe au lieu d'allonger
VS_GRIP = 0.2        # la part de contrôle qui reste au ballon sonné, en match
VS_BASE = 3.0        # en match, l'équipe de rang r court et presse comme celle du niveau VS_BASE + r × VS_SLOPE du solo
VS_SLOPE = 0.4
VS_DIVE = 1.9        # leur gardien arrête en plongeant jusqu'à cette hauteur
VS_KEEPER = 5.0      # son allure sur sa ligne contre la plus faible équipe, et ce qu'ajoute chaque rang
VS_KEEPER_MORE = 0.3
VS_LEAP = 6.5        # la vitesse de son plongeon, de même (jusqu'à VS_LEAP_MOST)
VS_LEAP_MORE = 0.45
VS_LEAP_MOST = 11.5
LONG_AT = 18.0       # un long ballon retombe à cette distance de notre but, en LONG_TIME seconde, et s'y écrase
LONG_TIME = 0.8      # (il ne garde que LONG_KEEP de sa vitesse)
LONG_KEEP = 0.35
VS_FIRE = 0.5        # en match, la jauge de feu monte moins vite (une frappe de feu y vaut presque un but)


# Les gestes et ce qu'ils rapportent (en points).
POINTS = {"pass": 150, "goal": 1000, "corner": 600, "rocket": 400, "volley": 500, "flash": 500, "post": 700, "fire": 800, "curl": 600,
          "dodge": 150, "leap": 250, "feint": 100, "save": 200,
          "three": 600, "dunk": 700}
# La jauge de feu : le temps de jeu pour la remplir, ce qu'ajoute chaque geste réussi, la puissance qu'elle donne
# à une frappe quand elle n'est pas pleine, et celle d'une frappe de feu (jauge pleine).
# (L'effet donné à une frappe en vol n'est pas recopié ici : le robot ne s'en sert pas.)
FILL = 28.0
SPARK = 0.04
BOOST = 0.2
INFERNO = 1.8


def wave(k):
    """Le niveau k + 1 (k buts déjà marqués) : (joueurs, vitesse, presseurs, vitesse du gardien, tacles glissés,
    rayon de sortie d'un joueur, portée d'un tacle, avance prise sur le ballon, temps passé à terre après un tacle).
    Le premier niveau laisse apprendre. Ensuite ça devient vraiment dur, et vite : l'équipe est au complet dès le
    cinquième niveau, presse à trois d'entrée puis à six, anticipe, tacle de loin, se relève vite, et vers le huitième
    niveau elle court aussi vite que le ballon."""
    pace = 11.0 + 1.25 * k if k <= 8 else min(25.0, 21.0 + 0.4 * (k - 8))
    return (min(10, 6 + k), pace, min(6, 2 + (k + 2) // 2), min(16.0, 5.5 + 0.9 * k), k >= 1,
            min(16.0, 9.0 + 0.8 * k), min(8.0, 4.6 + 0.4 * k), min(0.6, 0.34 + 0.03 * k), max(0.25, 0.55 - 0.04 * k))


class Match:
    __slots__ = ("t", "state", "x", "y", "vx", "vy", "h", "vh", "held", "cool", "st", "events", "throws",
                 "goals", "points", "combo", "combo_left", "tricks", "pause", "net", "since", "swipe_y", "post_left",
                 "peril", "edge", "kicks", "armed", "shot_left", "shot_power", "shot_air", "aim_rest", "stun", "wish", "gauge", "blaze",
                 "basket", "tally", "shot_far", "below", "slap", "versus", "rank", "against", "clock", "mates", "own", "lob", "land_x", "land_y",
                 "relay")

    def __init__(self, basket=False, versus=False, rank=0):
        self.versus = versus    # un match : deux équipes, un chrono, un but à défendre
        self.rank = rank        # la force de l'équipe d'en face (elle ne change pas pendant le match)
        self.against = 0        # les buts encaissés
        self.clock = FULL       # le temps de jeu qui reste
        self.own = False        # le ballon est dans notre filet
        self.lob = False        # un long ballon est en l'air, et voici où il retombera
        self.land_x = self.land_y = 0.0
        self.relay = 0.0        # temps pendant lequel les nôtres laissent filer le ballon (il vient d'être passé)
        # Nos coéquipiers, puis notre gardien (même description que les acteurs d'en face).
        self.mates = [[x, y, 0.0, 0, 0.0, 0.0, 1.0, 0.0, 0.0, 9.0, 0, x, y] for x, y in MATE_SPOTS]
        self.mates.append([0.0, 0.9, 0.0, 0, 0.0, 1.0, 0.0, 0.0, 0.0, 9.0, 0, 0.0, 0.0])
        self.basket = basket    # le sport de cette partie : le basket, ou le football
        self.tally = 0          # au basket, les points marqués : deux par panier, trois de loin
        self.shot_far = 0.0     # d'où est parti le dernier tir : sa distance au panier
        self.below = False      # le ballon est monté à travers l'anneau par en dessous : en retombant, il ne marque pas
        self.slap = 0.0         # temps avant qu'un autre joueur puisse claquer le ballon (une seule claque à la fois)
        self.t = 0.0
        self.state = READY
        self.x, self.y = 0.0, LENGTH / 2
        self.vx = self.vy = self.h = self.vh = 0.0
        self.held = False       # le gardien tient le ballon
        self.cool = 0.0         # temps avant le prochain glissement possible
        self.goals = 0
        self.points = 0
        self.combo = 0          # gestes enchaînés
        self.combo_left = 0.0
        self.tricks = {}
        self.pause = 0.0        # temps avant l'engagement, après un but
        self.net = False        # ballon dans le filet
        self.since = 0.0        # temps depuis l'engagement
        self.swipe_y = self.y   # où était le ballon au dernier glissement
        self.post_left = 0.0    # le ballon vient de toucher le poteau
        self.peril = 0.0        # le ballon vient d'être dégagé
        self.edge = False       # ... et il a frôlé la ligne
        self.kicks = 0
        self.armed = True       # la frappe est disponible : en entrant dans la surface, puis chaque fois que le ballon y décolle
        self.shot_air = False   # la dernière frappe est partie en l'air (une reprise de volée)
        self.aim_rest = 0.0     # temps avant de pouvoir armer une nouvelle frappe
        self.gauge = 0.0        # la jauge de feu, de 0 à 1
        self.blaze = False      # la frappe en vol est une frappe de feu : elle renverse ceux qu'elle touche
        self.wish = 0.0         # un saut demandé en l'air attend la retombée pendant ce temps
        self.stun = 0.0         # sonné par un dégagement ou un tacle : le ballon ne répond plus au doigt pendant ce temps
        self.shot_left = 0.0    # le ballon vient d'être frappé
        self.shot_power = 0.0
        self.throws = 0
        self.events = []
        # État de chaque acteur : [x, y, délai avant de retoucher le ballon, mode, minuteur, direction x, direction y,
        #                           vitesse x, vitesse y, plus petite distance au ballon, frôlé]
        # Les deux derniers nombres : son poste du moment, qui suit le ballon avec son propre temps de retard.
        self.st = [[x, y, 0.0, 0, 0.0, 0.0, -1.0, 0.0, 0.0, 9.0, 0, x, y] for x, y in (VS_SPOTS if versus else SPOTS)]
        self.st.append([0.0, LENGTH - 0.9, 0.0, 0, 0.0, 1.0, 0.0, 0.0, 0.0, 9.0, 0, 0.0, 0.0])

    def clone(self):
        m = Match.__new__(Match)
        for name in Match.__slots__:
            setattr(m, name, getattr(self, name))
        m.st = [s[:] for s in self.st]
        m.mates = [s[:] for s in self.mates]
        m.tricks = dict(self.tricks)
        m.events = []
        return m


def trick(m, name, scale=1.0):
    """Un geste réussi : il rapporte des points, et davantage quand les gestes s'enchaînent."""
    if name != "goal":
        m.combo = min(5, m.combo + 1) if m.combo_left > 0 else 1
        m.combo_left = 3.0
        # Chaque geste réussi nourrit la jauge de feu.
        m.gauge = min(1.0, m.gauge + SPARK * (VS_FIRE if m.versus else 1.0))
    # (En match, les gestes ne se multiplient pas : face à dix joueurs d'entrée, ils s'enchaînent sans arrêt.)
    gain = int(POINTS[name] * scale * (1 if name == "goal" or m.versus else max(1, m.combo)))
    m.points += gain
    m.tricks[name] = m.tricks.get(name, 0) + 1
    m.events.append(("trick", name, gain))


def step(m, action=None):
    """Avance d'un soixantième de seconde. `action` : None, ("jump",), ("swipe", dx, dy, force de 0 à 1) pour un
    coup de doigt, ou, quand le jeu est figé dans la surface, ("shoot", angle, force de 0 à 1)."""
    ev = m.events
    if m.state == AIM:
        # Tout est figé : on attend la frappe, aussi longtemps qu'il faut.
        if action is not None and action[0] == "shoot":
            shoot(m, action[1], action[2])
        return
    m.t += DT
    if action is not None and m.state == READY:
        m.state = PLAY
    if m.state == GOAL_PAUSE:
        m.pause -= DT
        if m.pause <= 0:
            kickoff(m)
    # Tant que le joueur n'a pas fait son premier geste, personne ne bouge.
    live = m.state == PLAY
    # (Pendant la célébration d'un but, c'est encore la manche d'avant : l'équipe suivante et son défi n'entrent
    # qu'à l'engagement.)
    # (Un match n'a pas de défi, et l'équipe d'en face y garde la même force du début à la fin.)
    tw = 0 if m.versus else twist(m.goals - 1 if m.state == GOAL_PAUSE else m.goals)
    gravity = MOON_GRAVITY if tw & MOON else GRAVITY
    if live:
        m.since += DT
        # La jauge de feu monte tant qu'on joue.
        m.gauge = min(1.0, m.gauge + DT / FILL * (VS_FIRE if m.versus else 1.0))
    # Une frappe ne reste « en vol » que deux secondes : après, plus de feu.
    if m.shot_left <= 0:
        m.blaze = False
    if m.combo_left > 0:
        m.combo_left -= DT
    if m.post_left > 0:
        m.post_left -= DT
    if m.shot_left > 0:
        m.shot_left -= DT
    if m.aim_rest > 0:
        m.aim_rest -= DT
    if m.stun > 0:
        m.stun -= DT
    if m.slap > 0:
        m.slap -= DT

    # Le geste du joueur
    if m.cool > 0:
        m.cool -= DT
    # Le saut répond toujours, même juste après un contact. Demandé en l'air, il est gardé un instant et part dès
    # que le ballon touche la pelouse ; le petit rebond d'une retombée ne l'empêche pas.
    if m.wish > 0:
        m.wish -= DT
    if action is not None and action[0] == "jump" and m.state == PLAY:
        m.wish = PATIENCE
    if m.versus and m.stun > 0:
        m.wish = 0.0        # en match, un ballon sonné ne saute pas
    if m.wish > 0 and m.state == PLAY and not m.held and (m.h <= 0.02 or (m.h < 0.6 and abs(m.vh) < 4.5)):
        m.wish = 0.0
        m.vh = MOON_JUMP if tw & MOON else JUMP
        # Un ballon qui décolle dans la surface peut être repris de volée (sauf juste après une relance du gardien).
        # (Au basket, un saut ne rend pas le tir : il faut ressortir de la ligne à trois points.)
        if m.aim_rest <= 0 and not m.basket:
            m.armed = True
        ev.append("jump")
    if action is not None and m.state == PLAY and not m.held and (m.stun <= 0 or (m.versus and not m.lob)) and action[0] not in ("shoot", "jump"):
        if m.cool <= 0:
            # (En match, une frappe adverse en vol répond encore un peu au doigt : on peut la dévier. Pas un long ballon.)
            gain = (1.0 if m.h <= 0.02 else AIR) * (VS_GRIP if m.stun > 0 else 1.0)
            push = (PUSH_MIN + (PUSH_MAX - PUSH_MIN) * action[3]) * gain
            before = math.hypot(m.vx, m.vy)
            if m.h <= 0.02:
                # Au sol, le ballon repart dans le sens du doigt : ce qu'il avait de travers est effacé, il ne dérape
                # pas (sauf sous la pluie, où il en garde une part).
                dot = m.vx * action[1] + m.vy * action[2]
                along, keep = max(0.0, dot), (WET_KEEP if tw & RAIN else 0.0)
                sx, sy = m.vx - action[1] * dot, m.vy - action[2] * dot
                m.vx, m.vy = action[1] * along + sx * keep, action[2] * along + sy * keep
            m.vx += action[1] * push
            m.vy += action[2] * push
            # Le doigt ne fait pas dépasser la vitesse maximale (mais ne freine pas un ballon dégagé).
            after = math.hypot(m.vx, m.vy)
            limit = max(TOP, before)
            if after > limit:
                m.vx *= limit / after
                m.vy *= limit / after
            m.cool = REST
            m.swipe_y = m.y
            ev.append("swipe")

    if not m.held:
        ground = m.h <= 0.02 and m.vh <= 0
        if not ground:
            m.vh -= gravity * DT
            m.h += m.vh * DT
            if m.h <= 0:
                m.h = 0.0
                if m.vh < -5:
                    m.vh = -m.vh * 0.3
                    ev.append("land")
                else:
                    m.vh = 0.0
                if m.lob:
                    # Un long ballon s'écrase en retombant : il ne roule pas jusqu'au but.
                    m.lob = False
                    m.vx *= LONG_KEEP
                    m.vy *= LONG_KEEP
        else:
            speed = math.hypot(m.vx, m.vy)
            if speed > 0:
                wet = tw & RAIN
                slower = max(0.0, speed * math.exp(-(WET_DRAG if wet else DRAG) * DT) - (WET_BRAKE if wet else BRAKE) * DT)
                m.vx *= slower / speed
                m.vy *= slower / speed
        # Le vent pousse le ballon de côté : franchement en l'air, un peu au sol. Une frappe en vol le fend.
        if live and m.shot_left <= 0:
            m.vx += wind(m, tw) * (WIND_LOW if ground else 1.0) * DT
        m.x += m.vx * DT
        m.y += m.vy * DT

    # L'équipe
    players, pace, press, keeper_pace, slides, zone, lunge_reach, lead, down = wave(tier(m))
    if m.versus:
        players, keeper_pace = VS_PLAYERS, VS_KEEPER + VS_KEEPER_MORE * m.rank
    # En match, chacun tient son rôle : leurs deux attaquants ne reviennent pas presser au-delà de leur ligne.
    front = m.versus and m.y > FRONT
    near = sorted(((m.x - m.st[i][0]) ** 2 + (m.y - m.st[i][1]) ** 2, i) for i in range(players)
                  if m.st[i][3] == 0 and not (front and i < 2))
    chasing = [i for _, i in near[:press]]
    for i in range(players):
        s = m.st[i]
        if s[2] > 0:
            s[2] -= DT
        player(m, i, s, live, chasing, pace, slides, zone, lunge_reach, lead, down, tw)
    # Deux joueurs debout ne se marchent pas dessus : ils s'écartent l'un de l'autre.
    for i in range(players):
        if m.st[i][3] != 0:
            continue
        for j in range(i + 1, players):
            if m.st[j][3] != 0:
                continue
            p, q = m.st[i], m.st[j]
            dx, dy = q[0] - p[0], q[1] - p[1]
            d2 = dx * dx + dy * dy
            if d2 < 1.0:
                dist = math.sqrt(d2)
                if dist < 1e-6:
                    dx, dy, dist, push = 1.0, 0.0, 1.0, 0.5
                else:
                    push = (1.0 - dist) / 2
                p[0] -= dx / dist * push
                p[1] -= dy / dist * push
                q[0] += dx / dist * push
                q[1] += dy / dist * push
    s = m.st[KEEPER_AT]
    if s[2] > 0:
        s[2] -= DT
    keeper(m, s, live, keeper_pace)
    if m.versus:
        # Les nôtres : les coéquipiers, puis le gardien.
        if m.relay > 0:
            m.relay -= DT
        # Un ballon perdu (sonné) : les plus proches de là où il va courent le chercher.
        fetch = ()
        if live and m.stun > 0 and not m.held:
            fx, fy = (m.land_x, m.land_y) if m.lob else (m.x + m.vx * 0.3, m.y + m.vy * 0.3)
            order = sorted(((m.mates[j][0] - fx) ** 2 + (m.mates[j][1] - fy) ** 2, j) for j in range(GUARD_AT) if m.mates[j][2] <= 0)
            fetch = tuple(j for _, j in order[:FETCH])
        claimed = set()
        for j in range(GUARD_AT):
            s = m.mates[j]
            if s[2] > 0:
                s[2] -= DT
            if s[4] > 0:
                s[4] -= DT
            mate(m, j, s, live, j in fetch, claimed)
        s = m.mates[GUARD_AT]
        if s[2] > 0:
            s[2] -= DT
        guard(m, s, live)

    if m.held:
        return
    if m.net:
        # Le ballon finit sa course dans le filet (le nôtre, quand on vient d'encaisser).
        m.vx *= 0.9
        m.vy *= 0.9
        side = GOAL - BALL
        m.x = max(-side, min(side, m.x))
        if m.own:
            m.y = max(m.y, -2.0)
        else:
            m.y = min(m.y, LENGTH + 2.0)
        return
    if not live:
        return
    if m.versus:
        # Le chrono ne tourne que pendant le jeu. Au bout du temps, coup de sifflet final (une frappe en vol finit sa course).
        m.clock -= DT
        if m.clock <= 0 and m.shot_left <= 0:
            m.clock = 0.0
            m.state = OVER
            ev.append("whistle")
            return
    # Un dégagement rattrapé au bord de la ligne : un sauvetage.
    if m.peril > 0:
        m.peril -= DT
        if abs(m.x) > WIDTH / 2 - 1.5 or m.y < 1.5:
            m.edge = True
        if m.peril <= 0 and m.edge:
            trick(m, "save")
    # La surface : on y entre, le jeu se fige et on arme sa frappe. Une frappe par passage.
    # Une frappe partie de loin ne s'arrête pas en entrant dans la surface : tant qu'elle vole, rien ne se fige, et
    # elle n'offre pas de seconde frappe en y arrivant.
    if m.basket:
        # Au basket, le jeu se fige dès que le ballon est à portée de tir : à l'intérieur de la ligne à trois points.
        far = math.hypot(m.x, m.y - HOOP_Y)
        if not m.armed and m.shot_left <= 0 and far > ARC + 2.5:
            m.armed = True
        if m.armed and m.aim_rest <= 0 and m.shot_left <= 0 and 2.5 < far < ARC:
            m.armed = False
            m.state = AIM
            ev.append("aim")
            return
        hoop(m)
        arena(m)
        return
    if not m.armed and m.shot_left <= 0 and m.y < LENGTH - BOX_DEEP - 2.5:
        m.armed = True
    if m.armed and m.aim_rest <= 0 and m.shot_left <= 0 and m.y > LENGTH - BOX_DEEP and m.y < LENGTH - 1.5 and abs(m.x) < BOX_HALF:
        m.armed = False
        m.state = AIM
        ev.append("aim")
        return
    # Les poteaux
    if m.h < BAR:
        for px in (-GOAL, GOAL):
            if bounce(m, px, LENGTH, 0.16, 0.7):
                m.post_left = 1.2
                ev.append("post")
    # Le but (sous la barre)
    if m.y > LENGTH + BALL * 0.6 and abs(m.x) < GOAL and m.h < BAR:
        m.net = True
        # (En match, un but vaut toujours la même chose : c'est le score des deux équipes qui compte.)
        scale = 1.0 if m.versus else 1 + 0.25 * m.goals
        trick(m, "goal", scale)
        if abs(m.x) > GOAL - 1.1 and m.h > 1.3:
            trick(m, "corner", scale)
        if m.shot_left > 0 and m.shot_power >= 0.75:
            trick(m, "rocket", scale)
        if m.shot_left > 0 and m.shot_air:
            trick(m, "volley", scale)
        if m.shot_left > 0 and m.blaze:
            trick(m, "fire", scale)
        if m.since < 3:
            trick(m, "flash", scale)
        if m.post_left > 0:
            trick(m, "post", scale)
        m.goals += 1
        m.state = GOAL_PAUSE
        m.pause = 2.4
        ev.append("goal")
        return
    if m.versus:
        restarts(m)
        return
    # La sortie : le ballon a franchi une ligne en entier.
    if abs(m.x) > WIDTH / 2 + BALL or m.y < -BALL or m.y > LENGTH + BALL:
        m.state = OVER
        ev.append("out")


def long_ball(m):
    """En match : un long ballon vers nos seize mètres, où leurs attaquants attendent. Le ballon est sonné jusqu'à
    ce qu'il retombe, et un instant de plus."""
    tx, ty = max(-8.0, min(8.0, m.x * 0.4)), LONG_AT
    # Il vise celui de ses deux attaquants qui est debout, le plus près de notre but (là où il sera à l'arrivée).
    for i in (0, 1):
        o = m.st[i]
        if o[3] == 0 and o[1] < ty + 12.0 and o[1] < m.y - 6.0:
            tx, ty = o[0] + o[7] * 0.4, max(6.0, o[1] + o[8] * 0.4)
            break
    gx, gy = tx - m.x, ty - m.y
    gap = math.hypot(gx, gy) or 1.0
    speed = max(10.0, min(60.0, gap / LONG_TIME))
    time = gap / speed
    m.vx, m.vy = gx / gap * speed, gy / gap * speed
    m.vh = 0.5 * GRAVITY * time
    m.h = max(m.h, 0.03)
    m.stun = time + LONG_DAZE + LONG_DAZE_MORE * m.rank
    m.lob = True
    m.land_x, m.land_y = tx, ty


def tier(m):
    """La force de l'équipe d'en face : en match, celle de l'adversaire du jour ; sinon elle monte à chaque but."""
    return int(VS_BASE + m.rank * VS_SLOPE) if m.versus else m.goals


def restarts(m):
    """En match : notre but (ses poteaux, le but encaissé) et les remises en jeu, à la place de la fin de partie."""
    ev = m.events
    if m.h < BAR:
        for px in (-GOAL, GOAL):
            if bounce(m, px, 0.0, 0.16, 0.7):
                ev.append("post")
    # Le but encaissé (sous la barre).
    if m.y < -BALL * 0.6 and abs(m.x) < GOAL and m.h < BAR:
        m.net = True
        m.own = True
        m.against += 1
        m.state = GOAL_PAUSE
        m.pause = 2.4
        m.combo = 0
        m.combo_left = 0.0
        ev.append("conceded")
        return
    if m.y > LENGTH + BALL:
        # Sortie derrière leur but : leur gardien a le ballon et relance.
        k = m.st[KEEPER_AT]
        m.held = True
        k[3], k[4] = 3, 0.8
        m.shot_left = 0.0
        ev.append("restart")
    elif m.y < -BALL:
        # Sortie derrière notre but : notre gardien relance.
        g = m.mates[GUARD_AT]
        m.held = True
        g[3], g[4] = 3, 0.6
        m.shot_left = 0.0
        ev.append("restart")
    elif abs(m.x) > WIDTH / 2 + BALL:
        # La touche : le ballon est remis sur la ligne, à l'arrêt, et ceux d'en face attendent un instant.
        m.x = (WIDTH / 2 - 0.6) * (1.0 if m.x > 0 else -1.0)
        m.vx = m.vy = m.vh = m.h = 0.0
        m.stun = 0.0
        m.shot_left = 0.0
        for i in range(len(SPOTS)):
            m.st[i][2] = max(m.st[i][2], 1.0)
        ev.append("restart")


def mate(m, j, s, live, fetching, claimed):
    """Un coéquipier. Il tient son poste (qui suit un peu le ballon) ; les deux défenseurs, eux, marquent chacun
    son attaquant, du côté du ballon, pour couper les longs ballons. Quand le ballon est perdu (sonné), les plus
    proches courent le chercher : celui qui le touche le contrôle et le relance vers l'avant. Quand on a le ballon,
    il fait écran : il va au contact d'un adversaire qui nous presse, et le met à terre un instant. Et si on roule
    jusqu'à lui, il nous relaie vers l'avant (une passe).
    (s[4] : le temps avant son prochain écran.)"""
    sx, sy = MATE_SPOTS[j]
    pace = MATE_PACE * 0.7
    if j < 2:
        o = m.st[j]
        bx, by = m.x - o[0], m.y - o[1]
        far = math.hypot(bx, by) or 1.0
        tx, ty = o[0] + bx / far * MARK, max(3.0, o[1] + by / far * MARK)
        pace = MATE_PACE
    else:
        tx = sx + m.x * 0.25
        ty = max(10.0, min(LENGTH - 11.0, sy + (m.y - LENGTH / 2) * 0.35))
    free = live and not m.held and s[2] <= 0 and m.shot_left <= 0
    loose = m.stun > 0
    if free and fetching:
        if m.lob:
            tx, ty = m.land_x, m.land_y
        else:
            tx, ty = m.x + m.vx * 0.3, m.y + m.vy * 0.3
        pace = MATE_PACE
    elif free and not loose and s[4] <= 0:
        # L'écran : l'adversaire debout le plus proche de lui, parmi ceux qui sont près du ballon.
        best, near = -1, BLOCK_REACH
        for i in range(VS_PLAYERS):
            o = m.st[i]
            if o[3] != 0 or i in claimed or math.hypot(o[0] - m.x, o[1] - m.y) > BLOCK_NEAR:
                continue
            d = math.hypot(o[0] - s[0], o[1] - s[1])
            if d < near:
                best, near = i, d
        if best >= 0:
            claimed.add(best)
            o = m.st[best]
            tx, ty = o[0] + o[7] * 0.15, o[1] + o[8] * 0.15
            pace = MATE_PACE
            if near < 1.1:
                o[3], o[4] = 2, BLOCK_DOWN
                o[7] = o[8] = 0.0
                o[10] = 0
                s[4] = BLOCK_REST + BLOCK_REST_MORE * m.rank
                m.events.append("block")
    gx, gy = tx - s[0], ty - s[1]
    gap = math.hypot(gx, gy)
    wx, wy = (gx / gap * pace, gy / gap * pace) if gap > 0.15 else (0.0, 0.0)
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
    if not free or (not loose and m.relay > 0):
        return
    dx, dy = m.x - s[0], m.y - s[1]
    if math.hypot(dx, dy) < BODY + BALL and m.h < HEAD:
        # La passe : vers le coéquipier le plus proche devant lui, sinon vers l'entrée de la surface.
        tx, ty = 0.0, LENGTH - BOX_DEEP + 1.5
        best = 1e9
        for k in range(GUARD_AT):
            o = m.mates[k]
            if k != j and o[1] > s[1] + 5.0 and o[1] - s[1] < best:
                best = o[1] - s[1]
                tx, ty = o[0], o[1] + 2.0
        px, py = tx - m.x, ty - m.y
        far = math.hypot(px, py) or 1.0
        speed = max(15.0, min(23.0, 12.0 + 0.6 * far))
        m.vx, m.vy = px / far * speed, py / far * speed
        m.vh = 4.5
        m.h = max(m.h, 0.03)
        if loose:
            m.events.append("won")
        m.stun = 0.0
        m.lob = False
        m.relay = RELAY
        if m.aim_rest <= 0:
            m.armed = True
        s[2] = 1.6
        trick(m, "pass")
        m.events.append("pass")


def guard(m, s, live):
    """Notre gardien : il suit le ballon sur sa ligne, plonge, attrape et relance loin devant.
    Modes : 0 debout, 1 en plein plongeon, 2 à terre, 3 ballon en main."""
    line = 0.9
    span = GOAL - 0.5
    s[1] = line
    if s[3] == 3:
        m.x, m.y, m.h = s[0], line + 0.5, 0.9
        m.vx = m.vy = m.vh = 0.0
        s[4] -= DT
        if s[4] <= 0:
            side = 1.0 if m.throws % 2 == 0 else -1.0
            m.throws += 1
            m.held = False
            m.stun = 0.0
            m.vx = side * 2.0 - s[0] * 0.5
            m.vy = 22.0
            m.vh = 9.0
            s[3] = 0
            s[2] = GUARD_READY
            # Sa relance est à nous : ceux d'en face ne peuvent pas la reprendre de volée devant lui.
            for i in range(VS_PLAYERS):
                m.st[i][2] = max(m.st[i][2], GUARD_CLEAR)
            m.events.append("throw")
        return
    if s[3] == 1:
        gap = max(-span, min(span, s[11])) - s[0]
        move = min(abs(gap), max(GUARD_LEAST, GUARD_DIVE - GUARD_LESS * m.rank) * DT)
        s[0] += move if gap > 0 else -move
        s[4] -= DT
        if s[4] <= 0:
            s[3] = 2
            s[4] = 1.0
    elif s[3] == 2:
        s[4] -= DT
        if s[4] <= 0:
            s[3] = 0
    else:
        close = live and m.y < 18
        aim = max(-1.6, min(1.6, (m.x + m.vx * 0.25) * 0.2)) if close else 0.0
        gap = aim - s[0]
        if abs(gap) > 0.02:
            move = min(abs(gap), GUARD_PACE * DT)
            s[0] += move if gap > 0 else -move
        # Le plongeon : le ballon arrive vite et il est trop loin pour être rejoint en marchant.
        sees = max(GUARD_SEES_LEAST, GUARD_SEES - GUARD_SEES_LESS * m.rank)
        if close and s[2] <= 0 and m.vy < -3 and m.y - line < -m.vy * sees and m.y > line:
            landing = m.x + m.vx * (m.y - line) / -m.vy
            if abs(landing - s[0]) > 0.9 and abs(landing) < GOAL + 0.5:
                s[3] = 1
                s[4] = sees + 0.05
                s[5] = 1.0 if landing > s[0] else -1.0
                s[11] = landing
                m.events.append("dive")
    if not m.held and live and s[2] <= 0 and m.h < (2.6 if s[3] == 0 else (GUARD_HIGH if s[3] == 1 else LOW)):
        dx, dy = m.x - s[0], m.y - line
        reach = KEEPER + BALL + (0.25 if s[3] == 1 else 0.0)
        if dx * dx + dy * dy < reach * reach:
            m.held = True
            s[3] = 3
            s[4] = 0.5
            m.peril = 0.0
            m.shot_left = 0.0
            m.events.append("catch")


def hoop(m):
    """Le panier : le ballon qui redescend à travers l'anneau marque ; la planche le renvoie. Le jeu ne s'arrête pas."""
    if (m.vy > 0 and BOARD_LOW < m.h < BOARD_TOP and abs(m.x) < BOARD_HALF
            and BOARD_Y - BALL < m.y < BOARD_Y + 0.6):
        m.y = BOARD_Y - BALL
        m.vy = -m.vy * 0.5
        m.vx *= 0.8
        m.post_left = 1.2
        m.events.append("post")
    inside = math.hypot(m.x, m.y - HOOP_Y) < RING
    # Monté à travers l'anneau par en dessous (un saut sous le panier) : ça ne compte pas quand il retombe.
    if m.vh > 0 and m.h >= HOOP_HIGH and m.h - m.vh * DT < HOOP_HIGH and inside:
        m.below = True
    if m.h < 1.0:
        m.below = False
    if not (m.vh < 0 and m.h <= HOOP_HIGH and m.h - m.vh * DT > HOOP_HIGH and inside):
        return
    if m.below:
        m.below = False
        return
    scale = 1 + 0.25 * m.goals
    trick(m, "goal", scale)
    far = m.shot_left > 0 and m.shot_far > ARC
    m.tally += 3 if far else 2
    if far:
        trick(m, "three", scale)
    if m.shot_left <= 0:
        trick(m, "dunk", scale)
    if m.shot_left > 0 and m.shot_air:
        trick(m, "volley", scale)
    if m.shot_left > 0 and m.blaze:
        trick(m, "fire", scale)
    if m.since < 3:
        trick(m, "flash", scale)
    if m.post_left > 0:
        trick(m, "post", scale)
    m.goals += 1
    m.since = 0.0
    # Le ballon tombe du filet sous le panier, et l'équipe, renforcée, repart à l'assaut.
    m.x *= 0.3
    m.y = HOOP_Y
    m.vx = m.vy = 0.0
    m.shot_left = 0.0
    m.armed = False
    m.aim_rest = 1.5
    m.blaze = False
    m.events.append("goal")


def arena(m):
    """Les bords de la salle de basket : pas de sortie aux lignes. Derrière chaque ligne, un panneau, puis les gradins
    qui montent. Le public renvoie le ballon qui lui arrive ; mais un ballon claqué trop fort traverse les gradins, et
    la partie est finie. Derrière soi (là où la caméra ne regarde pas), le ballon est toujours renvoyé."""
    if m.y < -BOARDS:
        m.y = -BOARDS
        m.vy = max(8.0, abs(m.vy) * 0.6)
        m.vx *= 0.8
        m.shot_left = 0.0
        m.events.append("crowd")
        return
    side_deep, end_deep = abs(m.x) - WIDTH / 2, m.y - LENGTH
    deep = max(side_deep, end_deep)
    if deep <= BOARDS:
        return
    along_x = side_deep >= end_deep
    outward = (m.vx if m.x > 0 else -m.vx) if along_x else m.vy
    # Le panneau et le muret des gradins : un ballon bas rebondit dessus.
    if m.h < BOARD_HIGH and deep < BOARDS + 0.8:
        if outward > 0:
            if along_x:
                m.x = (1 if m.x > 0 else -1) * (WIDTH / 2 + BOARDS)
                m.vx = (-1 if m.x > 0 else 1) * abs(m.vx) * 0.55
                m.vy *= 0.8
            else:
                m.y = LENGTH + BOARDS
                m.vy = -abs(m.vy) * 0.55
                m.vx *= 0.8
            m.events.append("post")
        return
    # Les gradins montent vers le fond. Le ballon qui y retombe (ou qui arrive tout en haut) est renvoyé par le
    # public, vers le terrain, sauf s'il arrive trop vite : une claque trop forte, et il traverse. Un tir manqué,
    # lui, revient toujours.
    seat = BOARD_HIGH + RISE * (deep - BOARDS)
    if (m.h <= seat and m.vh <= 0) or deep > BOARDS + TERRACES:
        if outward > SMASH and m.shot_left <= 0:
            m.state = OVER
            m.events.append("out")
            return
        m.h = max(m.h, seat)
        m.vh = 6.5
        push = max(8.0, abs(outward) * 0.6)
        if along_x:
            m.vx = (-1 if m.x > 0 else 1) * push
            m.vy *= 0.6
        else:
            m.vy = -push
            m.vx *= 0.6
        m.shot_left = 0.0
        m.events.append("crowd")


def kickoff(m):
    """L'engagement : le ballon au centre, chacun à son poste, et une équipe un peu plus forte."""
    m.state = PLAY
    m.net = False
    m.x, m.y = 0.0, LENGTH / 2
    m.vx = m.vy = m.h = m.vh = 0.0
    m.held = False
    m.since = 0.0
    m.swipe_y = m.y
    m.peril = 0.0
    m.edge = False
    m.armed = True
    m.shot_left = 0.0
    theirs = m.versus and not m.own and m.goals > 0
    m.own = False
    m.lob = False
    m.relay = 0.0
    if m.versus:
        m.mates = [[x, y, 0.0, 0, 0.0, 0.0, 1.0, 0.0, 0.0, 9.0, 0, x, y] for x, y in MATE_SPOTS]
        m.mates.append([0.0, 0.9, 0.0, 0, 0.0, 1.0, 0.0, 0.0, 0.0, 9.0, 0, 0.0, 0.0])
    wall = 0 if m.versus else twist(m.goals) & WALL
    for i in range(len(SPOTS)):
        x, y = VS_SPOTS[i] if m.versus else spot(i, wall)
        m.st[i] = [x, y, 0.8, 0, 0.0, 0.0, -1.0, 0.0, 0.0, 9.0, 0, x, y]
    if theirs:
        # Après un but marqué, c'est l'équipe d'en face qui engage : son milieu est sur le ballon, et l'allonge aussitôt.
        m.st[2][0], m.st[2][1], m.st[2][2] = 0.0, LENGTH / 2 + 0.7, 0.0
    m.st[KEEPER_AT] = [0.0, LENGTH - 0.9, 0.0, 0, 0.0, 1.0, 0.0, 0.0, 0.0, 9.0, 0, 0.0, 0.0]
    m.events.append("kickoff")


def shoot(m, angle, power):
    """La frappe : une direction (0 = tout droit, en radians) et une force. Plus c'est fort, plus ça part vite et haut."""
    power = max(0.0, min(1.0, power))
    gravity = MOON_GRAVITY if twist(m.goals) & MOON else GRAVITY
    m.shot_far = math.hypot(m.x, m.y - HOOP_Y)
    if m.basket:
        # Le tir au basket : une cloche. La force choisit la distance à laquelle le ballon redescend à la hauteur
        # de l'anneau (de 3 à 24 mètres).
        # (Au basket on tire dans tous les sens : le panier peut être de côté, ou derrière quand on est dans le public.)
        reach = 3.0 + 21.0 * power
        time = (0.8 + 0.022 * reach) * (0.7 if m.gauge >= 1 else 1 - 0.1 * m.gauge)
        speed = reach / time
        m.vx = math.sin(angle) * speed
        m.vy = math.cos(angle) * speed
        m.vh = (HOOP_HIGH - m.h + 0.5 * gravity * time * time) / time
    else:
        angle = max(-1.1, min(1.1, angle))
        # La jauge de feu donne de la puissance ; pleine, c'est une frappe de feu, bien plus rapide.
        speed = (20.0 + 14.0 * power) * (INFERNO if m.gauge >= 1 else 1 + BOOST * m.gauge)
        m.vx = math.sin(angle) * speed
        m.vy = math.cos(angle) * speed
        # La hauteur à laquelle le ballon passera la ligne : au ras du sol pour une petite frappe, au-dessus de la barre pour la plus forte.
        over = max(0.3, (LENGTH - m.y) / m.vy)
        height = 0.2 + 2.4 * power * power
        m.vh = (height - m.h + 0.5 * gravity * over * over) / over
    m.h = max(m.h, 0.03)
    m.state = PLAY
    m.shot_left = 2.0
    m.shot_power = power
    m.shot_air = m.h > 0.5
    m.aim_rest = 1.0
    m.swipe_y = m.y
    m.armed = False
    m.blaze = m.gauge >= 1
    m.events.append("shot")
    if m.blaze:
        m.gauge = 0.0
        m.events.append("blaze")


def struck(m):
    """Le ballon vient d'être frappé par un adversaire : il file vers la sortie."""
    m.h = max(m.h, 0.03)
    m.kicks += 1
    m.peril = 1.7
    m.edge = False
    # Plus le niveau monte, plus un contact sonne le ballon longtemps : aux premiers niveaux on se rattrape,
    # plus tard un dégagement mène presque toujours en touche.
    m.stun = min(0.95, 0.35 + 0.05 * tier(m))
    m.blaze = False
    if m.aim_rest <= 0:
        m.armed = True      # renvoyé en l'air dans la surface, il peut être repris de volée
    if m.basket:
        # Au basket, la claque offre un tir, mais pas tout de suite : le temps que le ballon s'envole vers le public.
        m.armed = True
        m.aim_rest = max(m.aim_rest, 0.9)
    m.combo = 0
    m.combo_left = 0.0


def player(m, i, s, live, chasing, pace, slides, zone, lunge_reach, lead, down, tw=0):
    """Un joueur de l'équipe. Modes : 0 debout, 1 en plein tacle glissé, 2 à terre."""
    dx, dy = m.x - s[0], m.y - s[1]
    dist = math.hypot(dx, dy)
    # Le colosse : plus large, plus haut (on ne lui passe presque plus au-dessus), un peu plus lent, et il ne tacle pas.
    giant = i == GIANT_AT and tw & GIANT
    body, head = (GIANT_BODY, GIANT_HEAD) if giant else (BODY, HEAD)
    if s[3] == 1:
        # Le tacle : il glisse tout droit en ralentissant. À terre, donc sautable.
        slow = math.exp(-2.4 * DT)
        s[7] *= slow
        s[8] *= slow
        s[0] += s[7] * DT
        s[1] += s[8] * DT
        s[4] -= DT
        if s[9] >= 0 and dist < s[9]:
            s[9] = dist
        if live and not m.held and m.blaze and dist < body + BALL + 0.1 and m.h < head:
            # Une frappe de feu ne s'arrête pas : elle l'envoie au tapis.
            s[3] = 2
            s[4] = 1.6
            s[7] = s[8] = 0.0
            s[9] = -1.0
            s[10] = 0
            m.events.append("knock")
            return
        if live and not m.held and s[9] >= 0 and dist < body + BALL + 0.1:
            if m.h < LOW:
                # Il emporte le ballon dans le sens de la glissade.
                m.vx = s[5] * 6.5
                m.vy = s[6] * 6.5 - 1.5
                m.vh = 4.0
                struck(m)
                s[2] = 1.0
                s[9] = -1.0
                m.events.append("tackle")
            else:
                s[10] = 1
        if s[4] <= 0:
            if live and s[9] >= 0:
                if s[10]:
                    trick(m, "leap")
                elif s[9] < NEAR:
                    trick(m, "dodge")
            s[3] = 2
            s[4] = down
            s[7] = s[8] = 0.0
            s[10] = 0
        return
    if s[3] == 2:
        s[4] -= DT
        if s[4] <= 0:
            s[3] = 0
            s[2] = max(s[2], 0.25)
        return
    # Debout : il presse le ballon ou revient à son poste (qui suit un peu le ballon).
    # Chacun a son caractère : son poste suit le ballon plus ou moins, avec son propre temps de retard, il piétine
    # à son rythme, court un peu plus ou un peu moins vite et arrive par son côté.
    q_pace, slide_x, slide_y, react, q_lead, roam, beat, phase, flank = QUIRKS[i]
    follow = min(1.0, react * DT)
    # Ceux du mur restent en ligne : leur poste ne suit presque pas le ballon en long.
    walled = tw & WALL and i < 5
    px, py = VS_SPOTS[i] if m.versus else spot(i, walled)
    s[11] += (px + m.x * slide_x - s[11]) * follow
    if m.versus and i < 2:
        slide_y *= 0.3      # leurs deux attaquants restent dans notre camp
    s[12] += (max(8.0, min(LENGTH - 6.0, py + (m.y - LENGTH / 2) * (0.1 if walled else slide_y))) - s[12]) * follow
    hx = s[11] + math.cos(m.t * beat + phase) * roam
    hy = s[12] + math.sin(m.t * beat * 0.8 + phase) * roam
    wants = live and s[2] <= 0.4 and (i in chasing or math.hypot(m.x - hx, m.y - hy) < zone)
    if m.versus and i < 2 and m.y > FRONT:
        wants = False
    pace *= q_pace * (GIANT_PACE if giant else 1.0)
    if m.versus and m.lob and i < 2 and live and s[2] <= 0.4:
        # Un long ballon est en l'air : leurs attaquants courent là où il retombera.
        tx, ty = m.land_x, m.land_y
    elif wants:
        tx, ty = m.x + m.vx * lead * q_lead, m.y + m.vy * lead * q_lead
        if dist > 3:
            # De loin, il vient par son côté ; de près, droit sur le ballon.
            tx += flank
        if len(chasing) > 1 and i == chasing[-1]:
            # Le dernier des presseurs coupe la route vers l'arrière au lieu de courir dans le dos du ballon.
            ty -= 2.5
    else:
        tx, ty = hx, hy
        pace *= 0.7
    gx, gy = tx - s[0], ty - s[1]
    gap = math.hypot(gx, gy)
    wx, wy = (gx / gap * pace, gy / gap * pace) if gap > 0.15 else (0.0, 0.0)
    ax, ay = wx - s[7], wy - s[8]
    need = math.hypot(ax, ay)
    most = (WET_TURN if tw & RAIN else TURN) * DT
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
    if not live or m.held:
        return
    dx, dy = m.x - s[0], m.y - s[1]
    dist = math.hypot(dx, dy)
    if s[2] > 0:
        s[10] = 0
        return
    if m.blaze and dist < body + BALL and m.h < head:
        # Une frappe de feu ne se dégage pas : elle renverse celui qui s'y frotte.
        s[3] = 2
        s[4] = 1.6
        s[7] = s[8] = 0.0
        s[10] = 0
        m.events.append("knock")
        return
    if m.basket and m.shot_left > 0 and m.vh > 0:
        # Un tir qui monte ne se contre pas.
        return
    if m.basket and m.slap > 0:
        return
    if m.basket and dist < body + BALL and m.h < head:
        m.slap = 0.3
        # La claque : le ballon s'envole vers le public, de plus en plus fort à chaque niveau.
        side = 1.0 if (m.x if abs(m.x) > 0.5 else dx) >= 0 else -1.0
        force = min(34.0, 16.0 + 1.5 * m.goals)
        m.vx = side * force * 0.9
        m.vy = -force * 0.3
        m.vh = min(16.0, 9.0 + 0.8 * m.goals)
        struck(m)
        s[2] = 1.1
        s[10] = 0
        m.events.append("kick")
        return
    if m.versus and dist < body + BALL and m.h < head:
        # En match, il ne dégage pas : il allonge vers notre but, et de près il frappe, du côté que notre gardien
        # laisse ouvert, à une hauteur qui change d'une fois à l'autre.
        far = math.hypot(m.x, m.y)
        if far < SHOOT_FROM + SHOOT_MORE * m.rank:
            g = m.mates[GUARD_AT][0]
            side = (-1.0 if g >= 0 else 1.0) if abs(g) > 0.3 else (1.0 if m.kicks % 2 == 0 else -1.0)
            gx, gy = side * (GOAL - STRIKE_INS[m.kicks % len(STRIKE_INS)]) - m.x, -m.y
            gap = math.hypot(gx, gy) or 1.0
            speed = min(STRIKE_MOST, STRIKE + STRIKE_MORE * m.rank)
            # (Tout près de sa cible, la frappe ne part pas à la verticale : elle met au moins un instant.)
            time = max(0.15, gap / speed)
            m.vx, m.vy = gx / gap * speed, gy / gap * speed
            high = min(STRIKE_TOP, 0.5 + 0.35 * (m.kicks % 5) + STRIKE_HIGH * m.rank)
            m.vh = (high - m.h + 0.5 * GRAVITY * time * time) / time
            struck(m)
            m.stun = max(m.stun, time)
            m.lob = False
            m.events.append("strike")
        else:
            struck(m)
            long_ball(m)
            m.events.append("kick")
        m.peril = 0.0
        s[2] = 1.1
        s[10] = 0
        return
    if dist < body + BALL and m.h < head:
        # Le dégagement : vers la ligne de touche la plus proche, en cloche, et juste assez fort pour sortir
        # si le ballon ne freine pas de lui-même.
        side = 1.0 if (m.x if abs(m.x) > 0.5 else dx) >= 0 else -1.0
        force = max(KICK, min(26.0, (WIDTH / 2 - abs(m.x) + 4.0) / 1.2))
        m.vx = side * force * 0.88
        m.vy = -force * 0.48
        m.vh = 5.5
        struck(m)
        s[2] = 1.1
        s[10] = 0
        m.events.append("kick")
        return
    # Le crochet : il était tout près du ballon, et le ballon lui a échappé.
    if dist < 1.45:
        s[10] = 1
    elif s[10] and dist > 2.3:
        s[10] = 0
        trick(m, "feint")
    # Le tacle glissé : à bonne distance, ballon au sol, il se jette vers l'endroit où le ballon sera.
    if wants and slides and not giant and m.h < 0.3 and 1.8 < dist < lunge_reach:
        px, py = m.x + m.vx * 0.22 - s[0], m.y + m.vy * 0.22 - s[1]
        far = math.hypot(px, py) or 1.0
        s[5], s[6] = px / far, py / far
        s[7], s[8] = s[5] * LUNGE, s[6] * LUNGE
        s[3] = 1
        s[4] = 0.5
        s[9] = dist
        s[10] = 0
        m.events.append("slide")


def bounce(m, cx, cy, radius, spring):
    """Le ballon rebondit sur un rond immobile (un poteau)."""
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
        return into < -1.5
    return False


def keeper(m, s, live, pace):
    """Le gardien : il suit le ballon sur sa ligne, plonge, attrape et relance.
    Modes : 0 debout, 1 en plein plongeon, 2 à terre, 3 ballon en main."""
    line = LENGTH - 0.9
    span = GOAL - 0.5
    s[1] = line
    if s[3] == 3:
        m.x, m.y, m.h = s[0], line - 0.5, 0.9
        m.vx = m.vy = m.vh = 0.0
        s[4] -= DT
        if s[4] <= 0:
            # La relance : loin devant, vers le milieu, d'un côté puis de l'autre.
            side = 1.0 if m.throws % 2 == 0 else -1.0
            m.throws += 1
            m.held = False
            # Une relance n'offre pas de frappe : il faut ressortir de la surface et y revenir.
            m.armed = False
            m.aim_rest = 2.5
            m.vx = side * 2.0 - s[0] * 0.5
            m.vy = -10.5
            m.vh = 6.5
            if m.versus:
                # En match il dégage loin, vers ses attaquants.
                long_ball(m)
            s[3] = 0
            s[2] = 1.2
            m.events.append("throw")
        return
    if s[3] == 1:
        if m.versus:
            # En match il plonge vers l'endroit où le ballon arrive, et pas plus loin.
            gap = max(-span, min(span, s[11])) - s[0]
            move = min(abs(gap), min(VS_LEAP_MOST, VS_LEAP + VS_LEAP_MORE * m.rank) * DT)
            s[0] += move if gap > 0 else -move
        else:
            s[0] = max(-span, min(span, s[0] + s[5] * pace * 2.2 * DT))
        s[4] -= DT
        if s[4] <= 0:
            s[3] = 2
            s[4] = 1.0
    elif s[3] == 2:
        s[4] -= DT
        if s[4] <= 0:
            s[3] = 0
    else:
        close = live and m.y > LENGTH - 18
        aim = max(-span, min(span, m.x + m.vx * 0.25)) if close else 0.0
        if m.versus:
            # (En match il ne suit pas le ballon jusqu'au poteau : il reste entre le ballon et le milieu de son but.)
            aim = max(-1.6, min(1.6, aim * 0.2))
        gap = aim - s[0]
        if abs(gap) > 0.02:
            s[0] += math.copysign(min(abs(gap), pace * DT), gap)
        # Le plongeon : le ballon arrive vite et il est trop loin pour être rejoint en marchant.
        if close and s[2] <= 0 and m.vy > 3 and line - m.y < max(3.5, m.vy * 0.3) and m.y < line:
            landing = m.x + m.vx * (line - m.y) / m.vy
            if abs(landing - s[0]) > 0.9 and abs(landing) < GOAL + 0.5:
                s[3] = 1
                # (En match, son plongeon dure jusqu'à l'arrivée du ballon.)
                s[4] = 0.45 if m.versus else 0.28
                s[5] = 1.0 if landing > s[0] else -1.0
                s[11] = landing
                m.events.append("dive")
    # L'arrêt : debout il attrape jusqu'au-dessus de sa tête, en plongeant moins haut, à terre seulement les ballons au sol.
    if m.basket and m.shot_left > 0 and m.vh > 0:
        return
    if not m.held and live and s[2] <= 0 and m.h < (2.6 if s[3] == 0 else (VS_DIVE if m.versus else 1.5) if s[3] == 1 else LOW):
        dx, dy = m.x - s[0], m.y - line
        reach = KEEPER + BALL + (0.25 if s[3] == 1 else 0.0)
        if dx * dx + dy * dy < reach * reach and m.blaze:
            # Une frappe de feu traverse ses gants : il est renversé, le ballon continue.
            s[3] = 2
            s[4] = 1.2
            s[2] = 1.2
            m.events.append("knock")
        elif dx * dx + dy * dy < reach * reach:
            m.held = True
            s[3] = 3
            s[4] = 0.55
            m.peril = 0.0
            m.events.append("catch")


# ---------------------------------------------------------------- Le robot
#
# Un plan, c'est une courte suite de gestes datés : ((image, geste), ...). Le robot essaie chaque plan sur une copie
# de la partie, regarde où en est le ballon un peu plus tard, et joue le meilleur.

DIRS = [(math.sin(k * math.pi / 8), math.cos(k * math.pi / 8)) for k in range(16)]
AHEAD = [DIRS[k] for k in (0, 1, 15, 2, 14)]
PLANS = [(), ((0, ("jump",)),)]
PLANS += [((0, ("swipe", dx, dy, f)),) for dx, dy in DIRS for f in (0.25, 1.0)]
# Un élan puis un saut : pour passer par-dessus un tacle ou un gardien à terre.
PLANS += [((0, ("swipe", dx, dy, 1.0)), (wait, ("jump",))) for dx, dy in AHEAD for wait in (6, 16, 28)]
HORIZON = 70
EVERY = 15


def worth(m, plan, horizon=HORIZON):
    trial = m.clone()
    before = trial.kicks
    due = dict(plan)
    for i in range(horizon):
        step(trial, due.get(i))
        if trial.against > m.against:
            return -2500.0 + i
        if trial.net:
            return 2000.0 - i
        if trial.state == AIM:
            # Arriver dans la surface avec une frappe à armer : presque aussi bien qu'un but.
            return 1500.0 - i
        if trial.state == OVER:
            if m.versus:
                break       # le coup de sifflet final : ni bien ni mal
            return -3000.0 + i
        if trial.goals > m.goals:
            return 2000.0 - i
    if m.basket:
        # Au basket : s'approcher du panier quand le tir est disponible, sinon ressortir de la ligne à trois points ;
        # et rester sur le parquet.
        far = math.hypot(trial.x, trial.y - HOOP_Y)
        score = -far if trial.armed else min(far, ARC + 3.0) - 40.0
        score -= 30.0 * (trial.kicks - before)
        if trial.held:
            score -= 30.0
        score -= 2.0 * max(0.0, abs(trial.x) - (WIDTH / 2 - 3.0))
        score -= 2.0 * max(0.0, trial.y - (LENGTH - 2.0)) + 2.0 * max(0.0, 2.0 - trial.y)
        return score
    score = trial.y + 0.2 * max(-6.0, min(10.0, trial.vy))
    score -= 30.0 * (trial.kicks - before)
    if trial.held:
        score -= 30.0
    # Loin des lignes de touche, et face au but quand on s'en approche.
    score -= 1.2 * max(0.0, abs(trial.x) - (WIDTH / 2 - 3.0))
    # À côté du but, près de la ligne de fond : il n'y a rien à gagner et tout à perdre.
    if trial.y > LENGTH - 3 and abs(trial.x) > GOAL:
        score -= 25.0
    if trial.y > LENGTH - 14:
        score -= 0.6 * max(0.0, abs(trial.x) - (GOAL - 1.0))
    return score


def play(limit=600.0, every=EVERY, basket=False, log=None, versus=False, rank=0):
    """Une partie du robot. Rend la partie terminée (ou arrêtée au bout de `limit` secondes)."""
    m = Match(basket, versus, rank)
    frame = 0
    queue = {}
    aimed = 0
    while m.state != OVER and m.t < limit:
        if m.state == AIM:
            # La frappe du robot : le côté opposé au gardien, assez fort pour monter.
            queue = {}
            aimed += 1
            action = None
            if aimed > 20:
                aimed = 0
                if m.basket:
                    # Au basket : droit sur le panier, dosé pour retomber dedans.
                    far = math.hypot(m.x, HOOP_Y - m.y)
                    action = ("shoot", math.atan2(-m.x, HOOP_Y - m.y), (far - 3) / 21)
                else:
                    target = -(GOAL - 0.9) if m.st[KEEPER_AT][0] >= 0 else GOAL - 0.9
                    action = ("shoot", math.atan2(target - m.x, LENGTH - m.y), 0.8)
            m.events = []
            step(m, action)
            if log:
                log(m)
            frame += 1
            continue
        if m.state == GOAL_PAUSE or (m.basket and m.shot_left > 0 and m.h > 0.5):
            # (Au basket, il laisse voler son tir.)
            queue = {}
        elif frame % every == 0 and not m.held and not queue:
            best, value = (), -1e9
            for plan in PLANS:
                v = worth(m, plan) + (0.15 if not plan else 0.0)
                if v > value:
                    best, value = plan, v
            queue = {frame + wait: action for wait, action in best}
        action = queue.pop(frame, None)
        if m.state == READY and action is None and not queue:
            action = ("swipe", 0.0, 1.0, 0.6)
        m.events = []
        step(m, action)
        if log:
            log(m)
        frame += 1
    return m


if __name__ == "__main__":
    import sys
    hoops = "basket" in sys.argv[2:]
    if "match" in sys.argv[2:]:
        ranks = [int(a) for a in sys.argv[3:] if a.isdigit()] or range(0, 12)
        for rank in ranks:
            out = []
            for every in (15, 30, 45):
                m = play(every=every, versus=True, rank=rank)
                out.append(f"{m.goals}-{m.against} ({m.tricks.get('pass', 0)} passes, {m.kicks} ballons perdus)")
            print(f"équipe {rank + 1} : ", "  |  ".join(out), flush=True)
        sys.exit(0)
    for every in (15, 30, 45):
        m = play(limit=float(sys.argv[1]) if len(sys.argv) > 1 else 240.0, every=every, basket=hoops)
        print(f"décision toutes les {every} images : {m.goals} {'paniers' if hoops else 'buts'}, {m.points} points, {m.t:.0f} s,",
              "ballon sorti" if m.state == OVER else "encore en jeu", "|", m.tricks)
