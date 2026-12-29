"""Écrit les dessins animés de Carrure : les vidéos de free-exercise-3d (CC0) de liste.json, et les mouvements
dessinés ici (mouvements.py).

  python convertir.py <dossier out/ du dépôt> [nos identifiants…]

Pour chaque exercice, écrit public/anim/<id>.bin : les contours de chaque image, que l'app
redessine elle-même (public/js/ui/moves.js). Écrit aussi public/js/data/moves.js, la liste des exercices animés.

Format, tout en entiers à longueur variable (7 bits par octet, poids faible d'abord ; les écarts sont en zigzag) :
  images par seconde, nombre d'images, cadre x0 y0 x1 y1 (pixels de l'image 1080)
  puis par image et par couche (ombre au sol, silhouette, foncé, creux, secondaires, principaux) :
    nombre de contours, puis pour chacun : nombre de points, premier point, écarts
"""
import json
import subprocess
import sys
from multiprocessing import Pool
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import dessin  # noqa: E402

PUBLIC = HERE.parent.parent / 'public'
SIZE, STEP, FPS = 1080, 2, 15
SMALL = 120                      # en dessous, une tache n'apporte rien au dessin (pixels carrés)
ALONE = {'front_raise'}          # une seule couleur dans la vidéo, si claire en plein jour qu'elle passe pour un secondaire
cv2.setNumThreads(1)


def varint(out, n):
    while n > 127:
        out.append(n & 127 | 128)
        n >>= 7
    out.append(n)


def zigzag(n):
    return n * 2 if n >= 0 else -n * 2 - 1


def contours(mask, eps):
    found, _ = cv2.findContours(mask.astype(np.uint8), cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
    return [p for p in (cv2.approxPolyDP(c, eps, True)[:, 0] for c in found if cv2.contourArea(c) > SMALL) if len(p) > 2]


def pack(frames):
    """Une suite d'images (ombre, silhouette, tons) en un fichier."""
    body, box = bytearray(), [SIZE, SIZE, 0, 0]
    for ground, solid, tone in frames:
        layers = [contours(ground, 3), contours(solid, 1.2)] + [
            contours(solid & (tone == k), 2) for k in (dessin.DARK, dessin.DEEP, dessin.SIDE, dessin.MAIN)]
        for c in layers[1]:
            box = [min(box[0], *c[:, 0]), min(box[1], *c[:, 1]), max(box[2], *c[:, 0]), max(box[3], *c[:, 1])]
        for layer in layers:
            varint(body, len(layer))
            for c in layer:
                varint(body, len(c))
                last = (0, 0)
                for x, y in c.tolist():
                    varint(body, zigzag(x - last[0]))
                    varint(body, zigzag(y - last[1]))
                    last = (x, y)
    head = bytearray()
    for n in (FPS, len(frames), *map(int, box)):
        varint(head, n)
    return bytes(head + body)


def convert(job):
    src, dst = job
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', str(src), '-vf', f"select='not(mod(n,{STEP}))'", '-fps_mode', 'passthrough', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'],
                         capture_output=True, check=True).stdout
    frames = [dessin.sort(f) for f in np.frombuffer(raw, np.uint8).reshape(-1, SIZE, SIZE, 3)]
    main, side = (sum(int((t == k).sum()) for _, _, t in frames) for k in (dessin.MAIN, dessin.SIDE))
    if dst.stem in ALONE:
        frames = [(g, s, np.where(t == dessin.SIDE, dessin.MAIN, t)) for g, s, t in frames]
    dst.write_bytes(pack(frames))
    return dst.stem, dst.stat().st_size, round(main / (side + 1), 2)


def draw(job):
    """Un mouvement de mouvements.py, avec les muscles que l'app annonce."""
    import atelier
    import mouvements
    name, muscles, dst = job
    dst.write_bytes(pack(list(atelier.film(mouvements.MOVES[name], muscles, FPS))))
    return dst.stem, dst.stat().st_size, None


def step(job):
    return (draw if len(job) == 3 else convert)(job)


if __name__ == '__main__':
    source, only = Path(sys.argv[1]), sys.argv[2:]
    import mouvements
    # Les exercices de l'app, dans leur ordre : [identifiant, muscles principaux, muscles secondaires].
    ours = json.loads(subprocess.run(['node', '--input-type=module', '-e', f"import {{ EXERCISES }} from '{PUBLIC}/js/data/exercises.js';"
                                      'console.log(JSON.stringify(Object.values(EXERCISES).map((e) => [e.id, e.primary, e.secondary || []])))'],
                                     capture_output=True, check=True, text=True).stdout)
    names = json.loads((HERE / 'liste.json').read_text())
    (PUBLIC / 'anim').mkdir(exist_ok=True)
    jobs, done = [], []
    for key, main, side in ours:
        if key not in names and key not in mouvements.MOVES:
            print('Sans dessin :', key)
            continue
        done.append(key)
        dst = PUBLIC / 'anim' / f'{key}.bin'
        if not only or key in only:
            jobs.append((key, (main, side), dst) if key in mouvements.MOVES else (source / f'{names[key]}.mp4', dst))
    with Pool(4) as pool:
        report = list(pool.imap_unordered(step, jobs))
    print(len(report), 'exercices,', sum(r[1] for r in report) // 1024, 'Ko ; les plus lourds :', sorted(report, key=lambda r: -r[1])[:5])
    print('Muscle principal rare :', [r for r in report if r[2] is not None and r[2] < .2])
    (PUBLIC / 'js/data/moves.js').write_text(
        '// Écrit par tools/animations/convertir.py : les exercices qui ont leur dessin animé dans public/anim.\n'
        'export const MOVES = new Set([\n' + ''.join(f"  '{k}',\n" for k in done)[:-2] + '\n]);\n')
