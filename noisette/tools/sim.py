"""NOISETTE : un robot joue chaque poêle avec la même physique que l'app (Game.swift).

Il vérifie que chaque niveau se termine et écrit dans Levels.json les temps des étoiles :
trois étoiles = temps du robot x 1,25 ; deux étoiles = temps du robot x 2. À relancer après tout changement de niveau
ou de constante physique : python3 noisette/tools/sim.py
"""
import json
import math
import os
import random
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, "..", "Noisette", "Levels.json")

# Les mêmes constantes que dans Game.swift
N = 128
CELL = 2.0 / N
R0 = 0.23           # rayon du beurre au départ
MELT = 0.42         # part du rayon perdue quand tout est nappé
BODY = 0.70         # rayon de collision = BODY x rayon
GRAV = 3.2          # accélération à inclinaison maximale
FRICTION_DRY = 1.9
FRICTION_WET = 1.1
RIDGE = 3.5         # frottement multiplié en travers des rainures
BOUNCE = 0.35
DONE = 0.992        # part nappée qui termine le niveau
STEP = 1.0 / 120
LEAD = 0.22        # robot : anticipation de l'élan
GAIN = 40.0        # robot : raideur du pilotage


def wall(level, x, y):
    """Distance signée au bord de la poêle (négative dedans). Une seule forme : la distance est exacte."""
    s = level["shape"]
    if s["k"] == "c":
        return np.hypot(x - s["x"], y - s["y"]) - s["r"]
    qx = np.abs(x - s["x"]) - (s["w"] - s["rad"])
    qy = np.abs(y - s["y"]) - (s["h"] - s["rad"])
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - s["rad"]


def sdf(level, x, y):
    """La poêle moins les obstacles immobiles (ceux qui roulent ne retirent aucune case)."""
    d = wall(level, x, y)
    for b in level.get("bumps", []):
        if not b.get("orbit"):
            d = np.maximum(d, b["r"] - np.hypot(x - b["x"], y - b["y"]))
    return d


def bump_at(b, t):
    """Position et vitesse d'un obstacle à l'instant t (il tourne autour du centre s'il a une orbite)."""
    w = b.get("orbit", 0.0)
    if not w:
        return b["x"], b["y"], 0.0, 0.0
    c, s = math.cos(w * t), math.sin(w * t)
    x, y = b["x"] * c - b["y"] * s, b["x"] * s + b["y"] * c
    return x, y, -w * y, w * x


def build_mask(level):
    """Les cases que le beurre peut napper : à portée d'un centre atteignable depuis le départ."""
    c = (np.arange(N) + 0.5) * CELL - 1
    X, Y = np.meshgrid(c, c)
    D = sdf(level, X, Y)
    inside = D < 0
    rmin = R0 * (1 - MELT)
    ok = D <= -(rmin * BODY + 0.5 * CELL)
    sx, sy = level["start"]
    si, sj = int((sy + 1) / CELL), int((sx + 1) / CELL)
    assert ok[si, sj], "départ hors de la zone libre"
    seen = np.zeros_like(ok)
    stack = [(si, sj)]
    seen[si, sj] = True
    while stack:
        i, j = stack.pop()
        for a, b in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1)):
            if 0 <= a < N and 0 <= b < N and ok[a, b] and not seen[a, b]:
                seen[a, b] = True
                stack.append((a, b))
    reach = rmin - 0.5 * CELL
    k = int(math.ceil(reach / CELL))
    mask = np.zeros_like(ok)
    for di in range(-k, k + 1):
        for dj in range(-k, k + 1):
            if (di * di + dj * dj) * CELL * CELL <= reach * reach:
                sh = np.zeros_like(ok)
                a0, a1 = max(0, di), min(N, N + di)
                b0, b1 = max(0, dj), min(N, N + dj)
                sh[a0:a1, b0:b1] = seen[a0 - di:a1 - di, b0 - dj:b1 - dj]
                mask |= sh
    return mask & inside, inside, X, Y


def play(level, seed=0, limit=240.0, trace=None):
    rng = random.Random(seed)
    mask, inside, X, Y = build_mask(level)
    total = int(mask.sum())
    coated = np.zeros_like(mask)
    done = 0
    px, py = level["start"]
    vx = vy = 0.0
    bowl = level.get("bowl", 0.0)
    ridges = level.get("ridges", False)
    sx, sy = level.get("slope", [0.0, 0.0])
    t = 0.0
    target = None
    last_gain = 0.0
    wander = 0.0
    step = 0
    while t < limit:
        cov = done / total
        r = R0 * (1 - MELT * cov)
        rc = r * BODY
        # Le robot : il vise la case sèche la plus proche de là où il sera dans un quart de seconde.
        if step % 6 == 0:
            dry = mask & ~coated
            if t - last_gain > 1.2 and wander <= 0:
                wander = 0.8
                ys, xs = np.nonzero(dry)
                q = rng.randrange(len(xs))
                target = (X[ys[q], xs[q]], Y[ys[q], xs[q]])
            elif wander <= 0:
                fx, fy = px + vx * 0.25, py + vy * 0.25
                dd = np.where(dry, (X - fx) ** 2 + (Y - fy) ** 2, 1e9)
                q = np.unravel_index(np.argmin(dd), dd.shape)
                target = (X[q], Y[q])
        wander -= STEP
        # Il fonce : inclinaison maximale vers la cible, corrigée de son élan.
        ax = (target[0] - px) - LEAD * vx + (bowl * px - sx) / GAIN
        ay = (target[1] - py) - LEAD * vy + (bowl * py - sy) / GAIN
        tx, ty = ax * GAIN / GRAV, ay * GAIN / GRAV
        m = math.hypot(tx, ty)
        if m > 1:
            tx, ty = tx / m, ty / m
        # La physique (identique à Game.swift)
        vx += (GRAV * tx - bowl * px + sx) * STEP
        vy += (GRAV * ty - bowl * py + sy) * STEP
        ci, cj = min(N - 1, max(0, int((py + 1) / CELL))), min(N - 1, max(0, int((px + 1) / CELL)))
        f = FRICTION_WET if coated[ci, cj] else FRICTION_DRY
        vx *= math.exp(-f * STEP)
        vy *= math.exp(-f * (RIDGE if ridges else 1) * STEP)
        px += vx * STEP
        py += vy * STEP
        for _ in range(3):
            d = float(wall(level, px, py))
            if d > -rc:
                e = 1e-3
                gx = float(wall(level, px + e, py)) - float(wall(level, px - e, py))
                gy = float(wall(level, px, py + e)) - float(wall(level, px, py - e))
                g = math.hypot(gx, gy) or 1.0
                gx, gy = gx / g, gy / g
                px -= gx * (d + rc)
                py -= gy * (d + rc)
                vn = vx * gx + vy * gy
                if vn > 0:
                    vx -= (1 + BOUNCE) * vn * gx
                    vy -= (1 + BOUNCE) * vn * gy
            for b in level.get("bumps", []):
                bx, by, bvx, bvy = bump_at(b, t)
                dist = math.hypot(px - bx, py - by)
                over = b["r"] + rc - dist
                if over > 0:
                    nx, ny = ((px - bx) / dist, (py - by) / dist) if dist > 1e-6 else (0.0, 1.0)
                    px += nx * over
                    py += ny * over
                    vn = (vx - bvx) * nx + (vy - bvy) * ny
                    if vn < 0:
                        vx -= (1 + BOUNCE) * vn * nx
                        vy -= (1 + BOUNCE) * vn * ny
        # Le nappage
        i0, i1 = max(0, int((py - r + 1) / CELL)), min(N, int((py + r + 1) / CELL) + 1)
        j0, j1 = max(0, int((px - r + 1) / CELL)), min(N, int((px + r + 1) / CELL) + 1)
        sub = (X[i0:i1, j0:j1] - px) ** 2 + (Y[i0:i1, j0:j1] - py) ** 2 <= r * r
        new = sub & mask[i0:i1, j0:j1] & ~coated[i0:i1, j0:j1]
        gain = int(new.sum())
        if gain:
            coated[i0:i1, j0:j1] |= new
            done += gain
            last_gain = t
        t += STEP
        step += 1
        if trace is not None and step % 12 == 0:
            trace.append((px, py, done / total))
        if done >= DONE * total:
            return t, total, int(inside.sum())
    return None, total, int(inside.sum())


def main():
    levels = json.load(open(PATH, encoding="utf-8"))
    for lv in levels:
        times = []
        for seed in range(3):
            t, total, inside = play(lv, seed)
            times.append(t)
        if any(t is None for t in times):
            print(f"ÉCHEC  {lv['id']:10s} le robot ne termine pas : {times}")
            continue
        best = min(times)
        lv["gold"] = int(math.ceil(best * 1.25))
        lv["silver"] = int(math.ceil(best * 2.0))
        print(f"ok     {lv['id']:10s} robot {best:5.1f} s  (essais {', '.join(f'{t:.1f}' for t in times)})  3 étoiles {lv['gold']} s  2 étoiles {lv['silver']} s  "
              f"cases {total}/{inside} ({100 * total / inside:.1f} %)")
    if "--dry" not in sys.argv:
        out = "[\n" + ",\n".join("  " + json.dumps(lv, ensure_ascii=False) for lv in levels) + "\n]\n"
        open(PATH, "w", encoding="utf-8").write(out)


if __name__ == "__main__":
    main()
