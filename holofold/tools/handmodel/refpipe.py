"""Le suivi de main de MediaPipe rejoué pas à pas (numpy + moteur TFLite) : sert d'étalon au code Swift."""
import math, re, sys, json
import numpy as np
from PIL import Image
from ai_edge_litert.interpreter import Interpreter

def anchors():
    """SsdAnchorsCalculator : 4 couches, pas 8, 16, 16, 16, entrée 192, deux ancres par case et par couche."""
    out = []
    strides = [8, 16, 16, 16]
    i = 0
    while i < 4:
        j = i; n = 0
        while j < 4 and strides[j] == strides[i]:
            n += 2; j += 1
        cells = math.ceil(192 / strides[i])
        for y in range(cells):
            for x in range(cells):
                for _ in range(n):
                    out.append(((x + 0.5) / cells, (y + 0.5) / cells))
        i = j
    return np.array(out, np.float32)

ANCHORS = anchors()
assert len(ANCHORS) == 2016

def run(model, x):
    it = Interpreter(model_path=model); it.allocate_tensors()
    it.set_tensor(it.get_input_details()[0]['index'], x[None].astype(np.float32)); it.invoke()
    return [it.get_tensor(o['index'])[0] for o in it.get_output_details()]

def sample(img, mat, size):
    """Découpe : pour chaque pixel (u, v) de la sortie, lit l'image en mat @ (u+0.5, v+0.5, 1), en bilinéaire, noir dehors."""
    h, w, _ = img.shape
    v, u = np.mgrid[0:size, 0:size].astype(np.float32) + 0.5
    x = mat[0, 0] * u + mat[0, 1] * v + mat[0, 2] - 0.5
    y = mat[1, 0] * u + mat[1, 1] * v + mat[1, 2] - 0.5
    x0 = np.floor(x).astype(int); y0 = np.floor(y).astype(int)
    fx = (x - x0)[..., None]; fy = (y - y0)[..., None]
    def at(yy, xx):
        ok = (xx >= 0) & (xx < w) & (yy >= 0) & (yy < h)
        return np.where(ok[..., None], img[np.clip(yy, 0, h - 1), np.clip(xx, 0, w - 1)], 0.0)
    return (at(y0, x0) * (1 - fx) * (1 - fy) + at(y0, x0 + 1) * fx * (1 - fy)
            + at(y0 + 1, x0) * (1 - fx) * fy + at(y0 + 1, x0 + 1) * fx * fy).astype(np.float32)

def norm(a):
    return a - 2 * math.pi * math.floor((a + math.pi) / (2 * math.pi))

def palms(img, target=math.pi / 2, thresh=0.5):
    """La détection de paume. Rend des rectangles (cx, cy, côté, rotation) en pixels de l'image, et leurs scores."""
    h, w, _ = img.shape
    side = max(w, h)
    s = side / 192.0
    ox, oy = (side - w) / 2, (side - h) / 2
    x = sample(img, np.array([[s, 0, -ox], [0, s, -oy]], np.float32), 192)
    boxes, scores = run('models/hand_detector.tflite', x)
    if boxes.shape[-1] != 18: boxes, scores = scores, boxes
    sc = 1 / (1 + np.exp(-np.clip(scores[:, 0], -100, 100)))
    keep = np.where(sc >= thresh)[0]
    dets = []
    for i in keep:
        r = boxes[i]; ax, ay = ANCHORS[i]
        cx, cy, bw, bh = r[0] / 192 + ax, r[1] / 192 + ay, r[2] / 192, r[3] / 192
        kp = [(r[4 + 2 * k] / 192 + ax, r[5 + 2 * k] / 192 + ay) for k in range(7)]
        dets.append((float(sc[i]), [cx - bw / 2, cy - bh / 2, cx + bw / 2, cy + bh / 2], kp))
    dets.sort(key=lambda d: -d[0])
    # Suppression pondérée des doublons (seuil 0,3 sur le recouvrement).
    out = []
    while dets:
        first = dets[0]
        def iou(a, b):
            ix = max(0, min(a[2], b[2]) - max(a[0], b[0])); iy = max(0, min(a[3], b[3]) - max(a[1], b[1]))
            inter = ix * iy; ua = (a[2] - a[0]) * (a[3] - a[1]) + (b[2] - b[0]) * (b[3] - b[1]) - inter
            return inter / ua if ua > 0 else 0
        near = [d for d in dets if iou(first[1], d[1]) > 0.3]
        dets = [d for d in dets if iou(first[1], d[1]) <= 0.3]
        tot = sum(d[0] for d in near)
        box = [sum(d[0] * d[1][k] for d in near) / tot for k in range(4)]
        kp = [(sum(d[0] * d[2][k][0] for d in near) / tot, sum(d[0] * d[2][k][1] for d in near) / tot) for k in range(7)]
        out.append((first[0], box, kp))
    rects = []
    for score, box, kp in out:
        # Du carré 192 bourré vers l'image : pixels.
        def px(p): return (p[0] * side - ox, p[1] * side - oy)
        (x0, y0), (x1, y1) = px(kp[0]), px(kp[2])
        rot = norm(target - math.atan2(-(y1 - y0), x1 - x0))
        bx0, by0 = px((box[0], box[1])); bx1, by1 = px((box[2], box[3]))
        cx, cy, bw, bh = (bx0 + bx1) / 2, (by0 + by1) / 2, bx1 - bx0, by1 - by0
        rects.append((expand(cx, cy, bw, bh, rot, 2.6, -0.5), score))
    return rects

def expand(cx, cy, bw, bh, rot, scale, shift_y):
    """RectTransformationCalculator : décalage le long de la main, carré sur le grand côté, agrandissement."""
    cx += -bh * shift_y * math.sin(rot)
    cy += bh * shift_y * math.cos(rot)
    return (cx, cy, max(bw, bh) * scale, rot)

def points(img, rect):
    """Les 21 points dans le rectangle. Rend (points en pixels de l'image avec z, présence, latéralité, monde)."""
    cx, cy, side, rot = rect
    s = side / 224.0
    c, si = math.cos(rot), math.sin(rot)
    mat = np.array([[s * c, -s * si, cx - (c - si) * side / 2], [s * si, s * c, cy - (si + c) * side / 2]], np.float32)
    outs = run('models/hand_landmarks_detector.tflite', sample(img, mat, 224))
    by = {o.size if o.size == 1 else None: o for o in outs}
    l63 = [o for o in outs if o.size == 63]; one = [o for o in outs if o.size == 1]
    lm, world = l63[0].reshape(21, 3), l63[1].reshape(21, 3)
    pts = np.zeros((21, 3), np.float32)
    for k in range(21):
        u, v = lm[k, 0], lm[k, 1]
        pts[k, 0] = mat[0, 0] * u + mat[0, 1] * v + mat[0, 2]
        pts[k, 1] = mat[1, 0] * u + mat[1, 1] * v + mat[1, 2]
        pts[k, 2] = lm[k, 2] / 224 / 0.4 * side          # z à l'échelle de x, comme MediaPipe (rapporté à la largeur)
    w3 = np.stack([world[:, 0] * c - world[:, 1] * si, world[:, 0] * si + world[:, 1] * c, world[:, 2]], axis=1)
    return pts, float(one[0][0]), float(one[1][0]), w3, mat

def next_rect(pts):
    """HandLandmarksToRectCalculator puis RectTransformation (2,0 ; -0,1) : le rectangle de l'image suivante."""
    sub = pts[[0, 1, 2, 3, 5, 6, 9, 10, 13, 14, 17, 18], :2]
    x0, y0 = sub[0]
    x1 = ((sub[4, 0] + sub[8, 0]) / 2 + sub[6, 0]) / 2; y1 = ((sub[4, 1] + sub[8, 1]) / 2 + sub[6, 1]) / 2
    rot = norm(math.pi / 2 - math.atan2(-(y1 - y0), x1 - x0))
    ac = (sub.max(0) + sub.min(0)) / 2
    c, s = math.cos(-rot), math.sin(-rot)
    rel = sub - ac
    pr = np.stack([rel[:, 0] * c - rel[:, 1] * s, rel[:, 0] * s + rel[:, 1] * c], axis=1)
    pc = (pr.max(0) + pr.min(0)) / 2
    cx = pc[0] * math.cos(rot) - pc[1] * math.sin(rot) + ac[0]
    cy = pc[0] * math.sin(rot) + pc[1] * math.cos(rot) + ac[1]
    bw, bh = pr.max(0) - pr.min(0)
    return expand(float(cx), float(cy), float(bw), float(bh), rot, 2.0, -0.1)

def expected(path):
    t = open(path).read()
    t = t[t.index('landmarks {'):t.index('world_landmarks')] if 'world_landmarks' in t else t[t.index('landmarks {'):]
    v = [float(x) for x in re.findall(r'[xyz]: ([-0-9.e]+)', t)]
    return np.array(v[:63], np.float32).reshape(21, 3)

if __name__ == '__main__':
    for name in ['thumb_up', 'pointing_up']:
        img = np.asarray(Image.open(f'testdata/{name}.jpg').convert('RGB'), np.float32) / 255
        h, w, _ = img.shape
        exp = expected(f'testdata/{name}_landmarks.pbtxt')
        for label, target in [('90 rad (bizarrerie de MediaPipe Tasks)', 90.0), ('90 degrés', math.pi / 2)]:
            rects = palms(img, target)
            (rect, score) = rects[0]
            pts, presence, handed, world, _ = points(img, rect)
            d = np.hypot(pts[:, 0] / w - exp[:, 0], pts[:, 1] / h - exp[:, 1])
            dz = np.abs(pts[:, 2] / w - exp[:, 2])
            print(name, label, 'mains', len(rects), 'score', round(score, 3), 'présence', round(presence, 3), 'latéralité', round(handed, 3),
                  '| écart xy max', f'{d.max():.4f}', 'moyen', f'{d.mean():.4f}', '| écart z max', f'{dz.max():.4f}')
            if target < 10:
                r2 = next_rect(pts); p2, pr2, _, _, _ = points(img, r2)
                d2 = np.hypot(p2[:, 0] / w - exp[:, 0], p2[:, 1] / h - exp[:, 1])
                print('   image suivante (rectangle tiré des points) : présence', round(pr2, 3), 'écart xy max', f'{d2.max():.4f}', 'moyen', f'{d2.mean():.4f}')
