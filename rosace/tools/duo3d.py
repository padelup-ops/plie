"""Le modèle 3D de l'iPhone Duo pour le site : du fichier acheté (12 Mo) à la version légère de site/demo/.

  git show origin/ci-foldboard-video-src:duo.glb > duo.glb
  python rosace/tools/duo3d.py duo.glb

On ne garde que ce que la page dessine : une seule des trois copies de l'appareil, sans les fonds d'écran d'Apple, ni
l'animation (la page plie elle-même). Les formes sont mises au repère du site (charnière verticale au centre, hauteur 1,
appareil ouvert à plat, écran vers +Z) et rangées dans `duo.bin`, un format propre à la page que `duo.js` relit. Le
fichier d'origine n'est donc pas publié : il s'achète chez son auteur.
"""
import gzip, io, json, pathlib, struct, sys

import numpy as np
from PIL import Image

OUT = pathlib.Path(__file__).resolve().parents[1] / 'site' / 'demo'
TYPES = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}
# nom dans le modèle -> (nom pour la page, matière, moitié : l'écran extérieur est au dos de la moitié gauche)
PARTS = {'right_screen': ('avant', 'corps', 'gauche'), 'left_screen': ('arriere', 'corps', 'droite'), 'middle_screen': ('charniere', 'corps', 'souple'),
         'right_glass_screen': ('verre-avant', 'verre', 'gauche'), 'left_glass_screen': ('verre-arriere', 'verre', 'droite'),
         'screen_sm_screen': ('f', 'ecran', 'gauche'), 'screen_lg_screen': ('o', 'ecran', 'souple')}


def main(path):
    raw = pathlib.Path(path).read_bytes()
    size = struct.unpack('<I', raw[12:16])[0]
    doc, blob = json.loads(raw[20:20 + size]), raw[20 + size + 8:]

    def read(i):
        a = doc['accessors'][i]; v = doc['bufferViews'][a['bufferView']]
        assert 'byteStride' not in v and 'sparse' not in a
        return np.frombuffer(blob, TYPES[a['componentType']], a['count'] * WIDTH[a['type']], v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, WIDTH[a['type']])

    def matrix(node):
        x, y, z, w = node.get('rotation', [0, 0, 0, 1]); m = np.eye(4)
        r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                      [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        m[:3, :3] = r * np.array(node.get('scale', [1, 1, 1])); m[:3, 3] = node.get('translation', [0, 0, 0])
        return m

    nodes = doc['nodes']; parent = {c: i for i, n in enumerate(nodes) for c in n.get('children', [])}
    arm = next(i for i, n in enumerate(nodes) if n.get('name') == 'Armature_screen')
    found = {}
    for i, node in enumerate(nodes):
        if node.get('name') not in PARTS or 'mesh' not in node: continue
        prim = doc['meshes'][node['mesh']]['primitives'][0]; at = prim['attributes']
        pos, nor, uv = (read(at[k]).astype(float) for k in ('POSITION', 'NORMAL', 'TEXCOORD_0')); index = read(prim['indices'])[:, 0].astype(int)
        weight = None
        if 'skin' in node:                                             # la pièce souple : sa forme de repos est l'appareil à plat
            pos = pos - np.array(nodes[arm]['translation'])
            names = [nodes[k]['name'] for k in doc['skins'][node['skin']]['joints']]
            weight = np.zeros((len(pos), 2)); joints, w = read(at['JOINTS_0']), read(at['WEIGHTS_0']).astype(float)
            if w.max() > 1.5: w /= w.sum(1, keepdims=True)
            for col, bone in enumerate(('Bone_L', 'Bone_R')): weight[:, col] = (w * (joints == names.index(bone))).sum(1)
        else:
            m, k = matrix(node), parent[i]
            while k != arm: m, k = matrix(nodes[k]) @ m, parent[k]
            pos = pos @ m[:3, :3].T + m[:3, 3]; nor = nor @ np.linalg.inv(m[:3, :3])
        nor /= np.maximum(np.linalg.norm(nor, axis=1, keepdims=True), 1e-9)
        found[node['name']] = [pos, nor, uv, index, weight]
    assert set(found) == set(PARTS), set(PARTS) - set(found)

    # Le repère du site : hauteur 1, centré en hauteur, l'écran intérieur à z = 0.
    rigid = [found[n][0] for n in ('right_screen', 'left_screen')]
    low, high = min(p[:, 1].min() for p in rigid), max(p[:, 1].max() for p in rigid); scale = 1 / (high - low)
    shift = np.array([0, -(low + high) / 2, -found['screen_lg_screen'][0][:, 2].max()])
    for part in found.values(): part[0] = (part[0] + shift) * scale

    # La charnière : le glissement de chaque moitié selon l'angle, lu dans l'animation du modèle.
    clip = next(a for a in doc['animations'] if a['name'] == 'ArmatureAction_screen'); track = {}
    for c in clip['channels']:
        if nodes[c['target']['node']]['name'] == 'Bone_R': track[c['target']['path']] = read(clip['samplers'][c['sampler']]['output'])
    q = track['rotation'].astype(float); turn = 2 * np.arccos(np.clip(np.abs(q @ q[0]), 0, 1)); slide = track['translation'][:, 0].astype(float) * scale
    order = np.argsort(turn); steps = np.linspace(0, np.pi / 2, 13)
    slides = np.interp(steps, turn[order], slide[order])

    head, body = {'slide': [round(float(v), 5) for v in slides], 'axis': round(float(shift[2] * scale), 6), 'parts': []}, bytearray()

    def put(a):
        while len(body) % 4: body.append(0)
        start = len(body); body.extend(a.tobytes()); return start

    for name, (label, material, half) in PARTS.items():
        pos, nor, uv, index, weight = found[name]
        lo, hi = pos.min(0), pos.max(0); span = np.maximum(hi - lo, 1e-9)
        if material == 'ecran': uv = np.stack([(pos[:, 0] - lo[0]) / span[0], (pos[:, 1] - lo[1]) / span[1]], 1)    # l'écran entier, le haut en haut
        if label == 'f': uv[:, 0] = 1 - uv[:, 0]                          # vu de dos quand l'appareil est à plat
        if material == 'verre': uv = np.zeros_like(uv)
        assert uv.min() >= 0 and uv.max() <= 1 and len(pos) < 65536
        # Points rangés dans l'ordre où les triangles les prennent, puis réunis s'ils sont identiques : plus compact.
        table = np.concatenate([np.round((pos - lo) / span * 65535), np.round(nor * 127), np.round(uv * 65535), np.round((weight if weight is not None else np.zeros((len(pos), 2))) * 255)], 1).astype(int)
        _, first, back = np.unique(table, axis=0, return_index=True, return_inverse=True); index = back.reshape(-1)[index]
        tri = index.reshape(-1, 3); tri = tri[(tri[:, 0] != tri[:, 1]) & (tri[:, 1] != tri[:, 2]) & (tri[:, 0] != tri[:, 2])]; index = tri.reshape(-1)
        if material == 'corps' and weight is None:
            # Ce qui est enfermé entre l'écran et le dos ne se voit jamais, mais perce parfois l'écran d'un pixel : on l'enlève.
            p = lo + table[first][:, :3] / 65535 * span; inside = (np.abs(p[:, 0]) > 0.03) & (np.abs(p[:, 0]) < 0.662) & (np.abs(p[:, 1]) < 0.462) & (p[:, 2] > -0.036) & (p[:, 2] < -0.0002)
            hidden = inside[tri].all(1); print(f'{label:14} {hidden.sum():6} triangles enfermés, enlevés'); tri = tri[~hidden]; index = tri.reshape(-1)
        used, start = np.unique(index, return_index=True); rank = used[np.argsort(start)]; place = np.zeros(len(first), int); place[rank] = np.arange(len(rank))
        table, index = table[first][rank], place[index]
        delta = lambda a, t: np.diff(a, axis=0, prepend=np.zeros((1, a.shape[1]), int)).astype(t).T      # des écarts, colonne par colonne
        part = {'name': label, 'material': material, 'half': half, 'n': len(table), 'i': len(index), 'lo': [round(float(v), 6) for v in lo], 'span': [round(float(v), 6) for v in span],
                'at': [put(delta(table[:, :3], np.int16)), put(delta(table[:, 3:6], np.int8)), put(delta(table[:, 6:8], np.int16)), put(np.diff(index, prepend=0).astype(np.int16))]}
        if weight is not None: part['at'].append(put(table[:, 8:10].astype(np.uint8).T))
        head['parts'].append(part); print(f"{label:14} {len(index) // 3:6} triangles, {len(table):6} points")

    text = json.dumps(head, separators=(',', ':')).encode(); text += b' ' * (-len(text) % 4)
    (OUT / 'duo.bin').write_bytes(gzip.compress(struct.pack('<I', len(text)) + text + bytes(body), 9, mtime=0))

    images = {im['name']: blob[v.get('byteOffset', 0):v.get('byteOffset', 0) + v['byteLength']] for im in doc['images'] for v in [doc['bufferViews'][im['bufferView']]]}
    for name, out, side in (('duo_Base_color', 'duo-couleur', 2048), ('duo_Metallic-duo_Roughness', 'duo-metal', 1024), ('duo_Normal_OpenGL', 'duo-relief', 1024)):
        image = Image.open(io.BytesIO(images[name])).convert('RGB')
        if image.width != side: image = image.resize((side, side), Image.LANCZOS)
        image.save(OUT / f'{out}.webp', quality=90, method=6) if out != 'duo-metal' else image.save(OUT / f'{out}.webp', lossless=True, method=6)
    for f in ('duo.bin', 'duo-couleur.webp', 'duo-metal.webp', 'duo-relief.webp'): print(f, round((OUT / f).stat().st_size / 1024), 'Ko')


if __name__ == '__main__': main(sys.argv[1])
