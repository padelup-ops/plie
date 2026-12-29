"""Les mouvements dessinés pour Carrure, quand la vidéo d'origine n'existe pas ou ne correspond pas à nos consignes.

Chacun : l'angle de la caméra (0 de face, 90 de profil gauche, 180 de dos), des poses clés et le matériel. Les poses suivent les consignes de l'app (public/js/data/exercises). Ce qui n'est dit qu'une fois vaut des
deux côtés ; un L ou un R final ne concerne qu'un côté.
"""
import numpy as np

from atelier import box, chain, cyl, full, mirror, reps
from corps import V, X, Y, Z, rot, unit

MOVES = {}


def move(name, cam, keys, props=None):
    az, el = cam if isinstance(cam, tuple) else (cam, 8)
    MOVES[name] = dict(cam=dict(az=az, el=el, d=5, at=(0, .8, 0)), keys=keys, **({'props': props} if props else {}))


def up(deg, r=1.0):
    """Un point à r mètres, penché de deg degrés vers l'avant par rapport à la verticale."""
    return V(0, np.cos(np.radians(deg)), np.sin(np.radians(deg))) * r


def tup(v):
    return tuple(float(x) for x in v)


def hands(b):
    return b.info['handL'], b.info['handR']


def lines(*a, **k):
    return lambda sc, b, _: [f(sc, b, _) for f in a]


# Des mains toutes prêtes
ON_HIPS = dict(how='flat', ref='hip', hand=(.178, 1.03, .03), dir=(-.35, -.55, .75), palm=(-1, 0, 0), elbow=(1, .1, -.8))
ON_CHEST = dict(how='flat', ref='chest', hand=(.05, 1.31, .20), dir=(-1, .25, .15), palm=(0, 0, -1), elbow=(.8, -1, .2))
JOINED = dict(how='flat', ref='chest', hand=(.018, 1.31, .27), dir=(-.1, .95, .3), palm=(-1, 0, 0), elbow=(.8, -1, 0))
AHEAD = dict(how='free', hand=(.16, 1.38, .62), palm=(0, -1, 0), elbow=(.6, -1, 0), curl=0)
NAPE = dict(how='flat', ref='head', hand=(.075, 1.60, -.085), dir=(-1, .35, 0), palm=(0, 0, 1), elbow=(1, .1, -.2))
FLOOR = dict(how='flat', dir=(.1, 0, 1), palm=(0, -1, 0), elbow=(1, .2, -1))
WIDE = dict(ank=(.17, .074, -.03), foot=(16, 0), knee=(.35, 0, 1))


def squat(y, z, lean, **k):
    return full(**{**WIDE, 'hip': (0, y, z), 'lean': lean, 'neck': -lean * .25, 'head': -lean * .2, **k})


# ---- Squats ---------------------------------------------------------------------------------------------
def goblet(sc, b, k):
    a, c = hands(b)
    sc.kettlebell((a + c) / 2 + Y * .02, X, -Y, .08)


HOLD = dict(how='grip', ref='chest', hand=(.055, 1.24, .27), axis=(.15, 1, 0), palm=(-1, 0, 0), elbow=(.25, -1, .1))
move('kettlebell_goblet_squat', 45, reps(squat(.95, -.02, 2, **HOLD), squat(.40, -.25, 27, **HOLD), 1.7, .3, 1.3), goblet)


def wedge(sc, b, k):
    sc.add(box(V(0, .02, -.095), (.50, .04, .12)))
    a, c = hands(b)
    sc.dumbbell((a + c) / 2, b.q[b.ix['spine01']] @ Y)


HEEL = dict(ank=(.13, .115, -.06), foot=(8, 16), hand=(.05, 1.27, .26))
move('heel_elevated_goblet_squat', 62, reps(squat(.985, -.05, 2, **{**HOLD, **HEEL}), squat(.42, -.20, 13, **{**HOLD, **HEEL}), 1.7, .3, 1.3), wedge)

move('chair_squat', 55, reps(squat(.95, -.02, 2, **AHEAD), squat(.555, -.36, 36, **{**AHEAD, 'hand': (.16, 1.12, .60)}), 1.7, .15, 1.3),
     lambda sc, b, k: sc.chair(-.52))

PISTOL = dict(ankL=(.05, .074, 0), footL=(4, 0), kneeL=(.05, 0, 1), kneeR=(0, .2, 1), plantarR=0)
move('pistol_squat', 62, reps(full(hip=(-.05, .95, 0), ankR=(-.13, .20, .42), **PISTOL, **AHEAD),
     full(hip=(-.05, .34, -.25), lean=34, spine=12, neck=-14, ankR=(-.12, .40, .62), **PISTOL, **{**AHEAD, 'hand': (.16, .90, .62)}), 1.9, .3, 1.5))

move('wall_sit', 62, reps(full(hip=(0, .52, 0), ank=(.14, .074, .45), hand=(.31, .47, .05), shrug=-4), full(hip=(0, .52, 0), ank=(.14, .074, .45), hand=(.31, .475, .05), shrug=0, spine=0), 1.6, .3, 1.8, .3),
     lambda sc, b, k: sc.wall(-.13, h=1.5, width=1.0))


def spanish(sc, b, k):
    sc.pole(0, 1.02, h=1.25)
    kl, kr = b.at('lowerleg01.L'), b.at('lowerleg01.R')
    sc.band(V(.03, .46, 1.0), kl + V(.075, .02, 0), kl + V(.03, .02, -.075), kr + V(-.03, .02, -.075), kr + V(-.075, .02, 0), V(-.03, .46, 1.0), r=.014)


UPRIGHT = dict(ank=(.15, .074, 0), foot=(8, 0), knee=(.15, 0, 1))
move('band_spanish_squat', 65, reps(full(hip=(0, .95, -.02), **UPRIGHT, **ON_HIPS), full(hip=(0, .53, -.42), lean=8, neck=-3, **UPRIGHT, **ON_HIPS), 1.7, .3, 1.3), spanish)


def sissy(a, knee):
    """Tibia penché de knee, puis une seule ligne du genou à la tête, penchée en arrière de a."""
    ank = V(0, .165, -.10)
    hip = ank + up(knee, .447) + up(-a, .441)
    return full(hip=tup(hip), lean=-a, neck=6, ank=(.10, .165, -.10), foot=(4, 48), toes=44, knee=(0, 0, 1), handR=(-.44, 1.10, -.06), howR='grip', axisR=(0, 1, 0), palmR=(-1, 0, 0),
                elbowR=(-.3, -1, -.3), **{n + 'L': v for n, v in ON_CHEST.items()})


move('sissy_squat', 62, reps(sissy(3, 4), sissy(42, 52), 1.9, .3, 1.5), lambda sc, b, k: sc.pole(-.48, -.06, h=1.35))

# ---- Fentes et sauts ------------------------------------------------------------------------------------
L0 = dict(ank=(.11, .074, 0), foot=(4, 0), knee=(.05, 0, 1), **ON_HIPS)
REAR = dict(footR=(-4, 54), toesR=48, toesL=0, kneeR=(0, -.6, 1))
still = full(hip=(0, .955, 0), **{**L0, 'toesL': 0, 'toesR': 0})
step_f = full(hip=(0, .86, .16), **{**L0, 'ankL': (.11, .20, .46), 'footL': (4, -8), 'toesL': 0, 'footR': (-4, 22), 'toesR': 18, 'ankR': (-.11, .13, 0)})
deep_f = full(hip=(0, .53, .38), lean=4, **{**L0, 'ankL': (.11, .074, .82), 'ankR': (-.11, .182, -.04), **REAR})
move('forward_lunge', 58, chain(still, .55, step_f, .6, deep_f, .25, deep_f, .5, step_f, .5, still, .35, still,
     .55, mirror(step_f), .6, mirror(deep_f), .25, mirror(deep_f), .5, mirror(step_f), .5, still, .35, still))
step_b = full(hip=(0, .84, -.18), **{**L0, 'ankR': (-.11, .22, -.42), 'footR': (-4, 40), 'toesR': 20, 'toesL': 0})
deep_b = full(hip=(0, .53, -.42), lean=6, **{**L0, 'ankR': (-.11, .182, -.86), **REAR})
move('reverse_lunge', 62, chain(still, .55, step_b, .6, deep_b, .25, deep_b, .5, step_b, .5, still, .35, still,
     .55, mirror(step_b), .6, mirror(deep_b), .25, mirror(deep_b), .5, mirror(step_b), .5, still, .35, still))

BULG = dict(ankL=(.10, .074, .32), footL=(4, 0), kneeL=(.05, 0, 1), ankR=(-.10, .535, -.56), footR=(0, 150), kneeR=(0, -1, .6), **ON_HIPS)
move('bodyweight_bulgarian_split_squat', 62, reps(full(hip=(0, .86, -.02), lean=6, **BULG), full(hip=(0, .53, -.10), lean=14, neck=-5, **BULG), 1.6, .25, 1.3),
     lambda sc, b, k: sc.chair(-.66))

UPON = dict(ankL=(.10, .524, .42), footL=(4, 0), kneeL=(.05, 0, 1), footR=(-4, 0), kneeR=(0, 0, 1))
move('step_up', 62, reps(full(hip=(0, .935, .03), lean=12, neck=-4, ankR=(-.11, .074, 0), hand=(.28, .85, .16), **UPON),
     full(hip=(0, 1.405, .42), lean=0, ankR=(-.10, .56, .30), hand=(.29, 1.31, .46), **UPON), 1.4, .35, 1.7), lambda sc, b, k: sc.chair(.46, back=0))

LAT = dict(knee=(.25, 0, 1), foot=(8, 0), **JOINED)
wide0 = full(hip=(-.10, .955, 0), ankL=(.0, .074, 0), ankR=(-.20, .074, 0), **LAT)
wide1 = full(hip=(.12, .88, -.02), ankL=(.42, .16, 0), ankR=(-.20, .074, 0), lean=8, **LAT)
wide2 = full(hip=(.56, .53, -.24), ankL=(.80, .074, 0), ankR=(-.20, .074, 0), lean=36, neck=-10, head=-6, **{**LAT, 'footL': (18, 0)})
far = lambda p: {**mirror(p), 'hip': (mirror(p)['hip'][0] - .20, *p['hip'][1:]), 'ankL': (0.0, .074, 0.0), 'ankR': tuple(np.add(mirror(p)['ankR'], (-.20, 0, 0)))}
move('lateral_lunge', 14, chain(wide0, .5, wide1, .65, wide2, .25, wide2, .55, wide1, .45, wide0, .3, wide0, .5, far(wide1), .65, far(wide2), .25, far(wide2), .55, far(wide1), .45, wide0, .3, wide0))


def loop(sc, b, k):
    a, c = V(*k['ankL']), V(*k['ankR'])
    h = Y * .12
    sc.band(a + h + V(.058, 0, .02), a + h + V(.02, 0, .066), c + h + V(-.02, 0, .066), c + h + V(-.058, 0, .02), c + h + V(-.02, 0, -.055), a + h + V(.02, 0, -.055), a + h + V(.058, 0, .02), r=.013)


def crab(xl, xr, yl=.074, yr=.074):
    return full(hip=((xl + xr) / 2, .80, -.13), lean=26, neck=-8, head=-5, ankL=(xl, yl, 0), ankR=(xr, yr, 0), foot=(6, 0), knee=(.2, 0, 1), **JOINED)


move('band_lateral_walk', 156, chain(crab(.15, -.15), .25, crab(.32, -.15, .13), .25, crab(.50, -.15), .25, crab(.50, .02, .074, .13), .25, crab(.50, .20), .35,
     crab(.50, .02, .074, .13), .25, crab(.50, -.15), .25, crab(.32, -.15, .13), .25, crab(.15, -.15), .35, crab(.15, -.15)), loop)

land = full(hip=(.42, .74, -.14), lean=34, neck=-12, twist=-8, ankL=(.52, .074, -.03), footL=(4, 0), kneeL=(.1, 0, 1), ankR=(.16, .22, -.46), footR=(0, 50), kneeR=(0, -.4, 1),
            handL=(.56, .98, -.34), handR=(.32, .84, .36), palm=(-1, 0, 0), elbow=(.4, 0, -1))
fly = full(hip=(0, 1.02, -.08), lean=16, neck=-5, ankL=(.30, .30, -.18), ankR=(-.30, .30, -.18), foot=(4, 35), hand=(.50, 1.02, .10), knee=(.1, 0, 1), elbow=(.4, 0, -1))
move('skater_jump', 16, chain(land, .30, fly, .30, mirror(land), .75, mirror(land), .30, fly, .30, land, .75, land))

jump0 = full(hip=(0, .955, 0), ank=(.06, .074, 0), foot=(4, 0), arm=(2, 8, .605), palm=(-1, 0, 0), elbow=(.6, 0, -.6), curl=0)
jump1 = full(hip=(0, .985, 0), ank=(.22, .15, 0), foot=(8, 26), arm=(2, 85, .605), palm=(0, -1, 0), elbow=(.2, 0, -1), curl=0)
jump2 = full(hip=(0, .90, 0), ank=(.38, .074, 0), foot=(14, 0), arm=(2, 164, .605), palm=(-1, 0, 0), elbow=(1, 0, -.2), curl=0)
move('jumping_jack', 156, chain(jump0, .22, jump1, .24, jump2, .10, jump2, .22, jump1, .24, jump0, .12, jump0))

run = full(hip=(0, .965, 0), lean=4, ankL=(.10, .52, .33), footL=(2, 14), kneeL=(0, .4, 1), ankR=(-.09, .135, -.02), footR=(-2, 22), kneeR=(0, 0, 1), how='grip', axis=(0, 1, .3), palm=(-1, 0, 0),
           handL=(.22, 1.05, .10), handR=(-.17, 1.33, .33), elbow=(.25, -.7, -1))
air = full(hip=(0, 1.0, 0), lean=4, ankL=(.10, .28, .10), footL=(2, 30), kneeL=(0, .1, 1), ankR=(-.10, .28, .10), footR=(-2, 30), kneeR=(0, .1, 1), how='grip', axis=(0, 1, .3), palm=(-1, 0, 0),
           handL=(.20, 1.17, .24), handR=(-.20, 1.17, .24), elbow=(.25, -.7, -1))
move('high_knees', 48, chain(run, .2, air, .2, mirror(run), .2, mirror(air), .2, run))

# ---- Charnière de hanche --------------------------------------------------------------------------------
BEND = dict(ank=(.13, .074, 0), foot=(6, 0), knee=(.1, 0, 1))
move('bodyweight_good_morning', 112, reps(full(hip=(0, .952, 0), lean=2, **BEND, **NAPE), full(hip=(0, .90, -.21), lean=76, neck=-6, **BEND, **NAPE), 1.7, .25, 1.3))


def yoke(sc, b, k):
    q = lambda *p: b.world('spine01', V(*p))
    a, c = hands(b)
    sc.band(V(.10, .03, .06), a, q(.13, 1.52, -.03), q(.06, 1.525, -.095), q(-.06, 1.525, -.095), q(-.13, 1.52, -.03), c, V(-.10, .03, .06), r=.013)


STRAPS = dict(how='grip', ref='chest', hand=(.17, 1.40, .17), axis=(0, 1, -.2), palm=(-1, 0, 0), elbow=(.4, -1, 0))
move('band_good_morning', 114, reps(full(hip=(0, .90, -.21), lean=74, neck=-10, head=-6, **BEND, **STRAPS), full(hip=(0, .952, 0), lean=2, **BEND, **STRAPS), 1.3, .3, 1.8), yoke)

ONE = dict(ankL=(.05, .074, 0), footL=(4, 0), kneeL=(.05, 0, 1), kneeR=(0, 0, 1), curl=.2, palm=(-1, 0, 0))
move('single_leg_rdl', 112, reps(full(hip=(-.05, .952, 0), legR=(-14, 2, .80), plantarR=4, hand=(.27, .82, .05), **ONE),
     full(hip=(-.05, .91, -.12), lean=80, neck=-8, legR=(-94, 2, .885), plantarR=18, hand=(.21, .40, .36), **{**ONE, 'kneeR': (0, -1, .2)}), 1.8, .3, 1.4))


def swing(sc, b, k):
    a, c = hands(b)
    s = (b.at('upperarm01.L') + b.at('upperarm01.R')) / 2
    sc.kettlebell((a + c) / 2, X, unit((a + c) / 2 - s), .095)


BELL = dict(ank=(.24, .074, 0), foot=(18, 0), knee=(.3, 0, 1), how='grip', axis=(1, 0, 0), elbow=(1, -.1, -.3))
move('kettlebell_swing', 72, chain(full(hip=(0, .74, -.26), lean=62, neck=-16, head=-8, hand=(.045, .56, -.12), palm=(0, 0, -1), **BELL), .38,
     full(hip=(0, .90, -.06), lean=20, neck=-4, hand=(.045, .86, .36), palm=(0, -.6, -1), **BELL), .34, full(hip=(0, .925, .03), lean=-3, hand=(.045, 1.36, .56), palm=(0, -1, 0), **BELL), .14,
     full(hip=(0, .925, .03), lean=-3, hand=(.045, 1.35, .56), palm=(0, -1, 0), **BELL), .38, full(hip=(0, .90, -.08), lean=26, neck=-5, hand=(.045, .82, .32), palm=(0, -.6, -1), **BELL), .38,
     full(hip=(0, .74, -.26), lean=62, neck=-16, head=-8, hand=(.045, .56, -.12), palm=(0, 0, -1), **BELL)), swing)


def kick(sc, b, k):
    p = sc.tower(0, .78, .16, turn=180)
    sc.band(p, b.at('foot.R') + V(0, .06, .05), r=.007)
    a = b.at('foot.R')
    q = unit(b.at('lowerleg01.R') - a)
    sc.add(cyl(a + q * .03, a + q * .085, .058, 18), dark=1)


KICK = dict(ankL=(.10, .074, .02), footL=(4, 0), kneeL=(.05, 0, 1), kneeR=(0, 0, 1), how='grip', hand=(.12, 1.13, .72), axis=(0, 1, 0), palm=(-1, 0, 0), elbow=(.6, -1, -.2))
move('cable_kickback', 112, reps(full(hip=(0, .935, -.04), lean=20, neck=-6, legR=(12, 0, .74), plantarR=-8, **KICK), full(hip=(0, .935, -.02), lean=26, neck=-8, legR=(-46, 0, .87), plantarR=8, **KICK), 1.2, .35, 1.6), kick)

# ---- Fessiers et ischios au sol -------------------------------------------------------------------------
def thrust(sc, b, k):
    sc.bench(-.52, h=.42)
    p = b.world('root', V(0, 1.00, .175))
    sc.dumbbell(p, X)


LAP = dict(how='grip', ref='hip', hand=(.055, 1.00, .175), axis=(1, 0, 0), palm=(0, 0, -1), elbow=(1, .3, .2), ank=(.15, .074, .44), foot=(8, 0), knee=(.15, 1, .3))
move('dumbbell_hip_thrust', 64, reps(full(hip=(0, .20, -.12), lean=-51, neck=18, **LAP), full(hip=(0, .47, .00), lean=-86, neck=22, **LAP), 1.2, .4, 1.6), thrust)

BACK = dict(how='flat', hand=(.30, .045, -.10), dir=(.1, 0, 1), palm=(0, -1, 0), elbow=(1, .3, 0))
move('sliding_leg_curl', 68, reps(full(hip=(0, .20, .0), lean=-101, neck=12, ank=(.09, .075, .87), plantar=0, knee=(0, 1, 0), **BACK), full(hip=(0, .42, -.115), lean=-132, neck=40, ank=(.09, .075, .26), plantar=-14, knee=(0, 1, .2), **BACK), 1.6, .25, 1.9),
     lambda sc, b, k: [sc.mat(-.35, length=1.15), [sc.add(box(V(g * .09, .012, k['ankL'][2] - .01), (.13, .022, .16)), dark=2) for g in (-1, 1)]])


def nordic(a):
    hip = V(0, .13, 0) + up(a, .443)
    return full(hip=tup(hip), lean=a, neck=-a * .1, ank=(.10, .13, -.445), plantar=66, knee=(0, -.2, 1), how='flat', ref='chest', hand=(.17, 1.27, .27), dir=(0, 1, .25), palm=(0, 0, 1), elbow=(.6, -1, 0))


def pinned(sc, b, k):
    sc.add(box(V(0, .025, .02), (.56, .05, .34)))
    for g in (-1, 1):
        sc.add(cyl(V(g * .30, 0, -.43), V(g * .30, .26, -.43), .02, 14), box(V(g * .30, .015, -.43), (.06, .03, .34)))
    sc.add(cyl(V(-.32, .245, -.43), V(.32, .245, -.43), .045))


move('nordic_curl', 66, reps(nordic(2), nordic(64), 2.6, .2, 1.2), pinned)


def ankles_band(sc, b, k):
    sc.mat(-.02)
    a, c = V(*k['ankL']), V(*k['ankR'])
    sc.pole(0, -1.62, h=.75)
    sc.band(V(.02, .12, -1.60), a + V(.05, .03, .02), a + V(0, .03, .062), c + V(0, .03, .062), c + V(-.05, .03, .02), V(-.02, .12, -1.60), r=.012)


PRONE = dict(lean=90, neck=-6, how='flat', hand=(.10, .035, .74), dir=(-1, 0, .1), palm=(0, -1, 0), elbow=(1, 0, .1))
def heel(a):
    """Le genou reste posé, la cheville tourne autour."""
    return full(hip=(0, .145, .10), ank=(.09, .08 + .449 * np.sin(np.radians(a)), -.338 - .449 * np.cos(np.radians(a))), plantar=50 - a * .4, knee=(0, -1, -a / 60), **PRONE)


move('band_leg_curl', 62, chain(heel(2), .35, heel(28), .35, heel(62), .5, heel(104), .3, heel(104), .7, heel(62), .5, heel(28), .5, heel(2), .4, heel(2)), ankles_band)

# ---- Mollets --------------------------------------------------------------------------------------------
def tiptoe(pitch, h=.16, **k):
    a = V(0, h + .028, .10) + rot(X, pitch) @ V(0, .046, -.125)
    ank = (.10, a[1], a[2])
    return full(hip=(0, a[1] + .883, a[2]), **{'ank': ank, 'foot': (3, pitch), 'toes': pitch * .92, 'knee': (0, 0, 1), 'handR': (-.24, 1.42, .50), 'howR': 'flat', 'dirR': (0, 1, 0), 'palmR': (0, 0, 1), 'elbowR': (-.4, -1, 0), **k})


def edge(sc, b, k):
    sc.add(box(V(0, .08, .20), (.62, .16, .30)))
    sc.wall(.52, h=1.95, width=.95)


move('bodyweight_calf_raise', 128, reps(tiptoe(-20), tiptoe(44), 1.0, .4, 1.6), edge)
FREE = dict(ankR=(-.12, .56, -.30), plantarR=25)
one_leg = lambda p: {**tiptoe(p), 'hip': (-.06, *tiptoe(p)['hip'][1:]), 'ankL': (.045, *tiptoe(p)['ankL'][1:]), 'ankR': (-.13, tiptoe(p)['ankL'][1] + .28, -.30), 'plantarR': 25}
move('single_leg_calf_raise', 128, reps(one_leg(-20), one_leg(44), 1.0, .4, 1.6), edge)

# ---- Pompes ---------------------------------------------------------------------------------------------
def plank(a, yaw=0, x=0, **k):
    """Le corps d'une seule ligne, de la pointe des pieds aux épaules, à a degrés du sol."""
    foot = V(x, .19, -.88)
    hip = foot + rot(Y, yaw) @ up(90 - a, .884)
    return full(**{'hip': tup(hip), 'yaw': yaw, 'lean': 90 - a, 'neck': -5, 'ank': (.07, .19, -.88), 'foot': (0, 74), 'toes': 70, 'knee': (0, -1, 0), **FLOOR, 'hand': (.29, .018, .40), **k})


mat = lambda sc, b, k: sc.mat(-.05)


def strap(sc, b, k):
    sc.mat(-.05)
    q = lambda *p: b.world('spine01', V(*p))
    a, c = hands(b)
    s, t = b.at('lowerarm01.L'), b.at('lowerarm01.R')
    sc.band(a - Y * .005, s + V(.05, .02, 0), q(.235, 1.37, -.075), q(.12, 1.355, -.135), q(-.12, 1.355, -.135), q(-.235, 1.37, -.075), t + V(-.05, .02, 0), c - Y * .005, r=.014)


move('band_push_up', 50, reps(plank(15.4), plank(1.6), 1.6, .2, 1.2), strap)
DIAMOND = dict(hand=(.052, .018, .34), dir=(-.55, 0, 1), elbow=(.55, .2, -1))
move('diamond_push_up', 50, reps(plank(15.4, **DIAMOND), plank(2.6, **DIAMOND), 1.6, .2, 1.2), mat)
ARCH = dict(hand=(.56, .018, .36), dir=(1, 0, .35), elbow=(.3, .3, -1))
low = plank(2.6, yaw=11, x=.03, **ARCH)
move('archer_push_up', (28, 14), chain(plank(13.8, **ARCH), 1.5, low, .2, low, 1.1, plank(13.8, **ARCH), .3, plank(13.8, **ARCH), 1.5, mirror(low), .2, mirror(low), 1.1, plank(13.8, **ARCH), .3, plank(13.8, **ARCH)), mat)


def kneeling(a):
    hip = V(0, .062, -.42) + up(90 - a, .443)
    return full(hip=tup(hip), lean=90 - a, neck=-5, ank=(.09, .30, -.80), plantar=40, knee=(0, -1, -.3), **FLOOR, hand=(.29, .018, .38))


move('knee_push_up', 50, reps(kneeling(33.5), kneeling(11), 1.6, .2, 1.2), lambda sc, b, k: sc.mat(0, length=1.7))

PIKE = dict(ank=(.10, .18, -.52), foot=(0, 48), toes=48, knee=(0, 0, 1), **FLOOR)
move('pike_push_up', 62, reps(full(hip=(0, .895, -.09), lean=143, neck=0, **PIKE, hand=(.24, .018, .38)), full(hip=(0, .755, .05), lean=153, neck=-6, **PIKE, hand=(.24, .018, .38)), 1.6, .2, 1.2), mat)


def upside(y):
    return full(hip=(0, y, .03), lean=180, neck=-6, ank=(.06, y + .88, .075), plantar=28, knee=(0, 0, -1), how='flat', hand=(.30, .018, -.03), dir=(.12, 0, 1), palm=(0, -1, 0), elbow=(1, 0, -.9))


move('wall_handstand_push_up', 116, reps(upside(1.045), upside(.845), 1.7, .25, 1.3), lambda sc, b, k: sc.wall(.20, h=2.05, width=1.0))

# ---- Épaules --------------------------------------------------------------------------------------------
def press(sc, b, k):
    p = np.clip((k['handL'][1] - 1.38) / .67, 0, 1)
    sc.kettlebell(b.info['handL'], b.info['axisL'], V(.75, -.55, .25) * (1 - p) + V(.30, -.35, -1) * p, .085)


SIDE_HIP = {n + 'R': v for n, v in {**ON_HIPS, 'hand': (-.178, 1.03, .03), 'dir': (.35, -.55, .75), 'palm': (1, 0, 0), 'elbow': (-1, .1, -.8)}.items()}
move('kettlebell_press', 28, reps(full(handL=(.21, 1.38, .17), howL='grip', axisL=(1, 0, .75), palmL=(-.6, 0, .5), elbowL=(.35, -1, .15), **SIDE_HIP),
     full(handL=(.25, 2.05, .01), howL='grip', axisL=(1, 0, .15), palmL=(0, 0, 1), elbowL=(1, -.3, .3), **SIDE_HIP), 1.3, .35, 1.7), press)


def underfoot(sc, b, k):
    for h, g in zip(hands(b), (1, -1)):
        x = k['ankL' if g > 0 else 'ankR'][0]
        sc.band(h, V(x + g * .035, .05, .05), V(x, .012, .05), r=.012)
    sc.band(V(k['ankL'][0], .012, .05), V(k['ankR'][0], .012, .05), r=.012)


BAR = dict(how='grip', axis=(1, 0, 0), palm=(0, 0, 1))
move('band_overhead_press', 30, reps(full(hand=(.27, 1.45, .10), elbow=(.35, -1, .15), **BAR), full(hand=(.22, 2.05, .02), elbow=(1, -.3, .2), **BAR), 1.3, .35, 1.7), underfoot)
RAISE = dict(how='grip', axis=(0, 0, 1), elbow=(.2, .1, -1))
move('band_lateral_raise', 14, reps(full(arm=(8, 9, .60), palm=(-1, 0, 0), **RAISE), full(arm=(8, 88, .60), palm=(-.2, -1, 0), **RAISE), 1.2, .35, 1.8), underfoot)


def low_pulley(sc, b, k):
    p = sc.tower(-1.02, .20, .16, turn=90)
    sc.band(p, b.info['handL'], r=.007)
    sc.add(cyl(b.info['handL'] - Z * .055, b.info['handL'] + Z * .055, .016, 12), dark=2)


move('cable_lateral_raise', 12, reps(full(armL=(20, -9, .60), palmL=(-1, 0, 0), howL='grip', axisL=(0, 0, 1), elbowL=(.3, .1, -1), **SIDE_HIP),
     full(armL=(20, 88, .60), palmL=(-.2, -1, 0), howL='grip', axisL=(0, 0, 1), elbowL=(.2, .1, -1), **SIDE_HIP), 1.2, .35, 1.8), low_pulley)


def raiser(sc, b, k):
    sc.add(box(V(0, .43, -.02), (.36, .07, .40)), box(V(0, .97, -.185), (.30, .62, .07)), box(V(0, .20, -.02), (.09, .40, .09)), box(V(0, .025, -.05), (.50, .05, .75)),
           box(V(0, .70, -.29), (.09, 1.36, .09)), box(V(0, 1.36, -.24), (.66, .06, .06)))
    for s, g in (('L', 1), ('R', -1)):
        e = b.at(f'lowerarm01.{s}')
        piv = V(g * .31, 1.06, -.24)
        d = unit(V(e[0] - g * .21, e[1] - 1.03, 0))
        n = V(g * -d[1], g * d[0], 0) if g * -d[1] > 0 else V(-g * -d[1], -g * d[0], 0)
        pad = e + n * g * .085 if False else e + V(-d[1], d[0], 0) * g * .085
        end = V(pad[0], pad[1], -.24)
        sc.add(cyl(V(g * .31, 1.36, -.24), piv, .02, 14), cyl(piv, end, .02, 14), cyl(end, pad + Z * .17, .018, 14), cyl(pad - Z * .06, pad + Z * .16, .042, 18))


SIT = dict(hip=(0, .56, 0), ank=(.17, .074, .43), foot=(8, 0), knee=(.1, 1, .5))
move('machine_lateral_raise', 26, reps(full(**SIT, how='grip', hand=(.27, .80, .33), axis=(1, 0, 0), palm=(0, -1, 0), elbow=(.05, -1, -.5)), full(**SIT, how='grip', hand=(.52, 1.06, .33), axis=(1, 0, 0), palm=(0, -1, 0), elbow=(1, .1, -.35)), 1.2, .35, 1.8), raiser)

# ---- Pectoraux, triceps, biceps -------------------------------------------------------------------------
def behind(sc, b, k):
    sc.pole(0, -1.25, h=1.75)
    for h, g in zip(hands(b), (1, -1)):
        sc.band(V(g * .03, 1.33, -1.24), h, r=.011)


GR = dict(how='grip', axis=(0, 1, 0))
move('band_fly', 38, reps(full(arm=(82, 72, .57), palm=(-.3, 0, 1), elbow=(.3, -.3, -1), **GR), full(arm=(82, -13, .57), palm=(-1, 0, 0), elbow=(1, -.4, 0), **GR), 1.3, .35, 1.8), behind)


def overhead(z):
    def f(sc, b, k):
        sc.rig(2.12, z, .62)
        for h, g in zip(hands(b), (1, -1)):
            sc.band(V(g * .02, 2.11, z), h, r=.012)
    return f


move('band_pushdown', 132, reps(full(lean=9, neck=-3, hip=(0, .955, -.03), hand=(.10, 1.20, .40), palm=(-1, 0, 0), elbow=(.15, -.2, -1), **GR), full(lean=9, neck=-3, hip=(0, .955, -.03), hand=(.17, .83, .20), palm=(-1, 0, 0), elbow=(.15, 0, -1), **GR), 1.1, .35, 1.7), overhead(.46))
move('band_curl', 34, reps(full(how='grip', axis=(1, 0, 0), hand=(.25, .85, .11), palm=(0, .1, 1), elbow=(.1, -.3, -1)), full(how='grip', axis=(1, 0, 0), hand=(.24, 1.34, .27), palm=(0, 1, -.6), elbow=(.05, -1, -.5)), 1.3, .3, 1.8), underfoot)


def curls(sc, b, k):
    sc.bench(-.06, h=.44, length=1.0)
    for h in hands(b):
        sc.dumbbell(h, X)


LEAN = dict(hip=(0, .56, -.05), lean=47, neck=-14, head=-6, spine=10, ank=(.17, .074, .36), foot=(6, 0), knee=(.1, 1, .5), how='grip', axis=(1, 0, 0), palm=(0, 1, 0), elbow=(.2, -.7, -1))
move('wrist_curl', 58, reps(full(**LEAN, hand=(.17, .575, .50), bend=48), full(**LEAN, hand=(.17, .70, .47), bend=-52), 1.0, .35, 1.5), curls)

# ---- Tirages --------------------------------------------------------------------------------------------
def table(sc, b, k):
    sc.mat(.20, length=2.0)
    sc.add(box(V(0, .80, .48), (1.15, .045, 1.05)), shadow=False)
    for i in (-.52, .52):
        for j in (.02, .94):
            sc.add(box(V(i, .39, j), (.055, .78, .055)), shadow=False)


EDGE = dict(ank=(.13, .074, .74), foot=(6, 0), knee=(.1, 1, 0), how='grip', axis=(1, 0, 0), palm=(0, 0, 1), hand=(.25, .80, -.06), elbow=(.35, -1, .1))
move('table_row', (64, 3), reps(full(hip=(0, .155, .36), lean=-87, neck=8, **EDGE), full(hip=(0, .36, .34), lean=-69, neck=6, **EDGE), 1.2, .35, 1.7), table)


def leaning(a, hand):
    ank = V(0, .074, .26)
    hip = ank + up(-a, .885)
    return full(hip=tup(hip), lean=-a, neck=6, ank=(.12, .074, .26), foot=(4, 0), knee=(0, 0, 1), how='grip', hand=hand, axis=(0, 1, .2), palm=(-1, 0, 0), elbow=(.4, -.7, -1))


def towel(sc, b, k):
    sc.pole(0, .52, h=1.9)
    a, c = hands(b)
    sc.band(a - Y * .10, a, V(.045, 1.20, .52), V(0, 1.20, .565), V(-.045, 1.20, .52), c, c - Y * .10, r=.02)


move('towel_row', 116, reps(leaning(38, (.09, 1.17, -.02)), leaning(17, (.17, 1.20, .03)), 1.2, .35, 1.7), towel)


def sole(sc, b, k):
    sc.mat(.35, length=1.5)
    for h, g in zip(hands(b), (1, -1)):
        sc.band(h, V(g * .09, .13, .955), r=.012)
    sc.band(V(.09, .13, .955), V(-.09, .13, .955), r=.012)


LONG = dict(ank=(.09, .085, .86), plantar=-4, knee=(0, 1, 0), hip=(0, .12, 0), how='grip', axis=(0, 1, .3), palm=(-1, 0, 0), elbow=(.25, -.1, -1))
move('band_row', 112, reps(full(**LONG, lean=10, neck=-4, hand=(.12, .47, .62)), full(**LONG, lean=-5, hand=(.23, .36, .10)), 1.2, .35, 1.7), sole)

GRAB = dict(how='grip', axis=(1, 0, 0), palm=(0, 0, 1), elbow=(.55, -1, .15))
B = 2.15


def stool(sc, b, k):
    sc.rig(B)
    sc.chair(.24, back=0)


UPB = dict(hand=(.27, B, 0), **GRAB, knee=(0, 0, 1))
ON = dict(ank=(.09, .60, .17), foot=(0, 40), toes=36)
OFF = dict(ank=(.08, .62, -.36), foot=(0, 80), toes=0)
top = full(hip=(0, 1.475, -.07), lean=-4, neck=-4, **ON, **UPB)
top2 = full(hip=(0, 1.475, -.07), lean=-4, neck=-4, ank=(.08, 1.08, -.40), foot=(0, 80), toes=0, **UPB)
hang = full(hip=(0, 1.055, -.01), lean=0, **OFF, **UPB)
hang2 = full(hip=(0, 1.055, -.01), lean=0, **ON, **UPB)
move('negative_pull_up', 150, chain(top, .55, top2, 3.0, hang, .3, hang, .55, hang2, .9, top, .3, top), stool)


def assisted(sc, b, k):
    sc.rig(2.22, 0, .60)
    y = b.at('lowerleg01.L')[1] - .085
    sc.add(box(V(0, y, -.20), (.42, .06, .52)), box(V(0, y - .05, .26), (.07, .05, .50)), box(V(0, 1.05, .52), (.10, 2.10, .09)), box(V(0, .025, .16), (.50, .05, .95)), box(V(0, 2.2, .26), (.07, .05, .52)))


KN = dict(hand=(.28, 2.22, 0), **GRAB, plantar=60, knee=(0, -1, .5))
move('assisted_pull_up', 146, reps(full(hip=(0, 1.115, -.01), ank=(.10, .685, -.43), **KN), full(hip=(0, 1.55, -.07), lean=-4, neck=-4, ank=(.10, 1.12, -.49), **KN), 1.3, .3, 1.9), assisted)

KNEEL = dict(hip=(0, .505, -.01), ank=(.10, .085, -.445), plantar=62, knee=(0, -.2, 1))
move('band_lat_pulldown', 146, reps(full(**KNEEL, hand=(.15, 1.55, .10), **{**GRAB, 'elbow': (.6, -.6, .3)}), full(**KNEEL, spine=-6, hand=(.29, 1.05, .10), **{**GRAB, 'elbow': (.35, -1, -.25)}), 1.2, .35, 1.8),
     lambda sc, b, k: [sc.mat(-.2, length=1.1), overhead(.10)(sc, b, k)])


def bar(sc, b, k):
    sc.rig(2.25)


HG = dict(hand=(.24, 2.25, 0), how='grip', axis=(1, 0, 0), palm=(0, 0, 1), elbow=(.6, -.4, .2), knee=(0, 0, 1))
move('dead_hang', 30, reps(full(hip=(0, 1.14, -.012), shrug=4, lean=-1, ank=(.07, .262, -.03), plantar=30, **HG), full(hip=(0, 1.145, .012), shrug=4, lean=1, ank=(.07, .267, .01), plantar=30, **HG), 1.8, .1, 1.8, .1), bar)
move('hanging_knee_raise', 52, reps(full(hip=(0, 1.14, 0), shrug=4, ank=(.07, .262, -.02), plantar=26, **HG), full(hip=(0, 1.17, .07), shrug=4, lean=-24, spine=26, ank=(.08, .97, .40), plantar=12, **{**HG, 'knee': (0, 1, .6)}), 1.2, .35, 1.7), bar)

# ---- Dos au sol -----------------------------------------------------------------------------------------
FACE = dict(hip=(0, .145, -.12), lean=90, ank=(.10, .085, -1.0), plantar=52, knee=(0, -1, 0), how='flat', dir=(.45, 0, 1), palm=(-1, 0, 0), elbow=(1, 0, -.2))
move('prone_y_raise', (66, 24), reps(full(**FACE, neck=-4, hand=(.56, .06, .96)), full(**{**FACE, 'dir': (.45, .25, 1)}, neck=-8, spine=-6, hand=(.56, .36, .92)), 1.1, .7, 1.4), mat)
swim = full(**{**FACE, 'dir': (.1, .25, 1), 'palm': (0, -1, 0), 'ankL': (.10, .13, -1.0), 'ankR': (-.10, .30, -.975)}, neck=-14, spine=-14, handL=(.23, .40, .96), handR=(-.23, .15, 1.00))
move('prone_swimmer', (62, 18), chain(swim, .5, mirror(swim), .5, swim), mat)

FOURS = dict(hip=(0, .50, -.25), lean=84, neck=-6, how='flat', elbow=(.6, .2, -1), dir=(0, 0, 1), palm=(0, -1, 0), hand=(.20, .018, .22), ank=(.10, .085, -.69), plantar=62, knee=(0, -1, .3))
square = full(**FOURS)
reach = full(**{**FOURS, 'handL': (.19, .61, .82), 'palmL': (-1, 0, 0), 'ankR': (-.10, .54, -1.13), 'plantarR': 25, 'kneeR': (0, -1, 0)})
move('bird_dog', 62, chain(square, 1.1, reach, .5, reach, 1.1, square, .3, square, 1.1, mirror(reach), .5, mirror(reach), 1.1, square, .3, square), mat)

# ---- Gainage --------------------------------------------------------------------------------------------
SUPINE = dict(hip=(0, .115, 0), lean=-90)
UNDER = dict(how='flat', hand=(.12, .045, .02), dir=(-.2, 0, 1), palm=(0, -1, 0), elbow=(1, .2, 0))
move('lying_leg_raise', 64, reps(full(**SUPINE, **UNDER, leg=(88, 3, .885), plantar=25, knee=(0, 1, 0)), full(**SUPINE, **UNDER, leg=(172, 3, .885), plantar=15, knee=(0, .15, -1)), 1.3, .3, 1.9), mat)


def hollow(d):
    return full(hip=(0, .118, 0), lean=-90, spine=26, neck=14, knee=(0, 1, 0), ank=(.05, .30 + d, .865), plantar=32, how='flat', hand=(.13, .40 + d, -.99), dir=(0, .2, -1), palm=(0, 1, 0), elbow=(1, .2, 0))


move('hollow_hold', 66, reps(hollow(0), hollow(.025), 1.5, .2, 1.5, .2), mat)

RSIDE = dict(howR='flat', handR=(-.50, .05, .30), dirR=(.1, 0, 1), palmR=(0, -1, 0), elbowR=(0, -1, -.6))
move('side_lying_adduction', 10, reps(full(hip=(0, .165, 0), roll=57, neck=6, side=0, **RSIDE, howL='flat', handL=(-.18, .03, .30), dirL=(-.3, 0, 1), palmL=(0, -1, 0), elbowL=(.6, 1, .2), ankL=(.46, .10, .30), footL=(20, 0), kneeL=(-.1, 1, .5), ankR=(.885, .10, 0), plantarR=-5, kneeR=(0, 0, 1)),
     full(hip=(0, .165, 0), roll=57, neck=6, side=0, **RSIDE, howL='flat', handL=(-.18, .03, .30), dirL=(-.3, 0, 1), palmL=(0, -1, 0), elbowL=(.6, 1, .2), ankL=(.46, .10, .30), footL=(20, 0), kneeL=(-.1, 1, .5), ankR=(.83, .36, 0), plantarR=-5, kneeR=(0, 0, 1)), 1.1, .35, 1.6),
     lambda sc, b, k: sc.mat(0, .05, along='x'))

COP = dict(handR=(-.47, .06, .30), howR='flat', dirR=(.1, 0, 1), palmR=(0, -1, 0), elbowR=(0, -1, -.6), ankL=(.84, .53, 0), plantarL=0, kneeL=(0, 0, 1), kneeR=(0, 0, 1), plantarR=-5, howL='flat', handL=(-.05, .30, .09), dirL=(1, 0, .2), palmL=(0, 0, -1), elbowL=(-.2, 1, .3))
cop0 = full(hip=(-.02, .165, 0), roll=56, **{**COP, 'refL': 'hip', 'handL': (.17, 1.02, .05), 'dirL': (-.35, -.55, .75), 'palmL': (-1, 0, 0), 'elbowL': (1, .1, -.8)}, ankR=(.80, .11, .02))
cop1 = full(hip=(0, .50, 0), roll=90, **{**COP, 'refL': 'hip', 'handL': (.17, 1.02, .05), 'dirL': (-.35, -.55, .75), 'palmL': (-1, 0, 0), 'elbowL': (1, .1, -.8)}, ankR=(.74, .41, .02))
move('copenhagen_plank', 10, reps(cop0, cop1, 1.0, 2.2, 1.0, .5), lambda sc, b, k: [sc.mat(0, -.25, length=1.5, along='x'), sc.chair(0, 1.02, back=1, turn=90)])


def pallof(sc, b, k):
    sc.pole(-1.15, .30, h=1.75)
    a, c = hands(b)
    sc.band(V(-1.13, 1.30, .30), (a + c) / 2, r=.012)


PAL = dict(hip=(0, .93, -.03), ank=(.19, .074, 0), foot=(8, 0), knee=(.2, 0, 1), how='grip', axis=(0, 1, 0), palm=(-1, 0, 0))
move('pallof_press', 30, reps(full(**PAL, hand=(.03, 1.30, .22), elbow=(1, -.7, -.3)), full(**PAL, hand=(.03, 1.32, .60), elbow=(1, -.5, 0)), 1.1, .6, 1.4), pallof)

crouch = lambda **k: full(hip=(0, .43, -.20), lean=58, neck=-12, ank=(.15, .11, -.08), foot=(10, 18), toes=16, knee=(.3, 0, 1), **{**FLOOR, 'elbow': (.3, 0, -1)}, hand=(.19, .018, .38), **k)
OPEN = dict(how='flat', dir=(0, -1, .1), palm=(-1, 0, 0), elbow=(.4, 0, -1), hand=(.29, .85, .06))
b_up = full(hip=(0, .955, -.03), ank=(.13, .074, -.05), foot=(8, 0), toes=0, **OPEN)
b_jump = full(hip=(0, 1.13, 0), ank=(.12, .27, -.03), foot=(4, 46), toes=0, how='flat', dir=(0, 1, 0), palm=(-1, 0, 0), elbow=(1, 0, -.1), hand=(.20, 2.18, .03))
wide_plank = lambda a: plank(a, hand=(.24, .018, .39))
move('burpee', 62, chain(b_up, .5, crouch(), .4, wide_plank(15.4), .4, wide_plank(1.4), .15, wide_plank(1.4), .4, wide_plank(15.4), .4, crouch(), .4, b_jump, .4, b_up, .2, b_up), lambda sc, b, k: None)

BEAR = dict(hip=(0, .56, -.27), lean=88, neck=-6, how='flat', dir=(0, 0, 1), palm=(0, -1, 0), elbow=(.6, .2, -1), foot=(0, 58), toes=58, knee=(0, -1, .6))
paw = lambda a, u, v, w: full(**BEAR, handL=(.20, .018 + u, .24 + a), handR=(-.20, .018 + v, .24 - a), ankL=(.10, .185 + v, -.62 - a * .8), ankR=(-.10, .185 + u, -.62 + a * .8), side=w)
move('bear_crawl', 60, chain(paw(-.10, 0, 0, 0), .28, paw(0, .07, 0, 0), .28, paw(.10, 0, 0, 0), .28, paw(0, 0, .07, 0), .28, paw(-.10, 0, 0, 0)), mat)

# ---- Filmés du mauvais côté dans les vidéos d'origine : on n'y voit pas le muscle qui travaille -----------
move('lateral_raise', 14, reps(full(arm=(8, 9, .60), palm=(-1, 0, 0), **RAISE), full(arm=(8, 88, .60), palm=(-.2, -1, 0), **RAISE), 1.2, .35, 1.8),
     lambda sc, b, k: [sc.dumbbell(h, unit(V(0, 0, 1))) for h in hands(b)])
HOLDS = dict(how='grip', axis=(1, 0, 0), palm=(0, 0, -1), elbow=(.4, -.2, -1))
move('barbell_shrug', 152, reps(full(hand=(.27, .845, .13), shrug=-6, **HOLDS), full(hand=(.27, .905, .13), shrug=16, **HOLDS), .9, .6, 1.4),
     lambda sc, b, k: sc.barbell((hands(b)[0] + hands(b)[1]) / 2))


def apart(sc, b, k):
    a, c = hands(b)
    sc.band(a, c, r=.012)


move('band_pull_apart', 150, reps(full(arm=(88, 8, .585), palm=(0, -1, 0), scap=0, **{**GR, 'axis': (1, 0, 0), 'elbow': (.6, -1, 0)}), full(arm=(88, 82, .585), palm=(0, -1, 0), scap=16, **{**GR, 'axis': (0, 0, 1), 'elbow': (0, -1, -.4)}), 1.2, .5, 1.6), apart)


def bars(sc, b, k):
    for g in (-1, 1):
        sc.add(cyl(V(g * .28, 1.10, -.32), V(g * .28, 1.10, .50), .018), cyl(V(g * .28, 0, .44), V(g * .28, 1.10, .44), .02, 14), cyl(V(g * .28, 0, -.26), V(g * .28, 1.10, -.26), .02, 14),
               box(V(g * .28, .02, .09), (.06, .04, .95)))
    sc.add(cyl(V(-.28, .30, .44), V(.28, .30, .44), .016, 14))


DIP = dict(how='grip', hand=(.28, 1.10, 0), axis=(0, 0, 1), palm=(-1, 0, 0), elbow=(.15, 0, -1), knee=(0, -.3, 1), plantar=35)
move('upright_dip', 138, reps(full(hip=(0, 1.165, -.02), lean=2, ank=(.05, .775, -.42), **DIP), full(hip=(0, .885, .0), lean=7, neck=-2, ank=(.05, .50, -.40), **DIP), 1.7, .25, 1.2), bars)
